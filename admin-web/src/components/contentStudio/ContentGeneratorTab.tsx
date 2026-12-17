import React, { useState, useEffect, useRef } from 'react';
import { CustomSelect } from '../CustomDropdown';
import { AppDialog } from '../ui/AppDialog';
import {
  IconPosts,
  IconRefresh,
  IconCheckCircle,
  IconAlertTriangle,
  IconRepurpose,
  IconTarget,
  IconCalendar,
} from '../MinimalistIcons';
import {
  STUDIO_PLATFORMS,
  renderPlatformIcon,
  safeExportFilename,
  triggerBlobDownload,
} from './studioUtils';
import { copyTextToClipboard } from '../../lib/clipboard';
import type {
  GeneratedContentItem,
  ContentPlatform,
  RankedTitleItem,
  ContentOpportunity,
} from '../../types/admin';

interface ContentGeneratorTabProps {
  sessionNonce?: number;
  initialTopic?: string;
  initialOpportunity?: ContentOpportunity | null;
  initialDraft?: GeneratedContentItem | null;
  initialResearchContext?: string;
  initialTone?: string;
  initialAudience?: string;
  onSaveDraft: (draft: Partial<GeneratedContentItem>) => Promise<GeneratedContentItem>;
  onBranchVersion?: (id: number, draft: Partial<GeneratedContentItem>) => Promise<GeneratedContentItem>;
  onScheduleDraft: (draft: GeneratedContentItem) => void;
  onRepurposeTopic: (
    contentId: number,
    platforms: ContentPlatform[],
    options?: { tone?: string; include_spoilers?: boolean }
  ) => Promise<void> | void;
  onRankTitles: (topic: string, platform: string, audience: string) => Promise<RankedTitleItem[]>;
  onGenerateContent: (payload: {
    opportunity_id?: number;
    topic: string;
    platform: ContentPlatform;
    audience?: string;
    tone?: string;
    include_spoilers?: boolean;
    duration_seconds?: number;
    research_context?: string;
  }) => Promise<GeneratedContentItem>;
  onToast: (msg: string, type?: 'success' | 'error') => void;
}

const AUDIENCES = [
  { id: 'general', label: 'General / Casual Anime Watchers' },
  { id: 'lore', label: 'Lore Enthusiasts & Manga Readers' },
  { id: 'hardcore', label: 'Battle Power Scalers & Critics' },
  { id: 'industry', label: 'Animation Sakuga & Studio Craft Lovers' },
];

const TONES = [
  { id: 'analytical', label: 'Analytical & Insightful' },
  { id: 'hype', label: 'High Energy & Hype' },
  { id: 'storyteller', label: 'Narrative & Emotion-Driven' },
  { id: 'critical', label: 'Debate Trigger & Critical' },
];

const DURATION_OPTIONS = [15, 30, 45, 60];

function extractHashtagsArray(item?: GeneratedContentItem | null): string[] {
  if (!item) return [];
  if (Array.isArray(item.hashtags) && item.hashtags.length > 0) return item.hashtags;
  if (Array.isArray(item.hashtags_json)) return item.hashtags_json;
  if (typeof item.hashtags_json === 'string' && item.hashtags_json.trim()) {
    try {
      const parsed = JSON.parse(item.hashtags_json);
      if (Array.isArray(parsed)) return parsed.map(String);
    } catch {
      return [];
    }
  }
  return [];
}

function extractVerificationClaims(item?: GeneratedContentItem | null): Array<{ claim: string; verified?: boolean }> {
  if (!item) return [];
  const raw =
    Array.isArray(item.claims_requiring_verification) && item.claims_requiring_verification.length > 0
      ? item.claims_requiring_verification
      : item.claims_requiring_verification_json;
  let arr: unknown[] = [];
  if (Array.isArray(raw)) {
    arr = raw;
  } else if (typeof raw === 'string' && raw.trim()) {
    try {
      const parsed = JSON.parse(raw);
      if (Array.isArray(parsed)) arr = parsed;
    } catch {
      arr = [];
    }
  }
  return arr
    .map((c) => (typeof c === 'string' ? { claim: c } : (c as { claim: string; verified?: boolean })))
    .filter((c) => Boolean(c?.claim));
}

export const ContentGeneratorTab: React.FC<ContentGeneratorTabProps> = ({
  sessionNonce = 0,
  initialTopic,
  initialOpportunity,
  initialDraft,
  initialResearchContext,
  initialTone,
  initialAudience,
  onSaveDraft,
  onBranchVersion,
  onScheduleDraft,
  onRepurposeTopic,
  onRankTitles,
  onGenerateContent,
  onToast,
}) => {
  const [platform, setPlatform] = useState<ContentPlatform>(initialDraft?.platform || 'youtube');
  const [topic, setTopic] = useState<string>(
    initialDraft?.topic || initialTopic || initialOpportunity?.topic || ''
  );
  const [audience, setAudience] = useState<string>(initialAudience || 'lore');
  const [tone, setTone] = useState<string>(initialTone || 'analytical');
  const [durationSeconds, setDurationSeconds] = useState<number>(45);
  const [includeSpoilers, setIncludeSpoilers] = useState<boolean>(false);
  const [researchContext, setResearchContext] = useState<string>(initialResearchContext || '');
  const settingsHydratedRef = useRef<boolean>(false);

  // Current Generated Draft State
  const [currentDraft, setCurrentDraft] = useState<GeneratedContentItem | null>(initialDraft || null);
  const [isGenerating, setIsGenerating] = useState<boolean>(false);
  const [isSaving, setIsSaving] = useState<boolean>(false);
  const [isRepurposing, setIsRepurposing] = useState<boolean>(false);
  const [isRankingTitles, setIsRankingTitles] = useState<boolean>(false);
  const [rankedTitles, setRankedTitles] = useState<RankedTitleItem[]>([]);
  const [showTitlesModal, setShowTitlesModal] = useState<boolean>(false);
  const [repurposeModalOpen, setRepurposeModalOpen] = useState<boolean>(false);
  const [selectedRepurposePlatforms, setSelectedRepurposePlatforms] = useState<ContentPlatform[]>([
    'shorts',
    'carousel',
    'x_thread',
  ]);

  // Editable fields for live preview
  const [title, setTitle] = useState<string>(initialDraft?.title || '');
  const [hook, setHook] = useState<string>(initialDraft?.hook || '');
  const [scriptBody, setScriptBody] = useState<string>(initialDraft?.script_body || '');
  const [description, setDescription] = useState<string>(initialDraft?.description || '');
  const [hashtags, setHashtags] = useState<string>(extractHashtagsArray(initialDraft).join(' '));

  useEffect(() => {
    if (!settingsHydratedRef.current && (initialTone || initialAudience)) {
      if (initialTone) setTone(initialTone);
      if (initialAudience) setAudience(initialAudience);
      settingsHydratedRef.current = true;
    }
  }, [initialTone, initialAudience]);

  useEffect(() => {
    if (initialDraft) {
      setCurrentDraft(initialDraft);
      setPlatform(initialDraft.platform);
      setTopic(initialDraft.topic || '');
      setTitle(initialDraft.title || '');
      setHook(initialDraft.hook || '');
      setScriptBody(initialDraft.script_body || '');
      setDescription(initialDraft.description || '');
      setHashtags(extractHashtagsArray(initialDraft).join(' '));
      return;
    }

    if (sessionNonce > 0) {
      setCurrentDraft(null);
      setTitle('');
      setHook('');
      setScriptBody('');
      setDescription('');
      setHashtags('');
      setTopic(initialTopic || initialOpportunity?.topic || '');
      setResearchContext(initialResearchContext || '');
    }
  }, [sessionNonce, initialDraft, initialTopic, initialOpportunity, initialResearchContext]);

  const handleGenerate = async () => {
    if (!topic.trim()) {
      onToast('Please enter a content topic', 'error');
      return;
    }
    setIsGenerating(true);
    try {
      const generated = await onGenerateContent({
        opportunity_id: initialOpportunity?.id,
        topic: topic.trim(),
        platform,
        audience,
        tone,
        include_spoilers: includeSpoilers,
        duration_seconds: durationSeconds,
        research_context: researchContext,
      });
      setCurrentDraft(generated);
      setTitle(generated.title);
      setHook(generated.hook || '');
      setScriptBody(generated.script_body);
      setDescription(generated.description || '');
      setHashtags(extractHashtagsArray(generated).join(' '));
      onToast(`Generated high-fidelity ${platform} draft!`, 'success');
    } catch {
      onToast('Generation failed. Please try again.', 'error');
    } finally {
      setIsGenerating(false);
    }
  };

  const handleFetchRankedTitles = async () => {
    if (!topic.trim()) {
      onToast('Please enter a topic to rank titles', 'error');
      return;
    }
    setIsRankingTitles(true);
    setShowTitlesModal(true);
    try {
      const titles = await onRankTitles(topic.trim(), platform, audience);
      setRankedTitles(titles);
    } catch {
      onToast('Failed to rank titles', 'error');
    } finally {
      setIsRankingTitles(false);
    }
  };

  const applyRankedTitle = (ranked: RankedTitleItem) => {
    setTitle(ranked.title);
    setShowTitlesModal(false);
    onToast(`Applied ${ranked.style} title!`, 'success');
  };

  const resolveFormatForPlatform = (plat: ContentPlatform): string => {
    if (plat === 'youtube') return 'youtube_video';
    if (plat === 'carousel') return 'carousel_slides';
    if (plat === 'x_thread') return 'social_thread';
    if (plat === 'facebook') return 'facebook_post';
    return 'short_video';
  };

  const buildDraftPayload = (forBranch = false): Partial<GeneratedContentItem> => {
    const parsedTags = hashtags.split(/[\s,]+/).filter(Boolean);
    const baseId = currentDraft?.id && currentDraft.id > 0 ? currentDraft.id : undefined;
    return {
      ...(forBranch ? {} : { id: baseId }),
      opportunity_id: currentDraft?.opportunity_id ?? initialOpportunity?.id ?? null,
      anime_id: currentDraft?.anime_id ?? initialOpportunity?.anime_id ?? null,
      character_id: currentDraft?.character_id ?? initialOpportunity?.character_id ?? null,
      title: title.trim(),
      platform,
      format: resolveFormatForPlatform(platform),
      topic: topic.trim(),
      hook: hook.trim(),
      script_body: scriptBody.trim(),
      description: description.trim(),
      hashtags: parsedTags,
      hashtags_json: JSON.stringify(parsedTags),
      ...(researchContext.trim() ? { research_context: { summary: researchContext.trim() } } : {}),
      claims_requiring_verification: extractVerificationClaims(currentDraft).map((c) => c.claim),
      status: currentDraft?.status || 'draft',
      ...(forBranch ? {} : { version: currentDraft?.version || 1 }),
    };
  };

  const handleSave = async () => {
    if (!title.trim() || !scriptBody.trim()) {
      onToast('Please provide at least a title and script body before saving', 'error');
      return;
    }

    setIsSaving(true);
    try {
      const saved = await onSaveDraft(buildDraftPayload(false));
      if (saved && saved.id) {
        setCurrentDraft(saved);
      }
    } catch {
      // Parent mutation handles error notification
    } finally {
      setIsSaving(false);
    }
  };

  const handleBranchNewVersion = async () => {
    if (!onBranchVersion || !currentDraft?.id || currentDraft.id <= 0) return;
    if (!title.trim() || !scriptBody.trim()) {
      onToast('Please provide at least a title and script body before branching', 'error');
      return;
    }
    setIsSaving(true);
    try {
      const branched = await onBranchVersion(currentDraft.id, buildDraftPayload(true));
      if (branched && branched.id) {
        setCurrentDraft(branched);
      }
    } catch {
      // Parent mutation handles error notification
    } finally {
      setIsSaving(false);
    }
  };

  const handleCopyToClipboard = (text: string, label: string) => {
    void copyTextToClipboard(text, {
      onSuccess: () => onToast(`Copied ${label} to clipboard`, 'success'),
      onError: () => onToast(`Clipboard unavailable for ${label}`, 'error'),
    });
  };

  const handleExportMarkdown = () => {
    const md = `# ${title}\n\n**Platform:** ${platform}\n**Topic:** ${topic}\n**Hook:** ${hook}\n\n---\n\n${scriptBody}\n\n---\n\n## Description\n${description}\n\n## Tags\n${hashtags}\n`;
    triggerBlobDownload(md, 'text/markdown', safeExportFilename(title, 'md'));
    onToast('Exported Markdown file', 'success');
  };

  const handleExportJson = () => {
    const data = {
      title,
      platform,
      topic,
      hook,
      script_body: scriptBody,
      description,
      hashtags: hashtags.split(/\s+/).filter(Boolean),
      slides: currentDraft?.slides_breakdown || [],
      metadata: {
        audience,
        tone,
        include_spoilers: includeSpoilers,
      },
    };
    triggerBlobDownload(JSON.stringify(data, null, 2), 'application/json', safeExportFilename(title, 'json'));
    onToast('Exported JSON file', 'success');
  };

  const wordCount = scriptBody.trim() ? scriptBody.trim().split(/\s+/).length : 0;
  const estimatedWatchMinutes = Math.max(1, Math.round(wordCount / 130));
  const verificationClaims = extractVerificationClaims(currentDraft);
  const isShortFormPlatform = platform === 'shorts' || platform === 'reels' || platform === 'tiktok';

  return (
    <div className="space-y-6">
      {/* Platform Tabs Selector */}
      <div className="flex flex-wrap items-center gap-2 p-1.5 rounded-2xl border border-slate-200/80 dark:border-white/[0.08] bg-white/70 dark:bg-[#141b29]/80 backdrop-blur-md">
        {STUDIO_PLATFORMS.map((p) => {
          const active = platform === p.id;
          return (
            <button
              key={p.id}
              onClick={() => setPlatform(p.id)}
              className={`flex items-center gap-2 rounded-xl px-3.5 py-2 text-xs font-semibold transition-all ${
                active
                  ? 'bg-orange-600 text-white shadow-xs'
                  : 'text-slate-600 dark:text-slate-400 hover:bg-slate-100 dark:hover:bg-white/[0.05] hover:text-slate-900 dark:hover:text-white'
              }`}
            >
              {renderPlatformIcon(p.id)}
              <span>{p.label}</span>
            </button>
          );
        })}
      </div>

      {/* Production Controls Configuration Bar */}
      <div className="rounded-2xl border border-slate-200/80 dark:border-white/[0.08] bg-white/70 dark:bg-[#141b29]/80 p-5 backdrop-blur-md shadow-xs space-y-4">
        <div className="grid grid-cols-1 md:grid-cols-4 gap-4">
          {/* Topic Input */}
          <div className="md:col-span-2 space-y-1">
            <label htmlFor="cgen-core-topic" className="text-[11px] font-bold uppercase tracking-wider text-slate-500 dark:text-slate-400">
              Core Topic / Franchise Subject
            </label>
            <input
              id="cgen-core-topic"
              type="text"
              value={topic}
              onChange={(e) => setTopic(e.target.value)}
              placeholder="e.g. Enter topic, character arc, theory, or breaking news..."
              className="w-full rounded-xl border border-slate-200 dark:border-white/10 bg-white dark:bg-slate-900 px-3.5 py-2 text-xs text-slate-900 dark:text-white focus:outline-none focus:ring-1 focus:ring-orange-500"
            />
          </div>

          {/* Target Audience */}
          <div className="space-y-1">
            <label className="text-[11px] font-bold uppercase tracking-wider text-slate-500 dark:text-slate-400">
              Target Audience
            </label>
            <CustomSelect
              value={audience}
              onChange={setAudience}
              size="md"
              className="w-full"
              options={AUDIENCES.map((a) => ({
                value: a.id,
                label: a.label,
              }))}
            />
          </div>

          {/* Tone */}
          <div className="space-y-1">
            <label className="text-[11px] font-bold uppercase tracking-wider text-slate-500 dark:text-slate-400">
              Editorial Tone
            </label>
            <CustomSelect
              value={tone}
              onChange={setTone}
              size="md"
              className="w-full"
              options={TONES.map((t) => ({
                value: t.id,
                label: t.label,
              }))}
            />
          </div>
        </div>

        {/* Second Row: Spoilers Toggle, Duration & Actions */}
        <div className="flex flex-col sm:flex-row sm:items-center sm:justify-between gap-3 pt-2 border-t border-slate-200/60 dark:border-white/[0.05]">
          <div className="flex flex-wrap items-center gap-3">
            <label className="inline-flex items-center gap-2 text-xs font-semibold text-slate-700 dark:text-slate-300 cursor-pointer">
              <input
                type="checkbox"
                checked={includeSpoilers}
                onChange={(e) => setIncludeSpoilers(e.target.checked)}
                className="h-4 w-4 rounded border-slate-300 text-orange-600 focus:ring-orange-500"
              />
              <span>Allow Manga Spoilers</span>
            </label>
            <span className="text-[11px] text-slate-400">
              {includeSpoilers ? '(Covers unadapted manga chapters)' : '(Strictly anime-only safe)'}
            </span>

            {isShortFormPlatform && (
              <div className="flex items-center gap-1.5 pl-2 border-l border-slate-200 dark:border-white/10">
                <span className="text-[11px] font-semibold text-slate-400">Length:</span>
                {DURATION_OPTIONS.map((sec) => (
                  <button
                    key={sec}
                    type="button"
                    onClick={() => setDurationSeconds(sec)}
                    className={`px-2 py-0.5 rounded-lg text-[11px] font-mono font-semibold transition ${
                      durationSeconds === sec
                        ? 'bg-orange-600 text-white'
                        : 'bg-slate-100 dark:bg-slate-800 text-slate-600 dark:text-slate-300'
                    }`}
                  >
                    {sec}s
                  </button>
                ))}
              </div>
            )}
          </div>

          <div className="flex flex-wrap items-center gap-2">
            <button
              type="button"
              onClick={handleFetchRankedTitles}
              disabled={isRankingTitles}
              className="inline-flex items-center gap-1.5 rounded-xl border border-slate-200 dark:border-white/10 bg-white dark:bg-slate-900 px-3.5 py-1.5 text-xs font-semibold text-slate-700 dark:text-slate-200 hover:bg-slate-50 dark:hover:bg-slate-800 transition disabled:opacity-50"
            >
              <IconTarget size={14} className="text-orange-500" />
              <span>9-Style Title Ranker</span>
            </button>

            {currentDraft && currentDraft.id > 0 && (
              <button
                type="button"
                onClick={() => {
                  setSelectedRepurposePlatforms((prev) => prev.filter((id) => id !== platform));
                  setRepurposeModalOpen(true);
                }}
                className="inline-flex items-center gap-1.5 rounded-xl border border-slate-200 dark:border-white/10 bg-white dark:bg-slate-900 px-3.5 py-1.5 text-xs font-semibold text-purple-600 dark:text-purple-400 hover:bg-slate-50 dark:hover:bg-slate-800 transition"
              >
                <IconRepurpose size={14} />
                <span>Repurpose Topic</span>
              </button>
            )}

            <button
              type="button"
              onClick={handleGenerate}
              disabled={isGenerating}
              className="inline-flex items-center gap-2 rounded-xl bg-orange-600 px-4 py-2 text-xs font-semibold text-white shadow-xs hover:bg-orange-500 transition disabled:opacity-50"
            >
              <IconRefresh className={`h-3.5 w-3.5 ${isGenerating ? 'animate-spin' : ''}`} />
              <span>{isGenerating ? 'Synthesizing...' : 'Generate Platform Content'}</span>
            </button>
          </div>
        </div>

        {researchContext.trim() && (
          <div className="rounded-xl border border-emerald-500/25 bg-emerald-500/[0.04] p-3 flex items-start justify-between gap-3 text-xs">
            <div className="space-y-1 min-w-0">
              <div className="font-semibold text-emerald-700 dark:text-emerald-400">
                Grounded Research Context Active
              </div>
              <p className="text-[11px] text-slate-600 dark:text-slate-300 line-clamp-2 whitespace-pre-line">
                {researchContext}
              </p>
            </div>
            <button
              type="button"
              onClick={() => setResearchContext('')}
              className="shrink-0 text-[11px] font-semibold text-slate-500 hover:text-rose-500 transition"
            >
              Clear
            </button>
          </div>
        )}
      </div>

      {/* Main Production Workspace */}
      <div className="grid grid-cols-1 lg:grid-cols-3 gap-6">
        {/* Left Column: Script & Content Editor (2 cols) */}
        <div className="lg:col-span-2 space-y-4">
          <div className="rounded-2xl border border-slate-200/80 dark:border-white/[0.08] bg-white/70 dark:bg-[#141b29]/80 p-5 backdrop-blur-md shadow-xs space-y-4">
            <div className="flex items-center justify-between pb-2 border-b border-slate-200/80 dark:border-white/[0.08]">
              <div className="flex items-center gap-2">
                <IconPosts size={16} className="text-orange-500" />
                <h3 className="text-sm font-bold text-slate-900 dark:text-white">
                  Interactive Production Editor
                </h3>
                {currentDraft?.generation_mode && (
                  <span
                    className={`px-2 py-0.5 rounded-full text-[10px] font-semibold border ${
                      currentDraft.generation_mode === 'fallback'
                        ? 'bg-amber-500/10 text-amber-500 border-amber-500/25'
                        : 'bg-emerald-500/10 text-emerald-500 border-emerald-500/25'
                    }`}
                  >
                    {currentDraft.generation_mode === 'fallback'
                      ? 'Template Fallback (LLM Offline)'
                      : `AI Generated (${currentDraft.llm_provider || 'llm'})`}
                  </span>
                )}
              </div>
              <div className="flex items-center gap-2 text-xs font-mono text-slate-500 dark:text-slate-400">
                <span>{wordCount} words</span>
                <span>•</span>
                <span>~{estimatedWatchMinutes} min runtime</span>
              </div>
            </div>

            {/* Title field */}
            <div className="space-y-1">
              <div className="flex items-center justify-between">
                <label htmlFor="cgen-headline-title" className="text-[11px] font-bold uppercase tracking-wider text-slate-500 dark:text-slate-400">
                  Headline / Title
                </label>
                <button
                  type="button"
                  onClick={handleFetchRankedTitles}
                  className="text-[11px] font-semibold text-orange-600 dark:text-orange-400 hover:underline"
                >
                  Rank Alternative Styles
                </button>
              </div>
              <input
                id="cgen-headline-title"
                type="text"
                value={title}
                onChange={(e) => setTitle(e.target.value)}
                placeholder="Click 'Generate' or enter title here..."
                className="w-full rounded-xl border border-slate-200 dark:border-white/10 bg-white dark:bg-slate-900 px-3.5 py-2 text-xs font-bold text-slate-900 dark:text-white focus:outline-none focus:ring-1 focus:ring-orange-500"
              />
            </div>

            {/* Hook field */}
            <div className="space-y-1">
              <label htmlFor="cgen-opening-hook" className="text-[11px] font-bold uppercase tracking-wider text-slate-500 dark:text-slate-400">
                Opening Hook / First 3-Second Retention Trigger
              </label>
              <textarea
                id="cgen-opening-hook"
                rows={2}
                value={hook}
                onChange={(e) => setHook(e.target.value)}
                placeholder="The immediate hook that stops the user from scrolling..."
                className="w-full rounded-xl border border-slate-200 dark:border-white/10 bg-white dark:bg-slate-900 px-3.5 py-2 text-xs text-slate-900 dark:text-white focus:outline-none focus:ring-1 focus:ring-orange-500 resize-none font-medium italic"
              />
            </div>

            {/* Script body */}
            <div className="space-y-1">
              <label htmlFor="cgen-script-body" className="text-[11px] font-bold uppercase tracking-wider text-slate-500 dark:text-slate-400">
                Full Script / Scene breakdown (Markdown)
              </label>
              <textarea
                id="cgen-script-body"
                rows={16}
                value={scriptBody}
                onChange={(e) => setScriptBody(e.target.value)}
                placeholder="Content script with timestamps, visual cues, and narrator lines..."
                className="w-full rounded-xl border border-slate-200 dark:border-white/10 bg-white dark:bg-slate-900 p-4 font-mono text-xs leading-relaxed text-slate-900 dark:text-slate-100 focus:outline-none focus:ring-1 focus:ring-orange-500"
              />
            </div>

            {/* Carousel Slide breakdown (if platform is carousel) */}
            {platform === 'carousel' && currentDraft?.slides_breakdown && (
              <div className="space-y-3 pt-3 border-t border-slate-200/80 dark:border-white/[0.08]">
                <h4 className="text-xs font-bold uppercase tracking-wider text-slate-900 dark:text-white">
                  Carousel Slide-by-Slide Design Cards ({currentDraft.slides_breakdown.length} Slides)
                </h4>
                <div className="grid grid-cols-1 sm:grid-cols-2 gap-3">
                  {currentDraft.slides_breakdown.map((slide) => (
                    <div
                      key={slide.slide_number}
                      className="rounded-xl border border-slate-200 dark:border-white/10 bg-slate-50 dark:bg-slate-900/60 p-3.5 space-y-2 text-xs"
                    >
                      <div className="flex items-center justify-between text-[11px] font-bold text-amber-500">
                        <span>SLIDE #{slide.slide_number}</span>
                        {slide.swipe_cue && <span className="text-[10px] text-slate-400">{slide.swipe_cue}</span>}
                      </div>
                      <div className="font-bold text-slate-900 dark:text-white">{slide.header}</div>
                      <p className="text-slate-600 dark:text-slate-300 text-[11px] leading-relaxed">{slide.body}</p>
                      {slide.visual_instructions && (
                        <div className="text-[10px] text-slate-400 italic bg-black/10 dark:bg-white/5 p-2 rounded-lg">
                          Visual Note: {slide.visual_instructions}
                        </div>
                      )}
                    </div>
                  ))}
                </div>
              </div>
            )}

            {/* Bottom Actions */}
            <div className="flex flex-wrap items-center justify-between gap-3 pt-4 border-t border-slate-200/80 dark:border-white/[0.08]">
              <div className="flex items-center gap-2">
                <button
                  type="button"
                  onClick={() => handleCopyToClipboard(scriptBody, 'Script')}
                  className="rounded-xl border border-slate-200 dark:border-white/10 bg-white dark:bg-slate-900 px-3 py-1.5 text-xs font-semibold text-slate-700 dark:text-slate-300 hover:bg-slate-50 dark:hover:bg-slate-800 transition"
                >
                  Copy Script
                </button>
                <button
                  type="button"
                  onClick={handleExportMarkdown}
                  className="rounded-xl border border-slate-200 dark:border-white/10 bg-white dark:bg-slate-900 px-3 py-1.5 text-xs font-semibold text-slate-700 dark:text-slate-300 hover:bg-slate-50 dark:hover:bg-slate-800 transition"
                >
                  Export .MD
                </button>
                <button
                  type="button"
                  onClick={handleExportJson}
                  className="rounded-xl border border-slate-200 dark:border-white/10 bg-white dark:bg-slate-900 px-3 py-1.5 text-xs font-semibold text-slate-700 dark:text-slate-300 hover:bg-slate-50 dark:hover:bg-slate-800 transition"
                >
                  Export JSON
                </button>
              </div>

              <div className="flex flex-wrap items-center gap-2">
                <button
                  type="button"
                  onClick={async () => {
                    if (currentDraft && currentDraft.id > 0) {
                      onScheduleDraft(currentDraft);
                      return;
                    }
                    if (!title.trim() || !scriptBody.trim()) {
                      onToast('Save a title and script body before scheduling', 'error');
                      return;
                    }
                    try {
                      const saved = await onSaveDraft(buildDraftPayload(false));
                      if (saved && saved.id) {
                        setCurrentDraft(saved);
                        onScheduleDraft(saved);
                      }
                    } catch {
                      // Parent mutation handles error notification
                    }
                  }}
                  className="inline-flex items-center gap-1.5 rounded-xl border border-purple-500/30 bg-purple-600/10 px-4 py-2 text-xs font-semibold text-purple-600 dark:text-purple-400 hover:bg-purple-600 hover:text-white transition"
                  title="Schedule this draft in the publication calendar"
                >
                  <IconCalendar size={13} />
                  <span>Schedule Broadcast</span>
                </button>
                {onBranchVersion && currentDraft && currentDraft.id > 0 && (
                  <button
                    type="button"
                    disabled={isSaving}
                    onClick={handleBranchNewVersion}
                    className="rounded-xl border border-slate-200 dark:border-white/10 bg-white dark:bg-slate-900 px-3.5 py-2 text-xs font-semibold text-slate-700 dark:text-slate-200 hover:bg-slate-50 dark:hover:bg-slate-800 transition disabled:opacity-50"
                  >
                    Save New Version (v{currentDraft.version + 1})
                  </button>
                )}
                <button
                  type="button"
                  disabled={isSaving}
                  onClick={handleSave}
                  className="rounded-xl bg-orange-600 px-4 py-2 text-xs font-semibold text-white shadow-xs hover:bg-orange-500 transition disabled:opacity-50"
                >
                  {isSaving ? 'Saving...' : currentDraft && currentDraft.id > 0 ? 'Update Draft' : 'Save as Draft'}
                </button>
              </div>
            </div>
          </div>
        </div>

        {/* Right Column: Metadata, Thumbnail Concept & Fact Verification Check (1 col) */}
        <div className="space-y-4">
          {/* Description & Hashtags Card */}
          <div className="rounded-2xl border border-slate-200/80 dark:border-white/[0.08] bg-white/70 dark:bg-[#141b29]/80 p-5 backdrop-blur-md shadow-xs space-y-4">
            <h4 className="text-xs font-bold uppercase tracking-wider text-slate-900 dark:text-white">
              Platform Description &amp; Hashtags
            </h4>

            <div className="space-y-1">
              <label htmlFor="cgen-seo-description" className="text-[11px] font-bold text-slate-500 dark:text-slate-400">
                SEO Description
              </label>
              <textarea
                id="cgen-seo-description"
                rows={4}
                value={description}
                onChange={(e) => setDescription(e.target.value)}
                placeholder="Platform description with key terms..."
                className="w-full rounded-xl border border-slate-200 dark:border-white/10 bg-white dark:bg-slate-900 p-2.5 text-xs text-slate-900 dark:text-white focus:outline-none focus:ring-1 focus:ring-orange-500 resize-none"
              />
            </div>

            <div className="space-y-1">
              <label htmlFor="cgen-optimized-hashtags" className="text-[11px] font-bold text-slate-500 dark:text-slate-400">
                Optimized Hashtags
              </label>
              <input
                id="cgen-optimized-hashtags"
                type="text"
                value={hashtags}
                onChange={(e) => setHashtags(e.target.value)}
                className="w-full rounded-xl border border-slate-200 dark:border-white/10 bg-white dark:bg-slate-900 px-3 py-2 text-xs text-slate-900 dark:text-white focus:outline-none focus:ring-1 focus:ring-orange-500"
              />
            </div>
          </div>

          {/* Visual Thumbnail & Directing Concept */}
          {currentDraft?.visual_concept && (
            <div className="rounded-2xl border border-slate-200/80 dark:border-white/[0.08] bg-white/70 dark:bg-[#141b29]/80 p-5 backdrop-blur-md shadow-xs space-y-2">
              <h4 className="text-xs font-bold uppercase tracking-wider text-slate-900 dark:text-white">
                Visual Concept &amp; Thumbnail Directing
              </h4>
              <p className="text-xs text-slate-700 dark:text-slate-300 leading-relaxed bg-slate-50 dark:bg-white/[0.02] p-3 rounded-xl border border-slate-200/60 dark:border-white/[0.04]">
                {currentDraft.visual_concept}
              </p>
            </div>
          )}

          {/* Claims Requiring Verification Checklist */}
          {verificationClaims.length > 0 && (
            <div className="rounded-2xl border border-slate-200/80 dark:border-white/[0.08] bg-white/70 dark:bg-[#141b29]/80 p-5 backdrop-blur-md shadow-xs space-y-3">
              <h4 className="text-xs font-bold uppercase tracking-wider text-slate-900 dark:text-white flex items-center gap-2">
                <IconAlertTriangle size={14} className="text-amber-500" />
                Claims Requiring Verification
              </h4>
              <ul className="space-y-2 text-xs">
                {verificationClaims.map((c, i) => (
                  <li key={i} className="flex items-start gap-2 text-slate-700 dark:text-slate-300">
                    {c.verified ? (
                      <IconCheckCircle size={14} className="text-emerald-500 shrink-0 mt-0.5" />
                    ) : (
                      <IconAlertTriangle size={14} className="text-amber-500 shrink-0 mt-0.5" />
                    )}
                    <span>{c.claim}</span>
                  </li>
                ))}
              </ul>
            </div>
          )}
        </div>
      </div>

      {/* 9-Style Title Ranker Modal */}
      <AppDialog
        open={showTitlesModal}
        onClose={() => setShowTitlesModal(false)}
        title="9-Style Title Ranker & CTR Engine"
        subtitle="Benchmarked against Curiosity, Clarity, Search Intent, and Clickbait Penalties"
        icon={<IconTarget size={16} />}
        maxWidthClass="max-w-3xl"
      >
        {isRankingTitles ? (
          <div className="py-12 text-center space-y-2">
            <IconRefresh className="h-6 w-6 animate-spin mx-auto text-orange-500" />
            <p className="text-xs text-slate-500">Scoring 9 editorial title variations...</p>
          </div>
        ) : (
          <div className="space-y-3">
            {rankedTitles.map((item, idx) => (
              <div
                key={`${item.style}-${idx}`}
                className="rounded-xl border border-slate-200/80 dark:border-white/[0.08] bg-slate-50/70 dark:bg-white/[0.02] p-4 flex flex-col sm:flex-row sm:items-center sm:justify-between gap-3 hover:border-orange-500/40 transition"
              >
                <div className="space-y-1 min-w-0 max-w-xl">
                  <div className="flex flex-wrap items-center gap-2">
                    <span className="px-2 py-0.5 rounded-full text-[10px] font-bold uppercase tracking-wider bg-orange-500/10 text-orange-600 dark:text-orange-400">
                      {item.style.replace(/_/g, ' ')}
                    </span>
                    <span className="text-[10px] text-slate-400 font-mono">
                      Readability: {item.readability_score}% • Clarity: {item.clarity_score}% • Search: {item.search_intent_score}% • Curiosity: {item.curiosity_score}%
                    </span>
                    {item.clickbait_penalty > 0 && (
                      <span className="text-[10px] text-rose-500 font-mono">
                        -{item.clickbait_penalty} clickbait penalty
                      </span>
                    )}
                  </div>
                  <h4 className="text-xs font-bold text-slate-900 dark:text-white leading-snug">
                    {item.title}
                  </h4>
                  <p className="text-[11px] text-slate-500 dark:text-slate-400 italic">
                    {item.critique}
                  </p>
                </div>

                <div className="flex items-center gap-3 shrink-0">
                  <div className="flex flex-col items-center px-3 py-1.5 rounded-xl bg-orange-500/10 text-orange-600 dark:text-orange-400">
                    <span className="font-mono text-base font-black leading-none">{item.score}</span>
                    <span className="text-[9px] font-bold uppercase tracking-wider">Score</span>
                  </div>
                  <button
                    type="button"
                    onClick={() => applyRankedTitle(item)}
                    className="rounded-xl bg-orange-600 px-3 py-1.5 text-xs font-semibold text-white shadow-xs hover:bg-orange-500 transition"
                  >
                    Apply Title
                  </button>
                </div>
              </div>
            ))}
          </div>
        )}
      </AppDialog>

      {/* Repurpose Modal */}
      <AppDialog
        open={Boolean(repurposeModalOpen && currentDraft)}
        onClose={() => {
          if (!isRepurposing) setRepurposeModalOpen(false);
        }}
        title="Repurpose Topic Across Platforms"
        subtitle={currentDraft ? `Adapt "${currentDraft.topic}" across channels` : undefined}
        icon={<IconRepurpose size={16} />}
        maxWidthClass="max-w-lg"
        footer={
          <>
            <button
              type="button"
              disabled={isRepurposing}
              onClick={() => setRepurposeModalOpen(false)}
              className="rounded-xl border border-slate-200 dark:border-white/10 px-4 py-2 text-xs font-semibold text-slate-700 dark:text-slate-300 disabled:opacity-50"
            >
              Cancel
            </button>
            <button
              type="button"
              disabled={isRepurposing || selectedRepurposePlatforms.length === 0 || !currentDraft}
              onClick={async () => {
                if (!currentDraft) return;
                if (selectedRepurposePlatforms.length === 0) {
                  onToast('Select at least one target platform', 'error');
                  return;
                }
                setIsRepurposing(true);
                try {
                  await onRepurposeTopic(currentDraft.id, selectedRepurposePlatforms, {
                    tone,
                    include_spoilers: includeSpoilers,
                  });
                  setRepurposeModalOpen(false);
                } catch {
                  // Parent handles error toast
                } finally {
                  setIsRepurposing(false);
                }
              }}
              className="inline-flex items-center gap-2 rounded-xl bg-purple-600 px-4 py-2 text-xs font-semibold text-white shadow-xs hover:bg-purple-500 transition disabled:opacity-50"
            >
              {isRepurposing && <IconRefresh className="h-3.5 w-3.5 animate-spin" />}
              <span>{isRepurposing ? 'Repurposing...' : 'Execute Multi-Platform Repurpose'}</span>
            </button>
          </>
        }
      >
        <div className="space-y-4">
          <p className="text-xs text-slate-600 dark:text-slate-400 leading-relaxed">
            Instantly adapt this verified topic (&quot;{currentDraft?.topic}&quot;) into platform-tailored scripts, preserving confirmed facts and angle while formatting for each channel.
          </p>

          <div className="space-y-2">
            <label className="text-[11px] font-bold uppercase tracking-wider text-slate-400">
              Select Target Platforms:
            </label>
            <div className="grid grid-cols-2 gap-2">
              {STUDIO_PLATFORMS.filter((p) => p.id !== platform).map((p) => {
                const active = selectedRepurposePlatforms.includes(p.id);
                return (
                  <button
                    type="button"
                    key={p.id}
                    onClick={() =>
                      setSelectedRepurposePlatforms((prev) =>
                        prev.includes(p.id) ? prev.filter((x) => x !== p.id) : [...prev, p.id]
                      )
                    }
                    className={`flex items-center gap-2 p-2.5 rounded-xl border text-xs font-semibold transition ${
                      active
                        ? 'border-purple-500 bg-purple-500/10 text-purple-600 dark:text-purple-400'
                        : 'border-slate-200 dark:border-white/10 text-slate-600 dark:text-slate-400'
                    }`}
                  >
                    {renderPlatformIcon(p.id)}
                    <span>{p.label}</span>
                  </button>
                );
              })}
            </div>
          </div>
        </div>
      </AppDialog>
    </div>
  );
};
