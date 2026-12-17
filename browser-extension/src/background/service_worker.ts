import { ScrobblePayload } from '../content/video_monitor';
import { flushPendingQueue, sendOrEnqueueScrobble } from './scrobble_queue';

const RETRY_ALARM_NAME = 'anitrack_scrobble_retry';
const ALLOWED_PROVIDERS = new Set(['crunchyroll', 'netflix', 'hidive', 'hulu', 'youtube']);

export function isValidScrobblePayload(candidate: unknown): candidate is ScrobblePayload {
  if (!candidate || typeof candidate !== 'object') return false;
  const p = candidate as Record<string, unknown>;
  if (typeof p.provider !== 'string' || !ALLOWED_PROVIDERS.has(p.provider)) return false;
  if (typeof p.provider_series_id !== 'string' || !p.provider_series_id.trim() || p.provider_series_id.length > 256) {
    return false;
  }
  if (typeof p.provider_url !== 'string' || p.provider_url.length > 2048) return false;
  try {
    const parsedUrl = new URL(p.provider_url);
    if (parsedUrl.protocol !== 'https:' && parsedUrl.protocol !== 'http:') return false;
  } catch {
    return false;
  }
  if (typeof p.raw_title !== 'string' || !p.raw_title.trim() || p.raw_title.length > 512) return false;
  if (
    typeof p.episode_number !== 'number' ||
    !Number.isFinite(p.episode_number) ||
    p.episode_number < 0 ||
    p.episode_number > 10000
  ) {
    return false;
  }
  if (
    typeof p.progress_percent !== 'number' ||
    !Number.isFinite(p.progress_percent) ||
    p.progress_percent < 0 ||
    p.progress_percent > 100
  ) {
    return false;
  }
  if (typeof p.watched_seconds !== 'number' || !Number.isFinite(p.watched_seconds) || p.watched_seconds < 0) {
    return false;
  }
  if (typeof p.duration_seconds !== 'number' || !Number.isFinite(p.duration_seconds) || p.duration_seconds < 0) {
    return false;
  }
  if (typeof p.idempotency_key !== 'string' || !p.idempotency_key.trim() || p.idempotency_key.length > 256) {
    return false;
  }
  if (p.event_type !== 'progress' && p.event_type !== 'ended') return false;
  if (
    p.season_number !== undefined &&
    (typeof p.season_number !== 'number' || !Number.isFinite(p.season_number) || p.season_number < 0)
  ) {
    return false;
  }
  return true;
}

export function isTrustedExtensionSender(
  sender: { id?: string } | undefined,
  runtimeId: string | undefined
): boolean {
  return Boolean(runtimeId && sender?.id && sender.id === runtimeId);
}

if (typeof chrome !== 'undefined' && chrome.runtime && chrome.alarms) {
  chrome.runtime.onInstalled.addListener(async () => {
    await chrome.alarms.create(RETRY_ALARM_NAME, { periodInMinutes: 2 });
  });

  chrome.alarms.onAlarm.addListener(async (alarm) => {
    if (alarm.name !== RETRY_ALARM_NAME) return;
    const flushed = await flushPendingQueue(chrome.storage.local);
    if (flushed > 0) {
      await chrome.action.setBadgeText({ text: String(flushed) });
      await chrome.action.setBadgeBackgroundColor({ color: '#16a34a' });
    }
  });

  chrome.runtime.onMessage.addListener((message, sender, sendResponse) => {
    if (!isTrustedExtensionSender(sender, chrome.runtime.id)) {
      return false;
    }
    if (!message || message.type !== 'SCROBBLE_EVENT' || !isValidScrobblePayload(message.payload)) {
      return false;
    }

    (async () => {
      const payload = message.payload;
      const result = await sendOrEnqueueScrobble({
        payload,
        storageArea: chrome.storage.local,
      });

      if (result.delivered && result.status === 'APPLIED') {
        await chrome.action.setBadgeText({ text: `E${payload.episode_number}` });
        await chrome.action.setBadgeBackgroundColor({ color: '#16a34a' });
      } else if (result.status === 'PENDING_CONFIRMATION') {
        await chrome.action.setBadgeText({ text: '?' });
        await chrome.action.setBadgeBackgroundColor({ color: '#f59e0b' });
      } else if (result.status === 'QUEUED_RETRY') {
        await chrome.alarms.create(RETRY_ALARM_NAME, { periodInMinutes: 1 });
        await chrome.action.setBadgeText({ text: 'Q' });
        await chrome.action.setBadgeBackgroundColor({ color: '#64748b' });
      }
      sendResponse(result);
    })();

    return true;
  });
}
