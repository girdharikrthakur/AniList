import React from 'react';

const RELOAD_GUARD_KEY = 'anitrack_chunk_reload_ts';
const RELOAD_COOLDOWN_MS = 15_000;

export interface RetryImportOptions {
  retries?: number;
  delayMs?: number;
  timeoutMs?: number;
  now?: () => number;
  onStaleChunk?: () => void;
}

export function isChunkLoadError(err: unknown): boolean {
  const msg =
    err instanceof Error
      ? err.message
      : typeof err === 'string'
        ? err
        : String(err ?? '');
  const lower = msg.toLowerCase();
  return (
    lower.includes('failed to fetch dynamically imported module') ||
    lower.includes('importing a module script failed') ||
    lower.includes('error loading dynamically imported module') ||
    lower.includes('chunkloaderror') ||
    lower.includes('loading chunk') ||
    lower.includes('timed out')
  );
}

export function triggerGuardedPageReload(nowFn: () => number = Date.now): boolean {
  if (typeof window === 'undefined') return false;
  try {
    const now = nowFn();
    const prevRaw = window.sessionStorage?.getItem(RELOAD_GUARD_KEY);
    const prevTs = prevRaw ? Number(prevRaw) : 0;
    if (Number.isFinite(prevTs) && prevTs > 0 && now - prevTs < RELOAD_COOLDOWN_MS) {
      return false;
    }
    window.sessionStorage?.setItem(RELOAD_GUARD_KEY, String(now));
    window.location.reload();
    return true;
  } catch {
    return false;
  }
}

export async function retryDynamicImport<T>(
  importer: () => Promise<T>,
  options: RetryImportOptions = {}
): Promise<T> {
  const retries = options.retries ?? 2;
  const delayMs = options.delayMs ?? 300;
  const timeoutMs = options.timeoutMs ?? 12_000;
  const nowFn = options.now ?? Date.now;

  let lastError: unknown;
  for (let attempt = 0; attempt <= retries; attempt += 1) {
    let timerId: ReturnType<typeof setTimeout> | undefined;
    try {
      const result = await Promise.race<T>([
        importer(),
        new Promise<never>((_, reject) => {
          timerId = setTimeout(() => {
            reject(new Error(`Module load timed out after ${timeoutMs}ms`));
          }, timeoutMs);
        }),
      ]);
      if (timerId !== undefined) clearTimeout(timerId);
      return result;
    } catch (err) {
      if (timerId !== undefined) clearTimeout(timerId);
      lastError = err;
      if (attempt < retries) {
        const waitMs = delayMs * (attempt + 1);
        await new Promise((resolve) => setTimeout(resolve, waitMs));
      }
    }
  }

  if (isChunkLoadError(lastError)) {
    if (options.onStaleChunk) {
      options.onStaleChunk();
    } else {
      triggerGuardedPageReload(nowFn);
    }
  }

  throw lastError;
}

export function lazyWithRetry<
  M extends Record<string, any>,
  K extends keyof M = 'default',
>(
  importer: () => Promise<M>,
  exportName: K = 'default' as K
): React.LazyExoticComponent<
  M[K] extends React.ComponentType<any> ? M[K] : React.ComponentType<any>
> {
  return React.lazy(async () => {
    const mod = await retryDynamicImport(importer);
    const resolved = mod[exportName] ?? mod.default;
    if (!resolved) {
      throw new Error(`Lazy module missing expected export "${String(exportName)}"`);
    }
    return {
      default: resolved as M[K] extends React.ComponentType<any>
        ? M[K]
        : React.ComponentType<any>,
    };
  });
}
