import React, { useState } from 'react';
import { useQuery } from '@tanstack/react-query';
import {
  ResponsiveContainer,
  AreaChart,
  Area,
  XAxis,
  YAxis,
  Tooltip,
  CartesianGrid,
  BarChart,
  Bar,
} from 'recharts';
import {
  IconAnalytics,
  IconTrending,
  IconZap,
  IconTarget,
  IconSearchMinimal,
  IconUsers,
  IconLayers,
  IconShield,
  IconClock,
  IconRefresh,
  IconDatabase,
  IconCheckCircle,
  IconActivity,
} from '../MinimalistIcons';
import { useConfirm } from '../ConfirmModal';
import type {
  UserAnalyticsOverview,
  CohortRetentionResponse,
  CreatorOpportunitiesResponse,
  AutomatedInsightsEngineResponse,
  BehaviorAnalyticsSummary,
} from '../../types/admin';
import { adminApi } from '../../lib/api';

interface AnalyticsOverviewPanelProps {
  overview?: UserAnalyticsOverview;
  behavior?: BehaviorAnalyticsSummary;
  cohortsData?: CohortRetentionResponse;
  creatorOpp?: CreatorOpportunitiesResponse;
  automatedInsights?: AutomatedInsightsEngineResponse;
  isLoading: boolean;
  windowDays: number;
  onToast: (msg: string, type?: 'success' | 'error') => void;
  onRefresh: () => void;
}

export const AnalyticsOverviewPanel: React.FC<AnalyticsOverviewPanelProps> = ({
  overview,
  behavior,
  cohortsData,
  creatorOpp,
  automatedInsights,
  isLoading,
  windowDays,
  onToast,
  onRefresh,
}) => {
  const confirm = useConfirm();
  const [pruning, setPruning] = useState(false);

  const { data: apiCatalog } = useQuery({
    queryKey: ['analytics-overview-api-catalog'],
    queryFn: adminApi.getApiEndpoints,
    staleTime: 30_000,
  });

  const { data: systemStats } = useQuery({
    queryKey: ['analytics-overview-sys-stats'],
    queryFn: adminApi.getAnalyticsOverview,
    staleTime: 30_000,
  });

  const latencySummary = React.useMemo(() => {
    const active = (apiCatalog?.endpoints || []).filter((e) => e.total_calls_24h > 0);
    if (active.length === 0) {
      return { p50: null, p95: null, p99: null, avg: apiCatalog?.avg_system_latency_ms ?? null };
    }
    const maxOf = (vals: number[]) => Math.round(Math.max(...vals));
    const avgOf = (vals: number[]) => Math.round(vals.reduce((a, b) => a + b, 0) / vals.length);
    return {
      p50: avgOf(active.map((e) => e.p50_latency_ms)),
      p95: maxOf(active.map((e) => e.p95_latency_ms)),
      p99: maxOf(active.map((e) => e.p99_latency_ms)),
      avg: Math.round(apiCatalog?.avg_system_latency_ms ?? 0),
    };
  }, [apiCatalog]);

  // Time series data combining daily active and signups
  const timeSeriesData = React.useMemo(() => {
    if (!overview?.daily_active_trend) return [];
    const signupMap = new Map((overview.daily_signup_trend || []).map((s) => [s.label, s.value]));
    return overview.daily_active_trend.map((a) => ({
      date: a.label.length >= 5 ? a.label.slice(-5) : a.label,
      active: a.value,
      signups: signupMap.get(a.label) || 0,
    }));
  }, [overview]);

  // Session duration distribution bar chart data
  const sessionDurationData = React.useMemo(() => {
    if (!overview?.session_duration_buckets) return [];
    return [
      { bucket: '< 1 min', count: overview.session_duration_buckets['<1m'] || 0 },
      { bucket: '1 - 5 mins', count: overview.session_duration_buckets['1-5m'] || 0 },
      { bucket: '5 - 15 mins', count: overview.session_duration_buckets['5-15m'] || 0 },
      { bucket: '> 15 mins', count: overview.session_duration_buckets['>15m'] || 0 },
    ];
  }, [overview]);

  const handlePurgeRetention = async () => {
    const ok = await confirm({
      title: 'Prune Raw Telemetry Events?',
      message:
        'Prune raw telemetry events and search queries older than 90 days? Aggregated metrics and user stats will be preserved.',
      confirmLabel: 'Prune Older Data',
      variant: 'warning',
    });
    if (!ok) {
      return;
    }
    try {
      setPruning(true);
      const res = await adminApi.purgeExpiredTelemetry(90);
      onToast(`Retention maintenance complete: ${res.events_purged} events and ${res.search_queries_purged} search queries pruned.`, 'success');
      onRefresh();
    } catch {
      onToast('Failed to execute telemetry retention purge.', 'error');
    } finally {
      setPruning(false);
    }
  };

  return (
    <div className="space-y-6">
      {/* KPI Cards Grid */}
      <div className="grid grid-cols-2 gap-3 sm:grid-cols-3 lg:grid-cols-6">
        {/* Total Events */}
        <div className="rounded-xl border border-slate-200/80 dark:border-white/[0.08] bg-white dark:bg-[#141b29] p-4">
          <div className="flex items-center justify-between text-xs text-slate-500 dark:text-slate-400">
            <span>Total Events</span>
            <IconZap size={14} className="text-orange-500" />
          </div>
          <div className="mt-2 text-xl font-bold tracking-tight">
            {isLoading ? '...' : (behavior?.total_events ?? 0).toLocaleString()}
          </div>
          <p className="mt-1 text-[11px] text-slate-400">{windowDays}D event volume</p>
        </div>

        {/* Daily Active Users (DAU) */}
        <div className="rounded-xl border border-slate-200/80 dark:border-white/[0.08] bg-white dark:bg-[#141b29] p-4">
          <div className="flex items-center justify-between text-xs text-slate-500 dark:text-slate-400">
            <span>Daily Active (DAU)</span>
            <IconAnalytics size={14} className="text-sky-500" />
          </div>
          <div className="mt-2 text-xl font-bold tracking-tight text-sky-600 dark:text-sky-400">
            {isLoading ? '...' : (overview?.dau ?? behavior?.dau ?? 0).toLocaleString()}
          </div>
          <p className="mt-1 text-[11px] text-slate-400">24-hour active audience</p>
        </div>

        {/* Weekly Active Users (WAU) */}
        <div className="rounded-xl border border-slate-200/80 dark:border-white/[0.08] bg-white dark:bg-[#141b29] p-4">
          <div className="flex items-center justify-between text-xs text-slate-500 dark:text-slate-400">
            <span>Weekly Active (WAU)</span>
            <IconTarget size={14} className="text-amber-500" />
          </div>
          <div className="mt-2 text-xl font-bold tracking-tight text-amber-600 dark:text-amber-400">
            {isLoading ? '...' : (overview?.wau ?? behavior?.wau ?? 0).toLocaleString()}
          </div>
          <p className="mt-1 text-[11px] text-slate-400">7-day active audience</p>
        </div>

        {/* Monthly Active Users (MAU) */}
        <div className="rounded-xl border border-slate-200/80 dark:border-white/[0.08] bg-white dark:bg-[#141b29] p-4">
          <div className="flex items-center justify-between text-xs text-slate-500 dark:text-slate-400">
            <span>Monthly Active (MAU)</span>
            <IconTrending size={14} className="text-purple-500" />
          </div>
          <div className="mt-2 text-xl font-bold tracking-tight text-purple-600 dark:text-purple-400">
            {isLoading ? '...' : (overview?.mau ?? 0).toLocaleString()}
          </div>
          <p className="mt-1 text-[11px] text-slate-400">30-day active audience</p>
        </div>

        {/* Authenticated Users */}
        <div className="rounded-xl border border-slate-200/80 dark:border-white/[0.08] bg-white dark:bg-[#141b29] p-4">
          <div className="flex items-center justify-between text-xs text-slate-500 dark:text-slate-400">
            <span>Active Accounts</span>
            <IconUsers size={14} className="text-emerald-500" />
          </div>
          <div className="mt-2 text-xl font-bold tracking-tight text-emerald-600 dark:text-emerald-400">
            {isLoading ? '...' : (overview?.total_users || 0).toLocaleString()}
          </div>
          <p className="mt-1 text-[11px] text-slate-400">Registered member base</p>
        </div>

        {/* Avg Session Duration */}
        <div className="rounded-xl border border-slate-200/80 dark:border-white/[0.08] bg-white dark:bg-[#141b29] p-4">
          <div className="flex items-center justify-between text-xs text-slate-500 dark:text-slate-400">
            <span>Avg Session Dwell</span>
            <IconClock size={14} className="text-orange-500" />
          </div>
          <div className="mt-2 text-xl font-bold tracking-tight text-orange-600 dark:text-orange-400">
            {isLoading ? '...' : `${overview?.avg_session_duration_sec ? Math.round(overview.avg_session_duration_sec / 60) : (behavior?.avg_session_minutes ?? 0)}m`}
          </div>
          <p className="mt-1 text-[11px] text-slate-400">Average dwell per visit</p>
        </div>
      </div>

      {/* System Resilience & Telemetry Observability Ribbon */}
      <div className="grid grid-cols-1 md:grid-cols-3 gap-4">
        {/* Latency Percentile Spectrum Card */}
        <div className="rounded-xl border border-slate-200/80 dark:border-white/[0.08] bg-white dark:bg-[#141b29] p-4 flex flex-col justify-between shadow-xs">
          <div>
            <div className="flex items-center justify-between text-xs text-slate-500 dark:text-slate-400">
              <span className="font-semibold text-slate-700 dark:text-slate-300 flex items-center gap-1.5">
                <IconActivity size={14} className="text-orange-500" />
                Live Gateway Latency SLA
              </span>
              <span className="rounded bg-emerald-500/15 text-emerald-600 dark:text-emerald-400 px-2 py-0.5 text-[10px] font-mono font-bold">
                Target &lt;850ms
              </span>
            </div>
            <p className="text-[11px] text-slate-400 mt-1">Observed 24h percentile response distribution</p>
          </div>
          <div className="grid grid-cols-4 gap-2 pt-3 mt-3 border-t border-slate-100 dark:border-white/5 font-mono text-center">
            <div className="rounded-lg bg-slate-50 dark:bg-white/[0.02] p-2 border border-slate-200/60 dark:border-white/5">
              <div className="text-[10px] text-slate-400">AVG</div>
              <div className="text-xs font-bold text-slate-900 dark:text-white mt-0.5">
                {latencySummary.avg != null ? `${latencySummary.avg}ms` : 'N/A'}
              </div>
            </div>
            <div className="rounded-lg bg-slate-50 dark:bg-white/[0.02] p-2 border border-slate-200/60 dark:border-white/5">
              <div className="text-[10px] text-slate-400">P50</div>
              <div className="text-xs font-bold text-slate-900 dark:text-white mt-0.5">
                {latencySummary.p50 != null ? `${latencySummary.p50}ms` : 'N/A'}
              </div>
            </div>
            <div className="rounded-lg bg-slate-50 dark:bg-white/[0.02] p-2 border border-slate-200/60 dark:border-white/5">
              <div className="text-[10px] text-slate-400">P95</div>
              <div className="text-xs font-bold text-emerald-600 dark:text-emerald-400 mt-0.5">
                {latencySummary.p95 != null ? `${latencySummary.p95}ms` : 'N/A'}
              </div>
            </div>
            <div className="rounded-lg bg-slate-50 dark:bg-white/[0.02] p-2 border border-slate-200/60 dark:border-white/5">
              <div className="text-[10px] text-slate-400">P99</div>
              <div className="text-xs font-bold text-sky-600 dark:text-sky-400 mt-0.5">
                {latencySummary.p99 != null ? `${latencySummary.p99}ms` : 'N/A'}
              </div>
            </div>
          </div>
        </div>

        {/* Cache Shield Efficiency & DB Offload Card */}
        <div className="rounded-xl border border-slate-200/80 dark:border-white/[0.08] bg-white dark:bg-[#141b29] p-4 flex flex-col justify-between shadow-xs">
          <div>
            <div className="flex items-center justify-between text-xs text-slate-500 dark:text-slate-400">
              <span className="font-semibold text-slate-700 dark:text-slate-300 flex items-center gap-1.5">
                <IconShield size={14} className="text-sky-500" />
                Cache Shield Efficiency
              </span>
              <span className="rounded bg-sky-500/15 text-sky-600 dark:text-sky-400 px-2 py-0.5 text-[10px] font-mono font-bold">
                Live Cache Layer
              </span>
            </div>
            <p className="text-[11px] text-slate-400 mt-1">In-memory / Redis offload ratio on catalog traffic</p>
          </div>
          <div className="flex items-center justify-between pt-3 mt-3 border-t border-slate-100 dark:border-white/5">
            <div>
              <div className="text-2xl font-bold font-mono tracking-tight text-slate-900 dark:text-white">
                {systemStats?.stats?.cache_hit_ratio_pct != null ? `${systemStats.stats.cache_hit_ratio_pct}%` : '—'}
              </div>
              <div className="text-[10px] text-slate-400">Live cache hit ratio</div>
            </div>
            <div className="text-right font-mono text-[11px] space-y-0.5">
              <div className="text-emerald-600 dark:text-emerald-400 font-semibold">
                {systemStats?.stats?.in_flight_requests ?? 0} active requests
              </div>
              <div className="text-slate-400">
                {(apiCatalog?.total_queries_24h ?? 0).toLocaleString()} queries (24h)
              </div>
            </div>
          </div>
        </div>

        {/* Gateway & Catalog Health Card */}
        <div className="rounded-xl border border-slate-200/80 dark:border-white/[0.08] bg-white dark:bg-[#141b29] p-4 flex flex-col justify-between shadow-xs">
          <div>
            <div className="flex items-center justify-between text-xs text-slate-500 dark:text-slate-400">
              <span className="font-semibold text-slate-700 dark:text-slate-300 flex items-center gap-1.5">
                <IconDatabase size={14} className="text-emerald-500" />
                Endpoint &amp; Catalog Health
              </span>
              <span className="rounded bg-emerald-500/15 text-emerald-600 dark:text-emerald-400 px-2 py-0.5 text-[10px] font-mono font-bold">
                LIVE TELEMETRY
              </span>
            </div>
            <p className="text-[11px] text-slate-400 mt-1">Real-time route availability &amp; catalog metadata completeness</p>
          </div>
          <div className="flex items-center justify-between pt-3 mt-3 border-t border-slate-100 dark:border-white/5">
            <div>
              <div className="text-sm font-bold font-mono text-emerald-600 dark:text-emerald-400 flex items-center gap-1">
                <IconCheckCircle size={14} />
                <span>
                  {apiCatalog
                    ? `${apiCatalog.healthy_endpoints} / ${apiCatalog.total_endpoints} Healthy`
                    : 'Loading...'}
                </span>
              </div>
              <div className="text-[10px] text-slate-400 mt-0.5">
                Catalog completeness: {systemStats?.stats?.catalog_completeness_pct ?? '—'}%
              </div>
            </div>
            <div className="text-right text-[11px] font-mono text-slate-400">
              <div>{(systemStats?.stats?.total_anime ?? 0).toLocaleString()} titles</div>
              <div className="text-slate-500 text-[10px]">{behavior?.error_events_count ?? 0} client errors ({windowDays}d)</div>
            </div>
          </div>
        </div>
      </div>

      {/* Main Charts Row: 14-Day Growth Trends & Session Duration Distribution */}
      <div className="grid grid-cols-1 gap-6 lg:grid-cols-3">
        {/* Active Audience vs Signups (2 Cols) */}
        <div className="lg:col-span-2 rounded-2xl border border-slate-200/80 dark:border-white/[0.08] bg-white dark:bg-[#141b29] p-5 shadow-xs">
          <div className="flex items-center justify-between mb-4">
            <div>
              <h3 className="text-sm font-bold text-slate-900 dark:text-white">
                Daily Active Audience & Registration Velocity
              </h3>
              <p className="text-xs text-slate-500 dark:text-slate-400">
                14-day trailing unique active users vs new account signups
              </p>
            </div>
            <div className="flex items-center gap-3 text-xs">
              <span className="flex items-center gap-1.5 text-sky-600 dark:text-sky-400 font-medium">
                <span className="h-2 w-2 rounded-full bg-sky-500" /> Daily Active
              </span>
              <span className="flex items-center gap-1.5 text-orange-600 dark:text-orange-400 font-medium">
                <span className="h-2 w-2 rounded-full bg-orange-500" /> Signups
              </span>
            </div>
          </div>

          <div className="h-64 w-full">
            {timeSeriesData.length === 0 ? (
              <div className="flex h-full items-center justify-center text-xs text-slate-400">
                No time-series data recorded yet.
              </div>
            ) : (
              <ResponsiveContainer width="100%" height="100%">
                <AreaChart data={timeSeriesData} margin={{ top: 10, right: 10, left: -20, bottom: 0 }}>
                  <defs>
                    <linearGradient id="activeGrad" x1="0" y1="0" x2="0" y2="1">
                      <stop offset="5%" stopColor="#0ea5e9" stopOpacity={0.4} />
                      <stop offset="95%" stopColor="#0ea5e9" stopOpacity={0.0} />
                    </linearGradient>
                    <linearGradient id="signupsGrad" x1="0" y1="0" x2="0" y2="1">
                      <stop offset="5%" stopColor="#ea580c" stopOpacity={0.4} />
                      <stop offset="95%" stopColor="#ea580c" stopOpacity={0.0} />
                    </linearGradient>
                  </defs>
                  <CartesianGrid strokeDasharray="3 3" stroke="rgba(255,255,255,0.05)" />
                  <XAxis dataKey="date" stroke="#64748b" fontSize={11} tickLine={false} />
                  <YAxis stroke="#64748b" fontSize={11} tickLine={false} allowDecimals={false} />
                  <Tooltip
                    contentStyle={{
                      backgroundColor: '#0f141f',
                      borderColor: 'rgba(255,255,255,0.1)',
                      borderRadius: '0.75rem',
                      fontSize: '12px',
                      color: '#f8fafc',
                    }}
                  />
                  <Area
                    type="monotone"
                    dataKey="active"
                    stroke="#0ea5e9"
                    strokeWidth={2}
                    fillOpacity={1}
                    fill="url(#activeGrad)"
                  />
                  <Area
                    type="monotone"
                    dataKey="signups"
                    stroke="#ea580c"
                    strokeWidth={2}
                    fillOpacity={1}
                    fill="url(#signupsGrad)"
                  />
                </AreaChart>
              </ResponsiveContainer>
            )}
          </div>
        </div>

        {/* Session Duration Distribution (1 Col) */}
        <div className="rounded-2xl border border-slate-200/80 dark:border-white/[0.08] bg-white dark:bg-[#141b29] p-5 shadow-xs">
          <div className="mb-4">
            <h3 className="text-sm font-bold text-slate-900 dark:text-white">
              Session Dwell Distribution
            </h3>
            <p className="text-xs text-slate-500 dark:text-slate-400">
              User session durations across duration buckets
            </p>
          </div>

          <div className="h-64 w-full">
            {sessionDurationData.length === 0 ? (
              <div className="flex h-full items-center justify-center text-xs text-slate-400">
                Awaiting session metrics...
              </div>
            ) : (
              <ResponsiveContainer width="100%" height="100%">
                <BarChart data={sessionDurationData} margin={{ top: 10, right: 10, left: -20, bottom: 20 }}>
                  <CartesianGrid strokeDasharray="3 3" stroke="rgba(255,255,255,0.05)" />
                  <XAxis dataKey="bucket" stroke="#64748b" fontSize={10} tickLine={false} interval={0} angle={-15} textAnchor="end" />
                  <YAxis stroke="#64748b" fontSize={11} tickLine={false} allowDecimals={false} />
                  <Tooltip
                    contentStyle={{
                      backgroundColor: '#0f141f',
                      borderColor: 'rgba(255,255,255,0.1)',
                      borderRadius: '0.75rem',
                      fontSize: '12px',
                      color: '#f8fafc',
                    }}
                  />
                  <Bar dataKey="count" fill="#ea580c" radius={[4, 4, 0, 0]} />
                </BarChart>
              </ResponsiveContainer>
            )}
          </div>
        </div>
      </div>

      {/* Row: Automated Insights Engine */}
      {automatedInsights && automatedInsights.insights.length > 0 && (
        <div className="rounded-2xl border border-slate-200/80 dark:border-white/[0.08] bg-white dark:bg-[#141b29] p-5 shadow-xs">
          <div className="flex items-center justify-between mb-4">
            <div>
              <div className="flex items-center gap-2">
                <h3 className="text-sm font-bold text-slate-900 dark:text-white">
                  Automated Intelligence & System Advisory
                </h3>
                <span className="rounded-md bg-orange-500/15 px-2 py-0.5 text-[10px] font-bold uppercase tracking-wider text-orange-600 dark:text-orange-400">
                  Synthesized Insights
                </span>
              </div>
              <p className="text-xs text-slate-500 dark:text-slate-400">
                Rule-based and heuristic diagnostic patterns generated from live behavior telemetry
              </p>
            </div>
          </div>

          <div className="grid grid-cols-1 md:grid-cols-2 lg:grid-cols-3 gap-3.5">
            {automatedInsights.insights.map((ins) => {
              const borderTheme =
                ins.severity === 'high'
                  ? 'border-rose-500/30 bg-rose-500/5'
                  : ins.severity === 'medium'
                  ? 'border-amber-500/30 bg-amber-500/5'
                  : 'border-sky-500/30 bg-sky-500/5';
              const badgeTheme =
                ins.severity === 'high'
                  ? 'bg-rose-500/15 text-rose-500'
                  : ins.severity === 'medium'
                  ? 'bg-amber-500/15 text-amber-500'
                  : 'bg-sky-500/15 text-sky-500';

              return (
                <div
                  key={ins.id}
                  className={`flex flex-col justify-between rounded-xl border p-4 transition-all ${borderTheme}`}
                >
                  <div>
                    <div className="flex items-center justify-between mb-2">
                      <span className={`rounded-md px-2 py-0.5 text-[10px] font-bold uppercase tracking-wider ${badgeTheme}`}>
                        {ins.category}
                      </span>
                      <span className="font-mono text-[10px] text-slate-400 font-medium">
                        Evidence: {ins.evidence_level}
                      </span>
                    </div>
                    <h4 className="font-bold text-sm text-slate-900 dark:text-white">{ins.title}</h4>
                    <p className="mt-1 text-xs text-slate-600 dark:text-slate-300 leading-relaxed">{ins.summary}</p>
                  </div>

                  <div className="mt-3 border-t border-slate-200/60 dark:border-white/[0.08] pt-2.5">
                    <div className="flex items-center justify-between text-[11px] font-mono text-slate-400 mb-1">
                      <span>Signal:</span>
                      <span className="font-semibold text-slate-700 dark:text-slate-200">{ins.evidence_metric}</span>
                    </div>
                    <p className="text-[11px] text-orange-600 dark:text-orange-400 font-medium leading-normal">
                      Recommendation: {ins.recommendation}
                    </p>
                  </div>
                </div>
              );
            })}
          </div>
        </div>
      )}

      {/* Row: Weekly Cohort Retention Heatmap */}
      <div className="rounded-2xl border border-slate-200/80 dark:border-white/[0.08] bg-white dark:bg-[#141b29] p-5 shadow-xs">
        <div className="flex flex-col gap-2 sm:flex-row sm:items-center sm:justify-between mb-4">
          <div>
            <div className="flex items-center gap-2">
              <h3 className="text-sm font-bold text-slate-900 dark:text-white">
                Weekly User Cohort Retention Matrix (Last 8 Weeks)
              </h3>
              <span className="rounded-full bg-emerald-500/10 px-2 py-0.5 text-[10px] font-semibold text-emerald-400 border border-emerald-500/20">
                Heatmap
              </span>
            </div>
            <p className="text-xs text-slate-500 dark:text-slate-400">
              Percentage of registered user cohorts active at Day 1, 7, 14, and 30 intervals
            </p>
          </div>

          {cohortsData && (
            <div className="flex flex-wrap items-center gap-2 text-xs">
              <span className="rounded-lg border border-slate-200 dark:border-white/10 px-2.5 py-1 text-slate-500 dark:text-slate-400 bg-slate-50 dark:bg-slate-900">
                Avg D1: <strong className="text-slate-800 dark:text-white">{cohortsData.avg_day_1_pct}%</strong>
              </span>
              <span className="rounded-lg border border-slate-200 dark:border-white/10 px-2.5 py-1 text-slate-500 dark:text-slate-400 bg-slate-50 dark:bg-slate-900">
                Avg D7: <strong className="text-slate-800 dark:text-white">{cohortsData.avg_day_7_pct}%</strong>
              </span>
              <span className="rounded-lg border border-slate-200 dark:border-white/10 px-2.5 py-1 text-slate-500 dark:text-slate-400 bg-slate-50 dark:bg-slate-900">
                Avg D14: <strong className="text-slate-800 dark:text-white">{cohortsData.avg_day_14_pct}%</strong>
              </span>
              <span className="rounded-lg border border-slate-200 dark:border-white/10 px-2.5 py-1 text-slate-500 dark:text-slate-400 bg-slate-50 dark:bg-slate-900">
                Avg D30: <strong className="text-slate-800 dark:text-white">{cohortsData.avg_day_30_pct}%</strong>
              </span>
            </div>
          )}
        </div>

        {cohortsData?.cohorts.length === 0 ? (
          <div className="py-8 text-center text-xs text-slate-400">No cohort retention data available yet.</div>
        ) : (
          <div tabIndex={0} role="region" aria-label="User cohort retention table" className="overflow-x-auto rounded-xl border border-slate-200/80 dark:border-white/[0.08] focus:outline-none focus:ring-1 focus:ring-orange-500/50">
            <table className="w-full text-left text-xs">
              <thead className="border-b border-slate-200/80 dark:border-white/[0.08] bg-slate-50/75 dark:bg-slate-900/50 text-[11px] font-semibold text-slate-400">
                <tr>
                  <th className="px-4 py-2.5">Cohort Week</th>
                  <th className="px-4 py-2.5 text-center">New Users</th>
                  <th className="px-4 py-2.5 text-center">Day 1</th>
                  <th className="px-4 py-2.5 text-center">Day 7</th>
                  <th className="px-4 py-2.5 text-center">Day 14</th>
                  <th className="px-4 py-2.5 text-center">Day 30</th>
                </tr>
              </thead>
              <tbody className="divide-y divide-slate-200/60 dark:divide-white/[0.05]">
                {cohortsData?.cohorts.map((c) => {
                  const renderCell = (pct: number | null) => {
                    if (pct === null) {
                      return <span className="text-slate-400 font-mono italic">Pending</span>;
                    }
                    if (c.new_users === 0) {
                      return <span className="text-slate-500 font-mono">—</span>;
                    }
                    let cellBg = 'bg-slate-500/10 text-slate-400';
                    if (pct >= 40) cellBg = 'bg-emerald-500/25 text-emerald-300 font-bold border border-emerald-500/30';
                    else if (pct >= 25) cellBg = 'bg-emerald-500/15 text-emerald-400 font-semibold';
                    else if (pct >= 10) cellBg = 'bg-amber-500/15 text-amber-300 font-medium';

                    return (
                      <span className={`inline-block min-w-[54px] rounded-md px-2 py-0.5 text-center font-mono text-[11px] ${cellBg}`}>
                        {pct}%
                      </span>
                    );
                  };

                  return (
                    <tr key={c.cohort_week} className="hover:bg-slate-50/50 dark:hover:bg-white/[0.02]">
                      <td className="px-4 py-2.5 font-medium text-slate-800 dark:text-slate-200">
                        {c.cohort_week}
                      </td>
                      <td className="px-4 py-2.5 text-center font-mono font-semibold text-slate-700 dark:text-slate-300">
                        {c.new_users}
                      </td>
                      <td className="px-4 py-2.5 text-center">{renderCell(c.day_1_pct)}</td>
                      <td className="px-4 py-2.5 text-center">{renderCell(c.day_7_pct)}</td>
                      <td className="px-4 py-2.5 text-center">{renderCell(c.day_14_pct)}</td>
                      <td className="px-4 py-2.5 text-center">{renderCell(c.day_30_pct)}</td>
                    </tr>
                  );
                })}
              </tbody>
            </table>
          </div>
        )}
      </div>

      {/* Retention Maintenance Action Card */}
      <div className="flex flex-col sm:flex-row sm:items-center sm:justify-between rounded-xl border border-slate-200/80 dark:border-white/[0.08] bg-slate-50/80 dark:bg-[#0f141f] p-4 text-xs">
        <div className="flex items-center gap-3">
          <div className="flex h-8 w-8 items-center justify-center rounded-lg bg-orange-500/10 text-orange-600 dark:text-orange-400">
            <IconShield size={16} />
          </div>
          <div>
            <h4 className="font-bold text-slate-900 dark:text-white">Privacy & Telemetry Retention Policy</h4>
            <p className="text-slate-500 dark:text-slate-400">
              Raw behavior events and search logs older than 90 days are safely pruned to minimize data footprint.
            </p>
          </div>
        </div>
        <button
          onClick={handlePurgeRetention}
          disabled={pruning}
          className="mt-3 sm:mt-0 inline-flex items-center gap-1.5 rounded-lg border border-slate-200 dark:border-white/10 bg-white dark:bg-slate-900 px-3 py-1.5 text-xs font-semibold text-slate-700 dark:text-slate-300 hover:bg-slate-50 dark:hover:bg-slate-800 transition-colors disabled:opacity-50"
        >
          <IconRefresh className={`h-3 w-3 ${pruning ? 'animate-spin' : ''}`} />
          <span>{pruning ? 'Pruning...' : 'Prune Expired (90D+)'}</span>
        </button>
      </div>
    </div>
  );
};
