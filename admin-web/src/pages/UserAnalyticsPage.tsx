import React, { useState, useEffect, useMemo } from 'react';
import { createPortal } from 'react-dom';
import { useQuery, useMutation, useQueryClient } from '@tanstack/react-query';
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
  IconDownload,
  IconTrash,
  IconTable,
  IconCopy,
  IconCpu,
  IconDevice,
} from '../components/MinimalistIcons';
import { useConfirm } from '../components/ConfirmModal';
import { adminApi } from '../lib/api';
import {
  parseUtcDate,
  formatSmartDateTime,
  formatRelativeTime,
  formatPeakWindowWithLocal,
  formatUtcAndLocalTooltip,
} from '../lib/dateUtils';
import { BulkActionBar } from '../components/BulkActionBar';
import { CustomSelect } from '../components/CustomDropdown';
import { EmptyState } from '../components/EmptyState';
import { ErrorStateCard } from '../components/ErrorStateCard';
import { CountryBadge } from '../components/CountryBadge';
import type {
  AdminUserItem,
  UserBehaviorInsights,
  UserTimelineResponse,
  RawBehaviorEventItem,
  DeviceTelemetryAnalytics,
  DeviceFleetItem,
} from '../types/admin';

interface UserAnalyticsPageProps {
  onToast: (msg: string, tone?: 'ok' | 'err') => void;
  onNavigate?: (tab: string) => void;
}

type MainAnalyticsTab = 'behavior' | 'ratings' | 'telemetry';

export const UserAnalyticsPage: React.FC<UserAnalyticsPageProps> = ({ onToast, onNavigate }) => {
  const qc = useQueryClient();
  const confirm = useConfirm();
  const [mainTab, setMainTab] = useState<MainAnalyticsTab>('behavior');

  // ==========================================
  // TAB 1: User Behavioral Profiles State
  // ==========================================
  const [userSearch, setUserSearch] = useState('');
  const [roleFilter, setRoleFilter] = useState('');
  const [userPage, setUserPage] = useState(1);
  const [selectedUserId, setSelectedUserId] = useState<number | null>(null);
  const [activeSubTab, setActiveSubTab] = useState<'profile' | 'hardware' | 'timeline'>('profile');
  const [timelineFilter, setTimelineFilter] = useState<string>('ALL');

  // 1. Fetch user directory (available across all tabs for scoping)
  const usersQuery = useQuery({
    queryKey: ['admin-analytics-users-list', userSearch, roleFilter, userPage],
    queryFn: () =>
      adminApi.listUsers({
        q: userSearch.trim() || undefined,
        role: roleFilter || undefined,
        page: userPage,
        per_page: 25,
      }),
    staleTime: 60_000,
  });

  const usersList: AdminUserItem[] = usersQuery.data?.items ?? [];

  const insightsQuery = useQuery<UserBehaviorInsights>({
    queryKey: ['admin-user-insights', selectedUserId],
    queryFn: () => adminApi.getUserInsights(selectedUserId!),
    enabled: mainTab === 'behavior' && selectedUserId !== null,
    staleTime: 10_000,
  });

  const timelineQuery = useQuery<UserTimelineResponse>({
    queryKey: ['admin-user-timeline', selectedUserId],
    queryFn: () => adminApi.getUserTimeline(selectedUserId!, 100),
    enabled: mainTab === 'behavior' && selectedUserId !== null,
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

  // ==========================================
  // TAB 2: Ratings & Reviews Moderation State
  // ==========================================
  const [ratingSearch, setRatingSearch] = useState('');
  const [ratingPage, setRatingPage] = useState(1);
  const [selectedRatingIds, setSelectedRatingIds] = useState<Set<number>>(new Set());

  const ratingsQuery = useQuery({
    queryKey: ['admin-ratings', ratingSearch, ratingPage, selectedUserId],
    queryFn: () =>
      adminApi.listRatings({
        q: ratingSearch.trim() || undefined,
        user_id: selectedUserId ?? undefined,
        page: ratingPage,
        per_page: 20,
      }),
    enabled: mainTab === 'ratings',
  });

  const pageRatingIds = useMemo(
    () => (ratingsQuery.data?.items ?? []).map((r) => r.id),
    [ratingsQuery.data?.items]
  );
  const allRatingsSelected =
    pageRatingIds.length > 0 && pageRatingIds.every((id) => selectedRatingIds.has(id));

  const deleteRatingMut = useMutation({
    mutationFn: (id: number) => adminApi.deleteRating(id),
    onSuccess: () => {
      qc.invalidateQueries({ queryKey: ['admin-ratings'] });
      onToast('Removed community rating.');
    },
    onError: () => onToast('Failed to delete rating.', 'err'),
  });

  const bulkDeleteRatingsMut = useMutation({
    mutationFn: (ids: number[]) => adminApi.bulkDeleteRatings(ids),
    onSuccess: (res) => {
      setSelectedRatingIds(new Set());
      qc.invalidateQueries({ queryKey: ['admin-ratings'] });
      onToast(res.message);
    },
    onError: () => onToast('Bulk delete failed.', 'err'),
  });

  // Calculate rating score breakdown for the page
  const scoreStats = useMemo(() => {
    const items = ratingsQuery.data?.items ?? [];
    if (items.length === 0) return { avg: 0, count: 0, buckets: Array(10).fill(0) };
    let sum = 0;
    const buckets = Array(10).fill(0);
    items.forEach((r) => {
      const score = Math.round(r.rating || 0);
      sum += score;
      if (score >= 1 && score <= 10) buckets[score - 1]++;
    });
    return {
      avg: (sum / items.length).toFixed(1),
      count: ratingsQuery.data?.total ?? items.length,
      buckets,
    };
  }, [ratingsQuery.data]);

  // ==========================================
  // TAB 3: Device & Raw Telemetry Explorer State
  // ==========================================
  const [rawSearch, setRawSearch] = useState('');
  const [rawCategory, setRawCategory] = useState('ALL');
  const [rawDeviceClass, setRawDeviceClass] = useState('ALL');
  const [rawPlatform, setRawPlatform] = useState('ALL');
  const [rawPage, setRawPage] = useState(1);
  const [inspectEventItem, setInspectEventItem] = useState<RawBehaviorEventItem | null>(null);
  const [retentionDays, setRetentionDays] = useState<string>('90');
  const [lastPurgeSummary, setLastPurgeSummary] = useState<string | null>(null);

  const purgeTelemetryMut = useMutation({
    mutationFn: (days: number) => adminApi.purgeExpiredTelemetry(days),
    onSuccess: (res) => {
      qc.invalidateQueries({ queryKey: ['admin-raw-events'] });
      qc.invalidateQueries({ queryKey: ['admin-device-stats'] });
      const msg = `Purged ${res.events_purged} behavior events and ${res.search_queries_purged} search logs older than ${res.retention_days} days`;
      setLastPurgeSummary(msg);
      onToast(msg);
    },
    onError: () => onToast('Failed to purge expired telemetry events.', 'err'),
  });

  const rawEventsQuery = useQuery({
    queryKey: ['admin-raw-events', rawSearch, rawCategory, rawDeviceClass, rawPlatform, selectedUserId, rawPage],
    queryFn: () =>
      adminApi.getRawBehaviorEvents({
        q: rawSearch.trim() || undefined,
        category: rawCategory === 'ALL' ? undefined : rawCategory,
        device_class: rawDeviceClass === 'ALL' ? undefined : rawDeviceClass,
        platform: rawPlatform === 'ALL' ? undefined : rawPlatform,
        user_id: selectedUserId ?? undefined,
        page: rawPage,
        per_page: 25,
      }),
    enabled: mainTab === 'telemetry' || mainTab === 'behavior',
    refetchInterval: 8000,
  });

  const deviceStatsQuery = useQuery({
    queryKey: ['admin-device-stats', selectedUserId],
    queryFn: () => adminApi.getDeviceEnvironmentStats(30, selectedUserId),
    enabled: mainTab === 'telemetry' || mainTab === 'behavior',
    staleTime: 30_000,
  });

  const deviceTelemetryQuery = useQuery({
    queryKey: ['admin-analytics-telemetry', 30, selectedUserId],
    queryFn: () => adminApi.getDeviceTelemetryAnalytics(30, selectedUserId),
    enabled: mainTab === 'telemetry' || mainTab === 'behavior',
    staleTime: 30_000,
  });

  const [copiedFp, setCopiedFp] = useState<string | null>(null);

  const handleCopyFingerprint = (fp: string) => {
    navigator.clipboard.writeText(fp).catch(() => {});
    setCopiedFp(fp);
    onToast(`Copied fingerprint: ${fp}`);
    setTimeout(() => {
      setCopiedFp((prev) => (prev === fp ? null : prev));
    }, 2000);
  };

  const parseHardwareDetails = (propertiesJson?: string | null) => {
    if (!propertiesJson) return null;
    try {
      const parsed = JSON.parse(propertiesJson);
      return {
        fingerprint: (parsed.device_fingerprint || parsed.fingerprint) as string | undefined,
        model: (parsed.device_model || parsed.model) as string | undefined,
        cores: parsed.cpu_cores as number | undefined,
        ram: parsed.total_ram as string | undefined,
        viewport: (parsed.viewport || parsed.viewport_resolution) as string | undefined,
        dpr: (parsed.dpr || parsed.device_pixel_ratio) as number | undefined,
        hz: (parsed.refresh_rate_hz || parsed.refresh_rate) as number | undefined,
        country: (parsed.country_code || parsed.country || parsed.locale_country) as string | undefined,
      };
    } catch {
      return null;
    }
  };

  const handleExportRawJson = () => {
    const items = rawEventsQuery.data?.items ?? [];
    const blob = new Blob([JSON.stringify(items, null, 2)], { type: 'application/json' });
    const url = URL.createObjectURL(blob);
    const a = document.createElement('a');
    a.href = url;
    a.download = `raw_telemetry_events_${Date.now()}.json`;
    a.click();
    URL.revokeObjectURL(url);
    onToast('Exported raw telemetry events JSON.');
  };

  const handleExportRawCsv = () => {
    const items = rawEventsQuery.data?.items ?? [];
    if (items.length === 0) {
      onToast('No telemetry events to export.', 'err');
      return;
    }
    const headers = ['id', 'timestamp', 'user_id', 'username', 'session_id', 'event_name', 'category', 'screen', 'device_class', 'platform', 'duration_ms', 'properties_json'];
    const rows = items.map((e) => [
      e.id,
      `"${e.created_at}"`,
      e.user_id ?? '',
      `"${e.username ?? ''}"`,
      `"${e.session_id}"`,
      `"${e.event_name}"`,
      `"${e.category}"`,
      `"${e.screen ?? ''}"`,
      `"${e.device_class ?? ''}"`,
      `"${e.platform ?? ''}"`,
      e.duration_ms ?? 0,
      `"${(e.properties_json ?? '').replace(/"/g, '""')}"`,
    ]);
    const csvContent = [headers.join(','), ...rows.map((r) => r.join(','))].join('\n');
    const blob = new Blob([csvContent], { type: 'text/csv;charset=utf-8;' });
    const url = URL.createObjectURL(blob);
    const a = document.createElement('a');
    a.href = url;
    a.download = `raw_telemetry_events_${Date.now()}.csv`;
    a.click();
    URL.revokeObjectURL(url);
    onToast('Exported raw telemetry events CSV.');
  };

  return (
    <div className="space-y-6">
      {/* Top Header & Sub-Navigation */}
      <div className="flex flex-col sm:flex-row sm:items-center justify-between gap-3">
        <div>
          <h2 className="text-xl font-bold tracking-tight">User &amp; Telemetry Analytics</h2>
          <p className="text-xs text-slate-500 dark:text-slate-400">
            Analyze user engagement tiers, content affinity vectors, community ratings moderation, and live device telemetry.
          </p>
        </div>

        {/* High-Level Section Switcher */}
        <div className="inline-flex items-center rounded-lg border border-slate-200 dark:border-white/10 bg-slate-50 dark:bg-white/[0.03] p-1 shrink-0 overflow-x-auto self-start sm:self-auto">
          <button
            type="button"
            onClick={() => setMainTab('behavior')}
            className={`inline-flex items-center gap-1.5 px-3 py-1.5 rounded-md text-xs font-semibold transition ${
              mainTab === 'behavior'
                ? 'bg-white dark:bg-[#1c2436] text-orange-600 dark:text-orange-400 shadow-xs'
                : 'text-slate-500 hover:text-slate-800 dark:hover:text-slate-200'
            }`}
          >
            <IconTarget className="h-3.5 w-3.5" />
            <span>Behavioral Profiles</span>
          </button>

          <button
            type="button"
            onClick={() => setMainTab('ratings')}
            className={`inline-flex items-center gap-1.5 px-3 py-1.5 rounded-md text-xs font-semibold transition ${
              mainTab === 'ratings'
                ? 'bg-white dark:bg-[#1c2436] text-orange-600 dark:text-orange-400 shadow-xs'
                : 'text-slate-500 hover:text-slate-800 dark:hover:text-slate-200'
            }`}
          >
            <IconBookmarkRibbon className="h-3.5 w-3.5" />
            <span>Ratings &amp; Reviews</span>
          </button>

          <button
            type="button"
            onClick={() => setMainTab('telemetry')}
            className={`inline-flex items-center gap-1.5 px-3 py-1.5 rounded-md text-xs font-semibold transition ${
              mainTab === 'telemetry'
                ? 'bg-white dark:bg-[#1c2436] text-orange-600 dark:text-orange-400 shadow-xs'
                : 'text-slate-500 hover:text-slate-800 dark:hover:text-slate-200'
            }`}
          >
            <IconZap className="h-3.5 w-3.5" />
            <span>Device &amp; Raw Telemetry</span>
          </button>
        </div>
      </div>

      {/* Persistent Active Scope Ribbon (Visible on all tabs: Behavioral Profiles, Ratings & Reviews, Device Telemetry) */}
      <div className="rounded-xl border border-slate-200 dark:border-white/10 bg-white dark:bg-[#141b29] p-3 shadow-xs flex flex-col md:flex-row md:items-center justify-between gap-3">
        <div className="flex flex-wrap items-center gap-2.5">
          <span className="text-[10px] font-bold uppercase tracking-wider text-slate-400 flex items-center gap-1.5 shrink-0">
            <IconTarget className="h-3.5 w-3.5 text-orange-500" />
            Active Audience Scope:
          </span>

          {selectedUserId === null ? (
            <div className="inline-flex items-center gap-2 px-2.5 py-1 rounded-lg bg-orange-500/10 border border-orange-500/30 text-orange-600 dark:text-orange-400 text-xs font-bold">
              <IconUsers className="h-3.5 w-3.5" />
              <span>All Users (Global Audience)</span>
              <span className="font-mono text-[10px] px-1.5 py-0.2 rounded bg-orange-500/20 font-bold uppercase tracking-wider">
                Unfiltered
              </span>
            </div>
          ) : (
            <div className="inline-flex items-center gap-2 px-2.5 py-1 rounded-lg bg-orange-500/10 border border-orange-500/30 text-orange-600 dark:text-orange-400 text-xs font-bold">
              <div className="h-5 w-5 rounded bg-orange-500 text-white text-[10px] flex items-center justify-center font-bold shrink-0">
                {(selectedUser?.username || 'U').slice(0, 2).toUpperCase()}
              </div>
              <span className="truncate max-w-[140px] sm:max-w-none">{selectedUser?.username || `User #${selectedUserId}`}</span>
              <span className="font-mono text-[10px] opacity-75">#{selectedUserId}</span>
              {selectedUser?.email && (
                <span className="text-[11px] font-normal text-slate-500 dark:text-slate-400 truncate max-w-[160px] sm:max-w-none">
                  ({selectedUser.email})
                </span>
              )}
            </div>
          )}

          <span className="text-[11px] text-slate-400 hidden xl:inline">
            {selectedUserId === null
              ? 'Displaying global aggregated data across all members & guests.'
              : `Scoped strictly to user #${selectedUserId} across all 3 analytics tabs.`}
          </span>
        </div>

        {/* Scope Actions: Quick switcher & Clear button */}
        <div className="flex items-center gap-2 self-start md:self-auto">
          {selectedUserId !== null && (
            <button
              type="button"
              onClick={() => {
                setSelectedUserId(null);
                onToast('Reset scope to All Users (Global Audience).');
              }}
              className="inline-flex items-center gap-1.5 px-2.5 py-1 rounded-lg border border-slate-200 dark:border-white/10 hover:border-orange-500/50 bg-slate-50 dark:bg-white/[0.03] text-xs font-semibold text-slate-700 dark:text-slate-200 transition cursor-pointer"
            >
              <IconUsers className="h-3.5 w-3.5 text-orange-500" />
              <span>View All Users</span>
            </button>
          )}

          <CustomSelect
            value={selectedUserId != null ? String(selectedUserId) : ''}
            onChange={(val) => {
              if (!val) {
                setSelectedUserId(null);
                onToast('Viewing all user data.');
              } else {
                const uid = Number(val);
                setSelectedUserId(uid);
                const u = usersList.find((item) => item.id === uid);
                onToast(`Scoped to ${u?.username || `User #${uid}`}.`);
              }
            }}
            searchable={true}
            align="right"
            className="min-w-[230px]"
            options={[
              { value: '', label: 'Switch Scope: All Users (Global)' },
              ...usersList.map((u) => ({
                value: String(u.id),
                label: `${u.username} (#${u.id})`,
                hint: u.role ? `Role: ${u.role}` : undefined,
              })),
            ]}
          />
        </div>
      </div>

      {/* ========================================================= */}
      {/* SECTION 1: Behavioral Profiles & User Taste Radar         */}
      {/* ========================================================= */}
      {mainTab === 'behavior' && (
        <div className="grid grid-cols-1 lg:grid-cols-12 gap-5 items-start animate-tab-enter">
          {/* Left Column: User Directory Selector (4 cols on lg) */}
          <div className="lg:col-span-4 rounded-xl border border-slate-200 dark:border-white/10 bg-white dark:bg-[#141b29] p-4 shadow-xs space-y-3">
            <div className="flex items-center justify-between">
              <span className="text-xs font-bold uppercase tracking-wider text-slate-500 dark:text-slate-400 flex items-center gap-1.5">
                <IconUsers className="h-3.5 w-3.5 text-orange-500" />
                Audience Directory
              </span>
              <span className="text-[11px] font-mono text-slate-400">
                {usersQuery.data?.total ? `${usersQuery.data.total} users` : 'Loading...'}
              </span>
            </div>

            {/* Search Input */}
            <div className="relative">
              <IconSearchMinimal className="absolute left-2.5 top-1/2 -translate-y-1/2 h-3.5 w-3.5 text-slate-400" />
              <input
                type="text"
                value={userSearch}
                onChange={(e) => {
                  setUserSearch(e.target.value);
                  setUserPage(1);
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
                    setUserPage(1);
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
              {/* Option to Select ALL USERS (Global Audience) */}
              <button
                type="button"
                onClick={() => {
                  setSelectedUserId(null);
                  onToast('Selected All Users (Global Audience).');
                }}
                className={`w-full text-left p-2.5 rounded-xl border transition flex items-center justify-between gap-2.5 mb-1.5 cursor-pointer ${
                  selectedUserId === null
                    ? 'border-orange-500/60 bg-orange-500/[0.08] shadow-xs'
                    : 'border-slate-200/80 dark:border-white/[0.06] bg-slate-50/50 dark:bg-white/[0.01] hover:border-slate-300 dark:hover:border-white/20'
                }`}
              >
                <div className="flex items-center gap-2.5 min-w-0">
                  <div className="h-8 w-8 rounded-lg bg-gradient-to-br from-orange-500/20 to-orange-600/30 text-orange-600 dark:text-orange-400 font-bold text-xs flex items-center justify-center shrink-0 border border-orange-500/30">
                    <IconUsers className="h-4 w-4" />
                  </div>
                  <div className="min-w-0">
                    <div className="flex items-center gap-1.5">
                      <span className="text-xs font-bold text-slate-900 dark:text-slate-100 truncate">
                        All Users (Global Audience)
                      </span>
                      <span className="font-mono text-[9px] uppercase tracking-wider text-orange-600 dark:text-orange-400 bg-orange-500/10 px-1.5 py-0.5 rounded font-bold">
                        GLOBAL
                      </span>
                    </div>
                    <p className="text-[11px] text-slate-400 truncate">
                      View all community ratings &amp; raw telemetry
                    </p>
                  </div>
                </div>
                {selectedUserId === null && (
                  <span className="h-2 w-2 rounded-full bg-orange-500 shrink-0" />
                )}
              </button>

              {usersQuery.isLoading ? (
                <div className="p-8 text-center text-xs text-slate-400 space-y-2">
                  <IconRefresh className="h-4 w-4 animate-spin mx-auto text-orange-500" />
                  <span>Loading user profiles...</span>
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
                          <div className="flex items-center gap-1.5 flex-wrap">
                            <span className="text-xs font-bold text-slate-900 dark:text-slate-100 truncate">
                              {u.username}
                            </span>
                            <CountryBadge countryCode={u.country_code} />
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
                    disabled={userPage <= 1}
                    onClick={() => setUserPage((p) => Math.max(1, p - 1))}
                    className="p-1 rounded border border-slate-200 dark:border-white/10 disabled:opacity-30 hover:bg-slate-50 dark:hover:bg-white/5"
                  >
                    <IconChevronLeft className="h-3.5 w-3.5" />
                  </button>
                  <button
                    type="button"
                    disabled={userPage >= usersQuery.data.total_pages}
                    onClick={() => setUserPage((p) => p + 1)}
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
              <div className="rounded-xl border border-slate-200 dark:border-white/10 bg-white dark:bg-[#141b29] p-6 sm:p-8 shadow-xs space-y-4">
                <div className="flex items-center gap-3">
                  <div className="h-12 w-12 rounded-xl bg-gradient-to-br from-orange-500/20 to-orange-600/30 text-orange-600 dark:text-orange-400 font-bold text-base flex items-center justify-center shrink-0 border border-orange-500/30">
                    <IconUsers className="h-6 w-6" />
                  </div>
                  <div>
                    <div className="flex items-center gap-2">
                      <h3 className="text-base font-bold text-slate-900 dark:text-slate-100">
                        Global Audience Engagement Overview
                      </h3>
                      <span className="rounded-full border border-orange-500/30 bg-orange-500/10 px-2 py-0.5 text-[10px] font-bold uppercase tracking-wider text-orange-600 dark:text-orange-400">
                        Global Scope
                      </span>
                    </div>
                    <p className="text-xs text-slate-500 dark:text-slate-400">
                      Aggregated audience behavioral metrics across all registered accounts and guest visitors.
                    </p>
                  </div>
                </div>

                <div className="grid grid-cols-1 sm:grid-cols-4 gap-3 pt-2">
                  <div className="p-3.5 rounded-lg border border-slate-200/80 dark:border-white/[0.06] bg-slate-50/50 dark:bg-white/[0.02]">
                    <span className="text-[10px] font-semibold uppercase tracking-wider text-slate-400">Audience Size</span>
                    <div className="text-xl font-bold text-slate-900 dark:text-white font-mono mt-0.5">
                      {usersQuery.data?.total ? `${usersQuery.data.total}` : '0'}
                    </div>
                    <p className="text-[11px] text-slate-400 mt-0.5">Registered accounts</p>
                  </div>

                  <div className="p-3.5 rounded-lg border border-slate-200/80 dark:border-white/[0.06] bg-slate-50/50 dark:bg-white/[0.02]">
                    <span className="text-[10px] font-semibold uppercase tracking-wider text-slate-400">Community Moderation</span>
                    <div className="text-xl font-bold text-orange-500 font-mono mt-0.5">
                      {scoreStats.count.toLocaleString()}
                    </div>
                    <p className="text-[11px] text-slate-400 mt-0.5">Community scores recorded</p>
                  </div>

                  <div className="p-3.5 rounded-lg border border-slate-200/80 dark:border-white/[0.06] bg-slate-50/50 dark:bg-white/[0.02]">
                    <span className="text-[10px] font-semibold uppercase tracking-wider text-slate-400">Live Hardware Fleet</span>
                    <div className="text-xl font-bold text-sky-500 font-mono mt-0.5">
                      {deviceTelemetryQuery.data?.total_unique_devices ?? 0}
                    </div>
                    <p className="text-[11px] text-slate-400 mt-0.5">Fingerprinted physical devices</p>
                  </div>

                  <div className="p-3.5 rounded-lg border border-slate-200/80 dark:border-white/[0.06] bg-slate-50/50 dark:bg-white/[0.02]">
                    <span className="text-[10px] font-semibold uppercase tracking-wider text-slate-400">Fleet Active Sessions</span>
                    <div className="text-xl font-bold text-emerald-500 font-mono mt-0.5">
                      {deviceStatsQuery.data?.total_events_sample ?? 0}
                    </div>
                    <p className="text-[11px] text-slate-400 mt-0.5">Sampled interaction events</p>
                  </div>
                </div>

                {/* Global Hardware Fleet & Distribution Preview */}
                <div className="grid grid-cols-1 md:grid-cols-2 gap-3 pt-2">
                  <div className="p-4 rounded-xl border border-slate-200/80 dark:border-white/[0.06] bg-slate-50/50 dark:bg-white/[0.02] space-y-2.5">
                    <div className="text-xs font-bold uppercase tracking-wider text-slate-500 dark:text-slate-400 flex items-center justify-between">
                      <span className="flex items-center gap-1.5">
                        <IconLayers className="h-3.5 w-3.5 text-purple-500" />
                        Client OS &amp; Platform Split
                      </span>
                      <span className="font-mono text-[10px] text-slate-400">Active Fleet</span>
                    </div>
                    <div className="space-y-1.5">
                      {Object.entries(deviceStatsQuery.data?.platform_breakdown ?? {}).slice(0, 4).map(([plat, count]) => {
                        const total = Math.max(1, deviceStatsQuery.data?.total_events_sample ?? 1);
                        const pct = Math.round((count / total) * 100);
                        return (
                          <div key={plat} className="flex items-center justify-between text-xs py-1 border-b border-slate-100 dark:border-white/5 last:border-0">
                            <span className="font-semibold capitalize text-slate-800 dark:text-slate-200">{plat}</span>
                            <span className="font-mono text-slate-400 text-[11px]">{count} ({pct}%)</span>
                          </div>
                        );
                      })}
                      {Object.keys(deviceStatsQuery.data?.platform_breakdown ?? {}).length === 0 && (
                        <p className="text-xs text-slate-400 py-2">Collecting client platform telemetry...</p>
                      )}
                    </div>
                  </div>

                  <div className="p-4 rounded-xl border border-slate-200/80 dark:border-white/[0.06] bg-slate-50/50 dark:bg-white/[0.02] space-y-2.5">
                    <div className="text-xs font-bold uppercase tracking-wider text-slate-500 dark:text-slate-400 flex items-center justify-between">
                      <span className="flex items-center gap-1.5">
                        <IconFilm className="h-3.5 w-3.5 text-sky-500" />
                        Device Class Distribution
                      </span>
                      <span className="font-mono text-[10px] text-slate-400">Screen Form-Factors</span>
                    </div>
                    <div className="space-y-1.5">
                      {Object.entries(deviceStatsQuery.data?.device_breakdown ?? {}).slice(0, 4).map(([dev, count]) => {
                        const total = Math.max(1, deviceStatsQuery.data?.total_events_sample ?? 1);
                        const pct = Math.round((count / total) * 100);
                        return (
                          <div key={dev} className="flex items-center justify-between text-xs py-1 border-b border-slate-100 dark:border-white/5 last:border-0">
                            <span className="font-semibold capitalize text-slate-800 dark:text-slate-200">{dev}</span>
                            <span className="font-mono text-slate-400 text-[11px]">{count} ({pct}%)</span>
                          </div>
                        );
                      })}
                      {Object.keys(deviceStatsQuery.data?.device_breakdown ?? {}).length === 0 && (
                        <p className="text-xs text-slate-400 py-2">Collecting device form-factor signals...</p>
                      )}
                    </div>
                  </div>
                </div>

                <div className="p-4 rounded-xl bg-orange-500/[0.05] border border-orange-500/20 text-xs text-slate-600 dark:text-slate-300 flex flex-col sm:flex-row sm:items-center justify-between gap-3">
                  <p>
                    Select an individual user from the <strong>Audience Directory</strong> to inspect their personal calibrated taste profile, watch dwell times, hardware traits, and chronological activity audit stream.
                  </p>
                  <div className="flex items-center gap-2 shrink-0">
                    <button
                      type="button"
                      onClick={() => setMainTab('ratings')}
                      className="px-3 py-1.5 rounded-lg border border-slate-200 dark:border-white/10 hover:border-orange-500/60 bg-white dark:bg-[#141b29] text-xs font-semibold text-slate-700 dark:text-slate-200 transition cursor-pointer"
                    >
                      All Ratings &rarr;
                    </button>
                    <button
                      type="button"
                      onClick={() => setMainTab('telemetry')}
                      className="px-3 py-1.5 rounded-lg border border-slate-200 dark:border-white/10 hover:border-orange-500/60 bg-white dark:bg-[#141b29] text-xs font-semibold text-slate-700 dark:text-slate-200 transition cursor-pointer"
                    >
                      All Telemetry &rarr;
                    </button>
                  </div>
                </div>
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
                      <div className="flex items-center gap-2 flex-wrap">
                        <h3 className="text-base font-bold text-slate-900 dark:text-slate-100">
                          {insights?.username || selectedUser?.username || `User #${selectedUserId}`}
                        </h3>
                        {selectedUser?.country_code && (
                          <CountryBadge countryCode={selectedUser.country_code} showName />
                        )}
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

                  <div className="flex items-center gap-2 self-start sm:self-auto">
                    <button
                      type="button"
                      onClick={() => {
                        setSelectedUserId(null);
                        onToast('Switched to All Users (Global Audience).');
                      }}
                      className="inline-flex items-center gap-1 px-2.5 py-1.5 rounded-lg border border-slate-200 dark:border-white/10 hover:border-orange-500/50 bg-slate-50 dark:bg-white/[0.03] text-xs font-semibold text-slate-600 dark:text-slate-300 transition cursor-pointer"
                      title="Clear selection and view All Users"
                    >
                      <IconUsers className="h-3.5 w-3.5 text-orange-500" />
                      <span className="hidden sm:inline">All Users</span>
                    </button>

                    <button
                      type="button"
                      onClick={handleRefreshUser}
                      disabled={insightsQuery.isFetching || timelineQuery.isFetching}
                      className="p-1.5 rounded-lg border border-slate-200 dark:border-white/10 hover:bg-slate-50 dark:hover:bg-white/5 text-slate-400 hover:text-slate-700 dark:hover:text-slate-200 transition"
                      title="Refresh user telemetry"
                    >
                      <IconRefresh
                        className={`h-3.5 w-3.5 ${
                          insightsQuery.isFetching || timelineQuery.isFetching ? 'animate-spin text-orange-500' : ''
                        }`}
                      />
                    </button>

                    <div className="inline-flex rounded-lg border border-slate-200 dark:border-white/10 p-0.5 bg-slate-50 dark:bg-white/[0.03]">
                      <button
                        type="button"
                        onClick={() => setActiveSubTab('profile')}
                        className={`px-3 py-1 rounded-md text-xs font-semibold transition ${
                          activeSubTab === 'profile'
                            ? 'bg-white dark:bg-[#1c2436] text-orange-600 dark:text-orange-400 shadow-xs'
                            : 'text-slate-500 hover:text-slate-800 dark:hover:text-slate-200'
                        }`}
                      >
                        Taste &amp; Profile
                      </button>
                      <button
                        type="button"
                        onClick={() => setActiveSubTab('hardware')}
                        className={`px-3 py-1 rounded-md text-xs font-semibold transition ${
                          activeSubTab === 'hardware'
                            ? 'bg-white dark:bg-[#1c2436] text-orange-600 dark:text-orange-400 shadow-xs'
                            : 'text-slate-500 hover:text-slate-800 dark:hover:text-slate-200'
                        }`}
                      >
                        Hardware &amp; Devices ({deviceTelemetryQuery.data?.total_unique_devices ?? 0})
                      </button>
                      <button
                        type="button"
                        onClick={() => setActiveSubTab('timeline')}
                        className={`px-3 py-1 rounded-md text-xs font-semibold transition ${
                          activeSubTab === 'timeline'
                            ? 'bg-white dark:bg-[#1c2436] text-orange-600 dark:text-orange-400 shadow-xs'
                            : 'text-slate-500 hover:text-slate-800 dark:hover:text-slate-200'
                        }`}
                      >
                        Timeline ({rawEvents.length})
                      </button>
                    </div>
                  </div>
                </div>

                {/* SubTab 1: Taste & Behavioral Profile */}
                {activeSubTab === 'profile' && (
                  <div className="space-y-4 animate-tab-enter">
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

                          {(() => {
                            const peak = formatPeakWindowWithLocal(insights?.peak_hour_utc);
                            return (
                              <div className="rounded-xl border border-slate-200 dark:border-white/10 bg-white dark:bg-[#141b29] p-3 shadow-xs">
                                <div className="flex items-center gap-1.5 text-xs text-slate-500 mb-1">
                                  <IconTarget className="h-3.5 w-3.5 text-amber-500" />
                                  <span>Peak Activity</span>
                                </div>
                                <div
                                  className="text-xs font-bold text-slate-900 dark:text-slate-100 truncate mt-1"
                                  title={peak.combined}
                                >
                                  {peak.combined}
                                </div>
                                <p className="text-[10px] text-slate-400">Highest engagement slot</p>
                              </div>
                            );
                          })()}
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

                {/* SubTab 2: Hardware & Device Fleet */}
                {activeSubTab === 'hardware' && (
                  <div className="space-y-4 animate-tab-enter">
                    {/* User Hardware Fleet Spotlight */}
                    <div className="rounded-xl border border-slate-200 dark:border-white/10 bg-white dark:bg-[#141b29] p-4 shadow-xs space-y-3">
                      <div className="flex flex-col sm:flex-row sm:items-center justify-between gap-3">
                        <div className="flex items-center gap-2">
                          <IconCpu className="h-4 w-4 text-orange-500" />
                          <h4 className="text-xs font-bold uppercase tracking-wider text-slate-800 dark:text-slate-200">
                            Physical Devices &amp; Hardware Fingerprints
                          </h4>
                          <span className="rounded-full bg-orange-500/10 text-orange-600 dark:text-orange-400 border border-orange-500/20 px-2 py-0.5 text-[10px] font-mono font-bold">
                            {deviceTelemetryQuery.data?.total_unique_devices ?? 0} Detected
                          </span>
                        </div>
                      </div>

                      {deviceTelemetryQuery.isLoading ? (
                        <div className="py-8 text-center text-xs text-slate-400">
                          <IconRefresh className="h-4 w-4 animate-spin mx-auto text-orange-500 mb-2" />
                          Reading physical hardware descriptors...
                        </div>
                      ) : (deviceTelemetryQuery.data?.device_fleet?.length ?? 0) === 0 ? (
                        <div className="py-6 text-center text-xs text-slate-400 bg-slate-50/50 dark:bg-white/[0.01] rounded-lg border border-slate-200/60 dark:border-white/5">
                          No distinct hardware fingerprints recorded for this user yet. Standard HTTP user-agent applied.
                        </div>
                      ) : (
                        <div className="grid grid-cols-1 md:grid-cols-2 gap-3 pt-1">
                          {(deviceTelemetryQuery.data?.device_fleet ?? []).map((item) => (
                            <div
                              key={item.fingerprint}
                              className="p-3.5 rounded-xl border border-slate-200/80 dark:border-white/[0.06] bg-slate-50/50 dark:bg-white/[0.02] flex flex-col justify-between gap-2.5"
                            >
                              <div className="flex items-center justify-between gap-2">
                                <div className="flex items-center gap-1.5 min-w-0">
                                  <IconDevice className="h-4 w-4 text-orange-500 shrink-0" />
                                  <span
                                    title={item.fingerprint}
                                    className="font-mono text-xs font-bold text-slate-900 dark:text-slate-100 truncate max-w-[150px]"
                                  >
                                    {item.fingerprint}
                                  </span>
                                  <button
                                    type="button"
                                    onClick={() => handleCopyFingerprint(item.fingerprint)}
                                    title="Copy fingerprint"
                                    className="text-slate-400 hover:text-slate-600 dark:hover:text-slate-200 transition cursor-pointer"
                                  >
                                    {copiedFp === item.fingerprint ? (
                                      <IconCheck size={12} className="text-emerald-500" />
                                    ) : (
                                      <IconCopy size={12} />
                                    )}
                                  </button>
                                </div>
                                <span className="text-[10px] font-mono px-2 py-0.5 rounded bg-orange-500/10 text-orange-600 dark:text-orange-400 font-bold uppercase">
                                  {item.platform_os}
                                </span>
                              </div>

                              <div className="text-xs font-bold text-slate-800 dark:text-slate-200">
                                {item.device_model}
                              </div>

                              <div className="grid grid-cols-2 sm:grid-cols-4 gap-1.5 pt-2 border-t border-slate-100 dark:border-white/5 font-mono text-[10px] text-center">
                                <div className="rounded bg-white dark:bg-white/5 p-1 border border-slate-100 dark:border-white/5">
                                  <div className="text-slate-400 text-[9px]">CPU</div>
                                  <div className="font-bold text-slate-800 dark:text-slate-200 mt-0.5">
                                    {item.cpu_cores ? `${item.cpu_cores} Cores` : '—'}
                                  </div>
                                </div>
                                <div className="rounded bg-white dark:bg-white/5 p-1 border border-slate-100 dark:border-white/5">
                                  <div className="text-slate-400 text-[9px]">RAM</div>
                                  <div className="font-bold text-slate-800 dark:text-slate-200 mt-0.5">
                                    {item.total_ram || '—'}
                                  </div>
                                </div>
                                <div className="rounded bg-white dark:bg-white/5 p-1 border border-slate-100 dark:border-white/5">
                                  <div className="text-slate-400 text-[9px]">Viewport</div>
                                  <div className="font-bold text-slate-800 dark:text-slate-200 mt-0.5">
                                    {item.viewport_resolution || '—'}
                                  </div>
                                </div>
                                <div className="rounded bg-white dark:bg-white/5 p-1 border border-slate-100 dark:border-white/5">
                                  <div className="text-slate-400 text-[9px]">Refresh</div>
                                  <div className="font-bold text-slate-800 dark:text-slate-200 mt-0.5">
                                    {item.refresh_rate_hz ? `${item.refresh_rate_hz}Hz` : '60Hz'}
                                  </div>
                                </div>
                              </div>
                            </div>
                          ))}
                        </div>
                      )}
                    </div>

                    {/* Breakdown Graphs for User */}
                    <div className="grid grid-cols-1 md:grid-cols-2 gap-4">
                      {/* Device Class Breakdown */}
                      <div className="rounded-xl border border-slate-200 dark:border-white/10 bg-white dark:bg-[#141b29] p-4 shadow-xs space-y-3">
                        <div className="text-xs font-bold uppercase tracking-wider text-slate-500 dark:text-slate-400 flex items-center gap-1.5">
                          <IconFilm className="h-3.5 w-3.5 text-sky-500" />
                          User Device Class Distribution
                        </div>
                        <div className="space-y-2">
                          {Object.entries(deviceStatsQuery.data?.device_breakdown ?? {}).map(([dev, count]) => {
                            const total = Math.max(1, deviceStatsQuery.data?.total_events_sample ?? 1);
                            const pct = Math.round((count / total) * 100);
                            return (
                              <div key={dev} className="space-y-1">
                                <div className="flex justify-between text-xs">
                                  <span className="font-semibold capitalize text-slate-800 dark:text-slate-200">{dev}</span>
                                  <span className="font-mono text-slate-400 text-[11px]">{count} ({pct}%)</span>
                                </div>
                                <div className="h-1.5 w-full rounded-full bg-slate-100 dark:bg-white/[0.05] overflow-hidden">
                                  <div
                                    className="h-full rounded-full bg-gradient-to-r from-sky-500 to-blue-500"
                                    style={{ width: `${Math.min(100, Math.max(5, pct))}%` }}
                                  />
                                </div>
                              </div>
                            );
                          })}
                        </div>
                      </div>

                      {/* Platform / OS Breakdown */}
                      <div className="rounded-xl border border-slate-200 dark:border-white/10 bg-white dark:bg-[#141b29] p-4 shadow-xs space-y-3">
                        <div className="text-xs font-bold uppercase tracking-wider text-slate-500 dark:text-slate-400 flex items-center gap-1.5">
                          <IconLayers className="h-3.5 w-3.5 text-purple-500" />
                          Client Platforms &amp; Environments
                        </div>
                        <div className="space-y-2">
                          {Object.entries(deviceStatsQuery.data?.platform_breakdown ?? {}).map(([plat, count]) => {
                            const total = Math.max(1, deviceStatsQuery.data?.total_events_sample ?? 1);
                            const pct = Math.round((count / total) * 100);
                            return (
                              <div key={plat} className="space-y-1">
                                <div className="flex justify-between text-xs">
                                  <span className="font-semibold capitalize text-slate-800 dark:text-slate-200">{plat}</span>
                                  <span className="font-mono text-slate-400 text-[11px]">{count} ({pct}%)</span>
                                </div>
                                <div className="h-1.5 w-full rounded-full bg-slate-100 dark:bg-white/[0.05] overflow-hidden">
                                  <div
                                    className="h-full rounded-full bg-gradient-to-r from-purple-500 to-indigo-500"
                                    style={{ width: `${Math.min(100, Math.max(5, pct))}%` }}
                                  />
                                </div>
                              </div>
                            );
                          })}
                        </div>
                      </div>
                    </div>
                  </div>
                )}

                {/* SubTab 3: Chronological Activity Timeline */}
                {activeSubTab === 'timeline' && (
                  <div className="rounded-xl border border-slate-200 dark:border-white/10 bg-white dark:bg-[#141b29] p-4 shadow-xs space-y-3 animate-tab-enter">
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
                                  <span
                                    title={formatUtcAndLocalTooltip(ev.created_at)}
                                    className="text-[11px] font-mono text-slate-400 shrink-0"
                                  >
                                    {formatSmartDateTime(ev.created_at, { showSeconds: true, includeRelative: true })}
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
      )}

      {/* ========================================================= */}
      {/* SECTION 2: Community Ratings Feed & Moderation Suite      */}
      {/* ========================================================= */}
      {mainTab === 'ratings' && (
        <div className="space-y-4 animate-tab-enter">
          {/* Active User Scope Banner for Ratings & Reviews */}
          <div className="rounded-xl border border-slate-200 dark:border-white/10 bg-white dark:bg-[#141b29] p-3.5 shadow-xs flex flex-col sm:flex-row sm:items-center justify-between gap-3">
            <div className="flex items-center gap-3">
              <div className="h-10 w-10 rounded-xl bg-orange-500/10 border border-orange-500/30 text-orange-500 font-bold text-xs flex items-center justify-center shrink-0">
                {selectedUserId === null ? (
                  <IconUsers className="h-5 w-5" />
                ) : (
                  (selectedUser?.username || 'U').slice(0, 2).toUpperCase()
                )}
              </div>
              <div>
                <div className="flex items-center gap-2 flex-wrap">
                  <span className="text-xs font-bold text-slate-900 dark:text-slate-100">
                    {selectedUserId === null
                      ? 'Community Ratings: All Users (Global Audience)'
                      : `Community Ratings by ${selectedUser?.username || `User #${selectedUserId}`}`}
                  </span>
                  {selectedUserId !== null && (
                    <>
                      <span className="font-mono text-[10px] text-slate-400 bg-slate-100 dark:bg-white/5 px-1.5 py-0.2 rounded">
                        #{selectedUserId}
                      </span>
                      <span className="rounded-full border border-orange-500/30 bg-orange-500/10 px-2 py-0.5 text-[9px] font-bold uppercase tracking-wider text-orange-600 dark:text-orange-400">
                        Scoped to User
                      </span>
                    </>
                  )}
                  {selectedUserId === null && (
                    <span className="rounded-full border border-slate-200 dark:border-white/10 bg-slate-50 dark:bg-white/[0.04] px-2 py-0.5 text-[9px] font-bold uppercase tracking-wider text-slate-500 dark:text-slate-400">
                      Global Feed
                    </span>
                  )}
                </div>
                <p className="text-[11px] text-slate-500 dark:text-slate-400">
                  {selectedUserId === null
                    ? 'Showing community reviews across all accounts. Select a user from the Audience Directory or scope dropdown to filter.'
                    : `Showing reviews and satisfaction scores submitted exclusively by ${selectedUser?.email || `user #${selectedUserId}`}.`}
                </p>
              </div>
            </div>

            {selectedUserId !== null && (
              <button
                type="button"
                onClick={() => {
                  setSelectedUserId(null);
                  onToast('Reset ratings filter to All Users.');
                }}
                className="inline-flex items-center gap-1.5 px-3 py-1.5 rounded-lg border border-slate-200 dark:border-white/10 hover:border-orange-500/50 bg-slate-50 dark:bg-white/[0.03] text-xs font-semibold text-slate-700 dark:text-slate-200 transition shrink-0 cursor-pointer"
              >
                <IconUsers className="h-3.5 w-3.5 text-orange-500" />
                <span>View All Community Ratings</span>
              </button>
            )}
          </div>

          {/* Rating KPIs & Score Distribution Strip */}
          <div className="grid grid-cols-1 sm:grid-cols-3 gap-3">
            <div className="rounded-xl border border-slate-200 dark:border-white/10 bg-white dark:bg-[#141b29] p-4 shadow-xs">
              <span className="text-[10px] font-semibold uppercase tracking-wider text-slate-400">
                {selectedUserId === null ? 'Total User Ratings' : `Ratings by ${selectedUser?.username || `#${selectedUserId}`}`}
              </span>
              <div className="text-2xl font-bold text-slate-900 dark:text-white font-mono mt-0.5">
                {scoreStats.count.toLocaleString()}
              </div>
              <p className="text-[11px] text-slate-400 mt-0.5">
                {selectedUserId === null ? 'Community scores recorded' : 'Scores by this reviewer'}
              </p>
            </div>

            <div className="rounded-xl border border-slate-200 dark:border-white/10 bg-white dark:bg-[#141b29] p-4 shadow-xs">
              <span className="text-[10px] font-semibold uppercase tracking-wider text-slate-400">
                {selectedUserId === null ? 'Average Community Score' : 'User Average Score'}
              </span>
              <div className="text-2xl font-bold text-orange-500 font-mono mt-0.5">
                {scoreStats.avg} <span className="text-xs text-slate-400 font-normal">/ 10.0</span>
              </div>
              <p className="text-[11px] text-slate-400 mt-0.5">
                {selectedUserId === null ? 'Calibrated mean satisfaction' : 'Mean rating across scored titles'}
              </p>
            </div>

            <div className="rounded-xl border border-slate-200 dark:border-white/10 bg-white dark:bg-[#141b29] p-4 shadow-xs flex flex-col justify-between">
              <span className="text-[10px] font-semibold uppercase tracking-wider text-slate-400">Score Histogram (1-10)</span>
              <div className="flex items-end gap-1 h-8 pt-1">
                {scoreStats.buckets.map((cnt, idx) => {
                  const maxCnt = Math.max(1, ...scoreStats.buckets);
                  const heightPct = Math.max(10, Math.round((cnt / maxCnt) * 100));
                  return (
                    <div key={idx} className="flex-1 flex flex-col items-center gap-0.5" title={`Score ${idx + 1}: ${cnt} ratings`}>
                      <div
                        className="w-full rounded-xs bg-orange-500/80 hover:bg-orange-400 transition"
                        style={{ height: `${heightPct}%` }}
                      />
                    </div>
                  );
                })}
              </div>
              <div className="flex justify-between text-[9px] text-slate-400 font-mono mt-1">
                <span>1</span>
                <span>5</span>
                <span>10</span>
              </div>
            </div>
          </div>

          {/* Search & Actions Bar */}
          <div className="rounded-xl border border-slate-200 dark:border-white/10 bg-white dark:bg-[#141b29] p-3 flex flex-col sm:flex-row items-stretch sm:items-center justify-between gap-3 shadow-xs">
            <div className="relative flex-1 max-w-sm">
              <IconSearchMinimal className="absolute left-2.5 top-1/2 -translate-y-1/2 h-3.5 w-3.5 text-slate-400" />
              <input
                type="text"
                value={ratingSearch}
                onChange={(e) => {
                  setRatingSearch(e.target.value);
                  setRatingPage(1);
                }}
                placeholder="Filter by anime title or username..."
                className="w-full pl-8 pr-3 py-1.5 text-xs rounded-lg border border-slate-200 dark:border-white/10 bg-slate-50 dark:bg-white/[0.03] outline-none focus:border-orange-500 transition font-mono"
              />
            </div>

            <div className="text-xs text-slate-400 flex items-center gap-2">
              <button
                type="button"
                onClick={() => ratingsQuery.refetch()}
                disabled={ratingsQuery.isFetching}
                className="inline-flex items-center gap-1 px-2.5 py-1.5 rounded-lg border border-slate-200 dark:border-white/10 hover:bg-slate-50 dark:hover:bg-white/5 transition"
              >
                <IconRefresh className={`h-3.5 w-3.5 ${ratingsQuery.isFetching ? 'animate-spin text-orange-500' : ''}`} />
                <span>Refresh Feed</span>
              </button>
            </div>
          </div>

          {/* Bulk Action Bar */}
          <BulkActionBar
            selectedCount={selectedRatingIds.size}
            entityLabel="community rating(s)"
            onClear={() => setSelectedRatingIds(new Set())}
            onBulkDelete={() => bulkDeleteRatingsMut.mutate(Array.from(selectedRatingIds))}
            isDeleting={bulkDeleteRatingsMut.isPending}
          />

          {/* Ratings Table */}
          <div className="rounded-xl border border-slate-200 dark:border-white/10 bg-white dark:bg-[#141b29] overflow-hidden shadow-xs">
            <div className="overflow-x-auto" tabIndex={0} role="region" aria-label="Community ratings table">
              <table className="w-full text-left border-collapse text-xs">
                <thead>
                  <tr className="border-b border-slate-200 dark:border-white/10 bg-slate-50/70 dark:bg-white/[0.02] text-[11px] font-semibold uppercase tracking-wider text-slate-500">
                    <th className="px-4 py-3 w-8">
                      <input
                        type="checkbox"
                        checked={allRatingsSelected}
                        onChange={() => {
                          setSelectedRatingIds((prev) => {
                            const next = new Set(prev);
                            if (allRatingsSelected) pageRatingIds.forEach((id) => next.delete(id));
                            else pageRatingIds.forEach((id) => next.add(id));
                            return next;
                          });
                        }}
                        aria-label="Select all ratings"
                        className="h-3.5 w-3.5 rounded accent-orange-600 cursor-pointer"
                      />
                    </th>
                    <th className="px-4 py-3">User</th>
                    <th className="px-4 py-3">Anime Title</th>
                    <th className="px-4 py-3">Score</th>
                    <th className="px-4 py-3">Submitted</th>
                    <th className="px-4 py-3 text-right">Moderation</th>
                  </tr>
                </thead>
                <tbody className="divide-y divide-slate-100 dark:divide-white/5">
                  {ratingsQuery.isError ? (
                    <tr>
                      <td colSpan={6} className="p-6">
                        <ErrorStateCard
                          title="Failed to Load Ratings Feed"
                          message="Unable to retrieve user ratings and community reviews from the database."
                          onRetry={() => ratingsQuery.refetch()}
                        />
                      </td>
                    </tr>
                  ) : ratingsQuery.isLoading ? (
                    <tr>
                      <td colSpan={6} className="py-12 text-center text-xs text-slate-400">
                        <IconRefresh className="h-5 w-5 animate-spin mx-auto text-orange-500 mb-2" />
                        Loading ratings stream...
                      </td>
                    </tr>
                  ) : (ratingsQuery.data?.items?.length ?? 0) === 0 ? (
                    <tr>
                      <td colSpan={6} className="p-6">
                        <EmptyState
                          icon={IconBookmarkRibbon}
                          title="No Ratings Recorded"
                          description={
                            ratingSearch
                              ? `No community ratings match query "${ratingSearch}".`
                              : 'No user ratings recorded yet.'
                          }
                          action={{
                            label: 'Clear Search',
                            onClick: () => {
                              setRatingSearch('');
                              setRatingPage(1);
                            },
                          }}
                        />
                      </td>
                    </tr>
                  ) : (
                    ratingsQuery.data?.items.map((r) => {
                      const scoreVal = r.rating ?? 0;
                      return (
                        <tr key={r.id} className="hover:bg-slate-50 dark:hover:bg-white/[0.02] transition">
                          <td className="px-4 py-3">
                            <input
                              type="checkbox"
                              checked={selectedRatingIds.has(r.id)}
                              onChange={() =>
                                setSelectedRatingIds((prev) => {
                                  const next = new Set(prev);
                                  if (next.has(r.id)) next.delete(r.id);
                                  else next.add(r.id);
                                  return next;
                                })
                              }
                              aria-label={`Select rating ${r.id}`}
                              className="h-3.5 w-3.5 rounded accent-orange-600 cursor-pointer"
                            />
                          </td>
                          <td className="px-4 py-3">
                            <div className="font-semibold text-slate-900 dark:text-slate-100">{r.username}</div>
                            {r.user_email && (
                              <div className="text-[11px] text-slate-400 truncate max-w-xs">{r.user_email}</div>
                            )}
                          </td>
                          <td className="px-4 py-3 font-semibold text-slate-900 dark:text-slate-100">
                            {r.anime_title} <span className="text-slate-400 font-mono text-[11px] font-normal">(#{r.anime_id})</span>
                          </td>
                          <td className="px-4 py-3">
                            <span className="inline-flex items-center px-2 py-0.5 rounded font-mono text-xs font-bold bg-amber-500/15 text-amber-600 dark:text-amber-400 border border-amber-500/30">
                              {scoreVal}/10
                            </span>
                          </td>
                          <td className="px-4 py-3 whitespace-nowrap text-[11px]">
                            <div title={formatUtcAndLocalTooltip(r.created_at)} className="flex flex-col">
                              <span className="text-slate-700 dark:text-slate-300 font-sans font-medium">
                                {formatSmartDateTime(r.created_at)}
                              </span>
                              <span className="text-[10px] text-slate-400 font-mono">
                                {formatRelativeTime(r.created_at)}
                              </span>
                            </div>
                          </td>
                          <td className="px-4 py-3 text-right">
                            <button
                              type="button"
                              onClick={async () => {
                                const ok = await confirm({
                                  title: 'Delete Rating?',
                                  message: `Delete rating submitted by ${r.username}?`,
                                  confirmLabel: 'Delete Rating',
                                  variant: 'danger',
                                });
                                if (ok) {
                                  deleteRatingMut.mutate(r.id);
                                }
                              }}
                              className="inline-flex items-center gap-1 rounded-lg border border-rose-500/30 text-rose-500 hover:bg-rose-500/10 px-2.5 py-1 text-xs font-medium transition"
                            >
                              <IconTrash className="h-3 w-3" />
                              <span>Delete</span>
                            </button>
                          </td>
                        </tr>
                      );
                    })
                  )}
                </tbody>
              </table>
            </div>

            {ratingsQuery.data && (
              <div className="border-t border-slate-200 dark:border-white/10 px-4 py-2.5 flex items-center justify-between text-xs text-slate-400">
                <span>
                  Page {ratingsQuery.data.page} of {ratingsQuery.data.total_pages} ({ratingsQuery.data.total} ratings)
                </span>
                <div className="flex gap-1.5">
                  <button
                    type="button"
                    disabled={ratingPage <= 1}
                    onClick={() => setRatingPage((p) => p - 1)}
                    className="rounded border border-slate-200 dark:border-white/10 px-2.5 py-1 disabled:opacity-40 hover:bg-slate-50 dark:hover:bg-white/5 transition"
                  >
                    Prev
                  </button>
                  <button
                    type="button"
                    disabled={ratingPage >= ratingsQuery.data.total_pages}
                    onClick={() => setRatingPage((p) => p + 1)}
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

      {/* ========================================================= */}
      {/* SECTION 3: Device & Raw Telemetry Explorer                */}
      {/* ========================================================= */}
      {mainTab === 'telemetry' && (
        <div className="space-y-5 animate-tab-enter">
          {/* Active User Scope Banner for Device & Raw Telemetry */}
          <div className="rounded-xl border border-slate-200 dark:border-white/10 bg-white dark:bg-[#141b29] p-3.5 shadow-xs flex flex-col sm:flex-row sm:items-center justify-between gap-3">
            <div className="flex items-center gap-3">
              <div className="h-10 w-10 rounded-xl bg-orange-500/10 border border-orange-500/30 text-orange-500 font-bold text-xs flex items-center justify-center shrink-0">
                {selectedUserId === null ? (
                  <IconZap className="h-5 w-5" />
                ) : (
                  (selectedUser?.username || 'U').slice(0, 2).toUpperCase()
                )}
              </div>
              <div>
                <div className="flex items-center gap-2 flex-wrap">
                  <span className="text-xs font-bold text-slate-900 dark:text-slate-100">
                    {selectedUserId === null
                      ? 'Live Telemetry & Device Fleet: All Users & Guests'
                      : `Telemetry & Device Signals for ${selectedUser?.username || `User #${selectedUserId}`}`}
                  </span>
                  {selectedUserId !== null && (
                    <>
                      <span className="font-mono text-[10px] text-slate-400 bg-slate-100 dark:bg-white/5 px-1.5 py-0.2 rounded">
                        #{selectedUserId}
                      </span>
                      <span className="rounded-full border border-orange-500/30 bg-orange-500/10 px-2 py-0.5 text-[9px] font-bold uppercase tracking-wider text-orange-600 dark:text-orange-400">
                        Scoped to User
                      </span>
                    </>
                  )}
                  {selectedUserId === null && (
                    <span className="rounded-full border border-slate-200 dark:border-white/10 bg-slate-50 dark:bg-white/[0.04] px-2 py-0.5 text-[9px] font-bold uppercase tracking-wider text-slate-500 dark:text-slate-400">
                      Global Fleet
                    </span>
                  )}
                </div>
                <p className="text-[11px] text-slate-500 dark:text-slate-400">
                  {selectedUserId === null
                    ? 'Streaming navigation, views, hardware fingerprints, and engagement signals across all registered users and guest visitors.'
                    : `Filtering event stream and hardware telemetry strictly to sessions by ${selectedUser?.email || `user #${selectedUserId}`}.`}
                </p>
              </div>
            </div>

            {selectedUserId !== null && (
              <button
                type="button"
                onClick={() => {
                  setSelectedUserId(null);
                  onToast('Reset telemetry filter to All Users & Guests.');
                }}
                className="inline-flex items-center gap-1.5 px-3 py-1.5 rounded-lg border border-slate-200 dark:border-white/10 hover:border-orange-500/50 bg-slate-50 dark:bg-white/[0.03] text-xs font-semibold text-slate-700 dark:text-slate-200 transition shrink-0 cursor-pointer"
              >
                <IconUsers className="h-3.5 w-3.5 text-orange-500" />
                <span>View All Users &amp; Guests</span>
              </button>
            )}
          </div>

          {/* Telemetry Retention & Database Purge Policy */}
          <div className="rounded-xl border border-slate-200 dark:border-white/10 bg-white dark:bg-[#141b29] p-4 shadow-xs flex flex-col sm:flex-row sm:items-center justify-between gap-3">
            <div>
              <div className="text-xs font-bold text-slate-900 dark:text-slate-100 flex items-center gap-2">
                <IconTrash className="h-3.5 w-3.5 text-orange-500" />
                Telemetry Retention &amp; Storage Cleanup
              </div>
              <p className="text-[11px] text-slate-500 dark:text-slate-400 mt-0.5">
                {lastPurgeSummary || 'Prune historical raw behavior events and search query logs older than the selected retention window.'}
              </p>
            </div>
            <div className="flex flex-wrap items-center gap-2 shrink-0">
              <CustomSelect
                value={retentionDays}
                onChange={setRetentionDays}
                options={[
                  { value: '7', label: 'Keep last 7 days' },
                  { value: '30', label: 'Keep last 30 days' },
                  { value: '60', label: 'Keep last 60 days' },
                  { value: '90', label: 'Keep last 90 days' },
                  { value: '180', label: 'Keep last 180 days' },
                  { value: '365', label: 'Keep last 365 days' },
                ]}
                size="sm"
                className="w-44"
              />
              <button
                type="button"
                disabled={purgeTelemetryMut.isPending}
                onClick={() => purgeTelemetryMut.mutate(Number(retentionDays) || 90)}
                className="inline-flex items-center gap-1.5 rounded-lg bg-rose-600 hover:bg-rose-500 disabled:opacity-50 text-white px-3 py-1.5 text-xs font-semibold transition cursor-pointer"
              >
                <IconTrash className="h-3.5 w-3.5" />
                <span>{purgeTelemetryMut.isPending ? 'Purging...' : 'Purge Expired Logs'}</span>
              </button>
            </div>
          </div>

          {/* Graphical Summary Cards: Hardware & Environments */}
          <div className="grid grid-cols-1 md:grid-cols-3 gap-4">
            {/* 1. Device Class Breakdown */}
            <div className="rounded-xl border border-slate-200 dark:border-white/10 bg-white dark:bg-[#141b29] p-4 shadow-xs space-y-3">
              <div className="flex items-center justify-between">
                <span className="text-xs font-bold uppercase tracking-wider text-slate-500 dark:text-slate-400 flex items-center gap-1.5">
                  <IconFilm className="h-3.5 w-3.5 text-sky-500" />
                  Device Class Distribution
                </span>
                <span className="text-[10px] font-mono text-slate-400">
                  {deviceStatsQuery.data?.total_events_sample ?? 0} sample events
                </span>
              </div>

              {deviceStatsQuery.isLoading ? (
                <div className="py-6 text-center text-xs text-slate-400">Loading device stats...</div>
              ) : (
                <div className="space-y-2">
                  {Object.entries(deviceStatsQuery.data?.device_breakdown ?? {}).map(([dev, count]) => {
                    const total = Math.max(1, deviceStatsQuery.data?.total_events_sample ?? 1);
                    const pct = Math.round((count / total) * 100);
                    return (
                      <div key={dev} className="space-y-1">
                        <div className="flex justify-between text-xs">
                          <span className="font-semibold capitalize text-slate-800 dark:text-slate-200">{dev}</span>
                          <span className="font-mono text-slate-400 text-[11px]">{count} ({pct}%)</span>
                        </div>
                        <div className="h-1.5 w-full rounded-full bg-slate-100 dark:bg-white/[0.05] overflow-hidden">
                          <div
                            className="h-full rounded-full bg-gradient-to-r from-sky-500 to-blue-500"
                            style={{ width: `${Math.min(100, Math.max(4, pct))}%` }}
                          />
                        </div>
                      </div>
                    );
                  })}
                </div>
              )}
            </div>

            {/* 2. Platform / OS Breakdown */}
            <div className="rounded-xl border border-slate-200 dark:border-white/10 bg-white dark:bg-[#141b29] p-4 shadow-xs space-y-3">
              <div className="flex items-center justify-between">
                <span className="text-xs font-bold uppercase tracking-wider text-slate-500 dark:text-slate-400 flex items-center gap-1.5">
                  <IconLayers className="h-3.5 w-3.5 text-purple-500" />
                  Client OS &amp; Platforms
                </span>
                <span className="text-[10px] text-slate-400">Active environments</span>
              </div>

              {deviceStatsQuery.isLoading ? (
                <div className="py-6 text-center text-xs text-slate-400">Loading platform stats...</div>
              ) : (
                <div className="space-y-2">
                  {Object.entries(deviceStatsQuery.data?.platform_breakdown ?? {}).map(([plat, count]) => {
                    const total = Math.max(1, deviceStatsQuery.data?.total_events_sample ?? 1);
                    const pct = Math.round((count / total) * 100);
                    return (
                      <div key={plat} className="space-y-1">
                        <div className="flex justify-between text-xs">
                          <span className="font-semibold capitalize text-slate-800 dark:text-slate-200">{plat}</span>
                          <span className="font-mono text-slate-400 text-[11px]">{count} ({pct}%)</span>
                        </div>
                        <div className="h-1.5 w-full rounded-full bg-slate-100 dark:bg-white/[0.05] overflow-hidden">
                          <div
                            className="h-full rounded-full bg-gradient-to-r from-purple-500 to-indigo-500"
                            style={{ width: `${Math.min(100, Math.max(4, pct))}%` }}
                          />
                        </div>
                      </div>
                    );
                  })}
                </div>
              )}
            </div>

            {/* 3. 24-Hour Peak Activity Heatmap */}
            <div className="rounded-xl border border-slate-200 dark:border-white/10 bg-white dark:bg-[#141b29] p-4 shadow-xs flex flex-col justify-between space-y-3">
              <div className="flex items-center justify-between">
                <span className="text-xs font-bold uppercase tracking-wider text-slate-500 dark:text-slate-400 flex items-center gap-1.5">
                  <IconClock className="h-3.5 w-3.5 text-amber-500" />
                  24-Hour Peak Heatmap (UTC)
                </span>
                <span className="text-[10px] text-slate-400">Hourly volume</span>
              </div>

              <div className="flex items-end gap-1 h-14 pt-2">
                {Array.from({ length: 24 }).map((_, hr) => {
                  const counts = deviceStatsQuery.data?.hourly_distribution ?? {};
                  const count = counts[String(hr)] ?? 0;
                  const maxVal = Math.max(1, ...Object.values(counts));
                  const heightPct = Math.max(8, Math.round((count / maxVal) * 100));
                  const now = new Date();
                  const localDate = new Date(Date.UTC(now.getUTCFullYear(), now.getUTCMonth(), now.getUTCDate(), hr, 0, 0));
                  const localStr = localDate.toLocaleTimeString([], { hour: 'numeric', minute: '2-digit', hour12: true });
                  return (
                    <div
                      key={hr}
                      className="flex-1 flex flex-col items-center gap-0.5 group relative"
                      title={`${localStr} Local (${hr}:00 UTC) • ${count} events`}
                    >
                      <div
                        className="w-full rounded-xs bg-amber-500/80 hover:bg-amber-400 transition"
                        style={{ height: `${heightPct}%` }}
                      />
                    </div>
                  );
                })}
              </div>

              <div className="flex justify-between text-[9px] font-mono text-slate-400 border-t border-slate-100 dark:border-white/5 pt-1.5">
                <span>00:00</span>
                <span>06:00</span>
                <span>12:00</span>
                <span>18:00</span>
                <span>23:00</span>
              </div>
            </div>
          </div>

          {/* Hardware Fleet & Fingerprints Spotlight */}
          <div className="rounded-xl border border-slate-200 dark:border-white/10 bg-white dark:bg-[#141b29] p-4 shadow-xs space-y-3">
            <div className="flex flex-col sm:flex-row sm:items-center justify-between gap-3">
              <div className="flex flex-wrap items-center gap-2">
                <IconCpu className="h-4 w-4 text-orange-500" />
                <h3 className="text-xs font-bold uppercase tracking-wider text-slate-800 dark:text-slate-200">
                  Detected Hardware Fleet &amp; Device Fingerprints
                </h3>
                <span className="rounded-full bg-orange-500/10 text-orange-600 dark:text-orange-400 border border-orange-500/20 px-2 py-0.5 text-[10px] font-mono font-bold">
                  {deviceTelemetryQuery.data?.total_unique_devices ?? 0} Devices
                </span>
                {selectedUserId != null && (
                  <span className="rounded-full bg-blue-500/10 text-blue-600 dark:text-blue-400 border border-blue-500/20 px-2 py-0.5 text-[10px] font-mono font-semibold">
                    Scoped to User #{selectedUserId}
                  </span>
                )}
              </div>
              <div className="flex items-center gap-2">
                <span className="text-[11px] text-slate-500 dark:text-slate-400">
                  <strong className="text-amber-500 font-mono">{deviceTelemetryQuery.data?.total_guest_devices ?? 0}</strong> Guests · <strong className="text-emerald-500 font-mono">{deviceTelemetryQuery.data?.total_authenticated_devices ?? 0}</strong> Members
                </span>
                {onNavigate && (
                  <button
                    type="button"
                    onClick={() => onNavigate('analytics')}
                    className="inline-flex items-center gap-1 px-2.5 py-1 rounded-lg border border-orange-500/30 bg-orange-500/10 hover:bg-orange-500/20 text-orange-600 dark:text-orange-400 text-xs font-semibold transition cursor-pointer"
                  >
                    <span>Full Fleet Analytics &rarr;</span>
                  </button>
                )}
              </div>
            </div>

            {/* Quick Fleet Cards */}
            {deviceTelemetryQuery.isLoading ? (
              <div className="py-4 text-center text-xs text-slate-400 font-sans">
                Scanning device fingerprints...
              </div>
            ) : (deviceTelemetryQuery.data?.device_fleet?.length ?? 0) === 0 ? (
              <div className="py-4 text-center text-xs text-slate-400 font-sans">
                Awaiting client device signals in current 30-day window.
              </div>
            ) : (
              <div className="grid grid-cols-1 md:grid-cols-2 lg:grid-cols-3 gap-3 pt-1">
                {(deviceTelemetryQuery.data?.device_fleet ?? []).slice(0, 6).map((item) => (
                  <div
                    key={item.fingerprint}
                    className="p-3 rounded-lg border border-slate-200/80 dark:border-white/[0.06] bg-slate-50/50 dark:bg-white/[0.02] flex flex-col justify-between gap-2"
                  >
                    <div className="flex items-center justify-between gap-1.5">
                      <div className="flex items-center gap-1.5 min-w-0">
                        <span
                          title={item.fingerprint}
                          className="font-mono text-xs font-bold text-slate-900 dark:text-slate-100 truncate max-w-[130px]"
                        >
                          {item.fingerprint}
                        </span>
                        <button
                          type="button"
                          onClick={() => handleCopyFingerprint(item.fingerprint)}
                          title="Copy fingerprint"
                          className="text-slate-400 hover:text-slate-600 dark:hover:text-slate-200 transition cursor-pointer"
                        >
                          {copiedFp === item.fingerprint ? (
                            <IconCheck size={12} className="text-emerald-500" />
                          ) : (
                            <IconCopy size={12} />
                          )}
                        </button>
                      </div>
                      <span
                        className={`text-[9px] font-bold uppercase tracking-wider px-1.5 py-0.5 rounded ${
                          item.is_guest
                            ? 'bg-amber-500/10 text-amber-600 dark:text-amber-400'
                            : 'bg-emerald-500/10 text-emerald-600 dark:text-emerald-400'
                        }`}
                      >
                        {item.is_guest ? 'Guest' : `Member (${item.user_count})`}
                      </span>
                    </div>

                    <div className="text-[11px] text-slate-600 dark:text-slate-300 font-semibold truncate">
                      {item.device_model}
                    </div>

                    <div className="flex flex-wrap items-center gap-1.5 text-[10px] text-slate-500 dark:text-slate-400 font-mono">
                      <span className="capitalize">{item.platform_os}</span>
                      {item.cpu_cores && <span>• {item.cpu_cores}c</span>}
                      {item.total_ram && <span>• {item.total_ram}</span>}
                      {item.viewport_resolution && <span>• {item.viewport_resolution}</span>}
                      {item.refresh_rate_hz && <span>• {item.refresh_rate_hz}Hz</span>}
                    </div>
                  </div>
                ))}
              </div>
            )}
          </div>

          {/* Raw Telemetry Event Stream Filter Bar */}
          <div className="rounded-xl border border-slate-200 dark:border-white/10 bg-white dark:bg-[#141b29] p-4 shadow-xs space-y-3">
            <div className="flex flex-wrap items-center justify-between gap-3">
              <div className="flex items-center gap-2">
                <span className="text-xs font-bold uppercase tracking-wider text-slate-700 dark:text-slate-300 flex items-center gap-1.5">
                  <IconTable className="h-4 w-4 text-orange-500" />
                  Raw Telemetry Event Stream
                </span>
                <span className="h-2 w-2 rounded-full bg-emerald-500 animate-pulse" />
              </div>

              {/* Export Triggers */}
              <div className="flex items-center gap-2">
                <button
                  type="button"
                  onClick={handleExportRawCsv}
                  className="inline-flex items-center gap-1.5 px-2.5 py-1.5 rounded-lg border border-slate-200 dark:border-white/10 hover:bg-slate-50 dark:hover:bg-white/5 text-xs font-semibold transition cursor-pointer"
                >
                  <IconDownload className="h-3.5 w-3.5" />
                  <span>Export CSV</span>
                </button>
                <button
                  type="button"
                  onClick={handleExportRawJson}
                  className="inline-flex items-center gap-1.5 px-2.5 py-1.5 rounded-lg border border-slate-200 dark:border-white/10 hover:bg-slate-50 dark:hover:bg-white/5 text-xs font-semibold transition cursor-pointer"
                >
                  <IconDownload className="h-3.5 w-3.5" />
                  <span>Export JSON</span>
                </button>
                <button
                  type="button"
                  onClick={() => rawEventsQuery.refetch()}
                  disabled={rawEventsQuery.isFetching}
                  className="p-1.5 rounded-lg border border-slate-200 dark:border-white/10 hover:bg-slate-50 dark:hover:bg-white/5 transition cursor-pointer"
                >
                  <IconRefresh className={`h-3.5 w-3.5 ${rawEventsQuery.isFetching ? 'animate-spin text-orange-500' : 'text-slate-400'}`} />
                </button>
              </div>
            </div>

            {/* Filter Pills & Keyword Search (Non-overflowing Responsive Flexbox Layout) */}
            <div className="flex flex-col lg:flex-row items-stretch lg:items-center justify-between gap-3 pt-1">
              <div className="relative flex-1 min-w-[280px]">
                <IconSearchMinimal className="absolute left-2.5 top-1/2 -translate-y-1/2 h-3.5 w-3.5 text-slate-400" />
                <input
                  type="text"
                  value={rawSearch}
                  onChange={(e) => {
                    setRawSearch(e.target.value);
                    setRawPage(1);
                  }}
                  placeholder="Filter by event name, username, session ID, fingerprint, or JSON keywords..."
                  className="w-full pl-8 pr-3 py-1.5 text-xs rounded-lg border border-slate-200 dark:border-white/10 bg-slate-50 dark:bg-white/[0.03] outline-none focus:border-orange-500 font-mono"
                />
              </div>

              {/* Category Filter Pills (Wrap cleanly without horizontal squeezing or clipping) */}
              <div className="flex flex-wrap items-center gap-1.5 text-[11px]">
                {['ALL', 'discovery', 'search', 'navigation', 'engagement'].map((cat) => (
                  <button
                    key={cat}
                    type="button"
                    onClick={() => {
                      setRawCategory(cat);
                      setRawPage(1);
                    }}
                    className={`px-2.5 py-1 rounded-md font-semibold transition whitespace-nowrap cursor-pointer ${
                      rawCategory === cat
                        ? 'bg-orange-500 text-white shadow-xs'
                        : 'border border-slate-200 dark:border-white/10 text-slate-500 hover:bg-slate-50 dark:hover:bg-white/5'
                    }`}
                  >
                    {cat.toUpperCase()}
                  </button>
                ))}
              </div>

              {/* Device Filter Pills */}
              <div className="flex items-center gap-1 text-[11px] shrink-0">
                {['ALL', 'mobile', 'desktop'].map((dev) => (
                  <button
                    key={dev}
                    type="button"
                    onClick={() => {
                      setRawDeviceClass(dev);
                      setRawPage(1);
                    }}
                    className={`px-2.5 py-1 rounded-md font-semibold transition whitespace-nowrap cursor-pointer ${
                      rawDeviceClass === dev
                        ? 'bg-slate-800 dark:bg-white text-white dark:text-slate-900 shadow-xs'
                        : 'border border-slate-200 dark:border-white/10 text-slate-500 hover:bg-slate-50 dark:hover:bg-white/5'
                    }`}
                  >
                    {dev.toUpperCase()}
                  </button>
                ))}
              </div>
            </div>
          </div>

          {/* Raw Telemetry Table */}
          <div className="rounded-xl border border-slate-200 dark:border-white/10 bg-white dark:bg-[#141b29] overflow-hidden shadow-xs">
            <div className="overflow-x-auto" tabIndex={0} role="region" aria-label="Raw telemetry table">
              <table className="w-full text-left border-collapse text-xs font-mono">
                <thead>
                  <tr className="border-b border-slate-200 dark:border-white/10 bg-slate-50/70 dark:bg-white/[0.02] text-[11px] font-semibold uppercase tracking-wider text-slate-500 font-sans">
                    <th className="px-4 py-2.5">Time</th>
                    <th className="px-4 py-2.5">Actor &amp; Device Fingerprint</th>
                    <th className="px-4 py-2.5">Event Name</th>
                    <th className="px-4 py-2.5">Category</th>
                    <th className="px-4 py-2.5">Screen</th>
                    <th className="px-4 py-2.5">Hardware &amp; Specs</th>
                    <th className="px-4 py-2.5">Dwell</th>
                    <th className="px-4 py-2.5 text-right">Payload</th>
                  </tr>
                </thead>
                <tbody className="divide-y divide-slate-100 dark:divide-white/5">
                  {rawEventsQuery.isLoading ? (
                    <tr>
                      <td colSpan={8} className="py-12 text-center text-xs text-slate-400 font-sans">
                        <IconRefresh className="h-5 w-5 animate-spin mx-auto text-orange-500 mb-2" />
                        Streaming telemetry events...
                      </td>
                    </tr>
                  ) : (rawEventsQuery.data?.items?.length ?? 0) === 0 ? (
                    <tr>
                      <td colSpan={8} className="p-8 text-center text-xs text-slate-400 font-sans">
                        No telemetry events match query or filters.
                      </td>
                    </tr>
                  ) : (
                    rawEventsQuery.data?.items.map((e) => {
                      const hw = parseHardwareDetails(e.properties_json);
                      const effectiveFp = hw?.fingerprint || e.device_id;
                      return (
                        <tr key={e.id} className="hover:bg-slate-50 dark:hover:bg-white/[0.02] transition">
                          <td className="px-4 py-2.5 whitespace-nowrap text-[11px]">
                            <div title={formatUtcAndLocalTooltip(e.created_at)} className="flex flex-col">
                              <span className="font-semibold text-slate-700 dark:text-slate-200">
                                {formatSmartDateTime(e.created_at, { showSeconds: true })}
                              </span>
                              <span className="text-[10px] text-slate-400 font-mono">
                                {formatRelativeTime(e.created_at)}
                              </span>
                            </div>
                          </td>
                          <td className="px-4 py-2.5">
                            {e.username ? (
                              <div className="space-y-0.5">
                                <div className="flex items-center gap-1.5 flex-wrap">
                                  <span className="font-bold text-orange-600 dark:text-orange-400 font-sans">
                                    {e.username}
                                  </span>
                                  {hw?.country && (
                                    <CountryBadge countryCode={hw.country} />
                                  )}
                                </div>
                                {effectiveFp && (
                                  <div className="flex items-center gap-1">
                                    <span
                                      title={effectiveFp}
                                      className="inline-block max-w-[105px] truncate rounded bg-slate-100 dark:bg-slate-800 px-1.5 py-0.2 text-[10px] font-mono text-slate-600 dark:text-slate-300"
                                    >
                                      {effectiveFp}
                                    </span>
                                    <button
                                      type="button"
                                      onClick={() => handleCopyFingerprint(effectiveFp)}
                                      title="Copy device fingerprint"
                                      className="text-slate-400 hover:text-slate-600 dark:hover:text-slate-200 transition cursor-pointer"
                                    >
                                      {copiedFp === effectiveFp ? (
                                        <IconCheck size={11} className="text-emerald-500" />
                                      ) : (
                                        <IconCopy size={11} />
                                      )}
                                    </button>
                                  </div>
                                )}
                              </div>
                            ) : (
                              <div className="space-y-0.5">
                                <div className="flex items-center gap-1.5">
                                  <span className="rounded bg-amber-500/10 text-amber-600 dark:text-amber-400 border border-amber-500/20 px-1.5 py-0.2 text-[9px] font-bold uppercase tracking-wider font-sans">
                                    Guest
                                  </span>
                                  <span className="text-slate-400 text-[10px] font-mono">#{e.session_id.slice(-6)}</span>
                                </div>
                                {effectiveFp ? (
                                  <div className="flex items-center gap-1">
                                    <span
                                      title={effectiveFp}
                                      className="inline-block max-w-[110px] truncate rounded bg-slate-100 dark:bg-slate-800 px-1.5 py-0.2 text-[10px] font-mono font-semibold text-slate-700 dark:text-slate-300"
                                    >
                                      {effectiveFp}
                                    </span>
                                    <button
                                      type="button"
                                      onClick={() => handleCopyFingerprint(effectiveFp)}
                                      title="Copy device fingerprint"
                                      className="text-slate-400 hover:text-slate-600 dark:hover:text-slate-200 transition cursor-pointer"
                                    >
                                      {copiedFp === effectiveFp ? (
                                        <IconCheck size={11} className="text-emerald-500" />
                                      ) : (
                                        <IconCopy size={11} />
                                      )}
                                    </button>
                                  </div>
                                ) : (
                                  <span className="text-[10px] text-slate-400 font-sans italic">no fp</span>
                                )}
                              </div>
                            )}
                          </td>
                          <td className="px-4 py-2.5 font-bold text-slate-900 dark:text-slate-100">
                            {e.event_name}
                          </td>
                          <td className="px-4 py-2.5">
                            <span className="px-1.5 py-0.5 rounded bg-slate-100 dark:bg-white/10 text-slate-600 dark:text-slate-300 text-[10px] font-sans font-semibold">
                              {e.category}
                            </span>
                          </td>
                          <td className="px-4 py-2.5 text-slate-500 dark:text-slate-400 text-[11px]">
                            {e.screen || '—'}
                          </td>
                          <td className="px-4 py-2.5 text-[11px]">
                            <div className="space-y-0.5">
                              <div
                                className="font-semibold text-slate-800 dark:text-slate-200 truncate max-w-[170px]"
                                title={hw?.model || e.device_class || 'Standard Client'}
                              >
                                {hw?.model || (e.device_class ? `${e.device_class} (${e.platform || 'web'})` : 'Standard Client')}
                              </div>
                              <div className="flex flex-wrap items-center gap-1 text-[10px] text-slate-500 dark:text-slate-400 font-mono">
                                <span className="capitalize">{e.platform || 'web'}</span>
                                {hw?.cores ? <span>• {hw.cores}c</span> : null}
                                {hw?.ram ? <span>• {hw.ram}</span> : null}
                                {hw?.viewport ? <span>• {hw.viewport}</span> : null}
                                {hw?.hz ? <span>• {hw.hz}Hz</span> : null}
                              </div>
                            </div>
                          </td>
                          <td className="px-4 py-2.5 font-sans">
                            {e.duration_ms ? (
                              <span className="text-sky-500 font-medium text-[11px]">
                                {(e.duration_ms / 1000).toFixed(1)}s
                              </span>
                            ) : (
                              <span className="text-slate-400 text-[11px]">—</span>
                            )}
                          </td>
                          <td className="px-4 py-2.5 text-right">
                            <button
                              type="button"
                              onClick={() => setInspectEventItem(e)}
                              className="px-2 py-1 rounded bg-slate-100 dark:bg-white/10 hover:bg-orange-500 hover:text-white text-slate-600 dark:text-slate-300 text-[10px] font-sans font-semibold transition cursor-pointer"
                            >
                              Inspect JSON
                            </button>
                          </td>
                        </tr>
                      );
                    })
                  )}
                </tbody>
              </table>
            </div>

            {/* Raw Events Pagination */}
            {rawEventsQuery.data && (
              <div className="border-t border-slate-200 dark:border-white/10 px-4 py-2.5 flex items-center justify-between text-xs text-slate-400 font-sans">
                <span>
                  Page {rawEventsQuery.data.page} of {rawEventsQuery.data.total_pages} ({rawEventsQuery.data.total} recorded events)
                </span>
                <div className="flex gap-1.5">
                  <button
                    type="button"
                    disabled={rawPage <= 1}
                    onClick={() => setRawPage((p) => p - 1)}
                    className="rounded border border-slate-200 dark:border-white/10 px-2.5 py-1 disabled:opacity-40 hover:bg-slate-50 dark:hover:bg-white/5 transition"
                  >
                    Prev
                  </button>
                  <button
                    type="button"
                    disabled={rawPage >= rawEventsQuery.data.total_pages}
                    onClick={() => setRawPage((p) => p + 1)}
                    className="rounded border border-slate-200 dark:border-white/10 px-2.5 py-1 disabled:opacity-40 hover:bg-slate-50 dark:hover:bg-white/5 transition"
                  >
                    Next
                  </button>
                </div>
              </div>
            )}
          </div>

          {/* Raw Event JSON Inspector Modal */}
          {inspectEventItem && createPortal(
            <div
              className="fixed inset-0 z-50 flex items-center justify-center bg-black/60 p-4 backdrop-blur-sm animate-modal-backdrop"
              onClick={() => setInspectEventItem(null)}
            >
              <div
                className="glass-surface-overlay w-full max-w-2xl rounded-2xl border border-slate-200/80 dark:border-white/10 overflow-hidden animate-dialog-enter"
                onClick={(e) => e.stopPropagation()}
              >
                <div className="flex items-center justify-between border-b border-slate-200 dark:border-white/10 px-5 py-3.5">
                  <div className="flex items-center gap-2 font-bold text-sm">
                    <IconZap className="h-4 w-4 text-orange-500" />
                    <span>Telemetry Event #{inspectEventItem.id}: {inspectEventItem.event_name}</span>
                  </div>
                  <button
                    type="button"
                    onClick={() => setInspectEventItem(null)}
                    className="rounded-lg p-1.5 text-slate-400 hover:text-slate-600 dark:hover:text-slate-200 transition"
                  >
                    <IconX className="h-4 w-4" />
                  </button>
                </div>

                <div className="p-5 space-y-4 max-h-[70vh] overflow-y-auto text-xs">
                  {/* Metadata Chips & Hardware Telemetry Snapshot */}
                  {(() => {
                    const hw = parseHardwareDetails(inspectEventItem.properties_json);
                    const effectiveFp = hw?.fingerprint || inspectEventItem.device_id;
                    return (
                      <div className="space-y-2">
                        <div className="grid grid-cols-2 sm:grid-cols-4 gap-2 text-[11px]">
                          <div className="p-2 rounded-lg bg-slate-50 dark:bg-white/[0.02] border border-slate-200 dark:border-white/10">
                            <span className="text-slate-400 block text-[10px]">Actor</span>
                            <div className="flex items-center gap-1.5 flex-wrap">
                              <span className="font-semibold">{inspectEventItem.username || 'Guest'}</span>
                              {hw?.country && <CountryBadge countryCode={hw.country} />}
                            </div>
                          </div>
                          <div className="p-2 rounded-lg bg-slate-50 dark:bg-white/[0.02] border border-slate-200 dark:border-white/10">
                            <span className="text-slate-400 block text-[10px]">Device Class</span>
                            <span className="font-semibold capitalize">{inspectEventItem.device_class || 'unknown'}</span>
                          </div>
                          <div className="p-2 rounded-lg bg-slate-50 dark:bg-white/[0.02] border border-slate-200 dark:border-white/10">
                            <span className="text-slate-400 block text-[10px]">Platform</span>
                            <span className="font-semibold capitalize">{inspectEventItem.platform || 'web'}</span>
                          </div>
                          <div className="p-2 rounded-lg bg-slate-50 dark:bg-white/[0.02] border border-slate-200 dark:border-white/10">
                            <span className="text-slate-400 block text-[10px]">Dwell Time</span>
                            <span className="font-semibold">{inspectEventItem.duration_ms ? `${(inspectEventItem.duration_ms / 1000).toFixed(1)}s` : '0s'}</span>
                          </div>
                        </div>

                        <div className="grid grid-cols-2 sm:grid-cols-4 gap-2 text-[11px]">
                          <div className="p-2 rounded-lg bg-slate-50 dark:bg-white/[0.02] border border-slate-200 dark:border-white/10">
                            <span className="text-slate-400 block text-[10px]">Device Fingerprint</span>
                            <div className="flex items-center justify-between gap-1 mt-0.5">
                              <span className="font-mono font-bold text-slate-800 dark:text-slate-200 truncate">
                                {effectiveFp || 'Unassigned'}
                              </span>
                              {effectiveFp && (
                                <button
                                  type="button"
                                  onClick={() => handleCopyFingerprint(effectiveFp)}
                                  className="text-slate-400 hover:text-slate-600 dark:hover:text-slate-200 cursor-pointer"
                                  title="Copy fingerprint"
                                >
                                  {copiedFp === effectiveFp ? <IconCheck size={12} className="text-emerald-500" /> : <IconCopy size={12} />}
                                </button>
                              )}
                            </div>
                          </div>
                          <div className="p-2 rounded-lg bg-slate-50 dark:bg-white/[0.02] border border-slate-200 dark:border-white/10">
                            <span className="text-slate-400 block text-[10px]">Hardware Model</span>
                            <span className="font-semibold truncate block mt-0.5">{hw?.model || 'Standard Client'}</span>
                          </div>
                          <div className="p-2 rounded-lg bg-slate-50 dark:bg-white/[0.02] border border-slate-200 dark:border-white/10">
                            <span className="text-slate-400 block text-[10px]">CPU &amp; RAM</span>
                            <span className="font-mono text-[10px] block mt-0.5">
                              {hw?.cores ? `${hw.cores} cores` : '—'} {hw?.ram ? `· ${hw.ram}` : ''}
                            </span>
                          </div>
                          <div className="p-2 rounded-lg bg-slate-50 dark:bg-white/[0.02] border border-slate-200 dark:border-white/10">
                            <span className="text-slate-400 block text-[10px]">Display &amp; Refresh</span>
                            <span className="font-mono text-[10px] block mt-0.5">
                              {hw?.viewport || 'Dynamic'} {hw?.hz ? `· ${hw.hz}Hz` : ''}
                            </span>
                          </div>
                        </div>
                      </div>
                    );
                  })()}

                  {/* Raw JSON Code Viewer */}
                  <div>
                    <span className="text-[11px] font-bold uppercase tracking-wider text-slate-500 mb-1.5 block">
                      Parsed Properties JSON
                    </span>
                    <pre className="p-3 rounded-xl border border-slate-800 bg-[#0d1117] text-slate-200 font-mono text-[11px] leading-relaxed overflow-x-auto whitespace-pre-wrap">
                      {inspectEventItem.properties_json
                        ? JSON.stringify(JSON.parse(inspectEventItem.properties_json), null, 2)
                        : '// No extra JSON properties attached to this event'}
                    </pre>
                  </div>
                </div>

                <div className="flex justify-end border-t border-slate-200 dark:border-white/10 px-5 py-3 bg-slate-50/50 dark:bg-white/[0.01]">
                  <button
                    type="button"
                    onClick={() => setInspectEventItem(null)}
                    className="px-4 py-1.5 rounded-lg border border-slate-200 dark:border-white/10 hover:bg-slate-100 dark:hover:bg-white/5 text-xs font-semibold transition"
                  >
                    Close
                  </button>
                </div>
              </div>
            </div>,
            document.body
          )}
        </div>
      )}
    </div>
  );
};
