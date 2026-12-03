import { extractEpisodeMetadata } from '../adapters';
import { PlaybackWatchAccumulator } from './video_monitor';

const accumulator = new PlaybackWatchAccumulator(80);
let lastUrl = location.href;
let enabled = true;

async function refreshConfig(): Promise<void> {
  try {
    const stored = await chrome.storage.local.get(['scrobbleEnabled', 'thresholdPercent']);
    enabled = stored.scrobbleEnabled !== false;
    if (typeof stored.thresholdPercent === 'number') {
      accumulator.setThreshold(stored.thresholdPercent);
    }
  } catch {
    // Keep defaults if storage unavailable
  }
}

function handleUrlTransition(): void {
  if (location.href !== lastUrl) {
    lastUrl = location.href;
    accumulator.resetSession();
  }
}

async function pollVideoPlayback(): Promise<void> {
  handleUrlTransition();
  if (!enabled) return;

  const video = document.querySelector('video');
  if (!video) return;

  let currentUrl: URL;
  try {
    currentUrl = new URL(location.href);
  } catch {
    return;
  }

  const metadata = extractEpisodeMetadata(document, currentUrl);
  if (!metadata) return;

  const payload = accumulator.sample({
    nowMs: Date.now(),
    currentTime: video.currentTime,
    duration: video.duration,
    paused: video.paused,
    ended: video.ended,
    metadata,
  });

  if (payload) {
    try {
      await chrome.runtime.sendMessage({
        type: 'SCROBBLE_EVENT',
        payload,
      });
    } catch {
      // Extension context may reload; ignore cleanly
    }
  }
}

chrome.storage.onChanged.addListener((changes, areaName) => {
  if (areaName !== 'local') return;
  if (changes.scrobbleEnabled) {
    enabled = changes.scrobbleEnabled.newValue !== false;
  }
  if (changes.thresholdPercent && typeof changes.thresholdPercent.newValue === 'number') {
    accumulator.setThreshold(changes.thresholdPercent.newValue);
  }
});

// Observe SPA navigation updates
const origPushState = history.pushState.bind(history);
history.pushState = (...args) => {
  origPushState(...args);
  handleUrlTransition();
};
window.addEventListener('popstate', handleUrlTransition);

async function init(): Promise<void> {
  await refreshConfig();
  setInterval(() => {
    void pollVideoPlayback();
  }, 1000);
}

void init();
