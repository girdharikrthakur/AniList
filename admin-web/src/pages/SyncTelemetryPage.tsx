import React, { useState, useMemo } from 'react';
import { useMutation, useQuery, useQueryClient } from '@tanstack/react-query';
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
import type { SourceHealthItem, SourceLogItem } from '../types/admin';

interface SyncTelemetryPageProps {
  onToast: (msg: string, tone?: 'ok' | 'err') => void;
}

const SOURCE_BRAND_META: Record<
  string,
  { label: string; tag: string; badgeCls: string; dotCls: string; description: string }
> = {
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
    tag: 'REST v4',
    badgeCls: 'bg-rose-500/10 text-rose-700 dark:text-rose-300 border-rose-500/20',
    dotCls: 'bg-rose-500',
    description: 'Theme songs (OP/ED), relations, gallery pictures & episode indices',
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

export const SyncTelemetryPage: React.FC<SyncTelemetryPageProps> = ({ onToast }) => {
  const qc = useQueryClient();

  // Active view mode: 'sources' (fine-grained upstream diagnostics) vs 'jobs' (APScheduler cron jobs & recovery)
  const [activeTab, setActiveTab] = useState<'sources' | 'jobs'>('sources');

  // Diagnostic filters
  const [sourceFilter, setSourceFilter] = useState<string>('all');
  const [statusFilter, setStatusFilter] = useState<'ALL' | 'ERRORS' | 'RATE_LIMITED' | 'SUCCESS'>('ALL');
  const [searchQuery, setSearchQuery] = useState<string>('');
  const [page, setPage] = useState<number>(1);
  const pageSize = 50;

  // Selected log for detailed inspection drawer
  const [inspectedLog, setInspectedLog] = useState<SourceLogItem | null>(null);

  // 1. Upstream sources health query (poll every 8 seconds)
  const {
    data: healthData,
    isLoading: isHealthLoading,
    refetch: refetchHealth,
    isFetching: isHealthFetching,
  } = useQuery({
    queryKey: ['admin-sources-health'],
    queryFn: () => adminApi.getSourcesHealth(),
    refetchInterval: 8_000,
  });

  // 2. Paginated fine-grained source logs query
  const {
    data: sourceLogsData,
    isLoading: isLogsLoading,
    refetch: refetchSourceLogs,
    isFetching: isLogsFetching,
  } = useQuery({
    queryKey: ['admin-source-logs', sourceFilter, statusFilter, searchQuery, page],
    queryFn: () =>
      adminApi.listSourceLogs({
        source: sourceFilter === 'all' ? undefined : sourceFilter,
        status: statusFilter === 'ALL' ? undefined : statusFilter,
        search: searchQuery.trim() || undefined,
        page,
        page_size: pageSize,
      }),
    refetchInterval: 10_000,
  });

  // 3. Historical scheduler execution logs
  const {
    data: syncLogs = [],
    isLoading: isSyncLogsLoading,
    refetch: refetchSyncLogs,
  } = useQuery({
    queryKey: ['admin-sync-logs'],
    queryFn: () => adminApi.listSyncLogs(30),
    refetchInterval: 12_000,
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

      {/* Upstream Provider Health & Circuit Breakers (Always Visible) */}
      <div className="space-y-2">
        <div className="flex items-center justify-between text-xs font-semibold uppercase tracking-wider text-slate-500 dark:text-slate-400 px-0.5">
          <span>Upstream Providers &amp; Circuit Breaker Status</span>
          <span className="text-[11px] font-normal normal-case text-slate-400">
            Auto-refreshed every 8s
          </span>
        </div>

        <div className="grid grid-cols-1 sm:grid-cols-2 lg:grid-cols-3 xl:grid-cols-5 gap-3">
          {(healthData?.sources || [
            { name: 'anilist', label: 'AniList GraphQL', status: 'HEALTHY', is_open: false, failures: 0, failure_threshold: 5, reset_timeout_seconds: 60, recent_success_rate: 100, recent_total_calls: 0, recent_error_count: 0, recent_rate_limit_count: 0, avg_latency_ms: null, last_request_at: null, last_error_message: null },
            { name: 'imdb', label: 'IMDb / OMDb Gateway', status: 'HEALTHY', is_open: false, failures: 0, failure_threshold: 5, reset_timeout_seconds: 60, recent_success_rate: 100, recent_total_calls: 0, recent_error_count: 0, recent_rate_limit_count: 0, avg_latency_ms: null, last_request_at: null, last_error_message: null },
            { name: 'jikan', label: 'MyAnimeList (Jikan v4)', status: 'HEALTHY', is_open: false, failures: 0, failure_threshold: 5, reset_timeout_seconds: 60, recent_success_rate: 100, recent_total_calls: 0, recent_error_count: 0, recent_rate_limit_count: 0, avg_latency_ms: null, last_request_at: null, last_error_message: null },
            { name: 'kitsu', label: 'Kitsu Anime API', status: 'HEALTHY', is_open: false, failures: 0, failure_threshold: 5, reset_timeout_seconds: 60, recent_success_rate: 100, recent_total_calls: 0, recent_error_count: 0, recent_rate_limit_count: 0, avg_latency_ms: null, last_request_at: null, last_error_message: null },
            { name: 'background_sync', label: 'Internal Scheduler', status: 'HEALTHY', is_open: false, failures: 0, failure_threshold: 5, reset_timeout_seconds: 60, recent_success_rate: 100, recent_total_calls: 0, recent_error_count: 0, recent_rate_limit_count: 0, avg_latency_ms: null, last_request_at: null, last_error_message: null },
          ] as SourceHealthItem[]).map((src) => {
            const meta = SOURCE_BRAND_META[src.name] || {
              label: src.label,
              tag: 'Upstream',
              badgeCls: 'bg-slate-500/10 text-slate-700 dark:text-slate-300 border-slate-500/20',
              dotCls: 'bg-slate-500',
              description: '',
            };

            const isCircuitOpen = src.status === 'CIRCUIT_OPEN' || src.is_open;
            const isDegraded = src.status === 'DEGRADED';
            const isHealthy = !isCircuitOpen && !isDegraded;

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
                        <span className={`inline-block h-2 w-2 rounded-full ${meta.dotCls}`} />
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

                {/* Reset Breaker Button (enabled when tripped or failures recorded) */}
                {src.name !== 'background_sync' && (isCircuitOpen || src.failures > 0) && (
                  <button
                    disabled={resetBreakerMut.isPending}
                    onClick={() => resetBreakerMut.mutate(src.name)}
                    className="w-full inline-flex items-center justify-center gap-1 rounded-lg bg-amber-600 hover:bg-amber-500 text-white py-1 px-2 text-[11px] font-semibold transition shadow-xs disabled:opacity-50"
                  >
                    <IconZap className="h-3 w-3 fill-white" />
                    Reset Breaker ({src.failures}/{src.failure_threshold})
                  </button>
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
              </div>

              {/* Search box */}
              <div className="relative w-full sm:w-80">
                <IconSearchMinimal className="absolute left-2.5 top-1/2 -translate-y-1/2 h-3.5 w-3.5 text-slate-400" />
                <input
                  type="text"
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
                      <td colSpan={9} className="px-4 py-12 text-center text-slate-400">
                        <IconRefresh className="h-5 w-5 animate-spin mx-auto text-orange-500 mb-2" />
                        Loading upstream source diagnostics...
                      </td>
                    </tr>
                  ) : !sourceLogsData || sourceLogsData.items.length === 0 ? (
                    <tr>
                      <td colSpan={9} className="px-4 py-12 text-center text-slate-400">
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
                          className="hover:bg-slate-50/80 dark:hover:bg-white/[0.02] transition cursor-pointer"
                          onClick={() => setInspectedLog(item)}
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
                            {item.action}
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
                          <td className="px-4 py-2.5 text-slate-400 whitespace-nowrap text-[11px]">
                            {new Date(item.created_at).toLocaleTimeString([], {
                              hour: '2-digit',
                              minute: '2-digit',
                              second: '2-digit',
                            })}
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
          <div className="grid grid-cols-1 sm:grid-cols-2 xl:grid-cols-5 gap-3">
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
                    syncLogs.map((log) => (
                      <tr key={log.id}>
                        <td className="px-4 py-2.5 font-mono font-semibold">{log.job_name}</td>
                        <td className="px-4 py-2.5">
                          {log.status === 'success' ? (
                            <span className="inline-flex items-center gap-1 text-emerald-500 font-semibold">
                              <IconCheckCircle className="h-3.5 w-3.5" /> success
                            </span>
                          ) : log.status === 'running' ? (
                            <span className="inline-flex items-center gap-1 text-sky-500 font-semibold">
                              <IconRefresh className="h-3.5 w-3.5 animate-spin" /> running
                            </span>
                          ) : (
                            <span className="inline-flex items-center gap-1 text-rose-500 font-semibold">
                              <IconAlertTriangle className="h-3.5 w-3.5" /> {log.status}
                            </span>
                          )}
                        </td>
                        <td className="px-4 py-2.5 font-mono tabular-nums">{log.items_synced}</td>
                        <td className="px-4 py-2.5 text-slate-400">
                          {new Date(log.started_at).toLocaleString()}
                        </td>
                        <td className="px-4 py-2.5 text-rose-400 max-w-xs truncate">
                          {log.error_msg || '—'}
                        </td>
                      </tr>
                    ))
                  )}
                </tbody>
              </table>
            </div>
          </div>
        </div>
      )}

      {/* Inspect Log Drawer / Modal */}
      {inspectedLog && (
        <div className="fixed inset-0 z-50 flex items-center justify-center p-4 bg-black/60 backdrop-blur-xs">
          <div className="relative w-full max-w-2xl max-h-[85vh] rounded-2xl border border-slate-200 dark:border-white/10 bg-white dark:bg-[#141b29] p-6 shadow-2xl flex flex-col gap-4 overflow-hidden animate-in fade-in zoom-in-95 duration-150">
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
                  <span className="text-sm font-mono font-semibold text-slate-900 dark:text-slate-100">
                    {inspectedLog.action}
                  </span>
                </div>
                <div className="text-xs text-slate-500">
                  Target: <strong className="font-mono text-slate-700 dark:text-slate-300">{inspectedLog.item_identifier || 'None'}</strong>
                </div>
              </div>

              <button
                onClick={() => setInspectedLog(null)}
                className="rounded-lg p-1 text-slate-400 hover:text-slate-600 dark:hover:text-white hover:bg-slate-100 dark:hover:bg-white/5 transition"
              >
                <IconX className="h-5 w-5" />
              </button>
            </div>

            {/* Modal Body */}
            <div className="space-y-4 overflow-y-auto pr-1 text-xs">
              {/* Status summary banner */}
              <div className="grid grid-cols-3 gap-2">
                <div className="rounded-lg border border-slate-100 dark:border-white/5 bg-slate-50 dark:bg-white/[0.02] p-2.5">
                  <div className="text-[10px] text-slate-400">Status</div>
                  <div className="font-semibold text-sm mt-0.5">
                    {inspectedLog.status}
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
                    {inspectedLog.latency_ms ? `${inspectedLog.latency_ms} ms` : 'N/A'}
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
                  {inspectedLog.status === 'RATE_LIMITED'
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
        </div>
      )}
    </div>
  );
};
