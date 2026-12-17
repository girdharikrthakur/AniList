import React from 'react';
import {
  IconLayers,
  IconPlatformYoutube,
  IconPlatformTikTok,
  IconPlatformInstagram,
  IconPlatformX,
  IconPlatformFacebook,
  IconPlatformCarousel,
} from '../MinimalistIcons';
import type { ContentPlatform } from '../../types/admin';

export const STUDIO_PLATFORMS: {
  id: ContentPlatform;
  label: string;
  shortLabel: string;
}[] = [
  { id: 'youtube', label: 'YouTube Long-form', shortLabel: 'YouTube' },
  { id: 'shorts', label: 'YouTube Shorts', shortLabel: 'Shorts' },
  { id: 'reels', label: 'Instagram Reels', shortLabel: 'Reels' },
  { id: 'tiktok', label: 'TikTok Video', shortLabel: 'TikTok' },
  { id: 'carousel', label: 'IG Carousel Slides', shortLabel: 'Carousel' },
  { id: 'x_thread', label: 'X (Twitter) Thread', shortLabel: 'X Thread' },
  { id: 'facebook', label: 'Facebook Community', shortLabel: 'Facebook' },
];

export function renderPlatformIcon(platform: ContentPlatform | string, sizeClass = 'h-4 w-4'): React.ReactNode {
  switch (platform) {
    case 'youtube':
      return <IconPlatformYoutube className={`${sizeClass} text-red-500`} />;
    case 'shorts':
    case 'tiktok':
      return <IconPlatformTikTok className={`${sizeClass} text-cyan-400`} />;
    case 'reels':
      return <IconPlatformInstagram className={`${sizeClass} text-pink-500`} />;
    case 'x_thread':
      return <IconPlatformX className={`${sizeClass} text-slate-400`} />;
    case 'facebook':
      return <IconPlatformFacebook className={`${sizeClass} text-blue-500`} />;
    case 'carousel':
      return <IconPlatformCarousel className={`${sizeClass} text-amber-500`} />;
    default:
      return <IconLayers className={`${sizeClass} text-slate-400`} />;
  }
}

export function parseBackendDate(raw: string): Date {
  const trimmed = (raw || '').trim();
  if (!trimmed) return new Date(NaN);
  // Naive ISO timestamps from FastAPI/SQLite represent UTC even when 'Z' is omitted
  const hasTimezone = /(?:Z|[+-]\d{2}:?\d{2})$/i.test(trimmed);
  return new Date(hasTimezone ? trimmed : `${trimmed}Z`);
}

export function toLocalDateTimeInputValue(date: Date): string {
  const pad = (n: number) => String(n).padStart(2, '0');
  return `${date.getFullYear()}-${pad(date.getMonth() + 1)}-${pad(date.getDate())}T${pad(date.getHours())}:${pad(date.getMinutes())}`;
}

export function safeExportFilename(title: string, ext: 'md' | 'json'): string {
  const slug = (title || '')
    .toLowerCase()
    .replace(/[^a-z0-9]+/g, '-')
    .replace(/^-+|-+$/g, '');
  return `${slug || 'content-draft'}.${ext}`;
}

export function triggerBlobDownload(content: string, mimeType: string, filename: string): void {
  const blob = new Blob([content], { type: mimeType });
  const url = URL.createObjectURL(blob);
  const a = document.createElement('a');
  a.href = url;
  a.download = filename;
  a.click();
  URL.revokeObjectURL(url);
}
