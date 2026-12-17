import { useId, useRef, useState } from 'react';
import { useMutation, useQueryClient } from '@tanstack/react-query';
import {
  IconDatabase,
  IconExternalLink,
  IconFilm,
  IconGitFork,
  IconPencil,
  IconPlus,
  IconTrash,
  IconX,
} from '../MinimalistIcons';
import { useDialogAccessibility } from '@/hooks/useDialogAccessibility';
import { adminApi, resolveMediaUrl } from '@/lib/api';
import { extractErrorMessage } from '@/lib/errorUtils';
import { sanitizeSafeUrl } from '@/lib/urlSafety';
import type { AnimeDetail, AnimeRelationItem } from '@/types/admin';
import { CustomSelect } from '../CustomDropdown';
import { useConfirm } from '../ConfirmModal';

interface InspectorRelationsTabProps {
  animeId: number;
  detail: AnimeDetail;
  onToast: (msg: string, type?: 'success' | 'error') => void;
  onCatchEverything: () => void;
  isCatchingEverything: boolean;
}

export function InspectorRelationsTab({
  animeId,
  detail,
  onToast,
  onCatchEverything,
  isCatchingEverything,
}: InspectorRelationsTabProps) {
  const qc = useQueryClient();
  const confirm = useConfirm();

  const [showRelationModal, setShowRelationModal] = useState(false);
  const [editingRelIndex, setEditingRelIndex] = useState<number | null>(null);
  const relationDialogRef = useRef<HTMLDivElement>(null);
  const relationTitleId = useId();
  const relTitleInputId = useId();
  const relWeightInputId = useId();
  const relYearInputId = useId();
  const relEpisodesInputId = useId();
  const relCoverInputId = useId();
  const relUrlInputId = useId();
  useDialogAccessibility({
    isOpen: showRelationModal,
    onClose: () => setShowRelationModal(false),
    containerRef: relationDialogRef,
  });
  const [relForm, setRelForm] = useState({
    relation: 'SEQUEL',
    title: '',
    type: 'TV',
    season_year: '',
    episodes: '',
    avg_score: '',
    story_order_weight: '1',
    is_canon: true,
    cover_image: '',
    url: '',
  });

  const openAddRelationModal = () => {
    setEditingRelIndex(null);
    setRelForm({
      relation: 'SEQUEL',
      title: '',
      type: 'TV',
      season_year: '',
      episodes: '',
      avg_score: '',
      story_order_weight: '1',
      is_canon: true,
      cover_image: '',
      url: '',
    });
    setShowRelationModal(true);
  };

  const openEditRelationModal = (rel: AnimeRelationItem, idx: number) => {
    setEditingRelIndex(idx);
    setRelForm({
      relation: rel.relation || 'SEQUEL',
      title: rel.title || '',
      type: rel.type || 'TV',
      season_year: rel.season_year?.toString() || '',
      episodes: rel.episodes?.toString() || '',
      avg_score: rel.avg_score?.toString() || '',
      story_order_weight: (rel.story_order_weight ?? 0).toString(),
      is_canon: rel.is_canon !== false,
      cover_image: rel.cover_image || '',
      url: rel.url || '',
    });
    setShowRelationModal(true);
  };

  const saveRelationMutation = useMutation({
    mutationFn: () => {
      const payload: AnimeRelationItem = {
        relation: relForm.relation,
        title: relForm.title.trim(),
        type: relForm.type || null,
        season_year: relForm.season_year ? Number(relForm.season_year) : null,
        episodes: relForm.episodes ? Number(relForm.episodes) : null,
        avg_score: relForm.avg_score ? Number(relForm.avg_score) : null,
        story_order_weight: Number(relForm.story_order_weight) || 0,
        is_canon: relForm.is_canon,
        cover_image: relForm.cover_image.trim() || null,
        url: relForm.url.trim() || null,
      };
      if (editingRelIndex !== null) {
        return adminApi.updateAnimeRelation(animeId, editingRelIndex, payload);
      }
      return adminApi.addAnimeRelation(animeId, payload);
    },
    onSuccess: () => {
      qc.invalidateQueries({ queryKey: ['admin-anime-detail', animeId] });
      setShowRelationModal(false);
      onToast(editingRelIndex !== null ? 'Relation updated!' : 'Relation added!', 'success');
    },
    onError: (err: unknown) => {
      onToast(extractErrorMessage(err, 'Could not save relation.'), 'error');
    },
  });

  const deleteRelationMutation = useMutation({
    mutationFn: (index: number) => adminApi.deleteAnimeRelation(animeId, index),
    onSuccess: () => {
      qc.invalidateQueries({ queryKey: ['admin-anime-detail', animeId] });
      onToast('Relation removed!', 'success');
    },
    onError: (err: unknown) => {
      onToast(extractErrorMessage(err, 'Could not remove relation.'), 'error');
    },
  });

  return (
    <div className="space-y-4">
      <div className="flex items-center justify-between">
        <div>
          <h4 className="text-xs font-bold uppercase tracking-wider text-slate-500">
            Franchise Watch Order &amp; Relations ({detail.relations?.length ?? 0})
          </h4>
          <span className="text-[11px] text-slate-400">
            Interactive chronological timeline, release order &amp; canon classification
          </span>
        </div>
        <button
          type="button"
          onClick={openAddRelationModal}
          className="inline-flex items-center gap-1.5 rounded-lg bg-orange-600 hover:bg-orange-500 text-white px-3 py-1.5 text-xs font-semibold shadow-xs transition cursor-pointer"
        >
          <IconPlus className="h-3.5 w-3.5" />
          <span>Add Relation</span>
        </button>
      </div>

      {!detail.relations || detail.relations.length === 0 ? (
        <div className="rounded-xl border border-slate-200 dark:border-slate-800 p-8 text-center space-y-3">
          <IconGitFork className="mx-auto h-8 w-8 text-slate-400 mb-2" />
          <p className="text-xs text-slate-400">
            No franchise relations cached in DB yet.
          </p>
          <div className="flex items-center justify-center gap-2">
            <button
              type="button"
              onClick={openAddRelationModal}
              className="inline-flex items-center gap-1.5 rounded-lg bg-orange-600 hover:bg-orange-500 text-white px-3 py-1.5 text-xs font-semibold shadow-xs transition cursor-pointer"
            >
              <IconPlus className="h-3.5 w-3.5" />
              <span>Attach Relation</span>
            </button>
            <button
              type="button"
              onClick={onCatchEverything}
              disabled={isCatchingEverything}
              className="inline-flex items-center gap-1.5 rounded-lg bg-emerald-600 hover:bg-emerald-500 text-white px-3 py-1.5 text-xs font-semibold shadow-sm transition-all cursor-pointer"
            >
              <IconDatabase className="h-3.5 w-3.5" />
              <span>Catch Everything Now</span>
            </button>
          </div>
        </div>
      ) : (
        <div className="space-y-2.5">
          {detail.relations.map((rel, idx) => (
            <div
              key={idx}
              className="flex items-center justify-between rounded-xl border border-slate-200 dark:border-slate-800 bg-slate-50 dark:bg-slate-900/50 p-3 gap-3"
            >
              <div className="flex items-center gap-3 min-w-0">
                <div className="h-14 w-10 shrink-0 overflow-hidden rounded-md border border-slate-200 dark:border-slate-700 bg-slate-200 dark:bg-slate-800">
                  {rel.cover_image ? (
                    <img
                      src={resolveMediaUrl(rel.cover_image)}
                      alt={rel.title}
                      className="h-full w-full object-cover"
                      onError={(e) => {
                        (e.target as HTMLImageElement).style.display = 'none';
                      }}
                    />
                  ) : (
                    <div className="flex h-full items-center justify-center text-slate-400">
                      <IconFilm className="h-4 w-4" />
                    </div>
                  )}
                </div>
                <div className="min-w-0">
                  <div className="flex flex-wrap items-center gap-2">
                    <span className="rounded bg-amber-500/15 px-1.5 py-0.5 text-[10px] font-bold uppercase text-amber-600 dark:text-amber-400">
                      {rel.relation}
                    </span>
                    <span
                      className={`rounded px-1.5 py-0.5 text-[10px] font-bold uppercase ${
                        rel.is_canon !== false
                          ? 'bg-emerald-500/15 text-emerald-600 dark:text-emerald-400 border border-emerald-500/30'
                          : 'bg-amber-500/15 text-amber-600 dark:text-amber-400 border border-amber-500/30'
                      }`}
                    >
                      {rel.is_canon !== false ? 'Canon Core' : 'Non-Canon / Spin-Off'}
                    </span>
                    <span className="rounded bg-slate-200/80 dark:bg-slate-800 px-1.5 py-0.5 text-[10px] font-mono text-slate-700 dark:text-slate-300">
                      Watch Order #{rel.story_order_weight ?? 0}
                    </span>
                    {rel.type && (
                      <span className="rounded bg-slate-200/80 dark:bg-slate-800 px-1.5 py-0.5 text-[10px] text-slate-600 dark:text-slate-300">
                        {rel.type}
                      </span>
                    )}
                    {rel.season_year && (
                      <span className="text-[11px] text-slate-400 font-mono">
                        {rel.season_year}
                      </span>
                    )}
                  </div>
                  <p className="mt-1 truncate text-xs font-semibold text-slate-800 dark:text-slate-100">
                    {rel.title}
                  </p>
                  <div className="flex items-center gap-2 mt-0.5 text-[11px] text-slate-400">
                    {rel.status && <span>{rel.status}</span>}
                    {rel.episodes && <span>&bull; {rel.episodes} eps</span>}
                  </div>
                </div>
              </div>

              <div className="flex items-center gap-1.5 shrink-0">
                {rel.avg_score != null && (
                  <span className="rounded bg-emerald-500/10 px-2 py-0.5 text-xs font-bold text-emerald-600 dark:text-emerald-400 mr-1">
                    {rel.avg_score.toFixed(1)}
                  </span>
                )}
                <button
                  type="button"
                  onClick={() => openEditRelationModal(rel, idx)}
                  className="rounded p-1.5 text-slate-400 hover:bg-slate-200 dark:hover:bg-slate-800 hover:text-slate-700 dark:hover:text-slate-200 transition cursor-pointer"
                  title="Edit relation & watch order"
                  aria-label={`Edit relation ${rel.title || idx + 1}`}
                >
                  <IconPencil className="h-3.5 w-3.5" />
                </button>
                <button
                  type="button"
                  onClick={async () => {
                    const ok = await confirm({
                      title: 'Remove Relation?',
                      message: `Unlink "${rel.title || `Relation #${idx + 1}`}" from this anime?`,
                      confirmLabel: 'Remove',
                      variant: 'danger',
                    });
                    if (ok) deleteRelationMutation.mutate(idx);
                  }}
                  disabled={deleteRelationMutation.isPending}
                  className="rounded p-1.5 text-slate-400 hover:bg-rose-500/15 hover:text-rose-500 transition cursor-pointer"
                  title="Remove relation"
                  aria-label="Remove relation"
                >
                  <IconTrash className="h-3.5 w-3.5" />
                </button>
                {(() => {
                  const safeRelUrl = sanitizeSafeUrl(rel.url);
                  return safeRelUrl ? (
                    <a
                      href={safeRelUrl}
                      target="_blank"
                      rel="noopener noreferrer"
                      aria-label={`Open ${rel.title || 'related entry'} externally`}
                      className="rounded p-1.5 text-slate-400 hover:bg-slate-200 dark:hover:bg-slate-800 hover:text-slate-700 dark:hover:text-slate-200"
                    >
                      <IconExternalLink className="h-3.5 w-3.5" />
                    </a>
                  ) : null;
                })()}
              </div>
            </div>
          ))}
        </div>
      )}

      {/* Franchise Relation Add / Edit Modal */}
      {showRelationModal && (
        <div
          ref={relationDialogRef}
          role="dialog"
          aria-modal="true"
          aria-labelledby={relationTitleId}
          tabIndex={-1}
          onMouseDown={(e) => {
            if (e.target === e.currentTarget) setShowRelationModal(false);
          }}
          className="fixed inset-0 z-[120] flex items-center justify-center bg-slate-950/70 backdrop-blur-sm p-4 overflow-y-auto"
        >
          <div className="glass-surface-overlay relative w-full max-w-lg rounded-2xl border border-slate-200/80 dark:border-white/10 overflow-hidden animate-scale-in my-8">
            <div className="flex items-center justify-between px-6 py-4 border-b border-slate-100 dark:border-white/5 bg-slate-50/50 dark:bg-white/[0.02]">
              <div>
                <h3 id={relationTitleId} className="text-sm font-bold text-slate-900 dark:text-slate-100">
                  {editingRelIndex !== null ? 'Edit Franchise Relation' : 'Attach Franchise Relation'}
                </h3>
                <p className="text-xs text-slate-500 dark:text-slate-400 mt-0.5">
                  Configure watch order chronology, canon classification, and media type.
                </p>
              </div>
              <button
                type="button"
                aria-label="Close relation modal"
                onClick={() => setShowRelationModal(false)}
                className="p-1.5 rounded-lg text-slate-400 hover:bg-slate-100 dark:hover:bg-white/5 transition"
              >
                <IconX className="h-4 w-4" />
              </button>
            </div>

            <form
              onSubmit={(e) => {
                e.preventDefault();
                saveRelationMutation.mutate();
              }}
              className="p-6 space-y-4"
            >
              <div className="grid grid-cols-1 sm:grid-cols-2 gap-3.5">
                <div>
                  <label className="block text-xs font-semibold text-slate-700 dark:text-slate-300 mb-1">
                    Relation Type *
                  </label>
                  <CustomSelect
                    value={relForm.relation}
                    onChange={(val) => setRelForm({ ...relForm, relation: val })}
                    options={['PREQUEL', 'SEQUEL', 'PARENT', 'SIDE_STORY', 'SPIN_OFF', 'ALTERNATIVE', 'OTHER'].map((o) => ({
                      value: o,
                      label: o,
                    }))}
                    placement="auto"
                    size="md"
                    className="w-full"
                  />
                </div>

                <div>
                  <label className="block text-xs font-semibold text-slate-700 dark:text-slate-300 mb-1">
                    Format
                  </label>
                  <CustomSelect
                    value={relForm.type}
                    onChange={(val) => setRelForm({ ...relForm, type: val })}
                    options={['TV', 'MOVIE', 'OVA', 'ONA', 'SPECIAL'].map((o) => ({
                      value: o,
                      label: o,
                    }))}
                    placement="auto"
                    size="md"
                    className="w-full"
                  />
                </div>

                <div className="sm:col-span-2">
                  <label htmlFor={relTitleInputId} className="block text-xs font-semibold text-slate-700 dark:text-slate-300 mb-1">
                    Related Anime Title *
                  </label>
                  <input
                    id={relTitleInputId}
                    required
                    placeholder="e.g. Demon Slayer: Entertainment District Arc"
                    value={relForm.title}
                    onChange={(e) => setRelForm({ ...relForm, title: e.target.value })}
                    className="w-full rounded-lg border border-slate-200 dark:border-slate-700 bg-slate-50 dark:bg-white/[0.03] px-3 py-1.5 text-xs text-slate-900 dark:text-slate-100"
                  />
                </div>

                <div>
                  <label htmlFor={relWeightInputId} className="block text-xs font-semibold text-slate-700 dark:text-slate-300 mb-1">
                    Story / Watch Order Weight
                  </label>
                  <input
                    id={relWeightInputId}
                    type="number"
                    value={relForm.story_order_weight}
                    onChange={(e) => setRelForm({ ...relForm, story_order_weight: e.target.value })}
                    className="w-full rounded-lg border border-slate-200 dark:border-slate-700 bg-slate-50 dark:bg-white/[0.03] px-3 py-1.5 text-xs font-mono"
                    placeholder="-1, 0, 1, 2..."
                  />
                  <p className="text-[10px] text-slate-400 mt-0.5">Lower numbers watch first</p>
                </div>

                <div>
                  <label className="block text-xs font-semibold text-slate-700 dark:text-slate-300 mb-1">
                    Canon Classification
                  </label>
                  <button
                    type="button"
                    onClick={() => setRelForm({ ...relForm, is_canon: !relForm.is_canon })}
                    className={`w-full py-1.5 px-3 rounded-lg text-xs font-bold uppercase transition flex items-center justify-center gap-1.5 ${
                      relForm.is_canon
                        ? 'bg-emerald-500/15 text-emerald-600 dark:text-emerald-400 border border-emerald-500/30'
                        : 'bg-amber-500/15 text-amber-600 dark:text-amber-400 border border-amber-500/30'
                    }`}
                  >
                    {relForm.is_canon ? 'Canon Core' : 'Non-Canon / Spin-Off'}
                  </button>
                  <p className="text-[10px] text-slate-400 mt-0.5">Used by Canon-only filter</p>
                </div>

                <div>
                  <label htmlFor={relYearInputId} className="block text-xs font-semibold text-slate-700 dark:text-slate-300 mb-1">
                    Release Year
                  </label>
                  <input
                    id={relYearInputId}
                    type="number"
                    placeholder="2023"
                    value={relForm.season_year}
                    onChange={(e) => setRelForm({ ...relForm, season_year: e.target.value })}
                    className="w-full rounded-lg border border-slate-200 dark:border-slate-700 bg-slate-50 dark:bg-white/[0.03] px-3 py-1.5 text-xs font-mono"
                  />
                </div>

                <div>
                  <label htmlFor={relEpisodesInputId} className="block text-xs font-semibold text-slate-700 dark:text-slate-300 mb-1">
                    Episodes Count
                  </label>
                  <input
                    id={relEpisodesInputId}
                    type="number"
                    placeholder="12"
                    value={relForm.episodes}
                    onChange={(e) => setRelForm({ ...relForm, episodes: e.target.value })}
                    className="w-full rounded-lg border border-slate-200 dark:border-slate-700 bg-slate-50 dark:bg-white/[0.03] px-3 py-1.5 text-xs font-mono"
                  />
                </div>

                <div className="sm:col-span-2">
                  <label htmlFor={relCoverInputId} className="block text-xs font-semibold text-slate-700 dark:text-slate-300 mb-1">
                    Cover Image URL
                  </label>
                  <input
                    id={relCoverInputId}
                    placeholder="https://..."
                    value={relForm.cover_image}
                    onChange={(e) => setRelForm({ ...relForm, cover_image: e.target.value })}
                    className="w-full rounded-lg border border-slate-200 dark:border-slate-700 bg-slate-50 dark:bg-white/[0.03] px-3 py-1.5 text-xs font-mono"
                  />
                </div>

                <div className="sm:col-span-2">
                  <label htmlFor={relUrlInputId} className="block text-xs font-semibold text-slate-700 dark:text-slate-300 mb-1">
                    External / Details URL
                  </label>
                  <input
                    id={relUrlInputId}
                    placeholder="https://anilist.co/anime/... or anitrack URL"
                    value={relForm.url}
                    onChange={(e) => setRelForm({ ...relForm, url: e.target.value })}
                    className="w-full rounded-lg border border-slate-200 dark:border-slate-700 bg-slate-50 dark:bg-white/[0.03] px-3 py-1.5 text-xs font-mono"
                  />
                </div>
              </div>

              <div className="flex items-center justify-end gap-2.5 pt-3 border-t border-slate-100 dark:border-white/5">
                <button
                  type="button"
                  onClick={() => setShowRelationModal(false)}
                  className="px-4 py-2 rounded-xl text-xs font-semibold text-slate-600 dark:text-slate-400 hover:bg-slate-100 dark:hover:bg-white/5 transition"
                >
                  Cancel
                </button>
                <button
                  type="submit"
                  disabled={saveRelationMutation.isPending || !relForm.title.trim()}
                  className="px-4 py-2 rounded-xl bg-orange-600 hover:bg-orange-500 disabled:opacity-50 text-white text-xs font-semibold transition shadow-xs"
                >
                  {saveRelationMutation.isPending ? 'Saving...' : editingRelIndex !== null ? 'Update Relation' : 'Attach Relation'}
                </button>
              </div>
            </form>
          </div>
        </div>
      )}
    </div>
  );
}
