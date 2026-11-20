import React, { useEffect, useMemo, useRef, useState } from 'react';
import { useMutation, useQuery, useQueryClient } from '@tanstack/react-query';
import {
  Newspaper,
  Plus,
  Trash2,
  Pin,
  Edit3,
  Image as ImageIcon,
  Youtube,
  Type,
  Quote,
  Upload,
  Save,
  Eye,
  Bold,
  Italic,
  Code,
  Link2,
  EyeOff,
  ArrowUp,
  ArrowDown,
  Copy,
  Minus,
  Sparkles,
  FileText,
} from 'lucide-react';
import { adminApi } from '../lib/api';
import { BulkActionBar } from '../components/BulkActionBar';
import { IconPlay, IconZap, IconTrophy, IconPosts } from '../components/MinimalistIcons';
import { CustomSelect } from '../components/CustomDropdown';
import { Tooltip } from '../components/CustomTooltip';
import { EmptyState } from '../components/EmptyState';
import { ErrorStateCard } from '../components/ErrorStateCard';
import type { CommunityContentBlock, CommunityPostCard } from '../types/admin';
import type { NavSection } from '../components/CommandPalette';

interface PostsStudioPageProps {
  onToast: (msg: string, tone?: 'ok' | 'err' | 'success' | 'error') => void;
  onNavigate?: (tab: NavSection) => void;
}

const DRAFT_STORAGE_KEY = 'anitrack_admin_post_draft_v1';

interface SlashCommandOption {
  type: CommunityContentBlock['type'];
  label: string;
  hint: string;
}

const SLASH_COMMANDS: SlashCommandOption[] = [
  { type: 'paragraph', label: 'Paragraph', hint: 'Body text with **bold**, *italic*, ||spoiler||' },
  { type: 'heading', label: 'Heading', hint: 'Section headline (H1 / H2 / H3)' },
  { type: 'quote', label: 'Quote Callout', hint: 'Indented editorial pull-quote' },
  { type: 'spoiler', label: 'Spoiler Box', hint: 'Tap-to-reveal hidden plot discussion' },
  { type: 'image', label: 'Image Block', hint: 'Upload file or paste artwork URL + caption' },
  { type: 'youtube', label: 'YouTube Embed', hint: 'PV trailer or OST video player' },
  { type: 'rating_card', label: 'Rating Scorecard', hint: 'Multi-axis editorial review scores' },
  { type: 'divider', label: 'Section Divider', hint: 'Clean horizontal visual break' },
];

function extractYtId(input?: string): string | null {
  if (!input) return null;
  const trimmed = input.trim();
  if (/^[A-Za-z0-9_-]{11}$/.test(trimmed)) return trimmed;
  const m = trimmed.match(
    /(?:youtube\.com\/(?:watch\?.*v=|embed\/|shorts\/)|youtu\.be\/)([A-Za-z0-9_-]{11})/
  );
  return m ? m[1] : null;
}

function makeEmptyBlock(type: CommunityContentBlock['type']): CommunityContentBlock {
  const id = `blk_${Date.now()}_${Math.random().toString(36).slice(2, 6)}`;
  if (type === 'heading') return { id, type, level: 2, text: '' };
  if (type === 'rating_card') {
    return {
      id,
      type,
      title: 'Editorial Verdict',
      scores: { Story: 9.0, Animation: 9.5, Sound: 8.5 },
    };
  }
  if (type === 'divider') return { id, type };
  return { id, type, text: '' };
}

/** Safely tokenize inline markdown (`**bold**`, `*italic*`, `` `code` ``, `||spoiler||`, `[label](url)`). */
function renderInlineTokens(
  text: string,
  revealedSpoilers: Record<string, boolean>,
  onToggleSpoiler: (key: string) => void,
  prefixKey: string
): React.ReactNode[] {
  const pattern = /(\*\*[^*]+\*\*|\*[^*]+\*|`[^`]+`|\|\|[^|]+\|\||\[[^\]]+\]\(https?:\/\/[^\s)]+\))/g;
  const parts = text.split(pattern);
  return parts.map((part, i) => {
    const key = `${prefixKey}_${i}`;
    if (part.startsWith('**') && part.endsWith('**') && part.length > 4) {
      return <strong key={key}>{part.slice(2, -2)}</strong>;
    }
    if (part.startsWith('*') && part.endsWith('*') && part.length > 2) {
      return <em key={key}>{part.slice(1, -1)}</em>;
    }
    if (part.startsWith('`') && part.endsWith('`') && part.length > 2) {
      return (
        <code
          key={key}
          className="rounded bg-slate-200/70 dark:bg-white/10 px-1 py-0.5 font-mono text-[11px]"
        >
          {part.slice(1, -1)}
        </code>
      );
    }
    if (part.startsWith('||') && part.endsWith('||') && part.length > 4) {
      const open = Boolean(revealedSpoilers[key]);
      return (
        <button
          key={key}
          type="button"
          onClick={() => onToggleSpoiler(key)}
          title="Click to reveal spoiler"
          className={`rounded px-1.5 py-0.5 font-medium transition ${
            open
              ? 'bg-amber-500/15 text-amber-700 dark:text-amber-300'
              : 'bg-slate-800 text-slate-800 dark:bg-slate-200 dark:text-slate-200 select-none'
          }`}
        >
          {part.slice(2, -2)}
        </button>
      );
    }
    const linkMatch = part.match(/^\[([^\]]+)\]\((https?:\/\/[^\s)]+)\)$/);
    if (linkMatch) {
      return (
        <a
          key={key}
          href={linkMatch[2]}
          target="_blank"
          rel="noopener noreferrer"
          className="text-orange-500 underline hover:text-orange-400"
        >
          {linkMatch[1]}
        </a>
      );
    }
    return <React.Fragment key={key}>{part}</React.Fragment>;
  });
}

export const PostsStudioPage: React.FC<PostsStudioPageProps> = ({ onToast, onNavigate }) => {
  const qc = useQueryClient();
  const [filterType, setFilterType] = useState<'news' | 'social'>('news');
  const [editingId, setEditingId] = useState<number | null>(null);
  const [postType, setPostType] = useState<'news' | 'social'>('news');
  const [postStatus, setPostStatus] = useState<'published' | 'draft'>('published');
  const [title, setTitle] = useState('');
  const [categoryTag, setCategoryTag] = useState('News');
  const [sourceName, setSourceName] = useState('AniTrack Editorial');
  const [coverUrl, setCoverUrl] = useState('');
  const [accent, setAccent] = useState('orange');
  const [fontStyle, setFontStyle] = useState('sans');
  const [layout, setLayout] = useState('editorial');
  const [isPinned, setIsPinned] = useState(false);
  const [blocks, setBlocks] = useState<CommunityContentBlock[]>([
    { id: 'blk_1', type: 'paragraph', text: '' },
  ]);

  const [activeBlockIdx, setActiveBlockIdx] = useState<number>(0);
  const [slashFilter, setSlashFilter] = useState<string | null>(null);
  const [revealedSpoilers, setRevealedSpoilers] = useState<Record<string, boolean>>({});
  const [selectedPostIds, setSelectedPostIds] = useState<Set<number>>(new Set());
  const textareaRefs = useRef<Record<string, HTMLTextAreaElement | null>>({});

  // Restore draft on first mount if empty
  useEffect(() => {
    try {
      const saved = localStorage.getItem(DRAFT_STORAGE_KEY);
      if (saved && !editingId) {
        const parsed = JSON.parse(saved);
        if (parsed && Array.isArray(parsed.blocks) && parsed.blocks.length > 0) {
          setTitle(parsed.title || '');
          setPostType(parsed.postType || 'news');
          setPostStatus(parsed.postStatus || 'published');
          setCategoryTag(parsed.categoryTag || 'News');
          setSourceName(parsed.sourceName || 'AniTrack Editorial');
          setCoverUrl(parsed.coverUrl || '');
          setAccent(parsed.accent || 'orange');
          setFontStyle(parsed.fontStyle || 'sans');
          setLayout(parsed.layout || 'editorial');
          setBlocks(parsed.blocks);
        }
      }
    } catch {
      // Ignore corrupt local draft
    }
    // eslint-disable-next-line react-hooks/exhaustive-deps
  }, []);

  // Autosave unsaved composer state when creating a new post
  useEffect(() => {
    if (editingId) return;
    const t = setTimeout(() => {
      try {
        localStorage.setItem(
          DRAFT_STORAGE_KEY,
          JSON.stringify({
            title,
            postType,
            postStatus,
            categoryTag,
            sourceName,
            coverUrl,
            accent,
            fontStyle,
            layout,
            blocks,
          })
        );
      } catch {
        // Ignore quota errors
      }
    }, 350);
    return () => clearTimeout(t);
  }, [editingId, title, postType, postStatus, categoryTag, sourceName, coverUrl, accent, fontStyle, layout, blocks]);

  const postsQuery = useQuery({
    queryKey: ['admin-community-posts', filterType],
    queryFn: () => adminApi.listCommunityPosts({ post_type: filterType, sort: 'latest', per_page: 30 }),
  });

  const resetEditor = () => {
    setEditingId(null);
    setPostStatus('published');
    setTitle('');
    setCoverUrl('');
    setIsPinned(false);
    setSlashFilter(null);
    setBlocks([makeEmptyBlock('paragraph')]);
    localStorage.removeItem(DRAFT_STORAGE_KEY);
  };

  const loadIntoEditor = (post: CommunityPostCard) => {
    setEditingId(post.id);
    setPostType(post.post_type);
    setPostStatus(post.status || 'published');
    setTitle(post.title || '');
    setCategoryTag(post.category_tag);
    setSourceName(post.source_name || '');
    setCoverUrl(post.cover_image_url || '');
    setAccent(post.style?.accent || 'orange');
    setFontStyle(post.style?.font_style || 'sans');
    setLayout(post.style?.layout || 'editorial');
    setIsPinned(post.is_pinned);
    setSlashFilter(null);
    setBlocks(
      post.content_blocks.length > 0
        ? post.content_blocks
        : [{ id: `blk_${Date.now()}`, type: 'paragraph', text: post.excerpt }]
    );
  };

  const wordStats = useMemo(() => {
    const joined = [title, ...blocks.map((b) => b.text || b.caption || '')].join(' ').trim();
    const words = joined ? joined.split(/\s+/).length : 0;
    const minutes = Math.max(1, Math.ceil(words / 200));
    return { words, minutes };
  }, [title, blocks]);

  const saveMut = useMutation({
    mutationFn: async () => {
      const payload = {
        post_type: postType,
        status: postStatus,
        title: title.trim() || null,
        body: blocks
          .map((b) => b.text || '')
          .filter(Boolean)
          .join('\n\n'),
        content_blocks: blocks,
        style: { accent, font_style: fontStyle, layout },
        cover_image_url: coverUrl.trim() || null,
        category_tag: categoryTag,
        source_name: postType === 'news' ? sourceName.trim() || null : null,
        is_pinned: isPinned,
      };
      if (editingId) {
        return adminApi.updateCommunityPost(editingId, payload);
      }
      return adminApi.createCommunityPost(payload);
    },
    onSuccess: () => {
      qc.invalidateQueries({ queryKey: ['admin-community-posts'] });
      onToast(
        editingId
          ? 'Updated post successfully!'
          : postStatus === 'draft'
          ? 'Saved post draft!'
          : 'Published post to Community & News!'
      );
      resetEditor();
    },
    onError: (err: unknown) => {
      const msg =
        (err as { response?: { data?: { detail?: string } } })?.response?.data?.detail ||
        'Failed to save post';
      onToast(msg, 'err');
    },
  });

  const deleteMut = useMutation({
    mutationFn: (id: number) => adminApi.deleteCommunityPost(id),
    onSuccess: () => {
      qc.invalidateQueries({ queryKey: ['admin-community-posts'] });
      onToast('Post deleted');
    },
  });

  const bulkDeleteMut = useMutation({
    mutationFn: (ids: number[]) => adminApi.bulkDeleteCommunityPosts(ids),
    onSuccess: (res) => {
      setSelectedPostIds(new Set());
      qc.invalidateQueries({ queryKey: ['admin-community-posts'] });
      onToast(res.message);
    },
    onError: () => onToast('Failed to bulk delete posts', 'err'),
  });

  const handleUploadFile = async (file: File, onDone: (url: string) => void) => {
    try {
      const url = await adminApi.uploadPostImage(file);
      onDone(url);
      onToast('Image uploaded');
    } catch {
      onToast('Image upload failed (max 8MB PNG/JPG/WebP/GIF)', 'err');
    }
  };

  const addBlock = (type: CommunityContentBlock['type'], afterIdx?: number) => {
    const newBlk = makeEmptyBlock(type);
    setBlocks((prev) => {
      if (afterIdx === undefined || afterIdx < 0 || afterIdx >= prev.length) {
        return [...prev, newBlk];
      }
      const next = [...prev];
      next.splice(afterIdx + 1, 0, newBlk);
      return next;
    });
  };

  const moveBlock = (idx: number, dir: -1 | 1) => {
    const target = idx + dir;
    if (target < 0 || target >= blocks.length) return;
    setBlocks((prev) => {
      const next = [...prev];
      const [moved] = next.splice(idx, 1);
      next.splice(target, 0, moved);
      return next;
    });
    setActiveBlockIdx(target);
  };

  const duplicateBlock = (idx: number) => {
    setBlocks((prev) => {
      const src = prev[idx];
      const copy: CommunityContentBlock = {
        ...src,
        id: `blk_${Date.now()}_${Math.random().toString(36).slice(2, 6)}`,
        scores: src.scores ? { ...src.scores } : undefined,
      };
      const next = [...prev];
      next.splice(idx + 1, 0, copy);
      return next;
    });
  };

  const applyInlineFormat = (prefix: string, suffix: string, placeholder: string) => {
    const blk = blocks[activeBlockIdx];
    if (!blk || (blk.type !== 'paragraph' && blk.type !== 'heading' && blk.type !== 'quote' && blk.type !== 'spoiler')) {
      return;
    }
    const ta = textareaRefs.current[blk.id];
    const current = blk.text || '';
    const start = ta ? ta.selectionStart : current.length;
    const end = ta ? ta.selectionEnd : current.length;
    const selected = current.slice(start, end) || placeholder;
    const updated = current.slice(0, start) + prefix + selected + suffix + current.slice(end);
    setBlocks((prev) => prev.map((item, i) => (i === activeBlockIdx ? { ...item, text: updated } : item)));
    if (ta) {
      requestAnimationFrame(() => {
        ta.focus();
        ta.setSelectionRange(start + prefix.length, start + prefix.length + selected.length);
      });
    }
  };

  const handleTextareaChange = (idx: number, blk: CommunityContentBlock, val: string) => {
    const lines = val.split('\n');
    const lastLine = lines[lines.length - 1] ?? '';
    if (lastLine.startsWith('/')) {
      setSlashFilter(lastLine.slice(1).toLowerCase());
    } else {
      setSlashFilter(null);
    }
    setBlocks((prev) => prev.map((item, i) => (i === idx ? { ...item, text: val } : item)));
  };

  const applySlashCommand = (cmd: SlashCommandOption) => {
    const blk = blocks[activeBlockIdx];
    if (!blk) return;
    const current = blk.text || '';
    const stripped = current.replace(/(^|\n)\/[^\n]*$/, '').trim();
    if (!stripped && cmd.type !== 'paragraph') {
      // Transform the current empty block into the selected block type
      const replacement = makeEmptyBlock(cmd.type);
      setBlocks((prev) => prev.map((item, i) => (i === activeBlockIdx ? replacement : item)));
    } else {
      setBlocks((prev) => {
        const next = prev.map((item, i) => (i === activeBlockIdx ? { ...item, text: stripped } : item));
        next.splice(activeBlockIdx + 1, 0, makeEmptyBlock(cmd.type));
        return next;
      });
      setActiveBlockIdx((prev) => prev + 1);
    }
    setSlashFilter(null);
  };

  const filteredSlashCommands = useMemo(() => {
    if (slashFilter === null) return [];
    return SLASH_COMMANDS.filter(
      (c) => c.label.toLowerCase().includes(slashFilter) || c.type.includes(slashFilter)
    );
  }, [slashFilter]);

  const pagePostIds = useMemo(
    () => (postsQuery.data?.items ?? []).map((p) => p.id),
    [postsQuery.data?.items]
  );
  const allPostsSelected =
    pagePostIds.length > 0 && pagePostIds.every((id) => selectedPostIds.has(id));

  return (
    <div className="space-y-6">
      {/* Header action bar */}
      <div className="flex flex-col sm:flex-row sm:items-center justify-between gap-3">
        <div>
          <h2 className="text-xl font-bold tracking-tight flex items-center gap-2 flex-wrap">
            Editorial Studio &amp; Modern Block Composer
            <span className="rounded-full bg-orange-500/15 text-orange-600 dark:text-orange-400 px-2.5 py-0.5 text-[11px] font-semibold">
              {wordStats.words} words · ~{wordStats.minutes} min read
            </span>
          </h2>
          <p className="text-xs text-slate-500 dark:text-slate-400">
            Notion-style slash commands (type <code className="font-mono">/</code> in any text block), keyboard shortcuts
            (<kbd className="font-mono">Ctrl+B</kbd>, <kbd className="font-mono">Ctrl+I</kbd>, <kbd className="font-mono">Ctrl+K</kbd>), live preview, and bulk moderation.
          </p>
        </div>

        <div className="flex flex-col sm:flex-row items-stretch sm:items-center gap-2 w-full sm:w-auto">
          <div className="grid grid-cols-2 sm:inline-flex rounded-xl border border-slate-200 dark:border-white/10 bg-white dark:bg-[#141b29] p-1 text-xs">
            {(['published', 'draft'] as const).map((s) => (
              <button
                key={s}
                type="button"
                onClick={() => setPostStatus(s)}
                className={`rounded-lg px-3 py-1.5 font-semibold capitalize transition text-center ${
                  postStatus === s
                    ? s === 'published'
                      ? 'bg-emerald-600 text-white'
                      : 'bg-amber-500 text-white'
                    : 'text-slate-500 hover:text-slate-800 dark:hover:text-slate-200'
                }`}
              >
                {s === 'published' ? 'Publish Live' : 'Save Draft'}
              </button>
            ))}
          </div>

          {editingId && (
            <button
              onClick={resetEditor}
              className="rounded-xl border border-slate-200 dark:border-white/10 px-3 py-2 text-xs font-medium w-full sm:w-auto text-center"
            >
              Cancel Edit
            </button>
          )}
          <button
            disabled={saveMut.isPending}
            onClick={() => saveMut.mutate()}
            className="inline-flex items-center justify-center gap-1.5 rounded-xl bg-orange-600 hover:bg-orange-500 text-white px-4 py-2 text-xs font-semibold transition w-full sm:w-auto"
          >
            <Save className="h-3.5 w-3.5" />
            {saveMut.isPending
              ? 'Saving...'
              : editingId
              ? 'Update Post'
              : postStatus === 'draft'
              ? 'Save Draft'
              : 'Publish Post'}
          </button>
        </div>
      </div>

      <div className="grid grid-cols-1 xl:grid-cols-12 gap-6">
        {/* Composer Column */}
        <div className="xl:col-span-7 space-y-4 rounded-xl border border-slate-200 dark:border-white/10 bg-white dark:bg-[#141b29] p-5">
          {/* Post Metadata Row */}
          <div className="grid grid-cols-2 sm:grid-cols-3 lg:flex gap-2 items-center text-xs w-full">
            <CustomSelect
              value={postType}
              onChange={(val) => setPostType(val as 'news' | 'social')}
              options={[
                { value: 'news', label: 'Official News' },
                { value: 'social', label: 'Community Spotlight' },
              ]}
              placement="auto"
              size="sm"
              className="w-full lg:w-40"
            />
            <CustomSelect
              value={categoryTag}
              onChange={(val) => setCategoryTag(val)}
              options={['News', 'Review', 'Discussion', 'Seasonal', 'Announcement', 'Trailer'].map((c) => ({
                value: c,
                label: c,
              }))}
              placement="auto"
              size="sm"
              className="w-full lg:w-36"
            />
            <CustomSelect
              value={accent}
              onChange={(val) => setAccent(val)}
              options={['orange', 'cyan', 'emerald', 'amber', 'rose', 'sky'].map((a) => ({
                value: a,
                label: `Accent: ${a}`,
              }))}
              placement="auto"
              size="sm"
              className="w-full lg:w-32"
            />
            <CustomSelect
              value={fontStyle}
              onChange={(val) => setFontStyle(val)}
              options={['sans', 'serif', 'mono'].map((f) => ({
                value: f,
                label: `Font: ${f}`,
              }))}
              placement="auto"
              size="sm"
              className="w-full lg:w-28"
            />
            <CustomSelect
              value={layout}
              onChange={(val) => setLayout(val)}
              options={['editorial', 'standard', 'spotlight'].map((l) => ({
                value: l,
                label: `Layout: ${l}`,
              }))}
              placement="auto"
              size="sm"
              className="w-full col-span-2 sm:col-span-1 lg:w-32"
            />
          </div>

          <input
            value={title}
            onChange={(e) => setTitle(e.target.value)}
            placeholder="Write a compelling editorial headline..."
            className="w-full rounded-xl border border-slate-200 dark:border-white/10 bg-slate-50 dark:bg-white/[0.03] px-3.5 py-2.5 text-base font-bold outline-none focus:border-orange-500"
          />

          <div className="flex flex-col sm:flex-row items-stretch sm:items-center gap-2 text-xs w-full">
            <input
              value={coverUrl}
              onChange={(e) => setCoverUrl(e.target.value)}
              placeholder="Cover Image URL (or upload)..."
              className="flex-1 rounded-lg border border-slate-200 dark:border-white/10 bg-slate-50 dark:bg-white/[0.03] px-3 py-2 sm:py-1.5 outline-none"
            />
            <label className="inline-flex items-center justify-center gap-1.5 rounded-lg border border-slate-200 dark:border-white/10 px-3 py-2 sm:py-1.5 cursor-pointer hover:bg-slate-50 dark:hover:bg-white/5 w-full sm:w-auto shrink-0">
              <Upload className="h-3.5 w-3.5 text-orange-500" />
              <span>Upload Cover</span>
              <input
                type="file"
                accept="image/*"
                className="hidden"
                onChange={(e) => {
                  const f = e.target.files?.[0];
                  if (f) handleUploadFile(f, setCoverUrl);
                }}
              />
            </label>
            {postType === 'news' && (
              <input
                value={sourceName}
                onChange={(e) => setSourceName(e.target.value)}
                placeholder="Publication Source..."
                className="w-40 rounded-lg border border-slate-200 dark:border-white/10 bg-slate-50 dark:bg-white/[0.03] px-2.5 py-1.5 outline-none"
              />
            )}
            <label className="inline-flex items-center gap-1.5 cursor-pointer select-none ml-auto">
              <input
                type="checkbox"
                checked={isPinned}
                onChange={(e) => setIsPinned(e.target.checked)}
                className="accent-orange-600"
              />
              Pin Top
            </label>
          </div>

          {/* Sticky Rich Formatting + Insert Bar */}
          <div className="sticky top-2 z-20 rounded-xl bg-slate-50/95 dark:bg-[#141a28]/95 backdrop-blur border border-slate-200 dark:border-white/10 p-2 space-y-2 text-xs shadow-sm">
            <div className="flex flex-wrap items-center gap-1">
              <span className="px-1.5 text-[10px] font-bold uppercase tracking-wider text-slate-400">
                Format
              </span>
              <Tooltip content="Bold (Ctrl+B)" side="top">
                <button
                  type="button"
                  onClick={() => applyInlineFormat('**', '**', 'bold text')}
                  className="inline-flex items-center gap-1 rounded-lg bg-white dark:bg-white/5 border border-slate-200 dark:border-white/10 px-2 py-1 hover:border-orange-500 cursor-pointer"
                >
                  <Bold className="h-3.5 w-3.5" />
                </button>
              </Tooltip>
              <Tooltip content="Italic (Ctrl+I)" side="top">
                <button
                  type="button"
                  onClick={() => applyInlineFormat('*', '*', 'italic text')}
                  className="inline-flex items-center gap-1 rounded-lg bg-white dark:bg-white/5 border border-slate-200 dark:border-white/10 px-2 py-1 hover:border-orange-500 cursor-pointer"
                >
                  <Italic className="h-3.5 w-3.5" />
                </button>
              </Tooltip>
              <Tooltip content="Inline Code" side="top">
                <button
                  type="button"
                  onClick={() => applyInlineFormat('`', '`', 'code')}
                  className="inline-flex items-center gap-1 rounded-lg bg-white dark:bg-white/5 border border-slate-200 dark:border-white/10 px-2 py-1 hover:border-orange-500 cursor-pointer"
                >
                  <Code className="h-3.5 w-3.5" />
                </button>
              </Tooltip>
              <Tooltip content="Inline Spoiler" side="top">
                <button
                  type="button"
                  onClick={() => applyInlineFormat('||', '||', 'hidden spoiler')}
                  className="inline-flex items-center gap-1 rounded-lg bg-white dark:bg-white/5 border border-slate-200 dark:border-white/10 px-2 py-1 text-amber-500 hover:border-amber-500 cursor-pointer"
                >
                  <EyeOff className="h-3.5 w-3.5" /> Spoiler
                </button>
              </Tooltip>
              <Tooltip content="Insert Link (Ctrl+K)" side="top">
                <button
                  type="button"
                  onClick={() => applyInlineFormat('[', '](https://example.com)', 'link label')}
                  className="inline-flex items-center gap-1 rounded-lg bg-white dark:bg-white/5 border border-slate-200 dark:border-white/10 px-2 py-1 hover:border-orange-500 cursor-pointer"
                >
                  <Link2 className="h-3.5 w-3.5" /> Link
                </button>
              </Tooltip>

              <span className="ml-auto hidden sm:inline-flex items-center gap-1 text-[10px] text-slate-400">
                <IconZap className="h-3 w-3 text-orange-500" /> Type / in block
              </span>
            </div>

            <div className="flex flex-wrap gap-1.5 pt-1 border-t border-slate-200/70 dark:border-white/5">
              <button
                type="button"
                onClick={() => addBlock('paragraph', activeBlockIdx)}
                className="inline-flex items-center gap-1 rounded-lg bg-white dark:bg-white/5 border border-slate-200 dark:border-white/10 px-2 py-1"
              >
                <Plus className="h-3 w-3" /> Text
              </button>
              <button
                type="button"
                onClick={() => addBlock('heading', activeBlockIdx)}
                className="inline-flex items-center gap-1 rounded-lg bg-white dark:bg-white/5 border border-slate-200 dark:border-white/10 px-2 py-1"
              >
                <Type className="h-3 w-3" /> Heading
              </button>
              <button
                type="button"
                onClick={() => addBlock('quote', activeBlockIdx)}
                className="inline-flex items-center gap-1 rounded-lg bg-white dark:bg-white/5 border border-slate-200 dark:border-white/10 px-2 py-1"
              >
                <Quote className="h-3 w-3" /> Quote
              </button>
              <button
                type="button"
                onClick={() => addBlock('spoiler', activeBlockIdx)}
                className="inline-flex items-center gap-1 rounded-lg bg-white dark:bg-white/5 border border-slate-200 dark:border-white/10 px-2 py-1 text-amber-500"
              >
                <EyeOff className="h-3 w-3" /> Spoiler Box
              </button>
              <button
                type="button"
                onClick={() => addBlock('image', activeBlockIdx)}
                className="inline-flex items-center gap-1 rounded-lg bg-white dark:bg-white/5 border border-slate-200 dark:border-white/10 px-2 py-1"
              >
                <ImageIcon className="h-3 w-3" /> Image
              </button>
              <button
                type="button"
                onClick={() => addBlock('youtube', activeBlockIdx)}
                className="inline-flex items-center gap-1 rounded-lg bg-white dark:bg-white/5 border border-slate-200 dark:border-white/10 px-2 py-1 text-rose-500"
              >
                <Youtube className="h-3.5 w-3.5" /> YouTube
              </button>
              <button
                type="button"
                onClick={() => addBlock('rating_card', activeBlockIdx)}
                className="inline-flex items-center gap-1 rounded-lg bg-white dark:bg-white/5 border border-slate-200 dark:border-white/10 px-2 py-1 text-orange-500"
              >
                <IconTrophy size={12} className="text-orange-500" /> Scorecard
              </button>
              <button
                type="button"
                onClick={() => addBlock('divider', activeBlockIdx)}
                className="inline-flex items-center gap-1 rounded-lg bg-white dark:bg-white/5 border border-slate-200 dark:border-white/10 px-2 py-1"
              >
                <Minus className="h-3 w-3" /> Divider
              </button>
            </div>
          </div>

          {/* Block Editors */}
          <div className="space-y-3">
            {blocks.map((blk, idx) => {
              const isActive = activeBlockIdx === idx;
              return (
                <div
                  key={blk.id}
                  onClick={() => setActiveBlockIdx(idx)}
                  className={`relative rounded-xl border p-3 space-y-2 text-xs transition ${
                    isActive
                      ? 'border-orange-500/60 bg-orange-500/[0.02]'
                      : 'border-slate-200 dark:border-white/10'
                  }`}
                >
                  <div className="flex items-center justify-between gap-2">
                    <div className="flex items-center gap-2">
                      <span className="rounded bg-orange-500/10 px-1.5 py-0.5 font-mono text-[10px] font-bold uppercase text-orange-500">
                        {blk.type.replace('_', ' ')}
                      </span>
                      {blk.type === 'heading' && (
                        <div className="inline-flex rounded-md border border-slate-200 dark:border-white/10 p-0.5">
                          {[1, 2, 3].map((lvl) => (
                            <button
                              key={lvl}
                              type="button"
                              onClick={() =>
                                setBlocks((prev) =>
                                  prev.map((item, i) => (i === idx ? { ...item, level: lvl } : item))
                                )
                              }
                              className={`px-1.5 py-0.5 text-[10px] font-mono rounded ${
                                (blk.level || 2) === lvl ? 'bg-orange-600 text-white' : 'text-slate-400'
                              }`}
                            >
                              H{lvl}
                            </button>
                          ))}
                        </div>
                      )}
                    </div>

                    <div className="flex items-center gap-1">
                      <button
                        type="button"
                        disabled={idx === 0}
                        onClick={() => moveBlock(idx, -1)}
                        title="Move Up"
                        className="rounded p-1 text-slate-400 hover:text-orange-500 disabled:opacity-30"
                      >
                        <ArrowUp className="h-3.5 w-3.5" />
                      </button>
                      <button
                        type="button"
                        disabled={idx === blocks.length - 1}
                        onClick={() => moveBlock(idx, 1)}
                        title="Move Down"
                        className="rounded p-1 text-slate-400 hover:text-orange-500 disabled:opacity-30"
                      >
                        <ArrowDown className="h-3.5 w-3.5" />
                      </button>
                      <button
                        type="button"
                        onClick={() => duplicateBlock(idx)}
                        title="Duplicate Block"
                        className="rounded p-1 text-slate-400 hover:text-orange-500"
                      >
                        <Copy className="h-3.5 w-3.5" />
                      </button>
                      {blocks.length > 1 && (
                        <button
                          type="button"
                          onClick={() => setBlocks((p) => p.filter((_, i) => i !== idx))}
                          title="Delete Block"
                          className="rounded p-1 text-rose-500 hover:text-rose-400"
                        >
                          <Trash2 className="h-3.5 w-3.5" />
                        </button>
                      )}
                    </div>
                  </div>

                  {(blk.type === 'paragraph' ||
                    blk.type === 'heading' ||
                    blk.type === 'quote' ||
                    blk.type === 'spoiler') && (
                    <div className="relative">
                      <textarea
                        ref={(el) => {
                          textareaRefs.current[blk.id] = el;
                        }}
                        rows={blk.type === 'paragraph' ? 3 : 2}
                        value={blk.text || ''}
                        onFocus={() => setActiveBlockIdx(idx)}
                        onKeyDown={(e) => {
                          if ((e.ctrlKey || e.metaKey) && e.key.toLowerCase() === 'b') {
                            e.preventDefault();
                            applyInlineFormat('**', '**', 'bold');
                          } else if ((e.ctrlKey || e.metaKey) && e.key.toLowerCase() === 'i') {
                            e.preventDefault();
                            applyInlineFormat('*', '*', 'italic');
                          } else if ((e.ctrlKey || e.metaKey) && e.key.toLowerCase() === 'k') {
                            e.preventDefault();
                            applyInlineFormat('[', '](https://example.com)', 'link');
                          } else if (e.key === 'Escape' && slashFilter !== null) {
                            setSlashFilter(null);
                          }
                        }}
                        onChange={(e) => handleTextareaChange(idx, blk, e.target.value)}
                        placeholder={
                          blk.type === 'spoiler'
                            ? 'Write spoiler-protected commentary...'
                            : `Enter ${blk.type} text (type / for blocks)...`
                        }
                        className={`w-full rounded-lg border border-slate-200 dark:border-white/10 bg-slate-50 dark:bg-white/[0.03] p-2.5 outline-none focus:border-orange-500 ${
                          blk.type === 'heading' ? 'text-sm font-bold' : ''
                        } ${blk.type === 'quote' ? 'italic border-l-4 border-l-orange-500' : ''}`}
                      />

                      {isActive && slashFilter !== null && filteredSlashCommands.length > 0 && (
                        <div className="mt-1 rounded-xl border border-orange-500/30 bg-white dark:bg-[#141b29] shadow-xl p-1.5 space-y-0.5 z-30">
                          <div className="px-2 py-1 text-[10px] font-bold uppercase tracking-wider text-orange-500">
                            Slash Commands — Insert Block
                          </div>
                          {filteredSlashCommands.map((cmd) => (
                            <button
                              key={cmd.type}
                              type="button"
                              onClick={() => applySlashCommand(cmd)}
                              className="w-full text-left rounded-lg px-2.5 py-1.5 hover:bg-orange-500/10 flex items-center justify-between gap-2"
                            >
                              <span className="font-semibold text-slate-800 dark:text-slate-100">
                                {cmd.label}
                              </span>
                              <span className="text-[11px] text-slate-400 truncate">{cmd.hint}</span>
                            </button>
                          ))}
                        </div>
                      )}
                    </div>
                  )}

                  {blk.type === 'image' && (
                    <div className="space-y-2">
                      <div className="flex gap-2">
                        <input
                          value={blk.url || ''}
                          onChange={(e) =>
                            setBlocks((prev) =>
                              prev.map((item, i) => (i === idx ? { ...item, url: e.target.value } : item))
                            )
                          }
                          placeholder="Image URL..."
                          className="flex-1 rounded-lg border border-slate-200 dark:border-white/10 bg-slate-50 dark:bg-white/[0.03] px-2.5 py-1.5"
                        />
                        <label className="rounded-lg border border-slate-200 dark:border-white/10 px-2.5 py-1.5 cursor-pointer hover:bg-slate-50 dark:hover:bg-white/5">
                          Upload
                          <input
                            type="file"
                            accept="image/*"
                            className="hidden"
                            onChange={(e) => {
                              const f = e.target.files?.[0];
                              if (f) {
                                handleUploadFile(f, (url) =>
                                  setBlocks((prev) =>
                                    prev.map((item, i) => (i === idx ? { ...item, url } : item))
                                  )
                                );
                              }
                            }}
                          />
                        </label>
                      </div>
                      <input
                        value={blk.caption || ''}
                        onChange={(e) =>
                          setBlocks((prev) =>
                            prev.map((item, i) => (i === idx ? { ...item, caption: e.target.value } : item))
                          )
                        }
                        placeholder="Caption (optional)..."
                        className="w-full rounded-lg border border-slate-200 dark:border-white/10 bg-slate-50 dark:bg-white/[0.03] px-2.5 py-1.5"
                      />
                    </div>
                  )}

                  {blk.type === 'youtube' && (
                    <div className="space-y-2">
                      <input
                        value={blk.url || ''}
                        onChange={(e) => {
                          const url = e.target.value;
                          const vid = extractYtId(url) || undefined;
                          setBlocks((prev) =>
                            prev.map((item, i) => (i === idx ? { ...item, url, video_id: vid } : item))
                          );
                        }}
                        placeholder="https://www.youtube.com/watch?v=... or youtu.be/..."
                        className="w-full rounded-lg border border-slate-200 dark:border-white/10 bg-slate-50 dark:bg-white/[0.03] px-2.5 py-1.5"
                      />
                      {extractYtId(blk.url) && (
                        <div className="aspect-video rounded-lg overflow-hidden border border-slate-200 dark:border-white/10">
                          <iframe
                            className="w-full h-full"
                            src={`https://www.youtube-nocookie.com/embed/${extractYtId(blk.url)}`}
                            title="YouTube Live Preview"
                            allowFullScreen
                          />
                        </div>
                      )}
                    </div>
                  )}

                  {blk.type === 'rating_card' && (
                    <div className="space-y-2">
                      <input
                        value={blk.title || ''}
                        onChange={(e) =>
                          setBlocks((prev) =>
                            prev.map((item, i) => (i === idx ? { ...item, title: e.target.value } : item))
                          )
                        }
                        placeholder="Scorecard heading..."
                        className="w-full rounded-lg border border-slate-200 dark:border-white/10 bg-slate-50 dark:bg-white/[0.03] px-2.5 py-1.5 font-semibold"
                      />
                      <div className="grid grid-cols-1 sm:grid-cols-3 gap-2">
                        {Object.entries(blk.scores || {}).map(([metric, score]) => (
                          <div
                            key={metric}
                            className="rounded-lg border border-slate-200 dark:border-white/10 p-2 flex items-center justify-between gap-2"
                          >
                            <span className="font-medium truncate">{metric}</span>
                            <input
                              type="number"
                              min={0}
                              max={10}
                              step={0.5}
                              value={score}
                              onChange={(e) => {
                                const val = Math.min(10, Math.max(0, Number(e.target.value) || 0));
                                setBlocks((prev) =>
                                  prev.map((item, i) =>
                                    i === idx
                                      ? { ...item, scores: { ...(item.scores || {}), [metric]: val } }
                                      : item
                                  )
                                );
                              }}
                              className="w-14 rounded border border-slate-200 dark:border-white/10 bg-transparent px-1.5 py-0.5 text-right font-mono font-bold"
                            />
                          </div>
                        ))}
                      </div>
                    </div>
                  )}

                  {blk.type === 'divider' && (
                    <div className="py-2 flex items-center gap-2 text-[10px] text-slate-400">
                      <div className="h-px flex-1 bg-slate-200 dark:bg-white/10" />
                      <span>SECTION BREAK</span>
                      <div className="h-px flex-1 bg-slate-200 dark:bg-white/10" />
                    </div>
                  )}
                </div>
              );
            })}
          </div>
        </div>

        {/* Live Browser Preview & Feed Moderation List */}
        <div className="xl:col-span-5 space-y-5">
          {/* Live Preview Card */}
          <div className="rounded-xl border border-slate-200 dark:border-white/10 bg-white dark:bg-[#141b29] p-4 space-y-3">
            <div className="flex items-center justify-between text-xs font-semibold text-orange-500 uppercase">
              <span className="inline-flex items-center gap-1.5">
                <Eye className="h-3.5 w-3.5" /> Interactive Live Preview
              </span>
              <span className="rounded-full bg-slate-100 dark:bg-white/5 px-2 py-0.5 text-[10px] text-slate-500">
                {postStatus}
              </span>
            </div>
            {coverUrl && (
              <img
                src={coverUrl}
                alt="Cover Preview"
                className="w-full h-40 object-cover rounded-lg border border-slate-200 dark:border-white/10"
              />
            )}
            <h3
              className={`text-lg font-bold ${
                fontStyle === 'serif' ? 'font-serif' : fontStyle === 'mono' ? 'font-mono' : ''
              }`}
            >
              {title || 'Untitled Post Preview'}
            </h3>
            <div
              className={`space-y-2.5 text-xs text-slate-600 dark:text-slate-300 ${
                fontStyle === 'serif' ? 'font-serif' : fontStyle === 'mono' ? 'font-mono' : ''
              }`}
            >
              {blocks.map((b) => {
                const toggleSpoiler = (k: string) =>
                  setRevealedSpoilers((prev) => ({ ...prev, [k]: !prev[k] }));
                if (b.type === 'heading') {
                  const sz = b.level === 1 ? 'text-base' : b.level === 3 ? 'text-xs' : 'text-sm';
                  return (
                    <div key={b.id} className={`${sz} font-bold text-slate-900 dark:text-white`}>
                      {b.text}
                    </div>
                  );
                }
                if (b.type === 'quote') {
                  return (
                    <blockquote key={b.id} className="border-l-2 border-orange-500 pl-3 italic">
                      {renderInlineTokens(b.text || '', revealedSpoilers, toggleSpoiler, b.id)}
                    </blockquote>
                  );
                }
                if (b.type === 'spoiler') {
                  const open = Boolean(revealedSpoilers[`blk_${b.id}`]);
                  return (
                    <button
                      key={b.id}
                      type="button"
                      onClick={() => toggleSpoiler(`blk_${b.id}`)}
                      className="w-full text-left rounded-lg border border-amber-500/30 bg-amber-500/10 p-2.5"
                    >
                      <div className="text-[10px] font-bold uppercase text-amber-500 mb-1">
                        {open ? 'Spoiler Revealed (tap to hide)' : 'Spoiler Warning — Tap to reveal'}
                      </div>
                      {open && (
                        <div>
                          {renderInlineTokens(b.text || '', revealedSpoilers, toggleSpoiler, b.id)}
                        </div>
                      )}
                    </button>
                  );
                }
                if (b.type === 'image' && b.url) {
                  return (
                    <div key={b.id} className="space-y-1">
                      <img src={b.url} alt="" className="rounded-lg max-h-40 object-cover" />
                      {b.caption && <div className="text-[11px] text-slate-400 italic">{b.caption}</div>}
                    </div>
                  );
                }
                if (b.type === 'youtube' && extractYtId(b.url)) {
                  return (
                    <div key={b.id} className="text-[11px] font-mono text-rose-500">
                      <span className="inline-flex items-center gap-1.5"><IconPlay className="h-3 w-3 fill-rose-500 text-rose-500" /><span>Embedded YouTube Player: {extractYtId(b.url)}</span></span>
                    </div>
                  );
                }
                if (b.type === 'rating_card') {
                  return (
                    <div
                      key={b.id}
                      className="rounded-lg border border-orange-500/30 bg-orange-500/[0.06] p-2.5 space-y-1.5"
                    >
                      <div className="font-bold text-orange-500">{b.title || 'Scorecard'}</div>
                      {Object.entries(b.scores || {}).map(([k, v]) => (
                        <div key={k} className="flex items-center gap-2 text-[11px]">
                          <span className="w-20 truncate">{k}</span>
                          <div className="flex-1 h-1.5 rounded-full bg-slate-200 dark:bg-white/10 overflow-hidden">
                            <div
                              className="h-full bg-orange-500"
                              style={{ width: `${Math.min(100, (v / 10) * 100)}%` }}
                            />
                          </div>
                          <span className="font-mono font-bold w-7 text-right">{v}</span>
                        </div>
                      ))}
                    </div>
                  );
                }
                if (b.type === 'divider') {
                  return <hr key={b.id} className="border-slate-200 dark:border-white/10" />;
                }
                return (
                  <p key={b.id} className="leading-relaxed">
                    {renderInlineTokens(b.text || '', revealedSpoilers, toggleSpoiler, b.id)}
                  </p>
                );
              })}
            </div>
          </div>

          {/* Moderation List with Bulk Delete */}
          <div className="rounded-xl border border-slate-200 dark:border-white/10 bg-white dark:bg-[#141b29] p-4 space-y-3">
            <div className="flex items-center justify-between gap-2">
              <div className="flex items-center gap-1.5 text-sm font-semibold">
                <Newspaper className="h-4 w-4 text-orange-500" />
                Manage Posts
              </div>
              <div className="inline-flex rounded-lg border border-slate-200 dark:border-white/10 p-0.5 text-xs">
                {(['news', 'social'] as const).map((t) => (
                  <button
                    key={t}
                    onClick={() => {
                      setFilterType(t);
                      setSelectedPostIds(new Set());
                    }}
                    className={`rounded-md px-2.5 py-1 capitalize ${
                      filterType === t ? 'bg-orange-600 text-white font-semibold shadow-xs' : ''
                    }`}
                  >
                    {t}
                  </button>
                ))}
              </div>
            </div>

            {pagePostIds.length > 0 && (
              <div className="flex items-center justify-between text-[11px] text-slate-500">
                <label className="inline-flex items-center gap-2 cursor-pointer">
                  <input
                    type="checkbox"
                    checked={allPostsSelected}
                    onChange={() => {
                      setSelectedPostIds((prev) => {
                        const next = new Set(prev);
                        if (allPostsSelected) pagePostIds.forEach((id) => next.delete(id));
                        else pagePostIds.forEach((id) => next.add(id));
                        return next;
                      });
                    }}
                    className="h-3.5 w-3.5 rounded accent-orange-600"
                  />
                  Select all shown ({pagePostIds.length})
                </label>
                {localStorage.getItem(DRAFT_STORAGE_KEY) && !editingId && (
                  <button
                    type="button"
                    onClick={resetEditor}
                    className="inline-flex items-center gap-1 text-[11px] text-slate-400 hover:text-rose-500"
                  >
                    <FileText className="h-3 w-3" /> Clear local draft
                  </button>
                )}
              </div>
            )}

            <BulkActionBar
              selectedCount={selectedPostIds.size}
              entityLabel="post(s)"
              onClear={() => setSelectedPostIds(new Set())}
              onBulkDelete={() => bulkDeleteMut.mutate(Array.from(selectedPostIds))}
              isDeleting={bulkDeleteMut.isPending}
            />

            {postsQuery.isError ? (
              <ErrorStateCard
                title="Failed to Load Community Posts"
                message="Unable to fetch editorial articles and community threads from backend."
                onRetry={() => postsQuery.refetch()}
                compact
              />
            ) : postsQuery.isLoading ? (
              <div className="py-8 text-center text-xs text-slate-400">Loading feed...</div>
            ) : (postsQuery.data?.items?.length ?? 0) === 0 ? (
              <EmptyState
                icon={IconPosts}
                title="No Community Posts Yet"
                description={`No ${filterType} posts found. Use the editor on the left to compose the first one.`}
                compact
              />
            ) : (
              <div className="divide-y divide-slate-100 dark:divide-white/5 max-h-96 overflow-y-auto">
                {postsQuery.data?.items.map((p) => (
                  <div key={p.id} className="py-2.5 flex items-start justify-between gap-2 text-xs">
                    <div className="flex items-start gap-2 min-w-0">
                      <input
                        type="checkbox"
                        checked={selectedPostIds.has(p.id)}
                        onChange={() =>
                          setSelectedPostIds((prev) => {
                            const next = new Set(prev);
                            if (next.has(p.id)) next.delete(p.id);
                            else next.add(p.id);
                            return next;
                          })
                        }
                        className="mt-0.5 h-3.5 w-3.5 rounded accent-orange-600 shrink-0 cursor-pointer"
                      />
                      <div className="min-w-0">
                        <div className="font-semibold truncate flex items-center gap-1.5">
                          {p.is_pinned && <Pin className="h-3 w-3 text-amber-500 shrink-0" />}
                          {p.title || '(Untitled Social Post)'}
                        </div>
                        <div className="text-[11px] text-slate-400">
                          by {p.author.username} · {p.likes_count} likes · {p.comments_count} comments
                        </div>
                      </div>
                    </div>
                    <div className="flex items-center gap-1 shrink-0">
                      <button
                        onClick={() => loadIntoEditor(p)}
                        className="rounded p-1 hover:bg-orange-500/10 text-orange-500"
                        title="Edit Post"
                      >
                        <Edit3 className="h-3.5 w-3.5" />
                      </button>
                      <button
                        onClick={() => deleteMut.mutate(p.id)}
                        className="rounded p-1 hover:bg-rose-500/10 text-rose-500"
                        title="Delete Post"
                      >
                        <Trash2 className="h-3.5 w-3.5" />
                      </button>
                    </div>
                  </div>
                ))}
              </div>
            )}
          </div>
        </div>
      </div>
    </div>
  );
};
