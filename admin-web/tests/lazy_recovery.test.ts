import test from 'node:test';
import assert from 'node:assert/strict';
import fs from 'node:fs';
import path from 'node:path';
import { fileURLToPath } from 'node:url';

import {
  isChunkLoadError,
  retryDynamicImport,
} from '../src/lib/lazyWithRetry.ts';

const here = path.dirname(fileURLToPath(import.meta.url));
const srcRoot = path.resolve(here, '..', 'src');

test('retryDynamicImport recovers after transient module fetch failures', async () => {
  let attempts = 0;
  const resolved = await retryDynamicImport(
    async () => {
      attempts += 1;
      if (attempts < 3) {
        throw new Error('Failed to fetch dynamically imported module: /assets/Discover.js');
      }
      return { DiscoverCustomizerPage: 'ok' };
    },
    { retries: 2, delayMs: 5, timeoutMs: 200 }
  );

  assert.equal(attempts, 3);
  assert.equal(resolved.DiscoverCustomizerPage, 'ok');
});

test('retryDynamicImport rejects with timeout and invokes stale-chunk hook when import hangs', async () => {
  let staleTriggered = 0;
  await assert.rejects(
    retryDynamicImport(
      () => new Promise(() => {}),
      {
        retries: 1,
        delayMs: 5,
        timeoutMs: 25,
        onStaleChunk: () => {
          staleTriggered += 1;
        },
      }
    ),
    /timed out after 25ms/
  );
  assert.equal(staleTriggered, 1);
  assert.equal(
    isChunkLoadError(new Error('Failed to fetch dynamically imported module')),
    true
  );
  assert.equal(isChunkLoadError(new Error('Syntax error inside component')), false);
});

test('App uses retry-hardened lazy routes with Suspense fallback, TabPanelGuard, and strict chunk limits', () => {
  const appSrc = fs.readFileSync(path.join(srcRoot, 'App.tsx'), 'utf8');
  const mainSrc = fs.readFileSync(path.join(srcRoot, 'main.tsx'), 'utf8');
  const viteSrc = fs.readFileSync(path.resolve(srcRoot, '..', 'vite.config.ts'), 'utf8');

  assert.ok(!appSrc.includes('React.lazy('));
  assert.ok(appSrc.includes('lazyWithRetry('));
  assert.ok(appSrc.includes('<React.Suspense'));
  assert.ok(appSrc.includes('TabLoadingFallback'));
  assert.ok(appSrc.includes('TabPanelGuard'));
  assert.ok(appSrc.includes('TabVisibilityProvider'));
  assert.ok(mainSrc.includes('vite:preloadError'));
  assert.ok(viteSrc.includes('optimizeDeps'));
  assert.ok(viteSrc.includes('chunkSizeWarningLimit: 500'));
});
