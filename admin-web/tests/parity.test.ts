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

function readTypesBundle(): string {
  const dir = path.join(srcRoot, 'types');
  return fs
    .readdirSync(dir)
    .filter((f) => f.endsWith('.ts'))
    .map((f) => fs.readFileSync(path.join(dir, f), 'utf8'))
    .join('\n');
}

function readSettingsBundle(): string {
  const dir = path.join(srcRoot, 'components', 'settings');
  const files = [
    path.join(srcRoot, 'pages', 'SettingsPage.tsx'),
    ...(fs.existsSync(dir)
      ? fs
          .readdirSync(dir)
          .filter((f) => f.endsWith('.ts') || f.endsWith('.tsx'))
          .map((f) => path.join(dir, f))
      : []),
  ];
  return files.map((f) => fs.readFileSync(f, 'utf8')).join('\n');
}

function readInspectorBundle(): string {
  const dir = path.join(srcRoot, 'components', 'inspector');
  const files = [
    path.join(srcRoot, 'components', 'AnimeInspectorDrawer.tsx'),
    ...(fs.existsSync(dir)
      ? fs
          .readdirSync(dir)
          .filter((f) => f.endsWith('.ts') || f.endsWith('.tsx'))
          .map((f) => path.join(dir, f))
      : []),
  ];
  return files.map((f) => fs.readFileSync(f, 'utf8')).join('\n');
}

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
  const typesSource = readTypesBundle();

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
  const drawer = readInspectorBundle();
  const modals = fs.readFileSync(path.join(srcRoot, 'components', 'CatalogModals.tsx'), 'utf8');
  const settings = readSettingsBundle();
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

  assert.ok(
    fs.readFileSync(path.join(srcRoot, 'lib', 'api.ts'), 'utf8').includes('bulkUpdateSettings')
  );
  for (const key of [
    'detail_section_trailer_enabled',
    'detail_section_ratings_enabled',
    'detail_section_audio_tracks_enabled',
    'detail_section_specs_enabled',
    'detail_section_alt_titles_enabled',
    'detail_section_synopsis_enabled',
    'detail_section_tags_enabled',
    'detail_section_gallery_enabled',
    'detail_section_streaming_enabled',
    'detail_section_characters_enabled',
    'detail_section_episode_guide_enabled',
    'detail_section_staff_enabled',
    'detail_section_recommendations_enabled',
    'detail_section_social_links_enabled',
  ]) {
    assert.ok(settings.includes(key), `Missing detail section toggle in SettingsPage: ${key}`);
  }
});

test('catalog integrity and online fetch services expose detailed responsive admin UI', () => {
  const apiSource = fs.readFileSync(path.join(srcRoot, 'lib', 'api.ts'), 'utf8');
  for (const method of [
    'getCatalogIntegritySummary',
    'auditSingleAnimeIntegrity',
    'startCatalogIntegritySweep',
    'getCatalogIntegrityStatus',
    'stopCatalogIntegritySweep',
    'fetchAnimeFromOnlineSources',
  ]) {
    assert.ok(apiSource.includes(method), `Missing adminApi method: ${method}`);
  }

  const typesSource = readTypesBundle();
  for (const typeToken of [
    'CatalogIntegritySummaryResponse',
    'SourceRateLimitTelemetry',
    'OnlineFetchAnimeRequest',
    'integrity_status',
    'broken_assets',
    'completeness_score',
    'stop_requested',
  ]) {
    assert.ok(typesSource.includes(typeToken), `Missing type definition in admin.ts: ${typeToken}`);
  }

  const modalSource = fs.readFileSync(path.join(srcRoot, 'components', 'CatalogReverifyModal.tsx'), 'utf8');
  for (const token of [
    '<dialog',
    'showModal()',
    'verify_only',
    'repair_storage',
    'heal_missing',
    'rate_limits',
    'overflow-x-hidden',
    'Stopping...',
    'stopRequestedLocal',
  ]) {
    assert.ok(modalSource.includes(token), `Missing UI or responsive safeguard in CatalogReverifyModal.tsx: ${token}`);
  }

  const drawerSource = readInspectorBundle();
  for (const token of [
    'auditSingleAnimeIntegrity',
    'fetchAnimeFromOnlineSources',
    'broken_assets',
    'missing_fields',
    'overflow-x-hidden',
    'break-all',
  ]) {
    assert.ok(drawerSource.includes(token), `Missing integrity UI or overflow safeguard in AnimeInspectorDrawer.tsx: ${token}`);
  }

  const catalogPageSource = fs.readFileSync(path.join(srcRoot, 'pages', 'CatalogPage.tsx'), 'utf8');
  assert.ok(
    catalogPageSource.includes('getCatalogIntegritySummary'),
    'Missing getCatalogIntegritySummary integration in CatalogPage.tsx'
  );
});

test('admin-web auth refresh uses cross-tab locking and preserves tokens on transient failures', () => {
  const apiSource = fs.readFileSync(path.join(srcRoot, 'lib', 'api.ts'), 'utf8');
  for (const token of [
    'refreshAdminSession',
    'withCrossTabRefreshLock',
    'navigator.locks.request',
    "authScope === 'external_oauth'",
    "status === 'transient'",
    'statusCode === 401 || statusCode === 403',
  ]) {
    assert.ok(apiSource.includes(token), `Missing auth resilience guard in api.ts: ${token}`);
  }

  const appSource = fs.readFileSync(path.join(srcRoot, 'App.tsx'), 'utf8');
  for (const token of [
    'refreshAdminSession',
    "res.status === 'rejected'",
    "window.addEventListener('storage'",
  ]) {
    assert.ok(appSource.includes(token), `Missing auth lifecycle guard in App.tsx: ${token}`);
  }
});

test('inspector drawer uses wider responsive layout, wrapping tabs, container queries, and unobstructed dock placement', () => {
  const indexCss = fs.readFileSync(path.join(srcRoot, 'index.css'), 'utf8');
  for (const token of [
    '.audit-card-container',
    'container-type: inline-size;',
    '@container (min-width: 780px)',
    '.audit-card-header',
    '.audit-card-actions',
  ]) {
    assert.ok(indexCss.includes(token), `Missing container-query layout rule in index.css: ${token}`);
  }

  const drawerSource = readInspectorBundle();
  for (const token of [
    'sm:w-[min(94vw,58rem)]',
    'role="tablist"',
    'flex-wrap items-center gap-1.5',
    'audit-card-container',
    'audit-card-header',
    'audit-card-actions',
    'grid-cols-1 sm:grid-cols-2 lg:grid-cols-3',
  ]) {
    assert.ok(drawerSource.includes(token), `Missing responsive drawer token in AnimeInspectorDrawer.tsx: ${token}`);
  }
  assert.ok(
    !drawerSource.includes('overflow-x-auto no-scrollbar'),
    'AnimeInspectorDrawer.tsx sub-tabs must wrap cleanly instead of clipping in overflow-x-auto no-scrollbar'
  );

  const modalSource = fs.readFileSync(path.join(srcRoot, 'components', 'CatalogReverifyModal.tsx'), 'utf8');
  assert.ok(
    modalSource.includes('fixed inset-x-0 bottom-3 sm:bottom-5 z-[80] flex justify-center'),
    'CatalogReverifyModal.tsx minimized dock must center cleanly rather than covering drawer Save Changes'
  );
  assert.ok(
    !modalSource.includes('bottom-3 right-3 sm:bottom-5 sm:right-5'),
    'CatalogReverifyModal.tsx minimized dock must not pin to bottom-right where AnimeInspectorDrawer actions live'
  );
});

test('Goblin Studio uses custom Goblin kin/weapon SVG catalog and visual icon picker grid', () => {
  const iconsSource = fs.readFileSync(path.join(srcRoot, 'components', 'goblin', 'GoblinIcons.tsx'), 'utf8');
  for (const key of [
    'goblin',
    'hobgoblin',
    'goblin_king',
    'bugbear',
    'goblin_shaman',
    'goblin_tinker',
    'scimitar',
    'twin_daggers',
    'spiked_club',
    'cleaver',
    'totem_staff',
    'goblin_bomb',
    'shortbow',
    'war_horn',
    'iron_crown',
    'treasure_chest',
  ]) {
    assert.ok(iconsSource.includes(`key: '${key}'`), `Missing Goblin SVG catalog key: ${key}`);
  }
  assert.ok(!iconsSource.includes('lucide-react'), 'GoblinIcons must not import lucide-react');

  const pickerSource = fs.readFileSync(path.join(srcRoot, 'components', 'goblin', 'GoblinIconPicker.tsx'), 'utf8');
  assert.ok(pickerSource.includes('role="listbox"'));
  assert.ok(pickerSource.includes('role="option"'));
  assert.ok(!pickerSource.includes('lucide-react'), 'GoblinIconPicker must not import lucide-react');

  const builderSource = fs.readFileSync(path.join(srcRoot, 'components', 'goblin', 'GoblinListBuilder.tsx'), 'utf8');
  assert.ok(builderSource.includes('GoblinIconPicker'));
  assert.ok(builderSource.includes('renderGoblinTabIcon'));
  assert.ok(!builderSource.includes('lucide-react'), 'GoblinListBuilder must not import lucide-react');
});

test('Community v2 moderation console, granular flags, and types maintain minimalist icons and safe confirm flows', () => {
  const apiSource = fs.readFileSync(path.join(srcRoot, 'lib', 'api.ts'), 'utf8');
  for (const fnName of [
    'listAdminWatchPartyRooms',
    'kickAdminWatchPartyUser',
    'closeAdminWatchPartyRoom',
    'listAdminTierLists',
    'moderateAdminTierList',
    'deleteAdminTierList',
    'listAdminComments',
    'deleteAdminComment',
  ]) {
    assert.ok(apiSource.includes(fnName), `Missing Community v2 adminApi method: ${fnName}`);
  }

  const consoleSource = fs.readFileSync(
    path.join(srcRoot, 'components', 'community', 'CommunityModerationConsole.tsx'),
    'utf8'
  );
  assert.ok(!consoleSource.includes('lucide-react'), 'CommunityModerationConsole must not import lucide-react');
  assert.ok(!consoleSource.includes('window.confirm'), 'CommunityModerationConsole must use ConfirmModal instead of window.confirm');
  assert.ok(consoleSource.includes('useConfirm'), 'CommunityModerationConsole must invoke useConfirm');
  assert.ok(consoleSource.includes('CustomSelect'), 'CommunityModerationConsole must use CustomSelect for edit window');

  const settingsSource = readSettingsBundle();
  for (const key of [
    'community_hub_subnav_enabled',
    'community_polls_enabled',
    'community_comment_likes_enabled',
    'community_comment_editing_enabled',
    'community_comment_edit_window_minutes',
    'community_comment_pinning_enabled',
    'community_user_blocking_enabled',
    'community_reporting_enabled',
    'community_tier_list_social_enabled',
    'community_tier_list_creation_enabled',
    'community_watch_party_ws_enabled',
    'community_watch_party_embeds_enabled',
  ]) {
    assert.ok(settingsSource.includes(key), `Missing Community v2 flag key in SettingsPage.tsx: ${key}`);
  }
});

test('LAN server launcher and Vite proxy expose all local servers on 0.0.0.0 with dynamic backend targeting', () => {
  const viteSrc = fs.readFileSync(path.resolve(srcRoot, '..', 'vite.config.ts'), 'utf8');
  assert.ok(viteSrc.includes('host: true'));
  assert.ok(viteSrc.includes("process.env.VITE_BACKEND_TARGET || 'http://127.0.0.1:8000'"));

  const batPath = path.resolve(srcRoot, '..', '..', 'run_windows.bat');
  const batSrc = fs.readFileSync(batPath, 'utf8');
  for (const token of [
    '--host|0.0.0.0|--port|!BACKEND_PORT!',
    '--host|0.0.0.0|--port|!ADMIN_PORT!|--strictPort',
    '--web-hostname|0.0.0.0|--web-port|!WEB_PORT!',
    '--bind|0.0.0.0',
    'VITE_BACKEND_TARGET=http://127.0.0.1:!BACKEND_PORT!',
    ':find_free_port',
    'taskkill /f /t /pid',
  ]) {
    assert.ok(batSrc.includes(token), `Missing LAN multi-server orchestration token in run_windows.bat: ${token}`);
  }
});
