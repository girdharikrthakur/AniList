/**
 * Centralized Error Sanitizer & Human-Friendly Message Extractor for AniTrack Admin Control Plane.
 * Translates raw HTTP, proxy, validation, and runtime errors into plain, actionable messages
 * without leaking stack traces, internal endpoints, or server paths.
 */

const UNREACHABLE_SERVER_MSG =
  "Can't reach the AniTrack server right now. Make sure the backend server is running and try again.";

const RAW_PROXY_OR_GATEWAY_PATTERNS: RegExp[] = [
  /^\s*endpoint\s+\S+\s+not\s+found\s*$/i,
  /^\s*cannot\s+(?:get|post|put|patch|delete|head|options)\s+\S+/i,
  /ECONNREFUSED|ENOTFOUND|ECONNRESET|EAI_AGAIN|ETIMEDOUT/i,
  /proxy\s*error|error\s+occurred\s+while\s+trying\s+to\s+proxy/i,
  /bad\s+gateway|gateway\s+time-?out|service\s+unavailable/i,
  /^\s*<!doctype\s+html/i,
  /^\s*<html[\s>]/i,
  /^request\s+failed\s+with\s+status\s+code\s+(?:404|500|502|503|504)\s*$/i,
];

function isRawProxyOrUnreachableText(text: string): boolean {
  const trimmed = text.trim();
  if (!trimmed) return false;
  return RAW_PROXY_OR_GATEWAY_PATTERNS.some((pattern) => pattern.test(trimmed));
}

function formatFieldLabel(rawLoc: unknown[]): string {
  const parts = rawLoc
    .filter((part) => part !== 'body' && part !== 'query' && part !== 'path' && part !== 'header')
    .map((part) => String(part));
  if (parts.length === 0) return '';
  const last = parts[parts.length - 1];
  return last
    .replace(/_/g, ' ')
    .replace(/\b\w/g, (ch) => ch.toUpperCase());
}

function humanizeValidationDetail(msg: string): string {
  return msg
    .replace(/^Value error,\s*/i, '')
    .replace(/Input should be less than or equal to (\S+)/i, 'must be $1 or less')
    .replace(/Input should be greater than or equal to (\S+)/i, 'must be $1 or more')
    .replace(/String should have at least (\d+) characters?/i, 'must be at least $1 characters')
    .replace(/String should have at most (\d+) characters?/i, 'must be $1 characters or fewer')
    .replace(/Field required/i, 'is required')
    .replace(/value is not a valid email address/i, 'please enter a valid email address');
}

function humanizeKnownDetail(rawText: string, status?: number, requestUrl?: string): string | null {
  const cleaned = sanitizeErrorString(rawText);
  if (!cleaned) return null;

  if (isRawProxyOrUnreachableText(cleaned)) {
    return UNREACHABLE_SERVER_MSG;
  }

  // Wrong server or unmounted /auth route returning 404 during login/session check
  if (status === 404 && requestUrl && /\/auth\/(?:login|refresh|me|logout|2fa)/.test(requestUrl)) {
    return UNREACHABLE_SERVER_MSG;
  }

  if (/^missing required permission:/i.test(cleaned)) {
    return "You don't have permission to perform this action.";
  }

  if (/^requires one of roles:/i.test(cleaned)) {
    return "Your account role doesn't have access to this action.";
  }

  if (cleaned === '[redacted_path]' || cleaned.includes('[redacted_path]')) {
    return null;
  }

  return cleaned;
}

export function extractErrorMessage(
  err: unknown,
  fallback = 'Something went wrong. Please try again.'
): string {
  if (!err) return fallback;

  if (typeof err === 'string') {
    if (isRawProxyOrUnreachableText(err)) return UNREACHABLE_SERVER_MSG;
    return sanitizeErrorString(err) || fallback;
  }

  if (typeof err === 'object' && err !== null) {
    const maybeAxios = err as {
      response?: {
        data?: unknown;
        status?: number;
      };
      config?: { url?: string };
      message?: string;
      code?: string;
    };

    const status = maybeAxios.response?.status;
    const requestUrl = maybeAxios.config?.url;

    // Network failure / server completely unreachable (no HTTP response received)
    if (
      ('config' in maybeAxios || 'code' in maybeAxios || (err instanceof Error && err.message.includes('Network Error'))) &&
      !maybeAxios.response
    ) {
      if (maybeAxios.code === 'ECONNABORTED' || maybeAxios.message?.toLowerCase().includes('timeout')) {
        return 'The server took too long to respond. Please try again in a moment.';
      }
      return UNREACHABLE_SERVER_MSG;
    }

    // Gateway / reverse-proxy offline responses
    if (status === 502 || status === 503 || status === 504) {
      return UNREACHABLE_SERVER_MSG;
    }

    const data = maybeAxios.response?.data;

    // String / HTML response bodies from proxies or misrouted servers
    if (typeof data === 'string') {
      if (status && status >= 500 && !data.trim()) {
        return UNREACHABLE_SERVER_MSG;
      }
      const mapped = humanizeKnownDetail(data, status, requestUrl);
      if (mapped) return mapped;
    }

    // Standard JSON error payloads
    if (data && typeof data === 'object') {
      const { detail, message, error, error_detail } = data as {
        detail?: unknown;
        message?: unknown;
        error?: unknown;
        error_detail?: unknown;
      };

      if (typeof detail === 'string' && detail.trim()) {
        const mapped = humanizeKnownDetail(detail, status, requestUrl);
        if (mapped) return mapped;
      }

      // FastAPI / Pydantic 422 validation array of objects [{loc, msg}]
      if (Array.isArray(detail)) {
        const msgs = detail
          .map((item) => {
            if (typeof item === 'string') return humanizeValidationDetail(item);
            if (item && typeof item === 'object') {
              const obj = item as { loc?: unknown[]; msg?: string; message?: string };
              const field = Array.isArray(obj.loc) ? formatFieldLabel(obj.loc) : '';
              const rawMsg = obj.msg || obj.message || '';
              const m = rawMsg ? humanizeValidationDetail(rawMsg) : '';
              return field && m ? `${field}: ${m}` : m;
            }
            return '';
          })
          .filter(Boolean);

        if (msgs.length > 0) {
          return sanitizeErrorString(msgs.join('; '));
        }
      }

      for (const candidate of [message, error_detail, error]) {
        if (typeof candidate === 'string' && candidate.trim()) {
          const mapped = humanizeKnownDetail(candidate, status, requestUrl);
          if (mapped) return mapped;
        }
      }
    }

    // HTTP status code fallback mapping (human-friendly copy)
    if (status === 400 || status === 422) {
      return 'Please check the information you entered and try again.';
    }
    if (status === 401) {
      return 'Your session expired or your email and password are incorrect. Please sign in again.';
    }
    if (status === 403) {
      return "You don't have permission to perform this action.";
    }
    if (status === 404) {
      if (requestUrl && /\/auth\//.test(requestUrl)) {
        return UNREACHABLE_SERVER_MSG;
      }
      return "We couldn't find what you asked for. Make sure the server is running or refresh the page.";
    }
    if (status === 429) {
      return 'Too many attempts right now. Please wait a moment and try again.';
    }
    if (status && status >= 500) {
      // Vite proxy returns an empty 500 when the local backend is offline
      if (!data || (typeof data === 'string' && !data.trim())) {
        return UNREACHABLE_SERVER_MSG;
      }
      return 'Something went wrong on the server. Please try again in a moment.';
    }

    // Standard JavaScript Error instance
    if (err instanceof Error && typeof err.message === 'string') {
      const raw = err.message;
      if (isRawProxyOrUnreachableText(raw) || raw.includes('Network Error') || raw.includes('Failed to fetch')) {
        return UNREACHABLE_SERVER_MSG;
      }
      if (raw.toLowerCase().includes('timeout') || raw.toLowerCase().includes('timed out')) {
        return 'The server took too long to respond. Please try again in a moment.';
      }
      return sanitizeErrorString(raw) || fallback;
    }
  }

  return fallback;
}

/**
 * Strips filesystem paths, raw SQL fragments, Python class references, and secrets.
 */
export function sanitizeErrorString(str: string): string {
  if (!str) return '';

  let clean = str;

  // 1. Scrub Windows & Unix absolute directory paths
  clean = clean.replace(/[a-zA-Z]:\\[^:\n\r\t,;]+/g, '[redacted_path]');
  clean = clean.replace(/\/(?:home|usr|var|app|etc|tmp)\/[^\s,;]+/g, '[redacted_path]');

  // 2. Strip Python exception class prefixes e.g. <class 'sqlite3.OperationalError'>
  clean = clean.replace(/<class\s+'[^']+'\s*>/g, '');
  clean = clean.replace(/(?:Exception|Error|HTTPException):\s*/gi, '');

  // 3. Strip Python traceback dumps
  if (clean.includes('Traceback (most recent call last)')) {
    clean = clean.split('Traceback (most recent call last)')[0].trim();
    if (!clean) {
      return 'Something went wrong on the server. Please try again.';
    }
  }

  // 4. Scrub authentication tokens, hashes, and passwords
  clean = clean.replace(/(?:bearer\s+|password\s*[:=]\s*|key\s*[:=]\s*|token\s*[:=]\s*)[a-zA-Z0-9_\-\.]{8,}/gi, '[redacted]');

  // 5. Clean extra whitespace
  return clean.replace(/\s+/g, ' ').trim();
}
