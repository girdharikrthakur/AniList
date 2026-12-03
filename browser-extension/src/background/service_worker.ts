import { ScrobblePayload } from '../content/video_monitor';
import { flushPendingQueue, sendOrEnqueueScrobble } from './scrobble_queue';

const RETRY_ALARM_NAME = 'anitrack_scrobble_retry';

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

chrome.runtime.onMessage.addListener((message, _sender, sendResponse) => {
  if (!message || message.type !== 'SCROBBLE_EVENT') {
    return false;
  }

  (async () => {
    const payload = message.payload as ScrobblePayload;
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
