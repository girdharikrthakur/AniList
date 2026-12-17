import React, { useId, useMemo, useRef, useState } from 'react';
import { useMutation, useQuery, useQueryClient } from '@tanstack/react-query';
import { useDialogAccessibility } from '../hooks/useDialogAccessibility';
import {
  IconPin,
  IconTrash,
  IconPlus,
  IconTrophy,
  IconTrophyCup,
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
import { adminApi, resolveMediaUrl } from '../lib/api';
import { extractErrorMessage } from '../lib/errorUtils';
import { BulkActionBar } from '../components/BulkActionBar';
import { EmptyState } from '../components/EmptyState';
import { ErrorStateCard } from '../components/ErrorStateCard';
import { useConfirm } from '../components/ConfirmModal';
import { HallOfFamePodiumConsole } from '../components/HallOfFamePodiumConsole';
import { TournamentsConsole } from '../components/TournamentsConsole';
import type { AdminAnimeRow, EditorialCurationItem, EditorialCurationUpdatePayload } from '../types/admin';

interface CurationsPageProps {
  currentUserRole?: string;
  onToast: (msg: string, tone?: 'ok' | 'err') => void;
  onInspectAnime: (animeId: number) => void;
  onNavigate?: (tab: string) => void;
}

export const CurationsPage: React.FC<CurationsPageProps> = ({
  currentUserRole,
  onToast,
  onInspectAnime,
  onNavigate,
}) => {
  const qc = useQueryClient();
  const confirm = useConfirm();
  const canDelete = currentUserRole === 'admin' || currentUserRole === 'super_admin';
  const [surface, setSurface] = useState<'hero' | 'podium' | 'collection' | 'tournaments'>('hero');
  const [showTrash, setShowTrash] = useState(false);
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
  const [listFilterSurface, setListFilterSurface] = useState<'all' | 'hero' | 'podium' | 'collection'>('hero');
  const [listSearch, setListSearch] = useState('');

  // Editing state for modal
  const [editingCuration, setEditingCuration] = useState<EditorialCurationItem | null>(null);
  const [editSlotKey, setEditSlotKey] = useState('');
  const [editPriority, setEditPriority] = useState('1');
  const [editTitle, setEditTitle] = useState('');
  const [editSubtitle, setEditSubtitle] = useState('');
  const [editBanner, setEditBanner] = useState('');
  const [editIsActive, setEditIsActive] = useState(true);
  const editDialogRef = useRef<HTMLDivElement>(null);
  const editTitleId = useId();
  const editSlotInputId = useId();
  const editPriorityInputId = useId();
  const editHeadlineInputId = useId();
  const editSubtitleInputId = useId();
  const editBannerInputId = useId();

  useDialogAccessibility({
    isOpen: Boolean(editingCuration),
    onClose: () => setEditingCuration(null),
    containerRef: editDialogRef,
  });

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
    tournaments: {
      label: 'Community Tournaments',
      hint: 'Create and manage seasonal 2, 4, or 8-anime tournament brackets.',
      icon: IconTrophyCup,
      defaultSlot: 'tournament',
    },
  };

  const handleSwitchSurface = (s: 'hero' | 'podium' | 'collection' | 'tournaments') => {
    setSurface(s);
    setSlotKey(surfaceMeta[s].defaultSlot);
    if (s !== 'tournaments') {
      setListFilterSurface(s);
    }
  };

  const { data: curations = [], isLoading, isError, refetch } = useQuery({
    queryKey: ['admin-curations', showTrash],
    queryFn: () => adminApi.listCurations(undefined, showTrash),
  });

  const { data: quickResults } = useQuery({
    queryKey: ['curation-search', quickQuery],
    queryFn: async () => {
      const localRes = await adminApi.listAnime({ q: quickQuery, per_page: 6 });
      if (localRes.items.length >= 6) return localRes;
      try {
        const onlineRes = await adminApi.searchOnlineCatalog(quickQuery, 8);
        const existingIds = new Set(localRes.items.map((x) => x.id));
        const merged = [...localRes.items];
        for (const item of onlineRes.items) {
          if (!existingIds.has(item.id)) {
            existingIds.add(item.id);
            merged.push({
              id: item.id,
              anilist_id: item.anilist_id ?? null,
              mal_id: null,
              title_romaji: item.title_romaji,
              title_english: item.title_english ?? null,
              cover_image_large: item.cover_image_large ?? null,
              banner_image: item.banner_image ?? null,
              status: item.status ?? null,
              format: item.format ?? null,
              episodes: item.episodes ?? null,
              season_year: item.season_year ?? null,
              avg_score: item.avg_score ?? null,
              popularity: item.popularity ?? null,
              source: 'online',
              is_custom: false,
              is_deleted: false,
              genres: [],
              updated_at: null,
            });
          }
        }
        return { ...localRes, items: merged, total: Math.max(localRes.total, merged.length) };
      } catch {
        return localRes;
      }
    },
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

  // Active Hero Spotlight Pins for live preview
  const heroCurations = useMemo(
    () => curations.filter((c) => c.surface === 'hero' && c.is_active),
    [curations]
  );
  const [selectedHeroPreviewId, setSelectedHeroPreviewId] = useState<number | null>(null);

  const isHeroDrafting = Boolean(activeAnime || animeId || customTitle || customSubtitle || customBanner);

  const activeHeroPin = useMemo(() => {
    if (selectedHeroPreviewId) {
      const found = heroCurations.find((c) => c.id === selectedHeroPreviewId);
      if (found) return found;
    }
    return heroCurations[0] || null;
  }, [heroCurations, selectedHeroPreviewId]);

  // Query anime details for the previewed pin if not drafting
  const livePinAnimeId = !isHeroDrafting && activeHeroPin ? activeHeroPin.anime_id : null;
  const { data: livePinAnimeDetail } = useQuery({
    queryKey: ['curation-live-hero-detail', livePinAnimeId],
    queryFn: () => adminApi.getAnimeDetail(Number(livePinAnimeId)),
    enabled: Boolean(livePinAnimeId && Number(livePinAnimeId) > 0),
  });

  // Consolidated preview data
  const heroPreviewData = useMemo(() => {
    if (isHeroDrafting) {
      const banner = customBanner || activeAnime?.banner_image || activeAnime?.cover_image_large || null;
      const title = customTitle || activeAnime?.title_english || activeAnime?.title_romaji || 'Draft Title';
      const subtitle = customSubtitle || 'Featured title on Discover';
      const slot = slotKey || 'hero_1';
      const prio = priority || '1';
      const score = activeAnime?.avg_score ?? null;
      const format = activeAnime?.format || 'TV';
      const year = activeAnime?.season_year || 2026;
      const idNum = activeAnime?.id || (animeId ? Number(animeId) : null);
      return {
        isDraft: true,
        banner,
        title,
        subtitle,
        slot,
        priority: prio,
        score,
        format,
        year,
        animeId: idNum,
      };
    }

    if (activeHeroPin) {
      const banner = activeHeroPin.custom_banner || livePinAnimeDetail?.banner_image || activeHeroPin.anime_cover || livePinAnimeDetail?.cover_image_large || null;
      const title = activeHeroPin.custom_title || livePinAnimeDetail?.title_english || activeHeroPin.anime_title || livePinAnimeDetail?.title_romaji || 'Hero Spotlight';
      const subtitle = activeHeroPin.custom_subtitle || 'Featured masterpiece on Discover';
      const slot = activeHeroPin.slot_key;
      const prio = String(activeHeroPin.priority);
      const score = livePinAnimeDetail?.avg_score ?? null;
      const format = livePinAnimeDetail?.format || 'TV';
      const year = livePinAnimeDetail?.season_year || null;
      const idNum = activeHeroPin.anime_id;
      return {
        isDraft: false,
        banner,
        title,
        subtitle,
        slot,
        priority: prio,
        score,
        format,
        year,
        animeId: idNum,
      };
    }

    return null;
  }, [isHeroDrafting, activeAnime, animeId, customBanner, customTitle, customSubtitle, slotKey, priority, activeHeroPin, livePinAnimeDetail]);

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
      const msg = extractErrorMessage(err, 'Failed to save curation');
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
      const msg = extractErrorMessage(err, 'Failed to update curation');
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
      const msg = extractErrorMessage(err, 'Failed to remove curation');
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

  const restoreMut = useMutation({
    mutationFn: (id: number) => adminApi.restoreCuration(id),
    onSuccess: (restored) => {
      qc.invalidateQueries({ queryKey: ['admin-curations'] });
      qc.invalidateQueries({ queryKey: ['admin-hall-of-fame'] });
      onToast(`Restored pin #${restored.id} (${restored.anime_title})`);
    },
    onError: (err: unknown) => {
      onToast(extractErrorMessage(err, 'Failed to restore curation'), 'err');
    },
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

  // Filtered active / trash pins
  const filteredCurations = useMemo(() => {
    return curations.filter((c) => {
      if (showTrash ? !c.is_deleted : Boolean(c.is_deleted)) {
        return false;
      }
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
  }, [curations, showTrash, listFilterSurface, listSearch]);

  const activeCurations = useMemo(() => curations.filter((c) => !c.is_deleted), [curations]);
  const heroCount = useMemo(() => activeCurations.filter((c) => c.surface === 'hero').length, [activeCurations]);
  const podiumCount = useMemo(() => activeCurations.filter((c) => c.surface === 'podium').length, [activeCurations]);
  const collectionCount = useMemo(() => activeCurations.filter((c) => c.surface === 'collection').length, [activeCurations]);
  const trashCount = useMemo(() => curations.filter((c) => Boolean(c.is_deleted)).length, [curations]);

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

      {/* Primary Surface Navigation Tabs */}
      <div className="flex items-center gap-2 border-b border-slate-200/80 dark:border-white/[0.08] pb-3 flex-wrap">
        {(['hero', 'podium', 'collection', ...(canDelete ? (['tournaments'] as const) : ([] as const))] as const).map((s) => {
          const count = s === 'hero' ? heroCount : s === 'podium' ? podiumCount : collectionCount;
          const Icon = surfaceMeta[s].icon;
          const isActive = surface === s;
          return (
            <button
              key={s}
              type="button"
              onClick={() => handleSwitchSurface(s)}
              className={`inline-flex items-center gap-2 rounded-xl px-3.5 py-2 text-xs font-semibold transition border ${
                isActive
                  ? 'border-orange-500 bg-orange-500/15 text-orange-600 dark:text-orange-400 shadow-xs'
                  : 'border-slate-200 dark:border-white/10 hover:bg-slate-50 dark:hover:bg-white/5 text-slate-600 dark:text-slate-400'
              }`}
            >
              <Icon className={`h-4 w-4 ${isActive ? 'text-orange-500' : 'text-slate-400'}`} />
              <span>{surfaceMeta[s].label}</span>
              {s !== 'tournaments' && (
                <span
                  className={`text-[10px] px-1.5 py-0.5 rounded-full font-mono font-semibold ${
                    isActive
                      ? 'bg-orange-500/20 text-orange-600 dark:text-orange-300'
                      : 'bg-slate-100 dark:bg-white/10 text-slate-500 dark:text-slate-400'
                  }`}
                >
                  {count}
                </span>
              )}
            </button>
          );
        })}
      </div>

      {/* Interactive Community Tournaments Console */}
      {surface === 'tournaments' && canDelete && (
        <TournamentsConsole
          onToast={onToast}
          canManage={canDelete}
        />
      )}

      {/* Interactive Hall of Fame Podium Console */}
      {surface === 'podium' && (
        <HallOfFamePodiumConsole
          onToast={onToast}
          onInspectAnime={onInspectAnime}
        />
      )}

      {/* Live Hero Carousel Preview Stage */}
      {surface === 'hero' && (
        <div className="rounded-xl border border-slate-200 dark:border-white/10 bg-white dark:bg-[#141b29] p-4 space-y-3 shadow-xs">
          <div className="flex flex-wrap items-center justify-between gap-2">
            <div className="flex items-center gap-2">
              <IconSpotlights className="h-4 w-4 text-orange-500" />
              <h3 className="text-xs font-bold tracking-tight">Hero Carousel Banner Preview</h3>
              {heroPreviewData?.isDraft ? (
                <span className="rounded bg-amber-500/15 text-amber-600 dark:text-amber-400 text-[9px] font-bold px-2 py-0.5 uppercase tracking-wide">
                  Form Draft
                </span>
              ) : heroPreviewData ? (
                <span className="rounded bg-emerald-500/15 text-emerald-600 dark:text-emerald-400 text-[9px] font-bold px-2 py-0.5 uppercase tracking-wide">
                  Live Published
                </span>
              ) : null}
            </div>

            <div className="flex items-center gap-2">
              {/* Slot selector pills for multiple hero pins */}
              {!isHeroDrafting && heroCurations.length > 1 && (
                <div className="flex items-center gap-1">
                  <span className="text-[10px] text-slate-400 font-mono">Slot:</span>
                  {heroCurations.map((c) => (
                    <button
                      key={c.id}
                      type="button"
                      onClick={() => setSelectedHeroPreviewId(c.id)}
                      className={`text-[10px] font-mono px-1.5 py-0.5 rounded border transition ${
                        (selectedHeroPreviewId === c.id || (!selectedHeroPreviewId && activeHeroPin?.id === c.id))
                          ? 'border-orange-500 bg-orange-500/20 text-orange-600 dark:text-orange-400 font-bold'
                          : 'border-slate-200 dark:border-white/10 text-slate-400 hover:text-slate-200'
                      }`}
                    >
                      {c.slot_key}
                    </button>
                  ))}
                </div>
              )}

              {isHeroDrafting && (
                <button
                  type="button"
                  onClick={handleClearSelectedAnime}
                  className="text-[11px] font-medium text-slate-400 hover:text-rose-500 transition"
                >
                  Reset to Live
                </button>
              )}

              <button
                type="button"
                onClick={() => setShowLivePreview((prev) => !prev)}
                className="text-xs font-medium text-slate-500 hover:text-orange-500 transition ml-1"
              >
                {showLivePreview ? 'Collapse Preview' : 'Show Preview'}
              </button>
            </div>
          </div>

          {showLivePreview && (
            <>
              {heroPreviewData ? (
                <div className="relative h-44 sm:h-48 w-full rounded-xl overflow-hidden border border-slate-200/80 dark:border-white/[0.08] bg-slate-900 text-white shadow-inner flex flex-col justify-end p-4">
                  {/* Background Backdrop Image */}
                  {heroPreviewData.banner ? (
                    <img
                      src={resolveMediaUrl(heroPreviewData.banner)}
                      alt=""
                      onError={(e) => {
                        (e.target as HTMLElement).style.display = 'none';
                      }}
                      className="absolute inset-0 h-full w-full object-cover object-center filter brightness-[0.72] transition-all duration-300"
                    />
                  ) : (
                    <div className="absolute inset-0 bg-gradient-to-tr from-slate-950 via-slate-900 to-slate-800" />
                  )}

                  {/* Gradient Scrim */}
                  <div className="absolute inset-0 bg-gradient-to-t from-black via-black/45 to-transparent" />
                  <div className="absolute inset-0 bg-gradient-to-r from-black/85 via-black/30 to-transparent" />

                  {/* Foreground Content */}
                  <div className="relative z-10 max-w-xl space-y-1">
                    <div className="flex items-center gap-1.5 flex-wrap">
                      <span className="rounded bg-orange-600 px-1.5 py-0.5 text-[9px] font-bold uppercase tracking-wider text-white shadow-xs">
                        Editor&apos;s Pick
                      </span>
                      <span className="rounded bg-black/60 backdrop-blur-xs px-1.5 py-0.5 text-[9px] font-mono text-slate-300">
                        Slot: {heroPreviewData.slot}
                      </span>
                      {heroPreviewData.priority && (
                        <span className="rounded bg-black/60 backdrop-blur-xs px-1.5 py-0.5 text-[9px] font-mono text-slate-300">
                          Prio: {heroPreviewData.priority}
                        </span>
                      )}
                      {heroPreviewData.score != null && (
                        <span className="rounded bg-amber-500/90 text-black px-1.5 py-0.5 text-[9px] font-mono font-bold">
                          {heroPreviewData.score.toFixed(1)}
                        </span>
                      )}
                    </div>

                    <h4 className="text-sm sm:text-base font-bold tracking-tight line-clamp-1 drop-shadow-md text-white">
                      {heroPreviewData.title}
                    </h4>

                    <p className="text-[11px] sm:text-xs text-slate-200 line-clamp-1 drop-shadow-sm font-normal">
                      {heroPreviewData.subtitle}
                    </p>

                    <div className="text-[10px] text-slate-300 pt-0.5 font-mono">
                      {heroPreviewData.format} · Season {heroPreviewData.year || 2026}
                      {heroPreviewData.animeId ? ` · Anime #${heroPreviewData.animeId}` : ''}
                    </div>
                  </div>
                </div>
              ) : (
                <div className="relative h-32 w-full rounded-xl border border-dashed border-slate-300 dark:border-white/10 bg-slate-50 dark:bg-white/[0.02] flex flex-col items-center justify-center p-4 text-center">
                  <IconSpotlights className="h-5 w-5 text-slate-400 mb-1.5" />
                  <div className="text-xs font-semibold text-slate-700 dark:text-slate-300">No Active Hero Spotlight Pinned</div>
                  <p className="text-[11px] text-slate-500 dark:text-slate-400 max-w-sm mt-0.5">
                    Search and select an anime in the form below to preview and publish a featured title to the Discover hero carousel.
                  </p>
                </div>
              )}
            </>
          )}
        </div>
      )}

      {surface !== 'tournaments' && (
      <div className="grid grid-cols-1 xl:grid-cols-3 gap-6">
        {/* Pin Creator Form */}
        <div className="rounded-xl border border-slate-200 dark:border-white/10 bg-white dark:bg-[#141b29] p-5 space-y-4 shadow-xs h-fit">
          <div className="flex items-center justify-between">
            <div className="flex items-center gap-2 font-semibold text-sm">
              <IconPin className="h-4 w-4 text-orange-500" />
              <span>Pin Anime to Surface</span>
            </div>
            <span className="rounded bg-orange-500/15 text-orange-600 dark:text-orange-400 text-[10px] font-mono font-bold px-2 py-0.5 uppercase">
              {surface}
            </span>
          </div>

          <div className="space-y-3 text-xs">
            {/* Target Surface Indicator Badge */}
            <div className="rounded-lg border border-slate-200/80 dark:border-white/[0.08] bg-slate-50/70 dark:bg-white/[0.02] p-2.5 flex items-center gap-2.5">
              <div className="h-7 w-7 rounded-lg bg-orange-500/10 text-orange-500 flex items-center justify-center shrink-0">
                {surface === 'hero' ? (
                  <IconSpotlights className="h-3.5 w-3.5" />
                ) : surface === 'podium' ? (
                  <IconTrophy className="h-3.5 w-3.5" />
                ) : (
                  <IconLayers className="h-3.5 w-3.5" />
                )}
              </div>
              <div className="min-w-0 flex-1">
                <div className="font-semibold text-slate-900 dark:text-white truncate">
                  {surfaceMeta[surface].label}
                </div>
                <p className="text-[11px] text-slate-500 dark:text-slate-400 line-clamp-1">
                  {surfaceMeta[surface].hint}
                </p>
              </div>
            </div>

            {/* Quick Search Helper */}
            <div>
              <label htmlFor="curation-search-anime" className="block font-medium text-slate-500 dark:text-slate-400 mb-1">
                Search Anime by Title
              </label>
              <div className="relative">
                <IconSearchMinimal className="absolute left-2.5 top-1/2 -translate-y-1/2 h-3.5 w-3.5 text-slate-400" />
                <input
                  id="curation-search-anime"
                  value={quickQuery}
                  onChange={(e) => setQuickQuery(e.target.value)}
                  placeholder="Type title to search DB + online catalog..."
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
                          src={resolveMediaUrl(r.cover_image_large)}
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
                    src={resolveMediaUrl(activeAnime.cover_image_large)}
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
                <label htmlFor="curation-direct-anime-id" className="block font-medium text-slate-500 dark:text-slate-400 mb-1">
                  Or Enter Anime ID Directly
                </label>
                <input
                  id="curation-direct-anime-id"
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
                <label htmlFor="curation-slot-key" className="block font-medium text-slate-500 dark:text-slate-400">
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
                  {surface === 'collection' && (
                    <>
                      {['collection_1', 'collection_2', 'collection_3'].map((k) => (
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
                id="curation-slot-key"
                value={slotKey}
                onChange={(e) => setSlotKey(e.target.value)}
                placeholder={surfaceMeta[surface].defaultSlot}
                className="w-full rounded-lg border border-slate-200 dark:border-white/10 bg-slate-50 dark:bg-white/[0.03] px-3 py-1.5 font-mono outline-none focus:border-orange-500"
              />
            </div>

            {/* Headline */}
            <div>
              <label htmlFor="curation-custom-title" className="block font-medium text-slate-500 dark:text-slate-400 mb-1">
                Custom Headline (optional override)
              </label>
              <input
                id="curation-custom-title"
                value={customTitle}
                onChange={(e) => setCustomTitle(e.target.value)}
                placeholder="e.g. Trending Masterpiece of the Season"
                className="w-full rounded-lg border border-slate-200 dark:border-white/10 bg-slate-50 dark:bg-white/[0.03] px-3 py-1.5 outline-none focus:border-orange-500"
              />
            </div>

            {/* Subtitle */}
            <div>
              <label htmlFor="curation-custom-subtitle" className="block font-medium text-slate-500 dark:text-slate-400 mb-1">
                Custom Subtitle / Pitch (optional override)
              </label>
              <input
                id="curation-custom-subtitle"
                value={customSubtitle}
                onChange={(e) => setCustomSubtitle(e.target.value)}
                placeholder="e.g. Catch the epic finale streaming now"
                className="w-full rounded-lg border border-slate-200 dark:border-white/10 bg-slate-50 dark:bg-white/[0.03] px-3 py-1.5 outline-none focus:border-orange-500"
              />
            </div>

            {/* Custom Wide Banner */}
            <div>
              <label htmlFor="curation-custom-banner" className="block font-medium text-slate-500 dark:text-slate-400 mb-1">
                Custom Wide Banner Image URL (optional)
              </label>
              <input
                id="curation-custom-banner"
                value={customBanner}
                onChange={(e) => setCustomBanner(e.target.value)}
                placeholder="https://..."
                className="w-full rounded-lg border border-slate-200 dark:border-white/10 bg-slate-50 dark:bg-white/[0.03] px-3 py-1.5 font-mono outline-none focus:border-orange-500"
              />
            </div>

            {/* Priority Weight (Validated 1 to 100) */}
            <div>
              <label htmlFor="curation-priority-weight" className="block font-medium text-slate-500 dark:text-slate-400 mb-1">
                Priority Weight (1–100, higher displays first)
              </label>
              <div className="flex items-center gap-2">
                <input
                  id="curation-priority-weight"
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
            <div className="flex items-center gap-1.5 flex-wrap">
              <span className="text-xs font-medium text-slate-500 dark:text-slate-400">Filter:</span>
              <button
                type="button"
                onClick={() => {
                  setShowTrash(false);
                  setListFilterSurface(surface);
                }}
                className={`rounded-lg px-2.5 py-1 text-xs font-medium transition ${
                  !showTrash && listFilterSurface === surface
                    ? 'bg-orange-600 text-white shadow-xs font-semibold'
                    : 'text-slate-500 hover:bg-slate-50 dark:hover:bg-white/5'
                }`}
              >
                {surfaceMeta[surface].label} ({surface === 'hero' ? heroCount : surface === 'podium' ? podiumCount : collectionCount})
              </button>
              <button
                type="button"
                onClick={() => {
                  setShowTrash(false);
                  setListFilterSurface('all');
                }}
                className={`rounded-lg px-2.5 py-1 text-xs font-medium transition ${
                  !showTrash && listFilterSurface === 'all'
                    ? 'bg-orange-600 text-white shadow-xs font-semibold'
                    : 'text-slate-500 hover:bg-slate-50 dark:hover:bg-white/5'
                }`}
              >
                All Surfaces ({activeCurations.length})
              </button>
              {canDelete && (
                <button
                  type="button"
                  onClick={() => {
                    setShowTrash((prev) => !prev);
                    setSelectedIds(new Set());
                  }}
                  className={`rounded-lg px-2.5 py-1 text-xs font-medium transition ${
                    showTrash
                      ? 'bg-rose-600 text-white shadow-xs font-semibold'
                      : 'text-slate-500 hover:bg-slate-50 dark:hover:bg-white/5'
                  }`}
                >
                  Trash{showTrash ? ` (${trashCount})` : ''}
                </button>
              )}
            </div>

            <div className="relative w-full sm:w-48">
              <IconSearchMinimal className="absolute left-2.5 top-1/2 -translate-y-1/2 h-3.5 w-3.5 text-slate-400" />
              <input
                aria-label="Search editorial pins or slots"
                value={listSearch}
                onChange={(e) => setListSearch(e.target.value)}
                placeholder="Search pins or slots..."
                className="w-full rounded-lg border border-slate-200 dark:border-white/10 bg-slate-50 dark:bg-white/[0.03] pl-8 pr-2.5 py-1 text-xs outline-none focus:border-orange-500"
              />
            </div>
          </div>

          {canDelete && !showTrash && (
            <BulkActionBar
              selectedCount={selectedIds.size}
              entityLabel="editorial pin(s)"
              onClear={() => setSelectedIds(new Set())}
              onBulkDelete={() => bulkDeleteMut.mutate(Array.from(selectedIds))}
              isDeleting={bulkDeleteMut.isPending}
            />
          )}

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
                listSearch || listFilterSurface !== surface
                  ? {
                      label: 'Reset Filters',
                      onClick: () => {
                        setListFilterSurface(surface);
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
                    aria-label={`Select editorial pin ${c.custom_title || c.anime_title || c.slot_key}`}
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
                      src={resolveMediaUrl(c.anime_cover)}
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
                        {c.is_deleted ? (
                          canDelete && (
                            <button
                              type="button"
                              disabled={restoreMut.isPending}
                              onClick={() => restoreMut.mutate(c.id)}
                              className="inline-flex items-center gap-1 text-[11px] font-semibold text-emerald-600 dark:text-emerald-400 hover:text-emerald-500 transition disabled:opacity-50"
                            >
                              <IconRefresh className="h-3 w-3" /> Restore
                            </button>
                          )
                        ) : (
                          <>
                            <button
                              type="button"
                              onClick={() => openEditModal(c)}
                              className="inline-flex items-center gap-1 text-[11px] text-slate-500 hover:text-orange-500 transition"
                            >
                              <IconEditMinimal className="h-3 w-3" /> Edit
                            </button>

                            {canDelete && (
                              <button
                                type="button"
                                onClick={async () => {
                                  const ok = await confirm({
                                    title: 'Unpin Curation?',
                                    message: `Remove "${c.anime_title || c.custom_title || `#${c.id}`}" from active curations?`,
                                    confirmLabel: 'Unpin',
                                    variant: 'danger',
                                  });
                                  if (ok) deleteMut.mutate(c.id);
                                }}
                                className="inline-flex items-center gap-1 text-[11px] text-rose-500 hover:text-rose-400 transition"
                              >
                                <IconTrash className="h-3 w-3" /> Unpin
                              </button>
                            )}
                          </>
                        )}
                      </div>
                    </div>
                  </div>
                </div>
              ))}
            </div>
          )}
        </div>
      </div>
      )}

      {/* Edit Curation Modal */}
      {editingCuration && (
        <div
          ref={editDialogRef}
          role="dialog"
          aria-modal="true"
          aria-labelledby={editTitleId}
          tabIndex={-1}
          onMouseDown={(e) => {
            if (e.target === e.currentTarget) setEditingCuration(null);
          }}
          className="fixed inset-0 z-50 flex items-center justify-center bg-black/60 backdrop-blur-xs p-4"
        >
          <div className="glass-surface-overlay w-full max-w-md rounded-2xl border border-slate-200/80 dark:border-white/10 p-5 space-y-4">
            <div className="flex items-center justify-between">
              <div>
                <h4 id={editTitleId} className="font-bold text-sm">Edit Editorial Pin #{editingCuration.id}</h4>
                <p className="text-xs text-slate-500 dark:text-slate-400">
                  Update surface properties for {editingCuration.anime_title}
                </p>
              </div>
              <button
                type="button"
                aria-label="Close edit curation modal"
                onClick={() => setEditingCuration(null)}
                className="text-slate-400 hover:text-slate-200"
              >
                <IconX className="h-4 w-4" />
              </button>
            </div>

            <form onSubmit={handleSaveEdit} className="space-y-3 text-xs">
              <div>
                <label htmlFor={editSlotInputId} className="block font-medium text-slate-500 mb-1">Slot Key</label>
                <input
                  id={editSlotInputId}
                  type="text"
                  value={editSlotKey}
                  onChange={(e) => setEditSlotKey(e.target.value)}
                  className="w-full rounded-lg border border-slate-200 dark:border-white/10 bg-slate-50 dark:bg-white/[0.03] px-3 py-1.5 font-mono outline-none focus:border-orange-500"
                />
              </div>

              <div>
                <label htmlFor={editPriorityInputId} className="block font-medium text-slate-500 mb-1">Priority Weight (1–100)</label>
                <input
                  id={editPriorityInputId}
                  type="number"
                  min={1}
                  max={100}
                  value={editPriority}
                  onChange={(e) => setEditPriority(e.target.value)}
                  className="w-full rounded-lg border border-slate-200 dark:border-white/10 bg-slate-50 dark:bg-white/[0.03] px-3 py-1.5 font-mono outline-none focus:border-orange-500"
                />
              </div>

              <div>
                <label htmlFor={editHeadlineInputId} className="block font-medium text-slate-500 mb-1">Custom Headline</label>
                <input
                  id={editHeadlineInputId}
                  type="text"
                  value={editTitle}
                  onChange={(e) => setEditTitle(e.target.value)}
                  placeholder="Leave empty to use anime title"
                  className="w-full rounded-lg border border-slate-200 dark:border-white/10 bg-slate-50 dark:bg-white/[0.03] px-3 py-1.5 outline-none focus:border-orange-500"
                />
              </div>

              <div>
                <label htmlFor={editSubtitleInputId} className="block font-medium text-slate-500 mb-1">Custom Subtitle / Pitch</label>
                <input
                  id={editSubtitleInputId}
                  type="text"
                  value={editSubtitle}
                  onChange={(e) => setEditSubtitle(e.target.value)}
                  className="w-full rounded-lg border border-slate-200 dark:border-white/10 bg-slate-50 dark:bg-white/[0.03] px-3 py-1.5 outline-none focus:border-orange-500"
                />
              </div>

              <div>
                <label htmlFor={editBannerInputId} className="block font-medium text-slate-500 mb-1">Custom Wide Banner URL</label>
                <input
                  id={editBannerInputId}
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
