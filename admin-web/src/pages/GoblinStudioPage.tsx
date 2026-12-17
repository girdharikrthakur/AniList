import React, { useState } from 'react';
import { useMutation, useQuery, useQueryClient } from '@tanstack/react-query';
import { adminApi, goblinApi } from '../lib/api';
import { extractErrorMessage } from '../lib/errorUtils';
import type {
  GoblinConspiracyStoryItem,
  GoblinListEntryItem,
  GoblinListSectionItem,
  GoblinListTabItem,
} from '../types/admin';
import { ConspiracyCaseBuilder } from '../components/goblin/ConspiracyCaseBuilder';
import { GoblinListBuilder } from '../components/goblin/GoblinListBuilder';
import { CustomSelect } from '../components/CustomDropdown';
import { useConfirm } from '../components/ConfirmModal';
import { ErrorStateCard } from '../components/ErrorStateCard';
import { AppButton } from '../components/ui/AppButton';
import {
  IconChevronDown,
  IconChevronUp,
  IconEditMinimal,
  IconGoblinConspiracy,
  IconGoblinCrest,
  IconPlus,
  IconRefresh,
  IconSliders,
  IconTrash,
  IconX,
} from '../components/MinimalistIcons';

interface GoblinStudioPageProps {
  currentUserRole?: string;
  canWriteFlags: boolean;
  onToast: (msg: string, tone?: 'ok' | 'err') => void;
  onInspectAnime: (animeId: number) => void;
}

const FLAG_GROUPS: Array<{
  title: string;
  accent: string;
  items: Array<{ key: string; label: string; hint: string; master?: boolean }>;
}> = [
  {
    title: 'Goblin List Feature Flags',
    accent: 'text-orange-500',
    items: [
      {
        key: 'page_goblin_list_enabled',
        label: 'Goblin List Tab (Master)',
        hint: 'Show/hide entire Goblin List tab & route',
        master: true,
      },
      {
        key: 'goblin_list_hero_enabled',
        label: "Chief's Spotlight Hero",
        hint: 'Featured weekly / per-tab hero card',
      },
      {
        key: 'goblin_list_weekly_picks_enabled',
        label: 'Weekly Picks Grid',
        hint: 'Weekly pick, binge trap & zero-filler entries',
      },
      {
        key: 'goblin_list_hidden_gems_enabled',
        label: 'Hidden Gems & Chaos',
        hint: 'Hidden gem & midnight chaos entries',
      },
      {
        key: 'goblin_list_archives_enabled',
        label: 'Archive Week Switcher',
        hint: 'Browse prior weekly drop editions',
      },
    ],
  },
  {
    title: 'Goblin Conspiracy Feature Flags',
    accent: 'text-rose-500',
    items: [
      {
        key: 'page_goblin_conspiracy_enabled',
        label: 'Goblin Conspiracy Tab (Master)',
        hint: 'Show/hide entire Conspiracy tab & route',
        master: true,
      },
      {
        key: 'goblin_conspiracy_game_enabled',
        label: 'Goblin Clues Puzzle Game',
        hint: 'Kid-friendly Who -> Trick -> Spot puzzle board',
      },
      {
        key: 'goblin_conspiracy_daily_challenge_enabled',
        label: "Today's Mystery Spotlight",
        hint: 'Highlighted daily puzzle challenge banner',
      },
      {
        key: 'goblin_conspiracy_stories_enabled',
        label: 'Goblin Gossip Stories',
        hint: 'Funny admin-authored goblin leak cards',
      },
      {
        key: 'goblin_conspiracy_reactions_enabled',
        label: 'True Story / Goblin Prank Voting',
        hint: 'User reaction votes on gag memos',
      },
    ],
  },
];

const CLEARANCE_OPTIONS = [
  { value: 'LEAKED', label: 'LEAKED' },
  { value: 'CLASSIFIED', label: 'CLASSIFIED' },
  { value: 'TOP SECRET', label: 'TOP SECRET' },
];

export const GoblinStudioPage: React.FC<GoblinStudioPageProps> = ({
  currentUserRole,
  canWriteFlags,
  onToast,
  onInspectAnime,
}) => {
  const qc = useQueryClient();
  const confirm = useConfirm();
  const canDelete = currentUserRole === 'admin' || currentUserRole === 'super_admin';

  const [activeSubTab, setActiveSubTab] = useState<'list' | 'cases' | 'stories'>('list');
  const [showFlags, setShowFlags] = useState(false);

  // Story Modal State
  const [storyModal, setStoryModal] = useState<{
    mode: 'create' | 'edit';
    storyId?: number;
    issue_number: string;
    title: string;
    department: string;
    clearance_level: string;
    summary: string;
    body: string;
    redacted_secret: string;
    priority: number;
    is_active: boolean;
  } | null>(null);

  const overviewQuery = useQuery({
    queryKey: ['goblin-admin-overview'],
    queryFn: goblinApi.getOverview,
  });

  const invalidateAll = () => {
    void qc.invalidateQueries({ queryKey: ['goblin-admin-overview'] });
    void qc.invalidateQueries({ queryKey: ['settings'] });
    void qc.invalidateQueries({ queryKey: ['admin-settings'] });
  };

  const toggleFlagMut = useMutation({
    mutationFn: ({ key, value }: { key: string; value: boolean }) =>
      adminApi.updateSetting(key, value),
    onSuccess: (_, vars) => {
      invalidateAll();
      onToast(`${vars.key} set to ${vars.value ? 'ON' : 'OFF'}`, 'ok');
    },
    onError: (err) => onToast(extractErrorMessage(err, 'Failed to update feature flag'), 'err'),
  });

  // Tab Mutations
  const createTabMut = useMutation({
    mutationFn: (payload: Record<string, unknown>) =>
      goblinApi.createTab(payload as Parameters<typeof goblinApi.createTab>[0]),
    onSuccess: () => {
      invalidateAll();
      onToast('Created Goblin List tab', 'ok');
    },
    onError: (err) => onToast(extractErrorMessage(err, 'Failed to create tab'), 'err'),
  });

  const updateTabMut = useMutation({
    mutationFn: ({ id, payload }: { id: number; payload: Partial<GoblinListTabItem> }) =>
      goblinApi.updateTab(id, payload),
    onSuccess: () => {
      invalidateAll();
      onToast('Updated Goblin List tab settings', 'ok');
    },
    onError: (err) => onToast(extractErrorMessage(err, 'Failed to update tab'), 'err'),
  });

  const deleteTabMut = useMutation({
    mutationFn: goblinApi.deleteTab,
    onSuccess: () => {
      invalidateAll();
      onToast('Deleted Goblin List tab', 'ok');
    },
    onError: (err) => onToast(extractErrorMessage(err, 'Failed to delete tab'), 'err'),
  });

  const reorderTabsMut = useMutation({
    mutationFn: goblinApi.reorderTabs,
    onSuccess: () => invalidateAll(),
    onError: (err) => onToast(extractErrorMessage(err, 'Failed to reorder tabs'), 'err'),
  });

  // Section Mutations
  const createSectionMut = useMutation({
    mutationFn: (payload: Record<string, unknown>) =>
      goblinApi.createSection(payload as Parameters<typeof goblinApi.createSection>[0]),
    onSuccess: () => {
      invalidateAll();
      onToast('Added list section', 'ok');
    },
    onError: (err) => onToast(extractErrorMessage(err, 'Failed to create section'), 'err'),
  });

  const updateSectionMut = useMutation({
    mutationFn: ({ id, payload }: { id: number; payload: Partial<GoblinListSectionItem> }) =>
      goblinApi.updateSection(id, payload),
    onSuccess: () => {
      invalidateAll();
      onToast('Updated section', 'ok');
    },
    onError: (err) => onToast(extractErrorMessage(err, 'Failed to update section'), 'err'),
  });

  const deleteSectionMut = useMutation({
    mutationFn: goblinApi.deleteSection,
    onSuccess: () => {
      invalidateAll();
      onToast('Deleted list section', 'ok');
    },
    onError: (err) => onToast(extractErrorMessage(err, 'Failed to delete section'), 'err'),
  });

  const reorderSectionsMut = useMutation({
    mutationFn: goblinApi.reorderSections,
    onSuccess: () => invalidateAll(),
    onError: (err) => onToast(extractErrorMessage(err, 'Failed to reorder sections'), 'err'),
  });

  // List Entry Mutations
  const createEntryMut = useMutation({
    mutationFn: (payload: Record<string, unknown>) =>
      goblinApi.createListEntry(payload as Parameters<typeof goblinApi.createListEntry>[0]),
    onSuccess: () => {
      invalidateAll();
      onToast('Added anime to Goblin List', 'ok');
    },
    onError: (err) => onToast(extractErrorMessage(err, 'Failed to add anime entry'), 'err'),
  });

  const updateEntryMut = useMutation({
    mutationFn: ({ id, payload }: { id: number; payload: Partial<GoblinListEntryItem> }) =>
      goblinApi.updateListEntry(id, payload),
    onSuccess: () => {
      invalidateAll();
      onToast('Updated Goblin List entry', 'ok');
    },
    onError: (err) => onToast(extractErrorMessage(err, 'Failed to update entry'), 'err'),
  });

  const deleteEntryMut = useMutation({
    mutationFn: goblinApi.deleteListEntry,
    onSuccess: () => {
      invalidateAll();
      onToast('Deleted Goblin List entry', 'ok');
    },
    onError: (err) => onToast(extractErrorMessage(err, 'Delete failed'), 'err'),
  });

  const reorderEntriesMut = useMutation({
    mutationFn: goblinApi.reorderEntries,
    onSuccess: () => invalidateAll(),
    onError: (err) => onToast(extractErrorMessage(err, 'Failed to reorder entries'), 'err'),
  });

  const autoCurateMut = useMutation({
    mutationFn: (payload: { section_id?: number | null; week_label?: string; limit?: number }) =>
      goblinApi.autoCurateList(payload),
    onSuccess: (rows) => {
      invalidateAll();
      onToast(`Auto-curated ${rows.length} anime drops`, 'ok');
    },
    onError: (err) => onToast(extractErrorMessage(err, 'Auto-curate failed'), 'err'),
  });

  // Conspiracy Mutations
  const seedDefaultsMut = useMutation({
    mutationFn: goblinApi.seedDefaults,
    onSuccess: (res) => {
      invalidateAll();
      onToast(`Seeded ${res.cases_added} cases and ${res.stories_added} memos`, 'ok');
    },
    onError: (err) => onToast(extractErrorMessage(err, 'Seed failed'), 'err'),
  });

  const createCaseMut = useMutation({
    mutationFn: goblinApi.createCase,
    onSuccess: () => {
      invalidateAll();
      onToast('Published new conspiracy puzzle case', 'ok');
    },
    onError: (err) => onToast(extractErrorMessage(err, 'Failed to create case'), 'err'),
  });

  const updateCaseMut = useMutation({
    mutationFn: ({ id, payload }: { id: number; payload: Record<string, unknown> }) =>
      goblinApi.updateCase(id, payload),
    onSuccess: () => {
      invalidateAll();
      onToast('Saved conspiracy case changes', 'ok');
    },
    onError: (err) => onToast(extractErrorMessage(err, 'Failed to update case'), 'err'),
  });

  const deleteCaseMut = useMutation({
    mutationFn: goblinApi.deleteCase,
    onSuccess: () => {
      invalidateAll();
      onToast('Deleted conspiracy case', 'ok');
    },
    onError: (err) => onToast(extractErrorMessage(err, 'Delete case failed'), 'err'),
  });

  const createStoryMut = useMutation({
    mutationFn: goblinApi.createStory,
    onSuccess: () => {
      invalidateAll();
      setStoryModal(null);
      onToast('Published intercepted goblin memo', 'ok');
    },
    onError: (err) => onToast(extractErrorMessage(err, 'Failed to publish memo'), 'err'),
  });

  const updateStoryMut = useMutation({
    mutationFn: ({ id, payload }: { id: number; payload: Record<string, unknown> }) =>
      goblinApi.updateStory(id, payload),
    onSuccess: () => {
      invalidateAll();
      setStoryModal(null);
      onToast('Updated intercepted memo', 'ok');
    },
    onError: (err) => onToast(extractErrorMessage(err, 'Failed to update memo'), 'err'),
  });

  const deleteStoryMut = useMutation({
    mutationFn: goblinApi.deleteStory,
    onSuccess: () => {
      invalidateAll();
      onToast('Deleted intercepted memo', 'ok');
    },
    onError: (err) => onToast(extractErrorMessage(err, 'Delete memo failed'), 'err'),
  });

  const data = overviewQuery.data;
  const flags = data?.flags ?? {};
  const listOn = flags.page_goblin_list_enabled ?? true;
  const conspiracyOn = flags.page_goblin_conspiracy_enabled ?? true;

  const openCreateStoryModal = () => {
    const count = (data?.stories.length ?? 0) + 1;
    setStoryModal({
      mode: 'create',
      issue_number: `MEMO-${String(count).padStart(3, '0')}`,
      title: '',
      department: 'Department of Filler Acquisitions',
      clearance_level: 'CLASSIFIED',
      summary: '',
      body: '',
      redacted_secret: '',
      priority: 10,
      is_active: true,
    });
  };

  const openEditStoryModal = (story: GoblinConspiracyStoryItem) => {
    setStoryModal({
      mode: 'edit',
      storyId: story.id,
      issue_number: story.issue_number,
      title: story.title,
      department: story.department,
      clearance_level: story.clearance_level || 'CLASSIFIED',
      summary: story.summary,
      body: story.body,
      redacted_secret: story.redacted_secret ?? '',
      priority: story.priority ?? 10,
      is_active: Boolean(story.is_active),
    });
  };

  const handleSaveStory = () => {
    if (!storyModal) return;
    if (storyModal.title.trim().length < 3 || storyModal.body.trim().length < 12) {
      onToast('Memo title (>=3 chars) and body (>=12 chars) are required', 'err');
      return;
    }
    const payload = {
      issue_number: storyModal.issue_number.trim() || 'MEMO-001',
      title: storyModal.title.trim(),
      department: storyModal.department.trim() || 'Goblin Operations',
      clearance_level: storyModal.clearance_level,
      summary: storyModal.summary.trim(),
      body: storyModal.body.trim(),
      redacted_secret: storyModal.redacted_secret.trim() || null,
      priority: Math.max(1, Math.min(100, Number(storyModal.priority) || 10)),
      is_active: storyModal.is_active,
    };
    if (storyModal.mode === 'create') {
      createStoryMut.mutate(payload);
    } else if (storyModal.storyId) {
      updateStoryMut.mutate({ id: storyModal.storyId, payload });
    }
  };

  return (
    <div className="space-y-6">
      {overviewQuery.isError && !data && (
        <ErrorStateCard
          title="Goblin Studio Unavailable"
          message={extractErrorMessage(overviewQuery.error, 'Could not load Goblin Curations and Conspiracy Studio data.')}
          onRetry={() => overviewQuery.refetch()}
        />
      )}
      {/* Spacious Top Studio Header + Collapsible Feature Flags */}
      <div className="rounded-xl border border-slate-200 dark:border-white/10 bg-white dark:bg-[#141b29] p-4 sm:p-5 space-y-4 shadow-xs">
        <div className="flex flex-wrap items-center justify-between gap-4">
          <div className="space-y-1">
            <div className="flex flex-wrap items-center gap-2.5">
              <div className="w-8 h-8 rounded-lg bg-orange-500/10 border border-orange-500/20 flex items-center justify-center text-orange-500">
                <IconGoblinCrest className="w-4 h-4" />
              </div>
              <h1 className="text-base sm:text-lg font-bold text-slate-900 dark:text-slate-100">
                Goblin Curations &amp; Conspiracy Studio
              </h1>
              <span
                className={`px-2 py-0.5 rounded-full text-[11px] font-semibold ${
                  listOn
                    ? 'bg-emerald-500/15 text-emerald-600 dark:text-emerald-400'
                    : 'bg-slate-200 dark:bg-white/10 text-slate-500'
                }`}
              >
                List: {listOn ? 'LIVE' : 'OFF'}
              </span>
              <span
                className={`px-2 py-0.5 rounded-full text-[11px] font-semibold ${
                  conspiracyOn
                    ? 'bg-emerald-500/15 text-emerald-600 dark:text-emerald-400'
                    : 'bg-slate-200 dark:bg-white/10 text-slate-500'
                }`}
              >
                Conspiracy: {conspiracyOn ? 'LIVE' : 'OFF'}
              </span>
            </div>
            <p className="text-xs text-slate-500 dark:text-slate-400">
              Full-width editor for dynamic Goblin List tabs, hero spotlights, ordered sections, drag-and-drop Goblin Clues mysteries, and Goblin Gossip stories.
            </p>
          </div>

          <div className="flex flex-wrap items-center gap-2">
            <AppButton
              variant="secondary"
              size="sm"
              leftIcon={<IconSliders className="w-3.5 h-3.5" />}
              rightIcon={
                showFlags ? (
                  <IconChevronUp className="w-3.5 h-3.5" />
                ) : (
                  <IconChevronDown className="w-3.5 h-3.5" />
                )
              }
              onClick={() => setShowFlags((prev) => !prev)}
            >
              Feature Flags
            </AppButton>
            <AppButton
              variant="subtle"
              size="sm"
              leftIcon={<IconRefresh className="w-3.5 h-3.5" />}
              onClick={() => void overviewQuery.refetch()}
            >
              Refresh
            </AppButton>
          </div>
        </div>

        {showFlags && (
          <div className="grid grid-cols-1 lg:grid-cols-2 gap-4 pt-3 border-t border-slate-200 dark:border-white/10">
            {FLAG_GROUPS.map((group) => (
              <div
                key={group.title}
                className="rounded-xl border border-slate-200 dark:border-white/10 bg-slate-50/70 dark:bg-[#0e1422] p-4 space-y-2.5"
              >
                <div className={`text-xs font-bold uppercase tracking-wider ${group.accent}`}>
                  {group.title}
                </div>
                <div className="space-y-2">
                  {group.items.map((item) => {
                    const enabled = flags[item.key] ?? true;
                    return (
                      <div
                        key={item.key}
                        className="flex items-center justify-between gap-3 rounded-lg bg-white dark:bg-[#141b29] px-3 py-2 border border-slate-200/80 dark:border-white/[0.06]"
                      >
                        <div className="min-w-0">
                          <div className="text-xs font-semibold text-slate-900 dark:text-slate-100">
                            {item.label}
                          </div>
                          <div className="text-[11px] text-slate-500 dark:text-slate-400">
                            {item.hint}
                          </div>
                        </div>
                        <button
                          type="button"
                          role="switch"
                          aria-checked={enabled}
                          aria-label={`Toggle ${item.label}`}
                          disabled={!canWriteFlags || toggleFlagMut.isPending}
                          onClick={() => toggleFlagMut.mutate({ key: item.key, value: !enabled })}
                          className={`relative inline-flex h-5 w-9 shrink-0 rounded-full border-2 border-transparent transition-colors cursor-pointer disabled:opacity-50 ${
                            enabled ? 'bg-emerald-500' : 'bg-slate-400 dark:bg-slate-600'
                          }`}
                        >
                          <span
                            className={`inline-block h-4 w-4 transform rounded-full bg-white transition-transform ${
                              enabled ? 'translate-x-4' : 'translate-x-0'
                            }`}
                          />
                        </button>
                      </div>
                    );
                  })}
                </div>
              </div>
            ))}
          </div>
        )}
      </div>

      {/* Spacious Sub-Navigation Pills */}
      <div className="flex flex-wrap items-center gap-2">
        <AppButton
          variant={activeSubTab === 'list' ? 'primary' : 'secondary'}
          size="md"
          leftIcon={<IconGoblinCrest className="w-4 h-4" />}
          onClick={() => setActiveSubTab('list')}
        >
          Goblin List CMS ({data?.tabs?.length ?? 0} tabs / {data?.list_entries.length ?? 0} anime)
        </AppButton>
        <AppButton
          variant={activeSubTab === 'cases' ? 'primary' : 'secondary'}
          size="md"
          leftIcon={<IconGoblinConspiracy className="w-4 h-4" />}
          onClick={() => setActiveSubTab('cases')}
        >
          Goblin Clues Game Builder ({data?.cases.length ?? 0} mysteries)
        </AppButton>
        <AppButton
          variant={activeSubTab === 'stories' ? 'primary' : 'secondary'}
          size="md"
          onClick={() => setActiveSubTab('stories')}
        >
          Goblin Gossip ({data?.stories.length ?? 0})
        </AppButton>
      </div>

      {/* Main Content Panels */}
      {activeSubTab === 'list' && (
        <GoblinListBuilder
          tabs={data?.tabs ?? []}
          listEntries={data?.list_entries ?? []}
          canDelete={canDelete}
          onInspectAnime={onInspectAnime}
          onToast={onToast}
          onCreateTab={(p) => createTabMut.mutateAsync(p)}
          onUpdateTab={(id, p) => updateTabMut.mutateAsync({ id, payload: p })}
          onDeleteTab={(id) => deleteTabMut.mutateAsync(id)}
          onReorderTabs={(ids) => reorderTabsMut.mutateAsync(ids)}
          onCreateSection={(p) => createSectionMut.mutateAsync(p)}
          onUpdateSection={(id, p) => updateSectionMut.mutateAsync({ id, payload: p })}
          onDeleteSection={(id) => deleteSectionMut.mutateAsync(id)}
          onReorderSections={(ids) => reorderSectionsMut.mutateAsync(ids)}
          onCreateEntry={(p) => createEntryMut.mutateAsync(p)}
          onUpdateEntry={(id, p) => updateEntryMut.mutateAsync({ id, payload: p })}
          onDeleteEntry={(id) => deleteEntryMut.mutateAsync(id)}
          onReorderEntries={(ids) => reorderEntriesMut.mutateAsync(ids)}
          onAutoCurate={(p) => autoCurateMut.mutateAsync(p)}
        />
      )}

      {activeSubTab === 'cases' && (
        <ConspiracyCaseBuilder
          cases={data?.cases ?? []}
          canDelete={canDelete}
          onCreateCase={(p) => createCaseMut.mutateAsync(p)}
          onUpdateCase={(id, p) => updateCaseMut.mutateAsync({ id, payload: p })}
          onDeleteCase={(id) => deleteCaseMut.mutateAsync(id)}
          onSeedDefaults={() => seedDefaultsMut.mutateAsync()}
          onToast={onToast}
        />
      )}

      {activeSubTab === 'stories' && (
        <div className="space-y-4">
          <div className="rounded-xl border border-slate-200 dark:border-white/10 bg-white dark:bg-[#141b29] p-4 sm:p-5 flex flex-wrap items-center justify-between gap-3 shadow-xs">
            <div>
              <h2 className="text-sm font-bold text-slate-900 dark:text-slate-100">
                Goblin Gossip Stories
              </h2>
              <p className="text-xs text-slate-500 dark:text-slate-400">
                Funny goblin rumor cards shown on the Goblin Gossip tab with True Story vs Goblin Prank voting.
              </p>
            </div>
            <div className="flex flex-wrap items-center gap-2">
              <AppButton
                variant="secondary"
                size="sm"
                leftIcon={<IconRefresh className="w-3.5 h-3.5" />}
                onClick={() => seedDefaultsMut.mutate()}
              >
                Seed Starter Gossip
              </AppButton>
              <AppButton
                variant="primary"
                size="sm"
                leftIcon={<IconPlus className="w-3.5 h-3.5" />}
                onClick={openCreateStoryModal}
              >
                Write Goblin Story
              </AppButton>
            </div>
          </div>

          <div className="grid grid-cols-1 md:grid-cols-2 xl:grid-cols-3 gap-4">
            {(data?.stories ?? []).map((story) => (
              <div
                key={story.id}
                className="rounded-xl border border-slate-200 dark:border-white/10 bg-white dark:bg-[#141b29] p-4 space-y-3 flex flex-col justify-between shadow-xs"
              >
                <div className="space-y-2">
                  <div className="flex items-center justify-between gap-2">
                    <span className="text-[11px] font-mono font-bold text-rose-600 dark:text-rose-400">
                      {story.issue_number} | {story.clearance_level}
                    </span>
                    <span
                      className={`px-2 py-0.5 rounded text-[10px] font-semibold ${
                        story.is_active
                          ? 'bg-emerald-500/15 text-emerald-600 dark:text-emerald-400'
                          : 'bg-slate-200 dark:bg-white/10 text-slate-500'
                      }`}
                    >
                      {story.is_active ? 'ACTIVE' : 'HIDDEN'}
                    </span>
                  </div>
                  <h3 className="text-sm font-bold text-slate-900 dark:text-slate-100">
                    {story.title}
                  </h3>
                  <div className="text-[11px] text-slate-500 dark:text-slate-400">
                    {story.department}
                  </div>
                  <p className="text-xs text-slate-600 dark:text-slate-300 leading-relaxed">
                    {story.summary}
                  </p>
                </div>

                <div className="flex items-center justify-between gap-2 pt-2 border-t border-slate-200/80 dark:border-white/10">
                  <span className="text-[11px] font-mono text-slate-500">
                    True Story {story.credible_votes} | Goblin Prank {story.tinfoil_votes}
                  </span>
                  <div className="flex items-center gap-1">
                    <AppButton
                      variant="subtle"
                      size="sm"
                      onClick={() =>
                        updateStoryMut.mutate({
                          id: story.id,
                          payload: { is_active: !story.is_active },
                        })
                      }
                    >
                      {story.is_active ? 'Hide' : 'Show'}
                    </AppButton>
                    <AppButton
                      variant="icon"
                      size="sm"
                      onClick={() => openEditStoryModal(story)}
                      title="Edit memo"
                    >
                      <IconEditMinimal className="w-3.5 h-3.5" />
                    </AppButton>
                    {canDelete && (
                      <AppButton
                        variant="icon"
                        size="sm"
                        onClick={async () => {
                          const ok = await confirm({
                            title: `Delete ${story.issue_number}?`,
                            message: `Permanently delete "${story.title}"?`,
                            confirmLabel: 'Delete Memo',
                            variant: 'danger',
                          });
                          if (ok) deleteStoryMut.mutate(story.id);
                        }}
                        title="Delete memo"
                      >
                        <IconTrash className="w-3.5 h-3.5 text-rose-500" />
                      </AppButton>
                    )}
                  </div>
                </div>
              </div>
            ))}
          </div>
        </div>
      )}

      {/* Memo Composer / Editor Modal */}
      {storyModal && (
        <div
          className="fixed inset-0 z-[75] flex items-center justify-center bg-slate-950/60 backdrop-blur-xs p-4 overflow-y-auto"
          role="dialog"
          aria-modal="true"
        >
          <div className="w-full max-w-xl rounded-2xl border border-slate-200 dark:border-white/12 bg-white dark:bg-[#141b29] p-5 space-y-4 glass-surface-overlay my-auto">
            <div className="flex items-center justify-between">
              <h3 className="text-sm font-bold text-slate-900 dark:text-slate-100">
                {storyModal.mode === 'create' ? 'Write Goblin Gossip Story' : 'Edit Goblin Gossip Story'}
              </h3>
              <button
                type="button"
                aria-label="Close goblin story modal"
                onClick={() => setStoryModal(null)}
                className="p-1 rounded text-slate-400 hover:text-slate-700"
              >
                <IconX className="w-4 h-4" />
              </button>
            </div>

            <div className="grid grid-cols-1 sm:grid-cols-2 gap-3">
              <div>
                <label htmlFor="goblin-memo-issue" className="block text-[11px] font-semibold uppercase tracking-wider text-slate-500 mb-1">
                  Issue Number
                </label>
                <input
                  id="goblin-memo-issue"
                  value={storyModal.issue_number}
                  onChange={(e) =>
                    setStoryModal((prev) => (prev ? { ...prev, issue_number: e.target.value } : null))
                  }
                  className="w-full px-3 py-2 rounded-lg border border-slate-200 dark:border-white/10 bg-slate-50 dark:bg-[#0b101b] text-xs font-mono text-slate-900 dark:text-slate-100"
                />
              </div>
              <div>
                <label className="block text-[11px] font-semibold uppercase tracking-wider text-slate-500 mb-1">
                  Clearance Level
                </label>
                <CustomSelect
                  value={storyModal.clearance_level}
                  onChange={(val) =>
                    setStoryModal((prev) => (prev ? { ...prev, clearance_level: val } : null))
                  }
                  options={CLEARANCE_OPTIONS}
                  ariaLabel="Clearance level"
                />
              </div>
              <div className="sm:col-span-2">
                <label htmlFor="goblin-memo-dept" className="block text-[11px] font-semibold uppercase tracking-wider text-slate-500 mb-1">
                  Department
                </label>
                <input
                  id="goblin-memo-dept"
                  value={storyModal.department}
                  onChange={(e) =>
                    setStoryModal((prev) => (prev ? { ...prev, department: e.target.value } : null))
                  }
                  className="w-full px-3 py-2 rounded-lg border border-slate-200 dark:border-white/10 bg-slate-50 dark:bg-[#0b101b] text-xs text-slate-900 dark:text-slate-100"
                />
              </div>
              <div className="sm:col-span-2">
                <label htmlFor="goblin-memo-title" className="block text-[11px] font-semibold uppercase tracking-wider text-slate-500 mb-1">
                  Memo Headline
                </label>
                <input
                  id="goblin-memo-title"
                  value={storyModal.title}
                  onChange={(e) =>
                    setStoryModal((prev) => (prev ? { ...prev, title: e.target.value } : null))
                  }
                  className="w-full px-3 py-2 rounded-lg border border-slate-200 dark:border-white/10 bg-slate-50 dark:bg-[#0b101b] text-sm text-slate-900 dark:text-slate-100"
                />
              </div>
            </div>

            <div>
              <label htmlFor="goblin-memo-summary" className="block text-[11px] font-semibold uppercase tracking-wider text-slate-500 mb-1">
                One-Line Summary
              </label>
              <input
                id="goblin-memo-summary"
                value={storyModal.summary}
                onChange={(e) =>
                  setStoryModal((prev) => (prev ? { ...prev, summary: e.target.value } : null))
                }
                className="w-full px-3 py-2 rounded-lg border border-slate-200 dark:border-white/10 bg-slate-50 dark:bg-[#0b101b] text-xs text-slate-900 dark:text-slate-100"
              />
            </div>

            <div>
              <label htmlFor="goblin-memo-body" className="block text-[11px] font-semibold uppercase tracking-wider text-slate-500 mb-1">
                Full Memo Body
              </label>
              <textarea
                id="goblin-memo-body"
                rows={4}
                value={storyModal.body}
                onChange={(e) =>
                  setStoryModal((prev) => (prev ? { ...prev, body: e.target.value } : null))
                }
                className="w-full px-3 py-2 rounded-lg border border-slate-200 dark:border-white/10 bg-slate-50 dark:bg-[#0b101b] text-xs leading-relaxed text-slate-900 dark:text-slate-100"
              />
            </div>

            <div>
              <label htmlFor="goblin-memo-footnote" className="block text-[11px] font-semibold uppercase tracking-wider text-slate-500 mb-1">
                Tap-to-Declassify Redacted Footnote (Optional)
              </label>
              <input
                id="goblin-memo-footnote"
                value={storyModal.redacted_secret}
                onChange={(e) =>
                  setStoryModal((prev) =>
                    prev ? { ...prev, redacted_secret: e.target.value } : null
                  )
                }
                className="w-full px-3 py-2 rounded-lg border border-slate-200 dark:border-white/10 bg-slate-50 dark:bg-[#0b101b] text-xs text-slate-900 dark:text-slate-100"
              />
            </div>

            <div className="flex items-center justify-between pt-2">
              <label className="inline-flex items-center gap-2 text-xs font-semibold text-slate-700 dark:text-slate-200 cursor-pointer">
                <input
                  type="checkbox"
                  checked={storyModal.is_active}
                  onChange={(e) =>
                    setStoryModal((prev) =>
                      prev ? { ...prev, is_active: e.target.checked } : null
                    )
                  }
                />
                Visible in app
              </label>
              <div className="flex gap-2">
                <AppButton variant="secondary" size="sm" onClick={() => setStoryModal(null)}>
                  Cancel
                </AppButton>
                <AppButton
                  variant="primary"
                  size="sm"
                  isLoading={createStoryMut.isPending || updateStoryMut.isPending}
                  onClick={handleSaveStory}
                >
                  {storyModal.mode === 'create' ? 'Publish Memo' : 'Save Changes'}
                </AppButton>
              </div>
            </div>
          </div>
        </div>
      )}
    </div>
  );
};
