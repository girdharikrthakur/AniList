import React from 'react';
import fs from 'node:fs';
import path from 'node:path';
import { describe, expect, it, vi, afterEach } from 'vitest';
import { render, screen, fireEvent, waitFor, cleanup, act } from '@testing-library/react';
import '@testing-library/jest-dom/vitest';
import { TabVisibilityProvider, useActiveTabPolling } from '../src/context/TabVisibilityContext';
import { ConfirmProvider, useConfirm } from '../src/components/ConfirmModal';
import { sanitizeSafeUrl } from '../src/lib/urlSafety';
import { ThemeCustomizerProvider, useThemeCustomizer } from '../src/context/ThemeCustomizerContext';

afterEach(() => {
  cleanup();
  Object.defineProperty(document, 'visibilityState', {
    configurable: true,
    value: 'visible',
  });
});

function PollingProbe({ interval = 8000, enabled = true }: { interval?: number | false; enabled?: boolean }) {
  const effective = useActiveTabPolling(interval, enabled);
  return <span data-testid="poll-value">{String(effective)}</span>;
}

describe('Phase 5 UI Security, Polling Gate & Chunk Guarantees', () => {
  it('pauses polling immediately when workspace tab is hidden or document visibilityState becomes hidden', async () => {
    Object.defineProperty(document, 'visibilityState', {
      configurable: true,
      value: 'visible',
    });

    const { rerender } = render(
      <TabVisibilityProvider active={true}>
        <PollingProbe interval={8000} />
      </TabVisibilityProvider>
    );
    expect(screen.getByTestId('poll-value').textContent).toBe('8000');

    // Switching to another admin tab suspends polling to false
    rerender(
      <TabVisibilityProvider active={false}>
        <PollingProbe interval={8000} />
      </TabVisibilityProvider>
    );
    expect(screen.getByTestId('poll-value').textContent).toBe('false');

    // Returning to active tab resumes interval
    rerender(
      <TabVisibilityProvider active={true}>
        <PollingProbe interval={8000} />
      </TabVisibilityProvider>
    );
    expect(screen.getByTestId('poll-value').textContent).toBe('8000');

    // Switching browser tab / minimizing window suspends polling
    act(() => {
      Object.defineProperty(document, 'visibilityState', {
        configurable: true,
        value: 'hidden',
      });
      document.dispatchEvent(new Event('visibilitychange'));
    });
    expect(screen.getByTestId('poll-value').textContent).toBe('false');
  });

  it('requires explicit confirmation via ConfirmModal before executing destructive action', async () => {
    const onDelete = vi.fn();

    function DeleteHarness() {
      const confirm = useConfirm();
      return (
        <button
          type="button"
          onClick={async () => {
            const ok = await confirm({
              title: 'Delete Item?',
              message: 'Cannot undo this deletion.',
              confirmLabel: 'Confirm Delete',
              variant: 'danger',
            });
            if (ok) onDelete();
          }}
        >
          Trigger Delete
        </button>
      );
    }

    render(
      <ConfirmProvider>
        <DeleteHarness />
      </ConfirmProvider>
    );

    // Click -> Cancel should NOT call onDelete
    fireEvent.click(screen.getByText('Trigger Delete'));
    expect(await screen.findByText('Delete Item?')).toBeInTheDocument();
    fireEvent.click(screen.getByText('Cancel'));
    await waitFor(() => {
      expect(screen.queryByText('Delete Item?')).not.toBeInTheDocument();
    });
    expect(onDelete).not.toHaveBeenCalled();

    // Click -> Confirm SHOULD call onDelete once
    fireEvent.click(screen.getByText('Trigger Delete'));
    expect(await screen.findByText('Delete Item?')).toBeInTheDocument();
    fireEvent.click(screen.getByText('Confirm Delete'));
    await waitFor(() => {
      expect(onDelete).toHaveBeenCalledTimes(1);
    });
  });

  it('rejects unsafe javascript:/data:/vbscript: URLs while allowing safe HTTP(S) & /media/ paths', () => {
    expect(sanitizeSafeUrl('https://anilist.co/anime/1')).toBe('https://anilist.co/anime/1');
    expect(sanitizeSafeUrl('http://localhost:8000/callback')).toBe('http://localhost:8000/callback');
    expect(sanitizeSafeUrl('/media/cached/covers/1.jpg')).toBe('/media/cached/covers/1.jpg');
    expect(sanitizeSafeUrl('javascript:alert(document.cookie)')).toBeNull();
    expect(sanitizeSafeUrl('data:text/html,<script>alert(1)</script>')).toBeNull();
    expect(sanitizeSafeUrl('vbscript:msgbox(1)')).toBeNull();
    expect(sanitizeSafeUrl("https://ok.com/\n\rX-Evil: 1")).toBeNull();
  });

  it('sanitizes imported theme JSON and applies CSS custom properties without <style> tag injection', () => {
    function ThemeProbe() {
      const { config, importThemeJson } = useThemeCustomizer();
      return (
        <div>
          <span data-testid="theme-accent">{config.accent}</span>
          <span data-testid="theme-scale">{config.fontScale}</span>
          <button
            type="button"
            onClick={() =>
              importThemeJson(
                JSON.stringify({
                  accent: 'rose; } body { display: none; }',
                  mode: 'dark',
                  fontScale: 99,
                  darkTint: 'abyss',
                })
              )
            }
          >
            Import Dirty
          </button>
        </div>
      );
    }

    render(
      <ThemeCustomizerProvider>
        <ThemeProbe />
      </ThemeCustomizerProvider>
    );

    expect(document.getElementById('anitrack-theme-customizer-vars')).toBeNull();
    fireEvent.click(screen.getByText('Import Dirty'));

    // Malicious accent rejected -> defaults safely to orange; fontScale clamped cleanly to max 1.15; darkTint whitelisted
    expect(screen.getByTestId('theme-accent').textContent).toBe('orange');
    expect(Number(screen.getByTestId('theme-scale').textContent)).toBeLessThanOrEqual(1.15);
    expect(document.getElementById('anitrack-theme-customizer-vars')).toBeNull();
    expect(document.documentElement.style.getPropertyValue('--brand-primary')).toBeTruthy();
  });

  it('enforces strict CSP without inline script tags and keeps all JS chunks below 500 KB', () => {
    const html = fs.readFileSync(path.resolve(__dirname, '../index.html'), 'utf8');
    expect(html).not.toMatch(/<script(?![^>]*\bsrc=)[^>]*>/i);
    expect(html).toContain('src="/theme-init.js"');

    const netlify = fs.readFileSync(path.resolve(__dirname, '../netlify.toml'), 'utf8');
    expect(netlify).toContain('Content-Security-Policy');
    expect(netlify).toContain("script-src 'self'");
    expect(netlify).toContain('Permissions-Policy');

    const distAssetsDir = path.resolve(__dirname, '../dist/assets');
    if (fs.existsSync(distAssetsDir)) {
      const jsChunks = fs.readdirSync(distAssetsDir).filter((f) => f.endsWith('.js'));
      expect(jsChunks.length).toBeGreaterThan(5);
      for (const file of jsChunks) {
        const sizeBytes = fs.statSync(path.join(distAssetsDir, file)).size;
        expect(sizeBytes).toBeLessThan(500 * 1024);
      }
    }
  });
});
