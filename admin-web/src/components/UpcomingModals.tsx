import React, { useEffect, useState } from 'react';
import { useMutation, useQuery, useQueryClient } from '@tanstack/react-query';
import { adminApi } from '../lib/api';
import { isValidHttpUrl, splitCsvList } from '../lib/catalogParity';
import { extractErrorMessage } from '../lib/errorUtils';
import { CustomSelect } from './CustomDropdown';
import {
  IconCalendar,
  IconClock,
  IconEditMinimal,
  IconPlus,
  IconSearchMinimal,
} from './MinimalistIcons';
import { AppButton, AppDialog, AppInput } from './ui';
import type { UpcomingAnimeItem, WeeklyScheduleSlotItem } from '../types/admin';

const FORMAT_OPTIONS = [
  { value: 'TV', label: 'TV Series' },
  { value: 'MOVIE', label: 'Movie' },
  { value: 'ONA', label: 'ONA' },
  { value: 'OVA', label: 'OVA' },
  { value: 'SPECIAL', label: 'Special' },
];

const STATUS_OPTIONS = [
  { value: 'NOT_YET_RELEASED', label: 'Upcoming (Not Yet Released)' },
  { value: 'RELEASING', label: 'Currently Releasing' },
  { value: 'HIATUS', label: 'On Hiatus' },
  { value: 'FINISHED', label: 'Finished' },
];

const SEASON_OPTIONS = [
  { value: '', label: 'Unspecified' },
  { value: 'WINTER', label: 'Winter' },
  { value: 'SPRING', label: 'Spring' },
  { value: 'SUMMER', label: 'Summer' },
  { value: 'FALL', label: 'Fall' },
];

const WEEKDAY_OPTIONS = [
  { value: '', label: 'Unspecified' },
  { value: 'Monday', label: 'Monday' },
  { value: 'Tuesday', label: 'Tuesday' },
  { value: 'Wednesday', label: 'Wednesday' },
  { value: 'Thursday', label: 'Thursday' },
  { value: 'Friday', label: 'Friday' },
  { value: 'Saturday', label: 'Saturday' },
  { value: 'Sunday', label: 'Sunday' },
];

function unixSecondsToLocalInput(unixSec?: number | null): string {
  if (!unixSec) return '';
  const d = new Date(unixSec * 1000);
  if (Number.isNaN(d.getTime())) return '';
  const pad = (n: number) => String(n).padStart(2, '0');
  return `${d.getFullYear()}-${pad(d.getMonth() + 1)}-${pad(d.getDate())}T${pad(d.getHours())}:${pad(d.getMinutes())}`;
}

function localInputToUnixSeconds(value: string): number | null {
  if (!value.trim()) return null;
  const ms = new Date(value).getTime();
  if (Number.isNaN(ms)) return null;
  return Math.floor(ms / 1000);
}

interface UpcomingAnimeModalProps {
  open: boolean;
  editingItem: UpcomingAnimeItem | null;
  onClose: () => void;
  onToast: (msg: string, tone?: 'ok' | 'err') => void;
}

export const UpcomingAnimeModal: React.FC<UpcomingAnimeModalProps> = ({
  open,
  editingItem,
  onClose,
  onToast,
}) => {
  const qc = useQueryClient();
  const isEdit = Boolean(editingItem);

  const [titleRomaji, setTitleRomaji] = useState('');
  const [titleEnglish, setTitleEnglish] = useState('');
  const [titleNative, setTitleNative] = useState('');
  const [format, setFormat] = useState('TV');
  const [status, setStatus] = useState('NOT_YET_RELEASED');
  const [season, setSeason] = useState('');
  const [seasonYear, setSeasonYear] = useState('');
  const [startDate, setStartDate] = useState('');
  const [episodes, setEpisodes] = useState('');
  const [duration, setDuration] = useState('');
  const [broadcastDay, setBroadcastDay] = useState('');
  const [broadcastTime, setBroadcastTime] = useState('');
  const [nextEpisode, setNextEpisode] = useState('');
  const [nextAiringLocal, setNextAiringLocal] = useState('');
  const [coverUrl, setCoverUrl] = useState('');
  const [bannerUrl, setBannerUrl] = useState('');
  const [trailerUrl, setTrailerUrl] = useState('');
  const [genresCsv, setGenresCsv] = useState('Action, Fantasy');
  const [studiosCsv, setStudiosCsv] = useState('');
  const [description, setDescription] = useState('');

  useEffect(() => {
    if (!open) return;
    if (editingItem) {
      setTitleRomaji(editingItem.title_romaji || '');
      setTitleEnglish(editingItem.title_english || '');
      setTitleNative(editingItem.title_native || '');
      setFormat(editingItem.format || 'TV');
      setStatus(editingItem.status || 'NOT_YET_RELEASED');
      setSeason(editingItem.season || '');
      setSeasonYear(editingItem.season_year ? String(editingItem.season_year) : '');
      setStartDate(editingItem.start_date || '');
      setEpisodes(editingItem.episodes ? String(editingItem.episodes) : '');
      setDuration(editingItem.duration ? String(editingItem.duration) : '');
      setBroadcastDay(editingItem.broadcast_day || '');
      setBroadcastTime(editingItem.broadcast_time || '');
      setNextEpisode(
        editingItem.next_airing_episode ? String(editingItem.next_airing_episode) : ''
      );
      setNextAiringLocal(unixSecondsToLocalInput(editingItem.next_airing_at));
      setCoverUrl(editingItem.cover_image_large || '');
      setBannerUrl(editingItem.banner_image || '');
      setTrailerUrl(editingItem.trailer_url || '');
      setGenresCsv((editingItem.genres || []).join(', '));
      setStudiosCsv((editingItem.studios || []).join(', '));
      setDescription(editingItem.description || '');
    } else {
      setTitleRomaji('');
      setTitleEnglish('');
      setTitleNative('');
      setFormat('TV');
      setStatus('NOT_YET_RELEASED');
      setSeason('');
      setSeasonYear(String(new Date().getFullYear() + 1));
      setStartDate('');
      setEpisodes('');
      setDuration('24');
      setBroadcastDay('');
      setBroadcastTime('');
      setNextEpisode('');
      setNextAiringLocal('');
      setCoverUrl('');
      setBannerUrl('');
      setTrailerUrl('');
      setGenresCsv('Action, Fantasy');
      setStudiosCsv('');
      setDescription('');
    }
  }, [open, editingItem]);

  const mutation = useMutation({
    mutationFn: async () => {
      if (!titleRomaji.trim()) {
        throw new Error('Romaji title is required');
      }
      if (!isValidHttpUrl(coverUrl, true) || !isValidHttpUrl(bannerUrl, true)) {
        throw new Error('Artwork URLs must use http://, https://, or /media/');
      }
      if (!isValidHttpUrl(trailerUrl, false)) {
        throw new Error('Trailer URL must use http:// or https://');
      }

      const nextAtUnix = localInputToUnixSeconds(nextAiringLocal);
      const nextEpNum = nextEpisode.trim() ? Number(nextEpisode) : null;
      if (nextEpNum !== null && (!Number.isInteger(nextEpNum) || nextEpNum < 1)) {
        throw new Error('Next episode must be a positive integer');
      }

      const payload: Record<string, unknown> = {
        title_romaji: titleRomaji.trim(),
        title_english: titleEnglish.trim() || null,
        title_native: titleNative.trim() || null,
        format,
        status,
        season: season || null,
        season_year: seasonYear.trim() ? Number(seasonYear) : null,
        start_date: startDate.trim() || null,
        episodes: episodes.trim() ? Number(episodes) : null,
        duration: duration.trim() ? Number(duration) : null,
        broadcast_day: broadcastDay || null,
        broadcast_time: broadcastTime.trim() || null,
        cover_image_large: coverUrl.trim() || null,
        banner_image: bannerUrl.trim() || null,
        trailer_url: trailerUrl.trim() || null,
        genres: splitCsvList(genresCsv),
        studios: splitCsvList(studiosCsv),
        description: description.trim() || null,
      };

      if (nextAtUnix !== null || nextEpNum !== null) {
        payload.next_airing_episode = nextEpNum ?? 1;
        payload.next_airing_at = nextAtUnix ?? 0;
      } else if (isEdit && (editingItem?.next_airing_at || editingItem?.next_airing_episode)) {
        payload.clear_next_airing = true;
      }

      if (isEdit && editingItem) {
        return adminApi.updateAnime(editingItem.id, payload);
      }
      return adminApi.createCustomAnime(payload);
    },
    onSuccess: (saved) => {
      qc.invalidateQueries({ queryKey: ['admin-upcoming'] });
      qc.invalidateQueries({ queryKey: ['admin-weekly-schedule'] });
      qc.invalidateQueries({ queryKey: ['admin-catalog'] });
      qc.invalidateQueries({ queryKey: ['admin-anime-detail', saved.id] });
      onToast(
        isEdit
          ? `Updated "${saved.title_english || saved.title_romaji}"`
          : `Added upcoming anime "${saved.title_english || saved.title_romaji}"`,
        'ok'
      );
      onClose();
    },
    onError: (err: unknown) => {
      onToast(extractErrorMessage(err, 'Failed to save upcoming anime'), 'err');
    },
  });

  return (
    <AppDialog
      open={open}
      onClose={onClose}
      title={isEdit ? 'Edit Upcoming Anime' : 'Add Upcoming Anime'}
      subtitle={
        isEdit
          ? `Editing #${editingItem?.id} (${editingItem?.title_romaji})`
          : 'Create a custom upcoming title protected from AniList overwrites'
      }
      icon={isEdit ? <IconEditMinimal className="h-4 w-4" /> : <IconPlus className="h-4 w-4" />}
      maxWidthClass="max-w-2xl"
      footer={
        <>
          <AppButton variant="ghost" size="sm" onClick={onClose}>
            Cancel
          </AppButton>
          <AppButton
            variant="primary"
            size="sm"
            isLoading={mutation.isPending}
            onClick={() => mutation.mutate()}
          >
            {isEdit ? 'Save Changes' : 'Create Upcoming Anime'}
          </AppButton>
        </>
      }
    >
      <div className="space-y-4">
        <div className="grid grid-cols-1 sm:grid-cols-2 gap-3">
          <div>
            <label className="block text-[11px] font-semibold text-slate-500 dark:text-slate-400 mb-1">
              Romaji Title *
            </label>
            <AppInput
              value={titleRomaji}
              onChange={(e) => setTitleRomaji(e.target.value)}
              placeholder="e.g. Sousou no Frieren 2nd Season"
            />
          </div>
          <div>
            <label className="block text-[11px] font-semibold text-slate-500 dark:text-slate-400 mb-1">
              English Title
            </label>
            <AppInput
              value={titleEnglish}
              onChange={(e) => setTitleEnglish(e.target.value)}
              placeholder="e.g. Frieren: Beyond Journey's End Season 2"
            />
          </div>
        </div>

        <div className="grid grid-cols-1 sm:grid-cols-3 gap-3">
          <div>
            <label className="block text-[11px] font-semibold text-slate-500 dark:text-slate-400 mb-1">
              Native Title
            </label>
            <AppInput
              value={titleNative}
              onChange={(e) => setTitleNative(e.target.value)}
              placeholder="Optional Japanese title"
            />
          </div>
          <div>
            <label className="block text-[11px] font-semibold text-slate-500 dark:text-slate-400 mb-1">
              Format
            </label>
            <CustomSelect
              value={format}
              onChange={setFormat}
              options={FORMAT_OPTIONS}
              className="w-full"
            />
          </div>
          <div>
            <label className="block text-[11px] font-semibold text-slate-500 dark:text-slate-400 mb-1">
              Release Status
            </label>
            <CustomSelect
              value={status}
              onChange={setStatus}
              options={STATUS_OPTIONS}
              className="w-full"
            />
          </div>
        </div>

        <div className="grid grid-cols-2 sm:grid-cols-4 gap-3">
          <div>
            <label className="block text-[11px] font-semibold text-slate-500 dark:text-slate-400 mb-1">
              Season
            </label>
            <CustomSelect
              value={season}
              onChange={setSeason}
              options={SEASON_OPTIONS}
              className="w-full"
            />
          </div>
          <div>
            <label className="block text-[11px] font-semibold text-slate-500 dark:text-slate-400 mb-1">
              Season Year
            </label>
            <AppInput
              type="number"
              value={seasonYear}
              onChange={(e) => setSeasonYear(e.target.value)}
              placeholder="2027"
            />
          </div>
          <div>
            <label className="block text-[11px] font-semibold text-slate-500 dark:text-slate-400 mb-1">
              Premiere Date
            </label>
            <AppInput
              type="date"
              value={startDate}
              onChange={(e) => setStartDate(e.target.value)}
            />
          </div>
          <div>
            <label className="block text-[11px] font-semibold text-slate-500 dark:text-slate-400 mb-1">
              Planned Episodes
            </label>
            <AppInput
              type="number"
              min={1}
              value={episodes}
              onChange={(e) => setEpisodes(e.target.value)}
              placeholder="12"
            />
          </div>
        </div>

        <div className="rounded-xl border border-slate-200/80 dark:border-white/[0.08] bg-slate-50/70 dark:bg-white/[0.02] p-3 space-y-3">
          <div className="flex items-center gap-2 text-xs font-semibold text-slate-700 dark:text-slate-200">
            <IconClock className="h-3.5 w-3.5 text-orange-500" />
            <span>Broadcast & Premiere Schedule (Optional)</span>
          </div>
          <div className="grid grid-cols-1 sm:grid-cols-4 gap-3">
            <div>
              <label className="block text-[11px] font-medium text-slate-500 dark:text-slate-400 mb-1">
                Broadcast Day
              </label>
              <CustomSelect
                value={broadcastDay}
                onChange={setBroadcastDay}
                options={WEEKDAY_OPTIONS}
                className="w-full"
              />
            </div>
            <div>
              <label className="block text-[11px] font-medium text-slate-500 dark:text-slate-400 mb-1">
                Time (HH:MM)
              </label>
              <AppInput
                value={broadcastTime}
                onChange={(e) => setBroadcastTime(e.target.value)}
                placeholder="23:30"
              />
            </div>
            <div>
              <label className="block text-[11px] font-medium text-slate-500 dark:text-slate-400 mb-1">
                Next Episode #
              </label>
              <AppInput
                type="number"
                min={1}
                value={nextEpisode}
                onChange={(e) => setNextEpisode(e.target.value)}
                placeholder="1"
              />
            </div>
            <div>
              <label className="block text-[11px] font-medium text-slate-500 dark:text-slate-400 mb-1">
                Next Airing (Local)
              </label>
              <AppInput
                type="datetime-local"
                value={nextAiringLocal}
                onChange={(e) => setNextAiringLocal(e.target.value)}
              />
            </div>
          </div>
        </div>

        <div className="grid grid-cols-1 sm:grid-cols-3 gap-3">
          <div>
            <label className="block text-[11px] font-semibold text-slate-500 dark:text-slate-400 mb-1">
              Cover Image URL
            </label>
            <AppInput
              value={coverUrl}
              onChange={(e) => setCoverUrl(e.target.value)}
              placeholder="https://... or /media/..."
            />
          </div>
          <div>
            <label className="block text-[11px] font-semibold text-slate-500 dark:text-slate-400 mb-1">
              Banner Image URL
            </label>
            <AppInput
              value={bannerUrl}
              onChange={(e) => setBannerUrl(e.target.value)}
              placeholder="https://... or /media/..."
            />
          </div>
          <div>
            <label className="block text-[11px] font-semibold text-slate-500 dark:text-slate-400 mb-1">
              Trailer URL
            </label>
            <AppInput
              value={trailerUrl}
              onChange={(e) => setTrailerUrl(e.target.value)}
              placeholder="https://youtube.com/watch?v=..."
            />
          </div>
        </div>

        <div className="grid grid-cols-1 sm:grid-cols-3 gap-3">
          <div>
            <label className="block text-[11px] font-semibold text-slate-500 dark:text-slate-400 mb-1">
              Genres (comma-separated)
            </label>
            <AppInput
              value={genresCsv}
              onChange={(e) => setGenresCsv(e.target.value)}
              placeholder="Action, Fantasy, Drama"
            />
          </div>
          <div>
            <label className="block text-[11px] font-semibold text-slate-500 dark:text-slate-400 mb-1">
              Studios (comma-separated)
            </label>
            <AppInput
              value={studiosCsv}
              onChange={(e) => setStudiosCsv(e.target.value)}
              placeholder="Madhouse, MAPPA"
            />
          </div>
          <div>
            <label className="block text-[11px] font-semibold text-slate-500 dark:text-slate-400 mb-1">
              Episode Duration (min)
            </label>
            <AppInput
              type="number"
              min={1}
              value={duration}
              onChange={(e) => setDuration(e.target.value)}
              placeholder="24"
            />
          </div>
        </div>

        <div>
          <label htmlFor="upcoming-modal-synopsis" className="block text-[11px] font-semibold text-slate-500 dark:text-slate-400 mb-1">
            Synopsis
          </label>
          <textarea
            id="upcoming-modal-synopsis"
            rows={3}
            value={description}
            onChange={(e) => setDescription(e.target.value)}
            placeholder="Brief premise or announcement overview..."
            className="w-full rounded-[10px] border border-slate-200/90 dark:border-white/10 bg-slate-50/90 dark:bg-white/[0.03] px-3 py-2 text-xs text-slate-800 dark:text-slate-100 placeholder:text-slate-400 focus:border-orange-500 focus:outline-none focus:ring-2 focus:ring-orange-500/15"
          />
        </div>
      </div>
    </AppDialog>
  );
};

interface ScheduleSlotModalProps {
  open: boolean;
  initialSlot: WeeklyScheduleSlotItem | null;
  initialAnime?: { id: number; title: string } | null;
  onClose: () => void;
  onToast: (msg: string, tone?: 'ok' | 'err') => void;
}

export const ScheduleSlotModal: React.FC<ScheduleSlotModalProps> = ({
  open,
  initialSlot,
  initialAnime,
  onClose,
  onToast,
}) => {
  const qc = useQueryClient();
  const [animeQuery, setAnimeQuery] = useState('');
  const [selectedAnimeId, setSelectedAnimeId] = useState<number | null>(null);
  const [selectedAnimeTitle, setSelectedAnimeTitle] = useState('');
  const [episode, setEpisode] = useState('1');
  const [airingLocal, setAiringLocal] = useState('');
  const [broadcastDay, setBroadcastDay] = useState('');
  const [broadcastTime, setBroadcastTime] = useState('');
  const [isOverride, setIsOverride] = useState(true);

  useEffect(() => {
    if (!open) return;
    if (initialSlot) {
      setSelectedAnimeId(initialSlot.anime_id);
      setSelectedAnimeTitle(initialSlot.title_english || initialSlot.title_romaji);
      setAnimeQuery('');
      setEpisode(String(initialSlot.episode || 1));
      setAiringLocal(unixSecondsToLocalInput(initialSlot.airing_at));
      setBroadcastDay(initialSlot.broadcast_day || '');
      setBroadcastTime(initialSlot.broadcast_time || '');
      setIsOverride(true);
    } else if (initialAnime) {
      setSelectedAnimeId(initialAnime.id);
      setSelectedAnimeTitle(initialAnime.title);
      setAnimeQuery('');
      setEpisode('1');
      const tomorrow = new Date(Date.now() + 86400_000);
      tomorrow.setMinutes(0, 0, 0);
      setAiringLocal(unixSecondsToLocalInput(Math.floor(tomorrow.getTime() / 1000)));
      setBroadcastDay('');
      setBroadcastTime('');
      setIsOverride(true);
    } else {
      setSelectedAnimeId(null);
      setSelectedAnimeTitle('');
      setAnimeQuery('');
      setEpisode('1');
      const tomorrow = new Date(Date.now() + 86400_000);
      tomorrow.setMinutes(0, 0, 0);
      setAiringLocal(unixSecondsToLocalInput(Math.floor(tomorrow.getTime() / 1000)));
      setBroadcastDay('');
      setBroadcastTime('');
      setIsOverride(true);
    }
  }, [open, initialSlot, initialAnime]);

  const searchEnabled = open && !initialSlot && !initialAnime && animeQuery.trim().length >= 2;
  const { data: searchData } = useQuery({
    queryKey: ['admin-schedule-anime-search', animeQuery.trim()],
    queryFn: () =>
      adminApi.listAnime({
        q: animeQuery.trim(),
        filter_by: 'all',
        per_page: 8,
        page: 1,
      }),
    enabled: searchEnabled,
  });

  const saveMutation = useMutation({
    mutationFn: async () => {
      if (!selectedAnimeId) {
        throw new Error('Select an anime first');
      }
      const epNum = Number(episode);
      if (!Number.isInteger(epNum) || epNum < 1) {
        throw new Error('Episode number must be 1 or greater');
      }
      const unixSec = localInputToUnixSeconds(airingLocal);
      if (!unixSec) {
        throw new Error('Valid airing date and time are required');
      }
      return adminApi.upsertScheduleSlot(selectedAnimeId, {
        episode: epNum,
        airing_at: unixSec,
        broadcast_day: broadcastDay || null,
        broadcast_time: broadcastTime.trim() || null,
        is_custom_override: isOverride,
      });
    },
    onSuccess: (slot) => {
      qc.invalidateQueries({ queryKey: ['admin-weekly-schedule'] });
      qc.invalidateQueries({ queryKey: ['admin-upcoming'] });
      onToast(
        `Scheduled "${slot.title_english || slot.title_romaji}" EP ${slot.episode}`,
        'ok'
      );
      onClose();
    },
    onError: (err: unknown) => {
      onToast(extractErrorMessage(err, 'Failed to save schedule slot'), 'err');
    },
  });

  return (
    <AppDialog
      open={open}
      onClose={onClose}
      title={initialSlot ? 'Edit Airing Schedule Slot' : 'Add / Override Airing Slot'}
      subtitle="Updates both persistent schedule cache and public weekly schedule"
      icon={<IconCalendar className="h-4 w-4" />}
      maxWidthClass="max-w-lg"
      footer={
        <>
          <AppButton variant="ghost" size="sm" onClick={onClose}>
            Cancel
          </AppButton>
          <AppButton
            variant="primary"
            size="sm"
            isLoading={saveMutation.isPending}
            onClick={() => saveMutation.mutate()}
          >
            Save Schedule Slot
          </AppButton>
        </>
      }
    >
      <div className="space-y-4">
        {selectedAnimeId ? (
          <div className="flex items-center justify-between gap-2 rounded-xl border border-orange-500/30 bg-orange-500/10 px-3 py-2">
            <div className="min-w-0">
              <p className="text-xs font-semibold text-slate-900 dark:text-white truncate">
                {selectedAnimeTitle}
              </p>
              <p className="text-[11px] font-mono text-slate-500 dark:text-slate-400">
                Anime #{selectedAnimeId}
              </p>
            </div>
            {!initialSlot && !initialAnime && (
              <AppButton
                variant="ghost"
                size="sm"
                onClick={() => {
                  setSelectedAnimeId(null);
                  setSelectedAnimeTitle('');
                }}
              >
                Change
              </AppButton>
            )}
          </div>
        ) : (
          <div className="space-y-2">
            <label className="block text-[11px] font-semibold text-slate-500 dark:text-slate-400">
              Search Catalog Anime *
            </label>
            <AppInput
              value={animeQuery}
              onChange={(e) => setAnimeQuery(e.target.value)}
              placeholder="Type 2+ chars to search anime..."
              prefixIcon={<IconSearchMinimal className="h-3.5 w-3.5" />}
            />
            {searchData?.items && searchData.items.length > 0 && (
              <div className="max-h-44 overflow-y-auto rounded-xl border border-slate-200/80 dark:border-white/10 divide-y divide-slate-200/60 dark:divide-white/[0.06]">
                {searchData.items.map((row) => (
                  <button
                    key={row.id}
                    type="button"
                    onClick={() => {
                      setSelectedAnimeId(row.id);
                      setSelectedAnimeTitle(row.title_english || row.title_romaji);
                    }}
                    className="w-full px-3 py-2 text-left hover:bg-slate-100 dark:hover:bg-white/[0.06] flex items-center justify-between gap-2 cursor-pointer"
                  >
                    <span className="text-xs font-medium text-slate-800 dark:text-slate-100 truncate">
                      {row.title_english || row.title_romaji}
                    </span>
                    <span className="text-[10px] font-mono text-slate-400 shrink-0">
                      {row.format || 'TV'} • {row.status || 'UNKNOWN'}
                    </span>
                  </button>
                ))}
              </div>
            )}
          </div>
        )}

        <div className="grid grid-cols-1 sm:grid-cols-2 gap-3">
          <div>
            <label className="block text-[11px] font-semibold text-slate-500 dark:text-slate-400 mb-1">
              Episode Number *
            </label>
            <AppInput
              type="number"
              min={1}
              value={episode}
              onChange={(e) => setEpisode(e.target.value)}
            />
          </div>
          <div>
            <label className="block text-[11px] font-semibold text-slate-500 dark:text-slate-400 mb-1">
              Airing Date & Time (Local) *
            </label>
            <AppInput
              type="datetime-local"
              value={airingLocal}
              onChange={(e) => setAiringLocal(e.target.value)}
            />
          </div>
        </div>

        <div className="grid grid-cols-1 sm:grid-cols-2 gap-3">
          <div>
            <label className="block text-[11px] font-semibold text-slate-500 dark:text-slate-400 mb-1">
              Broadcast Day Label
            </label>
            <CustomSelect
              value={broadcastDay}
              onChange={setBroadcastDay}
              options={WEEKDAY_OPTIONS}
              className="w-full"
            />
          </div>
          <div>
            <label className="block text-[11px] font-semibold text-slate-500 dark:text-slate-400 mb-1">
              Broadcast Time Label (HH:MM)
            </label>
            <AppInput
              value={broadcastTime}
              onChange={(e) => setBroadcastTime(e.target.value)}
              placeholder="Auto-derived if blank"
            />
          </div>
        </div>

        <label className="flex items-center gap-2 text-xs text-slate-600 dark:text-slate-300 cursor-pointer select-none">
          <input
            type="checkbox"
            checked={isOverride}
            onChange={(e) => setIsOverride(e.target.checked)}
            className="rounded border-slate-300 dark:border-white/20 text-orange-600 focus:ring-orange-500"
          />
          <span>Protect from daily AniList overwrite (Custom Override)</span>
        </label>
      </div>
    </AppDialog>
  );
};
