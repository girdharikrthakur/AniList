import { EpisodeMetadata, ProviderAdapter, parseSeasonEpisode, readMetaContent } from './types';

export const crunchyrollAdapter: ProviderAdapter = {
  provider: 'crunchyroll',

  matches(url: URL): boolean {
    return url.hostname.endsWith('crunchyroll.com') && /\/watch\//i.test(url.pathname);
  },

  extractMetadata(doc: Document, url: URL): EpisodeMetadata | null {
    const showLink = doc.querySelector('a[href*="/series/"]');
    const showHref = showLink?.getAttribute('href') ?? '';
    const seriesSlugMatch = showHref.match(/\/series\/([^/?#]+)/i);
    const watchSlugMatch = url.pathname.match(/\/watch\/([^/?#]+)(?:\/([^/?#]+))?/i);

    const domShowTitle = showLink?.textContent?.trim();
    const ogTitle = readMetaContent(doc, 'property', 'og:title');
    const docTitle = doc.title.replace(/\s*-\s*Watch on Crunchyroll.*$/i, '').trim();

    let rawTitle = domShowTitle || '';
    const combinedForNumbers = `${doc.querySelector('h1')?.textContent ?? ''} ${ogTitle ?? ''} ${docTitle} ${url.pathname}`;
    const { seasonNumber, episodeNumber } = parseSeasonEpisode(combinedForNumbers);

    if (!rawTitle) {
      const cleaned = (ogTitle || docTitle)
        .replace(/\b(?:Season\s*\d+|S\d+|Episode\s*\d+|E\d+)\b.*$/i, '')
        .replace(/\s*[-–|]\s*$/, '')
        .trim();
      rawTitle = cleaned;
    }

    if (!rawTitle || !episodeNumber) {
      return null;
    }

    const providerSeriesId =
      seriesSlugMatch?.[1] ||
      rawTitle.toLowerCase().replace(/[^a-z0-9]+/g, '-').replace(/^-|-$/g, '') ||
      watchSlugMatch?.[1] ||
      'crunchyroll-series';

    return {
      provider: 'crunchyroll',
      providerSeriesId,
      providerUrl: url.origin + url.pathname,
      rawTitle,
      seasonNumber,
      episodeNumber,
    };
  },
};
