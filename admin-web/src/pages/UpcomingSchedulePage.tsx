import React, { useEffect, useMemo, useState } from 'react';
import { useMutation, useQuery, useQueryClient } from '@tanstack/react-query';
import { adminApi, resolveMediaUrl } from '../lib/api';
import { formatRelativeTime, formatSmartDateTime } from '../lib/dateUtils';
import { extractErrorMessage } from '../lib/errorUtils';
import { useConfirm } from '../components/ConfirmModal';
import { CustomSelect } from '../components/CustomDropdown';
import { Tooltip } from '../components/CustomTooltip';
import { EmptyState } from '../components/EmptyState';
import { ErrorStateCard } from '../components/ErrorStateCard';
import {
  IconCalendar,
  IconCheckCircle,
  IconClock,
  IconDatabase,
  IconEditMinimal,
  IconExternalLink,
  IconGlobe,
  IconImageOff,
  IconLayoutGrid,
  IconPlay,
  IconPlus,
  IconRefresh,
  IconRocket,
  IconTable,
  IconTrash,
  IconTv,
  IconUpload,
} from '../components/MinimalistIcons';
import {
  AppButton,
  AppCard,
  AppPagination,
  AppSearchField,
  AppTabs,
} from '../components/ui';
import { ScheduleSlotModal, UpcomingAnimeModal } from '../components/UpcomingModals';
import type { UpcomingAnimeItem, WeeklyScheduleSlotItem } from '../types/admin';

interface UpcomingSchedulePageProps {
  currentUserRole?: string;
  onInspectAnime: (id: number) => void;
  onBulkImport: () => void;
  onToast: (msg: string, tone?: 'ok' | 'err') => void;
}

type MainTab = 'upcoming' | 'schedule';
type ScheduleViewMode = 'board' | 'agenda';
type TimezoneMode = 'local' | 'utc' | 'jst';

const READINESS_FILTERS = [
  { id: 'all', label: 'All Upcoming' },
  { id: 'confirmed_date', label: 'Confirmed Date' },
  { id: 'season_locked', label: 'Season Locked' },
  { id: 'tba', label: 'TBA / Production' },
  { id: 'custom', label: 'Custom Only' },
];

const FORMAT_FILTER_OPTIONS = [
  { value: 'ALL', label: 'All Formats' },
  { value: 'TV', label: 'TV Series' },
  { value: 'MOVIE', label: 'Movie' },
  { value: 'ONA', label: 'ONA' },
  { value: 'OVA', label: 'OVA' },
  { value: 'SPECIAL', label: 'Special' },
];

const SEASON_FILTER_OPTIONS = [
  { value: 'ALL', label: 'All Seasons' },
  { value: 'WINTER', label: 'Winter' },
  { value: 'SPRING', label: 'Spring' },
  { value: 'SUMMER', label: 'Summer' },
  { value: 'FALL', label: 'Fall' },
];

const SORT_OPTIONS = [
  { value: 'soonest', label: 'Soonest Premiere' },
  { value: 'popularity_desc', label: 'Most Popular' },
  { value: 'updated_desc', label: 'Recently Updated' },
  { value: 'title_asc', label: 'Title A–Z' },
];

const SOURCE_FILTER_OPTIONS = [
  { value: 'all', label: 'All Sources' },
  { value: 'anilist', label: 'AniList Synced' },
  { value: 'custom', label: 'Custom Overrides' },
];

function formatCountdown(unixSec: number): string {
  const diff = unixSec - Math.floor(Date.now() / 1000);
  if (diff <= 0) return 'Aired';
  const days = Math.floor(diff / 86400);
  const hours = Math.floor((diff % 86400) / 3600);
  const mins = Math.floor((diff % 3600) / 60);
  if (days > 0) return `In ${days}d ${hours}h`;
  if (hours > 0) return `In ${hours}h ${mins}m`;
  return `In ${Math.max(1, mins)}m`;
}

function formatTimeForTzOffset(unixSec: number, tzOffsetMin: number): string {
  const shifted = new Date((unixSec + tzOffsetMin * 60) * 1000);
  const h = String(shifted.getUTCHours()).padStart(2, '0');
  const m = String(shifted.getUTCMinutes()).padStart(2, '0');
  return `${h}:${m}`;
}

function formatPremiereCountdown(dateStr?: string | null): string | null {
  if (!dateStr) return null;
  const target = new Date(`${dateStr}T00:00:00Z`).getTime();
  if (Number.isNaN(target)) return null;
  const diffDays = Math.ceil((target - Date.now()) / 86400_000);
  if (diffDays < 0) return `${Math.abs(diffDays)}d ago`;
  if (diffDays === 0) return 'Premieres Today';
  if (diffDays === 1) return 'Tomorrow';
  return `In ${diffDays}d`;
}

export const UpcomingSchedulePage: React.FC<UpcomingSchedulePageProps> = ({
  currentUserRole,
  onInspectAnime,
  onBulkImport,
  onToast,
}) => {
  const qc = useQueryClient();
  const confirm = useConfirm();

  const canWrite =
    !currentUserRole ||
    currentUserRole === 'super_admin' ||
    currentUserRole === 'admin' ||
    currentUserRole === 'catalog_editor';
  const canDelete = currentUserRole === 'admin' || currentUserRole === 'super_admin';

  const [mainTab, setMainTab] = useState<MainTab>('upcoming');

  // ── Upcoming Tab State ────────────────────────────────────────────────────
  const [search, setSearch] = useState('');
  const [debouncedSearch, setDebouncedSearch] = useState('');
  const [readiness, setReadiness] = useState('all');
  const [formatFilter, setFormatFilter] = useState('ALL');
  const [seasonFilter, setSeasonFilter] = useState('ALL');
  const [sortBy, setSortBy] = useState('soonest');
  const [page, setPage] = useState(1);
  const [viewMode, setViewMode] = useState<'grid' | 'table'>(() => {
    const saved = localStorage.getItem('anitrack_upcoming_view_mode');
    return saved === 'table' ? 'table' : 'grid';
  });

  // ── Weekly Schedule Tab State ─────────────────────────────────────────────
  const [scheduleView, setScheduleView] = useState<ScheduleViewMode>('board');
  const [selectedDayIdx, setSelectedDayIdx] = useState(0);
  const [tzMode, setTzMode] = useState<TimezoneMode>('local');
  const [scheduleSearch, setScheduleSearch] = useState('');
  const [debouncedScheduleSearch, setDebouncedScheduleSearch] = useState('');
  const [scheduleFormat, setScheduleFormat] = useState('ALL');
  const [scheduleSource, setScheduleSource] = useState('all');
  const [dubbedOnly, setDubbedOnly] = useState(false);
  const [showSyncLogs, setShowSyncLogs] = useState(false);

  // ── Modals ────────────────────────────────────────────────────────────────
  const [animeModalOpen, setAnimeModalOpen] = useState(false);
  const [editingAnime, setEditingAnime] = useState<UpcomingAnimeItem | null>(null);
  const [slotModalOpen, setSlotModalOpen] = useState(false);
  const [editingSlot, setEditingSlot] = useState<WeeklyScheduleSlotItem | null>(null);
  const [slotPresetAnime, setSlotPresetAnime] = useState<{ id: number; title: string } | null>(
    null
  );

  useEffect(() => {
    const t = window.setTimeout(() => {
      setDebouncedSearch(search);
      setPage(1);
    }, 250);
    return () => window.clearTimeout(t);
  }, [search]);

  useEffect(() => {
    const t = window.setTimeout(() => {
      setDebouncedScheduleSearch(scheduleSearch);
    }, 220);
    return () => window.clearTimeout(t);
  }, [scheduleSearch]);

  const browserTzOffsetMin = useMemo(() => -new Date().getTimezoneOffset(), []);
  const effectiveTzOffsetMin = useMemo(() => {
    if (tzMode === 'utc') return 0;
    if (tzMode === 'jst') return 540;
    return browserTzOffsetMin;
  }, [tzMode, browserTzOffsetMin]);

  const tzLabel = useMemo(() => {
    if (tzMode === 'utc') return 'UTC';
    if (tzMode === 'jst') return 'JST (UTC+9)';
    const sign = browserTzOffsetMin >= 0 ? '+' : '-';
    const absMin = Math.abs(browserTzOffsetMin);
    const hrs = Math.floor(absMin / 60);
    const mins = absMin % 60;
    return `Local (UTC${sign}${hrs}${mins ? `:${String(mins).padStart(2, '0')}` : ''})`;
  }, [tzMode, browserTzOffsetMin]);

  // ── Queries ───────────────────────────────────────────────────────────────
  const {
    data: upcomingData,
    isLoading: upcomingLoading,
    isError: upcomingError,
    error: upcomingErrObj,
    refetch: refetchUpcoming,
  } = useQuery({
    queryKey: [
      'admin-upcoming',
      debouncedSearch,
      readiness,
      formatFilter,
      seasonFilter,
      sortBy,
      page,
    ],
    queryFn: () =>
      adminApi.listUpcomingAnime({
        q: debouncedSearch || undefined,
        readiness,
        format: formatFilter !== 'ALL' ? formatFilter : undefined,
        season: seasonFilter !== 'ALL' ? seasonFilter : undefined,
        sort_by: sortBy,
        page,
        per_page: 24,
      }),
  });

  const {
    data: weeklyData,
    isLoading: weeklyLoading,
    isError: weeklyError,
    error: weeklyErrObj,
    refetch: refetchWeekly,
  } = useQuery({
    queryKey: [
      'admin-weekly-schedule',
      effectiveTzOffsetMin,
      debouncedScheduleSearch,
      scheduleFormat,
      dubbedOnly,
      scheduleSource,
    ],
    queryFn: () =>
      adminApi.getWeeklySchedule({
        tz_offset_min: effectiveTzOffsetMin,
        q: debouncedScheduleSearch || undefined,
        format: scheduleFormat !== 'ALL' ? scheduleFormat : undefined,
        dubbed_only: dubbedOnly,
        source_filter: scheduleSource,
      }),
  });

  const { data: syncStatusData } = useQuery({
    queryKey: ['admin-upcoming-sync-status'],
    queryFn: () => adminApi.getUpcomingSyncStatus(8),
  });

  // ── Mutations ─────────────────────────────────────────────────────────────
  const syncMutation = useMutation({
    mutationFn: (force: boolean) => adminApi.triggerUpcomingSync(force),
    onSuccess: (res) => {
      qc.invalidateQueries({ queryKey: ['admin-upcoming'] });
      qc.invalidateQueries({ queryKey: ['admin-weekly-schedule'] });
      qc.invalidateQueries({ queryKey: ['admin-upcoming-sync-status'] });
      qc.invalidateQueries({ queryKey: ['admin-catalog'] });
      if (res.skipped) {
        onToast(res.reason || 'Daily one-time sync already ran today.', 'ok');
      } else if (res.status === 'SUCCESS') {
        onToast(
          `Synced ${res.upcoming_synced} upcoming titles & ${res.schedule_synced} weekly slots.`,
          'ok'
        );
      } else {
        onToast(res.reason || 'Sync completed with errors.', 'err');
      }
    },
    onError: (err: unknown) => {
      onToast(extractErrorMessage(err, 'Failed to sync upcoming & weekly schedule'), 'err');
    },
  });

  const promoteMutation = useMutation({
    mutationFn: (id: number) => adminApi.updateAnime(id, { status: 'RELEASING' }),
    onSuccess: (updated) => {
      qc.invalidateQueries({ queryKey: ['admin-upcoming'] });
      qc.invalidateQueries({ queryKey: ['admin-weekly-schedule'] });
      qc.invalidateQueries({ queryKey: ['admin-catalog'] });
      onToast(
        `Promoted "${updated.title_english || updated.title_romaji}" to Releasing.`,
        'ok'
      );
    },
    onError: (err: unknown) => {
      onToast(extractErrorMessage(err, 'Failed to promote anime status'), 'err');
    },
  });

  const deleteAnimeMutation = useMutation({
    mutationFn: (id: number) => adminApi.deleteAnime(id),
    onSuccess: () => {
      qc.invalidateQueries({ queryKey: ['admin-upcoming'] });
      qc.invalidateQueries({ queryKey: ['admin-weekly-schedule'] });
      qc.invalidateQueries({ queryKey: ['admin-catalog'] });
      onToast('Moved upcoming anime to Trash.', 'ok');
    },
    onError: (err: unknown) => {
      onToast(extractErrorMessage(err, 'Failed to delete anime'), 'err');
    },
  });

  const deleteSlotMutation = useMutation({
    mutationFn: (slotId: number) => adminApi.deleteScheduleSlot(slotId),
    onSuccess: () => {
      qc.invalidateQueries({ queryKey: ['admin-weekly-schedule'] });
      qc.invalidateQueries({ queryKey: ['admin-upcoming'] });
      onToast('Removed airing slot from weekly schedule.', 'ok');
    },
    onError: (err: unknown) => {
      onToast(extractErrorMessage(err, 'Failed to remove schedule slot'), 'err');
    },
  });

  const cacheMeta = weeklyData?.cache_meta ?? syncStatusData?.cache_meta;
  const syncedToday = Boolean(cacheMeta?.synced_today);
  const kpis = upcomingData?.kpis;

  const handleSyncClick = async () => {
    if (syncedToday) {
      const ok = await confirm({
        title: 'Daily Sync Already Completed',
        message:
          'The daily one-time sync has already succeeded today. Do you want to force an immediate refresh from AniList and rebuild the 24h cache?',
        confirmLabel: 'Force Sync Now',
        cancelLabel: 'Keep Cache',
        variant: 'warning',
      });
      if (!ok) return;
      syncMutation.mutate(true);
    } else {
      syncMutation.mutate(false);
    }
  };

  const handlePromote = async (item: UpcomingAnimeItem) => {
    const ok = await confirm({
      title: 'Promote to Currently Releasing',
      message: `Move "${item.title_english || item.title_romaji}" from Upcoming to Currently Releasing?`,
      confirmLabel: 'Promote to Releasing',
      variant: 'default',
    });
    if (ok) promoteMutation.mutate(item.id);
  };

  const handleDeleteUpcoming = async (item: UpcomingAnimeItem) => {
    const ok = await confirm({
      title: 'Move to Trash',
      message: `Soft-delete "${item.title_english || item.title_romaji}"? You can restore it later from Catalog Trash.`,
      confirmLabel: 'Move to Trash',
      variant: 'danger',
    });
    if (ok) deleteAnimeMutation.mutate(item.id);
  };

  const handleDeleteSlot = async (slot: WeeklyScheduleSlotItem) => {
    const ok = await confirm({
      title: 'Remove Schedule Slot',
      message: `Remove Episode ${slot.episode} of "${slot.title_english || slot.title_romaji}" from the weekly schedule cache?`,
      confirmLabel: 'Remove Slot',
      variant: 'danger',
    });
    if (ok) deleteSlotMutation.mutate(slot.id);
  };

  const handleToggleUpcomingView = (mode: 'grid' | 'table') => {
    setViewMode(mode);
    localStorage.setItem('anitrack_upcoming_view_mode', mode);
  };

  const activeDayBucket = useMemo(() => {
    if (!weeklyData?.days?.length) return null;
    return weeklyData.days[selectedDayIdx] ?? weeklyData.days[0];
  }, [weeklyData, selectedDayIdx]);

  return (
    <div className="space-y-4">
      {/* Header & Primary Controls */}
      <div className="flex flex-col lg:flex-row lg:items-center lg:justify-between gap-3">
        <div>
          <div className="flex items-center gap-2.5 flex-wrap">
            <h1 className="text-lg sm:text-xl font-bold tracking-tight text-slate-900 dark:text-white">
              Upcoming Anime & Weekly Schedule
            </h1>
            <button
              type="button"
              onClick={() => setShowSyncLogs((prev) => !prev)}
              className={`inline-flex items-center gap-1.5 rounded-full border px-2.5 py-0.5 text-[11px] font-semibold transition cursor-pointer ${
                syncedToday
                  ? 'border-emerald-500/30 bg-emerald-500/10 text-emerald-700 dark:text-emerald-300'
                  : 'border-amber-500/30 bg-amber-500/10 text-amber-700 dark:text-amber-300'
              }`}
              title="Click to inspect cache & daily sync history"
            >
              <span
                className={`h-1.5 w-1.5 rounded-full ${
                  syncedToday ? 'bg-emerald-500' : 'bg-amber-500'
                }`}
              />
              <span>{syncedToday ? 'Synced Today (24h Cache)' : 'Pending Daily Sync'}</span>
            </button>
          </div>
          <p className="text-xs text-slate-500 dark:text-slate-400 mt-0.5">
            Curate pre-release titles, edit premiere dates, and orchestrate the 7-day cached airing
            schedule with daily one-time AniList synchronization.
          </p>
        </div>

        <div className="flex flex-wrap items-center gap-2">
          <AppButton
            variant="secondary"
            size="sm"
            isLoading={syncMutation.isPending}
            leftIcon={<IconRefresh className="h-3.5 w-3.5" />}
            onClick={handleSyncClick}
          >
            {syncedToday ? 'Force Sync' : 'Run Daily Sync'}
          </AppButton>
          {canWrite && (
            <>
              <AppButton
                variant="secondary"
                size="sm"
                leftIcon={<IconUpload className="h-3.5 w-3.5" />}
                onClick={onBulkImport}
              >
                Import AniList
              </AppButton>
              <AppButton
                variant="primary"
                size="sm"
                leftIcon={<IconPlus className="h-3.5 w-3.5" />}
                onClick={() => {
                  setEditingAnime(null);
                  setAnimeModalOpen(true);
                }}
              >
                Add Upcoming Anime
              </AppButton>
            </>
          )}
        </div>
      </div>

      {/* Expandable Daily Sync & Two-Tier Cache Telemetry Panel */}
      {showSyncLogs && cacheMeta && (
        <AppCard tier="secondary" padding="md" className="space-y-3">
          <div className="flex flex-col sm:flex-row sm:items-center sm:justify-between gap-2">
            <div className="flex items-center gap-2">
              <IconDatabase className="h-4 w-4 text-orange-500" />
              <span className="text-xs font-bold text-slate-900 dark:text-white">
                Two-Tier Cache & Daily One-Time Sync Telemetry
              </span>
            </div>
            <div className="flex flex-wrap items-center gap-3 text-[11px] text-slate-500 dark:text-slate-400">
              <span>
                Source:{' '}
                <strong className="text-slate-700 dark:text-slate-200 font-mono">
                  {cacheMeta.cache_source}
                </strong>
              </span>
              <span>
                TTL:{' '}
                <strong className="text-slate-700 dark:text-slate-200 font-mono">
                  {Math.round(cacheMeta.ttl_seconds / 3600)}h
                </strong>
              </span>
              <span>
                Last Sync:{' '}
                <strong className="text-slate-700 dark:text-slate-200">
                  {cacheMeta.last_daily_sync_at
                    ? formatRelativeTime(cacheMeta.last_daily_sync_at)
                    : 'Never'}
                </strong>
              </span>
              <span>
                Next Auto:{' '}
                <strong className="text-slate-700 dark:text-slate-200">
                  {cacheMeta.next_scheduled_sync_at
                    ? formatSmartDateTime(cacheMeta.next_scheduled_sync_at)
                    : `${String(cacheMeta.sync_hour_utc).padStart(2, '0')}:00 UTC`}
                </strong>
              </span>
            </div>
          </div>

          {syncStatusData?.recent_logs && syncStatusData.recent_logs.length > 0 && (
            <div className="overflow-x-auto rounded-lg border border-slate-200/70 dark:border-white/[0.06]">
              <table className="w-full text-left text-[11px]">
                <thead className="bg-slate-100/70 dark:bg-white/[0.03] text-slate-500 dark:text-slate-400 uppercase">
                  <tr>
                    <th className="px-3 py-1.5 font-semibold">Status</th>
                    <th className="px-3 py-1.5 font-semibold">Started</th>
                    <th className="px-3 py-1.5 font-semibold">Items Synced</th>
                    <th className="px-3 py-1.5 font-semibold">Notes</th>
                  </tr>
                </thead>
                <tbody className="divide-y divide-slate-200/60 dark:divide-white/[0.05]">
                  {syncStatusData.recent_logs.slice(0, 5).map((log) => (
                    <tr key={log.id} className="text-slate-700 dark:text-slate-300">
                      <td className="px-3 py-1.5">
                        <span
                          className={`inline-flex items-center gap-1 rounded-full px-2 py-0.5 text-[10px] font-semibold ${
                            log.status === 'SUCCESS'
                              ? 'bg-emerald-500/10 text-emerald-600 dark:text-emerald-300'
                              : 'bg-rose-500/10 text-rose-600 dark:text-rose-300'
                          }`}
                        >
                          {log.status}
                        </span>
                      </td>
                      <td className="px-3 py-1.5 font-mono">
                        {formatSmartDateTime(log.started_at)}
                      </td>
                      <td className="px-3 py-1.5 font-mono">{log.items_synced}</td>
                      <td className="px-3 py-1.5 text-slate-500 truncate max-w-xs">
                        {log.error_msg || 'Completed'}
                      </td>
                    </tr>
                  ))}
                </tbody>
              </table>
            </div>
          )}
        </AppCard>
      )}

      {/* KPI Summary Strip */}
      <div className="grid grid-cols-2 sm:grid-cols-3 lg:grid-cols-5 gap-3">
        <AppCard tier="secondary" padding="sm">
          <div className="flex items-center justify-between text-[11px] text-slate-500 dark:text-slate-400">
            <span>Total Upcoming</span>
            <IconRocket className="h-3.5 w-3.5 text-orange-500" />
          </div>
          <p className="mt-1 text-xl font-bold font-mono text-slate-900 dark:text-white">
            {kpis?.total_upcoming ?? '—'}
          </p>
        </AppCard>
        <AppCard tier="secondary" padding="sm">
          <div className="flex items-center justify-between text-[11px] text-slate-500 dark:text-slate-400">
            <span>Confirmed Date</span>
            <IconCalendar className="h-3.5 w-3.5 text-emerald-500" />
          </div>
          <p className="mt-1 text-xl font-bold font-mono text-slate-900 dark:text-white">
            {kpis?.confirmed_date ?? '—'}
          </p>
        </AppCard>
        <AppCard tier="secondary" padding="sm">
          <div className="flex items-center justify-between text-[11px] text-slate-500 dark:text-slate-400">
            <span>Season Locked</span>
            <IconClock className="h-3.5 w-3.5 text-sky-500" />
          </div>
          <p className="mt-1 text-xl font-bold font-mono text-slate-900 dark:text-white">
            {kpis?.season_locked ?? '—'}
          </p>
        </AppCard>
        <AppCard tier="secondary" padding="sm">
          <div className="flex items-center justify-between text-[11px] text-slate-500 dark:text-slate-400">
            <span>7-Day Airing Slots</span>
            <IconTv className="h-3.5 w-3.5 text-indigo-500" />
          </div>
          <p className="mt-1 text-xl font-bold font-mono text-slate-900 dark:text-white">
            {weeklyData?.total_slots ?? kpis?.weekly_schedule_count ?? '—'}
          </p>
        </AppCard>
        <AppCard tier="secondary" padding="sm" className="col-span-2 sm:col-span-1">
          <div className="flex items-center justify-between text-[11px] text-slate-500 dark:text-slate-400">
            <span>Custom Entries</span>
            <IconCheckCircle className="h-3.5 w-3.5 text-amber-500" />
          </div>
          <p className="mt-1 text-xl font-bold font-mono text-slate-900 dark:text-white">
            {kpis?.custom_count ?? '—'}
          </p>
        </AppCard>
      </div>

      {/* Main Module Tabs */}
      <div className="flex flex-col sm:flex-row sm:items-center sm:justify-between gap-2">
        <AppTabs
          size="md"
          value={mainTab}
          onChange={setMainTab}
          items={[
            {
              id: 'upcoming',
              label: 'Upcoming Anime',
              icon: <IconRocket className="h-3.5 w-3.5" />,
              badge: upcomingData?.total,
            },
            {
              id: 'schedule',
              label: 'Weekly Airing Schedule',
              icon: <IconCalendar className="h-3.5 w-3.5" />,
              badge: weeklyData?.total_slots,
            },
          ]}
        />

        {mainTab === 'schedule' && canWrite && (
          <AppButton
            variant="secondary"
            size="sm"
            leftIcon={<IconPlus className="h-3.5 w-3.5" />}
            onClick={() => {
              setEditingSlot(null);
              setSlotPresetAnime(null);
              setSlotModalOpen(true);
            }}
          >
            Schedule Anime Slot
          </AppButton>
        )}
      </div>

      {/* ═══════════════════════════════════════════════════════════════════════ */}
      {/* TAB 1: UPCOMING ANIME                                                  */}
      {/* ═══════════════════════════════════════════════════════════════════════ */}
      {mainTab === 'upcoming' && (
        <div className="space-y-4">
          {/* Filter & View Bar */}
          <AppCard tier="primary" padding="sm" className="space-y-3">
            <div className="flex flex-wrap items-center justify-between gap-2">
              <div className="flex flex-wrap items-center gap-1.5">
                {READINESS_FILTERS.map((f) => {
                  const active = readiness === f.id;
                  return (
                    <button
                      key={f.id}
                      type="button"
                      onClick={() => {
                        setReadiness(f.id);
                        setPage(1);
                      }}
                      className={`rounded-lg px-2.5 py-1 text-xs font-medium transition cursor-pointer ${
                        active
                          ? 'bg-orange-600 text-white font-semibold'
                          : 'bg-slate-100/80 dark:bg-white/[0.04] text-slate-600 dark:text-slate-300 hover:bg-slate-200/70 dark:hover:bg-white/[0.08]'
                      }`}
                    >
                      {f.label}
                    </button>
                  );
                })}
              </div>

              <div className="flex items-center gap-1.5">
                <button
                  type="button"
                  onClick={() => handleToggleUpcomingView('grid')}
                  title="Card Grid View"
                  className={`app-control-sm w-8 inline-flex items-center justify-center rounded-[10px] border transition cursor-pointer ${
                    viewMode === 'grid'
                      ? 'border-orange-500/40 bg-orange-500/10 text-orange-600 dark:text-orange-400'
                      : 'border-slate-200/80 dark:border-white/10 text-slate-400 hover:text-slate-700 dark:hover:text-white'
                  }`}
                >
                  <IconLayoutGrid className="h-4 w-4" />
                </button>
                <button
                  type="button"
                  onClick={() => handleToggleUpcomingView('table')}
                  title="Compact Table View"
                  className={`app-control-sm w-8 inline-flex items-center justify-center rounded-[10px] border transition cursor-pointer ${
                    viewMode === 'table'
                      ? 'border-orange-500/40 bg-orange-500/10 text-orange-600 dark:text-orange-400'
                      : 'border-slate-200/80 dark:border-white/10 text-slate-400 hover:text-slate-700 dark:hover:text-white'
                  }`}
                >
                  <IconTable className="h-4 w-4" />
                </button>
              </div>
            </div>

            <div className="grid grid-cols-1 sm:grid-cols-2 lg:grid-cols-4 gap-2">
              <AppSearchField
                value={search}
                onChange={(e) => setSearch(e.target.value)}
                onClear={() => setSearch('')}
                placeholder="Search upcoming titles..."
              />
              <CustomSelect
                value={formatFilter}
                onChange={(v) => {
                  setFormatFilter(v);
                  setPage(1);
                }}
                options={FORMAT_FILTER_OPTIONS}
                className="w-full"
              />
              <CustomSelect
                value={seasonFilter}
                onChange={(v) => {
                  setSeasonFilter(v);
                  setPage(1);
                }}
                options={SEASON_FILTER_OPTIONS}
                className="w-full"
              />
              <CustomSelect
                value={sortBy}
                onChange={(v) => {
                  setSortBy(v);
                  setPage(1);
                }}
                options={SORT_OPTIONS}
                className="w-full"
              />
            </div>
          </AppCard>

          {/* Content */}
          {upcomingError ? (
            <ErrorStateCard
              title="Failed to Load Upcoming Anime"
              message={extractErrorMessage(upcomingErrObj, 'Could not fetch upcoming catalog')}
              onRetry={() => refetchUpcoming()}
            />
          ) : upcomingLoading ? (
            <div className="grid grid-cols-1 md:grid-cols-2 xl:grid-cols-3 gap-3">
              {Array.from({ length: 6 }).map((_, idx) => (
                <div
                  key={idx}
                  className="h-44 rounded-2xl border border-slate-200/70 dark:border-white/[0.06] bg-slate-100/60 dark:bg-white/[0.03] animate-pulse"
                />
              ))}
            </div>
          ) : !upcomingData || upcomingData.items.length === 0 ? (
            <EmptyState
              title="No Upcoming Anime Found"
              description="Adjust your readiness or season filters, run the daily AniList sync, or add a custom upcoming title."
              action={
                canWrite
                  ? {
                      label: 'Add Upcoming Anime',
                      icon: IconPlus,
                      onClick: () => {
                        setEditingAnime(null);
                        setAnimeModalOpen(true);
                      },
                    }
                  : undefined
              }
            />
          ) : viewMode === 'grid' ? (
            <div className="grid grid-cols-1 md:grid-cols-2 xl:grid-cols-3 gap-3">
              {upcomingData.items.map((item) => {
                const cover = resolveMediaUrl(item.cover_image_large || item.cover_image_medium);
                const countdown = formatPremiereCountdown(item.start_date);
                const displayTitle = item.title_english || item.title_romaji;
                return (
                  <AppCard
                    key={item.id}
                    tier="primary"
                    padding="sm"
                    className="flex flex-col justify-between gap-3 hover:border-orange-500/40 transition-colors"
                  >
                    <div className="flex gap-3">
                      <div className="w-20 h-28 rounded-xl overflow-hidden bg-slate-200/70 dark:bg-white/[0.05] border border-slate-200/80 dark:border-white/10 shrink-0 flex items-center justify-center">
                        {cover ? (
                          <img
                            src={cover}
                            alt={displayTitle}
                            loading="lazy"
                            className="w-full h-full object-cover"
                          />
                        ) : (
                          <IconImageOff className="h-5 w-5 text-slate-400" />
                        )}
                      </div>

                      <div className="min-w-0 flex-1 space-y-1.5">
                        <div className="flex items-start justify-between gap-1.5">
                          <div className="min-w-0">
                            <h3 className="text-sm font-bold text-slate-900 dark:text-white truncate">
                              {displayTitle}
                            </h3>
                            {item.title_english && item.title_romaji !== item.title_english && (
                              <p className="text-[11px] text-slate-500 dark:text-slate-400 truncate">
                                {item.title_romaji}
                              </p>
                            )}
                          </div>
                          <span
                            className={`shrink-0 rounded-full px-2 py-0.5 text-[10px] font-semibold border ${
                              item.is_custom
                                ? 'border-amber-500/30 bg-amber-500/10 text-amber-700 dark:text-amber-300'
                                : 'border-indigo-500/30 bg-indigo-500/10 text-indigo-700 dark:text-indigo-300'
                            }`}
                          >
                            {item.is_custom ? 'Custom' : 'AniList'}
                          </span>
                        </div>

                        <div className="flex flex-wrap items-center gap-1.5 text-[11px]">
                          <span className="rounded-md bg-orange-500/10 text-orange-600 dark:text-orange-400 border border-orange-500/20 px-1.5 py-0.5 font-semibold">
                            {item.release_tag || 'Upcoming'}
                          </span>
                          {countdown && (
                            <span className="rounded-md bg-emerald-500/10 text-emerald-600 dark:text-emerald-300 border border-emerald-500/20 px-1.5 py-0.5 font-mono">
                              {countdown}
                            </span>
                          )}
                          <span className="rounded-md bg-slate-100 dark:bg-white/[0.06] text-slate-600 dark:text-slate-300 px-1.5 py-0.5 font-mono">
                            {item.format || 'TV'}
                            {item.episodes ? ` • ${item.episodes} ep` : ''}
                          </span>
                        </div>

                        <div className="text-[11px] text-slate-500 dark:text-slate-400 space-y-0.5">
                          {item.start_date && (
                            <p className="font-mono">Premiere: {item.start_date}</p>
                          )}
                          {(item.broadcast_day || item.broadcast_time || item.next_airing_episode) && (
                            <p className="font-mono truncate">
                              {item.broadcast_day ? `${item.broadcast_day} ` : ''}
                              {item.broadcast_time ? `${item.broadcast_time} ` : ''}
                              {item.next_airing_episode
                                ? `• EP ${item.next_airing_episode}`
                                : ''}
                            </p>
                          )}
                          {item.studios.length > 0 && (
                            <p className="truncate">Studio: {item.studios.join(', ')}</p>
                          )}
                        </div>

                        {item.genres.length > 0 && (
                          <div className="flex flex-wrap gap-1 pt-0.5">
                            {item.genres.slice(0, 3).map((g) => (
                              <span
                                key={g}
                                className="rounded bg-slate-100/80 dark:bg-white/[0.04] px-1.5 py-0.5 text-[10px] text-slate-600 dark:text-slate-300"
                              >
                                {g}
                              </span>
                            ))}
                          </div>
                        )}
                      </div>
                    </div>

                    <div className="pt-2 border-t border-slate-200/70 dark:border-white/[0.06] flex items-center justify-between gap-1.5">
                      <div className="flex items-center gap-1">
                        {canWrite && (
                          <>
                            <AppButton
                              variant="secondary"
                              size="sm"
                              leftIcon={<IconEditMinimal className="h-3.5 w-3.5" />}
                              onClick={() => {
                                setEditingAnime(item);
                                setAnimeModalOpen(true);
                              }}
                            >
                              Edit
                            </AppButton>
                            <Tooltip content="Add or edit weekly airing schedule slot">
                              <AppButton
                                variant="ghost"
                                size="sm"
                                leftIcon={<IconCalendar className="h-3.5 w-3.5" />}
                                onClick={() => {
                                  setEditingSlot(null);
                                  setSlotPresetAnime({ id: item.id, title: displayTitle });
                                  setSlotModalOpen(true);
                                }}
                              >
                                Schedule
                              </AppButton>
                            </Tooltip>
                          </>
                        )}
                      </div>

                      <div className="flex items-center gap-1">
                        {canWrite && (
                          <Tooltip content="Promote status to Currently Releasing">
                            <AppButton
                              variant="icon"
                              size="sm"
                              onClick={() => handlePromote(item)}
                              aria-label="Promote to Releasing"
                            >
                              <IconPlay className="h-3.5 w-3.5 text-emerald-500" />
                            </AppButton>
                          </Tooltip>
                        )}
                        <Tooltip content="Open full Anime Inspector Drawer">
                          <AppButton
                            variant="icon"
                            size="sm"
                            onClick={() => onInspectAnime(item.id)}
                            aria-label="Inspect Anime"
                          >
                            <IconExternalLink className="h-3.5 w-3.5" />
                          </AppButton>
                        </Tooltip>
                        {canDelete && (
                          <Tooltip content="Move to Trash">
                            <AppButton
                              variant="icon"
                              size="sm"
                              onClick={() => handleDeleteUpcoming(item)}
                              aria-label="Delete Anime"
                            >
                              <IconTrash className="h-3.5 w-3.5 text-rose-500" />
                            </AppButton>
                          </Tooltip>
                        )}
                      </div>
                    </div>
                  </AppCard>
                );
              })}
            </div>
          ) : (
            <AppCard tier="primary" padding="none" className="overflow-hidden">
              <div className="overflow-x-auto">
                <table className="w-full text-left text-xs">
                  <thead className="border-b border-slate-200/80 dark:border-white/[0.08] bg-slate-50/80 dark:bg-white/[0.02] text-[11px] uppercase text-slate-500 dark:text-slate-400">
                    <tr>
                      <th className="px-4 py-2.5 font-semibold">Anime</th>
                      <th className="px-3 py-2.5 font-semibold">Format</th>
                      <th className="px-3 py-2.5 font-semibold">Release Window</th>
                      <th className="px-3 py-2.5 font-semibold">Broadcast</th>
                      <th className="px-3 py-2.5 font-semibold">Source</th>
                      <th className="px-4 py-2.5 font-semibold text-right">Actions</th>
                    </tr>
                  </thead>
                  <tbody className="divide-y divide-slate-200/60 dark:divide-white/[0.05]">
                    {upcomingData.items.map((item) => {
                      const cover = resolveMediaUrl(item.cover_image_large || item.cover_image_medium);
                      const displayTitle = item.title_english || item.title_romaji;
                      return (
                        <tr
                          key={item.id}
                          className="hover:bg-slate-50/70 dark:hover:bg-white/[0.02] transition-colors"
                        >
                          <td className="px-4 py-2.5">
                            <div className="flex items-center gap-2.5">
                              <div className="w-9 h-12 rounded-lg overflow-hidden bg-slate-200/70 dark:bg-white/[0.05] shrink-0 flex items-center justify-center">
                                {cover ? (
                                  <img
                                    src={cover}
                                    alt={displayTitle}
                                    className="w-full h-full object-cover"
                                  />
                                ) : (
                                  <IconImageOff className="h-3.5 w-3.5 text-slate-400" />
                                )}
                              </div>
                              <div className="min-w-0 max-w-xs">
                                <p className="font-semibold text-slate-900 dark:text-white truncate">
                                  {displayTitle}
                                </p>
                                <p className="text-[11px] text-slate-500 dark:text-slate-400 truncate">
                                  {item.studios.join(', ') || item.genres.slice(0, 3).join(', ')}
                                </p>
                              </div>
                            </div>
                          </td>
                          <td className="px-3 py-2.5 font-mono text-slate-600 dark:text-slate-300">
                            {item.format || 'TV'}
                            {item.episodes ? ` (${item.episodes} ep)` : ''}
                          </td>
                          <td className="px-3 py-2.5">
                            <div className="flex flex-col gap-0.5">
                              <span className="font-semibold text-orange-600 dark:text-orange-400">
                                {item.release_tag || 'Upcoming'}
                              </span>
                              {item.start_date && (
                                <span className="text-[11px] font-mono text-slate-500">
                                  {item.start_date}
                                </span>
                              )}
                            </div>
                          </td>
                          <td className="px-3 py-2.5 font-mono text-[11px] text-slate-600 dark:text-slate-300">
                            {item.broadcast_day || item.broadcast_time
                              ? `${item.broadcast_day || ''} ${item.broadcast_time || ''}`.trim()
                              : '—'}
                          </td>
                          <td className="px-3 py-2.5">
                            <span
                              className={`rounded-full px-2 py-0.5 text-[10px] font-semibold ${
                                item.is_custom
                                  ? 'bg-amber-500/10 text-amber-700 dark:text-amber-300'
                                  : 'bg-indigo-500/10 text-indigo-700 dark:text-indigo-300'
                              }`}
                            >
                              {item.is_custom ? 'Custom' : 'AniList'}
                            </span>
                          </td>
                          <td className="px-4 py-2.5">
                            <div className="flex items-center justify-end gap-1">
                              {canWrite && (
                                <>
                                  <AppButton
                                    variant="icon"
                                    size="sm"
                                    onClick={() => {
                                      setEditingAnime(item);
                                      setAnimeModalOpen(true);
                                    }}
                                    aria-label="Edit"
                                  >
                                    <IconEditMinimal className="h-3.5 w-3.5" />
                                  </AppButton>
                                  <AppButton
                                    variant="icon"
                                    size="sm"
                                    onClick={() => handlePromote(item)}
                                    aria-label="Promote to Releasing"
                                  >
                                    <IconPlay className="h-3.5 w-3.5 text-emerald-500" />
                                  </AppButton>
                                </>
                              )}
                              <AppButton
                                variant="icon"
                                size="sm"
                                onClick={() => onInspectAnime(item.id)}
                                aria-label="Inspect"
                              >
                                <IconExternalLink className="h-3.5 w-3.5" />
                              </AppButton>
                              {canDelete && (
                                <AppButton
                                  variant="icon"
                                  size="sm"
                                  onClick={() => handleDeleteUpcoming(item)}
                                  aria-label="Delete"
                                >
                                  <IconTrash className="h-3.5 w-3.5 text-rose-500" />
                                </AppButton>
                              )}
                            </div>
                          </td>
                        </tr>
                      );
                    })}
                  </tbody>
                </table>
              </div>
            </AppCard>
          )}

          {upcomingData && upcomingData.total_pages > 1 && (
            <div className="flex justify-center pt-1">
              <AppPagination
                page={page}
                totalPages={upcomingData.total_pages}
                onPageChange={setPage}
              />
            </div>
          )}
        </div>
      )}

      {/* ═══════════════════════════════════════════════════════════════════════ */}
      {/* TAB 2: WEEKLY AIRING SCHEDULE                                          */}
      {/* ═══════════════════════════════════════════════════════════════════════ */}
      {mainTab === 'schedule' && (
        <div className="space-y-4">
          {/* Schedule Controls & Cache Meta */}
          <AppCard tier="primary" padding="sm" className="space-y-3">
            <div className="flex flex-wrap items-center justify-between gap-2">
              <div className="flex flex-wrap items-center gap-2">
                {/* View Toggle: 7-Day Board vs Day Agenda */}
                <div className="inline-flex rounded-[10px] border border-slate-200/80 dark:border-white/10 bg-slate-100/70 dark:bg-white/[0.03] p-0.5">
                  <button
                    type="button"
                    onClick={() => setScheduleView('board')}
                    className={`rounded-lg px-2.5 py-1 text-xs font-medium transition cursor-pointer ${
                      scheduleView === 'board'
                        ? 'bg-orange-600 text-white font-semibold'
                        : 'text-slate-600 dark:text-slate-300'
                    }`}
                  >
                    7-Day Board
                  </button>
                  <button
                    type="button"
                    onClick={() => setScheduleView('agenda')}
                    className={`rounded-lg px-2.5 py-1 text-xs font-medium transition cursor-pointer ${
                      scheduleView === 'agenda'
                        ? 'bg-orange-600 text-white font-semibold'
                        : 'text-slate-600 dark:text-slate-300'
                    }`}
                  >
                    Day Agenda
                  </button>
                </div>

                {/* Timezone Selector */}
                <div className="inline-flex items-center gap-1 rounded-[10px] border border-slate-200/80 dark:border-white/10 bg-slate-100/70 dark:bg-white/[0.03] p-0.5">
                  <span className="pl-2 pr-1 text-[11px] text-slate-400 inline-flex items-center gap-1">
                    <IconGlobe className="h-3 w-3" />
                  </span>
                  {(['local', 'utc', 'jst'] as TimezoneMode[]).map((tz) => (
                    <button
                      key={tz}
                      type="button"
                      onClick={() => setTzMode(tz)}
                      className={`rounded-lg px-2 py-1 text-[11px] font-semibold uppercase transition cursor-pointer ${
                        tzMode === tz
                          ? 'bg-slate-900 dark:bg-white text-white dark:text-slate-900'
                          : 'text-slate-500 dark:text-slate-400 hover:text-slate-800 dark:hover:text-white'
                      }`}
                    >
                      {tz}
                    </button>
                  ))}
                </div>

                <span className="text-[11px] font-mono text-slate-500 dark:text-slate-400">
                  Showing {tzLabel}
                </span>
              </div>

              <div className="flex flex-wrap items-center gap-2 text-[11px]">
                {cacheMeta && (
                  <span className="inline-flex items-center gap-1.5 rounded-lg border border-slate-200/80 dark:border-white/10 bg-slate-50 dark:bg-white/[0.03] px-2.5 py-1 text-slate-600 dark:text-slate-300">
                    <IconDatabase className="h-3 w-3 text-emerald-500" />
                    <span>
                      {cacheMeta.cache_source === 'redis_or_memory'
                        ? 'L1 Cached (24h)'
                        : 'L2 DB Snapshot'}
                    </span>
                    {cacheMeta.last_daily_sync_at && (
                      <span className="text-slate-400">
                        • Synced {formatRelativeTime(cacheMeta.last_daily_sync_at)}
                      </span>
                    )}
                  </span>
                )}
              </div>
            </div>

            <div className="grid grid-cols-1 sm:grid-cols-2 lg:grid-cols-4 gap-2">
              <AppSearchField
                value={scheduleSearch}
                onChange={(e) => setScheduleSearch(e.target.value)}
                onClear={() => setScheduleSearch('')}
                placeholder="Filter weekly schedule..."
              />
              <CustomSelect
                value={scheduleFormat}
                onChange={setScheduleFormat}
                options={FORMAT_FILTER_OPTIONS}
                className="w-full"
              />
              <CustomSelect
                value={scheduleSource}
                onChange={setScheduleSource}
                options={SOURCE_FILTER_OPTIONS}
                className="w-full"
              />
              <label className="app-control-sm flex items-center justify-between rounded-[10px] border border-slate-200/90 dark:border-white/10 bg-slate-50/90 dark:bg-white/[0.03] px-3 text-xs text-slate-700 dark:text-slate-200 cursor-pointer select-none">
                <span>Dubbed Audio Only</span>
                <input
                  type="checkbox"
                  checked={dubbedOnly}
                  onChange={(e) => setDubbedOnly(e.target.checked)}
                  className="rounded border-slate-300 dark:border-white/20 text-orange-600 focus:ring-orange-500"
                />
              </label>
            </div>
          </AppCard>

          {weeklyError ? (
            <ErrorStateCard
              title="Failed to Load Weekly Schedule"
              message={extractErrorMessage(weeklyErrObj, 'Could not fetch weekly airing schedule')}
              onRetry={() => refetchWeekly()}
            />
          ) : weeklyLoading ? (
            <div className="grid grid-cols-1 md:grid-cols-3 lg:grid-cols-7 gap-3">
              {Array.from({ length: 7 }).map((_, i) => (
                <div
                  key={i}
                  className="h-72 rounded-2xl border border-slate-200/70 dark:border-white/[0.06] bg-slate-100/60 dark:bg-white/[0.03] animate-pulse"
                />
              ))}
            </div>
          ) : !weeklyData || weeklyData.total_slots === 0 ? (
            <EmptyState
              title="No Scheduled Airing Episodes in This 7-Day Window"
              description="Run the daily one-time AniList sync to populate the 7-day airing schedule cache, or manually assign an airing slot."
              action={{
                label: 'Sync Weekly Schedule Now',
                icon: IconRefresh,
                onClick: () => syncMutation.mutate(true),
              }}
              secondaryAction={
                canWrite
                  ? {
                      label: 'Add Slot',
                      onClick: () => {
                        setEditingSlot(null);
                        setSlotPresetAnime(null);
                        setSlotModalOpen(true);
                      },
                    }
                  : undefined
              }
            />
          ) : scheduleView === 'board' ? (
            /* ── 7-Day Column Board ── */
            <div className="grid grid-cols-1 md:grid-cols-2 xl:grid-cols-7 gap-3">
              {weeklyData.days.map((day) => (
                <AppCard
                  key={day.day_index}
                  tier="primary"
                  padding="sm"
                  className={`flex flex-col gap-2.5 min-h-[260px] ${
                    day.is_today
                      ? 'border-orange-500/50 ring-1 ring-orange-500/20'
                      : ''
                  }`}
                >
                  <div className="pb-2 border-b border-slate-200/70 dark:border-white/[0.07] flex items-center justify-between gap-1">
                    <div className="min-w-0">
                      <div className="flex items-center gap-1.5">
                        <span className="text-xs font-bold text-slate-900 dark:text-white truncate">
                          {day.weekday}
                        </span>
                        {day.is_today && (
                          <span className="rounded bg-orange-600 px-1.5 py-0.2 text-[9px] font-bold uppercase text-white">
                            Today
                          </span>
                        )}
                      </div>
                      <p className="text-[10px] font-mono text-slate-400">{day.date_iso}</p>
                    </div>
                    <span className="rounded-full bg-slate-100 dark:bg-white/[0.06] px-2 py-0.5 text-[10px] font-mono font-semibold text-slate-600 dark:text-slate-300">
                      {day.count}
                    </span>
                  </div>

                  {day.items.length === 0 ? (
                    <div className="flex-1 flex items-center justify-center py-6 text-[11px] text-slate-400 text-center">
                      No episodes
                    </div>
                  ) : (
                    <div className="space-y-2">
                      {day.items.map((slot) => {
                        const cover = resolveMediaUrl(slot.cover_image_large);
                        const title = slot.title_english || slot.title_romaji;
                        const timeStr = formatTimeForTzOffset(
                          slot.airing_at,
                          effectiveTzOffsetMin
                        );
                        return (
                          <div
                            key={`${slot.anime_id}-${slot.episode}-${slot.id}`}
                            className="rounded-xl border border-slate-200/80 dark:border-white/[0.07] bg-slate-50/70 dark:bg-white/[0.02] p-2 space-y-1.5 hover:border-orange-500/40 transition-colors"
                          >
                            <div className="flex items-center justify-between gap-1 text-[10px] font-mono">
                              <span className="font-bold text-orange-600 dark:text-orange-400">
                                {timeStr}
                              </span>
                              <span className="rounded bg-slate-200/70 dark:bg-white/10 px-1.5 py-0.2 font-semibold text-slate-700 dark:text-slate-200">
                                EP {slot.episode}
                              </span>
                            </div>

                            <div className="flex items-start gap-2">
                              <div className="w-9 h-12 rounded-md overflow-hidden bg-slate-200/60 dark:bg-white/[0.05] shrink-0 flex items-center justify-center">
                                {cover ? (
                                  <img
                                    src={cover}
                                    alt={title}
                                    loading="lazy"
                                    className="w-full h-full object-cover"
                                  />
                                ) : (
                                  <IconImageOff className="h-3 w-3 text-slate-400" />
                                )}
                              </div>
                              <div className="min-w-0 flex-1">
                                <button
                                  type="button"
                                  onClick={() => onInspectAnime(slot.anime_id)}
                                  className="text-left text-xs font-semibold text-slate-900 dark:text-white hover:text-orange-500 line-clamp-2 cursor-pointer"
                                >
                                  {title}
                                </button>
                                <p className="text-[10px] text-slate-500 dark:text-slate-400 mt-0.5">
                                  {formatCountdown(slot.airing_at)}
                                </p>
                              </div>
                            </div>

                            <div className="flex items-center justify-between gap-1 pt-1 border-t border-slate-200/50 dark:border-white/[0.05]">
                              <div className="flex items-center gap-1 min-w-0">
                                {(slot.is_custom_override || slot.is_custom_anime) && (
                                  <span className="rounded bg-amber-500/10 text-amber-600 dark:text-amber-300 px-1 py-0.2 text-[9px] font-semibold">
                                    Override
                                  </span>
                                )}
                                {slot.is_dubbed && (
                                  <span className="rounded bg-emerald-500/10 text-emerald-600 dark:text-emerald-300 px-1 py-0.2 text-[9px] font-semibold">
                                    Dub
                                  </span>
                                )}
                              </div>
                              {canWrite && (
                                <div className="flex items-center gap-0.5">
                                  <button
                                    type="button"
                                    onClick={() => {
                                      setEditingSlot(slot);
                                      setSlotPresetAnime(null);
                                      setSlotModalOpen(true);
                                    }}
                                    title="Edit slot time/episode"
                                    className="p-1 rounded text-slate-400 hover:text-slate-800 dark:hover:text-white hover:bg-slate-200/60 dark:hover:bg-white/10 cursor-pointer"
                                  >
                                    <IconEditMinimal className="h-3 w-3" />
                                  </button>
                                  {slot.id > 0 && (
                                    <button
                                      type="button"
                                      onClick={() => handleDeleteSlot(slot)}
                                      title="Remove slot"
                                      className="p-1 rounded text-slate-400 hover:text-rose-500 hover:bg-rose-500/10 cursor-pointer"
                                    >
                                      <IconTrash className="h-3 w-3" />
                                    </button>
                                  )}
                                </div>
                              )}
                            </div>
                          </div>
                        );
                      })}
                    </div>
                  )}
                </AppCard>
              ))}
            </div>
          ) : (
            /* ── Day-by-Day Agenda Timeline ── */
            <div className="space-y-3">
              <div className="flex items-center gap-2 overflow-x-auto no-scrollbar pb-1">
                {weeklyData.days.map((day) => {
                  const active = activeDayBucket?.day_index === day.day_index;
                  return (
                    <button
                      key={day.day_index}
                      type="button"
                      onClick={() => setSelectedDayIdx(day.day_index)}
                      className={`shrink-0 rounded-xl border px-3.5 py-2 text-left transition cursor-pointer ${
                        active
                          ? 'border-orange-500 bg-orange-600 text-white shadow-xs'
                          : 'border-slate-200/80 dark:border-white/10 bg-white/70 dark:bg-white/[0.03] text-slate-700 dark:text-slate-200 hover:border-orange-500/40'
                      }`}
                    >
                      <div className="flex items-center gap-2">
                        <span className="text-xs font-bold">
                          {day.is_today ? `Today (${day.weekday.slice(0, 3)})` : day.weekday}
                        </span>
                        <span
                          className={`rounded-full px-1.5 py-0.2 text-[10px] font-mono font-semibold ${
                            active
                              ? 'bg-white/20 text-white'
                              : 'bg-slate-200/70 dark:bg-white/10 text-slate-600 dark:text-slate-300'
                          }`}
                        >
                          {day.count}
                        </span>
                      </div>
                      <p
                        className={`text-[10px] font-mono mt-0.5 ${
                          active ? 'text-white/80' : 'text-slate-400'
                        }`}
                      >
                        {day.date_iso}
                      </p>
                    </button>
                  );
                })}
              </div>

              {activeDayBucket && activeDayBucket.items.length === 0 ? (
                <EmptyState
                  title={`No Airing Episodes on ${activeDayBucket.weekday}`}
                  description="Select another weekday above or add a custom schedule slot."
                />
              ) : (
                <div className="space-y-2.5">
                  {activeDayBucket?.items.map((slot) => {
                    const cover = resolveMediaUrl(slot.cover_image_large);
                    const title = slot.title_english || slot.title_romaji;
                    const timeStr = formatTimeForTzOffset(slot.airing_at, effectiveTzOffsetMin);
                    return (
                      <AppCard
                        key={`${slot.anime_id}-${slot.episode}-${slot.id}`}
                        tier="primary"
                        padding="sm"
                        className="flex flex-col sm:flex-row sm:items-center justify-between gap-3 hover:border-orange-500/40 transition-colors"
                      >
                        <div className="flex items-center gap-3 min-w-0">
                          <div className="w-20 shrink-0 text-center rounded-xl border border-orange-500/25 bg-orange-500/10 px-2 py-2">
                            <p className="text-sm font-bold font-mono text-orange-600 dark:text-orange-400">
                              {timeStr}
                            </p>
                            <p className="text-[10px] text-slate-500 dark:text-slate-400 mt-0.5">
                              {formatCountdown(slot.airing_at)}
                            </p>
                          </div>

                          <div className="w-12 h-16 rounded-lg overflow-hidden bg-slate-200/70 dark:bg-white/[0.05] shrink-0 flex items-center justify-center">
                            {cover ? (
                              <img
                                src={cover}
                                alt={title}
                                className="w-full h-full object-cover"
                              />
                            ) : (
                              <IconImageOff className="h-4 w-4 text-slate-400" />
                            )}
                          </div>

                          <div className="min-w-0 space-y-1">
                            <div className="flex items-center gap-2 flex-wrap">
                              <h4 className="text-sm font-bold text-slate-900 dark:text-white truncate">
                                {title}
                              </h4>
                              <span className="rounded-md bg-slate-900 dark:bg-white/10 text-white px-1.5 py-0.5 text-[10px] font-mono font-semibold">
                                EP {slot.episode}
                                {slot.episodes ? ` / ${slot.episodes}` : ''}
                              </span>
                              {(slot.is_custom_override || slot.is_custom_anime) && (
                                <span className="rounded-md bg-amber-500/10 border border-amber-500/25 text-amber-600 dark:text-amber-300 px-1.5 py-0.5 text-[10px] font-semibold">
                                  Custom Override
                                </span>
                              )}
                            </div>

                            <div className="flex flex-wrap items-center gap-2 text-[11px] text-slate-500 dark:text-slate-400">
                              <span className="font-mono">{slot.format || 'TV'}</span>
                              {slot.avg_score != null && (
                                <span className="rounded-md bg-slate-100 dark:bg-white/[0.06] px-1.5 py-0.2 font-mono font-semibold text-slate-700 dark:text-slate-200">
                                  {slot.avg_score.toFixed(1)}
                                </span>
                              )}
                              {slot.studios.length > 0 && (
                                <span>• {slot.studios.join(', ')}</span>
                              )}
                              {slot.available_languages.length > 0 && (
                                <span>• Audio: {slot.available_languages.join(', ')}</span>
                              )}
                            </div>
                          </div>
                        </div>

                        <div className="flex items-center gap-1.5 shrink-0 self-end sm:self-center">
                          {canWrite && (
                            <AppButton
                              variant="secondary"
                              size="sm"
                              leftIcon={<IconEditMinimal className="h-3.5 w-3.5" />}
                              onClick={() => {
                                setEditingSlot(slot);
                                setSlotPresetAnime(null);
                                setSlotModalOpen(true);
                              }}
                            >
                              Edit Slot
                            </AppButton>
                          )}
                          <AppButton
                            variant="icon"
                            size="sm"
                            onClick={() => onInspectAnime(slot.anime_id)}
                            aria-label="Inspect Anime"
                          >
                            <IconExternalLink className="h-3.5 w-3.5" />
                          </AppButton>
                          {canWrite && slot.id > 0 && (
                            <AppButton
                              variant="icon"
                              size="sm"
                              onClick={() => handleDeleteSlot(slot)}
                              aria-label="Remove Schedule Slot"
                            >
                              <IconTrash className="h-3.5 w-3.5 text-rose-500" />
                            </AppButton>
                          )}
                        </div>
                      </AppCard>
                    );
                  })}
                </div>
              )}
            </div>
          )}
        </div>
      )}

      {/* Create / Edit Upcoming Anime Modal */}
      <UpcomingAnimeModal
        open={animeModalOpen}
        editingItem={editingAnime}
        onClose={() => {
          setAnimeModalOpen(false);
          setEditingAnime(null);
        }}
        onToast={onToast}
      />

      {/* Add / Edit Weekly Airing Schedule Slot Modal */}
      <ScheduleSlotModal
        open={slotModalOpen}
        initialSlot={editingSlot}
        initialAnime={slotPresetAnime}
        onClose={() => {
          setSlotModalOpen(false);
          setEditingSlot(null);
          setSlotPresetAnime(null);
        }}
        onToast={onToast}
      />
    </div>
  );
};
