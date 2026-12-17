import { useState, useEffect, useId, useRef } from 'react';
import { createPortal } from 'react-dom';
import { useMutation, useQueryClient } from '@tanstack/react-query';
import { useDialogAccessibility } from '@/hooks/useDialogAccessibility';
import { adminApi } from '@/lib/api';
import {
  CONTINUATION_VERIFICATION_SOURCES,
  isValidHttpUrl,
  splitCsvList,
} from '@/lib/catalogParity';
import { extractErrorMessage } from '@/lib/errorUtils';
import { CustomSelect } from './CustomDropdown';
import {
  IconCheckCircle,
  IconLoader,
  IconPlus,
  IconUpload,
  IconX,
  IconXCircle,
} from './MinimalistIcons';
import { AppButton } from './ui';
import type { BulkImportResponse } from '@/types/admin';

interface DraftRelation {
  relation: string;
  title: string;
  type: string;
  season_year?: number;
  story_order_weight: number;
  is_canon: boolean;
}

const INITIAL_CREATE_FORM = {
  title_romaji: '',
  title_english: '',
  title_native: '',
  format: 'TV',
  status: 'FINISHED',
  season: '',
  season_year: '',
  start_date: '',
  end_date: '',
  episodes: '',
  duration: '',
  avg_score: '',
  imdb_id: '',
  imdb_rating: '',
  cover_image_large: '',
  banner_image: '',
  genres: 'Action, Adventure',
  tags: '',
  studios: '',
  description: '',
  manga_source_type: '',
  manga_start_chapter: '',
  manga_start_volume: '',
  manga_adapted_range: '',
  manga_adaptation_notes: '',
  manga_skipped_notes: '',
  manga_read_url: '',
  manga_source_anilist_id: '',
  manga_verification_source: 'admin_verified',
};

export function CreateAnimeModal({
  open,
  onClose,
  onToast,
}: {
  open: boolean;
  onClose: () => void;
  onToast: (msg: string, type?: 'success' | 'error') => void;
}) {
  const qc = useQueryClient();
  const [form, setForm] = useState(INITIAL_CREATE_FORM);
  const [relations, setRelations] = useState<DraftRelation[]>([]);
  const [relRelation, setRelRelation] = useState('SEQUEL');
  const [relTitle, setRelTitle] = useState('');
  const [relType, setRelType] = useState('TV');
  const [relYear, setRelYear] = useState('');
  const [relOrderWeight, setRelOrderWeight] = useState('1');
  const [relIsCanon, setRelIsCanon] = useState(true);

  const handleAddRelation = () => {
    if (!relTitle.trim()) return;
    setRelations((prev) => [
      ...prev,
      {
        relation: relRelation,
        title: relTitle.trim(),
        type: relType,
        season_year: relYear ? Number(relYear) : undefined,
        story_order_weight: Number(relOrderWeight) || 0,
        is_canon: relIsCanon,
      },
    ]);
    setRelTitle('');
  };

  const handleRemoveRelation = (idx: number) => {
    setRelations((prev) => prev.filter((_, i) => i !== idx));
  };

  const mutation = useMutation({
    mutationFn: () => {
      if (!isValidHttpUrl(form.manga_read_url, false)) {
        throw new Error('Official Read / Source URL must use http:// or https://');
      }
      if (!isValidHttpUrl(form.cover_image_large, true) || !isValidHttpUrl(form.banner_image, true)) {
        throw new Error('Artwork URLs must use http://, https://, or /media/');
      }
      const sourceAnilistRaw = form.manga_source_anilist_id.trim();
      const sourceAnilistId = sourceAnilistRaw ? Number(sourceAnilistRaw) : null;
      if (sourceAnilistRaw && (!Number.isInteger(sourceAnilistId) || (sourceAnilistId ?? 0) < 1)) {
        throw new Error('Manga Source AniList ID must be a positive integer');
      }
      return adminApi.createCustomAnime({
        title_romaji: form.title_romaji.trim(),
        title_english: form.title_english.trim() || null,
        title_native: form.title_native.trim() || null,
        format: form.format,
        status: form.status,
        season: form.season || null,
        season_year: form.season_year ? Number(form.season_year) : null,
        start_date: form.start_date || null,
        end_date: form.end_date || null,
        episodes: form.episodes ? Number(form.episodes) : null,
        duration: form.duration ? Number(form.duration) : null,
        avg_score: form.avg_score ? Number(form.avg_score) : null,
        imdb_id: form.imdb_id.trim() || null,
        imdb_rating: form.imdb_rating ? Number(form.imdb_rating) : null,
        cover_image_large: form.cover_image_large.trim() || null,
        banner_image: form.banner_image.trim() || null,
        description: form.description.trim() || null,
        genres: splitCsvList(form.genres),
        tags: splitCsvList(form.tags),
        studios: splitCsvList(form.studios),
        manga_source_type: form.manga_source_type.trim() || null,
        manga_start_chapter: form.manga_start_chapter.trim() || null,
        manga_start_volume: form.manga_start_volume.trim() || null,
        manga_adapted_range: form.manga_adapted_range.trim() || null,
        manga_adaptation_notes: form.manga_adaptation_notes.trim() || null,
        manga_skipped_notes: form.manga_skipped_notes.trim() || null,
        manga_read_url: form.manga_read_url.trim() || null,
        manga_source_anilist_id: sourceAnilistId,
        manga_verification_source: form.manga_verification_source || 'admin_verified',
        relations: relations.map((r) => ({
          relation: r.relation,
          title: r.title,
          type: r.type,
          season_year: r.season_year,
          story_order_weight: r.story_order_weight,
          is_canon: r.is_canon,
        })),
      });
    },
    onSuccess: () => {
      qc.invalidateQueries({ queryKey: ['admin-catalog'] });
      qc.invalidateQueries({ queryKey: ['admin-catalog-infinite'] });
      qc.invalidateQueries({ queryKey: ['admin-upcoming'] });
      qc.invalidateQueries({ queryKey: ['admin-weekly-schedule'] });
      qc.invalidateQueries({ queryKey: ['admin-analytics-overview'] });
      setForm(INITIAL_CREATE_FORM);
      setRelations([]);
      onToast('Custom anime created!', 'success');
      onClose();
    },
    onError: (err: any) => {
      onToast(extractErrorMessage(err, 'Failed to create anime.'), 'error');
    },
  });

  const uid = useId();
  const dialogRef = useRef<HTMLDivElement>(null);
  useDialogAccessibility({
    isOpen: open,
    onClose,
    containerRef: dialogRef,
  });

  useEffect(() => {
    if (!open) return;
    const prevOverflow = document.body.style.overflow;
    document.body.style.overflow = 'hidden';
    return () => {
      document.body.style.overflow = prevOverflow;
    };
  }, [open]);

  if (!open) return null;

  return createPortal(
    <div
      className="fixed inset-0 z-50 flex items-center justify-center bg-slate-950/60 backdrop-blur-sm p-4 animate-modal-backdrop"
      onMouseDown={(e) => {
        if (e.target === e.currentTarget) onClose();
      }}
    >
      <div
        ref={dialogRef}
        role="dialog"
        aria-modal="true"
        aria-labelledby="create-anime-modal-title"
        tabIndex={-1}
        className="glass-surface-overlay w-full max-w-xl rounded-2xl border border-slate-200 dark:border-white/10 animate-modal-dialog gpu-layer"
      >
        <div className="flex items-center justify-between border-b border-slate-200/80 dark:border-white/10 px-4 sm:px-6 py-3.5 sm:py-4">
          <h3 id="create-anime-modal-title" className="text-base font-bold">Create Custom Anime</h3>
          <AppButton type="button" variant="icon" size="sm" onClick={onClose} aria-label="Close create anime dialog">
            <IconX className="h-4 w-4" />
          </AppButton>
        </div>

        <div className="max-h-[75vh] overflow-y-auto p-4 sm:p-6 space-y-4">
          <div className="grid grid-cols-1 gap-3 sm:grid-cols-2">
            <div>
              <label htmlFor={`${uid}-romaji`} className="mb-1 block text-xs font-semibold">Romaji Title *</label>
              <input
                id={`${uid}-romaji`}
                value={form.title_romaji}
                onChange={(e) => setForm({ ...form, title_romaji: e.target.value })}
                className="w-full rounded-lg border border-slate-200 dark:border-slate-700 bg-white dark:bg-slate-900 px-3 py-1.5 text-sm"
              />
            </div>
            <div>
              <label htmlFor={`${uid}-english`} className="mb-1 block text-xs font-semibold">English Title</label>
              <input
                id={`${uid}-english`}
                value={form.title_english}
                onChange={(e) => setForm({ ...form, title_english: e.target.value })}
                className="w-full rounded-lg border border-slate-200 dark:border-slate-700 bg-white dark:bg-slate-900 px-3 py-1.5 text-sm"
              />
            </div>
            <div>
              <label htmlFor={`${uid}-native`} className="mb-1 block text-xs font-semibold">Native Title</label>
              <input
                id={`${uid}-native`}
                value={form.title_native}
                onChange={(e) => setForm({ ...form, title_native: e.target.value })}
                className="w-full rounded-lg border border-slate-200 dark:border-slate-700 bg-white dark:bg-slate-900 px-3 py-1.5 text-sm"
              />
            </div>
            <div>
              <label className="mb-1 block text-xs font-semibold">Format</label>
              <CustomSelect
                value={form.format}
                onChange={(val) => setForm({ ...form, format: val })}
                options={['TV', 'MOVIE', 'OVA', 'ONA', 'SPECIAL'].map((o) => ({ value: o, label: o }))}
                placement="auto"
                size="md"
                className="w-full"
              />
            </div>
            <div>
              <label className="mb-1 block text-xs font-semibold">Status</label>
              <CustomSelect
                value={form.status}
                onChange={(val) => setForm({ ...form, status: val })}
                options={['FINISHED', 'RELEASING', 'NOT_YET_RELEASED', 'CANCELLED', 'HIATUS'].map((o) => ({
                  value: o,
                  label: o,
                }))}
                placement="auto"
                size="md"
                className="w-full"
              />
            </div>
            <div>
              <label className="mb-1 block text-xs font-semibold">Season</label>
              <CustomSelect
                value={form.season}
                onChange={(val) => setForm({ ...form, season: val })}
                options={[
                  { value: '', label: 'Unspecified' },
                  ...['SPRING', 'SUMMER', 'FALL', 'WINTER'].map((o) => ({ value: o, label: o })),
                ]}
                placement="auto"
                size="md"
                className="w-full"
              />
            </div>
            <div>
              <label htmlFor={`${uid}-season-year`} className="mb-1 block text-xs font-semibold">Season Year</label>
              <input
                id={`${uid}-season-year`}
                type="number"
                min={1950}
                max={2035}
                placeholder="2025"
                value={form.season_year}
                onChange={(e) => setForm({ ...form, season_year: e.target.value })}
                className="w-full rounded-lg border border-slate-200 dark:border-slate-700 bg-white dark:bg-slate-900 px-3 py-1.5 text-sm"
              />
            </div>
            <div>
              <label htmlFor={`${uid}-episodes`} className="mb-1 block text-xs font-semibold">Episodes & Duration (mins)</label>
              <div className="flex gap-2">
                <input
                  id={`${uid}-episodes`}
                  type="number"
                  min={1}
                  placeholder="12"
                  value={form.episodes}
                  onChange={(e) => setForm({ ...form, episodes: e.target.value })}
                  className="w-1/2 rounded-lg border border-slate-200 dark:border-slate-700 bg-white dark:bg-slate-900 px-3 py-1.5 text-sm"
                />
                <input
                  aria-label="Duration in minutes"
                  type="number"
                  min={1}
                  placeholder="24"
                  value={form.duration}
                  onChange={(e) => setForm({ ...form, duration: e.target.value })}
                  className="w-1/2 rounded-lg border border-slate-200 dark:border-slate-700 bg-white dark:bg-slate-900 px-3 py-1.5 text-sm"
                />
              </div>
            </div>
            <div className="sm:col-span-2">
              <label htmlFor={`${uid}-avg-score`} className="mb-1 block text-xs font-semibold">Avg Score (0 - 10)</label>
              <input
                id={`${uid}-avg-score`}
                type="number"
                min={0}
                max={10}
                step="0.1"
                placeholder="8.5"
                value={form.avg_score}
                onChange={(e) => setForm({ ...form, avg_score: e.target.value })}
                className="w-full rounded-lg border border-slate-200 dark:border-slate-700 bg-white dark:bg-slate-900 px-3 py-1.5 text-sm"
              />
            </div>

            <div>
              <label htmlFor={`${uid}-start-date`} className="mb-1 block text-xs font-semibold">Release Date (Airing Start)</label>
              <input
                id={`${uid}-start-date`}
                type="date"
                value={form.start_date}
                onChange={(e) => setForm({ ...form, start_date: e.target.value })}
                className="w-full rounded-lg border border-slate-200 dark:border-slate-700 bg-white dark:bg-slate-900 px-3 py-1.5 text-sm"
              />
            </div>
            <div>
              <label htmlFor={`${uid}-end-date`} className="mb-1 block text-xs font-semibold">Conclusion Date (Airing End)</label>
              <input
                id={`${uid}-end-date`}
                type="date"
                value={form.end_date}
                onChange={(e) => setForm({ ...form, end_date: e.target.value })}
                className="w-full rounded-lg border border-slate-200 dark:border-slate-700 bg-white dark:bg-slate-900 px-3 py-1.5 text-sm"
              />
            </div>

            <div>
              <label htmlFor={`${uid}-imdb-id`} className="mb-1 block text-xs font-semibold">IMDb ID</label>
              <input
                id={`${uid}-imdb-id`}
                placeholder="tt0111161"
                value={form.imdb_id}
                onChange={(e) => setForm({ ...form, imdb_id: e.target.value })}
                className="w-full rounded-lg border border-slate-200 dark:border-slate-700 bg-white dark:bg-slate-900 px-3 py-1.5 text-sm font-mono"
              />
            </div>
            <div>
              <label htmlFor={`${uid}-imdb-rating`} className="mb-1 block text-xs font-semibold">IMDb Rating (0 - 10)</label>
              <input
                id={`${uid}-imdb-rating`}
                type="number"
                min={0}
                max={10}
                step="0.1"
                placeholder="8.8"
                value={form.imdb_rating}
                onChange={(e) => setForm({ ...form, imdb_rating: e.target.value })}
                className="w-full rounded-lg border border-slate-200 dark:border-slate-700 bg-white dark:bg-slate-900 px-3 py-1.5 text-sm"
              />
            </div>
          </div>

          <div>
            <label htmlFor={`${uid}-cover-url`} className="mb-1 block text-xs font-semibold">Cover Image URL</label>
            <input
              id={`${uid}-cover-url`}
              value={form.cover_image_large}
              onChange={(e) => setForm({ ...form, cover_image_large: e.target.value })}
              className="w-full rounded-lg border border-slate-200 dark:border-slate-700 bg-white dark:bg-slate-900 px-3 py-1.5 text-sm"
            />
          </div>
          <div>
            <label htmlFor={`${uid}-banner-url`} className="mb-1 block text-xs font-semibold">Banner Image URL</label>
            <input
              id={`${uid}-banner-url`}
              value={form.banner_image}
              onChange={(e) => setForm({ ...form, banner_image: e.target.value })}
              className="w-full rounded-lg border border-slate-200 dark:border-slate-700 bg-white dark:bg-slate-900 px-3 py-1.5 text-sm"
            />
          </div>
          <div>
            <label htmlFor={`${uid}-genres`} className="mb-1 block text-xs font-semibold">Genres (comma-separated)</label>
            <input
              id={`${uid}-genres`}
              value={form.genres}
              onChange={(e) => setForm({ ...form, genres: e.target.value })}
              className="w-full rounded-lg border border-slate-200 dark:border-slate-700 bg-white dark:bg-slate-900 px-3 py-1.5 text-sm"
            />
          </div>
          <div>
            <label htmlFor={`${uid}-tags`} className="mb-1 block text-xs font-semibold">Tags (comma-separated)</label>
            <input
              id={`${uid}-tags`}
              value={form.tags}
              placeholder="Cyberpunk, Time Travel"
              onChange={(e) => setForm({ ...form, tags: e.target.value })}
              className="w-full rounded-lg border border-slate-200 dark:border-slate-700 bg-white dark:bg-slate-900 px-3 py-1.5 text-sm"
            />
          </div>
          <div>
            <label htmlFor={`${uid}-studios`} className="mb-1 block text-xs font-semibold">Studios (comma-separated)</label>
            <input
              id={`${uid}-studios`}
              value={form.studios}
              placeholder="ufotable, MAPPA"
              onChange={(e) => setForm({ ...form, studios: e.target.value })}
              className="w-full rounded-lg border border-slate-200 dark:border-slate-700 bg-white dark:bg-slate-900 px-3 py-1.5 text-sm"
            />
          </div>
          <div>
            <label htmlFor={`${uid}-description`} className="mb-1 block text-xs font-semibold">Synopsis</label>
            <textarea
              id={`${uid}-description`}
              rows={3}
              value={form.description}
              onChange={(e) => setForm({ ...form, description: e.target.value })}
              className="w-full rounded-lg border border-slate-200 dark:border-slate-700 bg-white dark:bg-slate-900 px-3 py-1.5 text-sm"
            />
          </div>

          {/* Manga / Source Adaptation Bridge */}
          <div className="rounded-xl border border-slate-200 dark:border-slate-800 bg-slate-50/60 dark:bg-slate-900/40 p-4 space-y-3">
            <h4 className="text-xs font-bold uppercase tracking-wider text-slate-600 dark:text-slate-400">
              Source Adaptation Bridge (Where Anime Left Off)
            </h4>
            <div className="grid grid-cols-1 gap-3 sm:grid-cols-3">
              <div>
                <label className="mb-1 block text-xs font-semibold">Source Type</label>
                <CustomSelect
                  value={form.manga_source_type}
                  onChange={(val) => setForm({ ...form, manga_source_type: val })}
                  options={[
                    { value: '', label: 'Unspecified' },
                    ...['Manga', 'Light Novel', 'Webtoon', 'Visual Novel', 'Original'].map((o) => ({ value: o, label: o })),
                  ]}
                  placement="auto"
                  size="md"
                  className="w-full"
                />
              </div>
              <div>
                <label htmlFor={`${uid}-manga-ch`} className="mb-1 block text-xs font-semibold">Start Chapter</label>
                <input
                  id={`${uid}-manga-ch`}
                  placeholder="e.g. 102 or Ch. 45"
                  value={form.manga_start_chapter}
                  onChange={(e) => setForm({ ...form, manga_start_chapter: e.target.value })}
                  className="w-full rounded-lg border border-slate-200 dark:border-slate-700 bg-white dark:bg-slate-900 px-3 py-1.5 text-sm"
                />
              </div>
              <div>
                <label htmlFor={`${uid}-manga-vol`} className="mb-1 block text-xs font-semibold">Start Volume</label>
                <input
                  id={`${uid}-manga-vol`}
                  placeholder="e.g. Vol. 12"
                  value={form.manga_start_volume}
                  onChange={(e) => setForm({ ...form, manga_start_volume: e.target.value })}
                  className="w-full rounded-lg border border-slate-200 dark:border-slate-700 bg-white dark:bg-slate-900 px-3 py-1.5 text-sm"
                />
              </div>
              <div>
                <label htmlFor={`${uid}-manga-range`} className="mb-1 block text-xs font-semibold">Adapted Range</label>
                <input
                  id={`${uid}-manga-range`}
                  placeholder="e.g. Ch. 1–101"
                  value={form.manga_adapted_range}
                  onChange={(e) => setForm({ ...form, manga_adapted_range: e.target.value })}
                  className="w-full rounded-lg border border-slate-200 dark:border-slate-700 bg-white dark:bg-slate-900 px-3 py-1.5 text-sm"
                />
              </div>
              <div>
                <label htmlFor={`${uid}-manga-anilist`} className="mb-1 block text-xs font-semibold">Source AniList ID</label>
                <input
                  id={`${uid}-manga-anilist`}
                  type="number"
                  min={1}
                  placeholder="e.g. 30011"
                  value={form.manga_source_anilist_id}
                  onChange={(e) => setForm({ ...form, manga_source_anilist_id: e.target.value })}
                  className="w-full rounded-lg border border-slate-200 dark:border-slate-700 bg-white dark:bg-slate-900 px-3 py-1.5 text-sm"
                />
              </div>
              <div>
                <label className="mb-1 block text-xs font-semibold">Continuation Verification</label>
                <CustomSelect
                  value={form.manga_verification_source}
                  onChange={(val) => setForm({ ...form, manga_verification_source: val })}
                  options={CONTINUATION_VERIFICATION_SOURCES.map((s) => ({
                    value: s,
                    label: s.replace('_', ' '),
                  }))}
                  placement="auto"
                  size="md"
                  className="w-full"
                />
              </div>
              <div className="sm:col-span-3">
                <label htmlFor={`${uid}-manga-url`} className="mb-1 block text-xs font-semibold">Official Read / Source URL</label>
                <input
                  id={`${uid}-manga-url`}
                  placeholder="https://viz.com/shonenjump/..."
                  value={form.manga_read_url}
                  onChange={(e) => setForm({ ...form, manga_read_url: e.target.value })}
                  className="w-full rounded-lg border border-slate-200 dark:border-slate-700 bg-white dark:bg-slate-900 px-3 py-1.5 text-sm"
                />
              </div>
              <div className="sm:col-span-3">
                <label htmlFor={`${uid}-manga-notes`} className="mb-1 block text-xs font-semibold">Adaptation Notes</label>
                <textarea
                  id={`${uid}-manga-notes`}
                  rows={2}
                  placeholder="e.g. Covers Prologue through Shibuya Incident..."
                  value={form.manga_adaptation_notes}
                  onChange={(e) => setForm({ ...form, manga_adaptation_notes: e.target.value })}
                  className="w-full rounded-lg border border-slate-200 dark:border-slate-700 bg-white dark:bg-slate-900 px-3 py-1.5 text-sm"
                />
              </div>
              <div className="sm:col-span-3">
                <label htmlFor={`${uid}-manga-skipped`} className="mb-1 block text-xs font-semibold">Skipped / Divergence Notes</label>
                <textarea
                  id={`${uid}-manga-skipped`}
                  rows={2}
                  placeholder="Chapters, light novel volumes, or side stories skipped by the anime"
                  value={form.manga_skipped_notes}
                  onChange={(e) => setForm({ ...form, manga_skipped_notes: e.target.value })}
                  className="w-full rounded-lg border border-slate-200 dark:border-slate-700 bg-white dark:bg-slate-900 px-3 py-1.5 text-sm"
                />
              </div>
            </div>
          </div>

          {/* Franchise Watch Order & Relations */}
          <div className="rounded-xl border border-slate-200 dark:border-slate-800 bg-slate-50/60 dark:bg-slate-900/40 p-4 space-y-3">
            <div className="flex items-center justify-between">
              <div>
                <h4 className="text-xs font-bold uppercase tracking-wider text-slate-600 dark:text-slate-400">
                  Franchise Watch Order &amp; Relations ({relations.length})
                </h4>
                <p className="text-[11px] text-slate-400 mt-0.5">
                  Link related prequels, sequels, or side stories and configure watch order weights &amp; canon status.
                </p>
              </div>
            </div>

            {/* Add Relation Row */}
            <div className="rounded-lg border border-slate-200 dark:border-slate-800 bg-white dark:bg-slate-950 p-3 space-y-3">
              <div className="grid grid-cols-1 sm:grid-cols-12 gap-2.5">
                <div className="sm:col-span-3">
                  <label className="block text-[10px] font-semibold text-slate-500 mb-1">Relation Type</label>
                  <CustomSelect
                    value={relRelation}
                    onChange={(val) => setRelRelation(val)}
                    options={['PREQUEL', 'SEQUEL', 'PARENT', 'SIDE_STORY', 'SPIN_OFF', 'ALTERNATIVE', 'OTHER'].map((o) => ({
                      value: o,
                      label: o,
                    }))}
                    placement="auto"
                    size="sm"
                    className="w-full"
                  />
                </div>
                <div className="sm:col-span-5">
                  <label htmlFor={`${uid}-rel-title`} className="block text-[10px] font-semibold text-slate-500 mb-1">Related Title *</label>
                  <input
                    id={`${uid}-rel-title`}
                    placeholder="e.g. Demon Slayer Season 2"
                    value={relTitle}
                    onChange={(e) => setRelTitle(e.target.value)}
                    className="w-full rounded-lg border border-slate-200 dark:border-slate-700 bg-white dark:bg-slate-900 px-2.5 py-1.5 text-xs"
                  />
                </div>
                <div className="sm:col-span-2">
                  <label className="block text-[10px] font-semibold text-slate-500 mb-1">Format</label>
                  <CustomSelect
                    value={relType}
                    onChange={(val) => setRelType(val)}
                    options={['TV', 'MOVIE', 'OVA', 'ONA', 'SPECIAL'].map((o) => ({
                      value: o,
                      label: o,
                    }))}
                    placement="auto"
                    size="sm"
                    className="w-full"
                  />
                </div>
                <div className="sm:col-span-2">
                  <label htmlFor={`${uid}-rel-year`} className="block text-[10px] font-semibold text-slate-500 mb-1">Release Year</label>
                  <input
                    id={`${uid}-rel-year`}
                    type="number"
                    placeholder="2023"
                    value={relYear}
                    onChange={(e) => setRelYear(e.target.value)}
                    className="w-full rounded-lg border border-slate-200 dark:border-slate-700 bg-white dark:bg-slate-900 px-2 py-1.5 text-xs text-center font-mono"
                  />
                </div>
              </div>

              <div className="flex flex-wrap items-center justify-between gap-3 pt-1">
                <div className="flex items-center gap-4">
                  <div className="flex items-center gap-1.5">
                    <label htmlFor={`${uid}-rel-weight`} className="text-[10px] font-semibold text-slate-500">Story Order Weight:</label>
                    <input
                      id={`${uid}-rel-weight`}
                      type="number"
                      value={relOrderWeight}
                      onChange={(e) => setRelOrderWeight(e.target.value)}
                      className="w-14 rounded border border-slate-200 dark:border-slate-700 bg-white dark:bg-slate-900 px-1.5 py-1 text-xs text-center font-mono"
                    />
                  </div>
                  <div className="flex items-center gap-2">
                    <label className="text-[10px] font-semibold text-slate-500">Canon:</label>
                    <button
                      type="button"
                      onClick={() => setRelIsCanon(!relIsCanon)}
                      className={`px-2 py-0.5 rounded text-[10px] font-bold uppercase transition ${
                        relIsCanon
                          ? 'bg-emerald-500/15 text-emerald-600 dark:text-emerald-400 border border-emerald-500/30'
                          : 'bg-amber-500/15 text-amber-600 dark:text-amber-400 border border-amber-500/30'
                      }`}
                    >
                      {relIsCanon ? 'Canon Core' : 'Non-Canon / Spin-Off'}
                    </button>
                  </div>
                </div>

                <AppButton
                  type="button"
                  size="sm"
                  onClick={handleAddRelation}
                  disabled={!relTitle.trim()}
                  leftIcon={<IconPlus className="h-3 w-3" />}
                >
                  Attach Relation
                </AppButton>
              </div>
            </div>

            {/* List of Added Relations */}
            {relations.length > 0 && (
              <div className="space-y-2 pt-1">
                {relations.map((r, idx) => (
                  <div
                    key={idx}
                    className="flex items-center justify-between gap-2.5 rounded-lg border border-slate-200 dark:border-slate-800 bg-white dark:bg-slate-950 px-3 py-2 text-xs"
                  >
                    <div className="flex items-center gap-2 min-w-0">
                      <span className="rounded bg-amber-500/15 px-1.5 py-0.5 text-[10px] font-bold uppercase text-amber-600 dark:text-amber-400 shrink-0">
                        {r.relation}
                      </span>
                      <span
                        className={`rounded px-1.5 py-0.5 text-[10px] font-bold uppercase shrink-0 ${
                          r.is_canon
                            ? 'bg-emerald-500/15 text-emerald-600 dark:text-emerald-400'
                            : 'bg-amber-500/15 text-amber-600 dark:text-amber-400'
                        }`}
                      >
                        {r.is_canon ? 'Canon' : 'Non-Canon'}
                      </span>
                      <span className="rounded bg-slate-100 dark:bg-slate-800 px-1.5 py-0.5 text-[10px] font-mono text-slate-500 shrink-0">
                        Order #{r.story_order_weight}
                      </span>
                      <span className="truncate font-medium text-slate-800 dark:text-slate-200">
                        {r.title}
                      </span>
                      {r.season_year && (
                        <span className="text-[10px] text-slate-400 font-mono shrink-0">
                          ({r.season_year})
                        </span>
                      )}
                    </div>
                    <button
                      type="button"
                      aria-label={`Remove relation ${r.title}`}
                      onClick={() => handleRemoveRelation(idx)}
                      className="p-1 rounded text-slate-400 hover:text-rose-500 hover:bg-rose-500/10 transition shrink-0"
                    >
                      <IconX className="h-3.5 w-3.5" />
                    </button>
                  </div>
                ))}
              </div>
            )}
          </div>
        </div>

        <div className="flex flex-col-reverse sm:flex-row sm:justify-end gap-2 border-t border-slate-200/80 dark:border-white/10 px-4 sm:px-6 py-3">
          <AppButton type="button" variant="ghost" size="sm" onClick={onClose} className="w-full sm:w-auto">
            Cancel
          </AppButton>
          <AppButton
            type="button"
            size="sm"
            disabled={!form.title_romaji.trim() || mutation.isPending}
            onClick={() => mutation.mutate()}
            isLoading={mutation.isPending}
            leftIcon={!mutation.isPending ? <IconPlus className="h-3.5 w-3.5" /> : undefined}
            className="w-full sm:w-auto"
          >
            Create Anime
          </AppButton>
        </div>
      </div>
    </div>,
    document.body
  );
}

export function BulkImportModal({
  open,
  onClose,
  onToast,
}: {
  open: boolean;
  onClose: () => void;
  onToast: (msg: string, type?: 'success' | 'error') => void;
}) {
  const qc = useQueryClient();
  const [rawIds, setRawIds] = useState('');
  const [report, setReport] = useState<BulkImportResponse | null>(null);

  const mutation = useMutation({
    mutationFn: () => {
      const ids = rawIds
        .split(/[\s,]+/)
        .map((x) => parseInt(x.trim(), 10))
        .filter((n) => !Number.isNaN(n) && n > 0);
      return adminApi.bulkImportAniList(ids);
    },
    onSuccess: (res) => {
      setReport(res);
      qc.invalidateQueries({ queryKey: ['admin-catalog'] });
      qc.invalidateQueries({ queryKey: ['admin-catalog-infinite'] });
      qc.invalidateQueries({ queryKey: ['admin-upcoming'] });
      qc.invalidateQueries({ queryKey: ['admin-weekly-schedule'] });
      qc.invalidateQueries({ queryKey: ['admin-analytics-overview'] });
      onToast(`Imported ${res.imported_count}/${res.total_requested} items.`, 'success');
    },
    onError: (err: any) => {
      onToast(extractErrorMessage(err, 'Bulk import failed.'), 'error');
    },
  });

  const bulkDialogRef = useRef<HTMLDivElement>(null);
  const bulkIdsInputId = useId();
  useDialogAccessibility({
    isOpen: open,
    onClose,
    containerRef: bulkDialogRef,
  });

  useEffect(() => {
    if (!open) return;
    const prevOverflow = document.body.style.overflow;
    document.body.style.overflow = 'hidden';
    return () => {
      document.body.style.overflow = prevOverflow;
    };
  }, [open]);

  if (!open) return null;

  return createPortal(
    <div
      className="fixed inset-0 z-50 flex items-center justify-center bg-slate-950/60 backdrop-blur-sm p-4 animate-modal-backdrop"
      onMouseDown={(e) => {
        if (e.target === e.currentTarget) onClose();
      }}
    >
      <div
        ref={bulkDialogRef}
        role="dialog"
        aria-modal="true"
        aria-labelledby="bulk-import-modal-title"
        tabIndex={-1}
        className="glass-surface-overlay w-full max-w-lg rounded-2xl border border-slate-200 dark:border-white/10 animate-modal-dialog gpu-layer"
      >
        <div className="flex items-center justify-between border-b border-slate-200/80 dark:border-white/10 px-4 sm:px-6 py-3.5 sm:py-4">
          <h3 id="bulk-import-modal-title" className="text-base font-bold">Bulk Import from AniList</h3>
          <AppButton type="button" variant="icon" size="sm" onClick={onClose} aria-label="Close bulk import dialog">
            <IconX className="h-4 w-4" />
          </AppButton>
        </div>

        <div className="p-4 sm:p-6 space-y-4">
          <p className="text-xs text-slate-500">
            Paste up to 50 AniList media IDs separated by commas, spaces, or newlines (e.g.{' '}
            <code className="font-mono text-orange-600 dark:text-orange-400">154587, 16498, 5114</code>).
          </p>
          <textarea
            id={bulkIdsInputId}
            aria-label="AniList media IDs to import"
            rows={4}
            placeholder="154587, 16498, 5114..."
            value={rawIds}
            onChange={(e) => setRawIds(e.target.value)}
            className="w-full rounded-lg border border-slate-200 dark:border-slate-700 bg-white dark:bg-slate-900 p-3 font-mono text-xs focus:border-orange-500 focus:outline-none"
          />

          {report && (
            <div className="max-h-48 overflow-y-auto rounded-lg border border-slate-200 dark:border-slate-800 p-3 space-y-1.5">
              <div className="text-xs font-bold mb-2">
                Result: <span className="text-emerald-500">{report.imported_count} imported</span>,{' '}
                <span className="text-rose-500">{report.failed_count} failed</span>
              </div>
              {report.results.map((r) => (
                <div key={r.anilist_id} className="flex items-center justify-between text-xs">
                  <span className="font-mono">AL#{r.anilist_id} {r.title ? `— ${r.title}` : ''}</span>
                  {r.status === 'imported' ? (
                    <IconCheckCircle className="h-3.5 w-3.5 text-emerald-500" />
                  ) : (
                    <span className="flex items-center gap-1 text-rose-500">
                      <IconXCircle className="h-3.5 w-3.5" /> {r.error}
                    </span>
                  )}
                </div>
              ))}
            </div>
          )}
        </div>

        <div className="flex flex-col-reverse sm:flex-row sm:justify-end gap-2 border-t border-slate-200/80 dark:border-white/10 px-4 sm:px-6 py-3">
          <AppButton type="button" variant="ghost" size="sm" onClick={onClose} className="w-full sm:w-auto">
            Close
          </AppButton>
          <AppButton
            type="button"
            size="sm"
            disabled={!rawIds.trim() || mutation.isPending}
            onClick={() => mutation.mutate()}
            isLoading={mutation.isPending}
            leftIcon={mutation.isPending ? <IconLoader className="h-3.5 w-3.5 animate-spin" /> : <IconUpload className="h-3.5 w-3.5" />}
            className="w-full sm:w-auto"
          >
            Start Import
          </AppButton>
        </div>
      </div>
    </div>,
    document.body
  );
}
