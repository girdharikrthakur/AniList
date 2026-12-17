import React, { useState } from 'react';
import {
  IconDevice,
  IconShield,
  IconBug,
  IconCpu,
  IconCopy,
  IconCheck,
  IconSearchMinimal,
  IconActivity,
  IconClock,
  IconUsers,
} from '../MinimalistIcons';
import type { DeviceTelemetryAnalytics, DeviceFleetItem } from '../../types/admin';
import { copyTextToClipboard } from '../../lib/clipboard';

interface DeviceTelemetryPanelProps {
  telemetry?: DeviceTelemetryAnalytics;
  isLoading: boolean;
}

export const DeviceTelemetryPanel: React.FC<DeviceTelemetryPanelProps> = ({
  telemetry,
  isLoading,
}) => {
  const [searchQuery, setSearchQuery] = useState('');
  const [guestFilter, setGuestFilter] = useState<'all' | 'guest' | 'auth'>('all');
  const [copiedFp, setCopiedFp] = useState<string | null>(null);

  if (isLoading) {
    return (
      <div className="flex h-64 items-center justify-center text-xs text-slate-400">
        Aggregating device telemetry signals & hardware fingerprints...
      </div>
    );
  }

  if (!telemetry) {
    return (
      <div className="flex h-64 items-center justify-center text-xs text-slate-400">
        No device telemetry available for the selected period.
      </div>
    );
  }

  const deviceCategoryEntries = Object.entries(telemetry.device_categories || {});
  const osEntries = Object.entries(telemetry.os_breakdown || {});
  const resolutionEntries = Object.entries(telemetry.screen_resolutions || {});
  const dprEntries = Object.entries(telemetry.dpr_distribution || {});
  const fleet: DeviceFleetItem[] = telemetry.device_fleet || [];

  const totalCatEvents = Math.max(
    1,
    deviceCategoryEntries.reduce((acc, [, val]) => acc + val, 0)
  );
  const totalOsEvents = Math.max(
    1,
    osEntries.reduce((acc, [, val]) => acc + val, 0)
  );

  const totalUnique = telemetry.total_unique_devices ?? fleet.length;
  const totalGuests = telemetry.total_guest_devices ?? fleet.filter((d) => d.is_guest).length;
  const totalAuth = telemetry.total_authenticated_devices ?? (totalUnique - totalGuests);

  const handleCopyFingerprint = (fp: string) => {
    void copyTextToClipboard(fp, {
      onSuccess: () => {
        setCopiedFp(fp);
        setTimeout(() => {
          setCopiedFp((prev) => (prev === fp ? null : prev));
        }, 2000);
      },
    });
  };

  const filteredFleet = fleet.filter((item) => {
    if (guestFilter === 'guest' && !item.is_guest) return false;
    if (guestFilter === 'auth' && item.is_guest) return false;
    if (!searchQuery.trim()) return true;
    const q = searchQuery.toLowerCase();
    return (
      item.fingerprint.toLowerCase().includes(q) ||
      item.device_model.toLowerCase().includes(q) ||
      item.platform_os.toLowerCase().includes(q) ||
      item.device_class.toLowerCase().includes(q) ||
      (item.viewport_resolution && item.viewport_resolution.toLowerCase().includes(q))
    );
  });

  const formatRelativeTime = (isoString: string) => {
    try {
      const date = new Date(isoString);
      const now = new Date();
      const diffSec = Math.floor((now.getTime() - date.getTime()) / 1000);
      if (diffSec < 60) return `${diffSec}s ago`;
      const diffMin = Math.floor(diffSec / 60);
      if (diffMin < 60) return `${diffMin}m ago`;
      const diffHr = Math.floor(diffMin / 60);
      if (diffHr < 24) return `${diffHr}h ago`;
      const diffDays = Math.floor(diffHr / 24);
      return `${diffDays}d ago`;
    } catch {
      return isoString;
    }
  };

  return (
    <div className="space-y-6">
      {/* Fleet Overview KPI Cards */}
      <div className="grid grid-cols-2 md:grid-cols-4 gap-4">
        <div className="rounded-2xl border border-slate-200/80 dark:border-white/[0.08] bg-white dark:bg-[#141b29] p-4 shadow-xs">
          <div className="flex items-center justify-between text-slate-500 dark:text-slate-400 mb-2">
            <span className="text-xs font-semibold">Unique Physical Devices</span>
            <IconDevice size={16} className="text-orange-500" />
          </div>
          <div className="text-2xl font-bold font-mono text-slate-900 dark:text-white">
            {totalUnique.toLocaleString()}
          </div>
          <p className="text-[11px] text-slate-500 dark:text-slate-400 mt-1">
            Hardware fingerprints identified
          </p>
        </div>

        <div className="rounded-2xl border border-slate-200/80 dark:border-white/[0.08] bg-white dark:bg-[#141b29] p-4 shadow-xs">
          <div className="flex items-center justify-between text-slate-500 dark:text-slate-400 mb-2">
            <span className="text-xs font-semibold">Guest Devices</span>
            <IconShield size={16} className="text-amber-500" />
          </div>
          <div className="text-2xl font-bold font-mono text-amber-600 dark:text-amber-400">
            {totalGuests.toLocaleString()}
          </div>
          <p className="text-[11px] text-slate-500 dark:text-slate-400 mt-1">
            {totalUnique > 0 ? Math.round((totalGuests / totalUnique) * 100) : 0}% unauthenticated guests
          </p>
        </div>

        <div className="rounded-2xl border border-slate-200/80 dark:border-white/[0.08] bg-white dark:bg-[#141b29] p-4 shadow-xs">
          <div className="flex items-center justify-between text-slate-500 dark:text-slate-400 mb-2">
            <span className="text-xs font-semibold">Authenticated Devices</span>
            <IconUsers size={16} className="text-emerald-500" />
          </div>
          <div className="text-2xl font-bold font-mono text-emerald-600 dark:text-emerald-400">
            {totalAuth.toLocaleString()}
          </div>
          <p className="text-[11px] text-slate-500 dark:text-slate-400 mt-1">
            {totalUnique > 0 ? Math.round((totalAuth / totalUnique) * 100) : 0}% signed-in members
          </p>
        </div>

        <div className="rounded-2xl border border-slate-200/80 dark:border-white/[0.08] bg-white dark:bg-[#141b29] p-4 shadow-xs">
          <div className="flex items-center justify-between text-slate-500 dark:text-slate-400 mb-2">
            <span className="text-xs font-semibold">Telemetry Ingested</span>
            <IconActivity size={16} className="text-sky-500" />
          </div>
          <div className="text-2xl font-bold font-mono text-sky-600 dark:text-sky-400">
            {telemetry.total_device_records.toLocaleString()}
          </div>
          <p className="text-[11px] text-slate-500 dark:text-slate-400 mt-1">
            Total client signals in window
          </p>
        </div>
      </div>

      {/* Hardware Fleet & Device Fingerprints Section */}
      <div className="rounded-2xl border border-slate-200/80 dark:border-white/[0.08] bg-white dark:bg-[#141b29] p-5 shadow-xs space-y-4">
        <div className="flex flex-col md:flex-row md:items-center justify-between gap-3">
          <div>
            <div className="flex items-center gap-2 mb-1">
              <IconCpu size={18} className="text-orange-500" />
              <h3 className="text-sm font-bold text-slate-900 dark:text-white">
                Hardware Fleet & Device Fingerprints
              </h3>
              <span className="rounded-full bg-orange-500/10 text-orange-600 dark:text-orange-400 border border-orange-500/20 px-2 py-0.5 text-[10px] font-mono font-bold">
                {fleet.length} Active
              </span>
            </div>
            <p className="text-xs text-slate-500 dark:text-slate-400">
              Deterministic hardware signatures identified across unauthenticated guest visitors and registered users
            </p>
          </div>

          <div className="flex items-center gap-2 flex-wrap">
            {/* Filter Pills */}
            <div className="inline-flex rounded-lg border border-slate-200/80 dark:border-white/[0.08] p-0.5 bg-slate-50/50 dark:bg-white/[0.02]">
              <button
                type="button"
                onClick={() => setGuestFilter('all')}
                className={`px-2.5 py-1 text-xs font-medium rounded-md transition ${
                  guestFilter === 'all'
                    ? 'bg-white dark:bg-slate-800 text-slate-900 dark:text-white shadow-xs'
                    : 'text-slate-500 hover:text-slate-800 dark:hover:text-slate-200'
                }`}
              >
                All ({fleet.length})
              </button>
              <button
                type="button"
                onClick={() => setGuestFilter('guest')}
                className={`px-2.5 py-1 text-xs font-medium rounded-md transition ${
                  guestFilter === 'guest'
                    ? 'bg-white dark:bg-slate-800 text-amber-600 dark:text-amber-400 shadow-xs'
                    : 'text-slate-500 hover:text-slate-800 dark:hover:text-slate-200'
                }`}
              >
                Guests ({totalGuests})
              </button>
              <button
                type="button"
                onClick={() => setGuestFilter('auth')}
                className={`px-2.5 py-1 text-xs font-medium rounded-md transition ${
                  guestFilter === 'auth'
                    ? 'bg-white dark:bg-slate-800 text-emerald-600 dark:text-emerald-400 shadow-xs'
                    : 'text-slate-500 hover:text-slate-800 dark:hover:text-slate-200'
                }`}
              >
                Members ({totalAuth})
              </button>
            </div>

            {/* Search Input */}
            <div className="relative min-w-[200px]">
              <IconSearchMinimal
                size={14}
                className="absolute left-2.5 top-1/2 -translate-y-1/2 text-slate-400"
              />
              <input
                type="text"
                aria-label="Search device telemetry by fingerprint, model, or OS"
                placeholder="Search fingerprint, model, OS..."
                value={searchQuery}
                onChange={(e) => setSearchQuery(e.target.value)}
                className="w-full rounded-lg border border-slate-200 dark:border-white/10 bg-slate-50 dark:bg-white/[0.03] pl-8 pr-3 py-1.5 text-xs text-slate-900 dark:text-slate-100 placeholder-slate-400 outline-none focus:border-orange-500"
              />
            </div>
          </div>
        </div>

        {/* Fleet Table */}
        <div
          tabIndex={0}
          role="region"
          aria-label="Device fleet table"
          className="overflow-x-auto rounded-xl border border-slate-200/80 dark:border-white/[0.08]"
        >
          <table className="w-full text-left text-xs">
            <thead className="border-b border-slate-200/80 dark:border-white/[0.08] bg-slate-50/75 dark:bg-slate-900/50 text-[11px] font-semibold text-slate-400">
              <tr>
                <th className="px-4 py-2.5">Device Fingerprint</th>
                <th className="px-4 py-2.5">Hardware Model & OS</th>
                <th className="px-4 py-2.5">Hardware Specifications</th>
                <th className="px-4 py-2.5">Display Geometry</th>
                <th className="px-4 py-2.5 text-center">User Status</th>
                <th className="px-4 py-2.5 text-right">Signals & Recency</th>
              </tr>
            </thead>
            <tbody className="divide-y divide-slate-200/60 dark:divide-white/[0.05]">
              {filteredFleet.length === 0 ? (
                <tr>
                  <td colSpan={6} className="px-4 py-8 text-center text-xs text-slate-400">
                    No matching devices found in this telemetry window.
                  </td>
                </tr>
              ) : (
                filteredFleet.map((dev) => {
                  const isCopied = copiedFp === dev.fingerprint;
                  return (
                    <tr
                      key={dev.fingerprint}
                      className="hover:bg-slate-50/50 dark:hover:bg-white/[0.02] transition"
                    >
                      {/* Fingerprint */}
                      <td className="px-4 py-3 font-mono">
                        <div className="flex items-center gap-1.5">
                          <span
                            title={dev.fingerprint}
                            className="inline-block max-w-[130px] truncate rounded bg-slate-100 dark:bg-slate-800 px-2 py-0.5 text-[11px] font-bold text-slate-800 dark:text-slate-200"
                          >
                            {dev.fingerprint}
                          </span>
                          <button
                            type="button"
                            onClick={() => handleCopyFingerprint(dev.fingerprint)}
                            title="Copy device fingerprint"
                            className="p-1 rounded hover:bg-slate-200 dark:hover:bg-white/10 text-slate-400 hover:text-slate-600 dark:hover:text-slate-200 transition cursor-pointer"
                          >
                            {isCopied ? (
                              <IconCheck size={13} className="text-emerald-500" />
                            ) : (
                              <IconCopy size={13} />
                            )}
                          </button>
                        </div>
                      </td>

                      {/* Model & Platform */}
                      <td className="px-4 py-3">
                        <div className="space-y-0.5">
                          <div className="font-semibold text-slate-800 dark:text-slate-200">
                            {dev.device_model}
                          </div>
                          <div className="flex items-center gap-1.5 text-[11px] text-slate-500">
                            <span className="capitalize">{dev.platform_os}</span>
                            <span>•</span>
                            <span className="capitalize">{dev.device_class}</span>
                          </div>
                        </div>
                      </td>

                      {/* Specs */}
                      <td className="px-4 py-3 font-mono text-[11px]">
                        <div className="flex flex-wrap items-center gap-1.5">
                          {dev.cpu_cores && (
                            <span className="rounded bg-orange-500/10 text-orange-600 dark:text-orange-400 px-1.5 py-0.5">
                              {dev.cpu_cores} Cores
                            </span>
                          )}
                          {dev.total_ram && (
                            <span className="rounded bg-slate-100 dark:bg-slate-800 text-slate-600 dark:text-slate-300 px-1.5 py-0.5">
                              {dev.total_ram} RAM
                            </span>
                          )}
                          {dev.cpu_arch && (
                            <span className="rounded bg-slate-100 dark:bg-slate-800 text-slate-500 px-1.5 py-0.5 text-[10px]">
                              {dev.cpu_arch}
                            </span>
                          )}
                          {!dev.cpu_cores && !dev.total_ram && !dev.cpu_arch && (
                            <span className="text-slate-400 italic font-sans text-xs">
                              Standard Profile
                            </span>
                          )}
                        </div>
                      </td>

                      {/* Display Geometry */}
                      <td className="px-4 py-3 font-mono text-[11px]">
                        <div className="space-y-0.5">
                          {dev.viewport_resolution ? (
                            <div className="text-slate-700 dark:text-slate-300">
                              {dev.viewport_resolution}
                              {dev.device_pixel_ratio && (
                                <span className="text-slate-400 text-[10px] ml-1">
                                  @{dev.device_pixel_ratio}x
                                </span>
                              )}
                            </div>
                          ) : (
                            <span className="text-slate-400 italic font-sans text-xs">
                              Dynamic
                            </span>
                          )}
                          {dev.refresh_rate_hz && (
                            <div className="text-[10px] text-sky-600 dark:text-sky-400">
                              {dev.refresh_rate_hz} Hz
                            </div>
                          )}
                        </div>
                      </td>

                      {/* User Status */}
                      <td className="px-4 py-3 text-center">
                        {dev.is_guest ? (
                          <span className="inline-flex items-center gap-1 rounded-md bg-amber-500/10 text-amber-600 dark:text-amber-400 border border-amber-500/20 px-2 py-0.5 text-[10px] font-bold uppercase tracking-wider">
                            Guest
                          </span>
                        ) : (
                          <span className="inline-flex items-center gap-1 rounded-md bg-emerald-500/10 text-emerald-600 dark:text-emerald-400 border border-emerald-500/20 px-2 py-0.5 text-[10px] font-bold uppercase tracking-wider">
                            Member ({dev.user_count})
                          </span>
                        )}
                      </td>

                      {/* Signals & Recency */}
                      <td className="px-4 py-3 text-right">
                        <div className="space-y-0.5">
                          <div className="font-mono font-semibold text-slate-800 dark:text-slate-200">
                            {dev.event_count.toLocaleString()} events
                          </div>
                          <div className="flex items-center justify-end gap-1 text-[11px] text-slate-400">
                            <IconClock size={11} />
                            <span>{formatRelativeTime(dev.last_seen_at)}</span>
                          </div>
                        </div>
                      </td>
                    </tr>
                  );
                })
              )}
            </tbody>
          </table>
        </div>
      </div>

      {/* Row 2: Form Factors & OS Distribution */}
      <div className="grid grid-cols-1 gap-6 md:grid-cols-2">
        {/* Device Categories */}
        <div className="rounded-2xl border border-slate-200/80 dark:border-white/[0.08] bg-white dark:bg-[#141b29] p-5 shadow-xs">
          <div className="flex items-center gap-2 mb-1">
            <IconDevice size={16} className="text-orange-500" />
            <h3 className="text-sm font-bold text-slate-900 dark:text-white">
              Device Form Factor Distribution
            </h3>
          </div>
          <p className="text-xs text-slate-500 dark:text-slate-400 mb-4">
            Audience split across mobile handsets, desktop workstations, and tablets
          </p>

          <div className="space-y-3">
            {deviceCategoryEntries.length === 0 ? (
              <p className="py-4 text-center text-xs text-slate-400">Awaiting device category telemetry.</p>
            ) : (
              deviceCategoryEntries.map(([category, count]) => {
                const pct = Math.round((count / totalCatEvents) * 100);
                return (
                  <div key={category} className="space-y-1">
                    <div className="flex items-center justify-between text-xs">
                      <span className="font-semibold text-slate-700 dark:text-slate-300 capitalize">
                        {category}
                      </span>
                      <span className="font-mono text-slate-500 dark:text-slate-400">
                        {count.toLocaleString()} events ({pct}%)
                      </span>
                    </div>
                    <div className="h-2 w-full overflow-hidden rounded-full bg-slate-100 dark:bg-slate-800">
                      <div
                        className="h-full rounded-full bg-orange-600 transition-all duration-500"
                        style={{ width: `${Math.min(100, Math.max(6, pct))}%` }}
                      />
                    </div>
                  </div>
                );
              })
            )}
          </div>
        </div>

        {/* Operating Systems */}
        <div className="rounded-2xl border border-slate-200/80 dark:border-white/[0.08] bg-white dark:bg-[#141b29] p-5 shadow-xs">
          <div className="flex items-center gap-2 mb-1">
            <IconShield size={16} className="text-sky-500" />
            <h3 className="text-sm font-bold text-slate-900 dark:text-white">
              Operating System Distribution
            </h3>
          </div>
          <p className="text-xs text-slate-500 dark:text-slate-400 mb-4">
            Operating systems running AniTrack applications
          </p>

          <div className="space-y-3">
            {osEntries.length === 0 ? (
              <p className="py-4 text-center text-xs text-slate-400">Awaiting OS telemetry.</p>
            ) : (
              osEntries.map(([os, count]) => {
                const pct = Math.round((count / totalOsEvents) * 100);
                return (
                  <div key={os} className="space-y-1">
                    <div className="flex items-center justify-between text-xs">
                      <span className="font-semibold text-slate-700 dark:text-slate-300">{os}</span>
                      <span className="font-mono text-slate-500 dark:text-slate-400">
                        {count.toLocaleString()} events ({pct}%)
                      </span>
                    </div>
                    <div className="h-2 w-full overflow-hidden rounded-full bg-slate-100 dark:bg-slate-800">
                      <div
                        className="h-full rounded-full bg-sky-600 transition-all duration-500"
                        style={{ width: `${Math.min(100, Math.max(6, pct))}%` }}
                      />
                    </div>
                  </div>
                );
              })
            )}
          </div>
        </div>
      </div>

      {/* Row 3: Resolutions & DPR */}
      <div className="grid grid-cols-1 gap-6 md:grid-cols-2">
        {/* Screen Resolutions */}
        <div className="rounded-2xl border border-slate-200/80 dark:border-white/[0.08] bg-white dark:bg-[#141b29] p-5 shadow-xs">
          <h3 className="text-sm font-bold text-slate-900 dark:text-white mb-1">
            Top Viewport & Display Resolutions
          </h3>
          <p className="text-xs text-slate-500 dark:text-slate-400 mb-3">
            Dominant display resolutions for layout responsiveness optimization
          </p>

          <div className="divide-y divide-slate-100 dark:divide-white/[0.05]">
            {resolutionEntries.length === 0 ? (
              <p className="py-4 text-center text-xs text-slate-400">Awaiting display resolution telemetry.</p>
            ) : (
              resolutionEntries.slice(0, 6).map(([res, count], idx) => (
                <div key={res} className="flex items-center justify-between py-2 text-xs">
                  <span className="font-mono text-slate-800 dark:text-slate-200">
                    #{idx + 1} {res}
                  </span>
                  <span className="font-mono text-slate-500 dark:text-slate-400">
                    {count.toLocaleString()} sessions
                  </span>
                </div>
              ))
            )}
          </div>
        </div>

        {/* Device Pixel Ratio (DPR) */}
        <div className="rounded-2xl border border-slate-200/80 dark:border-white/[0.08] bg-white dark:bg-[#141b29] p-5 shadow-xs">
          <h3 className="text-sm font-bold text-slate-900 dark:text-white mb-1">
            Display Density (Device Pixel Ratio)
          </h3>
          <p className="text-xs text-slate-500 dark:text-slate-400 mb-3">
            HiDPI, Retina, and standard density display distribution
          </p>

          <div className="divide-y divide-slate-100 dark:divide-white/[0.05]">
            {dprEntries.length === 0 ? (
              <p className="py-4 text-center text-xs text-slate-400">Awaiting display density telemetry.</p>
            ) : (
              dprEntries.map(([dpr, count]) => (
                <div key={dpr} className="flex items-center justify-between py-2 text-xs">
                  <span className="font-mono text-slate-800 dark:text-slate-200 font-semibold">
                    {dpr} Density
                  </span>
                  <span className="font-mono text-slate-500 dark:text-slate-400">
                    {count.toLocaleString()} sessions
                  </span>
                </div>
              ))
            )}
          </div>
        </div>
      </div>

      {/* Row 4: Device Error Rate Ranking */}
      <div className="rounded-2xl border border-slate-200/80 dark:border-white/[0.08] bg-white dark:bg-[#141b29] p-5 shadow-xs">
        <div className="flex items-center gap-2 mb-1">
          <IconBug size={16} className="text-rose-500" />
          <h3 className="text-sm font-bold text-slate-900 dark:text-white">
            Device Form Factor Stability & Error Rates
          </h3>
        </div>
        <p className="text-xs text-slate-500 dark:text-slate-400 mb-4">
          Exception occurrence and stability metrics across hardware classes
        </p>

        <div
          tabIndex={0}
          role="region"
          aria-label="Device stability table"
          className="overflow-x-auto rounded-xl border border-slate-200/80 dark:border-white/[0.08]"
        >
          <table className="w-full text-left text-xs">
            <thead className="border-b border-slate-200/80 dark:border-white/[0.08] bg-slate-50/75 dark:bg-slate-900/50 text-[11px] font-semibold text-slate-400">
              <tr>
                <th className="px-4 py-2.5">Device Class</th>
                <th className="px-4 py-2.5 text-center">Total Events</th>
                <th className="px-4 py-2.5 text-center">Errors Captured</th>
                <th className="px-4 py-2.5 text-center">Error Rate %</th>
                <th className="px-4 py-2.5 text-center">Stability Status</th>
              </tr>
            </thead>
            <tbody className="divide-y divide-slate-200/60 dark:divide-white/[0.05]">
              {telemetry.device_error_rates.map((e) => {
                const isHighError = e.error_rate_pct > 3;
                return (
                  <tr key={e.device_class} className="hover:bg-slate-50/50 dark:hover:bg-white/[0.02]">
                    <td className="px-4 py-2.5 font-semibold text-slate-800 dark:text-slate-200 capitalize">
                      {e.device_class}
                    </td>
                    <td className="px-4 py-2.5 text-center font-mono text-slate-600 dark:text-slate-300">
                      {e.total_events.toLocaleString()}
                    </td>
                    <td className="px-4 py-2.5 text-center font-mono text-slate-600 dark:text-slate-300">
                      {e.error_count.toLocaleString()}
                    </td>
                    <td className="px-4 py-2.5 text-center font-mono font-semibold">
                      <span className={isHighError ? 'text-rose-500' : 'text-slate-700 dark:text-slate-300'}>
                        {e.error_rate_pct}%
                      </span>
                    </td>
                    <td className="px-4 py-2.5 text-center">
                      <span
                        className={`rounded-md px-2 py-0.5 text-[10px] font-bold uppercase tracking-wider ${
                          isHighError
                            ? 'bg-rose-500/10 text-rose-500'
                            : 'bg-emerald-500/10 text-emerald-500'
                        }`}
                      >
                        {isHighError ? 'Degraded' : 'Healthy'}
                      </span>
                    </td>
                  </tr>
                );
              })}
            </tbody>
          </table>
        </div>
      </div>
    </div>
  );
};
