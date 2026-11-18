import { useState, useEffect } from 'react';
import { useMutation, useQueryClient } from '@tanstack/react-query';
import { CheckCircle2, Loader2, Plus, Upload, X, XCircle } from 'lucide-react';
import { adminApi } from '@/lib/api';
import { CustomSelect } from './CustomDropdown';
import type { BulkImportResponse } from '@/types/admin';

const INITIAL_CREATE_FORM = {
  title_romaji: '',
  title_english: '',
  title_native: '',
  format: 'TV',
  status: 'FINISHED',
  season: '',
  season_year: '',
  episodes: '',
  duration: '',
  avg_score: '',
  cover_image_large: '',
  banner_image: '',
  genres: 'Action, Adventure',
  tags: '',
  studios: '',
  description: '',
};

const splitCsv = (raw: string) =>
  raw
    .split(',')
    .map((item) => item.trim())
    .filter(Boolean);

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

  const mutation = useMutation({
    mutationFn: () =>
      adminApi.createCustomAnime({
        title_romaji: form.title_romaji.trim(),
        title_english: form.title_english.trim() || null,
        title_native: form.title_native.trim() || null,
        format: form.format,
        status: form.status,
        season: form.season || null,
        season_year: form.season_year ? Number(form.season_year) : null,
        episodes: form.episodes ? Number(form.episodes) : null,
        duration: form.duration ? Number(form.duration) : null,
        avg_score: form.avg_score ? Number(form.avg_score) : null,
        cover_image_large: form.cover_image_large.trim() || null,
        banner_image: form.banner_image.trim() || null,
        description: form.description.trim() || null,
        genres: splitCsv(form.genres),
        tags: splitCsv(form.tags),
        studios: splitCsv(form.studios),
      }),
    onSuccess: () => {
      qc.invalidateQueries({ queryKey: ['admin-anime'] });
      qc.invalidateQueries({ queryKey: ['admin-analytics'] });
      setForm(INITIAL_CREATE_FORM);
      onToast('Custom anime created!', 'success');
      onClose();
    },
    onError: (err: any) => {
      onToast(err?.response?.data?.detail || 'Failed to create anime.', 'error');
    },
  });

  useEffect(() => {
    if (!open) return;
    const handleKeyDown = (e: KeyboardEvent) => {
      if (e.key === 'Escape') {
        e.preventDefault();
        onClose();
      }
    };
    const prevOverflow = document.body.style.overflow;
    document.body.style.overflow = 'hidden';
    window.addEventListener('keydown', handleKeyDown);
    return () => {
      document.body.style.overflow = prevOverflow;
      window.removeEventListener('keydown', handleKeyDown);
    };
  }, [open, onClose]);

  if (!open) return null;

  return (
    <div
      className="fixed inset-0 z-50 flex items-center justify-center bg-slate-950/60 backdrop-blur-sm p-4 animate-modal-backdrop gpu-layer"
      onClick={onClose}
    >
      <div
        role="dialog"
        aria-modal="true"
        aria-labelledby="create-anime-modal-title"
        className="w-full max-w-xl rounded-2xl border border-slate-200 dark:border-slate-800 bg-white dark:bg-[#0d111a] shadow-2xl animate-modal-dialog gpu-layer"
        onClick={(e) => e.stopPropagation()}
      >
        <div className="flex items-center justify-between border-b border-slate-200 dark:border-slate-800 px-4 sm:px-6 py-3.5 sm:py-4">
          <h3 id="create-anime-modal-title" className="text-base font-bold">Create Custom Anime</h3>
          <button onClick={onClose} className="rounded-lg p-1.5 text-slate-400 hover:bg-slate-100 dark:hover:bg-slate-800">
            <X className="h-4 w-4" />
          </button>
        </div>

        <div className="max-h-[75vh] overflow-y-auto p-4 sm:p-6 space-y-4">
          <div className="grid grid-cols-1 gap-3 sm:grid-cols-2">
            <div>
              <label className="mb-1 block text-xs font-semibold">Romaji Title *</label>
              <input
                value={form.title_romaji}
                onChange={(e) => setForm({ ...form, title_romaji: e.target.value })}
                className="w-full rounded-lg border border-slate-200 dark:border-slate-700 bg-white dark:bg-slate-900 px-3 py-1.5 text-sm"
              />
            </div>
            <div>
              <label className="mb-1 block text-xs font-semibold">English Title</label>
              <input
                value={form.title_english}
                onChange={(e) => setForm({ ...form, title_english: e.target.value })}
                className="w-full rounded-lg border border-slate-200 dark:border-slate-700 bg-white dark:bg-slate-900 px-3 py-1.5 text-sm"
              />
            </div>
            <div>
              <label className="mb-1 block text-xs font-semibold">Native Title</label>
              <input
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
              <label className="mb-1 block text-xs font-semibold">Season Year</label>
              <input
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
              <label className="mb-1 block text-xs font-semibold">Episodes & Duration (mins)</label>
              <div className="flex gap-2">
                <input
                  type="number"
                  min={1}
                  placeholder="12"
                  value={form.episodes}
                  onChange={(e) => setForm({ ...form, episodes: e.target.value })}
                  className="w-1/2 rounded-lg border border-slate-200 dark:border-slate-700 bg-white dark:bg-slate-900 px-3 py-1.5 text-sm"
                />
                <input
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
              <label className="mb-1 block text-xs font-semibold">Avg Score (0 - 10)</label>
              <input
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
          </div>

          <div>
            <label className="mb-1 block text-xs font-semibold">Cover Image URL</label>
            <input
              value={form.cover_image_large}
              onChange={(e) => setForm({ ...form, cover_image_large: e.target.value })}
              className="w-full rounded-lg border border-slate-200 dark:border-slate-700 bg-white dark:bg-slate-900 px-3 py-1.5 text-sm"
            />
          </div>
          <div>
            <label className="mb-1 block text-xs font-semibold">Banner Image URL</label>
            <input
              value={form.banner_image}
              onChange={(e) => setForm({ ...form, banner_image: e.target.value })}
              className="w-full rounded-lg border border-slate-200 dark:border-slate-700 bg-white dark:bg-slate-900 px-3 py-1.5 text-sm"
            />
          </div>
          <div>
            <label className="mb-1 block text-xs font-semibold">Genres (comma-separated)</label>
            <input
              value={form.genres}
              onChange={(e) => setForm({ ...form, genres: e.target.value })}
              className="w-full rounded-lg border border-slate-200 dark:border-slate-700 bg-white dark:bg-slate-900 px-3 py-1.5 text-sm"
            />
          </div>
          <div>
            <label className="mb-1 block text-xs font-semibold">Tags (comma-separated)</label>
            <input
              value={form.tags}
              placeholder="Cyberpunk, Time Travel"
              onChange={(e) => setForm({ ...form, tags: e.target.value })}
              className="w-full rounded-lg border border-slate-200 dark:border-slate-700 bg-white dark:bg-slate-900 px-3 py-1.5 text-sm"
            />
          </div>
          <div>
            <label className="mb-1 block text-xs font-semibold">Studios (comma-separated)</label>
            <input
              value={form.studios}
              placeholder="ufotable, MAPPA"
              onChange={(e) => setForm({ ...form, studios: e.target.value })}
              className="w-full rounded-lg border border-slate-200 dark:border-slate-700 bg-white dark:bg-slate-900 px-3 py-1.5 text-sm"
            />
          </div>
          <div>
            <label className="mb-1 block text-xs font-semibold">Synopsis</label>
            <textarea
              rows={3}
              value={form.description}
              onChange={(e) => setForm({ ...form, description: e.target.value })}
              className="w-full rounded-lg border border-slate-200 dark:border-slate-700 bg-white dark:bg-slate-900 px-3 py-1.5 text-sm"
            />
          </div>
        </div>

        <div className="flex flex-col-reverse sm:flex-row sm:justify-end gap-2 border-t border-slate-200 dark:border-slate-800 px-4 sm:px-6 py-3">
          <button
            onClick={onClose}
            className="w-full sm:w-auto rounded-lg px-4 py-2 text-xs font-semibold text-slate-600 dark:text-slate-300 hover:bg-slate-100 dark:hover:bg-slate-800 text-center"
          >
            Cancel
          </button>
          <button
            disabled={!form.title_romaji.trim() || mutation.isPending}
            onClick={() => mutation.mutate()}
            className="w-full sm:w-auto inline-flex items-center justify-center gap-1.5 rounded-lg bg-orange-600 px-4 py-2 text-xs font-semibold text-white hover:bg-orange-500 disabled:opacity-50 transition shadow-xs"
          >
            {mutation.isPending ? <Loader2 className="h-4 w-4 animate-spin" /> : <Plus className="h-4 w-4" />}
            Create Anime
          </button>
        </div>
      </div>
    </div>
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
      qc.invalidateQueries({ queryKey: ['admin-anime'] });
      qc.invalidateQueries({ queryKey: ['admin-analytics'] });
      onToast(`Imported ${res.imported_count}/${res.total_requested} items.`, 'success');
    },
    onError: (err: any) => {
      onToast(err?.response?.data?.detail || 'Bulk import failed.', 'error');
    },
  });

  useEffect(() => {
    if (!open) return;
    const handleKeyDown = (e: KeyboardEvent) => {
      if (e.key === 'Escape') {
        e.preventDefault();
        onClose();
      }
    };
    const prevOverflow = document.body.style.overflow;
    document.body.style.overflow = 'hidden';
    window.addEventListener('keydown', handleKeyDown);
    return () => {
      document.body.style.overflow = prevOverflow;
      window.removeEventListener('keydown', handleKeyDown);
    };
  }, [open, onClose]);

  if (!open) return null;

  return (
    <div
      className="fixed inset-0 z-50 flex items-center justify-center bg-slate-950/60 backdrop-blur-sm p-4 animate-modal-backdrop gpu-layer"
      onClick={onClose}
    >
      <div
        role="dialog"
        aria-modal="true"
        aria-labelledby="bulk-import-modal-title"
        className="w-full max-w-lg rounded-2xl border border-slate-200 dark:border-slate-800 bg-white dark:bg-[#0d111a] shadow-2xl animate-modal-dialog gpu-layer"
        onClick={(e) => e.stopPropagation()}
      >
        <div className="flex items-center justify-between border-b border-slate-200 dark:border-slate-800 px-4 sm:px-6 py-3.5 sm:py-4">
          <h3 id="bulk-import-modal-title" className="text-base font-bold">Bulk Import from AniList</h3>
          <button onClick={onClose} className="rounded-lg p-1.5 text-slate-400 hover:bg-slate-100 dark:hover:bg-slate-800">
            <X className="h-4 w-4" />
          </button>
        </div>

        <div className="p-4 sm:p-6 space-y-4">
          <p className="text-xs text-slate-500">
            Paste up to 50 AniList media IDs separated by commas, spaces, or newlines (e.g.{' '}
            <code className="font-mono text-orange-600 dark:text-orange-400">154587, 16498, 5114</code>).
          </p>
          <textarea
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
                    <CheckCircle2 className="h-3.5 w-3.5 text-emerald-500" />
                  ) : (
                    <span className="flex items-center gap-1 text-rose-500">
                      <XCircle className="h-3.5 w-3.5" /> {r.error}
                    </span>
                  )}
                </div>
              ))}
            </div>
          )}
        </div>

        <div className="flex flex-col-reverse sm:flex-row sm:justify-end gap-2 border-t border-slate-200 dark:border-slate-800 px-4 sm:px-6 py-3">
          <button onClick={onClose} className="w-full sm:w-auto rounded-lg px-4 py-2 text-xs font-semibold text-slate-500 hover:bg-slate-100 dark:hover:bg-slate-800 text-center">
            Close
          </button>
          <button
            disabled={!rawIds.trim() || mutation.isPending}
            onClick={() => mutation.mutate()}
            className="w-full sm:w-auto inline-flex items-center justify-center gap-1.5 rounded-lg bg-orange-600 px-4 py-2 text-xs font-semibold text-white hover:bg-orange-500 disabled:opacity-50 transition shadow-xs"
          >
            {mutation.isPending ? <Loader2 className="h-4 w-4 animate-spin" /> : <Upload className="h-4 w-4" />}
            Start Import
          </button>
        </div>
      </div>
    </div>
  );
}
