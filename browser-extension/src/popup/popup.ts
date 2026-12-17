import {
  DEFAULT_API_BASE_URL,
  RecentScrobbleRecord,
  fetchWithTimeout,
  flushPendingQueue,
  isAllowedApiOrigin,
  loadExtensionConfig,
  normalizeApiBaseUrl,
} from '../background/scrobble_queue';

const enabledToggle = document.getElementById('enabledToggle') as HTMLInputElement;
const apiUrlInput = document.getElementById('apiUrlInput') as HTMLInputElement;
const tokenInput = document.getElementById('tokenInput') as HTMLInputElement;
const tokenStateText = document.getElementById('tokenStateText') as HTMLSpanElement | null;
const clearTokenBtn = document.getElementById('clearTokenBtn') as HTMLButtonElement | null;
const thresholdSelect = document.getElementById('thresholdSelect') as HTMLSelectElement;
const saveBtn = document.getElementById('saveBtn') as HTMLButtonElement;
const flushBtn = document.getElementById('flushBtn') as HTMLButtonElement;
const statusText = document.getElementById('statusText') as HTMLParagraphElement;
const recentList = document.getElementById('recentList') as HTMLUListElement;

function updateMaskedTokenState(token: string): void {
  // Never echo the raw scrobbleToken back into the DOM input field.
  tokenInput.value = '';
  if (token) {
    const tail = token.length >= 4 ? token.slice(-4) : '••••';
    tokenInput.placeholder = `Token stored (ends in ••••${tail}) — enter new token to rotate`;
    if (tokenStateText) tokenStateText.textContent = `Token configured (••••${tail})`;
    if (clearTokenBtn) clearTokenBtn.style.display = 'inline-block';
  } else {
    tokenInput.placeholder = 'at_scr_...';
    if (tokenStateText) tokenStateText.textContent = 'No token saved';
    if (clearTokenBtn) clearTokenBtn.style.display = 'none';
  }
}

function renderRecent(records: RecentScrobbleRecord[]): void {
  recentList.textContent = '';
  if (records.length === 0) {
    const li = document.createElement('li');
    li.className = 'recent-item';
    const span = document.createElement('span');
    span.className = 'recent-meta';
    span.textContent = 'No episodes scrobbled yet.';
    li.appendChild(span);
    recentList.appendChild(li);
    return;
  }

  for (const rec of records) {
    const li = document.createElement('li');
    li.className = 'recent-item';

    const title = document.createElement('span');
    title.className = 'recent-title';
    title.textContent = `${rec.rawTitle} Ep ${rec.episode}`;

    const meta = document.createElement('span');
    meta.className = 'recent-meta';
    meta.textContent = `${rec.provider} • ${rec.status}`;

    li.appendChild(title);
    li.appendChild(meta);
    recentList.appendChild(li);
  }
}

async function initPopup(): Promise<void> {
  const cfg = await loadExtensionConfig(chrome.storage.local);
  enabledToggle.checked = cfg.scrobbleEnabled;
  apiUrlInput.value = cfg.apiBaseUrl || DEFAULT_API_BASE_URL;
  updateMaskedTokenState(cfg.scrobbleToken);
  thresholdSelect.value = String(cfg.thresholdPercent);

  const stored = await chrome.storage.local.get(['recentScrobbles', 'pendingQueue']);
  const recent = Array.isArray(stored.recentScrobbles)
    ? (stored.recentScrobbles as RecentScrobbleRecord[])
    : [];
  const pendingCount = Array.isArray(stored.pendingQueue) ? stored.pendingQueue.length : 0;
  if (pendingCount > 0) {
    statusText.textContent = `${pendingCount} queued event(s) waiting to sync.`;
  }
  renderRecent(recent);
}

saveBtn.addEventListener('click', async () => {
  const rawUrl = apiUrlInput.value.trim() || DEFAULT_API_BASE_URL;
  if (!isAllowedApiOrigin(rawUrl)) {
    statusText.textContent = 'API URL must use HTTPS (or http://localhost / 127.0.0.1).';
    return;
  }

  const normalizedUrl = normalizeApiBaseUrl(rawUrl);
  const parsedOrigin = new URL(normalizedUrl).origin + '/*';
  if (parsedOrigin.startsWith('https://')) {
    const granted = await chrome.permissions.request({ origins: [parsedOrigin] });
    if (!granted) {
      statusText.textContent = 'Host permission was not granted for the API origin.';
      return;
    }
  }

  const enteredToken = tokenInput.value.trim();
  const currentCfg = await loadExtensionConfig(chrome.storage.local);
  const token = enteredToken || currentCfg.scrobbleToken;
  const threshold = Number.parseInt(thresholdSelect.value, 10) || 80;
  await chrome.storage.local.set({
    apiBaseUrl: normalizedUrl,
    scrobbleToken: token,
    scrobbleEnabled: enabledToggle.checked,
    thresholdPercent: threshold,
  });
  updateMaskedTokenState(token);

  if (!token) {
    statusText.textContent = 'Settings saved. Paste a Scrobble Token to connect.';
    return;
  }

  statusText.textContent = 'Testing connection...';
  try {
    const res = await fetchWithTimeout(fetch, `${normalizedUrl}/scrobble/status`, {
      headers: { 'X-Scrobble-Token': token },
    });
    if (res.ok) {
      const data = (await res.json()) as { username?: string };
      statusText.textContent = `Connected as ${data.username ?? 'user'}.`;
    } else {
      statusText.textContent = `Connection failed (HTTP ${res.status}). Check your token.`;
    }
  } catch {
    statusText.textContent = 'Could not reach AniTrack API. Saved locally.';
  }
});

flushBtn.addEventListener('click', async () => {
  statusText.textContent = 'Retrying queued scrobbles...';
  const count = await flushPendingQueue(chrome.storage.local);
  statusText.textContent =
    count > 0 ? `Synced ${count} queued episode(s).` : 'No queued events synced.';
  const stored = await chrome.storage.local.get('recentScrobbles');
  renderRecent(
    Array.isArray(stored.recentScrobbles)
      ? (stored.recentScrobbles as RecentScrobbleRecord[])
      : []
  );
});

clearTokenBtn?.addEventListener('click', async () => {
  await chrome.storage.local.set({ scrobbleToken: '' });
  updateMaskedTokenState('');
  statusText.textContent = 'Stored scrobble token cleared.';
});

void initPopup();
