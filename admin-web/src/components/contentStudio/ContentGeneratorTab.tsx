import React, { useState, useEffect } from 'react';
import { CustomSelect } from '../CustomDropdown';
import {
  IconPosts,
  IconArrowRight,
  IconRefresh,
  IconCheckCircle,
  IconAlertTriangle,
  IconSliders,
  IconRepurpose,
  IconPlatformYoutube,
  IconPlatformTikTok,
  IconPlatformInstagram,
  IconPlatformX,
  IconPlatformCarousel,
  IconLayers,
  IconDownload,
  IconBookmarkRibbon,
  IconTarget,
  IconCalendar,
} from '../MinimalistIcons';
import type {
  GeneratedContentItem,
  ContentPlatform,
  RankedTitleItem,
  TitleStyleType,
  ContentOpportunity,
} from '../../types/admin';

interface ContentGeneratorTabProps {
  initialTopic?: string;
  initialOpportunity?: ContentOpportunity | null;
  initialDraft?: GeneratedContentItem | null;
  initialResearchContext?: string;
  initialTone?: string;
  initialAudience?: string;
  onSaveDraft: (draft: Partial<GeneratedContentItem>) => Promise<GeneratedContentItem>;
  onScheduleDraft: (draft: GeneratedContentItem) => void;
  onRepurposeTopic: (contentId: number, platforms: ContentPlatform[]) => void;
  onRankTitles: (topic: string, platform: string, audience: string) => Promise<RankedTitleItem[]>;
  onGenerateContent: (payload: {
    opportunity_id?: number;
    topic: string;
    platform: ContentPlatform;
    audience?: string;
    tone?: string;
    include_spoilers?: boolean;
    research_context?: string;
  }) => Promise<GeneratedContentItem>;
  onToast: (msg: string, type?: 'success' | 'error') => void;
}

const PLATFORMS: { id: ContentPlatform; label: string; icon: React.ComponentType<{ className?: string }> }[] = [
  { id: 'youtube', label: 'YouTube Long-form', icon: IconPlatformYoutube },
  { id: 'shorts', label: 'YouTube Shorts', icon: IconPlatformTikTok },
  { id: 'reels', label: 'Instagram Reels', icon: IconPlatformInstagram },
  { id: 'tiktok', label: 'TikTok Video', icon: IconPlatformTikTok },
  { id: 'carousel', label: 'IG Carousel Slides', icon: IconPlatformCarousel },
  { id: 'x_thread', label: 'X (Twitter) Thread', icon: IconPlatformX },
];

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

export const ContentGeneratorTab: React.FC<ContentGeneratorTabProps> = ({
  initialTopic,
  initialOpportunity,
  initialDraft,
  initialResearchContext,
  initialTone,
  initialAudience,
  onSaveDraft,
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
  const [includeSpoilers, setIncludeSpoilers] = useState<boolean>(false);
  const [researchContext, setResearchContext] = useState<string>(initialResearchContext || '');

  // Current Generated Draft State
  const [currentDraft, setCurrentDraft] = useState<GeneratedContentItem | null>(initialDraft || null);
  const [isGenerating, setIsGenerating] = useState<boolean>(false);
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
  const [title, setTitle] = useState<string>('');
  const [hook, setHook] = useState<string>('');
  const [scriptBody, setScriptBody] = useState<string>('');
  const [description, setDescription] = useState<string>('');
  const [hashtags, setHashtags] = useState<string>('');

  useEffect(() => {
    if (initialTopic) setTopic(initialTopic);
  }, [initialTopic]);

  useEffect(() => {
    if (initialOpportunity) {
      setTopic(initialOpportunity.topic);
    }
  }, [initialOpportunity]);

  useEffect(() => {
    if (initialResearchContext !== undefined) {
      setResearchContext(initialResearchContext);
    }
  }, [initialResearchContext]);

  useEffect(() => {
    if (!initialDraft) return;
    setCurrentDraft(initialDraft);
    setPlatform(initialDraft.platform);
    setTopic(initialDraft.topic || '');
    setTitle(initialDraft.title || '');
    setHook(initialDraft.hook || '');
    setScriptBody(initialDraft.script_body || '');
    setDescription(initialDraft.description || '');
    const tags = Array.isArray(initialDraft.hashtags_json)
      ? initialDraft.hashtags_json
      : Array.isArray((initialDraft as any).hashtags)
        ? (initialDraft as any).hashtags
        : [];
    setHashtags(tags.join(' '));
  }, [initialDraft]);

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
        research_context: researchContext,
      });
      setCurrentDraft(generated);
      setTitle(generated.title);
      setHook(generated.hook || '');
      setScriptBody(generated.script_body);
      setDescription(generated.description || '');
      if (Array.isArray(generated.hashtags_json)) {
        setHashtags(generated.hashtags_json.join(' '));
      }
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

  const buildDraftPayload = (): Partial<GeneratedContentItem> => {
    const parsedTags = hashtags.split(/[\s,]+/).filter(Boolean);
    return {
      ...(currentDraft || {}),
      id: currentDraft?.id,
      opportunity_id: currentDraft?.opportunity_id ?? initialOpportunity?.id,
      title: title.trim(),
      platform,
      format:
        platform === 'youtube'
          ? 'youtube_video'
          : platform === 'carousel'
            ? 'carousel_slides'
            : 'short_video',
      topic: topic.trim(),
      hook: hook.trim(),
      script_body: scriptBody.trim(),
      description: description.trim(),
      hashtags_json: JSON.stringify(parsedTags) as unknown as string[],
      status: currentDraft?.status || 'draft',
      version: currentDraft ? currentDraft.version + 1 : 1,
      ...({ hashtags: parsedTags } as Record<string, unknown>),
    };
  };

  const handleSave = async () => {
    if (!title.trim() || !scriptBody.trim()) {
      onToast('Please provide at least a title and script body before saving', 'error');
      return;
    }

    try {
      const saved = await onSaveDraft(buildDraftPayload());
      if (saved && saved.id) {
        setCurrentDraft(saved);
      }
    } catch {
      // Parent mutation handles error notification
    }
  };

  const handleCopyToClipboard = (text: string, label: string) => {
    navigator.clipboard.writeText(text);
    onToast(`Copied ${label} to clipboard`, 'success');
  };

  const handleExportMarkdown = () => {
    const md = `# ${title}\n\n**Platform:** ${platform}\n**Topic:** ${topic}\n**Hook:** ${hook}\n\n---\n\n${scriptBody}\n\n---\n\n## Description\n${description}\n\n## Tags\n${hashtags}\n`;
    const blob = new Blob([md], { type: 'text/markdown' });
    const url = URL.createObjectURL(blob);
    const a = document.createElement('a');
    a.href = url;
    a.download = `${title.toLowerCase().replace(/[^a-z0-9]+/g, '-')}.md`;
    a.click();
    URL.revokeObjectURL(url);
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
    const blob = new Blob([JSON.stringify(data, null, 2)], { type: 'application/json' });
    const url = URL.createObjectURL(blob);
    const a = document.createElement('a');
    a.href = url;
    a.download = `${title.toLowerCase().replace(/[^a-z0-9]+/g, '-')}.json`;
    a.click();
    URL.revokeObjectURL(url);
    onToast('Exported JSON file', 'success');
  };

  const wordCount = scriptBody.trim() ? scriptBody.trim().split(/\s+/).length : 0;
  const estimatedWatchMinutes = Math.max(1, Math.round(wordCount / 130));

  return (
    <div className="space-y-6">
      {/* Platform Tabs Selector */}
      <div className="flex flex-wrap items-center gap-2 p-1.5 rounded-2xl border border-slate-200/80 dark:border-white/[0.08] bg-white/70 dark:bg-[#141b29]/80 backdrop-blur-md">
        {PLATFORMS.map((p) => {
          const Icon = p.icon;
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
              <Icon className="h-4 w-4" />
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
            <label className="text-[11px] font-bold uppercase tracking-wider text-slate-500 dark:text-slate-400">
              Core Topic / Franchise Subject
            </label>
            <input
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

        {/* Second Row: Spoilers Toggle & Actions */}
        <div className="flex flex-col sm:flex-row sm:items-center sm:justify-between gap-3 pt-2 border-t border-slate-200/60 dark:border-white/[0.05]">
          <div className="flex items-center gap-3">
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

            {currentDraft && (
              <button
                type="button"
                onClick={() => setRepurposeModalOpen(true)}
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
                <label className="text-[11px] font-bold uppercase tracking-wider text-slate-500 dark:text-slate-400">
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
                type="text"
                value={title}
                onChange={(e) => setTitle(e.target.value)}
                placeholder="Click 'Generate' or enter title here..."
                className="w-full rounded-xl border border-slate-200 dark:border-white/10 bg-white dark:bg-slate-900 px-3.5 py-2 text-xs font-bold text-slate-900 dark:text-white focus:outline-none focus:ring-1 focus:ring-orange-500"
              />
            </div>

            {/* Hook field */}
            <div className="space-y-1">
              <label className="text-[11px] font-bold uppercase tracking-wider text-slate-500 dark:text-slate-400">
                Opening Hook / First 3-Second Retention Trigger
              </label>
              <textarea
                rows={2}
                value={hook}
                onChange={(e) => setHook(e.target.value)}
                placeholder="The immediate hook that stops the user from scrolling..."
                className="w-full rounded-xl border border-slate-200 dark:border-white/10 bg-white dark:bg-slate-900 px-3.5 py-2 text-xs text-slate-900 dark:text-white focus:outline-none focus:ring-1 focus:ring-orange-500 resize-none font-medium italic"
              />
            </div>

            {/* Script body */}
            <div className="space-y-1">
              <label className="text-[11px] font-bold uppercase tracking-wider text-slate-500 dark:text-slate-400">
                Full Script / Scene breakdown (Markdown)
              </label>
              <textarea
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

              <div className="flex items-center gap-2">
                <button
                  type="button"
                  onClick={async () => {
                    if (currentDraft && currentDraft.id) {
                      onScheduleDraft(currentDraft);
                      return;
                    }
                    if (!title.trim() || !scriptBody.trim()) {
                      onToast('Save a title and script body before scheduling', 'error');
                      return;
                    }
                    try {
                      const saved = await onSaveDraft(buildDraftPayload());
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
                <button
                  type="button"
                  onClick={handleSave}
                  className="rounded-xl bg-orange-600 px-4 py-2 text-xs font-semibold text-white shadow-xs hover:bg-orange-500 transition"
                >
                  Save as Draft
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
              <label className="text-[11px] font-bold text-slate-500 dark:text-slate-400">
                SEO Description
              </label>
              <textarea
                rows={4}
                value={description}
                onChange={(e) => setDescription(e.target.value)}
                placeholder="Platform description with key terms..."
                className="w-full rounded-xl border border-slate-200 dark:border-white/10 bg-white dark:bg-slate-900 p-2.5 text-xs text-slate-900 dark:text-white focus:outline-none focus:ring-1 focus:ring-orange-500 resize-none"
              />
            </div>

            <div className="space-y-1">
              <label className="text-[11px] font-bold text-slate-500 dark:text-slate-400">
                Optimized Hashtags
              </label>
              <input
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
          {currentDraft?.claims_requiring_verification_json && (
            <div className="rounded-2xl border border-slate-200/80 dark:border-white/[0.08] bg-white/70 dark:bg-[#141b29]/80 p-5 backdrop-blur-md shadow-xs space-y-3">
              <h4 className="text-xs font-bold uppercase tracking-wider text-slate-900 dark:text-white flex items-center gap-2">
                <IconAlertTriangle size={14} className="text-amber-500" />
                Claims Requiring Verification
              </h4>
              <ul className="space-y-2 text-xs">
                {(Array.isArray(currentDraft.claims_requiring_verification_json)
                  ? currentDraft.claims_requiring_verification_json
                  : []
                ).map((c: any, i: number) => (
                  <li key={i} className="flex items-start gap-2 text-slate-700 dark:text-slate-300">
                    {c.verified ? (
                      <IconCheckCircle size={14} className="text-emerald-500 shrink-0 mt-0.5" />
                    ) : (
                      <IconAlertTriangle size={14} className="text-amber-500 shrink-0 mt-0.5" />
                    )}
                    <span>{c.claim || c}</span>
                  </li>
                ))}
              </ul>
            </div>
          )}
        </div>
      </div>

      {/* 9-Style Title Ranker Modal */}
      {showTitlesModal && (
        <div className="fixed inset-0 z-50 flex items-center justify-center bg-black/60 backdrop-blur-xs p-4 animate-modal-backdrop">
          <div className="glass-surface-overlay w-full max-w-3xl max-h-[85vh] overflow-y-auto rounded-2xl border border-slate-200/80 dark:border-white/[0.08] p-6 space-y-4 animate-modal-dialog">
            <div className="flex items-center justify-between pb-3 border-b border-slate-200/80 dark:border-white/[0.08]">
              <div>
                <h3 className="text-base font-bold text-slate-900 dark:text-white">
                  9-Style Title Ranker &amp; CTR Engine
                </h3>
                <p className="text-xs text-slate-500 dark:text-slate-400">
                  Benchmarked against Curiosity, Clarity, Search Intent, and Clickbait Penalties
                </p>
              </div>
              <button
                type="button"
                onClick={() => setShowTitlesModal(false)}
                className="rounded-lg p-1.5 text-slate-400 hover:text-slate-700 dark:hover:text-white"
              >
                Close
              </button>
            </div>

            {isRankingTitles ? (
              <div className="py-12 text-center space-y-2">
                <IconRefresh className="h-6 w-6 animate-spin mx-auto text-orange-500" />
                <p className="text-xs text-slate-500">Scoring 9 editorial title variations...</p>
              </div>
            ) : (
              <div className="space-y-3">
                {rankedTitles.map((item) => (
                  <div
                    key={item.style}
                    className="rounded-xl border border-slate-200/80 dark:border-white/[0.08] bg-slate-50/70 dark:bg-white/[0.02] p-4 flex flex-col sm:flex-row sm:items-center sm:justify-between gap-3 hover:border-orange-500/40 transition"
                  >
                    <div className="space-y-1 min-w-0 max-w-xl">
                      <div className="flex items-center gap-2">
                        <span className="px-2 py-0.5 rounded-full text-[10px] font-bold uppercase tracking-wider bg-orange-500/10 text-orange-600 dark:text-orange-400">
                          {item.style.replace('_', ' ')}
                        </span>
                        <span className="text-[10px] text-slate-400 font-mono">
                          Readability: {item.readability_score}% • Search: {item.search_intent_score}%
                        </span>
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
          </div>
        </div>
      )}

      {/* Repurpose Modal */}
      {repurposeModalOpen && currentDraft && (
        <div className="fixed inset-0 z-50 flex items-center justify-center bg-black/60 backdrop-blur-xs p-4 animate-modal-backdrop">
          <div className="glass-surface-overlay w-full max-w-lg rounded-2xl border border-slate-200/80 dark:border-white/[0.08] p-6 space-y-4 animate-modal-dialog">
            <div className="flex items-center justify-between pb-3 border-b border-slate-200/80 dark:border-white/[0.08]">
              <div className="flex items-center gap-2">
                <IconRepurpose size={18} className="text-purple-500" />
                <h3 className="text-base font-bold text-slate-900 dark:text-white">
                  Repurpose Topic Across Platforms
                </h3>
              </div>
              <button
                type="button"
                onClick={() => setRepurposeModalOpen(false)}
                className="rounded-lg p-1.5 text-slate-400 hover:text-slate-700 dark:hover:text-white"
              >
                Close
              </button>
            </div>

            <p className="text-xs text-slate-600 dark:text-slate-400 leading-relaxed">
              Instantly adapt this verified topic (&quot;{currentDraft.topic}&quot;) into platform-tailored scripts, preserving confirmed facts and angle while formatting for each channel.
            </p>

            <div className="space-y-2">
              <label className="text-[11px] font-bold uppercase tracking-wider text-slate-400">
                Select Target Platforms:
              </label>
              <div className="grid grid-cols-2 gap-2">
                {PLATFORMS.filter((p) => p.id !== platform).map((p) => {
                  const Icon = p.icon;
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
                      <Icon className="h-4 w-4" />
                      <span>{p.label}</span>
                    </button>
                  );
                })}
              </div>
            </div>

            <div className="pt-3 border-t border-slate-200/80 dark:border-white/[0.08] flex items-center justify-end gap-2">
              <button
                type="button"
                onClick={() => setRepurposeModalOpen(false)}
                className="rounded-xl border border-slate-200 dark:border-white/10 px-4 py-2 text-xs font-semibold text-slate-700 dark:text-slate-300"
              >
                Cancel
              </button>
              <button
                type="button"
                onClick={() => {
                  onRepurposeTopic(currentDraft.id, selectedRepurposePlatforms);
                  setRepurposeModalOpen(false);
                }}
                className="rounded-xl bg-purple-600 px-4 py-2 text-xs font-semibold text-white shadow-xs hover:bg-purple-500 transition"
              >
                Execute Multi-Platform Repurpose
              </button>
            </div>
          </div>
        </div>
      )}
    </div>
  );
};
