import fs from 'node:fs';
import path from 'node:path';
import vm from 'node:vm';
import { describe, expect, it, vi } from 'vitest';
import {
  flushPendingQueue,
  isAllowedApiOrigin,
  sendOrEnqueueScrobble,
} from '../src/background/scrobble_queue';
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
});
