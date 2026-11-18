import React, { useEffect, useState } from 'react';
import { connectionStatus } from '../lib/connectionStatus';
import { IconWifiOff, IconRefresh, IconX } from './MinimalistIcons';

export const ServerOfflineBanner: React.FC = () => {
  const [offline, setOffline] = useState(false);
  const [message, setMessage] = useState('');
  const [checking, setChecking] = useState(false);
  const [dismissed, setDismissed] = useState(false);

  useEffect(() => {
    return connectionStatus.subscribe((isOff, msg) => {
      setOffline(isOff);
      setMessage(msg || 'AniTrack backend service is unresponsive or experiencing high latency.');
      if (!isOff) setDismissed(false);
    });
  }, []);

  const handleRetry = async () => {
    setChecking(true);
    const recovered = await connectionStatus.checkHealth();
    setChecking(false);
    if (recovered) {
      setDismissed(false);
    }
  };

  if (!offline || dismissed) return null;

  return (
    <div className="bg-rose-600 text-white px-4 py-2 text-xs shadow-md flex items-center justify-between gap-3 sticky top-0 z-50">
      <div className="flex items-center gap-2.5 min-w-0">
        <div className="h-6 w-6 rounded-md bg-white/20 flex items-center justify-center shrink-0">
          <IconWifiOff size={14} className="text-white" />
        </div>
        <div className="truncate">
          <span className="font-bold tracking-tight">Backend Service Interrupted:</span>{' '}
          <span className="opacity-90">{message}</span>
        </div>
      </div>

      <div className="flex items-center gap-2 shrink-0">
        <button
          type="button"
          onClick={handleRetry}
          disabled={checking}
          className="inline-flex items-center gap-1 rounded-md bg-white text-rose-700 hover:bg-rose-50 px-2.5 py-1 text-[11px] font-semibold transition disabled:opacity-50"
        >
          <IconRefresh size={12} className={checking ? 'animate-spin' : ''} />
          <span>{checking ? 'Checking...' : 'Reconnect'}</span>
        </button>

        <button
          type="button"
          onClick={() => setDismissed(true)}
          className="p-1 rounded-md hover:bg-white/20 text-white/80 hover:text-white transition"
          aria-label="Dismiss banner"
        >
          <IconX size={14} />
        </button>
      </div>
    </div>
  );
};
