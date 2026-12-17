import React, { useEffect, useState } from 'react';
import { useMutation, useQuery, useQueryClient } from '@tanstack/react-query';
import {
  IconAlertTriangle,
  IconCheckCircle,
  IconKey,
  IconRefresh,
  IconShield,
  IconTrash,
} from './MinimalistIcons';
import { gifProviderApi, GifProviderUpdatePayload } from '../lib/api';

interface Props {
  onToast: (msg: string, tone?: 'ok' | 'err') => void;
  canWrite: boolean;
}

function sourceBadge(source: 'admin' | 'env' | 'none') {
  if (source === 'admin') {
    return (
      <span className="inline-flex items-center rounded-md bg-emerald-500/15 px-2 py-0.5 text-[10px] font-semibold text-emerald-700 dark:text-emerald-300">
        Encrypted in DB
      </span>
    );
  }
  if (source === 'env') {
    return (
      <span className="inline-flex items-center rounded-md bg-sky-500/15 px-2 py-0.5 text-[10px] font-semibold text-sky-700 dark:text-sky-300">
        Loaded from .env
      </span>
    );
  }
  return (
    <span className="inline-flex items-center rounded-md bg-slate-200/70 dark:bg-white/10 px-2 py-0.5 text-[10px] font-semibold text-slate-600 dark:text-slate-300">
      Not configured
    </span>
  );
}

export const GifProviderConfigPanel: React.FC<Props> = ({ onToast, canWrite }) => {
  const queryClient = useQueryClient();
  const [provider, setProvider] = useState<'klipy' | 'giphy'>('klipy');
  const [klipyKeyInput, setKlipyKeyInput] = useState('');
  const [giphyKeyInput, setGiphyKeyInput] = useState('');
  const [testingProvider, setTestingProvider] = useState<'klipy' | 'giphy' | null>(null);

  const { data, isLoading, isError } = useQuery({
    queryKey: ['admin-gif-provider'],
    queryFn: gifProviderApi.get,
  });

  useEffect(() => {
    if (data?.provider) {
      setProvider(data.provider);
    }
  }, [data?.provider]);

  const updateMutation = useMutation({
    mutationFn: (payload: GifProviderUpdatePayload) => gifProviderApi.update(payload),
    onSuccess: (updated) => {
      queryClient.setQueryData(['admin-gif-provider'], updated);
      setKlipyKeyInput('');
      setGiphyKeyInput('');
      onToast(`Saved GIF provider settings (active: ${updated.provider.toUpperCase()}).`, 'ok');
    },
    onError: () => {
      onToast('Failed to save GIF provider settings.', 'err');
    },
  });

  const handleSave = (e: React.FormEvent) => {
    e.preventDefault();
    if (!canWrite) return;
    const payload: GifProviderUpdatePayload = { provider };
    if (klipyKeyInput.trim()) payload.klipy_api_key = klipyKeyInput.trim();
    if (giphyKeyInput.trim()) payload.giphy_api_key = giphyKeyInput.trim();
    updateMutation.mutate(payload);
  };

  const handleClear = (target: 'klipy' | 'giphy') => {
    if (!canWrite) return;
    updateMutation.mutate(
      target === 'klipy' ? { clear_klipy_key: true } : { clear_giphy_key: true }
    );
  };

  const handleTest = async (target: 'klipy' | 'giphy') => {
    if (!canWrite) return;
    setTestingProvider(target);
    try {
      const candidate = (target === 'klipy' ? klipyKeyInput : giphyKeyInput).trim();
      const res = await gifProviderApi.test({
        provider: target,
        api_key: candidate || undefined,
      });
      if (res.ok) {
        onToast(res.message, 'ok');
      } else {
        onToast(res.message, 'err');
      }
    } catch {
      onToast(`Unable to probe ${target.toUpperCase()} connection.`, 'err');
    } finally {
      setTestingProvider(null);
    }
  };

  return (
    <div className="rounded-xl border border-slate-200 dark:border-white/10 bg-white dark:bg-[#141b29] p-5 space-y-5 shadow-xs">
      <div className="flex flex-wrap items-start justify-between gap-3">
        <div>
          <h3 className="text-sm font-semibold flex items-center gap-2 text-slate-900 dark:text-slate-100">
            <IconKey className="h-4 w-4 text-orange-500" />
            GIF Search Provider &amp; Encrypted API Keys
          </h3>
          <p className="text-[11px] text-slate-500 dark:text-slate-400 mt-0.5">
            Keys are encrypted at rest with AES-256-GCM and decrypted strictly server-side by the{' '}
            <code className="font-mono">/api/v1/community/gifs</code> proxy. Never sent to client apps.
          </p>
        </div>
        {data && (
          <div className="inline-flex items-center gap-1.5 rounded-full px-2.5 py-1 text-[11px] font-semibold border border-slate-200 dark:border-white/10 bg-slate-50 dark:bg-white/[0.03]">
            {data.active_ready ? (
              <>
                <IconCheckCircle className="h-3.5 w-3.5 text-emerald-500" />
                <span className="text-emerald-700 dark:text-emerald-300">
                  {data.provider.toUpperCase()} Ready
                </span>
              </>
            ) : (
              <>
                <IconAlertTriangle className="h-3.5 w-3.5 text-amber-500" />
                <span className="text-amber-700 dark:text-amber-300">Key Required</span>
              </>
            )}
          </div>
        )}
      </div>

      {isLoading ? (
        <div className="text-xs text-slate-500 dark:text-slate-400 py-4">
          Loading GIF provider status...
        </div>
      ) : isError ? (
        <div className="rounded-lg border border-red-500/30 bg-red-500/10 px-3 py-2.5 text-xs text-red-700 dark:text-red-300">
          Could not load GIF provider settings. Verify your admin permissions.
        </div>
      ) : (
        <form onSubmit={handleSave} className="space-y-4">
          <div className="rounded-lg border border-slate-200/80 dark:border-white/10 bg-slate-50/60 dark:bg-white/[0.02] p-3 flex items-start gap-2.5 text-[11px] text-slate-600 dark:text-slate-300">
            <IconShield className="h-4 w-4 text-orange-500 shrink-0 mt-0.5" />
            <span>
              Write-only storage: saved keys are never returned to the browser. Always serve Admin Web over
              HTTPS in production and configure a strong <code className="font-mono">SECRET_KEY</code> in{' '}
              <code className="font-mono">.env</code>.
            </span>
          </div>

          <div className="grid grid-cols-1 sm:grid-cols-2 gap-3">
            <label className="block space-y-1">
              <span className="text-xs font-semibold text-slate-700 dark:text-slate-300">
                Active Provider
              </span>
              <select
                value={provider}
                disabled={!canWrite}
                onChange={(e) => setProvider(e.target.value === 'giphy' ? 'giphy' : 'klipy')}
                className="w-full rounded-xl border border-slate-200 dark:border-white/10 bg-slate-50 dark:bg-white/[0.03] px-3 py-2 text-xs text-slate-900 dark:text-slate-100 outline-none focus:border-orange-500 disabled:opacity-60"
              >
                <option value="klipy">KLIPY (Recommended · Free Production)</option>
                <option value="giphy">GIPHY (Optional Fallback)</option>
              </select>
            </label>
            <div className="flex flex-col justify-end text-[11px] text-slate-500 dark:text-slate-400">
              {data?.updated_at
                ? `Last updated ${new Date(data.updated_at).toLocaleString()} by ${data.updated_by ?? 'admin'}.`
                : 'No Admin DB override saved yet; falls back to backend .env keys if present.'}
            </div>
          </div>

          {/* KLIPY Key */}
          <div className="rounded-xl border border-slate-200 dark:border-white/10 p-4 space-y-2.5">
            <div className="flex flex-wrap items-center justify-between gap-2">
              <div className="flex items-center gap-2">
                <span className="text-xs font-semibold text-slate-900 dark:text-slate-100">
                  KLIPY API Key
                </span>
                {sourceBadge(data?.klipy_source ?? 'none')}
              </div>
              {data?.klipy_key_masked && (
                <code className="text-[11px] font-mono text-slate-500 dark:text-slate-400">
                  {data.klipy_key_masked}
                </code>
              )}
            </div>
            <div className="flex flex-wrap gap-2">
              <input
                type="password"
                aria-label="KLIPY API key"
                autoComplete="off"
                disabled={!canWrite}
                value={klipyKeyInput}
                onChange={(e) => setKlipyKeyInput(e.target.value)}
                placeholder={
                  data?.has_klipy_key
                    ? 'Enter new KLIPY key to replace...'
                    : 'Paste KLIPY API key...'
                }
                className="flex-1 min-w-[200px] rounded-xl border border-slate-200 dark:border-white/10 bg-slate-50 dark:bg-white/[0.03] px-3 py-2 text-xs text-slate-900 dark:text-slate-100 outline-none focus:border-orange-500 disabled:opacity-60"
              />
              <button
                type="button"
                disabled={!canWrite || testingProvider !== null}
                onClick={() => handleTest('klipy')}
                className="inline-flex items-center gap-1.5 rounded-xl border border-slate-200 dark:border-white/10 px-3 py-2 text-xs font-semibold text-slate-700 dark:text-slate-200 hover:bg-slate-100 dark:hover:bg-white/5 disabled:opacity-50"
              >
                <IconRefresh className={`h-3.5 w-3.5 ${testingProvider === 'klipy' ? 'animate-spin' : ''}`} />
                Test
              </button>
              {data?.klipy_source === 'admin' && (
                <button
                  type="button"
                  disabled={!canWrite || updateMutation.isPending}
                  onClick={() => handleClear('klipy')}
                  className="inline-flex items-center gap-1.5 rounded-xl border border-red-500/30 bg-red-500/10 px-3 py-2 text-xs font-semibold text-red-700 dark:text-red-300 hover:bg-red-500/20 disabled:opacity-50"
                >
                  <IconTrash className="h-3.5 w-3.5" />
                  Clear
                </button>
              )}
            </div>
          </div>

          {/* GIPHY Key */}
          <div className="rounded-xl border border-slate-200 dark:border-white/10 p-4 space-y-2.5">
            <div className="flex flex-wrap items-center justify-between gap-2">
              <div className="flex items-center gap-2">
                <span className="text-xs font-semibold text-slate-900 dark:text-slate-100">
                  GIPHY API Key (Optional)
                </span>
                {sourceBadge(data?.giphy_source ?? 'none')}
              </div>
              {data?.giphy_key_masked && (
                <code className="text-[11px] font-mono text-slate-500 dark:text-slate-400">
                  {data.giphy_key_masked}
                </code>
              )}
            </div>
            <div className="flex flex-wrap gap-2">
              <input
                type="password"
                aria-label="GIPHY API key"
                autoComplete="off"
                disabled={!canWrite}
                value={giphyKeyInput}
                onChange={(e) => setGiphyKeyInput(e.target.value)}
                placeholder={
                  data?.has_giphy_key
                    ? 'Enter new GIPHY key to replace...'
                    : 'Paste GIPHY API key...'
                }
                className="flex-1 min-w-[200px] rounded-xl border border-slate-200 dark:border-white/10 bg-slate-50 dark:bg-white/[0.03] px-3 py-2 text-xs text-slate-900 dark:text-slate-100 outline-none focus:border-orange-500 disabled:opacity-60"
              />
              <button
                type="button"
                disabled={!canWrite || testingProvider !== null}
                onClick={() => handleTest('giphy')}
                className="inline-flex items-center gap-1.5 rounded-xl border border-slate-200 dark:border-white/10 px-3 py-2 text-xs font-semibold text-slate-700 dark:text-slate-200 hover:bg-slate-100 dark:hover:bg-white/5 disabled:opacity-50"
              >
                <IconRefresh className={`h-3.5 w-3.5 ${testingProvider === 'giphy' ? 'animate-spin' : ''}`} />
                Test
              </button>
              {data?.giphy_source === 'admin' && (
                <button
                  type="button"
                  disabled={!canWrite || updateMutation.isPending}
                  onClick={() => handleClear('giphy')}
                  className="inline-flex items-center gap-1.5 rounded-xl border border-red-500/30 bg-red-500/10 px-3 py-2 text-xs font-semibold text-red-700 dark:text-red-300 hover:bg-red-500/20 disabled:opacity-50"
                >
                  <IconTrash className="h-3.5 w-3.5" />
                  Clear
                </button>
              )}
            </div>
          </div>

          <div className="flex justify-end">
            <button
              type="submit"
              disabled={!canWrite || updateMutation.isPending}
              className="inline-flex items-center gap-2 rounded-xl bg-orange-500 hover:bg-orange-600 px-4 py-2 text-xs font-semibold text-white transition disabled:opacity-50"
            >
              {updateMutation.isPending ? 'Saving...' : 'Save GIF Settings'}
            </button>
          </div>
        </form>
      )}
    </div>
  );
};
