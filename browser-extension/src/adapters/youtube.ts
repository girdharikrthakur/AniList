import { EpisodeMetadata, ProviderAdapter, parseSeasonEpisode, readMetaContent } from './types';

const ANIME_EPISODE_TITLE_RE =
  /^(.+?)\s*(?:[-–|:]\s*)?(?:Episode|Ep\.?|#)\s*(\d{1,4})\b/i;

export const youtubeAdapter: ProviderAdapter = {
  provider: 'youtube',

  matches(url: URL): boolean {
    return (
      url.hostname.endsWith('youtube.com') &&
      url.pathname === '/watch' &&
      url.searchParams.has('v')
    );
  },

  extractMetadata(doc: Document, url: URL): EpisodeMetadata | null {
    const h1Title =
      doc.querySelector('h1.ytd-watch-metadata yt-formatted-string')?.textContent?.trim() ??
      doc.querySelector('h1')?.textContent?.trim() ??
      '';
    const metaTitle = readMetaContent(doc, 'name', 'title') ?? '';
    const docTitle = doc.title.replace(/\s*-\s*YouTube$/i, '').trim();
    const candidate = h1Title || metaTitle || docTitle;
    if (!candidate) return null;

    // Require explicit episode markers + anime/sub/dub/channel hints to avoid false positives on non-anime videos
    const epMatch = candidate.match(ANIME_EPISODE_TITLE_RE);
    const parsed = parseSeasonEpisode(candidate);
    const episodeNumber = epMatch
      ? Number.parseInt(epMatch[2], 10)
      : parsed.episodeNumber;

    const looksLikeAnimeEpisode =
      /\b(?:episode|ep\.?)\s*\d+/i.test(candidate) &&
      /\b(?:anime|eng\s*sub|eng\s*dub|subbed|dubbed|muse|ani-one|crunchyroll)\b/i.test(
        `${candidate} ${doc.querySelector('#channel-name')?.textContent ?? ''}`
      );

    if (!episodeNumber || !looksLikeAnimeEpisode) {
      return null;
    }

    const rawTitle = (epMatch?.[1] ?? candidate)
      .replace(/\[[^\]]*\]|\([^)]*\)/g, ' ')
      .replace(/\b(?:Season\s*\d+|S\d+)\b/gi, ' ')
      .replace(/\s+/g, ' ')
      .trim();

    if (!rawTitle) return null;

    const seriesId = rawTitle.toLowerCase().replace(/[^a-z0-9]+/g, '-').replace(/^-|-$/g, '');
    return {
      provider: 'youtube',
      providerSeriesId: `yt-${seriesId}`,
      providerUrl: `${url.origin}/watch?v=${url.searchParams.get('v') ?? ''}`,
      rawTitle,
      seasonNumber: parsed.seasonNumber,
      episodeNumber,
    };
  },
};
