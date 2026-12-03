import axios from 'axios';
import { connectionStatus } from './connectionStatus';
import { extractErrorMessage } from './errorUtils';
import type {
  AdminAnalyticsOverview,
  AdminAnimePagination,
  AdminAnimeRow,
  AdminAuditLogPagination,
  AdminBulkActionResponse,
  AdminNotificationBroadcastPayload,
  AdminNotificationBroadcastResponse,
  AdminNotificationDispatchResult,
  AdminNotificationStats,
  AdminHallOfFameResponse,
  AdminHallOfFameSlotUpdate,
  AdminPermissionsCatalog,
  AdminRatingPagination,
  AdminUserCreatePayload,
  AdminUserItem,
  AdminUserPagination,
  AnimeDetail,
  AnimeAudioTrackItem,
  AnimeAudioTrackUpsertItem,
  AnimeImageItem,
  AnimeRelationItem,
  MangaContinuationPayload,
  BehaviorAnalyticsSummary,
  CreatorOpportunitiesResponse,
  CohortRetentionResponse,
  UserAnalyticsOverview,
  AnimeDiscoveryAnalytics,
  SearchAnalyticsResponse,
  UserBehaviourAnalyticsResponse,
  DynamicFunnelResponse,
  UserInterestIntelligenceResponse,
  DeviceTelemetryAnalytics,
  PerformanceAnalyticsResponse,
  ErrorMonitoringResponse,
  ContentIntelligenceResponse,
  SessionExplorerResponse,
  AutomatedInsightsEngineResponse,
  RetentionPurgeResponse,
  BulkDeleteResponse,
  BulkImportResponse,
  CommunityPostCard,
  CommunityPostPagination,
  EditorialCurationItem,
  EditorialCurationUpdatePayload,
  EpisodeItem,
  StreamingLinkItem,
  StreamingLinkUpsertItem,
  SyncLogItem,
  SourceHealthResponse,
  SourceLogPagination,
  SourceLogItem,
  ServerLogsResponse,
  StorageBatchCacheResponse,
  StorageBackfillStartRequest,
  StorageBackfillStatusResponse,
  StorageConfig,
  BackupSnapshotItem,
  BackupIntegrityResponse,
  StorageStats,
  StorageTestRequest,
  StorageTestResponse,
  AuthSecurityConfig,
  AuthSecurityTestEmailRequest,
  AuthSecurityTestEmailResponse,
  AuthSecurityTestOAuthRequest,
  AuthSecurityTestSmsRequest,
  AuthSecurityStats,
  ServiceDeliveryLogPagination,
  ServiceHealthCheckAllResponse,
  ServiceVerificationOverviewResponse,
  ServiceVerificationProbeResponse,
  RedisConfigPayload,
  RedisConfigResponse,
  RedisTestRequest,
  RedisTestResponse,
  RedisStatsResponse,
  SystemSettingItem,
  UserProfile,
  UserBehaviorInsights,
  UserTimelineResponse,
  RawBehaviorEventsResponse,
  DeviceEnvironmentStats,
  AdminUserReportItem,
  AdminUserReportPagination,
  AnimeCacheAuditStatus,
  TwoFactorStatus,
  TwoFactorSetupData,
  TwoFactorChallengeState,
  TrustedDeviceItem,
  TrustedDeviceListResponse,
  ContentOpportunity,
  ContentResearchRecord,
  ResearchFindingItem,
  GeneratedContentItem,
  ContentScheduleItem,
  ContentPerformanceMetric,
  RankedTitleItem,
  ContentStudioOverviewStats,
  ContentStudioSettings,
  ContentStudioTestLlmRequest,
  ContentStudioTestLlmResponse,
  OpportunityListResponse,
  ResearchListResponse,
  DraftListResponse,
  ScheduleListResponse,
  PerformanceMetricsResponse,
  ContentPlatform,
  ContentStatus,
  OpportunityStatus,
  VerificationStatus,
  ApiEndpointCatalogResponse,
  ApiQueryLogPagination,
  SecurityIncidentItem,
  SecurityIncidentPagination,
  QuarantineIpResponse,
  ThreatActorItem,
  ThreatActorPagination,
  ThreatIntelOverview,
} from '@/types/admin';

const TOKEN_KEY = 'anitrack_admin_token';
const REFRESH_TOKEN_KEY = 'anitrack_admin_refresh_token';
const DEVICE_TOKEN_KEY = 'anitrack_trusted_device_token';

export function getStoredDeviceToken(): string | null {
  return localStorage.getItem(DEVICE_TOKEN_KEY);
}

export function setStoredDeviceToken(token: string | null): void {
  if (token) {
    localStorage.setItem(DEVICE_TOKEN_KEY, token);
  } else {
    localStorage.removeItem(DEVICE_TOKEN_KEY);
  }
}

export function getStoredRefreshToken(): string | null {
  return localStorage.getItem(REFRESH_TOKEN_KEY);
}

export function setStoredRefreshToken(token: string | null): void {
  if (token) {
    localStorage.setItem(REFRESH_TOKEN_KEY, token);
  } else {
    localStorage.removeItem(REFRESH_TOKEN_KEY);
  }
}

export function getClientDeviceFingerprint(): string {
  try {
    const nav = window.navigator;
    const parts = [
      nav.userAgent || '',
      nav.platform || '',
      nav.language || '',
      String(nav.hardwareConcurrency || ''),
      String(window.screen?.colorDepth || ''),
    ];
    return btoa(unescape(encodeURIComponent(parts.join(':::')))).slice(0, 64);
  } catch {
    return 'browser_default';
  }
}

export function getClientDeviceName(): string {
  try {
    const ua = navigator.userAgent;
    let browser = 'Browser';
    if (ua.includes('Firefox/')) browser = 'Firefox';
    else if (ua.includes('Edg/')) browser = 'Edge';
    else if (ua.includes('Chrome/')) browser = 'Chrome';
    else if (ua.includes('Safari/')) browser = 'Safari';

    let os = 'Desktop';
    if (ua.includes('Windows')) os = 'Windows';
    else if (ua.includes('Mac OS')) os = 'macOS';
    else if (ua.includes('Linux')) os = 'Linux';
    else if (ua.includes('Android')) os = 'Android';
    else if (ua.includes('iPhone') || ua.includes('iPad')) os = 'iOS';

    return `${browser} on ${os}`;
  } catch {
    return 'Trusted Browser';
  }
}

export const ADMIN_STAFF_ROLES = new Set([
  'admin',
  'super_admin',
  'catalog_editor',
  'moderator',
  'analyst',
]);

export function getStoredToken(): string | null {
  return localStorage.getItem(TOKEN_KEY);
}

export function setStoredToken(token: string | null): void {
  if (token) {
    localStorage.setItem(TOKEN_KEY, token);
  } else {
    localStorage.removeItem(TOKEN_KEY);
  }
}

export type UnauthorizedHandler = (message: string) => void;
let unauthorizedHandler: UnauthorizedHandler | null = null;

export function setOnUnauthorizedHandler(handler: UnauthorizedHandler | null): () => void {
  unauthorizedHandler = handler;
  return () => {
    if (unauthorizedHandler === handler) {
      unauthorizedHandler = null;
    }
  };
}

export function isTokenExpired(token: string | null): boolean {
  if (!token) return true;
  try {
    const parts = token.split('.');
    if (parts.length < 2) return true;
    const base64Url = parts[1];
    const base64 = base64Url.replace(/-/g, '+').replace(/_/g, '/');
    const jsonPayload = decodeURIComponent(
      atob(base64)
        .split('')
        .map((c) => '%' + ('00' + c.charCodeAt(0).toString(16)).slice(-2))
        .join('')
    );
    const parsed = JSON.parse(jsonPayload);
    if (!parsed.exp) return false;
    // 5-second buffer to handle network latency
    return Date.now() >= parsed.exp * 1000 - 5000;
  } catch {
    return true;
  }
}

// Resolve API base URL: defaults to '/api/v1' (local dev proxy / Netlify proxy), or overridden by VITE_API_BASE_URL (Railway backend URL)
const rawBaseUrl: string = import.meta.env.VITE_API_BASE_URL || '/api/v1';
const normalizedBaseUrl: string = rawBaseUrl.endsWith('/') ? rawBaseUrl.slice(0, -1) : rawBaseUrl;

export function getApiOrigin(): string {
  if (/^https?:\/\//i.test(normalizedBaseUrl)) {
    try {
      return new URL(normalizedBaseUrl).origin;
    } catch {
      // Fallback to browser origin below
    }
  }
  return typeof window !== 'undefined' ? window.location.origin : '';
}

export function resolveMediaUrl(url?: string | null): string {
  if (!url) return '';
  const trimmed = url.trim();
  if (!trimmed) return '';
  const origin = getApiOrigin();
  if (trimmed.startsWith('/media/') || trimmed.startsWith('media/')) {
    const cleanPath = trimmed.startsWith('/') ? trimmed : `/${trimmed}`;
    return origin ? `${origin}${cleanPath}` : cleanPath;
  }
  if (/^https?:\/\/(localhost|127\.0\.0\.1)(:\d+)?\/media\//i.test(trimmed)) {
    try {
      const parsed = new URL(trimmed);
      return origin ? `${origin}${parsed.pathname}` : parsed.pathname;
    } catch {
      return trimmed;
    }
  }
  return trimmed;
}

export const api = axios.create({
  baseURL: normalizedBaseUrl,
  timeout: 30000,
});

api.interceptors.request.use((config) => {
  const token = getStoredToken();
  if (token) {
    config.headers.Authorization = `Bearer ${token}`;
  }
  const deviceToken = getStoredDeviceToken();
  if (deviceToken) {
    config.headers['X-Device-Token'] = deviceToken;
  }
  config.headers['X-Client-Platform'] = 'web-admin';
  config.headers['X-App-Version'] = '1.0.0';
  if (!config.headers['X-Request-ID']) {
    config.headers['X-Request-ID'] = 'req_' + Math.random().toString(16).slice(2, 12);
  }
  return config;
});

export async function logoutAdmin(): Promise<void> {
  const refreshToken = getStoredRefreshToken();
  if (refreshToken) {
    try {
      await axios.post(
        `${normalizedBaseUrl}/auth/logout`,
        { refresh_token: refreshToken },
        {
          headers: {
            Authorization: `Bearer ${getStoredToken() || ''}`,
          },
        }
      );
    } catch {
      // Ignore network errors during logout
    }
  }
  setStoredToken(null);
  setStoredRefreshToken(null);
}

let isRefreshing = false;
let failedQueue: Array<{
  resolve: (token: string) => void;
  reject: (err: any) => void;
}> = [];

const processQueue = (error: any, token: string | null = null) => {
  failedQueue.forEach((prom) => {
    if (error) {
      prom.reject(error);
    } else {
      prom.resolve(token!);
    }
  });
  failedQueue = [];
};

let refreshInFlight: Promise<string | null> | null = null;

export async function refreshAdminToken(): Promise<string | null> {
  if (refreshInFlight) {
    return refreshInFlight;
  }
  const refreshToken = getStoredRefreshToken();
  if (!refreshToken) {
    return null;
  }
  refreshInFlight = (async () => {
    try {
      const response = await axios.post<{
        access_token: string;
        refresh_token?: string;
        token_type?: string;
      }>(`${normalizedBaseUrl}/auth/refresh`, {
        refresh_token: refreshToken,
      });
      if (response.data?.access_token) {
        setStoredToken(response.data.access_token);
        if (response.data.refresh_token) {
          setStoredRefreshToken(response.data.refresh_token);
        }
        return response.data.access_token;
      }
      return null;
    } catch {
      setStoredToken(null);
      setStoredRefreshToken(null);
      return null;
    } finally {
      refreshInFlight = null;
    }
  })();
  return refreshInFlight;
}

api.interceptors.response.use(
  (response) => {
    connectionStatus.setOffline(false);
    return response;
  },
  async (error) => {
    const originalRequest = error.config;
    if (!error.response) {
      connectionStatus.setOffline(
        true,
        "Can't reach the AniTrack server. Make sure the backend server is running and try again."
      );
      return Promise.reject(error);
    }

    const resStatus = error.response.status;
    const resData = error.response.data;
    const rawMsg =
      typeof resData === 'string'
        ? resData
        : typeof (resData as { error?: unknown; message?: unknown; detail?: unknown })?.error === 'string'
          ? (resData as { error: string }).error
          : typeof (resData as { message?: unknown })?.message === 'string'
            ? (resData as { message: string }).message
            : typeof (resData as { detail?: unknown })?.detail === 'string'
              ? (resData as { detail: string }).detail
              : '';
    const isProxyOrWrongServer =
      resStatus === 502 ||
      resStatus === 503 ||
      resStatus === 504 ||
      (resStatus === 500 && (!resData || typeof resData === 'string')) ||
      (resStatus === 404 &&
        (/^\s*endpoint\s+\S+\s+not\s+found\s*$/i.test(rawMsg) ||
          /\/auth\/(?:login|me|refresh)/.test(originalRequest?.url || '')));

    if (isProxyOrWrongServer) {
      connectionStatus.setOffline(
        true,
        extractErrorMessage(error, "Can't reach the AniTrack server. Make sure the backend server is running.")
      );
      return Promise.reject(error);
    }

    if (error.response.status === 401) {
      const isAuthEndpoint =
        originalRequest?.url?.includes('/auth/login') ||
        originalRequest?.url?.includes('/auth/refresh') ||
        originalRequest?.url?.includes('/auth/2fa/verify') ||
        originalRequest?.url?.includes('/auth/register');

      if (!isAuthEndpoint && originalRequest && !originalRequest._retry) {
        const refreshToken = getStoredRefreshToken();
        if (refreshToken) {
          if (isRefreshing) {
            return new Promise<string>((resolve, reject) => {
              failedQueue.push({ resolve, reject });
            })
              .then((newToken) => {
                originalRequest.headers.Authorization = `Bearer ${newToken}`;
                return api(originalRequest);
              })
              .catch((err) => Promise.reject(err));
          }

          originalRequest._retry = true;
          isRefreshing = true;

          try {
            const newToken = await refreshAdminToken();
            if (newToken) {
              processQueue(null, newToken);
              originalRequest.headers.Authorization = `Bearer ${newToken}`;
              return api(originalRequest);
            } else {
              processQueue(new Error('Session refresh failed'), null);
            }
          } catch (refreshErr) {
            processQueue(refreshErr, null);
          } finally {
            isRefreshing = false;
          }
        }
      }

      // If we reach here, either it's an auth endpoint, refresh failed, or no refresh token exists
      if (!isAuthEndpoint) {
        setStoredToken(null);
        setStoredRefreshToken(null);
        if (unauthorizedHandler) {
          unauthorizedHandler('Your session has expired. Please sign in again.');
        }
        window.dispatchEvent(
          new CustomEvent('anitrack:session-expired', {
            detail: 'Your session has expired. Please sign in again.',
          })
        );
      }
    }

    return Promise.reject(error);
  }
);

export type LoginAdminResult =
  | { requires_2fa: false; user: UserProfile; token: string }
  | {
      requires_2fa: true;
      mfa_token: string;
      allowed_methods: string[];
      primary_method: string;
      masked_email?: string | null;
      masked_phone?: string | null;
    };

export async function loginAdmin(email: string, password: string): Promise<LoginAdminResult> {
  const trusted_device_token = getStoredDeviceToken();
  const device_fingerprint = getClientDeviceFingerprint();
  const { data } = await api.post('/auth/login', {
    email,
    password,
    trusted_device_token: trusted_device_token || undefined,
    device_fingerprint,
  });
  if (data.requires_2fa) {
    return {
      requires_2fa: true,
      mfa_token: data.mfa_token,
      allowed_methods: data.allowed_methods || ['totp'],
      primary_method: data.primary_method || 'totp',
      masked_email: data.masked_email,
      masked_phone: data.masked_phone,
    };
  }
  if (data.trusted_device_token) {
    setStoredDeviceToken(data.trusted_device_token);
  }
  const token = data.access_token as string;
  setStoredToken(token);
  if (data.refresh_token) {
    setStoredRefreshToken(data.refresh_token as string);
  }
  const meRes = await api.get<UserProfile>('/auth/me');
  if (!ADMIN_STAFF_ROLES.has(meRes.data.role)) {
    setStoredToken(null);
    setStoredRefreshToken(null);
    throw new Error('This account does not have Administrator or Staff privileges.');
  }
  return { requires_2fa: false, user: meRes.data, token };
}

export async function verifyTwoFactorLogin(
  mfa_token: string,
  factor: string,
  code: string,
  remember_device: boolean = true
): Promise<{ user: UserProfile; token: string }> {
  const device_name = getClientDeviceName();
  const device_fingerprint = getClientDeviceFingerprint();
  const { data } = await api.post('/auth/2fa/verify', {
    mfa_token,
    factor,
    code,
    remember_device,
    device_name,
    device_fingerprint,
  });
  if (data.trusted_device_token) {
    setStoredDeviceToken(data.trusted_device_token);
  }
  const token = data.access_token as string;
  setStoredToken(token);
  if (data.refresh_token) {
    setStoredRefreshToken(data.refresh_token as string);
  }
  const meRes = await api.get<UserProfile>('/auth/me');
  if (!ADMIN_STAFF_ROLES.has(meRes.data.role)) {
    setStoredToken(null);
    setStoredRefreshToken(null);
    throw new Error('This account does not have Administrator or Staff privileges.');
  }
  return { user: meRes.data, token };
}

export async function sendTwoFactorOTP(
  mfa_token: string,
  factor: string,
  destination?: string
): Promise<{ message: string; expires_in_seconds: number; cooldown_seconds: number }> {
  const { data } = await api.post('/auth/2fa/send-otp', {
    mfa_token,
    factor,
    destination: destination ? destination.trim() : undefined,
  });
  return data;
}

export async function getTwoFactorStatus(): Promise<TwoFactorStatus> {
  const { data } = await api.get<TwoFactorStatus>('/auth/2fa/status');
  return data;
}

export async function setupTwoFactor(): Promise<TwoFactorSetupData> {
  const { data } = await api.post<TwoFactorSetupData>('/auth/2fa/setup');
  return data;
}

export async function confirmTwoFactor(code: string): Promise<{ message: string; recovery_codes: string[] }> {
  const { data } = await api.post<{ message: string; recovery_codes: string[] }>('/auth/2fa/confirm', { code });
  return data;
}

export async function disableTwoFactor(password: string, code: string): Promise<{ message: string }> {
  const { data } = await api.post<{ message: string }>('/auth/2fa/disable', { password, code });
  return data;
}

export async function regenerateRecoveryCodes(): Promise<{ message: string; recovery_codes: string[] }> {
  const { data } = await api.post<{ message: string; recovery_codes: string[] }>('/auth/2fa/recovery-codes/regenerate');
  return data;
}

export async function resetUserTwoFactor(userId: number): Promise<{ message: string; user_id: number }> {
  const { data } = await api.post<{ message: string; user_id: number }>(`/admin/users/${userId}/reset-2fa`);
  return data;
}

export async function getTrustedDevices(): Promise<TrustedDeviceItem[]> {
  const { data } = await api.get<TrustedDeviceListResponse>('/auth/trusted-devices');
  return data.devices;
}

export async function revokeTrustedDevice(deviceId: number): Promise<void> {
  await api.delete(`/auth/trusted-devices/${deviceId}`);
}

export async function revokeAllTrustedDevices(): Promise<void> {
  await api.delete('/auth/trusted-devices');
  setStoredDeviceToken(null);
}

export async function fetchCurrentAdmin(): Promise<UserProfile> {
  const { data } = await api.get<UserProfile>('/auth/me');
  if (!ADMIN_STAFF_ROLES.has(data.role)) {
    throw new Error('Insufficient permissions');
  }
  return data;
}

export const adminApi = {
  getAnalyticsOverview: async () =>
    (await api.get<AdminAnalyticsOverview>('/admin/analytics/overview')).data,

  getBehaviorAnalytics: async (days = 30) =>
    (await api.get<BehaviorAnalyticsSummary>('/admin/analytics/behavior', { params: { days } })).data,

  getCreatorOpportunities: async (limit = 8) =>
    (await api.get<CreatorOpportunitiesResponse>('/admin/analytics/creator-opportunities', { params: { limit } })).data,

  getCohortRetention: async (weeks = 8) =>
    (await api.get<CohortRetentionResponse>('/admin/analytics/cohorts', { params: { weeks } })).data,

  getUserAnalytics: async (days = 30) =>
    (await api.get<UserAnalyticsOverview>('/admin/analytics/users', { params: { days } })).data,

  getAnimeDiscoveryAnalytics: async (days = 30) =>
    (await api.get<AnimeDiscoveryAnalytics>('/admin/analytics/discovery', { params: { days } })).data,

  getSearchAnalytics: async (days = 30) =>
    (await api.get<SearchAnalyticsResponse>('/admin/analytics/search', { params: { days } })).data,

  getUserBehaviourAnalytics: async (days = 30) =>
    (await api.get<UserBehaviourAnalyticsResponse>('/admin/analytics/behaviour', { params: { days } })).data,

  getDynamicFunnel: async (days = 30, name = 'Discovery to Completion') =>
    (await api.get<DynamicFunnelResponse>('/admin/analytics/funnel', { params: { name, days } })).data,

  getUserInterestIntelligence: async (days = 30, min_cohort = 5) =>
    (await api.get<UserInterestIntelligenceResponse>('/admin/analytics/interests', { params: { days, min_cohort } })).data,

  getDeviceTelemetryAnalytics: async (days = 30, userId?: number | null) =>
    (await api.get<DeviceTelemetryAnalytics>('/admin/analytics/telemetry', {
      params: { days, user_id: userId ?? undefined },
    })).data,

  getPerformanceAnalytics: async (days = 30) =>
    (await api.get<PerformanceAnalyticsResponse>('/admin/analytics/performance', { params: { days } })).data,

  getErrorMonitoring: async (days = 30) =>
    (await api.get<ErrorMonitoringResponse>('/admin/analytics/errors', { params: { days } })).data,

  getContentIntelligence: async () =>
    (await api.get<ContentIntelligenceResponse>('/admin/analytics/content-intelligence')).data,

  getSessionExplorer: async (page = 1, per_page = 25) =>
    (await api.get<SessionExplorerResponse>('/admin/analytics/sessions', { params: { page, per_page } })).data,

  getAutomatedInsights: async (days = 30) =>
    (await api.get<AutomatedInsightsEngineResponse>('/admin/analytics/automated-insights', { params: { days } })).data,

  purgeExpiredTelemetry: async (retention_days = 90) =>
    (await api.post<RetentionPurgeResponse>('/admin/analytics/retention/purge', null, { params: { retention_days } })).data,

  exportAnalytics: async (format: 'csv' | 'json' = 'csv') => {
    if (format === 'json') {
      const res = await api.get('/admin/analytics/export', { params: { format: 'json' } });
      const blob = new Blob([JSON.stringify(res.data, null, 2)], { type: 'application/json' });
      const url = window.URL.createObjectURL(blob);
      const a = document.createElement('a');
      a.href = url;
      a.download = `anitrack_analytics_${new Date().toISOString().slice(0, 10)}.json`;
      document.body.appendChild(a);
      a.click();
      a.remove();
      window.URL.revokeObjectURL(url);
      return;
    }
    const res = await api.get('/admin/analytics/export', { params: { format: 'csv' }, responseType: 'blob' });
    const url = window.URL.createObjectURL(new Blob([res.data], { type: 'text/csv' }));
    const a = document.createElement('a');
    a.href = url;
    a.download = `anitrack_analytics_${new Date().toISOString().slice(0, 10)}.csv`;
    document.body.appendChild(a);
    a.click();
    a.remove();
    window.URL.revokeObjectURL(url);
  },

  listAnime: async (params: {
    q?: string;
    filter_by?: string;
    genre?: string;
    sort_by?: string;
    page?: number;
    per_page?: number;
  }) => (await api.get<AdminAnimePagination>('/admin/anime', { params })).data,

  listGenres: async () =>
    (await api.get<Array<{ genre: string; count: number }>>('/admin/anime/genres')).data,

  previewRail: async (params: { genre?: string; tags?: string; limit?: number }) =>
    (
      await api.get<{
        items: Array<{
          id: number;
          title_romaji: string;
          title_english?: string;
          cover_image_large?: string;
          avg_score?: number;
          genres?: string[];
        }>;
        total: number;
      }>('/anime', {
        params: {
          genre: params.genre || undefined,
          tags: params.tags || undefined,
          per_page: params.limit ?? 5,
        },
      })
    ).data,

  searchOnlineCatalog: async (q: string, per_page: number = 8) =>
    (
      await api.get<{
        items: Array<{
          id: number;
          anilist_id?: number;
          title_romaji: string;
          title_english?: string;
          cover_image_large?: string;
          banner_image?: string;
          format?: string;
          season_year?: number;
          episodes?: number;
          status?: string;
          avg_score?: number;
          popularity?: number;
        }>;
        total: number;
      }>('/search', {
        params: { q, per_page },
      })
    ).data,

  getAnimeDetail: async (id: number) =>
    (await api.get<AnimeDetail>(`/admin/anime/${id}`)).data,

  createCustomAnime: async (payload: Record<string, unknown>) =>
    (await api.post<AnimeDetail>('/admin/anime', payload)).data,

  updateAnime: async (id: number, payload: Record<string, unknown>) =>
    (await api.patch<AnimeDetail>(`/admin/anime/${id}`, payload)).data,

  deleteAnime: async (id: number) => {
    await api.delete(`/admin/anime/${id}`);
  },

  bulkDeleteAnime: async (ids: number[]) =>
    (await api.post<BulkDeleteResponse>('/admin/anime/bulk-delete', { ids })).data,

  restoreAnime: async (id: number) =>
    (await api.post<AdminAnimeRow>(`/admin/anime/${id}/restore`)).data,

  importAniList: async (anilist_id: number) =>
    (await api.post<AnimeDetail>('/admin/anime/import', { anilist_id })).data,

  bulkImportAniList: async (anilist_ids: number[]) =>
    (await api.post<BulkImportResponse>('/admin/anime/bulk-import', { anilist_ids })).data,

  repairMissingAssets: async (limit = 10) =>
    (await api.post<{ scanned: number; repaired: number }>('/admin/anime/repair-assets', null, {
      params: { limit },
    })).data,

  startCatalogReverify: async (payload: { mode?: string; max_rpm?: number; target_ids?: number[] } = {}) =>
    (await api.post<{ status: string; progress: any }>('/admin/catalog/reverify/start', payload)).data,

  getCatalogReverifyStatus: async () =>
    (await api.get<any>('/admin/catalog/reverify/status')).data,

  stopCatalogReverify: async () =>
    (await api.post<{ status: string; progress: any }>('/admin/catalog/reverify/stop')).data,

  getAnimeCacheStatus: async (animeId: number) =>
    (await api.get<AnimeCacheAuditStatus>(`/admin/anime/${animeId}/cache-status`)).data,

  catchEverything: async (animeId: number) =>
    (await api.post<AnimeCacheAuditStatus>(`/admin/anime/${animeId}/catch-everything`)).data,

  getAnimeRelations: async (animeId: number) =>
    (await api.get<AnimeRelationItem[]>(`/admin/anime/${animeId}/relations`)).data,

  addAnimeRelation: async (animeId: number, payload: AnimeRelationItem) =>
    (await api.post<AnimeRelationItem[]>(`/admin/anime/${animeId}/relations`, payload)).data,

  updateAnimeRelation: async (animeId: number, index: number, payload: AnimeRelationItem) =>
    (await api.put<AnimeRelationItem[]>(`/admin/anime/${animeId}/relations/${index}`, payload)).data,

  deleteAnimeRelation: async (animeId: number, index: number) =>
    (await api.delete<AnimeRelationItem[]>(`/admin/anime/${animeId}/relations/${index}`)).data,

  refreshAnimeMetrics: async (animeId: number) =>
    (await api.post<AnimeCacheAuditStatus>(`/admin/anime/${animeId}/refresh-metrics`)).data,

  upsertEpisode: async (animeId: number, payload: Record<string, unknown>) =>
    (await api.post<EpisodeItem>(`/admin/anime/${animeId}/episodes`, payload)).data,

  deleteEpisode: async (animeId: number, episodeId: number) => {
    await api.delete(`/admin/anime/${animeId}/episodes/${episodeId}`);
  },

  addStreamingLink: async (animeId: number, payload: StreamingLinkUpsertItem) =>
    (await api.post<StreamingLinkItem>(`/admin/anime/${animeId}/streaming-links`, payload)).data,

  upsertAnimeStreamingLinks: async (animeId: number, links: StreamingLinkUpsertItem[]) =>
    (await api.put<StreamingLinkItem[]>(`/anime/${animeId}/streaming-links`, { links })).data,

  deleteStreamingLink: async (animeId: number, linkId: number) => {
    await api.delete(`/admin/anime/${animeId}/streaming-links/${linkId}`);
  },

  getAnimeAudioTracks: async (animeId: number) =>
    (await api.get<AnimeAudioTrackItem[]>(`/anime/${animeId}/audio-tracks`)).data,

  replaceAnimeAudioTracks: async (animeId: number, tracks: AnimeAudioTrackUpsertItem[]) =>
    (await api.put<AnimeAudioTrackItem[]>(`/anime/${animeId}/audio-tracks`, { tracks })).data,

  updateAnimeContinuation: async (animeId: number, payload: MangaContinuationPayload) =>
    (await api.put<AnimeDetail>(`/anime/${animeId}/continuation`, payload)).data,

  syncCatalogTags: async () =>
    (await api.post<{ synced_count: number }>('/anime/tags/sync')).data,

  getAnimeImages: async (animeId: number) =>
    (await api.get<AnimeImageItem[]>(`/admin/anime/${animeId}/images`)).data,

  addAnimeImage: async (
    animeId: number,
    payload: { image_url: string; image_type?: string; caption?: string }
  ) => (await api.post<AnimeImageItem>(`/admin/anime/${animeId}/images`, payload)).data,

  deleteAnimeImage: async (animeId: number, imageId: number) => {
    await api.delete(`/admin/anime/${animeId}/images/${imageId}`);
  },

  listCurations: async (surface?: string, includeDeleted?: boolean) =>
    (
      await api.get<EditorialCurationItem[]>('/admin/curations', {
        params: {
          ...(surface ? { surface } : {}),
          ...(includeDeleted ? { include_deleted: true } : {}),
        },
      })
    ).data,

  createCuration: async (payload: Record<string, unknown>) =>
    (await api.post<EditorialCurationItem>('/admin/curations', payload)).data,

  updateCuration: async (id: number, payload: EditorialCurationUpdatePayload) =>
    (await api.patch<EditorialCurationItem>(`/admin/curations/${id}`, payload)).data,

  deleteCuration: async (id: number) => {
    await api.delete(`/admin/curations/${id}`);
  },

  bulkDeleteCurations: async (ids: number[]) =>
    (await api.post<BulkDeleteResponse>('/admin/curations/bulk-delete', { ids })).data,

  restoreCuration: async (id: number) =>
    (await api.post<EditorialCurationItem>(`/admin/curations/${id}/restore`)).data,

  getHallOfFame: async (era?: string) =>
    (await api.get<AdminHallOfFameResponse>('/admin/hall-of-fame', { params: era ? { era } : {} })).data,

  setHallOfFameSlot: async (payload: AdminHallOfFameSlotUpdate) =>
    (await api.post<AdminHallOfFameResponse>('/admin/hall-of-fame/slot', payload)).data,

  clearHallOfFameSlot: async (curationId: number, era: string) =>
    (await api.delete<AdminHallOfFameResponse>(`/admin/hall-of-fame/slot/${curationId}`, { params: { era } })).data,

  listTournaments: async () =>
    (await api.get<import('../types/admin').AdminTournamentItem[]>('/admin/tournaments')).data,

  createTournament: async (payload: import('../types/admin').AdminTournamentUpsertPayload) =>
    (await api.post<import('../types/admin').AdminTournamentItem>('/admin/tournaments', payload)).data,

  updateTournament: async (
    tournamentId: string,
    payload: import('../types/admin').AdminTournamentUpsertPayload
  ) =>
    (await api.patch<import('../types/admin').AdminTournamentItem>(`/admin/tournaments/${tournamentId}`, payload)).data,

  activateTournament: async (tournamentId: string) =>
    (await api.post<import('../types/admin').AdminTournamentItem>(`/admin/tournaments/${tournamentId}/activate`)).data,

  resetTournamentVotes: async (tournamentId: string) =>
    (await api.post<import('../types/admin').AdminTournamentItem>(`/admin/tournaments/${tournamentId}/reset-votes`)).data,

  deleteTournament: async (tournamentId: string) => {
    await api.delete(`/admin/tournaments/${tournamentId}`);
  },

  getPermissionsCatalog: async () =>
    (await api.get<AdminPermissionsCatalog>('/admin/permissions')).data,

  listUsers: async (params: { q?: string; role?: string; page?: number; per_page?: number }) =>
    (await api.get<AdminUserPagination>('/admin/users', { params })).data,

  createUser: async (payload: AdminUserCreatePayload) =>
    (await api.post<AdminUserItem>('/admin/users', payload)).data,

  updateUserRole: async (userId: number, role: string) =>
    (await api.patch<AdminUserItem>(`/admin/users/${userId}/role`, { role })).data,

  updateUserPermissions: async (userId: number, permissions: string[] | null) =>
    (await api.patch<AdminUserItem>(`/admin/users/${userId}/permissions`, { permissions })).data,

  updateUserStatus: async (userId: number, is_active: boolean) =>
    (await api.patch<AdminUserItem>(`/admin/users/${userId}/status`, { is_active })).data,

  getUserInsights: async (userId: number) =>
    (await api.get<UserBehaviorInsights>(`/admin/users/${userId}/insights`)).data,

  getUserTimeline: async (userId: number, limit = 50) =>
    (await api.get<UserTimelineResponse>(`/admin/users/${userId}/timeline`, { params: { limit } })).data,

  getRawBehaviorEvents: async (params: {
    q?: string;
    category?: string;
    event_name?: string;
    device_class?: string;
    platform?: string;
    user_id?: number;
    page?: number;
    per_page?: number;
  }) => (await api.get<RawBehaviorEventsResponse>('/admin/analytics/raw-events', { params })).data,

  getDeviceEnvironmentStats: async (window_days = 30, userId?: number | null) =>
    (await api.get<DeviceEnvironmentStats>('/admin/analytics/device-stats', {
      params: { window_days, user_id: userId ?? undefined },
    })).data,

  bulkUserAction: async (ids: number[], action: 'activate' | 'suspend' | 'delete') =>
    (await api.post<AdminBulkActionResponse>('/admin/users/bulk-action', { ids, action })).data,

  listRatings: async (params: { q?: string; user_id?: number; page?: number; per_page?: number }) =>
    (await api.get<AdminRatingPagination>('/admin/ratings', { params })).data,

  deleteRating: async (ratingId: number) => {
    await api.delete(`/admin/ratings/${ratingId}`);
  },

  bulkDeleteRatings: async (ids: number[]) =>
    (await api.post<BulkDeleteResponse>('/admin/ratings/bulk-delete', { ids })).data,

  listAuditLogs: async (params: { action?: string; target_type?: string; page?: number; per_page?: number }) =>
    (await api.get<AdminAuditLogPagination>('/admin/audit-logs', { params })).data,

  getServerLogs: async (params?: {
    level?: string;
    search?: string;
    limit?: number;
    log_type?: 'app' | 'error';
  }) => (await api.get<ServerLogsResponse>('/admin/server-logs', { params })).data,

  downloadServerLog: async (logType: 'app' | 'error' = 'app') => {
    const res = await api.get('/admin/server-logs/download', {
      params: { log_type: logType },
      responseType: 'blob',
    });
    const url = window.URL.createObjectURL(new Blob([res.data], { type: 'text/plain' }));
    const a = document.createElement('a');
    a.href = url;
    a.download = `anitrack_${logType}_${new Date().toISOString().slice(0, 10)}.log`;
    document.body.appendChild(a);
    a.click();
    a.remove();
    window.URL.revokeObjectURL(url);
  },

  listSyncLogs: async (limit = 25) =>
    (await api.get<SyncLogItem[]>('/admin/sync/logs', { params: { limit } })).data,

  listSourceLogs: async (params?: {
    source?: string;
    status?: string;
    search?: string;
    cached?: boolean;
    page?: number;
    page_size?: number;
  }) => (await api.get<SourceLogPagination>('/admin/source-logs', { params })).data,

  getSourcesHealth: async () =>
    (await api.get<SourceHealthResponse>('/admin/sources/health')).data,

  resetSourceBreaker: async (source: string) =>
    (await api.post<{ success: boolean; message: string }>(`/admin/sources/${source}/reset-breaker`)).data,

  getApiEndpoints: async () =>
    (await api.get<ApiEndpointCatalogResponse>('/admin/api-telemetry/endpoints')).data,

  getApiQueryLogs: async (params?: {
    endpoint?: string;
    status?: string;
    search?: string;
    min_latency_ms?: number;
    sort_by?: string;
    sort_dir?: 'asc' | 'desc';
    page?: number;
    page_size?: number;
  }) => (await api.get<ApiQueryLogPagination>('/admin/api-telemetry/queries', { params })).data,

  getSecurityIncidents: async (params?: { severity?: string; status?: string }) =>
    (await api.get<SecurityIncidentPagination>('/admin/security/incidents', { params })).data,

  getSecurityIncidentDetail: async (incidentId: string) =>
    (await api.get<SecurityIncidentItem>(`/admin/security/incidents/${incidentId}`)).data,

  quarantineIncident: async (incidentId: string) =>
    (await api.post<QuarantineIpResponse>(`/admin/security/incidents/${incidentId}/quarantine`)).data,

  quarantineIp: async (ip: string, reason?: string) =>
    (await api.post<QuarantineIpResponse>('/admin/security/quarantine', { ip, reason })).data,

  unquarantineIp: async (ip: string) =>
    (await api.delete<QuarantineIpResponse>(`/admin/security/quarantine/${encodeURIComponent(ip)}`)).data,

  getThreatIntelOverview: async () =>
    (await api.get<ThreatIntelOverview>('/admin/security/threat-intel/overview')).data,

  getThreatActors: async (params?: {
    risk_level?: string;
    infra_type?: string;
    search?: string;
    quarantined_only?: boolean;
    page?: number;
    page_size?: number;
  }) => (await api.get<ThreatActorPagination>('/admin/security/threat-intel/actors', { params })).data,

  getThreatActorDetail: async (ip: string) =>
    (await api.get<ThreatActorItem>(`/admin/security/threat-intel/actors/${encodeURIComponent(ip)}`)).data,

  updateAutoQuarantineRules: async (payload: { enabled: boolean; threshold: number }) =>
    (await api.post<{ auto_quarantine_enabled: boolean; auto_quarantine_threshold: number }>(
      '/admin/security/threat-intel/auto-quarantine-rules',
      payload
    )).data,

  triggerSync: async (job: 'all' | 'trending' | 'airing' | 'metadata') =>
    (await api.post<{ message: string; status: string }>('/admin/sync/trigger', { job })).data,

  listSettings: async () =>
    (await api.get<SystemSettingItem[]>('/admin/settings')).data,

  updateSetting: async (key: string, value: unknown) =>
    (await api.patch<SystemSettingItem>(`/admin/settings/${key}`, { value })).data,

  getStorageConfig: async () =>
    (await api.get<StorageConfig>('/admin/storage/config')).data,

  updateStorageConfig: async (payload: StorageConfig) =>
    (await api.post<StorageConfig>('/admin/storage/config', payload)).data,

  testStorageConnection: async (payload: StorageTestRequest) =>
    (await api.post<StorageTestResponse>('/admin/storage/test', payload)).data,

  getStorageStats: async () =>
    (await api.get<StorageStats>('/admin/storage/stats')).data,

  triggerStorageBatchCache: async (params: { limit?: number; force_refresh?: boolean } = {}) =>
    (await api.post<StorageBatchCacheResponse>('/admin/storage/cache-batch', params)).data,

  startStorageBackfill: async (payload: StorageBackfillStartRequest = {}) =>
    (await api.post<StorageBackfillStatusResponse>('/admin/storage/backfill/start', payload)).data,

  stopStorageBackfill: async () =>
    (await api.post<StorageBackfillStatusResponse>('/admin/storage/backfill/stop')).data,

  getStorageBackfillStatus: async () =>
    (await api.get<StorageBackfillStatusResponse>('/admin/storage/backfill/status')).data,

  getAuthSecurityConfig: async () =>
    (await api.get<AuthSecurityConfig>('/admin/auth-security/config')).data,

  updateAuthSecurityConfig: async (payload: AuthSecurityConfig) =>
    (await api.post<AuthSecurityConfig>('/admin/auth-security/config', payload)).data,

  testEmailDelivery: async (payload: AuthSecurityTestEmailRequest) =>
    (await api.post<AuthSecurityTestEmailResponse>('/admin/auth-security/test-email', payload)).data,

  testSmsDelivery: async (payload: AuthSecurityTestSmsRequest) =>
    (await api.post<ServiceVerificationProbeResponse>('/admin/auth-security/test-sms', payload)).data,

  testOAuthConnectivity: async (payload: AuthSecurityTestOAuthRequest) =>
    (await api.post<ServiceVerificationProbeResponse>('/admin/auth-security/test-oauth', payload)).data,

  getServiceVerificationOverview: async (hours = 24) =>
    (
      await api.get<ServiceVerificationOverviewResponse>('/admin/service-verification/overview', {
        params: { hours },
      })
    ).data,

  runServiceLiveChecks: async () =>
    (await api.post<ServiceHealthCheckAllResponse>('/admin/service-verification/check-all')).data,

  getServiceDeliveryLogs: async (params: {
    service_type?: string;
    status?: string;
    search?: string;
    page?: number;
    per_page?: number;
  }) =>
    (
      await api.get<ServiceDeliveryLogPagination>('/admin/service-verification/logs', {
        params,
      })
    ).data,

  getAuthSecurityStats: async () =>
    (await api.get<AuthSecurityStats>('/admin/auth-security/stats')).data,

  getRedisConfig: async () =>
    (await api.get<RedisConfigResponse>('/admin/redis/config')).data,

  updateRedisConfig: async (payload: RedisConfigPayload) =>
    (await api.post<RedisConfigResponse>('/admin/redis/config', payload)).data,

  testRedisConnection: async (payload: RedisTestRequest) =>
    (await api.post<RedisTestResponse>('/admin/redis/test', payload)).data,

  getRedisStats: async () =>
    (await api.get<RedisStatsResponse>('/admin/redis/stats')).data,



  broadcastWebhook: async (payload: {
    title: string;
    message: string;
    anime_id?: number | null;
    target_platforms?: string[];
    embed_color?: string;
    test_mode?: boolean;
  }) =>
    (
      await api.post<{
        message: string;
        results: { platform: string; status: string; detail: string }[];
      }>('/admin/webhooks/broadcast', payload)
    ).data,

  downloadBackup: async () => {
    const res = await api.post('/admin/backup', null, { responseType: 'blob' });
    const url = window.URL.createObjectURL(new Blob([res.data]));
    const a = document.createElement('a');
    a.href = url;
    a.download = `anitrack_backup_${new Date().toISOString().slice(0, 10)}.db`;
    document.body.appendChild(a);
    a.click();
    a.remove();
    window.URL.revokeObjectURL(url);
  },

  getBackups: async () =>
    (await api.get<{ backups: BackupSnapshotItem[] }>('/admin/backups')).data,

  createManagedBackup: async () =>
    (await api.post<BackupSnapshotItem>('/admin/backups/create')).data,

  getDatabaseIntegrity: async () =>
    (await api.get<BackupIntegrityResponse>('/admin/backups/integrity')).data,

  downloadNamedBackup: async (filename: string) => {
    const res = await api.get(`/admin/backups/${filename}/download`, { responseType: 'blob' });
    const url = window.URL.createObjectURL(new Blob([res.data]));
    const a = document.createElement('a');
    a.href = url;
    a.download = filename;
    document.body.appendChild(a);
    a.click();
    a.remove();
    window.URL.revokeObjectURL(url);
  },

  listCommunityPosts: async (params: {
    post_type?: 'news' | 'social';
    sort?: string;
    q?: string;
    status?: string;
    page?: number;
    per_page?: number;
  }) => (await api.get<CommunityPostPagination>('/community/posts', { params })).data,

  createCommunityPost: async (payload: Record<string, unknown>) =>
    (await api.post<CommunityPostCard>('/community/posts', payload)).data,

  updateCommunityPost: async (postId: number, payload: Record<string, unknown>) =>
    (await api.patch<CommunityPostCard>(`/community/posts/${postId}`, payload)).data,

  reviewCommunityPost: async (postId: number, payload: { action: 'approve' | 'reject'; review_notes?: string }) =>
    (await api.post<CommunityPostCard>(`/admin/community/posts/${postId}/review`, payload)).data,

  deleteCommunityPost: async (postId: number) => {
    await api.delete(`/community/posts/${postId}`);
  },

  bulkDeleteCommunityPosts: async (ids: number[]) =>
    (await api.post<BulkDeleteResponse>('/admin/community/posts/bulk-delete', { ids })).data,

  uploadPostImage: async (file: File) => {
    const fd = new FormData();
    fd.append('file', file);
    const { data } = await api.post<{ url: string }>('/uploads/images', fd);
    return data.url;
  },

  uploadPostMedia: async (file: File) => {
    const fd = new FormData();
    fd.append('file', file);
    const { data } = await api.post<{ url: string; filename: string; size: number; content_type: string }>(
      '/uploads/media',
      fd
    );
    return data;
  },

  listMediaLibrary: async (params?: { q?: string; media_type?: string; limit?: number; offset?: number }) => {
    const { data } = await api.get<{
      items: Array<{
        id: string;
        filename: string;
        url: string;
        size: number;
        created_at: number;
        extension: string;
        type: 'image' | 'video' | 'audio';
      }>;
      total: number;
      limit: number;
      offset: number;
    }>('/uploads/media-library', { params });
    return data;
  },

  listReports: async (params?: {
    category?: string;
    status?: string;
    severity?: string;
    target_type?: string;
    search?: string;
    page?: number;
    per_page?: number;
  }) => (await api.get<AdminUserReportPagination>('/admin/reports', { params })).data,

  getReportDetail: async (reportId: number) =>
    (await api.get<AdminUserReportItem>(`/admin/reports/${reportId}`)).data,

  updateReport: async (
    reportId: number,
    payload: {
      status?: string;
      severity?: string;
      assigned_admin_id?: number | null;
      admin_notes?: string | null;
      resolution_summary?: string | null;
    }
  ) => (await api.patch<AdminUserReportItem>(`/admin/reports/${reportId}`, payload)).data,

  getNotificationStats: async () =>
    (await api.get<AdminNotificationStats>('/admin/notifications/stats')).data,

  broadcastNotification: async (payload: AdminNotificationBroadcastPayload) =>
    (await api.post<AdminNotificationBroadcastResponse>('/admin/notifications/broadcast', payload)).data,

  dispatchNotificationsNow: async () =>
    (await api.post<AdminNotificationDispatchResult>('/admin/notifications/dispatch')).data,
};

// ==========================================
// CONTENT STUDIO API CLIENT
// ==========================================

export const contentStudioApi = {
  getOverview: async (): Promise<ContentStudioOverviewStats> => {
    const res = await api.get<ContentStudioOverviewStats>('/content-studio/overview');
    return res.data;
  },

  listOpportunities: async (params?: {
    status?: string;
    sort?: string;
    limit?: number;
  }): Promise<ContentOpportunity[]> => {
    const res = await api.get<OpportunityListResponse | ContentOpportunity[]>('/content-studio/opportunities', {
      params,
    });
    if (Array.isArray(res.data)) return res.data;
    if (res.data && 'items' in res.data) return res.data.items;
    return [];
  },

  getOpportunity: async (id: number): Promise<ContentOpportunity | null> => {
    const res = await api.get<ContentOpportunity>(`/content-studio/opportunities/${id}`);
    return res.data;
  },

  updateOpportunityStatus: async (
    id: number,
    status: OpportunityStatus
  ): Promise<ContentOpportunity> => {
    const res = await api.patch<ContentOpportunity>(`/content-studio/opportunities/${id}/status`, {
      status,
    });
    return res.data;
  },

  triggerOpportunityScan: async (): Promise<{ scanned: number; new_opportunities: number }> => {
    const res = await api.post<{ scanned: number; new_opportunities: number }>(
      '/content-studio/opportunities/scan'
    );
    return res.data;
  },

  researchTopic: async (payload: {
    query: string;
    source_names?: string[];
    opportunity_id?: number;
  }): Promise<ContentResearchRecord[]> => {
    const res = await api.post<ResearchListResponse | ContentResearchRecord[] | Record<string, unknown>>(
      '/content-studio/research',
      payload
    );
    if (Array.isArray(res.data)) return res.data;
    if (res.data && typeof res.data === 'object' && 'items' in res.data && Array.isArray((res.data as ResearchListResponse).items)) {
      return (res.data as ResearchListResponse).items;
    }
    return [];
  },

  listResearchRecords: async (opportunityId?: number): Promise<ContentResearchRecord[]> => {
    const res = await api.get<ResearchListResponse | ContentResearchRecord[]>('/content-studio/research', {
      params: opportunityId ? { opportunity_id: opportunityId } : undefined,
    });
    if (Array.isArray(res.data)) return res.data;
    if (res.data && 'items' in res.data) return res.data.items;
    return [];
  },

  extractFindings: async (researchId: number): Promise<ResearchFindingItem[]> => {
    const res = await api.post<ResearchFindingItem[]>(`/content-studio/research/${researchId}/extract`);
    return res.data;
  },

  rankTitles: async (payload: {
    topic: string;
    platform?: string;
    audience?: string;
  }): Promise<RankedTitleItem[]> => {
    const res = await api.post<RankedTitleItem[]>('/content-studio/titles/rank', payload);
    return res.data;
  },

  generateContent: async (payload: {
    opportunity_id?: number;
    topic: string;
    platform: ContentPlatform;
    audience?: string;
    tone?: string;
    include_spoilers?: boolean;
    research_context?: string;
  }): Promise<GeneratedContentItem> => {
    const res = await api.post<GeneratedContentItem>('/content-studio/generate', payload);
    return res.data;
  },

  repurposeContent: async (
    contentId: number,
    targetPlatforms: ContentPlatform[]
  ): Promise<GeneratedContentItem[]> => {
    const res = await api.post<GeneratedContentItem[]>(
      `/content-studio/content/${contentId}/repurpose`,
      { target_platforms: targetPlatforms }
    );
    return res.data;
  },

  listDrafts: async (params?: {
    status?: string;
    platform?: string;
    q?: string;
    page?: number;
    per_page?: number;
  }): Promise<GeneratedContentItem[]> => {
    const res = await api.get<DraftListResponse | GeneratedContentItem[]>('/content-studio/drafts', {
      params,
    });
    if (Array.isArray(res.data)) return res.data;
    if (res.data && 'items' in res.data) return res.data.items;
    return [];
  },

  getDraft: async (id: number): Promise<GeneratedContentItem | null> => {
    const res = await api.get<GeneratedContentItem>(`/content-studio/drafts/${id}`);
    return res.data;
  },

  createDraft: async (payload: Partial<GeneratedContentItem>): Promise<GeneratedContentItem> => {
    const res = await api.post<GeneratedContentItem>('/content-studio/drafts', payload);
    return res.data;
  },

  updateDraft: async (
    id: number,
    payload: Partial<GeneratedContentItem>
  ): Promise<GeneratedContentItem> => {
    const res = await api.patch<GeneratedContentItem>(`/content-studio/drafts/${id}`, payload);
    return res.data;
  },

  deleteDraft: async (id: number): Promise<void> => {
    await api.delete(`/content-studio/drafts/${id}`);
  },

  getDraftVersions: async (id: number): Promise<GeneratedContentItem[]> => {
    const res = await api.get<GeneratedContentItem[]>(`/content-studio/drafts/${id}/versions`);
    return res.data;
  },

  listSchedule: async (params?: {
    month?: string;
    start_date?: string;
    end_date?: string;
  }): Promise<ContentScheduleItem[]> => {
    const res = await api.get<ScheduleListResponse | ContentScheduleItem[]>('/content-studio/schedule', {
      params,
    });
    if (Array.isArray(res.data)) return res.data;
    if (res.data && 'items' in res.data) return res.data.items;
    return [];
  },

  createScheduleItem: async (payload: {
    content_id: number;
    scheduled_for: string;
    platform: ContentPlatform;
    notes?: string;
  }): Promise<ContentScheduleItem> => {
    const res = await api.post<ContentScheduleItem>('/content-studio/schedule', payload);
    return res.data;
  },

  updateScheduleItem: async (
    id: number,
    payload: Partial<ContentScheduleItem>
  ): Promise<ContentScheduleItem> => {
    const res = await api.patch<ContentScheduleItem>(`/content-studio/schedule/${id}`, payload);
    return res.data;
  },

  deleteScheduleItem: async (id: number): Promise<void> => {
    await api.delete(`/content-studio/schedule/${id}`);
  },

  getPerformanceMetrics: async (params?: {
    days?: number;
    platform?: string;
  }): Promise<PerformanceMetricsResponse> => {
    const queryParams: Record<string, unknown> = {};
    if (params?.platform) queryParams.platform = params.platform;
    if (params?.days && params.days > 0) {
      queryParams.from_date = new Date(Date.now() - params.days * 86_400_000).toISOString();
    }
    const res = await api.get<PerformanceMetricsResponse | ContentPerformanceMetric[]>(
      '/content-studio/performance',
      { params: queryParams }
    );
    if (!Array.isArray(res.data) && res.data && 'aggregates' in res.data) {
      return res.data;
    }
    const items = Array.isArray(res.data) ? res.data : [];
    const totalViews = items.reduce((acc, m) => acc + (m.views || 0), 0);
    const avgRetention =
      items.length > 0
        ? Number((items.reduce((acc, m) => acc + (m.retention_rate || 0), 0) / items.length).toFixed(1))
        : 0;
    const avgCtr =
      items.length > 0
        ? Number((items.reduce((acc, m) => acc + (m.ctr || 0), 0) / items.length).toFixed(1))
        : 0;
    const avgEngagement =
      items.length > 0
        ? Number((items.reduce((acc, m) => acc + (m.engagement_rate || 0), 0) / items.length).toFixed(1))
        : 0;
    const platformBreakdown: Record<string, { views: number; engagement_rate: number; count: number }> = {};
    for (const m of items) {
      const p = m.platform || 'unknown';
      const cur = platformBreakdown[p] || { views: 0, engagement_rate: 0, count: 0 };
      const nextCount = cur.count + 1;
      platformBreakdown[p] = {
        views: cur.views + (m.views || 0),
        engagement_rate: Number(
          (((cur.engagement_rate * cur.count) + (m.engagement_rate || 0)) / nextCount).toFixed(1)
        ),
        count: nextCount,
      };
    }
    return {
      items,
      aggregates: {
        total_views: totalViews,
        avg_retention_rate: avgRetention,
        avg_ctr: avgCtr,
        avg_engagement_rate: avgEngagement,
        platform_breakdown: platformBreakdown,
        style_performance: {},
      },
    };
  },

  recordPerformanceMetric: async (
    payload: Partial<ContentPerformanceMetric>
  ): Promise<ContentPerformanceMetric> => {
    const res = await api.post<ContentPerformanceMetric>('/content-studio/performance', payload);
    return res.data;
  },

  getSettings: async (): Promise<ContentStudioSettings> => {
    const res = await api.get<ContentStudioSettings>('/content-studio/settings');
    return res.data;
  },

  updateSettings: async (payload: Partial<ContentStudioSettings>): Promise<ContentStudioSettings> => {
    const res = await api.patch<ContentStudioSettings>('/content-studio/settings', payload);
    return res.data;
  },

  testLlmConnection: async (
    payload: ContentStudioTestLlmRequest
  ): Promise<ContentStudioTestLlmResponse> => {
    const res = await api.post<ContentStudioTestLlmResponse>(
      '/content-studio/settings/test-llm',
      payload
    );
    return res.data;
  },
};

