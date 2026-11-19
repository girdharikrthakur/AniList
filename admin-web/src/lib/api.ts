import axios from 'axios';
import { connectionStatus } from './connectionStatus';
import type {
  AdminAnalyticsOverview,
  AdminAnimePagination,
  AdminAuditLogPagination,
  AdminBulkActionResponse,
  AdminHallOfFameResponse,
  AdminHallOfFameSlotUpdate,
  AdminPermissionsCatalog,
  AdminRatingPagination,
  AdminUserCreatePayload,
  AdminUserItem,
  AdminUserPagination,
  AnimeDetail,
  AnimeImageItem,
  AnimeRelationItem,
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
  SyncLogItem,
  SourceHealthResponse,
  SourceLogPagination,
  SourceLogItem,
  ServerLogsResponse,
  StorageBatchCacheResponse,
  StorageConfig,
  StorageStats,
  StorageTestRequest,
  StorageTestResponse,
  AuthSecurityConfig,
  AuthSecurityTestEmailRequest,
  AuthSecurityTestEmailResponse,
  AuthSecurityStats,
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
} from '@/types/admin';

const TOKEN_KEY = 'anitrack_admin_token';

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

export const api = axios.create({
  baseURL: normalizedBaseUrl,
  timeout: 30000,
});

api.interceptors.request.use((config) => {
  const token = getStoredToken();
  if (token) {
    config.headers.Authorization = `Bearer ${token}`;
  }
  return config;
});

api.interceptors.response.use(
  (response) => {
    connectionStatus.setOffline(false);
    return response;
  },
  (error) => {
    if (!error.response) {
      connectionStatus.setOffline(true, 'Unable to connect to AniTrack server. Check your network or local server.');
    } else if (error.response.status >= 500) {
      const detail = error.response.data?.detail || `Internal server error (${error.response.status})`;
      connectionStatus.setOffline(true, detail);
    } else if (error.response.status === 401) {
      // Don't wipe token if on login attempt
      if (!error.config?.url?.includes('/auth/login')) {
        setStoredToken(null);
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

export async function loginAdmin(email: string, password: string): Promise<{ user: UserProfile; token: string }> {
  const { data } = await api.post('/auth/login', { email, password });
  const token = data.access_token as string;
  setStoredToken(token);
  const meRes = await api.get<UserProfile>('/auth/me');
  if (!ADMIN_STAFF_ROLES.has(meRes.data.role)) {
    setStoredToken(null);
    throw new Error('This account does not have Administrator or Staff privileges.');
  }
  return { user: meRes.data, token };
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

  getDeviceTelemetryAnalytics: async (days = 30) =>
    (await api.get<DeviceTelemetryAnalytics>('/admin/analytics/telemetry', { params: { days } })).data,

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
    sort_by?: string;
    page?: number;
    per_page?: number;
  }) => (await api.get<AdminAnimePagination>('/admin/anime', { params })).data,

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

  importAniList: async (anilist_id: number) =>
    (await api.post<AnimeDetail>('/admin/anime/import', { anilist_id })).data,

  bulkImportAniList: async (anilist_ids: number[]) =>
    (await api.post<BulkImportResponse>('/admin/anime/bulk-import', { anilist_ids })).data,

  repairMissingAssets: async (limit = 10) =>
    (await api.post<{ scanned: number; repaired: number }>('/admin/anime/repair-assets', null, {
      params: { limit },
    })).data,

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

  addStreamingLink: async (animeId: number, payload: { site: string; url: string; type?: string }) =>
    (await api.post<StreamingLinkItem>(`/admin/anime/${animeId}/streaming-links`, payload)).data,

  deleteStreamingLink: async (animeId: number, linkId: number) => {
    await api.delete(`/admin/anime/${animeId}/streaming-links/${linkId}`);
  },

  getAnimeImages: async (animeId: number) =>
    (await api.get<AnimeImageItem[]>(`/admin/anime/${animeId}/images`)).data,

  addAnimeImage: async (
    animeId: number,
    payload: { image_url: string; image_type?: string; caption?: string }
  ) => (await api.post<AnimeImageItem>(`/admin/anime/${animeId}/images`, payload)).data,

  deleteAnimeImage: async (animeId: number, imageId: number) => {
    await api.delete(`/admin/anime/${animeId}/images/${imageId}`);
  },

  listCurations: async (surface?: string) =>
    (await api.get<EditorialCurationItem[]>('/admin/curations', { params: surface ? { surface } : {} })).data,

  createCuration: async (payload: Record<string, unknown>) =>
    (await api.post<EditorialCurationItem>('/admin/curations', payload)).data,

  updateCuration: async (id: number, payload: EditorialCurationUpdatePayload) =>
    (await api.patch<EditorialCurationItem>(`/admin/curations/${id}`, payload)).data,

  deleteCuration: async (id: number) => {
    await api.delete(`/admin/curations/${id}`);
  },

  bulkDeleteCurations: async (ids: number[]) =>
    (await api.post<BulkDeleteResponse>('/admin/curations/bulk-delete', { ids })).data,

  getHallOfFame: async (era?: string) =>
    (await api.get<AdminHallOfFameResponse>('/admin/hall-of-fame', { params: era ? { era } : {} })).data,

  setHallOfFameSlot: async (payload: AdminHallOfFameSlotUpdate) =>
    (await api.post<AdminHallOfFameResponse>('/admin/hall-of-fame/slot', payload)).data,

  clearHallOfFameSlot: async (curationId: number, era: string) =>
    (await api.delete<AdminHallOfFameResponse>(`/admin/hall-of-fame/slot/${curationId}`, { params: { era } })).data,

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

  getDeviceEnvironmentStats: async (window_days = 30) =>
    (await api.get<DeviceEnvironmentStats>('/admin/analytics/device-stats', { params: { window_days } })).data,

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
    page?: number;
    page_size?: number;
  }) => (await api.get<SourceLogPagination>('/admin/source-logs', { params })).data,

  getSourcesHealth: async () =>
    (await api.get<SourceHealthResponse>('/admin/sources/health')).data,

  resetSourceBreaker: async (source: string) =>
    (await api.post<{ success: boolean; message: string }>(`/admin/sources/${source}/reset-breaker`)).data,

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

  getAuthSecurityConfig: async () =>
    (await api.get<AuthSecurityConfig>('/admin/auth-security/config')).data,

  updateAuthSecurityConfig: async (payload: AuthSecurityConfig) =>
    (await api.post<AuthSecurityConfig>('/admin/auth-security/config', payload)).data,

  testEmailDelivery: async (payload: AuthSecurityTestEmailRequest) =>
    (await api.post<AuthSecurityTestEmailResponse>('/admin/auth-security/test-email', payload)).data,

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

  listCommunityPosts: async (params: {
    post_type?: 'news' | 'social';
    sort?: string;
    q?: string;
    page?: number;
    per_page?: number;
  }) => (await api.get<CommunityPostPagination>('/community/posts', { params })).data,

  createCommunityPost: async (payload: Record<string, unknown>) =>
    (await api.post<CommunityPostCard>('/community/posts', payload)).data,

  updateCommunityPost: async (postId: number, payload: Record<string, unknown>) =>
    (await api.patch<CommunityPostCard>(`/community/posts/${postId}`, payload)).data,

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
};
