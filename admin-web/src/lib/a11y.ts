import type React from 'react';

/**
 * Returns keyboard and ARIA props for legacy clickable non-button containers
 * that cannot be refactored to `<button>` due to nested interactive children
 * (e.g., clickable table rows or card containers with action buttons inside).
 */
export function interactiveSurfaceProps(
  onActivate: () => void,
  ariaLabel?: string
): {
  role: 'button';
  tabIndex: number;
  'aria-label'?: string;
  onKeyDown: (event: React.KeyboardEvent<HTMLElement>) => void;
} {
  return {
    role: 'button',
    tabIndex: 0,
    ...(ariaLabel ? { 'aria-label': ariaLabel } : {}),
    onKeyDown: (event: React.KeyboardEvent<HTMLElement>) => {
      if (event.target !== event.currentTarget) return;
      if (event.key === 'Enter' || event.key === ' ') {
        event.preventDefault();
        onActivate();
      }
    },
  };
}
