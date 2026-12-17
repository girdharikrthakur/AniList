import React, { useId, useRef, useState } from 'react';
import { createPortal } from 'react-dom';
import { useMutation, useQuery, useQueryClient } from '@tanstack/react-query';
import { useDialogAccessibility } from '../hooks/useDialogAccessibility';
import { adminApi, resolveMediaUrl } from '../lib/api';
import { extractErrorMessage } from '../lib/errorUtils';
import type { AdminTournamentItem } from '../types/admin';
import {
  IconCheck,
  IconEditMinimal,
  IconImageOff,
  IconPlay,
  IconPlus,
  IconRefresh,
  IconSearchMinimal,
  IconTrash,
  IconTrophyCup,
  IconX,
} from './MinimalistIcons';
import { useConfirm } from './ConfirmModal';
import { CustomSelect } from './CustomDropdown';
import { Tooltip } from './CustomTooltip';
import { AppButton } from './ui';
import { EmptyState } from './EmptyState';
import { ErrorStateCard } from './ErrorStateCard';

interface TournamentsConsoleProps {
  onToast: (msg: string, tone?: 'ok' | 'err') => void;
  canManage: boolean;
}

interface CompetitorDraft {
  id: number;
  title: string;
  cover?: string | null;
}

const SEASON_OPTIONS = [
  { value: 'WINTER', label: 'WINTER' },
  { value: 'SPRING', label: 'SPRING' },
  { value: 'SUMMER', label: 'SUMMER' },
  { value: 'FALL', label: 'FALL' },
];

const STATUS_OPTIONS = [
  { value: 'active', label: 'Active' },
  { value: 'draft', label: 'Draft' },
  { value: 'completed', label: 'Completed' },
];

export const TournamentsConsole: React.FC<TournamentsConsoleProps> = ({ onToast, canManage }) => {
  const qc = useQueryClient();
  const confirm = useConfirm();
  const [editorOpen, setEditorOpen] = useState(false);
  const [editingItem, setEditingItem] = useState<AdminTournamentItem | null>(null);
  const [title, setTitle] = useState('');
  const [season, setSeason] = useState('FALL');
  const [year, setYear] = useState(String(new Date().getFullYear()));
  const [status, setStatus] = useState<'active' | 'draft' | 'completed'>('active');
  const [competitors, setCompetitors] = useState<CompetitorDraft[]>([]);
  const [searchQuery, setSearchQuery] = useState('');
  const dialogRef = useRef<HTMLDivElement>(null);
  const titleId = useId();
  const titleInputId = useId();
  const yearInputId = useId();
  const compSearchInputId = useId();

  useDialogAccessibility({
    isOpen: editorOpen,
    onClose: () => setEditorOpen(false),
    containerRef: dialogRef,
  });

  const {
    data: tournaments = [],
    isLoading,
    isFetching,
    isError,
    refetch,
  } = useQuery({
    queryKey: ['admin-tournaments'],
    queryFn: () => adminApi.listTournaments(),
  });

  const { data: searchResults = [] } = useQuery({
    queryKey: ['tournament-anime-search', searchQuery],
    queryFn: async () => {
      const q = searchQuery.trim();
      const localRes = await adminApi.listAnime({ q, per_page: 6 });
      const items = [...localRes.items];
      if (items.length < 6) {
        try {
          const online = await adminApi.searchOnlineCatalog(q, 6);
          const ids = new Set(items.map((x) => x.id));
          for (const o of online.items) {
            if (!ids.has(o.id)) {
              ids.add(o.id);
              items.push({
                id: o.id,
                anilist_id: o.anilist_id ?? null,
                mal_id: null,
                title_romaji: o.title_romaji,
                title_english: o.title_english ?? null,
                cover_image_large: o.cover_image_large ?? null,
                banner_image: o.banner_image ?? null,
                status: o.status ?? null,
                format: o.format ?? null,
                episodes: o.episodes ?? null,
                season_year: o.season_year ?? null,
                avg_score: o.avg_score ?? null,
                popularity: o.popularity ?? null,
                source: 'online',
                is_custom: false,
                is_deleted: false,
                genres: [],
                updated_at: null,
              });
            }
          }
        } catch {
          // Ignore optional online fallback failure
        }
      }
      return items;
    },
    enabled: editorOpen && searchQuery.trim().length >= 2,
  });

  const openCreate = () => {
    setEditingItem(null);
    setTitle(`${new Date().getFullYear()} Community Anime Championship`);
    setSeason('FALL');
    setYear(String(new Date().getFullYear()));
    setStatus('active');
    setCompetitors([]);
    setSearchQuery('');
    setEditorOpen(true);
  };

  const openEdit = (t: AdminTournamentItem) => {
    setEditingItem(t);
    setTitle(t.title);
    setSeason(t.season || 'FALL');
    setYear(String(t.year));
    setStatus(t.status);
    setCompetitors(
      t.competitors.map((c) => ({
        id: c.anime_id,
        title: c.title,
        cover: c.cover_image,
      }))
    );
    setSearchQuery('');
    setEditorOpen(true);
  };

  const saveMut = useMutation({
    mutationFn: async () => {
      const payload = {
        title: title.trim(),
        season,
        year: Number(year) || new Date().getFullYear(),
        status,
        anime_ids: competitors.map((c) => c.id),
      };
      return editingItem
        ? adminApi.updateTournament(editingItem.id, payload)
        : adminApi.createTournament(payload);
    },
    onSuccess: (saved) => {
      qc.invalidateQueries({ queryKey: ['admin-tournaments'] });
      setEditorOpen(false);
      onToast(editingItem ? `Updated "${saved.title}"` : `Created "${saved.title}"`);
    },
    onError: (err: unknown) => {
      onToast(extractErrorMessage(err, 'Failed to save tournament'), 'err');
    },
  });

  const activateMut = useMutation({
    mutationFn: (id: string) => adminApi.activateTournament(id),
    onSuccess: (res) => {
      qc.invalidateQueries({ queryKey: ['admin-tournaments'] });
      onToast(`Activated "${res.title}" for live community voting`);
    },
    onError: (err: unknown) => onToast(extractErrorMessage(err, 'Failed to activate'), 'err'),
  });

  const resetVotesMut = useMutation({
    mutationFn: (id: string) => adminApi.resetTournamentVotes(id),
    onSuccess: (res) => {
      qc.invalidateQueries({ queryKey: ['admin-tournaments'] });
      onToast(`Reset all votes for "${res.title}"`);
    },
    onError: (err: unknown) => onToast(extractErrorMessage(err, 'Failed to reset votes'), 'err'),
  });

  const deleteMut = useMutation({
    mutationFn: (id: string) => adminApi.deleteTournament(id),
    onSuccess: () => {
      qc.invalidateQueries({ queryKey: ['admin-tournaments'] });
      onToast('Tournament deleted');
    },
    onError: (err: unknown) => onToast(extractErrorMessage(err, 'Failed to delete tournament'), 'err'),
  });

  const handleResetVotes = async (t: AdminTournamentItem) => {
    const ok = await confirm({
      title: 'Reset Tournament Votes?',
      message: `This will clear all ${t.total_votes.toLocaleString()} vote(s) recorded for "${t.title}".`,
      confirmLabel: 'Reset Votes',
      variant: 'warning',
    });
    if (ok) {
      resetVotesMut.mutate(t.id);
    }
  };

  const handleDeleteTournament = async (t: AdminTournamentItem) => {
    const ok = await confirm({
      title: 'Delete Tournament?',
      message: `Permanently delete "${t.title}" and all associated bracket votes? This action cannot be undone.`,
      confirmLabel: 'Delete Tournament',
      variant: 'danger',
    });
    if (ok) {
      deleteMut.mutate(t.id);
    }
  };

  const validBracket = competitors.length === 2 || competitors.length === 4 || competitors.length === 8;

  return (
    <div className="space-y-6">
      {/* Unified Header & Toolbar */}
      <div className="flex flex-col sm:flex-row sm:items-center justify-between gap-4 rounded-2xl border border-slate-200/80 dark:border-white/[0.08] bg-white dark:bg-[#141b29] p-5 shadow-xs">
        <div className="flex items-center gap-3.5 min-w-0">
          <div className="h-10 w-10 rounded-xl bg-orange-500/12 border border-orange-500/20 text-orange-600 dark:text-orange-400 flex items-center justify-center shrink-0">
            <IconTrophyCup className="h-5 w-5" />
          </div>
          <div className="min-w-0">
            <h1 className="text-lg sm:text-xl font-bold tracking-tight text-slate-900 dark:text-white">
              Anime Bracket Tournaments
            </h1>
            <p className="text-xs text-slate-500 dark:text-slate-400 mt-0.5">
              Seed 2, 4, or 8 contenders, manage live community brackets, and monitor seasonal vote totals.
            </p>
          </div>
        </div>

        <div className="flex items-center gap-2 shrink-0">
          <AppButton
            variant="secondary"
            size="md"
            isLoading={isFetching}
            onClick={() => refetch()}
            leftIcon={<IconRefresh className="h-3.5 w-3.5" />}
          >
            Refresh
          </AppButton>
          {canManage && (
            <AppButton
              variant="primary"
              size="md"
              onClick={openCreate}
              leftIcon={<IconPlus className="h-3.5 w-3.5" />}
            >
              New Tournament
            </AppButton>
          )}
        </div>
      </div>

      {isLoading ? (
        <div className="grid grid-cols-1 gap-4 animate-pulse">
          {[1, 2].map((i) => (
            <div
              key={i}
              className="h-44 rounded-2xl border border-slate-200/80 dark:border-white/[0.08] bg-white dark:bg-[#141b29]"
            />
          ))}
        </div>
      ) : isError ? (
        <ErrorStateCard message="Could not load admin tournaments." onRetry={() => refetch()} />
      ) : tournaments.length === 0 ? (
        <EmptyState
          icon={IconTrophyCup}
          title="No Custom Tournaments Yet"
          description="Create your first tournament bracket and pick 2, 4, or 8 anime competitors."
        />
      ) : (
        <div
          className={`grid gap-5 ${
            tournaments.length === 1 ? 'grid-cols-1' : 'grid-cols-1 xl:grid-cols-2'
          }`}
        >
          {tournaments.map((t) => {
            const totalVotes = t.total_votes > 0 ? t.total_votes : t.competitors.reduce((sum, c) => sum + c.votes, 0);
            const competitorColsCls =
              t.competitors.length <= 2
                ? 'grid-cols-1 sm:grid-cols-2'
                : 'grid-cols-1 sm:grid-cols-2 lg:grid-cols-4';
            return (
              <div
                key={t.id}
                className="rounded-2xl border border-slate-200/80 dark:border-white/[0.08] bg-white dark:bg-[#141b29] p-5 space-y-4 shadow-xs"
              >
                <div className="flex flex-col sm:flex-row sm:items-start justify-between gap-3 pb-3 border-b border-slate-100 dark:border-white/[0.06]">
                  <div className="min-w-0 space-y-1">
                    <div className="flex items-center gap-2.5 flex-wrap">
                      <h2 className="font-bold text-base text-slate-900 dark:text-white tracking-tight">
                        {t.title}
                      </h2>
                      <span
                        className={`text-[10px] font-mono font-bold uppercase px-2.5 py-0.5 rounded-full border ${
                          t.status === 'active'
                            ? 'bg-emerald-500/12 text-emerald-600 dark:text-emerald-400 border-emerald-500/25'
                            : t.status === 'completed'
                              ? 'bg-sky-500/12 text-sky-600 dark:text-sky-400 border-sky-500/25'
                              : 'bg-slate-500/12 text-slate-600 dark:text-slate-400 border-slate-500/25'
                        }`}
                      >
                        {t.status}
                      </span>
                    </div>
                    <div className="flex flex-wrap items-center gap-2 text-xs text-slate-500 dark:text-slate-400">
                      <span className="font-mono font-medium text-slate-700 dark:text-slate-300">
                        {t.season} {t.year}
                      </span>
                      <span>·</span>
                      <span>{t.competitors.length} contenders</span>
                      <span>·</span>
                      <span className="font-mono font-semibold text-orange-600 dark:text-orange-400">
                        {totalVotes.toLocaleString()} total votes
                      </span>
                    </div>
                  </div>

                  {canManage && (
                    <div className="flex items-center gap-1.5 shrink-0">
                      {t.status !== 'active' && (
                        <Tooltip content="Set Active for Live Voting" side="top">
                          <AppButton
                            variant="secondary"
                            size="sm"
                            disabled={activateMut.isPending}
                            onClick={() => activateMut.mutate(t.id)}
                            leftIcon={<IconPlay className="h-3.5 w-3.5 text-emerald-500" />}
                          >
                            Activate
                          </AppButton>
                        </Tooltip>
                      )}
                      <Tooltip content="Reset All Votes" side="top">
                        <AppButton
                          variant="icon"
                          size="sm"
                          disabled={resetVotesMut.isPending}
                          onClick={() => handleResetVotes(t)}
                          aria-label="Reset Votes"
                        >
                          <IconRefresh className="h-3.5 w-3.5 text-amber-500" />
                        </AppButton>
                      </Tooltip>
                      <Tooltip content="Edit Tournament" side="top">
                        <AppButton
                          variant="icon"
                          size="sm"
                          onClick={() => openEdit(t)}
                          aria-label="Edit Tournament"
                        >
                          <IconEditMinimal className="h-3.5 w-3.5 text-slate-500 dark:text-slate-300" />
                        </AppButton>
                      </Tooltip>
                      <Tooltip content="Delete Tournament" side="top">
                        <AppButton
                          variant="icon"
                          size="sm"
                          disabled={deleteMut.isPending}
                          onClick={() => handleDeleteTournament(t)}
                          aria-label="Delete Tournament"
                          className="hover:bg-rose-500/10 hover:border-rose-500/30"
                        >
                          <IconTrash className="h-3.5 w-3.5 text-rose-500" />
                        </AppButton>
                      </Tooltip>
                    </div>
                  )}
                </div>

                <div className={`grid ${competitorColsCls} gap-3`}>
                  {t.competitors.map((c) => {
                    const votePct = totalVotes > 0 ? Math.round((c.votes / totalVotes) * 100) : 0;
                    return (
                      <div
                        key={c.anime_id}
                        className="rounded-xl border border-slate-200/80 dark:border-white/[0.08] bg-slate-50/70 dark:bg-white/[0.02] p-3 flex items-center gap-3 min-w-0 hover:border-orange-500/30 transition"
                      >
                        {c.cover_image ? (
                          <img
                            src={resolveMediaUrl(c.cover_image)}
                            alt={c.title}
                            className="h-14 w-10 rounded-lg object-cover shrink-0 border border-slate-200/60 dark:border-white/10"
                          />
                        ) : (
                          <div className="h-14 w-10 rounded-lg bg-slate-200 dark:bg-white/10 flex items-center justify-center shrink-0">
                            <IconImageOff className="h-4 w-4 text-slate-400" />
                          </div>
                        )}
                        <div className="min-w-0 flex-1 space-y-1.5">
                          <div className="flex items-start justify-between gap-2">
                            <div className="text-xs font-semibold text-slate-900 dark:text-white line-clamp-2 leading-snug">
                              {c.title}
                            </div>
                            <span className="shrink-0 rounded-md bg-slate-200/80 dark:bg-white/10 px-1.5 py-0.5 font-mono text-[10px] font-bold text-slate-700 dark:text-slate-300">
                              #{c.seed}
                            </span>
                          </div>
                          <div className="space-y-1">
                            <div className="flex items-center justify-between text-[11px] font-mono text-slate-500 dark:text-slate-400">
                              <span>{c.votes.toLocaleString()} votes</span>
                              <span className="font-semibold text-slate-700 dark:text-slate-300">
                                {votePct}%
                              </span>
                            </div>
                            <div className="h-1.5 w-full rounded-full bg-slate-200/80 dark:bg-white/10 overflow-hidden">
                              <div
                                className="h-full rounded-full bg-orange-500 transition-all duration-300"
                                style={{ width: `${votePct}%` }}
                              />
                            </div>
                          </div>
                        </div>
                      </div>
                    );
                  })}
                </div>
              </div>
            );
          })}
        </div>
      )}

      {editorOpen &&
        createPortal(
          <div
            ref={dialogRef}
            role="dialog"
            aria-modal="true"
            aria-labelledby={titleId}
            tabIndex={-1}
            className="fixed inset-0 z-[200] flex items-center justify-center bg-slate-950/70 backdrop-blur-sm p-4 overflow-y-auto"
            onMouseDown={(e) => {
              if (e.target === e.currentTarget) setEditorOpen(false);
            }}
          >
            <div className="glass-surface-overlay w-full max-w-xl rounded-2xl border border-slate-200/80 dark:border-white/10 bg-white dark:bg-[#141b29] overflow-hidden my-8">
              <div className="flex items-center justify-between px-5 py-4 border-b border-slate-100 dark:border-white/[0.06] bg-slate-50/60 dark:bg-white/[0.02]">
                <div className="flex items-center gap-2.5">
                  <div className="h-8 w-8 rounded-lg bg-orange-500/12 text-orange-600 dark:text-orange-400 flex items-center justify-center">
                    <IconTrophyCup className="h-4 w-4" />
                  </div>
                  <h4 id={titleId} className="font-bold text-sm text-slate-900 dark:text-white">
                    {editingItem ? 'Edit Tournament Bracket' : 'Create Tournament Bracket'}
                  </h4>
                </div>
                <AppButton
                  variant="icon"
                  size="sm"
                  onClick={() => setEditorOpen(false)}
                  aria-label="Close modal"
                >
                  <IconX className="h-4 w-4" />
                </AppButton>
              </div>

              <div className="p-5 space-y-4 text-xs max-h-[75vh] overflow-y-auto">
                <div>
                  <label htmlFor={titleInputId} className="block font-semibold text-slate-600 dark:text-slate-300 mb-1.5">
                    Tournament Title
                  </label>
                  <input
                    id={titleInputId}
                    value={title}
                    onChange={(e) => setTitle(e.target.value)}
                    placeholder="e.g. 2026 Fall Anime Championship"
                    className="app-control-md w-full rounded-[10px] border border-slate-200 dark:border-white/10 bg-slate-50 dark:bg-white/[0.03] px-3 text-xs outline-none focus:border-orange-500"
                  />
                </div>

                <div className="grid grid-cols-1 sm:grid-cols-3 gap-3">
                  <div>
                    <label className="block font-semibold text-slate-600 dark:text-slate-300 mb-1.5">
                      Season
                    </label>
                    <CustomSelect
                      value={season}
                      onChange={setSeason}
                      options={SEASON_OPTIONS}
                      placement="auto"
                      size="md"
                      className="w-full"
                    />
                  </div>
                  <div>
                    <label htmlFor={yearInputId} className="block font-semibold text-slate-600 dark:text-slate-300 mb-1.5">
                      Year
                    </label>
                    <input
                      id={yearInputId}
                      type="number"
                      min={1980}
                      max={2035}
                      value={year}
                      onChange={(e) => setYear(e.target.value)}
                      className="app-control-md w-full rounded-[10px] border border-slate-200 dark:border-white/10 bg-slate-50 dark:bg-white/[0.03] px-3 text-xs font-mono outline-none focus:border-orange-500"
                    />
                  </div>
                  <div>
                    <label className="block font-semibold text-slate-600 dark:text-slate-300 mb-1.5">
                      Status
                    </label>
                    <CustomSelect
                      value={status}
                      onChange={(val) => setStatus(val as 'active' | 'draft' | 'completed')}
                      options={STATUS_OPTIONS}
                      placement="auto"
                      size="md"
                      className="w-full"
                    />
                  </div>
                </div>

                <div>
                  <label htmlFor={compSearchInputId} className="block font-semibold text-slate-600 dark:text-slate-300 mb-1.5">
                    Add Competitors ({competitors.length}/8 — requires 2, 4, or 8)
                  </label>
                  <div className="relative">
                    <IconSearchMinimal className="absolute left-3 top-1/2 -translate-y-1/2 h-3.5 w-3.5 text-slate-400" />
                    <input
                      id={compSearchInputId}
                      value={searchQuery}
                      onChange={(e) => setSearchQuery(e.target.value)}
                      placeholder="Search anime to add to bracket..."
                      className="app-control-md w-full rounded-[10px] border border-slate-200 dark:border-white/10 bg-slate-50 dark:bg-white/[0.03] pl-8 pr-3 text-xs outline-none focus:border-orange-500"
                    />
                  </div>
                  {searchResults.length > 0 && competitors.length < 8 && (
                    <div className="mt-2 max-h-40 overflow-y-auto rounded-xl border border-slate-200 dark:border-white/10 bg-slate-50 dark:bg-[#0f141f] p-1.5 space-y-1">
                      {searchResults.map((r) => {
                        const added = competitors.some((c) => c.id === r.id);
                        return (
                          <button
                            key={r.id}
                            type="button"
                            disabled={added}
                            onClick={() => {
                              if (added || competitors.length >= 8) return;
                              setCompetitors((prev) => [
                                ...prev,
                                {
                                  id: r.id,
                                  title: r.title_english || r.title_romaji,
                                  cover: r.cover_image_large,
                                },
                              ]);
                            }}
                            className="w-full text-left px-2.5 py-1.5 rounded-lg hover:bg-orange-500/10 flex items-center justify-between gap-2 disabled:opacity-40 transition cursor-pointer"
                          >
                            <span className="truncate font-medium text-slate-800 dark:text-slate-200">
                              {r.title_english || r.title_romaji}
                            </span>
                            <span className="text-[10px] font-mono text-slate-400 shrink-0">
                              {added ? 'Added' : `+ #${r.id}`}
                            </span>
                          </button>
                        );
                      })}
                    </div>
                  )}
                </div>

                {competitors.length > 0 && (
                  <div className="space-y-1.5">
                    {competitors.map((c, idx) => (
                      <div
                        key={c.id}
                        className="flex items-center justify-between gap-2 rounded-xl border border-slate-200 dark:border-white/10 bg-slate-50/60 dark:bg-white/[0.02] px-3 py-2"
                      >
                        <div className="flex items-center gap-2.5 min-w-0">
                          <span className="rounded bg-slate-200 dark:bg-white/10 px-1.5 py-0.5 font-mono text-[10px] font-bold">
                            #{idx + 1}
                          </span>
                          <span className="truncate font-medium text-slate-800 dark:text-slate-200">
                            {c.title}
                          </span>
                        </div>
                        <button
                          type="button"
                          onClick={() => setCompetitors((prev) => prev.filter((x) => x.id !== c.id))}
                          className="p-1 rounded text-rose-500 hover:bg-rose-500/10 cursor-pointer"
                          aria-label={`Remove ${c.title}`}
                        >
                          <IconX className="h-3.5 w-3.5" />
                        </button>
                      </div>
                    ))}
                  </div>
                )}

                {!validBracket && competitors.length > 0 && (
                  <p className="text-amber-600 dark:text-amber-400 font-medium">
                    Select exactly 2, 4, or 8 anime contenders to build a balanced bracket.
                  </p>
                )}
              </div>

              <div className="flex justify-end gap-2 px-5 py-4 border-t border-slate-100 dark:border-white/[0.06] bg-slate-50/60 dark:bg-white/[0.02]">
                <AppButton variant="secondary" size="md" onClick={() => setEditorOpen(false)}>
                  Cancel
                </AppButton>
                <AppButton
                  variant="primary"
                  size="md"
                  isLoading={saveMut.isPending}
                  disabled={!validBracket || title.trim().length < 2}
                  onClick={() => saveMut.mutate()}
                  leftIcon={<IconCheck className="h-3.5 w-3.5" />}
                >
                  {editingItem ? 'Save Changes' : 'Create Tournament'}
                </AppButton>
              </div>
            </div>
          </div>,
          document.body
        )}
    </div>
  );
};
