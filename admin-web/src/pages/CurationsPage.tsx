import React, { useState, useMemo } from 'react';
import { useMutation, useQuery, useQueryClient } from '@tanstack/react-query';
import {
  IconPin,
  IconTrash,
  IconPlus,
  IconTrophy,
  IconLayers,
  IconSpotlights,
  IconSliders,
  IconEditMinimal,
  IconCheck,
  IconX,
  IconSearchMinimal,
  IconRefresh,
  IconImageOff,
  IconChevronUp,
  IconChevronDown,
} from '../components/MinimalistIcons';
import { adminApi } from '../lib/api';
import { BulkActionBar } from '../components/BulkActionBar';
import { EmptyState } from '../components/EmptyState';
import { ErrorStateCard } from '../components/ErrorStateCard';
import { HallOfFamePodiumConsole } from '../components/HallOfFamePodiumConsole';
import type { AdminAnimeRow, EditorialCurationItem, EditorialCurationUpdatePayload } from '../types/admin';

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
  const [slotKey, setSlotKey] = useState('hero_1');
  const [animeId, setAnimeId] = useState('');
  const [selectedAnime, setSelectedAnime] = useState<AdminAnimeRow | null>(null);
  const [priority, setPriority] = useState('1');
  const [customTitle, setCustomTitle] = useState('');
  const [customSubtitle, setCustomSubtitle] = useState('');
  const [customBanner, setCustomBanner] = useState('');
  const [quickQuery, setQuickQuery] = useState('');
  const [selectedIds, setSelectedIds] = useState<Set<number>>(new Set());

  // Active Pins List filtering & search
  const [listFilterSurface, setListFilterSurface] = useState<'all' | 'hero' | 'podium' | 'collection'>('all');
  const [listSearch, setListSearch] = useState('');

  // Editing state for modal
  const [editingCuration, setEditingCuration] = useState<EditorialCurationItem | null>(null);
  const [editSlotKey, setEditSlotKey] = useState('');
  const [editPriority, setEditPriority] = useState('1');
  const [editTitle, setEditTitle] = useState('');
  const [editSubtitle, setEditSubtitle] = useState('');
  const [editBanner, setEditBanner] = useState('');
  const [editIsActive, setEditIsActive] = useState(true);

  // Live Preview Toggle for Hero Surface
  const [showLivePreview, setShowLivePreview] = useState(true);

  const surfaceMeta = {
    hero: {
      label: 'Discover Hero Spotlight',
      hint: 'Overrides the featured hero carousel on the app home screen.',
      icon: IconSpotlights,
      defaultSlot: 'hero_1',
    },
    podium: {
      label: 'Hall of Fame Podium Override',
      hint: 'Pins an anime to #1/#2/#3 Gold/Silver/Bronze Hall of Fame podium slots for an era.',
      icon: IconTrophy,
      defaultSlot: '2026',
    },
    collection: {
      label: 'Editorial Collection Shelf',
      hint: 'Curated seasonal or themed shelf entries on Discover.',
      icon: IconLayers,
      defaultSlot: 'collection_1',
    },
  };

  const handleSwitchSurface = (s: 'hero' | 'podium' | 'collection') => {
    setSurface(s);
    setSlotKey(surfaceMeta[s].defaultSlot);
  };

  const { data: curations = [], isLoading, isError, refetch } = useQuery({
    queryKey: ['admin-curations'],
    queryFn: () => adminApi.listCurations(),
  });

  const { data: quickResults } = useQuery({
    queryKey: ['curation-search', quickQuery],
    queryFn: () => adminApi.listAnime({ q: quickQuery, per_page: 6 }),
    enabled: quickQuery.trim().length >= 2,
  });

  // Query anime details if user types numeric ID manually without using dropdown
  const { data: manualAnimeDetail } = useQuery({
    queryKey: ['curation-anime-detail', animeId],
    queryFn: () => adminApi.getAnimeDetail(Number(animeId)),
    enabled: Boolean(
      animeId &&
      Number(animeId) > 0 &&
      (!selectedAnime || selectedAnime.id !== Number(animeId))
    ),
  });

  // Consolidated resolved anime selection
  const activeAnime = useMemo(() => {
    if (selectedAnime) return selectedAnime;
    if (manualAnimeDetail && Number(animeId) === manualAnimeDetail.id) {
      return {
        id: manualAnimeDetail.id,
        anilist_id: manualAnimeDetail.anilist_id,
        title_romaji: manualAnimeDetail.title_romaji,
        title_english: manualAnimeDetail.title_english,
        cover_image_large: manualAnimeDetail.cover_image_large,
        banner_image: manualAnimeDetail.banner_image,
        format: manualAnimeDetail.format,
        season_year: manualAnimeDetail.season_year,
        episodes: manualAnimeDetail.episodes,
        status: manualAnimeDetail.status,
        avg_score: manualAnimeDetail.avg_score,
        popularity: manualAnimeDetail.popularity,
        is_custom: manualAnimeDetail.is_custom,
      } as AdminAnimeRow;
    }
    return null;
  }, [selectedAnime, manualAnimeDetail, animeId]);

  const handleSelectAnime = (r: AdminAnimeRow) => {
    setSelectedAnime(r);
    setAnimeId(String(r.id));
    if (!customTitle) {
      setCustomTitle(r.title_english || r.title_romaji || '');
    }
    if (!customBanner && r.banner_image) {
      setCustomBanner(r.banner_image);
    }
    setQuickQuery('');
  };

  const handleClearSelectedAnime = () => {
    setSelectedAnime(null);
    setAnimeId('');
    setCustomTitle('');
    setCustomSubtitle('');
    setCustomBanner('');
  };

  const createMut = useMutation({
    mutationFn: () =>
      adminApi.createCuration({
        surface,
        slot_key: slotKey.trim() || surfaceMeta[surface].defaultSlot,
        anime_id: Number(animeId),
        priority: Math.max(1, Math.min(100, Number(priority) || 1)),
        custom_title: customTitle.trim() || null,
        custom_subtitle: customSubtitle.trim() || null,
        custom_banner: customBanner.trim() || null,
        is_active: true,
      }),
    onSuccess: () => {
      qc.invalidateQueries({ queryKey: ['admin-curations'] });
      qc.invalidateQueries({ queryKey: ['admin-analytics-overview'] });
      qc.invalidateQueries({ queryKey: ['admin-hall-of-fame'] });
      handleClearSelectedAnime();
      setPriority('1');
      onToast('Editorial pin published and live on Discover!');
    },
    onError: (err: unknown) => {
      const msg =
        (err as { response?: { data?: { detail?: string } } })?.response?.data?.detail ||
        'Failed to save curation';
      onToast(msg, 'err');
    },
  });

  const updateMut = useMutation({
    mutationFn: ({ id, payload }: { id: number; payload: EditorialCurationUpdatePayload }) =>
      adminApi.updateCuration(id, payload),
    onSuccess: (updated) => {
      qc.invalidateQueries({ queryKey: ['admin-curations'] });
      qc.invalidateQueries({ queryKey: ['admin-hall-of-fame'] });
      if (editingCuration?.id === updated.id) {
        setEditingCuration(null);
      }
      onToast(`Updated pin #${updated.id} (${updated.surface}:${updated.slot_key})`);
    },
    onError: (err: unknown) => {
      const msg =
        (err as { response?: { data?: { detail?: string } } })?.response?.data?.detail ||
        'Failed to update curation';
      onToast(msg, 'err');
    },
  });

  const deleteMut = useMutation({
    mutationFn: (id: number) => adminApi.deleteCuration(id),
    onSuccess: () => {
      qc.invalidateQueries({ queryKey: ['admin-curations'] });
      qc.invalidateQueries({ queryKey: ['admin-hall-of-fame'] });
      onToast('Editorial pin removed');
    },
    onError: (err: unknown) => {
      const msg =
        (err as { response?: { data?: { detail?: string } } })?.response?.data?.detail ||
        'Failed to remove curation';
      onToast(msg, 'err');
    },
  });

  const bulkDeleteMut = useMutation({
    mutationFn: (ids: number[]) => adminApi.bulkDeleteCurations(ids),
    onSuccess: (res) => {
      setSelectedIds(new Set());
      qc.invalidateQueries({ queryKey: ['admin-curations'] });
      qc.invalidateQueries({ queryKey: ['admin-hall-of-fame'] });
      onToast(res.message);
    },
    onError: () => onToast('Failed to bulk remove curations', 'err'),
  });

  const openEditModal = (c: EditorialCurationItem) => {
    setEditingCuration(c);
    setEditSlotKey(c.slot_key);
    setEditPriority(String(c.priority));
    setEditTitle(c.custom_title || '');
    setEditSubtitle(c.custom_subtitle || '');
    setEditBanner(c.custom_banner || '');
    setEditIsActive(c.is_active);
  };

  const handleSaveEdit = (e: React.FormEvent) => {
    e.preventDefault();
    if (!editingCuration) return;
    updateMut.mutate({
      id: editingCuration.id,
      payload: {
        slot_key: editSlotKey.trim(),
        priority: Math.max(1, Math.min(100, Number(editPriority) || 1)),
        custom_title: editTitle.trim() || null,
        custom_subtitle: editSubtitle.trim() || null,
        custom_banner: editBanner.trim() || null,
        is_active: editIsActive,
      },
    });
  };

  // Filtered active pins
  const filteredCurations = useMemo(() => {
    return curations.filter((c) => {
      if (listFilterSurface !== 'all' && c.surface !== listFilterSurface) {
        return false;
      }
      if (listSearch.trim()) {
        const query = listSearch.toLowerCase();
        const titleMatch = (c.custom_title || c.anime_title || '').toLowerCase().includes(query);
        const slotMatch = c.slot_key.toLowerCase().includes(query);
        const idMatch = String(c.anime_id) === query || String(c.id) === query;
        if (!titleMatch && !slotMatch && !idMatch) return false;
      }
      return true;
    });
  }, [curations, listFilterSurface, listSearch]);

  const heroCount = useMemo(() => curations.filter((c) => c.surface === 'hero').length, [curations]);
  const podiumCount = useMemo(() => curations.filter((c) => c.surface === 'podium').length, [curations]);
  const collectionCount = useMemo(() => curations.filter((c) => c.surface === 'collection').length, [curations]);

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
            onClick={() => handleSwitchSurface(s)}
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

      {/* Live Hero Carousel Preview Stage */}
      {surface === 'hero' && (
        <div className="rounded-xl border border-slate-200 dark:border-white/10 bg-white dark:bg-[#141b29] p-5 space-y-3 shadow-xs">
          <div className="flex items-center justify-between">
            <div className="flex items-center gap-2">
              <IconSpotlights className="h-4 w-4 text-orange-500" />
              <h3 className="text-sm font-bold tracking-tight">Live Hero Carousel Banner Preview</h3>
              <span className="text-[11px] text-slate-400 font-mono">16:9 Cinematic Stage</span>
            </div>
            <button
              type="button"
              onClick={() => setShowLivePreview((prev) => !prev)}
              className="text-xs font-medium text-slate-500 hover:text-orange-500 transition"
            >
              {showLivePreview ? 'Collapse Preview' : 'Show Preview'}
            </button>
          </div>

          {showLivePreview && (
            <div className="relative aspect-[21/9] sm:aspect-[24/9] w-full rounded-xl overflow-hidden border border-slate-200 dark:border-white/10 bg-slate-900 text-white shadow-inner flex flex-col justify-end p-4 sm:p-6">
              {/* Background Backdrop Image */}
              {customBanner || activeAnime?.banner_image || activeAnime?.cover_image_large ? (
                <img
                  src={customBanner || activeAnime?.banner_image || activeAnime?.cover_image_large || ''}
                  alt=""
                  onError={(e) => {
                    (e.target as HTMLElement).style.display = 'none';
                  }}
                  className="absolute inset-0 h-full w-full object-cover object-center filter brightness-[0.75] transition-all duration-300"
                />
              ) : (
                <div className="absolute inset-0 bg-gradient-to-tr from-slate-950 via-slate-900 to-slate-800" />
              )}

              {/* Gradient Scrim */}
              <div className="absolute inset-0 bg-gradient-to-t from-black via-black/50 to-transparent" />
              <div className="absolute inset-0 bg-gradient-to-r from-black/80 via-black/30 to-transparent" />

              {/* Foreground Content */}
              <div className="relative z-10 max-w-xl space-y-1.5">
                <div className="flex items-center gap-2">
                  <span className="rounded bg-orange-600 px-2 py-0.5 text-[9px] font-bold uppercase tracking-wider text-white shadow-xs">
                    Editor&apos;s Pick
                  </span>
                  <span className="rounded bg-black/60 backdrop-blur-xs px-2 py-0.5 text-[9px] font-mono text-slate-300">
                    Slot: {slotKey || 'hero_1'} · Prio {priority}
                  </span>
                  {activeAnime && (
                    <span className="rounded bg-amber-500/90 text-black px-1.5 py-0.5 text-[9px] font-mono font-bold">
                      {activeAnime.avg_score != null ? activeAnime.avg_score.toFixed(1) : '9.0'}
                    </span>
                  )}
                </div>

                <h4 className="text-base sm:text-2xl font-black tracking-tight line-clamp-1 drop-shadow-md">
                  {customTitle || activeAnime?.title_english || activeAnime?.title_romaji || 'Featured Masterpiece of the Season'}
                </h4>

                <p className="text-xs sm:text-sm text-slate-200 line-clamp-2 drop-shadow-sm font-normal">
                  {customSubtitle || 'Stream the epic continuation with cinematic audio and visual masterworks on Discover.'}
                </p>

                <div className="text-[10px] text-slate-400 pt-0.5 font-mono">
                  {activeAnime ? `${activeAnime.format || 'TV'} · Season ${activeAnime.season_year || 2026} · Anime #${activeAnime.id}` : 'Select an anime below to preview hero card'}
                </div>
              </div>
            </div>
          )}
        </div>
      )}

      <div className="grid grid-cols-1 xl:grid-cols-3 gap-6">
        {/* Pin Creator Form */}
        <div className="rounded-xl border border-slate-200 dark:border-white/10 bg-white dark:bg-[#141b29] p-5 space-y-4 shadow-xs h-fit">
          <div className="flex items-center gap-2 font-semibold text-sm">
            <IconPin className="h-4 w-4 text-orange-500" />
            Pin Anime to Surface
          </div>

          <div className="space-y-3 text-xs">
            {/* Target Surface Selector */}
            <div>
              <label className="block font-medium text-slate-500 dark:text-slate-400 mb-1">
                Target Surface
              </label>
              <div className="grid grid-cols-3 gap-1.5">
                {(['hero', 'podium', 'collection'] as const).map((s) => (
                  <button
                    key={s}
                    type="button"
                    onClick={() => handleSwitchSurface(s)}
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

            {/* Quick Search Helper */}
            <div>
              <label className="block font-medium text-slate-500 dark:text-slate-400 mb-1">
                Search Anime by Title
              </label>
              <div className="relative">
                <IconSearchMinimal className="absolute left-2.5 top-1/2 -translate-y-1/2 h-3.5 w-3.5 text-slate-400" />
                <input
                  value={quickQuery}
                  onChange={(e) => setQuickQuery(e.target.value)}
                  placeholder="Type title to pick from catalog..."
                  className="w-full rounded-lg border border-slate-200 dark:border-white/10 bg-slate-50 dark:bg-white/[0.03] pl-8 pr-3 py-1.5 outline-none focus:border-orange-500"
                />
              </div>

              {quickResults && quickResults.items.length > 0 && (
                <div className="mt-1.5 max-h-48 overflow-y-auto space-y-1 rounded-lg border border-slate-200 dark:border-white/10 p-1 bg-slate-50 dark:bg-[#0f141f] shadow-lg">
                  {quickResults.items.map((r) => (
                    <button
                      key={r.id}
                      type="button"
                      onClick={() => handleSelectAnime(r)}
                      className="w-full text-left px-2 py-1.5 rounded hover:bg-orange-500/10 hover:text-orange-500 transition flex items-center gap-2 text-xs"
                    >
                      {r.cover_image_large ? (
                        <img
                          src={r.cover_image_large}
                          alt=""
                          onError={(e) => {
                            (e.target as HTMLElement).style.display = 'none';
                          }}
                          className="h-8 w-6 rounded object-cover shrink-0"
                        />
                      ) : (
                        <div className="h-8 w-6 rounded bg-slate-200 dark:bg-white/5 shrink-0" />
                      )}
                      <div className="min-w-0 flex-1">
                        <div className="truncate font-medium">{r.title_english || r.title_romaji}</div>
                        <div className="text-[10px] text-slate-400">
                          {r.format || 'TV'} · {r.season_year || 'N/A'} · Score: {r.avg_score != null ? r.avg_score.toFixed(1) : 'N/A'}
                        </div>
                      </div>
                      <span className="font-mono text-slate-400 text-[10px] shrink-0">#{r.id}</span>
                    </button>
                  ))}
                </div>
              )}
            </div>

            {/* Selected Anime Preview Card */}
            {activeAnime ? (
              <div className="rounded-xl border border-orange-500/40 bg-orange-500/5 p-3 flex items-start gap-3 relative">
                {activeAnime.cover_image_large ? (
                  <img
                    src={activeAnime.cover_image_large}
                    alt={activeAnime.title_romaji}
                    onError={(e) => {
                      (e.target as HTMLElement).style.display = 'none';
                    }}
                    className="h-16 w-12 rounded-lg object-cover shrink-0 border border-slate-200 dark:border-white/10 shadow-xs"
                  />
                ) : (
                  <div className="h-16 w-12 rounded-lg bg-slate-100 dark:bg-white/5 flex items-center justify-center shrink-0 text-slate-400">
                    <IconImageOff className="h-5 w-5" />
                  </div>
                )}
                <div className="min-w-0 flex-1">
                  <div className="flex items-center justify-between gap-1">
                    <span className="font-semibold text-xs truncate">
                      {activeAnime.title_english || activeAnime.title_romaji}
                    </span>
                    <button
                      type="button"
                      onClick={handleClearSelectedAnime}
                      className="text-slate-400 hover:text-rose-500 transition shrink-0"
                      title="Clear Selection"
                    >
                      <IconX className="h-3.5 w-3.5" />
                    </button>
                  </div>
                  <div className="text-[10px] text-slate-500 dark:text-slate-400 truncate">
                    {activeAnime.title_romaji}
                  </div>
                  <div className="flex items-center gap-2 mt-1.5">
                    <span className="rounded bg-orange-500/20 text-orange-600 dark:text-orange-400 px-1.5 py-0.5 text-[9px] font-mono font-bold">
                      ID #{activeAnime.id}
                    </span>
                    <span className="text-[10px] text-slate-500">
                      {activeAnime.format || 'TV'} · {activeAnime.season_year || 'N/A'}
                    </span>
                    {activeAnime.avg_score != null && (
                      <span className="rounded bg-amber-500/20 text-amber-600 dark:text-amber-400 px-1.5 py-0.5 text-[9px] font-mono font-bold ml-auto">
                        {activeAnime.avg_score.toFixed(1)}
                      </span>
                    )}
                  </div>
                </div>
              </div>
            ) : (
              <div>
                <label className="block font-medium text-slate-500 dark:text-slate-400 mb-1">
                  Or Enter Anime ID Directly
                </label>
                <input
                  type="number"
                  value={animeId}
                  onChange={(e) => {
                    setAnimeId(e.target.value);
                    setSelectedAnime(null);
                  }}
                  placeholder="e.g. 1"
                  className="w-full rounded-lg border border-slate-200 dark:border-white/10 bg-slate-50 dark:bg-white/[0.03] px-3 py-1.5 font-mono outline-none focus:border-orange-500"
                />
              </div>
            )}

            {/* Slot Key */}
            <div>
              <div className="flex items-center justify-between mb-1">
                <label className="block font-medium text-slate-500 dark:text-slate-400">
                  Slot Key
                </label>
                <div className="flex items-center gap-1">
                  {surface === 'hero' && (
                    <>
                      {['hero_1', 'hero_2', 'hero_3', 'hero_4'].map((k) => (
                        <button
                          key={k}
                          type="button"
                          onClick={() => setSlotKey(k)}
                          className={`text-[10px] font-mono px-1.5 py-0.5 rounded border transition ${
                            slotKey === k
                              ? 'border-orange-500 bg-orange-500/20 text-orange-500'
                              : 'border-slate-200 dark:border-white/10 text-slate-400'
                          }`}
                        >
                          {k}
                        </button>
                      ))}
                    </>
                  )}
                  {surface === 'podium' && (
                    <>
                      {['2026', '2025', 'Classics'].map((k) => (
                        <button
                          key={k}
                          type="button"
                          onClick={() => setSlotKey(k)}
                          className={`text-[10px] font-mono px-1.5 py-0.5 rounded border transition ${
                            slotKey === k
                              ? 'border-orange-500 bg-orange-500/20 text-orange-500'
                              : 'border-slate-200 dark:border-white/10 text-slate-400'
                          }`}
                        >
                          {k}
                        </button>
                      ))}
                    </>
                  )}
                </div>
              </div>
              <input
                value={slotKey}
                onChange={(e) => setSlotKey(e.target.value)}
                placeholder={surfaceMeta[surface].defaultSlot}
                className="w-full rounded-lg border border-slate-200 dark:border-white/10 bg-slate-50 dark:bg-white/[0.03] px-3 py-1.5 font-mono outline-none focus:border-orange-500"
              />
            </div>

            {/* Headline */}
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

            {/* Subtitle */}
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

            {/* Custom Wide Banner */}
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

            {/* Priority Weight (Validated 1 to 100) */}
            <div>
              <label className="block font-medium text-slate-500 dark:text-slate-400 mb-1">
                Priority Weight (1–100, higher displays first)
              </label>
              <div className="flex items-center gap-2">
                <input
                  type="number"
                  min={1}
                  max={100}
                  value={priority}
                  onChange={(e) => setPriority(e.target.value)}
                  className="w-full rounded-lg border border-slate-200 dark:border-white/10 bg-slate-50 dark:bg-white/[0.03] px-3 py-1.5 font-mono outline-none focus:border-orange-500"
                />
                <button
                  type="button"
                  onClick={() => setPriority((p) => String(Math.max(1, (Number(p) || 1) - 1)))}
                  className="h-8 w-8 rounded-lg border border-slate-200 dark:border-white/10 flex items-center justify-center hover:bg-slate-50 dark:hover:bg-white/5 transition"
                  title="Decrease Priority"
                >
                  <IconChevronDown className="h-3.5 w-3.5" />
                </button>
                <button
                  type="button"
                  onClick={() => setPriority((p) => String(Math.min(100, (Number(p) || 1) + 1)))}
                  className="h-8 w-8 rounded-lg border border-slate-200 dark:border-white/10 flex items-center justify-center hover:bg-slate-50 dark:hover:bg-white/5 transition"
                  title="Increase Priority"
                >
                  <IconChevronUp className="h-3.5 w-3.5" />
                </button>
              </div>
            </div>

            <button
              type="button"
              disabled={!animeId || createMut.isPending}
              onClick={() => createMut.mutate()}
              className="w-full inline-flex items-center justify-center gap-1.5 rounded-lg bg-orange-600 hover:bg-orange-500 disabled:opacity-50 text-white font-semibold py-2.5 transition shadow-xs"
            >
              <IconPlus className="h-4 w-4" />
              <span>{createMut.isPending ? 'Publishing Pin...' : 'Publish Editorial Pin'}</span>
            </button>
          </div>
        </div>

        {/* Active Pins List */}
        <div className="xl:col-span-2 space-y-4">
          <div className="flex flex-col sm:flex-row sm:items-center justify-between gap-3">
            <h3 className="text-sm font-semibold">
              Active Editorial Pins ({filteredCurations.length} of {curations.length})
            </h3>

            {curations.length > 0 && (
              <div className="flex items-center gap-2">
                <button
                  type="button"
                  onClick={() => {
                    if (selectedIds.size === filteredCurations.length) {
                      setSelectedIds(new Set());
                    } else {
                      setSelectedIds(new Set(filteredCurations.map((c) => c.id)));
                    }
                  }}
                  className="rounded-lg border border-slate-200 dark:border-white/10 px-2.5 py-1 text-[11px] font-medium hover:bg-slate-50 dark:hover:bg-white/5 transition"
                >
                  {selectedIds.size === filteredCurations.length ? 'Deselect All' : 'Select All'}
                </button>
              </div>
            )}
          </div>

          {/* List Filter Toolbar */}
          <div className="flex flex-col sm:flex-row items-stretch sm:items-center justify-between gap-2.5 rounded-xl border border-slate-200 dark:border-white/10 bg-white dark:bg-[#141b29] p-2.5">
            <div className="flex items-center gap-1 flex-wrap">
              <button
                type="button"
                onClick={() => setListFilterSurface('all')}
                className={`rounded-lg px-2.5 py-1 text-xs font-medium transition ${
                  listFilterSurface === 'all'
                    ? 'bg-orange-600 text-white shadow-xs font-semibold'
                    : 'text-slate-500 hover:bg-slate-50 dark:hover:bg-white/5'
                }`}
              >
                All ({curations.length})
              </button>
              <button
                type="button"
                onClick={() => setListFilterSurface('hero')}
                className={`rounded-lg px-2.5 py-1 text-xs font-medium transition ${
                  listFilterSurface === 'hero'
                    ? 'bg-orange-600 text-white shadow-xs font-semibold'
                    : 'text-slate-500 hover:bg-slate-50 dark:hover:bg-white/5'
                }`}
              >
                Hero ({heroCount})
              </button>
              <button
                type="button"
                onClick={() => setListFilterSurface('podium')}
                className={`rounded-lg px-2.5 py-1 text-xs font-medium transition ${
                  listFilterSurface === 'podium'
                    ? 'bg-orange-600 text-white shadow-xs font-semibold'
                    : 'text-slate-500 hover:bg-slate-50 dark:hover:bg-white/5'
                }`}
              >
                Podium ({podiumCount})
              </button>
              <button
                type="button"
                onClick={() => setListFilterSurface('collection')}
                className={`rounded-lg px-2.5 py-1 text-xs font-medium transition ${
                  listFilterSurface === 'collection'
                    ? 'bg-orange-600 text-white shadow-xs font-semibold'
                    : 'text-slate-500 hover:bg-slate-50 dark:hover:bg-white/5'
                }`}
              >
                Collection ({collectionCount})
              </button>
            </div>

            <div className="relative w-full sm:w-48">
              <IconSearchMinimal className="absolute left-2.5 top-1/2 -translate-y-1/2 h-3.5 w-3.5 text-slate-400" />
              <input
                value={listSearch}
                onChange={(e) => setListSearch(e.target.value)}
                placeholder="Search pins or slots..."
                className="w-full rounded-lg border border-slate-200 dark:border-white/10 bg-slate-50 dark:bg-white/[0.03] pl-8 pr-2.5 py-1 text-xs outline-none focus:border-orange-500"
              />
            </div>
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
          ) : filteredCurations.length === 0 ? (
            <EmptyState
              icon={IconSpotlights}
              title="No Matching Spotlight Pins"
              description={
                listSearch || listFilterSurface !== 'all'
                  ? 'No curations matched your current filter or search criteria.'
                  : 'Discover Hero, Hall of Fame, and Collection rails currently use algorithmic trending defaults until custom titles are pinned.'
              }
              action={
                listSearch || listFilterSurface !== 'all'
                  ? {
                      label: 'Reset Filters',
                      onClick: () => {
                        setListFilterSurface('all');
                        setListSearch('');
                      },
                    }
                  : undefined
              }
            />
          ) : (
            <div className="grid grid-cols-1 md:grid-cols-2 gap-3">
              {filteredCurations.map((c) => (
                <div
                  key={c.id}
                  className={`rounded-xl border p-3.5 flex items-start gap-3 transition bg-white dark:bg-[#141b29] ${
                    selectedIds.has(c.id)
                      ? 'border-orange-500 bg-orange-500/[0.04]'
                      : 'border-slate-200 dark:border-white/10 hover:border-orange-500/40'
                  } ${!c.is_active ? 'opacity-60' : ''}`}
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
                      onError={(e) => {
                        (e.target as HTMLElement).style.display = 'none';
                      }}
                      className="h-20 w-14 rounded-lg object-cover shrink-0 border border-slate-200 dark:border-white/10 shadow-xs cursor-pointer"
                      onClick={() => onInspectAnime(c.anime_id)}
                    />
                  ) : (
                    <div className="h-20 w-14 rounded-lg bg-slate-100 dark:bg-white/5 flex items-center justify-center shrink-0 text-slate-400">
                      <IconImageOff className="h-5 w-5" />
                    </div>
                  )}

                  <div className="min-w-0 flex-1 flex flex-col justify-between h-full space-y-1.5">
                    <div>
                      <div className="flex items-center gap-1.5 flex-wrap">
                        <span className="rounded px-1.5 py-0.5 text-[10px] font-bold uppercase bg-orange-500/15 text-orange-600 dark:text-orange-400">
                          {c.surface}
                        </span>
                        <span className="font-mono text-[11px] text-slate-500 dark:text-slate-400">{c.slot_key}</span>

                        {/* Active / Paused Indicator */}
                        <button
                          type="button"
                          onClick={() => updateMut.mutate({ id: c.id, payload: { is_active: !c.is_active } })}
                          className={`rounded px-1.5 py-0.5 text-[9px] font-semibold transition ml-auto ${
                            c.is_active
                              ? 'bg-emerald-500/15 text-emerald-600 dark:text-emerald-400 hover:bg-emerald-500/25'
                              : 'bg-slate-200 dark:bg-white/10 text-slate-500 hover:bg-slate-300'
                          }`}
                          title="Click to Toggle Active Status"
                        >
                          {c.is_active ? 'Active' : 'Paused'}
                        </button>
                      </div>

                      <button
                        onClick={() => onInspectAnime(c.anime_id)}
                        className="text-sm font-semibold truncate block hover:text-orange-500 text-left w-full mt-1 transition"
                      >
                        {c.custom_title || c.anime_title}
                      </button>

                      {c.custom_subtitle && (
                        <p className="text-[11px] text-slate-500 dark:text-slate-400 line-clamp-1">
                          {c.custom_subtitle}
                        </p>
                      )}
                    </div>

                    <div className="flex items-center justify-between pt-1 border-t border-slate-100 dark:border-white/5 mt-auto text-xs">
                      <div className="flex items-center gap-1">
                        <span className="text-[10px] text-slate-400 font-mono">Prio {c.priority}</span>
                        <button
                          type="button"
                          onClick={() =>
                            updateMut.mutate({
                              id: c.id,
                              payload: { priority: Math.max(1, c.priority - 1) },
                            })
                          }
                          className="h-5 w-5 rounded hover:bg-slate-100 dark:hover:bg-white/10 flex items-center justify-center text-slate-400 hover:text-slate-800 dark:hover:text-slate-200"
                          title="Decrease Priority"
                        >
                          <IconChevronDown className="h-3 w-3" />
                        </button>
                        <button
                          type="button"
                          onClick={() =>
                            updateMut.mutate({
                              id: c.id,
                              payload: { priority: Math.min(100, c.priority + 1) },
                            })
                          }
                          className="h-5 w-5 rounded hover:bg-slate-100 dark:hover:bg-white/10 flex items-center justify-center text-slate-400 hover:text-slate-800 dark:hover:text-slate-200"
                          title="Increase Priority"
                        >
                          <IconChevronUp className="h-3 w-3" />
                        </button>
                      </div>

                      <div className="flex items-center gap-2">
                        <button
                          type="button"
                          onClick={() => openEditModal(c)}
                          className="inline-flex items-center gap-1 text-[11px] text-slate-500 hover:text-orange-500 transition"
                        >
                          <IconEditMinimal className="h-3 w-3" /> Edit
                        </button>

                        <button
                          type="button"
                          onClick={() => deleteMut.mutate(c.id)}
                          className="inline-flex items-center gap-1 text-[11px] text-rose-500 hover:text-rose-400 transition"
                        >
                          <IconTrash className="h-3 w-3" /> Unpin
                        </button>
                      </div>
                    </div>
                  </div>
                </div>
              ))}
            </div>
          )}
        </div>
      </div>

      {/* Edit Curation Modal */}
      {editingCuration && (
        <div className="fixed inset-0 z-50 flex items-center justify-center bg-black/60 backdrop-blur-xs p-4">
          <div className="w-full max-w-md rounded-xl border border-slate-200 dark:border-white/10 bg-white dark:bg-[#141b29] p-5 space-y-4 shadow-xl">
            <div className="flex items-center justify-between">
              <div>
                <h4 className="font-bold text-sm">Edit Editorial Pin #{editingCuration.id}</h4>
                <p className="text-xs text-slate-500 dark:text-slate-400">
                  Update surface properties for {editingCuration.anime_title}
                </p>
              </div>
              <button
                type="button"
                onClick={() => setEditingCuration(null)}
                className="text-slate-400 hover:text-slate-200"
              >
                <IconX className="h-4 w-4" />
              </button>
            </div>

            <form onSubmit={handleSaveEdit} className="space-y-3 text-xs">
              <div>
                <label className="block font-medium text-slate-500 mb-1">Slot Key</label>
                <input
                  type="text"
                  value={editSlotKey}
                  onChange={(e) => setEditSlotKey(e.target.value)}
                  className="w-full rounded-lg border border-slate-200 dark:border-white/10 bg-slate-50 dark:bg-white/[0.03] px-3 py-1.5 font-mono outline-none focus:border-orange-500"
                />
              </div>

              <div>
                <label className="block font-medium text-slate-500 mb-1">Priority Weight (1–100)</label>
                <input
                  type="number"
                  min={1}
                  max={100}
                  value={editPriority}
                  onChange={(e) => setEditPriority(e.target.value)}
                  className="w-full rounded-lg border border-slate-200 dark:border-white/10 bg-slate-50 dark:bg-white/[0.03] px-3 py-1.5 font-mono outline-none focus:border-orange-500"
                />
              </div>

              <div>
                <label className="block font-medium text-slate-500 mb-1">Custom Headline</label>
                <input
                  type="text"
                  value={editTitle}
                  onChange={(e) => setEditTitle(e.target.value)}
                  placeholder="Leave empty to use anime title"
                  className="w-full rounded-lg border border-slate-200 dark:border-white/10 bg-slate-50 dark:bg-white/[0.03] px-3 py-1.5 outline-none focus:border-orange-500"
                />
              </div>

              <div>
                <label className="block font-medium text-slate-500 mb-1">Custom Subtitle / Pitch</label>
                <input
                  type="text"
                  value={editSubtitle}
                  onChange={(e) => setEditSubtitle(e.target.value)}
                  className="w-full rounded-lg border border-slate-200 dark:border-white/10 bg-slate-50 dark:bg-white/[0.03] px-3 py-1.5 outline-none focus:border-orange-500"
                />
              </div>

              <div>
                <label className="block font-medium text-slate-500 mb-1">Custom Wide Banner URL</label>
                <input
                  type="text"
                  value={editBanner}
                  onChange={(e) => setEditBanner(e.target.value)}
                  placeholder="https://..."
                  className="w-full rounded-lg border border-slate-200 dark:border-white/10 bg-slate-50 dark:bg-white/[0.03] px-3 py-1.5 font-mono outline-none focus:border-orange-500"
                />
              </div>

              <div className="flex items-center gap-2 pt-1">
                <input
                  type="checkbox"
                  id="editIsActive"
                  checked={editIsActive}
                  onChange={(e) => setEditIsActive(e.target.checked)}
                  className="h-4 w-4 rounded border-slate-300 dark:border-white/20 accent-orange-600 cursor-pointer"
                />
                <label htmlFor="editIsActive" className="text-xs font-medium cursor-pointer">
                  Active (display on client discover surfaces)
                </label>
              </div>

              <div className="flex justify-end gap-2 pt-3 border-t border-slate-100 dark:border-white/5">
                <button
                  type="button"
                  onClick={() => setEditingCuration(null)}
                  className="rounded-lg border border-slate-200 dark:border-white/10 px-3 py-1.5 text-xs font-medium hover:bg-slate-50 dark:hover:bg-white/5 transition"
                >
                  Cancel
                </button>
                <button
                  type="submit"
                  disabled={updateMut.isPending}
                  className="rounded-lg bg-orange-600 disabled:opacity-50 text-white px-3.5 py-1.5 text-xs font-semibold hover:bg-orange-500 transition shadow-xs"
                >
                  {updateMut.isPending ? 'Saving...' : 'Save Changes'}
                </button>
              </div>
            </form>
          </div>
        </div>
      )}
    </div>
  );
};
