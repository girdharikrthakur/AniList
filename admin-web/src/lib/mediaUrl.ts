import { sanitizeSafeUrl } from './urlSafety.ts';

export function resolveMediaUrlWithOrigin(
  url: string | null | undefined,
  origin: string,
): string {
  if (!url) return '';
  const trimmed = url.trim();
  if (!trimmed || /[\u0000-\u001F\u007F]/.test(trimmed)) return '';
  if (trimmed.startsWith('/media/') || trimmed.startsWith('media/')) {
    const cleanPath = trimmed.startsWith('/') ? trimmed : `/${trimmed}`;
    return origin ? `${origin}${cleanPath}` : cleanPath;
  }
  if (/^https?:\/\/(localhost|127\.0\.0\.1)(:\d+)?\/media\//i.test(trimmed)) {
    try {
      const parsed = new URL(trimmed);
      return origin ? `${origin}${parsed.pathname}` : parsed.pathname;
    } catch {
      return '';
    }
  }
  // Reject javascript:, data:, vbscript:, file:, etc.
  return sanitizeSafeUrl(trimmed) ?? '';
}
