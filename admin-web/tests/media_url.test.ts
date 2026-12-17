import test from 'node:test';
import assert from 'node:assert/strict';
import fs from 'node:fs';
import path from 'node:path';
import { fileURLToPath } from 'node:url';

import { resolveMediaUrlWithOrigin } from '../src/lib/mediaUrl.ts';

const here = path.dirname(fileURLToPath(import.meta.url));
const srcRoot = path.resolve(here, '..', 'src');

test('resolveMediaUrlWithOrigin resolves relative /media paths and rewrites localhost media origins', () => {
  assert.equal(resolveMediaUrlWithOrigin(null, 'https://api.anitrack.app'), '');
  assert.equal(
    resolveMediaUrlWithOrigin('/media/cached/covers/1_large.jpg', 'https://api.anitrack.app'),
    'https://api.anitrack.app/media/cached/covers/1_large.jpg',
  );
  assert.equal(
    resolveMediaUrlWithOrigin('media/cached/banners/1.jpg', 'https://api.anitrack.app'),
    'https://api.anitrack.app/media/cached/banners/1.jpg',
  );
  assert.equal(
    resolveMediaUrlWithOrigin('http://localhost:8000/media/cached/stills/9.jpg', 'https://api.anitrack.app'),
    'https://api.anitrack.app/media/cached/stills/9.jpg',
  );
  assert.equal(
    resolveMediaUrlWithOrigin('https://s4.anilist.co/cover.jpg', 'https://api.anitrack.app'),
    'https://s4.anilist.co/cover.jpg',
  );
});

test('FIX-09 admin-web catalog, curation, and inspector components wrap dynamic media src with resolveMediaUrl', () => {
  const checkedFiles = [
    'pages/CatalogPage.tsx',
    'pages/CurationsPage.tsx',
    'pages/DiscoverCustomizerPage.tsx',
    'components/HallOfFamePodiumConsole.tsx',
    'components/AnimeInspectorDrawer.tsx',
    'components/TournamentsConsole.tsx',
    'components/analytics/DiscoveryAnalyticsPanel.tsx',
  ];

  for (const rel of checkedFiles) {
    const content = fs.readFileSync(path.join(srcRoot, rel), 'utf8');
    assert.match(content, /resolveMediaUrl\(/, `${rel} must use resolveMediaUrl(...)`);
  }
});
