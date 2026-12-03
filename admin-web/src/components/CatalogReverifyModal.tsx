import { useState, useEffect } from 'react';
import { createPortal } from 'react-dom';
import { useQuery, useMutation, useQueryClient } from '@tanstack/react-query';
import {
  CheckCircle2,
  Database,
  HardDrive,
  Image as ImageIcon,
  Loader2,
  Maximize2,
  Minimize2,
  Play,
  Square,
  Wrench,
  X,
} from 'lucide-react';
import { adminApi } from '@/lib/api';
import { extractErrorMessage } from '@/lib/errorUtils';

interface CatalogReverifyModalProps {
  open: boolean;
  onClose: () => void;
  onOpen?: () => void;
  onToast: (msg: string, type?: 'success' | 'error') => void;
}

export function CatalogReverifyModal({ open, onClose, onOpen, onToast }: CatalogReverifyModalProps) {
  const qc = useQueryClient();
  const [mode, setMode] = useState<'banners_only' | 'full' | 'integrity_only'>('banners_only');
  const [rpm, setRpm] = useState<number>(60);
  const [isMinimized, setIsMinimized] = useState(false);
  const [isDismissed, setIsDismissed] = useState(false);

  // Poll real-time crawler status while modal is open or while crawler is running
  const { data: status, refetch } = useQuery({
    queryKey: ['admin-catalog-reverify-status'],
    queryFn: () => adminApi.getCatalogReverifyStatus(),
    refetchInterval: (query) => (query.state.data?.is_running ? 1500 : (open ? 4000 : false)),
  });

  const isRunning = Boolean(status?.is_running);

  // Reset minimized/dismissed state when user explicitly opens the modal
  useEffect(() => {
    if (open) {
      setIsMinimized(false);
      setIsDismissed(false);
    }
  }, [open]);

  const startMutation = useMutation({
    mutationFn: () => adminApi.startCatalogReverify({ mode, max_rpm: rpm }),
    onSuccess: () => {
      refetch();
      qc.invalidateQueries({ queryKey: ['admin-analytics-overview'] });
      qc.invalidateQueries({ queryKey: ['admin-catalog'] });
      setIsMinimized(true);
      setIsDismissed(false);
      onToast('Catalog crawler started. Minimized to floating dock.', 'success');
    },
    onError: (err: unknown) => {
      onToast(extractErrorMessage(err, 'Could not start the catalog repair job.'), 'error');
    },
  });

  const stopMutation = useMutation({
    mutationFn: () => adminApi.stopCatalogReverify(),
    onSuccess: () => {
      refetch();
      qc.invalidateQueries({ queryKey: ['admin-analytics-overview'] });
      qc.invalidateQueries({ queryKey: ['admin-catalog'] });
      onToast('Crawler received stop signal and will halt cleanly.', 'success');
    },
    onError: (err: unknown) => {
      onToast(extractErrorMessage(err, 'Could not stop the catalog repair job.'), 'error');
    },
  });

  // If closed and not running, or explicitly dismissed, render nothing
  if (!open && !isRunning) return null;
  if (!open && isDismissed) return null;

  // Mode 1: Compact Floating Corner Dock (Non-Blocking, zero backdrop)
  if (isMinimized || (!open && isRunning && !isDismissed)) {
    return createPortal(
      <div className="glass-surface-overlay fixed bottom-5 right-5 z-[80] w-[360px] sm:w-[420px] max-w-[calc(100vw-2.5rem)] rounded-2xl border border-slate-200/90 dark:border-white/10 overflow-hidden animate-slide-up pointer-events-auto">
        {/* Header Bar */}
        <div className="flex items-center justify-between px-3.5 py-2.5 border-b border-slate-100 dark:border-white/5 bg-slate-50/70 dark:bg-white/[0.02]">
          <div className="flex items-center gap-2 min-w-0">
            <div className="flex h-7 w-7 shrink-0 items-center justify-center rounded-lg bg-orange-500/10 text-orange-600 dark:text-orange-400 border border-orange-500/20">
              <Wrench className="h-3.5 w-3.5" />
            </div>
            <div className="min-w-0">
              <div className="flex items-center gap-1.5">
                <span className="text-xs font-bold truncate text-slate-800 dark:text-slate-200">
                  Asset Harvester
                </span>
                {isRunning ? (
                  <span className="inline-flex items-center gap-1 rounded-full bg-emerald-500/15 px-1.5 py-0.5 text-[9px] font-semibold text-emerald-600 dark:text-emerald-400 border border-emerald-500/20">
                    <span className="h-1.5 w-1.5 rounded-full bg-emerald-500 animate-pulse" />
                    Running
                  </span>
                ) : (
                  <span className="text-[10px] text-slate-400 font-medium">Completed</span>
                )}
              </div>
            </div>
          </div>

          {/* Action Controls */}
          <div className="flex items-center gap-1 shrink-0">
            <button
              type="button"
              onClick={() => {
                setIsMinimized(false);
                onOpen?.();
              }}
              title="Expand to Full View"
              className="p-1.5 rounded-lg text-slate-400 hover:text-slate-700 dark:hover:text-slate-200 hover:bg-slate-100 dark:hover:bg-slate-800 transition cursor-pointer"
            >
              <Maximize2 className="h-3.5 w-3.5" />
            </button>
            {isRunning && (
              <button
                type="button"
                onClick={() => stopMutation.mutate()}
                disabled={stopMutation.isPending}
                title="Stop Crawler"
                className="p-1.5 rounded-lg text-rose-500 hover:text-rose-600 hover:bg-rose-50 dark:hover:bg-rose-950/40 transition cursor-pointer"
              >
                {stopMutation.isPending ? <Loader2 className="h-3.5 w-3.5 animate-spin" /> : <Square className="h-3.5 w-3.5" />}
              </button>
            )}
            <button
              type="button"
              onClick={() => {
                setIsDismissed(true);
                onClose();
              }}
              title="Dismiss Floating Dock"
              className="p-1.5 rounded-lg text-slate-400 hover:text-slate-700 dark:hover:text-slate-200 hover:bg-slate-100 dark:hover:bg-slate-800 transition cursor-pointer"
            >
              <X className="h-3.5 w-3.5" />
            </button>
          </div>
        </div>

        {/* Dock Telemetry Content */}
        <div className="p-3.5 space-y-2.5">
          <div className="flex items-center justify-between text-xs gap-2">
            <span className="text-[11px] font-medium text-slate-600 dark:text-slate-300 truncate">
              {status?.current_anime_title
                ? `Scanning: ${status.current_anime_title}`
                : isRunning
                ? 'Processing catalog...'
                : 'Audit Completed'}
            </span>
            <span className="font-mono text-xs font-bold text-orange-600 dark:text-orange-400 shrink-0">
              {status?.percent_complete ?? 0}%
            </span>
          </div>

          {/* Progress Bar */}
          <div className="w-full bg-slate-200 dark:bg-slate-800 rounded-full h-1.5 overflow-hidden">
            <div
              className="bg-orange-500 h-1.5 rounded-full transition-all duration-500"
              style={{ width: `${Math.min(100, Math.max(0, status?.percent_complete ?? 0))}%` }}
            />
          </div>

          {/* Metrics Tiles */}
          <div className="grid grid-cols-4 gap-1.5 text-center pt-0.5">
            <div className="rounded-lg bg-slate-50 dark:bg-white/[0.02] p-1.5 border border-slate-100 dark:border-white/5">
              <div className="text-[9px] text-slate-400">Scanned</div>
              <div className="text-xs font-bold text-slate-700 dark:text-slate-200">
                {status?.scanned_count ?? 0}/{status?.total_candidates ?? 0}
              </div>
            </div>
            <div className="rounded-lg bg-slate-50 dark:bg-white/[0.02] p-1.5 border border-slate-100 dark:border-white/5">
              <div className="text-[9px] text-slate-400">Banners</div>
              <div className="text-xs font-bold text-emerald-600 dark:text-emerald-400">
                {status?.banners_recovered ?? 0}
              </div>
            </div>
            <div className="rounded-lg bg-slate-50 dark:bg-white/[0.02] p-1.5 border border-slate-100 dark:border-white/5">
              <div className="text-[9px] text-slate-400">Healed</div>
              <div className="text-xs font-bold text-sky-600 dark:text-sky-400">
                {status?.healed_count ?? 0}
              </div>
            </div>
            <div className="rounded-lg bg-slate-50 dark:bg-white/[0.02] p-1.5 border border-slate-100 dark:border-white/5">
              <div className="text-[9px] text-slate-400">Corrupted</div>
              <div className="text-xs font-bold text-amber-600 dark:text-amber-400">
                {status?.corrupted_files_fixed ?? 0}
              </div>
            </div>
          </div>
        </div>
      </div>,
      document.body
    );
  }

  // Mode 2: Full Expanded Modal Dialog (with non-blocking backdrop click to minimize)
  return createPortal(
    <div
      onClick={(e) => {
        if (e.target === e.currentTarget) {
          if (isRunning) {
            setIsMinimized(true);
          } else {
            onClose();
          }
        }
      }}
      className="fixed inset-0 z-[110] flex items-center justify-center bg-slate-950/40 backdrop-blur-[2px] p-4 overflow-y-auto"
    >
      <div className="glass-surface-overlay relative w-full max-w-2xl rounded-2xl border border-slate-200 dark:border-white/10 overflow-hidden animate-scale-in my-8">
        {/* Header */}
        <div className="flex items-center justify-between px-6 py-4 border-b border-slate-100 dark:border-white/5 bg-slate-50/50 dark:bg-white/[0.02]">
          <div className="flex items-center gap-3">
            <div className="flex h-10 w-10 items-center justify-center rounded-xl bg-orange-500/10 text-orange-600 dark:text-orange-400 border border-orange-500/20">
              <Wrench className="h-5 w-5" />
            </div>
            <div>
              <div className="flex items-center gap-2">
                <h3 className="text-base font-bold text-slate-900 dark:text-slate-100">
                  Catalog Re-Verification &amp; Asset Harvester
                </h3>
                {isRunning && (
                  <span className="inline-flex items-center gap-1 rounded-full bg-emerald-500/15 px-2 py-0.5 text-[10px] font-semibold text-emerald-600 dark:text-emerald-400 border border-emerald-500/20">
                    <span className="h-1.5 w-1.5 rounded-full bg-emerald-500 animate-pulse" />
                    Running
                  </span>
                )}
              </div>
              <p className="text-xs text-slate-500 dark:text-slate-400">
                Audits physical file integrity, recovers missing banners, and heals uncached catalog data.
              </p>
            </div>
          </div>
          <div className="flex items-center gap-1">
            <button
              type="button"
              onClick={() => setIsMinimized(true)}
              title="Minimize to Corner Dock"
              className="rounded-lg p-2 text-slate-400 hover:bg-slate-100 dark:hover:bg-slate-800 hover:text-slate-700 dark:hover:text-slate-200 transition cursor-pointer"
            >
              <Minimize2 className="h-4 w-4" />
            </button>
            <button
              type="button"
              onClick={onClose}
              title="Close"
              className="rounded-lg p-2 text-slate-400 hover:bg-slate-100 dark:hover:bg-slate-800 hover:text-slate-700 dark:hover:text-slate-200 transition cursor-pointer"
            >
              <X className="h-5 w-5" />
            </button>
          </div>
        </div>

        {/* Content Body */}
        <div className="p-6 space-y-6 max-h-[75vh] overflow-y-auto">
          {/* Live Progress Card (if running or completed) */}
          {(isRunning || (status && status.scanned_count > 0)) && (
            <div className="rounded-xl border border-orange-500/20 bg-orange-500/5 p-4 space-y-3">
              <div className="flex items-center justify-between">
                <div>
                  <span className="text-xs font-bold uppercase tracking-wider text-orange-700 dark:text-orange-400">
                    Active Crawler Telemetry
                  </span>
                  <div className="text-sm font-semibold text-slate-900 dark:text-slate-100 mt-0.5">
                    {status?.current_anime_title
                      ? `Scanning: ${status.current_anime_title}`
                      : isRunning
                      ? 'Analyzing catalog candidates...'
                      : 'Audit Completed'}
                  </div>
                </div>
                <div className="text-right">
                  <span className="text-lg font-extrabold text-orange-600 dark:text-orange-400">
                    {status?.percent_complete ?? 0}%
                  </span>
                  <div className="text-[11px] text-slate-500">
                    {status?.scanned_count ?? 0} of {status?.total_candidates ?? 0} titles
                  </div>
                </div>
              </div>

              {/* Progress Bar */}
              <div className="w-full bg-slate-200 dark:bg-slate-800 rounded-full h-2 overflow-hidden">
                <div
                  className="bg-orange-500 h-2 rounded-full transition-all duration-500"
                  style={{ width: `${Math.min(100, Math.max(0, status?.percent_complete ?? 0))}%` }}
                />
              </div>

              {/* Telemetry Counter Tiles */}
              <div className="grid grid-cols-2 sm:grid-cols-4 gap-2 pt-2">
                <div className="rounded-lg bg-white dark:bg-slate-900/80 p-2.5 border border-slate-200/80 dark:border-white/5">
                  <span className="text-[10px] text-slate-400 font-medium">Banners Recovered</span>
                  <div className="text-base font-bold text-emerald-600 dark:text-emerald-400 mt-0.5">
                    {status?.banners_recovered ?? 0}
                  </div>
                </div>

                <div className="rounded-lg bg-white dark:bg-slate-900/80 p-2.5 border border-slate-200/80 dark:border-white/5">
                  <span className="text-[10px] text-slate-400 font-medium">Titles Healed</span>
                  <div className="text-base font-bold text-slate-800 dark:text-slate-200 mt-0.5">
                    {status?.healed_count ?? 0}
                  </div>
                </div>

                <div className="rounded-lg bg-white dark:bg-slate-900/80 p-2.5 border border-slate-200/80 dark:border-white/5">
                  <span className="text-[10px] text-slate-400 font-medium">Corrupted Repaired</span>
                  <div className="text-base font-bold text-amber-600 dark:text-amber-400 mt-0.5">
                    {status?.corrupted_files_fixed ?? 0}
                  </div>
                </div>

                <div className="rounded-lg bg-white dark:bg-slate-900/80 p-2.5 border border-slate-200/80 dark:border-white/5">
                  <span className="text-[10px] text-slate-400 font-medium">Stills &amp; Episodes</span>
                  <div className="text-base font-bold text-sky-600 dark:text-sky-400 mt-0.5">
                    {(status?.stills_healed ?? 0) + (status?.episodes_healed ?? 0)}
                  </div>
                </div>
              </div>
            </div>
          )}

          {/* Crawler Mode Selector */}
          <div className="space-y-2">
            <label className="text-xs font-bold uppercase tracking-wider text-slate-500 dark:text-slate-400">
              Select Crawler Mode
            </label>
            <div className="grid grid-cols-1 sm:grid-cols-3 gap-2.5">
              {[
                {
                  id: 'banners_only' as const,
                  label: 'Recover Missing Banners',
                  desc: 'Queries Kitsu & Jikan fallback for the 388 titles currently lacking a landscape banner.',
                  icon: ImageIcon,
                },
                {
                  id: 'full' as const,
                  label: 'Full Deep Enrichment',
                  desc: 'Audits disk integrity and heals uncached banners, episodes, stills, trailers & staff.',
                  icon: Database,
                },
                {
                  id: 'integrity_only' as const,
                  label: 'Disk File Integrity',
                  desc: 'Verifies that existing local cover and banner files actually exist and are non-empty.',
                  icon: HardDrive,
                },
              ].map(({ id, label, desc, icon: Icon }) => (
                <button
                  key={id}
                  type="button"
                  disabled={isRunning}
                  onClick={() => setMode(id)}
                  className={`flex flex-col text-left p-3 rounded-xl border transition ${
                    mode === id
                      ? 'border-orange-500 bg-orange-500/10 text-orange-700 dark:text-orange-300 font-semibold shadow-xs'
                      : 'border-slate-200 dark:border-white/10 hover:border-slate-300 dark:hover:border-white/20 text-slate-700 dark:text-slate-300'
                  } ${isRunning ? 'opacity-50 cursor-not-allowed' : 'cursor-pointer'}`}
                >
                  <div className="flex items-center gap-2 mb-1">
                    <Icon className="h-4 w-4 shrink-0 text-orange-500" />
                    <span className="text-xs font-bold">{label}</span>
                  </div>
                  <p className="text-[11px] text-slate-500 dark:text-slate-400 leading-relaxed font-normal">
                    {desc}
                  </p>
                </button>
              ))}
            </div>
          </div>

          {/* RPM Rate Limiter Selector */}
          <div className="space-y-2">
            <div className="flex items-center justify-between">
              <label className="text-xs font-bold uppercase tracking-wider text-slate-500 dark:text-slate-400">
                Rate-Limit Speed &amp; Throttling
              </label>
              <span className="font-mono text-xs text-orange-600 dark:text-orange-400 font-bold">
                {rpm} RPM ({Math.round((60 / rpm) * 10) / 10}s delay)
              </span>
            </div>
            <div className="grid grid-cols-3 gap-2">
              {[
                { label: 'Safe', rpmVal: 45, desc: 'Ultra-conservative • Zero 429 risk' },
                { label: 'Balanced', rpmVal: 60, desc: 'Recommended • 1.0 req/sec' },
                { label: 'Fast', rpmVal: 84, desc: 'High speed • Max AniList threshold' },
              ].map(({ label, rpmVal, desc }) => (
                <button
                  key={rpmVal}
                  type="button"
                  disabled={isRunning}
                  onClick={() => setRpm(rpmVal)}
                  className={`p-2.5 rounded-lg border text-left transition ${
                    rpm === rpmVal
                      ? 'border-orange-500 bg-orange-500/10 text-orange-700 dark:text-orange-300 font-semibold'
                      : 'border-slate-200 dark:border-white/10 hover:border-slate-300 dark:hover:border-white/20'
                  } ${isRunning ? 'opacity-50 cursor-not-allowed' : 'cursor-pointer'}`}
                >
                  <div className="text-xs font-bold">{label} ({rpmVal} RPM)</div>
                  <div className="text-[10px] text-slate-500 dark:text-slate-400 mt-0.5">{desc}</div>
                </button>
              ))}
            </div>
          </div>
        </div>

        {/* Footer Actions */}
        <div className="flex items-center justify-between border-t border-slate-100 dark:border-white/5 bg-slate-50/50 dark:bg-white/[0.02] px-6 py-4">
          <span className="text-xs text-slate-500">
            {isRunning ? 'Crawler is actively operating in the background.' : 'Ready to start audit.'}
          </span>
          <div className="flex items-center gap-2">
            {isRunning ? (
              <>
                <button
                  type="button"
                  onClick={() => stopMutation.mutate()}
                  disabled={stopMutation.isPending}
                  className="inline-flex items-center gap-1.5 rounded-lg border border-rose-300 dark:border-rose-700 bg-rose-50 dark:bg-rose-950/40 text-rose-600 dark:text-rose-400 px-4 py-2 text-xs font-bold hover:bg-rose-100 transition cursor-pointer"
                >
                  {stopMutation.isPending ? <Loader2 className="h-4 w-4 animate-spin" /> : <Square className="h-4 w-4" />}
                  Stop Crawler
                </button>
                <button
                  type="button"
                  onClick={() => setIsMinimized(true)}
                  className="inline-flex items-center gap-1.5 rounded-lg bg-orange-600 hover:bg-orange-500 text-white px-4 py-2 text-xs font-bold shadow-sm transition cursor-pointer"
                >
                  <Minimize2 className="h-3.5 w-3.5" />
                  Minimize to Dock
                </button>
              </>
            ) : (
              <button
                type="button"
                onClick={() => startMutation.mutate()}
                disabled={startMutation.isPending}
                className="inline-flex items-center gap-1.5 rounded-lg bg-orange-600 hover:bg-orange-500 text-white px-4 py-2 text-xs font-bold shadow-sm transition cursor-pointer"
              >
                {startMutation.isPending ? <Loader2 className="h-4 w-4 animate-spin" /> : <Play className="h-4 w-4" />}
                Start Re-Verification
              </button>
            )}
            <button
              type="button"
              onClick={onClose}
              className="rounded-lg border border-slate-200 dark:border-white/10 px-4 py-2 text-xs font-medium text-slate-700 dark:text-slate-300 hover:bg-slate-100 dark:hover:bg-slate-800 transition cursor-pointer"
            >
              Close
            </button>
          </div>
        </div>
      </div>
    </div>,
    document.body
  );
}
