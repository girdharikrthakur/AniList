import React, { useState, useMemo } from 'react';
import { CustomSelect } from '../CustomDropdown';
import {
  IconFlame,
  IconExplainability,
  IconCompass,
  IconArrowRight,
  IconSearchMinimal,
  IconLayers,
  IconRefresh,
  IconCheckCircle,
  IconXCircle,
  IconSliders,
  IconPlatformYoutube,
  IconPlatformTikTok,
  IconPlatformInstagram,
  IconPlatformX,
  IconPlatformCarousel,
} from '../MinimalistIcons';
import type {
  ContentOpportunity,
  OpportunityStatus,
  ContentPlatform,
} from '../../types/admin';

interface OpportunitiesTabProps {
  opportunities: ContentOpportunity[];
  isLoading: boolean;
  onRefresh: () => void;
  onScanOpportunities: () => void;
  isScanning: boolean;
  onOpenExplainability: (opportunity: ContentOpportunity) => void;
  onSendToGenerator: (opportunity: ContentOpportunity) => void;
  onSendToResearch: (opportunity: ContentOpportunity) => void;
  onUpdateStatus: (id: number, status: OpportunityStatus) => void;
}

export const OpportunitiesTab: React.FC<OpportunitiesTabProps> = ({
  opportunities,
  isLoading,
  onRefresh,
  onScanOpportunities,
  isScanning,
  onOpenExplainability,
  onSendToGenerator,
  onSendToResearch,
  onUpdateStatus,
}) => {
  const [statusFilter, setStatusFilter] = useState<string>('all');
  const [searchQuery, setSearchQuery] = useState<string>('');
  const [sortBy, setSortBy] = useState<'score' | 'momentum' | 'content_gap' | 'freshness'>('score');

  const filteredOpportunities = useMemo(() => {
    return opportunities
      .filter((opp) => {
        if (statusFilter !== 'all' && opp.status !== statusFilter) return false;
        if (searchQuery.trim()) {
          const q = searchQuery.toLowerCase();
          const matchTopic = opp.topic.toLowerCase().includes(q);
          const matchAnime = opp.anime_title?.toLowerCase().includes(q);
          if (!matchTopic && !matchAnime) return false;
        }
        return true;
      })
      .sort((a, b) => {
        return (b[sortBy] || 0) - (a[sortBy] || 0);
      });
  }, [opportunities, statusFilter, searchQuery, sortBy]);

  const getPlatformIcon = (platform: ContentPlatform) => {
    switch (platform) {
      case 'youtube':
        return <IconPlatformYoutube className="h-3.5 w-3.5 text-red-500" />;
      case 'shorts':
      case 'tiktok':
        return <IconPlatformTikTok className="h-3.5 w-3.5 text-cyan-400" />;
      case 'reels':
        return <IconPlatformInstagram className="h-3.5 w-3.5 text-pink-500" />;
      case 'x_thread':
      case 'facebook':
        return <IconPlatformX className="h-3.5 w-3.5 text-slate-400" />;
      case 'carousel':
        return <IconPlatformCarousel className="h-3.5 w-3.5 text-amber-500" />;
      default:
        return <IconLayers className="h-3.5 w-3.5 text-slate-400" />;
    }
  };

  const parsePlatforms = (platformsJson: ContentOpportunity['target_platforms_json']): ContentPlatform[] => {
    if (!platformsJson) return ['youtube', 'shorts'];
    if (Array.isArray(platformsJson)) return platformsJson as ContentPlatform[];
    try {
      return JSON.parse(platformsJson) as ContentPlatform[];
    } catch {
      return ['youtube', 'shorts'];
    }
  };

  return (
    <div className="space-y-6">
      {/* Header & Controls Bar */}
      <div className="flex flex-col gap-4 lg:flex-row lg:items-center lg:justify-between rounded-2xl border border-slate-200/80 dark:border-white/[0.08] bg-white/70 dark:bg-[#141b29]/80 p-5 backdrop-blur-md shadow-xs">
        <div>
          <div className="flex items-center gap-2">
            <div className="flex h-8 w-8 items-center justify-center rounded-xl bg-orange-500/10 text-orange-600 dark:text-orange-400">
              <IconFlame size={18} />
            </div>
            <h2 className="text-base font-bold text-slate-900 dark:text-white">
              Algorithmic Content Opportunities
            </h2>
          </div>
          <p className="mt-1 text-xs text-slate-500 dark:text-slate-400">
            Real-time multi-signal scoring ranking viral topics, content gaps, and search surges
          </p>
        </div>

        <div className="flex flex-wrap items-center gap-2">
          {/* Status Filters */}
          <div className="flex items-center rounded-xl border border-slate-200 dark:border-white/10 bg-slate-100/80 dark:bg-slate-900/80 p-1">
            {['all', 'active', 'in_progress', 'archived'].map((status) => (
              <button
                key={status}
                onClick={() => setStatusFilter(status)}
                className={`rounded-lg px-2.5 py-1 text-xs font-semibold capitalize transition-all ${
                  statusFilter === status
                    ? 'bg-orange-600 text-white shadow-xs'
                    : 'text-slate-600 dark:text-slate-400 hover:text-slate-900 dark:hover:text-white'
                }`}
              >
                {status.replace('_', ' ')}
              </button>
            ))}
          </div>

          {/* Sort By Dropdown */}
          <CustomSelect
            value={sortBy}
            onChange={(val) => setSortBy(val as any)}
            align="right"
            className="min-w-[160px]"
            options={[
              { value: 'score', label: 'Sort: Highest Score', icon: <IconSliders size={13} className="text-slate-400" /> },
              { value: 'momentum', label: 'Sort: Momentum', icon: <IconSliders size={13} className="text-slate-400" /> },
              { value: 'content_gap', label: 'Sort: Content Gap', icon: <IconSliders size={13} className="text-slate-400" /> },
              { value: 'freshness', label: 'Sort: Freshness', icon: <IconSliders size={13} className="text-slate-400" /> },
            ]}
          />

          {/* Trigger Scan */}
          <button
            onClick={onScanOpportunities}
            disabled={isScanning}
            className="inline-flex items-center gap-1.5 rounded-xl bg-orange-600 px-3.5 py-1.5 text-xs font-semibold text-white shadow-xs hover:bg-orange-500 transition disabled:opacity-50"
          >
            <IconRefresh className={`h-3.5 w-3.5 ${isScanning ? 'animate-spin' : ''}`} />
            <span>{isScanning ? 'Scanning...' : 'Scan Telemetry'}</span>
          </button>
        </div>
      </div>

      {/* Search Filter */}
      <div className="flex items-center gap-3">
        <input
          type="text"
          value={searchQuery}
          onChange={(e) => setSearchQuery(e.target.value)}
          placeholder="Filter opportunities by topic, anime title, or franchise..."
          className="w-full sm:max-w-md rounded-xl border border-slate-200 dark:border-white/10 bg-white dark:bg-[#141b29] px-3.5 py-2 text-xs text-slate-900 dark:text-white placeholder:text-slate-400 focus:outline-none focus:ring-1 focus:ring-orange-500"
        />
        <div className="text-xs text-slate-500 font-mono">
          Showing {filteredOpportunities.length} opportunities
        </div>
      </div>

      {/* Opportunities List Grid */}
      <div className="space-y-4">
        {filteredOpportunities.map((opp, index) => {
          const platforms = parsePlatforms(opp.target_platforms_json);

          return (
            <div
              key={opp.id}
              className="rounded-2xl border border-slate-200/80 dark:border-white/[0.08] bg-white/70 dark:bg-[#141b29]/80 p-5 backdrop-blur-md shadow-xs hover:border-orange-500/30 transition space-y-4"
            >
              <div className="flex flex-col lg:flex-row lg:items-center lg:justify-between gap-4">
                {/* Topic Info */}
                <div className="space-y-1.5 min-w-0 max-w-3xl">
                  <div className="flex flex-wrap items-center gap-2">
                    <span className="font-mono text-xs font-bold text-slate-400">#{index + 1}</span>
                    <span className="px-2 py-0.5 rounded-full text-[10px] font-semibold uppercase tracking-wider bg-slate-100 dark:bg-slate-800 text-slate-600 dark:text-slate-300">
                      {opp.status.replace('_', ' ')}
                    </span>
                    {opp.anime_title && (
                      <span className="px-2.5 py-0.5 rounded-full text-[10px] font-semibold bg-orange-500/10 text-orange-600 dark:text-orange-400">
                        {opp.anime_title}
                      </span>
                    )}
                  </div>
                  <h3 className="text-sm sm:text-base font-bold text-slate-900 dark:text-white leading-snug">
                    {opp.topic}
                  </h3>
                </div>

                {/* Score Pill & Actions */}
                <div className="flex flex-wrap items-center gap-3 shrink-0">
                  <div className="flex items-center gap-2 rounded-xl bg-orange-500/10 border border-orange-500/20 px-3.5 py-2 text-orange-600 dark:text-orange-400">
                    <div className="flex flex-col items-center">
                      <span className="font-mono text-lg font-black leading-none">
                        {typeof opp.score === 'number' ? opp.score.toFixed(1) : opp.score}
                      </span>
                      <span className="text-[9px] font-bold uppercase tracking-wider opacity-75">Score</span>
                    </div>
                  </div>

                  <div className="flex items-center gap-2">
                    <button
                      onClick={() => onOpenExplainability(opp)}
                      className="inline-flex items-center gap-1.5 rounded-xl border border-slate-200 dark:border-white/10 bg-white dark:bg-slate-900 px-3 py-2 text-xs font-semibold text-slate-700 dark:text-slate-200 hover:bg-slate-50 dark:hover:bg-slate-800 transition"
                      title="Inspect rationale, telemetry evidence, and formula breakdown"
                    >
                      <IconExplainability size={14} className="text-orange-500" />
                      <span>Why Selected</span>
                    </button>
                    <button
                      onClick={() => onSendToResearch(opp)}
                      className="inline-flex items-center gap-1.5 rounded-xl border border-slate-200 dark:border-white/10 bg-white dark:bg-slate-900 px-3 py-2 text-xs font-semibold text-slate-700 dark:text-slate-200 hover:bg-slate-50 dark:hover:bg-slate-800 transition"
                      title="Research topic findings & citations"
                    >
                      <IconSearchMinimal size={13} className="text-cyan-500" />
                      <span>Research Topic</span>
                    </button>
                    <button
                      onClick={() => onSendToGenerator(opp)}
                      className="inline-flex items-center gap-1.5 rounded-xl bg-orange-600 px-3.5 py-2 text-xs font-semibold text-white shadow-xs hover:bg-orange-500 transition"
                    >
                      <span>Studio Generator</span>
                      <IconArrowRight size={13} />
                    </button>
                  </div>
                </div>
              </div>

              {/* Signals Breakdown Badges */}
              <div className="pt-2 border-t border-slate-200/60 dark:border-white/[0.05] flex flex-wrap items-center justify-between gap-3 text-xs">
                <div className="flex flex-wrap items-center gap-2">
                  <span className="text-[11px] font-semibold text-slate-400 uppercase tracking-wider">
                    Signals:
                  </span>
                  <span className="inline-flex items-center gap-1 px-2 py-0.5 rounded-md bg-slate-100 dark:bg-slate-800 text-slate-700 dark:text-slate-300 font-medium text-[11px]">
                    Internal: <strong className="font-mono text-orange-600 dark:text-orange-400">{typeof opp.internal_interest === 'number' ? Math.round(opp.internal_interest) : opp.internal_interest}%</strong>
                  </span>
                  <span className="inline-flex items-center gap-1 px-2 py-0.5 rounded-md bg-slate-100 dark:bg-slate-800 text-slate-700 dark:text-slate-300 font-medium text-[11px]">
                    Momentum: <strong className="font-mono text-emerald-600 dark:text-emerald-400">{typeof opp.momentum === 'number' ? Math.round(opp.momentum) : opp.momentum}%</strong>
                  </span>
                  <span className="inline-flex items-center gap-1 px-2 py-0.5 rounded-md bg-slate-100 dark:bg-slate-800 text-slate-700 dark:text-slate-300 font-medium text-[11px]">
                    External: <strong className="font-mono text-blue-600 dark:text-blue-400">{typeof opp.external_signals === 'number' ? Math.round(opp.external_signals) : opp.external_signals}%</strong>
                  </span>
                  <span className="inline-flex items-center gap-1 px-2 py-0.5 rounded-md bg-slate-100 dark:bg-slate-800 text-slate-700 dark:text-slate-300 font-medium text-[11px]">
                    Gap: <strong className="font-mono text-purple-600 dark:text-purple-400">{typeof opp.content_gap === 'number' ? Math.round(opp.content_gap) : opp.content_gap}%</strong>
                  </span>
                  <span className="inline-flex items-center gap-1 px-2 py-0.5 rounded-md bg-slate-100 dark:bg-slate-800 text-slate-700 dark:text-slate-300 font-medium text-[11px]">
                    Search: <strong className="font-mono text-amber-600 dark:text-amber-400">{typeof opp.search_interest === 'number' ? Math.round(opp.search_interest) : opp.search_interest}%</strong>
                  </span>
                  <span className="inline-flex items-center gap-1 px-2 py-0.5 rounded-md bg-slate-100 dark:bg-slate-800 text-slate-700 dark:text-slate-300 font-medium text-[11px]">
                    Freshness: <strong className="font-mono text-rose-600 dark:text-rose-400">{typeof opp.freshness === 'number' ? Math.round(opp.freshness) : opp.freshness}%</strong>
                  </span>
                </div>

                <div className="flex items-center gap-3">
                  <div className="flex items-center gap-1.5">
                    <span className="text-[11px] text-slate-400">Platforms:</span>
                    <div className="flex items-center gap-1">
                      {platforms.map((p) => (
                        <span key={p} title={p} className="p-1 rounded bg-slate-100 dark:bg-slate-800">
                          {getPlatformIcon(p)}
                        </span>
                      ))}
                    </div>
                  </div>

                  {/* Status toggle action */}
                  <div className="flex items-center gap-1 border-l border-slate-200 dark:border-white/10 pl-3">
                    {opp.status !== 'archived' ? (
                      <button
                        onClick={() => onUpdateStatus(opp.id, 'archived')}
                        className="text-[11px] font-medium text-slate-400 hover:text-slate-600 dark:hover:text-slate-200 transition"
                      >
                        Archive
                      </button>
                    ) : (
                      <button
                        onClick={() => onUpdateStatus(opp.id, 'active')}
                        className="text-[11px] font-medium text-emerald-500 hover:underline transition"
                      >
                        Restore
                      </button>
                    )}
                  </div>
                </div>
              </div>
            </div>
          );
        })}

        {filteredOpportunities.length === 0 && (
          <div className="rounded-2xl border border-dashed border-slate-200 dark:border-white/10 p-12 text-center space-y-3">
            <IconFlame size={32} className="mx-auto text-slate-400" />
            <h4 className="text-sm font-bold text-slate-900 dark:text-white">
              No matching opportunities found
            </h4>
            <p className="text-xs text-slate-500 dark:text-slate-400 max-w-sm mx-auto">
              Try adjusting your status filter or run a new scan against platform behavioral telemetry.
            </p>
          </div>
        )}
      </div>
    </div>
  );
};
