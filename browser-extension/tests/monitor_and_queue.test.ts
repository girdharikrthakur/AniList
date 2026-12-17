import fs from 'node:fs';
import path from 'node:path';
import vm from 'node:vm';
import { describe, expect, it, vi } from 'vitest';
import {
  DEFAULT_API_BASE_URL,
  fetchWithTimeout,
  flushPendingQueue,
  isAllowedApiOrigin,
  sendOrEnqueueScrobble,
} from '../src/background/scrobble_queue';
import {
  isTrustedExtensionSender,
  isValidScrobblePayload,
} from '../src/background/service_worker';
import { PlaybackWatchAccumulator } from '../src/content/video_monitor';

function createMemoryStorage(initial: Record<string, unknown> = {}): chrome.storage.StorageArea {
  const store: Record<string, unknown> = { ...initial };
  return {
    get: vi.fn(async (keys) => {
      if (Array.isArray(keys)) {
        const out: Record<string, unknown> = {};
        for (const k of keys) out[k] = store[k];
        return out;
      }
      if (typeof keys === 'string') {
        return { [keys]: store[keys] };
      }
      return { ...store };
    }),
    set: vi.fn(async (items) => {
      Object.assign(store, items);
    }),
  } as unknown as chrome.storage.StorageArea;
}

describe('PlaybackWatchAccumulator anti-seek & threshold logic', () => {
  const metadata = {
    provider: 'crunchyroll' as const,
    providerSeriesId: 'frieren',
    providerUrl: 'https://www.crunchyroll.com/watch/1',
    rawTitle: 'Frieren',
    episodeNumber: 3,
  };

  it('rejects seek-skipping directly to 90% without real watch time', () => {
    const acc = new PlaybackWatchAccumulator(80);
    // Start at 0s, jump straight to 1300s/1440s (90%) on tick 2
    expect(
      acc.sample({
        nowMs: 1000,
        currentTime: 5,
        duration: 1440,
        paused: false,
        ended: false,
        metadata,
      })
    ).toBeNull();

    const jumped = acc.sample({
      nowMs: 2000,
      currentTime: 1300,
      duration: 1440,
      paused: false,
      ended: false,
      metadata,
    });
    expect(jumped).toBeNull();
  });

  it('fires exactly once when real watch time and 80% threshold are satisfied', () => {
    const acc = new PlaybackWatchAccumulator(80);
    let now = 1000;
    let firedCount = 0;

    // Simulate 650 seconds of real playback (1 tick/sec) reaching 85%
    for (let s = 0; s <= 650; s++) {
      now += 1000;
      const pctTime = s < 640 ? s : 1224; // 1224 / 1440 = 85%
      const payload = acc.sample({
        nowMs: now,
        currentTime: pctTime,
        duration: 1440,
        paused: false,
        ended: false,
        metadata,
      });
      if (payload) {
        firedCount++;
        expect(payload.episode_number).toBe(3);
        expect(payload.progress_percent).toBeCloseTo(85, 0);
        expect(payload.watched_seconds).toBeGreaterThanOrEqual(600);
      }
    }
    expect(firedCount).toBe(1);
  });
});

describe('Scrobble queue, offline retry & security checks', () => {
  it('enforces HTTPS for remote API origins while permitting localhost dev', () => {
    expect(isAllowedApiOrigin('https://api.anitrack.example/api/v1')).toBe(true);
    expect(isAllowedApiOrigin('http://127.0.0.1:8000/api/v1')).toBe(true);
    expect(isAllowedApiOrigin('http://localhost:8000/api/v1')).toBe(true);
    expect(isAllowedApiOrigin('http://evil.example.com/api/v1')).toBe(false);
    expect(isAllowedApiOrigin('javascript:alert(1)')).toBe(false);
  });

  it('queues failed network requests and flushes them when API recovers', async () => {
    const storage = createMemoryStorage({
      apiBaseUrl: 'http://127.0.0.1:8000/api/v1',
      scrobbleToken: 'at_scr_valid_test_token_123456',
      scrobbleEnabled: true,
    });

    const payload = {
      provider: 'crunchyroll',
      provider_series_id: 'frieren',
      provider_url: 'https://www.crunchyroll.com/watch/1',
      raw_title: 'Frieren',
      episode_number: 4,
      progress_percent: 88,
      watched_seconds: 1200,
      duration_seconds: 1440,
      idempotency_key: 'cr_frieren_ep4',
      event_type: 'progress' as const,
    };

    const failingFetch = vi.fn(async () => {
      throw new Error('Network offline');
    });

    const queued = await sendOrEnqueueScrobble({
      payload,
      storageArea: storage,
      fetchImpl: failingFetch as unknown as typeof fetch,
    });
    expect(queued.delivered).toBe(false);
    expect(queued.status).toBe('QUEUED_RETRY');

    const okFetch = vi.fn(async () => ({
      ok: true,
      status: 200,
      json: async () => ({ status: 'APPLIED' }),
    }));
    const flushed = await flushPendingQueue(storage, okFetch as unknown as typeof fetch);
    expect(flushed).toBe(1);

    const remaining = await storage.get('pendingQueue');
    expect((remaining.pendingQueue as unknown[]).length).toBe(0);
  });

  it('passes MV3 manifest & static security audit (no eval, valid icons, minimal permissions)', () => {
    const manifestPath = path.resolve('src/manifest.json');
    const manifest = JSON.parse(fs.readFileSync(manifestPath, 'utf-8'));

    expect(manifest.manifest_version).toBe(3);
    expect(manifest.permissions).toEqual(['storage', 'alarms']);
    for (const iconPath of Object.values(manifest.icons as Record<string, string>)) {
      expect(fs.existsSync(path.resolve(iconPath))).toBe(true);
    }

    const contentScript = fs.readFileSync(path.resolve('src/content/content_script.ts'), 'utf-8');
    expect(contentScript).not.toMatch(/^await\b/m);

    const builtContentPath = path.resolve('dist/content/content_script.js');
    if (fs.existsSync(builtContentPath)) {
      const builtCode = fs.readFileSync(builtContentPath, 'utf-8');
      expect(() => new vm.Script(builtCode)).not.toThrow();
    }

    const srcFiles = [
      'src/background/service_worker.ts',
      'src/background/scrobble_queue.ts',
      'src/content/content_script.ts',
      'src/content/video_monitor.ts',
      'src/popup/popup.ts',
    ];
    for (const rel of srcFiles) {
      const text = fs.readFileSync(path.resolve(rel), 'utf-8');
      expect(text).not.toMatch(/\beval\s*\(/);
      expect(text).not.toMatch(/\bnew\s+Function\b/);
      expect(text).not.toMatch(/\.innerHTML\s*=/);
    }
  });

  it('rejects untrusted senders and malformed SCROBBLE_EVENT payloads', () => {
    expect(isTrustedExtensionSender({ id: 'ext_self_123' }, 'ext_self_123')).toBe(true);
    expect(isTrustedExtensionSender({ id: 'evil_ext_999' }, 'ext_self_123')).toBe(false);
    expect(isTrustedExtensionSender(undefined, 'ext_self_123')).toBe(false);

    const valid = {
      provider: 'crunchyroll',
      provider_series_id: 'frieren',
      provider_url: 'https://www.crunchyroll.com/watch/1',
      raw_title: 'Frieren',
      episode_number: 5,
      progress_percent: 85,
      watched_seconds: 900,
      duration_seconds: 1440,
      idempotency_key: 'cr_frieren_ep5',
      event_type: 'progress',
    };
    expect(isValidScrobblePayload(valid)).toBe(true);
    expect(isValidScrobblePayload({ ...valid, provider: 'evil_site' })).toBe(false);
    expect(isValidScrobblePayload({ ...valid, provider_url: 'javascript:alert(1)' })).toBe(false);
    expect(isValidScrobblePayload({ ...valid, progress_percent: 150 })).toBe(false);
    expect(isValidScrobblePayload({ ...valid, raw_title: '' })).toBe(false);
    expect(isValidScrobblePayload({ ...valid, event_type: 'admin_hack' })).toBe(false);
  });

  it('enforces fetch AbortController timeout and falls back to retry queue on hang', async () => {
    await expect(
      fetchWithTimeout(
        ((_u: string, init?: RequestInit) =>
          new Promise<Response>((_res, rej) => {
            init?.signal?.addEventListener('abort', () =>
              rej(new DOMException('Timed out', 'AbortError'))
            );
          })) as unknown as typeof fetch,
        'https://api.anitrack.example/ping',
        { method: 'GET' },
        15
      )
    ).rejects.toThrow();

    const storage = createMemoryStorage({
      apiBaseUrl: 'https://api.anitrack.example/api/v1',
      scrobbleToken: 'at_scr_timeout_test',
      scrobbleEnabled: true,
    });

    const hangingFetch = vi.fn(
      (_url: string, init?: RequestInit) =>
        new Promise<Response>((_resolve, reject) => {
          init?.signal?.addEventListener('abort', () => {
            reject(new DOMException('Aborted', 'AbortError'));
          });
        })
    );

    const res = await sendOrEnqueueScrobble({
      payload: {
        provider: 'netflix',
        provider_series_id: 'dungeon_meshi',
        provider_url: 'https://www.netflix.com/watch/1',
        raw_title: 'Delicious in Dungeon',
        episode_number: 2,
        progress_percent: 82,
        watched_seconds: 950,
        duration_seconds: 1440,
        idempotency_key: 'nf_dm_2',
        event_type: 'progress',
      },
      storageArea: storage,
      fetchImpl: hangingFetch as unknown as typeof fetch,
      timeoutMs: 25,
    });

    expect(res.delivered).toBe(false);
    expect(res.status).toBe('QUEUED_RETRY');
    expect(hangingFetch).toHaveBeenCalledTimes(1);
    const queued = await storage.get('pendingQueue');
    expect((queued.pendingQueue as unknown[]).length).toBe(1);
  });

  it('keeps popup token input empty (masked status) and builds prod manifest without localhost wildcards', () => {
    expect(DEFAULT_API_BASE_URL.startsWith('https://')).toBe(true);

    const popupSrc = fs.readFileSync(path.resolve('src/popup/popup.ts'), 'utf-8');
    expect(popupSrc).not.toMatch(/tokenInput\.value\s*=\s*cfg\.scrobbleToken/);
    expect(popupSrc).toContain('updateMaskedTokenState');
    expect(popupSrc).toContain('clearTokenBtn');

    const builtManifestPath = path.resolve('dist/manifest.json');
    if (fs.existsSync(builtManifestPath)) {
      const builtManifest = JSON.parse(fs.readFileSync(builtManifestPath, 'utf-8'));
      const hosts: string[] = builtManifest.host_permissions || [];
      expect(hosts.some((h) => h.includes('localhost') || h.includes('127.0.0.1'))).toBe(false);
    }
  });
});
