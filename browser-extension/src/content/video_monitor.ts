import { EpisodeMetadata } from '../adapters';

export interface ScrobblePayload {
  provider: string;
  provider_series_id: string;
  provider_url: string;
  raw_title: string;
  season_number?: number;
  episode_number: number;
  progress_percent: number;
  watched_seconds: number;
  duration_seconds: number;
  idempotency_key: string;
  event_type: 'progress' | 'ended';
}

/**
 * Tracks active playback time monotonically while resisting seek-skipping.
 */
export class PlaybackWatchAccumulator {
  private watchedSeconds = 0;
  private lastTickMs: number | null = null;
  private currentEpisodeKey: string | null = null;
  private firedKeys = new Set<string>();

  constructor(private thresholdPercent = 80) {}

  setThreshold(thresholdPercent: number): void {
    this.thresholdPercent = Math.min(99, Math.max(50, thresholdPercent));
  }

  resetSession(): void {
    this.watchedSeconds = 0;
    this.lastTickMs = null;
    this.currentEpisodeKey = null;
  }

  getWatchedSeconds(): number {
    return Math.floor(this.watchedSeconds);
  }

  sample(params: {
    nowMs: number;
    currentTime: number;
    duration: number;
    paused: boolean;
    ended: boolean;
    metadata: EpisodeMetadata;
  }): ScrobblePayload | null {
    const { nowMs, currentTime, duration, paused, ended, metadata } = params;
    if (!Number.isFinite(duration) || duration <= 0 || !Number.isFinite(currentTime)) {
      return null;
    }

    const episodeNum = Math.min(5000, Math.max(1, Math.floor(metadata.episodeNumber || 1)));
    const rawTitle = (metadata.rawTitle || '').replace(/\s+/g, ' ').trim().slice(0, 300);
    if (!rawTitle) {
      return null;
    }

    const episodeKey = `${metadata.provider}:${metadata.providerSeriesId}:ep${episodeNum}`;
    if (this.currentEpisodeKey !== episodeKey) {
      this.currentEpisodeKey = episodeKey;
      this.watchedSeconds = 0;
      this.lastTickMs = nowMs;
    } else if (this.lastTickMs !== null && !paused && !ended) {
      const dtSec = (nowMs - this.lastTickMs) / 1000;
      if (dtSec > 0 && dtSec <= 2.5) {
        this.watchedSeconds += dtSec;
      }
      this.lastTickMs = nowMs;
    } else {
      this.lastTickMs = nowMs;
    }

    const clampedDuration = Math.min(86400, Math.max(1, Math.floor(duration)));
    const clampedWatched = Math.min(86400, Math.max(0, Math.floor(this.watchedSeconds)));
    const progressPercent = Math.min(100, Math.max(0, (currentTime / duration) * 100));
    const minRequiredWatchSec =
      clampedDuration >= 120 ? Math.min(600, Math.floor(clampedDuration * 0.45)) : 0;

    if (this.firedKeys.has(episodeKey)) {
      return null;
    }

    if (progressPercent < this.thresholdPercent) {
      return null;
    }

    if (clampedWatched < minRequiredWatchSec) {
      return null;
    }

    this.firedKeys.add(episodeKey);
    let idempotencyKey = `${episodeKey}:${Math.floor(nowMs / 60000)}`.replace(
      /[^a-zA-Z0-9._:-]/g,
      '_'
    );
    if (idempotencyKey.length < 8) {
      idempotencyKey = `${idempotencyKey}_scrobble`.slice(0, 128);
    }

    const validSeason =
      typeof metadata.seasonNumber === 'number' &&
      Number.isInteger(metadata.seasonNumber) &&
      metadata.seasonNumber >= 1 &&
      metadata.seasonNumber <= 100
        ? metadata.seasonNumber
        : undefined;

    return {
      provider: metadata.provider,
      provider_series_id: metadata.providerSeriesId,
      provider_url: metadata.providerUrl,
      raw_title: rawTitle,
      season_number: validSeason,
      episode_number: episodeNum,
      progress_percent: Number(progressPercent.toFixed(2)),
      watched_seconds: clampedWatched,
      duration_seconds: clampedDuration,
      idempotency_key: idempotencyKey.slice(0, 128),
      event_type: ended ? 'ended' : 'progress',
    };
  }
}
