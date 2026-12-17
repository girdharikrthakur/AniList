import { useEffect, useState } from 'react';
import { useMutation, useQueryClient } from '@tanstack/react-query';
import { adminApi } from '@/lib/api';
import {
  AUDIO_DUB_STATUSES,
  QUICK_AUDIO_LANGUAGES,
  type AudioDubStatus,
} from '@/lib/catalogParity';
import { extractErrorMessage } from '@/lib/errorUtils';
import type {
  AnimeAudioTrackItem,
  AnimeAudioTrackUpsertItem,
  AnimeDetail,
} from '@/types/admin';
import { CustomSelect } from '../CustomDropdown';
import { IconMusic, IconPlus, IconSave, IconTrash } from '../MinimalistIcons';
import { Field } from './InspectorFormFields';

interface InspectorAudioTabProps {
  animeId: number;
  detail: AnimeDetail;
  audioTracks: AnimeAudioTrackItem[];
  onToast: (msg: string, type?: 'success' | 'error') => void;
}

export function InspectorAudioTab({
  animeId,
  detail,
  audioTracks,
  onToast,
}: InspectorAudioTabProps) {
  const qc = useQueryClient();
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

  useEffect(() => {
    const sourceTracks = audioTracks.length > 0 ? audioTracks : detail.audio_tracks ?? [];
    setAudioDrafts(
      sourceTracks.map((t) => ({
        language: t.language,
        dub_status: (AUDIO_DUB_STATUSES.includes(t.dub_status as AudioDubStatus)
          ? t.dub_status
          : 'CONFIRMED') as AudioDubStatus,
        platform: t.platform || '',
      }))
    );
  }, [audioTracks, detail.audio_tracks]);

  const saveAudioTracksMutation = useMutation({
    mutationFn: () => adminApi.replaceAnimeAudioTracks(animeId, audioDrafts),
    onSuccess: () => {
      qc.invalidateQueries({ queryKey: ['admin-anime-audio-tracks', animeId] });
      qc.invalidateQueries({ queryKey: ['admin-anime-detail', animeId] });
      onToast('Regional audio tracks saved.', 'success');
    },
    onError: (err: unknown) =>
      onToast(extractErrorMessage(err, 'Could not save audio tracks.'), 'error'),
  });

  return (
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
            <IconSave className="h-3.5 w-3.5" />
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
            <IconPlus className="h-3.5 w-3.5" /> Add Track to Draft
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
                aria-label={`Remove ${track.language} audio track`}
                onClick={() =>
                  setAudioDrafts((prev) => prev.filter((_, itemIdx) => itemIdx !== idx))
                }
                className="rounded p-1.5 text-slate-400 hover:bg-rose-500/10 hover:text-rose-500"
              >
                <IconTrash className="h-4 w-4" />
              </button>
            </div>
          ))
        )}
      </div>
    </div>
  );
}
