import { useEffect, useId, useRef, useState } from 'react';
import { useMutation, useQuery, useQueryClient } from '@tanstack/react-query';
import {
  IconActivity,
  IconAlertCircle,
  IconAlertTriangle,
  IconCheckCircle,
  IconChevronDown,
  IconChevronUp,
  IconCircleDashed,
  IconDatabase,
  IconExternalLink,
  IconFilm,
  IconGitFork,
  IconGlobe,
  IconHardDrive,
  IconImage,
  IconLink2,
  IconLoader,
  IconRefresh,
  IconSave,
  IconShieldAlert,
  IconShieldCheck,
  IconSlidersHorizontal,
  IconTrash,
  IconTv,
  IconUsers,
  IconX,
} from './MinimalistIcons';
import { useDialogAccessibility } from '@/hooks/useDialogAccessibility';
import { adminApi, resolveMediaUrl } from '@/lib/api';
import {
  CONTINUATION_VERIFICATION_SOURCES,
  isValidHttpUrl,
} from '@/lib/catalogParity';
import { extractErrorMessage } from '@/lib/errorUtils';
import type {
  OnlineFetchScope,
} from '@/types/admin';
import { CustomSelect } from './CustomDropdown';
import { Tooltip } from './CustomTooltip';
import { sanitizeSafeUrl } from '@/lib/urlSafety';
import { Field, SelectField } from './inspector/InspectorFormFields';
import { InspectorEpisodesTab } from './inspector/InspectorEpisodesTab';
import { InspectorStreamingTab } from './inspector/InspectorStreamingTab';
import { InspectorAudioTab } from './inspector/InspectorAudioTab';
import { InspectorGalleryTab } from './inspector/InspectorGalleryTab';
import { InspectorCastTab } from './inspector/InspectorCastTab';
import { InspectorRelationsTab } from './inspector/InspectorRelationsTab';

interface AnimeInspectorDrawerProps {
  animeId: number | null;
  onClose: () => void;
  onToast: (msg: string, type?: 'success' | 'error') => void;
}

type DrawerTab = 'metadata' | 'episodes' | 'streaming' | 'audio' | 'gallery' | 'cast' | 'relations';

export function AnimeInspectorDrawer({
  animeId,
  onClose,
  onToast,
}: AnimeInspectorDrawerProps) {
  const qc = useQueryClient();
  const drawerRef = useRef<HTMLDivElement>(null);
  const titleId = useId();
  const descId = useId();
  const startChId = useId();
  const startVolId = useId();
  const adaptedRangeId = useId();
  const sourceAnilistIdInputId = useId();
  const readUrlId = useId();
  const adaptNotesId = useId();
  const skippedNotesId = useId();
  useDialogAccessibility({
    isOpen: animeId !== null,
    onClose,
    containerRef: drawerRef,
  });
  const [tab, setTab] = useState<DrawerTab>('metadata');
  const [confirmDelete, setConfirmDelete] = useState(false);
  const [showIntegrityDetails, setShowIntegrityDetails] = useState(false);
  const [showScopedFetch, setShowScopedFetch] = useState(false);
  const [selectedScopes, setSelectedScopes] = useState<OnlineFetchScope[]>([
    'metadata',
    'artwork',
    'episodes',
    'relations',
    'continuation',
    'media_cache',
  ]);
  const [forceScopedRefresh, setForceScopedRefresh] = useState(false);

  const { data: detail, isLoading, isError, error, refetch } = useQuery({
    queryKey: ['admin-anime-detail', animeId],
    queryFn: () => adminApi.getAnimeDetail(animeId!),
    enabled: animeId !== null,
  });

  const { data: cacheStatus, refetch: refetchCacheStatus } = useQuery({
    queryKey: ['admin-anime-cache-status', animeId],
    queryFn: () => adminApi.getAnimeCacheStatus(animeId!),
    enabled: animeId !== null,
  });

  const catchEverythingMutation = useMutation({
    mutationFn: () => adminApi.catchEverything(animeId!),
    onSuccess: (data) => {
      qc.invalidateQueries({ queryKey: ['admin-anime-detail', animeId] });
      qc.invalidateQueries({ queryKey: ['admin-anime-cache-status', animeId] });
      qc.invalidateQueries({ queryKey: ['admin-anime-images', animeId] });
      qc.invalidateQueries({ queryKey: ['admin-catalog'] });
      qc.invalidateQueries({ queryKey: ['admin-catalog-infinite'] });
      onToast(`All media & catalog data cached for "${data.title}"`, 'success');
    },
    onError: (err: unknown) => {
      onToast(extractErrorMessage(err, 'Could not refresh media and catalog data.'), 'error');
    },
  });

  const refreshMetricsMutation = useMutation({
    mutationFn: () => adminApi.refreshAnimeMetrics(animeId!),
    onSuccess: (data) => {
      qc.invalidateQueries({ queryKey: ['admin-anime-detail', animeId] });
      qc.invalidateQueries({ queryKey: ['admin-anime-cache-status', animeId] });
      qc.invalidateQueries({ queryKey: ['admin-catalog'] });
      qc.invalidateQueries({ queryKey: ['admin-catalog-infinite'] });
      onToast(`Dynamic ratings & schedule metrics refreshed for "${data.title}"`, 'success');
    },
    onError: (err: unknown) => {
      onToast(extractErrorMessage(err, 'Could not refresh ratings and metrics.'), 'error');
    },
  });

  const liveAuditMutation = useMutation({
    mutationFn: () => adminApi.auditSingleAnimeIntegrity(animeId!),
    onSuccess: (audit) => {
      qc.setQueryData(['admin-anime-cache-status', animeId], audit);
      qc.invalidateQueries({ queryKey: ['admin-catalog-integrity-summary'] });
      onToast(
        `Audit complete: ${audit.integrity_status ?? 'Audited'} (${(audit.completeness_score ?? 0).toFixed(1)}%)`,
        'success'
      );
    },
    onError: (err: unknown) => {
      onToast(extractErrorMessage(err, 'Could not run integrity audit.'), 'error');
    },
  });

  const scopedFetchMutation = useMutation({
    mutationFn: () =>
      adminApi.fetchAnimeFromOnlineSources(animeId!, {
        scopes: selectedScopes,
        cache_media: selectedScopes.includes('media_cache'),
        force_refresh: forceScopedRefresh,
      }),
    onSuccess: (res) => {
      qc.invalidateQueries({ queryKey: ['admin-anime-detail', animeId] });
      qc.invalidateQueries({ queryKey: ['admin-anime-cache-status', animeId] });
      qc.invalidateQueries({ queryKey: ['admin-anime-images', animeId] });
      qc.invalidateQueries({ queryKey: ['admin-catalog'] });
      qc.invalidateQueries({ queryKey: ['admin-catalog-integrity-summary'] });
      const sourcesLabel = res.sources_used.length > 0 ? res.sources_used.join(', ') : 'cache';
      onToast(
        `Online fetch ${res.status} (${sourcesLabel}) • ${res.media_cached_count} media cached`,
        res.status === 'ERROR' ? 'error' : 'success'
      );
    },
    onError: (err: unknown) => {
      onToast(extractErrorMessage(err, 'Could not fetch selected online scopes.'), 'error');
    },
  });

  const toggleScope = (scope: OnlineFetchScope) => {
    setSelectedScopes((prev) =>
      prev.includes(scope) ? prev.filter((item) => item !== scope) : [...prev, scope]
    );
  };

  // Editable form state
  const [form, setForm] = useState({
    title_romaji: '',
    title_english: '',
    title_native: '',
    format: 'TV',
    status: 'FINISHED',
    episodes: '',
    duration: '',
    season: '',
    season_year: '',
    start_date: '',
    end_date: '',
    avg_score: '',
    imdb_id: '',
    imdb_rating: '',
    age_rating: '',
    age_rating_guide: '',
    country_of_origin: '',
    original_source: '',
    broadcast_day: '',
    broadcast_time: '',
    trailer_url: '',
    trailer_thumbnail: '',
    synonyms: '',
    cover_image_large: '',
    cover_image_medium: '',
    banner_image: '',
    description: '',
    genres: '',
    tags: '',
    studios: '',
    manga_source_type: '',
    manga_start_chapter: '',
    manga_start_volume: '',
    manga_adapted_range: '',
    manga_adaptation_notes: '',
    manga_skipped_notes: '',
    manga_read_url: '',
    manga_source_anilist_id: '',
    manga_verification_source: 'admin_verified',
  });

  useEffect(() => {
    setConfirmDelete(false);
    setTab('metadata');
  }, [animeId]);

  useEffect(() => {
    if (detail) {
      setForm({
        title_romaji: detail.title_romaji ?? '',
        title_english: detail.title_english ?? '',
        title_native: detail.title_native ?? '',
        format: detail.format ?? 'TV',
        status: detail.status ?? 'FINISHED',
        episodes: detail.episodes?.toString() ?? '',
        duration: detail.duration?.toString() ?? '',
        season: detail.season ?? '',
        season_year: detail.season_year?.toString() ?? '',
        start_date: detail.start_date ?? '',
        end_date: detail.end_date ?? '',
        avg_score:
          detail.avg_score != null
            ? detail.avg_score > 10
              ? (detail.avg_score / 10).toFixed(1)
              : detail.avg_score.toString()
            : '',
        imdb_id: detail.imdb_id ?? '',
        imdb_rating: detail.imdb_rating?.toString() ?? '',
        age_rating: detail.age_rating ?? '',
        age_rating_guide: detail.age_rating_guide ?? '',
        country_of_origin: detail.country_of_origin ?? '',
        original_source: detail.original_source ?? '',
        broadcast_day: detail.broadcast_day ?? '',
        broadcast_time: detail.broadcast_time ?? '',
        trailer_url: detail.trailer_url ?? '',
        trailer_thumbnail: detail.trailer_thumbnail ?? '',
        synonyms: (detail.synonyms ?? []).join(', '),
        cover_image_large: detail.cover_image_large ?? '',
        cover_image_medium: detail.cover_image_medium ?? '',
        banner_image: detail.banner_image ?? '',
        description: detail.description ?? '',
        genres: (detail.genres ?? []).join(', '),
        tags: (detail.tags ?? []).join(', '),
        studios: (detail.studios ?? []).map((s) => s.studio.name).join(', '),
        manga_source_type: detail.manga_source_type ?? '',
        manga_start_chapter: detail.manga_start_chapter ?? '',
        manga_start_volume: detail.manga_start_volume ?? '',
        manga_adapted_range: detail.manga_adapted_range ?? '',
        manga_adaptation_notes: detail.manga_adaptation_notes ?? '',
        manga_skipped_notes: detail.manga_skipped_notes ?? '',
        manga_read_url: detail.manga_read_url ?? '',
        manga_source_anilist_id: detail.manga_source_anilist_id?.toString() ?? '',
        manga_verification_source: detail.manga_verification_source ?? 'admin_verified',
      });
    }
  }, [detail]);

  const { data: audioTracks = [] } = useQuery({
    queryKey: ['admin-anime-audio-tracks', animeId],
    queryFn: () => adminApi.getAnimeAudioTracks(animeId!),
    enabled: animeId !== null,
  });

  const updateMutation = useMutation({
    mutationFn: () => {
      const splitCsv = (s: string) =>
        s
          .split(',')
          .map((x) => x.trim())
          .filter(Boolean);
      if (!isValidHttpUrl(form.manga_read_url, false)) {
        throw new Error('Official Read / Source URL must use http:// or https://');
      }
      if (
        !isValidHttpUrl(form.cover_image_large, true) ||
        !isValidHttpUrl(form.cover_image_medium, true) ||
        !isValidHttpUrl(form.banner_image, true) ||
        !isValidHttpUrl(form.trailer_thumbnail, true)
      ) {
        throw new Error('Artwork URLs must use http://, https://, or /media/');
      }
      if (!isValidHttpUrl(form.trailer_url, false)) {
        throw new Error('Trailer URL must use http:// or https://');
      }
      const sourceAnilistRaw = form.manga_source_anilist_id.trim();
      const sourceAnilistId = sourceAnilistRaw ? Number(sourceAnilistRaw) : null;
      if (sourceAnilistRaw && (!Number.isInteger(sourceAnilistId) || (sourceAnilistId ?? 0) < 1)) {
        throw new Error('Manga Source AniList ID must be a positive integer');
      }
      return adminApi.updateAnime(animeId!, {
        title_romaji: form.title_romaji.trim(),
        title_english: form.title_english.trim() || null,
        title_native: form.title_native.trim() || null,
        format: form.format,
        status: form.status,
        episodes: form.episodes ? Number(form.episodes) : null,
        duration: form.duration ? Number(form.duration) : null,
        season: form.season || null,
        season_year: form.season_year ? Number(form.season_year) : null,
        start_date: form.start_date || null,
        end_date: form.end_date || null,
        avg_score: form.avg_score
          ? (() => {
              const raw = Number(form.avg_score);
              if (Number.isNaN(raw)) return null;
              return raw > 10 ? Math.min(10, Number((raw / 10).toFixed(2))) : Math.max(0, raw);
            })()
          : null,
        imdb_id: form.imdb_id.trim() || null,
        imdb_rating: form.imdb_rating ? Number(form.imdb_rating) : null,
        age_rating: form.age_rating.trim() || null,
        age_rating_guide: form.age_rating_guide.trim() || null,
        country_of_origin: form.country_of_origin.trim() || null,
        original_source: form.original_source.trim() || null,
        broadcast_day: form.broadcast_day.trim() || null,
        broadcast_time: form.broadcast_time.trim() || null,
        trailer_url: form.trailer_url.trim() || null,
        trailer_thumbnail: form.trailer_thumbnail.trim() || null,
        synonyms: splitCsv(form.synonyms),
        cover_image_large: form.cover_image_large.trim() || null,
        cover_image_medium: (form.cover_image_medium.trim() || form.cover_image_large.trim()) || null,
        banner_image: form.banner_image.trim() || null,
        description: form.description.trim() || null,
        genres: splitCsv(form.genres),
        tags: splitCsv(form.tags),
        studios: splitCsv(form.studios),
        manga_source_type: form.manga_source_type.trim() || null,
        manga_start_chapter: form.manga_start_chapter.trim() || null,
        manga_start_volume: form.manga_start_volume.trim() || null,
        manga_adapted_range: form.manga_adapted_range.trim() || null,
        manga_adaptation_notes: form.manga_adaptation_notes.trim() || null,
        manga_skipped_notes: form.manga_skipped_notes.trim() || null,
        manga_read_url: form.manga_read_url.trim() || null,
        manga_source_anilist_id: sourceAnilistId,
        manga_verification_source: form.manga_verification_source || 'admin_verified',
      });
    },
    onSuccess: () => {
      qc.invalidateQueries({ queryKey: ['admin-catalog'] });
      qc.invalidateQueries({ queryKey: ['admin-catalog-infinite'] });
      qc.invalidateQueries({ queryKey: ['admin-upcoming'] });
      qc.invalidateQueries({ queryKey: ['admin-weekly-schedule'] });
      qc.invalidateQueries({ queryKey: ['admin-anime-detail', animeId] });
      qc.invalidateQueries({ queryKey: ['admin-analytics-overview'] });
      onToast('Anime metadata saved & audited.', 'success');
    },
    onError: (err: unknown) => {
      onToast(extractErrorMessage(err, 'Could not update anime details.'), 'error');
    },
  });

  const deleteMutation = useMutation({
    mutationFn: () => adminApi.deleteAnime(animeId!),
    onSuccess: () => {
      qc.invalidateQueries({ queryKey: ['admin-catalog'] });
      qc.invalidateQueries({ queryKey: ['admin-catalog-infinite'] });
      qc.invalidateQueries({ queryKey: ['admin-upcoming'] });
      qc.invalidateQueries({ queryKey: ['admin-weekly-schedule'] });
      qc.invalidateQueries({ queryKey: ['admin-analytics-overview'] });
      onToast('Anime deleted permanently.', 'success');
      onClose();
    },
    onError: (err: unknown) => {
      onToast(extractErrorMessage(err, 'Could not delete anime.'), 'error');
    },
  });

  const continuationMutation = useMutation({
    mutationFn: () => {
      if (!isValidHttpUrl(form.manga_read_url, false)) {
        throw new Error('Official Read / Source URL must use http:// or https://');
      }
      const sourceAnilistRaw = form.manga_source_anilist_id.trim();
      const sourceAnilistId = sourceAnilistRaw ? Number(sourceAnilistRaw) : null;
      if (sourceAnilistRaw && (!Number.isInteger(sourceAnilistId) || (sourceAnilistId ?? 0) < 1)) {
        throw new Error('Manga Source AniList ID must be a positive integer');
      }
      return adminApi.updateAnimeContinuation(animeId!, {
        manga_source_type: form.manga_source_type.trim() || null,
        manga_start_chapter: form.manga_start_chapter.trim() || null,
        manga_start_volume: form.manga_start_volume.trim() || null,
        manga_adapted_range: form.manga_adapted_range.trim() || null,
        manga_adaptation_notes: form.manga_adaptation_notes.trim() || null,
        manga_skipped_notes: form.manga_skipped_notes.trim() || null,
        manga_read_url: form.manga_read_url.trim() || null,
        manga_source_anilist_id: sourceAnilistId,
        manga_verification_source: form.manga_verification_source || 'admin_verified',
      });
    },
    onSuccess: () => {
      qc.invalidateQueries({ queryKey: ['admin-anime-detail', animeId] });
      qc.invalidateQueries({ queryKey: ['admin-catalog'] });
      onToast('Manga continuation guide saved & verified.', 'success');
    },
    onError: (err: unknown) => {
      onToast(extractErrorMessage(err, 'Could not save continuation guide.'), 'error');
    },
  });

  const { data: imagesList = [] } = useQuery({
    queryKey: ['admin-anime-images', animeId],
    queryFn: () => adminApi.getAnimeImages(animeId!),
    enabled: animeId !== null,
  });

  if (animeId === null) return null;

  return (
    <div
      className="fixed inset-0 z-40 flex justify-end bg-slate-950/50 backdrop-blur-sm animate-modal-backdrop gpu-layer"
      onMouseDown={(e) => {
        if (e.target === e.currentTarget) onClose();
      }}
    >
      <div
        ref={drawerRef}
        role="dialog"
        aria-modal="true"
        aria-labelledby={titleId}
        tabIndex={-1}
        className="glass-surface-overlay flex h-full w-full sm:w-[min(94vw,58rem)] max-w-full flex-col border-l border-slate-200/80 dark:border-white/10 animate-drawer-slide gpu-layer"
      >
        {/* Header */}
        <div className="flex items-center justify-between border-b border-slate-200 dark:border-slate-800 px-4 sm:px-6 py-3.5 sm:py-4">
          <div className="min-w-0 pr-2">
            <div className="flex items-center gap-2">
              <span className="rounded bg-slate-100 dark:bg-slate-800 px-2 py-0.5 font-mono text-xs text-slate-600 dark:text-slate-300">
                #{animeId}
              </span>
              {detail?.is_custom && (
                <span className="rounded bg-orange-500/15 px-2 py-0.5 text-[11px] font-semibold text-orange-600 dark:text-orange-400">
                  CUSTOM
                </span>
              )}
              {detail?.anilist_id && (
                <span className="rounded bg-sky-500/15 px-2 py-0.5 font-mono text-[11px] text-sky-600 dark:text-sky-300">
                  AL:{detail.anilist_id}
                </span>
              )}
            </div>
            <h2 id={titleId} className="mt-1 truncate text-base sm:text-lg font-bold text-slate-900 dark:text-white">
              {detail?.title_english || detail?.title_romaji || (isError ? 'Failed to load entry' : 'Loading entry...')}
            </h2>
          </div>
          <button
            type="button"
            onClick={onClose}
            aria-label="Close anime inspector drawer"
            className="rounded-lg p-2 text-slate-400 hover:bg-slate-100 dark:hover:bg-slate-800 hover:text-slate-700 dark:hover:text-slate-200 shrink-0"
          >
            <IconX className="h-5 w-5" />
          </button>
        </div>

        {/* Sub-Tabs */}
        <div
          role="tablist"
          aria-label="Anime Inspector Sections"
          className="flex flex-wrap items-center gap-1.5 border-b border-slate-200 dark:border-slate-800 bg-slate-50/60 dark:bg-slate-900/40 px-4 sm:px-6 py-2.5 shrink-0"
        >
          {[
            { id: 'metadata' as const, label: 'Metadata & Artwork', isCached: Boolean(cacheStatus?.artwork.cover_large_cached && cacheStatus?.artwork.banner_cached) },
            { id: 'episodes' as const, label: `Episodes (${detail?.episodes_list.length ?? 0})`, isCached: Boolean(cacheStatus?.episodes.is_cached) },
            { id: 'streaming' as const, label: `Where to Watch (${detail?.streaming_links.length ?? 0})`, isCached: Boolean(cacheStatus?.streaming.is_cached) },
            { id: 'audio' as const, label: `Audio & Dubs (${audioTracks.length || (detail?.audio_tracks?.length ?? 0)})`, isCached: (audioTracks.length || (detail?.audio_tracks?.length ?? 0)) > 0 },
            { id: 'gallery' as const, label: `Gallery & Stills (${imagesList.length || (detail?.screenshots?.length ?? 0)})`, isCached: Boolean(cacheStatus?.screenshots.is_cached) },
            { id: 'cast' as const, label: `Cast & Voice (${detail?.characters?.length ?? 0})`, isCached: Boolean(cacheStatus?.characters.is_cached) },
            { id: 'relations' as const, label: `Watch Order (${detail?.relations?.length ?? 0})`, isCached: Boolean(cacheStatus?.relations.is_cached) },
          ].map(({ id, label, isCached }) => (
            <button
              key={id}
              type="button"
              role="tab"
              aria-selected={tab === id}
              onClick={() => setTab(id)}
              className={`inline-flex items-center gap-1.5 rounded-lg border px-2.5 py-1.5 text-xs font-semibold transition-all cursor-pointer ${
                tab === id
                  ? 'border-amber-500/40 bg-amber-500/10 text-amber-600 dark:text-amber-400 shadow-sm'
                  : 'border-slate-200/80 dark:border-slate-800/80 bg-white/70 dark:bg-slate-900/60 text-slate-600 dark:text-slate-300 hover:border-slate-300 dark:hover:border-slate-700 hover:text-slate-900 dark:hover:text-white'
              }`}
            >
              {isCached ? (
                <IconCheckCircle className="h-3.5 w-3.5 text-emerald-500 shrink-0" />
              ) : (
                <IconCircleDashed className="h-3.5 w-3.5 text-slate-400 shrink-0" />
              )}
              <span>{label}</span>
            </button>
          ))}
        </div>

        {/* Body */}
        <div className="flex-1 min-w-0 overflow-y-auto overflow-x-hidden p-4 sm:p-6">
          {isError ? (
            <div className="flex h-64 flex-col items-center justify-center gap-3 text-center">
              <div className="flex h-11 w-11 items-center justify-center rounded-full bg-rose-500/10 text-rose-500">
                <IconAlertCircle className="h-5 w-5" />
              </div>
              <div className="space-y-1">
                <p className="text-sm font-semibold text-slate-900 dark:text-white">
                  Unable to load anime entry
                </p>
                <p className="max-w-sm text-xs text-slate-500 dark:text-slate-400">
                  {extractErrorMessage(error, 'Could not load this anime right now. Please try again.')}
                </p>
              </div>
              <button
                type="button"
                onClick={() => refetch()}
                className="inline-flex items-center gap-1.5 rounded-lg border border-slate-200 dark:border-slate-700 px-3 py-1.5 text-xs font-medium text-slate-700 dark:text-slate-200 hover:bg-slate-100 dark:hover:bg-slate-800"
              >
                <IconRefresh className="h-3.5 w-3.5" />
                Retry
              </button>
            </div>
          ) : isLoading || !detail ? (
            <div className="flex h-64 items-center justify-center text-slate-400">
              <IconLoader className="h-6 w-6 animate-spin" />
            </div>
          ) : (
            <div className="space-y-5">
              {/* Cache Audit & Two-Layer Integrity Banner */}
              <div className="audit-card-container rounded-xl border border-slate-200 dark:border-slate-800 bg-slate-50/75 dark:bg-slate-900/60 p-4 space-y-4 min-w-0">
                {/* Header with integrity badges & responsive action buttons */}
                <div className="audit-card-header">
                  <div className="flex items-start gap-2.5 min-w-0 flex-1">
                    <div
                      className={`flex h-9 w-9 shrink-0 items-center justify-center rounded-lg border ${
                        cacheStatus?.integrity_status === 'HEALTHY' || cacheStatus?.is_fully_cached
                          ? 'border-emerald-500/20 bg-emerald-500/10 text-emerald-500'
                          : cacheStatus?.integrity_status === 'NEEDS_REPAIR'
                          ? 'border-rose-500/20 bg-rose-500/10 text-rose-500'
                          : 'border-amber-500/20 bg-amber-500/10 text-amber-500'
                      }`}
                    >
                      {cacheStatus?.integrity_status === 'NEEDS_REPAIR' ? (
                        <IconShieldAlert className="h-4 w-4" />
                      ) : (
                        <IconShieldCheck className="h-4 w-4" />
                      )}
                    </div>
                    <div className="min-w-0">
                      <div className="flex flex-wrap items-center gap-1.5">
                        <span className="text-xs font-bold uppercase tracking-wider text-slate-800 dark:text-slate-200">
                          Two-Layer DB &amp; Storage Audit
                        </span>
                        <span
                          className={`inline-flex items-center gap-1 rounded-full px-2 py-0.5 text-[10px] font-semibold ${
                            cacheStatus?.integrity_status === 'HEALTHY' || cacheStatus?.is_fully_cached
                              ? 'bg-emerald-500/15 text-emerald-600 dark:text-emerald-400'
                              : cacheStatus?.integrity_status === 'NEEDS_REPAIR'
                              ? 'bg-rose-500/15 text-rose-600 dark:text-rose-400'
                              : 'bg-amber-500/15 text-amber-600 dark:text-amber-400'
                          }`}
                        >
                          {cacheStatus?.integrity_status ?? (cacheStatus?.is_fully_cached ? 'HEALTHY' : 'PARTIAL')}
                          {cacheStatus?.completeness_score != null && (
                            <span className="font-mono ml-0.5">{cacheStatus.completeness_score.toFixed(0)}%</span>
                          )}
                        </span>
                        {cacheStatus?.db_verified !== undefined && (
                          <span
                            className={`inline-flex items-center gap-1 rounded-full px-2 py-0.5 text-[10px] font-medium border ${
                              cacheStatus.db_verified
                                ? 'border-emerald-500/20 bg-emerald-500/10 text-emerald-600 dark:text-emerald-400'
                                : 'border-amber-500/20 bg-amber-500/10 text-amber-600 dark:text-amber-400'
                            }`}
                          >
                            <IconDatabase className="h-2.5 w-2.5" />
                            DB {cacheStatus.db_verified ? 'Verified' : 'Gaps'}
                          </span>
                        )}
                        {cacheStatus?.storage_verified !== undefined && (
                          <span
                            className={`inline-flex items-center gap-1 rounded-full px-2 py-0.5 text-[10px] font-medium border ${
                              cacheStatus.storage_verified
                                ? 'border-emerald-500/20 bg-emerald-500/10 text-emerald-600 dark:text-emerald-400'
                                : 'border-rose-500/20 bg-rose-500/10 text-rose-600 dark:text-rose-400'
                            }`}
                          >
                            <IconHardDrive className="h-2.5 w-2.5" />
                            Storage {cacheStatus.storage_verified ? 'OK' : 'Issues'}
                          </span>
                        )}
                      </div>
                      <p className="text-[11px] text-slate-500 dark:text-slate-400 mt-0.5">
                        {cacheStatus?.last_audited_at
                          ? `Last audited ${new Date(cacheStatus.last_audited_at).toLocaleString()} • `
                          : ''}
                        {cacheStatus?.storage_enabled ? 'Object storage active' : 'Storage caching disabled / local check'}
                      </p>
                    </div>
                  </div>

                  {/* Responsive Action Buttons */}
                  <div className="audit-card-actions">
                    <button
                      type="button"
                      onClick={() => catchEverythingMutation.mutate()}
                      disabled={catchEverythingMutation.isPending}
                      className="inline-flex items-center gap-1.5 rounded-lg bg-emerald-600 hover:bg-emerald-500 text-white px-2.5 py-1.5 text-xs font-semibold shadow-sm transition-all disabled:opacity-50 cursor-pointer"
                    >
                      {catchEverythingMutation.isPending ? (
                        <IconLoader className="h-3.5 w-3.5 animate-spin" />
                      ) : (
                        <IconDatabase className="h-3.5 w-3.5" />
                      )}
                      Catch Everything
                    </button>

                    <button
                      type="button"
                      onClick={() => setShowScopedFetch((prev) => !prev)}
                      aria-expanded={showScopedFetch}
                      className={`inline-flex items-center gap-1.5 rounded-lg border px-2.5 py-1.5 text-xs font-semibold transition-all cursor-pointer ${
                        showScopedFetch
                          ? 'border-orange-500 bg-orange-500/10 text-orange-600 dark:text-orange-300'
                          : 'border-slate-300 dark:border-slate-700 hover:bg-slate-100 dark:hover:bg-slate-800 text-slate-700 dark:text-slate-200'
                      }`}
                    >
                      <IconSlidersHorizontal className="h-3.5 w-3.5" />
                      Selective Fetch
                    </button>

                    <button
                      type="button"
                      onClick={() => liveAuditMutation.mutate()}
                      disabled={liveAuditMutation.isPending}
                      className="inline-flex items-center gap-1.5 rounded-lg border border-slate-300 dark:border-slate-700 hover:bg-slate-100 dark:hover:bg-slate-800 text-slate-700 dark:text-slate-200 px-2.5 py-1.5 text-xs font-semibold transition-all disabled:opacity-50 cursor-pointer"
                    >
                      {liveAuditMutation.isPending ? (
                        <IconLoader className="h-3.5 w-3.5 animate-spin" />
                      ) : (
                        <IconActivity className="h-3.5 w-3.5" />
                      )}
                      Run Audit
                    </button>

                    <button
                      type="button"
                      onClick={() => refreshMetricsMutation.mutate()}
                      disabled={refreshMetricsMutation.isPending}
                      className="inline-flex items-center gap-1.5 rounded-lg border border-slate-300 dark:border-slate-700 hover:bg-slate-100 dark:hover:bg-slate-800 text-slate-700 dark:text-slate-200 px-2.5 py-1.5 text-xs font-semibold transition-all disabled:opacity-50 cursor-pointer"
                    >
                      {refreshMetricsMutation.isPending ? (
                        <IconLoader className="h-3.5 w-3.5 animate-spin" />
                      ) : (
                        <IconRefresh className="h-3.5 w-3.5" />
                      )}
                      Metrics
                    </button>
                  </div>
                </div>

                {/* Completeness Progress Bar */}
                {cacheStatus?.completeness_score != null && (
                  <div className="h-1.5 w-full rounded-full bg-slate-200 dark:bg-slate-800 overflow-hidden">
                    <div
                      className={`h-1.5 rounded-full transition-all duration-500 ${
                        cacheStatus.completeness_score >= 90
                          ? 'bg-emerald-500'
                          : cacheStatus.completeness_score >= 60
                          ? 'bg-amber-500'
                          : 'bg-rose-500'
                      }`}
                      style={{ width: `${Math.min(100, Math.max(0, cacheStatus.completeness_score))}%` }}
                    />
                  </div>
                )}

                {/* Scoped Online Fetch Panel */}
                {showScopedFetch && (
                  <div className="rounded-xl border border-orange-500/20 bg-orange-500/5 p-3 space-y-3 min-w-0">
                    <div className="flex flex-wrap items-center justify-between gap-2">
                      <span className="text-[11px] font-bold uppercase tracking-wider text-orange-700 dark:text-orange-400">
                        Unified Online Fetch Scopes (ADMIN Priority)
                      </span>
                      <label className="inline-flex items-center gap-1.5 text-[11px] font-medium text-slate-700 dark:text-slate-300 cursor-pointer">
                        <input
                          type="checkbox"
                          checked={forceScopedRefresh}
                          onChange={(e) => setForceScopedRefresh(e.target.checked)}
                          className="rounded border-slate-300 text-orange-600 focus:ring-orange-500"
                        />
                        <span>Force upstream refresh</span>
                      </label>
                    </div>

                    <div className="grid grid-cols-2 sm:grid-cols-4 gap-2">
                      {(
                        [
                          { id: 'metadata', label: 'Core Metadata' },
                          { id: 'artwork', label: 'Covers & Banner' },
                          { id: 'episodes', label: 'Episode Guide' },
                          { id: 'stills', label: 'Gallery Stills' },
                          { id: 'relations', label: 'Relations' },
                          { id: 'themes_and_ratings', label: 'Themes & IMDb' },
                          { id: 'continuation', label: 'Manga Left Off' },
                          { id: 'media_cache', label: 'Cache Media' },
                        ] as Array<{ id: OnlineFetchScope; label: string }>
                      ).map((opt) => (
                        <label
                          key={opt.id}
                          htmlFor={`scope-${opt.id}`}
                          className="min-w-0 flex items-center gap-2 rounded-lg border border-slate-200/80 dark:border-white/10 bg-white dark:bg-slate-900/80 px-2.5 py-1.5 text-[11px] font-medium text-slate-700 dark:text-slate-200 cursor-pointer"
                        >
                          <input
                            id={`scope-${opt.id}`}
                            type="checkbox"
                            checked={selectedScopes.includes(opt.id)}
                            onChange={() => toggleScope(opt.id)}
                            className="rounded border-slate-300 text-orange-600 focus:ring-orange-500 shrink-0"
                          />
                          <span className="truncate">{opt.label}</span>
                        </label>
                      ))}
                    </div>

                    <div className="flex flex-wrap items-center justify-between gap-2">
                      <span className="text-[11px] text-slate-500 dark:text-slate-400">
                        Executes via AnimeOnlineFetchService under per-source token buckets.
                      </span>
                      <button
                        type="button"
                        onClick={() => scopedFetchMutation.mutate()}
                        disabled={scopedFetchMutation.isPending || selectedScopes.length === 0}
                        className="inline-flex items-center gap-1.5 rounded-lg bg-orange-600 hover:bg-orange-500 text-white px-3 py-1.5 text-xs font-semibold shadow-xs transition disabled:opacity-50 cursor-pointer"
                      >
                        {scopedFetchMutation.isPending ? (
                          <IconLoader className="h-3.5 w-3.5 animate-spin" />
                        ) : (
                          <IconRefresh className="h-3.5 w-3.5" />
                        )}
                        Fetch Selected ({selectedScopes.length})
                      </button>
                    </div>
                  </div>
                )}

                {/* Missing DB Fields & Broken Storage Objects Accordion */}
                {((cacheStatus?.missing_fields?.length ?? 0) > 0 ||
                  (cacheStatus?.broken_assets?.length ?? 0) > 0) && (
                  <div className="rounded-xl border border-amber-500/25 bg-amber-500/5 p-3 space-y-2.5 min-w-0">
                    <button
                      type="button"
                      aria-expanded={showIntegrityDetails}
                      onClick={() => setShowIntegrityDetails((prev) => !prev)}
                      className="w-full flex items-center justify-between gap-2 text-left text-xs font-semibold text-amber-800 dark:text-amber-300 cursor-pointer"
                    >
                      <span className="flex items-center gap-1.5 min-w-0">
                        <IconAlertTriangle className="h-3.5 w-3.5 shrink-0" />
                        <span className="truncate">
                          {cacheStatus?.missing_fields?.length ?? 0} DB Gaps &bull;{' '}
                          {cacheStatus?.broken_assets?.length ?? 0} Broken / Uncached Storage Assets
                        </span>
                      </span>
                      {showIntegrityDetails ? (
                        <IconChevronUp className="h-4 w-4 shrink-0" />
                      ) : (
                        <IconChevronDown className="h-4 w-4 shrink-0" />
                      )}
                    </button>

                    {showIntegrityDetails && (
                      <div className="space-y-2.5 pt-1 min-w-0">
                        {(cacheStatus?.missing_fields?.length ?? 0) > 0 && (
                          <div className="space-y-1 min-w-0">
                            <div className="text-[10px] font-bold uppercase tracking-wider text-slate-500 dark:text-slate-400">
                              Missing or Legacy DB Fields
                            </div>
                            <div className="flex flex-wrap gap-1.5">
                              {cacheStatus!.missing_fields!.map((field) => (
                                <span
                                  key={field}
                                  className="rounded-md border border-amber-500/25 bg-white dark:bg-slate-900 px-2 py-0.5 font-mono text-[10px] text-amber-700 dark:text-amber-300"
                                >
                                  {field}
                                </span>
                              ))}
                            </div>
                          </div>
                        )}

                        {(cacheStatus?.broken_assets?.length ?? 0) > 0 && (
                          <div className="space-y-1 min-w-0">
                            <div className="text-[10px] font-bold uppercase tracking-wider text-slate-500 dark:text-slate-400">
                              Storage Probe Findings ({cacheStatus!.broken_assets!.length})
                            </div>
                            <div className="max-h-44 overflow-y-auto overflow-x-hidden space-y-1.5 pr-1">
                              {cacheStatus!.broken_assets!.map((asset, idx) => (
                                <div
                                  key={`${asset.kind}-${idx}`}
                                  className="min-w-0 rounded-lg border border-slate-200/80 dark:border-white/10 bg-white dark:bg-slate-900/90 p-2 text-[11px]"
                                >
                                  <div className="flex flex-wrap items-center justify-between gap-1.5">
                                    <span className="font-semibold text-slate-800 dark:text-slate-200">
                                      {asset.kind}
                                    </span>
                                    <span className="rounded bg-rose-500/10 px-1.5 py-0.5 font-mono text-[10px] text-rose-600 dark:text-rose-400">
                                      {asset.reason}
                                    </span>
                                  </div>
                                  <div className="mt-1 font-mono text-[10px] text-slate-500 dark:text-slate-400 break-all">
                                    {asset.key || asset.url}
                                  </div>
                                </div>
                              ))}
                            </div>
                          </div>
                        )}
                      </div>
                    )}
                  </div>
                )}

                {/* Category Verification Status Grid */}
                <div className="grid grid-cols-1 sm:grid-cols-2 lg:grid-cols-3 gap-2.5 pt-1">
                  {/* 1. Artwork (Cover & Banner) */}
                  <div className="flex items-center justify-between gap-2 rounded-lg border border-slate-200/80 dark:border-slate-800/80 bg-white dark:bg-slate-900/90 px-3 py-2 text-xs">
                    <div className="flex items-center gap-2 min-w-0">
                      <IconFilm className="h-3.5 w-3.5 text-slate-400 shrink-0" />
                      <span className="truncate font-medium text-slate-700 dark:text-slate-300">Cover &amp; Banner</span>
                    </div>
                    {cacheStatus?.artwork.cover_large_cached && cacheStatus?.artwork.banner_cached ? (
                      <span className="flex items-center gap-1 text-[11px] font-semibold text-emerald-600 dark:text-emerald-400 shrink-0">
                        <IconCheckCircle className="h-3.5 w-3.5" />
                        Cached
                      </span>
                    ) : (
                      <span className="flex items-center gap-1 text-[11px] font-medium text-amber-500 shrink-0">
                        <IconCircleDashed className="h-3.5 w-3.5" />
                        Pending
                      </span>
                    )}
                  </div>

                  {/* 2. Screenshots & Stills */}
                  <div className="flex items-center justify-between gap-2 rounded-lg border border-slate-200/80 dark:border-slate-800/80 bg-white dark:bg-slate-900/90 px-3 py-2 text-xs">
                    <div className="flex items-center gap-2 min-w-0">
                      <IconImage className="h-3.5 w-3.5 text-slate-400 shrink-0" />
                      <span className="truncate font-medium text-slate-700 dark:text-slate-300">Gallery Stills</span>
                    </div>
                    {cacheStatus?.screenshots.is_cached ? (
                      <span className="flex items-center gap-1 text-[11px] font-semibold text-emerald-600 dark:text-emerald-400 shrink-0">
                        <IconCheckCircle className="h-3.5 w-3.5" />
                        {cacheStatus.screenshots.total_cached} Stills
                      </span>
                    ) : (
                      <span className="flex items-center gap-1 text-[11px] font-medium text-amber-500 shrink-0">
                        <IconCircleDashed className="h-3.5 w-3.5" />
                        0 Stills
                      </span>
                    )}
                  </div>

                  {/* 3. Episode Guide */}
                  <div className="flex items-center justify-between gap-2 rounded-lg border border-slate-200/80 dark:border-slate-800/80 bg-white dark:bg-slate-900/90 px-3 py-2 text-xs">
                    <div className="flex items-center gap-2 min-w-0">
                      <IconTv className="h-3.5 w-3.5 text-slate-400 shrink-0" />
                      <span className="truncate font-medium text-slate-700 dark:text-slate-300">Episodes</span>
                    </div>
                    {cacheStatus?.episodes.is_cached ? (
                      <span className="flex items-center gap-1 text-[11px] font-semibold text-emerald-600 dark:text-emerald-400 shrink-0">
                        <IconCheckCircle className="h-3.5 w-3.5" />
                        {cacheStatus.episodes.total_cached} Eps
                      </span>
                    ) : (
                      <span className="flex items-center gap-1 text-[11px] font-medium text-amber-500 shrink-0">
                        <IconCircleDashed className="h-3.5 w-3.5" />
                        Uncached
                      </span>
                    )}
                  </div>

                  {/* 4. Characters & Voice Cast */}
                  <div className="flex items-center justify-between gap-2 rounded-lg border border-slate-200/80 dark:border-slate-800/80 bg-white dark:bg-slate-900/90 px-3 py-2 text-xs">
                    <div className="flex items-center gap-2 min-w-0">
                      <IconUsers className="h-3.5 w-3.5 text-slate-400 shrink-0" />
                      <span className="truncate font-medium text-slate-700 dark:text-slate-300">Voice Cast</span>
                    </div>
                    {cacheStatus?.characters.is_cached ? (
                      <span className="flex items-center gap-1 text-[11px] font-semibold text-emerald-600 dark:text-emerald-400 shrink-0">
                        <IconCheckCircle className="h-3.5 w-3.5" />
                        {cacheStatus.characters.total_cached} Cast
                      </span>
                    ) : (
                      <span className="flex items-center gap-1 text-[11px] font-medium text-amber-500 shrink-0">
                        <IconCircleDashed className="h-3.5 w-3.5" />
                        Uncached
                      </span>
                    )}
                  </div>

                  {/* 5. Franchise Relations */}
                  <div className="flex items-center justify-between gap-2 rounded-lg border border-slate-200/80 dark:border-slate-800/80 bg-white dark:bg-slate-900/90 px-3 py-2 text-xs">
                    <div className="flex items-center gap-2 min-w-0">
                      <IconGitFork className="h-3.5 w-3.5 text-slate-400 shrink-0" />
                      <span className="truncate font-medium text-slate-700 dark:text-slate-300">Relations</span>
                    </div>
                    {cacheStatus?.relations.is_cached ? (
                      <span className="flex items-center gap-1 text-[11px] font-semibold text-emerald-600 dark:text-emerald-400 shrink-0">
                        <IconCheckCircle className="h-3.5 w-3.5" />
                        {cacheStatus.relations.total_cached} Titles
                      </span>
                    ) : (
                      <span className="flex items-center gap-1 text-[11px] font-medium text-amber-500 shrink-0">
                        <IconCircleDashed className="h-3.5 w-3.5" />
                        Uncached
                      </span>
                    )}
                  </div>

                  {/* 6. Streaming Links */}
                  <div className="flex items-center justify-between gap-2 rounded-lg border border-slate-200/80 dark:border-slate-800/80 bg-white dark:bg-slate-900/90 px-3 py-2 text-xs">
                    <div className="flex items-center gap-2 min-w-0">
                      <IconLink2 className="h-3.5 w-3.5 text-slate-400 shrink-0" />
                      <span className="truncate font-medium text-slate-700 dark:text-slate-300">Where to Watch</span>
                    </div>
                    {cacheStatus?.streaming.is_cached ? (
                      <span className="flex items-center gap-1 text-[11px] font-semibold text-emerald-600 dark:text-emerald-400 shrink-0">
                        <IconCheckCircle className="h-3.5 w-3.5" />
                        {cacheStatus.streaming.total_cached} Links
                      </span>
                    ) : (
                      <span className="flex items-center gap-1 text-[11px] font-medium text-amber-500 shrink-0">
                        <IconCircleDashed className="h-3.5 w-3.5" />
                        0 Links
                      </span>
                    )}
                  </div>
                </div>

                {/* Dynamic Changing Metrics Strip */}
                <div className="flex flex-wrap items-center justify-between gap-3 rounded-lg bg-slate-100/70 dark:bg-slate-800/50 p-2.5 text-xs text-slate-600 dark:text-slate-300">
                  <div className="flex flex-wrap items-center gap-3">
                    <div className="flex items-center gap-1.5">
                      <span className="text-[11px] text-slate-400">Score:</span>
                      <span className="rounded bg-amber-500/10 px-1.5 py-0.5 font-semibold text-amber-600 dark:text-amber-400">
                        {cacheStatus?.dynamic_metrics.avg_score != null
                          ? (cacheStatus.dynamic_metrics.avg_score > 10
                              ? (cacheStatus.dynamic_metrics.avg_score / 10).toFixed(1)
                              : cacheStatus.dynamic_metrics.avg_score.toFixed(1))
                          : 'N/A'}
                      </span>
                    </div>

                    <div className="flex items-center gap-1.5">
                      <span className="text-[11px] text-slate-400">IMDb:</span>
                      <span className="font-semibold text-slate-800 dark:text-slate-200">
                        {cacheStatus?.dynamic_metrics.imdb_rating != null
                          ? `${cacheStatus.dynamic_metrics.imdb_rating.toFixed(1)} (${cacheStatus.dynamic_metrics.imdb_votes || '0'} votes)`
                          : 'Unranked'}
                      </span>
                    </div>

                    <div className="flex items-center gap-1.5">
                      <span className="text-[11px] text-slate-400">Popularity:</span>
                      <span className="font-semibold text-slate-800 dark:text-slate-200">
                        {cacheStatus?.dynamic_metrics.popularity?.toLocaleString() || 'N/A'}
                      </span>
                    </div>

                    <div className="flex items-center gap-1.5">
                      <span className="text-[11px] text-slate-400">Status:</span>
                      <span className="font-semibold text-slate-800 dark:text-slate-200">
                        {cacheStatus?.dynamic_metrics.status || 'UNKNOWN'}
                      </span>
                    </div>
                  </div>

                  <span className="text-[10px] text-slate-400">
                    Volatile dynamic metrics refreshed safely on demand
                  </span>
                </div>
              </div>

              {/* Tab 1: Metadata & Artwork */}
              {tab === 'metadata' && (
                <div className="space-y-5">
              {/* Visual Artwork Preview */}
              <div className="flex gap-4 rounded-xl border border-slate-200 dark:border-slate-800 bg-slate-50 dark:bg-slate-900/50 p-3">
                <div className="h-28 w-20 shrink-0 overflow-hidden rounded-lg border border-slate-200 dark:border-slate-700 bg-slate-200 dark:bg-slate-800">
                  {form.cover_image_large ? (
                    <img src={resolveMediaUrl(form.cover_image_large)} alt="Cover" className="h-full w-full object-cover" />
                  ) : (
                    <div className="flex h-full items-center justify-center text-slate-400">
                      <IconFilm className="h-5 w-5" />
                    </div>
                  )}
                </div>
                <div className="relative h-28 flex-1 overflow-hidden rounded-lg border border-slate-200 dark:border-slate-700 bg-slate-200 dark:bg-slate-800">
                  {form.banner_image ? (
                    <img src={resolveMediaUrl(form.banner_image)} alt="Banner" className="h-full w-full object-cover" />
                  ) : (
                    <div className="flex h-full items-center justify-center text-xs text-slate-400">
                      No banner image set
                    </div>
                  )}
                </div>
              </div>

              {/* Media Highlights, Trailer & Classification Badges */}
              <div className="flex flex-wrap items-center justify-between gap-2.5 rounded-xl border border-slate-200 dark:border-slate-800 bg-slate-50/80 dark:bg-slate-900/40 p-3">
                <div className="flex flex-wrap items-center gap-2">
                  {detail.age_rating && (
                    <span className="rounded-md border border-rose-500/20 bg-rose-500/10 px-2 py-0.5 text-[11px] font-bold text-rose-600 dark:text-rose-400">
                      {detail.age_rating}
                    </span>
                  )}
                  {detail.country_of_origin && (
                    <span className="inline-flex items-center gap-1 rounded-md border border-slate-300 dark:border-slate-700 bg-white dark:bg-slate-800 px-2 py-0.5 text-[11px] font-medium text-slate-700 dark:text-slate-300">
                      <IconGlobe className="h-3 w-3 text-slate-400" />
                      {detail.country_of_origin}
                    </span>
                  )}
                  {detail.original_source && (
                    <span className="rounded-md border border-amber-500/20 bg-amber-500/10 px-2 py-0.5 text-[11px] font-semibold text-amber-600 dark:text-amber-400">
                      {detail.original_source}
                    </span>
                  )}
                  {detail.age_rating_guide && (
                    <span className="text-[11px] text-slate-500 dark:text-slate-400">
                      {detail.age_rating_guide}
                    </span>
                  )}
                </div>

                {(() => {
                  const safeTrailerUrl = sanitizeSafeUrl(detail.trailer_url);
                  return safeTrailerUrl ? (
                    <a
                      href={safeTrailerUrl}
                      target="_blank"
                      rel="noopener noreferrer"
                      className="inline-flex items-center gap-1.5 rounded-lg bg-amber-500 hover:bg-amber-400 text-slate-950 px-3 py-1 text-xs font-bold shadow-sm transition"
                    >
                      <IconFilm className="h-3.5 w-3.5" />
                      <span>Watch Trailer</span>
                      <IconExternalLink className="h-3 w-3" />
                    </a>
                  ) : (
                    <span className="text-[11px] text-slate-400">No trailer available</span>
                  );
                })()}
              </div>

              {/* Alternate Titles / Synonyms */}
              {detail.synonyms && detail.synonyms.length > 0 && (
                <div className="flex flex-wrap items-center gap-1.5 pt-1">
                  <span className="text-[11px] font-medium text-slate-400 shrink-0">Synonyms:</span>
                  {detail.synonyms.slice(0, 6).map((syn, idx) => (
                    <span
                      key={idx}
                      className="rounded bg-slate-100 dark:bg-slate-800/80 px-2 py-0.5 text-[10px] text-slate-600 dark:text-slate-300"
                    >
                      {syn}
                    </span>
                  ))}
                </div>
              )}

              <div className="grid grid-cols-1 gap-4 sm:grid-cols-2">
                <Field
                  label="Title (Romaji) *"
                  value={form.title_romaji}
                  onChange={(v) => setForm({ ...form, title_romaji: v })}
                />
                <Field
                  label="Title (English)"
                  value={form.title_english}
                  onChange={(v) => setForm({ ...form, title_english: v })}
                />
                <Field
                  label="Title (Native)"
                  value={form.title_native}
                  onChange={(v) => setForm({ ...form, title_native: v })}
                />
                <SelectField
                  label="Format"
                  value={form.format}
                  options={['TV', 'MOVIE', 'OVA', 'ONA', 'SPECIAL']}
                  onChange={(v) => setForm({ ...form, format: v })}
                />
                <SelectField
                  label="Status"
                  value={form.status}
                  options={['RELEASING', 'FINISHED', 'NOT_YET_RELEASED', 'CANCELLED', 'HIATUS']}
                  onChange={(v) => setForm({ ...form, status: v })}
                />
                <SelectField
                  label="Season"
                  value={form.season}
                  options={['', 'SPRING', 'SUMMER', 'FALL', 'WINTER']}
                  onChange={(v) => setForm({ ...form, season: v })}
                />
                <Field
                  label="Season Year"
                  type="number"
                  value={form.season_year}
                  onChange={(v) => setForm({ ...form, season_year: v })}
                />
                <Field
                  label="Episodes"
                  type="number"
                  value={form.episodes}
                  onChange={(v) => setForm({ ...form, episodes: v })}
                />
                <Field
                  label="Duration (mins)"
                  type="number"
                  value={form.duration}
                  onChange={(v) => setForm({ ...form, duration: v })}
                />
                <Field
                  label="Avg Score (0 - 10)"
                  type="number"
                  step="0.1"
                  value={form.avg_score}
                  onChange={(v) => setForm({ ...form, avg_score: v })}
                />
                <Field
                  label="Release Date (Airing Start)"
                  type="date"
                  value={form.start_date}
                  onChange={(v) => setForm({ ...form, start_date: v })}
                />
                <Field
                  label="Conclusion Date (Airing End)"
                  type="date"
                  value={form.end_date}
                  onChange={(v) => setForm({ ...form, end_date: v })}
                />
                <Field
                  label="IMDb ID"
                  placeholder="tt0111161"
                  value={form.imdb_id}
                  onChange={(v) => setForm({ ...form, imdb_id: v })}
                />
                <Field
                  label="IMDb Rating (0 - 10)"
                  type="number"
                  step="0.1"
                  placeholder="8.8"
                  value={form.imdb_rating}
                  onChange={(v) => setForm({ ...form, imdb_rating: v })}
                />
                <Field
                  label="Age Rating"
                  placeholder="PG-13 / R-17+"
                  value={form.age_rating}
                  onChange={(v) => setForm({ ...form, age_rating: v })}
                />
                <Field
                  label="Age Rating Guide"
                  placeholder="Teens 13 or older"
                  value={form.age_rating_guide}
                  onChange={(v) => setForm({ ...form, age_rating_guide: v })}
                />
                <Field
                  label="Country of Origin"
                  placeholder="JP"
                  value={form.country_of_origin}
                  onChange={(v) => setForm({ ...form, country_of_origin: v })}
                />
                <Field
                  label="Original Source"
                  placeholder="MANGA / LIGHT_NOVEL"
                  value={form.original_source}
                  onChange={(v) => setForm({ ...form, original_source: v })}
                />
                <Field
                  label="Broadcast Day"
                  placeholder="Sundays"
                  value={form.broadcast_day}
                  onChange={(v) => setForm({ ...form, broadcast_day: v })}
                />
                <Field
                  label="Broadcast Time"
                  placeholder="23:00"
                  value={form.broadcast_time}
                  onChange={(v) => setForm({ ...form, broadcast_time: v })}
                />
              </div>

              <Field
                label="Cover Image URL (Large)"
                value={form.cover_image_large}
                onChange={(v) => setForm({ ...form, cover_image_large: v })}
              />
              <Field
                label="Cover Image URL (Medium)"
                value={form.cover_image_medium}
                onChange={(v) => setForm({ ...form, cover_image_medium: v })}
              />
              <Field
                label="Banner Image URL"
                value={form.banner_image}
                onChange={(v) => setForm({ ...form, banner_image: v })}
              />
              <Field
                label="Trailer URL"
                value={form.trailer_url}
                onChange={(v) => setForm({ ...form, trailer_url: v })}
              />
              <Field
                label="Trailer Thumbnail URL"
                value={form.trailer_thumbnail}
                onChange={(v) => setForm({ ...form, trailer_thumbnail: v })}
              />
              <Field
                label="Alternative Titles / Synonyms (comma-separated)"
                value={form.synonyms}
                onChange={(v) => setForm({ ...form, synonyms: v })}
              />
              <Field
                label="Genres (comma-separated)"
                value={form.genres}
                onChange={(v) => setForm({ ...form, genres: v })}
              />
              <Field
                label="Tags (comma-separated)"
                value={form.tags}
                onChange={(v) => setForm({ ...form, tags: v })}
              />
              <Field
                label="Studios (comma-separated)"
                value={form.studios}
                onChange={(v) => setForm({ ...form, studios: v })}
              />

              <div>
                <label htmlFor={descId} className="mb-1.5 block text-xs font-semibold text-slate-600 dark:text-slate-300">
                  Synopsis / Description
                </label>
                <textarea
                  id={descId}
                  rows={4}
                  value={form.description}
                  onChange={(e) => setForm({ ...form, description: e.target.value })}
                  className="w-full rounded-lg border border-slate-200 dark:border-slate-700 bg-white dark:bg-slate-900 px-3 py-2 text-sm text-slate-900 dark:text-slate-100 focus:border-amber-500 focus:outline-none"
                />
              </div>

              {/* Manga / Source Adaptation Bridge */}
              <div className="rounded-xl border border-slate-200 dark:border-slate-800 bg-slate-50/60 dark:bg-slate-900/40 p-4 space-y-3">
                <div className="flex flex-wrap items-center justify-between gap-2">
                  <div className="flex items-center gap-2">
                    <h4 className="text-xs font-bold uppercase tracking-wider text-slate-600 dark:text-slate-400">
                      Source Adaptation Bridge (Where Anime Left Off)
                    </h4>
                    {detail?.continuation_status && (
                      <span className="rounded px-2 py-0.5 text-[10px] font-mono font-bold uppercase bg-amber-500/15 text-amber-600 dark:text-amber-300 border border-amber-500/30">
                        {detail.continuation_status.replace(/_/g, ' ')}
                      </span>
                    )}
                  </div>
                  <button
                    type="button"
                    disabled={continuationMutation.isPending}
                    onClick={() => continuationMutation.mutate()}
                    className="inline-flex items-center gap-1.5 rounded-lg bg-amber-500 px-2.5 py-1 text-[11px] font-semibold text-slate-950 hover:bg-amber-400 disabled:opacity-50"
                  >
                    <IconSave className="h-3 w-3" />
                    {continuationMutation.isPending ? 'Saving...' : 'Save Continuation Guide'}
                  </button>
                </div>
                <div className="grid grid-cols-1 gap-3 sm:grid-cols-3">
                  <div>
                    <label className="mb-1.5 block text-xs font-semibold text-slate-600 dark:text-slate-300">
                      Source Type
                    </label>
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
                    <label htmlFor={startChId} className="mb-1.5 block text-xs font-semibold text-slate-600 dark:text-slate-300">
                      Start Chapter
                    </label>
                    <input
                      id={startChId}
                      placeholder="e.g. 102 or Ch. 45"
                      value={form.manga_start_chapter}
                      onChange={(e) => setForm({ ...form, manga_start_chapter: e.target.value })}
                      className="w-full rounded-lg border border-slate-200 dark:border-slate-700 bg-white dark:bg-slate-900 px-3 py-1.5 text-sm"
                    />
                  </div>
                  <div>
                    <label htmlFor={startVolId} className="mb-1.5 block text-xs font-semibold text-slate-600 dark:text-slate-300">
                      Start Volume
                    </label>
                    <input
                      id={startVolId}
                      placeholder="e.g. Vol. 12"
                      value={form.manga_start_volume}
                      onChange={(e) => setForm({ ...form, manga_start_volume: e.target.value })}
                      className="w-full rounded-lg border border-slate-200 dark:border-slate-700 bg-white dark:bg-slate-900 px-3 py-1.5 text-sm"
                    />
                  </div>
                  <div>
                    <label htmlFor={adaptedRangeId} className="mb-1.5 block text-xs font-semibold text-slate-600 dark:text-slate-300">
                      Adapted Range
                    </label>
                    <input
                      id={adaptedRangeId}
                      placeholder="e.g. Ch. 1–101"
                      value={form.manga_adapted_range}
                      onChange={(e) => setForm({ ...form, manga_adapted_range: e.target.value })}
                      className="w-full rounded-lg border border-slate-200 dark:border-slate-700 bg-white dark:bg-slate-900 px-3 py-1.5 text-sm"
                    />
                  </div>
                  <div>
                    <label htmlFor={sourceAnilistIdInputId} className="mb-1.5 block text-xs font-semibold text-slate-600 dark:text-slate-300">
                      Source AniList ID
                    </label>
                    <input
                      id={sourceAnilistIdInputId}
                      type="number"
                      min={1}
                      placeholder="e.g. 30011"
                      value={form.manga_source_anilist_id}
                      onChange={(e) => setForm({ ...form, manga_source_anilist_id: e.target.value })}
                      className="w-full rounded-lg border border-slate-200 dark:border-slate-700 bg-white dark:bg-slate-900 px-3 py-1.5 text-sm"
                    />
                  </div>
                  <div>
                    <label className="mb-1.5 block text-xs font-semibold text-slate-600 dark:text-slate-300">
                      Verification Source
                    </label>
                    <CustomSelect
                      value={form.manga_verification_source}
                      onChange={(val) => setForm({ ...form, manga_verification_source: val })}
                      options={CONTINUATION_VERIFICATION_SOURCES.map((s) => ({
                        value: s,
                        label: s.replace(/_/g, ' '),
                      }))}
                      placement="auto"
                      size="md"
                      className="w-full"
                    />
                  </div>
                  <div className="sm:col-span-3">
                    <label htmlFor={readUrlId} className="mb-1.5 block text-xs font-semibold text-slate-600 dark:text-slate-300">
                      Official Read / Source URL
                    </label>
                    <input
                      id={readUrlId}
                      placeholder="https://viz.com/shonenjump/..."
                      value={form.manga_read_url}
                      onChange={(e) => setForm({ ...form, manga_read_url: e.target.value })}
                      className="w-full rounded-lg border border-slate-200 dark:border-slate-700 bg-white dark:bg-slate-900 px-3 py-1.5 text-sm"
                    />
                  </div>
                  <div className="sm:col-span-3">
                    <label htmlFor={adaptNotesId} className="mb-1.5 block text-xs font-semibold text-slate-600 dark:text-slate-300">
                      Adaptation Notes
                    </label>
                    <textarea
                      id={adaptNotesId}
                      rows={2}
                      placeholder="Summarize what chapters/volumes this season adapts cleanly..."
                      value={form.manga_adaptation_notes}
                      onChange={(e) => setForm({ ...form, manga_adaptation_notes: e.target.value })}
                      className="w-full rounded-lg border border-slate-200 dark:border-slate-700 bg-white dark:bg-slate-900 px-3 py-1.5 text-sm"
                    />
                  </div>
                  <div className="sm:col-span-3">
                    <label htmlFor={skippedNotesId} className="mb-1.5 block text-xs font-semibold text-slate-600 dark:text-slate-300">
                      Skipped / Divergence Notes
                    </label>
                    <textarea
                      id={skippedNotesId}
                      rows={2}
                      placeholder="Note any skipped arcs, rearranged events, or anime-original endings"
                      value={form.manga_skipped_notes}
                      onChange={(e) => setForm({ ...form, manga_skipped_notes: e.target.value })}
                      className="w-full rounded-lg border border-slate-200 dark:border-slate-700 bg-white dark:bg-slate-900 px-3 py-1.5 text-sm"
                    />
                  </div>
                </div>
              </div>

              {/* Danger Zone */}
              <div className="rounded-xl border border-rose-200 dark:border-rose-900/50 bg-rose-50/70 dark:bg-rose-950/20 p-4">
                <div className="flex items-center justify-between gap-3">
                  <div>
                    <h4 className="text-xs font-bold text-rose-700 dark:text-rose-300">
                      Danger Zone
                    </h4>
                    <p className="text-xs text-rose-600/80 dark:text-rose-400/80">
                      Permanently deletes this anime and cascades watchlist/episode records.
                    </p>
                  </div>
                  {!confirmDelete ? (
                    <button
                      type="button"
                      onClick={() => setConfirmDelete(true)}
                      className="inline-flex items-center gap-1.5 rounded-lg border border-rose-300 dark:border-rose-800 px-3 py-1.5 text-xs font-semibold text-rose-700 dark:text-rose-300 hover:bg-rose-100 dark:hover:bg-rose-900/40"
                    >
                      <IconTrash className="h-3.5 w-3.5" /> Delete
                    </button>
                  ) : (
                    <div className="flex items-center gap-2">
                      <button
                        onClick={() => setConfirmDelete(false)}
                        className="rounded-lg px-2.5 py-1.5 text-xs font-medium text-slate-600 dark:text-slate-300"
                      >
                        Cancel
                      </button>
                      <button
                        onClick={() => deleteMutation.mutate()}
                        disabled={deleteMutation.isPending}
                        className="rounded-lg bg-rose-600 px-3 py-1.5 text-xs font-semibold text-white hover:bg-rose-700"
                      >
                        {deleteMutation.isPending ? 'Deleting...' : 'Confirm Delete'}
                      </button>
                    </div>
                  )}
                </div>
              </div>
            </div>
          )}

          {/* Tab 2: Episodes */}
          {tab === 'episodes' && (
            <InspectorEpisodesTab animeId={animeId} detail={detail} onToast={onToast} />
          )}

          {/* Tab 3: Streaming */}
          {tab === 'streaming' && (
            <InspectorStreamingTab animeId={animeId} detail={detail} onToast={onToast} />
          )}

          {/* Tab 4: Audio & Dubs */}
          {tab === 'audio' && (
            <InspectorAudioTab
              animeId={animeId}
              detail={detail}
              audioTracks={audioTracks}
              onToast={onToast}
            />
          )}

          {/* Tab 4: Gallery & Stills */}
          {tab === 'gallery' && (
            <InspectorGalleryTab
              animeId={animeId}
              imagesList={imagesList}
              onToast={onToast}
            />
          )}

          {/* Tab 5: Characters & Voice Cast */}
          {tab === 'cast' && (
            <InspectorCastTab
              detail={detail}
              onCatchEverything={() => catchEverythingMutation.mutate()}
              isCatchingEverything={catchEverythingMutation.isPending}
            />
          )}

          {/* Tab 6: Franchise Relations */}
          {tab === 'relations' && (
            <InspectorRelationsTab
              animeId={animeId}
              detail={detail}
              onToast={onToast}
              onCatchEverything={() => catchEverythingMutation.mutate()}
              isCatchingEverything={catchEverythingMutation.isPending}
            />
          )}
        </div>
      )}
        </div>

        {/* Footer Save Bar */}
        {tab === 'metadata' && detail && (
          <div className="flex flex-col sm:flex-row items-stretch sm:items-center justify-between gap-3 border-t border-slate-200 dark:border-slate-800 bg-slate-50/80 dark:bg-slate-900/60 px-4 sm:px-6 py-3">
            <span className="flex items-center gap-1.5 text-xs text-slate-500">
              <IconCheckCircle className="h-3.5 w-3.5 text-emerald-500 shrink-0" />
              All updates automatically recorded to Audit Trail
            </span>
            <button
              type="button"
              onClick={() => updateMutation.mutate()}
              disabled={!form.title_romaji.trim() || updateMutation.isPending}
              className="inline-flex items-center justify-center gap-1.5 rounded-lg bg-amber-500 px-4 py-2.5 sm:py-2 text-xs font-bold text-slate-950 hover:bg-amber-400 disabled:opacity-50 transition w-full sm:w-auto shrink-0"
            >
              {updateMutation.isPending ? (
                <IconLoader className="h-4 w-4 animate-spin" />
              ) : (
                <IconSave className="h-4 w-4" />
              )}
              Save Changes
            </button>
          </div>
        )}
      </div>

    </div>
  );
}
