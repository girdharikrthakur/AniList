export type SupportedProvider =
  | 'crunchyroll'
  | 'netflix'
  | 'hidive'
  | 'hulu'
  | 'youtube';

export interface EpisodeMetadata {
  provider: SupportedProvider;
  providerSeriesId: string;
  providerUrl: string;
  rawTitle: string;
  seasonNumber?: number;
  episodeNumber: number;
}

export interface ProviderAdapter {
  readonly provider: SupportedProvider;
  matches(url: URL): boolean;
  extractMetadata(doc: Document, url: URL): EpisodeMetadata | null;
}

export function parseSeasonEpisode(text: string): {
  seasonNumber?: number;
  episodeNumber?: number;
} {
  const sEpMatch = text.match(/S(\d{1,2})\s*[:\-]?\s*E(\d{1,4})/i);
  if (sEpMatch) {
    return {
      seasonNumber: Number.parseInt(sEpMatch[1], 10),
      episodeNumber: Number.parseInt(sEpMatch[2], 10),
    };
  }
  const seasonMatch = text.match(/(?:Season|S)\s*(\d{1,2})/i);
  const epMatch = text.match(/(?:Episode|Ep\.?|E)\s*(\d{1,4})\b/i);
  return {
    seasonNumber: seasonMatch ? Number.parseInt(seasonMatch[1], 10) : undefined,
    episodeNumber: epMatch ? Number.parseInt(epMatch[1], 10) : undefined,
  };
}

export function readMetaContent(doc: Document, attr: string, key: string): string | null {
  const el = doc.querySelector(`meta[${attr}="${key}"]`);
  const val = el?.getAttribute('content')?.trim();
  return val && val.length > 0 ? val : null;
}
