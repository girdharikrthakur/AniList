import { EpisodeMetadata, ProviderAdapter, parseSeasonEpisode, readMetaContent } from './types';

export const hidiveAdapter: ProviderAdapter = {
  provider: 'hidive',

  matches(url: URL): boolean {
    return (
      url.hostname.endsWith('hidive.com') &&
      (/\/video\//i.test(url.pathname) || /\/stream\//i.test(url.pathname))
    );
  },

  extractMetadata(doc: Document, url: URL): EpisodeMetadata | null {
    const showHeading =
      doc.querySelector('[data-testid="series-title"]')?.textContent?.trim() ??
      doc.querySelector('a[href*="/season/"]')?.textContent?.trim() ??
      '';
    const docTitle = doc.title.replace(/\s*[-|]\s*HIDIVE.*$/i, '').trim();
    const ogTitle = readMetaContent(doc, 'property', 'og:title') ?? '';

    const combined = `${doc.querySelector('h1')?.textContent ?? ''} ${docTitle} ${ogTitle} ${url.pathname}`;
    const { seasonNumber, episodeNumber } = parseSeasonEpisode(combined);

    const rawTitle =
      showHeading ||
      (docTitle || ogTitle)
        .replace(/\b(?:Season\s*\d+|S\d+|Episode\s*\d+|E\d+)\b.*$/i, '')
        .replace(/\s*[-–|]\s*$/, '')
        .trim();

    if (!rawTitle || !episodeNumber) {
      return null;
    }

    const seriesId = rawTitle.toLowerCase().replace(/[^a-z0-9]+/g, '-').replace(/^-|-$/g, '');
    return {
      provider: 'hidive',
      providerSeriesId: `hidive-${seriesId}`,
      providerUrl: url.origin + url.pathname,
      rawTitle,
      seasonNumber,
      episodeNumber,
    };
  },
};
