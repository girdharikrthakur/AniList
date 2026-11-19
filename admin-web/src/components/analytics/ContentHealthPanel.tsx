import React from 'react';
import {
  IconCatalog,
  IconCheckCircle,
  IconAlertTriangle,
  IconSync,
  IconArrowRight,
  IconFilm,
} from '../MinimalistIcons';
import type { ContentIntelligenceResponse } from '../../types/admin';

interface ContentHealthPanelProps {
  content?: ContentIntelligenceResponse;
  isLoading: boolean;
  onNavigateToCatalog?: () => void;
  onNavigateToSync?: () => void;
}

export const ContentHealthPanel: React.FC<ContentHealthPanelProps> = ({
  content,
  isLoading,
  onNavigateToCatalog,
  onNavigateToSync,
}) => {
  if (isLoading) {
    return (
      <div className="flex h-64 items-center justify-center text-xs text-slate-400">
        Auditing catalog metadata completeness...
      </div>
    );
  }

  if (!content) {
    return (
      <div className="flex h-64 items-center justify-center text-xs text-slate-400">
        Content intelligence metrics currently unavailable.
      </div>
    );
  }

  const isHealthy = content.catalog_completeness_pct >= 90;
  const isModerate = content.catalog_completeness_pct >= 75;

  return (
    <div className="space-y-6">
      {/* High-Level Completeness Card */}
      <div className="flex flex-col sm:flex-row sm:items-center sm:justify-between rounded-2xl border border-slate-200/80 dark:border-white/[0.08] bg-white dark:bg-[#141b29] p-5 shadow-xs">
        <div className="flex items-center gap-3">
          <div className="flex h-12 w-12 items-center justify-center rounded-2xl bg-orange-500/10 text-orange-600 dark:text-orange-400">
            <IconCatalog size={24} />
          </div>
          <div>
            <div className="flex items-center gap-2">
              <h3 className="text-base font-bold text-slate-900 dark:text-white">
                Catalog Metadata Completeness Score
              </h3>
              <span
                className={`rounded-md px-2 py-0.5 text-[10px] font-bold uppercase tracking-wider ${
                  isHealthy
                    ? 'bg-emerald-500/15 text-emerald-500'
                    : isModerate
                    ? 'bg-amber-500/15 text-amber-500'
                    : 'bg-rose-500/15 text-rose-500'
                }`}
              >
                {isHealthy ? 'Excellent' : isModerate ? 'Good' : 'Needs Enrichment'}
              </span>
            </div>
            <p className="text-xs text-slate-500 dark:text-slate-400">
              Composite index across descriptions, posters, banners, episodes, and character casts
            </p>
          </div>
        </div>

        <div className="mt-4 sm:mt-0 flex items-center gap-3">
          <div className="text-right">
            <span className="text-3xl font-bold font-mono tracking-tight text-slate-900 dark:text-white">
              {content.catalog_completeness_pct}%
            </span>
            <span className="block text-[11px] text-slate-400 font-mono">
              {content.total_anime.toLocaleString()} anime indexed
            </span>
          </div>
        </div>
      </div>

      {/* Missing Metadata Backlog Grid */}
      <div className="rounded-2xl border border-slate-200/80 dark:border-white/[0.08] bg-white dark:bg-[#141b29] p-5 shadow-xs">
        <div className="flex items-center justify-between mb-4">
          <div>
            <h3 className="text-sm font-bold text-slate-900 dark:text-white">
              Metadata Enrichment Opportunities
            </h3>
            <p className="text-xs text-slate-500 dark:text-slate-400">
              Anime records missing critical visual assets or contextual relational details
            </p>
          </div>
          {onNavigateToCatalog && (
            <button
              onClick={onNavigateToCatalog}
              className="inline-flex items-center gap-1 text-xs font-semibold text-orange-600 dark:text-orange-400 hover:underline"
            >
              <span>Enrich in Catalog</span>
              <IconArrowRight className="h-3 w-3" />
            </button>
          )}
        </div>

        <div className="grid grid-cols-2 sm:grid-cols-3 lg:grid-cols-6 gap-3">
          {/* Missing Covers */}
          <div className="rounded-xl border border-slate-200/60 dark:border-white/[0.06] bg-slate-50/50 dark:bg-slate-900/30 p-3.5">
            <span className="text-[10px] font-mono uppercase text-slate-400 block">Missing Posters</span>
            <div className="mt-1 text-xl font-bold font-mono text-slate-800 dark:text-slate-200">
              {content.missing_posters_count}
            </div>
            <span className="text-[10px] text-slate-400">Cover images</span>
          </div>

          {/* Missing Banners */}
          <div className="rounded-xl border border-slate-200/60 dark:border-white/[0.06] bg-slate-50/50 dark:bg-slate-900/30 p-3.5">
            <span className="text-[10px] font-mono uppercase text-slate-400 block">Missing Banners</span>
            <div className="mt-1 text-xl font-bold font-mono text-slate-800 dark:text-slate-200">
              {content.missing_banners_count}
            </div>
            <span className="text-[10px] text-slate-400">Hero headers</span>
          </div>

          {/* Missing Descriptions */}
          <div className="rounded-xl border border-slate-200/60 dark:border-white/[0.06] bg-slate-50/50 dark:bg-slate-900/30 p-3.5">
            <span className="text-[10px] font-mono uppercase text-slate-400 block">Missing Synopses</span>
            <div className="mt-1 text-xl font-bold font-mono text-slate-800 dark:text-slate-200">
              {content.missing_descriptions_count}
            </div>
            <span className="text-[10px] text-slate-400">Plot descriptions</span>
          </div>

          {/* Missing Episodes */}
          <div className="rounded-xl border border-slate-200/60 dark:border-white/[0.06] bg-slate-50/50 dark:bg-slate-900/30 p-3.5">
            <span className="text-[10px] font-mono uppercase text-slate-400 block">0 Episodes</span>
            <div className="mt-1 text-xl font-bold font-mono text-slate-800 dark:text-slate-200">
              {content.missing_episodes_count}
            </div>
            <span className="text-[10px] text-slate-400">Unpopulated episode lists</span>
          </div>

          {/* Missing Characters */}
          <div className="rounded-xl border border-slate-200/60 dark:border-white/[0.06] bg-slate-50/50 dark:bg-slate-900/30 p-3.5">
            <span className="text-[10px] font-mono uppercase text-slate-400 block">0 Characters</span>
            <div className="mt-1 text-xl font-bold font-mono text-slate-800 dark:text-slate-200">
              {content.missing_characters_count}
            </div>
            <span className="text-[10px] text-slate-400">Missing cast data</span>
          </div>

          {/* Missing Relations */}
          <div className="rounded-xl border border-slate-200/60 dark:border-white/[0.06] bg-slate-50/50 dark:bg-slate-900/30 p-3.5">
            <span className="text-[10px] font-mono uppercase text-slate-400 block">0 Relations</span>
            <div className="mt-1 text-xl font-bold font-mono text-slate-800 dark:text-slate-200">
              {content.missing_relations_count}
            </div>
            <span className="text-[10px] text-slate-400">Prequels / sequels</span>
          </div>
        </div>
      </div>

      {/* External Data Sync Pipeline Status */}
      <div className="rounded-2xl border border-slate-200/80 dark:border-white/[0.08] bg-white dark:bg-[#141b29] p-5 shadow-xs">
        <div className="flex items-center justify-between mb-4">
          <div className="flex items-center gap-2">
            <IconSync size={16} className="text-orange-500" />
            <h3 className="text-sm font-bold text-slate-900 dark:text-white">
              Upstream Data Sync & Provider Health
            </h3>
          </div>
          {onNavigateToSync && (
            <button
              onClick={onNavigateToSync}
              className="inline-flex items-center gap-1 text-xs font-semibold text-orange-600 dark:text-orange-400 hover:underline"
            >
              <span>Sync Dashboard</span>
              <IconArrowRight className="h-3 w-3" />
            </button>
          )}
        </div>

        <div className="grid grid-cols-1 sm:grid-cols-3 gap-3 text-xs">
          <div className="rounded-xl border border-slate-200/60 dark:border-white/[0.06] bg-slate-50/50 dark:bg-slate-900/40 p-3.5">
            <span className="text-[10px] uppercase font-mono text-slate-400 block">Last Job Status</span>
            <span className="mt-1 font-bold font-mono text-sm text-slate-800 dark:text-slate-200 block">
              {content.sync_health.last_sync_status}
            </span>
            <span className="text-[10px] text-slate-400">
              {content.sync_health.last_sync_at
                ? new Date(content.sync_health.last_sync_at).toLocaleString()
                : 'Never executed'}
            </span>
          </div>

          <div className="rounded-xl border border-slate-200/60 dark:border-white/[0.06] bg-slate-50/50 dark:bg-slate-900/40 p-3.5">
            <span className="text-[10px] uppercase font-mono text-slate-400 block">AniList GraphQL API</span>
            <span className="mt-1 font-bold font-mono text-sm text-emerald-500 block">
              {content.sync_health.anilist_api}
            </span>
            <span className="text-[10px] text-slate-400">Primary metadata pipeline</span>
          </div>

          <div className="rounded-xl border border-slate-200/60 dark:border-white/[0.06] bg-slate-50/50 dark:bg-slate-900/40 p-3.5">
            <span className="text-[10px] uppercase font-mono text-slate-400 block">Jikan / MyAnimeList API</span>
            <span className="mt-1 font-bold font-mono text-sm text-emerald-500 block">
              {content.sync_health.jikan_api}
            </span>
            <span className="text-[10px] text-slate-400">Secondary fallback provider</span>
          </div>
        </div>
      </div>
    </div>
  );
};
