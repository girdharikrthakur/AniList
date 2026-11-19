import React from 'react';
import {
  IconHeartDiamond,
  IconShield,
  IconClock,
  IconFilm,
  IconTarget,
} from '../MinimalistIcons';
import type { UserInterestIntelligenceResponse } from '../../types/admin';

interface InterestIntelligencePanelProps {
  interests?: UserInterestIntelligenceResponse;
  isLoading: boolean;
}

export const InterestIntelligencePanel: React.FC<InterestIntelligencePanelProps> = ({
  interests,
  isLoading,
}) => {
  if (isLoading) {
    return (
      <div className="flex h-64 items-center justify-center text-xs text-slate-400">
        Aggregating audience taste intelligence...
      </div>
    );
  }

  if (!interests) {
    return (
      <div className="flex h-64 items-center justify-center text-xs text-slate-400">
        No interest intelligence available for the selected period.
      </div>
    );
  }

  const activeHoursEntries = Object.entries(interests.active_hours_distribution || {}).map(
    ([hourStr, events]) => ({
      hour: parseInt(hourStr, 10),
      events,
    })
  );

  const maxHourEvents = Math.max(
    ...activeHoursEntries.map((h) => h.events),
    1
  );

  return (
    <div className="space-y-6">
      {/* Privacy Guarantee Banner */}
      <div className="flex items-center gap-3 rounded-2xl border border-emerald-500/30 bg-emerald-500/5 p-4 text-xs">
        <div className="flex h-8 w-8 shrink-0 items-center justify-center rounded-lg bg-emerald-500/10 text-emerald-500">
          <IconShield size={18} />
        </div>
        <div className="min-w-0">
          <h4 className="font-bold text-slate-900 dark:text-white">
            Differential Privacy & Cohort Isolation Active
          </h4>
          <p className="text-slate-500 dark:text-slate-400">
            Taste archetypes and format affinities are aggregated across minimum cohort sizes of{' '}
            <strong className="text-slate-700 dark:text-slate-300">
              k &ge; {interests.min_cohort_size}
            </strong>{' '}
            to strictly prevent user de-anonymization or individual profiling.
          </p>
        </div>
      </div>

      {/* Row 1: Taste Archetypes */}
      <div className="rounded-2xl border border-slate-200/80 dark:border-white/[0.08] bg-white dark:bg-[#141b29] p-5 shadow-xs">
        <div className="mb-4">
          <h3 className="text-sm font-bold text-slate-900 dark:text-white">
            Community Taste Archetypes
          </h3>
          <p className="text-xs text-slate-500 dark:text-slate-400">
            Predominant audience consumption personas observed across catalog interactions
          </p>
        </div>

        {interests.taste_archetype_clusters.length === 0 ? (
          <div className="py-6 text-center text-xs text-slate-400">
            Collecting taste signals... Cohort sizes must meet k &ge; {interests.min_cohort_size} threshold.
          </div>
        ) : (
          <div className="grid grid-cols-1 md:grid-cols-2 lg:grid-cols-3 gap-3.5">
            {interests.taste_archetype_clusters.map((arch) => (
              <div
                key={arch.archetype}
                className="flex flex-col justify-between rounded-xl border border-slate-200/60 dark:border-white/[0.06] bg-slate-50/50 dark:bg-slate-900/30 p-4 text-xs"
              >
                <div>
                  <div className="flex items-center justify-between mb-2">
                    <span className="font-bold text-slate-800 dark:text-slate-200">{arch.archetype}</span>
                    <span className="rounded-md bg-orange-500/10 px-2 py-0.5 font-mono font-semibold text-orange-600 dark:text-orange-400">
                      {arch.share_percent}%
                    </span>
                  </div>
                </div>

                <div className="mt-3 flex items-center justify-between border-t border-slate-200/40 dark:border-white/[0.04] pt-2 text-[11px] font-mono text-slate-400">
                  <span>Audience Cohort</span>
                  <span className="font-semibold text-slate-700 dark:text-slate-300">
                    {arch.user_count} users
                  </span>
                </div>
              </div>
            ))}
          </div>
        )}
      </div>

      {/* Row 2: Format & Era Preferences */}
      <div className="grid grid-cols-1 gap-6 md:grid-cols-2">
        {/* Format Preferences */}
        <div className="rounded-2xl border border-slate-200/80 dark:border-white/[0.08] bg-white dark:bg-[#141b29] p-5 shadow-xs">
          <h3 className="text-sm font-bold text-slate-900 dark:text-white mb-1">
            Format Affinity
          </h3>
          <p className="text-xs text-slate-500 dark:text-slate-400 mb-4">
            Audience engagement split by medium
          </p>
          <div className="space-y-3">
            {interests.top_affinity_formats.length === 0 ? (
              <p className="py-4 text-center text-xs text-slate-400">Awaiting format affinity data.</p>
            ) : (
              interests.top_affinity_formats.map((f) => (
                <div key={f.name} className="space-y-1">
                  <div className="flex items-center justify-between text-xs">
                    <span className="font-semibold text-slate-700 dark:text-slate-300">{f.name}</span>
                    <span className="font-mono text-slate-500 dark:text-slate-400">
                      {f.score} score ({f.share_percent}%)
                    </span>
                  </div>
                  <div className="h-2 w-full overflow-hidden rounded-full bg-slate-100 dark:bg-slate-800">
                    <div
                      className="h-full rounded-full bg-orange-600 transition-all duration-500"
                      style={{ width: `${Math.min(100, Math.max(8, f.share_percent))}%` }}
                    />
                  </div>
                </div>
              ))
            )}
          </div>
        </div>

        {/* Era Affinities */}
        <div className="rounded-2xl border border-slate-200/80 dark:border-white/[0.08] bg-white dark:bg-[#141b29] p-5 shadow-xs">
          <h3 className="text-sm font-bold text-slate-900 dark:text-white mb-1">
            Release Era Affinity
          </h3>
          <p className="text-xs text-slate-500 dark:text-slate-400 mb-4">
            Vintage vs modern catalog interest
          </p>
          <div className="space-y-3">
            {interests.top_affinity_eras.length === 0 ? (
              <p className="py-4 text-center text-xs text-slate-400">Awaiting release era affinity data.</p>
            ) : (
              interests.top_affinity_eras.map((e) => (
                <div key={e.name} className="space-y-1">
                  <div className="flex items-center justify-between text-xs">
                    <span className="font-semibold text-slate-700 dark:text-slate-300">{e.name}</span>
                    <span className="font-mono text-slate-500 dark:text-slate-400">
                      {e.score} score ({e.share_percent}%)
                    </span>
                  </div>
                  <div className="h-2 w-full overflow-hidden rounded-full bg-slate-100 dark:bg-slate-800">
                    <div
                      className="h-full rounded-full bg-sky-600 transition-all duration-500"
                      style={{ width: `${Math.min(100, Math.max(8, e.share_percent))}%` }}
                    />
                  </div>
                </div>
              ))
            )}
          </div>
        </div>
      </div>

      {/* Row 3: 24-Hour UTC Activity Heatmap */}
      <div className="rounded-2xl border border-slate-200/80 dark:border-white/[0.08] bg-white dark:bg-[#141b29] p-5 shadow-xs">
        <div className="flex items-center justify-between mb-4">
          <div>
            <h3 className="text-sm font-bold text-slate-900 dark:text-white">
              24-Hour Diurnal Activity Distribution (UTC)
            </h3>
            <p className="text-xs text-slate-500 dark:text-slate-400">
              Aggregated hourly interaction volume across all active global users
            </p>
          </div>
          <IconClock size={16} className="text-slate-400" />
        </div>

        <div className="grid grid-cols-6 sm:grid-cols-12 md:grid-cols-24 gap-1.5 pt-2">
          {activeHoursEntries.map((h) => {
            const ratio = h.events / maxHourEvents;
            let bg = 'bg-slate-100 dark:bg-slate-800 text-slate-400';
            if (ratio >= 0.75) bg = 'bg-orange-600 text-white font-bold';
            else if (ratio >= 0.5) bg = 'bg-orange-500/80 text-white font-semibold';
            else if (ratio >= 0.25) bg = 'bg-orange-500/40 text-orange-950 dark:text-orange-100';
            else if (h.events > 0) bg = 'bg-orange-500/20 text-orange-800 dark:text-orange-200';

            return (
              <div
                key={h.hour}
                title={`${h.hour.toString().padStart(2, '0')}:00 UTC - ${h.events} interactions`}
                className={`flex flex-col items-center justify-center rounded-lg p-2 text-center transition-all ${bg}`}
              >
                <span className="font-mono text-[10px]">{h.hour}h</span>
                <span className="font-mono text-[9px] mt-0.5">{h.events}</span>
              </div>
            );
          })}
        </div>
      </div>
    </div>
  );
};
