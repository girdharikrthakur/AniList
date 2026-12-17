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

export interface StorageBackfillStartRequest {
  rpm_limit?: number;
  chunk_size?: number;
}

export interface StorageBackfillStatusResponse {
  is_running: boolean;
  status: 'IDLE' | 'RUNNING' | 'STOPPED' | 'COMPLETED' | 'ERROR' | string;
  total_initial: number;
  uncached_remaining: number;
  cached_count: number;
  failed_count: number;
  current_title?: string | null;
  percent_complete: number;
  rpm_limit: number;
  started_at?: string | null;
  last_error?: string | null;
  message: string;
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

// ==========================================
// COMPREHENSIVE ANALYTICS UPGRADE INTERFACES
// ==========================================

export interface SourceLogItem {
  id: number;
  source: 'anilist' | 'imdb' | 'jikan' | 'kitsu' | 'background_sync' | string;
  action: string;
  item_identifier: string | null;
  status: 'SUCCESS' | 'FAILED' | 'RATE_LIMITED' | 'TIMEOUT' | 'CIRCUIT_OPEN' | string;
  is_cached?: boolean;
  http_status: number | null;
  error_message: string | null;
  latency_ms: number | null;
  request_meta: string | null;
  created_at: string;
}

export interface SourceLogPagination {
  items: SourceLogItem[];
  total: number;
  page: number;
  page_size: number;
  pages: number;
}

export interface SourceHealthItem {
  name: string;
  label: string;
  status: 'HEALTHY' | 'CIRCUIT_OPEN' | 'DEGRADED' | string;
  is_open: boolean;
  failures: number;
  failure_threshold: number;
  reset_timeout_seconds: number;
  recent_success_rate: number;
  recent_total_calls: number;
  recent_error_count: number;
  recent_rate_limit_count: number;
  avg_latency_ms: number | null;
  last_request_at: string | null;
  last_error_message: string | null;
}

export interface CacheShieldingStats {
  total_cached_titles: number;
  cache_hit_rate: number;
  total_upstream_calls_24h: number;
  shielding_status: string;
}

export interface SourceHealthResponse {
  sources: SourceHealthItem[];
  timestamp: string;
  cache_shielding?: CacheShieldingStats;
}

// ==========================================
// CONTENT STUDIO (AI Creative & Growth Hub)
// ==========================================

export interface ApiEndpointMetric {
  endpoint: string;
  method: string;
  domain: string;
  health_status: 'HEALTHY' | 'DEGRADED' | 'SLOW' | 'CRITICAL';
  total_calls_24h: number;
  avg_latency_ms: number;
  p50_latency_ms: number;
  p95_latency_ms: number;
  p99_latency_ms: number;
  max_latency_ms: number;
  error_rate: number;
  cache_hit_rate: number;
  status_2xx_count: number;
  status_4xx_count: number;
  status_5xx_count: number;
  last_called_at: string | null;
}

export interface ApiEndpointCatalogResponse {
  endpoints: ApiEndpointMetric[];
  total_endpoints: number;
  healthy_endpoints: number;
  avg_system_latency_ms: number;
  total_queries_24h: number;
  timestamp: string;
}

export interface BackupSnapshotItem {
  filename: string;
  size_bytes: number;
  size_mb: number;
  created_at: string;
  integrity?: string;
}

export interface BackupIntegrityResponse {
  integrity: string;
  anime_count: number;
  user_count: number;
  verified_at: string;
}

export interface ApiQueryLogItem {
  id: string;
  request_id: string;
  timestamp: string;
  method: string;
  path: string;
  endpoint: string;
  status_code: number;
  latency_ms: number;
  client_ip: string;
  user_agent?: string | null;
  actor: string;
  data_source: 'local_db' | 'redis_cache' | 'external_upstream' | string;
  query_params?: Record<string, any> | null;
  request_payload_summary?: Record<string, any> | null;
  response_error?: string | null;
  is_threat: boolean;
  threat_type?: string | null;
  threat_score?: number;
  infrastructure_type?: string;
  asn?: string | null;
  country_code?: string | null;
  is_spoofed_browser?: boolean;
  client_platform?: string | null;
  app_version?: string | null;
  device_id?: string | null;
}

export interface ApiQueryLogPagination {
  items: ApiQueryLogItem[];
  total: number;
  page: number;
  page_size: number;
  pages: number;
  threat_count: number;
}

export interface AttackFlowStage {
  stage_number: number;
  title: string;
  status: 'DETECTED' | 'BLOCKED' | 'CONTAINED' | 'WARNING' | 'MITIGATED' | string;
  detail: string;
  timestamp: string;
  evidence?: Record<string, any> | null;
}

export interface SecurityIncidentItem {
  id: string;
  title: string;
  severity: 'CRITICAL' | 'HIGH' | 'MEDIUM' | 'LOW';
  threat_type: string;
  source_ip: string;
  location_hint?: string | null;
  target_endpoint: string;
  status: 'CONTAINED' | 'BLOCKED' | 'INVESTIGATING' | 'QUARANTINED';
  detected_at: string;
  summary: string;
  attack_flow: AttackFlowStage[];
  threat_score?: number;
  infrastructure_type?: string;
  asn?: string;
  organization?: string;
  country_code?: string;
  is_spoofed_browser?: boolean;
  is_quarantined: boolean;
}

export interface SecurityIncidentPagination {
  incidents: SecurityIncidentItem[];
  total: number;
  critical_count: number;
  high_count: number;
  quarantined_ips_count: number;
}

export interface QuarantineIpResponse {
  success: boolean;
  ip: string;
  is_quarantined: boolean;
  message: string;
}

export interface ThreatActorItem {
  ip: string;
  asn: string;
  organization: string;
  country_code: string;
  country_name: string;
  infrastructure_type: 'DATACENTER_VPS' | 'TOR_VPN_PROXY' | 'RESIDENTIAL_ISP' | 'LOCAL_NETWORK' | string;
  threat_score: number;
  risk_level: 'CRITICAL' | 'HIGH' | 'MEDIUM' | 'LOW';
  total_incidents: number;
  total_queries: number;
  attack_vectors: string[];
  targeted_endpoints: string[];
  first_seen_at: string;
  last_seen_at: string;
  is_quarantined: boolean;
  is_spoofed_browser: boolean;
}

export interface ThreatActorPagination {
  actors: ThreatActorItem[];
  total: number;
  quarantined_count: number;
  high_risk_count: number;
  datacenter_count: number;
  tor_proxy_count: number;
}

export interface ThreatIntelOverview {
  total_threat_actors: number;
  quarantined_ips_count: number;
  critical_risk_count: number;
  datacenter_ips_count: number;
  tor_proxy_ips_count: number;
  avg_threat_score: number;
  auto_quarantine_enabled: boolean;
  auto_quarantine_threshold: number;
  timestamp: string;
}

export type NotificationCategoryType =
  | 'watchlist_airing'
  | 'episode_reminder'
  | 'episode_drop'
  | 'interest_match'
  | 'blog_news'
  | 'verification'
  | 'system';

export interface AdminNotificationStats {
  total_notifications: number;
  unread_notifications: number;
  by_category: Record<string, number>;
  active_subscriptions: number;
  registered_devices_by_platform: Record<string, number>;
  flags: Record<string, unknown>;
}

export interface AdminNotificationBroadcastPayload {
  category: NotificationCategoryType;
  title: string;
  body: string;
  route?: string | null;
  anime_id?: number | null;
  target_user_id?: number | null;
}

export interface AdminNotificationBroadcastResponse {
  sent_count: number;
}

export interface AdminNotificationDispatchResult {
  watchlist_created: number;
  interest_created: number;
  cleaned_expired: number;
}
