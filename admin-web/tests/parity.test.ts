import test from 'node:test';
import assert from 'node:assert/strict';
import fs from 'node:fs';
import path from 'node:path';
import { fileURLToPath } from 'node:url';

import {
  AUDIO_DUB_STATUSES,
  CANON_TYPES,
  formatCanonTypeLabel,
  getCanonBadgeClass,
  isValidHttpUrl,
  normalizeRegionCodes,
  resolveOAuthProviderKey,
  splitCsvList,
} from '../src/lib/catalogParity.ts';

const here = path.dirname(fileURLToPath(import.meta.url));
const srcRoot = path.resolve(here, '..', 'src');

test('catalogParity URL validator rejects unsafe schemes while permitting http/https and optional /media/', () => {
  assert.equal(isValidHttpUrl(''), true);
  assert.equal(isValidHttpUrl('https://anilist.co/anime/1'), true);
  assert.equal(isValidHttpUrl('http://localhost:8000/callback'), true);
  assert.equal(isValidHttpUrl('javascript:alert(1)'), false);
  assert.equal(isValidHttpUrl('data:text/html,<script>alert(1)</script>'), false);
  assert.equal(isValidHttpUrl('/media/covers/test.jpg', false), false);
  assert.equal(isValidHttpUrl('/media/covers/test.jpg', true), true);
});

test('catalogParity CSV and region code normalizers deduplicate and uppercase ISO tokens', () => {
  assert.deepEqual(splitCsvList(' Japanese, English , , Hindi '), [
    'Japanese',
    'English',
    'Hindi',
  ]);
  assert.equal(normalizeRegionCodes(' in , us , IN, global '), 'IN, US, GLOBAL');
  assert.equal(normalizeRegionCodes('   '), null);
});

test('catalogParity canon labels and OAuth provider key resolver cover all Phase 1-4 enums', () => {
  assert.deepEqual([...CANON_TYPES], [
    'canon',
    'mixed_canon',
    'anime_canon',
    'filler',
    'recap',
  ]);
  assert.deepEqual([...AUDIO_DUB_STATUSES], [
    'CONFIRMED',
    'SIMULDUB',
    'SUB',
    'ORIGINAL',
    'PARTIAL',
  ]);
  assert.equal(formatCanonTypeLabel('mixed_canon'), 'MIXED CANON');
  assert.equal(formatCanonTypeLabel('anime_canon'), 'ANIME CANON');
  assert.match(getCanonBadgeClass('filler'), /amber/);
  assert.equal(resolveOAuthProviderKey('oauth_anilist'), 'anilist');
  assert.equal(resolveOAuthProviderKey('oauth_google'), 'google');
  assert.equal(resolveOAuthProviderKey('email_smtp'), null);
});

test('admin-web API client and TypeScript types expose full Phases 1-6 parity surface', () => {
  const apiSource = fs.readFileSync(path.join(srcRoot, 'lib', 'api.ts'), 'utf8');
  const typesSource = fs.readFileSync(path.join(srcRoot, 'types', 'admin.ts'), 'utf8');

  for (const fnName of [
    'getAnimeAudioTracks',
    'replaceAnimeAudioTracks',
    'upsertAnimeStreamingLinks',
    'updateAnimeContinuation',
    'syncCatalogTags',
  ]) {
    assert.ok(apiSource.includes(fnName), `Missing adminApi method: ${fnName}`);
  }

  for (const fieldName of [
    'canon_type',
    'canon_breakdown',
    'region_codes',
    'is_free_with_ads',
    'audio_languages',
    'audio_tracks',
    'manga_adapted_range',
    'manga_skipped_notes',
    'manga_source_anilist_id',
    'manga_verification_source',
    'anilist_enabled',
    'anilist_client_id',
    'anilist_client_secret',
    'anilist_redirect_uri',
  ]) {
    assert.ok(typesSource.includes(fieldName), `Missing parity field in admin.ts: ${fieldName}`);
  }
});

test('admin-web UI views wire continuation, audio, canon, regional streaming, mvp_mode, and anilist OAuth', () => {
  const drawer = fs.readFileSync(path.join(srcRoot, 'components', 'AnimeInspectorDrawer.tsx'), 'utf8');
  const modals = fs.readFileSync(path.join(srcRoot, 'components', 'CatalogModals.tsx'), 'utf8');
  const settings = fs.readFileSync(path.join(srcRoot, 'pages', 'SettingsPage.tsx'), 'utf8');
  const verification = fs.readFileSync(
    path.join(srcRoot, 'components', 'ServiceVerificationConsole.tsx'),
    'utf8'
  );
  const catalog = fs.readFileSync(path.join(srcRoot, 'pages', 'CatalogPage.tsx'), 'utf8');
  const syncPage = fs.readFileSync(path.join(srcRoot, 'pages', 'SyncTelemetryPage.tsx'), 'utf8');

  assert.ok(drawer.includes("id: 'audio'"));
  assert.ok(drawer.includes('manga_adapted_range'));
  assert.ok(drawer.includes('manga_skipped_notes'));
  assert.ok(drawer.includes('canon_breakdown'));
  assert.ok(drawer.includes('region_codes'));
  assert.ok(drawer.includes('is_free_with_ads'));

  assert.ok(modals.includes('manga_adapted_range'));
  assert.ok(modals.includes('manga_skipped_notes'));
  assert.ok(modals.includes('manga_verification_source'));

  assert.ok(settings.includes('mvp_mode'));
  assert.ok(settings.includes('AniList OAuth 2.0'));
  assert.ok(settings.includes('anilistRedirectUri'));
  assert.ok(settings.includes('emailAllowDevSimulation'));
  assert.ok(settings.includes('quickToggleAuthChannelMut'));
  assert.ok(settings.includes('requestedSubTab'));
  assert.ok(verification.includes('oauth_anilist'));

  const servicesStatus = fs.readFileSync(
    path.join(srcRoot, 'pages', 'ServicesStatusPage.tsx'),
    'utf8'
  );
  assert.ok(servicesStatus.includes('TOGGLEABLE_AUTH_SERVICES'));
  assert.ok(servicesStatus.includes("subTab: 'auth-security'"));

  assert.ok(catalog.includes('syncCatalogTags'));
  assert.ok(syncPage.includes('syncCatalogTags'));
});
