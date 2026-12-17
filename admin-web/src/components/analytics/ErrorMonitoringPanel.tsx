import React from 'react';
import { IconBug, IconShield, IconClock } from '../MinimalistIcons';
import type { ErrorMonitoringResponse, ErrorGroupItem } from '../../types/admin';
import { sanitizeErrorString } from '../../lib/errorUtils';
import { copyTextToClipboard } from '../../lib/clipboard';

interface ErrorMonitoringPanelProps {
  errors?: ErrorMonitoringResponse;
  isLoading: boolean;
  onToast: (msg: string, type?: 'success' | 'error') => void;
}

export const ErrorMonitoringPanel: React.FC<ErrorMonitoringPanelProps> = ({
  errors,
  isLoading,
  onToast,
}) => {

  if (isLoading) {
    return (
      <div className="flex h-64 items-center justify-center text-xs text-slate-400">
        Aggregating error telemetry fingerprints...
      </div>
    );
  }

  if (!errors) {
    return (
      <div className="flex h-64 items-center justify-center text-xs text-slate-400">
        No error telemetry available for the selected period.
      </div>
    );
  }

  const handleCopyTrace = (err: ErrorGroupItem) => {
    const payload = JSON.stringify(err, null, 2);
    void copyTextToClipboard(payload, {
      onSuccess: () => onToast(`Error fingerprint #${err.fingerprint} copied to clipboard.`, 'success'),
      onError: () => onToast('Clipboard unavailable — please copy stack trace manually.', 'error'),
    });
  };

  return (
    <div className="space-y-6">
      {/* Error Overview KPIs */}
      <div className="grid grid-cols-2 gap-3 sm:grid-cols-3">
        <div className="rounded-xl border border-slate-200/80 dark:border-white/[0.08] bg-white dark:bg-[#141b29] p-4">
          <div className="flex items-center justify-between text-xs text-slate-500 dark:text-slate-400">
            <span>Total Errors Captured</span>
            <IconBug size={14} className="text-rose-500" />
          </div>
          <div className="mt-2 text-xl font-bold font-mono tracking-tight text-rose-600 dark:text-rose-400">
            {errors.total_errors.toLocaleString()}
          </div>
          <p className="mt-1 text-[11px] text-slate-400">Total client & runtime events</p>
        </div>

        <div className="rounded-xl border border-slate-200/80 dark:border-white/[0.08] bg-white dark:bg-[#141b29] p-4">
          <div className="flex items-center justify-between text-xs text-slate-500 dark:text-slate-400">
            <span>Affected Sessions</span>
            <IconClock size={14} className="text-amber-500" />
          </div>
          <div className="mt-2 text-xl font-bold font-mono tracking-tight text-amber-600 dark:text-amber-400">
            {errors.error_groups.reduce((acc, g) => acc + g.affected_sessions, 0).toLocaleString()}
          </div>
          <p className="mt-1 text-[11px] text-slate-400">User sessions impacted</p>
        </div>

        <div className="rounded-xl border border-slate-200/80 dark:border-white/[0.08] bg-white dark:bg-[#141b29] p-4">
          <div className="flex items-center justify-between text-xs text-slate-500 dark:text-slate-400">
            <span>Unique Fingerprints</span>
            <IconShield size={14} className="text-sky-500" />
          </div>
          <div className="mt-2 text-xl font-bold font-mono tracking-tight text-sky-600 dark:text-sky-400">
            {errors.unique_error_groups || errors.error_groups.length}
          </div>
          <p className="mt-1 text-[11px] text-slate-400">Grouped issue patterns</p>
        </div>
      </div>

      {/* Error Groups List */}
      <div className="rounded-2xl border border-slate-200/80 dark:border-white/[0.08] bg-white dark:bg-[#141b29] p-5 shadow-xs">
        <div className="mb-4">
          <h3 className="text-sm font-bold text-slate-900 dark:text-white">
            Grouped Error Fingerprints & Diagnostics
          </h3>
          <p className="text-xs text-slate-500 dark:text-slate-400">
            Runtime exceptions and network failures clustered by signature and source
          </p>
        </div>

        {errors.error_groups.length === 0 ? (
          <div className="py-8 text-center text-xs text-slate-400">
            All systems stable. No errors captured in this window!
          </div>
        ) : (
          <div className="space-y-3">
            {errors.error_groups.map((err) => {
              const isCritical = err.severity === 'critical';
              const isHigh = err.severity === 'high';
              const isMedium = err.severity === 'medium';
              const badgeTheme = isCritical
                ? 'bg-rose-500/15 text-rose-500 border border-rose-500/30'
                : isHigh
                ? 'bg-amber-500/15 text-amber-500 border border-amber-500/30'
                : isMedium
                ? 'bg-orange-500/15 text-orange-500 border border-orange-500/30'
                : 'bg-sky-500/15 text-sky-500 border border-sky-500/30';

              return (
                <div
                  key={err.fingerprint}
                  className="rounded-xl border border-slate-200/70 dark:border-white/[0.07] bg-slate-50/50 dark:bg-slate-900/30 p-4 transition-all hover:border-slate-300 dark:hover:border-white/20"
                >
                  <div className="flex flex-col sm:flex-row sm:items-center sm:justify-between gap-2 mb-2">
                    <div className="flex items-center gap-2">
                      <span className={`rounded-md px-2 py-0.5 font-mono text-[10px] font-bold uppercase tracking-wider ${badgeTheme}`}>
                        {err.severity}
                      </span>
                      <span className="font-mono text-xs font-semibold text-slate-800 dark:text-slate-200">
                        {err.source}
                      </span>
                      <span className="rounded bg-slate-200/60 dark:bg-slate-800 px-1.5 py-0.2 font-mono text-[10px] text-slate-500 dark:text-slate-400">
                        #{err.fingerprint}
                      </span>
                    </div>

                    <div className="flex items-center gap-3 text-xs font-mono">
                      <span className="text-slate-500 dark:text-slate-400">
                        <strong>{err.frequency}</strong> hits • {err.affected_sessions} sessions
                      </span>
                      <button
                        onClick={() => handleCopyTrace(err)}
                        className="rounded-lg border border-slate-200 dark:border-white/10 bg-white dark:bg-slate-800 px-2 py-1 text-[11px] font-semibold text-slate-700 dark:text-slate-300 hover:bg-slate-50 dark:hover:bg-slate-700 transition"
                      >
                        Copy JSON
                      </button>
                    </div>
                  </div>

                  <p className="font-mono text-xs text-rose-600 dark:text-rose-400 line-clamp-2 bg-rose-500/5 p-2 rounded-lg border border-rose-500/15">
                    {sanitizeErrorString(err.message_sample)}
                  </p>

                  <div className="mt-2.5 flex items-center justify-between text-[11px] text-slate-400">
                    <span>First seen: {new Date(err.first_seen).toLocaleDateString()}</span>
                    <span>Last active: {new Date(err.last_seen).toLocaleDateString()}</span>
                    <span className="capitalize font-mono font-medium text-slate-500 dark:text-slate-400">
                      Status: {err.status}
                    </span>
                  </div>
                </div>
              );
            })}
          </div>
        )}
      </div>
    </div>
  );
};
