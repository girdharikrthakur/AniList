import React, { useState } from 'react';
import { useQuery, useMutation, useQueryClient } from '@tanstack/react-query';
import {
  IconAlertCircle,
  IconImage,
  IconLoader,
  IconMusic,
  IconSearchMinimal,
  IconUpload,
  IconVideo,
  IconX,
} from '../MinimalistIcons';
import { interactiveSurfaceProps } from '../../lib/a11y';
import { adminApi, resolveMediaUrl } from '../../lib/api';
import { extractErrorMessage } from '../../lib/errorUtils';

export interface MediaAssetItem {
  url: string;
  filename: string;
  type: string;
}

export interface MediaLibraryPickerProps {
  onSelectMedia?: (item: MediaAssetItem) => void;
  onSelectUrl?: (url: string) => void;
  filterType?: 'image' | 'video' | 'audio' | 'all';
}

export const MediaLibraryPicker: React.FC<MediaLibraryPickerProps> = ({
  onSelectMedia,
  onSelectUrl,
  filterType = 'all',
}) => {
  const queryClient = useQueryClient();
  const [search, setSearch] = useState('');
  const [selectedType, setSelectedType] = useState<string>(filterType === 'all' ? '' : filterType);
  const [isUploading, setIsUploading] = useState(false);
  const [uploadError, setUploadError] = useState<string | null>(null);

  const handleSelect = (item: MediaAssetItem) => {
    onSelectMedia?.(item);
    onSelectUrl?.(item.url);
  };

  const { data, isLoading } = useQuery({
    queryKey: ['media-library', search, selectedType],
    queryFn: () =>
      adminApi.listMediaLibrary({
        q: search || undefined,
        media_type: selectedType || undefined,
        limit: 40,
      }),
  });

  const uploadMutation = useMutation({
    mutationFn: (file: File) => adminApi.uploadPostMedia(file),
    onSuccess: (uploaded) => {
      queryClient.invalidateQueries({ queryKey: ['media-library'] });
      setIsUploading(false);
      setUploadError(null);
      handleSelect({
        url: resolveMediaUrl(uploaded.url),
        filename: uploaded.filename,
        type: uploaded.content_type?.startsWith('video/') ? 'video' : 'image',
      });
    },
    onError: (err: unknown) => {
      setIsUploading(false);
      const msg = extractErrorMessage(err, 'Failed to upload media asset to storage.');
      setUploadError(msg);
    },
  });

  const handleFileDrop = (e: React.DragEvent) => {
    e.preventDefault();
    const files = e.dataTransfer.files;
    if (files && files.length > 0) {
      setUploadError(null);
      setIsUploading(true);
      uploadMutation.mutate(files[0]);
    }
  };

  const handleFileInput = (e: React.ChangeEvent<HTMLInputElement>) => {
    const files = e.target.files;
    if (files && files.length > 0) {
      setUploadError(null);
      setIsUploading(true);
      uploadMutation.mutate(files[0]);
    }
  };

  return (
    <div className="flex flex-col h-full space-y-3 text-xs min-h-0">
      {/* Upload Zone */}
      <div
        onDragOver={(e) => e.preventDefault()}
        onDrop={handleFileDrop}
        className="relative border-2 border-dashed border-slate-200 dark:border-white/10 rounded-xl p-4 text-center hover:border-orange-500/50 transition cursor-pointer bg-slate-50/50 dark:bg-white/[0.02] shrink-0"
      >
        <input
          type="file"
          accept="image/*,video/*,audio/*"
          onChange={handleFileInput}
          disabled={isUploading}
          aria-label="Upload image, video, or audio file"
          className="absolute inset-0 opacity-0 cursor-pointer w-full h-full"
        />
        <div className="flex flex-col items-center justify-center space-y-1.5">
          {isUploading ? (
            <IconLoader className="h-5 w-5 animate-spin text-orange-500" />
          ) : (
            <IconUpload className="h-5 w-5 text-orange-500" />
          )}
          <span className="font-semibold text-slate-800 dark:text-slate-200">
            {isUploading ? 'Uploading to Storage...' : 'Drop media here or click to upload'}
          </span>
          <span className="text-[10px] text-slate-400">
            Auto-persists to configured AWS S3 / Cloudflare R2 / Local Storage
          </span>
        </div>
      </div>

      {/* Upload Error Banner */}
      {uploadError && (
        <div className="p-2.5 rounded-xl border border-rose-500/30 bg-rose-500/10 text-rose-600 dark:text-rose-400 flex items-center justify-between gap-2 text-xs">
          <div className="flex items-center gap-2 min-w-0">
            <IconAlertCircle className="w-4 h-4 shrink-0" />
            <span className="truncate">{uploadError}</span>
          </div>
          <button
            type="button"
            onClick={() => setUploadError(null)}
            aria-label="Dismiss upload error"
            className="p-1 hover:bg-rose-500/20 rounded transition shrink-0"
          >
            <IconX className="w-3.5 h-3.5" />
          </button>
        </div>
      )}

      {/* Filter and Search Bar */}
      <div className="flex items-center gap-2">
        <div className="relative flex-1">
          <IconSearchMinimal className="absolute left-2.5 top-1/2 -translate-y-1/2 h-3.5 w-3.5 text-slate-400" />
          <input
            type="text"
            value={search}
            onChange={(e) => setSearch(e.target.value)}
            placeholder="Search media..."
            aria-label="Search uploaded media"
            className="w-full pl-8 pr-3 py-1.5 rounded-lg border border-slate-200 dark:border-white/10 bg-white dark:bg-white/5 text-xs outline-none focus:border-orange-500"
          />
        </div>
        <div className="flex rounded-lg border border-slate-200 dark:border-white/10 p-0.5">
          {(['', 'image', 'video', 'audio'] as const).map((t) => (
            <button
              key={t}
              onClick={() => setSelectedType(t)}
              className={`px-2 py-1 rounded text-[10px] font-medium capitalize transition ${
                selectedType === t
                  ? 'bg-orange-600 text-white font-bold'
                  : 'text-slate-400 hover:text-slate-200'
              }`}
            >
              {t === '' ? 'All' : t}
            </button>
          ))}
        </div>
      </div>

      {/* Media Grid */}
      <div className="flex-1 min-h-[220px] overflow-y-auto rounded-xl border border-slate-200 dark:border-white/10 p-2 bg-slate-50/30 dark:bg-black/20">
        {isLoading ? (
          <div className="flex items-center justify-center h-32 text-slate-400 gap-2">
            <IconLoader className="h-4 w-4 animate-spin text-orange-500" />
            <span>Loading Media Library...</span>
          </div>
        ) : (data?.items?.length ?? 0) === 0 ? (
          <div className="flex flex-col items-center justify-center h-32 text-slate-400 space-y-1 text-center">
            <IconImage className="h-6 w-6 text-slate-400/50" />
            <span>No media found</span>
            <span className="text-[10px]">Upload assets above to populate library</span>
          </div>
        ) : (
          <div className="grid grid-cols-2 sm:grid-cols-3 gap-2">
            {data?.items.map((item) => (
              <div
                key={item.id}
                onClick={() => handleSelect({ url: resolveMediaUrl(item.url), filename: item.filename, type: item.type })}
                {...interactiveSurfaceProps(
                  () => handleSelect({ url: resolveMediaUrl(item.url), filename: item.filename, type: item.type }),
                  `Select media ${item.filename}`
                )}
                className="group relative rounded-lg border border-slate-200 dark:border-white/10 overflow-hidden cursor-pointer hover:border-orange-500 bg-white dark:bg-[#141b29] transition aspect-video flex flex-col justify-end"
              >
                {item.type === 'image' ? (
                  <img
                    src={resolveMediaUrl(item.url)}
                    alt={item.filename}
                    className="absolute inset-0 w-full h-full object-cover group-hover:scale-105 transition duration-200"
                    loading="lazy"
                  />
                ) : item.type === 'video' ? (
                  <div className="absolute inset-0 flex items-center justify-center bg-slate-900 text-slate-400">
                    <IconVideo className="h-6 w-6 text-orange-500" />
                  </div>
                ) : (
                  <div className="absolute inset-0 flex items-center justify-center bg-slate-900 text-slate-400">
                    <IconMusic className="h-6 w-6 text-cyan-500" />
                  </div>
                )}
                <div className="relative z-10 bg-gradient-to-t from-black/80 via-black/40 to-transparent p-1.5 flex items-center justify-between text-[9px] text-white">
                  <span className="truncate max-w-[85%]">{item.filename}</span>
                  <span className="font-mono text-slate-300">
                    {(item.size / 1024).toFixed(0)}KB
                  </span>
                </div>
              </div>
            ))}
          </div>
        )}
      </div>
    </div>
  );
};
