import React, { useState } from 'react';
import { useQuery } from '@tanstack/react-query';
import {
  X,
  Clock,
  Smartphone,
  Eye,
  Search,
  Bookmark,
  AlertCircle,
  Play,
  Activity,
  Calendar,
  Layers,
} from 'lucide-react';
import { adminApi } from '../lib/api';
import {
  IconAnalytics,
  IconTarget,
  IconTrending,
  IconUsers,
  IconFilm,
  IconZap,
  IconBookmarkRibbon,
} from './MinimalistIcons';

interface UserAnalyticsDrawerProps {
  userId: number | null;
  onClose: () => void;
  onToast: (msg: string, tone?: 'ok' | 'err') => void;
}

export const UserAnalyticsDrawer: React.FC<UserAnalyticsDrawerProps> = ({
  userId,
  onClose,
  onToast,
}) => {
  const [activeTab, setActiveTab] = useState<'profile' | 'timeline'>('profile');

  // 1. Fetch user behavioral profile insights
  const {
    data: insights,
    isLoading: loadingInsights,
    refetch: refetchInsights,
    isFetching: fetchingInsights,
  } = useQuery({
    queryKey: ['admin-user-insights', userId],
    queryFn: () => adminApi.getUserInsights(userId!),
    enabled: userId !== null,
    staleTime: 10_000,
  });

  // 2. Fetch user chronological activity timeline
  const {
    data: timeline,
    isLoading: loadingTimeline,
    refetch: refetchTimeline,
  } = useQuery({
    queryKey: ['admin-user-timeline', userId],
    queryFn: () => adminApi.getUserTimeline(userId!, 50),
    enabled: userId !== null,
    staleTime: 10_000,
  });

  if (userId === null) return null;

  const handleRefreshAll = async () => {
    await Promise.all([refetchInsights(), refetchTimeline()]);
    onToast('User telemetry refreshed', 'ok');
  };

  const getTierBadge = (tier: string = 'New User') => {
    switch (tier) {
      case 'Power User':
        return 'bg-emerald-500/15 text-emerald-600 dark:text-emerald-400 border-emerald-500/30';
      case 'Regular Explorer':
        return 'bg-sky-500/15 text-sky-600 dark:text-sky-400 border-sky-500/30';
      case 'Casual / Declining':
        return 'bg-amber-500/15 text-amber-600 dark:text-amber-400 border-amber-500/30';
      case 'Dormant / At-Risk':
        return 'bg-rose-500/15 text-rose-600 dark:text-rose-400 border-rose-500/30';
      default:
        return 'bg-orange-500/15 text-orange-600 dark:text-orange-400 border-orange-500/30';
    }
  };

  const formatEventIcon = (name: string) => {
    if (name.includes('view') || name.includes('detail')) return <Eye className="h-3.5 w-3.5 text-sky-400" />;
    if (name.includes('search')) return <Search className="h-3.5 w-3.5 text-amber-400" />;
    if (name.includes('rating')) return <IconBookmarkRibbon className="h-3.5 w-3.5 text-amber-500" />;
    if (name.includes('watchlist')) return <Bookmark className="h-3.5 w-3.5 text-orange-400" />;
    if (name.includes('trailer') || name.includes('play')) return <Play className="h-3.5 w-3.5 text-rose-400" />;
    return <Activity className="h-3.5 w-3.5 text-slate-400" />;
  };

  return (
    <div
      className="fixed inset-0 z-40 flex justify-end bg-black/60 backdrop-blur-sm animate-modal-backdrop gpu-layer"
      onClick={onClose}
    >
      <div
        className="flex h-full w-full max-w-2xl flex-col border-l border-slate-200/80 dark:border-white/[0.08] bg-white dark:bg-[#141b29] shadow-2xl animate-drawer-slide gpu-layer"
        onClick={(e) => e.stopPropagation()}
      >
        {/* Header Strip */}
        <div className="flex items-center justify-between border-b border-slate-200/80 dark:border-white/[0.08] px-5 py-4">
          <div className="flex items-center gap-3 min-w-0 pr-2">
            <div className="flex h-10 w-10 shrink-0 items-center justify-center rounded-xl bg-gradient-to-br from-orange-500 to-orange-600 text-white font-bold text-sm shadow-xs shadow-orange-500/25">
              {(insights?.username || 'U').slice(0, 2).toUpperCase()}
            </div>
            <div className="min-w-0">
              <div className="flex items-center gap-2">
                <h3 className="text-sm font-bold text-slate-900 dark:text-white truncate">
                  {insights?.username || `User #${userId}`}
                </h3>
                <span className="font-mono text-[10px] text-slate-400 bg-slate-100 dark:bg-white/[0.05] px-1.5 py-0.5 rounded">
                  #{userId}
                </span>
                <span
                  className={`rounded-full border px-2 py-0.5 text-[10px] font-bold uppercase tracking-wider ${getTierBadge(
                    insights?.lifecycle_tier
                  )}`}
                >
                  {insights?.lifecycle_tier || 'User'}
                </span>
              </div>
              <p className="text-xs text-slate-500 dark:text-slate-400 truncate">
                {insights?.email || 'Registered account'}
              </p>
            </div>
          </div>

          <div className="flex items-center gap-1.5">
            <button
              onClick={handleRefreshAll}
              disabled={fetchingInsights}
              className="rounded-lg p-2 text-slate-400 hover:bg-slate-100 dark:hover:bg-white/[0.05] hover:text-slate-700 dark:hover:text-slate-200 transition"
              title="Refresh telemetry"
            >
              <span className={`inline-block ${fetchingInsights ? 'animate-spin' : ''}`}>↻</span>
            </button>
            <button
              onClick={onClose}
              className="rounded-lg p-2 text-slate-400 hover:bg-slate-100 dark:hover:bg-white/[0.05] hover:text-slate-700 dark:hover:text-slate-200 transition"
              title="Close drawer"
            >
              <X className="h-5 w-5" />
            </button>
          </div>
        </div>

        {/* Sub-Tabs */}
        <div className="flex items-center gap-1 border-b border-slate-200/80 dark:border-white/[0.08] px-5 pt-2">
          <button
            onClick={() => setActiveTab('profile')}
            className={`border-b-2 px-3 py-2 text-xs font-semibold transition-colors ${
              activeTab === 'profile'
                ? 'border-orange-500 text-orange-600 dark:text-orange-400'
                : 'border-transparent text-slate-500 hover:text-slate-800 dark:hover:text-slate-200'
            }`}
          >
            Taste &amp; Behavioral Profile
          </button>
          <button
            onClick={() => setActiveTab('timeline')}
            className={`border-b-2 px-3 py-2 text-xs font-semibold transition-colors ${
              activeTab === 'timeline'
                ? 'border-orange-500 text-orange-600 dark:text-orange-400'
                : 'border-transparent text-slate-500 hover:text-slate-800 dark:hover:text-slate-200'
            }`}
          >
            Activity Timeline ({timeline?.events.length ?? 0})
          </button>
        </div>

        {/* Body Area */}
        <div className="flex-1 overflow-y-auto p-5 space-y-5">
          {activeTab === 'profile' ? (
            loadingInsights ? (
              <div className="space-y-4">
                <div className="h-20 rounded-xl bg-slate-100 dark:bg-white/[0.03] animate-pulse" />
                <div className="h-44 rounded-xl bg-slate-100 dark:bg-white/[0.03] animate-pulse" />
              </div>
            ) : (
              <>
                {/* Metric Summary Strip */}
                <div className="grid grid-cols-2 sm:grid-cols-4 gap-3">
                  <div className="rounded-xl border border-slate-200/80 dark:border-white/[0.08] bg-slate-50/60 dark:bg-white/[0.02] p-3">
                    <div className="flex items-center gap-1.5 text-xs text-slate-500 dark:text-slate-400 mb-1">
                      <Clock className="h-3.5 w-3.5 text-orange-500" />
                      <span>Watch Dwell</span>
                    </div>
                    <div className="text-lg font-bold text-slate-900 dark:text-white">
                      {(insights?.total_dwell_minutes ?? 0).toLocaleString()}m
                    </div>
                    <p className="text-[10px] text-slate-400">Total session time</p>
                  </div>

                  <div className="rounded-xl border border-slate-200/80 dark:border-white/[0.08] bg-slate-50/60 dark:bg-white/[0.02] p-3">
                    <div className="flex items-center gap-1.5 text-xs text-slate-500 dark:text-slate-400 mb-1">
                      <Activity className="h-3.5 w-3.5 text-sky-500" />
                      <span>Total Events</span>
                    </div>
                    <div className="text-lg font-bold text-slate-900 dark:text-white">
                      {(insights?.total_events ?? 0).toLocaleString()}
                    </div>
                    <p className="text-[10px] text-slate-400">Interactions logged</p>
                  </div>

                  <div className="rounded-xl border border-slate-200/80 dark:border-white/[0.08] bg-slate-50/60 dark:bg-white/[0.02] p-3">
                    <div className="flex items-center gap-1.5 text-xs text-slate-500 dark:text-slate-400 mb-1">
                      <Smartphone className="h-3.5 w-3.5 text-emerald-500" />
                      <span>Device Class</span>
                    </div>
                    <div className="text-lg font-bold text-slate-900 dark:text-white capitalize truncate">
                      {insights?.preferred_device || 'Desktop'}
                    </div>
                    <p className="text-[10px] text-slate-400">Primary platform</p>
                  </div>

                  <div className="rounded-xl border border-slate-200/80 dark:border-white/[0.08] bg-slate-50/60 dark:bg-white/[0.02] p-3">
                    <div className="flex items-center gap-1.5 text-xs text-slate-500 dark:text-slate-400 mb-1">
                      <Calendar className="h-3.5 w-3.5 text-amber-500" />
                      <span>Peak Activity</span>
                    </div>
                    <div className="text-xs font-bold text-slate-900 dark:text-white truncate mt-1">
                      {insights?.peak_window_label || 'Variable'}
                    </div>
                    <p className="text-[10px] text-slate-400">Most active window</p>
                  </div>
                </div>

                {/* Genre Affinities Card */}
                <div className="rounded-xl border border-slate-200/80 dark:border-white/[0.08] bg-slate-50/60 dark:bg-white/[0.02] p-4 space-y-3">
                  <div className="flex items-center justify-between">
                    <h4 className="text-xs font-bold uppercase tracking-wider text-slate-500 dark:text-slate-400 flex items-center gap-1.5">
                      <IconZap className="h-3.5 w-3.5 text-orange-500" />
                      Learned Genre Affinities
                    </h4>
                    <span className="text-[11px] text-slate-400">Derived from watch duration &amp; ratings</span>
                  </div>

                  {(!insights?.top_genres || insights.top_genres.length === 0) ? (
                    <p className="text-xs text-slate-400 py-3 text-center">
                      No explicit genre affinities recorded yet. As this user browses anime, taste profile will calibrate.
                    </p>
                  ) : (
                    <div className="space-y-2.5">
                      {insights.top_genres.map((g) => (
                        <div key={g.name} className="space-y-1">
                          <div className="flex items-center justify-between text-xs">
                            <span className="font-semibold text-slate-800 dark:text-slate-200">{g.name}</span>
                            <span className="font-mono text-slate-500 dark:text-slate-400">
                              {g.share_percent}% share ({g.score} pts)
                            </span>
                          </div>
                          <div className="h-1.5 w-full overflow-hidden rounded-full bg-slate-200 dark:bg-slate-800">
                            <div
                              className="h-full rounded-full bg-gradient-to-r from-orange-500 to-amber-500"
                              style={{ width: `${Math.min(100, Math.max(5, g.share_percent))}%` }}
                            />
                          </div>
                        </div>
                      ))}
                    </div>
                  )}
                </div>

                {/* Format & Era Preferences */}
                <div className="grid grid-cols-1 sm:grid-cols-2 gap-3">
                  <div className="rounded-xl border border-slate-200/80 dark:border-white/[0.08] bg-slate-50/60 dark:bg-white/[0.02] p-4 space-y-2.5">
                    <h4 className="text-xs font-bold uppercase tracking-wider text-slate-500 dark:text-slate-400 flex items-center gap-1.5">
                      <Layers className="h-3.5 w-3.5 text-sky-500" />
                      Preferred Formats
                    </h4>
                    {(!insights?.top_formats || insights.top_formats.length === 0) ? (
                      <p className="text-xs text-slate-400 py-2">No format preference data yet.</p>
                    ) : (
                      insights.top_formats.map((f) => (
                        <div key={f.name} className="flex items-center justify-between text-xs">
                          <span className="font-medium text-slate-700 dark:text-slate-300">{f.name}</span>
                          <span className="font-mono text-slate-400">{f.share_percent}%</span>
                        </div>
                      ))
                    )}
                  </div>

                  <div className="rounded-xl border border-slate-200/80 dark:border-white/[0.08] bg-slate-50/60 dark:bg-white/[0.02] p-4 space-y-2.5">
                    <h4 className="text-xs font-bold uppercase tracking-wider text-slate-500 dark:text-slate-400 flex items-center gap-1.5">
                      <Calendar className="h-3.5 w-3.5 text-amber-500" />
                      Preferred Eras
                    </h4>
                    {(!insights?.top_eras || insights.top_eras.length === 0) ? (
                      <p className="text-xs text-slate-400 py-2">No release era preference data yet.</p>
                    ) : (
                      insights.top_eras.map((era) => (
                        <div key={era.name} className="flex items-center justify-between text-xs">
                          <span className="font-medium text-slate-700 dark:text-slate-300">{era.name}</span>
                          <span className="font-mono text-slate-400">{era.share_percent}%</span>
                        </div>
                      ))
                    )}
                  </div>
                </div>
              </>
            )
          ) : (
            /* Timeline Tab */
            loadingTimeline ? (
              <div className="space-y-3">
                {[1, 2, 3, 4].map((i) => (
                  <div key={i} className="h-16 rounded-xl bg-slate-100 dark:bg-white/[0.03] animate-pulse" />
                ))}
              </div>
            ) : (!timeline?.events || timeline.events.length === 0) ? (
              <div className="flex h-64 flex-col items-center justify-center text-center p-6">
                <Activity className="h-10 w-10 text-slate-400 mb-2 opacity-50" />
                <h4 className="text-sm font-semibold text-slate-800 dark:text-slate-200">
                  No telemetry logged for this user
                </h4>
                <p className="text-xs text-slate-400 mt-1 max-w-xs">
                  Event tracking captures browsing, searches, watchlist adds, and episode progress.
                </p>
              </div>
            ) : (
              <div className="relative pl-6 space-y-4 before:absolute before:left-2 before:top-2 before:bottom-2 before:w-0.5 before:bg-slate-200 dark:before:bg-white/[0.08]">
                {timeline.events.map((ev) => (
                  <div key={ev.id} className="relative group">
                    {/* Timeline Node Icon */}
                    <div className="absolute -left-6 top-1 flex h-4 w-4 items-center justify-center rounded-full bg-white dark:bg-[#141b29] border border-slate-300 dark:border-white/20">
                      <div className="h-2 w-2 rounded-full bg-orange-500" />
                    </div>

                    <div className="rounded-xl border border-slate-200/80 dark:border-white/[0.08] bg-slate-50/60 dark:bg-white/[0.02] p-3 text-xs space-y-1.5 transition-all hover:border-orange-500/40">
                      <div className="flex items-center justify-between">
                        <div className="flex items-center gap-1.5 font-semibold text-slate-800 dark:text-slate-200">
                          {formatEventIcon(ev.event_name)}
                          <span className="font-mono text-[11px] uppercase tracking-wider text-orange-600 dark:text-orange-400">
                            {ev.event_name.replace(/_/g, ' ')}
                          </span>
                        </div>
                        <span className="text-[10px] text-slate-400">
                          {new Date(ev.created_at).toLocaleString([], {
                            month: 'short',
                            day: 'numeric',
                            hour: '2-digit',
                            minute: '2-digit',
                          })}
                        </span>
                      </div>

                      {ev.anime_title && (
                        <div className="flex items-center gap-1.5 font-semibold text-slate-900 dark:text-white">
                          <IconFilm className="h-3.5 w-3.5 text-orange-500 shrink-0" />
                          <span>{ev.anime_title}</span>
                        </div>
                      )}

                      <div className="flex flex-wrap items-center gap-2 text-[10px] text-slate-400">
                        {ev.category && <span className="rounded bg-slate-200/80 dark:bg-white/[0.05] px-1.5 py-0.5">{ev.category}</span>}
                        {ev.screen && <span className="rounded bg-slate-200/80 dark:bg-white/[0.05] px-1.5 py-0.5">{ev.screen}</span>}
                        {ev.duration_ms && (
                          <span className="text-sky-500 font-mono font-medium">
                            {(ev.duration_ms / 1000).toFixed(1)}s dwell
                          </span>
                        )}
                        {ev.device_class && <span>{ev.device_class}</span>}
                      </div>
                    </div>
                  </div>
                ))}
              </div>
            )
          )}
        </div>
      </div>
    </div>
  );
};
