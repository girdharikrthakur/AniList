import test from 'node:test';
import assert from 'node:assert/strict';
import fs from 'node:fs';
import path from 'node:path';
import { fileURLToPath } from 'node:url';
import ts from 'typescript';

const here = path.dirname(fileURLToPath(import.meta.url));
const srcRoot = path.resolve(here, '..', 'src');

function collectSourceFiles(dir: string, out: string[] = []): string[] {
  for (const ent of fs.readdirSync(dir, { withFileTypes: true })) {
    const full = path.join(dir, ent.name);
    if (ent.isDirectory()) collectSourceFiles(full, out);
    else if (/\.(ts|tsx)$/.test(ent.name)) out.push(full);
  }
  return out;
}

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
    'components/settings/SettingSwitch.tsx',
    'components/settings/SettingsFeaturesTab.tsx',
    'components/settings/SettingsOperationsTab.tsx',
    'components/settings/SettingsStorageTab.tsx',
    'components/settings/SettingsRedisTab.tsx',
    'components/settings/SettingsAuthSecurityTab.tsx',
    'components/settings/SettingsBroadcastTab.tsx',
    'components/inspector/InspectorFormFields.tsx',
    'components/inspector/InspectorEpisodesTab.tsx',
    'components/inspector/InspectorStreamingTab.tsx',
    'components/inspector/InspectorAudioTab.tsx',
    'components/inspector/InspectorGalleryTab.tsx',
    'components/inspector/InspectorCastTab.tsx',
    'components/inspector/InspectorRelationsTab.tsx',
    'components/analytics/UserBehaviorTab.tsx',
    'components/analytics/UserRatingsTab.tsx',
    'components/analytics/UserTelemetryTab.tsx',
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

  const settingsFiles = [
    path.join(srcRoot, 'pages', 'SettingsPage.tsx'),
    ...fs
      .readdirSync(path.join(srcRoot, 'components', 'settings'))
      .filter((f) => f.endsWith('.tsx'))
      .map((f) => path.join(srcRoot, 'components', 'settings', f)),
  ];
  const settingsSrc = settingsFiles.map((f) => fs.readFileSync(f, 'utf8')).join('\n');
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

test('CSS tokens align with Flutter palette and expose WCAG focus ring and accessible status colors', () => {
  const css = fs.readFileSync(path.join(srcRoot, 'index.css'), 'utf8');
  assert.match(css, /--anime-watching:\s*#22c55e;/i);
  assert.match(css, /--anime-completed:\s*#3b82f6;/i);
  assert.match(css, /--anime-planning:\s*#f59e0b;/i);
  assert.match(css, /--anime-dropped:\s*#ef4444;/i);
  assert.match(css, /--anime-paused:\s*#6b7280;/i);
  assert.match(css, /--anime-rewatching:\s*#8b5cf6;/i);
  assert.match(css, /--status-success-fg:/);
  assert.match(css, /--focus-ring-color:/);
  assert.match(css, /:focus-visible\s*\{/);
});

test('admin-web/src has zero lucide-react imports, zero unroled overlays, zero unlabeled controls, and zero icon-only buttons without names', () => {
  const files = collectSourceFiles(srcRoot);
  const lucideOffenders: string[] = [];
  const unlabeledControls: string[] = [];
  const unroledOverlays: string[] = [];
  const clickableNonButtons: string[] = [];
  const iconOnlyButtons: string[] = [];

  for (const full of files) {
    const src = fs.readFileSync(full, 'utf8');
    const rel = path.relative(srcRoot, full).replace(/\\/g, '/');
    if (src.includes('lucide-react')) {
      lucideOffenders.push(rel);
    }

    const sf = ts.createSourceFile(
      full,
      src,
      ts.ScriptTarget.Latest,
      true,
      full.endsWith('.tsx') ? ts.ScriptKind.TSX : ts.ScriptKind.TS
    );

    const attrMap = (el: ts.JsxOpeningLikeElement) => {
      const m = new Map<string, string>();
      const spreads: string[] = [];
      for (const prop of el.attributes.properties) {
        if (ts.isJsxAttribute(prop)) {
          m.set(prop.name.getText(sf), prop.initializer ? prop.initializer.getText(sf) : 'true');
        } else if (ts.isJsxSpreadAttribute(prop)) {
          spreads.push(prop.expression.getText(sf));
        }
      }
      return { m, spreads };
    };

    const hasDescendantDialogRole = (node: ts.Node): boolean => {
      let found = false;
      const scan = (n: ts.Node) => {
        if (found) return;
        const open = ts.isJsxElement(n)
          ? n.openingElement
          : ts.isJsxSelfClosingElement(n)
            ? n
            : null;
        if (open) {
          const { m } = attrMap(open);
          const role = m.get('role');
          if (role === '"dialog"' || role === '"alertdialog"' || role === "'dialog'" || role === "'alertdialog'") {
            found = true;
            return;
          }
        }
        ts.forEachChild(n, scan);
      };
      scan(node);
      return found;
    };

    const hasAccessibleText = (jsxEl: ts.JsxElement): boolean => {
      for (const ch of jsxEl.children) {
        if (ts.isJsxText(ch) && ch.getText(sf).trim().length > 0) return true;
        if (ts.isJsxExpression(ch)) {
          const txt = ch.expression?.getText(sf)?.trim() || '';
          if (txt && !/^<Icon[A-Z]\w*/.test(txt)) return true;
        }
        if (ts.isJsxElement(ch)) {
          const t = ch.openingElement.tagName.getText(sf);
          if (!t.startsWith('Icon') && hasAccessibleText(ch)) return true;
        }
      }
      return false;
    };

    const visit = (node: ts.Node, inLabel: boolean) => {
      const nextInLabel =
        inLabel || (ts.isJsxElement(node) && node.openingElement.tagName.getText(sf) === 'label');
      const open = ts.isJsxElement(node)
        ? node.openingElement
        : ts.isJsxSelfClosingElement(node)
          ? node
          : null;

      if (open) {
        const tag = open.tagName.getText(sf);
        const { m, spreads } = attrMap(open);
        const line = sf.getLineAndCharacterOfPosition(open.getStart(sf)).line + 1;

        if (
          m.get('className')?.includes('fixed inset-0') &&
          !m.has('aria-hidden') &&
          !hasDescendantDialogRole(node)
        ) {
          unroledOverlays.push(`${rel}:${line}`);
        }

        const hasInteractiveSpread = spreads.some((s) => s.includes('interactiveSurfaceProps'));
        if (
          (tag === 'div' || tag === 'span' || tag === 'tr' || tag === 'td' || tag === 'li') &&
          m.has('onClick') &&
          !m.has('role') &&
          !m.has('aria-hidden') &&
          !hasInteractiveSpread
        ) {
          clickableNonButtons.push(`${rel}:${line}<${tag}>`);
        }

        if (tag === 'input' || tag === 'select' || tag === 'textarea') {
          const type = m.get('type');
          if (
            type !== '"hidden"' &&
            type !== "'hidden'" &&
            !nextInLabel &&
            !m.has('aria-label') &&
            !m.has('aria-labelledby') &&
            !m.has('id')
          ) {
            unlabeledControls.push(`${rel}:${line}<${tag}>`);
          }
        }

        if (
          tag === 'button' &&
          ts.isJsxElement(node) &&
          !m.has('aria-label') &&
          !m.has('aria-labelledby') &&
          !m.has('title') &&
          !hasAccessibleText(node)
        ) {
          iconOnlyButtons.push(`${rel}:${line}`);
        }
      }

      ts.forEachChild(node, (child) => visit(child, nextInLabel));
    };

    visit(sf, false);
  }

  assert.deepEqual(lucideOffenders, [], `Found lucide-react imports: ${lucideOffenders.join(', ')}`);
  assert.deepEqual(unroledOverlays, [], `Overlays missing role="dialog": ${unroledOverlays.join(', ')}`);
  assert.deepEqual(clickableNonButtons, [], `Clickable non-buttons without role: ${clickableNonButtons.join(', ')}`);
  assert.deepEqual(unlabeledControls, [], `Unlabeled form controls: ${unlabeledControls.join(', ')}`);
  assert.deepEqual(iconOnlyButtons, [], `Icon-only buttons missing label: ${iconOnlyButtons.join(', ')}`);
});
