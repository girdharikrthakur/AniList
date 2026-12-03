import test from 'node:test';
import assert from 'node:assert/strict';
import fs from 'node:fs';
import path from 'node:path';
import { fileURLToPath } from 'node:url';

const here = path.dirname(fileURLToPath(import.meta.url));
const srcRoot = path.resolve(here, '..', 'src');

test('design system CSS tokens enforce unified 32/36/42px heights and nested glass hierarchy', () => {
  const css = fs.readFileSync(path.join(srcRoot, 'index.css'), 'utf8');

  assert.match(css, /--control-h-sm:\s*32px;/);
  assert.match(css, /--control-h-md:\s*36px;/);
  assert.match(css, /--control-h-lg:\s*42px;/);
  assert.match(css, /\.app-control-sm\s*\{[^}]*height:\s*var\(--control-h-sm/);
  assert.match(css, /\.app-control-md\s*\{[^}]*height:\s*var\(--control-h-md/);
  assert.match(css, /\.app-control-lg\s*\{[^}]*height:\s*var\(--control-h-lg/);
  assert.match(css, /\.glass-surface-overlay\b/);
  assert.match(css, /\.glass-nested-plain\b/);
});

test('ui primitives barrel exports AppButton, AppInput, AppSearchField, AppCard, AppTabs, AppDialog, AppPagination', () => {
  const indexSource = fs.readFileSync(path.join(srcRoot, 'components', 'ui', 'index.ts'), 'utf8');
  for (const symbol of [
    'AppButton',
    'AppInput',
    'AppSearchField',
    'AppCard',
    'AppTabs',
    'AppDialog',
    'AppPagination',
  ]) {
    assert.ok(
      indexSource.includes(symbol),
      `Missing expected UI primitive export: ${symbol}`
    );
  }
});

test('modernized core admin components & pages do not import lucide-react directly', () => {
  const targets = [
    'components/ConfirmModal.tsx',
    'components/CustomDropdown.tsx',
    'components/PermissionMatrix.tsx',
    'components/LlmProviderConfigPanel.tsx',
    'components/CatalogModals.tsx',
    'components/ThemeCustomizerModal.tsx',
    'pages/CatalogPage.tsx',
    'pages/UsersRatingsPage.tsx',
  ];

  const offenders = targets.filter((relPath) =>
    fs.readFileSync(path.join(srcRoot, relPath), 'utf8').includes("from 'lucide-react'")
  );

  assert.deepEqual(offenders, []);
});

test('overlay modals in modernized admin modules use glass-surface-overlay without raw shadow-2xl', () => {
  const targets = [
    'components/ConfirmModal.tsx',
    'components/CatalogModals.tsx',
    'components/AnimeInspectorDrawer.tsx',
    'components/TournamentsConsole.tsx',
    'components/contentStudio/ContentCalendarTab.tsx',
    'components/contentStudio/ContentGeneratorTab.tsx',
    'components/contentStudio/ContentLibraryTab.tsx',
    'components/contentStudio/ExplainabilityDrawer.tsx',
    'components/contentStudio/PerformanceInsightsTab.tsx',
    'pages/UsersRatingsPage.tsx',
    'pages/ReportsPage.tsx',
    'pages/ApiTelemetryPage.tsx',
    'pages/SyncTelemetryPage.tsx',
    'pages/UserAnalyticsPage.tsx',
    'pages/SettingsPage.tsx',
  ];

  const offenders = targets.filter((relPath) =>
    fs.readFileSync(path.join(srcRoot, relPath), 'utf8').includes('shadow-2xl')
  );

  assert.deepEqual(offenders, []);
});

test('TournamentsConsole and SettingsPage enforce unified UI primitives, switches, and overlays', () => {
  const tournamentsSrc = fs.readFileSync(
    path.join(srcRoot, 'components', 'TournamentsConsole.tsx'),
    'utf8'
  );
  assert.ok(tournamentsSrc.includes('useConfirm()'));
  assert.ok(tournamentsSrc.includes('CustomSelect'));
  assert.ok(tournamentsSrc.includes('glass-surface-overlay'));
  assert.ok(!tournamentsSrc.includes("from 'lucide-react'"));

  const settingsSrc = fs.readFileSync(path.join(srcRoot, 'pages', 'SettingsPage.tsx'), 'utf8');
  assert.ok(settingsSrc.includes('AppTabs'));
  assert.ok(settingsSrc.includes('SettingSwitch'));
  assert.ok(settingsSrc.includes('disabled={!canWriteSettings'));
  assert.ok(!settingsSrc.includes('h-4 w-8'));
  assert.ok(!settingsSrc.includes('h-6 w-11'));
  assert.ok(!settingsSrc.includes('Community Star'));
  assert.ok(!settingsSrc.includes('Admin Workspace Glassmorphism'));
  assert.ok(!settingsSrc.includes('Enable MVP Focus'));
  assert.ok(!settingsSrc.includes('Enable Vibe Search'));
});
