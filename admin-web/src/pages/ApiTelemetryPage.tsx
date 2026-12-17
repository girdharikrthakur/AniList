import React, { useId, useMemo, useRef, useState } from 'react';
import { createPortal } from 'react-dom';
import { useQuery } from '@tanstack/react-query';
import { useDialogAccessibility } from '../hooks/useDialogAccessibility';
import {
  IconActivity,
  IconSearchMinimal,
  IconRefresh,
  IconCheckCircle,
  IconAlertTriangle,
  IconXCircle,
  IconClock,
  IconLayers,
  IconServer,
  IconZap,
  IconX,
  IconChevronRight,
  IconArrowRight,
  IconArrowUp,
  IconArrowDown,
  IconLayoutGrid,
  IconTable,
  IconGlobe,
  IconGauge,
} from '../components/MinimalistIcons';
import { CountryBadge } from '../components/CountryBadge';
import { CustomSelect } from '../components/CustomDropdown';
import { Tooltip } from '../components/CustomTooltip';
import { adminApi } from '../lib/api';
import { useActiveTabPolling } from '../context/TabVisibilityContext';
import {
  formatSmartDateTime,
  formatRelativeTime,
  formatUtcAndLocalTooltip,
} from '../lib/dateUtils';
import type {
  ApiEndpointMetric,
  ApiQueryLogItem,
} from '../types/admin';

type EndpointSortKey =
  | 'total_calls_24h'
  | 'p99_latency_ms'
  | 'p95_latency_ms'
  | 'p50_latency_ms'
  | 'avg_latency_ms'
  | 'max_latency_ms'
  | 'error_rate'
  | 'cache_hit_rate'
  | 'health_status'
  | 'endpoint'
  | 'domain'
  | 'last_called_at';

type QuerySortKey =
  | 'timestamp'
  | 'latency_ms'
  | 'status_code'
  | 'method'
  | 'path'
  | 'actor'
  | 'client_ip'
  | 'client_platform'
  | 'threat_score';

const ENDPOINT_SORT_OPTIONS: Array<{ value: EndpointSortKey; label: string }> = [
  { value: 'total_calls_24h', label: '24h Traffic Calls' },
  { value: 'p99_latency_ms', label: 'p99 Latency' },
  { value: 'p95_latency_ms', label: 'p95 Latency' },
  { value: 'p50_latency_ms', label: 'p50 Latency' },
  { value: 'avg_latency_ms', label: 'Avg Latency' },
  { value: 'max_latency_ms', label: 'Max Latency' },
  { value: 'health_status', label: 'Health Severity' },
  { value: 'error_rate', label: 'Error Rate (%)' },
  { value: 'cache_hit_rate', label: 'Cache Shield (%)' },
  { value: 'last_called_at', label: 'Last Called' },
  { value: 'endpoint', label: 'Endpoint Path' },
  { value: 'domain', label: 'Domain' },
];

const QUERY_SORT_OPTIONS: Array<{ value: QuerySortKey; label: string }> = [
  { value: 'timestamp', label: 'Timestamp' },
  { value: 'latency_ms', label: 'Latency (ms)' },
  { value: 'status_code', label: 'HTTP Status' },
  { value: 'method', label: 'HTTP Method' },
  { value: 'path', label: 'Request Path' },
  { value: 'client_ip', label: 'Client IP' },
  { value: 'actor', label: 'Actor' },
  { value: 'client_platform', label: 'Platform' },
  { value: 'threat_score', label: 'Threat Score' },
];

const HEALTH_SEVERITY_RANK: Record<string, number> = {
  CRITICAL: 3,
  DEGRADED: 2,
  SLOW: 1,
  HEALTHY: 0,
};

function getMethodBadgeClass(method: string): string {
  if (method === 'POST') return 'bg-sky-500/10 text-sky-700 dark:text-sky-300 border-sky-500/20';
  if (method === 'PUT' || method === 'PATCH') return 'bg-amber-500/10 text-amber-700 dark:text-amber-300 border-amber-500/20';
  if (method === 'DELETE') return 'bg-rose-500/10 text-rose-700 dark:text-rose-300 border-rose-500/20';
  return 'bg-emerald-500/10 text-emerald-700 dark:text-emerald-300 border-emerald-500/20';
}

function renderHealthBadge(status: ApiEndpointMetric['health_status']) {
  if (status === 'CRITICAL') {
    return (
      <span className="inline-flex items-center gap-1 rounded-full px-2 py-0.5 text-[10px] font-bold bg-rose-500/20 text-rose-600 dark:text-rose-400 border border-rose-500/40">
        <IconXCircle className="h-3 w-3" />
        CRITICAL
      </span>
    );
  }
  if (status === 'DEGRADED') {
    return (
      <span className="inline-flex items-center gap-1 rounded-full px-2 py-0.5 text-[10px] font-bold bg-amber-500/20 text-amber-600 dark:text-amber-400 border border-amber-500/40">
        <IconAlertTriangle className="h-3 w-3" />
        DEGRADED
      </span>
    );
  }
  if (status === 'SLOW') {
    return (
      <span className="inline-flex items-center gap-1 rounded-full px-2 py-0.5 text-[10px] font-bold bg-amber-500/10 text-amber-500 border border-amber-500/20">
        <IconClock className="h-3 w-3" />
        SLOW
      </span>
    );
  }
  return (
    <span className="inline-flex items-center gap-1 rounded-full px-2 py-0.5 text-[10px] font-bold bg-emerald-500/10 text-emerald-600 dark:text-emerald-400 border border-emerald-500/20">
      <IconCheckCircle className="h-3 w-3" />
      HEALTHY
    </span>
  );
}

interface ApiTelemetryPageProps {
  onToast: (msg: string, tone?: 'ok' | 'err') => void;
  onNavigateToSecurity?: () => void;
  initialSearch?: string;
}

export const ApiTelemetryPage: React.FC<ApiTelemetryPageProps> = ({
  onToast,
  onNavigateToSecurity,
  initialSearch,
}) => {
  // Navigation tab state: 'catalog' | 'queries' | 'slow-queries'
  const [activeTab, setActiveTab] = useState<'catalog' | 'queries' | 'slow-queries'>('catalog');
  const queryDialogRef = useRef<HTMLDivElement>(null);
  const queryTitleId = useId();
  const [inspectedQuery, setInspectedQuery] = useState<ApiQueryLogItem | null>(null);
  useDialogAccessibility({
    isOpen: Boolean(inspectedQuery),
    onClose: () => setInspectedQuery(null),
    containerRef: queryDialogRef,
  });

  // Tab 1 Filters, Sorting & View Mode: Endpoint Catalog
  const [domainFilter, setDomainFilter] = useState<string>('all');
  const [healthFilter, setHealthFilter] = useState<string>('all');
  const [endpointSearch, setEndpointSearch] = useState<string>('');
  const [endpointSortBy, setEndpointSortBy] = useState<EndpointSortKey>('total_calls_24h');
  const [endpointSortDir, setEndpointSortDir] = useState<'asc' | 'desc'>('desc');
  const [endpointViewMode, setEndpointViewMode] = useState<'grid' | 'columns'>(() => {
    const saved = localStorage.getItem('anitrack_api_telemetry_view_mode');
    return saved === 'columns' ? 'columns' : 'grid';
  });

  // Tab 2 & 3 Filters & Sorting: Live Query Stream
  const [selectedEndpointFilter, setSelectedEndpointFilter] = useState<string>('all');
  const [statusFilter, setStatusFilter] = useState<string>('ALL');
  const [latencyThreshold, setLatencyThreshold] = useState<number | undefined>(undefined);
  const [querySearch, setQuerySearch] = useState<string>('');
  const [querySortBy, setQuerySortBy] = useState<QuerySortKey>('timestamp');
  const [querySortDir, setQuerySortDir] = useState<'asc' | 'desc'>('desc');
  const [page, setPage] = useState<number>(1);
  const pageSize = 50;

  React.useEffect(() => {
    if (initialSearch && initialSearch.trim().length > 0) {
      setActiveTab('queries');
      setQuerySearch(initialSearch.trim());
      setPage(1);
    }
  }, [initialSearch]);

  const handleSetEndpointViewMode = (mode: 'grid' | 'columns') => {
    setEndpointViewMode(mode);
    localStorage.setItem('anitrack_api_telemetry_view_mode', mode);
  };

  const handleToggleEndpointSort = (col: EndpointSortKey) => {
    if (endpointSortBy === col) {
      setEndpointSortDir((prev) => (prev === 'desc' ? 'asc' : 'desc'));
    } else {
      setEndpointSortBy(col);
      setEndpointSortDir(col === 'endpoint' || col === 'domain' ? 'asc' : 'desc');
    }
  };

  const handleToggleQuerySort = (col: QuerySortKey) => {
    if (querySortBy === col) {
      setQuerySortDir((prev) => (prev === 'desc' ? 'asc' : 'desc'));
    } else {
      setQuerySortBy(col);
      setQuerySortDir(col === 'path' || col === 'actor' || col === 'client_ip' || col === 'client_platform' ? 'asc' : 'desc');
    }
    setPage(1);
  };

  const pollCatalog = useActiveTabPolling(8_000);
  const pollQueries = useActiveTabPolling(5_000);

  // 1. Endpoint Catalog Query (Poll every 8s while tab active & visible)
  const {
    data: catalogData,
    isLoading: isCatalogLoading,
    isError: isCatalogError,
    refetch: refetchCatalog,
    isFetching: isCatalogFetching,
  } = useQuery({
    queryKey: ['admin-api-endpoints'],
    queryFn: () => adminApi.getApiEndpoints(),
    refetchInterval: pollCatalog,
    retry: 2,
  });

  // Effective latency threshold depends on active tab
  const effectiveLatencyThreshold = activeTab === 'slow-queries' ? Math.max(500, latencyThreshold || 500) : latencyThreshold;

  // 2. Live API Query Stream Query (Poll every 5s while tab active & visible)
  const {
    data: queryLogsData,
    isLoading: isQueriesLoading,
    isError: isQueriesError,
    refetch: refetchQueries,
    isFetching: isQueriesFetching,
  } = useQuery({
    queryKey: [
      'admin-api-query-logs',
      selectedEndpointFilter,
      statusFilter,
      querySearch,
      effectiveLatencyThreshold,
      querySortBy,
      querySortDir,
      page,
    ],
    queryFn: () =>
      adminApi.getApiQueryLogs({
        endpoint: selectedEndpointFilter === 'all' ? undefined : selectedEndpointFilter,
        status: statusFilter === 'ALL' ? undefined : statusFilter,
        search: querySearch.trim() || undefined,
        min_latency_ms: effectiveLatencyThreshold,
        sort_by: querySortBy,
        sort_dir: querySortDir,
        page,
        page_size: pageSize,
      }),
    refetchInterval: pollQueries,
    retry: 2,
  });

  // Filtered & Sorted Endpoints in Catalog Tab
  const filteredEndpoints = useMemo(() => {
    if (!catalogData?.endpoints) return [];
    const filtered = catalogData.endpoints.filter((item) => {
      if (domainFilter !== 'all' && item.domain !== domainFilter) return false;
      if (healthFilter !== 'all' && item.health_status.toLowerCase() !== healthFilter.toLowerCase()) return false;
      if (endpointSearch.trim()) {
        const q = endpointSearch.trim().toLowerCase();
        return item.endpoint.toLowerCase().includes(q) || item.domain.toLowerCase().includes(q);
      }
      return true;
    });

    const dir = endpointSortDir === 'asc' ? 1 : -1;
    const readSortVal = (ep: ApiEndpointMetric): number | string => {
      switch (endpointSortBy) {
        case 'health_status':
          return HEALTH_SEVERITY_RANK[ep.health_status] ?? 0;
        case 'endpoint':
          return ep.endpoint.toLowerCase();
        case 'domain':
          return ep.domain.toLowerCase();
        case 'last_called_at':
          return ep.last_called_at ? Date.parse(ep.last_called_at) || 0 : 0;
        default:
          return Number(ep[endpointSortBy] ?? 0);
      }
    };

    return [...filtered].sort((a, b) => {
      const av = readSortVal(a);
      const bv = readSortVal(b);
      if (typeof av === 'string' && typeof bv === 'string') {
        return av.localeCompare(bv) * dir;
      }
      const diff = Number(av) - Number(bv);
      if (diff !== 0) return diff * dir;
      return a.endpoint.localeCompare(b.endpoint);
    });
  }, [catalogData, domainFilter, healthFilter, endpointSearch, endpointSortBy, endpointSortDir]);

  // Unique domains in catalog
  const availableDomains = useMemo(() => {
    if (!catalogData?.endpoints) return [];
    return Array.from(new Set(catalogData.endpoints.map((e) => e.domain)));
  }, [catalogData]);

  // Quick switch from Endpoint card to Query stream filter
  const inspectEndpointQueries = (endpointPath: string) => {
    setSelectedEndpointFilter(endpointPath);
    setActiveTab('queries');
    setPage(1);
  };

  const totalEndpointsCount = catalogData?.total_endpoints ?? filteredEndpoints.length ?? 0;
  const healthyCount = catalogData?.healthy_endpoints ?? filteredEndpoints.filter(e => e.health_status === 'HEALTHY').length ?? 0;
  const operationalPercent = totalEndpointsCount > 0 ? ((healthyCount / totalEndpointsCount) * 100).toFixed(1) : '100.0';

  const cacheHitRateDisplay = useMemo(() => {
    if (!catalogData?.endpoints || catalogData.endpoints.length === 0) return '0.0%';
    const withTraffic = catalogData.endpoints.filter((e) => e.total_calls_24h > 0);
    if (withTraffic.length === 0) return '0.0%';
    const avg = withTraffic.reduce((acc, e) => acc + e.cache_hit_rate, 0) / withTraffic.length;
    return `${avg.toFixed(1)}%`;
  }, [catalogData?.endpoints]);

  return (
    <div className="space-y-6">
      {/* Top Header & Navigation Banner */}
      <div className="rounded-2xl border border-slate-200 dark:border-white/10 bg-white dark:bg-[#141b29] p-5 shadow-xs">
        <div className="flex flex-col md:flex-row md:items-center justify-between gap-4">
          <div>
            <div className="flex items-center gap-2 text-xs font-semibold uppercase tracking-wider text-slate-500 dark:text-slate-400">
              <span className="inline-block h-2 w-2 rounded-full bg-emerald-500" />
              <span>Control Plane / API Gateway</span>
            </div>
            <h1 className="text-xl font-bold text-slate-900 dark:text-slate-100 mt-1 flex items-center gap-2">
              <IconActivity className="h-5 w-5 text-indigo-500" />
              API Gateway Telemetry &amp; Performance
            </h1>
            <p className="text-xs text-slate-500 dark:text-slate-400 mt-0.5">
              Real-time query performance monitoring, p50/p95/p99 latency spectrums, cache shield efficacy, and query inspection.
            </p>
          </div>

          <div className="flex items-center gap-2">
            {/* View Mode Switcher */}
            <div className="flex flex-wrap items-center rounded-xl bg-slate-100 dark:bg-white/[0.04] p-1 border border-slate-200/60 dark:border-white/10 text-xs font-medium">
              <button
                onClick={() => setActiveTab('catalog')}
                className={`px-3 py-1.5 rounded-lg transition ${
                  activeTab === 'catalog'
                    ? 'bg-white dark:bg-slate-800 text-slate-900 dark:text-slate-100 shadow-xs font-semibold'
                    : 'text-slate-600 dark:text-slate-400 hover:text-slate-900 dark:hover:text-slate-200'
                }`}
              >
                Endpoint Catalog ({totalEndpointsCount})
              </button>
              <button
                onClick={() => setActiveTab('queries')}
                className={`px-3 py-1.5 rounded-lg transition ${
                  activeTab === 'queries'
                    ? 'bg-white dark:bg-slate-800 text-slate-900 dark:text-slate-100 shadow-xs font-semibold'
                    : 'text-slate-600 dark:text-slate-400 hover:text-slate-900 dark:hover:text-slate-200'
                }`}
              >
                Query Activity Log
              </button>
              <button
                onClick={() => {
                  setActiveTab('slow-queries');
                  setPage(1);
                }}
                className={`px-3 py-1.5 rounded-lg transition flex items-center gap-1.5 ${
                  activeTab === 'slow-queries'
                    ? 'bg-white dark:bg-slate-800 text-slate-900 dark:text-slate-100 shadow-xs font-semibold'
                    : 'text-slate-600 dark:text-slate-400 hover:text-slate-900 dark:hover:text-slate-200'
                }`}
              >
                <IconClock className="h-3.5 w-3.5 text-amber-500" />
                Slow Queries (&gt;500ms)
              </button>
            </div>

            <button
              onClick={() => {
                refetchCatalog();
                refetchQueries();
                onToast('API Gateway telemetry refreshed');
              }}
              className="inline-flex items-center gap-1.5 rounded-xl border border-slate-200 dark:border-white/10 bg-white dark:bg-white/5 px-3 py-1.5 text-xs font-semibold text-slate-700 dark:text-slate-200 hover:bg-slate-50 dark:hover:bg-white/10 transition shadow-xs"
            >
              <IconRefresh className={`h-3.5 w-3.5 ${isCatalogFetching || isQueriesFetching ? 'animate-spin' : ''}`} />
              Refresh
            </button>
          </div>
        </div>

        {/* Global Summary Statistics Banner */}
        <div className="mt-5 grid grid-cols-2 sm:grid-cols-4 gap-3 pt-4 border-t border-slate-100 dark:border-white/5 text-xs">
          <div className="rounded-xl border border-slate-100 dark:border-white/5 bg-slate-50/50 dark:bg-white/[0.02] p-3">
            <div className="text-[11px] text-slate-400 font-medium">System Health Shield</div>
            <div className="text-base font-bold text-emerald-600 dark:text-emerald-400 mt-0.5 flex items-center gap-1.5">
              <IconCheckCircle className="h-4 w-4" />
              {operationalPercent}%
              <span className="text-[10px] font-normal text-slate-400">
                ({healthyCount}/{totalEndpointsCount} Healthy)
              </span>
            </div>
          </div>

          <div className="rounded-xl border border-slate-100 dark:border-white/5 bg-slate-50/50 dark:bg-white/[0.02] p-3">
            <div className="text-[11px] text-slate-400 font-medium">Average Latency</div>
            <div className="text-base font-bold text-slate-800 dark:text-slate-200 mt-0.5 font-mono">
              {catalogData?.avg_system_latency_ms ? `${catalogData.avg_system_latency_ms.toFixed(1)}ms` : '0.0ms'}
            </div>
          </div>

          <div className="rounded-xl border border-slate-100 dark:border-white/5 bg-slate-50/50 dark:bg-white/[0.02] p-3">
            <div className="text-[11px] text-slate-400 font-medium">24h Monitored Queries</div>
            <div className="text-base font-bold text-indigo-600 dark:text-indigo-400 mt-0.5 font-mono">
              {(catalogData?.total_queries_24h ?? queryLogsData?.total ?? 0).toLocaleString()}
            </div>
          </div>

          <div className="rounded-xl border border-slate-100 dark:border-white/5 bg-slate-50/50 dark:bg-white/[0.02] p-3">
            <div className="text-[11px] text-slate-400 font-medium">Gateway Cache Efficacy</div>
            <div className="text-base font-bold text-emerald-600 dark:text-emerald-400 mt-0.5 flex items-center gap-1.5 font-mono">
              <IconZap className="h-4 w-4 text-amber-500" />
              {cacheHitRateDisplay}
              <span className="text-[10px] font-normal text-slate-400 font-sans">
                {(catalogData?.total_queries_24h ?? 0) > 0 ? 'Shield Active' : 'Shield Standby'}
              </span>
            </div>
          </div>
        </div>
      </div>

      {/* Error state if backend disconnected */}
      {isCatalogError && (
        <div className="rounded-xl border border-amber-500/30 bg-amber-500/10 p-4 text-xs text-amber-700 dark:text-amber-300 flex items-center justify-between gap-3">
          <div className="flex items-center gap-2">
            <IconAlertTriangle className="h-4 w-4 shrink-0 text-amber-500" />
            <span>Telemetry endpoint connection in progress. Re-synchronizing catalog metrics...</span>
          </div>
          <button
            onClick={() => refetchCatalog()}
            className="px-2.5 py-1 rounded bg-amber-500 text-white font-semibold hover:bg-amber-600 transition"
          >
            Retry Connection
          </button>
        </div>
      )}

      {/* =========================================================================
          TAB 1: ENDPOINT CATALOG & HEALTH MATRIX
         ========================================================================= */}
      {activeTab === 'catalog' && (
        <div className="space-y-4">
          {/* Filter Bar */}
          <div className="rounded-xl border border-slate-200 dark:border-white/10 bg-white dark:bg-[#141b29] p-3.5 space-y-3 shadow-xs">
            <div className="flex flex-wrap items-center gap-1.5 text-xs">
              <span className="text-slate-400 font-medium mr-1 text-[11px] uppercase tracking-wider">
                Domain:
              </span>
              <button
                onClick={() => setDomainFilter('all')}
                className={`px-3 py-1.5 rounded-lg font-medium transition ${
                  domainFilter === 'all'
                    ? 'bg-indigo-600 text-white font-semibold shadow-xs'
                    : 'bg-slate-100 dark:bg-white/[0.04] text-slate-600 dark:text-slate-300 hover:bg-slate-200 dark:hover:bg-white/10'
                }`}
              >
                All Domains
              </button>
              {availableDomains.map((dom) => (
                <button
                  key={dom}
                  onClick={() => setDomainFilter(dom)}
                  className={`px-3 py-1.5 rounded-lg font-medium transition ${
                    domainFilter === dom
                      ? 'bg-indigo-600 text-white font-semibold shadow-xs'
                      : 'bg-slate-100 dark:bg-white/[0.04] text-slate-600 dark:text-slate-300 hover:bg-slate-200 dark:hover:bg-white/10'
                  }`}
                >
                  {dom}
                </button>
              ))}
            </div>

            <div className="flex flex-col sm:flex-row sm:items-center justify-between gap-2.5 pt-2 border-t border-slate-100 dark:border-white/5">
              <div className="flex flex-wrap items-center gap-1.5 text-xs">
                <span className="text-slate-400 font-medium mr-1 text-[11px] uppercase tracking-wider">
                  Health:
                </span>
                {['all', 'healthy', 'degraded', 'slow', 'critical'].map((st) => (
                  <button
                    key={st}
                    onClick={() => setHealthFilter(st)}
                    className={`px-2.5 py-1 rounded-md text-xs uppercase font-medium transition ${
                      healthFilter === st
                        ? 'bg-slate-900 text-white dark:bg-white dark:text-slate-900 font-bold'
                        : 'bg-slate-100 dark:bg-white/[0.04] text-slate-600 dark:text-slate-300 hover:bg-slate-200 dark:hover:bg-white/10'
                    }`}
                  >
                    {st}
                  </button>
                ))}
              </div>

              <div className="flex flex-wrap items-center gap-2 shrink-0">
                <div className="relative w-full sm:w-56">
                  <IconSearchMinimal className="absolute left-2.5 top-1/2 -translate-y-1/2 h-3.5 w-3.5 text-slate-400" />
                  <input
                    type="text"
                    aria-label="Filter API endpoints by route"
                    placeholder="Filter endpoint or route..."
                    value={endpointSearch}
                    onChange={(e) => setEndpointSearch(e.target.value)}
                    className="w-full pl-8 pr-3 py-1.5 rounded-lg border border-slate-200 dark:border-white/10 bg-slate-50 dark:bg-white/[0.02] text-xs text-slate-800 dark:text-slate-200 placeholder-slate-400 focus:outline-none focus:ring-1 focus:ring-indigo-500 font-mono"
                  />
                </div>

                {/* Endpoint Sort Parameter + Direction */}
                <div className="flex items-center gap-1">
                  <CustomSelect
                    value={endpointSortBy}
                    onChange={(val) => {
                      const nextKey = val as EndpointSortKey;
                      setEndpointSortBy(nextKey);
                      setEndpointSortDir(nextKey === 'endpoint' || nextKey === 'domain' ? 'asc' : 'desc');
                    }}
                    options={ENDPOINT_SORT_OPTIONS}
                    placement="bottom"
                    align="right"
                    size="sm"
                    className="w-40"
                  />
                  <Tooltip
                    content={endpointSortDir === 'desc' ? 'Sorted Descending (High -> Low)' : 'Sorted Ascending (Low -> High)'}
                    side="top"
                  >
                    <button
                      type="button"
                      onClick={() => setEndpointSortDir((d) => (d === 'desc' ? 'asc' : 'desc'))}
                      aria-label="Toggle endpoint sort direction"
                      className="inline-flex items-center justify-center rounded-lg border border-slate-200 dark:border-white/10 bg-slate-50 dark:bg-white/[0.03] p-1.5 text-slate-600 dark:text-slate-300 hover:bg-slate-100 dark:hover:bg-white/10 transition"
                    >
                      {endpointSortDir === 'desc' ? (
                        <IconArrowDown className="h-3.5 w-3.5" />
                      ) : (
                        <IconArrowUp className="h-3.5 w-3.5" />
                      )}
                    </button>
                  </Tooltip>
                </div>

                {/* Grid / Column View Mode Switcher */}
                <div className="inline-flex items-center rounded-lg border border-slate-200 dark:border-white/10 bg-slate-50 dark:bg-white/[0.03] p-0.5 shrink-0">
                  <Tooltip content="Card Grid View" side="top">
                    <button
                      type="button"
                      onClick={() => handleSetEndpointViewMode('grid')}
                      className={`inline-flex items-center gap-1 px-2 py-1 rounded-md text-xs font-medium transition ${
                        endpointViewMode === 'grid'
                          ? 'bg-white dark:bg-[#1c2436] text-indigo-600 dark:text-indigo-400 shadow-xs font-semibold'
                          : 'text-slate-500 hover:text-slate-800 dark:hover:text-slate-200'
                      }`}
                    >
                      <IconLayoutGrid className="h-3.5 w-3.5" />
                      <span className="hidden md:inline">Grid</span>
                    </button>
                  </Tooltip>
                  <Tooltip content="Column / Table View" side="top">
                    <button
                      type="button"
                      onClick={() => handleSetEndpointViewMode('columns')}
                      className={`inline-flex items-center gap-1 px-2 py-1 rounded-md text-xs font-medium transition ${
                        endpointViewMode === 'columns'
                          ? 'bg-white dark:bg-[#1c2436] text-indigo-600 dark:text-indigo-400 shadow-xs font-semibold'
                          : 'text-slate-500 hover:text-slate-800 dark:hover:text-slate-200'
                      }`}
                    >
                      <IconTable className="h-3.5 w-3.5" />
                      <span className="hidden md:inline">Columns</span>
                    </button>
                  </Tooltip>
                </div>
              </div>
            </div>
          </div>

          {/* Endpoint Grid */}
          {isCatalogLoading ? (
            <div className="py-16 text-center text-xs text-slate-400 space-y-2">
              <IconRefresh className="h-5 w-5 animate-spin mx-auto text-indigo-500" />
              <span>Scanning API Gateway endpoints...</span>
            </div>
          ) : filteredEndpoints.length === 0 ? (
            <div className="py-16 text-center text-xs text-slate-400 bg-white dark:bg-[#141b29] rounded-xl border border-slate-200 dark:border-white/10 p-6">
              No registered endpoints match the selected domain or health criteria.
            </div>
          ) : endpointViewMode === 'columns' ? (
            <div className="rounded-xl border border-slate-200 dark:border-white/10 bg-white dark:bg-[#141b29] overflow-hidden shadow-xs">
              <div className="overflow-x-auto">
                <table className="w-full text-left border-collapse text-xs">
                  <thead>
                    <tr className="border-b border-slate-200 dark:border-white/10 bg-slate-50/70 dark:bg-white/[0.02] text-[11px] font-semibold uppercase tracking-wider text-slate-500">
                      {(
                        [
                          { key: 'endpoint', label: 'Method & Endpoint', align: 'left' },
                          { key: 'domain', label: 'Domain', align: 'left' },
                          { key: 'health_status', label: 'Health', align: 'left' },
                          { key: 'total_calls_24h', label: '24h Calls', align: 'right' },
                          { key: 'p50_latency_ms', label: 'p50', align: 'right' },
                          { key: 'p95_latency_ms', label: 'p95', align: 'right' },
                          { key: 'p99_latency_ms', label: 'p99', align: 'right' },
                          { key: 'max_latency_ms', label: 'Max', align: 'right' },
                          { key: 'error_rate', label: '2xx / Errors', align: 'right' },
                          { key: 'cache_hit_rate', label: 'Shield', align: 'right' },
                          { key: 'last_called_at', label: 'Last Called', align: 'left' },
                        ] as Array<{ key: EndpointSortKey; label: string; align: 'left' | 'right' }>
                      ).map((col) => {
                        const active = endpointSortBy === col.key;
                        return (
                          <th
                            key={col.key}
                            className={`px-3.5 py-2.5 whitespace-nowrap ${
                              col.align === 'right' ? 'text-right' : 'text-left'
                            }`}
                          >
                            <button
                              type="button"
                              onClick={() => handleToggleEndpointSort(col.key)}
                              className={`inline-flex items-center gap-1 hover:text-indigo-600 dark:hover:text-indigo-400 transition ${
                                active ? 'text-indigo-600 dark:text-indigo-400 font-bold' : ''
                              }`}
                            >
                              <span>{col.label}</span>
                              {active &&
                                (endpointSortDir === 'desc' ? (
                                  <IconArrowDown className="h-3 w-3" />
                                ) : (
                                  <IconArrowUp className="h-3 w-3" />
                                ))}
                            </button>
                          </th>
                        );
                      })}
                      <th className="px-3.5 py-2.5 text-right">Inspect</th>
                    </tr>
                  </thead>
                  <tbody className="divide-y divide-slate-100 dark:divide-white/5">
                    {filteredEndpoints.map((ep) => (
                      <tr
                        key={`${ep.method}-${ep.endpoint}`}
                        className="hover:bg-slate-50 dark:hover:bg-white/[0.02] transition"
                      >
                        <td className="px-3.5 py-2.5">
                          <div className="flex items-center gap-2">
                            <span
                              className={`inline-block px-2 py-0.5 rounded text-[10px] font-mono font-bold border shrink-0 ${getMethodBadgeClass(
                                ep.method
                              )}`}
                            >
                              {ep.method}
                            </span>
                            <span className="font-mono font-semibold text-slate-900 dark:text-slate-100 break-all">
                              {ep.endpoint}
                            </span>
                          </div>
                        </td>
                        <td className="px-3.5 py-2.5 whitespace-nowrap text-[11px] text-slate-500 dark:text-slate-400">
                          {ep.domain}
                        </td>
                        <td className="px-3.5 py-2.5 whitespace-nowrap">
                          {renderHealthBadge(ep.health_status)}
                        </td>
                        <td className="px-3.5 py-2.5 text-right font-mono font-semibold text-slate-800 dark:text-slate-200 whitespace-nowrap">
                          {ep.total_calls_24h.toLocaleString()}
                        </td>
                        <td className="px-3.5 py-2.5 text-right font-mono text-slate-700 dark:text-slate-300 whitespace-nowrap">
                          {ep.p50_latency_ms}ms
                        </td>
                        <td className="px-3.5 py-2.5 text-right font-mono text-slate-700 dark:text-slate-300 whitespace-nowrap">
                          {ep.p95_latency_ms}ms
                        </td>
                        <td className="px-3.5 py-2.5 text-right font-mono font-bold text-indigo-600 dark:text-indigo-400 whitespace-nowrap">
                          {ep.p99_latency_ms}ms
                        </td>
                        <td
                          className={`px-3.5 py-2.5 text-right font-mono font-bold whitespace-nowrap ${
                            ep.max_latency_ms > 200 ? 'text-amber-500' : 'text-slate-700 dark:text-slate-300'
                          }`}
                        >
                          {ep.max_latency_ms}ms
                        </td>
                        <td className="px-3.5 py-2.5 text-right font-mono text-[11px] whitespace-nowrap">
                          <span className="text-emerald-600 dark:text-emerald-400 font-semibold">
                            {ep.status_2xx_count}
                          </span>
                          {(ep.status_4xx_count > 0 || ep.status_5xx_count > 0) && (
                            <span className="text-slate-400 ml-1.5">
                              / <span className="text-amber-500">{ep.status_4xx_count}</span> /{' '}
                              <span className="text-rose-500">{ep.status_5xx_count}</span>
                            </span>
                          )}
                        </td>
                        <td className="px-3.5 py-2.5 text-right font-mono font-semibold text-emerald-600 dark:text-emerald-400 whitespace-nowrap">
                          {ep.cache_hit_rate}%
                        </td>
                        <td className="px-3.5 py-2.5 whitespace-nowrap text-[11px] text-slate-500 dark:text-slate-400">
                          {ep.last_called_at ? formatRelativeTime(ep.last_called_at) : '—'}
                        </td>
                        <td className="px-3.5 py-2.5 text-right whitespace-nowrap">
                          <button
                            onClick={() => inspectEndpointQueries(ep.endpoint)}
                            className="inline-flex items-center gap-1 rounded-lg bg-slate-100 dark:bg-white/10 hover:bg-indigo-600 hover:text-white px-2.5 py-1 text-[11px] font-semibold text-slate-700 dark:text-slate-200 transition"
                          >
                            Queries
                            <IconChevronRight className="h-3 w-3" />
                          </button>
                        </td>
                      </tr>
                    ))}
                  </tbody>
                </table>
              </div>
            </div>
          ) : (
            <div className="grid grid-cols-1 sm:grid-cols-2 lg:grid-cols-3 xl:grid-cols-4 gap-3.5">
              {filteredEndpoints.map((ep) => {
                const methodCls = getMethodBadgeClass(ep.method);

                return (
                  <div
                    key={`${ep.method}-${ep.endpoint}`}
                    className="rounded-xl border border-slate-200 dark:border-white/10 bg-white dark:bg-[#141b29] p-4 flex flex-col justify-between gap-3 shadow-xs hover:border-indigo-500/40 transition group"
                  >
                    <div>
                      {/* Header: Method + Health status */}
                      <div className="flex items-center justify-between gap-2">
                        <span className={`inline-block px-2 py-0.5 rounded text-[10px] font-mono font-bold border ${methodCls}`}>
                          {ep.method}
                        </span>

                        {renderHealthBadge(ep.health_status)}
                      </div>

                      {/* Endpoint Route & Domain */}
                      <div className="mt-2.5">
                        <div className="font-mono text-xs font-bold text-slate-900 dark:text-slate-100 break-all" title={ep.endpoint}>
                          {ep.endpoint}
                        </div>
                        <div className="text-[10px] text-slate-400 mt-0.5">
                          {ep.domain}
                        </div>
                      </div>

                      {/* Multi-Percentile Latency Spectrum (4 Columns) */}
                      <div className="mt-3 space-y-2">
                        <div className="text-[10px] font-semibold uppercase tracking-wider text-slate-400 flex items-center justify-between">
                          <span>Latency Spectrum</span>
                          <span className="font-mono text-[9px] text-slate-500">
                            p50 ── p95 ── p99 ── Max
                          </span>
                        </div>

                        <div className="grid grid-cols-4 gap-1 text-center font-mono">
                          <div className="rounded-lg bg-slate-50 dark:bg-white/[0.03] p-1.5 border border-slate-100 dark:border-white/5">
                            <div className="text-[9px] text-slate-400">p50</div>
                            <div className="text-xs font-bold text-slate-800 dark:text-slate-200 mt-0.5">
                              {ep.p50_latency_ms}m
                            </div>
                          </div>
                          <div className="rounded-lg bg-slate-50 dark:bg-white/[0.03] p-1.5 border border-slate-100 dark:border-white/5">
                            <div className="text-[9px] text-slate-400">p95</div>
                            <div className="text-xs font-bold text-slate-800 dark:text-slate-200 mt-0.5">
                              {ep.p95_latency_ms}m
                            </div>
                          </div>
                          <div className="rounded-lg bg-indigo-50/50 dark:bg-indigo-950/20 p-1.5 border border-indigo-100 dark:border-indigo-500/20">
                            <div className="text-[9px] text-indigo-500 font-semibold">p99</div>
                            <div className="text-xs font-bold text-indigo-700 dark:text-indigo-300 mt-0.5">
                              {ep.p99_latency_ms}m
                            </div>
                          </div>
                          <div className="rounded-lg bg-slate-50 dark:bg-white/[0.03] p-1.5 border border-slate-100 dark:border-white/5">
                            <div className="text-[9px] text-slate-400">Max</div>
                            <div className={`text-xs font-bold mt-0.5 ${ep.max_latency_ms > 200 ? 'text-amber-500' : 'text-slate-800 dark:text-slate-200'}`}>
                              {ep.max_latency_ms}m
                            </div>
                          </div>
                        </div>

                        {/* Status Code & Shield Distribution Breakdown */}
                        <div className="flex items-center justify-between gap-1 text-[10px] pt-1 border-t border-slate-100 dark:border-white/5 font-mono">
                          <div className="flex items-center gap-1.5">
                            <span className="text-emerald-600 dark:text-emerald-400 font-semibold" title="2xx Success count">
                              2xx: {ep.status_2xx_count}
                            </span>
                            {ep.status_4xx_count > 0 && (
                              <span className="text-amber-500 font-semibold" title="4xx Client Error count">
                                4xx: {ep.status_4xx_count}
                              </span>
                            )}
                            {ep.status_5xx_count > 0 && (
                              <span className="text-rose-500 font-semibold" title="5xx Server Error count">
                                5xx: {ep.status_5xx_count}
                              </span>
                            )}
                          </div>

                          <span className="text-slate-400">
                            Shield: <strong className="text-emerald-600 dark:text-emerald-400">{ep.cache_hit_rate}%</strong>
                          </span>
                        </div>
                      </div>
                    </div>

                    {/* Footer & Deep Link */}
                    <div className="pt-2 border-t border-slate-100 dark:border-white/5 flex items-center justify-between">
                      <span className="text-[11px] text-slate-400">
                        24h: <strong className="text-slate-700 dark:text-slate-200 font-mono">{ep.total_calls_24h}</strong>
                      </span>

                      <button
                        onClick={() => inspectEndpointQueries(ep.endpoint)}
                        className="inline-flex items-center gap-1 text-[11px] font-semibold text-indigo-600 dark:text-indigo-400 hover:text-indigo-500 transition group-hover:translate-x-0.5"
                      >
                        Inspect Queries
                        <IconChevronRight className="h-3 w-3" />
                      </button>
                    </div>
                  </div>
                );
              })}
            </div>
          )}
        </div>
      )}

      {/* =========================================================================
          TAB 2 & 3: INTERACTIVE QUERY ACTIVITY INSPECTOR / SLOW QUERIES
         ========================================================================= */}
      {(activeTab === 'queries' || activeTab === 'slow-queries') && (
        <div className="space-y-4">
          {/* Query Filter Toolbar */}
          <div className="rounded-xl border border-slate-200 dark:border-white/10 bg-white dark:bg-[#141b29] p-3.5 space-y-3 shadow-xs">
            <div className="flex flex-col sm:flex-row sm:items-center justify-between gap-3">
              {/* Endpoint Selector Dropdown */}
              <div className="flex items-center gap-2">
                <span className="text-slate-400 font-medium text-xs uppercase tracking-wider">
                  Target Endpoint:
                </span>
                <CustomSelect
                  value={selectedEndpointFilter}
                  onChange={(val) => {
                    setSelectedEndpointFilter(val);
                    setPage(1);
                  }}
                  searchable={true}
                  className="min-w-[260px]"
                  buttonClassName="font-mono"
                  options={[
                    { value: 'all', label: 'All Monitored Endpoints' },
                    ...(catalogData?.endpoints.map((ep) => ({
                      value: ep.endpoint,
                      label: `${ep.method} ${ep.endpoint}`,
                      hint: `Domain: ${ep.domain}`,
                    })) ?? []),
                  ]}
                />
              </div>

              {/* Status Code Filter */}
              <div className="flex items-center gap-1.5 text-xs">
                <span className="text-slate-400 font-medium mr-1 uppercase tracking-wider text-[11px]">
                  Status:
                </span>
                {['ALL', '2XX', '4XX', '5XX', 'THREATS'].map((st) => (
                  <button
                    key={st}
                    onClick={() => {
                      setStatusFilter(st);
                      setPage(1);
                    }}
                    className={`px-2.5 py-1 rounded-md text-xs font-semibold transition ${
                      statusFilter === st
                        ? st === 'THREATS'
                          ? 'bg-rose-600 text-white shadow-xs'
                          : 'bg-slate-900 text-white dark:bg-white dark:text-slate-900 shadow-xs'
                        : 'bg-slate-100 dark:bg-white/[0.04] text-slate-600 dark:text-slate-300 hover:bg-slate-200 dark:hover:bg-white/10'
                    }`}
                  >
                    {st}
                  </button>
                ))}
              </div>
            </div>

            {/* Keyword Search & Latency Filter */}
            <div className="flex flex-col sm:flex-row sm:items-center justify-between gap-3 pt-2 border-t border-slate-100 dark:border-white/5">
              <div className="relative flex-1">
                <IconSearchMinimal className="absolute left-2.5 top-1/2 -translate-y-1/2 h-3.5 w-3.5 text-slate-400" />
                <input
                  type="text"
                  aria-label="Filter API queries by request ID, IP, or path"
                  placeholder="Filter by Request ID, client IP, or path URI..."
                  value={querySearch}
                  onChange={(e) => {
                    setQuerySearch(e.target.value);
                    setPage(1);
                  }}
                  className="w-full pl-8 pr-3 py-1.5 rounded-lg border border-slate-200 dark:border-white/10 bg-slate-50 dark:bg-white/[0.02] text-xs text-slate-800 dark:text-slate-200 placeholder-slate-400 focus:outline-none focus:ring-1 focus:ring-indigo-500 font-mono"
                />
              </div>

              <div className="flex flex-wrap items-center gap-2 text-xs">
                <span className="text-slate-400">Min Latency:</span>
                {[undefined, 100, 300, 500, 1000].map((th) => (
                  <button
                    key={th === undefined ? 'any' : th}
                    onClick={() => {
                      setLatencyThreshold(th);
                      setPage(1);
                    }}
                    className={`px-2 py-0.5 rounded text-[11px] font-mono transition ${
                      latencyThreshold === th
                        ? 'bg-indigo-600 text-white font-bold'
                        : 'bg-slate-100 dark:bg-white/[0.04] text-slate-600 dark:text-slate-400 hover:bg-slate-200 dark:hover:bg-white/10'
                    }`}
                  >
                    {th === undefined ? 'All' : `≥${th}ms`}
                  </button>
                ))}

                <div className="flex items-center gap-1 pl-2 border-l border-slate-200 dark:border-white/10">
                  <span className="text-slate-400 mr-1">Sort:</span>
                  <CustomSelect
                    value={querySortBy}
                    onChange={(val) => {
                      const next = val as QuerySortKey;
                      setQuerySortBy(next);
                      setQuerySortDir(
                        next === 'path' || next === 'actor' || next === 'client_ip' || next === 'client_platform'
                          ? 'asc'
                          : 'desc'
                      );
                      setPage(1);
                    }}
                    options={QUERY_SORT_OPTIONS}
                    placement="bottom"
                    align="right"
                    size="sm"
                    className="w-36"
                  />
                  <Tooltip
                    content={querySortDir === 'desc' ? 'Sorted Descending' : 'Sorted Ascending'}
                    side="top"
                  >
                    <button
                      type="button"
                      onClick={() => {
                        setQuerySortDir((d) => (d === 'desc' ? 'asc' : 'desc'));
                        setPage(1);
                      }}
                      aria-label="Toggle query log sort direction"
                      className="inline-flex items-center justify-center rounded-lg border border-slate-200 dark:border-white/10 bg-slate-50 dark:bg-white/[0.03] p-1.5 text-slate-600 dark:text-slate-300 hover:bg-slate-100 dark:hover:bg-white/10 transition"
                    >
                      {querySortDir === 'desc' ? (
                        <IconArrowDown className="h-3.5 w-3.5" />
                      ) : (
                        <IconArrowUp className="h-3.5 w-3.5" />
                      )}
                    </button>
                  </Tooltip>
                </div>
              </div>
            </div>
          </div>

          {/* Queries Stream Table */}
          <div className="rounded-xl border border-slate-200 dark:border-white/10 bg-white dark:bg-[#141b29] overflow-hidden shadow-xs">
            <div className="overflow-x-auto">
              <table className="w-full text-left border-collapse text-xs">
                <thead>
                  <tr className="border-b border-slate-200 dark:border-white/10 bg-slate-50/70 dark:bg-white/[0.02] text-[11px] font-semibold uppercase tracking-wider text-slate-500">
                    {(
                      [
                        { key: 'timestamp', label: 'Time' },
                        { key: 'path', label: 'Method & Path' },
                        { key: 'status_code', label: 'Status' },
                        { key: 'latency_ms', label: 'Latency' },
                        { key: 'client_ip', label: 'Client & IP' },
                        { key: 'actor', label: 'Actor' },
                        { key: 'client_platform', label: 'Platform' },
                      ] as Array<{ key: QuerySortKey; label: string }>
                    ).map((col) => {
                      const active = querySortBy === col.key;
                      return (
                        <th key={col.key} className="px-4 py-2.5 whitespace-nowrap">
                          <button
                            type="button"
                            onClick={() => handleToggleQuerySort(col.key)}
                            className={`inline-flex items-center gap-1 hover:text-indigo-600 dark:hover:text-indigo-400 transition ${
                              active ? 'text-indigo-600 dark:text-indigo-400 font-bold' : ''
                            }`}
                          >
                            <span>{col.label}</span>
                            {active &&
                              (querySortDir === 'desc' ? (
                                <IconArrowDown className="h-3 w-3" />
                              ) : (
                                <IconArrowUp className="h-3 w-3" />
                              ))}
                          </button>
                        </th>
                      );
                    })}
                    <th className="px-4 py-2.5 text-right">Inspect</th>
                  </tr>
                </thead>
                <tbody className="divide-y divide-slate-100 dark:divide-white/5 font-mono">
                  {isQueriesLoading ? (
                    <tr>
                      <td colSpan={8} className="py-12 text-center text-xs text-slate-400 font-sans">
                        <IconRefresh className="h-5 w-5 animate-spin mx-auto text-indigo-500 mb-2" />
                        Loading telemetry stream...
                      </td>
                    </tr>
                  ) : !queryLogsData?.items || queryLogsData.items.length === 0 ? (
                    <tr>
                      <td colSpan={8} className="p-12 text-center text-xs text-slate-400 font-sans">
                        <div className="max-w-sm mx-auto space-y-2">
                          <IconSearchMinimal className="h-6 w-6 mx-auto text-slate-400 opacity-60" />
                          <div className="font-semibold text-slate-700 dark:text-slate-300">No Query Logs Recorded</div>
                          <div className="text-[11px] text-slate-400 leading-relaxed">
                            No live requests have traversed the API gateway matching the current filter criteria in the rolling buffer.
                          </div>
                        </div>
                      </td>
                    </tr>
                  ) : (
                    queryLogsData.items.map((log) => {
                      const isErr = log.status_code >= 400;
                      const isThreat = log.is_threat;

                      return (
                        <tr
                          key={log.id}
                          className={`hover:bg-slate-50 dark:hover:bg-white/[0.02] transition ${
                            isThreat ? 'bg-rose-500/[0.04]' : ''
                          }`}
                        >
                          {/* Time */}
                          <td className="px-4 py-2.5 whitespace-nowrap text-[11px]">
                            <div title={formatUtcAndLocalTooltip(log.timestamp)} className="flex flex-col font-sans">
                              <span className="font-semibold text-slate-700 dark:text-slate-200 font-mono">
                                {formatSmartDateTime(log.timestamp, { showSeconds: true })}
                              </span>
                              <span className="text-[10px] text-slate-400">
                                {formatRelativeTime(log.timestamp)}
                              </span>
                            </div>
                          </td>

                          {/* Method & Path */}
                          <td className="px-4 py-2.5">
                            <div className="flex items-center gap-1.5 flex-wrap">
                              <span
                                className={`px-1.5 py-0.5 rounded text-[10px] font-bold ${
                                  log.method === 'POST'
                                    ? 'bg-sky-500/10 text-sky-600 dark:text-sky-400'
                                    : log.method === 'DELETE'
                                    ? 'bg-rose-500/10 text-rose-600 dark:text-rose-400'
                                    : log.method === 'PUT' || log.method === 'PATCH'
                                    ? 'bg-amber-500/10 text-amber-600 dark:text-amber-400'
                                    : 'bg-emerald-500/10 text-emerald-600 dark:text-emerald-400'
                                }`}
                              >
                                {log.method}
                              </span>
                              <span className="text-slate-900 dark:text-slate-100 font-semibold break-all" title={log.path}>
                                {log.path}
                              </span>
                            </div>
                          </td>

                          {/* Status */}
                          <td className="px-4 py-2.5">
                            <span
                              className={`px-2 py-0.5 rounded text-[10px] font-bold ${
                                log.status_code < 300
                                  ? 'bg-emerald-500/10 text-emerald-600 dark:text-emerald-400'
                                  : log.status_code < 500
                                  ? 'bg-amber-500/10 text-amber-600 dark:text-amber-400'
                                  : 'bg-rose-500/10 text-rose-600 dark:text-rose-400'
                              }`}
                            >
                              {log.status_code}
                            </span>
                          </td>

                          {/* Latency */}
                          <td className="px-4 py-2.5 whitespace-nowrap">
                            <span
                              className={`font-bold ${
                                log.latency_ms > 1000
                                  ? 'text-rose-600 dark:text-rose-400'
                                  : log.latency_ms > 400
                                  ? 'text-amber-600 dark:text-amber-400'
                                  : 'text-slate-700 dark:text-slate-300'
                              }`}
                            >
                              {log.latency_ms.toFixed(1)}ms
                            </span>
                          </td>

                          {/* Client IP & Infrastructure */}
                          <td className="px-4 py-2.5">
                            <div className="space-y-0.5">
                              <div className="flex items-center gap-1.5 flex-wrap">
                                <span className="font-semibold text-slate-800 dark:text-slate-200">
                                  {log.client_ip}
                                </span>
                                {log.country_code && <CountryBadge countryCode={log.country_code} />}
                              </div>
                              <div className="text-[10px] text-slate-400 font-sans">
                                {log.asn || log.infrastructure_type || 'Direct Host'}
                              </div>
                            </div>
                          </td>

                          {/* Actor */}
                          <td className="px-4 py-2.5 font-sans text-[11px] text-slate-600 dark:text-slate-400">
                            {log.actor || 'Anonymous'}
                          </td>

                          {/* Client Platform */}
                          <td className="px-4 py-2.5 font-sans text-[10px] text-slate-500">
                            {log.client_platform || 'web-admin'}
                          </td>

                          {/* Actions */}
                          <td className="px-4 py-2.5 text-right font-sans">
                            <button
                              onClick={() => setInspectedQuery(log)}
                              className="px-2.5 py-1 rounded bg-slate-100 dark:bg-white/10 hover:bg-indigo-600 hover:text-white text-slate-700 dark:text-slate-300 text-[11px] font-semibold transition"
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

            {/* Pagination */}
            {queryLogsData && queryLogsData.pages > 1 && (
              <div className="border-t border-slate-200 dark:border-white/10 px-4 py-2.5 flex items-center justify-between text-xs text-slate-400 font-sans">
                <span>
                  Page {queryLogsData.page} of {queryLogsData.pages} ({queryLogsData.total} items)
                </span>
                <div className="flex gap-1.5">
                  <button
                    disabled={page <= 1}
                    onClick={() => setPage((p) => p - 1)}
                    className="rounded border border-slate-200 dark:border-white/10 px-2.5 py-1 disabled:opacity-40 hover:bg-slate-50 dark:hover:bg-white/5 transition"
                  >
                    Prev
                  </button>
                  <button
                    disabled={page >= queryLogsData.pages}
                    onClick={() => setPage((p) => p + 1)}
                    className="rounded border border-slate-200 dark:border-white/10 px-2.5 py-1 disabled:opacity-40 hover:bg-slate-50 dark:hover:bg-white/5 transition"
                  >
                    Next
                  </button>
                </div>
              </div>
            )}
          </div>
        </div>
      )}

      {/* Forensic Inspection Drawer Modal */}
      {inspectedQuery && createPortal(
        <div
          ref={queryDialogRef}
          role="dialog"
          aria-modal="true"
          aria-labelledby={queryTitleId}
          tabIndex={-1}
          className="fixed inset-0 z-50 flex items-center justify-center bg-black/60 p-4 backdrop-blur-sm animate-modal-backdrop"
          onMouseDown={(e) => {
            if (e.target === e.currentTarget) setInspectedQuery(null);
          }}
        >
          <div className="glass-surface-overlay w-full max-w-2xl rounded-2xl border border-slate-200/80 dark:border-white/10 overflow-hidden animate-dialog-enter">
            <div className="flex items-center justify-between border-b border-slate-200 dark:border-white/10 px-5 py-3.5">
              <h3 id={queryTitleId} className="flex items-center gap-2 font-bold text-sm text-slate-900 dark:text-white">
                <IconActivity className="h-4 w-4 text-indigo-500" />
                <span>Forensic Query Inspector: {inspectedQuery.request_id}</span>
              </h3>
              <button
                type="button"
                aria-label="Close forensic query inspector"
                onClick={() => setInspectedQuery(null)}
                className="rounded-lg p-1.5 text-slate-400 hover:text-slate-600 dark:hover:text-slate-200 transition"
              >
                <IconX className="h-4 w-4" />
              </button>
            </div>

            <div className="p-5 space-y-4 max-h-[75vh] overflow-y-auto text-xs font-sans">
              <div className="grid grid-cols-2 sm:grid-cols-4 gap-2 text-center font-mono">
                <div className="rounded-lg bg-slate-50 dark:bg-white/[0.03] p-2 border border-slate-100 dark:border-white/5">
                  <div className="text-[10px] text-slate-400">Method</div>
                  <div className="text-sm font-bold text-indigo-600 dark:text-indigo-400 mt-0.5">{inspectedQuery.method}</div>
                </div>
                <div className="rounded-lg bg-slate-50 dark:bg-white/[0.03] p-2 border border-slate-100 dark:border-white/5">
                  <div className="text-[10px] text-slate-400">Status</div>
                  <div className="text-sm font-bold text-slate-900 dark:text-slate-100 mt-0.5">{inspectedQuery.status_code}</div>
                </div>
                <div className="rounded-lg bg-slate-50 dark:bg-white/[0.03] p-2 border border-slate-100 dark:border-white/5">
                  <div className="text-[10px] text-slate-400">Latency</div>
                  <div className="text-sm font-bold text-emerald-600 dark:text-emerald-400 mt-0.5">{inspectedQuery.latency_ms}ms</div>
                </div>
                <div className="rounded-lg bg-slate-50 dark:bg-white/[0.03] p-2 border border-slate-100 dark:border-white/5">
                  <div className="text-[10px] text-slate-400">Shield Origin</div>
                  <div className="text-sm font-bold text-slate-800 dark:text-slate-200 mt-0.5">{inspectedQuery.data_source}</div>
                </div>
              </div>

              <div className="space-y-1">
                <div className="text-[11px] font-bold text-slate-500 uppercase tracking-wider">Requested URI Path</div>
                <div className="font-mono text-xs p-2.5 rounded-lg bg-slate-50 dark:bg-white/[0.02] border border-slate-200 dark:border-white/10 break-all text-slate-900 dark:text-slate-100">
                  {inspectedQuery.path}
                </div>
              </div>

              <div className="grid grid-cols-1 sm:grid-cols-2 gap-3">
                <div className="space-y-1">
                  <div className="text-[11px] font-bold text-slate-500 uppercase tracking-wider">Client Connection</div>
                  <div className="p-2.5 rounded-lg bg-slate-50 dark:bg-white/[0.02] border border-slate-200 dark:border-white/10 space-y-1 font-mono text-[11px]">
                    <div>IP: <strong>{inspectedQuery.client_ip}</strong></div>
                    <div>Platform: <strong>{inspectedQuery.client_platform || 'web-admin'}</strong></div>
                    <div>App Version: <strong>{inspectedQuery.app_version || '1.0.0'}</strong></div>
                    <div>Device ID: <strong>{inspectedQuery.device_id || 'unspecified'}</strong></div>
                  </div>
                </div>

                <div className="space-y-1">
                  <div className="text-[11px] font-bold text-slate-500 uppercase tracking-wider">Infrastructure Classification</div>
                  <div className="p-2.5 rounded-lg bg-slate-50 dark:bg-white/[0.02] border border-slate-200 dark:border-white/10 space-y-1 font-mono text-[11px]">
                    <div>Type: <strong>{inspectedQuery.infrastructure_type || 'LOCAL_NETWORK'}</strong></div>
                    <div>ASN: <strong>{inspectedQuery.asn || 'AS_LOCAL'}</strong></div>
                    <div>Country: <strong>{inspectedQuery.country_code || 'US'}</strong></div>
                    <div>Threat Score: <strong className={(inspectedQuery.threat_score ?? 0) >= 50 ? 'text-rose-500' : 'text-emerald-500'}>{inspectedQuery.threat_score ?? 0}/100</strong></div>
                  </div>
                </div>
              </div>

              <div className="space-y-1">
                <div className="text-[11px] font-bold text-slate-500 uppercase tracking-wider">User-Agent Header</div>
                <div className="font-mono text-[11px] p-2.5 rounded-lg bg-slate-50 dark:bg-white/[0.02] border border-slate-200 dark:border-white/10 break-all text-slate-700 dark:text-slate-300">
                  {inspectedQuery.user_agent || 'Standard HTTP Client'}
                </div>
              </div>

              {inspectedQuery.query_params && Object.keys(inspectedQuery.query_params).length > 0 && (
                <div className="space-y-1">
                  <div className="text-[11px] font-bold text-slate-500 uppercase tracking-wider">Query Parameters</div>
                  <pre className="font-mono text-[11px] p-2.5 rounded-lg bg-slate-50 dark:bg-white/[0.02] border border-slate-200 dark:border-white/10 overflow-x-auto text-slate-800 dark:text-slate-200">
                    {JSON.stringify(inspectedQuery.query_params, null, 2)}
                  </pre>
                </div>
              )}

              {inspectedQuery.response_error && (
                <div className="space-y-1">
                  <div className="text-[11px] font-bold text-rose-500 uppercase tracking-wider">Error Details</div>
                  <div className="font-mono text-[11px] p-2.5 rounded-lg bg-rose-50 dark:bg-rose-950/20 border border-rose-200 dark:border-rose-900/40 text-rose-700 dark:text-rose-300">
                    {inspectedQuery.response_error}
                  </div>
                </div>
              )}
            </div>
          </div>
        </div>,
        document.body
      )}
    </div>
  );
};
