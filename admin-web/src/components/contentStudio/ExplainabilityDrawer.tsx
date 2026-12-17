import React, { useId, useRef } from 'react';
import { useDialogAccessibility } from '../../hooks/useDialogAccessibility';
import {
  IconX,
  IconExplainability,
  IconCheckCircle,
  IconFlame,
  IconCompass,
  IconArrowRight,
} from '../MinimalistIcons';
import { renderPlatformIcon } from './studioUtils';
import type {
  ContentOpportunity,
  OpportunityRationale,
  ContentPlatform,
  ContentStudioSettings,
} from '../../types/admin';

interface ExplainabilityDrawerProps {
  opportunity: ContentOpportunity | null;
  weights?: ContentStudioSettings['weights'];
  open: boolean;
  onClose: () => void;
  onSendToGenerator: (opportunity: ContentOpportunity, angleOverride?: string) => void;
  onSendToResearch: (opportunity: ContentOpportunity) => void;
}

function parseRationale(rationale: ContentOpportunity['rationale_json']): OpportunityRationale {
  if (!rationale) {
    return {
      why_selected: 'Selected based on audience momentum, internal telemetry, and content coverage gaps.',
      key_drivers: [
        'High audience engagement across recent platform telemetry',
        'Significant content gap identified compared to search interest',
      ],
      audience_fit: 'General anime community and active searchers.',
    };
  }
  if (typeof rationale === 'string') {
    try {
      return JSON.parse(rationale) as OpportunityRationale;
    } catch {
      return {
        why_selected: rationale,
        key_drivers: [],
        audience_fit: 'Core fans',
      };
    }
  }
  return rationale;
}

function parsePlatforms(platforms: ContentOpportunity['target_platforms_json']): ContentPlatform[] {
  if (!platforms) return ['youtube', 'shorts', 'reels', 'x_thread'];
  if (Array.isArray(platforms)) return platforms as ContentPlatform[];
  try {
    return JSON.parse(platforms) as ContentPlatform[];
  } catch {
    return ['youtube', 'shorts'];
  }
}

function parseFormats(formats: ContentOpportunity['recommended_formats_json']): string[] {
  if (!formats) return ['Exploratory video essay', 'Quick viral short', 'Visual infographic'];
  if (Array.isArray(formats)) return formats;
  try {
    return JSON.parse(formats);
  } catch {
    return ['Video breakdown'];
  }
}

export const ExplainabilityDrawer: React.FC<ExplainabilityDrawerProps> = ({
  opportunity,
  weights,
  open,
  onClose,
  onSendToGenerator,
  onSendToResearch,
}) => {
  const drawerRef = useRef<HTMLDivElement>(null);
  const titleId = useId();
  useDialogAccessibility({
    isOpen: open && Boolean(opportunity),
    onClose,
    containerRef: drawerRef,
  });

  if (!open || !opportunity) return null;

  const rationale = parseRationale(opportunity.rationale_json);
  const platforms = parsePlatforms(opportunity.target_platforms_json);
  const formats = parseFormats(opportunity.recommended_formats_json);
  const whySelectedText = Array.isArray(rationale.why_selected)
    ? rationale.why_selected.join(' ')
    : rationale.why_selected || rationale.summary || '';
  const keyDrivers =
    rationale.key_drivers?.length
      ? rationale.key_drivers
      : rationale.why_selected_list?.length
        ? rationale.why_selected_list
        : [];
  const suggestedAngles = rationale.suggested_angles || [];
  const platformFitEntries = rationale.platform_fit ? Object.entries(rationale.platform_fit) : [];

  const signals = [
    {
      name: 'Internal Interest',
      weight: `${weights?.internal_interest ?? 25}%`,
      value: opportunity.internal_interest,
      desc: 'First-party watchlist additions, ratings, search clicks, and catalog view dwell time (30d)',
      color: 'bg-orange-500',
    },
    {
      name: 'Momentum Velocity',
      weight: `${weights?.momentum ?? 20}%`,
      value: opportunity.momentum,
      desc: 'Recent 4-day vs prior 4-day interaction velocity acceleration and catalog trending rank',
      color: 'bg-emerald-500',
    },
    {
      name: 'External Signals',
      weight: `${weights?.external_signals ?? 20}%`,
      value: opportunity.external_signals,
      desc: 'AniList/MAL average rating, tracking popularity, trending rank, and IMDb score',
      color: 'bg-blue-500',
    },
    {
      name: 'Content Gap',
      weight: `${weights?.content_gap ?? 15}%`,
      value: opportunity.content_gap,
      desc: 'Audience demand relative to existing Content Studio drafts covering this anime/character',
      color: 'bg-purple-500',
    },
    {
      name: 'Search Intent',
      weight: `${weights?.search_interest ?? 10}%`,
      value: opportunity.search_interest,
      desc: 'In-app search query frequency with a 1.6x boost for low-result unmet searches',
      color: 'bg-amber-500',
    },
    {
      name: 'Freshness',
      weight: `${weights?.freshness ?? 10}%`,
      value: opportunity.freshness,
      desc: 'Broadcast airing status (RELEASING / upcoming), seasonal year, and start date recency',
      color: 'bg-rose-500',
    },
  ];

  return (
    <div
      className="fixed inset-0 z-50 flex justify-end bg-black/60 backdrop-blur-xs animate-modal-backdrop"
      onMouseDown={(e) => {
        if (e.target === e.currentTarget) onClose();
      }}
    >
      <div
        ref={drawerRef}
        className="glass-surface-overlay w-full max-w-2xl h-full overflow-y-auto border-l border-slate-200/80 dark:border-white/[0.08] p-6 sm:p-8 flex flex-col justify-between animate-drawer-slide"
        role="dialog"
        aria-modal="true"
        aria-labelledby={titleId}
        tabIndex={-1}
      >
        <div className="space-y-6">
          {/* Header */}
          <div className="flex items-start justify-between gap-4 pb-4 border-b border-slate-200/80 dark:border-white/[0.08]">
            <div className="space-y-1">
              <div className="flex items-center gap-2">
                <span className="inline-flex items-center gap-1.5 px-2.5 py-0.5 rounded-full text-[11px] font-semibold bg-orange-500/10 text-orange-600 dark:text-orange-400">
                  <IconExplainability size={12} />
                  Algorithmic Explainability
                </span>
                <span className="text-xs text-slate-400 font-mono">ID #{opportunity.id}</span>
              </div>
              <h2 id={titleId} className="text-lg font-bold text-slate-900 dark:text-white leading-snug">
                {opportunity.topic}
              </h2>
              {opportunity.anime_title && (
                <p className="text-xs font-medium text-slate-500 dark:text-slate-400">
                  Associated Anime: <span className="text-slate-700 dark:text-slate-200">{opportunity.anime_title}</span>
                </p>
              )}
            </div>

            <button
              type="button"
              aria-label="Close Explainability Drawer"
              onClick={onClose}
              className="rounded-xl border border-slate-200 dark:border-white/10 p-2 text-slate-400 hover:text-slate-700 dark:hover:text-white hover:bg-slate-100 dark:hover:bg-white/5 transition"
              title="Close Explainability Drawer"
            >
              <IconX size={16} />
            </button>
          </div>

          {/* Overall Score Badge Card */}
          <div className="rounded-2xl border border-slate-200/80 dark:border-white/[0.08] bg-slate-50/70 dark:bg-white/[0.02] p-4 flex items-center justify-between">
            <div className="space-y-1">
              <div className="text-xs font-semibold text-slate-500 dark:text-slate-400 uppercase tracking-wider">
                Opportunity Score
              </div>
              <p className="text-xs text-slate-600 dark:text-slate-300">
                Calculated from 6 deterministic real-time signals with weighted multi-vector aggregation.
              </p>
            </div>
            <div className="flex items-center gap-2 shrink-0">
              <div className="h-14 w-14 rounded-2xl bg-orange-500/10 border border-orange-500/20 flex flex-col items-center justify-center text-orange-600 dark:text-orange-400">
                <span className="text-xl font-black font-mono leading-none">{opportunity.score}</span>
                <span className="text-[10px] font-semibold uppercase opacity-75">/ 100</span>
              </div>
            </div>
          </div>

          {/* Why This Was Selected */}
          <div className="space-y-3">
            <h3 className="text-xs font-bold uppercase tracking-wider text-slate-900 dark:text-white flex items-center gap-2">
              <IconFlame size={14} className="text-orange-500" />
              Why This Opportunity Was Selected
            </h3>
            <div className="rounded-xl border border-slate-200/80 dark:border-white/[0.08] bg-slate-50 dark:bg-[#141c2e] p-4 text-xs leading-relaxed text-slate-700 dark:text-slate-300">
              {whySelectedText}
            </div>
          </div>

          {/* Key Drivers */}
          {keyDrivers.length > 0 && (
            <div className="space-y-2">
              <div className="text-xs font-semibold uppercase tracking-wider text-slate-500 dark:text-slate-400">
                Key Trigger Factors
              </div>
              <ul className="space-y-2 text-xs text-slate-700 dark:text-slate-300">
                {keyDrivers.map((driver, idx) => (
                  <li key={idx} className="flex items-start gap-2">
                    <IconCheckCircle size={14} className="text-emerald-500 shrink-0 mt-0.5" />
                    <span>{driver}</span>
                  </li>
                ))}
              </ul>
            </div>
          )}

          {/* Data Evidence Badges */}
          {rationale.data_evidence && rationale.data_evidence.length > 0 && (
            <div className="space-y-2">
              <div className="text-xs font-semibold uppercase tracking-wider text-slate-500 dark:text-slate-400">
                Data Telemetry Evidence
              </div>
              <div className="grid grid-cols-1 sm:grid-cols-2 gap-2.5">
                {rationale.data_evidence.map((ev, i) => {
                  const delta = ev.change || ev.detail;
                  return (
                    <div
                      key={i}
                      className="rounded-xl border border-slate-200/80 dark:border-white/[0.08] bg-white dark:bg-white/[0.02] p-3 space-y-1"
                    >
                      <div className="text-[11px] font-medium text-slate-500 dark:text-slate-400">{ev.label}</div>
                      <div className="text-sm font-bold font-mono text-slate-900 dark:text-white">{ev.value}</div>
                      {delta && <div className="text-[10px] text-emerald-600 dark:text-emerald-400">{delta}</div>}
                    </div>
                  );
                })}
              </div>
            </div>
          )}

          {/* 6 Signal Percentage Breakdown */}
          <div className="space-y-3">
            <h3 className="text-xs font-bold uppercase tracking-wider text-slate-900 dark:text-white">
              Deterministic Signal Breakdown
            </h3>
            <div className="space-y-3">
              {signals.map((sig) => (
                <div key={sig.name} className="space-y-1">
                  <div className="flex items-center justify-between text-xs">
                    <span className="font-semibold text-slate-700 dark:text-slate-200">
                      {sig.name}{' '}
                      <span className="text-[10px] text-slate-400 font-normal">({sig.weight} weight)</span>
                    </span>
                    <span className="font-mono font-bold text-slate-900 dark:text-white">{sig.value}/100</span>
                  </div>
                  <div className="h-2 w-full bg-slate-100 dark:bg-white/10 rounded-full overflow-hidden">
                    <div
                      className={`h-full ${sig.color} rounded-full transition-all duration-500`}
                      style={{ width: `${Math.min(100, Math.max(0, sig.value))}%` }}
                    />
                  </div>
                  <p className="text-[10px] text-slate-500 dark:text-slate-400">{sig.desc}</p>
                </div>
              ))}
            </div>
          </div>

          {/* Target Platforms & Formats */}
          <div className="space-y-3">
            <h3 className="text-xs font-bold uppercase tracking-wider text-slate-900 dark:text-white">
              Recommended Platforms &amp; Formats
            </h3>
            <div className="flex flex-wrap gap-2">
              {platforms.map((p) => (
                <span
                  key={p}
                  className="inline-flex items-center gap-1.5 px-3 py-1.5 rounded-xl border border-slate-200/80 dark:border-white/[0.08] bg-slate-50 dark:bg-white/[0.02] text-xs font-medium text-slate-700 dark:text-slate-200"
                >
                  {renderPlatformIcon(p)}
                  <span className="capitalize">{p.replace('_', ' ')}</span>
                </span>
              ))}
            </div>
            <div className="flex flex-wrap gap-1.5">
              {formats.map((fmt, i) => (
                <span
                  key={i}
                  className="inline-flex items-center gap-1 px-2.5 py-1 rounded-lg text-[11px] font-medium bg-slate-100 dark:bg-slate-800 text-slate-600 dark:text-slate-300"
                >
                  <IconCompass size={11} className="text-orange-500" />
                  {fmt.replace(/_/g, ' ')}
                </span>
              ))}
            </div>
            {platformFitEntries.length > 0 && (
              <div className="grid grid-cols-1 gap-2 pt-1">
                {platformFitEntries
                  .filter(([plat]) => platforms.includes(plat as ContentPlatform))
                  .map(([plat, pitch]) => (
                    <div
                      key={plat}
                      className="flex items-start gap-2 rounded-xl border border-slate-200/70 dark:border-white/[0.06] bg-white/60 dark:bg-white/[0.02] px-3 py-2 text-[11px]"
                    >
                      <span className="mt-0.5 shrink-0">{renderPlatformIcon(plat, 'h-3.5 w-3.5')}</span>
                      <div>
                        <span className="font-semibold capitalize text-slate-800 dark:text-slate-200 mr-1.5">
                          {plat.replace('_', ' ')}:
                        </span>
                        <span className="text-slate-600 dark:text-slate-400">{pitch}</span>
                      </div>
                    </div>
                  ))}
              </div>
            )}
          </div>

          {/* Audience Fit & Suggested Angles */}
          <div className="rounded-xl border border-slate-200/80 dark:border-white/[0.08] bg-slate-50/60 dark:bg-white/[0.01] p-3.5 space-y-2.5">
            <div className="text-xs font-semibold text-slate-700 dark:text-slate-300">
              Audience Fit &amp; Suggested Content Angles
            </div>
            <p className="text-xs text-slate-600 dark:text-slate-400 leading-relaxed">
              {rationale.audience_fit || rationale.audience_appeal}
            </p>
            {suggestedAngles.length > 0 ? (
              <div className="space-y-1.5 pt-1">
                {suggestedAngles.map((angle, idx) => (
                  <div
                    key={idx}
                    className="flex items-center justify-between gap-2 rounded-lg border border-orange-500/20 bg-orange-500/[0.04] px-2.5 py-1.5 text-xs"
                  >
                    <span className="text-slate-700 dark:text-slate-200 font-medium">{angle}</span>
                    <button
                      type="button"
                      onClick={() => {
                        onClose();
                        onSendToGenerator(opportunity, angle);
                      }}
                      className="shrink-0 text-[11px] font-semibold text-orange-600 dark:text-orange-400 hover:underline"
                    >
                      Use Angle
                    </button>
                  </div>
                ))}
              </div>
            ) : (
              rationale.recommended_angle && (
                <div className="pt-1 text-xs text-orange-600 dark:text-orange-400 font-medium">
                  Tip: {rationale.recommended_angle}
                </div>
              )
            )}
          </div>
        </div>

        {/* Footer Actions */}
        <div className="pt-6 mt-6 border-t border-slate-200/80 dark:border-white/[0.08] flex items-center justify-end gap-3">
          <button
            type="button"
            onClick={() => {
              onClose();
              onSendToResearch(opportunity);
            }}
            className="rounded-xl border border-slate-200 dark:border-white/10 bg-white dark:bg-slate-900 px-4 py-2 text-xs font-semibold text-slate-700 dark:text-slate-200 hover:bg-slate-50 dark:hover:bg-slate-800 transition"
          >
            Research Topic
          </button>
          <button
            type="button"
            onClick={() => {
              onClose();
              onSendToGenerator(opportunity);
            }}
            className="inline-flex items-center gap-2 rounded-xl bg-orange-600 px-4 py-2 text-xs font-semibold text-white shadow-xs hover:bg-orange-500 transition"
          >
            <span>Open in Production Studio</span>
            <IconArrowRight size={14} />
          </button>
        </div>
      </div>
    </div>
  );
};
