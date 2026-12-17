export interface UserProfile {
  id: number;
  email: string;
  username: string;
  role: string;
  is_pro?: boolean;
  is_active: boolean;
  is_verified: boolean;
  is_two_factor_enabled?: boolean;
  permissions?: string[];
}

export interface AdminUserItem {
  id: number;
  email: string;
  username: string;
  role: string;
  is_pro?: boolean;
  is_active: boolean;
  is_verified: boolean;
  is_two_factor_enabled?: boolean;
  permissions: string[];
  has_custom_permissions: boolean;
  watchlist_count: number;
  ratings_count: number;
  country_code?: string | null;
  created_at: string;
}

export interface TwoFactorStatus {
  is_two_factor_enabled: boolean;
  two_factor_method: string;
  has_recovery_codes: boolean;
  recovery_codes_remaining: number;
  phone_number?: string | null;
  masked_phone?: string | null;
  masked_email?: string | null;
}

export interface TwoFactorSetupData {
  secret: string;
  qr_code_data_uri: string;
  issuer: string;
  account: string;
}

export interface TwoFactorChallengeState {
  requires_2fa: true;
  mfa_token: string;
  allowed_methods: string[];
  primary_method: string;
  masked_email?: string | null;
  masked_phone?: string | null;
}

export interface TrustedDeviceItem {
  id: number;
  device_name: string;
  ip_address?: string | null;
  created_at: string;
  last_used_at: string;
  expires_at: string;
  is_current?: boolean;
}

export interface TrustedDeviceListResponse {
  devices: TrustedDeviceItem[];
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
  is_pro?: boolean;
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
  staff_count?: number;
  regular_count?: number;
}

export interface EmailAuthConfig {
  otp_enabled: boolean;
  require_verification_to_login: boolean;
  allow_dev_simulation?: boolean;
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

export interface SmsAuthConfig {
  enabled: boolean;
  provider: 'twilio' | 'webhook' | 'console';
  twilio_account_sid?: string | null;
  twilio_auth_token?: string | null;
  twilio_from_number?: string | null;
  webhook_url?: string | null;
  webhook_secret?: string | null;
  allow_dev_simulation: boolean;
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
  anilist_enabled: boolean;
  anilist_client_id?: string | null;
  anilist_client_secret?: string | null;
  anilist_redirect_uri?: string | null;
}

export interface AuthSecurityConfig {
  email: EmailAuthConfig;
  sms?: SmsAuthConfig;
  oauth: OAuthConfig;
  admin_max_concurrent_sessions?: number;
}

export interface AuthSecurityTestEmailRequest {
  to_email: string;
  smtp_config?: Partial<EmailAuthConfig>;
}

export interface AuthSecurityTestSmsRequest {
  to_phone?: string;
  sms_config?: Partial<SmsAuthConfig>;
}

export interface AuthSecurityTestOAuthRequest {
  provider: 'google' | 'github' | 'discord' | 'anilist';
  oauth_config?: Partial<OAuthConfig>;
}

export interface ServiceVerificationProbeResponse {
  success: boolean;
  provider: string;
  latency_ms?: number | null;
  message: string;
  error_detail?: string | null;
  checks: Record<string, boolean>;
}

export interface ServiceHealthSummaryItem {
  service_type: string;
  label: string;
  category: 'infrastructure' | 'auth' | 'webhooks' | 'external_api' | string;
  channel: string;
  provider: string;
  enabled: boolean;
  configured: boolean;
  running: boolean;
  health_state: string;
  status_reason: string;
  missing_config: string[];
  action_hint?: string | null;
  total_24h: number;
  succeeded_24h: number;
  simulated_24h: number;
  failed_24h: number;
  success_rate: number;
  avg_latency_ms?: number | null;
  last_status?: string | null;
  last_checked_at?: string | null;
  last_error?: string | null;
}

export interface ServiceVerificationOverviewResponse {
  window_hours: number;
  total_events_24h: number;
  total_failures_24h: number;
  healthy_services: number;
  running_services: number;
  unconfigured_services: number;
  failing_services: number;
  disabled_services: number;
  total_services: number;
  services: ServiceHealthSummaryItem[];
}

export interface ServiceHealthCheckAllResponse {
  checked_at: string;
  probed_count: number;
  failed_probes: number;
  overview: ServiceVerificationOverviewResponse;
}

export interface ServiceDeliveryLogItem {
  id: number;
  service_type: string;
  operation: string;
  provider: string;
  status: string;
  user_id?: number | null;
  target_masked?: string | null;
  latency_ms?: number | null;
  error_code?: string | null;
  error_detail?: string | null;
  created_at: string;
}

export interface ServiceDeliveryLogPagination {
  items: ServiceDeliveryLogItem[];
  total: number;
  page: number;
  per_page: number;
  total_pages: number;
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
