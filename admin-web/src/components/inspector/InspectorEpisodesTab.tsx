import { useState } from 'react';
import { useMutation, useQueryClient } from '@tanstack/react-query';
import { IconPlus, IconTrash } from '../MinimalistIcons';
import { adminApi } from '@/lib/api';
import {
  CANON_TYPES,
  formatCanonTypeLabel,
  getCanonBadgeClass,
  isValidHttpUrl,
  type CanonType,
} from '@/lib/catalogParity';
import { extractErrorMessage } from '@/lib/errorUtils';
import type { AnimeDetail } from '@/types/admin';
import { CustomSelect } from '../CustomDropdown';
import { useConfirm } from '../ConfirmModal';
import { Field } from './InspectorFormFields';

interface InspectorEpisodesTabProps {
  animeId: number;
  detail: AnimeDetail;
  onToast: (msg: string, type?: 'success' | 'error') => void;
}

export function InspectorEpisodesTab({
  animeId,
  detail,
  onToast,
}: InspectorEpisodesTabProps) {
  const qc = useQueryClient();
  const confirm = useConfirm();
  const [epForm, setEpForm] = useState({
    number: '',
    title: '',
    air_date: '',
    thumbnail_url: '',
    canon_type: 'canon' as CanonType,
    is_filler: false,
    is_recap: false,
  });

  const epMutation = useMutation({
    mutationFn: () => {
      if (!isValidHttpUrl(epForm.thumbnail_url, true)) {
        throw new Error('Episode thumbnail URL must use http://, https://, or /media/');
      }
      const isFiller = epForm.is_filler || epForm.canon_type === 'filler';
      const isRecap = epForm.is_recap || epForm.canon_type === 'recap';
      return adminApi.upsertEpisode(animeId, {
        number: Number(epForm.number),
        title: epForm.title.trim() || null,
        air_date: epForm.air_date || null,
        thumbnail_url: epForm.thumbnail_url.trim() || null,
        canon_type: epForm.canon_type,
        is_filler: isFiller,
        is_recap: isRecap,
      });
    },
    onSuccess: () => {
      setEpForm({
        number: '',
        title: '',
        air_date: '',
        thumbnail_url: '',
        canon_type: 'canon',
        is_filler: false,
        is_recap: false,
      });
      qc.invalidateQueries({ queryKey: ['admin-anime-detail', animeId] });
      onToast('Episode saved.', 'success');
    },
    onError: (err: unknown) => onToast(extractErrorMessage(err, 'Could not save episode.'), 'error'),
  });

  const deleteEpMutation = useMutation({
    mutationFn: (epId: number) => adminApi.deleteEpisode(animeId, epId),
    onSuccess: () => {
      qc.invalidateQueries({ queryKey: ['admin-anime-detail', animeId] });
      onToast('Episode removed.', 'success');
    },
  });

  return (
    <div className="space-y-5">
      {detail.canon_breakdown && (
        <div className="rounded-xl border border-slate-200 dark:border-slate-800 bg-slate-50/70 dark:bg-slate-900/40 p-3 flex flex-wrap items-center gap-2 text-[11px]">
          <span className="font-bold uppercase tracking-wider text-slate-500 mr-1">
            Canon Breakdown ({detail.canon_breakdown.total_episodes} eps):
          </span>
          <span className="rounded px-2 py-0.5 font-mono font-semibold bg-emerald-500/15 text-emerald-600 dark:text-emerald-400">
            Canon {detail.canon_breakdown.canon_count}
          </span>
          <span className="rounded px-2 py-0.5 font-mono font-semibold bg-sky-500/15 text-sky-600 dark:text-sky-400">
            Mixed {detail.canon_breakdown.mixed_canon_count}
          </span>
          <span className="rounded px-2 py-0.5 font-mono font-semibold bg-indigo-500/15 text-indigo-600 dark:text-indigo-400">
            Anime Canon {detail.canon_breakdown.anime_canon_count}
          </span>
          <span className="rounded px-2 py-0.5 font-mono font-semibold bg-amber-500/15 text-amber-600 dark:text-amber-400">
            Filler {detail.canon_breakdown.filler_count}
          </span>
          <span className="rounded px-2 py-0.5 font-mono font-semibold bg-orange-500/15 text-orange-600 dark:text-orange-400">
            Recap {detail.canon_breakdown.recap_count}
          </span>
          <span className="ml-auto font-mono text-slate-500">
            {detail.canon_breakdown.filler_percentage.toFixed(1)}% filler
          </span>
        </div>
      )}

      <div className="rounded-xl border border-slate-200 dark:border-slate-800 bg-slate-50 dark:bg-slate-900/50 p-4 space-y-3">
        <h4 className="text-xs font-bold uppercase tracking-wider text-slate-500">
          Add / Upsert Episode
        </h4>
        <div className="grid grid-cols-1 gap-3 sm:grid-cols-3">
          <Field
            label="Episode # *"
            type="number"
            value={epForm.number}
            onChange={(v) => setEpForm({ ...epForm, number: v })}
          />
          <div className="sm:col-span-2">
            <Field
              label="Episode Title"
              value={epForm.title}
              onChange={(v) => setEpForm({ ...epForm, title: v })}
            />
          </div>
          <Field
            label="Air Date (YYYY-MM-DD)"
            value={epForm.air_date}
            onChange={(v) => setEpForm({ ...epForm, air_date: v })}
          />
          <div className="sm:col-span-2">
            <Field
              label="Thumbnail URL"
              value={epForm.thumbnail_url}
              onChange={(v) => setEpForm({ ...epForm, thumbnail_url: v })}
            />
          </div>
          <div>
            <label className="mb-1.5 block text-xs font-semibold text-slate-600 dark:text-slate-300">
              Canon Classification
            </label>
            <CustomSelect
              value={epForm.canon_type}
              onChange={(val) =>
                setEpForm({
                  ...epForm,
                  canon_type: val as CanonType,
                  is_filler: val === 'filler',
                  is_recap: val === 'recap',
                })
              }
              options={CANON_TYPES.map((ct) => ({
                value: ct,
                label: formatCanonTypeLabel(ct),
              }))}
              placement="auto"
              size="md"
              className="w-full"
            />
          </div>
        </div>
        <div className="flex items-center justify-between pt-1">
          <div className="flex items-center gap-4 text-xs">
            <label className="flex items-center gap-1.5 font-medium">
              <input
                type="checkbox"
                checked={epForm.is_filler}
                onChange={(e) =>
                  setEpForm({
                    ...epForm,
                    is_filler: e.target.checked,
                    canon_type: e.target.checked
                      ? 'filler'
                      : epForm.canon_type === 'filler'
                        ? 'canon'
                        : epForm.canon_type,
                  })
                }
              />
              Filler
            </label>
            <label className="flex items-center gap-1.5 font-medium">
              <input
                type="checkbox"
                checked={epForm.is_recap}
                onChange={(e) =>
                  setEpForm({
                    ...epForm,
                    is_recap: e.target.checked,
                    canon_type: e.target.checked
                      ? 'recap'
                      : epForm.canon_type === 'recap'
                        ? 'canon'
                        : epForm.canon_type,
                  })
                }
              />
              Recap
            </label>
          </div>
          <button
            type="button"
            disabled={!epForm.number || epMutation.isPending}
            onClick={() => epMutation.mutate()}
            className="inline-flex items-center gap-1.5 rounded-lg bg-amber-500 px-3 py-1.5 text-xs font-semibold text-slate-950 hover:bg-amber-400 disabled:opacity-50"
          >
            <IconPlus className="h-3.5 w-3.5" /> Save Episode
          </button>
        </div>
      </div>

      <div className="divide-y divide-slate-200 dark:divide-slate-800 rounded-xl border border-slate-200 dark:border-slate-800">
        {detail.episodes_list.length === 0 ? (
          <p className="p-6 text-center text-xs text-slate-400">
            No episode guide entries recorded yet.
          </p>
        ) : (
          detail.episodes_list.map((ep) => {
            const effectiveCanon =
              ep.canon_type || (ep.is_filler ? 'filler' : ep.is_recap ? 'recap' : 'canon');
            return (
              <div key={ep.id} className="flex items-center justify-between px-4 py-2.5 text-sm">
                <div className="flex items-center gap-3 min-w-0">
                  <span className="rounded bg-slate-100 dark:bg-slate-800 px-2 py-0.5 font-mono text-xs font-bold">
                    E{ep.number}
                  </span>
                  <div className="min-w-0">
                    <div className="truncate font-medium">
                      {ep.title || `Episode ${ep.number}`}
                    </div>
                    <div className="flex flex-wrap items-center gap-1.5 text-[11px] text-slate-400">
                      <span>{ep.air_date || 'No air date'}</span>
                      <span
                        className={`rounded px-1.5 py-0.5 text-[9px] font-bold uppercase tracking-wider border ${getCanonBadgeClass(
                          effectiveCanon
                        )}`}
                      >
                        {formatCanonTypeLabel(effectiveCanon)}
                      </span>
                    </div>
                  </div>
                </div>
                <button
                  type="button"
                  onClick={async () => {
                    const ok = await confirm({
                      title: 'Delete Episode?',
                      message: `Remove Episode ${ep.number}${ep.title ? ` ("${ep.title}")` : ''}?`,
                      confirmLabel: 'Delete Episode',
                      variant: 'danger',
                    });
                    if (ok) deleteEpMutation.mutate(ep.id);
                  }}
                  className="rounded p-1.5 text-slate-400 hover:bg-rose-500/10 hover:text-rose-500"
                  aria-label={`Delete episode ${ep.number}`}
                >
                  <IconTrash className="h-4 w-4" />
                </button>
              </div>
            );
          })
        )}
      </div>
    </div>
  );
}
