export const CANON_TYPES = [
  'canon',
  'mixed_canon',
  'anime_canon',
  'filler',
  'recap',
] as const;

export type CanonType = (typeof CANON_TYPES)[number];

export const AUDIO_DUB_STATUSES = [
  'CONFIRMED',
  'SIMULDUB',
  'SUB',
  'ORIGINAL',
  'PARTIAL',
] as const;

export type AudioDubStatus = (typeof AUDIO_DUB_STATUSES)[number];

export const QUICK_AUDIO_LANGUAGES = [
  'Hindi',
  'Tamil',
  'Telugu',
  'English',
  'Japanese',
] as const;

export const STREAMING_LINK_TYPES = [
  'STREAMING',
  'FREE_AD_SUPPORTED',
  'SIMULCAST',
  'RENT_BUY',
] as const;

export const CONTINUATION_VERIFICATION_SOURCES = [
  'admin_verified',
  'anilist_relation',
  'community_reported',
  'unverified',
] as const;

export const OAUTH_PROVIDERS = ['google', 'github', 'discord', 'anilist'] as const;
export type OAuthProviderKey = (typeof OAUTH_PROVIDERS)[number];

/**
 * Validate external HTTP/HTTPS URLs before dispatching write mutations.
 * Relative `/media/` assets may pass only when `allowMedia` is true.
 */
export function isValidHttpUrl(raw: string, allowMedia = false): boolean {
  const trimmed = raw.trim();
  if (!trimmed) return true;
  if (allowMedia && trimmed.startsWith('/media/')) return true;
  try {
    const parsed = new URL(trimmed);
    const scheme = parsed.protocol.toLowerCase();
    return (scheme === 'http:' || scheme === 'https:') && Boolean(parsed.host);
  } catch {
    return false;
  }
}

export function splitCsvList(raw: string): string[] {
  return raw
    .split(',')
    .map((item) => item.trim())
    .filter(Boolean);
}

/**
 * Normalize comma-separated ISO-3166 region tokens (e.g. "in, us , global" -> "IN, US, GLOBAL").
 */
export function normalizeRegionCodes(raw: string): string | null {
  const tokens = splitCsvList(raw).map((code) => code.toUpperCase());
  if (tokens.length === 0) return null;
  return Array.from(new Set(tokens)).join(', ');
}

export function formatCanonTypeLabel(canonType?: string | null): string {
  const normalized = (canonType || 'canon').toLowerCase();
  switch (normalized) {
    case 'mixed_canon':
      return 'MIXED CANON';
    case 'anime_canon':
      return 'ANIME CANON';
    case 'filler':
      return 'FILLER';
    case 'recap':
      return 'RECAP';
    case 'canon':
    default:
      return 'CANON';
  }
}

export function getCanonBadgeClass(canonType?: string | null): string {
  const normalized = (canonType || 'canon').toLowerCase();
  switch (normalized) {
    case 'filler':
      return 'bg-amber-500/15 text-amber-600 dark:text-amber-400 border-amber-500/30';
    case 'recap':
      return 'bg-orange-500/15 text-orange-600 dark:text-orange-400 border-orange-500/30';
    case 'mixed_canon':
      return 'bg-sky-500/15 text-sky-600 dark:text-sky-400 border-sky-500/30';
    case 'anime_canon':
      return 'bg-indigo-500/15 text-indigo-600 dark:text-indigo-400 border-indigo-500/30';
    case 'canon':
    default:
      return 'bg-emerald-500/15 text-emerald-600 dark:text-emerald-400 border-emerald-500/30';
  }
}

export function resolveOAuthProviderKey(serviceType: string): OAuthProviderKey | null {
  if (!serviceType.startsWith('oauth_')) return null;
  const prov = serviceType.slice('oauth_'.length);
  return (OAUTH_PROVIDERS as readonly string[]).includes(prov)
    ? (prov as OAuthProviderKey)
    : null;
}
