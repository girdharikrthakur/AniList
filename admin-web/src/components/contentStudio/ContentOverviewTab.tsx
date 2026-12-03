import React from 'react';
import {
  IconFlame,
  IconCompass,
  IconPosts,
  IconCalendar,
  IconGauge,
  IconArrowRight,
  IconRefresh,
  IconPlus,
  IconCheckCircle,
  IconLayers,
  IconExplainability,
  IconPlatformYoutube,
  IconPlatformTikTok,
  IconPlatformInstagram,
  IconPlatformX,
  IconPlatformCarousel,
} from '../MinimalistIcons';
import type {
  ContentStudioOverviewStats,
  ContentOpportunity,
  GeneratedContentItem,
  ContentPlatform,
  ContentStatus,
} from '../../types/admin';

interface ContentOverviewTabProps {
  stats?: ContentStudioOverviewStats;
  opportunities: ContentOpportunity[];
  drafts: GeneratedContentItem[];
  isLoading: boolean;
  onRefresh: () => void;
  onScanOpportunities: () => void;
  isScanning: boolean;
  onSelectTab: (tab: string) => void;
  onSelectOpportunity: (opportunity: ContentOpportunity) => void;
  onSelectDraft: (draft: GeneratedContentItem) => void;
  onToast: (msg: string, type?: 'success' | 'error') => void;
}

export const ContentOverviewTab: React.FC<ContentOverviewTabProps> = ({
  stats,
  opportunities,
  drafts,
  isLoading,
  onRefresh,
  onScanOpportunities,
  isScanning,
  onSelectTab,
  onSelectOpportunity,
  onSelectDraft,
  onToast,
}) => {
  const topOpportunities = opportunities.slice(0, 4);
  const recentDrafts = drafts.slice(0, 5);

  const getPlatformIcon = (platform: ContentPlatform) => {
    switch (platform) {
      case 'youtube':
        return <IconPlatformYoutube className="h-4 w-4 text-red-500" />;
      case 'shorts':
      case 'tiktok':
        return <IconPlatformTikTok className="h-4 w-4 text-cyan-400" />;
      case 'reels':
        return <IconPlatformInstagram className="h-4 w-4 text-pink-500" />;
      case 'x_thread':
      case 'facebook':
        return <IconPlatformX className="h-4 w-4 text-slate-400" />;
      case 'carousel':
        return <IconPlatformCarousel className="h-4 w-4 text-amber-500" />;
      default:
        return <IconLayers className="h-4 w-4 text-slate-400" />;
    }
  };

  const getStatusBadge = (status: ContentStatus) => {
    switch (status) {
      case 'published':
        return <span className="px-2 py-0.5 rounded-full text-[10px] font-semibold bg-emerald-500/10 text-emerald-500 border border-emerald-500/20">Published</span>;
      case 'scheduled':
        return <span className="px-2 py-0.5 rounded-full text-[10px] font-semibold bg-sky-500/10 text-sky-400 border border-sky-500/20">Scheduled</span>;
      case 'approved':
        return <span className="px-2 py-0.5 rounded-full text-[10px] font-semibold bg-indigo-500/10 text-indigo-400 border border-indigo-500/20">Approved</span>;
      case 'in_review':
        return <span className="px-2 py-0.5 rounded-full text-[10px] font-semibold bg-amber-500/10 text-amber-400 border border-amber-500/20">In Review</span>;
      case 'draft':
        return <span className="px-2 py-0.5 rounded-full text-[10px] font-semibold bg-slate-500/10 text-slate-400 border border-slate-500/20">Draft</span>;
      default:
        return <span className="px-2 py-0.5 rounded-full text-[10px] font-semibold bg-slate-500/10 text-slate-400 border border-slate-500/20 capitalize">{status}</span>;
    }
  };

  return (
    <div className="space-y-6">
      {/* Overview Metric Cards Grid */}
      <div className="grid grid-cols-1 sm:grid-cols-2 lg:grid-cols-4 gap-4">
        {/* Active Opportunities */}
        <div className="rounded-2xl border border-slate-200/80 dark:border-white/[0.08] bg-white/70 dark:bg-[#141b29]/80 p-5 backdrop-blur-md shadow-xs">
          <div className="flex items-center justify-between">
            <span className="text-xs font-semibold text-slate-500 dark:text-slate-400 uppercase tracking-wider">
              Active Opportunities
            </span>
            <div className="flex h-8 w-8 items-center justify-center rounded-xl bg-orange-500/10 text-orange-600 dark:text-orange-400">
              <IconFlame size={16} />
            </div>
          </div>
          <div className="mt-3 flex items-baseline gap-2">
            <span className="text-2xl font-bold font-mono text-slate-900 dark:text-white">
              {stats?.active_opportunities_count ?? opportunities.length}
            </span>
            <span className="text-xs font-medium text-emerald-600 dark:text-emerald-400">
              +{stats?.emerging_topics_count ?? 0} emerging
            </span>
          </div>
          <p className="mt-1 text-xs text-slate-500 dark:text-slate-400">
            Ranked by internal interest, search velocity, and content gaps
          </p>
        </div>

        {/* Studio Drafts */}
        <div className="rounded-2xl border border-slate-200/80 dark:border-white/[0.08] bg-white/70 dark:bg-[#141b29]/80 p-5 backdrop-blur-md shadow-xs">
          <div className="flex items-center justify-between">
            <span className="text-xs font-semibold text-slate-500 dark:text-slate-400 uppercase tracking-wider">
              Studio Production
            </span>
            <div className="flex h-8 w-8 items-center justify-center rounded-xl bg-purple-500/10 text-purple-600 dark:text-purple-400">
              <IconPosts size={16} />
            </div>
          </div>
          <div className="mt-3 flex items-baseline gap-2">
            <span className="text-2xl font-bold font-mono text-slate-900 dark:text-white">
              {stats?.drafts_count ?? drafts.length}
            </span>
            <span className="text-xs font-medium text-purple-600 dark:text-purple-400">
              Multi-platform drafts
            </span>
          </div>
          <p className="mt-1 text-xs text-slate-500 dark:text-slate-400">
            Across YouTube, Shorts, Instagram Carousels, and X threads
          </p>
        </div>

        {/* Content Scheduled */}
        <div className="rounded-2xl border border-slate-200/80 dark:border-white/[0.08] bg-white/70 dark:bg-[#141b29]/80 p-5 backdrop-blur-md shadow-xs">
          <div className="flex items-center justify-between">
            <span className="text-xs font-semibold text-slate-500 dark:text-slate-400 uppercase tracking-wider">
              Scheduled Calendar
            </span>
            <div className="flex h-8 w-8 items-center justify-center rounded-xl bg-sky-500/10 text-sky-600 dark:text-sky-400">
              <IconCalendar size={16} />
            </div>
          </div>
          <div className="mt-3 flex items-baseline gap-2">
            <span className="text-2xl font-bold font-mono text-slate-900 dark:text-white">
              {stats?.scheduled_count ?? 0}
            </span>
            <span className="text-xs font-medium text-sky-600 dark:text-sky-400">
              Ready to broadcast
            </span>
          </div>
          <p className="mt-1 text-xs text-slate-500 dark:text-slate-400">
            Automated publishing queues &amp; scheduled social drops
          </p>
        </div>

        {/* Growth Engagement */}
        <div className="rounded-2xl border border-slate-200/80 dark:border-white/[0.08] bg-white/70 dark:bg-[#141b29]/80 p-5 backdrop-blur-md shadow-xs">
          <div className="flex items-center justify-between">
            <span className="text-xs font-semibold text-slate-500 dark:text-slate-400 uppercase tracking-wider">
              Avg Engagement Rate
            </span>
            <div className="flex h-8 w-8 items-center justify-center rounded-xl bg-emerald-500/10 text-emerald-600 dark:text-emerald-400">
              <IconGauge size={16} />
            </div>
          </div>
          <div className="mt-3 flex items-baseline gap-2">
            <span className="text-2xl font-bold font-mono text-slate-900 dark:text-white">
              {stats?.avg_engagement_rate ?? 0}%
            </span>
            <span className="text-xs font-medium text-emerald-600 dark:text-emerald-400">
              {stats?.avg_engagement_rate ? 'Tracked cross-channel avg' : 'No engagement logs yet'}
            </span>
          </div>
          <p className="mt-1 text-xs text-slate-500 dark:text-slate-400">
            Top format: <span className="font-semibold text-slate-700 dark:text-slate-200">{stats?.top_format || 'None yet'}</span>
          </p>
        </div>
      </div>

      {/* Quick Actions Bar */}
      <div className="rounded-2xl border border-slate-200/80 dark:border-white/[0.08] bg-white/70 dark:bg-[#141b29]/80 p-5 backdrop-blur-md shadow-xs">
        <div className="flex flex-col sm:flex-row sm:items-center sm:justify-between gap-4">
          <div>
            <h3 className="text-sm font-bold text-slate-900 dark:text-white">
              Content Studio Quick Actions
            </h3>
            <p className="text-xs text-slate-500 dark:text-slate-400">
              Jump straight into topic discovery, prompt synthesis, or schedule management
            </p>
          </div>
          <div className="flex flex-wrap items-center gap-2">
            <button
              onClick={onScanOpportunities}
              disabled={isScanning}
              className="inline-flex items-center gap-2 rounded-xl bg-orange-600 px-3.5 py-2 text-xs font-semibold text-white shadow-xs hover:bg-orange-500 transition disabled:opacity-50"
            >
              <IconRefresh className={`h-3.5 w-3.5 ${isScanning ? 'animate-spin' : ''}`} />
              <span>{isScanning ? 'Scanning Telemetry...' : 'Run Opportunity Scan'}</span>
            </button>
            <button
              onClick={() => onSelectTab('generator')}
              className="inline-flex items-center gap-1.5 rounded-xl border border-slate-200 dark:border-white/10 bg-white dark:bg-slate-900 px-3.5 py-2 text-xs font-semibold text-slate-700 dark:text-slate-200 hover:bg-slate-50 dark:hover:bg-slate-800 transition"
            >
              <IconPlus size={14} className="text-orange-500" />
              <span>Create New Draft</span>
            </button>
            <button
              onClick={() => onSelectTab('research')}
              className="inline-flex items-center gap-1.5 rounded-xl border border-slate-200 dark:border-white/10 bg-white dark:bg-slate-900 px-3.5 py-2 text-xs font-semibold text-slate-700 dark:text-slate-200 hover:bg-slate-50 dark:hover:bg-slate-800 transition"
            >
              <IconCompass size={14} className="text-blue-500" />
              <span>Trend Research</span>
            </button>
            <button
              onClick={() => onSelectTab('calendar')}
              className="inline-flex items-center gap-1.5 rounded-xl border border-slate-200 dark:border-white/10 bg-white dark:bg-slate-900 px-3.5 py-2 text-xs font-semibold text-slate-700 dark:text-slate-200 hover:bg-slate-50 dark:hover:bg-slate-800 transition"
            >
              <IconCalendar size={14} className="text-sky-500" />
              <span>Schedule Calendar</span>
            </button>
          </div>
        </div>
      </div>

      {/* Main Overview Grid: Top Opportunities & Active Production Drafts */}
      <div className="grid grid-cols-1 lg:grid-cols-2 gap-6">
        {/* Top Opportunities Card */}
        <div className="rounded-2xl border border-slate-200/80 dark:border-white/[0.08] bg-white/70 dark:bg-[#141b29]/80 p-5 backdrop-blur-md shadow-xs space-y-4">
          <div className="flex items-center justify-between pb-2 border-b border-slate-200/80 dark:border-white/[0.08]">
            <div className="flex items-center gap-2">
              <div className="h-2 w-2 rounded-full bg-orange-500" />
              <h3 className="text-sm font-bold text-slate-900 dark:text-white">
                Top Algorithmic Opportunities
              </h3>
            </div>
            <button
              onClick={() => onSelectTab('opportunities')}
              className="inline-flex items-center gap-1 text-xs font-semibold text-orange-600 dark:text-orange-400 hover:underline"
            >
              <span>View All ({opportunities.length})</span>
              <IconArrowRight size={12} />
            </button>
          </div>

          <div className="space-y-3">
            {topOpportunities.length === 0 ? (
              <div className="py-8 text-center text-xs text-slate-500 dark:text-slate-400">
                No active opportunities detected yet. Run an Opportunity Scan above to discover topics.
              </div>
            ) : (
              topOpportunities.map((opp, idx) => (
                <div
                  key={opp.id}
                  onClick={() => onSelectOpportunity(opp)}
                  className="group rounded-xl border border-slate-200/80 dark:border-white/[0.08] bg-white/60 dark:bg-white/[0.02] p-3.5 hover:border-orange-500/40 hover:bg-slate-50/80 dark:hover:bg-white/[0.04] transition cursor-pointer space-y-2"
                >
                  <div className="flex items-start justify-between gap-3">
                    <div className="space-y-1 min-w-0">
                      <div className="flex items-center gap-2">
                        <span className="font-mono text-xs font-bold text-slate-400">#{idx + 1}</span>
                        <h4 className="text-xs font-bold text-slate-900 dark:text-slate-100 truncate group-hover:text-orange-600 dark:group-hover:text-orange-400 transition">
                          {opp.topic}
                        </h4>
                      </div>
                      {opp.anime_title && (
                        <p className="text-[11px] text-slate-500 dark:text-slate-400">
                          {opp.anime_title}
                        </p>
                      )}
                    </div>
                    <div className="flex items-center gap-1.5 shrink-0">
                      <span className="rounded-lg px-2 py-0.5 font-mono text-xs font-bold bg-orange-500/10 text-orange-600 dark:text-orange-400 border border-orange-500/20">
                        {typeof opp.score === 'number' ? opp.score.toFixed(1) : opp.score}
                      </span>
                    </div>
                  </div>

                  <div className="flex flex-wrap items-center gap-2 pt-1">
                    <span className="text-[10px] font-medium text-slate-500 dark:text-slate-400">
                      Signals:
                    </span>
                    <span className="px-1.5 py-0.5 rounded text-[10px] font-medium bg-slate-100 dark:bg-slate-800 text-slate-600 dark:text-slate-300">
                      Interest {typeof opp.internal_interest === 'number' ? Math.round(opp.internal_interest) : opp.internal_interest}%
                    </span>
                    <span className="px-1.5 py-0.5 rounded text-[10px] font-medium bg-slate-100 dark:bg-slate-800 text-slate-600 dark:text-slate-300">
                      Momentum {typeof opp.momentum === 'number' ? Math.round(opp.momentum) : opp.momentum}%
                    </span>
                    <span className="px-1.5 py-0.5 rounded text-[10px] font-medium bg-slate-100 dark:bg-slate-800 text-slate-600 dark:text-slate-300">
                      Gap {typeof opp.content_gap === 'number' ? Math.round(opp.content_gap) : opp.content_gap}%
                    </span>
                    <span className="ml-auto inline-flex items-center gap-1 text-[11px] font-semibold text-slate-400 group-hover:text-orange-500">
                      <IconExplainability size={12} />
                      <span>Explain</span>
                    </span>
                  </div>
                </div>
              ))
            )}
          </div>
        </div>

        {/* Active Production Drafts Card */}
        <div className="rounded-2xl border border-slate-200/80 dark:border-white/[0.08] bg-white/70 dark:bg-[#141b29]/80 p-5 backdrop-blur-md shadow-xs space-y-4">
          <div className="flex items-center justify-between pb-2 border-b border-slate-200/80 dark:border-white/[0.08]">
            <div className="flex items-center gap-2">
              <div className="h-2 w-2 rounded-full bg-purple-500" />
              <h3 className="text-sm font-bold text-slate-900 dark:text-white">
                Recent Studio Drafts &amp; Pipeline
              </h3>
            </div>
            <button
              onClick={() => onSelectTab('library')}
              className="inline-flex items-center gap-1 text-xs font-semibold text-purple-600 dark:text-purple-400 hover:underline"
            >
              <span>View Library ({drafts.length})</span>
              <IconArrowRight size={12} />
            </button>
          </div>

          <div className="space-y-3">
            {recentDrafts.length === 0 ? (
              <div className="py-8 text-center text-xs text-slate-500 dark:text-slate-400">
                No drafts in production. Click &quot;Create New Draft&quot; to generate multi-platform scripts.
              </div>
            ) : (
              recentDrafts.map((draft) => (
                <div
                  key={draft.id}
                  onClick={() => onSelectDraft(draft)}
                  className="group rounded-xl border border-slate-200/80 dark:border-white/[0.08] bg-white/60 dark:bg-white/[0.02] p-3.5 hover:border-purple-500/40 hover:bg-slate-50/80 dark:hover:bg-white/[0.04] transition cursor-pointer space-y-2"
                >
                  <div className="flex items-start justify-between gap-3">
                    <div className="flex items-start gap-2.5 min-w-0">
                      <div className="p-1.5 rounded-lg border border-slate-200 dark:border-white/10 bg-slate-50 dark:bg-slate-800 shrink-0 mt-0.5">
                        {getPlatformIcon(draft.platform)}
                      </div>
                      <div className="space-y-0.5 min-w-0">
                        <h4 className="text-xs font-bold text-slate-900 dark:text-slate-100 truncate group-hover:text-purple-600 dark:group-hover:text-purple-400 transition">
                          {draft.title}
                        </h4>
                        <p className="text-[11px] text-slate-500 dark:text-slate-400 truncate">
                          {draft.topic}
                        </p>
                      </div>
                    </div>
                    <div className="flex items-center gap-2 shrink-0">
                      <span className="text-[10px] font-mono text-slate-400">v{draft.version}</span>
                      {getStatusBadge(draft.status)}
                    </div>
                  </div>

                  {draft.hook && (
                    <p className="text-[11px] text-slate-600 dark:text-slate-300 italic line-clamp-1 border-l-2 border-purple-500/40 pl-2">
                      &quot;{draft.hook}&quot;
                    </p>
                  )}
                </div>
              ))
            )}
          </div>
        </div>
      </div>
    </div>
  );
};
