import { EpisodeMetadata, ProviderAdapter, parseSeasonEpisode, readMetaContent } from './types';

export const huluAdapter: ProviderAdapter = {
  provider: 'hulu',

  matches(url: URL): boolean {
    return url.hostname.endsWith('hulu.com') && /\/watch\//i.test(url.pathname);
  },

  extractMetadata(doc: Document, url: URL): EpisodeMetadata | null {
    const showEl =
      doc.querySelector('[data-testid="player-series-title"]') ??
      doc.querySelector('.PlaybackMetadata__show-title');
    const docTitle = doc.title.replace(/\s*[-|]\s*Hulu.*$/i, '').trim();
    const ogTitle = readMetaContent(doc, 'property', 'og:title') ?? '';

    const combined = `${doc.body?.innerText?.slice(0, 500) ?? ''} ${docTitle} ${ogTitle}`;
    const { seasonNumber, episodeNumber } = parseSeasonEpisode(combined);

    const rawTitle =
      showEl?.textContent?.trim() ||
      (docTitle || ogTitle)
        .replace(/\bS\d+\s*E\d+\b.*$/i, '')
        .replace(/\b(?:Episode|Ep\.?)\s*\d+.*$/i, '')
        .trim();

    if (!rawTitle || !episodeNumber) {
      return null;
    }

    const seriesId = rawTitle.toLowerCase().replace(/[^a-z0-9]+/g, '-').replace(/^-|-$/g, '');
    return {
      provider: 'hulu',
      providerSeriesId: `hulu-${seriesId}`,
      providerUrl: url.origin + url.pathname,
      rawTitle,
      seasonNumber,
      episodeNumber,
    };
  },
};
