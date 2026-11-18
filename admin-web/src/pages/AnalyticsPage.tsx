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
  IconArrowRight,
  IconRefresh,
  IconDownload,
} from '../components/MinimalistIcons';
import { ErrorStateCard } from '../components/ErrorStateCard';
import { adminApi } from '../lib/api';
import type { NavSection } from '../components/CommandPalette';

interface AnalyticsPageProps {
  onToast: (msg: string, type?: 'success' | 'error') => void;
  onNavigate?: (tab: NavSection) => void;
}

export const AnalyticsPage: React.FC<AnalyticsPageProps> = ({ onToast, onNavigate }) => {
  const [windowDays, setWindowDays] = useState<number>(30);

  // 1. Core Platform Behavior & Funnels Query
  const {
    data: behavior,
    isLoading: loadingBehavior,
    isError: errorBehavior,
    refetch: refetchBehavior,
    isFetching: fetchingBehavior,
  } = useQuery({
    queryKey: ['admin-analytics-behavior', windowDays],
    queryFn: () => adminApi.getBehaviorAnalytics(windowDays),
    staleTime: 15_000,
  });

  // 2. High-Level Growth Overview Query (14-day time series)
  const {
    data: overview,
    isLoading: loadingOverview,
    isError: errorOverview,
    refetch: refetchOverview,
  } = useQuery({
    queryKey: ['admin-analytics-overview'],
    queryFn: adminApi.getAnalyticsOverview,
    staleTime: 30_000,
  });

  // 3. Creator Opportunities & Breakout Series
  const { data: creatorOpp, isLoading: loadingOpp } = useQuery({
    queryKey: ['admin-creator-opportunities'],
    queryFn: () => adminApi.getCreatorOpportunities(6),
    staleTime: 60_000,
  });

  // 4. Cohort Retention Matrix (last 8 weeks)
  const {
    data: cohortsData,
    isLoading: loadingCohorts,
    refetch: refetchCohorts,
  } = useQuery({
    queryKey: ['admin-cohort-retention'],
    queryFn: () => adminApi.getCohortRetention(8),
    staleTime: 60_000,
  });

  const [exporting, setExporting] = useState<string | null>(null);

  const handleExport = async (format: 'csv' | 'json') => {
    try {
      setExporting(format);
      await adminApi.exportAnalytics(format);
      onToast(`Analytics exported as ${format.toUpperCase()} successfully.`, 'success');
    } catch {
      onToast(`Failed to export analytics ${format.toUpperCase()}.`, 'error');
    } finally {
      setExporting(null);
    }
  };

  const isLoading = loadingBehavior || loadingOverview || loadingCohorts;

  // Prepare dual-line trend data combining daily signups and daily ratings
  const timeSeriesData = React.useMemo(() => {
    if (!overview?.daily_signups) return [];
    const ratingsMap = new Map((overview.daily_ratings || []).map((r) => [r.label, r.value]));
    return overview.daily_signups.map((s) => ({
      date: s.label.length >= 5 ? s.label.slice(-5) : s.label,
      signups: s.value,
      ratings: ratingsMap.get(s.label) || 0,
    }));
  }, [overview]);

  const handleManualRefresh = async () => {
    await Promise.all([refetchBehavior(), refetchCohorts()]);
    onToast('Analytics telemetry refreshed.', 'success');
  };

  return (
    <div className="space-y-6">
      {/* Top Header & Range Filter Bar */}
      <div className="flex flex-col gap-4 sm:flex-row sm:items-center sm:justify-between rounded-2xl border border-slate-200/80 dark:border-white/[0.08] bg-white/70 dark:bg-[#141b29]/80 p-5 backdrop-blur-md shadow-xs">
        <div>
          <div className="flex items-center gap-2.5">
            <div className="flex h-9 w-9 items-center justify-center rounded-xl bg-orange-500/10 text-orange-600 dark:text-orange-400">
              <IconAnalytics size={20} />
            </div>
            <div>
              <h1 className="text-lg font-bold tracking-tight text-slate-900 dark:text-white">
                Platform Analytics & Behavioral Telemetry
              </h1>
              <p className="text-xs text-slate-500 dark:text-slate-400">
                Live audience engagement metrics, conversion funnels, search discovery, and recommendations.
              </p>
            </div>
          </div>
        </div>

        <div className="flex flex-wrap items-center gap-2">
          {/* Time Window Pills */}
          <div className="flex items-center rounded-xl border border-slate-200 dark:border-white/10 bg-slate-100/80 dark:bg-slate-900/80 p-1">
            {[7, 14, 30, 90].map((d) => (
              <button
                key={d}
                onClick={() => setWindowDays(d)}
                className={`rounded-lg px-2.5 py-1 text-xs font-semibold transition-all ${
                  windowDays === d
                    ? 'bg-orange-600 text-white shadow-xs'
                    : 'text-slate-600 dark:text-slate-400 hover:text-slate-900 dark:hover:text-white'
                }`}
              >
                {d}D
              </button>
            ))}
          </div>

          <button
            onClick={handleManualRefresh}
            disabled={fetchingBehavior}
            className="inline-flex items-center gap-1.5 rounded-xl border border-slate-200 dark:border-white/10 bg-white dark:bg-slate-900 px-3 py-1.5 text-xs font-semibold text-slate-700 dark:text-slate-300 hover:bg-slate-50 dark:hover:bg-slate-800 transition-colors disabled:opacity-50"
          >
            <IconRefresh className={`h-3.5 w-3.5 ${fetchingBehavior ? 'animate-spin' : ''}`} />
            <span>Refresh</span>
          </button>

          {/* Export BI Reports */}
          <div className="flex items-center gap-1.5">
            <button
              onClick={() => handleExport('csv')}
              disabled={!!exporting}
              className="inline-flex items-center gap-1.5 rounded-xl border border-slate-200 dark:border-white/10 bg-white dark:bg-slate-900 px-3 py-1.5 text-xs font-semibold text-slate-700 dark:text-slate-300 hover:bg-slate-50 dark:hover:bg-slate-800 transition-colors disabled:opacity-50"
              title="Download platform telemetry, search intelligence & cohorts as CSV"
            >
              <IconDownload className="h-3.5 w-3.5 text-slate-400" />
              <span>{exporting === 'csv' ? 'Exporting...' : 'Export CSV'}</span>
            </button>
            <button
              onClick={() => handleExport('json')}
              disabled={!!exporting}
              className="inline-flex items-center gap-1 rounded-xl border border-slate-200 dark:border-white/10 bg-white dark:bg-slate-900 px-2.5 py-1.5 text-xs font-semibold text-slate-700 dark:text-slate-300 hover:bg-slate-50 dark:hover:bg-slate-800 transition-colors disabled:opacity-50"
              title="Export structured analytics JSON"
            >
              <span>{exporting === 'json' ? '...' : 'JSON'}</span>
            </button>
          </div>
        </div>
      </div>

      {errorBehavior && errorOverview && (
        <ErrorStateCard
          title="Analytics Telemetry Unavailable"
          message="Could not connect to the AniTrack analytics engine. Telemetry services may be undergoing maintenance or the backend may be offline."
          onRetry={() => {
            refetchBehavior();
            refetchOverview();
            refetchCohorts();
          }}
          retryLabel="Retry Analytics Fetch"
        />
      )}

      {/* KPI Stat Cards Grid */}
      <div className="grid grid-cols-2 gap-3 sm:grid-cols-3 lg:grid-cols-6">
        {/* Total Events */}
        <div className="rounded-xl border border-slate-200/80 dark:border-white/[0.08] bg-white dark:bg-[#141b29] p-4">
          <div className="flex items-center justify-between text-xs text-slate-500 dark:text-slate-400">
            <span>Telemetry Events</span>
            <IconZap size={14} className="text-orange-500" />
          </div>
          <div className="mt-2 text-xl font-bold tracking-tight">
            {isLoading ? '...' : (behavior?.total_events || 0).toLocaleString()}
          </div>
          <p className="mt-1 text-[11px] text-slate-400">{windowDays}D interaction trail</p>
        </div>

        {/* Daily Active Users (DAU) */}
        <div className="rounded-xl border border-slate-200/80 dark:border-white/[0.08] bg-white dark:bg-[#141b29] p-4">
          <div className="flex items-center justify-between text-xs text-slate-500 dark:text-slate-400">
            <span>Daily Active (DAU)</span>
            <IconAnalytics size={14} className="text-sky-500" />
          </div>
          <div className="mt-2 text-xl font-bold tracking-tight">
            {isLoading ? '...' : (behavior?.dau || 0).toLocaleString()}
          </div>
          <p className="mt-1 text-[11px] text-slate-400">Daily unique audience</p>
        </div>

        {/* Weekly Active Users (WAU) */}
        <div className="rounded-xl border border-slate-200/80 dark:border-white/[0.08] bg-white dark:bg-[#141b29] p-4">
          <div className="flex items-center justify-between text-xs text-slate-500 dark:text-slate-400">
            <span>Weekly Active (WAU)</span>
            <IconTarget size={14} className="text-amber-500" />
          </div>
          <div className="mt-2 text-xl font-bold tracking-tight">
            {isLoading ? '...' : (behavior?.wau || 0).toLocaleString()}
          </div>
          <p className="mt-1 text-[11px] text-slate-400">7-day active users</p>
        </div>

        {/* Recommendation CTR */}
        <div className="rounded-xl border border-slate-200/80 dark:border-white/[0.08] bg-white dark:bg-[#141b29] p-4">
          <div className="flex items-center justify-between text-xs text-slate-500 dark:text-slate-400">
            <span>Discovery CTR</span>
            <IconSearchMinimal size={14} className="text-emerald-500" />
          </div>
          <div className="mt-2 text-xl font-bold tracking-tight">
            {isLoading ? '...' : `${behavior?.recommendation_ctr_percent ?? 0}%`}
          </div>
          <p className="mt-1 text-[11px] text-slate-400">Recommendation clickthrough</p>
        </div>

        {/* Active Accounts */}
        <div className="rounded-xl border border-slate-200/80 dark:border-white/[0.08] bg-white dark:bg-[#141b29] p-4">
          <div className="flex items-center justify-between text-xs text-slate-500 dark:text-slate-400">
            <span>Active Users</span>
            <IconUsers size={14} className="text-sky-500" />
          </div>
          <div className="mt-2 text-xl font-bold tracking-tight">
            {loadingOverview ? '...' : (overview?.stats?.active_users || 0).toLocaleString()}
          </div>
          <p className="mt-1 text-[11px] text-slate-400">Authenticated base</p>
        </div>

        {/* Funnel Health */}
        <div className="rounded-xl border border-slate-200/80 dark:border-white/[0.08] bg-white dark:bg-[#141b29] p-4">
          <div className="flex items-center justify-between text-xs text-slate-500 dark:text-slate-400">
            <span>Funnel Efficiency</span>
            <IconLayers size={14} className="text-orange-500" />
          </div>
          <div className="mt-2 text-xl font-bold tracking-tight text-orange-600 dark:text-orange-400">
            {isLoading
              ? '...'
              : `${behavior?.watchlist_funnel?.[1]?.conversion_percent || 100}%`}
          </div>
          <p className="mt-1 text-[11px] text-emerald-500">Normal operations</p>
        </div>
      </div>

      {/* Main Charts Row */}
      <div className="grid grid-cols-1 gap-6 lg:grid-cols-3">
        {/* User Growth & Community Activity Trends (2 Cols) */}
        <div className="lg:col-span-2 rounded-2xl border border-slate-200/80 dark:border-white/[0.08] bg-white dark:bg-[#141b29] p-5 shadow-xs">
          <div className="flex items-center justify-between mb-4">
            <div>
              <h3 className="text-sm font-bold text-slate-900 dark:text-white">
                14-Day Growth & Interaction Trends
              </h3>
              <p className="text-xs text-slate-500 dark:text-slate-400">
                User registrations vs. AniTrack community ratings logged daily
              </p>
            </div>
            <div className="flex items-center gap-3 text-xs">
              <span className="flex items-center gap-1.5 text-sky-600 dark:text-sky-400 font-medium">
                <span className="h-2 w-2 rounded-full bg-sky-500" /> Signups
              </span>
              <span className="flex items-center gap-1.5 text-orange-600 dark:text-orange-400 font-medium">
                <span className="h-2 w-2 rounded-full bg-orange-500" /> Ratings
              </span>
            </div>
          </div>

          <div className="h-64 w-full">
            {timeSeriesData.length === 0 ? (
              <div className="flex h-full items-center justify-center text-xs text-slate-400">
                No time-series data available yet.
              </div>
            ) : (
              <ResponsiveContainer width="100%" height="100%">
                <AreaChart data={timeSeriesData} margin={{ top: 10, right: 10, left: -20, bottom: 0 }}>
                  <defs>
                    <linearGradient id="signupGrad" x1="0" y1="0" x2="0" y2="1">
                      <stop offset="5%" stopColor="#0ea5e9" stopOpacity={0.4} />
                      <stop offset="95%" stopColor="#0ea5e9" stopOpacity={0.0} />
                    </linearGradient>
                    <linearGradient id="ratingGrad" x1="0" y1="0" x2="0" y2="1">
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
                    dataKey="signups"
                    stroke="#0ea5e9"
                    strokeWidth={2}
                    fillOpacity={1}
                    fill="url(#signupGrad)"
                  />
                  <Area
                    type="monotone"
                    dataKey="ratings"
                    stroke="#ea580c"
                    strokeWidth={2}
                    fillOpacity={1}
                    fill="url(#ratingGrad)"
                  />
                </AreaChart>
              </ResponsiveContainer>
            )}
          </div>
        </div>

        {/* Watchlist Conversion Funnel (1 Col) */}
        <div className="rounded-2xl border border-slate-200/80 dark:border-white/[0.08] bg-white dark:bg-[#141b29] p-5 shadow-xs">
          <div className="mb-4">
            <h3 className="text-sm font-bold text-slate-900 dark:text-white">
              Watchlist Funnel
            </h3>
            <div className="flex items-center gap-1.5 text-xs text-slate-500 dark:text-slate-400 mt-0.5">
              <span>Browse</span>
              <IconArrowRight className="h-3 w-3" />
              <span>Detail</span>
              <IconArrowRight className="h-3 w-3" />
              <span>Watchlist</span>
            </div>
          </div>

          <div className="space-y-3.5">
            {(!behavior?.watchlist_funnel || behavior.watchlist_funnel.length === 0) ? (
              <div className="flex h-48 flex-col items-center justify-center text-center text-xs text-slate-400">
                <IconTarget size={24} className="mb-2 text-slate-500 opacity-60" />
                Funnel telemetry will calibrate as users interact with anime titles.
              </div>
            ) : (
              behavior.watchlist_funnel.map((step, idx) => (
                <div key={step.step} className="space-y-1">
                  <div className="flex items-center justify-between text-xs">
                    <span className="font-semibold text-slate-700 dark:text-slate-300">
                      {idx + 1}. {step.step}
                    </span>
                    <span className="font-mono text-slate-500 dark:text-slate-400">
                      {step.count.toLocaleString()} ({step.conversion_percent}%)
                    </span>
                  </div>
                  <div className="h-2 w-full overflow-hidden rounded-full bg-slate-100 dark:bg-slate-800">
                    <div
                      className="h-full rounded-full bg-gradient-to-r from-orange-500 to-amber-500 transition-all duration-500"
                      style={{ width: `${Math.min(100, Math.max(8, step.conversion_percent))}%` }}
                    />
                  </div>
                </div>
              ))
            )}
          </div>
        </div>
      </div>

      {/* Row 2: Search Intelligence & Zero-Result Discovery Gaps */}
      <div className="grid grid-cols-1 gap-6 lg:grid-cols-2">
        {/* Top Search Queries */}
        <div className="rounded-2xl border border-slate-200/80 dark:border-white/[0.08] bg-white dark:bg-[#141b29] p-5 shadow-xs">
          <div className="flex items-center justify-between mb-4">
            <div>
              <h3 className="text-sm font-bold text-slate-900 dark:text-white">
                Audience Search Volume (Top Queries)
              </h3>
              <p className="text-xs text-slate-500 dark:text-slate-400">
                Most frequent search queries entered across desktop and mobile
              </p>
            </div>
          </div>

          <div className="space-y-2.5">
            {(!behavior?.search_intelligence || behavior.search_intelligence.length === 0) ? (
              <p className="p-6 text-center text-xs text-slate-400">No search telemetry recorded yet.</p>
            ) : (
              behavior.search_intelligence.slice(0, 6).map((item, idx) => {
                const max = behavior.search_intelligence[0]?.searches || 1;
                const pct = Math.max(8, Math.round((item.searches / max) * 100));
                return (
                  <div key={item.query} className="space-y-1">
                    <div className="flex items-center justify-between text-xs">
                      <span className="font-semibold text-slate-700 dark:text-slate-300">
                        #{idx + 1} &ldquo;{item.query}&rdquo;
                      </span>
                      <span className="font-mono text-slate-500 dark:text-slate-400">
                        {item.searches} searches ({item.ctr_percent}% CTR)
                      </span>
                    </div>
                    <div className="h-2 w-full overflow-hidden rounded-full bg-slate-100 dark:bg-slate-800">
                      <div
                        className="h-full rounded-full bg-orange-600 transition-all duration-500"
                        style={{ width: `${pct}%` }}
                      />
                    </div>
                  </div>
                );
              })
            )}
          </div>
        </div>

        {/* Zero-Result Search Gap Telemetry */}
        <div className="rounded-2xl border border-slate-200/80 dark:border-white/[0.08] bg-white dark:bg-[#141b29] p-5 shadow-xs">
          <div className="flex items-center justify-between mb-4">
            <div>
              <h3 className="text-sm font-bold text-slate-900 dark:text-white">
                Zero-Result Search Discovery Gaps
              </h3>
              <p className="text-xs text-slate-500 dark:text-slate-400">
                Anime titles users searched for that had 0 results
              </p>
            </div>
            {onNavigate && (
              <button
                onClick={() => onNavigate('catalog')}
                className="inline-flex items-center gap-1 text-xs font-semibold text-orange-600 dark:text-orange-400 hover:underline transition"
              >
                <span>Import via Catalog</span>
                <IconArrowRight className="h-3 w-3" />
              </button>
            )}
          </div>

          <div className="divide-y divide-slate-100 dark:divide-white/[0.05] overflow-hidden rounded-xl border border-slate-200/80 dark:border-white/[0.08]">
            {(!overview?.zero_result_searches || overview.zero_result_searches.length === 0) ? (
              <p className="p-6 text-center text-xs text-slate-400">
                Great job! No unresolved zero-result searches found.
              </p>
            ) : (
              overview.zero_result_searches.slice(0, 6).map((item) => (
                <div key={item.query} className="flex items-center justify-between p-3 text-xs">
                  <div className="min-w-0 pr-3">
                    <span className="font-mono text-slate-800 dark:text-slate-200 font-semibold truncate block">
                      &ldquo;{item.query}&rdquo;
                    </span>
                    <span className="text-[10px] text-slate-400">
                      Last queried: {new Date(item.last_searched_at).toLocaleDateString()}
                    </span>
                  </div>
                  <span className="shrink-0 rounded-md bg-rose-500/10 px-2 py-0.5 text-[11px] font-bold text-rose-500">
                    {item.hits} misses
                  </span>
                </div>
              ))
            )}
          </div>
        </div>
      </div>

      {/* Row 3: Breakout Creator Opportunities (Trending Series) */}
      <div className="rounded-2xl border border-slate-200/80 dark:border-white/[0.08] bg-white dark:bg-[#141b29] p-5 shadow-xs">
        <div className="flex items-center justify-between mb-4">
          <div>
            <div className="flex items-center gap-2">
              <h3 className="text-sm font-bold text-slate-900 dark:text-white">
                Breakout Content Opportunities
              </h3>
              <span className="rounded-md bg-orange-500/15 px-2 py-0.5 text-[10px] font-bold uppercase tracking-wider text-orange-600 dark:text-orange-400">
                High Velocity
              </span>
            </div>
            <p className="text-xs text-slate-500 dark:text-slate-400">
              Anime titles experiencing surging interest, high watchlist conversion, and editorial potential
            </p>
          </div>
        </div>

        {loadingOpp ? (
          <div className="grid grid-cols-1 md:grid-cols-2 lg:grid-cols-3 gap-3">
            {[1, 2, 3].map((i) => (
              <div key={i} className="h-32 rounded-xl border border-slate-200 dark:border-white/10 bg-slate-50 dark:bg-white/[0.02] animate-pulse" />
            ))}
          </div>
        ) : (!creatorOpp?.opportunities || creatorOpp.opportunities.length === 0) ? (
          <div className="p-8 text-center text-xs text-slate-400">
            No breakout opportunities detected yet. Run community sync to refresh opportunity signals.
          </div>
        ) : (
          <div className="grid grid-cols-1 md:grid-cols-2 lg:grid-cols-3 gap-3.5">
            {creatorOpp.opportunities.map((opp) => (
              <div
                key={opp.opportunity_id}
                className="group relative flex flex-col justify-between overflow-hidden rounded-xl border border-slate-200/80 dark:border-white/[0.08] bg-slate-50/60 dark:bg-[#0f141f] p-4 transition-all hover:border-orange-500/40"
              >
                <div>
                  <div className="flex items-center justify-between mb-2">
                    <span className="rounded-md bg-orange-500/15 px-2 py-0.5 text-[10px] font-bold uppercase tracking-wider text-orange-600 dark:text-orange-400">
                      {opp.badge_label || opp.opportunity_type}
                    </span>
                    <span className="inline-flex items-center px-2 py-0.5 rounded-full bg-amber-500/15 border border-amber-500/30 font-mono text-[11px] font-bold text-amber-500">
                      Score: {opp.opportunity_score}
                    </span>
                  </div>
                  <h4 className="font-bold text-sm text-slate-900 dark:text-white line-clamp-1">
                    {opp.title || opp.anime_title}
                  </h4>
                  <p className="mt-1 text-xs text-slate-500 dark:text-slate-400 line-clamp-2">
                    {opp.hook_angle}
                  </p>
                </div>

                <div className="mt-3 flex items-center justify-between border-t border-slate-200/60 dark:border-white/[0.05] pt-2.5 text-[11px] text-slate-400">
                  <span>{opp.view_velocity_7d} views this week</span>
                  <span>{opp.watchlist_adds_7d} watchlist adds</span>
                </div>
              </div>
            ))}
          </div>
        )}
      </div>

      {/* Row 4: Weekly Cohort Retention Matrix (Heatmap) */}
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
              Percentage of weekly signups active at Day 1, 7, 14, and 30 milestone thresholds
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

        {loadingCohorts ? (
          <div className="py-8 text-center text-xs text-slate-400">Computing cohort retention matrix...</div>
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

      {/* Row 5: Actionable System & UX Insights */}
      {behavior?.actionable_insights && behavior.actionable_insights.length > 0 && (
        <div className="rounded-2xl border border-slate-200/80 dark:border-white/[0.08] bg-white dark:bg-[#141b29] p-5 shadow-xs">
          <div className="mb-4">
            <h3 className="text-sm font-bold text-slate-900 dark:text-white">
              Actionable UX &amp; Recommendation Insights
            </h3>
            <p className="text-xs text-slate-500 dark:text-slate-400">
              Heuristic observations generated from live telemetry patterns
            </p>
          </div>

          <div className="grid grid-cols-1 md:grid-cols-2 lg:grid-cols-3 gap-3">
            {behavior.actionable_insights.map((ins, i) => (
              <div
                key={i}
                className="flex items-start gap-3 rounded-xl border border-slate-200/60 dark:border-white/[0.06] bg-slate-50/50 dark:bg-slate-900/40 p-3.5 text-xs"
              >
                <div
                  className={`mt-0.5 h-2 w-2 shrink-0 rounded-full ${
                    ins.severity === 'high'
                      ? 'bg-rose-500'
                      : ins.severity === 'medium'
                      ? 'bg-amber-500'
                      : 'bg-sky-500'
                  }`}
                />
                <div className="min-w-0">
                  <div className="font-semibold text-slate-800 dark:text-slate-200">{ins.title}</div>
                  <p className="mt-0.5 text-slate-500 dark:text-slate-400 leading-relaxed">{ins.detail}</p>
                </div>
              </div>
            ))}
          </div>
        </div>
      )}
    </div>
  );
};
