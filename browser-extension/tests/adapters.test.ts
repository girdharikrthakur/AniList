import { JSDOM } from 'jsdom';
import { describe, expect, it } from 'vitest';
import { extractEpisodeMetadata } from '../src/adapters';

function buildDoc(html: string, urlStr: string) {
  const dom = new JSDOM(html, { url: urlStr });
  return { doc: dom.window.document, url: new URL(urlStr) };
}

describe('Streaming Provider Adapters', () => {
  it('extracts Crunchyroll series and episode metadata', () => {
    const { doc, url } = buildDoc(
      `<html><head><title>Episode 7 - Watch on Crunchyroll</title></head>
       <body>
         <a href="/series/GRMG8ZQZR/frieren">Frieren: Beyond Journey's End</a>
         <h1>E7 - Like a Fairy Tale</h1>
       </body></html>`,
      'https://www.crunchyroll.com/watch/G12345/like-a-fairy-tale'
    );
    const meta = extractEpisodeMetadata(doc, url);
    expect(meta).not.toBeNull();
    expect(meta?.provider).toBe('crunchyroll');
    expect(meta?.providerSeriesId).toBe('GRMG8ZQZR');
    expect(meta?.rawTitle).toBe("Frieren: Beyond Journey's End");
    expect(meta?.episodeNumber).toBe(7);
  });

  it('extracts Netflix season and episode metadata', () => {
    const { doc, url } = buildDoc(
      `<html><head><title>Dungeon Meshi | Netflix</title></head>
       <body>
         <div data-uia="video-title"><h4>Delicious in Dungeon</h4><span>S1:E12</span></div>
       </body></html>`,
      'https://www.netflix.com/watch/81564899'
    );
    const meta = extractEpisodeMetadata(doc, url);
    expect(meta).not.toBeNull();
    expect(meta?.provider).toBe('netflix');
    expect(meta?.rawTitle).toBe('Delicious in Dungeon');
    expect(meta?.seasonNumber).toBe(1);
    expect(meta?.episodeNumber).toBe(12);
  });

  it('extracts HIDIVE series and episode metadata', () => {
    const { doc, url } = buildDoc(
      `<html><head><title>Oshi no Ko Season 2 Episode 4 - HIDIVE</title></head>
       <body><a href="/season/204">Oshi no Ko</a><h1>Episode 4</h1></body></html>`,
      'https://www.hidive.com/video/654321'
    );
    const meta = extractEpisodeMetadata(doc, url);
    expect(meta).not.toBeNull();
    expect(meta?.provider).toBe('hidive');
    expect(meta?.rawTitle).toBe('Oshi no Ko');
    expect(meta?.seasonNumber).toBe(2);
    expect(meta?.episodeNumber).toBe(4);
  });

  it('extracts Hulu series and episode metadata', () => {
    const { doc, url } = buildDoc(
      `<html><head><title>Bleach: Thousand-Year Blood War S2 E3 | Hulu</title></head>
       <body><div data-testid="player-series-title">Bleach: Thousand-Year Blood War</div></body></html>`,
      'https://www.hulu.com/watch/abc-123'
    );
    const meta = extractEpisodeMetadata(doc, url);
    expect(meta).not.toBeNull();
    expect(meta?.provider).toBe('hulu');
    expect(meta?.seasonNumber).toBe(2);
    expect(meta?.episodeNumber).toBe(3);
  });

  it('extracts YouTube anime episode and ignores non-anime videos', () => {
    const animeCase = buildDoc(
      `<html><head><title>Shangri-La Frontier Episode 15 [English Sub] - YouTube</title></head>
       <body>
         <h1>Shangri-La Frontier Episode 15 [English Sub]</h1>
         <div id="channel-name">Muse Asia</div>
       </body></html>`,
      'https://www.youtube.com/watch?v=xyz123'
    );
    const meta = extractEpisodeMetadata(animeCase.doc, animeCase.url);
    expect(meta).not.toBeNull();
    expect(meta?.provider).toBe('youtube');
    expect(meta?.rawTitle).toBe('Shangri-La Frontier');
    expect(meta?.episodeNumber).toBe(15);

    const nonAnimeCase = buildDoc(
      `<html><head><title>Episode 15: Building a Desk - YouTube</title></head>
       <body><h1>Episode 15: Building a Desk</h1><div id="channel-name">DIY Channel</div></body></html>`,
      'https://www.youtube.com/watch?v=diy999'
    );
    expect(extractEpisodeMetadata(nonAnimeCase.doc, nonAnimeCase.url)).toBeNull();
  });
});
