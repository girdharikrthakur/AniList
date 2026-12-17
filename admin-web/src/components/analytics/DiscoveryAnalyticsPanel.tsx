import React from 'react';
import {
  IconCompass,
  IconTrending,
  IconFilm,
  IconUsers,
  IconArrowRight,
} from '../MinimalistIcons';
import { resolveMediaUrl } from '../../lib/api';
import type { AnimeDiscoveryAnalytics } from '../../types/admin';

interface DiscoveryAnalyticsPanelProps {
  discovery?: AnimeDiscoveryAnalytics;
  isLoading: boolean;
  onNavigateToCatalog?: () => void;
}

export const DiscoveryAnalyticsPanel: React.FC<DiscoveryAnalyticsPanelProps> = ({
  discovery,
  isLoading,
  onNavigateToCatalog,
}) => {
  if (isLoading) {
    return (
      <div className="flex h-64 items-center justify-center text-xs text-slate-400">
        Loading discovery telemetry...
      </div>
    );
  }

  if (!discovery) {
    return (
      <div className="flex h-64 items-center justify-center text-xs text-slate-400">
        No discovery analytics available for the selected period.
      </div>
    );
  }

  const statusEntries = Object.entries(discovery.views_by_status || {});
  const seasonEntries = Object.entries(discovery.views_by_season || {});

  return (
    <div className="space-y-6">
      {/* Top Discovery Metrics Header */}
      <div className="grid grid-cols-2 gap-3 sm:grid-cols-4">
        <div className="rounded-xl border border-slate-200/80 dark:border-white/[0.08] bg-white dark:bg-[#141b29] p-4">
          <div className="flex items-center justify-between text-xs text-slate-500 dark:text-slate-400">
            <span>Total Anime Views</span>
            <IconFilm size={14} className="text-orange-500" />
          </div>
          <div className="mt-2 text-xl font-bold tracking-tight">
            {discovery.total_anime_views.toLocaleString()}
          </div>
          <p className="mt-1 text-[11px] text-slate-400">Total anime detail visits</p>
        </div>

        <div className="rounded-xl border border-slate-200/80 dark:border-white/[0.08] bg-white dark:bg-[#141b29] p-4">
          <div className="flex items-center justify-between text-xs text-slate-500 dark:text-slate-400">
            <span>Unique Anime Viewers</span>
            <IconUsers size={14} className="text-sky-500" />
          </div>
          <div className="mt-2 text-xl font-bold tracking-tight text-sky-600 dark:text-sky-400">
            {discovery.unique_anime_viewers.toLocaleString()}
          </div>
          <p className="mt-1 text-[11px] text-slate-400">Distinct audience reach</p>
        </div>

        <div className="rounded-xl border border-slate-200/80 dark:border-white/[0.08] bg-white dark:bg-[#141b29] p-4">
          <div className="flex items-center justify-between text-xs text-slate-500 dark:text-slate-400">
            <span>Recommendation CTR</span>
            <IconCompass size={14} className="text-emerald-500" />
          </div>
          <div className="mt-2 text-xl font-bold tracking-tight text-emerald-600 dark:text-emerald-400">
            {discovery.recommendation_stats?.ctr_percent ?? 0}%
          </div>
          <p className="mt-1 text-[11px] text-slate-400">
            {discovery.recommendation_stats?.clicks ?? 0} clicks from rec rails
          </p>
        </div>

        <div className="rounded-xl border border-slate-200/80 dark:border-white/[0.08] bg-white dark:bg-[#141b29] p-4">
          <div className="flex items-center justify-between text-xs text-slate-500 dark:text-slate-400">
            <span>Rec Impressions</span>
            <IconTrending size={14} className="text-purple-500" />
          </div>
          <div className="mt-2 text-xl font-bold tracking-tight text-purple-600 dark:text-purple-400">
            {(discovery.recommendation_stats?.impressions ?? 0).toLocaleString()}
          </div>
          <p className="mt-1 text-[11px] text-slate-400">Recommendation views</p>
        </div>
      </div>

      {/* Row 1: Most Viewed Anime Leaderboard */}
      <div className="rounded-2xl border border-slate-200/80 dark:border-white/[0.08] bg-white dark:bg-[#141b29] p-5 shadow-xs">
        <div className="flex items-center justify-between mb-4">
          <div>
            <h3 className="text-sm font-bold text-slate-900 dark:text-white">
              Most Discovered & Viewed Anime
            </h3>
            <p className="text-xs text-slate-500 dark:text-slate-400">
              Highest engagement titles ranked by unique audience reach and dwell duration
            </p>
          </div>
          {onNavigateToCatalog && (
            <button
              onClick={onNavigateToCatalog}
              className="inline-flex items-center gap-1 text-xs font-semibold text-orange-600 dark:text-orange-400 hover:underline"
            >
              <span>Catalog Manager</span>
              <IconArrowRight className="h-3 w-3" />
            </button>
          )}
        </div>

        {discovery.most_viewed_anime.length === 0 ? (
          <div className="py-8 text-center text-xs text-slate-400">
            No anime views recorded yet for this period.
          </div>
        ) : (
          <div tabIndex={0} role="region" aria-label="Most viewed anime table" className="overflow-x-auto rounded-xl border border-slate-200/80 dark:border-white/[0.08]">
            <table className="w-full text-left text-xs">
              <thead className="border-b border-slate-200/80 dark:border-white/[0.08] bg-slate-50/75 dark:bg-slate-900/50 text-[11px] font-semibold text-slate-400">
                <tr>
                  <th className="px-4 py-2.5">Anime Title</th>
                  <th className="px-4 py-2.5 text-center">Format</th>
                  <th className="px-4 py-2.5 text-center">Season Year</th>
                  <th className="px-4 py-2.5 text-right">Total Views</th>
                  <th className="px-4 py-2.5 text-right">Unique Viewers</th>
                  <th className="px-4 py-2.5 text-right">Avg Dwell</th>
                </tr>
              </thead>
              <tbody className="divide-y divide-slate-200/60 dark:divide-white/[0.05]">
                {discovery.most_viewed_anime.map((anime, idx) => (
                  <tr key={anime.anime_id} className="hover:bg-slate-50/50 dark:hover:bg-white/[0.02]">
                    <td className="px-4 py-2.5">
                      <div className="flex items-center gap-3">
                        <span className="font-mono text-[11px] font-semibold text-slate-400 w-4">
                          #{idx + 1}
                        </span>
                        {anime.cover_image ? (
                          <img
                            src={resolveMediaUrl(anime.cover_image)}
                            alt=""
                            className="h-10 w-7 rounded object-cover shadow-xs border border-slate-200 dark:border-white/10 shrink-0"
                          />
                        ) : (
                          <div className="h-10 w-7 rounded bg-slate-100 dark:bg-slate-800 flex items-center justify-center shrink-0">
                            <IconFilm size={12} className="text-slate-400" />
                          </div>
                        )}
                        <span className="font-semibold text-slate-800 dark:text-slate-200 line-clamp-1 max-w-xs">
                          {anime.title}
                        </span>
                      </div>
                    </td>
                    <td className="px-4 py-2.5 text-center">
                      <span className="rounded-md bg-slate-100 dark:bg-slate-800 px-2 py-0.5 text-[10px] font-mono font-semibold text-slate-600 dark:text-slate-300">
                        {anime.format || 'TV'}
                      </span>
                    </td>
                    <td className="px-4 py-2.5 text-center font-mono text-slate-500 dark:text-slate-400">
                      {anime.season_year || '—'}
                    </td>
                    <td className="px-4 py-2.5 text-right font-mono font-semibold text-slate-800 dark:text-slate-200">
                      {anime.total_views.toLocaleString()}
                    </td>
                    <td className="px-4 py-2.5 text-right font-mono text-slate-600 dark:text-slate-300">
                      {anime.unique_viewers.toLocaleString()}
                    </td>
                    <td className="px-4 py-2.5 text-right font-mono text-slate-500 dark:text-slate-400">
                      {Math.round(anime.avg_dwell_sec)}s
                    </td>
                  </tr>
                ))}
              </tbody>
            </table>
          </div>
        )}
      </div>

      {/* Row 2: Status & Season Breakdown */}
      <div className="grid grid-cols-1 gap-6 md:grid-cols-2">
        {/* Status Breakdown */}
        <div className="rounded-2xl border border-slate-200/80 dark:border-white/[0.08] bg-white dark:bg-[#141b29] p-5 shadow-xs">
          <h3 className="text-sm font-bold text-slate-900 dark:text-white mb-1">
            Views by Release Status
          </h3>
          <p className="text-xs text-slate-500 dark:text-slate-400 mb-4">
            Audience share distributed by release condition
          </p>
          <div className="space-y-2.5">
            {statusEntries.length === 0 ? (
              <p className="py-4 text-center text-xs text-slate-400">Awaiting release status telemetry.</p>
            ) : (
              statusEntries.map(([status, views]) => {
                const max = Math.max(...Object.values(discovery.views_by_status || {}), 1);
                const pct = Math.max(8, Math.round((views / max) * 100));
                return (
                  <div key={status} className="space-y-1">
                    <div className="flex items-center justify-between text-xs">
                      <span className="font-semibold text-slate-700 dark:text-slate-300">{status}</span>
                      <span className="font-mono text-slate-500 dark:text-slate-400">
                        {views.toLocaleString()} views
                      </span>
                    </div>
                    <div className="h-2 w-full overflow-hidden rounded-full bg-slate-100 dark:bg-slate-800">
                      <div
                        className="h-full rounded-full bg-orange-600 transition-all duration-500"
                        style={{ width: `${pct}%` }}
                      />
                    </div>
                  </div>
                );
              })
            )}
          </div>
        </div>

        {/* Season Breakdown */}
        <div className="rounded-2xl border border-slate-200/80 dark:border-white/[0.08] bg-white dark:bg-[#141b29] p-5 shadow-xs">
          <h3 className="text-sm font-bold text-slate-900 dark:text-white mb-1">
            Views by Season
          </h3>
          <p className="text-xs text-slate-500 dark:text-slate-400 mb-4">
            Audience appetite by broadcast season
          </p>
          <div className="space-y-2.5">
            {seasonEntries.length === 0 ? (
              <p className="py-4 text-center text-xs text-slate-400">Awaiting season telemetry.</p>
            ) : (
              seasonEntries.map(([season, views]) => {
                const max = Math.max(...Object.values(discovery.views_by_season || {}), 1);
                const pct = Math.max(8, Math.round((views / max) * 100));
                return (
                  <div key={season} className="space-y-1">
                    <div className="flex items-center justify-between text-xs">
                      <span className="font-semibold text-slate-700 dark:text-slate-300">{season}</span>
                      <span className="font-mono text-slate-500 dark:text-slate-400">
                        {views.toLocaleString()} views
                      </span>
                    </div>
                    <div className="h-2 w-full overflow-hidden rounded-full bg-slate-100 dark:bg-slate-800">
                      <div
                        className="h-full rounded-full bg-sky-600 transition-all duration-500"
                        style={{ width: `${pct}%` }}
                      />
                    </div>
                  </div>
                );
              })
            )}
          </div>
        </div>
      </div>

      {/* Row 3: Genres & Studios */}
      <div className="grid grid-cols-1 gap-6 md:grid-cols-2">
        {/* Top Genres */}
        <div className="rounded-2xl border border-slate-200/80 dark:border-white/[0.08] bg-white dark:bg-[#141b29] p-5 shadow-xs">
          <h3 className="text-sm font-bold text-slate-900 dark:text-white mb-1">
            Top Discovered Genres
          </h3>
          <p className="text-xs text-slate-500 dark:text-slate-400 mb-3">
            Most interacted genres across catalog navigation
          </p>
          <div className="divide-y divide-slate-100 dark:divide-white/[0.05]">
            {discovery.top_genres.length === 0 ? (
              <p className="py-4 text-center text-xs text-slate-400">Awaiting genre discovery telemetry.</p>
            ) : (
              discovery.top_genres.slice(0, 7).map((g, idx) => (
                <div key={g.genre} className="flex items-center justify-between py-2 text-xs">
                  <span className="font-medium text-slate-800 dark:text-slate-200">
                    #{idx + 1} {g.genre}
                  </span>
                  <span className="font-mono text-slate-500 dark:text-slate-400">
                    {g.views.toLocaleString()} views
                  </span>
                </div>
              ))
            )}
          </div>
        </div>

        {/* Top Studios */}
        <div className="rounded-2xl border border-slate-200/80 dark:border-white/[0.08] bg-white dark:bg-[#141b29] p-5 shadow-xs">
          <h3 className="text-sm font-bold text-slate-900 dark:text-white mb-1">
            Top Discovered Animation Studios
          </h3>
          <p className="text-xs text-slate-500 dark:text-slate-400 mb-3">
            Studios receiving highest audience traffic
          </p>
          <div className="divide-y divide-slate-100 dark:divide-white/[0.05]">
            {discovery.top_studios.length === 0 ? (
              <p className="py-4 text-center text-xs text-slate-400">Awaiting studio discovery telemetry.</p>
            ) : (
              discovery.top_studios.slice(0, 7).map((s, idx) => (
                <div key={s.id} className="flex items-center justify-between py-2 text-xs">
                  <span className="font-medium text-slate-800 dark:text-slate-200">
                    #{idx + 1} {s.name}
                  </span>
                  <span className="font-mono text-slate-500 dark:text-slate-400">
                    {s.views.toLocaleString()} views
                  </span>
                </div>
              ))
            )}
          </div>
        </div>
      </div>

      {/* Row 4: Top Characters & Staff */}
      <div className="grid grid-cols-1 gap-6 md:grid-cols-2">
        {/* Characters */}
        <div className="rounded-2xl border border-slate-200/80 dark:border-white/[0.08] bg-white dark:bg-[#141b29] p-5 shadow-xs">
          <h3 className="text-sm font-bold text-slate-900 dark:text-white mb-1">
            Top Viewed Characters
          </h3>
          <p className="text-xs text-slate-500 dark:text-slate-400 mb-3">
            Character profiles explored from anime detail pages
          </p>
          <div className="divide-y divide-slate-100 dark:divide-white/[0.05]">
            {discovery.top_characters.length === 0 ? (
              <p className="py-4 text-center text-xs text-slate-400">No character view telemetry recorded yet.</p>
            ) : (
              discovery.top_characters.slice(0, 6).map((c) => (
                <div key={c.id} className="flex items-center justify-between py-2 text-xs">
                  <span className="font-semibold text-slate-800 dark:text-slate-200">{c.name}</span>
                  <span className="font-mono font-semibold text-orange-600 dark:text-orange-400">
                    {c.views} views
                  </span>
                </div>
              ))
            )}
          </div>
        </div>

        {/* Staff & Voice Actors */}
        <div className="rounded-2xl border border-slate-200/80 dark:border-white/[0.08] bg-white dark:bg-[#141b29] p-5 shadow-xs">
          <h3 className="text-sm font-bold text-slate-900 dark:text-white mb-1">
            Top Viewed Voice Actors & Staff
          </h3>
          <p className="text-xs text-slate-500 dark:text-slate-400 mb-3">
            Cast and production staff inspected by community
          </p>
          <div className="divide-y divide-slate-100 dark:divide-white/[0.05]">
            {discovery.top_staff.length === 0 ? (
              <p className="py-4 text-center text-xs text-slate-400">No voice actor telemetry recorded yet.</p>
            ) : (
              discovery.top_staff.slice(0, 6).map((s) => (
                <div key={s.id} className="flex items-center justify-between py-2 text-xs">
                  <span className="font-semibold text-slate-800 dark:text-slate-200">{s.name}</span>
                  <span className="font-mono font-semibold text-sky-600 dark:text-sky-400">
                    {s.views} views
                  </span>
                </div>
              ))
            )}
          </div>
        </div>
      </div>
    </div>
  );
};
