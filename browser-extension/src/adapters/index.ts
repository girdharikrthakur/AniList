import { crunchyrollAdapter } from './crunchyroll';
import { hidiveAdapter } from './hidive';
import { huluAdapter } from './hulu';
import { netflixAdapter } from './netflix';
import { EpisodeMetadata, ProviderAdapter } from './types';
import { youtubeAdapter } from './youtube';

export const PROVIDER_ADAPTERS: ProviderAdapter[] = [
  crunchyrollAdapter,
  netflixAdapter,
  hidiveAdapter,
  huluAdapter,
  youtubeAdapter,
];

export function resolveAdapterForUrl(url: URL): ProviderAdapter | null {
  for (const adapter of PROVIDER_ADAPTERS) {
    if (adapter.matches(url)) {
      return adapter;
    }
  }
  return null;
}

export function extractEpisodeMetadata(doc: Document, url: URL): EpisodeMetadata | null {
  const adapter = resolveAdapterForUrl(url);
  if (!adapter) return null;
  return adapter.extractMetadata(doc, url);
}

export * from './types';
