import React, { useState, useEffect } from 'react';
import { CustomSelect } from '../CustomDropdown';
import { AppDialog } from '../ui/AppDialog';
import { useConfirm } from '../ConfirmModal';
import {
  IconGauge,
  IconRefresh,
  IconTrash,
} from '../MinimalistIcons';
import { STUDIO_PLATFORMS, renderPlatformIcon } from './studioUtils';
import type {
  PerformanceMetricsResponse,
  ContentPerformanceMetric,
  ContentPlatform,
  GeneratedContentItem,
} from '../../types/admin';

interface PerformanceInsightsTabProps {
  data?: PerformanceMetricsResponse;
  availableDrafts?: GeneratedContentItem[];
  days: number;
  onDaysChange: (days: number) => void;
  isLoading: boolean;
  onRefresh: () => void;
  onRecordMetric: (metric: Partial<ContentPerformanceMetric>) => void;
  onDeleteMetric?: (id: number) => Promise<void>;
  onToast: (msg: string, type?: 'success' | 'error') => void;
}

export const PerformanceInsightsTab: React.FC<PerformanceInsightsTabProps> = ({
  data,
  availableDrafts = [],
  days,
  onDaysChange,
  isLoading,
  onRefresh,
  onRecordMetric,
  onDeleteMetric,
  onToast,
}) => {
  const confirm = useConfirm();
  const [recordModalOpen, setRecordModalOpen] = useState<boolean>(false);

  // New metric form state
  const [selectedDraftId, setSelectedDraftId] = useState<number>(availableDrafts[0]?.id || 0);
  const [metricPlatform, setMetricPlatform] = useState<ContentPlatform>(
    availableDrafts[0]?.platform || 'youtube'
  );
  const [metricViews, setMetricViews] = useState<number>(10000);
  const [metricRetention, setMetricRetention] = useState<number>(72.5);
  const [metricCtr, setMetricCtr] = useState<number>(8.4);
  const [metricEngagement, setMetricEngagement] = useState<number>(14.2);
  const [metricLikes, setMetricLikes] = useState<number>(0);
  const [metricComments, setMetricComments] = useState<number>(0);
  const [metricShares, setMetricShares] = useState<number>(0);
  const [metricSaves, setMetricSaves] = useState<number>(0);

  useEffect(() => {
    const exists = availableDrafts.some((d) => d.id === selectedDraftId);
    if ((!selectedDraftId || !exists) && availableDrafts.length > 0) {
      setSelectedDraftId(availableDrafts[0].id);
      setMetricPlatform(availableDrafts[0].platform);
    } else if (availableDrafts.length === 0) {
      setSelectedDraftId(0);
    }
  }, [availableDrafts, selectedDraftId]);

  const handleCreateMetric = (e: React.FormEvent) => {
    e.preventDefault();
    if (!selectedDraftId) {
      onToast('Create and save a content draft before logging performance metrics', 'error');
      return;
    }
    if (metricViews < 0 || metricLikes < 0 || metricComments < 0 || metricShares < 0 || metricSaves < 0) {
      onToast('Counts cannot be negative', 'error');
      return;
    }
    if (
      metricRetention < 0 || metricRetention > 100 ||
      metricCtr < 0 || metricCtr > 100 ||
      metricEngagement < 0 || metricEngagement > 100
    ) {
      onToast('Percentage metrics must be between 0% and 100%', 'error');
      return;
    }
    const chosenDraft = availableDrafts.find((d) => d.id === selectedDraftId);
    onRecordMetric({
      content_id: selectedDraftId,
      content_title: chosenDraft?.title,
      platform: metricPlatform,
      views: metricViews,
      likes: metricLikes,
      comments: metricComments,
      shares: metricShares,
      saves: metricSaves,
      retention_rate: metricRetention,
      ctr: metricCtr,
      engagement_rate: metricEngagement,
      recorded_at: new Date().toISOString(),
    });
    setRecordModalOpen(false);
  };

  const aggregates = data?.aggregates || {
    total_views: 0,
    avg_retention_rate: 0,
    avg_ctr: 0,
    avg_engagement_rate: 0,
    platform_breakdown: {},
    style_performance: {},
  };

  const items = data?.items || [];

  return (
    <div className="space-y-6">
      {/* Top Header & Range Bar */}
      <div className="flex flex-col gap-4 sm:flex-row sm:items-center sm:justify-between rounded-2xl border border-slate-200/80 dark:border-white/[0.08] bg-white/70 dark:bg-[#141b29]/80 p-5 backdrop-blur-md shadow-xs">
        <div>
          <div className="flex items-center gap-2">
            <div className="flex h-8 w-8 items-center justify-center rounded-xl bg-emerald-500/10 text-emerald-600 dark:text-emerald-400">
              <IconGauge size={18} />
            </div>
            <h2 className="text-base font-bold text-slate-900 dark:text-white">
              Creative Performance Insights &amp; Style Feedback Loop
            </h2>
          </div>
          <p className="mt-1 text-xs text-slate-500 dark:text-slate-400">
            Real performance telemetry measuring retention, click-through-rates, and high-converting title styles
          </p>
        </div>

        <div className="flex items-center gap-2">
          <div className="flex items-center rounded-xl border border-slate-200 dark:border-white/10 bg-slate-100/80 dark:bg-slate-900/80 p-1">
            {[7, 14, 30, 90].map((d) => (
              <button
                key={d}
                onClick={() => onDaysChange(d)}
                className={`rounded-lg px-2.5 py-1 text-xs font-semibold transition-all ${
                  days === d
                    ? 'bg-emerald-600 text-white shadow-xs'
                    : 'text-slate-600 dark:text-slate-400 hover:text-slate-900 dark:hover:text-white'
                }`}
              >
                {d}D
              </button>
            ))}
          </div>

          <button
            type="button"
            onClick={onRefresh}
            disabled={isLoading}
            className="inline-flex items-center gap-1 rounded-xl border border-slate-200 dark:border-white/10 bg-white dark:bg-slate-900 px-2.5 py-2 text-xs font-semibold text-slate-700 dark:text-slate-300 hover:bg-slate-50 dark:hover:bg-slate-800 transition disabled:opacity-50"
            aria-label="Refresh performance metrics"
          >
            <IconRefresh size={13} className={isLoading ? 'animate-spin' : ''} />
          </button>

          <button
            onClick={() => setRecordModalOpen(true)}
            className="inline-flex items-center gap-1.5 rounded-xl bg-emerald-600 px-3.5 py-2 text-xs font-semibold text-white shadow-xs hover:bg-emerald-500 transition"
          >
            <span>Log Metrics</span>
          </button>
        </div>
      </div>

      {/* Aggregate Stat Metric Cards */}
      <div className="grid grid-cols-1 sm:grid-cols-2 lg:grid-cols-4 gap-4">
        <div className="rounded-2xl border border-slate-200/80 dark:border-white/[0.08] bg-white/70 dark:bg-[#141b29]/80 p-5 backdrop-blur-md shadow-xs">
          <div className="text-xs font-semibold text-slate-500 uppercase tracking-wider">
            Total Multi-Platform Views
          </div>
          <div className="mt-2 text-2xl font-bold font-mono text-slate-900 dark:text-white">
            {aggregates.total_views.toLocaleString()}
          </div>
          <div className="mt-1 text-xs text-emerald-600 dark:text-emerald-400 font-medium">
            Across active distribution channels
          </div>
        </div>

        <div className="rounded-2xl border border-slate-200/80 dark:border-white/[0.08] bg-white/70 dark:bg-[#141b29]/80 p-5 backdrop-blur-md shadow-xs">
          <div className="text-xs font-semibold text-slate-500 uppercase tracking-wider">
            Average Watch Retention
          </div>
          <div className="mt-2 text-2xl font-bold font-mono text-slate-900 dark:text-white">
            {aggregates.avg_retention_rate}%
          </div>
          <div className="mt-1 text-xs text-emerald-600 dark:text-emerald-400 font-medium">
            {items.length > 0 ? `Across ${items.length} tracked entries (${days}d window)` : `Window: last ${days} days`}
          </div>
        </div>

        <div className="rounded-2xl border border-slate-200/80 dark:border-white/[0.08] bg-white/70 dark:bg-[#141b29]/80 p-5 backdrop-blur-md shadow-xs">
          <div className="text-xs font-semibold text-slate-500 uppercase tracking-wider">
            Avg Click-Through-Rate (CTR)
          </div>
          <div className="mt-2 text-2xl font-bold font-mono text-slate-900 dark:text-white">
            {aggregates.avg_ctr}%
          </div>
          <div className="mt-1 text-xs text-slate-500 dark:text-slate-400 font-medium">
            {Object.keys(aggregates.style_performance || {}).length > 0
              ? `Top style: ${
                  Object.entries(aggregates.style_performance).sort(
                    (a, b) => (b[1]?.avg_ctr ?? 0) - (a[1]?.avg_ctr ?? 0)
                  )[0]?.[0] || 'N/A'
                }`
              : 'Measured impression-to-view ratio'}
          </div>
        </div>

        <div className="rounded-2xl border border-slate-200/80 dark:border-white/[0.08] bg-white/70 dark:bg-[#141b29]/80 p-5 backdrop-blur-md shadow-xs">
          <div className="text-xs font-semibold text-slate-500 uppercase tracking-wider">
            Avg Engagement Rate
          </div>
          <div className="mt-2 text-2xl font-bold font-mono text-slate-900 dark:text-white">
            {aggregates.avg_engagement_rate}%
          </div>
          <div className="mt-1 text-xs text-purple-600 dark:text-purple-400 font-medium">
            Likes, comments &amp; bookmarks
          </div>
        </div>
      </div>

      {/* Two Column Analysis: Title Style Performance & Platform Efficiency */}
      <div className="grid grid-cols-1 lg:grid-cols-2 gap-6">
        {/* Title Style CTR Leaderboard */}
        <div className="rounded-2xl border border-slate-200/80 dark:border-white/[0.08] bg-white/70 dark:bg-[#141b29]/80 p-5 backdrop-blur-md shadow-xs space-y-4">
          <div className="flex items-center justify-between pb-2 border-b border-slate-200/80 dark:border-white/[0.08]">
            <h3 className="text-sm font-bold text-slate-900 dark:text-white">
              9-Style Title CTR Conversion Efficiency
            </h3>
            <span className="text-xs text-slate-400">Ranked by real CTR %</span>
          </div>

          <div className="space-y-3">
            {Object.keys(aggregates.style_performance).length === 0 ? (
              <div className="py-6 text-center text-xs text-slate-500 dark:text-slate-400">
                No headline or style CTR telemetry recorded yet.
              </div>
            ) : (
              Object.entries(aggregates.style_performance)
                .sort(([, a], [, b]) => b.avg_ctr - a.avg_ctr)
                .map(([style, stat], idx) => (
                  <div key={style} className="space-y-1">
                    <div className="flex items-center justify-between text-xs">
                      <div className="flex items-center gap-2">
                        <span className="font-mono text-slate-400 font-bold">#{idx + 1}</span>
                        <span className="font-semibold text-slate-800 dark:text-slate-200 capitalize">
                          {style.replace('_', ' ')}
                        </span>
                      </div>
                      <div className="flex items-center gap-2 font-mono">
                        <span className="font-bold text-emerald-600 dark:text-emerald-400">
                          {stat.avg_ctr}% CTR
                        </span>
                        <span className="text-[10px] text-slate-400">({stat.count} samples)</span>
                      </div>
                    </div>
                    <div className="h-2 w-full bg-slate-100 dark:bg-white/10 rounded-full overflow-hidden">
                      <div
                        className="h-full bg-emerald-500 rounded-full transition-all duration-500"
                        style={{ width: `${Math.min(100, stat.avg_ctr * 9)}%` }}
                      />
                    </div>
                  </div>
                ))
            )}
          </div>
        </div>

        {/* Platform Engagement Breakdown */}
        <div className="rounded-2xl border border-slate-200/80 dark:border-white/[0.08] bg-white/70 dark:bg-[#141b29]/80 p-5 backdrop-blur-md shadow-xs space-y-4">
          <div className="flex items-center justify-between pb-2 border-b border-slate-200/80 dark:border-white/[0.08]">
            <h3 className="text-sm font-bold text-slate-900 dark:text-white">
              Platform Distribution Breakdown
            </h3>
            <span className="text-xs text-slate-400">Engagement &amp; Reach</span>
          </div>

          <div className="space-y-3">
            {Object.keys(aggregates.platform_breakdown).length === 0 ? (
              <div className="py-6 text-center text-xs text-slate-500 dark:text-slate-400">
                No multi-platform distribution telemetry recorded yet.
              </div>
            ) : (
              Object.entries(aggregates.platform_breakdown).map(([plt, stat]) => (
                <div
                  key={plt}
                  className="rounded-xl border border-slate-200/80 dark:border-white/[0.08] bg-slate-50 dark:bg-white/[0.02] p-3.5 flex items-center justify-between"
                >
                  <div className="flex items-center gap-2.5">
                    <div className="p-2 rounded-lg bg-white dark:bg-slate-800 border border-slate-200 dark:border-white/10">
                      {renderPlatformIcon(plt as ContentPlatform)}
                    </div>
                    <div>
                      <div className="text-xs font-bold text-slate-900 dark:text-white capitalize">
                        {plt.replace('_', ' ')}
                      </div>
                      <div className="text-[11px] text-slate-400 font-mono">
                        {stat.views.toLocaleString()} views
                      </div>
                    </div>
                  </div>

                  <div className="text-right">
                    <div className="font-mono text-xs font-bold text-purple-600 dark:text-purple-400">
                      {stat.engagement_rate}%
                    </div>
                    <div className="text-[10px] text-slate-400">Engagement</div>
                  </div>
                </div>
              ))
            )}
          </div>
        </div>
      </div>

      {/* Published Content Performance Log Table */}
      <div className="rounded-2xl border border-slate-200/80 dark:border-white/[0.08] bg-white/70 dark:bg-[#141b29]/80 p-5 backdrop-blur-md shadow-xs space-y-4">
        <h3 className="text-sm font-bold text-slate-900 dark:text-white">
          Detailed Performance Log
        </h3>

        <div className="overflow-x-auto">
          <table className="w-full text-left text-xs">
            <thead className="border-b border-slate-200/80 dark:border-white/[0.08] text-slate-400 uppercase tracking-wider text-[10px] font-bold">
              <tr>
                <th className="pb-2">Content Item</th>
                <th className="pb-2">Platform</th>
                <th className="pb-2 text-right">Views</th>
                <th className="pb-2 text-right">Retention</th>
                <th className="pb-2 text-right">CTR</th>
                <th className="pb-2 text-right">Engagement</th>
                {onDeleteMetric && <th className="pb-2 text-right">Actions</th>}
              </tr>
            </thead>
            <tbody className="divide-y divide-slate-200/60 dark:divide-white/[0.05]">
              {items.length === 0 ? (
                <tr>
                  <td colSpan={onDeleteMetric ? 7 : 6} className="py-8 text-center text-xs text-slate-500 dark:text-slate-400">
                    No content performance telemetry recorded yet. Click &quot;Log Metrics&quot; above to record views and engagement.
                  </td>
                </tr>
              ) : (
                items.map((m) => (
                  <tr key={m.id} className="hover:bg-slate-50/50 dark:hover:bg-white/[0.02]">
                    <td className="py-3 font-semibold text-slate-800 dark:text-slate-200 max-w-xs truncate">
                      {m.content_title || `Content Item #${m.content_id}`}
                    </td>
                    <td className="py-3">
                      <span className="inline-flex items-center gap-1.5 capitalize">
                        {renderPlatformIcon(m.platform)}
                        <span>{m.platform.replace('_', ' ')}</span>
                      </span>
                    </td>
                    <td className="py-3 text-right font-mono font-bold text-slate-900 dark:text-white">
                      {m.views.toLocaleString()}
                    </td>
                    <td className="py-3 text-right font-mono text-emerald-600 dark:text-emerald-400">
                      {m.retention_rate}%
                    </td>
                    <td className="py-3 text-right font-mono text-sky-600 dark:text-sky-400">
                      {m.ctr}%
                    </td>
                    <td className="py-3 text-right font-mono text-purple-600 dark:text-purple-400">
                      {m.engagement_rate}%
                    </td>
                    {onDeleteMetric && (
                      <td className="py-3 text-right">
                        <button
                          type="button"
                          onClick={async () => {
                            const ok = await confirm({
                              title: 'Delete Metric Snapshot?',
                              message: `Remove logged telemetry entry for "${m.content_title || `Content #${m.content_id}`}"?`,
                              confirmLabel: 'Delete',
                              variant: 'danger',
                            });
                            if (ok) {
                              await onDeleteMetric(m.id);
                            }
                          }}
                          className="p-1 rounded-lg text-slate-400 hover:text-rose-500 hover:bg-rose-500/10 transition"
                          aria-label="Delete metric snapshot"
                        >
                          <IconTrash size={13} />
                        </button>
                      </td>
                    )}
                  </tr>
                ))
              )}
            </tbody>
          </table>
        </div>
      </div>

      {/* Record Metric Modal */}
      <AppDialog
        open={recordModalOpen}
        onClose={() => setRecordModalOpen(false)}
        title="Log Performance Metric"
        icon={<IconGauge size={16} />}
        maxWidthClass="max-w-md"
      >
        <form onSubmit={handleCreateMetric} className="space-y-4 text-xs">
          <div className="space-y-1">
            <label className="font-bold uppercase tracking-wider text-slate-500">
              Target Content Draft
            </label>
            {availableDrafts.length === 0 ? (
              <p className="text-[11px] text-amber-500 py-1.5">
                No saved drafts in Content Library yet. Save a draft first before logging metrics.
              </p>
            ) : (
              <CustomSelect
                value={String(selectedDraftId)}
                onChange={(val) => {
                  const nextId = Number(val);
                  setSelectedDraftId(nextId);
                  const d = availableDrafts.find((x) => x.id === nextId);
                  if (d) setMetricPlatform(d.platform);
                }}
                size="md"
                searchable={availableDrafts.length > 6}
                className="w-full"
                options={availableDrafts.map((d) => ({
                  value: String(d.id),
                  label: d.title,
                  hint: d.platform,
                }))}
              />
            )}
          </div>

          <div className="space-y-1">
            <label className="font-bold uppercase tracking-wider text-slate-500">Platform</label>
            <CustomSelect
              value={metricPlatform}
              onChange={(val) => setMetricPlatform(val as ContentPlatform)}
              size="md"
              className="w-full"
              options={STUDIO_PLATFORMS.map((p) => ({
                value: p.id,
                label: p.shortLabel,
              }))}
            />
          </div>

          <div className="grid grid-cols-2 gap-3">
            <div className="space-y-1">
              <label htmlFor="perf-metric-views" className="font-bold uppercase tracking-wider text-slate-500">Views</label>
              <input
                id="perf-metric-views"
                type="number"
                min={0}
                value={metricViews}
                onChange={(e) => setMetricViews(Number(e.target.value))}
                className="w-full rounded-xl border border-slate-200 dark:border-white/10 bg-white dark:bg-slate-900 p-2.5 text-xs font-mono"
              />
            </div>
            <div className="space-y-1">
              <label htmlFor="perf-metric-retention" className="font-bold uppercase tracking-wider text-slate-500">
                Retention %
              </label>
              <input
                id="perf-metric-retention"
                type="number"
                min={0}
                max={100}
                step="0.1"
                value={metricRetention}
                onChange={(e) => setMetricRetention(Number(e.target.value))}
                className="w-full rounded-xl border border-slate-200 dark:border-white/10 bg-white dark:bg-slate-900 p-2.5 text-xs font-mono"
              />
            </div>
          </div>

          <div className="grid grid-cols-2 gap-3">
            <div className="space-y-1">
              <label htmlFor="perf-metric-ctr" className="font-bold uppercase tracking-wider text-slate-500">CTR %</label>
              <input
                id="perf-metric-ctr"
                type="number"
                min={0}
                max={100}
                step="0.1"
                value={metricCtr}
                onChange={(e) => setMetricCtr(Number(e.target.value))}
                className="w-full rounded-xl border border-slate-200 dark:border-white/10 bg-white dark:bg-slate-900 p-2.5 text-xs font-mono"
              />
            </div>
            <div className="space-y-1">
              <label htmlFor="perf-metric-engagement" className="font-bold uppercase tracking-wider text-slate-500">
                Engagement % (0 = auto)
              </label>
              <input
                id="perf-metric-engagement"
                type="number"
                min={0}
                max={100}
                step="0.1"
                value={metricEngagement}
                onChange={(e) => setMetricEngagement(Number(e.target.value))}
                className="w-full rounded-xl border border-slate-200 dark:border-white/10 bg-white dark:bg-slate-900 p-2.5 text-xs font-mono"
              />
            </div>
          </div>

          <div className="grid grid-cols-4 gap-2">
            <div className="space-y-1">
              <label htmlFor="perf-metric-likes" className="text-[10px] font-bold uppercase text-slate-500">Likes</label>
              <input
                id="perf-metric-likes"
                type="number"
                min={0}
                value={metricLikes}
                onChange={(e) => setMetricLikes(Number(e.target.value))}
                className="w-full rounded-lg border border-slate-200 dark:border-white/10 bg-white dark:bg-slate-900 p-2 text-xs font-mono"
              />
            </div>
            <div className="space-y-1">
              <label htmlFor="perf-metric-comments" className="text-[10px] font-bold uppercase text-slate-500">Comments</label>
              <input
                id="perf-metric-comments"
                type="number"
                min={0}
                value={metricComments}
                onChange={(e) => setMetricComments(Number(e.target.value))}
                className="w-full rounded-lg border border-slate-200 dark:border-white/10 bg-white dark:bg-slate-900 p-2 text-xs font-mono"
              />
            </div>
            <div className="space-y-1">
              <label htmlFor="perf-metric-shares" className="text-[10px] font-bold uppercase text-slate-500">Shares</label>
              <input
                id="perf-metric-shares"
                type="number"
                min={0}
                value={metricShares}
                onChange={(e) => setMetricShares(Number(e.target.value))}
                className="w-full rounded-lg border border-slate-200 dark:border-white/10 bg-white dark:bg-slate-900 p-2 text-xs font-mono"
              />
            </div>
            <div className="space-y-1">
              <label htmlFor="perf-metric-saves" className="text-[10px] font-bold uppercase text-slate-500">Saves</label>
              <input
                id="perf-metric-saves"
                type="number"
                min={0}
                value={metricSaves}
                onChange={(e) => setMetricSaves(Number(e.target.value))}
                className="w-full rounded-lg border border-slate-200 dark:border-white/10 bg-white dark:bg-slate-900 p-2 text-xs font-mono"
              />
            </div>
          </div>

          <div className="pt-3 border-t border-slate-200/80 dark:border-white/[0.08] flex items-center justify-end gap-2">
            <button
              type="button"
              onClick={() => setRecordModalOpen(false)}
              className="rounded-xl border border-slate-200 dark:border-white/10 px-4 py-2 text-xs font-semibold"
            >
              Cancel
            </button>
            <button
              type="submit"
              disabled={availableDrafts.length === 0}
              className="rounded-xl bg-emerald-600 px-4 py-2 text-xs font-semibold text-white shadow-xs hover:bg-emerald-500 transition disabled:opacity-50"
            >
              Record
            </button>
          </div>
        </form>
      </AppDialog>
    </div>
  );
};
