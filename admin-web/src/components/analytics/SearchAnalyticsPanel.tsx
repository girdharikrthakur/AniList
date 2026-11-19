import React from 'react';
import {
  IconSearchMinimal,
  IconSearchOff,
  IconArrowRight,
  IconTarget,
  IconSliders,
} from '../MinimalistIcons';
import type { SearchAnalyticsResponse } from '../../types/admin';

interface SearchAnalyticsPanelProps {
  search?: SearchAnalyticsResponse;
  isLoading: boolean;
  onNavigateToCatalog?: () => void;
}

export const SearchAnalyticsPanel: React.FC<SearchAnalyticsPanelProps> = ({
  search,
  isLoading,
  onNavigateToCatalog,
}) => {
  if (isLoading) {
    return (
      <div className="flex h-64 items-center justify-center text-xs text-slate-400">
        Loading search intelligence...
      </div>
    );
  }

  if (!search) {
    return (
      <div className="flex h-64 items-center justify-center text-xs text-slate-400">
        No search analytics available for the selected period.
      </div>
    );
  }

  const filterEntries = Object.entries(search.filter_usage || {});

  return (
    <div className="space-y-6">
      {/* Search KPI Cards */}
      <div className="grid grid-cols-2 gap-3 sm:grid-cols-5">
        <div className="rounded-xl border border-slate-200/80 dark:border-white/[0.08] bg-white dark:bg-[#141b29] p-4">
          <div className="flex items-center justify-between text-xs text-slate-500 dark:text-slate-400">
            <span>Total Searches</span>
            <IconSearchMinimal size={14} className="text-orange-500" />
          </div>
          <div className="mt-2 text-xl font-bold tracking-tight">
            {search.total_searches.toLocaleString()}
          </div>
          <p className="mt-1 text-[11px] text-slate-400">Queries executed</p>
        </div>

        <div className="rounded-xl border border-slate-200/80 dark:border-white/[0.08] bg-white dark:bg-[#141b29] p-4">
          <div className="flex items-center justify-between text-xs text-slate-500 dark:text-slate-400">
            <span>Unique Queries</span>
            <IconTarget size={14} className="text-sky-500" />
          </div>
          <div className="mt-2 text-xl font-bold tracking-tight text-sky-600 dark:text-sky-400">
            {search.unique_query_count.toLocaleString()}
          </div>
          <p className="mt-1 text-[11px] text-slate-400">Distinct query phrases</p>
        </div>

        <div className="rounded-xl border border-slate-200/80 dark:border-white/[0.08] bg-white dark:bg-[#141b29] p-4">
          <div className="flex items-center justify-between text-xs text-slate-500 dark:text-slate-400">
            <span>Zero-Result Rate</span>
            <IconSearchOff size={14} className="text-rose-500" />
          </div>
          <div className={`mt-2 text-xl font-bold tracking-tight ${search.zero_result_rate_pct > 15 ? 'text-rose-600 dark:text-rose-400' : 'text-slate-800 dark:text-slate-200'}`}>
            {search.zero_result_rate_pct}%
          </div>
          <p className="mt-1 text-[11px] text-slate-400">Queries returning 0 hits</p>
        </div>

        <div className="rounded-xl border border-slate-200/80 dark:border-white/[0.08] bg-white dark:bg-[#141b29] p-4">
          <div className="flex items-center justify-between text-xs text-slate-500 dark:text-slate-400">
            <span>Abandonment Rate</span>
            <IconSearchOff size={14} className="text-amber-500" />
          </div>
          <div className="mt-2 text-xl font-bold tracking-tight text-amber-600 dark:text-amber-400">
            {search.abandonment_rate_pct}%
          </div>
          <p className="mt-1 text-[11px] text-slate-400">No clicks after search</p>
        </div>

        <div className="rounded-xl border border-slate-200/80 dark:border-white/[0.08] bg-white dark:bg-[#141b29] p-4">
          <div className="flex items-center justify-between text-xs text-slate-500 dark:text-slate-400">
            <span>Overall CTR</span>
            <IconTarget size={14} className="text-emerald-500" />
          </div>
          <div className="mt-2 text-xl font-bold tracking-tight text-emerald-600 dark:text-emerald-400">
            {search.overall_ctr_pct}%
          </div>
          <p className="mt-1 text-[11px] text-slate-400">Result click conversion</p>
        </div>
      </div>

      {/* Row 1: Top Search Queries & Zero-Result Gaps */}
      <div className="grid grid-cols-1 gap-6 lg:grid-cols-2">
        {/* Top Search Queries */}
        <div className="rounded-2xl border border-slate-200/80 dark:border-white/[0.08] bg-white dark:bg-[#141b29] p-5 shadow-xs">
          <div className="mb-4">
            <h3 className="text-sm font-bold text-slate-900 dark:text-white">
              Audience Search Volume & CTR
            </h3>
            <p className="text-xs text-slate-500 dark:text-slate-400">
              Most frequent search queries, conversion rates, and average clicked result position
            </p>
          </div>

          {search.top_searches.length === 0 ? (
            <div className="py-8 text-center text-xs text-slate-400">No search logs recorded yet.</div>
          ) : (
            <div className="space-y-3">
              {search.top_searches.map((item, idx) => {
                const max = search.top_searches[0]?.searches || 1;
                const pct = Math.max(8, Math.round((item.searches / max) * 100));
                return (
                  <div key={item.query} className="space-y-1">
                    <div className="flex items-center justify-between text-xs">
                      <span className="font-semibold text-slate-800 dark:text-slate-200">
                        #{idx + 1} &ldquo;{item.query}&rdquo;
                      </span>
                      <div className="flex items-center gap-2 font-mono text-[11px]">
                        <span className="text-slate-500 dark:text-slate-400">{item.searches} queries</span>
                        <span className="rounded bg-emerald-500/10 px-1.5 py-0.2 text-emerald-500 font-semibold">
                          {item.ctr_percent}% CTR
                        </span>
                        {item.avg_clicked_rank && (
                          <span className="text-slate-400">
                            (Avg #{item.avg_clicked_rank.toFixed(1)})
                          </span>
                        )}
                      </div>
                    </div>
                    <div className="h-2 w-full overflow-hidden rounded-full bg-slate-100 dark:bg-slate-800">
                      <div
                        className="h-full rounded-full bg-orange-600 transition-all duration-500"
                        style={{ width: `${pct}%` }}
                      />
                    </div>
                  </div>
                );
              })}
            </div>
          )}
        </div>

        {/* Zero-Result Search Discovery Gaps */}
        <div className="rounded-2xl border border-slate-200/80 dark:border-white/[0.08] bg-white dark:bg-[#141b29] p-5 shadow-xs">
          <div className="flex items-center justify-between mb-4">
            <div>
              <h3 className="text-sm font-bold text-slate-900 dark:text-white">
                Zero-Result Search Discovery Gaps
              </h3>
              <p className="text-xs text-slate-500 dark:text-slate-400">
                Anime titles users searched for that produced 0 results
              </p>
            </div>
            {onNavigateToCatalog && (
              <button
                onClick={onNavigateToCatalog}
                className="inline-flex items-center gap-1 text-xs font-semibold text-orange-600 dark:text-orange-400 hover:underline"
              >
                <span>Import via Catalog</span>
                <IconArrowRight className="h-3 w-3" />
              </button>
            )}
          </div>

          <div className="divide-y divide-slate-100 dark:divide-white/[0.05] overflow-hidden rounded-xl border border-slate-200/80 dark:border-white/[0.08]">
            {search.zero_result_queries.length === 0 ? (
              <p className="p-6 text-center text-xs text-slate-400">
                Great job! No unresolved zero-result searches found.
              </p>
            ) : (
              search.zero_result_queries.slice(0, 7).map((item) => (
                <div key={item.query} className="flex items-center justify-between p-3 text-xs">
                  <div className="min-w-0 pr-3">
                    <span className="font-mono text-slate-800 dark:text-slate-200 font-semibold truncate block">
                      &ldquo;{item.query}&rdquo;
                    </span>
                    <span className="text-[10px] text-slate-400">
                      Last missed: {new Date(item.last_searched_at).toLocaleDateString()}
                    </span>
                  </div>
                  <span className="shrink-0 rounded-md bg-rose-500/10 px-2 py-0.5 text-[11px] font-bold text-rose-500">
                    {item.hits} misses
                  </span>
                </div>
              ))
            )}
          </div>
        </div>
      </div>

      {/* Row 2: Search Filters Used */}
      {filterEntries.length > 0 && (
        <div className="rounded-2xl border border-slate-200/80 dark:border-white/[0.08] bg-white dark:bg-[#141b29] p-5 shadow-xs">
          <div className="flex items-center gap-2 mb-3">
            <IconSliders size={16} className="text-orange-500" />
            <h3 className="text-sm font-bold text-slate-900 dark:text-white">
              Filter Facets Adopted by Searchers
            </h3>
          </div>
          <div className="grid grid-cols-2 sm:grid-cols-3 md:grid-cols-4 gap-3">
            {filterEntries.map(([facet, hits]) => (
              <div
                key={facet}
                className="flex items-center justify-between rounded-xl border border-slate-200/60 dark:border-white/[0.05] bg-slate-50/50 dark:bg-slate-900/40 p-3 text-xs"
              >
                <span className="font-semibold text-slate-800 dark:text-slate-200">{facet}</span>
                <span className="font-mono font-semibold text-orange-600 dark:text-orange-400">{hits} uses</span>
              </div>
            ))}
          </div>
        </div>
      )}
    </div>
  );
};
