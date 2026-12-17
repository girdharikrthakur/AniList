import { useState } from 'react';
import { useMutation, useQueryClient } from '@tanstack/react-query';
import { IconExternalLink, IconImage, IconLoader, IconPlus, IconTrash } from '../MinimalistIcons';
import { adminApi, resolveMediaUrl } from '@/lib/api';
import { extractErrorMessage } from '@/lib/errorUtils';
import { sanitizeSafeUrl } from '@/lib/urlSafety';
import type { AnimeImageItem } from '@/types/admin';
import { useConfirm } from '../ConfirmModal';
import { Tooltip } from '../CustomTooltip';
import { Field, SelectField } from './InspectorFormFields';

interface InspectorGalleryTabProps {
  animeId: number;
  imagesList: AnimeImageItem[];
  onToast: (msg: string, type?: 'success' | 'error') => void;
}

export function InspectorGalleryTab({
  animeId,
  imagesList,
  onToast,
}: InspectorGalleryTabProps) {
  const qc = useQueryClient();
  const confirm = useConfirm();
  const [imageForm, setImageForm] = useState({
    image_url: '',
    image_type: 'screenshot',
    caption: '',
  });

  const addImageMutation = useMutation({
    mutationFn: () =>
      adminApi.addAnimeImage(animeId, {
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
    mutationFn: (imageId: number) => adminApi.deleteAnimeImage(animeId, imageId),
    onSuccess: () => {
      qc.invalidateQueries({ queryKey: ['admin-anime-images', animeId] });
      qc.invalidateQueries({ queryKey: ['admin-anime-detail', animeId] });
      onToast('Image removed from catalog.', 'success');
    },
    onError: (err: unknown) =>
      onToast(extractErrorMessage(err, 'Could not remove image.'), 'error'),
  });

  return (
    <div className="space-y-5">
      <div className="rounded-xl border border-slate-200 dark:border-slate-800 bg-slate-50 dark:bg-slate-900/50 p-4 space-y-3">
        <h4 className="flex items-center gap-1.5 text-xs font-bold uppercase tracking-wider text-slate-500">
          <IconImage className="h-3.5 w-3.5 text-amber-500" />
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
                  src={resolveMediaUrl(imageForm.image_url.trim())}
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
              type="button"
              disabled={!imageForm.image_url.trim() || addImageMutation.isPending}
              onClick={() => addImageMutation.mutate()}
              className="inline-flex items-center gap-1.5 rounded-lg bg-amber-500 px-3 py-1.5 text-xs font-semibold text-slate-950 hover:bg-amber-400 disabled:opacity-50"
            >
              {addImageMutation.isPending ? (
                <IconLoader className="h-3.5 w-3.5 animate-spin" />
              ) : (
                <IconPlus className="h-3.5 w-3.5" />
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
            Attached Images &amp; Stills ({imagesList.length})
          </h4>
          <span className="text-[11px] text-slate-400">
            Custom images appear first in client gallery
          </span>
        </div>

        {imagesList.length === 0 ? (
          <div className="rounded-xl border border-slate-200 dark:border-slate-800 p-8 text-center">
            <IconImage className="mx-auto h-8 w-8 text-slate-400 mb-2" />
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
                    src={resolveMediaUrl(img.image_url)}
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
                    {(() => {
                      const safeGalleryUrl = sanitizeSafeUrl(resolveMediaUrl(img.image_url));
                      return safeGalleryUrl ? (
                        <Tooltip content="Open in new tab" side="left">
                          <a
                            href={safeGalleryUrl}
                            target="_blank"
                            rel="noopener noreferrer"
                            aria-label="Open gallery image in new tab"
                            className="rounded-md bg-slate-900/80 p-1.5 text-slate-200 hover:bg-slate-900 hover:text-white inline-flex"
                          >
                            <IconExternalLink className="h-3.5 w-3.5" />
                          </a>
                        </Tooltip>
                      ) : null;
                    })()}
                    <Tooltip content="Delete image" side="left">
                      <button
                        type="button"
                        onClick={async () => {
                          const ok = await confirm({
                            title: 'Delete Gallery Asset?',
                            message: 'Remove this image from the anime gallery?',
                            confirmLabel: 'Delete Image',
                            variant: 'danger',
                          });
                          if (ok) deleteImageMutation.mutate(img.id);
                        }}
                        disabled={deleteImageMutation.isPending}
                        className="rounded-md bg-rose-600/90 p-1.5 text-white hover:bg-rose-700 shadow inline-flex cursor-pointer disabled:opacity-50"
                        aria-label="Delete image"
                      >
                        <IconTrash className="h-3.5 w-3.5" />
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
  );
}
