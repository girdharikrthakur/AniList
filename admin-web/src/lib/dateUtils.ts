/**
 * Comprehensive Date & Time Utility for AniTrack Admin Console
 * Guarantees zero-offset drift between UTC backend timestamps and local browser viewports.
 */

export function parseUtcDate(val: string | number | Date | null | undefined): Date | null {
  if (val === null || val === undefined || val === '') return null;
  if (val instanceof Date) {
    return isNaN(val.getTime()) ? null : val;
  }

  if (typeof val === 'number') {
    const d = new Date(val);
    return isNaN(d.getTime()) ? null : d;
  }

  let str = String(val).trim();
  if (!str) return null;

  // If ISO string lacks timezone indicator (Z or +HH:MM/-HH:MM), treat as UTC
  if (/^\d{4}-\d{2}-\d{2}[T ]\d{2}:\d{2}:\d{2}/.test(str)) {
    if (!str.endsWith('Z') && !/[+-]\d{2}:?\d{2}$/.test(str)) {
      str = str.replace(' ', 'T') + 'Z';
    }
  }

  const parsed = new Date(str);
  return isNaN(parsed.getTime()) ? null : parsed;
}

export interface SmartDateOptions {
  showSeconds?: boolean;
  includeRelative?: boolean;
}

export function formatRelativeTime(val: string | number | Date | null | undefined): string {
  const date = parseUtcDate(val);
  if (!date) return '—';

  const now = Date.now();
  const diffSec = Math.floor((now - date.getTime()) / 1000);

  if (diffSec < 0) return 'in the future';
  if (diffSec < 15) return 'just now';
  if (diffSec < 60) return `${diffSec}s ago`;

  const diffMin = Math.floor(diffSec / 60);
  if (diffMin < 60) return `${diffMin}m ago`;

  const diffHours = Math.floor(diffMin / 60);
  if (diffHours < 24) return `${diffHours}h ago`;

  const diffDays = Math.floor(diffHours / 24);
  if (diffDays === 1) return 'yesterday';
  if (diffDays < 30) return `${diffDays}d ago`;

  const diffMonths = Math.floor(diffDays / 30);
  if (diffMonths < 12) return `${diffMonths}mo ago`;

  const diffYears = Math.floor(diffDays / 365);
  return `${diffYears}y ago`;
}

export function formatSmartDateTime(
  val: string | number | Date | null | undefined,
  options?: SmartDateOptions
): string {
  const date = parseUtcDate(val);
  if (!date) return '—';

  const now = new Date();
  const isSameYear = date.getFullYear() === now.getFullYear();

  const isToday =
    date.getFullYear() === now.getFullYear() &&
    date.getMonth() === now.getMonth() &&
    date.getDate() === now.getDate();

  const yesterday = new Date(now);
  yesterday.setDate(now.getDate() - 1);
  const isYesterday =
    date.getFullYear() === yesterday.getFullYear() &&
    date.getMonth() === yesterday.getMonth() &&
    date.getDate() === yesterday.getDate();

  const timeOptions: Intl.DateTimeFormatOptions = {
    hour: '2-digit',
    minute: '2-digit',
    hour12: true,
  };
  if (options?.showSeconds) {
    timeOptions.second = '2-digit';
  }

  const timePart = date.toLocaleTimeString([], timeOptions);

  let datePrefix = '';
  if (isToday) {
    datePrefix = 'Today';
  } else if (isYesterday) {
    datePrefix = 'Yesterday';
  } else {
    datePrefix = date.toLocaleDateString([], {
      month: 'short',
      day: 'numeric',
      ...(isSameYear ? {} : { year: 'numeric' }),
    });
  }

  const result = `${datePrefix}, ${timePart}`;

  if (options?.includeRelative) {
    const rel = formatRelativeTime(date);
    return `${result} (${rel})`;
  }

  return result;
}

export function formatPeakWindowWithLocal(peakHourUtc: number | null | undefined): {
  utcLabel: string;
  localLabel: string;
  combined: string;
} {
  if (peakHourUtc === null || peakHourUtc === undefined || isNaN(peakHourUtc)) {
    return {
      utcLabel: 'Variable Hours',
      localLabel: 'Variable Hours',
      combined: 'Variable Hours',
    };
  }

  const endHourUtc = (peakHourUtc + 2) % 24;
  const utcLabel = `${String(peakHourUtc).padStart(2, '0')}:00–${String(endHourUtc).padStart(2, '0')}:00 UTC`;

  // Calculate local time for this UTC hour on today's reference date
  const now = new Date();
  const utcDateStart = new Date(Date.UTC(now.getUTCFullYear(), now.getUTCMonth(), now.getUTCDate(), peakHourUtc, 0, 0));
  const utcDateEnd = new Date(Date.UTC(now.getUTCFullYear(), now.getUTCMonth(), now.getUTCDate(), endHourUtc, 0, 0));

  const localTimeFormat: Intl.DateTimeFormatOptions = {
    hour: 'numeric',
    minute: '2-digit',
    hour12: true,
  };

  const startLocalStr = utcDateStart.toLocaleTimeString([], localTimeFormat);
  const endLocalStr = utcDateEnd.toLocaleTimeString([], localTimeFormat);

  const localLabel = `${startLocalStr} – ${endLocalStr} Local`;
  const combined = `${localLabel} (${utcLabel})`;

  return { utcLabel, localLabel, combined };
}

export function formatUtcAndLocalTooltip(val: string | number | Date | null | undefined): string {
  const date = parseUtcDate(val);
  if (!date) return '';

  const localStr = date.toLocaleString([], {
    year: 'numeric',
    month: 'short',
    day: 'numeric',
    hour: '2-digit',
    minute: '2-digit',
    second: '2-digit',
    hour12: true,
    timeZoneName: 'short',
  });

  const utcStr = date.toISOString();
  const relStr = formatRelativeTime(date);

  return `Local: ${localStr} (${relStr})\nUTC:   ${utcStr}`;
}
