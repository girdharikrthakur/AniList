import React, { useId, useRef, useState } from 'react';
import { createPortal } from 'react-dom';
import { useMutation, useQuery, useQueryClient, type UseQueryResult } from '@tanstack/react-query';
import { useDialogAccessibility } from '../../hooks/useDialogAccessibility';
import {
  IconSearchMinimal,
  IconRefresh,
  IconClock,
  IconUsers,
  IconFilm,
  IconZap,
  IconLayers,
  IconCheck,
  IconX,
  IconDownload,
  IconTrash,
  IconTable,
  IconCopy,
  IconCpu,
} from '../MinimalistIcons';
import { CountryBadge } from '../CountryBadge';
import { CustomSelect } from '../CustomDropdown';
import { useActiveTabPolling } from '../../context/TabVisibilityContext';
import { adminApi } from '../../lib/api';
import {
  formatSmartDateTime,
  formatRelativeTime,
  formatUtcAndLocalTooltip,
} from '../../lib/dateUtils';
import type {
  AdminUserItem,
  DeviceEnvironmentStats,
  DeviceTelemetryAnalytics,
  RawBehaviorEventItem,
} from '../../types/admin';

interface UserTelemetryTabProps {
  selectedUserId: number | null;
  setSelectedUserId: (id: number | null) => void;
  selectedUser?: AdminUserItem;
  deviceStatsQuery: UseQueryResult<DeviceEnvironmentStats, Error>;
  deviceTelemetryQuery: UseQueryResult<DeviceTelemetryAnalytics, Error>;
  copiedFp: string | null;
  onCopyFingerprint: (fp: string) => void;
  onToast: (msg: string, tone?: 'ok' | 'err') => void;
  onNavigate?: (tab: string) => void;
}

export const UserTelemetryTab: React.FC<UserTelemetryTabProps> = ({
  selectedUserId,
  setSelectedUserId,
  selectedUser,
  deviceStatsQuery,
  deviceTelemetryQuery,
  copiedFp,
  onCopyFingerprint,
  onToast,
  onNavigate,
}) => {
  const qc = useQueryClient();
  const [rawSearch, setRawSearch] = useState('');
  const [rawCategory, setRawCategory] = useState('ALL');
  const [rawDeviceClass, setRawDeviceClass] = useState('ALL');
  const [rawPlatform] = useState('ALL');
  const [rawPage, setRawPage] = useState(1);
  const [inspectEventItem, setInspectEventItem] = useState<RawBehaviorEventItem | null>(null);
  const inspectDialogRef = useRef<HTMLDivElement>(null);
  const inspectTitleId = useId();
  useDialogAccessibility({
    isOpen: Boolean(inspectEventItem),
    onClose: () => setInspectEventItem(null),
    containerRef: inspectDialogRef,
  });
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

  const pollRawEvents = useActiveTabPolling(8000, true);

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
    refetchInterval: pollRawEvents,
  });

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
                          onClick={() => onCopyFingerprint(item.fingerprint)}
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
                  aria-label="Refresh raw telemetry events"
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
                  aria-label="Filter behavior events by keyword"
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
                                      onClick={() => onCopyFingerprint(effectiveFp)}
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
                                      onClick={() => onCopyFingerprint(effectiveFp)}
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
              ref={inspectDialogRef}
              role="dialog"
              aria-modal="true"
              aria-labelledby={inspectTitleId}
              tabIndex={-1}
              className="fixed inset-0 z-50 flex items-center justify-center bg-black/60 p-4 backdrop-blur-sm animate-modal-backdrop"
              onMouseDown={(e) => {
                if (e.target === e.currentTarget) setInspectEventItem(null);
              }}
            >
              <div className="glass-surface-overlay w-full max-w-2xl rounded-2xl border border-slate-200/80 dark:border-white/10 overflow-hidden animate-dialog-enter">
                <div className="flex items-center justify-between border-b border-slate-200 dark:border-white/10 px-5 py-3.5">
                  <h3 id={inspectTitleId} className="flex items-center gap-2 font-bold text-sm text-slate-900 dark:text-white">
                    <IconZap className="h-4 w-4 text-orange-500" />
                    <span>Telemetry Event #{inspectEventItem.id}: {inspectEventItem.event_name}</span>
                  </h3>
                  <button
                    type="button"
                    aria-label="Close telemetry event inspector"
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
                                  onClick={() => onCopyFingerprint(effectiveFp)}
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
  );
};
