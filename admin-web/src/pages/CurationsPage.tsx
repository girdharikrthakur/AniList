import React, { useState } from 'react';
import { useMutation, useQuery, useQueryClient } from '@tanstack/react-query';
import {
  IconPin,
  IconTrash,
  IconPlus,
  IconTrophy,
  IconLayers,
  IconSpotlights,
  IconSliders,
} from '../components/MinimalistIcons';
import { adminApi } from '../lib/api';
import { BulkActionBar } from '../components/BulkActionBar';
import { EmptyState } from '../components/EmptyState';
import { ErrorStateCard } from '../components/ErrorStateCard';
import { HallOfFamePodiumConsole } from '../components/HallOfFamePodiumConsole';

interface CurationsPageProps {
  onToast: (msg: string, tone?: 'ok' | 'err') => void;
  onInspectAnime: (animeId: number) => void;
  onNavigate?: (tab: string) => void;
}

export const CurationsPage: React.FC<CurationsPageProps> = ({
  onToast,
  onInspectAnime,
  onNavigate,
}) => {
  const qc = useQueryClient();
  const [surface, setSurface] = useState<'hero' | 'podium' | 'collection'>('hero');
  const [slotKey, setSlotKey] = useState('spot_1');
  const [animeId, setAnimeId] = useState('');
  const [priority, setPriority] = useState('0');
  const [customTitle, setCustomTitle] = useState('');
  const [customSubtitle, setCustomSubtitle] = useState('');
  const [customBanner, setCustomBanner] = useState('');
  const [quickQuery, setQuickQuery] = useState('');
  const [selectedIds, setSelectedIds] = useState<Set<number>>(new Set());

  const { data: curations = [], isLoading, isError, refetch } = useQuery({
    queryKey: ['admin-curations'],
    queryFn: () => adminApi.listCurations(),
  });

  const { data: quickResults } = useQuery({
    queryKey: ['curation-search', quickQuery],
    queryFn: () => adminApi.listAnime({ q: quickQuery, per_page: 6 }),
    enabled: quickQuery.trim().length >= 2,
  });

  const createMut = useMutation({
    mutationFn: () =>
      adminApi.createCuration({
        surface,
        slot_key: slotKey.trim(),
        anime_id: Number(animeId),
        priority: Number(priority) || 0,
        custom_title: customTitle.trim() || null,
        custom_subtitle: customSubtitle.trim() || null,
        custom_banner: customBanner.trim() || null,
        is_active: true,
      }),
    onSuccess: () => {
      qc.invalidateQueries({ queryKey: ['admin-curations'] });
      qc.invalidateQueries({ queryKey: ['admin-analytics-overview'] });
      setAnimeId('');
      setCustomTitle('');
      setCustomSubtitle('');
      setCustomBanner('');
      onToast('Editorial pin saved & live on Discover!');
    },
    onError: (err: unknown) => {
      const msg =
        (err as { response?: { data?: { detail?: string } } })?.response?.data?.detail ||
        'Failed to save curation';
      onToast(msg, 'err');
    },
  });

  const deleteMut = useMutation({
    mutationFn: (id: number) => adminApi.deleteCuration(id),
    onSuccess: () => {
      qc.invalidateQueries({ queryKey: ['admin-curations'] });
      onToast('Editorial pin removed');
    },
  });

  const bulkDeleteMut = useMutation({
    mutationFn: (ids: number[]) => adminApi.bulkDeleteCurations(ids),
    onSuccess: (res) => {
      setSelectedIds(new Set());
      qc.invalidateQueries({ queryKey: ['admin-curations'] });
      onToast(res.message);
    },
    onError: () => onToast('Failed to bulk remove curations', 'err'),
  });

  const surfaceMeta = {
    hero: {
      label: 'Discover Hero Spotlight',
      hint: 'Overrides the featured hero carousel on the app home screen.',
      icon: IconSpotlights,
      defaultSlot: 'hero_1',
    },
    podium: {
      label: 'Hall of Fame Podium Override',
      hint: 'Pins an anime to #1/#2/#3 Gold/Silver/Bronze Hall of Fame podium slots.',
      icon: IconTrophy,
      defaultSlot: 'rank_1',
    },
    collection: {
      label: 'Editorial Collection Shelf',
      hint: 'Curated seasonal or themed shelf entries.',
      icon: IconLayers,
      defaultSlot: 'winter_pick_1',
    },
  };

  return (
    <div className="space-y-6">
      {/* Header */}
      <div className="flex flex-col sm:flex-row sm:items-center justify-between gap-3">
        <div>
          <h2 className="text-xl font-bold tracking-tight">Editorial Spotlights &amp; Hall of Fame Pins</h2>
          <p className="text-xs text-slate-500 dark:text-slate-400">
            Pin featured titles to Discover Hero carousels, Hall of Fame podium spots, or curated collection shelves.
          </p>
        </div>

        {onNavigate && (
          <button
            type="button"
            onClick={() => onNavigate('discover')}
            className="inline-flex items-center gap-1.5 px-3 py-1.5 rounded-lg border border-slate-200 dark:border-white/10 text-xs font-semibold hover:bg-slate-50 dark:hover:bg-white/5 transition shrink-0"
          >
            <IconSliders className="h-3.5 w-3.5 text-orange-500" />
            <span>Customize Discover Category Rails</span>
          </button>
        )}
      </div>

      {/* Surface Selector Navigation */}
      <div className="flex items-center gap-2 border-b border-slate-200 dark:border-white/10 pb-3 flex-wrap">
        {(['hero', 'podium', 'collection'] as const).map((s) => (
          <button
            key={s}
            type="button"
            onClick={() => {
              setSurface(s);
              setSlotKey(surfaceMeta[s].defaultSlot);
            }}
            className={`inline-flex items-center gap-2 rounded-lg px-3 py-1.5 text-xs font-semibold capitalize border transition ${
              surface === s
                ? 'border-orange-500 bg-orange-500/15 text-orange-600 dark:text-orange-400'
                : 'border-slate-200 dark:border-white/10 hover:bg-slate-50 dark:hover:bg-white/5 text-slate-600 dark:text-slate-400'
            }`}
          >
            {s === 'hero' && <IconSpotlights className="h-3.5 w-3.5" />}
            {s === 'podium' && <IconTrophy className="h-3.5 w-3.5" />}
            {s === 'collection' && <IconLayers className="h-3.5 w-3.5" />}
            <span>{s === 'podium' ? 'Hall of Fame Podiums' : `${s} Spotlights`}</span>
          </button>
        ))}
      </div>

      {/* Interactive Hall of Fame Podium Console */}
      {surface === 'podium' && (
        <HallOfFamePodiumConsole
          onToast={onToast}
          onInspectAnime={onInspectAnime}
        />
      )}

      <div className="grid grid-cols-1 xl:grid-cols-3 gap-6">
        {/* Pin Creator Form */}
        <div className="rounded-xl border border-slate-200 dark:border-white/10 bg-white dark:bg-[#141b29] p-5 space-y-4 shadow-xs">
          <div className="flex items-center gap-2 font-semibold text-sm">
            <IconPin className="h-4 w-4 text-orange-500" />
            Pin Anime to Surface
          </div>

          <div className="space-y-3 text-xs">
            <div>
              <label className="block font-medium text-slate-500 dark:text-slate-400 mb-1">
                Target Surface
              </label>
              <div className="grid grid-cols-3 gap-1.5">
                {(['hero', 'podium', 'collection'] as const).map((s) => (
                  <button
                    key={s}
                    type="button"
                    onClick={() => {
                      setSurface(s);
                      setSlotKey(surfaceMeta[s].defaultSlot);
                    }}
                    className={`rounded-lg py-2 px-2 font-semibold capitalize border transition ${
                      surface === s
                        ? 'border-orange-500 bg-orange-500/15 text-orange-600 dark:text-orange-400'
                        : 'border-slate-200 dark:border-white/10 hover:bg-slate-50 dark:hover:bg-white/5'
                    }`}
                  >
                    {s}
                  </button>
                ))}
              </div>
              <p className="text-[11px] text-slate-500 dark:text-slate-400 mt-1">
                {surfaceMeta[surface].hint}
              </p>
            </div>

            <div>
              <label className="block font-medium text-slate-500 dark:text-slate-400 mb-1">
                Slot Key (e.g. hero_1, rank_1, winter_pick_1)
              </label>
              <input
                value={slotKey}
                onChange={(e) => setSlotKey(e.target.value)}
                placeholder="e.g. hero_1, rank_1"
                className="w-full rounded-lg border border-slate-200 dark:border-white/10 bg-slate-50 dark:bg-white/[0.03] px-3 py-1.5 font-mono outline-none focus:border-orange-500"
              />
            </div>

            <div>
              <label className="block font-medium text-slate-500 dark:text-slate-400 mb-1">
                Anime Database ID
              </label>
              <input
                type="number"
                value={animeId}
                onChange={(e) => setAnimeId(e.target.value)}
                placeholder="e.g. 1"
                className="w-full rounded-lg border border-slate-200 dark:border-white/10 bg-slate-50 dark:bg-white/[0.03] px-3 py-1.5 font-mono outline-none focus:border-orange-500"
              />
            </div>

            <div>
              <label className="block font-medium text-slate-500 dark:text-slate-400 mb-1">
                Quick Search Helper
              </label>
              <input
                value={quickQuery}
                onChange={(e) => setQuickQuery(e.target.value)}
                placeholder="Type title to find ID..."
                className="w-full rounded-lg border border-slate-200 dark:border-white/10 bg-slate-50 dark:bg-white/[0.03] px-3 py-1.5 outline-none focus:border-orange-500"
              />
              {quickResults && quickResults.items.length > 0 && (
                <div className="mt-1.5 max-h-36 overflow-y-auto space-y-1 rounded-lg border border-slate-200 dark:border-white/10 p-1 bg-slate-50 dark:bg-[#0f141f]">
                  {quickResults.items.map((r) => (
                    <button
                      key={r.id}
                      type="button"
                      onClick={() => {
                        setAnimeId(String(r.id));
                        setCustomTitle(r.title_english || r.title_romaji || '');
                        setQuickQuery('');
                      }}
                      className="w-full text-left px-2 py-1 rounded hover:bg-orange-500/10 hover:text-orange-500 transition flex items-center justify-between text-[11px]"
                    >
                      <span className="truncate">{r.title_english || r.title_romaji}</span>
                      <span className="font-mono text-slate-500 dark:text-slate-400 ml-2">#{r.id}</span>
                    </button>
                  ))}
                </div>
              )}
            </div>

            <div>
              <label className="block font-medium text-slate-500 dark:text-slate-400 mb-1">
                Custom Headline (optional override)
              </label>
              <input
                value={customTitle}
                onChange={(e) => setCustomTitle(e.target.value)}
                placeholder="e.g. Trending Masterpiece of the Season"
                className="w-full rounded-lg border border-slate-200 dark:border-white/10 bg-slate-50 dark:bg-white/[0.03] px-3 py-1.5 outline-none focus:border-orange-500"
              />
            </div>

            <div>
              <label className="block font-medium text-slate-500 dark:text-slate-400 mb-1">
                Custom Subtitle / Pitch (optional override)
              </label>
              <input
                value={customSubtitle}
                onChange={(e) => setCustomSubtitle(e.target.value)}
                placeholder="e.g. Catch the epic finale streaming now"
                className="w-full rounded-lg border border-slate-200 dark:border-white/10 bg-slate-50 dark:bg-white/[0.03] px-3 py-1.5 outline-none focus:border-orange-500"
              />
            </div>

            <div>
              <label className="block font-medium text-slate-500 dark:text-slate-400 mb-1">
                Custom Wide Banner Image URL (optional)
              </label>
              <input
                value={customBanner}
                onChange={(e) => setCustomBanner(e.target.value)}
                placeholder="https://..."
                className="w-full rounded-lg border border-slate-200 dark:border-white/10 bg-slate-50 dark:bg-white/[0.03] px-3 py-1.5 font-mono outline-none focus:border-orange-500"
              />
            </div>

            <div>
              <label className="block font-medium text-slate-500 dark:text-slate-400 mb-1">
                Priority Weight (higher displays first)
              </label>
              <input
                type="number"
                value={priority}
                onChange={(e) => setPriority(e.target.value)}
                className="w-full rounded-lg border border-slate-200 dark:border-white/10 bg-slate-50 dark:bg-white/[0.03] px-3 py-1.5 font-mono outline-none focus:border-orange-500"
              />
            </div>

            <button
              type="button"
              disabled={!animeId || createMut.isPending}
              onClick={() => createMut.mutate()}
              className="w-full inline-flex items-center justify-center gap-1.5 rounded-lg bg-orange-600 hover:bg-orange-500 disabled:opacity-50 text-white font-semibold py-2 transition shadow-xs"
            >
              <IconPlus className="h-4 w-4" />
              <span>{createMut.isPending ? 'Publishing Pin...' : 'Publish Editorial Pin'}</span>
            </button>
          </div>
        </div>

        {/* Active Pins List */}
        <div className="xl:col-span-2 space-y-4">
          <div className="flex flex-wrap items-center justify-between gap-2">
            <h3 className="text-sm font-semibold">Active Editorial Pins ({curations.length})</h3>
            {curations.length > 0 && (
              <button
                type="button"
                onClick={() => {
                  if (selectedIds.size === curations.length) {
                    setSelectedIds(new Set());
                  } else {
                    setSelectedIds(new Set(curations.map((c) => c.id)));
                  }
                }}
                className="rounded-lg border border-slate-200 dark:border-white/10 px-2.5 py-1 text-[11px] font-medium hover:bg-slate-50 dark:hover:bg-white/5 transition"
              >
                {selectedIds.size === curations.length ? 'Deselect All' : 'Select All'}
              </button>
            )}
          </div>

          <BulkActionBar
            selectedCount={selectedIds.size}
            entityLabel="editorial pin(s)"
            onClear={() => setSelectedIds(new Set())}
            onBulkDelete={() => bulkDeleteMut.mutate(Array.from(selectedIds))}
            isDeleting={bulkDeleteMut.isPending}
          />

          {isError ? (
            <ErrorStateCard
              title="Failed to Load Curations"
              message="Could not retrieve custom pins and spotlights from the database."
              onRetry={() => refetch()}
            />
          ) : isLoading ? (
            <div className="text-xs text-slate-400 py-10 text-center">Loading curations...</div>
          ) : curations.length === 0 ? (
            <EmptyState
              icon={IconSpotlights}
              title="No Spotlight Pins Configured"
              description="Discover Hero, Hall of Fame, and Collection rails currently use algorithmic trending defaults until custom titles are pinned."
            />
          ) : (
            <div className="grid grid-cols-1 md:grid-cols-2 gap-3">
              {curations.map((c) => (
                <div
                  key={c.id}
                  className={`rounded-xl border p-3 flex items-start gap-3 transition h-full ${
                    selectedIds.has(c.id)
                      ? 'border-orange-500 bg-orange-500/[0.04]'
                      : 'border-slate-200 dark:border-white/10 hover:border-orange-500/40'
                  }`}
                >
                  <input
                    type="checkbox"
                    checked={selectedIds.has(c.id)}
                    onChange={() =>
                      setSelectedIds((prev) => {
                        const next = new Set(prev);
                        if (next.has(c.id)) next.delete(c.id);
                        else next.add(c.id);
                        return next;
                      })
                    }
                    className="mt-1 h-3.5 w-3.5 rounded border-slate-300 dark:border-white/20 accent-orange-600 cursor-pointer shrink-0"
                  />
                  {c.anime_cover ? (
                    <img
                      src={c.anime_cover}
                      alt={c.anime_title}
                      className="h-16 w-12 rounded-lg object-cover shrink-0 border border-slate-200 dark:border-white/10"
                    />
                  ) : (
                    <div className="h-16 w-12 rounded-lg bg-slate-100 dark:bg-white/5 shrink-0" />
                  )}
                  <div className="min-w-0 flex-1 flex flex-col justify-between h-full space-y-1">
                    <div>
                      <div className="flex items-center gap-1.5">
                        <span className="rounded px-1.5 py-0.5 text-[10px] font-bold uppercase bg-orange-500/15 text-orange-600 dark:text-orange-400">
                          {c.surface}
                        </span>
                        <span className="font-mono text-[11px] text-slate-500 dark:text-slate-400">{c.slot_key}</span>
                        <span className="font-mono text-[10px] text-slate-500 dark:text-slate-400 ml-auto">prio {c.priority}</span>
                      </div>
                      <button
                        onClick={() => onInspectAnime(c.anime_id)}
                        className="text-sm font-semibold truncate block hover:text-orange-500 text-left w-full mt-1 transition"
                      >
                        {c.custom_title || c.anime_title}
                      </button>
                      {c.custom_subtitle && (
                        <p className="text-[11px] text-slate-500 dark:text-slate-400 truncate">
                          {c.custom_subtitle}
                        </p>
                      )}
                    </div>
                    <div className="flex items-center justify-between pt-1 mt-auto">
                      <span className="text-[10px] text-slate-500 dark:text-slate-400">Anime #{c.anime_id}</span>
                      <button
                        onClick={() => deleteMut.mutate(c.id)}
                        className="inline-flex items-center gap-1 text-[11px] text-rose-500 hover:text-rose-400 transition"
                      >
                        <IconTrash className="h-3 w-3" /> Unpin
                      </button>
                    </div>
                  </div>
                </div>
              ))}
            </div>
          )}
        </div>
      </div>
    </div>
  );
};
