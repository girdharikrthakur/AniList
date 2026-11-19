import React from 'react';
import { IconDevice, IconShield, IconBug } from '../MinimalistIcons';
import type { DeviceTelemetryAnalytics } from '../../types/admin';

interface DeviceTelemetryPanelProps {
  telemetry?: DeviceTelemetryAnalytics;
  isLoading: boolean;
}

export const DeviceTelemetryPanel: React.FC<DeviceTelemetryPanelProps> = ({
  telemetry,
  isLoading,
}) => {
  if (isLoading) {
    return (
      <div className="flex h-64 items-center justify-center text-xs text-slate-400">
        Aggregating device telemetry signals...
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

  const totalCatEvents = Math.max(
    1,
    deviceCategoryEntries.reduce((acc, [, val]) => acc + val, 0)
  );
  const totalOsEvents = Math.max(
    1,
    osEntries.reduce((acc, [, val]) => acc + val, 0)
  );

  return (
    <div className="space-y-6">
      {/* Device Categories & OS Distribution */}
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

      {/* Row 2: Resolutions & DPR */}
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

      {/* Row 3: Device Error Rate Ranking */}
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

        <div tabIndex={0} role="region" aria-label="Device stability table" className="overflow-x-auto rounded-xl border border-slate-200/80 dark:border-white/[0.08]">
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
