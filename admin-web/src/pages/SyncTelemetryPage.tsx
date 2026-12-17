import React, { useId, useMemo, useRef, useState } from 'react';
import { createPortal } from 'react-dom';
import { useMutation, useQuery, useQueryClient } from '@tanstack/react-query';
import { useDialogAccessibility } from '../hooks/useDialogAccessibility';
import {
  IconRefresh,
  IconPlay,
  IconDownload,
  IconWrench,
  IconCheckCircle,
  IconAlertTriangle,
  IconXCircle,
  IconSearchMinimal,
  IconClock,
  IconDatabase,
  IconLayers,
  IconChevronLeft,
  IconChevronRight,
  IconX,
  IconShield,
  IconZap,
  IconActivity,
  IconBug,
} from '../components/MinimalistIcons';
import { adminApi } from '../lib/api';
import { ErrorStateCard } from '../components/ErrorStateCard';
import { useActiveTabPolling } from '../context/TabVisibilityContext';
import {
  formatSmartDateTime,
  formatRelativeTime,
  formatUtcAndLocalTooltip,
} from '../lib/dateUtils';
import type { SourceHealthItem, SourceLogItem } from '../types/admin';

interface SyncTelemetryPageProps {
  onToast: (msg: string, tone?: 'ok' | 'err') => void;
}

const SOURCE_BRAND_META: Record<
  string,
  { label: string; tag: string; badgeCls: string; dotCls: string; description: string }
> = {
  local_db: {
    label: 'Local DB & Cache',
    tag: 'SQLite & Redis',
    badgeCls: 'bg-emerald-500/10 text-emerald-700 dark:text-emerald-300 border-emerald-500/20',
    dotCls: 'bg-emerald-500',
    description: 'Local SQLite catalog queries, indexed relations, cache shielding hits & full-text search',
  },
  anilist: {
    label: 'AniList',
    tag: 'GraphQL API',
    badgeCls: 'bg-indigo-500/10 text-indigo-700 dark:text-indigo-300 border-indigo-500/20',
    dotCls: 'bg-indigo-500',
    description: 'Catalog metadata, airing schedules, voice cast & seasonal collections',
  },
  imdb: {
    label: 'IMDb',
    tag: 'OMDb & Stills',
    badgeCls: 'bg-amber-500/10 text-amber-700 dark:text-amber-300 border-amber-500/20',
    dotCls: 'bg-amber-500',
    description: 'Global ratings, vote counts & high-resolution promotional stills',
  },
  jikan: {
    label: 'Jikan (MAL)',
    tag: 'Self-Hosted REST v4',
    badgeCls: 'bg-rose-500/10 text-rose-700 dark:text-rose-300 border-rose-500/20',
    dotCls: 'bg-rose-500',
    description: 'Theme songs (OP/ED), relations, gallery pictures & episode indices (Optional / Self-Hosted)',
  },
  kitsu: {
    label: 'Kitsu',
    tag: 'Edge API',
    badgeCls: 'bg-orange-500/10 text-orange-700 dark:text-orange-300 border-orange-500/20',
    dotCls: 'bg-orange-500',
    description: 'Age ratings, guidance warnings & canonical episode screenshots',
  },
  background_sync: {
    label: 'Scheduler',
    tag: 'In-Process Worker',
    badgeCls: 'bg-sky-500/10 text-sky-700 dark:text-sky-300 border-sky-500/20',
    dotCls: 'bg-sky-500',
    description: 'Scheduled trending sweeps, next-episode broadcasts & integrity repair',
  },
};

const DEFAULT_SOURCE_ITEMS: SourceHealthItem[] = [
  { name: 'anilist', label: 'AniList GraphQL', status: 'HEALTHY', is_open: false, failures: 0, failure_threshold: 5, reset_timeout_seconds: 60, recent_success_rate: 100, recent_total_calls: 0, recent_error_count: 0, recent_rate_limit_count: 0, avg_latency_ms: null, last_request_at: null, last_error_message: null },
  { name: 'imdb', label: 'IMDb / OMDb Gateway', status: 'HEALTHY', is_open: false, failures: 0, failure_threshold: 5, reset_timeout_seconds: 60, recent_success_rate: 100, recent_total_calls: 0, recent_error_count: 0, recent_rate_limit_count: 0, avg_latency_ms: null, last_request_at: null, last_error_message: null },
  { name: 'jikan', label: 'MyAnimeList (Jikan v4)', status: 'HEALTHY', is_open: false, failures: 0, failure_threshold: 5, reset_timeout_seconds: 60, recent_success_rate: 100, recent_total_calls: 0, recent_error_count: 0, recent_rate_limit_count: 0, avg_latency_ms: null, last_request_at: null, last_error_message: null },
  { name: 'kitsu', label: 'Kitsu Anime API', status: 'HEALTHY', is_open: false, failures: 0, failure_threshold: 5, reset_timeout_seconds: 60, recent_success_rate: 100, recent_total_calls: 0, recent_error_count: 0, recent_rate_limit_count: 0, avg_latency_ms: null, last_request_at: null, last_error_message: null },
  { name: 'background_sync', label: 'Internal Scheduler', status: 'HEALTHY', is_open: false, failures: 0, failure_threshold: 5, reset_timeout_seconds: 60, recent_success_rate: 100, recent_total_calls: 0, recent_error_count: 0, recent_rate_limit_count: 0, avg_latency_ms: null, last_request_at: null, last_error_message: null },
  { name: 'local_db', label: 'Local DB & Cache', status: 'HEALTHY', is_open: false, failures: 0, failure_threshold: 5, reset_timeout_seconds: 60, recent_success_rate: 100, recent_total_calls: 0, recent_error_count: 0, recent_rate_limit_count: 0, avg_latency_ms: 0.8, last_request_at: null, last_error_message: null },
];

export const SyncTelemetryPage: React.FC<SyncTelemetryPageProps> = ({ onToast }) => {
  const qc = useQueryClient();

  // Active view mode: 'sources' (fine-grained upstream diagnostics) vs 'jobs' (APScheduler cron jobs & recovery)
  const [activeTab, setActiveTab] = useState<'sources' | 'jobs'>('sources');

  // Diagnostic filters
  const [sourceFilter, setSourceFilter] = useState<string>('all');
  const [statusFilter, setStatusFilter] = useState<'ALL' | 'ERRORS' | 'RATE_LIMITED' | 'SUCCESS'>('ALL');
  const [cacheFilter, setCacheFilter] = useState<'all' | 'cached' | 'network'>('all');
  const [searchQuery, setSearchQuery] = useState<string>('');
  const [page, setPage] = useState<number>(1);
  const pageSize = 50;

  // Selected log for detailed inspection drawer
  const [inspectedLog, setInspectedLog] = useState<SourceLogItem | null>(null);

  const pollHealth = useActiveTabPolling(8_000);
  const pollLogs = useActiveTabPolling(10_000, activeTab === 'sources');
  const pollSyncLogs = useActiveTabPolling(12_000, activeTab === 'jobs');

  // 1. Upstream sources health query (poll every 8 seconds while tab active & visible)
  const {
    data: healthData,
    isLoading: isHealthLoading,
    isError: isHealthError,
    refetch: refetchHealth,
    isFetching: isHealthFetching,
  } = useQuery({
    queryKey: ['admin-sources-health'],
    queryFn: () => adminApi.getSourcesHealth(),
    refetchInterval: pollHealth,
  });

  // Ensure all 6 source cards always render in exact display order:
  // 1. AniList, 2. IMDb, 3. Jikan, 4. Kitsu, 5. Scheduler, 6. Local DB & Cache
  const sourcesList = useMemo<SourceHealthItem[]>(() => {
    const raw: SourceHealthItem[] =
      healthData?.sources && healthData.sources.length > 0
        ? [...healthData.sources]
        : [...DEFAULT_SOURCE_ITEMS];

    const hasLocalDb = raw.some((s) => s.name === 'local_db');
    if (!hasLocalDb) {
      raw.push({
        name: 'local_db',
        label: 'Local DB & Cache',
        status: 'HEALTHY',
        is_open: false,
        failures: 0,
        failure_threshold: 5,
        reset_timeout_seconds: 60,
        recent_success_rate: 100,
        recent_total_calls: healthData?.cache_shielding?.total_cached_titles ?? 0,
        recent_error_count: 0,
        recent_rate_limit_count: 0,
        avg_latency_ms: 0.8,
        last_request_at: null,
        last_error_message: null,
      });
    }

    const order = ['anilist', 'imdb', 'jikan', 'kitsu', 'background_sync', 'local_db'];
    return raw.sort((a, b) => {
      const idxA = order.indexOf(a.name);
      const idxB = order.indexOf(b.name);
      return (idxA === -1 ? 99 : idxA) - (idxB === -1 ? 99 : idxB);
    });
  }, [healthData]);

  // 2. Paginated fine-grained source logs query
  const {
    data: sourceLogsData,
    isLoading: isLogsLoading,
    refetch: refetchSourceLogs,
    isFetching: isLogsFetching,
  } = useQuery({
    queryKey: ['admin-source-logs', sourceFilter, statusFilter, cacheFilter, searchQuery, page],
    queryFn: () =>
      adminApi.listSourceLogs({
        source: sourceFilter === 'all' ? undefined : sourceFilter,
        status: statusFilter === 'ALL' ? undefined : statusFilter,
        cached: cacheFilter === 'all' ? undefined : cacheFilter === 'cached',
        search: searchQuery.trim() || undefined,
        page,
        page_size: pageSize,
      }),
    refetchInterval: pollLogs,
  });

  // 3. Historical scheduler execution logs
  const {
    data: syncLogs = [],
    isLoading: isSyncLogsLoading,
    refetch: refetchSyncLogs,
  } = useQuery({
    queryKey: ['admin-sync-logs'],
    queryFn: () => adminApi.listSyncLogs(30),
    refetchInterval: pollSyncLogs,
  });

  // Mutations
  const resetBreakerMut = useMutation({
    mutationFn: (source: string) => adminApi.resetSourceBreaker(source),
    onSuccess: (res, source) => {
      qc.invalidateQueries({ queryKey: ['admin-sources-health'] });
      qc.invalidateQueries({ queryKey: ['admin-source-logs'] });
      onToast(`Circuit breaker reset for ${source.toUpperCase()}`);
    },
    onError: () => onToast('Failed to reset circuit breaker', 'err'),
  });

  const syncMut = useMutation({
    mutationFn: (job: 'all' | 'trending' | 'airing' | 'metadata') => adminApi.triggerSync(job),
    onSuccess: (res, job) => {
      qc.invalidateQueries({ queryKey: ['admin-sync-logs'] });
      qc.invalidateQueries({ queryKey: ['admin-sources-health'] });
      qc.invalidateQueries({ queryKey: ['admin-source-logs'] });
      onToast(`Sync "${job}": ${res.message}`);
    },
    onError: () => onToast('Failed to trigger sync job', 'err'),
  });

  const repairMut = useMutation({
    mutationFn: () => adminApi.repairMissingAssets(20),
    onSuccess: (res) => {
      qc.invalidateQueries({ queryKey: ['admin-analytics-overview'] });
      qc.invalidateQueries({ queryKey: ['admin-catalog'] });
      qc.invalidateQueries({ queryKey: ['admin-source-logs'] });
      onToast(`Scanned ${res.scanned} incomplete titles, repaired ${res.repaired}.`);
    },
    onError: () => onToast('Asset repair failed', 'err'),
  });

  const tagSyncMut = useMutation({
    mutationFn: () => adminApi.syncCatalogTags(),
    onSuccess: (res) => {
      qc.invalidateQueries({ queryKey: ['admin-source-logs'] });
      qc.invalidateQueries({ queryKey: ['admin-sources-health'] });
      onToast(`Synced ${res.synced_count} micro-trope tags from AniList.`);
    },
    onError: () => onToast('Tag taxonomy sync failed', 'err'),
  });

  const handleBackup = async () => {
    try {
      await adminApi.downloadBackup();
      onToast('SQLite database snapshot downloaded');
    } catch {
      onToast('Backup unavailable (supported on SQLite deployments)', 'err');
    }
  };

  const handleRefreshAll = () => {
    refetchHealth();
    refetchSourceLogs();
    refetchSyncLogs();
  };

  const isAnyFetching = isHealthFetching || isLogsFetching;
  const logModalRef = useRef<HTMLDivElement>(null);
  const logTitleId = useId();
  useDialogAccessibility({
    isOpen: Boolean(inspectedLog),
    onClose: () => setInspectedLog(null),
    containerRef: logModalRef,
  });

  // Parse request_meta safely
  const parsedInspectedMeta = useMemo(() => {
    if (!inspectedLog?.request_meta) return null;
    try {
      return JSON.parse(inspectedLog.request_meta);
    } catch {
      return inspectedLog.request_meta;
    }
  }, [inspectedLog]);

  return (
    <div className="space-y-6">
      {isHealthError && !healthData && (
        <ErrorStateCard
          title="Sync Telemetry Unavailable"
          message="Could not retrieve upstream ingestion health metrics or source circuit-breaker state."
          onRetry={handleRefreshAll}
        />
      )}
      {/* Top Header */}
      <div className="flex flex-col sm:flex-row sm:items-center justify-between gap-3">
        <div>
          <h2 className="text-xl font-bold tracking-tight text-slate-900 dark:text-slate-100">
            Upstream Ingestion, Source Diagnostics &amp; Telemetry
          </h2>
          <p className="text-xs text-slate-500 dark:text-slate-400 mt-0.5">
            Real-time observability for AniList GraphQL, IMDb/OMDb, Jikan/MAL, Kitsu, and background ingestion workers.
          </p>
        </div>

        <div className="flex items-center gap-2">
          {/* View Mode Toggle */}
          <div className="inline-flex rounded-lg border border-slate-200 dark:border-white/10 bg-slate-100 dark:bg-white/[0.04] p-0.5 text-xs font-semibold">
            <button
              onClick={() => setActiveTab('sources')}
              className={`inline-flex items-center gap-1.5 px-3 py-1.5 rounded-md transition ${
                activeTab === 'sources'
                  ? 'bg-white dark:bg-[#1a2234] text-orange-600 dark:text-orange-400 shadow-xs'
                  : 'text-slate-600 dark:text-slate-400 hover:text-slate-900 dark:hover:text-white'
              }`}
            >
              <IconActivity className="h-3.5 w-3.5" />
              Upstream Diagnostics
            </button>
            <button
              onClick={() => setActiveTab('jobs')}
              className={`inline-flex items-center gap-1.5 px-3 py-1.5 rounded-md transition ${
                activeTab === 'jobs'
                  ? 'bg-white dark:bg-[#1a2234] text-orange-600 dark:text-orange-400 shadow-xs'
                  : 'text-slate-600 dark:text-slate-400 hover:text-slate-900 dark:hover:text-white'
              }`}
            >
              <IconClock className="h-3.5 w-3.5" />
              Ingestion Jobs &amp; Backup
            </button>
          </div>

          <button
            onClick={handleRefreshAll}
            className="inline-flex items-center justify-center gap-1.5 rounded-lg border border-slate-200 dark:border-white/10 bg-white dark:bg-[#141b29] px-3.5 py-1.5 text-xs font-medium hover:bg-slate-50 dark:hover:bg-white/5 transition"
            title="Refresh telemetry"
          >
            <IconRefresh className={`h-3.5 w-3.5 ${isAnyFetching ? 'animate-spin text-orange-500' : ''}`} />
            <span className="hidden sm:inline">Refresh</span>
          </button>
        </div>
      </div>

      {/* Local DB Cache & Shielding Status Strip */}
      {healthData?.cache_shielding && (
        <div className="rounded-xl border border-emerald-500/30 bg-emerald-500/5 dark:bg-emerald-950/20 p-4 shadow-xs">
          <div className="flex flex-col md:flex-row md:items-center justify-between gap-4">
            <div className="flex items-center gap-3">
              <div className="h-10 w-10 rounded-xl bg-emerald-500/15 border border-emerald-500/30 flex items-center justify-center text-emerald-600 dark:text-emerald-400 shrink-0">
                <IconShield className="h-5 w-5" />
              </div>
              <div>
                <div className="flex items-center gap-2">
                  <h3 className="text-sm font-bold text-slate-900 dark:text-slate-100">
                    Local DB &amp; Cache Shielding Protection
                  </h3>
                  <span className="rounded-full bg-emerald-500/20 text-emerald-700 dark:text-emerald-300 border border-emerald-500/30 px-2 py-0.5 text-[10px] font-bold font-mono">
                    {healthData.cache_shielding.shielding_status}
                  </span>
                </div>
                <p className="text-xs text-slate-500 dark:text-slate-400 mt-0.5">
                  The application prioritizes local SQLite storage and Redis caching to prevent AniList rate limits and eliminate external latency.
                </p>
              </div>
            </div>

            <div className="flex items-center gap-6 sm:gap-8 pt-3 md:pt-0 border-t md:border-t-0 border-emerald-500/20">
              <div>
                <span className="text-[10px] uppercase font-bold tracking-wider text-slate-400 block">
                  Cache Hit Shield
                </span>
                <span className="text-xl font-bold font-mono text-emerald-600 dark:text-emerald-400">
                  {healthData.cache_shielding.cache_hit_rate}%
                </span>
              </div>
              <div>
                <span className="text-[10px] uppercase font-bold tracking-wider text-slate-400 block">
                  Cached Catalog
                </span>
                <span className="text-xl font-bold font-mono text-slate-900 dark:text-white">
                  {healthData.cache_shielding.total_cached_titles.toLocaleString()} <span className="text-xs text-slate-400 font-normal">titles</span>
                </span>
              </div>
              <div>
                <span className="text-[10px] uppercase font-bold tracking-wider text-slate-400 block">
                  24h Upstream Hits
                </span>
                <span className="text-xl font-bold font-mono text-slate-900 dark:text-white">
                  {healthData.cache_shielding.total_upstream_calls_24h.toLocaleString()}
                </span>
              </div>
            </div>
          </div>
        </div>
      )}

      {/* Upstream Provider Health & Circuit Breakers (Always Visible) */}
      <div className="space-y-2">
        <div className="flex items-center justify-between text-xs font-semibold uppercase tracking-wider text-slate-500 dark:text-slate-400 px-0.5">
          <span>Upstream Providers &amp; Circuit Breaker Status</span>
          <span className="text-[11px] font-normal normal-case text-slate-400">
            Auto-refreshed every 8s
          </span>
        </div>

        <div className="grid grid-cols-1 sm:grid-cols-2 lg:grid-cols-3 xl:grid-cols-6 gap-3">
          {sourcesList.map((src) => {
            const meta = SOURCE_BRAND_META[src.name] || {
              label: src.label,
              tag: 'Upstream',
              badgeCls: 'bg-slate-500/10 text-slate-700 dark:text-slate-300 border-slate-500/20',
              dotCls: 'bg-slate-500',
              description: '',
            };

            const isCircuitOpen = src.status === 'CIRCUIT_OPEN' || src.is_open;
            const isDegraded = src.status === 'DEGRADED';
            const isStandby = src.status === 'STANDBY' || src.status === 'DISABLED';
            const isHealthy = !isCircuitOpen && !isDegraded && !isStandby;

            const healthDotCls = isCircuitOpen
              ? 'bg-amber-500 animate-pulse'
              : isDegraded
              ? 'bg-rose-500'
              : isStandby
              ? 'bg-slate-400'
              : 'bg-emerald-500';

            return (
              <div
                key={src.name}
                className={`rounded-xl border p-3.5 flex flex-col justify-between gap-3 shadow-xs transition ${
                  isCircuitOpen
                    ? 'border-amber-500/50 bg-amber-50/50 dark:bg-amber-950/20 ring-1 ring-amber-500/30'
                    : isDegraded
                    ? 'border-rose-500/40 bg-rose-50/30 dark:bg-rose-950/10 ring-1 ring-rose-500/20'
                    : 'border-slate-200 dark:border-white/10 bg-white dark:bg-[#141b29]'
                }`}
              >
                <div>
                  <div className="flex items-start justify-between gap-2">
                    <div>
                      <div className="flex items-center gap-1.5">
                        <span className={`inline-block h-2 w-2 rounded-full ${healthDotCls}`} />
                        <span className="text-xs font-bold text-slate-900 dark:text-slate-100">
                          {meta.label}
                        </span>
                      </div>
                      <span className="text-[10px] text-slate-500 dark:text-slate-400 font-mono">
                        {meta.tag}
                      </span>
                    </div>

                    {/* Status Pill */}
                    {isCircuitOpen ? (
                      <span className="inline-flex items-center gap-1 rounded-full px-2 py-0.5 text-[10px] font-bold bg-amber-500/20 text-amber-600 dark:text-amber-400 border border-amber-500/40">
                        <IconAlertTriangle className="h-3 w-3" />
                        CIRCUIT OPEN
                      </span>
                    ) : isDegraded ? (
                      <span className="inline-flex items-center gap-1 rounded-full px-2 py-0.5 text-[10px] font-bold bg-rose-500/20 text-rose-600 dark:text-rose-400 border border-rose-500/40">
                        <IconXCircle className="h-3 w-3" />
                        DEGRADED
                      </span>
                    ) : isStandby ? (
                      <span className="inline-flex items-center gap-1 rounded-full px-2 py-0.5 text-[10px] font-bold bg-slate-500/10 text-slate-500 dark:text-slate-400 border border-slate-400/20">
                        STANDBY (SELF-HOSTED)
                      </span>
                    ) : (
                      <span className="inline-flex items-center gap-1 rounded-full px-2 py-0.5 text-[10px] font-bold bg-emerald-500/10 text-emerald-600 dark:text-emerald-400 border border-emerald-500/20">
                        <IconCheckCircle className="h-3 w-3" />
                        HEALTHY
                      </span>
                    )}
                  </div>

                  {/* 24h Telemetry Metrics */}
                  <div className="mt-3 grid grid-cols-2 gap-2 text-xs">
                    <div className="rounded-lg bg-slate-50 dark:bg-white/[0.03] p-1.5 border border-slate-100 dark:border-white/5">
                      <div className="text-[10px] text-slate-400">Success Rate</div>
                      <div className="font-mono font-bold text-slate-800 dark:text-slate-200">
                        {src.recent_success_rate.toFixed(1)}%
                      </div>
                    </div>
                    <div className="rounded-lg bg-slate-50 dark:bg-white/[0.03] p-1.5 border border-slate-100 dark:border-white/5">
                      <div className="text-[10px] text-slate-400">Avg Latency</div>
                      <div className="font-mono font-bold text-slate-800 dark:text-slate-200">
                        {src.avg_latency_ms ? `${src.avg_latency_ms}ms` : '—'}
                      </div>
                    </div>
                  </div>

                  {/* Counters */}
                  <div className="mt-2 flex items-center justify-between text-[11px] text-slate-500 dark:text-slate-400 pt-1 border-t border-slate-100 dark:border-white/5">
                    <span>24h Calls: <strong className="text-slate-700 dark:text-slate-300">{src.recent_total_calls}</strong></span>
                    <span className="flex items-center gap-1.5">
                      {src.recent_rate_limit_count > 0 && (
                        <span className="text-amber-500 font-semibold" title="HTTP 429 Too Many Requests">
                          {src.recent_rate_limit_count} 429s
                        </span>
                      )}
                      {src.recent_error_count > 0 && (
                        <span className="text-rose-500 font-semibold">
                          {src.recent_error_count} errs
                        </span>
                      )}
                      {src.recent_rate_limit_count === 0 && src.recent_error_count === 0 && (
                        <span className="text-emerald-500">0 errors</span>
                      )}
                    </span>
                  </div>
                </div>

                {/* Reset Breaker Button (only when tripped) or calm counter tag */}
                {src.name !== 'background_sync' && src.name !== 'local_db' && !isStandby && (
                  isCircuitOpen ? (
                    <button
                      disabled={resetBreakerMut.isPending}
                      onClick={() => resetBreakerMut.mutate(src.name)}
                      className="w-full inline-flex items-center justify-center gap-1 rounded-lg bg-amber-600 hover:bg-amber-500 text-white py-1.5 px-2 text-[11px] font-semibold transition shadow-xs disabled:opacity-50"
                    >
                      <IconZap className="h-3 w-3 fill-white" />
                      Reset Breaker ({src.failures}/{src.failure_threshold})
                    </button>
                  ) : src.failures > 0 ? (
                    <div className="w-full flex items-center justify-between rounded-lg bg-slate-100 dark:bg-white/[0.04] border border-slate-200/60 dark:border-white/5 py-1 px-2.5 text-[10px] text-slate-500 dark:text-slate-400">
                      <span>Transient Retries</span>
                      <span className="font-mono font-semibold text-amber-500">
                        {src.failures}/{src.failure_threshold} (Auto-clearing)
                      </span>
                    </div>
                  ) : null
                )}
              </div>
            );
          })}
        </div>
      </div>

      {/* Main Tab Content */}
      {activeTab === 'sources' ? (
        <div className="space-y-4">
          {/* Filter Toolbar */}
          <div className="rounded-xl border border-slate-200 dark:border-white/10 bg-white dark:bg-[#141b29] p-3.5 space-y-3 shadow-xs">
            {/* Row 1: Source Provider Selector */}
            <div className="flex flex-wrap items-center gap-1.5 text-xs">
              <span className="text-slate-400 font-medium mr-1 text-[11px] uppercase tracking-wider">
                Source:
              </span>
              {[
                { key: 'all', label: 'All Sources' },
                { key: 'local_db', label: 'Local DB & Cache' },
                { key: 'anilist', label: 'AniList GraphQL' },
                { key: 'imdb', label: 'IMDb / OMDb' },
                { key: 'jikan', label: 'Jikan (MAL)' },
                { key: 'kitsu', label: 'Kitsu' },
                { key: 'background_sync', label: 'Background Sync' },
              ].map((s) => (
                <button
                  key={s.key}
                  onClick={() => {
                    setSourceFilter(s.key);
                    setPage(1);
                  }}
                  className={`px-3 py-1.5 rounded-lg font-medium transition ${
                    sourceFilter === s.key
                      ? 'bg-orange-500 text-white font-semibold shadow-xs'
                      : 'bg-slate-100 dark:bg-white/[0.04] text-slate-600 dark:text-slate-300 hover:bg-slate-200 dark:hover:bg-white/10'
                  }`}
                >
                  {s.label}
                </button>
              ))}
            </div>

            {/* Row 2: Status Filter & Search */}
            <div className="flex flex-col sm:flex-row sm:items-center justify-between gap-2.5 pt-2 border-t border-slate-100 dark:border-white/5">
              <div className="flex flex-wrap items-center gap-1.5 text-xs">
                <span className="text-slate-400 font-medium mr-1 text-[11px] uppercase tracking-wider">
                  Status:
                </span>
                {[
                  { key: 'ALL', label: 'All Events' },
                  { key: 'ERRORS', label: 'Errors Only' },
                  { key: 'RATE_LIMITED', label: 'Rate Limits (429)' },
                  { key: 'SUCCESS', label: 'Successes' },
                ].map((st) => (
                  <button
                    key={st.key}
                    onClick={() => {
                      setStatusFilter(st.key as any);
                      setPage(1);
                    }}
                    className={`px-2.5 py-1 rounded-md text-xs transition ${
                      statusFilter === st.key
                        ? 'bg-slate-800 dark:bg-white text-white dark:text-slate-900 font-semibold'
                        : 'text-slate-600 dark:text-slate-400 hover:bg-slate-100 dark:hover:bg-white/5'
                    }`}
                  >
                    {st.label}
                  </button>
                ))}

                <span className="text-slate-300 dark:text-white/10 mx-1.5">|</span>
                <span className="text-slate-400 font-medium mr-1 text-[11px] uppercase tracking-wider">
                  Cache:
                </span>
                {[
                  { key: 'all', label: 'All' },
                  { key: 'cached', label: 'Cached Only' },
                  { key: 'network', label: 'Network Only' },
                ].map((c) => (
                  <button
                    key={c.key}
                    onClick={() => {
                      setCacheFilter(c.key as any);
                      setPage(1);
                    }}
                    className={`px-2.5 py-1 rounded-md text-xs transition ${
                      cacheFilter === c.key
                        ? 'bg-slate-800 dark:bg-white text-white dark:text-slate-900 font-semibold'
                        : 'text-slate-600 dark:text-slate-400 hover:bg-slate-100 dark:hover:bg-white/5'
                    }`}
                  >
                    {c.label}
                  </button>
                ))}
              </div>

              {/* Search box */}
              <div className="relative w-full sm:w-80">
                <IconSearchMinimal className="absolute left-2.5 top-1/2 -translate-y-1/2 h-3.5 w-3.5 text-slate-400" />
                <input
                  type="text"
                  aria-label="Search sync logs by title, ID, or error"
                  value={searchQuery}
                  onChange={(e) => {
                    setSearchQuery(e.target.value);
                    setPage(1);
                  }}
                  placeholder="Search title, ID (e.g. mal:5114), or error..."
                  className="w-full pl-8 pr-7 py-1.5 rounded-lg border border-slate-200 dark:border-white/10 bg-slate-50 dark:bg-white/[0.02] text-xs placeholder:text-slate-400 focus:outline-none focus:ring-1 focus:ring-orange-500"
                />
                {searchQuery && (
                  <button
                    type="button"
                    aria-label="Clear sync log search"
                    onClick={() => setSearchQuery('')}
                    className="absolute right-2 top-1/2 -translate-y-1/2 text-slate-400 hover:text-slate-600"
                  >
                    <IconX className="h-3.5 w-3.5" />
                  </button>
                )}
              </div>
            </div>
          </div>

          {/* Diagnostic Log Table */}
          <div className="rounded-xl border border-slate-200 dark:border-white/10 bg-white dark:bg-[#141b29] overflow-hidden shadow-xs">
            <div className="px-4 py-3 border-b border-slate-200 dark:border-white/10 flex items-center justify-between text-xs">
              <span className="font-semibold text-slate-900 dark:text-slate-100">
                Upstream Request &amp; Error Diagnostic Stream
                {sourceLogsData && ` (${sourceLogsData.total} events recorded)`}
              </span>
              {isLogsFetching && (
                <span className="text-[11px] text-orange-500 inline-flex items-center gap-1 font-medium">
                  <IconRefresh className="h-3 w-3 animate-spin" /> Fetching latest logs...
                </span>
              )}
            </div>

            <div
              tabIndex={0}
              role="region"
              aria-label="Upstream source logs table"
              className="overflow-x-auto focus:outline-none focus:ring-1 focus:ring-orange-500/50"
            >
              <table className="w-full text-left border-collapse text-xs">
                <thead>
                  <tr className="border-b border-slate-200 dark:border-white/10 bg-slate-50/70 dark:bg-white/[0.02] text-[11px] font-semibold uppercase tracking-wider text-slate-500 dark:text-slate-400">
                    <th className="px-4 py-2.5">Source</th>
                    <th className="px-4 py-2.5">Operation</th>
                    <th className="px-4 py-2.5">Identifier / Target</th>
                    <th className="px-4 py-2.5">Status</th>
                    <th className="px-4 py-2.5">Cached</th>
                    <th className="px-4 py-2.5">HTTP</th>
                    <th className="px-4 py-2.5">Latency</th>
                    <th className="px-4 py-2.5">Diagnostic Details / Error</th>
                    <th className="px-4 py-2.5">Timestamp</th>
                    <th className="px-4 py-2.5 text-right">Inspect</th>
                  </tr>
                </thead>
                <tbody className="divide-y divide-slate-100 dark:divide-white/5 font-sans">
                  {isLogsLoading ? (
                    <tr>
                      <td colSpan={10} className="px-4 py-12 text-center text-slate-400">
                        <IconRefresh className="h-5 w-5 animate-spin mx-auto text-orange-500 mb-2" />
                        Loading upstream source diagnostics...
                      </td>
                    </tr>
                  ) : !sourceLogsData || sourceLogsData.items.length === 0 ? (
                    <tr>
                      <td colSpan={10} className="px-4 py-12 text-center text-slate-400">
                        <IconBug className="h-6 w-6 mx-auto text-slate-300 dark:text-slate-600 mb-2" />
                        No diagnostic logs match your current filters.
                      </td>
                    </tr>
                  ) : (
                    sourceLogsData.items.map((item) => {
                      const meta = SOURCE_BRAND_META[item.source] || {
                        label: item.source,
                        tag: '',
                        badgeCls: 'bg-slate-500/10 text-slate-700 dark:text-slate-300 border-slate-500/20',
                      };

                      const isSuccess = item.status === 'SUCCESS';
                      const isRateLimit = item.status === 'RATE_LIMITED';
                      const isCircuitOpen = item.status === 'CIRCUIT_OPEN';
                      const isTimeout = item.status === 'TIMEOUT';
                      const isFailed = !isSuccess && !isRateLimit && !isCircuitOpen && !isTimeout;

                      return (
                        <tr
                          key={item.id}
                          className="hover:bg-slate-50/80 dark:hover:bg-white/[0.02] transition"
                        >
                          {/* Source */}
                          <td className="px-4 py-2.5">
                            <span
                              className={`inline-flex items-center rounded-md border px-2 py-0.5 text-[11px] font-semibold ${meta.badgeCls}`}
                            >
                              {meta.label}
                            </span>
                          </td>

                          {/* Operation */}
                          <td className="px-4 py-2.5 font-mono text-[11px] text-slate-800 dark:text-slate-200">
                            <button
                              type="button"
                              onClick={() => setInspectedLog(item)}
                              className="text-left font-mono hover:text-orange-500 hover:underline focus:underline cursor-pointer"
                            >
                              {item.action}
                            </button>
                          </td>

                          {/* Identifier / Target */}
                          <td className="px-4 py-2.5 font-mono text-[11px] max-w-[160px] truncate text-slate-600 dark:text-slate-400" title={item.item_identifier || ''}>
                            {item.item_identifier || '—'}
                          </td>

                          {/* Status */}
                          <td className="px-4 py-2.5">
                            {isSuccess ? (
                              <span className="inline-flex items-center gap-1 text-emerald-600 dark:text-emerald-400 font-semibold text-[11px]">
                                <IconCheckCircle className="h-3 w-3" />
                                SUCCESS
                              </span>
                            ) : isRateLimit ? (
                              <span className="inline-flex items-center gap-1 text-amber-600 dark:text-amber-400 font-semibold text-[11px]">
                                <IconAlertTriangle className="h-3 w-3" />
                                429 RATE LIMIT
                              </span>
                            ) : isCircuitOpen ? (
                              <span className="inline-flex items-center gap-1 text-purple-600 dark:text-purple-400 font-semibold text-[11px]">
                                <IconShield className="h-3 w-3" />
                                CIRCUIT OPEN
                              </span>
                            ) : isTimeout ? (
                              <span className="inline-flex items-center gap-1 text-rose-500 font-semibold text-[11px]">
                                <IconClock className="h-3 w-3" />
                                TIMEOUT
                              </span>
                            ) : (
                              <span className="inline-flex items-center gap-1 text-rose-600 dark:text-rose-400 font-semibold text-[11px]">
                                <IconXCircle className="h-3 w-3" />
                                FAILED
                              </span>
                            )}
                          </td>

                          {/* Cached Status */}
                          <td className="px-4 py-2.5">
                            {item.is_cached ? (
                              <span
                                className="inline-flex items-center gap-1.5 rounded-md px-2 py-0.5 text-[10px] font-bold bg-emerald-500/10 text-emerald-600 dark:text-emerald-400 border border-emerald-500/20"
                                title="Served from Redis/Memory cache or local DB layer"
                              >
                                <span className="h-1.5 w-1.5 rounded-full bg-emerald-500" />
                                CACHED
                              </span>
                            ) : (
                              <span
                                className="inline-flex items-center gap-1.5 rounded-md px-2 py-0.5 text-[10px] font-bold bg-slate-500/10 text-slate-500 dark:text-slate-400 border border-slate-400/20"
                                title="Live upstream network call"
                              >
                                <span className="h-1.5 w-1.5 rounded-full bg-slate-400" />
                                NETWORK
                              </span>
                            )}
                          </td>

                          {/* HTTP Code */}
                          <td className="px-4 py-2.5 font-mono">
                            {item.http_status ? (
                              <span
                                className={`rounded px-1.5 py-0.5 text-[10px] font-bold ${
                                  item.http_status === 200
                                    ? 'bg-emerald-500/10 text-emerald-600 dark:text-emerald-400'
                                    : item.http_status === 429
                                    ? 'bg-amber-500/20 text-amber-600 dark:text-amber-400'
                                    : 'bg-rose-500/15 text-rose-600 dark:text-rose-400'
                                }`}
                              >
                                {item.http_status}
                              </span>
                            ) : (
                              <span className="text-slate-400">—</span>
                            )}
                          </td>

                          {/* Latency */}
                          <td className="px-4 py-2.5 font-mono tabular-nums text-[11px]">
                            {item.latency_ms !== null ? (
                              <span
                                className={
                                  item.latency_ms > 800
                                    ? 'text-rose-500'
                                    : item.latency_ms > 350
                                    ? 'text-amber-500'
                                    : 'text-slate-600 dark:text-slate-300'
                                }
                              >
                                {item.latency_ms}ms
                              </span>
                            ) : (
                              <span className="text-slate-400">—</span>
                            )}
                          </td>

                          {/* Diagnostic Details / Error */}
                          <td className="px-4 py-2.5 max-w-xs truncate text-slate-500 dark:text-slate-400 text-[11px]">
                            {item.error_message ? (
                              <span className="text-rose-600 dark:text-rose-400 font-medium">
                                {item.error_message}
                              </span>
                            ) : (
                              <span className="text-slate-400">OK</span>
                            )}
                          </td>

                          {/* Timestamp */}
                          <td className="px-4 py-2.5 whitespace-nowrap text-[11px]">
                            <div title={formatUtcAndLocalTooltip(item.created_at)} className="flex flex-col">
                              <span className="font-semibold text-slate-700 dark:text-slate-200">
                                {formatSmartDateTime(item.created_at, { showSeconds: true })}
                              </span>
                              <span className="text-[10px] text-slate-400 font-mono">
                                {formatRelativeTime(item.created_at)}
                              </span>
                            </div>
                          </td>

                          {/* Inspect action */}
                          <td className="px-4 py-2.5 text-right">
                            <button
                              onClick={(e) => {
                                e.stopPropagation();
                                setInspectedLog(item);
                              }}
                              className="rounded px-2 py-1 text-[11px] font-semibold text-orange-600 dark:text-orange-400 hover:bg-orange-50 dark:hover:bg-orange-500/10 transition"
                            >
                              Inspect
                            </button>
                          </td>
                        </tr>
                      );
                    })
                  )}
                </tbody>
              </table>
            </div>

            {/* Pagination Controls */}
            {sourceLogsData && sourceLogsData.pages > 1 && (
              <div className="px-4 py-3 border-t border-slate-200 dark:border-white/10 flex items-center justify-between text-xs text-slate-500">
                <div>
                  Showing {Math.min(sourceLogsData.total, (page - 1) * pageSize + 1)}–
                  {Math.min(sourceLogsData.total, page * pageSize)} of {sourceLogsData.total} logs
                </div>

                <div className="flex items-center gap-1.5">
                  <button
                    disabled={page <= 1}
                    onClick={() => setPage((p) => Math.max(1, p - 1))}
                    className="inline-flex items-center gap-1 px-2.5 py-1 rounded-md border border-slate-200 dark:border-white/10 hover:bg-slate-50 dark:hover:bg-white/5 disabled:opacity-40"
                  >
                    <IconChevronLeft className="h-3.5 w-3.5" /> Previous
                  </button>
                  <span className="px-2 font-mono font-semibold">
                    {page} / {sourceLogsData.pages}
                  </span>
                  <button
                    disabled={page >= sourceLogsData.pages}
                    onClick={() => setPage((p) => Math.min(sourceLogsData.pages, p + 1))}
                    className="inline-flex items-center gap-1 px-2.5 py-1 rounded-md border border-slate-200 dark:border-white/10 hover:bg-slate-50 dark:hover:bg-white/5 disabled:opacity-40"
                  >
                    Next <IconChevronRight className="h-3.5 w-3.5" />
                  </button>
                </div>
              </div>
            )}
          </div>
        </div>
      ) : (
        /* Jobs & Recovery Tab (Existing Functionality Preserved & Upgraded) */
        <div className="space-y-6">
          {/* Job Trigger Cards */}
          <div className="grid grid-cols-1 sm:grid-cols-2 xl:grid-cols-3 2xl:grid-cols-6 gap-3">
            {(
              [
                { job: 'all', title: 'Full Ingestion', desc: 'Trending + Airing + Metadata cycle' },
                { job: 'trending', title: 'Trending Sync', desc: 'Top trending AniList showcase' },
                { job: 'airing', title: 'Airing Schedule', desc: 'Next-episode broadcast times' },
                { job: 'metadata', title: 'Background Sweep', desc: 'Bulk catalog enrichment task' },
              ] as const
            ).map((item) => (
              <div
                key={item.job}
                className="rounded-xl border border-slate-200 dark:border-white/10 bg-white dark:bg-[#141b29] p-4 h-full flex flex-col justify-between gap-3 shadow-xs"
              >
                <div>
                  <div className="text-sm font-semibold">{item.title}</div>
                  <p className="text-[11px] text-slate-500 dark:text-slate-400 mt-0.5">{item.desc}</p>
                </div>
                <button
                  disabled={syncMut.isPending}
                  onClick={() => syncMut.mutate(item.job)}
                  className="inline-flex items-center justify-center gap-1.5 rounded-lg bg-orange-600 hover:bg-orange-500 disabled:opacity-50 text-white py-1.5 text-xs font-semibold transition shadow-xs"
                >
                  <IconPlay className="h-3.5 w-3.5 fill-white" /> Run Now
                </button>
              </div>
            ))}

            <div className="rounded-xl border border-slate-200 dark:border-white/10 bg-white dark:bg-[#141b29] p-4 h-full flex flex-col justify-between gap-3 shadow-xs">
              <div>
                <div className="text-sm font-semibold">Tag Taxonomy Sync</div>
                <p className="text-[11px] text-slate-500 dark:text-slate-400 mt-0.5">
                  Refresh AniList MediaTagCollection micro-tropes &amp; categories
                </p>
              </div>
              <button
                disabled={tagSyncMut.isPending}
                onClick={() => tagSyncMut.mutate()}
                className="inline-flex items-center justify-center gap-1.5 rounded-lg border border-indigo-500/40 bg-indigo-500/10 hover:bg-indigo-500/20 disabled:opacity-50 text-indigo-600 dark:text-indigo-300 py-1.5 text-xs font-semibold transition"
              >
                <IconRefresh className={`h-3.5 w-3.5 ${tagSyncMut.isPending ? 'animate-spin' : ''}`} />{' '}
                {tagSyncMut.isPending ? 'Syncing...' : 'Sync Tags'}
              </button>
            </div>

            <div className="rounded-xl border border-slate-200 dark:border-white/10 bg-white dark:bg-[#141b29] p-4 h-full flex flex-col justify-between gap-3 shadow-xs">
              <div>
                <div className="text-sm font-semibold">Assets &amp; DB Backup</div>
                <p className="text-[11px] text-slate-500 dark:text-slate-400 mt-0.5">
                  Heal missing covers/banners or download SQLite snapshot
                </p>
              </div>
              <div className="flex gap-2">
                <button
                  disabled={repairMut.isPending}
                  onClick={() => repairMut.mutate()}
                  className="flex-1 inline-flex items-center justify-center gap-1 rounded-lg border border-orange-500/40 bg-orange-500/10 text-orange-600 dark:text-orange-300 py-1.5 text-xs font-semibold hover:bg-orange-500/20 transition"
                >
                  <IconWrench className="h-3.5 w-3.5 text-orange-500" /> Repair
                </button>
                <button
                  onClick={handleBackup}
                  className="flex-1 inline-flex items-center justify-center gap-1 rounded-lg border border-sky-500/40 bg-sky-500/10 text-sky-600 dark:text-sky-300 py-1.5 text-xs font-semibold hover:bg-sky-500/20 transition"
                >
                  <IconDownload className="h-3.5 w-3.5" /> Backup
                </button>
              </div>
            </div>
          </div>

          {/* Execution History */}
          <div className="rounded-xl border border-slate-200 dark:border-white/10 bg-white dark:bg-[#141b29] overflow-hidden shadow-xs">
            <div className="px-4 py-3 border-b border-slate-200 dark:border-white/10 text-sm font-semibold">
              Recent In-Process Worker Executions ({syncLogs.length})
            </div>
            <div
              tabIndex={0}
              role="region"
              aria-label="Sync telemetry execution history table"
              className="overflow-x-auto focus:outline-none focus:ring-1 focus:ring-orange-500/50"
            >
              <table className="w-full text-left border-collapse text-xs">
                <thead>
                  <tr className="border-b border-slate-200 dark:border-white/10 bg-slate-50/70 dark:bg-white/[0.02] text-[11px] font-semibold uppercase tracking-wider text-slate-500 dark:text-slate-400">
                    <th className="px-4 py-2.5">Job</th>
                    <th className="px-4 py-2.5">Status</th>
                    <th className="px-4 py-2.5">Items Synced</th>
                    <th className="px-4 py-2.5">Started</th>
                    <th className="px-4 py-2.5">Notes / Error</th>
                  </tr>
                </thead>
                <tbody className="divide-y divide-slate-100 dark:divide-white/5">
                  {isSyncLogsLoading ? (
                    <tr>
                      <td colSpan={5} className="px-4 py-8 text-center text-slate-400">
                        Loading sync telemetry...
                      </td>
                    </tr>
                  ) : syncLogs.length === 0 ? (
                    <tr>
                      <td colSpan={5} className="px-4 py-8 text-center text-slate-400">
                        No background worker executions recorded yet.
                      </td>
                    </tr>
                  ) : (
                    syncLogs.map((log) => {
                      const statusUpper = (log.status || '').toUpperCase();
                      const isSuccess = statusUpper === 'SUCCESS';
                      const isRunning = statusUpper === 'RUNNING';

                      return (
                        <tr key={log.id}>
                          <td className="px-4 py-2.5 font-mono font-semibold">{log.job_name}</td>
                          <td className="px-4 py-2.5">
                            {isSuccess ? (
                              <span className="inline-flex items-center gap-1.5 text-emerald-600 dark:text-emerald-400 font-semibold font-mono text-[11px]">
                                <IconCheckCircle className="h-3.5 w-3.5 text-emerald-500" />
                                SUCCESS
                              </span>
                            ) : isRunning ? (
                              <span className="inline-flex items-center gap-1.5 text-sky-600 dark:text-sky-400 font-semibold font-mono text-[11px]">
                                <IconRefresh className="h-3.5 w-3.5 animate-spin text-sky-500" />
                                RUNNING
                              </span>
                            ) : (
                              <span className="inline-flex items-center gap-1.5 text-rose-600 dark:text-rose-400 font-semibold font-mono text-[11px]">
                                <IconAlertTriangle className="h-3.5 w-3.5 text-rose-500" />
                                {log.status}
                              </span>
                            )}
                          </td>
                          <td className="px-4 py-2.5 font-mono tabular-nums">{log.items_synced}</td>
                          <td className="px-4 py-2.5 text-slate-400 font-mono text-[11px]">
                            {new Date(log.started_at).toLocaleString()}
                          </td>
                          <td className={`px-4 py-2.5 max-w-xs truncate ${log.error_msg ? 'text-rose-500 font-medium' : 'text-slate-400 font-mono'}`}>
                            {log.error_msg || '—'}
                          </td>
                        </tr>
                      );
                    })
                  )}
                </tbody>
              </table>
            </div>
          </div>
        </div>
      )}

      {/* Inspect Log Drawer / Modal */}
      {inspectedLog && createPortal(
        <div
          ref={logModalRef}
          role="dialog"
          aria-modal="true"
          aria-labelledby={logTitleId}
          tabIndex={-1}
          className="fixed inset-0 z-50 flex items-center justify-center p-4 bg-black/60 backdrop-blur-xs"
          onMouseDown={(e) => {
            if (e.target === e.currentTarget) setInspectedLog(null);
          }}
        >
          <div className="glass-surface-overlay relative w-full max-w-2xl max-h-[85vh] rounded-2xl border border-slate-200/80 dark:border-white/10 p-6 flex flex-col gap-4 overflow-hidden animate-in fade-in zoom-in-95 duration-150">
            {/* Header */}
            <div className="flex items-start justify-between border-b border-slate-100 dark:border-white/10 pb-4">
              <div className="space-y-1">
                <div className="flex items-center gap-2">
                  <span
                    className={`inline-flex items-center rounded-md border px-2.5 py-0.5 text-xs font-bold ${
                      SOURCE_BRAND_META[inspectedLog.source]?.badgeCls || 'bg-slate-100 text-slate-700'
                    }`}
                  >
                    {SOURCE_BRAND_META[inspectedLog.source]?.label || inspectedLog.source}
                  </span>
                  <h3 id={logTitleId} className="text-sm font-mono font-semibold text-slate-900 dark:text-slate-100">
                    {inspectedLog.action}
                  </h3>
                </div>
                <div className="text-xs text-slate-500">
                  Target: <strong className="font-mono text-slate-700 dark:text-slate-300">{inspectedLog.item_identifier || 'None'}</strong>
                </div>
              </div>

              <button
                type="button"
                aria-label="Close sync log inspector"
                onClick={() => setInspectedLog(null)}
                className="rounded-lg p-1 text-slate-400 hover:text-slate-600 dark:hover:text-white hover:bg-slate-100 dark:hover:bg-white/5 transition"
              >
                <IconX className="h-5 w-5" />
              </button>
            </div>

            {/* Modal Body */}
            <div className="space-y-4 overflow-y-auto pr-1 text-xs">
              {/* Status summary banner */}
              <div className="grid grid-cols-2 sm:grid-cols-4 gap-2">
                <div className="rounded-lg border border-slate-100 dark:border-white/5 bg-slate-50 dark:bg-white/[0.02] p-2.5">
                  <div className="text-[10px] text-slate-400">Status</div>
                  <div className="font-semibold text-sm mt-0.5">
                    {inspectedLog.status}
                  </div>
                </div>
                <div className="rounded-lg border border-slate-100 dark:border-white/5 bg-slate-50 dark:bg-white/[0.02] p-2.5">
                  <div className="text-[10px] text-slate-400">Cache Origin</div>
                  <div className="font-semibold text-sm mt-0.5">
                    {inspectedLog.is_cached ? (
                      <span className="text-emerald-600 dark:text-emerald-400 font-bold">Cached (Hit)</span>
                    ) : (
                      <span className="text-slate-500 dark:text-slate-400 font-medium">Network Upstream</span>
                    )}
                  </div>
                </div>
                <div className="rounded-lg border border-slate-100 dark:border-white/5 bg-slate-50 dark:bg-white/[0.02] p-2.5">
                  <div className="text-[10px] text-slate-400">HTTP Status Code</div>
                  <div className="font-mono font-semibold text-sm mt-0.5">
                    {inspectedLog.http_status || 'N/A'}
                  </div>
                </div>
                <div className="rounded-lg border border-slate-100 dark:border-white/5 bg-slate-50 dark:bg-white/[0.02] p-2.5">
                  <div className="text-[10px] text-slate-400">Latency</div>
                  <div className="font-mono font-semibold text-sm mt-0.5">
                    {inspectedLog.latency_ms !== null && inspectedLog.latency_ms !== undefined ? `${inspectedLog.latency_ms} ms` : 'N/A'}
                  </div>
                </div>
              </div>

              {/* Error Callout */}
              {inspectedLog.error_message && (
                <div className="rounded-xl border border-rose-500/30 bg-rose-500/10 p-3 text-rose-700 dark:text-rose-300 space-y-1">
                  <div className="font-semibold text-xs flex items-center gap-1.5">
                    <IconXCircle className="h-4 w-4 text-rose-500" />
                    Upstream Failure Reason / Error Message
                  </div>
                  <pre className="font-mono text-[11px] whitespace-pre-wrap break-all pl-5">
                    {inspectedLog.error_message}
                  </pre>
                </div>
              )}

              {/* Actionable Diagnostic Recommendation */}
              <div className="rounded-xl border border-sky-500/20 bg-sky-500/5 p-3 text-sky-800 dark:text-sky-300 space-y-1">
                <div className="font-semibold text-xs flex items-center gap-1.5">
                  <IconShield className="h-3.5 w-3.5 text-sky-500" />
                  Diagnostic Recommendation &amp; Solution
                </div>
                <p className="text-[11px] pl-5 text-slate-600 dark:text-slate-400">
                  {inspectedLog.source === 'local_db'
                    ? 'Local query executed against SQLite database / cache shielding layer. Fast local execution verified.'
                    : inspectedLog.status === 'RATE_LIMITED'
                    ? 'The upstream provider returned HTTP 429. The internal client is rate-limiting subsequent calls. Check the provider card above; if the circuit breaker opened, it will auto-reset after cooldown, or you can manually click "Reset Breaker".'
                    : inspectedLog.status === 'CIRCUIT_OPEN'
                    ? 'Requests to this upstream were paused because the failure threshold was exceeded. Click "Reset Breaker" on the provider card above once the provider is reachable.'
                    : inspectedLog.http_status === 404
                    ? 'The requested anime ID or title does not exist in the upstream database. Verify the target identifier or query string.'
                    : inspectedLog.error_message
                    ? 'Inspect the error details and ensure the local network connection can reach the target upstream URL.'
                    : 'Request completed successfully without warnings or throttling.'}
                </p>
              </div>

              {/* Request Metadata / JSON Payload */}
              {parsedInspectedMeta && (
                <div className="space-y-1.5">
                  <div className="font-semibold text-slate-700 dark:text-slate-300 text-xs">
                    Captured Request Metadata
                  </div>
                  <pre className="p-3 rounded-xl border border-slate-200 dark:border-white/10 bg-slate-900 text-slate-100 font-mono text-[11px] overflow-x-auto max-h-48 scrollbar-none">
                    {typeof parsedInspectedMeta === 'object'
                      ? JSON.stringify(parsedInspectedMeta, null, 2)
                      : String(parsedInspectedMeta)}
                  </pre>
                </div>
              )}

              {/* Timestamp */}
              <div className="text-[11px] text-slate-400 pt-2 border-t border-slate-100 dark:border-white/5 flex justify-between">
                <span>Recorded: {new Date(inspectedLog.created_at).toLocaleString()}</span>
                <span>Log ID #{inspectedLog.id}</span>
              </div>
            </div>

            {/* Footer */}
            <div className="flex justify-end pt-2 border-t border-slate-100 dark:border-white/10">
              <button
                onClick={() => setInspectedLog(null)}
                className="px-4 py-1.5 rounded-lg bg-slate-100 dark:bg-white/10 hover:bg-slate-200 dark:hover:bg-white/20 text-xs font-semibold text-slate-800 dark:text-white transition"
              >
                Close
              </button>
            </div>
          </div>
        </div>,
        document.body
      )}
    </div>
  );
};
