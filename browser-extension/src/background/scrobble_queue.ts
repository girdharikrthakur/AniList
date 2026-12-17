import { ScrobblePayload } from '../content/video_monitor';

export interface ExtensionConfig {
  apiBaseUrl: string;
  scrobbleToken: string;
  scrobbleEnabled: boolean;
  thresholdPercent: number;
}

export interface QueuedScrobble {
  payload: ScrobblePayload;
  attempts: number;
  enqueuedAt: number;
}

export interface RecentScrobbleRecord {
  rawTitle: string;
  episode: number;
  provider: string;
  status: string;
  timestamp: number;
}

export const DEFAULT_API_BASE_URL = 'https://api.anitrack.app/api/v1';
export const DEFAULT_FETCH_TIMEOUT_MS = 10_000;

export async function fetchWithTimeout(
  fetchImpl: typeof fetch,
  url: string,
  init: RequestInit,
  timeoutMs: number = DEFAULT_FETCH_TIMEOUT_MS
): Promise<Response> {
  const controller = new AbortController();
  const timer = setTimeout(() => controller.abort(), timeoutMs);
  try {
    return await fetchImpl(url, {
      ...init,
      signal: controller.signal,
    });
  } finally {
    clearTimeout(timer);
  }
}

export function isAllowedApiOrigin(rawUrl: string): boolean {
  let parsed: URL;
  try {
    parsed = new URL(rawUrl.trim());
  } catch {
    return false;
  }
  if (parsed.protocol === 'https:') return true;
  if (
    parsed.protocol === 'http:' &&
    (parsed.hostname === 'localhost' || parsed.hostname === '127.0.0.1')
  ) {
    return true;
  }
  return false;
}

export function normalizeApiBaseUrl(rawUrl: string): string {
  return rawUrl.trim().replace(/\/+$/, '');
}

export async function loadExtensionConfig(
  storageArea: chrome.storage.StorageArea
): Promise<ExtensionConfig> {
  const data = await storageArea.get([
    'apiBaseUrl',
    'scrobbleToken',
    'scrobbleEnabled',
    'thresholdPercent',
  ]);
  return {
    apiBaseUrl:
      typeof data.apiBaseUrl === 'string' && isAllowedApiOrigin(data.apiBaseUrl)
        ? normalizeApiBaseUrl(data.apiBaseUrl)
        : DEFAULT_API_BASE_URL,
    scrobbleToken: typeof data.scrobbleToken === 'string' ? data.scrobbleToken.trim() : '',
    scrobbleEnabled: data.scrobbleEnabled !== false,
    thresholdPercent:
      typeof data.thresholdPercent === 'number' ? data.thresholdPercent : 80,
  };
}

export async function sendOrEnqueueScrobble(params: {
  payload: ScrobblePayload;
  storageArea: chrome.storage.StorageArea;
  fetchImpl?: typeof fetch;
  timeoutMs?: number;
}): Promise<{ delivered: boolean; status: string }> {
  const { payload, storageArea, fetchImpl = fetch, timeoutMs = DEFAULT_FETCH_TIMEOUT_MS } = params;
  const config = await loadExtensionConfig(storageArea);
  if (!config.scrobbleEnabled || !config.scrobbleToken) {
    return { delivered: false, status: 'SKIPPED_UNCONFIGURED' };
  }

  try {
    const res = await fetchWithTimeout(
      fetchImpl,
      `${config.apiBaseUrl}/scrobble/events`,
      {
        method: 'POST',
        headers: {
          'Content-Type': 'application/json',
          'X-Scrobble-Token': config.scrobbleToken,
        },
        body: JSON.stringify(payload),
      },
      timeoutMs
    );

    if (res.ok) {
      const json = (await res.json()) as { status?: string };
      const outcome = json.status ?? 'APPLIED';
      await appendRecentLog(storageArea, {
        rawTitle: payload.raw_title,
        episode: payload.episode_number,
        provider: payload.provider,
        status: outcome,
        timestamp: Date.now(),
      });
      return { delivered: true, status: outcome };
    }

    if (res.status >= 400 && res.status < 500 && res.status !== 429) {
      await appendRecentLog(storageArea, {
        rawTitle: payload.raw_title,
        episode: payload.episode_number,
        provider: payload.provider,
        status: `ERROR_${res.status}`,
        timestamp: Date.now(),
      });
      return { delivered: false, status: `ERROR_${res.status}` };
    }
  } catch {
    // Network error: fall through to queue
  }

  await enqueuePending(storageArea, payload);
  return { delivered: false, status: 'QUEUED_RETRY' };
}

export async function enqueuePending(
  storageArea: chrome.storage.StorageArea,
  payload: ScrobblePayload
): Promise<void> {
  const { pendingQueue = [] } = await storageArea.get('pendingQueue');
  const queue = Array.isArray(pendingQueue) ? (pendingQueue as QueuedScrobble[]) : [];
  if (queue.some((q) => q.payload.idempotency_key === payload.idempotency_key)) {
    return;
  }
  queue.push({ payload, attempts: 1, enqueuedAt: Date.now() });
  await storageArea.set({ pendingQueue: queue.slice(-100) });
}

export async function flushPendingQueue(
  storageArea: chrome.storage.StorageArea,
  fetchImpl: typeof fetch = fetch,
  timeoutMs: number = DEFAULT_FETCH_TIMEOUT_MS
): Promise<number> {
  const config = await loadExtensionConfig(storageArea);
  if (!config.scrobbleToken) return 0;

  const { pendingQueue = [] } = await storageArea.get('pendingQueue');
  const queue = Array.isArray(pendingQueue) ? (pendingQueue as QueuedScrobble[]) : [];
  if (queue.length === 0) return 0;

  const remaining: QueuedScrobble[] = [];
  let deliveredCount = 0;

  for (const item of queue) {
    try {
      const res = await fetchWithTimeout(
        fetchImpl,
        `${config.apiBaseUrl}/scrobble/events`,
        {
          method: 'POST',
          headers: {
            'Content-Type': 'application/json',
            'X-Scrobble-Token': config.scrobbleToken,
          },
          body: JSON.stringify(item.payload),
        },
        timeoutMs
      );
      if (res.ok) {
        const json = (await res.json()) as { status?: string };
        deliveredCount++;
        await appendRecentLog(storageArea, {
          rawTitle: item.payload.raw_title,
          episode: item.payload.episode_number,
          provider: item.payload.provider,
          status: json.status ?? 'APPLIED',
          timestamp: Date.now(),
        });
        continue;
      }
      if (res.status >= 400 && res.status < 500 && res.status !== 429) {
        continue; // Drop non-retryable client errors
      }
    } catch {
      // Keep for retry
    }
    if (item.attempts < 10) {
      remaining.push({ ...item, attempts: item.attempts + 1 });
    }
  }

  await storageArea.set({ pendingQueue: remaining });
  return deliveredCount;
}

async function appendRecentLog(
  storageArea: chrome.storage.StorageArea,
  record: RecentScrobbleRecord
): Promise<void> {
  const { recentScrobbles = [] } = await storageArea.get('recentScrobbles');
  const list = Array.isArray(recentScrobbles) ? (recentScrobbles as RecentScrobbleRecord[]) : [];
  list.unshift(record);
  await storageArea.set({ recentScrobbles: list.slice(0, 15) });
}
