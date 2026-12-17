/**
 * Validate and sanitize untrusted external or relative media URLs.
 * Allows only safe http:, https:, and internal /media/ paths, rejecting javascript:, data:, vbscript:, etc.
 */
export function sanitizeSafeUrl(rawUrl: string | null | undefined): string | null {
  if (!rawUrl || typeof rawUrl !== 'string') return null;
  const trimmed = rawUrl.trim();
  if (!trimmed || /[\u0000-\u001F\u007F]/.test(trimmed)) return null;

  if (trimmed.startsWith('/media/') || trimmed.startsWith('media/')) {
    return trimmed.startsWith('/') ? trimmed : `/${trimmed}`;
  }

  try {
    const parsed = new URL(trimmed);
    const protocol = parsed.protocol.toLowerCase();
    if (protocol === 'http:' || protocol === 'https:') {
      return parsed.toString();
    }
  } catch {
    // Reject malformed or dangerous custom schemes
  }
  return null;
}
