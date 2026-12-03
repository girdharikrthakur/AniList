import { EpisodeMetadata, ProviderAdapter, parseSeasonEpisode, readMetaContent } from './types';

export const netflixAdapter: ProviderAdapter = {
  provider: 'netflix',

  matches(url: URL): boolean {
    return url.hostname.endsWith('netflix.com') && /\/watch\/\d+/i.test(url.pathname);
  },

  extractMetadata(doc: Document, url: URL): EpisodeMetadata | null {
    const titleContainer =
      doc.querySelector('[data-uia="video-title"]') ??
      doc.querySelector('.ellipsize-text');
    const containerText = titleContainer?.textContent?.trim() ?? '';
    const h4Text = titleContainer?.querySelector('h4')?.textContent?.trim() ?? '';
    const docTitle = doc.title.replace(/\s*\|\s*Netflix.*$/i, '').trim();
    const ogTitle = readMetaContent(doc, 'property', 'og:title') ?? '';

    const combined = `${containerText} ${docTitle} ${ogTitle}`;
    const { seasonNumber, episodeNumber } = parseSeasonEpisode(combined);

    let rawTitle = h4Text || '';
    if (!rawTitle) {
      rawTitle = (containerText || docTitle || ogTitle)
        .replace(/\bS\d+\s*[:\-]?\s*E\d+\b.*$/i, '')
        .replace(/\b(?:Season|Episode|Ep\.?)\s*\d+.*$/i, '')
        .trim();
    }

    if (!rawTitle || !episodeNumber) {
      return null;
    }

    const seriesSlug = rawTitle.toLowerCase().replace(/[^a-z0-9]+/g, '-').replace(/^-|-$/g, '');
    return {
      provider: 'netflix',
      providerSeriesId: `nf-${seriesSlug}`,
      providerUrl: url.origin + url.pathname,
      rawTitle,
      seasonNumber,
      episodeNumber,
    };
  },
};
