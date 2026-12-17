import React, { useEffect, useId, useMemo, useRef, useState, useCallback } from 'react';
import { useMutation, useQuery, useQueryClient } from '@tanstack/react-query';
import { adminApi } from '../lib/api';
import { useDialogAccessibility } from '../hooks/useDialogAccessibility';
import { extractErrorMessage } from '../lib/errorUtils';
import { hasPermission, isAdminOrSuper } from '../lib/rbac';
import { BulkActionBar } from '../components/BulkActionBar';
import {
  IconBell,
  IconCheckCircle,
  IconEditMinimal,
  IconEye,
  IconFileText,
  IconFolderOpen,
  IconLayout,
  IconMonitor,
  IconNewspaper,
  IconPin,
  IconPlus,
  IconPosts,
  IconRedo,
  IconSave,
  IconShield,
  IconSliders,
  IconSmartphone,
  IconTablet,
  IconTrash,
  IconUndo,
  IconX,
} from '../components/MinimalistIcons';
import { CommunityModerationConsole } from '../components/community/CommunityModerationConsole';
import { CustomSelect } from '../components/CustomDropdown';
import { Tooltip } from '../components/CustomTooltip';
import { EmptyState } from '../components/EmptyState';
import { ErrorStateCard } from '../components/ErrorStateCard';
import type { CommunityContentBlock, CommunityPostCard, UserProfile } from '../types/admin';
import type { NavSection } from '../components/CommandPalette';
import {
  BlockDocument,
  BlockNode,
  BlockType,
  ViewportMode,
  normalizeToBlockDocument,
  serializeBlockDocument,
} from '../types/blockEditor';
import { createBlockInstance } from '../lib/blockRegistry';
import { insertBlockAt, insertColumnsWithSlots } from '../lib/blockOperations';
import { BlockLibraryPanel } from '../components/blockEditor/BlockLibraryPanel';
import { DocumentOutlineTree } from '../components/blockEditor/DocumentOutlineTree';
import { MediaLibraryPicker } from '../components/blockEditor/MediaLibraryPicker';
import { VisualEditingCanvas } from '../components/blockEditor/VisualEditingCanvas';
import { BlockInspectorPanel } from '../components/blockEditor/BlockInspectorPanel';
import { ArticleViewer } from '../components/blockEditor/ArticleViewer';
import { useConfirm } from '../components/ConfirmModal';

interface PostsStudioPageProps {
  currentUser?: UserProfile | null;
  currentUserRole?: string;
  onToast: (msg: string, tone?: 'ok' | 'err' | 'success' | 'error') => void;
  onNavigate?: (tab: NavSection) => void;
}

const DRAFT_STORAGE_KEY = 'anitrack_admin_block_editor_draft_v2';

export const PostsStudioPage: React.FC<PostsStudioPageProps> = ({
  currentUser,
  currentUserRole,
  onToast,
  onNavigate,
}) => {
  const qc = useQueryClient();
  const confirm = useConfirm();
  const canModerate = currentUser
    ? hasPermission(currentUser, 'posts:moderate') || isAdminOrSuper(currentUser)
    : currentUserRole === 'admin' ||
      currentUserRole === 'super_admin' ||
      currentUserRole === 'moderator';
  const canPublish = currentUser
    ? hasPermission(currentUser, 'posts:publish') || isAdminOrSuper(currentUser)
    : currentUserRole === 'admin' ||
      currentUserRole === 'super_admin' ||
      currentUserRole === 'catalog_editor';

  // Filters & Selected List State
  const [filterType, setFilterType] = useState<'news' | 'social'>('news');
  const [statusFilter, setStatusFilter] = useState<
    'all' | 'published' | 'pending_review' | 'draft' | 'rejected'
  >('all');
  const [selectedPostIds, setSelectedPostIds] = useState<Set<number>>(new Set());
  const [reviewRequiredDraft, setReviewRequiredDraft] = useState(false);
  const [blockedTermsDraft, setBlockedTermsDraft] = useState<string[]>([]);
  const [newBlockedTerm, setNewBlockedTerm] = useState('');
  const [policyDirty, setPolicyDirty] = useState(false);

  // Post Metadata State
  const [editingId, setEditingId] = useState<number | null>(null);
  const [postType, setPostType] = useState<'news' | 'social'>('news');
  const [postStatus, setPostStatus] = useState<'published' | 'draft' | 'pending_review'>('published');
  const [title, setTitle] = useState('');
  const [categoryTag, setCategoryTag] = useState('News');
  const [sourceName, setSourceName] = useState('AniTrack Editorial');
  const [coverUrl, setCoverUrl] = useState('');
  const [accent, setAccent] = useState('orange');
  const [fontStyle, setFontStyle] = useState('sans');
  const [layout, setLayout] = useState('editorial');
  const [isPinned, setIsPinned] = useState(false);
  const [notifySubscribers, setNotifySubscribers] = useState(true);

  // Block Document & Visual Workspace State
  const [doc, setDoc] = useState<BlockDocument>(() => normalizeToBlockDocument(null));
  const [selectedBlockId, setSelectedBlockId] = useState<string | null>(null);
  const [viewportMode, setViewportMode] = useState<ViewportMode>('desktop');
  const [leftTab, setLeftTab] = useState<'library' | 'outline' | 'media'>('library');
  const [rightTab, setRightTab] = useState<'inspector' | 'metadata'>('inspector');
  const [isPreviewMode, setIsPreviewMode] = useState(false);
  const [showSidebars, setShowSidebars] = useState(true);
  const [mediaModalCallback, setMediaModalCallback] = useState<((url: string) => void) | null>(null);
  const mediaDialogRef = useRef<HTMLDivElement>(null);
  const mediaTitleId = useId();
  useDialogAccessibility({
    isOpen: Boolean(mediaModalCallback),
    onClose: () => setMediaModalCallback(null),
    containerRef: mediaDialogRef,
  });
  const [autoSaveState, setAutoSaveState] = useState<'saved' | 'saving' | 'idle'>('saved');
  const [activeStudioView, setActiveStudioView] = useState<'composer' | 'feed' | 'ops'>(
    canPublish ? 'composer' : 'feed'
  );
  const canWriteFlags = currentUser
    ? hasPermission(currentUser, 'settings:write') || currentUser.role === 'super_admin'
    : currentUserRole === 'super_admin';
  const canDeleteTierLists = currentUser
    ? isAdminOrSuper(currentUser)
    : currentUserRole === 'admin' || currentUserRole === 'super_admin';

  // History Undo / Redo Stacks
  const [history, setHistory] = useState<BlockDocument[]>([]);
  const [historyIndex, setHistoryIndex] = useState<number>(-1);
  const isUndoRedoRef = useRef(false);

  // Update Document with History Tracking
  const updateDocumentWithHistory = useCallback((newDoc: BlockDocument) => {
    setDoc(newDoc);
    if (isUndoRedoRef.current) {
      isUndoRedoRef.current = false;
      return;
    }
    setHistory((prev) => {
      const upToCurrent = prev.slice(0, historyIndex + 1);
      const nextStack = [...upToCurrent, newDoc];
      if (nextStack.length > 40) nextStack.shift();
      return nextStack;
    });
    setHistoryIndex((prev) => Math.min(prev + 1, 39));
    setAutoSaveState('saving');
  }, [historyIndex]);

  // Undo Handler
  const handleUndo = useCallback(() => {
    if (historyIndex > 0) {
      isUndoRedoRef.current = true;
      const targetDoc = history[historyIndex - 1];
      setHistoryIndex((prev) => prev - 1);
      setDoc(targetDoc);
    }
  }, [history, historyIndex]);

  // Redo Handler
  const handleRedo = useCallback(() => {
    if (historyIndex < history.length - 1) {
      isUndoRedoRef.current = true;
      const targetDoc = history[historyIndex + 1];
      setHistoryIndex((prev) => prev + 1);
      setDoc(targetDoc);
    }
  }, [history, historyIndex]);

  // Keyboard shortcut listener for Ctrl+Z and Ctrl+Y
  useEffect(() => {
    const handleKeyDown = (e: KeyboardEvent) => {
      if ((e.ctrlKey || e.metaKey) && e.key.toLowerCase() === 'z') {
        if (e.shiftKey) {
          e.preventDefault();
          handleRedo();
        } else {
          e.preventDefault();
          handleUndo();
        }
      } else if ((e.ctrlKey || e.metaKey) && e.key.toLowerCase() === 'y') {
        e.preventDefault();
        handleRedo();
      }
    };
    window.addEventListener('keydown', handleKeyDown);
    return () => window.removeEventListener('keydown', handleKeyDown);
  }, [handleUndo, handleRedo]);

  // Restore Draft on Initial Mount
  useEffect(() => {
    try {
      const saved = localStorage.getItem(DRAFT_STORAGE_KEY);
      if (saved && !editingId) {
        const parsed = JSON.parse(saved);
        if (parsed) {
          setTitle(parsed.title || '');
          setPostType(parsed.postType || 'news');
          setPostStatus(parsed.postStatus || 'published');
          setCategoryTag(parsed.categoryTag || 'News');
          setSourceName(parsed.sourceName || 'AniTrack Editorial');
          setCoverUrl(parsed.coverUrl || '');
          setAccent(parsed.accent || 'orange');
          setFontStyle(parsed.fontStyle || 'sans');
          setLayout(parsed.layout || 'editorial');
          if (parsed.doc) {
            const restored = normalizeToBlockDocument(parsed.doc);
            setDoc(restored);
            setHistory([restored]);
            setHistoryIndex(0);
          }
        }
      }
    } catch {
      // Ignore corrupt local draft
    }
    // eslint-disable-next-line react-hooks/exhaustive-deps
  }, []);

  // Autosave to localStorage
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
            doc,
          })
        );
        setAutoSaveState('saved');
      } catch {
        // Ignore quota limits
      }
    }, 400);
    return () => clearTimeout(t);
  }, [editingId, title, postType, postStatus, categoryTag, sourceName, coverUrl, accent, fontStyle, layout, doc]);

  // Query Community Posts
  const postsQuery = useQuery({
    queryKey: ['admin-community-posts', filterType, statusFilter],
    queryFn: () =>
      adminApi.listCommunityPosts({
        post_type: filterType,
        status: statusFilter,
        sort: 'latest',
        per_page: 30,
      }),
  });

  const policyQuery = useQuery({
    queryKey: ['admin-community-moderation-policy'],
    queryFn: adminApi.getModerationPolicy,
    enabled: canModerate,
  });

  useEffect(() => {
    if (policyQuery.data && !policyDirty) {
      setReviewRequiredDraft(policyQuery.data.social_post_review_required);
      setBlockedTermsDraft(policyQuery.data.blocked_post_terms);
    }
  }, [policyQuery.data, policyDirty]);

  const savePolicyMut = useMutation({
    mutationFn: (payload: { social_post_review_required: boolean; blocked_post_terms: string[] }) =>
      adminApi.updateModerationPolicy(payload),
    onSuccess: (res) => {
      setReviewRequiredDraft(res.social_post_review_required);
      setBlockedTermsDraft(res.blocked_post_terms);
      setPolicyDirty(false);
      qc.invalidateQueries({ queryKey: ['admin-community-moderation-policy'] });
      qc.invalidateQueries({ queryKey: ['admin-settings'] });
      onToast(
        `Saved moderation rules (${res.social_post_review_required ? 'Review ON' : 'Auto-Publish'}, ${res.blocked_post_terms.length} blocked term(s)).`,
        'success'
      );
    },
    onError: (err: unknown) => {
      onToast(extractErrorMessage(err, 'Failed to save moderation policy'), 'err');
    },
  });

  const handleAddBlockedTerm = () => {
    const rawParts = newBlockedTerm
      .split(',')
      .map((s) => s.trim())
      .filter(Boolean);
    if (rawParts.length === 0) return;
    const seen = new Set(blockedTermsDraft.map((t) => t.toLowerCase()));
    const next = [...blockedTermsDraft];
    for (const part of rawParts) {
      if (!seen.has(part.toLowerCase())) {
        seen.add(part.toLowerCase());
        next.push(part);
      }
    }
    setBlockedTermsDraft(next);
    setNewBlockedTerm('');
    setPolicyDirty(true);
  };

  // Calculate Word Stats
  const wordStats = useMemo(() => {
    const texts: string[] = [title];
    for (const b of Object.values(doc.blocks)) {
      if (b.content) texts.push(b.content);
      if (b.attributes?.caption) texts.push(b.attributes.caption);
      if (b.attributes?.title) texts.push(b.attributes.title);
    }
    const joined = texts.join(' ').trim();
    const words = joined ? joined.split(/\s+/).length : 0;
    const minutes = Math.max(1, Math.ceil(words / 200));
    return { words, minutes };
  }, [title, doc]);

  // Reset Editor to Fresh State
  const resetEditor = () => {
    setEditingId(null);
    setPostStatus('published');
    setTitle('');
    setCoverUrl('');
    setIsPinned(false);
    setNotifySubscribers(true);
    setSelectedBlockId(null);
    const fresh = normalizeToBlockDocument(null);
    setDoc(fresh);
    setHistory([fresh]);
    setHistoryIndex(0);
    localStorage.removeItem(DRAFT_STORAGE_KEY);
    setActiveStudioView('composer');
  };

  // Load Existing Post into Visual Editor
  const loadIntoEditor = (post: CommunityPostCard) => {
    setActiveStudioView('composer');
    setEditingId(post.id);
    setPostType(post.post_type);
    setPostStatus(post.status === 'rejected' ? 'pending_review' : post.status || 'published');
    setTitle(post.title || '');
    setCategoryTag(post.category_tag);
    setSourceName(post.source_name || '');
    setCoverUrl(post.cover_image_url || '');
    setAccent(post.style?.accent || 'orange');
    setFontStyle(post.style?.font_style || 'sans');
    setLayout(post.style?.layout || 'editorial');
    setIsPinned(post.is_pinned);

    const loadedDoc = normalizeToBlockDocument(
      post.content_blocks && post.content_blocks.length > 0
        ? post.content_blocks
        : [{ id: `blk_${Date.now()}`, type: 'paragraph', text: post.excerpt }]
    );
    setDoc(loadedDoc);
    setHistory([loadedDoc]);
    setHistoryIndex(0);
    setSelectedBlockId(null);
    setIsPreviewMode(false);
    window.scrollTo({ top: 0, behavior: 'smooth' });
  };

  // Save / Publish Mutation
  const saveMut = useMutation({
    mutationFn: async () => {
      const serializedBlocks = serializeBlockDocument(doc);
      const effectiveStatus =
        !canModerate && postStatus === 'published' ? 'pending_review' : postStatus;

      const bodyText = serializedBlocks
        .map((b) => b.content || b.text || '')
        .filter(Boolean)
        .join('\n\n');

      const payload = {
        post_type: postType,
        status: effectiveStatus,
        title: title.trim() || null,
        body: bodyText,
        content_blocks: serializedBlocks,
        style: { accent, font_style: fontStyle, layout },
        cover_image_url: coverUrl.trim() || null,
        category_tag: categoryTag,
        source_name: postType === 'news' ? sourceName.trim() || null : null,
        is_pinned: isPinned,
        notify_subscribers: effectiveStatus === 'published' ? notifySubscribers : false,
      };

      if (editingId) {
        return adminApi.updateCommunityPost(editingId, payload);
      }
      return adminApi.createCommunityPost(payload);
    },
    onSuccess: (res) => {
      qc.invalidateQueries({ queryKey: ['admin-community-posts'] });
      const wasPending = res.status === 'pending_review';
      onToast(
        editingId
          ? wasPending
            ? 'Updated and submitted for managerial verification!'
            : 'Updated post successfully!'
          : postStatus === 'draft'
          ? 'Saved post draft!'
          : wasPending
          ? 'Submitted post for managerial verification!'
          : 'Published post to Community & News!'
      );
      resetEditor();
    },
    onError: (err: unknown) => {
      const msg = extractErrorMessage(err, 'Failed to save post');
      onToast(msg, 'err');
    },
  });

  // Review (Approve/Reject) Mutation
  const reviewMut = useMutation({
    mutationFn: ({
      postId,
      action,
      reviewNotes,
    }: {
      postId: number;
      action: 'approve' | 'reject';
      reviewNotes?: string;
    }) => adminApi.reviewCommunityPost(postId, { action, review_notes: reviewNotes }),
    onSuccess: (_, vars) => {
      qc.invalidateQueries({ queryKey: ['admin-community-posts'] });
      onToast(
        vars.action === 'approve' ? 'Post verified & published live!' : 'Post rejected.',
        'success'
      );
    },
    onError: (err: unknown) => {
      const msg = extractErrorMessage(err, 'Review failed');
      onToast(msg, 'err');
    },
  });

  // Delete Mutation
  const deleteMut = useMutation({
    mutationFn: (id: number) => adminApi.deleteCommunityPost(id),
    onSuccess: () => {
      qc.invalidateQueries({ queryKey: ['admin-community-posts'] });
      onToast('Post deleted');
    },
  });

  // Bulk Delete Mutation
  const bulkDeleteMut = useMutation({
    mutationFn: (ids: number[]) => adminApi.bulkDeleteCommunityPosts(ids),
    onSuccess: (res) => {
      setSelectedPostIds(new Set());
      qc.invalidateQueries({ queryKey: ['admin-community-posts'] });
      onToast(res.message);
    },
    onError: () => onToast('Failed to bulk delete posts', 'err'),
  });

  const pagePostIds = useMemo(
    () => (postsQuery.data?.items ?? []).map((p) => p.id),
    [postsQuery.data?.items]
  );
  const allPostsSelected =
    pagePostIds.length > 0 && pagePostIds.every((id) => selectedPostIds.has(id));

  return (
    <div className="space-y-3">
      {/* Top View Mode Switcher Sub-Header */}
      <div className="flex flex-col sm:flex-row sm:items-center justify-between gap-2 pb-2 border-b border-slate-200/80 dark:border-white/10">
        <div className="flex items-center gap-2.5">
          <div className="p-2 rounded-xl bg-orange-500/10 text-orange-600 dark:text-orange-400">
            <IconNewspaper className="w-5 h-5" />
          </div>
          <div>
            <h1 className="text-lg sm:text-xl font-bold tracking-tight text-slate-900 dark:text-white">
              Feed &amp; Post Studio
            </h1>
            <p className="text-xs text-slate-500">
              Visual article composer with responsive preview, multi-column blocks, and editorial moderation
            </p>
          </div>
        </div>

        <div className="inline-flex rounded-xl border border-slate-200 dark:border-white/10 bg-slate-100 dark:bg-slate-900/80 p-1 text-xs font-semibold shadow-xs">
          {canPublish && (
            <button
              type="button"
              onClick={() => setActiveStudioView('composer')}
              className={`inline-flex items-center gap-2 px-3.5 py-1.5 rounded-lg transition ${
                activeStudioView === 'composer'
                  ? 'bg-white dark:bg-slate-800 text-orange-600 dark:text-orange-400 shadow-xs'
                  : 'text-slate-600 dark:text-slate-400 hover:text-slate-900 dark:hover:text-white'
              }`}
            >
              <IconEditMinimal className="w-3.5 h-3.5" />
              <span>Studio Composer</span>
            </button>
          )}
          <button
            type="button"
            onClick={() => setActiveStudioView('feed')}
            className={`inline-flex items-center gap-2 px-3.5 py-1.5 rounded-lg transition ${
              activeStudioView === 'feed'
                ? 'bg-white dark:bg-slate-800 text-orange-600 dark:text-orange-400 shadow-xs'
                : 'text-slate-600 dark:text-slate-400 hover:text-slate-900 dark:hover:text-white'
            }`}
          >
            <IconNewspaper className="w-3.5 h-3.5" />
            <span>Feed &amp; Moderation</span>
            {postsQuery.data?.total ? (
              <span className="ml-1 px-1.5 py-0.2 rounded-full text-[10px] bg-slate-200 dark:bg-slate-700 text-slate-700 dark:text-slate-300 font-bold">
                {postsQuery.data.total}
              </span>
            ) : null}
          </button>
          {canModerate && (
            <button
              type="button"
              onClick={() => setActiveStudioView('ops')}
              className={`inline-flex items-center gap-2 px-3.5 py-1.5 rounded-lg transition ${
                activeStudioView === 'ops'
                  ? 'bg-white dark:bg-slate-800 text-orange-600 dark:text-orange-400 shadow-xs'
                  : 'text-slate-600 dark:text-slate-400 hover:text-slate-900 dark:hover:text-white'
              }`}
            >
              <IconShield className="w-3.5 h-3.5" />
              <span>Community Ops</span>
            </button>
          )}
        </div>
      </div>

      {/* ======================================================== */}
      {/* EDITORIAL STUDIO WORKBENCH (FIXED TOP & INDEPENDENT COLS)*/}
      {/* ======================================================== */}
      {activeStudioView === 'composer' && canPublish && (
        <div className="glass-surface-primary rounded-2xl border border-slate-200 dark:border-white/10 overflow-hidden flex flex-col lg:h-[calc(100vh-8.25rem)] min-h-[560px]">
          {/* ======================================================== */}
          {/* 1. TOP STUDIO HEADER & METADATA (FIXED / NON-SCROLLING)  */}
          {/* ======================================================== */}
          <div className="glass-nested-plain shrink-0 border-b border-slate-200/80 dark:border-white/10 z-20">
          {/* Top Bar: Title, word count, actions */}
          <div className="flex flex-col xl:flex-row xl:items-center justify-between gap-3 px-4 py-2.5 border-b border-slate-200/80 dark:border-white/5">
            <div className="flex flex-col sm:flex-row sm:items-center gap-2">
              <div>
                <div className="flex items-center gap-2">
                  <h2 className="text-base sm:text-lg font-bold tracking-tight text-slate-900 dark:text-white">
                    Editorial Visual Studio
                  </h2>
                  <span className="rounded-full bg-orange-500/10 text-orange-600 dark:text-orange-400 px-2.5 py-0.5 text-xs font-semibold">
                    {wordStats.words} words · ~{wordStats.minutes} min
                  </span>
                  <span className="text-[11px] font-mono text-slate-400 flex items-center gap-1">
                    <IconCheckCircle className="w-3 h-3 text-emerald-500" />
                    {autoSaveState === 'saving' ? 'Saving...' : 'Draft Autosaved'}
                  </span>
                </div>
                <p className="text-xs text-slate-500 mt-0.5">
                  Production-grade block composition, live drag &amp; drop, multi-column layouts, and
                  multi-storage cloud media.
                </p>
              </div>
            </div>

            {/* Viewport & Action Buttons */}
            <div className="flex flex-wrap items-center gap-2">
              {/* History Undo / Redo */}
              <div className="flex items-center gap-0.5 bg-slate-100 dark:bg-white/5 p-1 rounded-xl border border-slate-200 dark:border-white/10">
                <Tooltip content="Undo (Ctrl+Z)" side="bottom">
                  <button
                    type="button"
                    disabled={historyIndex <= 0}
                    onClick={handleUndo}
                    aria-label="Undo change"
                    className="p-1.5 rounded-lg text-slate-600 dark:text-slate-300 hover:bg-white dark:hover:bg-slate-800 disabled:opacity-30 transition"
                  >
                    <IconUndo className="w-4 h-4" />
                  </button>
                </Tooltip>
                <Tooltip content="Redo (Ctrl+Y)" side="bottom">
                  <button
                    type="button"
                    disabled={historyIndex >= history.length - 1}
                    onClick={handleRedo}
                    aria-label="Redo change"
                    className="p-1.5 rounded-lg text-slate-600 dark:text-slate-300 hover:bg-white dark:hover:bg-slate-800 disabled:opacity-30 transition"
                  >
                    <IconRedo className="w-4 h-4" />
                  </button>
                </Tooltip>
              </div>

              {/* Viewport Mode Switcher */}
              <div className="flex items-center gap-0.5 bg-slate-100 dark:bg-white/5 p-1 rounded-xl border border-slate-200 dark:border-white/10">
                <Tooltip content="Desktop Canvas" side="bottom">
                  <button
                    type="button"
                    onClick={() => setViewportMode('desktop')}
                    aria-label="Switch preview to desktop width"
                    className={`p-1.5 rounded-lg transition ${
                      viewportMode === 'desktop'
                        ? 'bg-orange-500 text-white shadow-sm'
                        : 'text-slate-600 dark:text-slate-400 hover:text-slate-900 dark:hover:text-white'
                    }`}
                  >
                    <IconMonitor className="w-4 h-4" />
                  </button>
                </Tooltip>
                <Tooltip content="Tablet Preview (768px)" side="bottom">
                  <button
                    type="button"
                    onClick={() => setViewportMode('tablet')}
                    aria-label="Switch preview to tablet width"
                    className={`p-1.5 rounded-lg transition ${
                      viewportMode === 'tablet'
                        ? 'bg-orange-500 text-white shadow-sm'
                        : 'text-slate-600 dark:text-slate-400 hover:text-slate-900 dark:hover:text-white'
                    }`}
                  >
                    <IconTablet className="w-4 h-4" />
                  </button>
                </Tooltip>
                <Tooltip content="Mobile Preview (390px)" side="bottom">
                  <button
                    type="button"
                    onClick={() => setViewportMode('mobile')}
                    aria-label="Switch preview to mobile width"
                    className={`p-1.5 rounded-lg transition ${
                      viewportMode === 'mobile'
                        ? 'bg-orange-500 text-white shadow-sm'
                        : 'text-slate-600 dark:text-slate-400 hover:text-slate-900 dark:hover:text-white'
                    }`}
                  >
                    <IconSmartphone className="w-4 h-4" />
                  </button>
                </Tooltip>
              </div>

              {/* Toggle Panels / Focus Mode */}
              {!isPreviewMode && (
                <button
                  type="button"
                  onClick={() => setShowSidebars((prev) => !prev)}
                  title={showSidebars ? 'Hide sidebars (Focus Mode)' : 'Show sidebars'}
                  className={`px-3 py-1.5 rounded-xl border text-xs font-semibold flex items-center gap-1.5 transition ${
                    !showSidebars
                      ? 'bg-orange-500 text-white border-orange-500 shadow-xs'
                      : 'bg-white dark:bg-slate-800 text-slate-700 dark:text-slate-300 border-slate-200 dark:border-white/10 hover:border-orange-500'
                  }`}
                >
                  <IconLayout className="w-3.5 h-3.5" />
                  <span>{showSidebars ? 'Focus Mode' : 'Show Panels'}</span>
                </button>
              )}

              {/* Toggle Live Reader Preview */}
              <button
                type="button"
                onClick={() => setIsPreviewMode((prev) => !prev)}
                className={`px-3 py-1.5 rounded-xl border text-xs font-semibold flex items-center gap-1.5 transition ${
                  isPreviewMode
                    ? 'bg-orange-500/10 text-orange-600 dark:text-orange-400 border-orange-500/30'
                    : 'bg-white dark:bg-slate-800 text-slate-700 dark:text-slate-300 border-slate-200 dark:border-white/10 hover:border-orange-500'
                }`}
              >
                <IconEye className="w-3.5 h-3.5" />
                <span>{isPreviewMode ? 'Exit Preview' : 'Live Reader Preview'}</span>
              </button>

              {/* Status Selection (Draft / Live) */}
              <div className="grid grid-cols-2 rounded-xl border border-slate-200 dark:border-white/10 bg-white dark:bg-slate-900 p-0.5 text-xs">
                {(['published', 'draft'] as const).map((s) => (
                  <button
                    key={s}
                    type="button"
                    onClick={() => setPostStatus(s)}
                    className={`rounded-lg px-2.5 py-1 font-semibold capitalize transition ${
                      postStatus === s
                        ? s === 'published'
                          ? 'bg-emerald-600 text-white shadow-xs'
                          : 'bg-amber-500 text-white shadow-xs'
                        : 'text-slate-500 hover:text-slate-800 dark:hover:text-slate-200'
                    }`}
                  >
                    {s === 'published'
                      ? canModerate
                        ? 'Publish'
                        : 'Submit'
                      : 'Draft'}
                  </button>
                ))}
              </div>

              {editingId && (
                <button
                  type="button"
                  onClick={resetEditor}
                  className="rounded-xl border border-slate-200 dark:border-white/10 px-3 py-1.5 text-xs font-medium text-slate-600 dark:text-slate-300 hover:bg-slate-100 dark:hover:bg-white/5 transition"
                >
                  Cancel Edit
                </button>
              )}

              {/* Notify Subscribers Toggle */}
              {postStatus !== 'draft' && (
                <Tooltip content="Notify app subscribers & trigger News notification when published">
                  <button
                    type="button"
                    onClick={() => setNotifySubscribers((prev) => !prev)}
                    className={`inline-flex items-center gap-1.5 rounded-xl border px-3 py-1.5 text-xs font-semibold transition ${
                      notifySubscribers
                        ? 'border-orange-500/40 bg-orange-500/10 text-orange-600 dark:text-orange-400'
                        : 'border-slate-200 dark:border-white/10 bg-white dark:bg-slate-800 text-slate-500 dark:text-slate-400'
                    }`}
                  >
                    <IconBell className="h-3.5 w-3.5" />
                    <span>{notifySubscribers ? 'Notify: On' : 'Notify: Off'}</span>
                  </button>
                </Tooltip>
              )}

              {/* Save / Publish Button */}
              <button
                type="button"
                disabled={saveMut.isPending}
                onClick={() => saveMut.mutate()}
                className="inline-flex items-center justify-center gap-1.5 rounded-xl bg-orange-600 hover:bg-orange-500 text-white px-4 py-1.5 text-xs font-semibold shadow-md transition disabled:opacity-50"
              >
                <IconSave className="h-3.5 w-3.5" />
                {saveMut.isPending
                  ? 'Saving...'
                  : editingId
                  ? !canModerate && postStatus !== 'draft'
                    ? 'Update & Submit'
                    : 'Update Post'
                  : postStatus === 'draft'
                  ? 'Save Draft'
                  : !canModerate
                  ? 'Submit for Review'
                  : 'Publish Post'}
              </button>
            </div>
          </div>

          {/* Editor Sub-Header: Title & Post Metadata (Hidden in Live Preview to maximize reading height) */}
          {!isPreviewMode && (
          <div className="px-4 py-2.5 bg-slate-50/70 dark:bg-slate-900/40 space-y-2">
            <div className="flex flex-wrap items-center gap-2 text-xs">
              <CustomSelect
                value={postType}
                onChange={(val) => setPostType(val as 'news' | 'social')}
                options={[
                  { value: 'news', label: 'Official News' },
                  { value: 'social', label: 'Community Spotlight' },
                ]}
                placement="auto"
                size="sm"
                className="w-36"
              />
              <CustomSelect
                value={categoryTag}
                onChange={(val) => setCategoryTag(val)}
                options={['News', 'Review', 'Discussion', 'Seasonal', 'Announcement', 'Trailer'].map(
                  (c) => ({ value: c, label: c })
                )}
                placement="auto"
                size="sm"
                className="w-32"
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
                className="w-32"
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
                className="w-28"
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
                className="w-32"
              />

              <label className="inline-flex items-center gap-1.5 cursor-pointer select-none ml-auto text-xs font-semibold text-slate-700 dark:text-slate-300">
                <input
                  type="checkbox"
                  checked={isPinned}
                  onChange={(e) => setIsPinned(e.target.checked)}
                  className="accent-orange-600 rounded cursor-pointer"
                />
                <IconPin className="w-3 h-3 text-amber-500" />
                Pin to Top
              </label>
            </div>

            {/* Title, Source & Cover Image */}
            <div className="grid grid-cols-1 md:grid-cols-12 gap-3 items-center">
              <input
                type="text"
                aria-label="Article title or editorial headline"
                value={title}
                onChange={(e) => setTitle(e.target.value)}
                placeholder="Article Title or Editorial Headline..."
                className="md:col-span-5 bg-white dark:bg-slate-900 border border-slate-200 dark:border-white/10 rounded-xl px-3.5 py-2 font-bold text-base text-slate-900 dark:text-white focus:outline-none focus:ring-1 focus:ring-orange-500"
              />
              <input
                type="text"
                aria-label="Source or publication name"
                value={sourceName}
                onChange={(e) => setSourceName(e.target.value)}
                placeholder="Source / Publication..."
                className="md:col-span-3 bg-white dark:bg-slate-900 border border-slate-200 dark:border-white/10 rounded-xl px-3 py-2 text-xs text-slate-800 dark:text-slate-200 focus:outline-none focus:ring-1 focus:ring-orange-500"
              />
              <div className="md:col-span-4 flex items-center gap-2">
                <input
                  type="text"
                  aria-label="Cover image URL"
                  value={coverUrl}
                  onChange={(e) => setCoverUrl(e.target.value)}
                  placeholder="Cover Image URL or browse storage..."
                  className="flex-1 bg-white dark:bg-slate-900 border border-slate-200 dark:border-white/10 rounded-xl px-3 py-2 text-xs text-slate-800 dark:text-slate-200 focus:outline-none focus:ring-1 focus:ring-orange-500"
                />
                <button
                  type="button"
                  onClick={() => setMediaModalCallback(() => (url: string) => setCoverUrl(url))}
                  className="px-3 py-2 rounded-xl bg-orange-500/10 text-orange-600 dark:text-orange-400 text-xs font-semibold hover:bg-orange-500/20 transition flex items-center gap-1.5 shrink-0"
                >
                  <IconFolderOpen className="w-3.5 h-3.5" />
                  <span>Media</span>
                </button>
              </div>
            </div>
          </div>
          )}
        </div>

        {/* ======================================================== */}
        {/* 2. THREE-PANEL INDEPENDENTLY SCROLLING WORKSPACE         */}
        {/* ======================================================== */}
        <div className="flex-1 min-h-0 flex flex-col lg:flex-row overflow-hidden">
          {/* PANEL A: LEFT SIDEBAR (Library / Outline / Media - Scrolls independently) */}
          {!isPreviewMode && showSidebars && (
            <div className="w-full lg:w-72 border-r border-slate-200/80 dark:border-white/10 bg-slate-50/50 dark:bg-slate-900/30 flex flex-col shrink-0 min-h-0 h-full">
              {/* Sidebar Tab Switcher */}
              <div className="flex items-center gap-1 p-2 border-b border-slate-200/80 dark:border-white/10 text-xs font-semibold shrink-0">
                <button
                  type="button"
                  onClick={() => setLeftTab('library')}
                  className={`flex-1 py-1.5 rounded-lg transition ${
                    leftTab === 'library'
                      ? 'bg-white dark:bg-slate-800 text-orange-500 shadow-xs'
                      : 'text-slate-500 hover:text-slate-800 dark:hover:text-white'
                  }`}
                >
                  Blocks
                </button>
                <button
                  type="button"
                  onClick={() => setLeftTab('outline')}
                  className={`flex-1 py-1.5 rounded-lg transition ${
                    leftTab === 'outline'
                      ? 'bg-white dark:bg-slate-800 text-orange-500 shadow-xs'
                      : 'text-slate-500 hover:text-slate-800 dark:hover:text-white'
                  }`}
                >
                  Outline
                </button>
                <button
                  type="button"
                  onClick={() => setLeftTab('media')}
                  className={`flex-1 py-1.5 rounded-lg transition ${
                    leftTab === 'media'
                      ? 'bg-white dark:bg-slate-800 text-orange-500 shadow-xs'
                      : 'text-slate-500 hover:text-slate-800 dark:hover:text-white'
                  }`}
                >
                  Media
                </button>
              </div>

              {/* Sidebar Content */}
              <div className="flex-1 min-h-0 overflow-hidden flex flex-col p-3.5">
                {leftTab === 'library' && (
                  <BlockLibraryPanel
                    onInsertBlock={(type) => {
                      if (type === 'columns') {
                        const { newDoc, columnsId } = insertColumnsWithSlots(doc, 2, '50-50', null);
                        updateDocumentWithHistory(newDoc);
                        setSelectedBlockId(columnsId);
                      } else {
                        const newBlock = createBlockInstance(type);
                        const updated = insertBlockAt(doc, newBlock, null);
                        updateDocumentWithHistory(updated);
                        setSelectedBlockId(newBlock.id);
                      }
                    }}
                    onInsertColumns={(count, ratio) => {
                      const { newDoc, columnsId } = insertColumnsWithSlots(doc, count, ratio, null);
                      updateDocumentWithHistory(newDoc);
                      setSelectedBlockId(columnsId);
                      onToast(`Created ${count}-column horizontal layout (${ratio || 'equal'})`);
                    }}
                  />
                )}
                {leftTab === 'outline' && (
                  <DocumentOutlineTree
                    document={doc}
                    selectedBlockId={selectedBlockId}
                    onSelectBlock={(id) => setSelectedBlockId(id)}
                    onChangeDocument={updateDocumentWithHistory}
                  />
                )}
                {leftTab === 'media' && (
                  <MediaLibraryPicker
                    onSelectUrl={(url) => {
                      // If an image block is selected, apply to it
                      if (selectedBlockId && doc.blocks[selectedBlockId]?.type === 'image') {
                        const updated = {
                          ...doc,
                          blocks: {
                            ...doc.blocks,
                            [selectedBlockId]: {
                              ...doc.blocks[selectedBlockId],
                              attributes: { ...doc.blocks[selectedBlockId].attributes, url },
                            },
                          },
                        };
                        updateDocumentWithHistory(updated);
                        onToast('Applied image asset to selected block');
                      } else {
                        // Insert new image block with asset
                        const newImg = createBlockInstance('image');
                        newImg.attributes.url = url;
                        const updated = insertBlockAt(doc, newImg, null);
                        updateDocumentWithHistory(updated);
                        setSelectedBlockId(newImg.id);
                        onToast('Inserted new image block with asset');
                      }
                    }}
                  />
                )}
              </div>
            </div>
          )}

          {/* PANEL B: CENTER VISUAL EDITING CANVAS OR LIVE VIEWER (Scrolls independently) */}
          <div className="flex-1 min-w-0 min-h-0 bg-slate-100/60 dark:bg-[#0c1017] overflow-y-auto h-full">
            {isPreviewMode ? (
              <div className="w-full min-h-full p-4 sm:p-6 md:p-8 bg-slate-200/70 dark:bg-[#080c14]">
                {/* Compact Viewport Dimension Label (Controls remain unified in top toolbar) */}
                <div className="flex items-center justify-center gap-2 mb-4">
                  <span className="w-2 h-2 rounded-full bg-emerald-500 animate-pulse" />
                  <span className="text-[11px] font-mono font-semibold text-slate-500 dark:text-slate-400">
                    Live Reader Preview ·{' '}
                    {viewportMode === 'mobile'
                      ? '390px Mobile Frame'
                      : viewportMode === 'tablet'
                      ? '768px Tablet Frame'
                      : 'Desktop Full View'}
                  </span>
                </div>

                {/* Device Frame Wrapper (mx-auto without flex-shrink so full article scrolls naturally) */}
                <div
                  className={`w-full mx-auto transition-all duration-300 ease-out ${
                    viewportMode === 'mobile'
                      ? 'max-w-[400px] my-2 rounded-[44px] border-[8px] border-slate-800 dark:border-slate-700 shadow-2xl overflow-hidden bg-white dark:bg-slate-900 ring-1 ring-black/20'
                      : viewportMode === 'tablet'
                      ? 'max-w-[768px] my-2 rounded-[28px] border-[6px] border-slate-700/80 shadow-2xl overflow-hidden bg-white dark:bg-slate-900'
                      : 'max-w-4xl rounded-2xl bg-white dark:bg-slate-900 shadow-xl border border-slate-200 dark:border-white/10 overflow-hidden'
                  }`}
                >
                  {/* Simulated Mobile Speaker & Camera Notch */}
                  {viewportMode === 'mobile' && (
                    <div className="h-6 bg-slate-800 dark:bg-slate-700 flex items-center justify-center">
                      <div className="w-24 h-3.5 bg-black rounded-full flex items-center justify-end pr-2.5">
                        <div className="w-1.5 h-1.5 rounded-full bg-slate-800/80" />
                      </div>
                    </div>
                  )}

                  <ArticleViewer
                    documentOrBlocks={doc}
                    title={title}
                    coverImageUrl={coverUrl}
                    categoryTag={categoryTag}
                    sourceName={sourceName}
                    readMinutes={wordStats.minutes}
                    accent={accent}
                    fontStyle={fontStyle}
                    viewportMode={viewportMode}
                  />

                  {/* Simulated Mobile Home Indicator Bar */}
                  {viewportMode === 'mobile' && (
                    <div className="h-5 bg-white dark:bg-slate-900 flex items-center justify-center pb-1">
                      <div className="w-32 h-1 bg-slate-300 dark:bg-slate-700 rounded-full" />
                    </div>
                  )}
                </div>
              </div>
            ) : (
              <VisualEditingCanvas
                document={doc}
                selectedBlockId={selectedBlockId}
                viewportMode={viewportMode}
                onSelectBlock={(id) => setSelectedBlockId(id)}
                onChangeDocument={updateDocumentWithHistory}
                onOpenMediaLibrary={(callback) => {
                  setMediaModalCallback(() => callback);
                }}
                accentColor={accent}
              />
            )}
          </div>

          {/* PANEL C: RIGHT SIDEBAR BLOCK INSPECTOR (Scrolls independently) */}
          {!isPreviewMode && showSidebars && (
            <BlockInspectorPanel
              document={doc}
              selectedBlockId={selectedBlockId}
              onSelectBlock={(id) => setSelectedBlockId(id)}
              onChangeDocument={updateDocumentWithHistory}
              onOpenMediaLibrary={(callback) => {
                setMediaModalCallback(() => callback);
              }}
              wordCount={wordStats.words}
              readMinutes={wordStats.minutes}
            />
          )}
        </div>
      </div>
      )}

      {/* ======================================================== */}
      {/* 3. MODAL MEDIA PICKER DIALOG (S3 / R2 / LOCAL STORAGE)   */}
      {/* ======================================================== */}
      {mediaModalCallback && (
        <div
          ref={mediaDialogRef}
          role="dialog"
          aria-modal="true"
          aria-labelledby={mediaTitleId}
          tabIndex={-1}
          className="fixed inset-0 z-50 bg-black/60 backdrop-blur-xs flex items-center justify-center p-4 animate-in fade-in"
          onMouseDown={(e) => {
            if (e.target === e.currentTarget) setMediaModalCallback(null);
          }}
        >
          <div className="glass-surface-overlay w-full max-w-4xl h-[650px] rounded-3xl border border-slate-200 dark:border-white/10 overflow-hidden flex flex-col">
            <div className="flex items-center justify-between p-4 border-b border-slate-200 dark:border-white/10">
              <div className="flex items-center gap-2">
                <IconFolderOpen className="w-5 h-5 text-orange-500" />
                <h3 id={mediaTitleId} className="font-bold text-base text-slate-900 dark:text-white">
                  Cloud Media Library
                </h3>
              </div>
              <button
                type="button"
                aria-label="Close media library dialog"
                onClick={() => setMediaModalCallback(null)}
                className="p-1 rounded-lg hover:bg-slate-100 dark:hover:bg-white/10 text-slate-500"
              >
                <IconX className="w-5 h-5" />
              </button>
            </div>
            <div className="flex-1 overflow-y-auto">
              <MediaLibraryPicker
                onSelectUrl={(url) => {
                  mediaModalCallback(url);
                  setMediaModalCallback(null);
                  onToast('Media asset selected');
                }}
              />
            </div>
          </div>
        </div>
      )}

      {/* ======================================================== */}
      {/* 4. COMMUNITY & EDITORIAL FEED MODERATION TABLE           */}
      {/* ======================================================== */}
      {activeStudioView === 'feed' && (
      <div className="space-y-4">
      {canModerate && (
        <div className="rounded-2xl border border-slate-200 dark:border-white/10 bg-white dark:bg-[#141b29] p-5 space-y-4 shadow-sm">
          <div className="flex flex-col sm:flex-row sm:items-center justify-between gap-3">
            <div className="flex items-start gap-2.5">
              <div className="p-2 rounded-xl bg-amber-500/10 text-amber-600 dark:text-amber-400 shrink-0">
                <IconSliders className="h-4 w-4" />
              </div>
              <div>
                <h3 className="text-sm font-bold text-slate-900 dark:text-white">
                  Post Review &amp; Blocked Text Rules
                </h3>
                <p className="text-[11px] text-slate-500 dark:text-slate-400 mt-0.5">
                  Toggle pre-publish approval for user social posts and block posts or comments containing restricted words.
                </p>
              </div>
            </div>

            <div className="flex items-center gap-2 shrink-0">
              <button
                type="button"
                role="switch"
                aria-checked={reviewRequiredDraft}
                onClick={() => {
                  const next = !reviewRequiredDraft;
                  setReviewRequiredDraft(next);
                  setPolicyDirty(true);
                }}
                className={`inline-flex items-center gap-2 rounded-xl px-3 py-1.5 text-xs font-semibold border transition cursor-pointer ${
                  reviewRequiredDraft
                    ? 'bg-amber-500/15 text-amber-600 dark:text-amber-400 border-amber-500/35'
                    : 'bg-emerald-500/10 text-emerald-600 dark:text-emerald-400 border-emerald-500/30'
                }`}
              >
                <span
                  className={`h-2 w-2 rounded-full ${
                    reviewRequiredDraft ? 'bg-amber-500' : 'bg-emerald-500'
                  }`}
                />
                <span>
                  {reviewRequiredDraft ? 'Review Required: ON' : 'Review Required: OFF'}
                </span>
              </button>

              <button
                type="button"
                disabled={savePolicyMut.isPending}
                onClick={() =>
                  savePolicyMut.mutate({
                    social_post_review_required: reviewRequiredDraft,
                    blocked_post_terms: blockedTermsDraft,
                  })
                }
                className="inline-flex items-center gap-1.5 rounded-xl bg-orange-600 hover:bg-orange-500 disabled:opacity-50 text-white px-3 py-1.5 text-xs font-semibold shadow-xs transition cursor-pointer"
              >
                <IconSave className="h-3.5 w-3.5" />
                <span>{savePolicyMut.isPending ? 'Saving...' : policyDirty ? 'Save Policy*' : 'Save Policy'}</span>
              </button>
            </div>
          </div>

          <div className="pt-2 border-t border-slate-100 dark:border-white/5 space-y-2.5">
            <div className="flex flex-col sm:flex-row gap-2">
              <input
                type="text"
                aria-label="Blocked words or phrases"
                value={newBlockedTerm}
                onChange={(e) => setNewBlockedTerm(e.target.value)}
                onKeyDown={(e) => {
                  if (e.key === 'Enter') {
                    e.preventDefault();
                    handleAddBlockedTerm();
                  }
                }}
                placeholder="Add blocked words or phrases (comma-separated)..."
                className="flex-1 rounded-xl border border-slate-200 dark:border-white/10 bg-slate-50 dark:bg-slate-900 px-3 py-2 text-xs text-slate-900 dark:text-slate-100 focus:outline-none focus:ring-2 focus:ring-orange-500/40"
              />
              <button
                type="button"
                onClick={handleAddBlockedTerm}
                className="inline-flex items-center justify-center gap-1.5 rounded-xl border border-slate-200 dark:border-white/15 bg-slate-100 dark:bg-white/5 hover:bg-slate-200 dark:hover:bg-white/10 px-3 py-2 text-xs font-semibold text-slate-800 dark:text-slate-200 transition cursor-pointer"
              >
                <IconPlus className="h-3.5 w-3.5" />
                <span>Add Term</span>
              </button>
              {blockedTermsDraft.length > 0 && (
                <button
                  type="button"
                  onClick={() => {
                    setBlockedTermsDraft([]);
                    setPolicyDirty(true);
                  }}
                  className="inline-flex items-center justify-center gap-1 rounded-xl border border-rose-500/25 bg-rose-500/10 hover:bg-rose-500/20 px-3 py-2 text-xs font-semibold text-rose-600 dark:text-rose-400 transition cursor-pointer"
                >
                  <IconTrash className="h-3.5 w-3.5" />
                  <span>Clear All</span>
                </button>
              )}
            </div>

            {blockedTermsDraft.length === 0 ? (
              <p className="text-[11px] text-slate-400">
                No blocked words configured. Any terms added here are rejected automatically on posts and comments.
              </p>
            ) : (
              <div className="flex flex-wrap gap-1.5">
                {blockedTermsDraft.map((term) => (
                  <span
                    key={term}
                    className="inline-flex items-center gap-1.5 rounded-full bg-rose-500/10 border border-rose-500/25 px-2.5 py-1 text-[11px] font-medium text-rose-700 dark:text-rose-300"
                  >
                    <span>{term}</span>
                    <button
                      type="button"
                      onClick={() => {
                        setBlockedTermsDraft((prev) => prev.filter((t) => t !== term));
                        setPolicyDirty(true);
                      }}
                      className="hover:text-rose-500 transition cursor-pointer"
                      aria-label={`Remove ${term}`}
                    >
                      <IconX className="h-3 w-3" />
                    </button>
                  </span>
                ))}
              </div>
            )}
          </div>
        </div>
      )}

      <div className="rounded-2xl border border-slate-200 dark:border-white/10 bg-white dark:bg-[#141b29] p-5 space-y-4 shadow-sm">
        <div className="flex flex-col sm:flex-row sm:items-center justify-between gap-3">
          <div className="flex items-center gap-2">
            <IconNewspaper className="h-5 w-5 text-orange-500" />
            <h3 className="text-base font-bold text-slate-900 dark:text-white">
              Published &amp; Pending Post Feed
            </h3>
          </div>
          <div className="flex items-center gap-2">
            {canPublish && (
              <button
                type="button"
                onClick={() => {
                  resetEditor();
                  setActiveStudioView('composer');
                }}
                className="inline-flex items-center gap-1.5 px-3 py-1.5 rounded-xl bg-orange-600 hover:bg-orange-500 text-white font-semibold text-xs shadow-xs transition"
              >
                <IconPlus className="w-3.5 h-3.5" />
                <span>Create New Post</span>
              </button>
            )}
            <div className="inline-flex rounded-xl border border-slate-200 dark:border-white/10 p-0.5 text-xs bg-slate-50 dark:bg-slate-900">
              {(['news', 'social'] as const).map((t) => (
                <button
                  key={t}
                  onClick={() => {
                    setFilterType(t);
                    setSelectedPostIds(new Set());
                  }}
                  className={`rounded-lg px-3 py-1.5 capitalize font-semibold transition ${
                    filterType === t ? 'bg-orange-600 text-white shadow-xs' : 'text-slate-500'
                  }`}
                >
                  {t}
                </button>
              ))}
            </div>
          </div>
        </div>

        {/* Verification Status Filter Tabs */}
        <div className="flex items-center gap-1 overflow-x-auto text-xs pb-1 border-b border-slate-100 dark:border-white/5">
          {[
            { id: 'all', label: 'All Statuses' },
            { id: 'published', label: 'Published' },
            { id: 'pending_review', label: 'Pending Verification' },
            { id: 'draft', label: 'Drafts' },
            { id: 'rejected', label: 'Rejected' },
          ].map((s) => (
            <button
              key={s.id}
              onClick={() => {
                setStatusFilter(s.id as any);
                setSelectedPostIds(new Set());
              }}
              className={`rounded-lg px-3 py-1.5 whitespace-nowrap font-medium transition ${
                statusFilter === s.id
                  ? s.id === 'pending_review'
                    ? 'bg-amber-500/20 text-amber-600 dark:text-amber-400 border border-amber-500/40 font-bold'
                    : 'bg-orange-500/15 text-orange-600 dark:text-orange-400 border border-orange-500/30 font-bold'
                  : 'text-slate-500 hover:text-slate-900 dark:hover:text-slate-200'
              }`}
            >
              {s.label}
            </button>
          ))}
        </div>

        {pagePostIds.length > 0 && (
          <div className="flex items-center justify-between text-xs text-slate-500">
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
                className="h-3.5 w-3.5 rounded accent-orange-600 cursor-pointer"
              />
              Select all shown ({pagePostIds.length})
            </label>
            {localStorage.getItem(DRAFT_STORAGE_KEY) && !editingId && (
              <button
                type="button"
                onClick={resetEditor}
                className="inline-flex items-center gap-1 text-xs text-slate-400 hover:text-rose-500"
              >
                <IconFileText className="h-3.5 w-3.5" /> Clear local draft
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
            description={`No ${filterType} posts found for filter "${statusFilter}". Use the visual block composer above to author one.`}
            compact
          />
        ) : (
          <div className="divide-y divide-slate-100 dark:divide-white/5 max-h-96 overflow-y-auto">
            {postsQuery.data?.items.map((p) => (
              <div key={p.id} className="py-3 flex items-start justify-between gap-3 text-xs">
                <div className="flex items-start gap-2.5 min-w-0">
                  <input
                    type="checkbox"
                    aria-label={`Select post ${p.title || `#${p.id}`}`}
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
                    <div className="font-semibold truncate flex items-center gap-1.5 text-slate-900 dark:text-slate-100">
                      {p.is_pinned && <IconPin className="h-3 w-3 text-amber-500 shrink-0" />}
                      <span className="truncate">{p.title || '(Untitled Social Post)'}</span>
                      <span
                        className={`shrink-0 rounded px-1.5 py-0.2 text-[9px] font-mono font-bold uppercase border ${
                          p.status === 'published'
                            ? 'bg-emerald-500/10 text-emerald-600 dark:text-emerald-400 border-emerald-500/20'
                            : p.status === 'pending_review'
                            ? 'bg-amber-500/15 text-amber-600 dark:text-amber-400 border-amber-500/30'
                            : p.status === 'rejected'
                            ? 'bg-rose-500/10 text-rose-500 border-rose-500/20'
                            : 'bg-slate-500/10 text-slate-400 border-slate-500/20'
                        }`}
                      >
                        {p.status === 'pending_review' ? 'Needs Review' : p.status}
                      </span>
                    </div>
                    <div className="text-[11px] text-slate-400 mt-0.5">
                      by {p.author.username} · {p.likes_count} likes · {p.comments_count} comments
                      {p.reviewer_username && (
                        <span className="ml-1 text-slate-500">
                          (reviewed by @{p.reviewer_username})
                        </span>
                      )}
                    </div>
                  </div>
                </div>

                <div className="flex items-center gap-1 shrink-0">
                  {p.status === 'pending_review' && canModerate && (
                    <>
                      <button
                        onClick={() => reviewMut.mutate({ postId: p.id, action: 'approve' })}
                        disabled={reviewMut.isPending}
                        className="rounded-lg bg-emerald-600 hover:bg-emerald-500 text-white px-2.5 py-1 text-[11px] font-semibold transition shadow-xs"
                        title="Approve & Publish Post"
                      >
                        Approve
                      </button>
                      <button
                        onClick={() =>
                          reviewMut.mutate({
                            postId: p.id,
                            action: 'reject',
                            reviewNotes: 'Content guidelines require revision.',
                          })
                        }
                        disabled={reviewMut.isPending}
                        className="rounded-lg bg-rose-600/15 hover:bg-rose-600/25 text-rose-600 dark:text-rose-400 border border-rose-500/30 px-2.5 py-1 text-[11px] font-semibold transition"
                        title="Reject Post"
                      >
                        Reject
                      </button>
                    </>
                  )}
                  <button
                    type="button"
                    onClick={() => loadIntoEditor(p)}
                    className="p-1.5 rounded-lg hover:bg-orange-500/10 text-orange-500 transition"
                    title="Load into Visual Editor"
                    aria-label={`Load post ${p.title || `#${p.id}`} into editor`}
                  >
                    <IconEditMinimal className="h-4 w-4" />
                  </button>
                  <button
                    type="button"
                    onClick={async () => {
                      const ok = await confirm({
                        title: 'Delete Post?',
                        message: `Permanently delete post "${p.title || `#${p.id}`}"? This cannot be undone.`,
                        confirmLabel: 'Delete Post',
                        variant: 'danger',
                      });
                      if (ok) deleteMut.mutate(p.id);
                    }}
                    className="p-1.5 rounded-lg hover:bg-rose-500/10 text-rose-500 transition"
                    title="Delete Post"
                    aria-label="Delete Post"
                  >
                    <IconTrash className="h-4 w-4" />
                  </button>
                </div>
              </div>
            ))}
          </div>
        )}
      </div>
      </div>
      )}
      {activeStudioView === 'ops' && canModerate && (
        <CommunityModerationConsole
          canWriteFlags={canWriteFlags}
          canDeleteTierLists={canDeleteTierLists}
          onToast={onToast}
        />
      )}
    </div>
  );
};
