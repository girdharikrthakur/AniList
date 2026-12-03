import { useEffect, useState } from 'react';
import { useMutation, useQuery, useQueryClient } from '@tanstack/react-query';
import {
  AlertCircle,
  CheckCircle2,
  CircleDashed,
  Database,
  ExternalLink,
  Film,
  GitFork,
  Globe,
  HardDrive,
  Image as ImageIcon,
  Link2,
  Loader2,
  Pencil,
  Plus,
  RefreshCw,
  Save,
  Trash2,
  Tv,
  Users,
  X,
} from 'lucide-react';
import { adminApi } from '@/lib/api';
import {
  AUDIO_DUB_STATUSES,
  CANON_TYPES,
  CONTINUATION_VERIFICATION_SOURCES,
  QUICK_AUDIO_LANGUAGES,
  STREAMING_LINK_TYPES,
  formatCanonTypeLabel,
  getCanonBadgeClass,
  isValidHttpUrl,
  normalizeRegionCodes,
  splitCsvList,
  type AudioDubStatus,
  type CanonType,
} from '@/lib/catalogParity';
import { extractErrorMessage } from '@/lib/errorUtils';
import type { AnimeAudioTrackUpsertItem, AnimeRelationItem } from '@/types/admin';
import { CustomSelect } from './CustomDropdown';
import { IconMusic } from './MinimalistIcons';
import { Tooltip } from './CustomTooltip';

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
  const [tab, setTab] = useState<DrawerTab>('metadata');
  const [confirmDelete, setConfirmDelete] = useState(false);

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
    cover_image_large: '',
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

  // Relation Modal / Form State
  const [showRelationModal, setShowRelationModal] = useState(false);
  const [editingRelIndex, setEditingRelIndex] = useState<number | null>(null);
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
        return adminApi.updateAnimeRelation(animeId!, editingRelIndex, payload);
      } else {
        return adminApi.addAnimeRelation(animeId!, payload);
      }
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
    mutationFn: (index: number) => adminApi.deleteAnimeRelation(animeId!, index),
    onSuccess: () => {
      qc.invalidateQueries({ queryKey: ['admin-anime-detail', animeId] });
      onToast('Relation removed!', 'success');
    },
    onError: (err: unknown) => {
      onToast(extractErrorMessage(err, 'Could not remove relation.'), 'error');
    },
  });

  // New Episode form
  const [epForm, setEpForm] = useState({
    number: '',
    title: '',
    air_date: '',
    thumbnail_url: '',
    canon_type: 'canon' as CanonType,
    is_filler: false,
    is_recap: false,
  });

  // New Streaming Link form
  const [streamForm, setStreamForm] = useState({
    site: '',
    url: '',
    type: 'STREAMING',
    region_codes: '',
    audio_languages: '',
    is_free_with_ads: false,
  });

  // Regional Audio Tracks form state
  const [audioDrafts, setAudioDrafts] = useState<AnimeAudioTrackUpsertItem[]>([]);
  const [newAudioForm, setNewAudioForm] = useState<{
    language: string;
    dub_status: AudioDubStatus;
    platform: string;
  }>({
    language: 'Hindi',
    dub_status: 'CONFIRMED',
    platform: '',
  });

  // New Custom Image form
  const [imageForm, setImageForm] = useState({
    image_url: '',
    image_type: 'screenshot',
    caption: '',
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
        cover_image_large: detail.cover_image_large ?? '',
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

  useEffect(() => {
    const sourceTracks = audioTracks.length > 0 ? audioTracks : detail?.audio_tracks ?? [];
    setAudioDrafts(
      sourceTracks.map((t) => ({
        language: t.language,
        dub_status: (AUDIO_DUB_STATUSES.includes(t.dub_status as AudioDubStatus)
          ? t.dub_status
          : 'CONFIRMED') as AudioDubStatus,
        platform: t.platform || '',
      }))
    );
  }, [audioTracks, detail?.audio_tracks, animeId]);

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
      if (!isValidHttpUrl(form.cover_image_large, true) || !isValidHttpUrl(form.banner_image, true)) {
        throw new Error('Artwork URLs must use http://, https://, or /media/');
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
        cover_image_large: form.cover_image_large.trim() || null,
        cover_image_medium: form.cover_image_large.trim() || null,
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

  const epMutation = useMutation({
    mutationFn: () => {
      if (!isValidHttpUrl(epForm.thumbnail_url, true)) {
        throw new Error('Episode thumbnail URL must use http://, https://, or /media/');
      }
      const isFiller = epForm.is_filler || epForm.canon_type === 'filler';
      const isRecap = epForm.is_recap || epForm.canon_type === 'recap';
      return adminApi.upsertEpisode(animeId!, {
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
    mutationFn: (epId: number) => adminApi.deleteEpisode(animeId!, epId),
    onSuccess: () => {
      qc.invalidateQueries({ queryKey: ['admin-anime-detail', animeId] });
      onToast('Episode removed.', 'success');
    },
  });

  const streamMutation = useMutation({
    mutationFn: () => {
      if (!isValidHttpUrl(streamForm.url, false)) {
        throw new Error('Streaming URL must use http:// or https://');
      }
      return adminApi.addStreamingLink(animeId!, {
        site: streamForm.site.trim(),
        url: streamForm.url.trim(),
        type: streamForm.type || 'STREAMING',
        region_codes: normalizeRegionCodes(streamForm.region_codes),
        is_free_with_ads: streamForm.is_free_with_ads,
        audio_languages: splitCsvList(streamForm.audio_languages),
      });
    },
    onSuccess: () => {
      setStreamForm({
        site: '',
        url: '',
        type: 'STREAMING',
        region_codes: '',
        audio_languages: '',
        is_free_with_ads: false,
      });
      qc.invalidateQueries({ queryKey: ['admin-anime-detail', animeId] });
      onToast('Streaming link added.', 'success');
    },
    onError: (err: unknown) => onToast(extractErrorMessage(err, 'Could not add streaming link.'), 'error'),
  });

  const deleteStreamMutation = useMutation({
    mutationFn: (linkId: number) => adminApi.deleteStreamingLink(animeId!, linkId),
    onSuccess: () => {
      qc.invalidateQueries({ queryKey: ['admin-anime-detail', animeId] });
      onToast('Streaming link deleted.', 'success');
    },
  });

  const saveAudioTracksMutation = useMutation({
    mutationFn: () => adminApi.replaceAnimeAudioTracks(animeId!, audioDrafts),
    onSuccess: () => {
      qc.invalidateQueries({ queryKey: ['admin-anime-audio-tracks', animeId] });
      qc.invalidateQueries({ queryKey: ['admin-anime-detail', animeId] });
      onToast('Regional audio tracks saved.', 'success');
    },
    onError: (err: unknown) =>
      onToast(extractErrorMessage(err, 'Could not save audio tracks.'), 'error'),
  });

  const { data: imagesList = [] } = useQuery({
    queryKey: ['admin-anime-images', animeId],
    queryFn: () => adminApi.getAnimeImages(animeId!),
    enabled: animeId !== null,
  });

  const addImageMutation = useMutation({
    mutationFn: () =>
      adminApi.addAnimeImage(animeId!, {
        image_url: imageForm.image_url.trim(),
        image_type: imageForm.image_type,
        caption: imageForm.caption.trim() || undefined,
      }),
    onSuccess: () => {
      setImageForm({ image_url: '', image_type: 'screenshot', caption: '' });
      qc.invalidateQueries({ queryKey: ['admin-anime-images', animeId] });
      qc.invalidateQueries({ queryKey: ['admin-anime-detail', animeId] });
      onToast('Custom image/screenshot added to catalog.', 'success');
    },
    onError: (err: unknown) =>
      onToast(extractErrorMessage(err, 'Could not add image.'), 'error'),
  });

  const deleteImageMutation = useMutation({
    mutationFn: (imageId: number) => adminApi.deleteAnimeImage(animeId!, imageId),
    onSuccess: () => {
      qc.invalidateQueries({ queryKey: ['admin-anime-images', animeId] });
      qc.invalidateQueries({ queryKey: ['admin-anime-detail', animeId] });
      onToast('Image removed from catalog.', 'success');
    },
    onError: (err: unknown) =>
      onToast(extractErrorMessage(err, 'Could not remove image.'), 'error'),
  });

  if (animeId === null) return null;

  return (
    <div
      className="fixed inset-0 z-40 flex justify-end bg-slate-950/50 backdrop-blur-sm animate-modal-backdrop gpu-layer"
      onClick={onClose}
    >
      <div
        className="glass-surface-overlay flex h-full w-full max-w-2xl flex-col border-l border-slate-200/80 dark:border-white/10 animate-drawer-slide gpu-layer"
        onClick={(e) => e.stopPropagation()}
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
            <h2 className="mt-1 truncate text-base sm:text-lg font-bold text-slate-900 dark:text-white">
              {detail?.title_english || detail?.title_romaji || (isError ? 'Failed to load entry' : 'Loading entry...')}
            </h2>
          </div>
          <button
            onClick={onClose}
            className="rounded-lg p-2 text-slate-400 hover:bg-slate-100 dark:hover:bg-slate-800 hover:text-slate-700 dark:hover:text-slate-200 shrink-0"
          >
            <X className="h-5 w-5" />
          </button>
        </div>

        {/* Sub-Tabs */}
        <div className="flex items-center gap-1 border-b border-slate-200 dark:border-slate-800 px-4 sm:px-6 pt-2 overflow-x-auto no-scrollbar">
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
              onClick={() => setTab(id)}
              className={`shrink-0 flex items-center gap-1.5 border-b-2 px-3 py-2 text-xs font-semibold transition-colors ${
                tab === id
                  ? 'border-amber-500 text-amber-600 dark:text-amber-400'
                  : 'border-transparent text-slate-500 hover:text-slate-800 dark:hover:text-slate-200'
              }`}
            >
              {isCached ? (
                <CheckCircle2 className="h-3.5 w-3.5 text-emerald-500 shrink-0" />
              ) : (
                <CircleDashed className="h-3.5 w-3.5 text-slate-400 shrink-0" />
              )}
              <span>{label}</span>
            </button>
          ))}
        </div>

        {/* Body */}
        <div className="flex-1 overflow-y-auto p-4 sm:p-6">
          {isError ? (
            <div className="flex h-64 flex-col items-center justify-center gap-3 text-center">
              <div className="flex h-11 w-11 items-center justify-center rounded-full bg-rose-500/10 text-rose-500">
                <AlertCircle className="h-5 w-5" />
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
                onClick={() => refetch()}
                className="inline-flex items-center gap-1.5 rounded-lg border border-slate-200 dark:border-slate-700 px-3 py-1.5 text-xs font-medium text-slate-700 dark:text-slate-200 hover:bg-slate-100 dark:hover:bg-slate-800"
              >
                <RefreshCw className="h-3.5 w-3.5" />
                Retry
              </button>
            </div>
          ) : isLoading || !detail ? (
            <div className="flex h-64 items-center justify-center text-slate-400">
              <Loader2 className="h-6 w-6 animate-spin" />
            </div>
          ) : (
            <div className="space-y-5">
              {/* Cache Audit & Live Status Banner */}
              <div className="rounded-xl border border-slate-200 dark:border-slate-800 bg-slate-50/75 dark:bg-slate-900/60 p-4 space-y-4">
                {/* Header with status & action buttons */}
                <div className="flex flex-wrap items-center justify-between gap-3">
                  <div className="flex items-center gap-2.5">
                    <div
                      className={`flex h-9 w-9 items-center justify-center rounded-lg border ${
                        cacheStatus?.is_fully_cached
                          ? 'border-emerald-500/20 bg-emerald-500/10 text-emerald-500'
                          : 'border-amber-500/20 bg-amber-500/10 text-amber-500'
                      }`}
                    >
                      <HardDrive className="h-4 w-4" />
                    </div>
                    <div>
                      <div className="flex items-center gap-2">
                        <span className="text-xs font-bold uppercase tracking-wider text-slate-800 dark:text-slate-200">
                          Data Cache & Metrics Status
                        </span>
                        {cacheStatus?.is_fully_cached ? (
                          <span className="inline-flex items-center gap-1 rounded-full bg-emerald-500/15 px-2 py-0.5 text-[10px] font-semibold text-emerald-600 dark:text-emerald-400">
                            <CheckCircle2 className="h-3 w-3" />
                            100% Fully Cached
                          </span>
                        ) : (
                          <span className="inline-flex items-center gap-1 rounded-full bg-amber-500/15 px-2 py-0.5 text-[10px] font-semibold text-amber-600 dark:text-amber-400">
                            <CircleDashed className="h-3 w-3" />
                            Partial / Uncached
                          </span>
                        )}
                      </div>
                      <p className="text-[11px] text-slate-500 dark:text-slate-400">
                        Zero external hits once cached &bull; Dynamic metrics refreshed on demand
                      </p>
                    </div>
                  </div>

                  {/* Buttons: Catch Everything & Refresh Metrics */}
                  <div className="flex items-center gap-2">
                    <button
                      onClick={() => catchEverythingMutation.mutate()}
                      disabled={catchEverythingMutation.isPending}
                      className="inline-flex items-center gap-1.5 rounded-lg bg-emerald-600 hover:bg-emerald-500 text-white px-3 py-1.5 text-xs font-semibold shadow-sm transition-all disabled:opacity-50 cursor-pointer"
                    >
                      {catchEverythingMutation.isPending ? (
                        <Loader2 className="h-3.5 w-3.5 animate-spin" />
                      ) : (
                        <Database className="h-3.5 w-3.5" />
                      )}
                      Catch Everything
                    </button>

                    <button
                      onClick={() => refreshMetricsMutation.mutate()}
                      disabled={refreshMetricsMutation.isPending}
                      className="inline-flex items-center gap-1.5 rounded-lg border border-slate-300 dark:border-slate-700 hover:bg-slate-100 dark:hover:bg-slate-800 text-slate-700 dark:text-slate-200 px-3 py-1.5 text-xs font-semibold transition-all disabled:opacity-50 cursor-pointer"
                    >
                      {refreshMetricsMutation.isPending ? (
                        <Loader2 className="h-3.5 w-3.5 animate-spin" />
                      ) : (
                        <RefreshCw className="h-3.5 w-3.5" />
                      )}
                      Refresh Metrics
                    </button>
                  </div>
                </div>

                {/* Category Verification Status Grid */}
                <div className="grid grid-cols-2 sm:grid-cols-3 gap-2.5 pt-1">
                  {/* 1. Artwork (Cover & Banner) */}
                  <div className="flex items-center justify-between rounded-lg border border-slate-200/80 dark:border-slate-800/80 bg-white dark:bg-slate-900/90 px-3 py-2 text-xs">
                    <div className="flex items-center gap-2 min-w-0">
                      <Film className="h-3.5 w-3.5 text-slate-400 shrink-0" />
                      <span className="truncate font-medium text-slate-700 dark:text-slate-300">Artwork (Cover/Banner)</span>
                    </div>
                    {cacheStatus?.artwork.cover_large_cached && cacheStatus?.artwork.banner_cached ? (
                      <span className="flex items-center gap-1 text-[11px] font-semibold text-emerald-600 dark:text-emerald-400 shrink-0">
                        <CheckCircle2 className="h-3.5 w-3.5" />
                        Cached
                      </span>
                    ) : (
                      <span className="flex items-center gap-1 text-[11px] font-medium text-amber-500 shrink-0">
                        <CircleDashed className="h-3.5 w-3.5" />
                        Pending
                      </span>
                    )}
                  </div>

                  {/* 2. Screenshots & Stills */}
                  <div className="flex items-center justify-between rounded-lg border border-slate-200/80 dark:border-slate-800/80 bg-white dark:bg-slate-900/90 px-3 py-2 text-xs">
                    <div className="flex items-center gap-2 min-w-0">
                      <ImageIcon className="h-3.5 w-3.5 text-slate-400 shrink-0" />
                      <span className="truncate font-medium text-slate-700 dark:text-slate-300">Screenshots & Stills</span>
                    </div>
                    {cacheStatus?.screenshots.is_cached ? (
                      <span className="flex items-center gap-1 text-[11px] font-semibold text-emerald-600 dark:text-emerald-400 shrink-0">
                        <CheckCircle2 className="h-3.5 w-3.5" />
                        {cacheStatus.screenshots.total_cached} Stills
                      </span>
                    ) : (
                      <span className="flex items-center gap-1 text-[11px] font-medium text-amber-500 shrink-0">
                        <CircleDashed className="h-3.5 w-3.5" />
                        0 Stills
                      </span>
                    )}
                  </div>

                  {/* 3. Episode Guide */}
                  <div className="flex items-center justify-between rounded-lg border border-slate-200/80 dark:border-slate-800/80 bg-white dark:bg-slate-900/90 px-3 py-2 text-xs">
                    <div className="flex items-center gap-2 min-w-0">
                      <Tv className="h-3.5 w-3.5 text-slate-400 shrink-0" />
                      <span className="truncate font-medium text-slate-700 dark:text-slate-300">Episode Guide</span>
                    </div>
                    {cacheStatus?.episodes.is_cached ? (
                      <span className="flex items-center gap-1 text-[11px] font-semibold text-emerald-600 dark:text-emerald-400 shrink-0">
                        <CheckCircle2 className="h-3.5 w-3.5" />
                        {cacheStatus.episodes.total_cached} Eps
                      </span>
                    ) : (
                      <span className="flex items-center gap-1 text-[11px] font-medium text-amber-500 shrink-0">
                        <CircleDashed className="h-3.5 w-3.5" />
                        Uncached
                      </span>
                    )}
                  </div>

                  {/* 4. Characters & Voice Cast */}
                  <div className="flex items-center justify-between rounded-lg border border-slate-200/80 dark:border-slate-800/80 bg-white dark:bg-slate-900/90 px-3 py-2 text-xs">
                    <div className="flex items-center gap-2 min-w-0">
                      <Users className="h-3.5 w-3.5 text-slate-400 shrink-0" />
                      <span className="truncate font-medium text-slate-700 dark:text-slate-300">Characters & Cast</span>
                    </div>
                    {cacheStatus?.characters.is_cached ? (
                      <span className="flex items-center gap-1 text-[11px] font-semibold text-emerald-600 dark:text-emerald-400 shrink-0">
                        <CheckCircle2 className="h-3.5 w-3.5" />
                        {cacheStatus.characters.total_cached} Cast
                      </span>
                    ) : (
                      <span className="flex items-center gap-1 text-[11px] font-medium text-amber-500 shrink-0">
                        <CircleDashed className="h-3.5 w-3.5" />
                        Uncached
                      </span>
                    )}
                  </div>

                  {/* 5. Franchise Relations */}
                  <div className="flex items-center justify-between rounded-lg border border-slate-200/80 dark:border-slate-800/80 bg-white dark:bg-slate-900/90 px-3 py-2 text-xs">
                    <div className="flex items-center gap-2 min-w-0">
                      <GitFork className="h-3.5 w-3.5 text-slate-400 shrink-0" />
                      <span className="truncate font-medium text-slate-700 dark:text-slate-300">Franchise Relations</span>
                    </div>
                    {cacheStatus?.relations.is_cached ? (
                      <span className="flex items-center gap-1 text-[11px] font-semibold text-emerald-600 dark:text-emerald-400 shrink-0">
                        <CheckCircle2 className="h-3.5 w-3.5" />
                        {cacheStatus.relations.total_cached} Titles
                      </span>
                    ) : (
                      <span className="flex items-center gap-1 text-[11px] font-medium text-amber-500 shrink-0">
                        <CircleDashed className="h-3.5 w-3.5" />
                        Uncached
                      </span>
                    )}
                  </div>

                  {/* 6. Streaming Links */}
                  <div className="flex items-center justify-between rounded-lg border border-slate-200/80 dark:border-slate-800/80 bg-white dark:bg-slate-900/90 px-3 py-2 text-xs">
                    <div className="flex items-center gap-2 min-w-0">
                      <Link2 className="h-3.5 w-3.5 text-slate-400 shrink-0" />
                      <span className="truncate font-medium text-slate-700 dark:text-slate-300">Where to Watch</span>
                    </div>
                    {cacheStatus?.streaming.is_cached ? (
                      <span className="flex items-center gap-1 text-[11px] font-semibold text-emerald-600 dark:text-emerald-400 shrink-0">
                        <CheckCircle2 className="h-3.5 w-3.5" />
                        {cacheStatus.streaming.total_cached} Links
                      </span>
                    ) : (
                      <span className="flex items-center gap-1 text-[11px] font-medium text-amber-500 shrink-0">
                        <CircleDashed className="h-3.5 w-3.5" />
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
                    <img src={form.cover_image_large} alt="Cover" className="h-full w-full object-cover" />
                  ) : (
                    <div className="flex h-full items-center justify-center text-slate-400">
                      <Film className="h-5 w-5" />
                    </div>
                  )}
                </div>
                <div className="relative h-28 flex-1 overflow-hidden rounded-lg border border-slate-200 dark:border-slate-700 bg-slate-200 dark:bg-slate-800">
                  {form.banner_image ? (
                    <img src={form.banner_image} alt="Banner" className="h-full w-full object-cover" />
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
                      <Globe className="h-3 w-3 text-slate-400" />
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

                {detail.trailer_url ? (
                  <a
                    href={detail.trailer_url}
                    target="_blank"
                    rel="noopener noreferrer"
                    className="inline-flex items-center gap-1.5 rounded-lg bg-amber-500 hover:bg-amber-400 text-slate-950 px-3 py-1 text-xs font-bold shadow-sm transition"
                  >
                    <Film className="h-3.5 w-3.5" />
                    <span>Watch Trailer</span>
                    <ExternalLink className="h-3 w-3" />
                  </a>
                ) : (
                  <span className="text-[11px] text-slate-400">No trailer available</span>
                )}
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
              </div>

              <Field
                label="Cover Image URL"
                value={form.cover_image_large}
                onChange={(v) => setForm({ ...form, cover_image_large: v })}
              />
              <Field
                label="Banner Image URL"
                value={form.banner_image}
                onChange={(v) => setForm({ ...form, banner_image: v })}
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
                <label className="mb-1.5 block text-xs font-semibold text-slate-600 dark:text-slate-300">
                  Synopsis / Description
                </label>
                <textarea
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
                    <Save className="h-3 w-3" />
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
                    <label className="mb-1.5 block text-xs font-semibold text-slate-600 dark:text-slate-300">
                      Start Chapter
                    </label>
                    <input
                      placeholder="e.g. 102 or Ch. 45"
                      value={form.manga_start_chapter}
                      onChange={(e) => setForm({ ...form, manga_start_chapter: e.target.value })}
                      className="w-full rounded-lg border border-slate-200 dark:border-slate-700 bg-white dark:bg-slate-900 px-3 py-1.5 text-sm"
                    />
                  </div>
                  <div>
                    <label className="mb-1.5 block text-xs font-semibold text-slate-600 dark:text-slate-300">
                      Start Volume
                    </label>
                    <input
                      placeholder="e.g. Vol. 12"
                      value={form.manga_start_volume}
                      onChange={(e) => setForm({ ...form, manga_start_volume: e.target.value })}
                      className="w-full rounded-lg border border-slate-200 dark:border-slate-700 bg-white dark:bg-slate-900 px-3 py-1.5 text-sm"
                    />
                  </div>
                  <div>
                    <label className="mb-1.5 block text-xs font-semibold text-slate-600 dark:text-slate-300">
                      Adapted Range
                    </label>
                    <input
                      placeholder="e.g. Ch. 1–101"
                      value={form.manga_adapted_range}
                      onChange={(e) => setForm({ ...form, manga_adapted_range: e.target.value })}
                      className="w-full rounded-lg border border-slate-200 dark:border-slate-700 bg-white dark:bg-slate-900 px-3 py-1.5 text-sm"
                    />
                  </div>
                  <div>
                    <label className="mb-1.5 block text-xs font-semibold text-slate-600 dark:text-slate-300">
                      Source AniList ID
                    </label>
                    <input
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
                    <label className="mb-1.5 block text-xs font-semibold text-slate-600 dark:text-slate-300">
                      Official Read / Source URL
                    </label>
                    <input
                      placeholder="https://viz.com/shonenjump/..."
                      value={form.manga_read_url}
                      onChange={(e) => setForm({ ...form, manga_read_url: e.target.value })}
                      className="w-full rounded-lg border border-slate-200 dark:border-slate-700 bg-white dark:bg-slate-900 px-3 py-1.5 text-sm"
                    />
                  </div>
                  <div className="sm:col-span-3">
                    <label className="mb-1.5 block text-xs font-semibold text-slate-600 dark:text-slate-300">
                      Adaptation Notes
                    </label>
                    <textarea
                      rows={2}
                      placeholder="Summarize what chapters/volumes this season adapts cleanly..."
                      value={form.manga_adaptation_notes}
                      onChange={(e) => setForm({ ...form, manga_adaptation_notes: e.target.value })}
                      className="w-full rounded-lg border border-slate-200 dark:border-slate-700 bg-white dark:bg-slate-900 px-3 py-1.5 text-sm"
                    />
                  </div>
                  <div className="sm:col-span-3">
                    <label className="mb-1.5 block text-xs font-semibold text-slate-600 dark:text-slate-300">
                      Skipped / Divergence Notes
                    </label>
                    <textarea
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
                      onClick={() => setConfirmDelete(true)}
                      className="inline-flex items-center gap-1.5 rounded-lg border border-rose-300 dark:border-rose-800 px-3 py-1.5 text-xs font-semibold text-rose-700 dark:text-rose-300 hover:bg-rose-100 dark:hover:bg-rose-900/40"
                    >
                      <Trash2 className="h-3.5 w-3.5" /> Delete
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
                    disabled={!epForm.number || epMutation.isPending}
                    onClick={() => epMutation.mutate()}
                    className="inline-flex items-center gap-1.5 rounded-lg bg-amber-500 px-3 py-1.5 text-xs font-semibold text-slate-950 hover:bg-amber-400 disabled:opacity-50"
                  >
                    <Plus className="h-3.5 w-3.5" /> Save Episode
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
                          onClick={() => deleteEpMutation.mutate(ep.id)}
                          className="rounded p-1.5 text-slate-400 hover:bg-rose-500/10 hover:text-rose-500"
                        >
                          <Trash2 className="h-4 w-4" />
                        </button>
                      </div>
                    );
                  })
                )}
              </div>
            </div>
          )}

          {/* Tab 3: Streaming */}
          {tab === 'streaming' && (
            <div className="space-y-5">
              <div className="rounded-xl border border-slate-200 dark:border-slate-800 bg-slate-50 dark:bg-slate-900/50 p-4 space-y-3">
                <h4 className="text-xs font-bold uppercase tracking-wider text-slate-500">
                  Add Legal Streaming Platform Link
                </h4>
                <div className="grid grid-cols-1 gap-3 sm:grid-cols-3">
                  <Field
                    label="Site Name *"
                    placeholder="Crunchyroll / Muse Asia"
                    value={streamForm.site}
                    onChange={(v) => setStreamForm({ ...streamForm, site: v })}
                  />
                  <div className="sm:col-span-2">
                    <Field
                      label="Watch URL *"
                      placeholder="https://..."
                      value={streamForm.url}
                      onChange={(v) => setStreamForm({ ...streamForm, url: v })}
                    />
                  </div>
                  <div>
                    <label className="mb-1.5 block text-xs font-semibold text-slate-600 dark:text-slate-300">
                      Access Type
                    </label>
                    <CustomSelect
                      value={streamForm.type}
                      onChange={(val) => setStreamForm({ ...streamForm, type: val })}
                      options={STREAMING_LINK_TYPES.map((t) => ({
                        value: t,
                        label: t.replace(/_/g, ' '),
                      }))}
                      placement="auto"
                      size="md"
                      className="w-full"
                    />
                  </div>
                  <Field
                    label="Region Codes (CSV)"
                    placeholder="IN, US, GLOBAL"
                    value={streamForm.region_codes}
                    onChange={(v) => setStreamForm({ ...streamForm, region_codes: v })}
                  />
                  <Field
                    label="Audio Languages (CSV)"
                    placeholder="Japanese, English, Hindi"
                    value={streamForm.audio_languages}
                    onChange={(v) => setStreamForm({ ...streamForm, audio_languages: v })}
                  />
                </div>
                <div className="flex items-center justify-between pt-1">
                  <label className="flex items-center gap-2 text-xs font-medium text-slate-600 dark:text-slate-300">
                    <input
                      type="checkbox"
                      checked={streamForm.is_free_with_ads}
                      onChange={(e) =>
                        setStreamForm({ ...streamForm, is_free_with_ads: e.target.checked })
                      }
                    />
                    Free With Ads (AVOD / YouTube)
                  </label>
                  <button
                    disabled={!streamForm.site || !streamForm.url || streamMutation.isPending}
                    onClick={() => streamMutation.mutate()}
                    className="inline-flex items-center gap-1.5 rounded-lg bg-amber-500 px-3 py-1.5 text-xs font-semibold text-slate-950 hover:bg-amber-400 disabled:opacity-50"
                  >
                    <Link2 className="h-3.5 w-3.5" /> Add Platform
                  </button>
                </div>
              </div>

              <div className="divide-y divide-slate-200 dark:divide-slate-800 rounded-xl border border-slate-200 dark:border-slate-800">
                {detail.streaming_links.length === 0 ? (
                  <p className="p-6 text-center text-xs text-slate-400">
                    No streaming providers linked yet.
                  </p>
                ) : (
                  detail.streaming_links.map((s) => (
                    <div key={s.id} className="flex items-center justify-between gap-3 px-4 py-3 text-sm">
                      <div className="min-w-0 space-y-1">
                        <div className="flex flex-wrap items-center gap-1.5">
                          <span className="font-semibold">{s.site}</span>
                          <span className="rounded px-1.5 py-0.5 text-[10px] font-mono uppercase bg-slate-100 dark:bg-slate-800 text-slate-600 dark:text-slate-300">
                            {s.type || 'STREAMING'}
                          </span>
                          <span className="rounded px-1.5 py-0.5 text-[10px] font-mono bg-sky-500/10 text-sky-600 dark:text-sky-400 border border-sky-500/20">
                            {s.region_codes || 'Global'}
                          </span>
                          {s.is_free_with_ads && (
                            <span className="rounded px-1.5 py-0.5 text-[10px] font-semibold bg-emerald-500/10 text-emerald-600 dark:text-emerald-400 border border-emerald-500/20">
                              Free w/ Ads
                            </span>
                          )}
                          {(s.audio_languages ?? []).map((lang) => (
                            <span
                              key={lang}
                              className="rounded px-1.5 py-0.5 text-[10px] font-medium bg-amber-500/10 text-amber-600 dark:text-amber-300 border border-amber-500/20"
                            >
                              {lang}
                            </span>
                          ))}
                        </div>
                        <a
                          href={s.url}
                          target="_blank"
                          rel="noopener noreferrer"
                          className="inline-flex items-center gap-1 truncate text-xs text-amber-600 dark:text-amber-400 hover:underline max-w-full"
                        >
                          <span className="truncate">{s.url}</span> <ExternalLink className="h-3 w-3 shrink-0" />
                        </a>
                      </div>
                      <button
                        onClick={() => deleteStreamMutation.mutate(s.id)}
                        className="rounded p-1.5 text-slate-400 hover:bg-rose-500/10 hover:text-rose-500 shrink-0"
                      >
                        <Trash2 className="h-4 w-4" />
                      </button>
                    </div>
                  ))
                )}
              </div>
            </div>
          )}

          {/* Tab 4: Audio & Dubs */}
          {tab === 'audio' && (
            <div className="space-y-5">
              <div className="rounded-xl border border-slate-200 dark:border-slate-800 bg-slate-50 dark:bg-slate-900/50 p-4 space-y-3">
                <div className="flex items-center justify-between">
                  <h4 className="flex items-center gap-1.5 text-xs font-bold uppercase tracking-wider text-slate-500">
                    <IconMusic className="h-3.5 w-3.5 text-amber-500" />
                    Add Verified Audio / Dub Track
                  </h4>
                  <button
                    type="button"
                    disabled={saveAudioTracksMutation.isPending}
                    onClick={() => saveAudioTracksMutation.mutate()}
                    className="inline-flex items-center gap-1.5 rounded-lg bg-amber-500 px-3 py-1.5 text-xs font-semibold text-slate-950 hover:bg-amber-400 disabled:opacity-50"
                  >
                    <Save className="h-3.5 w-3.5" />
                    {saveAudioTracksMutation.isPending ? 'Saving...' : 'Save All Audio Tracks'}
                  </button>
                </div>

                <div className="flex flex-wrap items-center gap-1.5">
                  <span className="text-[11px] font-medium text-slate-500 mr-1">Quick select:</span>
                  {QUICK_AUDIO_LANGUAGES.map((lang) => (
                    <button
                      key={lang}
                      type="button"
                      onClick={() => setNewAudioForm({ ...newAudioForm, language: lang })}
                      className={`rounded-md px-2 py-0.5 text-[11px] font-medium border transition ${
                        newAudioForm.language === lang
                          ? 'bg-amber-500/20 border-amber-500/40 text-amber-600 dark:text-amber-300'
                          : 'bg-white dark:bg-slate-900 border-slate-200 dark:border-slate-700 text-slate-600 dark:text-slate-300 hover:border-amber-500/40'
                      }`}
                    >
                      {lang}
                    </button>
                  ))}
                </div>

                <div className="grid grid-cols-1 gap-3 sm:grid-cols-3">
                  <Field
                    label="Language *"
                    placeholder="Hindi / English / Tamil"
                    value={newAudioForm.language}
                    onChange={(v) => setNewAudioForm({ ...newAudioForm, language: v })}
                  />
                  <div>
                    <label className="mb-1.5 block text-xs font-semibold text-slate-600 dark:text-slate-300">
                      Dub Status
                    </label>
                    <CustomSelect
                      value={newAudioForm.dub_status}
                      onChange={(val) =>
                        setNewAudioForm({ ...newAudioForm, dub_status: val as AudioDubStatus })
                      }
                      options={AUDIO_DUB_STATUSES.map((s) => ({ value: s, label: s }))}
                      placement="auto"
                      size="md"
                      className="w-full"
                    />
                  </div>
                  <Field
                    label="Platform"
                    placeholder="Crunchyroll / Netflix"
                    value={newAudioForm.platform}
                    onChange={(v) => setNewAudioForm({ ...newAudioForm, platform: v })}
                  />
                </div>
                <div className="flex justify-end">
                  <button
                    type="button"
                    disabled={!newAudioForm.language.trim()}
                    onClick={() => {
                      const lang = newAudioForm.language.trim();
                      if (!lang) return;
                      setAudioDrafts((prev) => [
                        ...prev.filter((item) => item.language.toLowerCase() !== lang.toLowerCase()),
                        {
                          language: lang,
                          dub_status: newAudioForm.dub_status,
                          platform: newAudioForm.platform.trim(),
                        },
                      ]);
                      setNewAudioForm({ language: '', dub_status: 'CONFIRMED', platform: '' });
                    }}
                    className="inline-flex items-center gap-1.5 rounded-lg border border-amber-500/40 bg-amber-500/10 px-3 py-1.5 text-xs font-semibold text-amber-700 dark:text-amber-300 hover:bg-amber-500/20 disabled:opacity-50"
                  >
                    <Plus className="h-3.5 w-3.5" /> Add Track to Draft
                  </button>
                </div>
              </div>

              <div className="divide-y divide-slate-200 dark:divide-slate-800 rounded-xl border border-slate-200 dark:border-slate-800">
                {audioDrafts.length === 0 ? (
                  <p className="p-6 text-center text-xs text-slate-400">
                    No curated audio/dub tracks staged yet. Add a language above and click Save All Audio Tracks.
                  </p>
                ) : (
                  audioDrafts.map((track, idx) => (
                    <div key={`${track.language}-${idx}`} className="flex items-center justify-between px-4 py-2.5 text-sm">
                      <div className="flex flex-wrap items-center gap-2">
                        <span className="font-semibold text-slate-900 dark:text-white">
                          {track.language}
                        </span>
                        <span className="rounded px-1.5 py-0.5 text-[10px] font-mono font-bold uppercase bg-emerald-500/15 text-emerald-600 dark:text-emerald-400 border border-emerald-500/20">
                          {track.dub_status}
                        </span>
                        {track.platform && (
                          <span className="text-xs text-slate-500 dark:text-slate-400">
                            via {track.platform}
                          </span>
                        )}
                      </div>
                      <button
                        type="button"
                        onClick={() =>
                          setAudioDrafts((prev) => prev.filter((_, itemIdx) => itemIdx !== idx))
                        }
                        className="rounded p-1.5 text-slate-400 hover:bg-rose-500/10 hover:text-rose-500"
                      >
                        <Trash2 className="h-4 w-4" />
                      </button>
                    </div>
                  ))
                )}
              </div>
            </div>
          )}

          {/* Tab 4: Gallery & Stills */}
          {tab === 'gallery' && (
            <div className="space-y-5">
              <div className="rounded-xl border border-slate-200 dark:border-slate-800 bg-slate-50 dark:bg-slate-900/50 p-4 space-y-3">
                <h4 className="flex items-center gap-1.5 text-xs font-bold uppercase tracking-wider text-slate-500">
                  <ImageIcon className="h-3.5 w-3.5 text-amber-500" />
                  Add Custom Screenshot / Image
                </h4>
                <div className="space-y-3">
                  <div className="grid grid-cols-1 gap-3 sm:grid-cols-3">
                    <div className="sm:col-span-2">
                      <Field
                        label="Image URL *"
                        placeholder="https://... or uploaded image URL"
                        value={imageForm.image_url}
                        onChange={(v) => setImageForm({ ...imageForm, image_url: v })}
                      />
                    </div>
                    <SelectField
                      label="Image Type"
                      value={imageForm.image_type}
                      options={['screenshot', 'still', 'banner', 'cover', 'custom']}
                      onChange={(v) => setImageForm({ ...imageForm, image_type: v })}
                    />
                  </div>
                  <Field
                    label="Caption / Label (Optional)"
                    placeholder="e.g. Climactic battle sequence / Official promo"
                    value={imageForm.caption}
                    onChange={(v) => setImageForm({ ...imageForm, caption: v })}
                  />

                  {/* Live Thumbnail Preview */}
                  {imageForm.image_url.trim() && (
                    <div className="flex items-center gap-3 rounded-lg border border-slate-200 dark:border-slate-800 bg-white dark:bg-slate-950 p-2">
                      <div className="relative h-14 w-24 shrink-0 overflow-hidden rounded bg-slate-100 dark:bg-slate-800 border border-slate-200 dark:border-slate-700">
                        <img
                          src={imageForm.image_url.trim()}
                          alt="Preview"
                          className="h-full w-full object-cover"
                          onError={(e) => {
                            (e.target as HTMLImageElement).style.display = 'none';
                          }}
                        />
                      </div>
                      <div className="min-w-0 text-xs">
                        <span className="font-semibold text-slate-700 dark:text-slate-300">Live Preview:</span>
                        <p className="truncate text-slate-400 font-mono text-[11px]">{imageForm.image_url.trim()}</p>
                      </div>
                    </div>
                  )}

                  <div className="flex justify-end">
                    <button
                      disabled={!imageForm.image_url.trim() || addImageMutation.isPending}
                      onClick={() => addImageMutation.mutate()}
                      className="inline-flex items-center gap-1.5 rounded-lg bg-amber-500 px-3 py-1.5 text-xs font-semibold text-slate-950 hover:bg-amber-400 disabled:opacity-50"
                    >
                      {addImageMutation.isPending ? (
                        <Loader2 className="h-3.5 w-3.5 animate-spin" />
                      ) : (
                        <Plus className="h-3.5 w-3.5" />
                      )}
                      Attach Image to Catalog
                    </button>
                  </div>
                </div>
              </div>

              {/* Gallery Items Grid */}
              <div className="space-y-2">
                <div className="flex items-center justify-between">
                  <h4 className="text-xs font-bold uppercase tracking-wider text-slate-500">
                    Attached Images & Stills ({imagesList.length})
                  </h4>
                  <span className="text-[11px] text-slate-400">
                    Custom images appear first in client gallery
                  </span>
                </div>

                {imagesList.length === 0 ? (
                  <div className="rounded-xl border border-slate-200 dark:border-slate-800 p-8 text-center">
                    <ImageIcon className="mx-auto h-8 w-8 text-slate-400 mb-2" />
                    <p className="text-xs text-slate-400">
                      No custom screenshots attached to this anime yet. Add one above.
                    </p>
                  </div>
                ) : (
                  <div className="grid grid-cols-1 sm:grid-cols-2 gap-3">
                    {imagesList.map((img) => (
                      <div
                        key={img.id}
                        className="group relative flex flex-col overflow-hidden rounded-xl border border-slate-200 dark:border-slate-800 bg-slate-50 dark:bg-slate-900/50"
                      >
                        <div className="relative aspect-video w-full overflow-hidden bg-slate-200 dark:bg-slate-800">
                          <img
                            src={img.image_url}
                            alt={img.caption || 'Anime screenshot'}
                            className="h-full w-full object-cover transition-transform duration-300 group-hover:scale-105"
                            loading="lazy"
                          />
                          <div className="absolute top-2 left-2 flex flex-wrap gap-1">
                            {img.is_custom ? (
                              <span className="rounded bg-emerald-500/90 backdrop-blur-xs px-1.5 py-0.5 text-[10px] font-bold uppercase text-white shadow">
                                Custom
                              </span>
                            ) : (
                              <span className="rounded bg-slate-900/75 backdrop-blur-xs px-1.5 py-0.5 text-[10px] font-medium uppercase text-slate-200">
                                {img.source}
                              </span>
                            )}
                            <span className="rounded bg-amber-500/90 backdrop-blur-xs px-1.5 py-0.5 text-[10px] font-medium uppercase text-slate-950 shadow">
                              {img.image_type}
                            </span>
                          </div>
                          <div className="absolute top-2 right-2 flex items-center gap-1 opacity-0 group-hover:opacity-100 transition-opacity">
                            <Tooltip content="Open in new tab" side="left">
                              <a
                                href={img.image_url}
                                target="_blank"
                                rel="noreferrer"
                                className="rounded-md bg-slate-900/80 p-1.5 text-slate-200 hover:bg-slate-900 hover:text-white inline-flex"
                              >
                                <ExternalLink className="h-3.5 w-3.5" />
                              </a>
                            </Tooltip>
                            <Tooltip content="Delete image" side="left">
                              <button
                                onClick={() => deleteImageMutation.mutate(img.id)}
                                disabled={deleteImageMutation.isPending}
                                className="rounded-md bg-rose-600/90 p-1.5 text-white hover:bg-rose-700 shadow inline-flex cursor-pointer disabled:opacity-50"
                              >
                                <Trash2 className="h-3.5 w-3.5" />
                              </button>
                            </Tooltip>
                          </div>
                        </div>
                        {img.caption && (
                          <div className="p-2.5 text-xs text-slate-600 dark:text-slate-300 font-medium truncate">
                            {img.caption}
                          </div>
                        )}
                      </div>
                    ))}
                  </div>
                )}
              </div>
            </div>
          )}

          {/* Tab 5: Characters & Voice Cast */}
              {tab === 'cast' && (
                <div className="space-y-4">
                  <div className="flex items-center justify-between">
                    <h4 className="text-xs font-bold uppercase tracking-wider text-slate-500">
                      Characters & Voice Actors ({detail.characters?.length ?? 0})
                    </h4>
                    <span className="text-[11px] text-slate-400">
                      Archived local profiles & actor credits
                    </span>
                  </div>

                  {(!detail.characters || detail.characters.length === 0) ? (
                    <div className="rounded-xl border border-slate-200 dark:border-slate-800 p-8 text-center space-y-3">
                      <Users className="mx-auto h-8 w-8 text-slate-400 mb-2" />
                      <p className="text-xs text-slate-400">
                        No characters or voice actors cached in local DB yet.
                      </p>
                      <button
                        onClick={() => catchEverythingMutation.mutate()}
                        disabled={catchEverythingMutation.isPending}
                        className="inline-flex items-center gap-1.5 rounded-lg bg-emerald-600 hover:bg-emerald-500 text-white px-3 py-1.5 text-xs font-semibold shadow-sm transition-all cursor-pointer"
                      >
                        <Database className="h-3.5 w-3.5" />
                        Catch Everything Now
                      </button>
                    </div>
                  ) : (
                    <div className="grid grid-cols-1 sm:grid-cols-2 gap-3">
                      {detail.characters.map((char) => (
                        <div
                          key={char.id}
                          className="flex items-center justify-between rounded-xl border border-slate-200 dark:border-slate-800 bg-slate-50 dark:bg-slate-900/50 p-3 gap-3"
                        >
                          <div className="flex items-center gap-3 min-w-0">
                            <div className="h-12 w-12 shrink-0 overflow-hidden rounded-lg border border-slate-200 dark:border-slate-700 bg-slate-200 dark:bg-slate-800">
                              {char.image_url ? (
                                <img
                                  src={char.image_url}
                                  alt={char.name}
                                  className="h-full w-full object-cover"
                                  onError={(e) => {
                                    (e.target as HTMLImageElement).style.display = 'none';
                                  }}
                                />
                              ) : (
                                <div className="flex h-full items-center justify-center text-slate-400">
                                  <Users className="h-4 w-4" />
                                </div>
                              )}
                            </div>
                            <div className="min-w-0">
                              <p className="truncate text-xs font-semibold text-slate-800 dark:text-slate-100">
                                {char.name}
                              </p>
                              <span className="rounded bg-slate-200/80 dark:bg-slate-800 px-1.5 py-0.5 text-[10px] font-medium text-slate-600 dark:text-slate-300">
                                {char.role || 'CHARACTER'}
                              </span>
                            </div>
                          </div>

                          <div className="flex flex-col items-end gap-1 shrink-0 text-right">
                            {(char.voice_actors || []).slice(0, 2).map((va) => (
                              <div key={va.id} className="flex items-center gap-1.5">
                                <div className="text-[11px]">
                                  <p className="truncate font-medium text-slate-700 dark:text-slate-300 max-w-[100px]">{va.name}</p>
                                  <span className="text-[10px] text-slate-400">{va.language || 'VA'}</span>
                                </div>
                                {va.image_url && (
                                  <img
                                    src={va.image_url}
                                    alt={va.name}
                                    className="h-7 w-7 rounded-full object-cover border border-slate-300 dark:border-slate-700"
                                    onError={(e) => {
                                      (e.target as HTMLImageElement).style.display = 'none';
                                    }}
                                  />
                                )}
                              </div>
                            ))}
                          </div>
                        </div>
                      ))}
                    </div>
                  )}

                  {detail.staff && detail.staff.length > 0 && (
                    <div className="space-y-3 pt-4 border-t border-slate-200 dark:border-slate-800">
                      <div className="flex items-center justify-between">
                        <h4 className="text-xs font-bold uppercase tracking-wider text-slate-500">
                          Key Production Crew &amp; Staff ({detail.staff.length})
                        </h4>
                        <span className="text-[11px] text-slate-400">
                          Directors, Authors, Composers &amp; Designers
                        </span>
                      </div>
                      <div className="grid grid-cols-1 sm:grid-cols-2 gap-3">
                        {detail.staff.map((s, idx) => (
                          <div
                            key={idx}
                            className="flex items-center justify-between rounded-lg border border-slate-200 dark:border-slate-800 bg-white dark:bg-slate-900/80 p-2.5 text-xs"
                          >
                            <div className="flex items-center gap-2.5 min-w-0">
                              {s.image ? (
                                <img
                                  src={s.image}
                                  alt={s.name}
                                  className="h-9 w-9 rounded-full object-cover shrink-0 border border-slate-200 dark:border-slate-700"
                                  onError={(e) => {
                                    (e.target as HTMLImageElement).style.display = 'none';
                                  }}
                                />
                              ) : (
                                <div className="flex h-9 w-9 items-center justify-center rounded-full bg-slate-100 dark:bg-slate-800 text-slate-400 shrink-0">
                                  <Users className="h-4 w-4" />
                                </div>
                              )}
                              <div className="min-w-0">
                                <p className="truncate font-semibold text-slate-900 dark:text-slate-100">{s.name}</p>
                                <span className="text-[10px] font-medium text-amber-600 dark:text-amber-400">{s.role}</span>
                              </div>
                            </div>
                          </div>
                        ))}
                      </div>
                    </div>
                  )}
                </div>
              )}

              {/* Tab 6: Franchise Relations */}
              {tab === 'relations' && (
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
                      <Plus className="h-3.5 w-3.5" />
                      <span>Add Relation</span>
                    </button>
                  </div>

                  {(!detail.relations || detail.relations.length === 0) ? (
                    <div className="rounded-xl border border-slate-200 dark:border-slate-800 p-8 text-center space-y-3">
                      <GitFork className="mx-auto h-8 w-8 text-slate-400 mb-2" />
                      <p className="text-xs text-slate-400">
                        No franchise relations cached in DB yet.
                      </p>
                      <div className="flex items-center justify-center gap-2">
                        <button
                          onClick={openAddRelationModal}
                          className="inline-flex items-center gap-1.5 rounded-lg bg-orange-600 hover:bg-orange-500 text-white px-3 py-1.5 text-xs font-semibold shadow-xs transition cursor-pointer"
                        >
                          <Plus className="h-3.5 w-3.5" />
                          <span>Attach Relation</span>
                        </button>
                        <button
                          onClick={() => catchEverythingMutation.mutate()}
                          disabled={catchEverythingMutation.isPending}
                          className="inline-flex items-center gap-1.5 rounded-lg bg-emerald-600 hover:bg-emerald-500 text-white px-3 py-1.5 text-xs font-semibold shadow-sm transition-all cursor-pointer"
                        >
                          <Database className="h-3.5 w-3.5" />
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
                                  src={rel.cover_image}
                                  alt={rel.title}
                                  className="h-full w-full object-cover"
                                  onError={(e) => {
                                    (e.target as HTMLImageElement).style.display = 'none';
                                  }}
                                />
                              ) : (
                                <div className="flex h-full items-center justify-center text-slate-400">
                                  <Film className="h-4 w-4" />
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
                            >
                              <Pencil className="h-3.5 w-3.5" />
                            </button>
                            <button
                              type="button"
                              onClick={() => deleteRelationMutation.mutate(idx)}
                              disabled={deleteRelationMutation.isPending}
                              className="rounded p-1.5 text-slate-400 hover:bg-rose-500/15 hover:text-rose-500 transition cursor-pointer"
                              title="Remove relation"
                            >
                              <Trash2 className="h-3.5 w-3.5" />
                            </button>
                            {rel.url && (
                              <a
                                href={rel.url}
                                target="_blank"
                                rel="noreferrer"
                                className="rounded p-1.5 text-slate-400 hover:bg-slate-200 dark:hover:bg-slate-800 hover:text-slate-700 dark:hover:text-slate-200"
                              >
                                <ExternalLink className="h-3.5 w-3.5" />
                              </a>
                            )}
                          </div>
                        </div>
                      ))}
                    </div>
                  )}
                </div>
              )}
            </div>
          )}
        </div>

        {/* Footer Save Bar */}
        {tab === 'metadata' && detail && (
          <div className="flex flex-col sm:flex-row items-stretch sm:items-center justify-between gap-3 border-t border-slate-200 dark:border-slate-800 bg-slate-50/80 dark:bg-slate-900/60 px-4 sm:px-6 py-3">
            <span className="flex items-center gap-1.5 text-xs text-slate-500">
              <CheckCircle2 className="h-3.5 w-3.5 text-emerald-500 shrink-0" />
              All updates automatically recorded to Audit Trail
            </span>
            <button
              onClick={() => updateMutation.mutate()}
              disabled={!form.title_romaji.trim() || updateMutation.isPending}
              className="inline-flex items-center justify-center gap-1.5 rounded-lg bg-amber-500 px-4 py-2.5 sm:py-2 text-xs font-bold text-slate-950 hover:bg-amber-400 disabled:opacity-50 transition w-full sm:w-auto shrink-0"
            >
              {updateMutation.isPending ? (
                <Loader2 className="h-4 w-4 animate-spin" />
              ) : (
                <Save className="h-4 w-4" />
              )}
              Save Changes
            </button>
          </div>
        )}
      </div>

      {/* Franchise Relation Add / Edit Modal */}
      {showRelationModal && (
        <div className="fixed inset-0 z-[120] flex items-center justify-center bg-slate-950/70 backdrop-blur-sm p-4 overflow-y-auto">
          <div className="glass-surface-overlay relative w-full max-w-lg rounded-2xl border border-slate-200/80 dark:border-white/10 overflow-hidden animate-scale-in my-8">
            <div className="flex items-center justify-between px-6 py-4 border-b border-slate-100 dark:border-white/5 bg-slate-50/50 dark:bg-white/[0.02]">
              <div>
                <h3 className="text-sm font-bold text-slate-900 dark:text-slate-100">
                  {editingRelIndex !== null ? 'Edit Franchise Relation' : 'Attach Franchise Relation'}
                </h3>
                <p className="text-xs text-slate-500 dark:text-slate-400 mt-0.5">
                  Configure watch order chronology, canon classification, and media type.
                </p>
              </div>
              <button
                type="button"
                onClick={() => setShowRelationModal(false)}
                className="p-1.5 rounded-lg text-slate-400 hover:bg-slate-100 dark:hover:bg-white/5 transition"
              >
                <X className="h-4 w-4" />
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
                  <label className="block text-xs font-semibold text-slate-700 dark:text-slate-300 mb-1">
                    Related Anime Title *
                  </label>
                  <input
                    required
                    placeholder="e.g. Demon Slayer: Entertainment District Arc"
                    value={relForm.title}
                    onChange={(e) => setRelForm({ ...relForm, title: e.target.value })}
                    className="w-full rounded-lg border border-slate-200 dark:border-slate-700 bg-slate-50 dark:bg-white/[0.03] px-3 py-1.5 text-xs text-slate-900 dark:text-slate-100"
                  />
                </div>

                <div>
                  <label className="block text-xs font-semibold text-slate-700 dark:text-slate-300 mb-1">
                    Story / Watch Order Weight
                  </label>
                  <input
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
                  <label className="block text-xs font-semibold text-slate-700 dark:text-slate-300 mb-1">
                    Release Year
                  </label>
                  <input
                    type="number"
                    placeholder="2023"
                    value={relForm.season_year}
                    onChange={(e) => setRelForm({ ...relForm, season_year: e.target.value })}
                    className="w-full rounded-lg border border-slate-200 dark:border-slate-700 bg-slate-50 dark:bg-white/[0.03] px-3 py-1.5 text-xs font-mono"
                  />
                </div>

                <div>
                  <label className="block text-xs font-semibold text-slate-700 dark:text-slate-300 mb-1">
                    Episodes Count
                  </label>
                  <input
                    type="number"
                    placeholder="12"
                    value={relForm.episodes}
                    onChange={(e) => setRelForm({ ...relForm, episodes: e.target.value })}
                    className="w-full rounded-lg border border-slate-200 dark:border-slate-700 bg-slate-50 dark:bg-white/[0.03] px-3 py-1.5 text-xs font-mono"
                  />
                </div>

                <div className="sm:col-span-2">
                  <label className="block text-xs font-semibold text-slate-700 dark:text-slate-300 mb-1">
                    Cover Image URL
                  </label>
                  <input
                    placeholder="https://..."
                    value={relForm.cover_image}
                    onChange={(e) => setRelForm({ ...relForm, cover_image: e.target.value })}
                    className="w-full rounded-lg border border-slate-200 dark:border-slate-700 bg-slate-50 dark:bg-white/[0.03] px-3 py-1.5 text-xs font-mono"
                  />
                </div>

                <div className="sm:col-span-2">
                  <label className="block text-xs font-semibold text-slate-700 dark:text-slate-300 mb-1">
                    External / Details URL
                  </label>
                  <input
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

function Field({
  label,
  value,
  onChange,
  type = 'text',
  step,
  placeholder,
}: {
  label: string;
  value: string;
  onChange: (val: string) => void;
  type?: string;
  step?: string;
  placeholder?: string;
}) {
  return (
    <div>
      <label className="mb-1 block text-xs font-semibold text-slate-600 dark:text-slate-300">
        {label}
      </label>
      <input
        type={type}
        step={step}
        placeholder={placeholder}
        value={value}
        onChange={(e) => onChange(e.target.value)}
        className="w-full rounded-lg border border-slate-200 dark:border-slate-700 bg-white dark:bg-slate-900 px-3 py-1.5 text-sm text-slate-900 dark:text-slate-100 focus:border-amber-500 focus:outline-none"
      />
    </div>
  );
}

function SelectField({
  label,
  value,
  options,
  onChange,
}: {
  label: string;
  value: string;
  options: string[];
  onChange: (val: string) => void;
}) {
  return (
    <div>
      <label className="mb-1 block text-xs font-semibold text-slate-600 dark:text-slate-300">
        {label}
      </label>
      <CustomSelect
        value={value}
        onChange={onChange}
        options={options.map((o) => ({
          value: o,
          label: o || '— Unspecified —',
        }))}
        placement="auto"
        size="md"
        className="w-full"
      />
    </div>
  );
}
