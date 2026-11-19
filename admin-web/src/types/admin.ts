export interface UserProfile {
  id: number;
  email: string;
  username: string;
  role: string;
  is_active: boolean;
  is_verified: boolean;
}

export interface AdminDashboardStats {
  total_anime: number;
  custom_anime: number;
  total_users: number;
  last_sync_at: string | null;
  last_sync_status: string;
  api_health: Record<string, string>;
  active_users: number;
  total_watchlist_items: number;
  total_ratings: number;
  missing_cover_count: number;
  missing_banner_count: number;
  total_episodes_count: number;
  curations_count: number;
  catalog_completeness_pct?: number;
  cache_hit_ratio_pct?: number;
  in_flight_requests?: number;
}

export interface TimeSeriesPoint {
  label: string;
  value: number;
}

export interface BreakdownItem {
  name: string;
  count: number;
}

export interface ZeroResultQueryItem {
  query: string;
  hits: number;
  last_searched_at: string;
}

export interface AdminAnalyticsOverview {
  stats: AdminDashboardStats;
  daily_signups: TimeSeriesPoint[];
  daily_ratings: TimeSeriesPoint[];
  format_breakdown: BreakdownItem[];
  top_genres: BreakdownItem[];
  zero_result_searches: ZeroResultQueryItem[];
}

export interface BehaviorFunnelStep {
  step: string;
  count: number;
  conversion_percent: number;
}

export interface DeviceBreakdownItem {
  device_class: string;
  events: number;
  errors: number;
  avg_dwell_seconds: number;
}

export interface FeatureAdoptionItem {
  feature: string;
  hits: number;
  unique_sessions: number;
}

export interface SearchCtrItem {
  query: string;
  searches: number;
  clicks: number;
  ctr_percent: number;
  avg_clicked_rank?: number | null;
}

export interface ActionableInsightItem {
  severity: 'high' | 'medium' | 'info';
  category: string;
  title: string;
  detail: string;
  metric_badge: string;
}

export interface BehaviorAnalyticsSummary {
  window_days: number;
  total_events: number;
  dau: number;
  wau: number;
  active_sessions: number;
  avg_session_minutes: number;
  recommendation_ctr_percent: number;
  error_events_count: number;
  watchlist_funnel: BehaviorFunnelStep[];
  post_editor_funnel: BehaviorFunnelStep[];
  device_breakdown: DeviceBreakdownItem[];
  feature_adoption: FeatureAdoptionItem[];
  search_intelligence: SearchCtrItem[];
  actionable_insights: ActionableInsightItem[];
}

export interface CreatorOpportunityItem {
  opportunity_id: string;
  opportunity_type: 'breakout_rising' | 'search_gap' | 'polarizing_debate' | 'hidden_gem';
  badge_label: string;
  title: string;
  hook_angle: string;
  opportunity_score: number;
  anime_id?: number | null;
  anime_title?: string | null;
  cover_image?: string | null;
  banner_image?: string | null;
  genres: string[];
  avg_score?: number | null;
  view_velocity_7d: number;
  avg_dwell_seconds: number;
  watchlist_adds_7d: number;
  completion_rate_percent: number;
  search_hits: number;
  recommended_formats: string[];
}

export interface CreatorOpportunitiesResponse {
  generated_at: string;
  peak_posting_window: string;
  peak_hour_utc?: number | null;
  audience_summary: string;
  opportunities: CreatorOpportunityItem[];
}

export interface LearnedAffinityItem {
  name: string;
  score: number;
  share_percent: number;
}

export interface UserBehaviorInsights {
  user_id?: number | null;
  username?: string | null;
  email?: string | null;
  lifecycle_tier: string;
  analytics_enabled: boolean;
  total_events: number;
  total_dwell_minutes: number;
  peak_hour_utc?: number | null;
  peak_window_label: string;
  preferred_device: string;
  top_genres: LearnedAffinityItem[];
  top_formats: LearnedAffinityItem[];
  top_eras: LearnedAffinityItem[];
  axis_scores: Record<string, number>;
  top_features: LearnedAffinityItem[];
  last_event_at?: string | null;
}

export interface UserTimelineEventItem {
  id: number;
  event_name: string;
  category: string;
  screen?: string | null;
  anime_id?: number | null;
  anime_title?: string | null;
  post_id?: number | null;
  duration_ms?: number | null;
  device_class?: string | null;
  platform?: string | null;
  properties_json?: string | null;
  created_at: string;
}

export interface UserTimelineResponse {
  user_id: number;
  total_events_returned: number;
  events: UserTimelineEventItem[];
}

export interface RawBehaviorEventItem {
  id: number;
  user_id?: number | null;
  username?: string | null;
  session_id: string;
  device_id?: string | null;
  event_name: string;
  category: string;
  screen?: string | null;
  anime_id?: number | null;
  anime_title?: string | null;
  post_id?: number | null;
  duration_ms?: number | null;
  value?: number | null;
  device_class?: string | null;
  platform?: string | null;
  properties_json?: string | null;
  client_timestamp?: string | null;
  created_at: string;
}

export interface RawBehaviorEventsResponse {
  total: number;
  page: number;
  per_page: number;
  total_pages: number;
  items: RawBehaviorEventItem[];
}

export interface DeviceEnvironmentStats {
  total_events_sample: number;
  device_breakdown: Record<string, number>;
  platform_breakdown: Record<string, number>;
  hourly_distribution: Record<string, number>;
  top_screens: { screen: string; count: number }[];
}

export interface CohortRetentionItem {
  cohort_week: string;
  start_date: string;
  new_users: number;
  day_1_pct: number | null;
  day_7_pct: number | null;
  day_14_pct: number | null;
  day_30_pct: number | null;
  day_1_count: number | null;
  day_7_count: number | null;
  day_14_count: number | null;
  day_30_count: number | null;
}

export interface CohortRetentionResponse {
  generated_at: string;
  weeks_analyzed: number;
  cohorts: CohortRetentionItem[];
  avg_day_1_pct: number;
  avg_day_7_pct: number;
  avg_day_14_pct: number;
  avg_day_30_pct: number;
}

export interface AdminAnimeRow {
  id: number;
  anilist_id: number | null;
  mal_id: number | null;
  title_romaji: string;
  title_english: string | null;
  cover_image_large: string | null;
  banner_image: string | null;
  status: string | null;
  format: string | null;
  episodes: number | null;
  season_year: number | null;
  avg_score: number | null;
  popularity: number | null;
  source: string;
  is_custom: boolean;
  genres: string[];
  updated_at: string | null;
}

export interface AdminAnimePagination {
  items: AdminAnimeRow[];
  total: number;
  page: number;
  per_page: number;
  total_pages: number;
}

export interface EpisodeItem {
  id: number;
  number: number;
  title: string | null;
  air_date: string | null;
  is_filler: boolean;
  is_recap: boolean;
  synopsis: string | null;
  thumbnail_url: string | null;
}

export interface StreamingLinkItem {
  id: number;
  site: string;
  url: string;
  icon_url: string | null;
  color: string | null;
  type: string;
}

export interface VoiceActorItem {
  id: number;
  name: string;
  image_url?: string | null;
  language?: string | null;
}

export interface CharacterItem {
  id: number;
  name: string;
  role?: string | null;
  image_url?: string | null;
  voice_actors: VoiceActorItem[];
}

export interface AnimeRelationItem {
  relation: string;
  title: string;
  anilist_id?: number | null;
  mal_id?: number | null;
  type?: string | null;
  status?: string | null;
  season_year?: number | null;
  episodes?: number | null;
  avg_score?: number | null;
  cover_image?: string | null;
  url?: string | null;
}

export interface AnimeDetail {
  id: number;
  anilist_id: number | null;
  mal_id: number | null;
  title_romaji: string;
  title_english: string | null;
  title_native: string | null;
  description: string | null;
  cover_image_large: string | null;
  cover_image_medium: string | null;
  banner_image: string | null;
  status: string | null;
  format: string | null;
  episodes: number | null;
  duration: number | null;
  season: string | null;
  season_year: number | null;
  avg_score: number | null;
  popularity: number | null;
  trending?: number | null;
  source: string;
  is_custom: boolean;
  genres: string[];
  tags: string[];
  studios: { studio: { id: number; name: string }; is_main: boolean }[];
  episodes_list: EpisodeItem[];
  streaming_links: StreamingLinkItem[];
  screenshots?: string[];
  gallery_images?: AnimeImageItem[];
  characters?: CharacterItem[];
  relations?: AnimeRelationItem[];
  imdb_id?: string | null;
  imdb_rating?: number | null;
  imdb_votes?: string | null;
  trailer_url?: string | null;
}

export interface AnimeImageItem {
  id: number;
  anime_id: number;
  image_url: string;
  image_type: string;
  source: string;
  caption: string | null;
  is_custom: boolean;
  created_at: string;
}

export interface AdminUserItem {
  id: number;
  email: string;
  username: string;
  role: string;
  is_active: boolean;
  is_verified: boolean;
  permissions: string[];
  has_custom_permissions: boolean;
  watchlist_count: number;
  ratings_count: number;
  created_at: string;
}

export interface AdminPermissionMeta {
  key: string;
  label: string;
  description: string;
}

export interface AdminPermissionsCatalog {
  permissions: AdminPermissionMeta[];
  role_defaults: Record<string, string[]>;
}

export interface AdminUserCreatePayload {
  email: string;
  username: string;
  password: string;
  role: string;
  is_active: boolean;
  is_verified: boolean;
  permissions: string[] | null;
}

export interface BulkDeleteResponse {
  deleted_count: number;
  skipped_count: number;
  message: string;
}

export interface AdminBulkActionResponse {
  affected_count: number;
  skipped_count: number;
  message: string;
}

export interface AdminUserPagination {
  items: AdminUserItem[];
  total: number;
  page: number;
  per_page: number;
  total_pages: number;
}

export interface AdminRatingItem {
  id: number;
  user_id: number;
  username: string;
  user_email: string;
  anime_id: number;
  anime_title: string;
  rating: number;
  created_at: string;
}

export interface AdminRatingPagination {
  items: AdminRatingItem[];
  total: number;
  page: number;
  per_page: number;
  total_pages: number;
}

export interface EditorialCurationItem {
  id: number;
  surface: 'hero' | 'podium' | 'collection';
  slot_key: string;
  anime_id: number;
  anime_title: string;
  anime_cover: string | null;
  priority: number;
  custom_title: string | null;
  custom_subtitle: string | null;
  custom_banner: string | null;
  is_active: boolean;
  updated_at: string;
}

export interface EditorialCurationUpdatePayload {
  slot_key?: string;
  priority?: number;
  custom_title?: string | null;
  custom_subtitle?: string | null;
  custom_banner?: string | null;
  is_active?: boolean;
}

export interface AdminAuditLogItem {
  id: number;
  actor_id: number | null;
  actor_username: string;
  action: string;
  target_type: string;
  target_id: string | null;
  summary: string;
  changes_json: string | null;
  ip_address: string | null;
  created_at: string;
}

export interface AdminAuditLogPagination {
  items: AdminAuditLogItem[];
  total: number;
  page: number;
  per_page: number;
  total_pages: number;
}

export interface SyncLogItem {
  id: number;
  job_name: string;
  status: string;
  items_synced: number;
  error_msg: string | null;
  started_at: string;
  completed_at: string | null;
}

export interface SystemSettingItem {
  key: string;
  value: unknown;
  description: string | null;
  updated_by: string | null;
  updated_at: string;
}

export interface BulkImportResponse {
  total_requested: number;
  imported_count: number;
  failed_count: number;
  results: {
    anilist_id: number;
    status: 'imported' | 'failed';
    anime_id: number | null;
    title: string | null;
    error: string | null;
  }[];
}

export interface CommunityContentBlock {
  id: string;
  type:
    | 'paragraph'
    | 'heading'
    | 'image'
    | 'youtube'
    | 'quote'
    | 'spoiler'
    | 'rating_card'
    | 'divider';
  text?: string;
  level?: number;
  url?: string;
  caption?: string;
  video_id?: string;
  title?: string;
  accent?: string;
  scores?: Record<string, number>;
}

export interface CommunityPostCard {
  id: number;
  post_type: 'news' | 'social';
  status: 'published' | 'draft';
  title: string | null;
  excerpt: string;
  content_blocks: CommunityContentBlock[];
  style: {
    accent: string;
    font_style: string;
    layout: string;
  };
  cover_image_url: string | null;
  category_tag: string;
  source_name: string | null;
  is_pinned: boolean;
  edited_at: string | null;
  created_at: string;
  author: {
    id: number;
    username: string;
    role: string;
  };
  likes_count: number;
  bookmarks_count: number;
  reposts_count: number;
  comments_count: number;
}

export interface CommunityPostPagination {
  items: CommunityPostCard[];
  total: number;
  page: number;
  per_page: number;
  total_pages: number;
}

export interface ServerLogItem {
  id: string;
  timestamp: string;
  level: string;
  logger: string;
  message: string;
  traceback: string | null;
}

export interface ServerLogStats {
  app_log: {
    exists: boolean;
    size_bytes: number;
    size_human: string;
    last_modified: string | null;
  };
  error_log: {
    exists: boolean;
    size_bytes: number;
    size_human: string;
    last_modified: string | null;
  };
  in_memory_buffer_count: number;
  log_dir: string;
}

export interface ServerLogsResponse {
  items: ServerLogItem[];
  total_returned: number;
  log_type: string;
  stats: ServerLogStats;
}

export interface AdminHallOfFameAnime {
  id: number;
  title_romaji: string;
  title_english: string | null;
  cover_image_large: string | null;
  banner_image: string | null;
  format: string | null;
  season_year: number | null;
  avg_score: number | null;
  popularity: number | null;
  genres: string[];
}

export interface AdminHallOfFameSlotItem {
  rank: number;
  anime: AdminHallOfFameAnime | null;
  is_pinned: boolean;
  curation_id: number | null;
  custom_title: string | null;
}

export interface AdminHallOfFameResponse {
  era: string;
  slots: AdminHallOfFameSlotItem[];
  available_eras: string[];
}

export interface AdminHallOfFameSlotUpdate {
  anime_id: number;
  era: string;
  rank: number;
  custom_title?: string | null;
}

export interface StorageConfig {
  provider: 'r2' | 's3' | 'local';
  enabled: boolean;
  account_id?: string;
  endpoint_url?: string;
  access_key_id?: string;
  secret_access_key?: string;
  bucket_name?: string;
  public_base_url?: string;
  region?: string;
  auto_cache_on_sync?: boolean;
  last_tested_at?: string | null;
  last_test_status?: 'success' | 'error' | 'untested' | null;
  last_test_message?: string | null;
  last_test_latency_ms?: number | null;
}

export interface StorageTestRequest {
  provider: 'r2' | 's3' | 'local';
  account_id?: string;
  endpoint_url?: string;
  access_key_id?: string;
  secret_access_key?: string;
  bucket_name?: string;
  public_base_url?: string;
  region?: string;
}

export interface StorageTestResponse {
  success: boolean;
  latency_ms?: number | null;
  checks: {
    endpoint_reachable?: boolean;
    bucket_accessible?: boolean;
    write_permission?: boolean;
    read_permission?: boolean;
    delete_permission?: boolean;
  };
  message: string;
  error_detail?: string | null;
}

export interface StorageStats {
  total_anime: number;
  cached_covers: number;
  cached_banners: number;
  uncached_anime: number;
  active_provider: string;
  caching_enabled: boolean;
  public_base_url: string | null;
}

export interface StorageBatchCacheResponse {
  scanned: number;
  cached: number;
  skipped: number;
  failed: number;
  message: string;
}

export interface EmailAuthConfig {
  otp_enabled: boolean;
  require_verification_to_login: boolean;
  smtp_host?: string | null;
  smtp_port: number;
  smtp_username?: string | null;
  smtp_password?: string | null;
  smtp_from_email?: string | null;
  smtp_from_name: string;
  smtp_use_tls: boolean;
  smtp_use_ssl: boolean;
  otp_expire_minutes: number;
  otp_resend_cooldown_seconds: number;
}

export interface OAuthConfig {
  google_enabled: boolean;
  google_client_id?: string | null;
  google_client_secret?: string | null;
  github_enabled: boolean;
  github_client_id?: string | null;
  github_client_secret?: string | null;
  discord_enabled: boolean;
  discord_client_id?: string | null;
  discord_client_secret?: string | null;
}

export interface AuthSecurityConfig {
  email: EmailAuthConfig;
  oauth: OAuthConfig;
}

export interface AuthSecurityTestEmailRequest {
  to_email: string;
  smtp_config?: Partial<EmailAuthConfig>;
}

export interface AuthSecurityTestEmailResponse {
  success: boolean;
  latency_ms?: number | null;
  message: string;
  error_detail?: string | null;
  checks: {
    endpoint_reachable?: boolean;
    tls_negotiated?: boolean;
    auth_successful?: boolean;
    message_sent?: boolean;
  };
}

export interface AuthSecurityStats {
  total_users: number;
  verified_users: number;
  unverified_users: number;
  verified_percentage: number;
  oauth_users: number;
  password_users: number;
  pending_otps: number;
}

export interface AdminUserReportItem {
  id: number;
  ticket_id: string;
  category: string;
  severity: string;
  status: string;
  title: string;
  description: string;
  steps_to_reproduce?: string | null;
  expected_behavior?: string | null;
  actual_behavior?: string | null;
  target_type?: string | null;
  target_id?: string | null;
  target_metadata_json?: string | null;
  platform: string;
  app_version: string;
  os_version?: string | null;
  device_model?: string | null;
  screen_resolution?: string | null;
  active_route?: string | null;
  screenshot_url?: string | null;
  diagnostics_json?: string | null;
  reporter_id?: number | null;
  reporter_email?: string | null;
  assigned_admin_id?: number | null;
  admin_notes?: string | null;
  resolution_summary?: string | null;
  created_at: string;
  resolved_at?: string | null;
}

export interface AdminUserReportPagination {
  total: number;
  items: AdminUserReportItem[];
  page: number;
  per_page: number;
  open_count: number;
  investigating_count: number;
  resolved_count: number;
}





export interface AnimeArtworkCacheStatus {
  cover_large_cached: boolean;
  cover_medium_cached: boolean;
  banner_cached: boolean;
  cover_large_url?: string | null;
  cover_medium_url?: string | null;
  banner_url?: string | null;
}

export interface AnimeCategoryCacheCount {
  total_cached: number;
  expected?: number | null;
  is_cached: boolean;
}

export interface AnimeDynamicMetrics {
  avg_score?: number | null;
  imdb_rating?: number | null;
  imdb_votes?: string | null;
  popularity?: number | null;
  trending?: number | null;
  status?: string | null;
  episodes?: number | null;
  next_airing_episode?: number | null;
}

export interface AnimeCacheAuditStatus {
  anime_id: number;
  title: string;
  artwork: AnimeArtworkCacheStatus;
  screenshots: AnimeCategoryCacheCount;
  episodes: AnimeCategoryCacheCount;
  characters: AnimeCategoryCacheCount;
  relations: AnimeCategoryCacheCount;
  streaming: AnimeCategoryCacheCount;
  dynamic_metrics: AnimeDynamicMetrics;
  is_fully_cached: boolean;
}

export interface RedisConfigPayload {
  redis_url?: string;
  enabled: boolean;
  key_prefix: string;
  default_ttl: number;
}

export interface RedisConfigResponse {
  redis_url?: string;
  enabled: boolean;
  key_prefix: string;
  default_ttl: number;
  source: string;
  is_connected: boolean;
}

export interface RedisTestRequest {
  redis_url?: string;
}

export interface RedisTestResponse {
  success: boolean;
  latency_ms?: number | null;
  server_version?: string | null;
  used_memory_human?: string | null;
  connected_clients?: number | null;
  read_write_verified: boolean;
  message: string;
  error_detail?: string | null;
}

export interface RedisStatsResponse {
  connected: boolean;
  engine: string;
  server_version?: string | null;
  uptime_days?: number | null;
  used_memory_human?: string | null;
  total_keys: number;
  hits: number;
  misses: number;
  hit_ratio_percent: number;
}

