import React from 'react';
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
  IconFilm,
  IconUsers,
  IconTarget,
  IconZap,
  IconImageOff,
  IconRefresh,
  IconPlus,
  IconDownload,
  IconWrench,
  IconCheckCircle,
  IconAlertTriangle,
  IconArrowRight,
  IconSearchMinimal,
} from '../components/MinimalistIcons';
import { ErrorStateCard } from '../components/ErrorStateCard';
import { adminApi } from '../lib/api';
import { useActiveTabPolling } from '../context/TabVisibilityContext';
import type { NavSection } from '../components/CommandPalette';

interface OverviewPageProps {
  onNavigate: (tab: NavSection) => void;
  onCreateAnime: () => void;
  onBulkImport: () => void;
  onRepairAssets: () => void;
  canWriteCatalog?: boolean;
  canSync?: boolean;
}

export const OverviewPage: React.FC<OverviewPageProps> = ({
  onNavigate,
  onCreateAnime,
  onBulkImport,
  onRepairAssets,
  canWriteCatalog = true,
  canSync = true,
}) => {
  const pollOverview = useActiveTabPolling(30_000);
  const { data, isLoading, isError, refetch, isFetching } = useQuery({
    queryKey: ['admin-analytics-overview'],
    queryFn: adminApi.getAnalyticsOverview,
    refetchInterval: pollOverview,
  });

  if (isError) {
    return (
      <div className="py-8">
        <ErrorStateCard
          title="Overview Analytics Unavailable"
          message="Could not retrieve real-time system metrics from the AniTrack API. The service may be starting up or under load."
          onRetry={() => refetch()}
          retryLabel="Retry Metrics Fetch"
        />
      </div>
    );
  }

  if (isLoading || !data) {
    return (
      <div className="grid grid-cols-1 md:grid-cols-2 xl:grid-cols-4 gap-4">
        {Array.from({ length: 8 }).map((_, i) => (
          <div
            key={i}
            className="h-28 rounded-xl border border-slate-200 dark:border-white/10 bg-white dark:bg-[#141b29] animate-pulse"
          />
        ))}
      </div>
    );
  }

  const { stats, daily_signups, daily_ratings, format_breakdown, top_genres, zero_result_searches } = data;

  const mergedTimeSeries = daily_signups.map((pt, idx) => ({
    label: pt.label.length > 5 ? pt.label.slice(5) : pt.label,
    signups: pt.value,
    ratings: daily_ratings[idx]?.value ?? 0,
  }));

  const kpiCards = [
    {
      label: 'Total Anime',
      value: stats.total_anime.toLocaleString(),
      sub: `${stats.custom_anime} custom · ${stats.total_episodes_count.toLocaleString()} episodes`,
      icon: IconFilm,
      accent: 'text-orange-500 bg-orange-500/10',
    },
    {
      label: 'Registered Users',
      value: stats.total_users.toLocaleString(),
      sub: `${stats.active_users.toLocaleString()} active accounts`,
      icon: IconUsers,
      accent: 'text-sky-500 bg-sky-500/10',
    },
    {
      label: 'Community Engagement',
      value: stats.total_ratings.toLocaleString(),
      sub: `${stats.total_watchlist_items.toLocaleString()} watchlist entries`,
      icon: IconTarget,
      accent: 'text-amber-500 bg-amber-500/10',
    },
    {
      label: 'Artwork Health',
      value: `${stats.missing_cover_count + stats.missing_banner_count}`,
      sub: `${stats.missing_cover_count} missing covers · ${stats.missing_banner_count} missing banners`,
      icon: IconImageOff,
      accent:
        stats.missing_cover_count + stats.missing_banner_count > 0
          ? 'text-rose-500 bg-rose-500/10'
          : 'text-emerald-500 bg-emerald-500/10',
    },
    {
      label: 'Catalog Completeness',
      value: `${stats.catalog_completeness_pct ?? 100}%`,
      sub: `${Math.max(0, stats.total_anime - Math.max(stats.missing_cover_count, stats.missing_banner_count))} of ${stats.total_anime} fully enriched`,
      icon: IconCheckCircle,
      accent: 'text-emerald-500 bg-emerald-500/10',
    },
    {
      label: 'Cache Efficiency',
      value: `${stats.cache_hit_ratio_pct ?? 100}%`,
      sub: `${stats.in_flight_requests ?? 0} in-flight · zero-disk latency`,
      icon: IconZap,
      accent: 'text-indigo-500 bg-indigo-500/10',
    },
  ];

  const healthEntries = Object.entries(stats.api_health || {});

  return (
    <div className="space-y-6">
      {/* Header action bar */}
      <div className="flex flex-col sm:flex-row sm:items-center justify-between gap-3">
        <div>
          <h2 className="text-xl font-bold tracking-tight">Executive Overview &amp; BI Telemetry</h2>
          <p className="text-xs text-slate-500 dark:text-slate-400">
            Last catalog sync:{' '}
            <span className="font-medium text-slate-700 dark:text-slate-300">
              {stats.last_sync_at ? new Date(stats.last_sync_at).toLocaleString() : 'Never'}
            </span>{' '}
            ({stats.last_sync_status}) · {stats.curations_count} active spotlight pins
          </p>
        </div>

        <div className="grid grid-cols-2 sm:grid-cols-4 items-center gap-2 w-full sm:w-auto">
          <button
            onClick={() => refetch()}
            className="w-full inline-flex items-center justify-center gap-1.5 rounded-lg border border-slate-200 dark:border-white/10 bg-white dark:bg-[#141b29] px-3 py-2 sm:py-1.5 text-xs font-medium hover:bg-slate-50 dark:hover:bg-white/5 transition"
          >
            <IconRefresh className={`h-3.5 w-3.5 ${isFetching ? 'animate-spin' : ''}`} />
            Refresh
          </button>
          <button
            onClick={onRepairAssets}
            disabled={!canSync}
            title={!canSync ? 'Requires sync:trigger permission' : undefined}
            className="w-full inline-flex items-center justify-center gap-1.5 rounded-lg border border-slate-200 dark:border-white/10 bg-white dark:bg-[#141b29] px-3 py-2 sm:py-1.5 text-xs font-medium hover:bg-slate-50 dark:hover:bg-white/5 transition disabled:opacity-40 disabled:cursor-not-allowed"
          >
            <IconWrench className="h-3.5 w-3.5 text-orange-500" />
            Repair Assets
          </button>
          <button
            onClick={onBulkImport}
            disabled={!canWriteCatalog}
            title={!canWriteCatalog ? 'Requires catalog:write permission' : undefined}
            className="w-full inline-flex items-center justify-center gap-1.5 rounded-lg border border-slate-200 dark:border-white/10 bg-white dark:bg-[#141b29] px-3 py-2 sm:py-1.5 text-xs font-medium hover:bg-slate-50 dark:hover:bg-white/5 transition disabled:opacity-40 disabled:cursor-not-allowed"
          >
            <IconDownload className="h-3.5 w-3.5 text-sky-500" />
            Bulk Import
          </button>
          <button
            onClick={onCreateAnime}
            disabled={!canWriteCatalog}
            title={!canWriteCatalog ? 'Requires catalog:write permission' : undefined}
            className="w-full inline-flex items-center justify-center gap-1.5 rounded-lg bg-orange-600 hover:bg-orange-500 text-white px-3.5 py-2 sm:py-1.5 text-xs font-semibold shadow-xs transition disabled:opacity-40 disabled:cursor-not-allowed"
          >
            <IconPlus className="h-3.5 w-3.5" />
            New Anime
          </button>
        </div>
      </div>

      {/* KPI Bento Grid */}
      <div className="grid grid-cols-1 sm:grid-cols-2 lg:grid-cols-3 gap-4 sm:gap-5">
        {kpiCards.map((card) => {
          const Icon = card.icon;
          return (
            <div
              key={card.label}
              className="rounded-xl border border-slate-200 dark:border-white/10 bg-white dark:bg-[#141b29] p-5 shadow-xs h-full flex flex-col justify-between hover:-translate-y-0.5 hover:shadow-md transition-all duration-200 cursor-default"
            >
              <div className="flex items-center justify-between">
                <span className="text-xs font-medium text-slate-500 dark:text-slate-400">
                  {card.label}
                </span>
                <span className={`inline-flex h-8 w-8 items-center justify-center rounded-lg ${card.accent}`}>
                  <Icon className="h-4 w-4" />
                </span>
              </div>
              <div className="mt-2 text-2xl font-bold tabular-nums tracking-tight">{card.value}</div>
              <div className="mt-1 text-[11px] text-slate-500 dark:text-slate-400">{card.sub}</div>
            </div>
          );
        })}
      </div>

      {/* Service Health Strip */}
      <div className="rounded-xl border border-slate-200 dark:border-white/10 bg-white dark:bg-[#141b29] px-4 py-3 flex flex-col sm:flex-row sm:items-center justify-between gap-3">
        <div className="text-xs font-semibold uppercase tracking-wider text-slate-500 dark:text-slate-400">
          Upstream Provider &amp; DB Health
        </div>
        <div className="flex flex-wrap items-center gap-2">
          {healthEntries.map(([name, status]) => {
            const ok = status.toLowerCase().includes('ok') || status.toLowerCase().includes('online');
            return (
              <span
                key={name}
                className={`inline-flex items-center gap-1.5 rounded-full px-2.5 py-1 text-xs font-medium border ${
                  ok
                    ? 'border-emerald-500/30 bg-emerald-500/10 text-emerald-600 dark:text-emerald-300'
                    : 'border-amber-500/30 bg-amber-500/10 text-amber-600 dark:text-amber-300'
                }`}
              >
                {ok ? <IconCheckCircle className="h-3.5 w-3.5" /> : <IconAlertTriangle className="h-3.5 w-3.5" />}
                <span className="capitalize">{name}</span>: {status}
              </span>
            );
          })}
        </div>
      </div>

      {/* Charts Row */}
      <div className="grid grid-cols-1 xl:grid-cols-3 gap-5">
        {/* 14-Day Velocity Chart */}
        <div className="xl:col-span-2 rounded-xl border border-slate-200 dark:border-white/10 bg-white dark:bg-[#141b29] p-5 sm:p-6 h-full flex flex-col justify-between">
          <div className="flex items-center justify-between mb-4">
            <div>
              <h3 className="text-sm font-semibold">14-Day Community Activity</h3>
              <p className="text-xs text-slate-500 dark:text-slate-400">
                Daily user signups vs. AniTrack community ratings submitted
              </p>
            </div>
            <div className="flex items-center gap-3 text-xs">
              <span className="inline-flex items-center gap-1.5 text-orange-500">
                <span className="h-2 w-2 rounded-full bg-orange-500" /> Ratings
              </span>
              <span className="inline-flex items-center gap-1.5 text-sky-500">
                <span className="h-2 w-2 rounded-full bg-sky-500" /> Signups
              </span>
            </div>
          </div>
          <div className="h-64 w-full">
            <ResponsiveContainer width="100%" height="100%">
              <AreaChart data={mergedTimeSeries} margin={{ top: 5, right: 12, left: -16, bottom: 0 }}>
                <defs>
                  <linearGradient id="ratingsGrad" x1="0" y1="0" x2="0" y2="1">
                    <stop offset="5%" stopColor="#ea580c" stopOpacity={0.4} />
                    <stop offset="95%" stopColor="#ea580c" stopOpacity={0} />
                  </linearGradient>
                  <linearGradient id="signupsGrad" x1="0" y1="0" x2="0" y2="1">
                    <stop offset="5%" stopColor="#0ea5e9" stopOpacity={0.3} />
                    <stop offset="95%" stopColor="#0ea5e9" stopOpacity={0} />
                  </linearGradient>
                </defs>
                <CartesianGrid strokeDasharray="3 3" stroke="rgba(148,163,184,0.18)" />
                <XAxis dataKey="label" tick={{ fontSize: 11, fill: '#94a3b8' }} />
                <YAxis allowDecimals={false} tick={{ fontSize: 11, fill: '#94a3b8' }} />
                <Tooltip
                  contentStyle={{
                    backgroundColor: '#0f141f',
                    borderColor: 'rgba(255,255,255,0.12)',
                    borderRadius: '10px',
                    fontSize: '12px',
                    color: '#f8fafc',
                  }}
                />
                <Area
                  type="monotone"
                  dataKey="ratings"
                  name="Ratings"
                  stroke="#ea580c"
                  strokeWidth={2}
                  fill="url(#ratingsGrad)"
                />
                <Area
                  type="monotone"
                  dataKey="signups"
                  name="Signups"
                  stroke="#0ea5e9"
                  strokeWidth={2}
                  fill="url(#signupsGrad)"
                />
              </AreaChart>
            </ResponsiveContainer>
          </div>
        </div>

        {/* Format Breakdown Chart */}
        <div className="rounded-xl border border-slate-200 dark:border-white/10 bg-white dark:bg-[#141b29] p-4 h-full flex flex-col justify-between">
          <div className="mb-4">
            <h3 className="text-sm font-semibold">Catalog Format Mix</h3>
            <p className="text-xs text-slate-500 dark:text-slate-400">Distribution by media format</p>
          </div>
          <div className="h-64 w-full">
            <ResponsiveContainer width="100%" height="100%">
              <BarChart data={format_breakdown} margin={{ top: 5, right: 12, left: -18, bottom: 0 }}>
                <CartesianGrid strokeDasharray="3 3" stroke="rgba(148,163,184,0.18)" />
                <XAxis dataKey="name" tick={{ fontSize: 11, fill: '#94a3b8' }} />
                <YAxis allowDecimals={false} tick={{ fontSize: 11, fill: '#94a3b8' }} />
                <Tooltip
                  contentStyle={{
                    backgroundColor: '#0f141f',
                    borderColor: 'rgba(255,255,255,0.12)',
                    borderRadius: '10px',
                    fontSize: '12px',
                    color: '#f8fafc',
                  }}
                />
                <Bar dataKey="count" name="Titles" fill="#ea580c" radius={[6, 6, 0, 0]} />
              </BarChart>
            </ResponsiveContainer>
          </div>
        </div>
      </div>

      {/* Bottom Split: Zero-Result Search Insights & Top Genres */}
      <div className="grid grid-cols-1 lg:grid-cols-2 gap-5">
        <div className="rounded-xl border border-slate-200 dark:border-white/10 bg-white dark:bg-[#141b29] p-5 sm:p-6 space-y-3 h-full flex flex-col justify-between">
          <div>
            <div className="flex items-center justify-between mb-3">
              <div className="flex items-center gap-2">
                <IconSearchMinimal className="h-4 w-4 text-rose-500" />
                <h3 className="text-sm font-semibold">Zero-Result Search Insights</h3>
              </div>
              <button
                onClick={onBulkImport}
                className="inline-flex items-center gap-1 text-xs font-medium text-orange-500 hover:text-orange-400 transition"
              >
                <span>Import Missing</span>
                <IconArrowRight className="h-3 w-3" />
              </button>
            </div>
            {zero_result_searches.length === 0 ? (
              <p className="text-xs text-slate-500 dark:text-slate-400 py-6 text-center">
                No failed searches recorded yet. When users search for missing titles, catalog gaps appear here.
              </p>
            ) : (
              <div className="divide-y divide-slate-100 dark:divide-white/5">
                {zero_result_searches.map((q) => (
                  <div key={q.query} className="py-2.5 flex flex-wrap items-center justify-between gap-2 text-xs">
                    <div>
                      <span className="font-medium text-slate-800 dark:text-slate-200">&ldquo;{q.query}&rdquo;</span>
                      <span className="ml-2 text-[11px] text-slate-400">
                        Last searched {new Date(q.last_searched_at).toLocaleDateString()}
                      </span>
                    </div>
                    <div className="flex items-center gap-2">
                      <span className="rounded-md bg-rose-500/10 text-rose-500 px-2 py-0.5 font-mono font-semibold tabular-nums">
                        {q.hits} misses
                      </span>
                      <button
                        type="button"
                        onClick={onBulkImport}
                        className="inline-flex items-center gap-1 rounded bg-orange-600 hover:bg-orange-500 text-white px-2 py-0.5 text-[11px] font-semibold transition shadow-xs active:scale-95"
                      >
                        <IconPlus className="h-3 w-3" />
                        <span>Import</span>
                      </button>
                    </div>
                  </div>
                ))}
              </div>
            )}
          </div>
        </div>

        <div className="rounded-xl border border-slate-200 dark:border-white/10 bg-white dark:bg-[#141b29] p-4 space-y-3 h-full flex flex-col justify-between">
          <div>
            <div className="flex items-center justify-between mb-3">
              <h3 className="text-sm font-semibold">Top Catalog Genres</h3>
              <button
                onClick={() => onNavigate('catalog')}
                className="inline-flex items-center gap-1 text-xs font-medium text-orange-500 hover:text-orange-400 transition"
              >
                <span>Open Catalog</span>
                <IconArrowRight className="h-3 w-3" />
              </button>
            </div>
            <div className="space-y-2.5">
              {top_genres.slice(0, 8).map((g) => {
                const max = top_genres[0]?.count || 1;
                const pct = Math.max(8, Math.round((g.count / max) * 100));
                return (
                  <div key={g.name} className="space-y-1">
                    <div className="flex justify-between text-xs">
                      <span className="font-medium">{g.name}</span>
                      <span className="font-mono text-slate-500 tabular-nums">{g.count}</span>
                    </div>
                    <div className="h-1.5 rounded-full bg-slate-100 dark:bg-white/5 overflow-hidden">
                      <div
                        className="h-full rounded-full bg-gradient-to-r from-orange-500 to-amber-500"
                        style={{ width: `${pct}%` }}
                      />
                    </div>
                  </div>
                );
              })}
            </div>
          </div>
        </div>
      </div>
    </div>
  );
};
