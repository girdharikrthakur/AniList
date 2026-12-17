import React, { useEffect, useMemo, useState } from 'react';
import { adminApi, resolveMediaUrl } from '../../lib/api';
import type {
  AdminAnimeRow,
  GoblinListCategory,
  GoblinListEntryItem,
  GoblinListSectionItem,
  GoblinListTabItem,
  GoblinSectionLayoutStyle,
} from '../../types/admin';
import { extractErrorMessage } from '../../lib/errorUtils';
import { CustomSelect } from '../CustomDropdown';
import { useConfirm } from '../ConfirmModal';
import { AppButton } from '../ui/AppButton';
import { GoblinIconPicker } from './GoblinIconPicker';
import { renderGoblinTabIcon } from './GoblinIcons';
import {
  IconArrowDown,
  IconArrowUp,
  IconEditMinimal,
  IconGoblinCrest,
  IconGripVertical,
  IconLayers,
  IconLayoutGrid,
  IconList,
  IconPlus,
  IconRefresh,
  IconSave,
  IconSearchMinimal,
  IconTrash,
  IconX,
} from '../MinimalistIcons';

export interface GoblinListBuilderProps {
  tabs: GoblinListTabItem[];
  listEntries: GoblinListEntryItem[];
  canDelete: boolean;
  onInspectAnime: (animeId: number) => void;
  onToast: (msg: string, tone?: 'ok' | 'err') => void;
  onCreateTab: (payload: Record<string, unknown>) => Promise<GoblinListTabItem>;
  onUpdateTab: (id: number, payload: Partial<GoblinListTabItem>) => Promise<unknown>;
  onDeleteTab: (id: number) => Promise<void>;
  onReorderTabs: (ids: number[]) => Promise<void>;
  onCreateSection: (payload: Record<string, unknown>) => Promise<GoblinListSectionItem>;
  onUpdateSection: (id: number, payload: Partial<GoblinListSectionItem>) => Promise<unknown>;
  onDeleteSection: (id: number) => Promise<void>;
  onReorderSections: (ids: number[]) => Promise<void>;
  onCreateEntry: (payload: Record<string, unknown>) => Promise<unknown>;
  onUpdateEntry: (id: number, payload: Partial<GoblinListEntryItem>) => Promise<unknown>;
  onDeleteEntry: (id: number) => Promise<void>;
  onReorderEntries: (ids: number[]) => Promise<void>;
  onAutoCurate: (payload: { section_id?: number | null; week_label?: string; limit?: number }) => Promise<unknown>;
}

const LAYOUT_STYLE_OPTIONS: Array<{ value: GoblinSectionLayoutStyle; label: string }> = [
  { value: 'grid', label: 'Multi-Card Grid' },
  { value: 'rail', label: 'Horizontal Scroll Rail' },
  { value: 'ranked', label: 'Numbered Ranked List' },
];

const CATEGORY_OPTIONS: Array<{ value: GoblinListCategory; label: string }> = [
  { value: 'weekly_pick', label: 'Weekly Pick' },
  { value: 'hidden_gem', label: 'Hidden Gem' },
  { value: 'binge_trap', label: 'Binge Trap' },
  { value: 'chaos_pick', label: 'Chaos Pick' },
  { value: 'zero_filler', label: 'Zero Filler' },
];

function renderLayoutIcon(style: string, className = 'w-3.5 h-3.5') {
  if (style === 'rail') return <IconLayers className={className} />;
  if (style === 'ranked') return <IconList className={className} />;
  return <IconLayoutGrid className={className} />;
}

function slugifyTab(input: string): string {
  const cleaned = input
    .toLowerCase()
    .trim()
    .replace(/[^a-z0-9]+/g, '-')
    .replace(/^-+|-+$/g, '')
    .slice(0, 56);
  return cleaned || 'goblin-tab';
}

export const GoblinListBuilder: React.FC<GoblinListBuilderProps> = ({
  tabs,
  listEntries,
  canDelete,
  onInspectAnime,
  onToast,
  onCreateTab,
  onUpdateTab,
  onDeleteTab,
  onReorderTabs,
  onCreateSection,
  onUpdateSection,
  onDeleteSection,
  onReorderSections,
  onCreateEntry,
  onUpdateEntry,
  onDeleteEntry,
  onReorderEntries,
  onAutoCurate,
}) => {
  const confirm = useConfirm();

  const sortedTabs = useMemo(
    () => [...tabs].sort((a, b) => a.sort_order - b.sort_order || a.id - b.id),
    [tabs]
  );

  const [selectedTabId, setSelectedTabId] = useState<number | null>(() => sortedTabs[0]?.id ?? null);

  useEffect(() => {
    if (sortedTabs.length === 0) {
      setSelectedTabId(null);
      return;
    }
    if (!sortedTabs.some((t) => t.id === selectedTabId)) {
      setSelectedTabId(sortedTabs[0].id);
    }
  }, [sortedTabs, selectedTabId]);

  const activeTab = useMemo(
    () => sortedTabs.find((t) => t.id === selectedTabId) ?? sortedTabs[0] ?? null,
    [sortedTabs, selectedTabId]
  );

  const activeSections = useMemo(
    () =>
      activeTab
        ? [...activeTab.sections].sort((a, b) => a.sort_order - b.sort_order || a.id - b.id)
        : [],
    [activeTab]
  );

  // Per-tab Hero editor state
  const [heroEnabled, setHeroEnabled] = useState(true);
  const [heroBadge, setHeroBadge] = useState('');
  const [heroTitle, setHeroTitle] = useState('');
  const [heroSubtitle, setHeroSubtitle] = useState('');
  const [heroBannerUrl, setHeroBannerUrl] = useState('');
  const [heroCtaLabel, setHeroCtaLabel] = useState('');
  const [heroAnimeId, setHeroAnimeId] = useState<number | null>(null);
  const [heroAnimeTitle, setHeroAnimeTitle] = useState<string | null>(null);
  const [heroSearchQuery, setHeroSearchQuery] = useState('');
  const [heroSearchResults, setHeroSearchResults] = useState<AdminAnimeRow[]>([]);
  const [savingHero, setSavingHero] = useState(false);

  useEffect(() => {
    if (!activeTab) return;
    setHeroEnabled(Boolean(activeTab.hero_enabled));
    setHeroBadge(activeTab.hero_badge ?? '');
    setHeroTitle(activeTab.hero_title ?? '');
    setHeroSubtitle(activeTab.hero_subtitle ?? '');
    setHeroBannerUrl(activeTab.hero_banner_url ?? '');
    setHeroCtaLabel(activeTab.hero_cta_label ?? '');
    setHeroAnimeId(activeTab.hero_anime_id ?? null);
    setHeroAnimeTitle(activeTab.hero_anime_title ?? null);
    setHeroSearchResults([]);
  }, [activeTab]);

  const runHeroAnimeSearch = async (query: string) => {
    setHeroSearchQuery(query);
    if (query.trim().length < 2) {
      setHeroSearchResults([]);
      return;
    }
    try {
      const res = await adminApi.listAnime({ q: query.trim(), per_page: 6 });
      setHeroSearchResults(res.items || []);
    } catch {
      setHeroSearchResults([]);
    }
  };

  const handleSaveHero = async () => {
    if (!activeTab) return;
    setSavingHero(true);
    try {
      await onUpdateTab(activeTab.id, {
        hero_enabled: heroEnabled,
        hero_badge: heroBadge.trim() || null,
        hero_title: heroTitle.trim() || null,
        hero_subtitle: heroSubtitle.trim() || null,
        hero_banner_url: heroBannerUrl.trim() || null,
        hero_cta_label: heroCtaLabel.trim() || null,
        hero_anime_id: heroAnimeId,
      });
    } catch (err) {
      onToast(extractErrorMessage(err, 'Failed to save hero spotlight settings'), 'err');
    } finally {
      setSavingHero(false);
    }
  };

  // Tab Create / Edit Modal
  const [tabModal, setTabModal] = useState<{
    mode: 'create' | 'edit';
    tabId?: number;
    title: string;
    slug: string;
    icon_key: string;
    is_active: boolean;
  } | null>(null);
  const [tabSlugEdited, setTabSlugEdited] = useState(false);

  const openCreateTabModal = () => {
    setTabSlugEdited(false);
    setTabModal({
      mode: 'create',
      title: '',
      slug: '',
      icon_key: 'goblin',
      is_active: true,
    });
  };

  const openEditTabModal = (t: GoblinListTabItem) => {
    setTabSlugEdited(true);
    setTabModal({
      mode: 'edit',
      tabId: t.id,
      title: t.title,
      slug: t.slug,
      icon_key: t.icon_key || 'crest',
      is_active: t.is_active,
    });
  };

  const handleSubmitTabModal = async () => {
    if (!tabModal) return;
    if (tabModal.title.trim().length < 2) {
      onToast('Tab title must be at least 2 characters', 'err');
      return;
    }
    try {
      if (tabModal.mode === 'create') {
        const slug = (tabModal.slug.trim() || slugifyTab(tabModal.title)).toLowerCase();
        const created = await onCreateTab({
          slug,
          title: tabModal.title.trim(),
          icon_key: tabModal.icon_key,
          sort_order: sortedTabs.length + 1,
          is_active: tabModal.is_active,
          hero_enabled: true,
        });
        if (created && created.id) {
          setSelectedTabId(created.id);
        }
      } else if (tabModal.tabId) {
        await onUpdateTab(tabModal.tabId, {
          title: tabModal.title.trim(),
          icon_key: tabModal.icon_key,
          is_active: tabModal.is_active,
        });
      }
      setTabModal(null);
    } catch (err) {
      onToast(extractErrorMessage(err, 'Failed to save tab'), 'err');
    }
  };

  // Section Create / Edit Modal
  const [sectionModal, setSectionModal] = useState<{
    mode: 'create' | 'edit';
    sectionId?: number;
    tab_id: number;
    title: string;
    subtitle: string;
    layout_style: string;
    is_active: boolean;
  } | null>(null);

  const openCreateSectionModal = () => {
    if (!activeTab) return;
    setSectionModal({
      mode: 'create',
      tab_id: activeTab.id,
      title: '',
      subtitle: '',
      layout_style: 'grid',
      is_active: true,
    });
  };

  const openEditSectionModal = (sec: GoblinListSectionItem) => {
    setSectionModal({
      mode: 'edit',
      sectionId: sec.id,
      tab_id: sec.tab_id,
      title: sec.title,
      subtitle: sec.subtitle ?? '',
      layout_style: sec.layout_style || 'grid',
      is_active: sec.is_active,
    });
  };

  const handleSubmitSectionModal = async () => {
    if (!sectionModal) return;
    if (sectionModal.title.trim().length < 2) {
      onToast('Section title must be at least 2 characters', 'err');
      return;
    }
    try {
      if (sectionModal.mode === 'create') {
        await onCreateSection({
          tab_id: sectionModal.tab_id,
          title: sectionModal.title.trim(),
          subtitle: sectionModal.subtitle.trim() || null,
          layout_style: sectionModal.layout_style,
          sort_order: activeSections.length + 1,
          is_active: sectionModal.is_active,
        });
      } else if (sectionModal.sectionId) {
        await onUpdateSection(sectionModal.sectionId, {
          title: sectionModal.title.trim(),
          subtitle: sectionModal.subtitle.trim() || null,
          layout_style: sectionModal.layout_style,
          is_active: sectionModal.is_active,
        });
      }
      setSectionModal(null);
    } catch (err) {
      onToast(extractErrorMessage(err, 'Failed to save section'), 'err');
    }
  };

  // Entry Add / Edit Modal
  const [entryModal, setEntryModal] = useState<{
    mode: 'create' | 'edit';
    entryId?: number;
    section_id: number | null;
    anime_id: number | null;
    anime_title: string;
    week_label: string;
    category: string;
    priority: number;
    chaos_score: number;
    binge_minutes_estimate: string;
    custom_badge: string;
    goblin_verdict: string;
    is_hero: boolean;
    is_active: boolean;
  } | null>(null);
  const [entryAnimeQuery, setEntryAnimeQuery] = useState('');
  const [entryAnimeResults, setEntryAnimeResults] = useState<AdminAnimeRow[]>([]);
  const [defaultWeekLabel, setDefaultWeekLabel] = useState('Week 14 Drop');

  const openCreateEntryModal = (sectionId: number | null) => {
    setEntryAnimeQuery('');
    setEntryAnimeResults([]);
    setEntryModal({
      mode: 'create',
      section_id: sectionId,
      anime_id: null,
      anime_title: '',
      week_label: defaultWeekLabel,
      category: 'weekly_pick',
      priority: 10,
      chaos_score: 88,
      binge_minutes_estimate: '',
      custom_badge: '',
      goblin_verdict: '',
      is_hero: false,
      is_active: true,
    });
  };

  const openEditEntryModal = (entry: GoblinListEntryItem) => {
    setEntryAnimeQuery('');
    setEntryAnimeResults([]);
    setEntryModal({
      mode: 'edit',
      entryId: entry.id,
      section_id: entry.section_id ?? null,
      anime_id: entry.anime_id,
      anime_title: entry.anime_title_english || entry.anime_title,
      week_label: entry.week_label,
      category: entry.category,
      priority: entry.priority,
      chaos_score: entry.chaos_score,
      binge_minutes_estimate:
        entry.binge_minutes_estimate != null ? String(entry.binge_minutes_estimate) : '',
      custom_badge: entry.custom_badge ?? '',
      goblin_verdict: entry.goblin_verdict,
      is_hero: entry.is_hero,
      is_active: entry.is_active,
    });
  };

  const searchAnimeForEntry = async (q: string) => {
    setEntryAnimeQuery(q);
    if (q.trim().length < 2) {
      setEntryAnimeResults([]);
      return;
    }
    try {
      const res = await adminApi.listAnime({ q: q.trim(), per_page: 8 });
      setEntryAnimeResults(res.items || []);
    } catch {
      setEntryAnimeResults([]);
    }
  };

  const handleSubmitEntryModal = async () => {
    if (!entryModal) return;
    if (entryModal.mode === 'create' && !entryModal.anime_id) {
      onToast('Search and select an anime from the catalog first', 'err');
      return;
    }
    if (entryModal.goblin_verdict.trim().length < 4) {
      onToast('Enter a Goblin verdict note (at least 4 characters)', 'err');
      return;
    }
    const bingeMinutes =
      entryModal.binge_minutes_estimate.trim() !== ''
        ? Math.max(5, Math.min(50000, Number(entryModal.binge_minutes_estimate) || 24))
        : null;

    try {
      if (entryModal.mode === 'create') {
        await onCreateEntry({
          section_id: entryModal.section_id,
          anime_id: entryModal.anime_id,
          week_label: entryModal.week_label.trim() || 'Week 14 Drop',
          category: entryModal.category,
          priority: Math.max(1, Math.min(100, Number(entryModal.priority) || 10)),
          chaos_score: Math.max(1, Math.min(100, Number(entryModal.chaos_score) || 85)),
          binge_minutes_estimate: bingeMinutes,
          custom_badge: entryModal.custom_badge.trim() || null,
          goblin_verdict: entryModal.goblin_verdict.trim(),
          is_hero: entryModal.is_hero,
          is_active: entryModal.is_active,
        });
      } else if (entryModal.entryId) {
        await onUpdateEntry(entryModal.entryId, {
          section_id: entryModal.section_id,
          week_label: entryModal.week_label.trim(),
          category: entryModal.category,
          priority: Math.max(1, Math.min(100, Number(entryModal.priority) || 10)),
          chaos_score: Math.max(1, Math.min(100, Number(entryModal.chaos_score) || 85)),
          binge_minutes_estimate: bingeMinutes,
          custom_badge: entryModal.custom_badge.trim() || null,
          goblin_verdict: entryModal.goblin_verdict.trim(),
          is_hero: entryModal.is_hero,
          is_active: entryModal.is_active,
        });
      }
      setEntryModal(null);
    } catch (err) {
      onToast(extractErrorMessage(err, 'Failed to save list entry'), 'err');
    }
  };

  // Drag & Drop handlers for Entries across sections or within a section
  const [draggingEntry, setDraggingEntry] = useState<{ entryId: number; fromSectionId: number | null } | null>(null);
  const [dropSectionId, setDropSectionId] = useState<number | null>(null);

  const handleMoveEntryInSection = async (
    items: GoblinListEntryItem[],
    index: number,
    delta: -1 | 1
  ) => {
    const targetIdx = index + delta;
    if (targetIdx < 0 || targetIdx >= items.length) return;
    const copy = [...items];
    [copy[index], copy[targetIdx]] = [copy[targetIdx], copy[index]];
    await onReorderEntries(copy.map((e) => e.id));
  };

  const handleDropEntryOnSection = async (targetSectionId: number) => {
    setDropSectionId(null);
    if (!draggingEntry) return;
    const { entryId, fromSectionId } = draggingEntry;
    setDraggingEntry(null);
    if (fromSectionId === targetSectionId) return;
    await onUpdateEntry(entryId, { section_id: targetSectionId });
  };

  const handleDropEntryOnEntry = async (
    targetSection: GoblinListSectionItem,
    targetEntryId: number
  ) => {
    setDropSectionId(null);
    if (!draggingEntry) return;
    const { entryId, fromSectionId } = draggingEntry;
    setDraggingEntry(null);
    if (entryId === targetEntryId) return;
    if (fromSectionId !== targetSection.id) {
      await onUpdateEntry(entryId, { section_id: targetSection.id });
      return;
    }
    const orderedIds = targetSection.items.map((e) => e.id).filter((id) => id !== entryId);
    const targetPos = orderedIds.indexOf(targetEntryId);
    if (targetPos < 0) {
      orderedIds.push(entryId);
    } else {
      orderedIds.splice(targetPos, 0, entryId);
    }
    await onReorderEntries(orderedIds);
  };

  const allSectionOptions = useMemo(() => {
    const opts: Array<{ value: string; label: string }> = [];
    for (const tab of sortedTabs) {
      for (const sec of tab.sections) {
        opts.push({ value: String(sec.id), label: `${tab.title} -> ${sec.title}` });
      }
    }
    return opts;
  }, [sortedTabs]);

  const unassignedEntries = useMemo(() => {
    const validSectionIds = new Set<number>();
    for (const tab of sortedTabs) {
      for (const sec of tab.sections) {
        validSectionIds.add(sec.id);
      }
    }
    return listEntries.filter((e) => e.section_id == null || !validSectionIds.has(e.section_id));
  }, [listEntries, sortedTabs]);

  const handleMoveTab = async (index: number, delta: -1 | 1) => {
    const targetIdx = index + delta;
    if (targetIdx < 0 || targetIdx >= sortedTabs.length) return;
    const copy = [...sortedTabs];
    [copy[index], copy[targetIdx]] = [copy[targetIdx], copy[index]];
    await onReorderTabs(copy.map((t) => t.id));
  };

  const handleMoveSection = async (index: number, delta: -1 | 1) => {
    const targetIdx = index + delta;
    if (targetIdx < 0 || targetIdx >= activeSections.length) return;
    const copy = [...activeSections];
    [copy[index], copy[targetIdx]] = [copy[targetIdx], copy[index]];
    await onReorderSections(copy.map((s) => s.id));
  };

  return (
    <div className="space-y-6">
      {/* Dynamic Tabs Manager Strip */}
      <div className="rounded-xl border border-slate-200 dark:border-white/10 bg-white dark:bg-[#141b29] p-4 sm:p-5 space-y-4 shadow-xs">
        <div className="flex flex-wrap items-center justify-between gap-3">
          <div>
            <h2 className="text-sm font-bold text-slate-900 dark:text-slate-100 flex items-center gap-2">
              <IconGoblinCrest className="w-4 h-4 text-orange-500" />
              Goblin List Tabs, Per-Tab Heroes &amp; Sections
            </h2>
            <p className="text-xs text-slate-500 dark:text-slate-400">
              Add custom user-facing tabs, configure an independent hero banner per tab, and drag anime cards across ordered sections.
            </p>
          </div>
          <AppButton
            variant="primary"
            size="sm"
            leftIcon={<IconPlus className="w-3.5 h-3.5" />}
            onClick={openCreateTabModal}
          >
            New Tab
          </AppButton>
        </div>

        <div className="flex flex-wrap items-center gap-2">
          {sortedTabs.map((tab, idx) => {
            const isSelected = activeTab?.id === tab.id;
            return (
              <div
                key={tab.id}
                className={`inline-flex items-center gap-1 rounded-xl border p-1 transition-all ${
                  isSelected
                    ? 'border-orange-500/60 bg-orange-500/10 text-orange-700 dark:text-orange-300'
                    : 'border-slate-200 dark:border-white/10 bg-slate-50 dark:bg-white/[0.02] text-slate-700 dark:text-slate-300'
                }`}
              >
                <button
                  type="button"
                  onClick={() => setSelectedTabId(tab.id)}
                  className="inline-flex items-center gap-2 px-2.5 py-1.5 rounded-lg text-xs font-semibold cursor-pointer"
                >
                  {renderGoblinTabIcon(tab.icon_key, 'w-3.5 h-3.5', 16)}
                  <span>{tab.title}</span>
                  <span className="text-[10px] font-mono opacity-75">
                    ({tab.sections.length})
                  </span>
                  {!tab.is_active && (
                    <span className="px-1.5 py-0.5 rounded bg-slate-200 dark:bg-white/10 text-[9px] font-bold uppercase text-slate-500">
                      Hidden
                    </span>
                  )}
                </button>
                <button
                  type="button"
                  disabled={idx === 0}
                  onClick={() => void handleMoveTab(idx, -1)}
                  title="Move tab earlier"
                  className="p-1 rounded text-slate-400 hover:text-slate-700 dark:hover:text-slate-200 disabled:opacity-25"
                >
                  <IconArrowUp className="w-3 h-3" />
                </button>
                <button
                  type="button"
                  disabled={idx === sortedTabs.length - 1}
                  onClick={() => void handleMoveTab(idx, 1)}
                  title="Move tab later"
                  className="p-1 rounded text-slate-400 hover:text-slate-700 dark:hover:text-slate-200 disabled:opacity-25"
                >
                  <IconArrowDown className="w-3 h-3" />
                </button>
                <button
                  type="button"
                  onClick={() => openEditTabModal(tab)}
                  title="Rename or configure tab"
                  className="p-1 rounded text-slate-400 hover:text-orange-500"
                >
                  <IconEditMinimal className="w-3 h-3" />
                </button>
                {canDelete && (
                  <button
                    type="button"
                    onClick={async () => {
                      const ok = await confirm({
                        title: `Delete "${tab.title}" Tab?`,
                        message:
                          'Sections inside this tab will be removed and their anime entries moved to Unassigned.',
                        confirmLabel: 'Delete Tab',
                        variant: 'danger',
                      });
                      if (ok) await onDeleteTab(tab.id);
                    }}
                    title="Delete tab"
                    className="p-1 rounded text-slate-400 hover:text-rose-500"
                  >
                    <IconTrash className="w-3 h-3" />
                  </button>
                )}
              </div>
            );
          })}
          {sortedTabs.length === 0 && (
            <div className="text-xs text-slate-500">
              No tabs yet. Create your first Goblin List tab to organize sections and hero banners.
            </div>
          )}
        </div>
      </div>

      {/* Selected Tab Workspace */}
      {activeTab && (
        <div className="space-y-6">
          {/* Per-Tab Hero Banner Configurator */}
          <div className="rounded-xl border border-slate-200 dark:border-white/10 bg-white dark:bg-[#141b29] p-4 sm:p-5 space-y-4 shadow-xs">
            <div className="flex flex-wrap items-center justify-between gap-3 pb-3 border-b border-slate-200 dark:border-white/10">
              <div>
                <h3 className="text-sm font-bold text-slate-900 dark:text-slate-100">
                  Hero Spotlight for &ldquo;{activeTab.title}&rdquo;
                </h3>
                <p className="text-xs text-slate-500 dark:text-slate-400">
                  Each tab renders its own custom hero banner when active. Leave optional fields blank to auto-pull from the featured anime.
                </p>
              </div>
              <div className="flex items-center gap-3">
                <label className="inline-flex items-center gap-2 text-xs font-semibold text-slate-700 dark:text-slate-200 cursor-pointer">
                  <input
                    type="checkbox"
                    checked={heroEnabled}
                    onChange={(e) => setHeroEnabled(e.target.checked)}
                    className="rounded border-slate-300 text-orange-600 focus:ring-orange-500"
                  />
                  Hero Enabled
                </label>
                <AppButton
                  variant="primary"
                  size="sm"
                  isLoading={savingHero}
                  leftIcon={!savingHero ? <IconSave className="w-3.5 h-3.5" /> : undefined}
                  onClick={() => void handleSaveHero()}
                >
                  Save Hero
                </AppButton>
              </div>
            </div>

            {heroEnabled && (
              <div className="grid grid-cols-1 md:grid-cols-2 gap-4">
                <div>
                  <label htmlFor="goblin-hero-badge" className="block text-[11px] font-semibold uppercase tracking-wider text-slate-500 dark:text-slate-400 mb-1.5">
                    Hero Badge Text
                  </label>
                  <input
                    id="goblin-hero-badge"
                    value={heroBadge}
                    onChange={(e) => setHeroBadge(e.target.value)}
                    placeholder="CHIEF'S SPOTLIGHT"
                    className="w-full px-3 py-2 rounded-lg border border-slate-200 dark:border-white/10 bg-slate-50 dark:bg-[#0b101b] text-sm text-slate-900 dark:text-slate-100"
                  />
                </div>
                <div>
                  <label htmlFor="goblin-hero-title" className="block text-[11px] font-semibold uppercase tracking-wider text-slate-500 dark:text-slate-400 mb-1.5">
                    Hero Headline Override
                  </label>
                  <input
                    id="goblin-hero-title"
                    value={heroTitle}
                    onChange={(e) => setHeroTitle(e.target.value)}
                    placeholder="Optional headline (defaults to spotlight anime title)"
                    className="w-full px-3 py-2 rounded-lg border border-slate-200 dark:border-white/10 bg-slate-50 dark:bg-[#0b101b] text-sm text-slate-900 dark:text-slate-100"
                  />
                </div>
                <div>
                  <label htmlFor="goblin-hero-banner-url" className="block text-[11px] font-semibold uppercase tracking-wider text-slate-500 dark:text-slate-400 mb-1.5">
                    Custom Banner Image URL
                  </label>
                  <input
                    id="goblin-hero-banner-url"
                    value={heroBannerUrl}
                    onChange={(e) => setHeroBannerUrl(e.target.value)}
                    placeholder="https://... or /media/banners/..."
                    className="w-full px-3 py-2 rounded-lg border border-slate-200 dark:border-white/10 bg-slate-50 dark:bg-[#0b101b] text-sm text-slate-900 dark:text-slate-100"
                  />
                </div>
                <div>
                  <label htmlFor="goblin-hero-cta-label" className="block text-[11px] font-semibold uppercase tracking-wider text-slate-500 dark:text-slate-400 mb-1.5">
                    Action Button Label
                  </label>
                  <input
                    id="goblin-hero-cta-label"
                    value={heroCtaLabel}
                    onChange={(e) => setHeroCtaLabel(e.target.value)}
                    placeholder="Inspect Pick"
                    className="w-full px-3 py-2 rounded-lg border border-slate-200 dark:border-white/10 bg-slate-50 dark:bg-[#0b101b] text-sm text-slate-900 dark:text-slate-100"
                  />
                </div>
                <div>
                  <label htmlFor="goblin-hero-anime-search" className="block text-[11px] font-semibold uppercase tracking-wider text-slate-500 dark:text-slate-400 mb-1.5">
                    Featured Catalog Anime ({heroAnimeTitle ? heroAnimeTitle : 'None selected'})
                  </label>
                  <div className="flex gap-2">
                    <div className="relative flex-1">
                      <IconSearchMinimal className="w-3.5 h-3.5 text-slate-400 absolute left-3 top-2.5" />
                      <input
                        id="goblin-hero-anime-search"
                        value={heroSearchQuery}
                        onChange={(e) => void runHeroAnimeSearch(e.target.value)}
                        placeholder="Search catalog anime for hero..."
                        className="w-full pl-8 pr-3 py-2 rounded-lg border border-slate-200 dark:border-white/10 bg-slate-50 dark:bg-[#0b101b] text-xs text-slate-900 dark:text-slate-100"
                      />
                    </div>
                    {heroAnimeId && (
                      <AppButton
                        variant="subtle"
                        size="sm"
                        onClick={() => {
                          setHeroAnimeId(null);
                          setHeroAnimeTitle(null);
                        }}
                      >
                        Clear
                      </AppButton>
                    )}
                  </div>
                  {heroSearchResults.length > 0 && (
                    <div className="mt-1.5 rounded-lg border border-slate-200 dark:border-white/10 bg-white dark:bg-[#0b101b] max-h-40 overflow-y-auto divide-y divide-slate-100 dark:divide-white/5">
                      {heroSearchResults.map((a) => (
                        <button
                          key={a.id}
                          type="button"
                          onClick={() => {
                            setHeroAnimeId(a.id);
                            setHeroAnimeTitle(a.title_english || a.title_romaji);
                            setHeroSearchQuery('');
                            setHeroSearchResults([]);
                          }}
                          className="w-full px-3 py-2 text-left text-xs hover:bg-orange-500/10 flex items-center justify-between gap-2"
                        >
                          <span className="font-semibold truncate text-slate-900 dark:text-slate-100">
                            {a.title_english || a.title_romaji}
                          </span>
                          <span className="text-[10px] font-mono text-slate-400 shrink-0">
                            #{a.id}
                          </span>
                        </button>
                      ))}
                    </div>
                  )}
                </div>
                <div>
                  <label htmlFor="goblin-hero-subtitle" className="block text-[11px] font-semibold uppercase tracking-wider text-slate-500 dark:text-slate-400 mb-1.5">
                    Hero Subtitle / Pitch
                  </label>
                  <textarea
                    id="goblin-hero-subtitle"
                    rows={2}
                    value={heroSubtitle}
                    onChange={(e) => setHeroSubtitle(e.target.value)}
                    placeholder="Why visitors should start their watch queue on this tab..."
                    className="w-full px-3 py-2 rounded-lg border border-slate-200 dark:border-white/10 bg-slate-50 dark:bg-[#0b101b] text-xs text-slate-900 dark:text-slate-100"
                  />
                </div>
              </div>
            )}
          </div>

          {/* Sections Workspace Toolbar */}
          <div className="flex flex-wrap items-center justify-between gap-3">
            <div className="flex flex-wrap items-center gap-3">
              <h3 className="text-sm font-bold text-slate-900 dark:text-slate-100">
                Sections Inside &ldquo;{activeTab.title}&rdquo; ({activeSections.length})
              </h3>
              <input
                aria-label="Default drop label for new entries"
                value={defaultWeekLabel}
                onChange={(e) => setDefaultWeekLabel(e.target.value)}
                placeholder="Default drop label (e.g. Week 14 Drop)"
                className="px-3 py-1.5 rounded-lg border border-slate-200 dark:border-white/10 bg-white dark:bg-[#141b29] text-xs text-slate-900 dark:text-slate-100"
              />
            </div>
            <AppButton
              variant="primary"
              size="sm"
              leftIcon={<IconPlus className="w-3.5 h-3.5" />}
              onClick={openCreateSectionModal}
            >
              Add Section / List
            </AppButton>
          </div>

          {/* Ordered Sections Stack */}
          <div className="space-y-4">
            {activeSections.map((sec, secIdx) => {
              const items = sec.items || [];
              const isDropTarget = dropSectionId === sec.id;
              return (
                <div
                  key={sec.id}
                  onDragOver={(e) => {
                    if (!draggingEntry) return;
                    e.preventDefault();
                    setDropSectionId(sec.id);
                  }}
                  onDragLeave={() => {
                    if (dropSectionId === sec.id) setDropSectionId(null);
                  }}
                  onDrop={(e) => {
                    if (!draggingEntry) return;
                    e.preventDefault();
                    void handleDropEntryOnSection(sec.id);
                  }}
                  className={`rounded-xl border p-4 sm:p-5 space-y-4 transition-colors shadow-xs ${
                    isDropTarget
                      ? 'border-orange-500 bg-orange-500/[0.06]'
                      : 'border-slate-200 dark:border-white/10 bg-white dark:bg-[#141b29]'
                  }`}
                >
                  {/* Section Header */}
                  <div className="flex flex-wrap items-start justify-between gap-3 pb-3 border-b border-slate-200 dark:border-white/10">
                    <div className="space-y-1 min-w-0">
                      <div className="flex flex-wrap items-center gap-2">
                        <span className="inline-flex items-center gap-1.5 px-2 py-0.5 rounded-md bg-slate-100 dark:bg-white/[0.06] text-[11px] font-semibold text-slate-700 dark:text-slate-200">
                          {renderLayoutIcon(sec.layout_style)}
                          {sec.layout_style.toUpperCase()}
                        </span>
                        <h4 className="text-sm font-bold text-slate-900 dark:text-slate-100">
                          {sec.title}
                        </h4>
                        <span className="text-xs text-slate-400 font-mono">
                          ({items.length} anime)
                        </span>
                        {!sec.is_active && (
                          <span className="px-2 py-0.5 rounded bg-slate-200 dark:bg-white/10 text-[10px] font-bold uppercase text-slate-500">
                            Hidden
                          </span>
                        )}
                      </div>
                      {sec.subtitle && (
                        <p className="text-xs text-slate-500 dark:text-slate-400">
                          {sec.subtitle}
                        </p>
                      )}
                    </div>

                    <div className="flex flex-wrap items-center gap-1.5">
                      <div className="w-40">
                        <CustomSelect
                          size="sm"
                          value={sec.layout_style}
                          onChange={(val) =>
                            void onUpdateSection(sec.id, { layout_style: val })
                          }
                          options={LAYOUT_STYLE_OPTIONS}
                          ariaLabel="Section layout style"
                        />
                      </div>
                      <AppButton
                        variant="secondary"
                        size="sm"
                        leftIcon={<IconRefresh className="w-3.5 h-3.5" />}
                        onClick={() =>
                          void onAutoCurate({
                            section_id: sec.id,
                            week_label: defaultWeekLabel.trim() || 'Week 14 Drop',
                            limit: 4,
                          })
                        }
                      >
                        Auto-Fill
                      </AppButton>
                      <AppButton
                        variant="primary"
                        size="sm"
                        leftIcon={<IconPlus className="w-3.5 h-3.5" />}
                        onClick={() => openCreateEntryModal(sec.id)}
                      >
                        Add Anime
                      </AppButton>
                      <AppButton
                        variant="icon"
                        size="sm"
                        disabled={secIdx === 0}
                        onClick={() => void handleMoveSection(secIdx, -1)}
                        title="Move section up"
                      >
                        <IconArrowUp className="w-3.5 h-3.5" />
                      </AppButton>
                      <AppButton
                        variant="icon"
                        size="sm"
                        disabled={secIdx === activeSections.length - 1}
                        onClick={() => void handleMoveSection(secIdx, 1)}
                        title="Move section down"
                      >
                        <IconArrowDown className="w-3.5 h-3.5" />
                      </AppButton>
                      <AppButton
                        variant="icon"
                        size="sm"
                        onClick={() => openEditSectionModal(sec)}
                        title="Edit section"
                      >
                        <IconEditMinimal className="w-3.5 h-3.5" />
                      </AppButton>
                      {canDelete && (
                        <AppButton
                          variant="icon"
                          size="sm"
                          onClick={async () => {
                            const ok = await confirm({
                              title: `Delete "${sec.title}" Section?`,
                              message:
                                'Anime entries in this section will move to Unassigned rather than being deleted.',
                              confirmLabel: 'Delete Section',
                              variant: 'danger',
                            });
                            if (ok) await onDeleteSection(sec.id);
                          }}
                          title="Delete section"
                        >
                          <IconTrash className="w-3.5 h-3.5 text-rose-500" />
                        </AppButton>
                      )}
                    </div>
                  </div>

                  {/* Entries Grid inside Section */}
                  {items.length === 0 ? (
                    <div className="rounded-xl border border-dashed border-slate-200 dark:border-white/10 p-6 text-center text-xs text-slate-400">
                      This list section has no anime yet. Drag cards here from another section or click &ldquo;+ Add Anime&rdquo;.
                    </div>
                  ) : (
                    <div className="grid grid-cols-1 md:grid-cols-2 gap-3">
                      {items.map((entry, idx) => (
                        <div
                          key={entry.id}
                          draggable
                          onDragStart={() =>
                            setDraggingEntry({ entryId: entry.id, fromSectionId: sec.id })
                          }
                          onDragEnd={() => {
                            setDraggingEntry(null);
                            setDropSectionId(null);
                          }}
                          onDragOver={(e) => {
                            if (draggingEntry) e.preventDefault();
                          }}
                          onDrop={(e) => {
                            if (!draggingEntry) return;
                            e.preventDefault();
                            e.stopPropagation();
                            void handleDropEntryOnEntry(sec, entry.id);
                          }}
                          className="rounded-xl border border-slate-200 dark:border-white/10 bg-slate-50/70 dark:bg-[#0e1422] p-3 flex gap-3 items-start hover:border-slate-300 dark:hover:border-white/20 transition-colors"
                        >
                          <div className="flex flex-col items-center gap-1 pt-0.5 shrink-0">
                            <span
                              title="Drag to reorder or drop into another section"
                              className="text-slate-400 hover:text-slate-600 cursor-grab active:cursor-grabbing"
                            >
                              <IconGripVertical className="w-4 h-4" />
                            </span>
                            <button
                              type="button"
                              aria-label={`Move ${entry.anime_title} up`}
                              disabled={idx === 0}
                              onClick={() => void handleMoveEntryInSection(items, idx, -1)}
                              className="p-0.5 text-slate-400 hover:text-slate-700 disabled:opacity-25"
                            >
                              <IconArrowUp className="w-3 h-3" />
                            </button>
                            <button
                              type="button"
                              aria-label={`Move ${entry.anime_title} down`}
                              disabled={idx === items.length - 1}
                              onClick={() => void handleMoveEntryInSection(items, idx, 1)}
                              className="p-0.5 text-slate-400 hover:text-slate-700 disabled:opacity-25"
                            >
                              <IconArrowDown className="w-3 h-3" />
                            </button>
                          </div>

                          {entry.anime_cover ? (
                            <img
                              src={resolveMediaUrl(entry.anime_cover)}
                              alt={entry.anime_title}
                              className="w-14 h-20 object-cover rounded-lg border border-slate-200 dark:border-white/10 shrink-0"
                            />
                          ) : (
                            <div className="w-14 h-20 rounded-lg bg-slate-200 dark:bg-white/10 shrink-0" />
                          )}

                          <div className="min-w-0 flex-1 space-y-1.5">
                            <div className="flex items-start justify-between gap-2">
                              <div className="min-w-0">
                                <button
                                  type="button"
                                  onClick={() => onInspectAnime(entry.anime_id)}
                                  className="text-xs font-bold text-slate-900 dark:text-slate-100 hover:text-orange-500 text-left truncate block max-w-full"
                                >
                                  {entry.anime_title_english || entry.anime_title}
                                </button>
                                <div className="flex flex-wrap items-center gap-1.5 mt-1">
                                  <span className="px-1.5 py-0.5 rounded bg-orange-500/15 text-orange-600 dark:text-orange-400 text-[10px] font-semibold">
                                    {entry.category}
                                  </span>
                                  <span className="text-[10px] font-mono text-slate-500 dark:text-slate-400">
                                    Chaos {entry.chaos_score} | #{entry.priority}
                                  </span>
                                  {entry.custom_badge && (
                                    <span className="px-1.5 py-0.5 rounded bg-amber-500/15 text-amber-700 dark:text-amber-300 text-[10px] font-bold">
                                      {entry.custom_badge}
                                    </span>
                                  )}
                                  {!entry.is_active && (
                                    <span className="px-1.5 py-0.5 rounded bg-slate-200 dark:bg-white/10 text-[10px] text-slate-500">
                                      Hidden
                                    </span>
                                  )}
                                </div>
                              </div>
                            </div>

                            <p className="text-xs text-slate-600 dark:text-slate-300 line-clamp-2">
                              {entry.goblin_verdict}
                            </p>

                            <div className="flex flex-wrap items-center justify-between gap-2 pt-1">
                              <div className="w-44">
                                <CustomSelect
                                  size="sm"
                                  value={String(entry.section_id ?? '')}
                                  onChange={(val) =>
                                    void onUpdateEntry(entry.id, {
                                      section_id: Number(val) || null,
                                    })
                                  }
                                  options={allSectionOptions}
                                  ariaLabel="Move entry to section"
                                />
                              </div>
                              <div className="flex items-center gap-1">
                                <AppButton
                                  variant="subtle"
                                  size="sm"
                                  onClick={() =>
                                    void onUpdateEntry(entry.id, { is_active: !entry.is_active })
                                  }
                                >
                                  {entry.is_active ? 'Hide' : 'Show'}
                                </AppButton>
                                <AppButton
                                  variant="icon"
                                  size="sm"
                                  onClick={() => openEditEntryModal(entry)}
                                  title="Edit anime verdict"
                                >
                                  <IconEditMinimal className="w-3.5 h-3.5" />
                                </AppButton>
                                {canDelete && (
                                  <AppButton
                                    variant="icon"
                                    size="sm"
                                    onClick={async () => {
                                      const ok = await confirm({
                                        title: 'Remove Anime From List?',
                                        message: `Remove "${entry.anime_title_english || entry.anime_title}" from this Goblin List?`,
                                        confirmLabel: 'Remove',
                                        variant: 'danger',
                                      });
                                      if (ok) await onDeleteEntry(entry.id);
                                    }}
                                    title="Remove entry"
                                  >
                                    <IconTrash className="w-3.5 h-3.5 text-rose-500" />
                                  </AppButton>
                                )}
                              </div>
                            </div>
                          </div>
                        </div>
                      ))}
                    </div>
                  )}
                </div>
              );
            })}

            {activeSections.length === 0 && (
              <div className="rounded-xl border border-dashed border-slate-300 dark:border-white/15 p-8 text-center space-y-3">
                <p className="text-xs text-slate-500 dark:text-slate-400">
                  No list sections in &ldquo;{activeTab.title}&rdquo; yet.
                </p>
                <AppButton
                  variant="primary"
                  size="sm"
                  leftIcon={<IconPlus className="w-3.5 h-3.5" />}
                  onClick={openCreateSectionModal}
                >
                  Create First Section
                </AppButton>
              </div>
            )}
          </div>
        </div>
      )}

      {/* Unassigned / Legacy Entries Recovery Shelf */}
      {unassignedEntries.length > 0 && (
        <div className="rounded-xl border border-amber-500/30 bg-amber-500/[0.05] p-4 sm:p-5 space-y-3">
          <div className="flex flex-wrap items-center justify-between gap-2">
            <div>
              <h4 className="text-xs font-bold text-amber-700 dark:text-amber-300 uppercase tracking-wider">
                Unassigned Entries ({unassignedEntries.length})
              </h4>
              <p className="text-xs text-slate-500 dark:text-slate-400">
                Assign these entries to any tab section below so they appear cleanly in organized lists.
              </p>
            </div>
          </div>
          <div className="grid grid-cols-1 md:grid-cols-2 gap-3">
            {unassignedEntries.map((entry) => (
              <div
                key={entry.id}
                className="rounded-xl border border-slate-200 dark:border-white/10 bg-white dark:bg-[#141b29] p-3 flex items-center justify-between gap-3"
              >
                <div className="min-w-0">
                  <div className="text-xs font-bold text-slate-900 dark:text-slate-100 truncate">
                    {entry.anime_title_english || entry.anime_title}
                  </div>
                  <div className="text-[11px] text-slate-500 truncate">{entry.goblin_verdict}</div>
                </div>
                <div className="w-44 shrink-0">
                  <CustomSelect
                    size="sm"
                    value=""
                    placeholder="Assign to section..."
                    onChange={(val) =>
                      void onUpdateEntry(entry.id, { section_id: Number(val) || null })
                    }
                    options={allSectionOptions}
                    ariaLabel="Assign unassigned entry"
                  />
                </div>
              </div>
            ))}
          </div>
        </div>
      )}

      {/* Tab Modal */}
      {tabModal && (
        <div
          className="fixed inset-0 z-[75] flex items-center justify-center bg-slate-950/60 backdrop-blur-xs p-4 overflow-y-auto"
          role="dialog"
          aria-modal="true"
        >
          <div className="w-full max-w-lg max-h-[92vh] overflow-y-auto rounded-2xl border border-slate-200 dark:border-white/12 bg-white dark:bg-[#141b29] p-5 space-y-4 glass-surface-overlay my-auto">
            <div className="flex items-center justify-between">
              <h3 className="text-sm font-bold text-slate-900 dark:text-slate-100">
                {tabModal.mode === 'create' ? 'Create Goblin List Tab' : 'Edit Tab'}
              </h3>
              <button
                type="button"
                aria-label="Close tab modal"
                onClick={() => setTabModal(null)}
                className="p-1 rounded text-slate-400 hover:text-slate-700"
              >
                <IconX className="w-4 h-4" />
              </button>
            </div>
            <div className="space-y-3">
              <div>
                <label htmlFor="goblin-tab-title" className="block text-[11px] font-semibold uppercase tracking-wider text-slate-500 mb-1">
                  Tab Title
                </label>
                <input
                  id="goblin-tab-title"
                  value={tabModal.title}
                  onChange={(e) => {
                    const val = e.target.value;
                    setTabModal((prev) =>
                      prev
                        ? {
                            ...prev,
                            title: val,
                            slug:
                              !tabSlugEdited && prev.mode === 'create' ? slugifyTab(val) : prev.slug,
                          }
                        : null
                    );
                  }}
                  placeholder="Weekly Drops"
                  className="w-full px-3 py-2 rounded-lg border border-slate-200 dark:border-white/10 bg-slate-50 dark:bg-[#0b101b] text-sm text-slate-900 dark:text-slate-100"
                />
              </div>
              <div>
                <label htmlFor="goblin-tab-slug" className="block text-[11px] font-semibold uppercase tracking-wider text-slate-500 mb-1">
                  Slug {tabModal.mode === 'edit' ? '(Locked)' : ''}
                </label>
                <input
                  id="goblin-tab-slug"
                  value={tabModal.slug}
                  disabled={tabModal.mode === 'edit'}
                  onChange={(e) => {
                    setTabSlugEdited(true);
                    setTabModal((prev) =>
                      prev ? { ...prev, slug: slugifyTab(e.target.value) } : null
                    );
                  }}
                  placeholder="weekly-drops"
                  className="w-full px-3 py-2 rounded-lg border border-slate-200 dark:border-white/10 bg-slate-50 dark:bg-[#0b101b] text-sm font-mono text-slate-900 dark:text-slate-100 disabled:opacity-60"
                />
              </div>
              <div>
                <label className="block text-[11px] font-semibold uppercase tracking-wider text-slate-500 mb-1.5">
                  Tab Icon
                </label>
                <GoblinIconPicker
                  value={tabModal.icon_key}
                  onChange={(val) =>
                    setTabModal((prev) => (prev ? { ...prev, icon_key: val } : null))
                  }
                />
              </div>
              <label className="inline-flex items-center gap-2 text-xs font-semibold text-slate-700 dark:text-slate-200 cursor-pointer">
                <input
                  type="checkbox"
                  checked={tabModal.is_active}
                  onChange={(e) =>
                    setTabModal((prev) => (prev ? { ...prev, is_active: e.target.checked } : null))
                  }
                />
                Visible in app
              </label>
            </div>
            <div className="flex justify-end gap-2 pt-2">
              <AppButton variant="secondary" size="sm" onClick={() => setTabModal(null)}>
                Cancel
              </AppButton>
              <AppButton variant="primary" size="sm" onClick={() => void handleSubmitTabModal()}>
                {tabModal.mode === 'create' ? 'Create Tab' : 'Save Tab'}
              </AppButton>
            </div>
          </div>
        </div>
      )}

      {/* Section Modal */}
      {sectionModal && (
        <div
          className="fixed inset-0 z-[75] flex items-center justify-center bg-slate-950/60 backdrop-blur-xs p-4"
          role="dialog"
          aria-modal="true"
        >
          <div className="w-full max-w-md rounded-2xl border border-slate-200 dark:border-white/12 bg-white dark:bg-[#141b29] p-5 space-y-4 glass-surface-overlay">
            <div className="flex items-center justify-between">
              <h3 className="text-sm font-bold text-slate-900 dark:text-slate-100">
                {sectionModal.mode === 'create' ? 'Create List Section' : 'Edit List Section'}
              </h3>
              <button
                type="button"
                aria-label="Close section modal"
                onClick={() => setSectionModal(null)}
                className="p-1 rounded text-slate-400 hover:text-slate-700"
              >
                <IconX className="w-4 h-4" />
              </button>
            </div>
            <div className="space-y-3">
              <div>
                <label htmlFor="goblin-section-title" className="block text-[11px] font-semibold uppercase tracking-wider text-slate-500 mb-1">
                  Section Title
                </label>
                <input
                  id="goblin-section-title"
                  value={sectionModal.title}
                  onChange={(e) =>
                    setSectionModal((prev) => (prev ? { ...prev, title: e.target.value } : null))
                  }
                  placeholder="Zero-Filler Binge List"
                  className="w-full px-3 py-2 rounded-lg border border-slate-200 dark:border-white/10 bg-slate-50 dark:bg-[#0b101b] text-sm text-slate-900 dark:text-slate-100"
                />
              </div>
              <div>
                <label htmlFor="goblin-section-subtitle" className="block text-[11px] font-semibold uppercase tracking-wider text-slate-500 mb-1">
                  Subtitle (Optional)
                </label>
                <input
                  id="goblin-section-subtitle"
                  value={sectionModal.subtitle}
                  onChange={(e) =>
                    setSectionModal((prev) =>
                      prev ? { ...prev, subtitle: e.target.value } : null
                    )
                  }
                  placeholder="Zero wasted episodes under 12 hours total"
                  className="w-full px-3 py-2 rounded-lg border border-slate-200 dark:border-white/10 bg-slate-50 dark:bg-[#0b101b] text-sm text-slate-900 dark:text-slate-100"
                />
              </div>
              <div>
                <label className="block text-[11px] font-semibold uppercase tracking-wider text-slate-500 mb-1">
                  Layout Style
                </label>
                <CustomSelect
                  value={sectionModal.layout_style}
                  onChange={(val) =>
                    setSectionModal((prev) => (prev ? { ...prev, layout_style: val } : null))
                  }
                  options={LAYOUT_STYLE_OPTIONS}
                  ariaLabel="Section layout style"
                />
              </div>
              <label className="inline-flex items-center gap-2 text-xs font-semibold text-slate-700 dark:text-slate-200 cursor-pointer">
                <input
                  type="checkbox"
                  checked={sectionModal.is_active}
                  onChange={(e) =>
                    setSectionModal((prev) =>
                      prev ? { ...prev, is_active: e.target.checked } : null
                    )
                  }
                />
                Section visible to users
              </label>
            </div>
            <div className="flex justify-end gap-2 pt-2">
              <AppButton variant="secondary" size="sm" onClick={() => setSectionModal(null)}>
                Cancel
              </AppButton>
              <AppButton variant="primary" size="sm" onClick={() => void handleSubmitSectionModal()}>
                {sectionModal.mode === 'create' ? 'Add Section' : 'Save Section'}
              </AppButton>
            </div>
          </div>
        </div>
      )}

      {/* Entry Create / Edit Modal */}
      {entryModal && (
        <div
          className="fixed inset-0 z-[75] flex items-center justify-center bg-slate-950/60 backdrop-blur-xs p-4 overflow-y-auto"
          role="dialog"
          aria-modal="true"
        >
          <div className="w-full max-w-xl rounded-2xl border border-slate-200 dark:border-white/12 bg-white dark:bg-[#141b29] p-5 space-y-4 glass-surface-overlay my-auto">
            <div className="flex items-center justify-between">
              <h3 className="text-sm font-bold text-slate-900 dark:text-slate-100">
                {entryModal.mode === 'create' ? 'Add Anime to Section' : 'Edit Goblin Verdict'}
              </h3>
              <button
                type="button"
                aria-label="Close entry modal"
                onClick={() => setEntryModal(null)}
                className="p-1 rounded text-slate-400 hover:text-slate-700"
              >
                <IconX className="w-4 h-4" />
              </button>
            </div>

            {entryModal.mode === 'create' ? (
              <div className="space-y-2">
                <label htmlFor="goblin-entry-anime-search" className="block text-[11px] font-semibold uppercase tracking-wider text-slate-500">
                  Catalog Anime {entryModal.anime_title ? `- Selected: ${entryModal.anime_title}` : ''}
                </label>
                <div className="relative">
                  <IconSearchMinimal className="w-4 h-4 text-slate-400 absolute left-3 top-2.5" />
                  <input
                    id="goblin-entry-anime-search"
                    value={entryAnimeQuery}
                    onChange={(e) => void searchAnimeForEntry(e.target.value)}
                    placeholder="Type anime title to search catalog..."
                    className="w-full pl-9 pr-3 py-2 rounded-lg border border-slate-200 dark:border-white/10 bg-slate-50 dark:bg-[#0b101b] text-sm text-slate-900 dark:text-slate-100"
                  />
                </div>
                {entryAnimeResults.length > 0 && (
                  <div className="rounded-lg border border-slate-200 dark:border-white/10 bg-white dark:bg-[#0b101b] max-h-44 overflow-y-auto divide-y divide-slate-100 dark:divide-white/5">
                    {entryAnimeResults.map((a) => (
                      <button
                        key={a.id}
                        type="button"
                        onClick={() => {
                          setEntryModal((prev) =>
                            prev
                              ? {
                                  ...prev,
                                  anime_id: a.id,
                                  anime_title: a.title_english || a.title_romaji,
                                }
                              : null
                          );
                          setEntryAnimeResults([]);
                        }}
                        className="w-full px-3 py-2 text-left text-xs hover:bg-orange-500/10 flex items-center justify-between gap-2"
                      >
                        <span className="font-semibold text-slate-900 dark:text-slate-100 truncate">
                          {a.title_english || a.title_romaji}
                        </span>
                        <span className="text-[10px] font-mono text-slate-400">#{a.id}</span>
                      </button>
                    ))}
                  </div>
                )}
              </div>
            ) : (
              <div className="px-3 py-2 rounded-lg bg-slate-100 dark:bg-white/[0.05] text-xs font-bold text-slate-900 dark:text-slate-100">
                {entryModal.anime_title}
              </div>
            )}

            <div className="grid grid-cols-1 sm:grid-cols-2 gap-3">
              <div>
                <label className="block text-[11px] font-semibold uppercase tracking-wider text-slate-500 mb-1">
                  Target Section
                </label>
                <CustomSelect
                  value={String(entryModal.section_id ?? '')}
                  onChange={(val) =>
                    setEntryModal((prev) =>
                      prev ? { ...prev, section_id: Number(val) || null } : null
                    )
                  }
                  options={allSectionOptions}
                  ariaLabel="Target section"
                />
              </div>
              <div>
                <label className="block text-[11px] font-semibold uppercase tracking-wider text-slate-500 mb-1">
                  Category Tag
                </label>
                <CustomSelect
                  value={entryModal.category}
                  onChange={(val) =>
                    setEntryModal((prev) => (prev ? { ...prev, category: val } : null))
                  }
                  options={CATEGORY_OPTIONS}
                  ariaLabel="Entry category"
                />
              </div>
              <div>
                <label htmlFor="goblin-entry-week-label" className="block text-[11px] font-semibold uppercase tracking-wider text-slate-500 mb-1">
                  Drop / Week Label
                </label>
                <input
                  id="goblin-entry-week-label"
                  value={entryModal.week_label}
                  onChange={(e) =>
                    setEntryModal((prev) =>
                      prev ? { ...prev, week_label: e.target.value } : null
                    )
                  }
                  className="w-full px-3 py-2 rounded-lg border border-slate-200 dark:border-white/10 bg-slate-50 dark:bg-[#0b101b] text-xs text-slate-900 dark:text-slate-100"
                />
              </div>
              <div>
                <label htmlFor="goblin-entry-custom-badge" className="block text-[11px] font-semibold uppercase tracking-wider text-slate-500 mb-1">
                  Custom Badge (Optional)
                </label>
                <input
                  id="goblin-entry-custom-badge"
                  value={entryModal.custom_badge}
                  onChange={(e) =>
                    setEntryModal((prev) =>
                      prev ? { ...prev, custom_badge: e.target.value } : null
                    )
                  }
                  placeholder="Sleeper Hit"
                  className="w-full px-3 py-2 rounded-lg border border-slate-200 dark:border-white/10 bg-slate-50 dark:bg-[#0b101b] text-xs text-slate-900 dark:text-slate-100"
                />
              </div>
              <div>
                <label htmlFor="goblin-entry-chaos-score" className="block text-[11px] font-semibold uppercase tracking-wider text-slate-500 mb-1">
                  Chaos Score ({entryModal.chaos_score})
                </label>
                <input
                  id="goblin-entry-chaos-score"
                  type="range"
                  min={1}
                  max={100}
                  value={entryModal.chaos_score}
                  onChange={(e) =>
                    setEntryModal((prev) =>
                      prev ? { ...prev, chaos_score: Number(e.target.value) } : null
                    )
                  }
                  className="w-full accent-orange-500"
                />
              </div>
              <div>
                <label htmlFor="goblin-entry-binge-minutes" className="block text-[11px] font-semibold uppercase tracking-wider text-slate-500 mb-1">
                  Binge Minutes (Optional)
                </label>
                <input
                  id="goblin-entry-binge-minutes"
                  type="number"
                  min={5}
                  max={50000}
                  value={entryModal.binge_minutes_estimate}
                  onChange={(e) =>
                    setEntryModal((prev) =>
                      prev ? { ...prev, binge_minutes_estimate: e.target.value } : null
                    )
                  }
                  placeholder="288"
                  className="w-full px-3 py-2 rounded-lg border border-slate-200 dark:border-white/10 bg-slate-50 dark:bg-[#0b101b] text-xs text-slate-900 dark:text-slate-100"
                />
              </div>
            </div>

            <div>
              <label htmlFor="goblin-entry-verdict" className="block text-[11px] font-semibold uppercase tracking-wider text-slate-500 mb-1">
                Goblin Verdict
              </label>
              <textarea
                id="goblin-entry-verdict"
                rows={3}
                value={entryModal.goblin_verdict}
                onChange={(e) =>
                  setEntryModal((prev) =>
                    prev ? { ...prev, goblin_verdict: e.target.value } : null
                  )
                }
                placeholder="Write a punchy editorial verdict explaining why this belongs on the list..."
                className="w-full px-3 py-2 rounded-lg border border-slate-200 dark:border-white/10 bg-slate-50 dark:bg-[#0b101b] text-xs text-slate-900 dark:text-slate-100"
              />
            </div>

            <div className="flex flex-wrap items-center justify-between gap-3 pt-1">
              <div className="flex items-center gap-4">
                <label className="inline-flex items-center gap-2 text-xs font-semibold text-slate-700 dark:text-slate-200 cursor-pointer">
                  <input
                    type="checkbox"
                    checked={entryModal.is_hero}
                    onChange={(e) =>
                      setEntryModal((prev) =>
                        prev ? { ...prev, is_hero: e.target.checked } : null
                      )
                    }
                  />
                  Mark as Legacy Hero Pick
                </label>
                <label className="inline-flex items-center gap-2 text-xs font-semibold text-slate-700 dark:text-slate-200 cursor-pointer">
                  <input
                    type="checkbox"
                    checked={entryModal.is_active}
                    onChange={(e) =>
                      setEntryModal((prev) =>
                        prev ? { ...prev, is_active: e.target.checked } : null
                      )
                    }
                  />
                  Active
                </label>
              </div>
              <div className="flex gap-2">
                <AppButton variant="secondary" size="sm" onClick={() => setEntryModal(null)}>
                  Cancel
                </AppButton>
                <AppButton
                  variant="primary"
                  size="sm"
                  onClick={() => void handleSubmitEntryModal()}
                >
                  {entryModal.mode === 'create' ? 'Add Entry' : 'Save Changes'}
                </AppButton>
              </div>
            </div>
          </div>
        </div>
      )}
    </div>
  );
};
