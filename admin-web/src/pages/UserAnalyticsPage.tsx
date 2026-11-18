import React, { useState, useEffect } from 'react';
import { useQuery } from '@tanstack/react-query';
import {
  IconSearchMinimal,
  IconRefresh,
  IconClock,
  IconTarget,
  IconTrending,
  IconUsers,
  IconFilm,
  IconZap,
  IconBookmarkRibbon,
  IconChevronLeft,
  IconChevronRight,
  IconShield,
  IconLayers,
  IconCheck,
  IconX,
} from '../components/MinimalistIcons';
import { adminApi } from '../lib/api';
import type { AdminUserItem, UserBehaviorInsights, UserTimelineResponse } from '../types/admin';

interface UserAnalyticsPageProps {
  onToast: (msg: string, tone?: 'ok' | 'err') => void;
  onNavigate?: (tab: string) => void;
}

export const UserAnalyticsPage: React.FC<UserAnalyticsPageProps> = ({ onToast }) => {
  const [search, setSearch] = useState('');
  const [roleFilter, setRoleFilter] = useState('');
  const [page, setPage] = useState(1);
  const [selectedUserId, setSelectedUserId] = useState<number | null>(null);
  const [activeSubTab, setActiveSubTab] = useState<'profile' | 'timeline'>('profile');
  const [timelineFilter, setTimelineFilter] = useState<string>('ALL');

  // 1. Fetch user directory
  const usersQuery = useQuery({
    queryKey: ['admin-analytics-users-list', search, roleFilter, page],
    queryFn: () =>
      adminApi.listUsers({
        q: search.trim() || undefined,
        role: roleFilter || undefined,
        page,
        per_page: 15,
      }),
  });

  const usersList: AdminUserItem[] = usersQuery.data?.items ?? [];

  // Auto-select first user if none is selected
  useEffect(() => {
    if (selectedUserId === null && usersList.length > 0) {
      setSelectedUserId(usersList[0].id);
    }
  }, [usersList, selectedUserId]);

  // 2. Fetch selected user insights
  const insightsQuery = useQuery<UserBehaviorInsights>({
    queryKey: ['admin-user-insights', selectedUserId],
    queryFn: () => adminApi.getUserInsights(selectedUserId!),
    enabled: selectedUserId !== null,
    staleTime: 10_000,
  });

  // 3. Fetch selected user activity timeline
  const timelineQuery = useQuery<UserTimelineResponse>({
    queryKey: ['admin-user-timeline', selectedUserId],
    queryFn: () => adminApi.getUserTimeline(selectedUserId!, 100),
    enabled: selectedUserId !== null,
    staleTime: 10_000,
  });

  const handleRefreshUser = async () => {
    if (!selectedUserId) return;
    try {
      await Promise.all([insightsQuery.refetch(), timelineQuery.refetch()]);
      onToast('User telemetry refreshed successfully.');
    } catch {
      onToast('Failed to refresh user telemetry.', 'err');
    }
  };

  const getTierBadgeStyle = (tier: string = 'New User') => {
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

  const insights = insightsQuery.data;
  const rawEvents = timelineQuery.data?.events ?? [];

  const filteredEvents = rawEvents.filter((ev) => {
    if (timelineFilter === 'ALL') return true;
    const name = ev.event_name.toLowerCase();
    if (timelineFilter === 'VIEWS') return name.includes('view') || name.includes('detail');
    if (timelineFilter === 'SEARCHES') return name.includes('search');
    if (timelineFilter === 'RATINGS') return name.includes('rating') || name.includes('score');
    if (timelineFilter === 'WATCHLIST') return name.includes('watchlist') || name.includes('bookmark');
    if (timelineFilter === 'MEDIA') return name.includes('trailer') || name.includes('play') || name.includes('episode');
    return true;
  });

  const selectedUser = usersList.find((u) => u.id === selectedUserId);

  return (
    <div className="space-y-6">
      {/* Header */}
      <div className="flex flex-col sm:flex-row sm:items-center justify-between gap-3">
        <div>
          <h2 className="text-xl font-bold tracking-tight">User Behavioral Analytics &amp; Intelligence</h2>
          <p className="text-xs text-slate-500 dark:text-slate-400">
            Inspect individual account engagement profiles, content affinities, and real-time interaction telemetry streams.
          </p>
        </div>

        {selectedUserId && (
          <button
            type="button"
            onClick={handleRefreshUser}
            disabled={insightsQuery.isFetching || timelineQuery.isFetching}
            className="inline-flex items-center gap-1.5 px-3 py-1.5 rounded-lg border border-slate-200 dark:border-white/10 bg-white dark:bg-[#141b29] hover:bg-slate-50 dark:hover:bg-white/5 text-xs font-semibold transition self-start sm:self-auto"
          >
            <IconRefresh
              className={`h-3.5 w-3.5 ${
                insightsQuery.isFetching || timelineQuery.isFetching ? 'animate-spin text-orange-500' : 'text-slate-400'
              }`}
            />
            <span>Refresh Telemetry</span>
          </button>
        )}
      </div>

      {/* Main Workspace: 2-Column Responsive Layout */}
      <div className="grid grid-cols-1 lg:grid-cols-12 gap-5 items-start">
        {/* Left Column: User Directory Selector (4 cols on lg) */}
        <div className="lg:col-span-4 rounded-xl border border-slate-200 dark:border-white/10 bg-white dark:bg-[#141b29] p-4 shadow-xs space-y-3">
          <div className="flex items-center justify-between">
            <span className="text-xs font-bold uppercase tracking-wider text-slate-500 dark:text-slate-400 flex items-center gap-1.5">
              <IconUsers className="h-3.5 w-3.5 text-orange-500" />
              Target Audience
            </span>
            <span className="text-[11px] font-mono text-slate-400">
              {usersQuery.data?.total ? `${usersQuery.data.total} registered` : 'Loading...'}
            </span>
          </div>

          {/* Search Input */}
          <div className="relative">
            <IconSearchMinimal className="absolute left-2.5 top-1/2 -translate-y-1/2 h-3.5 w-3.5 text-slate-400" />
            <input
              type="text"
              value={search}
              onChange={(e) => {
                setSearch(e.target.value);
                setPage(1);
              }}
              placeholder="Search username or email..."
              className="w-full pl-8 pr-3 py-1.5 text-xs rounded-lg border border-slate-200 dark:border-white/10 bg-slate-50 dark:bg-white/[0.03] outline-none focus:border-orange-500 transition font-mono"
            />
          </div>

          {/* Role Filter Pills */}
          <div className="flex flex-wrap gap-1 text-[11px]">
            {['', 'user', 'moderator', 'admin'].map((r) => (
              <button
                key={r || 'all'}
                type="button"
                onClick={() => {
                  setRoleFilter(r);
                  setPage(1);
                }}
                className={`px-2 py-0.5 rounded-md font-semibold transition ${
                  roleFilter === r
                    ? 'bg-orange-500/15 text-orange-600 dark:text-orange-400 border border-orange-500/30'
                    : 'text-slate-500 hover:bg-slate-100 dark:hover:bg-white/5 border border-transparent'
                }`}
              >
                {r ? r.toUpperCase() : 'ALL ROLES'}
              </button>
            ))}
          </div>

          {/* Users Scrollable List */}
          <div className="space-y-1 max-h-[560px] overflow-y-auto pr-1">
            {usersQuery.isLoading ? (
              <div className="p-8 text-center text-xs text-slate-400 space-y-2">
                <IconRefresh className="h-4 w-4 animate-spin mx-auto text-orange-500" />
                <span>Loading users directory...</span>
              </div>
            ) : usersList.length === 0 ? (
              <div className="p-6 text-center text-xs text-slate-400">
                No users found matching query.
              </div>
            ) : (
              usersList.map((u) => {
                const isSelected = u.id === selectedUserId;
                return (
                  <button
                    key={u.id}
                    type="button"
                    onClick={() => setSelectedUserId(u.id)}
                    className={`w-full text-left p-2.5 rounded-xl border transition flex items-center justify-between gap-2.5 ${
                      isSelected
                        ? 'border-orange-500/60 bg-orange-500/[0.08] shadow-xs'
                        : 'border-slate-200/80 dark:border-white/[0.06] bg-slate-50/50 dark:bg-white/[0.01] hover:border-slate-300 dark:hover:border-white/20'
                    }`}
                  >
                    <div className="flex items-center gap-2.5 min-w-0">
                      <div className="h-8 w-8 rounded-lg bg-gradient-to-br from-orange-500/20 to-orange-600/30 text-orange-600 dark:text-orange-400 font-bold text-xs flex items-center justify-center shrink-0 border border-orange-500/30">
                        {u.username.slice(0, 2).toUpperCase()}
                      </div>
                      <div className="min-w-0">
                        <div className="flex items-center gap-1.5">
                          <span className="text-xs font-bold text-slate-900 dark:text-slate-100 truncate">
                            {u.username}
                          </span>
                          <span className="text-[10px] font-mono text-slate-400 shrink-0">
                            #{u.id}
                          </span>
                        </div>
                        <p className="text-[11px] text-slate-500 dark:text-slate-400 truncate">
                          {u.email}
                        </p>
                      </div>
                    </div>

                    <div className="flex flex-col items-end gap-1 shrink-0">
                      <span className="text-[10px] font-semibold px-1.5 py-0.5 rounded bg-slate-100 dark:bg-white/10 text-slate-600 dark:text-slate-300">
                        {u.role}
                      </span>
                      {isSelected && (
                        <span className="h-1.5 w-1.5 rounded-full bg-orange-500" />
                      )}
                    </div>
                  </button>
                );
              })
            )}
          </div>

          {/* Pagination */}
          {usersQuery.data && usersQuery.data.total_pages > 1 && (
            <div className="pt-2 border-t border-slate-200 dark:border-white/10 flex items-center justify-between text-xs text-slate-400">
              <span>
                Page {usersQuery.data.page} of {usersQuery.data.total_pages}
              </span>
              <div className="flex gap-1">
                <button
                  type="button"
                  disabled={page <= 1}
                  onClick={() => setPage((p) => Math.max(1, p - 1))}
                  className="p-1 rounded border border-slate-200 dark:border-white/10 disabled:opacity-30 hover:bg-slate-50 dark:hover:bg-white/5"
                >
                  <IconChevronLeft className="h-3.5 w-3.5" />
                </button>
                <button
                  type="button"
                  disabled={page >= usersQuery.data.total_pages}
                  onClick={() => setPage((p) => p + 1)}
                  className="p-1 rounded border border-slate-200 dark:border-white/10 disabled:opacity-30 hover:bg-slate-50 dark:hover:bg-white/5"
                >
                  <IconChevronRight className="h-3.5 w-3.5" />
                </button>
              </div>
            </div>
          )}
        </div>

        {/* Right Column: Telemetry & Insights for Selected User (8 cols on lg) */}
        <div className="lg:col-span-8 space-y-4">
          {!selectedUserId ? (
            <div className="rounded-xl border border-slate-200 dark:border-white/10 bg-white dark:bg-[#141b29] p-12 text-center text-slate-400">
              <IconTarget className="h-10 w-10 text-slate-300 dark:text-slate-600 mx-auto mb-3" />
              <h3 className="text-sm font-semibold text-slate-700 dark:text-slate-300 mb-1">
                No User Selected
              </h3>
              <p className="text-xs max-w-sm mx-auto">
                Select a user from the directory on the left to inspect their calibrated engagement profile and activity stream.
              </p>
            </div>
          ) : (
            <>
              {/* Selected User Hero Strip */}
              <div className="rounded-xl border border-slate-200 dark:border-white/10 bg-white dark:bg-[#141b29] p-4 shadow-xs flex flex-col sm:flex-row sm:items-center justify-between gap-4">
                <div className="flex items-center gap-3">
                  <div className="h-12 w-12 rounded-xl bg-gradient-to-br from-orange-500 to-orange-600 text-white font-bold text-base flex items-center justify-center shrink-0 shadow-xs shadow-orange-500/25">
                    {(insights?.username || selectedUser?.username || 'U').slice(0, 2).toUpperCase()}
                  </div>
                  <div>
                    <div className="flex items-center gap-2">
                      <h3 className="text-base font-bold text-slate-900 dark:text-slate-100">
                        {insights?.username || selectedUser?.username || `User #${selectedUserId}`}
                      </h3>
                      <span className="font-mono text-[10px] text-slate-400 bg-slate-100 dark:bg-white/5 px-1.5 py-0.5 rounded">
                        #{selectedUserId}
                      </span>
                      <span
                        className={`rounded-full border px-2 py-0.5 text-[10px] font-bold uppercase tracking-wider ${getTierBadgeStyle(
                          insights?.lifecycle_tier
                        )}`}
                      >
                        {insights?.lifecycle_tier || 'New User'}
                      </span>
                    </div>
                    <p className="text-xs text-slate-500 dark:text-slate-400">
                      {insights?.email || selectedUser?.email || 'Registered account'}
                    </p>
                  </div>
                </div>

                {/* Sub-Nav Pills */}
                <div className="inline-flex rounded-lg border border-slate-200 dark:border-white/10 p-0.5 bg-slate-50 dark:bg-white/[0.03] self-start sm:self-auto">
                  <button
                    type="button"
                    onClick={() => setActiveSubTab('profile')}
                    className={`px-3 py-1.5 rounded-md text-xs font-semibold transition ${
                      activeSubTab === 'profile'
                        ? 'bg-white dark:bg-[#1c2436] text-orange-600 dark:text-orange-400 shadow-xs'
                        : 'text-slate-500 hover:text-slate-800 dark:hover:text-slate-200'
                    }`}
                  >
                    Taste &amp; Behavioral Profile
                  </button>
                  <button
                    type="button"
                    onClick={() => setActiveSubTab('timeline')}
                    className={`px-3 py-1.5 rounded-md text-xs font-semibold transition ${
                      activeSubTab === 'timeline'
                        ? 'bg-white dark:bg-[#1c2436] text-orange-600 dark:text-orange-400 shadow-xs'
                        : 'text-slate-500 hover:text-slate-800 dark:hover:text-slate-200'
                    }`}
                  >
                    Activity Timeline ({rawEvents.length})
                  </button>
                </div>
              </div>

              {/* View 1: Taste & Behavioral Profile */}
              {activeSubTab === 'profile' && (
                <div className="space-y-4 animate-tab-enter gpu-layer">
                  {insightsQuery.isLoading ? (
                    <div className="p-12 text-center text-xs text-slate-400">
                      <IconRefresh className="h-5 w-5 animate-spin mx-auto text-orange-500 mb-2" />
                      Loading behavioral profile...
                    </div>
                  ) : (
                    <>
                      {/* Metric Summary Cards */}
                      <div className="grid grid-cols-2 sm:grid-cols-4 gap-3">
                        <div className="rounded-xl border border-slate-200 dark:border-white/10 bg-white dark:bg-[#141b29] p-3 shadow-xs">
                          <div className="flex items-center gap-1.5 text-xs text-slate-500 mb-1">
                            <IconClock className="h-3.5 w-3.5 text-orange-500" />
                            <span>Watch Dwell</span>
                          </div>
                          <div className="text-lg font-bold text-slate-900 dark:text-slate-100 font-mono">
                            {(insights?.total_dwell_minutes ?? 0).toLocaleString()}m
                          </div>
                          <p className="text-[10px] text-slate-400">Total estimated dwell</p>
                        </div>

                        <div className="rounded-xl border border-slate-200 dark:border-white/10 bg-white dark:bg-[#141b29] p-3 shadow-xs">
                          <div className="flex items-center gap-1.5 text-xs text-slate-500 mb-1">
                            <IconTrending className="h-3.5 w-3.5 text-sky-500" />
                            <span>Total Events</span>
                          </div>
                          <div className="text-lg font-bold text-slate-900 dark:text-slate-100 font-mono">
                            {(insights?.total_events ?? 0).toLocaleString()}
                          </div>
                          <p className="text-[10px] text-slate-400">Recorded interactions</p>
                        </div>

                        <div className="rounded-xl border border-slate-200 dark:border-white/10 bg-white dark:bg-[#141b29] p-3 shadow-xs">
                          <div className="flex items-center gap-1.5 text-xs text-slate-500 mb-1">
                            <IconFilm className="h-3.5 w-3.5 text-emerald-500" />
                            <span>Device Class</span>
                          </div>
                          <div className="text-lg font-bold text-slate-900 dark:text-slate-100 capitalize truncate font-mono">
                            {insights?.preferred_device || 'Desktop'}
                          </div>
                          <p className="text-[10px] text-slate-400">Primary client platform</p>
                        </div>

                        <div className="rounded-xl border border-slate-200 dark:border-white/10 bg-white dark:bg-[#141b29] p-3 shadow-xs">
                          <div className="flex items-center gap-1.5 text-xs text-slate-500 mb-1">
                            <IconTarget className="h-3.5 w-3.5 text-amber-500" />
                            <span>Peak Activity</span>
                          </div>
                          <div className="text-xs font-bold text-slate-900 dark:text-slate-100 truncate mt-1">
                            {insights?.peak_window_label || 'Variable Hours'}
                          </div>
                          <p className="text-[10px] text-slate-400">Highest engagement slot</p>
                        </div>
                      </div>

                      {/* Genre Affinities Card */}
                      <div className="rounded-xl border border-slate-200 dark:border-white/10 bg-white dark:bg-[#141b29] p-4 shadow-xs space-y-3">
                        <div className="flex items-center justify-between">
                          <h4 className="text-xs font-bold uppercase tracking-wider text-slate-500 dark:text-slate-400 flex items-center gap-1.5">
                            <IconZap className="h-3.5 w-3.5 text-orange-500" />
                            Learned Genre Affinities
                          </h4>
                          <span className="text-[11px] text-slate-400">Weighted by dwell time &amp; scores</span>
                        </div>

                        {(!insights?.top_genres || insights.top_genres.length === 0) ? (
                          <p className="text-xs text-slate-400 py-4 text-center">
                            No explicit genre affinities recorded yet. As this user interacts with titles, profile will calibrate.
                          </p>
                        ) : (
                          <div className="space-y-2.5">
                            {insights.top_genres.map((g) => (
                              <div key={g.name} className="space-y-1">
                                <div className="flex items-center justify-between text-xs">
                                  <span className="font-medium text-slate-800 dark:text-slate-200">{g.name}</span>
                                  <span className="font-mono text-slate-400 text-[11px]">
                                    {g.share_percent}% share ({g.score} pts)
                                  </span>
                                </div>
                                <div className="h-1.5 w-full rounded-full bg-slate-100 dark:bg-white/[0.05] overflow-hidden">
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

                      {/* Formats & Eras Grid */}
                      <div className="grid grid-cols-1 md:grid-cols-2 gap-4">
                        {/* Preferred Formats */}
                        <div className="rounded-xl border border-slate-200 dark:border-white/10 bg-white dark:bg-[#141b29] p-4 shadow-xs space-y-2.5">
                          <h4 className="text-xs font-bold uppercase tracking-wider text-slate-500 dark:text-slate-400 flex items-center gap-1.5">
                            <IconFilm className="h-3.5 w-3.5 text-sky-500" />
                            Preferred Formats
                          </h4>
                          {(!insights?.top_formats || insights.top_formats.length === 0) ? (
                            <p className="text-xs text-slate-400 py-3 text-center">No format preferences recorded.</p>
                          ) : (
                            insights.top_formats.map((f) => (
                              <div key={f.name} className="flex items-center justify-between text-xs py-1 border-b border-slate-100 dark:border-white/5 last:border-0">
                                <span className="text-slate-700 dark:text-slate-300 font-medium">{f.name}</span>
                                <span className="font-mono text-slate-400 text-[11px]">{f.share_percent}% share</span>
                              </div>
                            ))
                          )}
                        </div>

                        {/* Preferred Release Eras */}
                        <div className="rounded-xl border border-slate-200 dark:border-white/10 bg-white dark:bg-[#141b29] p-4 shadow-xs space-y-2.5">
                          <h4 className="text-xs font-bold uppercase tracking-wider text-slate-500 dark:text-slate-400 flex items-center gap-1.5">
                            <IconLayers className="h-3.5 w-3.5 text-purple-500" />
                            Release Eras
                          </h4>
                          {(!insights?.top_eras || insights.top_eras.length === 0) ? (
                            <p className="text-xs text-slate-400 py-3 text-center">No era preferences recorded.</p>
                          ) : (
                            insights.top_eras.map((e) => (
                              <div key={e.name} className="flex items-center justify-between text-xs py-1 border-b border-slate-100 dark:border-white/5 last:border-0">
                                <span className="text-slate-700 dark:text-slate-300 font-medium">{e.name}</span>
                                <span className="font-mono text-slate-400 text-[11px]">{e.share_percent}% share</span>
                              </div>
                            ))
                          )}
                        </div>
                      </div>
                    </>
                  )}
                </div>
              )}

              {/* View 2: Chronological Activity Timeline */}
              {activeSubTab === 'timeline' && (
                <div className="rounded-xl border border-slate-200 dark:border-white/10 bg-white dark:bg-[#141b29] p-4 shadow-xs space-y-3 animate-tab-enter gpu-layer">
                  {/* Timeline Filter Pills */}
                  <div className="flex flex-wrap items-center justify-between gap-2 border-b border-slate-200 dark:border-white/10 pb-3">
                    <div className="flex flex-wrap gap-1 text-[11px]">
                      {[
                        { id: 'ALL', label: 'All Events' },
                        { id: 'VIEWS', label: 'Detail Views' },
                        { id: 'SEARCHES', label: 'Queries' },
                        { id: 'RATINGS', label: 'Ratings' },
                        { id: 'WATCHLIST', label: 'Watchlists' },
                        { id: 'MEDIA', label: 'Playback' },
                      ].map((t) => (
                        <button
                          key={t.id}
                          type="button"
                          onClick={() => setTimelineFilter(t.id)}
                          className={`px-2.5 py-1 rounded-md font-semibold transition ${
                            timelineFilter === t.id
                              ? 'bg-orange-500 text-white shadow-xs'
                              : 'border border-slate-200 dark:border-white/10 text-slate-500 hover:bg-slate-50 dark:hover:bg-white/5'
                          }`}
                        >
                          {t.label}
                        </button>
                      ))}
                    </div>

                    <span className="text-[11px] font-mono text-slate-400">
                      Showing {filteredEvents.length} entries
                    </span>
                  </div>

                  {/* Timeline Events List */}
                  <div className="space-y-2 max-h-[560px] overflow-y-auto pr-1">
                    {timelineQuery.isLoading ? (
                      <div className="p-8 text-center text-xs text-slate-400">
                        <IconRefresh className="h-5 w-5 animate-spin mx-auto text-orange-500 mb-2" />
                        Loading activity timeline...
                      </div>
                    ) : filteredEvents.length === 0 ? (
                      <div className="p-8 text-center text-xs text-slate-400">
                        No activity recorded matching current filter.
                      </div>
                    ) : (
                      filteredEvents.map((ev) => {
                        const isSearch = ev.event_name.toLowerCase().includes('search');
                        const isRating = ev.event_name.toLowerCase().includes('rating');
                        const isWatchlist = ev.event_name.toLowerCase().includes('watchlist');

                        return (
                          <div
                            key={ev.id}
                            className="p-3 rounded-xl border border-slate-200/80 dark:border-white/[0.06] bg-slate-50/50 dark:bg-white/[0.01] hover:bg-slate-100/50 dark:hover:bg-white/[0.03] transition flex items-start gap-3 text-xs"
                          >
                            <div className="mt-0.5 p-1.5 rounded-lg bg-orange-500/10 text-orange-500 shrink-0">
                              {isSearch ? (
                                <IconSearchMinimal className="h-3.5 w-3.5" />
                              ) : isRating ? (
                                <IconBookmarkRibbon className="h-3.5 w-3.5 text-amber-500" />
                              ) : isWatchlist ? (
                                <IconBookmarkRibbon className="h-3.5 w-3.5 text-orange-500" />
                              ) : (
                                <IconFilm className="h-3.5 w-3.5 text-sky-500" />
                              )}
                            </div>

                            <div className="flex-1 min-w-0">
                              <div className="flex items-center justify-between gap-2">
                                <span className="font-semibold text-slate-900 dark:text-slate-100 truncate">
                                  {ev.event_name.replace(/_/g, ' ')}
                                </span>
                                <span className="text-[11px] font-mono text-slate-400 shrink-0">
                                  {new Date(ev.created_at).toLocaleTimeString([], { hour: '2-digit', minute: '2-digit', second: '2-digit' })}
                                </span>
                              </div>

                              {ev.anime_title && (
                                <div className="flex items-center gap-1.5 font-semibold text-slate-800 dark:text-slate-200 mt-0.5">
                                  <IconFilm className="h-3 w-3 text-orange-500 shrink-0" />
                                  <span className="truncate">{ev.anime_title}</span>
                                </div>
                              )}

                              <div className="flex flex-wrap items-center gap-2 text-[10px] text-slate-400 mt-1">
                                {ev.category && <span className="rounded bg-slate-200/80 dark:bg-white/[0.05] px-1.5 py-0.5 font-mono">{ev.category}</span>}
                                {ev.screen && <span className="rounded bg-slate-200/80 dark:bg-white/[0.05] px-1.5 py-0.5">{ev.screen}</span>}
                                {ev.duration_ms && (
                                  <span className="text-sky-500 font-mono font-medium">
                                    {(ev.duration_ms / 1000).toFixed(1)}s dwell
                                  </span>
                                )}
                                {ev.device_class && <span>{ev.device_class}</span>}
                                <span>{new Date(ev.created_at).toLocaleDateString()}</span>
                              </div>

                              {ev.properties_json && (
                                <p className="text-[10px] text-slate-400 dark:text-slate-500 mt-1 font-mono truncate">
                                  {ev.properties_json}
                                </p>
                              )}
                            </div>
                          </div>
                        );
                      })
                    )}
                  </div>
                </div>
              )}
            </>
          )}
        </div>
      </div>
    </div>
  );
};
