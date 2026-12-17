import { useState } from 'react';
import { useMutation, useQueryClient } from '@tanstack/react-query';
import { IconExternalLink, IconLink2, IconTrash } from '../MinimalistIcons';
import { adminApi } from '@/lib/api';
import {
  STREAMING_LINK_TYPES,
  isValidHttpUrl,
  normalizeRegionCodes,
  splitCsvList,
} from '@/lib/catalogParity';
import { extractErrorMessage } from '@/lib/errorUtils';
import { sanitizeSafeUrl } from '@/lib/urlSafety';
import type { AnimeDetail } from '@/types/admin';
import { CustomSelect } from '../CustomDropdown';
import { useConfirm } from '../ConfirmModal';
import { Field } from './InspectorFormFields';

interface InspectorStreamingTabProps {
  animeId: number;
  detail: AnimeDetail;
  onToast: (msg: string, type?: 'success' | 'error') => void;
}

export function InspectorStreamingTab({
  animeId,
  detail,
  onToast,
}: InspectorStreamingTabProps) {
  const qc = useQueryClient();
  const confirm = useConfirm();
  const [streamForm, setStreamForm] = useState({
    site: '',
    url: '',
    type: 'STREAMING',
    region_codes: '',
    audio_languages: '',
    is_free_with_ads: false,
  });

  const streamMutation = useMutation({
    mutationFn: () => {
      if (!isValidHttpUrl(streamForm.url, false)) {
        throw new Error('Streaming URL must use http:// or https://');
      }
      return adminApi.addStreamingLink(animeId, {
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
    mutationFn: (linkId: number) => adminApi.deleteStreamingLink(animeId, linkId),
    onSuccess: () => {
      qc.invalidateQueries({ queryKey: ['admin-anime-detail', animeId] });
      onToast('Streaming link deleted.', 'success');
    },
  });

  return (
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
            type="button"
            disabled={!streamForm.site || !streamForm.url || streamMutation.isPending}
            onClick={() => streamMutation.mutate()}
            className="inline-flex items-center gap-1.5 rounded-lg bg-amber-500 px-3 py-1.5 text-xs font-semibold text-slate-950 hover:bg-amber-400 disabled:opacity-50"
          >
            <IconLink2 className="h-3.5 w-3.5" /> Add Platform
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
              <div className="min-w-0 flex-1 space-y-1">
                <div className="flex flex-wrap items-center gap-1.5">
                  <span className="font-semibold">{s.site}</span>
                  <span className="rounded px-1.5 py-0.5 text-[10px] font-medium bg-slate-100 dark:bg-slate-800 text-slate-500">
                    {s.type}
                  </span>
                  {s.is_free_with_ads && (
                    <span className="rounded px-1.5 py-0.5 text-[10px] font-bold bg-emerald-500/15 text-emerald-600 dark:text-emerald-400">
                      FREE AVOD
                    </span>
                  )}
                  {s.region_codes && (
                    <span className="rounded px-1.5 py-0.5 text-[10px] font-mono bg-sky-500/15 text-sky-600 dark:text-sky-300">
                      {s.region_codes}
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
                {(() => {
                  const safeStreamUrl = sanitizeSafeUrl(s.url);
                  return safeStreamUrl ? (
                    <a
                      href={safeStreamUrl}
                      target="_blank"
                      rel="noopener noreferrer"
                      className="inline-flex items-center gap-1 truncate text-xs text-amber-600 dark:text-amber-400 hover:underline max-w-full"
                    >
                      <span className="truncate">{s.url}</span> <IconExternalLink className="h-3 w-3 shrink-0" />
                    </a>
                  ) : (
                    <span className="text-xs text-slate-400 truncate">{s.url}</span>
                  );
                })()}
              </div>
              <button
                type="button"
                onClick={async () => {
                  const ok = await confirm({
                    title: 'Delete Streaming Link?',
                    message: `Remove "${s.site}" stream link?`,
                    confirmLabel: 'Delete Stream',
                    variant: 'danger',
                  });
                  if (ok) deleteStreamMutation.mutate(s.id);
                }}
                className="rounded p-1.5 text-slate-400 hover:bg-rose-500/10 hover:text-rose-500 shrink-0"
                aria-label={`Delete ${s.site} streaming link`}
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
