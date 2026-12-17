import { useEffect, useId, useRef, useState } from 'react';
import { createPortal } from 'react-dom';
import { useMutation, useQuery, useQueryClient } from '@tanstack/react-query';
import {
  IconActivity,
  IconAlertTriangle,
  IconCheckCircle,
  IconChevronDown,
  IconChevronUp,
  IconDatabase,
  IconHardDrive,
  IconImage,
  IconInfo,
  IconLayers,
  IconLoader,
  IconMaximize,
  IconMinimize,
  IconPlay,
  IconRefresh,
  IconShieldCheck,
  IconSquare,
  IconWrench,
  IconX,
} from './MinimalistIcons';
import { adminApi } from '@/lib/api';
import { extractErrorMessage } from '@/lib/errorUtils';
import { useDocumentVisible } from '@/context/TabVisibilityContext';
import type { CatalogIntegrityMode, SourceRateLimitTelemetry } from '@/types/admin';

interface CatalogReverifyModalProps {
  open: boolean;
  onClose: () => void;
  onOpen?: () => void;
  onToast: (msg: string, type?: 'success' | 'error') => void;
}

const MODE_OPTIONS: Array<{
  id: CatalogIntegrityMode;
  label: string;
  desc: string;
  bestWhen: string;
  badge: string;
  actionLabel: string;
  footerHint: string;
  icon: typeof IconDatabase;
}> = [
  {
    id: 'verify_only',
    label: 'Check Only',
    desc: 'Scans your database and local image files to mark what is healthy or missing. Downloads nothing.',
    bestWhen: 'Checking health first before repairing.',
    badge: 'Offline · 0 API',
    actionLabel: 'Check Catalog (No Downloads)',
    footerHint: 'Safe offline scan — no external API calls will be made.',
    icon: IconShieldCheck,
  },
  {
    id: 'repair_storage',
    label: 'Fix Broken Images',
    desc: 'Re-downloads missing, empty, or uncached cover, banner, episode still, and character images.',
    bestWhen: 'Posters or banners look blank or broken.',
    badge: 'Images Only',
    actionLabel: 'Repair Broken Images',
    footerHint: 'Only missing or broken image files will be re-downloaded.',
    icon: IconHardDrive,
  },
  {
    id: 'heal_missing',
    label: 'Fix Missing & Broken',
    desc: 'Resumes unchecked, partial, needs-repair, or failed anime and downloads only what is missing.',
    bestWhen: 'Recommended daily repair (skips healthy titles).',
    badge: 'Recommended',
    actionLabel: 'Fix Missing Info & Images',
    footerHint: 'Resumes incomplete titles and skips already-healthy anime.',
    icon: IconRefresh,
  },
  {
    id: 'full',
    label: 'Full Re-Check & Repair',
    desc: 'Forces a fresh check on every active anime (including healthy ones) and repairs any gaps found.',
    bestWhen: 'After major catalog changes or big imports.',
    badge: 'All Titles',
    actionLabel: 'Force Full Re-Check & Repair',
    footerHint: 'Scans all active anime, including healthy ones and paused retries.',
    icon: IconDatabase,
  },
  {
    id: 'banners_only',
    label: 'Find Missing Banners',
    desc: 'Targets only anime without a wide landscape banner and tries artwork fallbacks from Kitsu and Jikan.',
    bestWhen: 'Hero cards or detail headers lack wide art.',
    badge: 'Artwork APIs',
    actionLabel: 'Find Missing Banners',
    footerHint: 'Checks only anime that currently have no landscape banner.',
    icon: IconImage,
  },
  {
    id: 'integrity_only',
    label: 'Fix Watch Order & Manga',
    desc: 'Repairs older franchise links, missing source type, and "Where Anime Left Off" manga chapters.',
    bestWhen: 'Timelines or manga bridge sections are blank.',
    badge: 'Links & Data',
    actionLabel: 'Fix Watch Order & Manga Links',
    footerHint: 'Updates legacy relation links, continuation notes, and broken files.',
    icon: IconLayers,
  },
];

const RPM_PRESETS = [
  { label: 'Gentle', rpmVal: 30, desc: '0.5 req/s · Safest for APIs' },
  { label: 'Safe', rpmVal: 45, desc: '0.75 req/s · Recommended' },
  { label: 'Standard', rpmVal: 60, desc: '1.0 req/s · Balanced speed' },
  { label: 'Fast', rpmVal: 84, desc: '1.4 req/s · Highest limit' },
];

function formatCircuitStatus(circuitState: string): { label: string; className: string } {
  switch (circuitState) {
    case 'OPEN':
      return {
        label: 'Rate-Limited',
        className: 'bg-rose-500/15 text-rose-600 dark:text-rose-400 border-rose-500/20',
      };
    case 'HALF_OPEN':
      return {
        label: 'Recovering',
        className: 'bg-amber-500/15 text-amber-600 dark:text-amber-400 border-amber-500/20',
      };
    default:
      return {
        label: 'Online',
        className: 'bg-emerald-500/15 text-emerald-600 dark:text-emerald-400 border-emerald-500/20',
      };
  }
}

const LIMIT_PRESETS: Array<{ label: string; value: number | null }> = [
  { label: '50 titles', value: 50 },
  { label: '250 titles', value: 250 },
  { label: 'All eligible', value: null },
];

function formatSourceLabel(name: string): string {
  switch (name) {
    case 'anilist':
      return 'AniList';
    case 'kitsu':
      return 'Kitsu';
    case 'jikan':
      return 'Jikan / MAL';
    case 'imdb':
      return 'IMDb / OMDb';
    case 'mangaupdates':
      return 'MangaUpdates';
    case 'media_cdn':
      return 'Media CDN';
    default:
      return name;
  }
}

export function CatalogReverifyModal({ open, onClose, onOpen, onToast }: CatalogReverifyModalProps) {
  const qc = useQueryClient();
  const isDocVisible = useDocumentVisible();
  const dialogRef = useRef<HTMLDialogElement | null>(null);
  const surfaceRef = useRef<HTMLDivElement | null>(null);
  const pressedOutsideRef = useRef(false);
  const titleId = useId();

  const [mode, setMode] = useState<CatalogIntegrityMode>('verify_only');
  const [rpm, setRpm] = useState<number>(45);
  const [batchLimit, setBatchLimit] = useState<number | null>(50);
  const [isMinimized, setIsMinimized] = useState(false);
  const [isDismissed, setIsDismissed] = useState(false);
  const [showApiDetails, setShowApiDetails] = useState(false);
  const [stopRequestedLocal, setStopRequestedLocal] = useState(false);
  const [stopErrorNotice, setStopErrorNotice] = useState<string | null>(null);

  const { data: status, refetch } = useQuery({
    queryKey: ['admin-catalog-integrity-status'],
    queryFn: () => adminApi.getCatalogIntegrityStatus(),
    refetchInterval: (query) => (open && isDocVisible ? (query.state.data?.is_running ? 1000 : 4000) : false),
  });

  const isRunning = Boolean(status?.is_running);
  const isStopping = isRunning && (Boolean(status?.stop_requested) || stopRequestedLocal);

  useEffect(() => {
    if (!isRunning) {
      setStopRequestedLocal(false);
    }
  }, [isRunning]);

  const { data: summary, refetch: refetchSummary } = useQuery({
    queryKey: ['admin-catalog-integrity-summary'],
    queryFn: () => adminApi.getCatalogIntegritySummary(),
    enabled: open || isRunning,
    refetchInterval: open && isDocVisible ? (isRunning ? 3000 : 10000) : false,
  });

  useEffect(() => {
    if (open) {
      setIsMinimized(false);
      setIsDismissed(false);
    }
  }, [open]);

  const showFullModal = open && !isMinimized;

  useEffect(() => {
    const dialog = dialogRef.current;
    if (!dialog) return;

    if (showFullModal) {
      if (!dialog.open) {
        dialog.showModal();
      }
    } else if (dialog.open) {
      dialog.returnValue = '';
      dialog.close();
    }
  }, [showFullModal]);

  const startMutation = useMutation({
    mutationFn: () =>
      adminApi.startCatalogIntegritySweep({
        mode,
        max_rpm: rpm,
        ...(batchLimit !== null ? { limit: batchLimit } : {}),
      }),
    onSuccess: (data) => {
      if (data?.progress) {
        qc.setQueryData(['admin-catalog-integrity-status'], data.progress);
      }
      setStopRequestedLocal(false);
      setStopErrorNotice(null);
      refetch();
      refetchSummary();
      qc.invalidateQueries({ queryKey: ['admin-analytics-overview'] });
      qc.invalidateQueries({ queryKey: ['admin-catalog'] });
      setIsMinimized(true);
      setIsDismissed(false);
      onToast('Catalog integrity worker started and minimized to corner dock.', 'success');
    },
    onError: (err: unknown) => {
      onToast(extractErrorMessage(err, 'Could not start the catalog integrity job.'), 'error');
    },
  });

  const stopMutation = useMutation({
    mutationFn: () => adminApi.stopCatalogIntegritySweep(),
    onMutate: () => {
      setStopRequestedLocal(true);
      setStopErrorNotice(null);
    },
    onSuccess: (data) => {
      if (data?.progress) {
        qc.setQueryData(['admin-catalog-integrity-status'], data.progress);
        if (!data.progress.is_running) {
          setStopRequestedLocal(false);
        }
      }
      refetch();
      refetchSummary();
      qc.invalidateQueries({ queryKey: ['admin-analytics-overview'] });
      qc.invalidateQueries({ queryKey: ['admin-catalog'] });
      onToast(
        data?.progress?.is_running
          ? 'Stop signal acknowledged — halting sweep cleanly.'
          : 'Catalog integrity sweep stopped.',
        'success'
      );
    },
    onError: (err: unknown) => {
      setStopRequestedLocal(false);
      const msg = extractErrorMessage(err, 'Could not stop the catalog integrity job.');
      setStopErrorNotice(msg);
      onToast(msg, 'error');
    },
  });

  const handleDismissOrMinimize = () => {
    if (isRunning) {
      setIsMinimized(true);
    } else {
      onClose();
    }
  };

  // Mode 1: Non-blocking floating dock when minimized while background scan runs
  if ((isMinimized || (!open && isRunning)) && !isDismissed) {
    return createPortal(
      <div className="fixed inset-x-0 bottom-3 sm:bottom-5 z-[80] flex justify-center px-3 pointer-events-none">
        <aside
          aria-label="Catalog Integrity Progress Dock"
          className="glass-surface-overlay w-full sm:w-[420px] max-w-full rounded-2xl border border-slate-200/90 dark:border-white/10 overflow-hidden animate-slide-up pointer-events-auto"
        >
        <div className="flex items-center justify-between px-3.5 py-2.5 border-b border-slate-100 dark:border-white/5 bg-slate-50/70 dark:bg-white/[0.02] gap-2 min-w-0">
          <div className="flex items-center gap-2 min-w-0">
            <div className="flex h-7 w-7 shrink-0 items-center justify-center rounded-lg bg-orange-500/10 text-orange-600 dark:text-orange-400 border border-orange-500/20">
              <IconWrench className="h-3.5 w-3.5" />
            </div>
            <div className="flex items-center gap-1.5 min-w-0">
              <span className="text-xs font-bold truncate text-slate-800 dark:text-slate-200">
                Catalog Integrity ({status?.mode ?? mode})
              </span>
              {isRunning ? (
                <span
                  className={`inline-flex shrink-0 items-center gap-1 rounded-full px-1.5 py-0.5 text-[9px] font-semibold border ${
                    isStopping
                      ? 'bg-amber-500/15 text-amber-600 dark:text-amber-400 border-amber-500/20'
                      : 'bg-emerald-500/15 text-emerald-600 dark:text-emerald-400 border-emerald-500/20'
                  }`}
                >
                  <span
                    className={`h-1.5 w-1.5 rounded-full animate-pulse ${
                      isStopping ? 'bg-amber-500' : 'bg-emerald-500'
                    }`}
                  />
                  {isStopping ? 'Stopping...' : 'Running'}
                </span>
              ) : (
                <span className="text-[10px] shrink-0 text-slate-400 font-medium">Completed</span>
              )}
            </div>
          </div>

          <div className="flex items-center gap-1 shrink-0">
            <button
              type="button"
              onClick={() => {
                setIsMinimized(false);
                onOpen?.();
              }}
              aria-label="Expand Catalog Integrity Console"
              className="p-1.5 rounded-lg text-slate-400 hover:text-slate-700 dark:hover:text-slate-200 hover:bg-slate-100 dark:hover:bg-slate-800 transition cursor-pointer"
            >
              <IconMaximize className="h-3.5 w-3.5" />
            </button>
            {isRunning && (
              <button
                type="button"
                onClick={() => stopMutation.mutate()}
                disabled={stopMutation.isPending || isStopping}
                title={isStopping ? 'Stopping sweep...' : 'Stop sweep'}
                aria-label={isStopping ? 'Stopping Catalog Integrity Sweep' : 'Stop Catalog Integrity Sweep'}
                className={`p-1.5 rounded-lg transition ${
                  stopMutation.isPending || isStopping
                    ? 'text-amber-500 opacity-75 cursor-wait'
                    : 'text-rose-500 hover:text-rose-600 hover:bg-rose-50 dark:hover:bg-rose-950/40 cursor-pointer'
                }`}
              >
                {stopMutation.isPending || isStopping ? (
                  <IconLoader className="h-3.5 w-3.5 animate-spin" />
                ) : (
                  <IconSquare className="h-3.5 w-3.5" />
                )}
              </button>
            )}
            <button
              type="button"
              onClick={() => {
                setIsDismissed(true);
                onClose();
              }}
              aria-label="Dismiss Progress Dock"
              className="p-1.5 rounded-lg text-slate-400 hover:text-slate-700 dark:hover:text-slate-200 hover:bg-slate-100 dark:hover:bg-slate-800 transition cursor-pointer"
            >
              <IconX className="h-3.5 w-3.5" />
            </button>
          </div>
        </div>

        <div className="p-3.5 space-y-2.5 min-w-0">
          <div className="flex items-center justify-between text-xs gap-2 min-w-0">
            <span className="text-[11px] font-medium text-slate-600 dark:text-slate-300 truncate min-w-0">
              {isStopping
                ? 'Halting sweep cleanly...'
                : status?.current_anime_title
                ? `Auditing: ${status.current_anime_title}`
                : isRunning
                ? 'Preparing candidate queue...'
                : 'Audit Completed'}
            </span>
            <span className="font-mono text-xs font-bold text-orange-600 dark:text-orange-400 shrink-0">
              {status?.percent_complete ?? 0}%
            </span>
          </div>

          <div className="w-full bg-slate-200 dark:bg-slate-800 rounded-full h-1.5 overflow-hidden">
            <div
              className="bg-orange-500 h-1.5 rounded-full transition-all duration-500"
              style={{ width: `${Math.min(100, Math.max(0, status?.percent_complete ?? 0))}%` }}
            />
          </div>

          <div className="grid grid-cols-4 gap-1.5 text-center pt-0.5">
            <div className="min-w-0 rounded-lg bg-slate-50 dark:bg-white/[0.02] p-1.5 border border-slate-100 dark:border-white/5">
              <div className="text-[9px] text-slate-400 truncate">Scanned</div>
              <div className="text-xs font-bold text-slate-700 dark:text-slate-200 truncate">
                {status?.scanned_count ?? 0}/{status?.total_candidates ?? 0}
              </div>
            </div>
            <div className="min-w-0 rounded-lg bg-slate-50 dark:bg-white/[0.02] p-1.5 border border-slate-100 dark:border-white/5">
              <div className="text-[9px] text-slate-400 truncate">Healthy</div>
              <div className="text-xs font-bold text-emerald-600 dark:text-emerald-400 truncate">
                {status?.healthy_count ?? 0}
              </div>
            </div>
            <div className="min-w-0 rounded-lg bg-slate-50 dark:bg-white/[0.02] p-1.5 border border-slate-100 dark:border-white/5">
              <div className="text-[9px] text-slate-400 truncate">Healed</div>
              <div className="text-xs font-bold text-sky-600 dark:text-sky-400 truncate">
                {status?.healed_count ?? 0}
              </div>
            </div>
            <div className="min-w-0 rounded-lg bg-slate-50 dark:bg-white/[0.02] p-1.5 border border-slate-100 dark:border-white/5">
              <div className="text-[9px] text-slate-400 truncate">Failed</div>
              <div className="text-xs font-bold text-rose-600 dark:text-rose-400 truncate">
                {status?.failed_count ?? 0}
              </div>
            </div>
          </div>
        </div>
      </aside>
    </div>,
      document.body
    );
  }

  const rateLimitEntries: Array<[string, SourceRateLimitTelemetry]> = Object.entries(
    summary?.rate_limits ?? {}
  );
  const activeModeOption = MODE_OPTIONS.find((opt) => opt.id === mode) ?? MODE_OPTIONS[0];
  const unhealthySourcesCount = rateLimitEntries.filter(
    ([, m]) => m.circuit_state !== 'CLOSED' || m.is_paused
  ).length;
  const recommendedMode: CatalogIntegrityMode =
    (summary?.needs_repair_count ?? 0) > 0 || (summary?.partial_count ?? 0) > 0
      ? 'heal_missing'
      : (summary?.unaudited_count ?? 0) > 0
      ? 'verify_only'
      : 'full';
  const recommendedLabel =
    recommendedMode === 'heal_missing'
      ? `${(summary?.needs_repair_count ?? 0) + (summary?.partial_count ?? 0)} titles have missing info or broken files — recommended: Fix Missing & Broken.`
      : recommendedMode === 'verify_only'
      ? `${summary?.unaudited_count ?? 0} titles have not been checked yet — recommended: Check Only first.`
      : 'Catalog looks healthy — run Check Only anytime or Full Re-Check after big imports.';

  // Mode 2: Full Native Modal <dialog>
  return (
    <dialog
      ref={dialogRef}
      aria-labelledby={titleId}
      onCancel={(e) => {
        e.preventDefault();
        handleDismissOrMinimize();
      }}
      onPointerDown={(e) => {
        const box = surfaceRef.current?.getBoundingClientRect();
        if (!box) {
          pressedOutsideRef.current = false;
          return;
        }
        pressedOutsideRef.current =
          e.clientX < box.left ||
          e.clientX > box.right ||
          e.clientY < box.top ||
          e.clientY > box.bottom;
      }}
      onPointerUp={(e) => {
        if (!pressedOutsideRef.current) return;
        pressedOutsideRef.current = false;
        const box = surfaceRef.current?.getBoundingClientRect();
        if (!box) return;
        const outside =
          e.clientX < box.left ||
          e.clientX > box.right ||
          e.clientY < box.top ||
          e.clientY > box.bottom;
        if (outside) {
          handleDismissOrMinimize();
        }
      }}
      className="w-[min(calc(100vw-1.5rem),56rem)] max-w-full max-h-[calc(100dvh-2rem)] p-0 m-auto bg-transparent border-0 rounded-2xl overflow-hidden text-left"
    >
      {showFullModal && (
        <div
          ref={surfaceRef}
          className="glass-surface-overlay flex flex-col w-full max-h-[calc(100dvh-2rem)] min-w-0 rounded-2xl border border-slate-200 dark:border-white/10 overflow-hidden animate-scale-in"
        >
          {/* Sticky Header */}
          <div className="shrink-0 flex items-start sm:items-center justify-between gap-3 px-4 sm:px-6 py-4 border-b border-slate-100 dark:border-white/5 bg-slate-50/60 dark:bg-white/[0.02] min-w-0">
            <div className="flex items-start sm:items-center gap-3 min-w-0">
              <div className="flex h-10 w-10 shrink-0 items-center justify-center rounded-xl bg-orange-500/10 text-orange-600 dark:text-orange-400 border border-orange-500/20">
                <IconShieldCheck className="h-5 w-5" />
              </div>
              <div className="min-w-0">
                <div className="flex flex-wrap items-center gap-2">
                  <h1
                    id={titleId}
                    className="text-sm sm:text-base font-bold text-slate-900 dark:text-slate-100 leading-tight"
                  >
                    Catalog Check &amp; Repair
                  </h1>
                  {isRunning && (
                    <span
                      className={`inline-flex shrink-0 items-center gap-1 rounded-full px-2 py-0.5 text-[10px] font-semibold border ${
                        isStopping
                          ? 'bg-amber-500/15 text-amber-600 dark:text-amber-400 border-amber-500/20'
                          : 'bg-emerald-500/15 text-emerald-600 dark:text-emerald-400 border-emerald-500/20'
                      }`}
                    >
                      <span
                        className={`h-1.5 w-1.5 rounded-full animate-pulse ${
                          isStopping ? 'bg-amber-500' : 'bg-emerald-500'
                        }`}
                      />
                      {isStopping ? 'Stopping...' : 'Running'}
                    </span>
                  )}
                </div>
                <p className="text-xs text-slate-500 dark:text-slate-400 mt-0.5">
                  Find missing anime info or broken images and repair them safely in the background.
                </p>
              </div>
            </div>

            <div className="flex items-center gap-1 shrink-0">
              <button
                type="button"
                onClick={() => refetchSummary()}
                aria-label="Refresh Summary Telemetry"
                className="rounded-lg p-2 text-slate-400 hover:bg-slate-100 dark:hover:bg-slate-800 hover:text-slate-700 dark:hover:text-slate-200 transition cursor-pointer"
              >
                <IconRefresh className="h-4 w-4" />
              </button>
              <button
                type="button"
                onClick={() => setIsMinimized(true)}
                aria-label="Minimize to Corner Dock"
                className="rounded-lg p-2 text-slate-400 hover:bg-slate-100 dark:hover:bg-slate-800 hover:text-slate-700 dark:hover:text-slate-200 transition cursor-pointer"
              >
                <IconMinimize className="h-4 w-4" />
              </button>
              <button
                type="button"
                onClick={onClose}
                aria-label="Close Console"
                className="rounded-lg p-2 text-slate-400 hover:bg-slate-100 dark:hover:bg-slate-800 hover:text-slate-700 dark:hover:text-slate-200 transition cursor-pointer"
              >
                <IconX className="h-5 w-5" />
              </button>
            </div>
          </div>

          {/* Scrollable Body (horizontal overflow strictly prevented) */}
          <div className="flex-1 min-h-0 overflow-y-auto overflow-x-hidden p-4 sm:p-6 space-y-6">
            {/* 1. Catalog-Wide DB & Storage Completeness Summary */}
            <section aria-label="Catalog Completeness Summary" className="space-y-2.5 min-w-0">
              <div className="flex flex-wrap items-center justify-between gap-2">
                <h2 className="text-xs font-bold uppercase tracking-wider text-slate-500 dark:text-slate-400">
                  Catalog Verification Overview
                </h2>
                {summary && (
                  <span className="text-[11px] font-medium text-slate-500 dark:text-slate-400">
                    {summary.audited_count} of {summary.total_active_anime} active titles audited
                  </span>
                )}
              </div>

              <div className="grid grid-cols-2 sm:grid-cols-3 lg:grid-cols-6 gap-2">
                <div className="min-w-0 rounded-xl border border-slate-200/80 dark:border-white/10 bg-white/70 dark:bg-slate-900/70 p-2.5">
                  <div className="text-[10px] text-slate-500 dark:text-slate-400 truncate">
                    Avg Completeness
                  </div>
                  <div className="text-base font-extrabold text-orange-600 dark:text-orange-400 mt-0.5 tabular-nums">
                    {(summary?.average_completeness_score ?? 0).toFixed(1)}%
                  </div>
                  <div className="mt-1.5 h-1.5 w-full rounded-full bg-slate-200 dark:bg-slate-800 overflow-hidden">
                    <div
                      className="h-1.5 rounded-full bg-orange-500 transition-all duration-500"
                      style={{
                        width: `${Math.min(
                          100,
                          Math.max(0, summary?.average_completeness_score ?? 0)
                        )}%`,
                      }}
                    />
                  </div>
                </div>

                <div className="min-w-0 rounded-xl border border-slate-200/80 dark:border-white/10 bg-white/70 dark:bg-slate-900/70 p-2.5">
                  <div className="text-[10px] text-slate-500 dark:text-slate-400 truncate">Complete &amp; OK</div>
                  <div className="text-base font-bold text-emerald-600 dark:text-emerald-400 mt-0.5 tabular-nums">
                    {summary?.healthy_count ?? 0}
                  </div>
                  <div className="text-[10px] text-slate-400 truncate">Info &amp; images OK</div>
                </div>

                <div className="min-w-0 rounded-xl border border-slate-200/80 dark:border-white/10 bg-white/70 dark:bg-slate-900/70 p-2.5">
                  <div className="text-[10px] text-slate-500 dark:text-slate-400 truncate">Minor Gaps</div>
                  <div className="text-base font-bold text-sky-600 dark:text-sky-400 mt-0.5 tabular-nums">
                    {summary?.partial_count ?? 0}
                  </div>
                  <div className="text-[10px] text-slate-400 truncate">Missing optional info</div>
                </div>

                <div className="min-w-0 rounded-xl border border-slate-200/80 dark:border-white/10 bg-white/70 dark:bg-slate-900/70 p-2.5">
                  <div className="text-[10px] text-slate-500 dark:text-slate-400 truncate">
                    Needs Fix
                  </div>
                  <div className="text-base font-bold text-amber-600 dark:text-amber-400 mt-0.5 tabular-nums">
                    {summary?.needs_repair_count ?? 0}
                  </div>
                  <div className="text-[10px] text-slate-400 truncate">Missing data or files</div>
                </div>

                <div className="min-w-0 rounded-xl border border-slate-200/80 dark:border-white/10 bg-white/70 dark:bg-slate-900/70 p-2.5">
                  <div className="text-[10px] text-slate-500 dark:text-slate-400 truncate">
                    Images Verified
                  </div>
                  <div className="text-base font-bold text-slate-800 dark:text-slate-200 mt-0.5 tabular-nums">
                    {summary?.storage_verified_count ?? 0}
                  </div>
                  <div className="text-[10px] text-slate-400 truncate">Valid local files</div>
                </div>

                <div className="min-w-0 rounded-xl border border-slate-200/80 dark:border-white/10 bg-white/70 dark:bg-slate-900/70 p-2.5">
                  <div className="text-[10px] text-slate-500 dark:text-slate-400 truncate">
                    Not Checked Yet
                  </div>
                  <div className="text-base font-bold text-slate-800 dark:text-slate-200 mt-0.5 tabular-nums">
                    {summary?.unaudited_count ?? 0}
                    {(summary?.failed_count ?? 0) > 0 && (
                      <span className="text-xs text-rose-500 ml-1">({summary?.failed_count} err)</span>
                    )}
                  </div>
                  <div className="text-[10px] text-slate-400 truncate">Waiting for first scan</div>
                </div>
              </div>

              {summary && !isRunning && (
                <div className="flex flex-wrap items-center justify-between gap-2 rounded-xl border border-orange-500/20 bg-orange-500/5 px-3 py-2 text-xs">
                  <div className="flex items-start sm:items-center gap-2 min-w-0 text-slate-700 dark:text-slate-200">
                    <IconInfo className="h-3.5 w-3.5 text-orange-500 shrink-0 mt-0.5 sm:mt-0" />
                    <span className="min-w-0">{recommendedLabel}</span>
                  </div>
                  {mode !== recommendedMode && (
                    <button
                      type="button"
                      onClick={() => setMode(recommendedMode)}
                      className="shrink-0 rounded-lg border border-orange-500/30 bg-orange-500/10 hover:bg-orange-500/20 px-2.5 py-1 text-[11px] font-semibold text-orange-700 dark:text-orange-300 transition cursor-pointer"
                    >
                      Select Recommended
                    </button>
                  )}
                </div>
              )}
            </section>

            {/* 2. Live Crawler Progress */}
            {(isRunning || (status && status.scanned_count > 0)) && (
              <section
                aria-live="polite"
                className="rounded-xl border border-orange-500/20 bg-orange-500/5 p-4 space-y-3 min-w-0"
              >
                <div className="flex flex-wrap items-start justify-between gap-2 min-w-0">
                  <div className="min-w-0 flex-1">
                    <span className="text-[11px] font-bold uppercase tracking-wider text-orange-700 dark:text-orange-400">
                      Active Crawler Telemetry ({status?.mode})
                    </span>
                    <div className="text-sm font-semibold text-slate-900 dark:text-slate-100 mt-0.5 truncate">
                      {status?.current_anime_title
                        ? `Auditing: ${status.current_anime_title}`
                        : isRunning
                        ? 'Evaluating catalog candidates...'
                        : 'Integrity sweep finished'}
                    </div>
                  </div>
                  <div className="text-right shrink-0">
                    <span className="text-lg font-extrabold text-orange-600 dark:text-orange-400 tabular-nums">
                      {status?.percent_complete ?? 0}%
                    </span>
                    <div className="text-[11px] text-slate-500 tabular-nums">
                      {status?.scanned_count ?? 0} / {status?.total_candidates ?? 0}
                    </div>
                  </div>
                </div>

                <div className="w-full bg-slate-200 dark:bg-slate-800 rounded-full h-2 overflow-hidden">
                  <div
                    className="bg-orange-500 h-2 rounded-full transition-all duration-500"
                    style={{ width: `${Math.min(100, Math.max(0, status?.percent_complete ?? 0))}%` }}
                  />
                </div>

                <div className="grid grid-cols-2 sm:grid-cols-4 gap-2 pt-1">
                  <div className="min-w-0 rounded-lg bg-white dark:bg-slate-900/80 p-2.5 border border-slate-200/80 dark:border-white/5">
                    <span className="text-[10px] text-slate-400 font-medium block truncate">Healthy</span>
                    <div className="text-base font-bold text-emerald-600 dark:text-emerald-400 mt-0.5 tabular-nums">
                      {status?.healthy_count ?? 0}
                    </div>
                  </div>
                  <div className="min-w-0 rounded-lg bg-white dark:bg-slate-900/80 p-2.5 border border-slate-200/80 dark:border-white/5">
                    <span className="text-[10px] text-slate-400 font-medium block truncate">Titles Healed</span>
                    <div className="text-base font-bold text-sky-600 dark:text-sky-400 mt-0.5 tabular-nums">
                      {status?.healed_count ?? 0}
                    </div>
                  </div>
                  <div className="min-w-0 rounded-lg bg-white dark:bg-slate-900/80 p-2.5 border border-slate-200/80 dark:border-white/5">
                    <span className="text-[10px] text-slate-400 font-medium block truncate">
                      Corrupted Fixed
                    </span>
                    <div className="text-base font-bold text-amber-600 dark:text-amber-400 mt-0.5 tabular-nums">
                      {status?.corrupted_files_fixed ?? 0}
                    </div>
                  </div>
                  <div className="min-w-0 rounded-lg bg-white dark:bg-slate-900/80 p-2.5 border border-slate-200/80 dark:border-white/5">
                    <span className="text-[10px] text-slate-400 font-medium block truncate">Failed</span>
                    <div className="text-base font-bold text-rose-600 dark:text-rose-400 mt-0.5 tabular-nums">
                      {status?.failed_count ?? 0}
                    </div>
                  </div>
                  <div className="min-w-0 rounded-lg bg-white dark:bg-slate-900/80 p-2.5 border border-slate-200/80 dark:border-white/5">
                    <span className="text-[10px] text-slate-400 font-medium block truncate">Banners</span>
                    <div className="text-sm font-bold text-slate-800 dark:text-slate-200 mt-0.5 tabular-nums">
                      {status?.banners_recovered ?? 0}
                    </div>
                  </div>
                  <div className="min-w-0 rounded-lg bg-white dark:bg-slate-900/80 p-2.5 border border-slate-200/80 dark:border-white/5">
                    <span className="text-[10px] text-slate-400 font-medium block truncate">Episodes</span>
                    <div className="text-sm font-bold text-slate-800 dark:text-slate-200 mt-0.5 tabular-nums">
                      {status?.episodes_healed ?? 0}
                    </div>
                  </div>
                  <div className="min-w-0 rounded-lg bg-white dark:bg-slate-900/80 p-2.5 border border-slate-200/80 dark:border-white/5">
                    <span className="text-[10px] text-slate-400 font-medium block truncate">Stills</span>
                    <div className="text-sm font-bold text-slate-800 dark:text-slate-200 mt-0.5 tabular-nums">
                      {status?.stills_healed ?? 0}
                    </div>
                  </div>
                  <div className="min-w-0 rounded-lg bg-white dark:bg-slate-900/80 p-2.5 border border-slate-200/80 dark:border-white/5">
                    <span className="text-[10px] text-slate-400 font-medium block truncate">Relations</span>
                    <div className="text-sm font-bold text-slate-800 dark:text-slate-200 mt-0.5 tabular-nums">
                      {status?.relations_healed ?? 0}
                    </div>
                  </div>
                </div>

                {stopErrorNotice && (
                  <div
                    role="alert"
                    className="flex items-start gap-2 rounded-lg border border-rose-500/25 bg-rose-500/10 px-3 py-2 text-xs text-rose-600 dark:text-rose-400 break-words"
                  >
                    <IconAlertTriangle className="h-4 w-4 shrink-0 mt-0.5" />
                    <span className="min-w-0 break-words">{stopErrorNotice}</span>
                  </div>
                )}

                {isStopping && (
                  <div
                    role="status"
                    className="flex items-center gap-2 rounded-lg border border-amber-500/25 bg-amber-500/10 px-3 py-2 text-xs text-amber-700 dark:text-amber-300"
                  >
                    <IconLoader className="h-3.5 w-3.5 shrink-0 animate-spin" />
                    <span className="min-w-0">
                      Stop signal received — committing active title and halting downloads cleanly...
                    </span>
                  </div>
                )}

                {status?.last_error && (
                  <div className="flex items-start gap-2 rounded-lg border border-rose-500/20 bg-rose-500/10 px-3 py-2 text-xs text-rose-600 dark:text-rose-400 break-words">
                    <IconAlertTriangle className="h-4 w-4 shrink-0 mt-0.5" />
                    <span className="min-w-0 break-all">{status.last_error}</span>
                  </div>
                )}
              </section>
            )}

            {/* 3. Mode Selector (Step 1) */}
            <section aria-label="Sweep Mode Selector" className="space-y-2.5 min-w-0">
              <h2 className="text-xs font-bold uppercase tracking-wider text-slate-500 dark:text-slate-400">
                Step 1 · Choose What To Do
              </h2>
              <div className="grid grid-cols-1 sm:grid-cols-2 lg:grid-cols-3 gap-2.5">
                {MODE_OPTIONS.map(({ id, label, desc, bestWhen, badge, icon: Icon }) => (
                  <button
                    key={id}
                    type="button"
                    disabled={isRunning}
                    onClick={() => setMode(id)}
                    className={`min-w-0 flex flex-col text-left p-3 rounded-xl border transition ${
                      mode === id
                        ? 'border-orange-500 bg-orange-500/10 text-orange-700 dark:text-orange-300 font-semibold shadow-xs'
                        : 'border-slate-200 dark:border-white/10 hover:border-slate-300 dark:hover:border-white/20 text-slate-700 dark:text-slate-300'
                    } ${isRunning ? 'opacity-50 cursor-not-allowed' : 'cursor-pointer'}`}
                  >
                    <div className="flex items-center justify-between gap-2 mb-1 min-w-0">
                      <div className="flex items-center gap-1.5 min-w-0">
                        <Icon className="h-4 w-4 shrink-0 text-orange-500" />
                        <span className="text-xs font-bold truncate">{label}</span>
                      </div>
                      <span className="shrink-0 rounded bg-slate-200/70 dark:bg-white/10 px-1.5 py-0.5 text-[9px] font-semibold text-slate-600 dark:text-slate-300">
                        {badge}
                      </span>
                    </div>
                    <p className="text-[11px] text-slate-600 dark:text-slate-300 leading-relaxed font-normal">
                      {desc}
                    </p>
                    <p className="text-[10px] text-slate-400 dark:text-slate-400 mt-1.5 font-normal">
                      Best when: {bestWhen}
                    </p>
                  </button>
                ))}
              </div>
            </section>

            {/* 4. Rate Limit Speed & Batch Cap (Step 2) */}
            <section aria-label="Rate Limit Configuration" className="space-y-3 min-w-0">
              <div className="flex flex-wrap items-center justify-between gap-2">
                <h2 className="text-xs font-bold uppercase tracking-wider text-slate-500 dark:text-slate-400">
                  Step 2 · Speed &amp; How Many Titles
                </h2>
                <span className="font-mono text-xs text-orange-600 dark:text-orange-400 font-bold">
                  {rpm} req/min ({Math.round((60 / rpm) * 10) / 10}s gap)
                </span>
              </div>

              <div className="grid grid-cols-2 sm:grid-cols-4 gap-2">
                {RPM_PRESETS.map(({ label, rpmVal, desc }) => (
                  <button
                    key={rpmVal}
                    type="button"
                    disabled={isRunning}
                    onClick={() => setRpm(rpmVal)}
                    className={`min-w-0 p-2.5 rounded-lg border text-left transition ${
                      rpm === rpmVal
                        ? 'border-orange-500 bg-orange-500/10 text-orange-700 dark:text-orange-300 font-semibold'
                        : 'border-slate-200 dark:border-white/10 hover:border-slate-300 dark:hover:border-white/20'
                    } ${isRunning ? 'opacity-50 cursor-not-allowed' : 'cursor-pointer'}`}
                  >
                    <div className="text-xs font-bold truncate">
                      {label} ({rpmVal})
                    </div>
                    <div className="text-[10px] text-slate-500 dark:text-slate-400 mt-0.5 truncate">
                      {desc}
                    </div>
                  </button>
                ))}
              </div>

              <div className="flex flex-wrap items-center gap-2 pt-1">
                <span className="text-[11px] font-medium text-slate-500 dark:text-slate-400">
                  Titles per run:
                </span>
                {LIMIT_PRESETS.map(({ label, value }) => (
                  <button
                    key={label}
                    type="button"
                    disabled={isRunning}
                    onClick={() => setBatchLimit(value)}
                    className={`rounded-lg border px-2.5 py-1 text-xs font-medium transition ${
                      batchLimit === value
                        ? 'border-orange-500 bg-orange-500/10 text-orange-600 dark:text-orange-300 font-semibold'
                        : 'border-slate-200 dark:border-white/10 text-slate-600 dark:text-slate-300 hover:bg-slate-100 dark:hover:bg-white/5'
                    } ${isRunning ? 'opacity-50 cursor-not-allowed' : 'cursor-pointer'}`}
                  >
                    {label}
                  </button>
                ))}
              </div>
            </section>

            {/* 5. Collapsible API Source Health (Advanced) */}
            {rateLimitEntries.length > 0 && (
              <section
                aria-label="External Data Source Status"
                className="rounded-xl border border-slate-200/80 dark:border-white/10 bg-slate-50/60 dark:bg-white/[0.02] p-3 space-y-3 min-w-0"
              >
                <button
                  type="button"
                  onClick={() => setShowApiDetails((prev) => !prev)}
                  className="w-full flex items-center justify-between gap-2 text-left cursor-pointer"
                >
                  <div className="flex items-center gap-2 min-w-0">
                    <IconActivity className="h-3.5 w-3.5 text-orange-500 shrink-0" />
                    <span className="text-xs font-bold text-slate-700 dark:text-slate-200 truncate">
                      Advanced · External Data Source Health
                    </span>
                    <span
                      className={`shrink-0 rounded-full border px-2 py-0.5 text-[10px] font-semibold ${
                        unhealthySourcesCount > 0
                          ? 'bg-amber-500/15 text-amber-600 dark:text-amber-400 border-amber-500/20'
                          : 'bg-emerald-500/15 text-emerald-600 dark:text-emerald-400 border-emerald-500/20'
                      }`}
                    >
                      {unhealthySourcesCount > 0
                        ? `${unhealthySourcesCount} cooling down`
                        : `All ${rateLimitEntries.length} online`}
                    </span>
                  </div>
                  {showApiDetails ? (
                    <IconChevronUp className="h-4 w-4 text-slate-400 shrink-0" />
                  ) : (
                    <IconChevronDown className="h-4 w-4 text-slate-400 shrink-0" />
                  )}
                </button>

                {showApiDetails && (
                  <div className="space-y-2.5 pt-1">
                    <p className="text-[11px] text-slate-500 dark:text-slate-400">
                      Background repairs pause automatically when a provider asks us to slow down, so normal browsing stays fast.
                    </p>
                    <div className="grid grid-cols-1 sm:grid-cols-2 lg:grid-cols-3 gap-2">
                      {rateLimitEntries.map(([source, metrics]) => {
                        const tokenPct =
                          metrics.burst_capacity > 0
                            ? Math.min(100, Math.max(0, (metrics.current_tokens / metrics.burst_capacity) * 100))
                            : 0;
                        const statusInfo = formatCircuitStatus(metrics.circuit_state);

                        return (
                          <div
                            key={source}
                            className="min-w-0 rounded-xl border border-slate-200/80 dark:border-white/10 bg-white/80 dark:bg-slate-900/70 p-3 space-y-2"
                          >
                            <div className="flex items-center justify-between gap-2 min-w-0">
                              <span className="text-xs font-bold text-slate-800 dark:text-slate-100 truncate">
                                {formatSourceLabel(source)}
                              </span>
                              <div className="flex items-center gap-1 shrink-0">
                                {metrics.is_paused && (
                                  <span className="rounded-full bg-amber-500/15 px-1.5 py-0.5 text-[9px] font-semibold text-amber-600 dark:text-amber-400 border border-amber-500/20">
                                    Wait {metrics.paused_remaining_s}s
                                  </span>
                                )}
                                <span
                                  className={`rounded-full border px-1.5 py-0.5 text-[9px] font-semibold ${statusInfo.className}`}
                                >
                                  {statusInfo.label}
                                </span>
                              </div>
                            </div>

                            <div className="h-1.5 w-full rounded-full bg-slate-200 dark:bg-slate-800 overflow-hidden">
                              <div
                                className={`h-1.5 rounded-full transition-all duration-300 ${
                                  metrics.is_congested ? 'bg-amber-500' : 'bg-emerald-500'
                                }`}
                                style={{ width: `${tokenPct}%` }}
                              />
                            </div>

                            <div className="flex flex-wrap items-center justify-between gap-1 text-[10px] text-slate-500 dark:text-slate-400 tabular-nums">
                              <span>
                                Budget {metrics.current_tokens}/{metrics.burst_capacity}
                              </span>
                              <span>{metrics.target_rpm} req/m</span>
                              <span>Queued {metrics.queue_depth}</span>
                              <span className={metrics.retried_429s > 0 ? 'text-amber-500 font-semibold' : ''}>
                                Retried {metrics.retried_429s}
                              </span>
                            </div>
                          </div>
                        );
                      })}
                    </div>
                  </div>
                )}
              </section>
            )}
          </div>

          {/* Sticky Footer */}
          <div className="shrink-0 flex flex-wrap items-center justify-between gap-2 border-t border-slate-100 dark:border-white/5 bg-slate-50/60 dark:bg-white/[0.02] px-4 sm:px-6 py-3.5">
            <span className="text-xs text-slate-500 flex items-center gap-1.5 min-w-0">
              <IconCheckCircle className="h-3.5 w-3.5 text-emerald-500 shrink-0" />
              <span className="truncate">
                {isStopping
                  ? 'Stopping cleanly after saving active title...'
                  : isRunning
                  ? 'Job running safely in the background — you can minimize this window.'
                  : activeModeOption.footerHint}
              </span>
            </span>
            <div className="flex flex-wrap items-center gap-2">
              {isRunning ? (
                <>
                  <button
                    type="button"
                    onClick={() => stopMutation.mutate()}
                    disabled={stopMutation.isPending || isStopping}
                    className={`inline-flex items-center gap-1.5 rounded-lg border px-3.5 py-2 text-xs font-bold transition ${
                      stopMutation.isPending || isStopping
                        ? 'border-amber-300 dark:border-amber-700 bg-amber-50 dark:bg-amber-950/40 text-amber-600 dark:text-amber-300 opacity-80 cursor-wait'
                        : 'border-rose-300 dark:border-rose-700 bg-rose-50 dark:bg-rose-950/40 text-rose-600 dark:text-rose-400 hover:bg-rose-100 cursor-pointer'
                    }`}
                  >
                    {stopMutation.isPending || isStopping ? (
                      <IconLoader className="h-4 w-4 animate-spin" />
                    ) : (
                      <IconSquare className="h-4 w-4" />
                    )}
                    {stopMutation.isPending || isStopping ? 'Stopping...' : 'Stop Sweep'}
                  </button>
                  <button
                    type="button"
                    onClick={() => setIsMinimized(true)}
                    className="inline-flex items-center gap-1.5 rounded-lg bg-orange-600 hover:bg-orange-500 text-white px-3.5 py-2 text-xs font-bold shadow-sm transition cursor-pointer"
                  >
                    <IconMinimize className="h-3.5 w-3.5" />
                    Minimize
                  </button>
                </>
              ) : (
                <button
                  type="button"
                  onClick={() => startMutation.mutate()}
                  disabled={startMutation.isPending}
                  className="inline-flex items-center gap-1.5 rounded-lg bg-orange-600 hover:bg-orange-500 text-white px-4 py-2 text-xs font-bold shadow-sm transition cursor-pointer"
                >
                  {startMutation.isPending ? (
                    <IconLoader className="h-4 w-4 animate-spin" />
                  ) : (
                    <IconPlay className="h-4 w-4" />
                  )}
                  {activeModeOption.actionLabel}
                </button>
              )}
              <button
                type="button"
                onClick={onClose}
                className="rounded-lg border border-slate-200 dark:border-white/10 px-3.5 py-2 text-xs font-medium text-slate-700 dark:text-slate-300 hover:bg-slate-100 dark:hover:bg-slate-800 transition cursor-pointer"
              >
                Close
              </button>
            </div>
          </div>
        </div>
      )}
    </dialog>
  );
}
