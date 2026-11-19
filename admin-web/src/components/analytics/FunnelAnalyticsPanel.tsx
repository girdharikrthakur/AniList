import React from 'react';
import { IconLayers, IconArrowRight, IconClock, IconTarget } from '../MinimalistIcons';
import type { DynamicFunnelResponse } from '../../types/admin';

interface FunnelAnalyticsPanelProps {
  funnel?: DynamicFunnelResponse;
  isLoading: boolean;
}

export const FunnelAnalyticsPanel: React.FC<FunnelAnalyticsPanelProps> = ({
  funnel,
  isLoading,
}) => {
  if (isLoading) {
    return (
      <div className="flex h-64 items-center justify-center text-xs text-slate-400">
        Calibrating journey funnel telemetry...
      </div>
    );
  }

  if (!funnel || funnel.stages.length === 0) {
    return (
      <div className="flex h-64 items-center justify-center text-xs text-slate-400">
        No funnel data recorded yet for the selected window.
      </div>
    );
  }

  return (
    <div className="space-y-6">
      {/* Funnel Overview Header */}
      <div className="flex flex-col sm:flex-row sm:items-center sm:justify-between rounded-2xl border border-slate-200/80 dark:border-white/[0.08] bg-white dark:bg-[#141b29] p-5 shadow-xs">
        <div>
          <div className="flex items-center gap-2">
            <div className="flex h-8 w-8 items-center justify-center rounded-lg bg-orange-500/10 text-orange-600 dark:text-orange-400">
              <IconLayers size={18} />
            </div>
            <div>
              <h3 className="text-sm font-bold text-slate-900 dark:text-white">
                {funnel.funnel_name}
              </h3>
              <p className="text-xs text-slate-500 dark:text-slate-400">
                End-to-end community journey: Discovery through Anime Completion
              </p>
            </div>
          </div>
        </div>

        <div className="mt-3 sm:mt-0 flex items-center gap-4 text-xs font-mono">
          <div className="rounded-lg border border-slate-200 dark:border-white/10 bg-slate-50 dark:bg-slate-900 px-3 py-1.5">
            <span className="text-slate-400 block text-[10px]">Starters</span>
            <span className="font-bold text-slate-800 dark:text-white">
              {funnel.total_starters.toLocaleString()} users
            </span>
          </div>
          <div className="rounded-lg border border-slate-200 dark:border-white/10 bg-slate-50 dark:bg-slate-900 px-3 py-1.5">
            <span className="text-slate-400 block text-[10px]">Completed</span>
            <span className="font-bold text-slate-800 dark:text-white">
              {funnel.total_converters.toLocaleString()} users
            </span>
          </div>
          <div className="rounded-lg border border-slate-200 dark:border-white/10 bg-slate-50 dark:bg-slate-900 px-3 py-1.5">
            <span className="text-slate-400 block text-[10px]">Overall Conversion</span>
            <span className="font-bold text-emerald-600 dark:text-emerald-400">
              {funnel.overall_conversion_pct}%
            </span>
          </div>
        </div>
      </div>

      {/* Funnel Stages Progression */}
      <div className="rounded-2xl border border-slate-200/80 dark:border-white/[0.08] bg-white dark:bg-[#141b29] p-5 shadow-xs">
        <h4 className="text-sm font-bold text-slate-900 dark:text-white mb-4">
          Stage-by-Stage Retention & Drop-Off
        </h4>

        <div className="space-y-5">
          {funnel.stages.map((st, idx) => {
            const isFirst = idx === 0;
            return (
              <div key={st.stage_name} className="relative">
                {/* Connector arrow between stages */}
                {!isFirst && (
                  <div className="flex items-center justify-center -my-2.5">
                    <div className="flex items-center gap-1.5 rounded-full bg-slate-100 dark:bg-slate-800 px-2 py-0.5 text-[10px] font-mono text-slate-500 dark:text-slate-400">
                      <span>Drop-off: {st.dropoff_percent}%</span>
                      {st.avg_time_to_next_sec !== null && st.avg_time_to_next_sec !== undefined && (
                        <span>• Stage Latency: {Math.round(st.avg_time_to_next_sec)}s</span>
                      )}
                    </div>
                  </div>
                )}

                <div className="rounded-xl border border-slate-200/60 dark:border-white/[0.06] bg-slate-50/50 dark:bg-slate-900/30 p-4">
                  <div className="flex flex-col sm:flex-row sm:items-center sm:justify-between gap-2 mb-2">
                    <div className="flex items-center gap-2">
                      <span className="flex h-6 w-6 items-center justify-center rounded-md bg-orange-500/10 font-mono text-xs font-bold text-orange-600 dark:text-orange-400">
                        {idx + 1}
                      </span>
                      <span className="font-bold text-sm text-slate-800 dark:text-slate-200">
                        {st.stage_name}
                      </span>
                    </div>

                    <div className="flex items-center gap-4 text-xs font-mono">
                      <span className="text-slate-600 dark:text-slate-300">
                        <strong>{st.count.toLocaleString()}</strong> users
                      </span>
                      <span className="rounded-md bg-emerald-500/10 px-2 py-0.5 font-bold text-emerald-500">
                        {st.conversion_percent}% converted
                      </span>
                    </div>
                  </div>

                  {/* Stage Progress Bar */}
                  <div className="h-2.5 w-full overflow-hidden rounded-full bg-slate-100 dark:bg-slate-800">
                    <div
                      className="h-full rounded-full bg-gradient-to-r from-orange-500 to-amber-500 transition-all duration-500"
                      style={{ width: `${Math.min(100, Math.max(6, st.conversion_percent))}%` }}
                    />
                  </div>
                </div>
              </div>
            );
          })}
        </div>
      </div>
    </div>
  );
};
