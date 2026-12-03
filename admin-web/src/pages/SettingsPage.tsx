import React, { useState, useEffect, useRef } from 'react';
import { useMutation, useQuery, useQueryClient } from '@tanstack/react-query';
import {
  IconSliders,
  IconChevronLeft,
  IconChevronRight,
  IconAudit,
  IconSend,
  IconBell,
  IconCheckCircle,
  IconXCircle,
  IconLock,
  IconLayers,
  IconZap,
  IconSync,
  IconExternalLink,
  IconDownload,
  IconSearchMinimal,
  IconAlertTriangle,
  IconRefresh,
  IconCloud,
  IconServer,
  IconDatabase,
  IconX,
  IconCheck,
  IconShield,
  IconMail,
  IconKey,
  IconSmartphone,
  IconCopy,
  IconEditMinimal,
  IconTrash,
  IconPlay,
  IconPause,
  IconStop,
  IconTarget,
} from '../components/MinimalistIcons';
import { useConfirm } from '../components/ConfirmModal';
import {
  adminApi,
  getApiOrigin,
  getTwoFactorStatus,
  setupTwoFactor,
  confirmTwoFactor,
  disableTwoFactor,
  regenerateRecoveryCodes,
  getTrustedDevices,
  revokeTrustedDevice,
  revokeAllTrustedDevices,
} from '../lib/api';
import { LlmProviderConfigPanel } from '../components/LlmProviderConfigPanel';
import { ServiceVerificationConsole } from '../components/ServiceVerificationConsole';
import { extractErrorMessage } from '../lib/errorUtils';
import { CustomSelect } from '../components/CustomDropdown';
import { AppButton, AppTabs } from '../components/ui';
import { hasPermission } from '../lib/rbac';
import type {
  AdminNotificationStats,
  NotificationCategoryType,
  UserProfile,
  TwoFactorStatus,
  TwoFactorSetupData,
  TrustedDeviceItem,
  StorageConfig,
  StorageTestRequest,
  StorageTestResponse,
  StorageStats,
  StorageBatchCacheResponse,
  StorageBackfillStatusResponse,
  StorageBackfillStartRequest,
  AuthSecurityConfig,
  AuthSecurityTestEmailRequest,
  AuthSecurityTestEmailResponse,
  AuthSecurityStats,
  EmailAuthConfig,
  OAuthConfig,
  SmsAuthConfig,
  RedisConfigPayload,
  RedisConfigResponse,
  RedisTestRequest,
  RedisTestResponse,
  RedisStatsResponse,
} from '../types/admin';

interface SettingSwitchProps {
  checked: boolean;
  onChange: () => void;
  disabled?: boolean;
  ariaLabel: string;
  inactiveClassName?: string;
}

const SettingSwitch: React.FC<SettingSwitchProps> = ({
  checked,
  onChange,
  disabled = false,
  ariaLabel,
  inactiveClassName = 'bg-slate-300 dark:bg-white/15',
}) => (
  <button
    type="button"
    role="switch"
    aria-checked={checked}
    aria-label={ariaLabel}
    disabled={disabled}
    onClick={onChange}
    className={`relative inline-flex h-5 w-9 shrink-0 cursor-pointer rounded-full border-2 border-transparent transition-colors duration-200 ease-in-out focus:outline-none focus-visible:ring-2 focus-visible:ring-orange-500/40 disabled:opacity-50 disabled:cursor-not-allowed ${
      checked ? 'bg-orange-600' : inactiveClassName
    }`}
  >
    <span
      className={`pointer-events-none inline-block h-4 w-4 transform rounded-full bg-white shadow-xs ring-0 transition duration-200 ease-in-out ${
        checked ? 'translate-x-4' : 'translate-x-0'
      }`}
    />
  </button>
);

interface SettingsPageProps {
  currentUser?: UserProfile;
  onToast: (msg: string, tone?: 'ok' | 'err') => void;
  onNavigate?: (tab: string) => void;
  requestedSubTab?: { subTab: string; nonce: number } | null;
}

type SettingsTab =
  | 'features'
  | 'operations'
  | 'storage'
  | 'redis'
  | 'auth-security'
  | 'ai-llm'
  | 'broadcast';

const VALID_SETTINGS_TABS: readonly SettingsTab[] = [
  'features',
  'operations',
  'storage',
  'redis',
  'auth-security',
  'ai-llm',
  'broadcast',
];

export const SettingsPage: React.FC<SettingsPageProps> = ({
  currentUser,
  onToast,
  onNavigate,
  requestedSubTab,
}) => {
  const qc = useQueryClient();
  const confirm = useConfirm();
  const canReadSensitiveSettings =
    !currentUser || hasPermission(currentUser, 'settings:read') || hasPermission(currentUser, 'settings:write');
  const canWriteSettings = !currentUser || hasPermission(currentUser, 'settings:write');
  const canBackup = !currentUser || hasPermission(currentUser, 'backups:create');
  const [activeTab, setActiveTab] = useState<SettingsTab>('features');

  useEffect(() => {
    if (!requestedSubTab?.subTab) return;
    const candidate = requestedSubTab.subTab as SettingsTab;
    if (!VALID_SETTINGS_TABS.includes(candidate)) return;
    if (
      (candidate === 'storage' || candidate === 'redis' || candidate === 'auth-security') &&
      !canReadSensitiveSettings
    ) {
      return;
    }
    setActiveTab(candidate);
  }, [requestedSubTab, canReadSensitiveSettings]);
  // Broadcast Console Form State
  const [broadcastTitle, setBroadcastTitle] = useState('');
  const [broadcastMessage, setBroadcastMessage] = useState('');
  const [broadcastAnimeId, setBroadcastAnimeId] = useState('');
  const [targetDiscord, setTargetDiscord] = useState(true);
  const [targetTelegram, setTargetTelegram] = useState(true);
  const [isTestMode, setIsTestMode] = useState(false);
  const [broadcastResults, setBroadcastResults] = useState<
    { platform: string; status: string; detail: string }[] | null
  >(null);

  // Editable non-boolean settings draft state
  const [draftStrings, setDraftStrings] = useState<Record<string, string>>({});

  // App Notification Broadcast Form State
  const [notifCategory, setNotifCategory] = useState<NotificationCategoryType>('system');
  const [notifTitle, setNotifTitle] = useState('');
  const [notifBody, setNotifBody] = useState('');
  const [notifRoute, setNotifRoute] = useState('');
  const [notifAnimeId, setNotifAnimeId] = useState('');
  const [notifTargetUserId, setNotifTargetUserId] = useState('');
  const [notifDailyCapDraft, setNotifDailyCapDraft] = useState('');
  const [notifRetentionDraft, setNotifRetentionDraft] = useState('');

  // Launch Ad Payload Modal State
  const [showLaunchAdModal, setShowLaunchAdModal] = useState(false);
  const [adTitle, setAdTitle] = useState('');
  const [adSubtitle, setAdSubtitle] = useState('');
  const [adBadge, setAdBadge] = useState('Sponsored');
  const [adImageUrl, setAdImageUrl] = useState('');
  const [adActionLabel, setAdActionLabel] = useState('Learn More');
  const [adActionUrl, setAdActionUrl] = useState('');

  // Generic JSON Object Editor Modal State
  const [editingObjectKey, setEditingObjectKey] = useState<string | null>(null);
  const [editingObjectJson, setEditingObjectJson] = useState<string>('');
  const [jsonError, setJsonError] = useState<string | null>(null);

  const settingsQuery = useQuery({
    queryKey: ['admin-settings'],
    queryFn: adminApi.listSettings,
  });

  const backupsQuery = useQuery({
    queryKey: ['admin-backups'],
    queryFn: adminApi.getBackups,
    enabled: activeTab === 'operations' && canBackup,
  });

  const integrityQuery = useQuery({
    queryKey: ['admin-backup-integrity'],
    queryFn: adminApi.getDatabaseIntegrity,
    enabled: activeTab === 'operations' && canBackup,
  });

  const createBackupMut = useMutation({
    mutationFn: adminApi.createManagedBackup,
    onSuccess: (data) => {
      qc.invalidateQueries({ queryKey: ['admin-backups'] });
      qc.invalidateQueries({ queryKey: ['admin-backup-integrity'] });
      onToast(`Snapshot ${data.filename} (${data.size_mb} MB) created successfully. Integrity: ${data.integrity}`);
    },
    onError: (err: unknown) => {
      onToast(`Failed to create snapshot: ${extractErrorMessage(err)}`, 'err');
    },
  });


  const updateSettingMut = useMutation({
    mutationFn: ({ key, value }: { key: string; value: unknown }) =>
      adminApi.updateSetting(key, value),
    onSuccess: (item) => {
      qc.invalidateQueries({ queryKey: ['admin-settings'] });
      qc.invalidateQueries({ queryKey: ['admin-notification-stats'] });
      qc.invalidateQueries({ queryKey: ['admin-audit-logs'] });
      onToast(`Updated "${item.key}"`);
    },
    onError: (err: unknown) => {
      const msg = extractErrorMessage(err, 'Setting update failed (requires admin/super_admin)');
      onToast(msg, 'err');
    },
  });

  const notifStatsQuery = useQuery<AdminNotificationStats>({
    queryKey: ['admin-notification-stats'],
    queryFn: adminApi.getNotificationStats,
    enabled: activeTab === 'features' && canReadSensitiveSettings,
  });

  const notifDispatchMut = useMutation({
    mutationFn: adminApi.dispatchNotificationsNow,
    onSuccess: (res) => {
      qc.invalidateQueries({ queryKey: ['admin-notification-stats'] });
      onToast(
        `Dispatch complete: ${res.watchlist_created} watchlist, ${res.interest_created} interest, ${res.cleaned_expired} cleaned`
      );
    },
    onError: (err: unknown) => {
      onToast(extractErrorMessage(err, 'Manual notification dispatch failed'), 'err');
    },
  });

  const notifBroadcastMut = useMutation({
    mutationFn: async () => {
      const title = notifTitle.trim();
      const body = notifBody.trim();
      if (title.length < 2 || body.length < 2) {
        throw new Error('Title and body must be at least 2 characters');
      }
      const parsedAnimeId = notifAnimeId.trim() ? Number(notifAnimeId.trim()) : null;
      const parsedUserId = notifTargetUserId.trim() ? Number(notifTargetUserId.trim()) : null;
      if (notifAnimeId.trim() && (!Number.isInteger(parsedAnimeId) || (parsedAnimeId ?? 0) <= 0)) {
        throw new Error('Anime ID must be a positive integer');
      }
      if (notifTargetUserId.trim() && (!Number.isInteger(parsedUserId) || (parsedUserId ?? 0) <= 0)) {
        throw new Error('Target User ID must be a positive integer');
      }
      return adminApi.broadcastNotification({
        category: notifCategory,
        title,
        body,
        route: notifRoute.trim() || null,
        anime_id: parsedAnimeId,
        target_user_id: parsedUserId,
      });
    },
    onSuccess: (res) => {
      qc.invalidateQueries({ queryKey: ['admin-notification-stats'] });
      setNotifTitle('');
      setNotifBody('');
      onToast(`Sent notification to ${res.sent_count} user(s)`);
    },
    onError: (err: unknown) => {
      onToast(extractErrorMessage(err, 'Failed to broadcast notification'), 'err');
    },
  });

  const broadcastMut = useMutation({
    mutationFn: async () => {
      const title = broadcastTitle.trim();
      const message = broadcastMessage.trim();
      if (!title || !message) {
        throw new Error('Headline and message body are required.');
      }
      const platforms: string[] = [];
      if (targetDiscord) platforms.push('discord');
      if (targetTelegram) platforms.push('telegram');
      if (platforms.length === 0) {
        throw new Error('Select at least one target channel (Discord or Telegram).');
      }
      const trimmedAnimeId = broadcastAnimeId.trim();
      let parsedAnimeId: number | null = null;
      if (trimmedAnimeId) {
        const n = Number(trimmedAnimeId);
        if (!Number.isInteger(n) || n <= 0) {
          throw new Error('Featured Anime ID must be a positive integer.');
        }
        parsedAnimeId = n;
      }
      return adminApi.broadcastWebhook({
        title,
        message,
        anime_id: parsedAnimeId,
        target_platforms: platforms,
        test_mode: isTestMode,
      });
    },
    onSuccess: (data) => {
      setBroadcastResults(data.results);
      onToast('System broadcast executed!');
    },
    onError: (err: unknown) => {
      const msg = extractErrorMessage(err, 'Broadcast execution failed');
      onToast(msg, 'err');
    },
  });

  // Storage & Cloudflare R2 State
  const [storageProvider, setStorageProvider] = useState<'r2' | 's3' | 'local'>('r2');
  const [storageEnabled, setStorageEnabled] = useState(false);
  const [storageAccountId, setStorageAccountId] = useState('');
  const [storageEndpointUrl, setStorageEndpointUrl] = useState('');
  const [storageAccessKeyId, setStorageAccessKeyId] = useState('');
  const [storageSecretAccessKey, setStorageSecretAccessKey] = useState('');
  const [showSecretKey, setShowSecretKey] = useState(false);
  const [storageBucketName, setStorageBucketName] = useState('');
  const [storagePublicBaseUrl, setStoragePublicBaseUrl] = useState('');
  const [storageRegion, setStorageRegion] = useState('auto');
  const [storageAutoCacheOnSync, setStorageAutoCacheOnSync] = useState(true);
  const [storageTestResult, setStorageTestResult] = useState<StorageTestResponse | null>(null);
  const [storageBatchLimit, setStorageBatchLimit] = useState(100);
  const [storageBatchResult, setStorageBatchResult] = useState<StorageBatchCacheResponse | null>(null);
  const [backfillRpm, setBackfillRpm] = useState<number>(120);
  const [backfillMode, setBackfillMode] = useState<'continuous' | 'batch'>('continuous');
  const [showBatchDialog, setShowBatchDialog] = useState(false);
  const [batchDialogPhase, setBatchDialogPhase] = useState<'running' | 'done' | 'error'>('running');
  const [batchDialogLog, setBatchDialogLog] = useState<{ text: string; type: 'info' | 'ok' | 'err' | 'skip' }[]>([]);
  const batchTimerRef = useRef<any>(null);
  const storageHydratedRef = useRef(false);

  useEffect(() => {
    return () => {
      if (batchTimerRef.current) {
        clearInterval(batchTimerRef.current);
        batchTimerRef.current = null;
      }
    };
  }, []);

  const storageConfigQuery = useQuery({
    queryKey: ['admin-storage-config'],
    queryFn: adminApi.getStorageConfig,
    enabled: activeTab === 'storage',
  });

  const storageStatsQuery = useQuery({
    queryKey: ['admin-storage-stats'],
    queryFn: adminApi.getStorageStats,
    enabled: activeTab === 'storage',
    refetchInterval: activeTab === 'storage' ? 8000 : false,
  });

  useEffect(() => {
    if (storageConfigQuery.data && !storageHydratedRef.current) {
      const cfg = storageConfigQuery.data;
      setStorageProvider(cfg.provider || 'r2');
      setStorageEnabled(Boolean(cfg.enabled));
      setStorageAccountId(cfg.account_id || '');
      setStorageEndpointUrl(cfg.endpoint_url || '');
      setStorageAccessKeyId(cfg.access_key_id || '');
      setStorageSecretAccessKey(cfg.secret_access_key || '');
      setStorageBucketName(cfg.bucket_name || '');
      setStoragePublicBaseUrl(cfg.public_base_url || '');
      setStorageRegion(cfg.region || 'auto');
      setStorageAutoCacheOnSync(cfg.auto_cache_on_sync !== false);
      storageHydratedRef.current = true;
    }
  }, [storageConfigQuery.data]);

  const testStorageMut = useMutation({
    mutationFn: (testReq: StorageTestRequest) => adminApi.testStorageConnection(testReq),
    onSuccess: (res) => {
      setStorageTestResult(res);
      if (res.success) {
        onToast(`Connection verified! Round-trip latency: ${res.latency_ms ?? 0}ms`, 'ok');
      } else {
        onToast(res.message || res.error_detail || 'Storage connection test failed', 'err');
      }
    },
    onError: (err: unknown) => {
      const msg = extractErrorMessage(err, 'Storage connection test failed');
      onToast(msg, 'err');
    },
  });

  const saveStorageConfigMut = useMutation({
    mutationFn: (payload: StorageConfig) => adminApi.updateStorageConfig(payload),
    onSuccess: () => {
      storageHydratedRef.current = false;
      qc.invalidateQueries({ queryKey: ['admin-storage-config'] });
      qc.invalidateQueries({ queryKey: ['admin-storage-stats'] });
      onToast('Storage configuration saved successfully!');
    },
    onError: (err: unknown) => {
      const msg = extractErrorMessage(err, 'Failed to save storage config');
      onToast(msg, 'err');
    },
  });

  const { data: backfillStatus } = useQuery({
    queryKey: ['admin-storage-backfill-status'],
    queryFn: adminApi.getStorageBackfillStatus,
    enabled: activeTab === 'storage',
    refetchInterval: (query) =>
      activeTab !== 'storage' ? false : query.state.data?.is_running ? 1500 : 8000,
  });

  const startContinuousBackfillMut = useMutation({
    mutationFn: (rpm: number) => adminApi.startStorageBackfill({ rpm_limit: rpm, chunk_size: 20 }),
    onSuccess: (data) => {
      qc.invalidateQueries({ queryKey: ['admin-storage-backfill-status'] });
      onToast(`Continuous Auto-Backfill active (${data.rpm_limit} RPM safe throttling)`, 'ok');
    },
    onError: (err: unknown) => {
      onToast(extractErrorMessage(err, 'Failed to start continuous backfill'), 'err');
    },
  });

  const stopContinuousBackfillMut = useMutation({
    mutationFn: adminApi.stopStorageBackfill,
    onSuccess: () => {
      qc.invalidateQueries({ queryKey: ['admin-storage-backfill-status'] });
      qc.invalidateQueries({ queryKey: ['admin-storage-stats'] });
      onToast('Continuous backfill halted', 'ok');
    },
    onError: (err: unknown) => {
      onToast(extractErrorMessage(err, 'Failed to stop continuous backfill'), 'err');
    },
  });

  useEffect(() => {
    if (backfillStatus?.status === 'COMPLETED') {
      qc.invalidateQueries({ queryKey: ['admin-storage-stats'] });
    }
  }, [backfillStatus?.status, qc]);

  const batchCacheMut = useMutation({
    mutationFn: (params: { limit: number }) => adminApi.triggerStorageBatchCache(params),
    onMutate: () => {
      if (batchTimerRef.current) {
        clearInterval(batchTimerRef.current);
        batchTimerRef.current = null;
      }
      setBatchDialogPhase('running');
      setBatchDialogLog([
        { text: 'Connecting to storage engine...', type: 'info' },
      ]);
      setShowBatchDialog(true);

      const messages: { text: string; type: 'info' | 'ok' | 'err' | 'skip' }[] = [
        { text: 'Scanning uncached anime catalog...', type: 'info' },
        { text: 'Identifying titles with external image sources...', type: 'info' },
        { text: 'Downloading cover images from AniList CDN...', type: 'info' },
        { text: 'Writing cover assets to local storage...', type: 'ok' },
        { text: 'Downloading banner images...', type: 'info' },
        { text: 'Writing banner assets to local storage...', type: 'ok' },
        { text: 'Updating database URLs to cached paths...', type: 'info' },
        { text: 'Triggering background character & voice actor cache...', type: 'info' },
        { text: 'Triggering background franchise relations cache...', type: 'info' },
        { text: 'Committing database transaction...', type: 'info' },
      ];

      let msgIndex = 0;
      batchTimerRef.current = setInterval(() => {
        if (msgIndex < messages.length) {
          const nextMsg = messages[msgIndex];
          msgIndex++;
          if (nextMsg && nextMsg.text) {
            setBatchDialogLog((prev) => [...prev.filter(Boolean), nextMsg]);
          }
        } else {
          if (batchTimerRef.current) {
            clearInterval(batchTimerRef.current);
            batchTimerRef.current = null;
          }
        }
      }, 400);
    },
    onSuccess: (res) => {
      if (batchTimerRef.current) {
        clearInterval(batchTimerRef.current);
        batchTimerRef.current = null;
      }
      setStorageBatchResult(res);
      setBatchDialogPhase('done');
      const finalItems: { text: string; type: 'info' | 'ok' | 'err' | 'skip' }[] = [
        { text: `Scanned ${res.scanned} anime titles.`, type: 'info' },
        { text: `${res.cached} images successfully cached to storage.`, type: 'ok' },
      ];
      if (res.skipped > 0) {
        finalItems.push({ text: `${res.skipped} images already cached — skipped.`, type: 'skip' });
      }
      if (res.failed > 0) {
        finalItems.push({ text: `${res.failed} images failed to download.`, type: 'err' });
      }
      finalItems.push({ text: 'Batch complete. Storage index updated.', type: 'ok' });

      setBatchDialogLog((prev) => [...prev.filter(Boolean), ...finalItems]);
      qc.invalidateQueries({ queryKey: ['admin-storage-stats'] });
    },
    onError: (err: unknown) => {
      if (batchTimerRef.current) {
        clearInterval(batchTimerRef.current);
        batchTimerRef.current = null;
      }
      setBatchDialogPhase('error');
      const msg = extractErrorMessage(err, 'Batch image caching failed');
      setBatchDialogLog((prev) => [...prev.filter(Boolean), { text: `Error: ${msg}`, type: 'err' }]);
    },
  });

  // Auth & Security (Email OTP & OAuth) State
  const [emailOtpEnabled, setEmailOtpEnabled] = useState(true);
  const [requireVerificationToLogin, setRequireVerificationToLogin] = useState(false);
  const [emailAllowDevSimulation, setEmailAllowDevSimulation] = useState(true);
  const [smtpHost, setSmtpHost] = useState('');
  const [smtpPort, setSmtpPort] = useState(587);
  const [smtpUsername, setSmtpUsername] = useState('');
  const [smtpPassword, setSmtpPassword] = useState('');
  const [showSmtpPassword, setShowSmtpPassword] = useState(false);
  const [smtpFromEmail, setSmtpFromEmail] = useState('');
  const [smtpFromName, setSmtpFromName] = useState('AniTrack');
  const [smtpUseTls, setSmtpUseTls] = useState(true);
  const [smtpUseSsl, setSmtpUseSsl] = useState(false);
  const [otpExpireMinutes, setOtpExpireMinutes] = useState(10);
  const [otpResendCooldownSeconds, setOtpResendCooldownSeconds] = useState(60);

  const [googleEnabled, setGoogleEnabled] = useState(false);
  const [googleClientId, setGoogleClientId] = useState('');
  const [googleClientSecret, setGoogleClientSecret] = useState('');
  const [showGoogleSecret, setShowGoogleSecret] = useState(false);

  const [githubEnabled, setGithubEnabled] = useState(false);
  const [githubClientId, setGithubClientId] = useState('');
  const [githubClientSecret, setGithubClientSecret] = useState('');
  const [showGithubSecret, setShowGithubSecret] = useState(false);

  const [discordEnabled, setDiscordEnabled] = useState(false);
  const [discordClientId, setDiscordClientId] = useState('');
  const [discordClientSecret, setDiscordClientSecret] = useState('');
  const [showDiscordSecret, setShowDiscordSecret] = useState(false);

  const [anilistEnabled, setAniListEnabled] = useState(false);
  const [anilistClientId, setAniListClientId] = useState('');
  const [anilistClientSecret, setAniListClientSecret] = useState('');
  const [anilistRedirectUri, setAniListRedirectUri] = useState('');
  const [showAniListSecret, setShowAniListSecret] = useState(false);
  const [adminMaxConcurrentSessions, setAdminMaxConcurrentSessions] = useState<number>(1);
  const [smsConfig, setSmsConfig] = useState<SmsAuthConfig>({
    enabled: false,
    provider: 'console',
    twilio_account_sid: '',
    twilio_auth_token: '',
    twilio_from_number: '',
    webhook_url: '',
    webhook_secret: '',
    allow_dev_simulation: true,
    otp_expire_minutes: 5,
    otp_resend_cooldown_seconds: 60,
  });

  const [testEmailRecipient, setTestEmailRecipient] = useState('');
  const [testEmailResult, setTestEmailResult] = useState<AuthSecurityTestEmailResponse | null>(null);

  const authSecurityConfigQuery = useQuery({
    queryKey: ['admin-auth-security-config'],
    queryFn: adminApi.getAuthSecurityConfig,
    enabled:
      (activeTab === 'auth-security' || activeTab === 'features') && canReadSensitiveSettings,
  });

  const authSecurityStatsQuery = useQuery({
    queryKey: ['admin-auth-security-stats'],
    queryFn: adminApi.getAuthSecurityStats,
    enabled: activeTab === 'auth-security',
    refetchInterval: activeTab === 'auth-security' ? 8000 : false,
  });

  const authSecurityHydratedRef = useRef(false);

  useEffect(() => {
    if (authSecurityConfigQuery.data && !authSecurityHydratedRef.current) {
      const cfg = authSecurityConfigQuery.data;
      setEmailOtpEnabled(cfg.email.otp_enabled !== false);
      setRequireVerificationToLogin(Boolean(cfg.email.require_verification_to_login));
      setEmailAllowDevSimulation(cfg.email.allow_dev_simulation !== false);
      setSmtpHost(cfg.email.smtp_host || '');
      setSmtpPort(cfg.email.smtp_port || 587);
      setSmtpUsername(cfg.email.smtp_username || '');
      setSmtpPassword(cfg.email.smtp_password || '');
      setSmtpFromEmail(cfg.email.smtp_from_email || '');
      setSmtpFromName(cfg.email.smtp_from_name || 'AniTrack');
      setSmtpUseTls(cfg.email.smtp_use_tls !== false);
      setSmtpUseSsl(Boolean(cfg.email.smtp_use_ssl));
      setOtpExpireMinutes(cfg.email.otp_expire_minutes || 10);
      setOtpResendCooldownSeconds(cfg.email.otp_resend_cooldown_seconds || 60);

      setGoogleEnabled(Boolean(cfg.oauth.google_enabled));
      setGoogleClientId(cfg.oauth.google_client_id || '');
      setGoogleClientSecret(cfg.oauth.google_client_secret || '');

      setGithubEnabled(Boolean(cfg.oauth.github_enabled));
      setGithubClientId(cfg.oauth.github_client_id || '');
      setGithubClientSecret(cfg.oauth.github_client_secret || '');

      setDiscordEnabled(Boolean(cfg.oauth.discord_enabled));
      setDiscordClientId(cfg.oauth.discord_client_id || '');
      setDiscordClientSecret(cfg.oauth.discord_client_secret || '');

      setAniListEnabled(Boolean(cfg.oauth.anilist_enabled));
      setAniListClientId(cfg.oauth.anilist_client_id || '');
      setAniListClientSecret(cfg.oauth.anilist_client_secret || '');
      setAniListRedirectUri(cfg.oauth.anilist_redirect_uri || '');

      if (cfg.sms) {
        setSmsConfig({
          enabled: Boolean(cfg.sms.enabled),
          provider: cfg.sms.provider || 'console',
          twilio_account_sid: cfg.sms.twilio_account_sid || '',
          twilio_auth_token: cfg.sms.twilio_auth_token || '',
          twilio_from_number: cfg.sms.twilio_from_number || '',
          webhook_url: cfg.sms.webhook_url || '',
          webhook_secret: cfg.sms.webhook_secret || '',
          allow_dev_simulation: cfg.sms.allow_dev_simulation !== false,
          otp_expire_minutes: cfg.sms.otp_expire_minutes || 5,
          otp_resend_cooldown_seconds: cfg.sms.otp_resend_cooldown_seconds || 60,
        });
      }

      setAdminMaxConcurrentSessions(cfg.admin_max_concurrent_sessions || 1);
      authSecurityHydratedRef.current = true;
    }
  }, [authSecurityConfigQuery.data]);

  const saveAuthSecurityMut = useMutation({
    mutationFn: (payload: AuthSecurityConfig) => adminApi.updateAuthSecurityConfig(payload),
    onSuccess: () => {
      authSecurityHydratedRef.current = false;
      qc.invalidateQueries({ queryKey: ['admin-auth-security-config'] });
      qc.invalidateQueries({ queryKey: ['admin-auth-security-stats'] });
      qc.invalidateQueries({ queryKey: ['admin-service-verification-overview'] });
      qc.invalidateQueries({ queryKey: ['admin-service-delivery-logs'] });
      onToast('Auth & Identity security settings saved successfully!');
    },
    onError: (err: unknown) => {
      const msg = extractErrorMessage(err, 'Failed to save auth settings');
      onToast(msg, 'err');
    },
  });

  const handleSaveAuthSecurity = () => {
    const trimmedAnilistRedirect = anilistRedirectUri.trim();
    if (
      trimmedAnilistRedirect &&
      !/^[a-zA-Z][a-zA-Z0-9+.-]*:\/\/[^\s]+$/.test(trimmedAnilistRedirect)
    ) {
      onToast('AniList custom redirect URI must be a valid URL or deep-link scheme', 'err');
      return;
    }
    saveAuthSecurityMut.mutate({
      email: {
        otp_enabled: emailOtpEnabled,
        require_verification_to_login: requireVerificationToLogin,
        allow_dev_simulation: emailAllowDevSimulation,
        smtp_host: smtpHost || null,
        smtp_port: smtpPort,
        smtp_username: smtpUsername || null,
        smtp_password: smtpPassword || null,
        smtp_from_email: smtpFromEmail || null,
        smtp_from_name: smtpFromName,
        smtp_use_tls: smtpUseTls,
        smtp_use_ssl: smtpUseSsl,
        otp_expire_minutes: otpExpireMinutes,
        otp_resend_cooldown_seconds: otpResendCooldownSeconds,
      },
      oauth: {
        google_enabled: googleEnabled,
        google_client_id: googleClientId || null,
        google_client_secret: googleClientSecret || null,
        github_enabled: githubEnabled,
        github_client_id: githubClientId || null,
        github_client_secret: githubClientSecret || null,
        discord_enabled: discordEnabled,
        discord_client_id: discordClientId || null,
        discord_client_secret: discordClientSecret || null,
        anilist_enabled: anilistEnabled,
        anilist_client_id: anilistClientId || null,
        anilist_client_secret: anilistClientSecret || null,
        anilist_redirect_uri: anilistRedirectUri || null,
      },
      sms: {
        ...smsConfig,
        twilio_account_sid: smsConfig.twilio_account_sid || null,
        twilio_auth_token: smsConfig.twilio_auth_token || null,
        twilio_from_number: smsConfig.twilio_from_number || null,
        webhook_url: smsConfig.webhook_url || null,
        webhook_secret: smsConfig.webhook_secret || null,
      },
      admin_max_concurrent_sessions: adminMaxConcurrentSessions,
    });
  };

  type QuickAuthChannel =
    | 'anilist'
    | 'google'
    | 'github'
    | 'discord'
    | 'email_otp'
    | 'sms_otp';

  const quickToggleAuthChannelMut = useMutation({
    mutationFn: async (channel: QuickAuthChannel) => {
      const latest = await adminApi.getAuthSecurityConfig();
      const nextPayload: AuthSecurityConfig = {
        email: { ...latest.email },
        sms: latest.sms ? { ...latest.sms } : undefined,
        oauth: { ...latest.oauth },
        admin_max_concurrent_sessions: latest.admin_max_concurrent_sessions,
      };
      let label = '';
      let nextState = false;
      switch (channel) {
        case 'anilist':
          nextState = !latest.oauth.anilist_enabled;
          nextPayload.oauth.anilist_enabled = nextState;
          label = 'AniList OAuth 2.0';
          break;
        case 'google':
          nextState = !latest.oauth.google_enabled;
          nextPayload.oauth.google_enabled = nextState;
          label = 'Google OAuth';
          break;
        case 'github':
          nextState = !latest.oauth.github_enabled;
          nextPayload.oauth.github_enabled = nextState;
          label = 'GitHub OAuth';
          break;
        case 'discord':
          nextState = !latest.oauth.discord_enabled;
          nextPayload.oauth.discord_enabled = nextState;
          label = 'Discord OAuth';
          break;
        case 'email_otp':
          nextState = !(latest.email.otp_enabled !== false);
          nextPayload.email.otp_enabled = nextState;
          label = 'Email OTP Verification';
          break;
        case 'sms_otp':
          nextState = !Boolean(latest.sms?.enabled);
          if (nextPayload.sms) {
            nextPayload.sms.enabled = nextState;
          }
          label = 'SMS OTP Gateway';
          break;
      }
      await adminApi.updateAuthSecurityConfig(nextPayload);
      return { channel, label, nextState };
    },
    onSuccess: ({ label, nextState }) => {
      authSecurityHydratedRef.current = false;
      qc.invalidateQueries({ queryKey: ['admin-auth-security-config'] });
      qc.invalidateQueries({ queryKey: ['admin-auth-security-stats'] });
      qc.invalidateQueries({ queryKey: ['admin-service-verification-overview'] });
      onToast(`${label} ${nextState ? 'enabled' : 'disabled'}.`);
    },
    onError: (err: unknown) => {
      onToast(extractErrorMessage(err, 'Failed to toggle identity channel'), 'err');
    },
  });

  const testEmailMut = useMutation({
    mutationFn: (payload: AuthSecurityTestEmailRequest) => adminApi.testEmailDelivery(payload),
    onSuccess: (res) => {
      setTestEmailResult(res);
      qc.invalidateQueries({ queryKey: ['admin-service-verification-overview'] });
      qc.invalidateQueries({ queryKey: ['admin-service-delivery-logs'] });
      if (res.success) {
        onToast(`Test email delivered! Round-trip: ${res.latency_ms ?? 0}ms`, 'ok');
      } else {
        onToast(res.message || res.error_detail || 'SMTP test delivery failed', 'err');
      }
    },
    onError: (err: unknown) => {
      const msg = extractErrorMessage(err, 'Test email delivery failed');
      onToast(msg, 'err');
    },
  });

  // ─── 2-Step Verification (2FA / MFA) State ──────────────────────────────
  const [twoFactorModalOpen, setTwoFactorModalOpen] = useState(false);
  const [twoFactorSetupData, setTwoFactorSetupData] = useState<TwoFactorSetupData | null>(null);
  const [twoFactorEnrollCode, setTwoFactorEnrollCode] = useState('');
  const [twoFactorBackupCodes, setTwoFactorBackupCodes] = useState<string[]>([]);
  const [copiedBackupCodes, setCopiedBackupCodes] = useState(false);
  const [copiedSecretKey, setCopiedSecretKey] = useState(false);

  const [disable2faModalOpen, setDisable2faModalOpen] = useState(false);
  const [disable2faPassword, setDisable2faPassword] = useState('');
  const [disable2faCode, setDisable2faCode] = useState('');

  const twoFactorQuery = useQuery({
    queryKey: ['admin-2fa-status'],
    queryFn: getTwoFactorStatus,
    enabled: activeTab === 'auth-security',
  });

  const setup2faMut = useMutation({
    mutationFn: setupTwoFactor,
    onSuccess: (data) => {
      setTwoFactorSetupData(data);
      setTwoFactorEnrollCode('');
      setTwoFactorBackupCodes([]);
      setTwoFactorModalOpen(true);
    },
    onError: (err: unknown) => {
      const msg = extractErrorMessage(err, 'Failed to initialize 2FA setup');
      onToast(msg, 'err');
    },
  });

  const confirm2faMut = useMutation({
    mutationFn: (code: string) => confirmTwoFactor(code),
    onSuccess: (res) => {
      setTwoFactorBackupCodes(res.recovery_codes);
      qc.setQueryData<TwoFactorStatus>(['admin-2fa-status'], (prev) => ({
        is_two_factor_enabled: true,
        two_factor_method: 'totp',
        has_recovery_codes: true,
        recovery_codes_remaining: res.recovery_codes?.length || 10,
        phone_number: prev?.phone_number || null,
        masked_phone: prev?.masked_phone || null,
        masked_email: prev?.masked_email || null,
      }));
      qc.invalidateQueries({ queryKey: ['admin-2fa-status'] });
      qc.invalidateQueries({ queryKey: ['admin-users'] });
      onToast('Two-factor authentication successfully enabled!');
    },
    onError: (err: unknown) => {
      const msg = extractErrorMessage(err, 'Invalid verification code');
      onToast(msg, 'err');
    },
  });

  const disable2faMut = useMutation({
    mutationFn: ({ password, code }: { password: string; code: string }) =>
      disableTwoFactor(password, code),
    onSuccess: (res) => {
      setDisable2faModalOpen(false);
      setDisable2faPassword('');
      setDisable2faCode('');
      qc.setQueryData<TwoFactorStatus>(['admin-2fa-status'], (prev) => ({
        is_two_factor_enabled: false,
        two_factor_method: 'totp',
        has_recovery_codes: false,
        recovery_codes_remaining: 0,
        phone_number: prev?.phone_number || null,
        masked_phone: prev?.masked_phone || null,
        masked_email: prev?.masked_email || null,
      }));
      qc.invalidateQueries({ queryKey: ['admin-2fa-status'] });
      qc.invalidateQueries({ queryKey: ['admin-users'] });
      onToast(res.message);
    },
    onError: (err: unknown) => {
      const msg = extractErrorMessage(err, 'Failed to disable 2FA');
      onToast(msg, 'err');
    },
  });

  const regenerateRecoveryMut = useMutation({
    mutationFn: regenerateRecoveryCodes,
    onSuccess: (res) => {
      setTwoFactorBackupCodes(res.recovery_codes);
      setTwoFactorModalOpen(true);
      qc.setQueryData<TwoFactorStatus>(['admin-2fa-status'], (prev) => ({
        is_two_factor_enabled: true,
        two_factor_method: prev?.two_factor_method || 'totp',
        has_recovery_codes: true,
        recovery_codes_remaining: res.recovery_codes?.length || 10,
        phone_number: prev?.phone_number || null,
        masked_phone: prev?.masked_phone || null,
        masked_email: prev?.masked_email || null,
      }));
      qc.invalidateQueries({ queryKey: ['admin-2fa-status'] });
      onToast('Fresh emergency recovery codes generated!');
    },
    onError: (err: unknown) => {
      const msg = extractErrorMessage(err, 'Failed to regenerate recovery codes');
      onToast(msg, 'err');
    },
  });

  const trustedDevicesQuery = useQuery({
    queryKey: ['admin-trusted-devices'],
    queryFn: getTrustedDevices,
    enabled: activeTab === 'auth-security',
    staleTime: 30_000,
  });

  const revokeDeviceMut = useMutation({
    mutationFn: (deviceId: number) => revokeTrustedDevice(deviceId),
    onSuccess: () => {
      qc.invalidateQueries({ queryKey: ['admin-trusted-devices'] });
      onToast('Trusted device revoked. 2FA will be required on next login.');
    },
    onError: (err: unknown) => {
      onToast(extractErrorMessage(err, 'Failed to revoke device'), 'err');
    },
  });

  const revokeAllDevicesMut = useMutation({
    mutationFn: revokeAllTrustedDevices,
    onSuccess: () => {
      qc.invalidateQueries({ queryKey: ['admin-trusted-devices'] });
      onToast('All remembered trusted devices have been revoked.');
    },
    onError: (err: unknown) => {
      onToast(extractErrorMessage(err, 'Failed to revoke all devices'), 'err');
    },
  });

  const downloadBackupCodes = (codes: string[]) => {
    const text =
      `ANITRACK EMERGENCY RECOVERY CODES\n` +
      `Generated: ${new Date().toISOString()}\n\n` +
      `Treat these backup codes like your primary password.\n` +
      `Each recovery code can only be used once.\n\n` +
      codes.map((c, i) => `[${i + 1}] ${c}`).join('\n') +
      `\n\nIf you lose access to your authenticator app, sign in using any one of these codes.`;
    const blob = new Blob([text], { type: 'text/plain;charset=utf-8' });
    const url = URL.createObjectURL(blob);
    const a = document.createElement('a');
    a.href = url;
    a.download = `anitrack-recovery-codes-${Date.now()}.txt`;
    a.click();
    setTimeout(() => URL.revokeObjectURL(url), 1000);
  };

  // Redis Distributed Cache State
  const [redisUrl, setRedisUrl] = useState('');
  const [redisEnabled, setRedisEnabled] = useState(true);
  const [redisKeyPrefix, setRedisKeyPrefix] = useState('anitrack:');
  const [redisDefaultTtl, setRedisDefaultTtl] = useState(300);
  const [showRedisPassword, setShowRedisPassword] = useState(false);
  const [redisTestResult, setRedisTestResult] = useState<RedisTestResponse | null>(null);

  const redisConfigQuery = useQuery({
    queryKey: ['admin-redis-config'],
    queryFn: adminApi.getRedisConfig,
    enabled: activeTab === 'redis',
  });

  const redisStatsQuery = useQuery({
    queryKey: ['admin-redis-stats'],
    queryFn: adminApi.getRedisStats,
    enabled: activeTab === 'redis',
    refetchInterval: activeTab === 'redis' ? 6000 : false,
  });

  const redisHydratedRef = useRef(false);

  useEffect(() => {
    if (redisConfigQuery.data && !redisHydratedRef.current) {
      const cfg = redisConfigQuery.data;
      setRedisUrl(cfg.redis_url || '');
      setRedisEnabled(cfg.enabled !== false);
      setRedisKeyPrefix(cfg.key_prefix || 'anitrack:');
      setRedisDefaultTtl(cfg.default_ttl || 300);
      redisHydratedRef.current = true;
    }
  }, [redisConfigQuery.data]);

  const testRedisMut = useMutation({
    mutationFn: (testReq: RedisTestRequest) => adminApi.testRedisConnection(testReq),
    onSuccess: (res) => {
      setRedisTestResult(res);
      if (res.success) {
        onToast(`Redis connection verified! Latency: ${res.latency_ms ?? 0}ms`, 'ok');
      } else {
        onToast(res.message || res.error_detail || 'Redis connection test failed', 'err');
      }
      qc.invalidateQueries({ queryKey: ['admin-redis-stats'] });
      qc.invalidateQueries({ queryKey: ['admin-redis-config'] });
    },
    onError: (err: unknown) => {
      const msg = extractErrorMessage(err, 'Redis connection probe failed');
      onToast(msg, 'err');
    },
  });

  const saveRedisConfigMut = useMutation({
    mutationFn: (payload: RedisConfigPayload) => adminApi.updateRedisConfig(payload),
    onSuccess: () => {
      redisHydratedRef.current = false;
      qc.invalidateQueries({ queryKey: ['admin-redis-config'] });
      qc.invalidateQueries({ queryKey: ['admin-redis-stats'] });
      onToast('Distributed Redis configuration saved and reloaded!');
    },
    onError: (err: unknown) => {
      const msg = extractErrorMessage(err, 'Failed to save Redis configuration');
      onToast(msg, 'err');
    },
  });

  const settingsMap = new Map((settingsQuery.data ?? []).map((s) => [s.key, s]));

  const getSetting = (key: string) => settingsMap.get(key);

  const handleSaveStringSetting = (key: string) => {
    const val = draftStrings[key];
    if (val === undefined) return;
    updateSettingMut.mutate({ key, value: val });
  };

  const handleSaveNumberSetting = (key: string, num: number) => {
    if (isNaN(num) || num < 1) {
      onToast('Please enter a valid positive number (minimum 1).', 'err');
      return;
    }
    updateSettingMut.mutate({ key, value: num });
  };

  // Grouped Feature Flag Keys
  const clientPageFlags = [
    { key: 'page_feed_enabled', label: 'Community Feed & News Tab', hint: 'Main bottom-bar / sidebar route to user discussions & editorial articles' },
    { key: 'page_social_enabled', label: 'Social Lounge & Community Tab', hint: 'Main bottom-bar route to Social Lounge and user discussions' },
    { key: 'community_posts_enabled', label: 'Community Post & Review Authoring', hint: 'Allow community social posts and news discussion authoring' },
    { key: 'page_schedule_enabled', label: 'Airing Calendar Route', hint: 'Calendar route displaying upcoming episode broadcasts' },
    { key: 'page_tier_list_enabled', label: 'Tier List Maker Studio', hint: 'Interactive S/A/B/C/D character & anime ranking canvas' },
    { key: 'page_compare_enabled', label: 'Anime Versus Matrix', hint: 'Side-by-side metric comparison between two franchise entries' },
    { key: 'page_tournaments_enabled', label: 'Seasonal Bracket Tournaments', hint: 'Community knockout predictions & matchup voting' },
    { key: 'page_watch_party_enabled', label: 'Live Watch Party Rooms', hint: 'Real-time synchronized playback chat & reaction hubs' },
  ];

  const discoverSectionFlags = [
    { key: 'section_hero_slideshow_enabled', label: 'Hero Spotlight Slideshow', hint: 'Display curated hero banner slideshow at the top of Discover' },
    { key: 'section_podium_enabled', label: 'Hall of Fame Podium', hint: 'Display Top 3 Gold/Silver/Bronze podium ranking shelf' },
    { key: 'section_recommendations_rail_enabled', label: 'Personalized Recommendations Rail', hint: 'Display adaptive recommendations based on user affinity' },
    { key: 'section_schedule_bar_enabled', label: 'Airing Schedule Shortcut Bar', hint: 'Display horizontal quick-jump ticker for weekly airing episodes' },
    { key: 'section_genre_rails_enabled', label: 'Genre & Categorical Shelves', hint: 'Display horizontal anime carousels grouped by genre and criteria' },
  ];

  const animeExperienceFlags = [
    { key: 'feature_manga_bridge_enabled', label: 'Where Anime Left Off (Manga Bridge)', hint: 'Provides exact chapter continuations on anime detail pages' },
    { key: 'feature_binge_planner_enabled', label: 'Binge Pace & Schedule Calculator', hint: 'Calculates completion dates based on custom episodes-per-day pace' },
    { key: 'feature_franchise_graph_enabled', label: 'Franchise Timeline Watch Order', hint: 'Visual prequel/sequel/side-story chronological diagram' },
    { key: 'feature_seiyuu_graph_enabled', label: 'Voice Actor (Seiyuu) Constellation', hint: 'Shared voice actor network graph across anime roles' },
    { key: 'feature_theme_vault_enabled', label: 'Theme Song Vault', hint: 'OP & ED streaming audio tracks with external music links' },
    { key: 'feature_journey_receipt_enabled', label: 'Journey Memory Receipt', hint: 'Generates personal aesthetic shareable watch journey summaries' },
    { key: 'feature_calendar_sync_enabled', label: '1-Click Calendar Sync', hint: 'Google Calendar and iCal episode broadcast subscription links' },
    { key: 'feature_creator_studio_enabled', label: 'Creator Studio Social Cards', hint: 'Social image generator for Instagram, YouTube, and X' },
  ];

  const notificationFlags = [
    {
      key: 'feature_notifications_os_enabled',
      label: 'OS Native & Browser Popups',
      hint: 'Allow Windows, macOS, Linux, Android, iOS, and Web system notifications',
    },
    {
      key: 'feature_notifications_card_bell_enabled',
      label: 'Anime Card & Detail Bell Icons',
      hint: 'Display per-anime reminder bell toggles on Discover, Search, and Anime Detail cards',
    },
    {
      key: 'feature_notifications_schedule_enabled',
      label: 'Schedule Airing Reminders',
      hint: 'Enable episode countdown bells and local airing alerts on the Airing Schedule page',
    },
    {
      key: 'feature_notifications_watchlist_enabled',
      label: 'Watchlist Episode Alerts',
      hint: 'Notify users automatically for WATCHING episodes and PLAN TO WATCH premieres',
    },
    {
      key: 'feature_notifications_interests_enabled',
      label: 'Taste & Interest Recommendations',
      hint: 'Notify users when top-scoring seasonal/trending shows match their learned affinity',
    },
    {
      key: 'feature_notifications_posts_enabled',
      label: 'Official News & Blog Alerts',
      hint: 'Notify subscribers whenever editorial articles or news announcements are published',
    },
  ];

  const KNOWN_FLAG_KEYS = new Set([
    'feature_notifications_enabled',
    'feature_notifications_os_enabled',
    'feature_notifications_card_bell_enabled',
    'feature_notifications_watchlist_enabled',
    'feature_notifications_interests_enabled',
    'feature_notifications_posts_enabled',
    'feature_notifications_schedule_enabled',
    'notifications_default_lead_minutes',
    'notifications_interest_daily_cap',
    'notifications_retention_days',
    'page_feed_enabled',
    'page_social_enabled',
    'community_posts_enabled',
    'page_schedule_enabled',
    'page_tier_list_enabled',
    'page_compare_enabled',
    'page_tournaments_enabled',
    'page_watch_party_enabled',
    'section_hero_slideshow_enabled',
    'section_podium_enabled',
    'section_recommendations_rail_enabled',
    'section_schedule_bar_enabled',
    'section_genre_rails_enabled',
    'feature_launch_ad_enabled',
    'launch_ad_payload',
    'mvp_mode',
    'vibe_search_enabled',
    'feature_manga_bridge_enabled',
    'feature_binge_planner_enabled',
    'feature_franchise_graph_enabled',
    'feature_seiyuu_graph_enabled',
    'feature_theme_vault_enabled',
    'feature_journey_receipt_enabled',
    'feature_calendar_sync_enabled',
    'feature_creator_studio_enabled',
    'maintenance_mode',
    'allow_registration',
    'anitrack_ratings_enabled',
    'anilist_sync_enabled',
    'social_webhooks_enabled',
    'max_watchlist_guest_preview',
    'discord_webhook_url',
    'telegram_bot_token',
    'telegram_channel_id',
    'discover_rails_config',
    'storage_config',
    'auth_security_config',
    'auth_email_config',
    'auth_oauth_config',
    'redis_config',
    'admin_max_concurrent_sessions',
    'content_studio_settings',
    'rate_limit_enabled',
    'jikan_enabled',
    'sync_airing_hours',
    'sync_finished_days',
    'max_daily_llm_tokens',
    'max_daily_email_dispatches',
  ]);

  const openLaunchAdModal = () => {
    const raw = getSetting('launch_ad_payload')?.value;
    const p = (typeof raw === 'object' && raw !== null ? raw : {}) as Record<string, string>;
    setAdTitle(p.title || 'AniTrack Supporter Pro');
    setAdSubtitle(p.subtitle || 'Support independent anime tracking & get exclusive badges, custom theme styles, and cloud backups.');
    setAdBadge(p.badge_label || 'Sponsored');
    setAdImageUrl(p.image_url || 'https://images.unsplash.com/photo-1578632767115-351597cf2477?w=800&auto=format&fit=crop&q=80');
    setAdActionLabel(p.action_label || 'Learn More');
    setAdActionUrl(p.action_url || 'https://github.com');
    setShowLaunchAdModal(true);
  };

  const handleSaveLaunchAd = async (e: React.FormEvent) => {
    e.preventDefault();
    const payload = {
      title: adTitle.trim(),
      subtitle: adSubtitle.trim(),
      badge_label: adBadge.trim() || 'Sponsored',
      image_url: adImageUrl.trim(),
      action_label: adActionLabel.trim() || 'Learn More',
      action_url: adActionUrl.trim(),
    };
    try {
      await updateSettingMut.mutateAsync({ key: 'launch_ad_payload', value: payload });
      setShowLaunchAdModal(false);
    } catch {
      // Error toast is handled by updateSettingMut.onError
    }
  };

  const openObjectEditor = (key: string, value: unknown) => {
    setEditingObjectKey(key);
    setEditingObjectJson(JSON.stringify(value, null, 2));
    setJsonError(null);
  };

  const handleSaveObjectJson = async (e: React.FormEvent) => {
    e.preventDefault();
    if (!editingObjectKey) return;
    try {
      const parsed = JSON.parse(editingObjectJson);
      await updateSettingMut.mutateAsync({ key: editingObjectKey, value: parsed });
      setEditingObjectKey(null);
      setJsonError(null);
    } catch (err: unknown) {
      if (err instanceof SyntaxError) {
        setJsonError(err.message || 'Invalid JSON syntax');
      }
      // API error toast is handled by updateSettingMut.onError
    }
  };

  const unmappedSettings = (settingsQuery.data ?? []).filter((s) => !KNOWN_FLAG_KEYS.has(s.key));

  // ── Batch Cache Activity Dialog ──────────────────────────────────────────
  const BatchCacheDialog = showBatchDialog ? (
    <div className="fixed inset-0 z-[200] flex items-center justify-center bg-slate-950/70 backdrop-blur-sm">
      <div className="glass-surface-overlay relative w-full max-w-lg mx-4 rounded-2xl border border-slate-200/80 dark:border-white/10 overflow-hidden animate-scale-in">
        {/* Top accent bar */}
        <div
          className={`h-1 w-full ${
            batchDialogPhase === 'running'
              ? 'bg-gradient-to-r from-orange-500 via-amber-400 to-orange-500 animate-pulse'
              : batchDialogPhase === 'done'
              ? 'bg-emerald-500'
              : 'bg-red-500'
          }`}
        />

        {/* Header */}
        <div className="flex items-start justify-between px-5 pt-5 pb-3">
          <div className="flex items-center gap-3">
            <div
              className={`flex h-9 w-9 items-center justify-center rounded-xl ${
                batchDialogPhase === 'running'
                  ? 'bg-orange-500/15'
                  : batchDialogPhase === 'done'
                  ? 'bg-emerald-500/15'
                  : 'bg-red-500/15'
              }`}
            >
              {batchDialogPhase === 'running' ? (
                <IconDownload className="h-4 w-4 text-orange-500 animate-bounce" />
              ) : batchDialogPhase === 'done' ? (
                <IconCheckCircle className="h-4 w-4 text-emerald-500" />
              ) : (
                <IconXCircle className="h-4 w-4 text-red-500" />
              )}
            </div>
            <div>
              <h3 className="text-sm font-bold text-slate-900 dark:text-white">
                {batchDialogPhase === 'running'
                  ? 'Streaming Assets to Storage'
                  : batchDialogPhase === 'done'
                  ? 'Cache Batch Complete'
                  : 'Cache Batch Failed'}
              </h3>
              <p className="text-[11px] text-slate-500 dark:text-slate-400">
                {batchDialogPhase === 'running'
                  ? `Processing up to ${storageBatchLimit} uncached titles...`
                  : batchDialogPhase === 'done'
                  ? `${storageBatchResult?.cached ?? 0} images cached · ${storageBatchResult?.skipped ?? 0} skipped · ${storageBatchResult?.failed ?? 0} failed`
                  : 'An error occurred during the batch operation.'}
              </p>
            </div>
          </div>
          {batchDialogPhase !== 'running' && (
            <button
              onClick={() => setShowBatchDialog(false)}
              className="rounded-lg p-1.5 text-slate-400 hover:bg-slate-100 dark:hover:bg-slate-800 hover:text-slate-700 dark:hover:text-slate-200 transition"
            >
              <IconX className="h-4 w-4" />
            </button>
          )}
        </div>

        {/* Live Log Stream */}
        <div className="mx-5 mb-4 rounded-xl bg-slate-950 border border-white/5 overflow-hidden">
          <div className="flex items-center gap-2 px-3 py-2 border-b border-white/5">
            <div className="h-2.5 w-2.5 rounded-full bg-red-500/70" />
            <div className="h-2.5 w-2.5 rounded-full bg-amber-500/70" />
            <div className="h-2.5 w-2.5 rounded-full bg-emerald-500/70" />
            <span className="ml-1 text-[10px] font-mono text-slate-500">cache-batch-log</span>
            {batchDialogPhase === 'running' && (
              <span className="ml-auto flex items-center gap-1 text-[10px] font-mono text-orange-400">
                <span className="inline-block h-1.5 w-1.5 rounded-full bg-orange-400 animate-pulse" />
                LIVE
              </span>
            )}
          </div>
          <div
            className="h-48 overflow-y-auto p-3 space-y-1.5 font-mono text-[11px] leading-relaxed"
            ref={(el) => { if (el) el.scrollTop = el.scrollHeight; }}
          >
            {batchDialogLog
              .filter((e): e is { text: string; type: 'info' | 'ok' | 'err' | 'skip' } => Boolean(e && e.type))
              .map((entry, i) => (
                <div key={i} className="flex items-start gap-2 animate-fade-in">
                  <span
                    className={`mt-px shrink-0 flex items-center justify-center ${
                      entry?.type === 'ok'
                        ? 'text-emerald-400'
                        : entry?.type === 'err'
                        ? 'text-red-400'
                        : entry?.type === 'skip'
                        ? 'text-blue-400'
                        : 'text-slate-400'
                    }`}
                  >
                    {entry?.type === 'ok' ? (
                      <IconCheck className="h-3 w-3" />
                    ) : entry?.type === 'err' ? (
                      <IconX className="h-3 w-3" />
                    ) : entry?.type === 'skip' ? (
                      <span className="font-mono text-xs">&rarr;</span>
                    ) : (
                      <span className="font-mono text-xs">&bull;</span>
                    )}
                  </span>
                  <span
                    className={
                      entry?.type === 'ok'
                        ? 'text-emerald-300'
                        : entry?.type === 'err'
                        ? 'text-red-300'
                        : entry?.type === 'skip'
                        ? 'text-blue-300'
                        : 'text-slate-300'
                    }
                  >
                    {entry?.text ?? ''}
                  </span>
                </div>
              ))}
            {batchDialogPhase === 'running' && (
              <div className="flex items-center gap-2 text-slate-500">
                <span>·</span>
                <span className="inline-flex gap-0.5">
                  <span className="animate-bounce [animation-delay:0ms]">.</span>
                  <span className="animate-bounce [animation-delay:150ms]">.</span>
                  <span className="animate-bounce [animation-delay:300ms]">.</span>
                </span>
              </div>
            )}
          </div>
        </div>

        {/* Summary Stats (done only) */}
        {batchDialogPhase === 'done' && storageBatchResult && (
          <div className="mx-5 mb-5 grid grid-cols-4 gap-2 text-center text-xs">
            <div className="rounded-lg bg-slate-50 dark:bg-white/[0.03] border border-slate-200 dark:border-white/5 p-2.5">
              <div className="text-[10px] text-slate-500 mb-0.5">Scanned</div>
              <div className="font-mono font-bold text-slate-800 dark:text-slate-100">{storageBatchResult.scanned}</div>
            </div>
            <div className="rounded-lg bg-emerald-500/10 border border-emerald-500/20 p-2.5">
              <div className="text-[10px] text-emerald-600 dark:text-emerald-400 mb-0.5">Cached</div>
              <div className="font-mono font-bold text-emerald-700 dark:text-emerald-300">{storageBatchResult.cached}</div>
            </div>
            <div className="rounded-lg bg-blue-500/10 border border-blue-500/20 p-2.5">
              <div className="text-[10px] text-blue-600 dark:text-blue-400 mb-0.5">Skipped</div>
              <div className="font-mono font-bold text-blue-700 dark:text-blue-300">{storageBatchResult.skipped}</div>
            </div>
            <div className={`rounded-lg p-2.5 border ${storageBatchResult.failed > 0 ? 'bg-red-500/10 border-red-500/20' : 'bg-slate-50 dark:bg-white/[0.03] border-slate-200 dark:border-white/5'}`}>
              <div className={`text-[10px] mb-0.5 ${storageBatchResult.failed > 0 ? 'text-red-600 dark:text-red-400' : 'text-slate-500'}`}>Failed</div>
              <div className={`font-mono font-bold ${storageBatchResult.failed > 0 ? 'text-red-700 dark:text-red-300' : 'text-slate-800 dark:text-slate-100'}`}>{storageBatchResult.failed}</div>
            </div>
          </div>
        )}

        {/* Close / Run Again */}
        {batchDialogPhase !== 'running' && (
          <div className="flex gap-2 mx-5 mb-5">
            <button
              onClick={() => setShowBatchDialog(false)}
              className="flex-1 rounded-lg border border-slate-200 dark:border-white/10 px-4 py-2 text-xs font-semibold text-slate-700 dark:text-slate-200 hover:bg-slate-50 dark:hover:bg-white/5 transition"
            >
              Close
            </button>
            <button
              onClick={() => {
                batchCacheMut.mutate({ limit: storageBatchLimit });
              }}
              className="flex-1 rounded-lg bg-orange-600 hover:bg-orange-500 px-4 py-2 text-xs font-semibold text-white transition"
            >
              Run Another Batch
            </button>
          </div>
        )}
      </div>
    </div>
  ) : null;

  return (
    <div className="space-y-6">
      {BatchCacheDialog}
      {/* Header & Tabs */}
      <div className="space-y-4">
        <div className="flex flex-col sm:flex-row sm:items-center justify-between gap-3">
          <div className="flex items-center gap-3 min-w-0">
            <div className="h-10 w-10 rounded-xl bg-gradient-to-br from-orange-500/20 to-amber-500/10 border border-orange-500/25 flex items-center justify-center text-orange-500 shrink-0">
              <IconSliders className="h-5 w-5" />
            </div>
            <div className="min-w-0">
              <h1 className="text-xl font-bold tracking-tight text-slate-900 dark:text-white">
                System Settings &amp; Governance
              </h1>
              <p className="text-xs text-slate-500 dark:text-slate-400">
                Control client remote feature switches, operational guardrails, object storage, caching, auth identity providers, and broadcasts.
              </p>
            </div>
          </div>
          {!canWriteSettings && (
            <span className="inline-flex items-center gap-1.5 rounded-lg border border-amber-500/30 bg-amber-500/10 px-2.5 py-1 text-[11px] font-semibold text-amber-600 dark:text-amber-300 shrink-0 self-start sm:self-auto">
              <IconLock className="h-3.5 w-3.5" />
              Read-Only Mode
            </span>
          )}
        </div>

        {/* Semantic Sub-Navigation */}
        <div className="flex items-center">
          <AppTabs
            size="md"
            value={activeTab}
            onChange={(tab) => setActiveTab(tab)}
            className="max-w-full"
            items={[
              { id: 'features', label: 'App Features', icon: <IconSliders className="h-3.5 w-3.5" /> },
              { id: 'operations', label: 'Operations & Security', icon: <IconLock className="h-3.5 w-3.5" /> },
              ...(canReadSensitiveSettings
                ? [
                    { id: 'storage' as const, label: 'Cloudflare R2 & Storage', icon: <IconCloud className="h-3.5 w-3.5" /> },
                    { id: 'redis' as const, label: 'Redis & Cache', icon: <IconDatabase className="h-3.5 w-3.5" /> },
                    { id: 'auth-security' as const, label: 'Auth & Identity', icon: <IconShield className="h-3.5 w-3.5" /> },
                  ]
                : []),
              { id: 'ai-llm', label: 'AI & LLM APIs', icon: <IconZap className="h-3.5 w-3.5" /> },
              { id: 'broadcast', label: 'Social Broadcast', icon: <IconBell className="h-3.5 w-3.5" /> },
            ]}
          />
        </div>
      </div>

      {!canWriteSettings && (
        <div className="rounded-xl border border-amber-500/30 bg-amber-500/10 px-4 py-3 flex items-center gap-2.5 text-xs text-amber-700 dark:text-amber-300">
          <IconAlertTriangle className="h-4 w-4 shrink-0" />
          <span>
            Read-only access: your role has <code className="font-mono">settings:read</code> without{' '}
            <code className="font-mono">settings:write</code>. Sign in as a Super Admin or request write permission to save changes.
          </span>
        </div>
      )}

      {/* Tab 1: App Features & Navigation Switches */}
      {activeTab === 'features' && (
        <div className="space-y-6 animate-tab-enter gpu-layer">
          {/* Client Navigation Routes */}
          <div className="rounded-xl border border-slate-200 dark:border-white/10 bg-white dark:bg-[#141b29] p-5 space-y-4 shadow-xs">
            <div>
              <h3 className="text-sm font-semibold flex items-center gap-2">
                <IconLayers className="h-4 w-4 text-orange-500" />
                Client Navigation Pages &amp; Bottom Bar Routes
              </h3>
              <p className="text-[11px] text-slate-500 dark:text-slate-400 mt-0.5">
                Enable or hide specific screens in the client navigation tree on the fly without republishing app stores.
              </p>
            </div>

            <div className="grid grid-cols-1 sm:grid-cols-2 lg:grid-cols-3 gap-3">
              {clientPageFlags.map((item) => {
                const setting = getSetting(item.key);
                const isEnabled = typeof setting?.value === 'boolean' ? setting.value : true;
                return (
                  <div
                    key={item.key}
                    className="rounded-xl border border-slate-200 dark:border-white/10 p-3.5 flex items-center justify-between gap-3 bg-slate-50/50 dark:bg-white/[0.02]"
                  >
                    <div className="min-w-0">
                      <div className="text-xs font-semibold text-slate-800 dark:text-slate-200 truncate">
                        {item.label}
                      </div>
                      <div className="text-[11px] text-slate-500 dark:text-slate-400 mt-0.5 line-clamp-1">
                        {item.hint}
                      </div>
                    </div>
                    <SettingSwitch
                      checked={isEnabled}
                      onChange={() => updateSettingMut.mutate({ key: item.key, value: !isEnabled })}
                      disabled={!canWriteSettings || updateSettingMut.isPending}
                      ariaLabel={`Toggle ${item.label}`}
                    />
                  </div>
                );
              })}
            </div>
          </div>

          {/* Discover Screen Sections & Surfaces */}
          <div className="rounded-xl border border-slate-200 dark:border-white/10 bg-white dark:bg-[#141b29] p-5 space-y-4 shadow-xs">
            <div className="flex flex-col sm:flex-row sm:items-center justify-between gap-3">
              <div>
                <h3 className="text-sm font-semibold flex items-center gap-2">
                  <IconSliders className="h-4 w-4 text-orange-500" />
                  Discover Screen Surfaces &amp; Rail Visibility
                </h3>
                <p className="text-[11px] text-slate-500 dark:text-slate-400 mt-0.5">
                  Turn entire sections on/off across the client home and explore tabs.
                </p>
              </div>
              <button
                type="button"
                onClick={() => {
                  if (onNavigate) {
                    onNavigate('discover');
                  } else {
                    window.location.hash = '#discover';
                  }
                }}
                className="inline-flex items-center gap-1.5 px-3 py-1.5 rounded-lg border border-orange-500/30 bg-orange-500/10 hover:bg-orange-500/20 text-orange-600 dark:text-orange-400 text-xs font-semibold transition shrink-0 self-start sm:self-auto"
              >
                <IconSliders className="h-3.5 w-3.5" />
                <span>Customize Rail Orders &amp; Limits</span>
                <IconExternalLink className="h-3 w-3 opacity-70" />
              </button>
            </div>

            <div className="grid grid-cols-1 sm:grid-cols-2 lg:grid-cols-3 gap-3">
              {discoverSectionFlags.map((item) => {
                const setting = getSetting(item.key);
                const isEnabled = typeof setting?.value === 'boolean' ? setting.value : true;
                return (
                  <div
                    key={item.key}
                    className="rounded-xl border border-slate-200 dark:border-white/10 p-3.5 flex items-center justify-between gap-3 bg-slate-50/50 dark:bg-white/[0.02]"
                  >
                    <div className="min-w-0">
                      <div className="text-xs font-semibold text-slate-800 dark:text-slate-200 truncate">
                        {item.label}
                      </div>
                      <div className="text-[11px] text-slate-500 dark:text-slate-400 mt-0.5 line-clamp-1">
                        {item.hint}
                      </div>
                    </div>
                    <SettingSwitch
                      checked={isEnabled}
                      onChange={() => updateSettingMut.mutate({ key: item.key, value: !isEnabled })}
                      disabled={!canWriteSettings || updateSettingMut.isPending}
                      ariaLabel={`Toggle ${item.label}`}
                    />
                  </div>
                );
              })}
            </div>
          </div>

          {/* MVP Scope Focus Mode */}
          {(() => {
            const s = getSetting('mvp_mode');
            const isMvp = typeof s?.value === 'boolean' ? s.value : false;
            return (
              <div className="rounded-xl border border-slate-200 dark:border-white/10 bg-white dark:bg-[#141b29] p-5 space-y-3 shadow-xs">
                <div className="flex flex-col sm:flex-row sm:items-center justify-between gap-3">
                  <div>
                    <div className="flex items-center gap-2">
                      <IconTarget className="h-4 w-4 text-orange-500" />
                      <h3 className="text-sm font-semibold">
                        MVP Core Focus Mode
                      </h3>
                      <span className="font-mono text-[10px] text-orange-600 dark:text-orange-400 bg-orange-500/15 px-1.5 py-0.5 rounded">
                        mvp_mode
                      </span>
                    </div>
                    <p className="text-[11px] text-slate-500 dark:text-slate-400 mt-1 max-w-2xl leading-relaxed">
                      Hide experimental social/community modules (Feed, Social Lounge, Tournaments, Tier Lists, Watch Parties) while keeping core MVP workflows (AniList OAuth &amp; Watchlist Sync, Search, Airing Schedule, Regional Audio, and Continuation Bridge) active.
                    </p>
                  </div>
                  <div className="flex items-center gap-3 shrink-0">
                    <span
                      className={`rounded px-2.5 py-1 text-[11px] font-mono font-bold uppercase tracking-wider ${
                        isMvp ? 'bg-amber-500/15 text-amber-500' : 'bg-slate-500/15 text-slate-500 dark:text-slate-400'
                      }`}
                    >
                      {isMvp ? 'MVP Focused' : 'Full Suite'}
                    </span>
                    <SettingSwitch
                      checked={isMvp}
                      onChange={() => updateSettingMut.mutate({ key: 'mvp_mode', value: !isMvp })}
                      disabled={!canWriteSettings || updateSettingMut.isPending}
                      ariaLabel="Toggle MVP Core Focus Mode"
                    />
                  </div>
                </div>
              </div>
            );
          })()}

          {/* OAuth 2.0 & Sign-In Identity Quick Switches */}
          {canReadSensitiveSettings && (
            <div className="rounded-xl border border-slate-200 dark:border-white/10 bg-white dark:bg-[#141b29] p-5 space-y-4 shadow-xs">
              <div className="flex flex-col sm:flex-row sm:items-center justify-between gap-3">
                <div>
                  <h3 className="text-sm font-semibold flex items-center gap-2">
                    <IconShield className="h-4 w-4 text-orange-500" />
                    OAuth 2.0 &amp; Authentication Sign-In Channels
                  </h3>
                  <p className="text-[11px] text-slate-500 dark:text-slate-400 mt-0.5">
                    Enable or disable AniList OAuth (two-way watchlist sync), social login providers, and Email/SMS OTP verification.
                  </p>
                </div>
                <button
                  type="button"
                  onClick={() => setActiveTab('auth-security')}
                  className="inline-flex items-center gap-1.5 px-3 py-1.5 rounded-lg border border-orange-500/30 bg-orange-500/10 hover:bg-orange-500/20 text-orange-600 dark:text-orange-400 text-xs font-semibold transition shrink-0 self-start sm:self-auto cursor-pointer"
                >
                  <IconKey className="h-3.5 w-3.5" />
                  <span>Configure Client IDs &amp; Keys</span>
                </button>
              </div>

              <div className="grid grid-cols-1 sm:grid-cols-2 lg:grid-cols-3 gap-3">
                {(
                  [
                    {
                      channel: 'anilist' as const,
                      label: 'AniList OAuth 2.0',
                      hint: anilistClientId
                        ? `Client ID: ${anilistClientId}`
                        : 'Required for AniList login & two-way watchlist sync',
                      enabled: anilistEnabled,
                    },
                    {
                      channel: 'google' as const,
                      label: 'Google OAuth Sign-In',
                      hint: googleClientId ? 'Client ID configured' : 'Configure client ID in Auth & Identity',
                      enabled: googleEnabled,
                    },
                    {
                      channel: 'github' as const,
                      label: 'GitHub OAuth Sign-In',
                      hint: githubClientId ? 'Client ID configured' : 'Configure client ID & secret in Auth & Identity',
                      enabled: githubEnabled,
                    },
                    {
                      channel: 'discord' as const,
                      label: 'Discord OAuth Sign-In',
                      hint: discordClientId ? 'Client ID configured' : 'Configure client ID & secret in Auth & Identity',
                      enabled: discordEnabled,
                    },
                    {
                      channel: 'email_otp' as const,
                      label: 'Email OTP Verification',
                      hint: smtpHost ? `SMTP: ${smtpHost}` : '6-digit verification codes via SMTP / dev console',
                      enabled: emailOtpEnabled,
                    },
                    {
                      channel: 'sms_otp' as const,
                      label: 'SMS OTP Gateway',
                      hint: `Provider: ${smsConfig.provider}`,
                      enabled: smsConfig.enabled,
                    },
                  ] as const
                ).map((item) => (
                  <div
                    key={item.channel}
                    className="rounded-xl border border-slate-200 dark:border-white/10 p-3.5 flex items-center justify-between gap-3 bg-slate-50/50 dark:bg-white/[0.02]"
                  >
                    <div className="min-w-0">
                      <div className="flex items-center gap-2">
                        <span className="text-xs font-semibold text-slate-800 dark:text-slate-200 truncate">
                          {item.label}
                        </span>
                        <span
                          className={`rounded px-1.5 py-0.5 text-[9px] font-mono font-bold uppercase ${
                            item.enabled
                              ? 'bg-emerald-500/15 text-emerald-600 dark:text-emerald-400'
                              : 'bg-slate-200 dark:bg-white/10 text-slate-500 dark:text-slate-400'
                          }`}
                        >
                          {item.enabled ? 'ON' : 'OFF'}
                        </span>
                      </div>
                      <div className="text-[11px] text-slate-500 dark:text-slate-400 mt-0.5 line-clamp-1">
                        {item.hint}
                      </div>
                    </div>
                    <SettingSwitch
                      checked={item.enabled}
                      disabled={!canWriteSettings || quickToggleAuthChannelMut.isPending}
                      onChange={() => quickToggleAuthChannelMut.mutate(item.channel)}
                      ariaLabel={`Toggle ${item.label}`}
                    />
                  </div>
                ))}
              </div>
            </div>
          )}

          {/* AI Vibe Search Engine & Discovery Flags */}
          <div className="rounded-xl border border-slate-200 dark:border-white/10 bg-white dark:bg-[#141b29] p-5 space-y-4 shadow-xs">
            <div className="flex flex-col sm:flex-row sm:items-center justify-between gap-3">
              <div>
                <h3 className="text-sm font-semibold flex items-center gap-2">
                  <IconSearchMinimal className="h-4 w-4 text-orange-500" />
                  AI Vibe Search &amp; Natural Language Discovery Engine
                </h3>
                <p className="text-[11px] text-slate-500 dark:text-slate-400 mt-0.5">
                  Controls the AI semantic vibe matcher, conversational mood prompts, and aesthetic discovery on the client search screens and API.
                </p>
              </div>
              {(() => {
                const s = getSetting('vibe_search_enabled');
                const isEnabled = typeof s?.value === 'boolean' ? s.value : true;
                return (
                  <span
                    className={`rounded px-2.5 py-1 text-[11px] font-mono font-bold uppercase tracking-wider ${
                      isEnabled ? 'bg-emerald-500/15 text-emerald-500' : 'bg-rose-500/15 text-rose-500'
                    }`}
                  >
                    {isEnabled ? 'Engine Active' : 'Engine Disabled'}
                  </span>
                );
              })()}
            </div>

            {(() => {
              const s = getSetting('vibe_search_enabled');
              const isEnabled = typeof s?.value === 'boolean' ? s.value : true;
              return (
                <div className="rounded-xl border border-orange-500/30 bg-orange-500/[0.03] p-4 flex flex-col sm:flex-row sm:items-center justify-between gap-4">
                  <div className="space-y-1">
                    <div className="flex items-center gap-2">
                      <span className="text-xs font-bold text-slate-900 dark:text-slate-100">
                        Conversational Mood &amp; Vibe Search Engine
                      </span>
                      <span className="font-mono text-[10px] text-orange-600 dark:text-orange-400 bg-orange-500/15 px-1.5 py-0.5 rounded">
                        vibe_search_enabled
                      </span>
                    </div>
                    <p className="text-[11px] text-slate-500 dark:text-slate-400 max-w-2xl leading-relaxed">
                      Enables natural-language conversational queries (e.g. &ldquo;cozy winter rainy afternoon&rdquo;, &ldquo;high adrenaline cyberpunk tournament&rdquo;) using mood vector scoring and semantic keyword parsing on the client search screen. When disabled, the search endpoint returns a 503 service notice.
                    </p>
                  </div>

                  <SettingSwitch
                    checked={isEnabled}
                    onChange={() => updateSettingMut.mutate({ key: 'vibe_search_enabled', value: !isEnabled })}
                    disabled={!canWriteSettings || updateSettingMut.isPending}
                    ariaLabel="Toggle AI Vibe Search and Natural Language Discovery Engine"
                  />
                </div>
              );
            })()}
          </div>

          {/* Anime Experience & Media Modules */}
          <div className="rounded-xl border border-slate-200 dark:border-white/10 bg-white dark:bg-[#141b29] p-5 space-y-4 shadow-xs">
            <div>
              <h3 className="text-sm font-semibold flex items-center gap-2">
                <IconZap className="h-4 w-4 text-orange-500" />
                Anime Experience &amp; Deep Engagement Modules
              </h3>
              <p className="text-[11px] text-slate-500 dark:text-slate-400 mt-0.5">
                Toggle advanced discovery cards, franchise order graphs, and external integrations.
              </p>
            </div>

            <div className="grid grid-cols-1 sm:grid-cols-2 lg:grid-cols-3 gap-3">
              {animeExperienceFlags.map((item) => {
                const setting = getSetting(item.key);
                const isEnabled = typeof setting?.value === 'boolean' ? setting.value : true;
                return (
                  <div
                    key={item.key}
                    className="rounded-xl border border-slate-200 dark:border-white/10 p-3.5 flex items-center justify-between gap-3 bg-slate-50/50 dark:bg-white/[0.02]"
                  >
                    <div className="min-w-0">
                      <div className="text-xs font-semibold text-slate-800 dark:text-slate-200 truncate">
                        {item.label}
                      </div>
                      <div className="text-[11px] text-slate-500 dark:text-slate-400 mt-0.5 line-clamp-1">
                        {item.hint}
                      </div>
                    </div>
                    <SettingSwitch
                      checked={isEnabled}
                      onChange={() => updateSettingMut.mutate({ key: item.key, value: !isEnabled })}
                      disabled={!canWriteSettings || updateSettingMut.isPending}
                      ariaLabel={`Toggle ${item.label}`}
                    />
                  </div>
                );
              })}
            </div>
          </div>

          {/* App Launch Announcement & Sponsor Card */}
          {(() => {
            const flagSetting = getSetting('feature_launch_ad_enabled');
            const isEnabled = typeof flagSetting?.value === 'boolean' ? flagSetting.value : true;
            const payloadRaw = getSetting('launch_ad_payload')?.value;
            const payload = (typeof payloadRaw === 'object' && payloadRaw !== null ? payloadRaw : {}) as Record<string, string>;
            const title = payload.title || 'AniTrack Supporter Pro';
            const subtitle = payload.subtitle || 'Support independent anime tracking & get exclusive badges, custom theme styles, and cloud backups.';
            const badge = payload.badge_label || 'Sponsored';
            const imageUrl = payload.image_url || '';
            const actionLabel = payload.action_label || 'Learn More';
            const actionUrl = payload.action_url || '';

            return (
              <div className="rounded-xl border border-slate-200 dark:border-white/10 bg-white dark:bg-[#141b29] p-5 space-y-4 shadow-xs">
                <div className="flex flex-col sm:flex-row sm:items-center justify-between gap-3">
                  <div>
                    <h3 className="text-sm font-semibold flex items-center gap-2">
                      <IconSliders className="h-4 w-4 text-orange-500" />
                      App Launch Announcement &amp; Sponsor Card
                    </h3>
                    <p className="text-[11px] text-slate-500 dark:text-slate-400 mt-0.5">
                      Configure the initial promotional modal or sponsor banner presented when the client Flutter app boots.
                    </p>
                  </div>
                  <div className="flex items-center gap-3">
                    <span
                      className={`rounded px-2.5 py-1 text-[11px] font-mono font-bold uppercase tracking-wider ${
                        isEnabled ? 'bg-emerald-500/15 text-emerald-500' : 'bg-slate-500/15 text-slate-400'
                      }`}
                    >
                      {isEnabled ? 'Modal Active' : 'Modal Disabled'}
                    </span>
                    <SettingSwitch
                      checked={isEnabled}
                      onChange={() => updateSettingMut.mutate({ key: 'feature_launch_ad_enabled', value: !isEnabled })}
                      disabled={!canWriteSettings || updateSettingMut.isPending}
                      ariaLabel="Toggle App Launch Announcement and Sponsor Card"
                    />
                  </div>
                </div>

                {/* Card Preview & Action Bar */}
                <div className="rounded-xl border border-slate-200 dark:border-white/10 bg-slate-50/70 dark:bg-white/[0.02] p-4 flex flex-col md:flex-row items-start md:items-center justify-between gap-4">
                  <div className="flex items-start gap-3.5 min-w-0">
                    {imageUrl ? (
                      <img
                        src={imageUrl}
                        alt="Sponsor Banner Preview"
                        className="w-16 h-16 rounded-lg object-cover border border-slate-200 dark:border-white/10 shrink-0"
                      />
                    ) : (
                      <div className="w-16 h-16 rounded-lg bg-orange-500/10 border border-orange-500/20 flex items-center justify-center shrink-0 text-orange-500 font-bold text-xs uppercase">
                        Banner
                      </div>
                    )}
                    <div className="min-w-0">
                      <div className="flex items-center gap-2">
                        <span className="text-[10px] font-bold uppercase tracking-wider px-2 py-0.5 rounded bg-orange-500/15 text-orange-600 dark:text-orange-400">
                          {badge}
                        </span>
                        <h4 className="text-xs font-bold text-slate-800 dark:text-slate-200 truncate">
                          {title}
                        </h4>
                      </div>
                      <p className="text-[11px] text-slate-500 dark:text-slate-400 mt-1 line-clamp-2 max-w-xl">
                        {subtitle}
                      </p>
                      {actionUrl && (
                        <div className="text-[10px] font-mono text-slate-400 mt-1 flex items-center gap-1 truncate">
                          <span>Action: {actionLabel} &rarr;</span>
                          <span className="text-orange-500 underline truncate">{actionUrl}</span>
                        </div>
                      )}
                    </div>
                  </div>

                  <button
                    type="button"
                    onClick={openLaunchAdModal}
                    className="inline-flex items-center gap-2 px-3.5 py-2 rounded-xl border border-orange-500/30 bg-orange-500/10 hover:bg-orange-500/20 text-orange-600 dark:text-orange-400 text-xs font-semibold transition shrink-0 cursor-pointer"
                  >
                    <IconEditMinimal className="h-3.5 w-3.5" />
                    <span>Edit Announcement Payload</span>
                  </button>
                </div>
              </div>
            );
          })()}

          {/* Notification Engine, Kill Switches & Cross-Platform Dispatch Controls */}
          {(() => {
            const masterSetting = getSetting('feature_notifications_enabled');
            const masterEnabled = typeof masterSetting?.value === 'boolean' ? masterSetting.value : true;
            const leadSetting = getSetting('notifications_default_lead_minutes');
            const leadMinutes = String(leadSetting?.value ?? 15);
            const capSetting = getSetting('notifications_interest_daily_cap');
            const currentDailyCap = String(capSetting?.value ?? 2);
            const retentionSetting = getSetting('notifications_retention_days');
            const currentRetentionDays = String(retentionSetting?.value ?? 30);
            const stats = notifStatsQuery.data;
            const platformEntries = Object.entries(stats?.registered_devices_by_platform ?? {});

            return (
              <div className="rounded-xl border border-slate-200 dark:border-white/10 bg-white dark:bg-[#141b29] p-5 space-y-5 shadow-xs">
                <div className="flex flex-col lg:flex-row lg:items-center justify-between gap-4 border-b border-slate-200 dark:border-white/10 pb-4">
                  <div>
                    <h3 className="text-sm font-semibold flex items-center gap-2">
                      <IconBell className="h-4 w-4 text-orange-500" />
                      Notification Engine &amp; Granular Kill Switches
                    </h3>
                    <p className="text-[11px] text-slate-500 dark:text-slate-400 mt-0.5">
                      Control cross-platform notifications across Windows, Android, macOS, Linux, iOS, and Web. Master kill switch immediately disables all inbox, card bell, and OS alerts.
                    </p>
                  </div>
                  <div className="flex flex-wrap items-center gap-2.5">
                    <span
                      className={`rounded-lg px-2.5 py-1 text-[11px] font-mono font-bold uppercase tracking-wider ${
                        masterEnabled
                          ? 'bg-emerald-500/15 text-emerald-500 border border-emerald-500/20'
                          : 'bg-rose-500/15 text-rose-500 border border-rose-500/20'
                      }`}
                    >
                      {masterEnabled ? 'Engine Active' : 'Master Kill Switch On'}
                    </span>
                    <SettingSwitch
                      checked={masterEnabled}
                      onChange={() =>
                        updateSettingMut.mutate({
                          key: 'feature_notifications_enabled',
                          value: !masterEnabled,
                        })
                      }
                      disabled={!canWriteSettings || updateSettingMut.isPending}
                      ariaLabel="Master Notification Kill Switch"
                      inactiveClassName="bg-rose-600/80"
                    />
                  </div>
                </div>

                {!masterEnabled && (
                  <div className="rounded-xl border border-rose-500/30 bg-rose-500/10 px-4 py-3 flex items-center gap-3 text-xs text-rose-600 dark:text-rose-400">
                    <IconAlertTriangle className="h-4 w-4 shrink-0" />
                    <span>
                      Global Notification Kill Switch is active. Client notification bells, inbox endpoints, scheduled watchlist/interest jobs, and staff broadcasts are halted until re-enabled.
                    </span>
                  </div>
                )}

                {/* Granular Category & Surface Switches */}
                <div className="grid grid-cols-1 sm:grid-cols-2 lg:grid-cols-3 gap-3">
                  {notificationFlags.map((item) => {
                    const setting = getSetting(item.key);
                    const isEnabled = typeof setting?.value === 'boolean' ? setting.value : true;
                    return (
                      <div
                        key={item.key}
                        className={`rounded-xl border border-slate-200 dark:border-white/10 p-3.5 flex items-center justify-between gap-3 bg-slate-50/50 dark:bg-white/[0.02] transition ${
                          !masterEnabled ? 'opacity-60' : ''
                        }`}
                      >
                        <div className="min-w-0">
                          <div className="text-xs font-semibold text-slate-800 dark:text-slate-200">
                            {item.label}
                          </div>
                          <div className="text-[11px] text-slate-500 dark:text-slate-400 line-clamp-2 mt-0.5">
                            {item.hint}
                          </div>
                        </div>
                        <SettingSwitch
                          checked={isEnabled}
                          onChange={() => updateSettingMut.mutate({ key: item.key, value: !isEnabled })}
                          disabled={!canWriteSettings || updateSettingMut.isPending}
                          ariaLabel={`Toggle ${item.label}`}
                        />
                      </div>
                    );
                  })}
                </div>

                {/* Delivery Parameters & Live Engine Stats */}
                <div className="grid grid-cols-1 lg:grid-cols-2 gap-4 pt-1">
                  <div className="rounded-xl border border-slate-200 dark:border-white/10 bg-slate-50/60 dark:bg-white/[0.02] p-4 space-y-3">
                    <div className="text-xs font-semibold text-slate-800 dark:text-slate-200 flex items-center gap-2">
                      <IconSliders className="h-3.5 w-3.5 text-orange-500" />
                      Timing, Caps &amp; Retention
                    </div>
                    <div className="grid grid-cols-1 sm:grid-cols-3 gap-3 items-end">
                      <div>
                        <label className="block text-[11px] font-medium text-slate-500 dark:text-slate-400 mb-1">
                          Default Lead Window
                        </label>
                        <CustomSelect
                          value={leadMinutes}
                          onChange={(val) =>
                            updateSettingMut.mutate({
                              key: 'notifications_default_lead_minutes',
                              value: Number(val),
                            })
                          }
                          options={[
                            { value: '0', label: 'At broadcast' },
                            { value: '5', label: '5 min before' },
                            { value: '15', label: '15 min before' },
                            { value: '30', label: '30 min before' },
                            { value: '60', label: '60 min before' },
                          ]}
                          size="sm"
                        />
                      </div>
                      <div>
                        <label className="block text-[11px] font-medium text-slate-500 dark:text-slate-400 mb-1">
                          Interest Cap / Day
                        </label>
                        <div className="flex gap-1.5">
                          <input
                            type="number"
                            min={1}
                            max={20}
                            value={notifDailyCapDraft || currentDailyCap}
                            onChange={(e) => setNotifDailyCapDraft(e.target.value)}
                            className="w-full rounded-lg border border-slate-200 dark:border-white/10 bg-white dark:bg-[#0d111a] px-2.5 py-1.5 text-xs"
                          />
                          <button
                            type="button"
                            onClick={() => {
                              const parsed = Number(notifDailyCapDraft || currentDailyCap);
                              if (Number.isFinite(parsed) && parsed >= 1) {
                                updateSettingMut.mutate({
                                  key: 'notifications_interest_daily_cap',
                                  value: Math.round(parsed),
                                });
                              }
                            }}
                            className="rounded-lg border border-slate-200 dark:border-white/10 px-2.5 py-1.5 text-[11px] font-semibold hover:border-orange-500 transition cursor-pointer"
                          >
                            Set
                          </button>
                        </div>
                      </div>
                      <div>
                        <label className="block text-[11px] font-medium text-slate-500 dark:text-slate-400 mb-1">
                          Retention (Days)
                        </label>
                        <div className="flex gap-1.5">
                          <input
                            type="number"
                            min={1}
                            max={365}
                            value={notifRetentionDraft || currentRetentionDays}
                            onChange={(e) => setNotifRetentionDraft(e.target.value)}
                            className="w-full rounded-lg border border-slate-200 dark:border-white/10 bg-white dark:bg-[#0d111a] px-2.5 py-1.5 text-xs"
                          />
                          <button
                            type="button"
                            onClick={() => {
                              const parsed = Number(notifRetentionDraft || currentRetentionDays);
                              if (Number.isFinite(parsed) && parsed >= 1) {
                                updateSettingMut.mutate({
                                  key: 'notifications_retention_days',
                                  value: Math.round(parsed),
                                });
                              }
                            }}
                            className="rounded-lg border border-slate-200 dark:border-white/10 px-2.5 py-1.5 text-[11px] font-semibold hover:border-orange-500 transition cursor-pointer"
                          >
                            Set
                          </button>
                        </div>
                      </div>
                    </div>
                  </div>

                  <div className="rounded-xl border border-slate-200 dark:border-white/10 bg-slate-50/60 dark:bg-white/[0.02] p-4 flex flex-col justify-between gap-3">
                    <div className="flex items-center justify-between gap-2">
                      <span className="text-xs font-semibold text-slate-800 dark:text-slate-200 flex items-center gap-2">
                        <IconZap className="h-3.5 w-3.5 text-orange-500" />
                        Live Notification Telemetry
                      </span>
                      <button
                        type="button"
                        onClick={() => notifDispatchMut.mutate()}
                        disabled={notifDispatchMut.isPending || !masterEnabled}
                        className="inline-flex items-center gap-1.5 rounded-lg bg-orange-600 hover:bg-orange-500 disabled:opacity-50 text-white px-3 py-1.5 text-[11px] font-semibold transition cursor-pointer"
                      >
                        <IconRefresh className="h-3 w-3" />
                        <span>{notifDispatchMut.isPending ? 'Dispatching...' : 'Run Watchlist & Interest Dispatch'}</span>
                      </button>
                    </div>
                    <div className="grid grid-cols-3 gap-2 text-center">
                      <div className="rounded-lg border border-slate-200 dark:border-white/10 bg-white dark:bg-[#0d111a] py-2 px-2">
                        <div className="text-sm font-bold">{stats?.total_notifications ?? 0}</div>
                        <div className="text-[10px] text-slate-500">Total Stored</div>
                      </div>
                      <div className="rounded-lg border border-slate-200 dark:border-white/10 bg-white dark:bg-[#0d111a] py-2 px-2">
                        <div className="text-sm font-bold text-orange-500">{stats?.unread_notifications ?? 0}</div>
                        <div className="text-[10px] text-slate-500">Unread</div>
                      </div>
                      <div className="rounded-lg border border-slate-200 dark:border-white/10 bg-white dark:bg-[#0d111a] py-2 px-2">
                        <div className="text-sm font-bold text-emerald-500">{stats?.active_subscriptions ?? 0}</div>
                        <div className="text-[10px] text-slate-500">Bell Alerts</div>
                      </div>
                    </div>
                    <div className="flex flex-wrap items-center gap-1.5 text-[10px] text-slate-500 dark:text-slate-400">
                      <span className="font-semibold">Registered OS Endpoints:</span>
                      {platformEntries.length === 0 ? (
                        <span>None yet</span>
                      ) : (
                        platformEntries.map(([plat, count]) => (
                          <span
                            key={plat}
                            className="rounded px-2 py-0.5 bg-slate-200/70 dark:bg-white/10 text-slate-700 dark:text-slate-300 font-mono uppercase"
                          >
                            {plat}: {count}
                          </span>
                        ))
                      )}
                    </div>
                  </div>
                </div>

                {/* Staff Targeted / Global In-App + OS Broadcast Console */}
                <div className="rounded-xl border border-slate-200 dark:border-white/10 bg-slate-50/60 dark:bg-white/[0.02] p-4 space-y-3">
                  <div className="flex items-center justify-between gap-2">
                    <span className="text-xs font-semibold text-slate-800 dark:text-slate-200 flex items-center gap-2">
                      <IconSend className="h-3.5 w-3.5 text-orange-500" />
                      Broadcast App &amp; OS Notification
                    </span>
                    <span className="text-[11px] text-slate-500 dark:text-slate-400">
                      Leave Target User ID blank to reach all active accounts
                    </span>
                  </div>
                  <div className="grid grid-cols-1 sm:grid-cols-2 lg:grid-cols-4 gap-3">
                    <div>
                      <label className="block text-[11px] font-medium text-slate-500 dark:text-slate-400 mb-1">
                        Category
                      </label>
                      <CustomSelect
                        value={notifCategory}
                        onChange={(val) => setNotifCategory(val as NotificationCategoryType)}
                        options={[
                          { value: 'system', label: 'System Announcement' },
                          { value: 'episode_drop', label: 'New Episode Drop' },
                          { value: 'blog_news', label: 'Blog / Editorial News' },
                          { value: 'watchlist_airing', label: 'Watchlist Airing' },
                          { value: 'interest_match', label: 'Interest Highlight' },
                          { value: 'episode_reminder', label: 'Episode Reminder' },
                        ]}
                        size="sm"
                      />
                    </div>
                    <div>
                      <label className="block text-[11px] font-medium text-slate-500 dark:text-slate-400 mb-1">
                        Target User ID (Optional)
                      </label>
                      <input
                        type="text"
                        placeholder="All users if empty"
                        value={notifTargetUserId}
                        onChange={(e) => setNotifTargetUserId(e.target.value)}
                        className="w-full rounded-lg border border-slate-200 dark:border-white/10 bg-white dark:bg-[#0d111a] px-2.5 py-1.5 text-xs"
                      />
                    </div>
                    <div>
                      <label className="block text-[11px] font-medium text-slate-500 dark:text-slate-400 mb-1">
                        Anime ID (Optional)
                      </label>
                      <input
                        type="text"
                        placeholder="e.g. 16498"
                        value={notifAnimeId}
                        onChange={(e) => setNotifAnimeId(e.target.value)}
                        className="w-full rounded-lg border border-slate-200 dark:border-white/10 bg-white dark:bg-[#0d111a] px-2.5 py-1.5 text-xs"
                      />
                    </div>
                    <div>
                      <label className="block text-[11px] font-medium text-slate-500 dark:text-slate-400 mb-1">
                        Deep Link Route (Optional)
                      </label>
                      <input
                        type="text"
                        placeholder="e.g. /schedule or /feed"
                        value={notifRoute}
                        onChange={(e) => setNotifRoute(e.target.value)}
                        className="w-full rounded-lg border border-slate-200 dark:border-white/10 bg-white dark:bg-[#0d111a] px-2.5 py-1.5 text-xs"
                      />
                    </div>
                  </div>
                  <div className="grid grid-cols-1 lg:grid-cols-3 gap-3 items-end">
                    <div className="lg:col-span-1">
                      <label className="block text-[11px] font-medium text-slate-500 dark:text-slate-400 mb-1">
                        Notification Title
                      </label>
                      <input
                        type="text"
                        placeholder="Weekend Season Premiere Lineup Live"
                        value={notifTitle}
                        onChange={(e) => setNotifTitle(e.target.value)}
                        className="w-full rounded-lg border border-slate-200 dark:border-white/10 bg-white dark:bg-[#0d111a] px-3 py-1.5 text-xs"
                      />
                    </div>
                    <div className="lg:col-span-2 flex flex-col sm:flex-row gap-2">
                      <div className="flex-1">
                        <label className="block text-[11px] font-medium text-slate-500 dark:text-slate-400 mb-1">
                          Message Body
                        </label>
                        <input
                          type="text"
                          placeholder="Check the Airing Schedule to enable episode reminder bells for your seasonal picks."
                          value={notifBody}
                          onChange={(e) => setNotifBody(e.target.value)}
                          className="w-full rounded-lg border border-slate-200 dark:border-white/10 bg-white dark:bg-[#0d111a] px-3 py-1.5 text-xs"
                        />
                      </div>
                      <button
                        type="button"
                        onClick={() => notifBroadcastMut.mutate()}
                        disabled={
                          !masterEnabled ||
                          notifBroadcastMut.isPending ||
                          notifTitle.trim().length < 2 ||
                          notifBody.trim().length < 2
                        }
                        className="inline-flex items-center justify-center gap-1.5 rounded-xl bg-orange-600 hover:bg-orange-500 disabled:opacity-50 text-white px-4 py-2 text-xs font-semibold transition shrink-0 cursor-pointer sm:self-end"
                      >
                        <IconSend className="h-3.5 w-3.5" />
                        <span>{notifBroadcastMut.isPending ? 'Sending...' : 'Send Notification'}</span>
                      </button>
                    </div>
                  </div>
                </div>
              </div>
            );
          })()}
        </div>
      )}

      {/* Tab 2: Operations & Security */}
      {activeTab === 'operations' && (
        <div className="space-y-6 animate-tab-enter gpu-layer">
          <div className="grid grid-cols-1 md:grid-cols-2 gap-4">
            {/* Maintenance Mode */}
            {(() => {
              const s = getSetting('maintenance_mode');
              const val = Boolean(s?.value);
              return (
                <div className="rounded-xl border border-slate-200 dark:border-white/10 bg-white dark:bg-[#141b29] p-5 flex flex-col justify-between shadow-xs">
                  <div>
                    <div className="flex items-center justify-between">
                      <span className="text-sm font-semibold flex items-center gap-2">
                        <IconLock className="h-4 w-4 text-orange-500" />
                        Maintenance Mode
                      </span>
                      <span
                        className={`rounded px-2 py-0.5 text-[10px] font-mono font-bold uppercase ${
                          val ? 'bg-rose-500/15 text-rose-500' : 'bg-emerald-500/15 text-emerald-500'
                        }`}
                      >
                        {val ? 'Active' : 'Disabled'}
                      </span>
                    </div>
                    <p className="text-xs text-slate-500 dark:text-slate-400 mt-1.5 leading-relaxed">
                      {s?.description ||
                        'Displays a system maintenance banner on client devices and blocks state mutations.'}
                    </p>
                  </div>

                  <div className="pt-4 mt-4 border-t border-slate-100 dark:border-white/5 flex items-center justify-between">
                    <span className="text-xs font-mono text-slate-400">maintenance_mode</span>
                    <button
                      type="button"
                      disabled={!canWriteSettings || updateSettingMut.isPending}
                      onClick={() => updateSettingMut.mutate({ key: 'maintenance_mode', value: !val })}
                      className={`px-3 py-1.5 rounded-lg text-xs font-semibold shadow-xs transition disabled:opacity-50 ${
                        val
                          ? 'bg-emerald-600 hover:bg-emerald-500 text-white'
                          : 'bg-rose-600 hover:bg-rose-500 text-white'
                      }`}
                    >
                      {val ? 'Deactivate Maintenance' : 'Activate Maintenance'}
                    </button>
                  </div>
                </div>
              );
            })()}

            {/* User Registration Toggle */}
            {(() => {
              const s = getSetting('allow_registration');
              const val = typeof s?.value === 'boolean' ? s.value : true;
              return (
                <div className="rounded-xl border border-slate-200 dark:border-white/10 bg-white dark:bg-[#141b29] p-5 flex flex-col justify-between shadow-xs">
                  <div>
                    <div className="flex items-center justify-between">
                      <span className="text-sm font-semibold flex items-center gap-2">
                        <IconLock className="h-4 w-4 text-orange-500" />
                        Public User Registrations
                      </span>
                      <span
                        className={`rounded px-2 py-0.5 text-[10px] font-mono font-bold uppercase ${
                          val ? 'bg-emerald-500/15 text-emerald-500' : 'bg-amber-500/15 text-amber-500'
                        }`}
                      >
                        {val ? 'Open' : 'Restricted'}
                      </span>
                    </div>
                    <p className="text-xs text-slate-500 dark:text-slate-400 mt-1.5 leading-relaxed">
                      {s?.description ||
                        'Controls whether new visitors can register fresh accounts on the client platform.'}
                    </p>
                  </div>

                  <div className="pt-4 mt-4 border-t border-slate-100 dark:border-white/5 flex items-center justify-between">
                    <span className="text-xs font-mono text-slate-400">allow_registration</span>
                    <button
                      type="button"
                      disabled={!canWriteSettings || updateSettingMut.isPending}
                      onClick={() => updateSettingMut.mutate({ key: 'allow_registration', value: !val })}
                      className={`px-3 py-1.5 rounded-lg text-xs font-semibold shadow-xs transition disabled:opacity-50 ${
                        val
                          ? 'bg-amber-600 hover:bg-amber-500 text-white'
                          : 'bg-emerald-600 hover:bg-emerald-500 text-white'
                      }`}
                    >
                      {val ? 'Close Registration' : 'Open Registration'}
                    </button>
                  </div>
                </div>
              );
            })()}

            {/* AniTrack Community Ratings Toggle */}
            {(() => {
              const s = getSetting('anitrack_ratings_enabled');
              const val = typeof s?.value === 'boolean' ? s.value : true;
              return (
                <div className="rounded-xl border border-slate-200 dark:border-white/10 bg-white dark:bg-[#141b29] p-5 flex flex-col justify-between shadow-xs">
                  <div>
                    <div className="flex items-center justify-between">
                      <span className="text-sm font-semibold flex items-center gap-2">
                        <IconZap className="h-4 w-4 text-orange-500" />
                        Community Ratings
                      </span>
                      <span
                        className={`rounded px-2 py-0.5 text-[10px] font-mono font-bold uppercase ${
                          val ? 'bg-emerald-500/15 text-emerald-500' : 'bg-slate-500/15 text-slate-400'
                        }`}
                      >
                        {val ? 'Enabled' : 'Disabled'}
                      </span>
                    </div>
                    <p className="text-xs text-slate-500 dark:text-slate-400 mt-1.5 leading-relaxed">
                      {s?.description ||
                        'Allows users to rate anime entries on a 1-10 scale and calculate aggregate AniTrack scores.'}
                    </p>
                  </div>

                  <div className="pt-4 mt-4 border-t border-slate-100 dark:border-white/5 flex items-center justify-between">
                    <span className="text-xs font-mono text-slate-400">anitrack_ratings_enabled</span>
                    <button
                      type="button"
                      disabled={!canWriteSettings || updateSettingMut.isPending}
                      onClick={() =>
                        updateSettingMut.mutate({ key: 'anitrack_ratings_enabled', value: !val })
                      }
                      className={`px-3 py-1.5 rounded-lg text-xs font-semibold shadow-xs transition disabled:opacity-50 ${
                        val
                          ? 'bg-slate-200 dark:bg-white/10 text-slate-800 dark:text-slate-200'
                          : 'bg-orange-600 hover:bg-orange-500 text-white'
                      }`}
                    >
                      {val ? 'Disable Ratings' : 'Enable Ratings'}
                    </button>
                  </div>
                </div>
              );
            })()}

            {/* Guest Watchlist Limit (Numeric Input) */}
            {(() => {
              const s = getSetting('max_watchlist_guest_preview');
              const currentVal = typeof s?.value === 'number' ? s.value : 15;
              const draftVal = draftStrings['max_watchlist_guest_preview'] ?? String(currentVal);
              return (
                <div className="rounded-xl border border-slate-200 dark:border-white/10 bg-white dark:bg-[#141b29] p-5 flex flex-col justify-between shadow-xs">
                  <div>
                    <div className="flex items-center justify-between">
                      <span className="text-sm font-semibold flex items-center gap-2">
                        <IconLock className="h-4 w-4 text-orange-500" />
                        Guest Preview Threshold
                      </span>
                      <span className="rounded bg-sky-500/15 text-sky-600 dark:text-sky-400 px-2 py-0.5 text-[10px] font-mono font-bold">
                        {currentVal} items
                      </span>
                    </div>
                    <p className="text-xs text-slate-500 dark:text-slate-400 mt-1.5 leading-relaxed">
                      {s?.description ||
                        'Maximum number of watchlist and catalog items non-logged in users can inspect.'}
                    </p>
                  </div>

                  <div className="pt-4 mt-4 border-t border-slate-100 dark:border-white/5 flex items-center justify-between gap-3">
                    <span className="text-xs font-mono text-slate-400">max_watchlist_guest_preview</span>
                    <div className="inline-flex items-center gap-1.5">
                      <input
                        type="number"
                        min={1}
                        max={100}
                        value={draftVal}
                        onChange={(e) =>
                          setDraftStrings((prev) => ({
                            ...prev,
                            max_watchlist_guest_preview: e.target.value,
                          }))
                        }
                        className="w-16 rounded border border-slate-200 dark:border-white/10 bg-slate-50 dark:bg-white/[0.03] px-2 py-1 text-xs font-mono outline-none focus:border-orange-500 text-center"
                      />
                      <button
                        type="button"
                        onClick={() =>
                          handleSaveNumberSetting('max_watchlist_guest_preview', Number(draftVal))
                        }
                        disabled={Number(draftVal) === currentVal}
                        className="px-2.5 py-1 rounded bg-orange-600 hover:bg-orange-500 disabled:opacity-40 text-white text-xs font-semibold transition"
                      >
                        Save
                      </button>
                    </div>
                  </div>
                </div>
              );
            })()}

            {/* Scheduled AniList & Jikan Background Sync Worker */}
            {(() => {
              const s = getSetting('anilist_sync_enabled');
              const val = typeof s?.value === 'boolean' ? s.value : true;
              return (
                <div className="rounded-xl border border-slate-200 dark:border-white/10 bg-white dark:bg-[#141b29] p-5 flex flex-col justify-between shadow-xs">
                  <div>
                    <div className="flex items-center justify-between">
                      <span className="text-sm font-semibold flex items-center gap-2">
                        <IconSync className="h-4 w-4 text-orange-500" />
                        AniList &amp; Jikan Ingestion Worker
                      </span>
                      <span
                        className={`rounded px-2 py-0.5 text-[10px] font-mono font-bold uppercase ${
                          val ? 'bg-emerald-500/15 text-emerald-500' : 'bg-rose-500/15 text-rose-500'
                        }`}
                      >
                        {val ? 'Running' : 'Paused'}
                      </span>
                    </div>
                    <p className="text-xs text-slate-500 dark:text-slate-400 mt-1.5 leading-relaxed">
                      {s?.description ||
                        'Controls scheduled automated background ingestion of airing schedules, trending stats, and external media.'}
                    </p>
                  </div>

                  <div className="pt-4 mt-4 border-t border-slate-100 dark:border-white/5 flex items-center justify-between">
                    <span className="text-xs font-mono text-slate-400">anilist_sync_enabled</span>
                    <button
                      type="button"
                      disabled={!canWriteSettings || updateSettingMut.isPending}
                      onClick={() =>
                        updateSettingMut.mutate({ key: 'anilist_sync_enabled', value: !val })
                      }
                      className={`px-3 py-1.5 rounded-lg text-xs font-semibold shadow-xs transition disabled:opacity-50 ${
                        val
                          ? 'bg-rose-600/90 hover:bg-rose-600 text-white'
                          : 'bg-emerald-600 hover:bg-emerald-500 text-white'
                      }`}
                    >
                      {val ? 'Pause Sync Worker' : 'Resume Sync Worker'}
                    </button>
                  </div>
                </div>
              );
            })()}

            {/* Automated Social Broadcast Workers */}
            {(() => {
              const s = getSetting('social_webhooks_enabled');
              const val = typeof s?.value === 'boolean' ? s.value : true;
              return (
                <div className="rounded-xl border border-slate-200 dark:border-white/10 bg-white dark:bg-[#141b29] p-5 flex flex-col justify-between shadow-xs">
                  <div>
                    <div className="flex items-center justify-between">
                      <span className="text-sm font-semibold flex items-center gap-2">
                        <IconBell className="h-4 w-4 text-orange-500" />
                        Social Webhooks Dispatcher
                      </span>
                      <span
                        className={`rounded px-2 py-0.5 text-[10px] font-mono font-bold uppercase ${
                          val ? 'bg-emerald-500/15 text-emerald-500' : 'bg-slate-500/15 text-slate-400'
                        }`}
                      >
                        {val ? 'Active' : 'Muted'}
                      </span>
                    </div>
                    <p className="text-xs text-slate-500 dark:text-slate-400 mt-1.5 leading-relaxed">
                      {s?.description ||
                        'Master switch controlling automated release announcements and curation notifications to Discord and Telegram.'}
                    </p>
                  </div>

                  <div className="pt-4 mt-4 border-t border-slate-100 dark:border-white/5 flex items-center justify-between">
                    <span className="text-xs font-mono text-slate-400">social_webhooks_enabled</span>
                    <button
                      type="button"
                      disabled={!canWriteSettings || updateSettingMut.isPending}
                      onClick={() =>
                        updateSettingMut.mutate({ key: 'social_webhooks_enabled', value: !val })
                      }
                      className={`px-3 py-1.5 rounded-lg text-xs font-semibold shadow-xs transition disabled:opacity-50 ${
                        val
                          ? 'bg-slate-200 dark:bg-white/10 text-slate-800 dark:text-slate-200'
                          : 'bg-orange-600 hover:bg-orange-500 text-white'
                      }`}
                    >
                      {val ? 'Mute Webhooks' : 'Enable Webhooks'}
                    </button>
                  </div>
                </div>
              );
            })()}
          </div>

          {/* Runtime Infrastructure, Sync Cadence & Budget Guardrails */}
          <div className="rounded-xl border border-slate-200 dark:border-white/10 bg-white dark:bg-[#141b29] p-5 space-y-4 shadow-xs">
            <div>
              <h3 className="text-sm font-semibold flex items-center gap-2">
                <IconServer className="h-4 w-4 text-orange-500" />
                Runtime Infrastructure, Sync Cadence &amp; Budget Guardrails
              </h3>
              <p className="text-[11px] text-slate-500 dark:text-slate-400 mt-0.5">
                Live operational overrides applied immediately across throttling middleware, catalog schedulers, Jikan fallback, and daily cost ceilings.
              </p>
            </div>

            <div className="grid grid-cols-1 md:grid-cols-2 gap-4">
              {(() => {
                const s = getSetting('rate_limit_enabled');
                const val = typeof s?.value === 'boolean' ? s.value : true;
                return (
                  <div className="rounded-xl border border-slate-200 dark:border-white/10 p-3.5 flex items-center justify-between gap-3 bg-slate-50/50 dark:bg-white/[0.02]">
                    <div className="min-w-0">
                      <div className="text-xs font-semibold text-slate-800 dark:text-slate-200">
                        Distributed API Rate Limiting
                      </div>
                      <div className="text-[11px] text-slate-500 dark:text-slate-400 mt-0.5">
                        Enforce sliding-window IP throttling across auth &amp; public endpoints (rate_limit_enabled)
                      </div>
                    </div>
                    <SettingSwitch
                      checked={val}
                      onChange={() => updateSettingMut.mutate({ key: 'rate_limit_enabled', value: !val })}
                      disabled={!canWriteSettings || updateSettingMut.isPending}
                      ariaLabel="Toggle Distributed API Rate Limiting"
                    />
                  </div>
                );
              })()}

              {(() => {
                const s = getSetting('jikan_enabled');
                const val = typeof s?.value === 'boolean' ? s.value : false;
                return (
                  <div className="rounded-xl border border-slate-200 dark:border-white/10 p-3.5 flex items-center justify-between gap-3 bg-slate-50/50 dark:bg-white/[0.02]">
                    <div className="min-w-0">
                      <div className="text-xs font-semibold text-slate-800 dark:text-slate-200">
                        Jikan (MAL) Fallback Adapter
                      </div>
                      <div className="text-[11px] text-slate-500 dark:text-slate-400 mt-0.5">
                        Enable secondary Jikan metadata &amp; episode enrichment lookups (jikan_enabled)
                      </div>
                    </div>
                    <SettingSwitch
                      checked={val}
                      onChange={() => updateSettingMut.mutate({ key: 'jikan_enabled', value: !val })}
                      disabled={!canWriteSettings || updateSettingMut.isPending}
                      ariaLabel="Toggle Jikan Fallback Adapter"
                    />
                  </div>
                );
              })()}
            </div>

            <div className="grid grid-cols-1 sm:grid-cols-2 lg:grid-cols-4 gap-3 pt-1">
              {[
                { key: 'sync_airing_hours', label: 'Airing Sync Interval (hrs)', min: 1, max: 168, fallback: 6 },
                { key: 'sync_finished_days', label: 'Finished Re-sync (days)', min: 1, max: 90, fallback: 7 },
                { key: 'max_daily_llm_tokens', label: 'Daily LLM Token Cap', min: 1000, max: 50000000, fallback: 500000 },
                { key: 'max_daily_email_dispatches', label: 'Daily Email Dispatch Cap', min: 10, max: 100000, fallback: 1000 },
              ].map((cfg) => {
                const s = getSetting(cfg.key);
                const currentNum = typeof s?.value === 'number' ? s.value : cfg.fallback;
                const draft = draftStrings[cfg.key] ?? String(currentNum);
                return (
                  <div
                    key={cfg.key}
                    className="rounded-xl border border-slate-200 dark:border-white/10 bg-slate-50/50 dark:bg-white/[0.02] p-3 space-y-2"
                  >
                    <div className="text-[11px] font-semibold text-slate-700 dark:text-slate-200 truncate">
                      {cfg.label}
                    </div>
                    <div className="flex items-center gap-1.5">
                      <input
                        type="number"
                        min={cfg.min}
                        max={cfg.max}
                        value={draft}
                        onChange={(e) =>
                          setDraftStrings((prev) => ({ ...prev, [cfg.key]: e.target.value }))
                        }
                        className="w-full rounded-lg border border-slate-200 dark:border-white/10 bg-white dark:bg-[#0d111a] px-2.5 py-1 text-xs font-mono"
                      />
                      <AppButton
                        variant="primary"
                        size="sm"
                        onClick={() => handleSaveNumberSetting(cfg.key, Number(draft))}
                        disabled={!canWriteSettings || updateSettingMut.isPending}
                        className="shrink-0"
                      >
                        Save
                      </AppButton>
                    </div>
                    <div className="text-[10px] font-mono text-slate-400 truncate">{cfg.key}</div>
                  </div>
                );
              })}
            </div>
          </div>

          {/* Dynamic Catch-All for Any Custom / Unmapped System Settings */}
          {unmappedSettings.length > 0 && (
            <div className="rounded-xl border border-slate-200 dark:border-white/10 bg-white dark:bg-[#141b29] p-5 space-y-4 shadow-xs">
              <div>
                <h3 className="text-sm font-semibold flex items-center gap-2">
                  <IconSliders className="h-4 w-4 text-orange-500" />
                  Additional System Parameters ({unmappedSettings.length})
                </h3>
                <p className="text-[11px] text-slate-500 dark:text-slate-400 mt-0.5">
                  Dynamic parameters detected in the system settings registry that have no dedicated widget above.
                </p>
              </div>

              <div className="grid grid-cols-1 md:grid-cols-2 gap-3">
                {unmappedSettings.map((s) => {
                  const isBool = typeof s.value === 'boolean';
                  const isNum = typeof s.value === 'number';
                  const isStr = typeof s.value === 'string';

                  return (
                    <div
                      key={s.key}
                      className="rounded-xl border border-slate-200 dark:border-white/10 p-3.5 bg-slate-50/50 dark:bg-white/[0.02] flex flex-col justify-between gap-3"
                    >
                      <div>
                        <div className="flex items-center justify-between">
                          <span className="text-xs font-mono font-bold text-slate-800 dark:text-slate-200">
                            {s.key}
                          </span>
                          <span className="text-[10px] font-mono text-slate-400 uppercase">
                            {typeof s.value}
                          </span>
                        </div>
                        {s.description && (
                          <p className="text-[11px] text-slate-500 dark:text-slate-400 mt-1">
                            {s.description}
                          </p>
                        )}
                      </div>

                      <div className="pt-2 border-t border-slate-100 dark:border-white/5 flex items-center justify-between gap-2">
                        {isBool ? (
                          <>
                            <span className="text-xs text-slate-500">
                              {s.value ? 'Enabled' : 'Disabled'}
                            </span>
                            <SettingSwitch
                              checked={Boolean(s.value)}
                              onChange={() =>
                                updateSettingMut.mutate({ key: s.key, value: !s.value })
                              }
                              disabled={!canWriteSettings || updateSettingMut.isPending}
                              ariaLabel={`Toggle ${s.key}`}
                            />
                          </>
                        ) : isNum ? (
                          <div className="flex items-center gap-1.5 w-full justify-between">
                            <input
                              type="number"
                              value={draftStrings[s.key] ?? String(s.value)}
                              onChange={(e) =>
                                setDraftStrings((prev) => ({ ...prev, [s.key]: e.target.value }))
                              }
                              className="w-20 rounded border border-slate-200 dark:border-white/10 bg-slate-50 dark:bg-white/[0.03] px-2 py-1 text-xs font-mono outline-none focus:border-orange-500"
                            />
                            <AppButton
                              variant="primary"
                              size="sm"
                              disabled={!canWriteSettings || updateSettingMut.isPending}
                              onClick={() =>
                                handleSaveNumberSetting(
                                  s.key,
                                  Number(draftStrings[s.key] ?? s.value)
                                )
                              }
                            >
                              Save
                            </AppButton>
                          </div>
                        ) : isStr ? (
                          <div className="flex items-center gap-1.5 w-full">
                            <input
                              value={draftStrings[s.key] ?? String(s.value)}
                              onChange={(e) =>
                                setDraftStrings((prev) => ({ ...prev, [s.key]: e.target.value }))
                              }
                              className="flex-1 rounded border border-slate-200 dark:border-white/10 bg-slate-50 dark:bg-white/[0.03] px-2 py-1 text-xs font-mono outline-none focus:border-orange-500"
                            />
                            <AppButton
                              variant="primary"
                              size="sm"
                              disabled={!canWriteSettings || updateSettingMut.isPending}
                              onClick={() => handleSaveStringSetting(s.key)}
                            >
                              Save
                            </AppButton>
                          </div>
                        ) : s.key === 'auth_email_config' || s.key === 'auth_oauth_config' ? (
                          <div className="flex items-center justify-between w-full gap-2">
                            <span className="text-[11px] font-mono text-slate-400 truncate max-w-[180px]">
                              {JSON.stringify(s.value)}
                            </span>
                            <button
                              type="button"
                              onClick={() => setActiveTab('auth-security')}
                              className="inline-flex items-center gap-1.5 px-2.5 py-1 rounded-lg border border-orange-500/30 bg-orange-500/10 hover:bg-orange-500/20 text-orange-600 dark:text-orange-400 text-xs font-semibold transition shrink-0 cursor-pointer"
                            >
                              <IconShield className="h-3.5 w-3.5" />
                              <span>Auth Settings</span>
                            </button>
                          </div>
                        ) : s.key === 'launch_ad_payload' ? (
                          <div className="flex items-center justify-between w-full gap-2">
                            <span className="text-[11px] font-mono text-slate-400 truncate max-w-[180px]">
                              {JSON.stringify(s.value)}
                            </span>
                            <button
                              type="button"
                              onClick={openLaunchAdModal}
                              className="inline-flex items-center gap-1.5 px-2.5 py-1 rounded-lg border border-orange-500/30 bg-orange-500/10 hover:bg-orange-500/20 text-orange-600 dark:text-orange-400 text-xs font-semibold transition shrink-0 cursor-pointer"
                            >
                              <IconEditMinimal className="h-3.5 w-3.5" />
                              <span>Edit Sponsor Card</span>
                            </button>
                          </div>
                        ) : (
                          <div className="flex items-center justify-between w-full gap-2">
                            <span className="text-[11px] font-mono text-slate-400 truncate max-w-[200px]">
                              {JSON.stringify(s.value)}
                            </span>
                            <button
                              type="button"
                              onClick={() => openObjectEditor(s.key, s.value)}
                              className="inline-flex items-center gap-1 px-2.5 py-1 rounded bg-orange-600 hover:bg-orange-500 text-white text-xs font-semibold shrink-0 cursor-pointer"
                            >
                              <IconEditMinimal className="h-3 w-3" />
                              <span>Edit JSON</span>
                            </button>
                          </div>
                        )}
                      </div>
                    </div>
                  );
                })}
              </div>
            </div>
          )}

          {/* Database Snapshots & Disaster Recovery Management */}
          <div className="rounded-xl border border-slate-200 dark:border-white/10 bg-white dark:bg-[#141b29] p-5 space-y-4 shadow-xs">
            <div className="flex flex-col sm:flex-row sm:items-center sm:justify-between gap-3">
              <div>
                <h3 className="text-sm font-semibold flex items-center gap-2">
                  <IconDatabase className="h-4 w-4 text-orange-500" />
                  Database Snapshots &amp; Disaster Recovery
                </h3>
                <p className="text-[11px] text-slate-500 dark:text-slate-400 mt-0.5">
                  Automated 7-day rolling SQLite WAL snapshots with online integrity verification and cold storage recovery.
                </p>
              </div>

              <div className="flex items-center gap-2">
                <AppButton
                  variant="primary"
                  size="sm"
                  leftIcon={<IconRefresh className={`h-3.5 w-3.5 ${createBackupMut.isPending ? 'animate-spin' : ''}`} />}
                  onClick={() => createBackupMut.mutate()}
                  disabled={!canBackup || createBackupMut.isPending}
                >
                  {createBackupMut.isPending ? 'Creating...' : 'Create Snapshot'}
                </AppButton>
              </div>
            </div>

            {/* Health and Integrity KPI Ribbon */}
            <div className="grid grid-cols-1 sm:grid-cols-3 gap-3 pt-2">
              <div className="rounded-lg border border-slate-200/80 dark:border-white/5 bg-slate-50 dark:bg-white/[0.02] p-3 flex items-center justify-between">
                <div>
                  <div className="text-[10px] font-semibold text-slate-400 uppercase tracking-wider">PRAGMA Integrity</div>
                  <div className="text-sm font-mono font-bold text-emerald-600 dark:text-emerald-400 mt-0.5">
                    {integrityQuery.data?.integrity === 'ok' ? 'Verified (ok)' : integrityQuery.isLoading ? 'Checking...' : 'Unverified'}
                  </div>
                </div>
                <IconCheckCircle className="h-5 w-5 text-emerald-500 shrink-0" />
              </div>

              <div className="rounded-lg border border-slate-200/80 dark:border-white/5 bg-slate-50 dark:bg-white/[0.02] p-3 flex items-center justify-between">
                <div>
                  <div className="text-[10px] font-semibold text-slate-400 uppercase tracking-wider">Indexed Anime Rows</div>
                  <div className="text-sm font-mono font-bold text-slate-900 dark:text-white mt-0.5">
                    {integrityQuery.data?.anime_count != null
                      ? integrityQuery.data.anime_count.toLocaleString()
                      : integrityQuery.isLoading
                        ? '...'
                        : '—'}
                  </div>
                </div>
                <IconLayers className="h-5 w-5 text-orange-500 shrink-0" />
              </div>

              <div className="rounded-lg border border-slate-200/80 dark:border-white/5 bg-slate-50 dark:bg-white/[0.02] p-3 flex items-center justify-between">
                <div>
                  <div className="text-[10px] font-semibold text-slate-400 uppercase tracking-wider">Stored Snapshots</div>
                  <div className="text-sm font-mono font-bold text-slate-900 dark:text-white mt-0.5">
                    {backupsQuery.data?.backups ? `${backupsQuery.data.backups.length} / 7 active` : '0 / 7 active'}
                  </div>
                </div>
                <IconServer className="h-5 w-5 text-sky-500 shrink-0" />
              </div>
            </div>

            {/* Stored Snapshots Table */}
            <div className="pt-2 border-t border-slate-100 dark:border-white/5">
              <div className="text-xs font-semibold text-slate-700 dark:text-slate-300 mb-2">Available Recovery Replicas</div>
              {backupsQuery.isLoading ? (
                <div className="text-xs text-slate-400 py-3">Loading backup catalog...</div>
              ) : !backupsQuery.data?.backups || backupsQuery.data.backups.length === 0 ? (
                <div className="text-xs text-slate-400 py-3">No snapshots found. Click &quot;Create Snapshot&quot; to take a point-in-time recovery image.</div>
              ) : (
                <div className="divide-y divide-slate-100 dark:divide-white/5 border border-slate-200 dark:border-white/10 rounded-lg overflow-hidden">
                  {backupsQuery.data.backups.map((b) => (
                    <div key={b.filename} className="p-3 flex items-center justify-between gap-3 text-xs bg-white dark:bg-[#141b29] hover:bg-slate-50/50 dark:hover:bg-white/[0.02] transition">
                      <div className="min-w-0">
                        <div className="font-mono font-medium text-slate-900 dark:text-slate-100 truncate">{b.filename}</div>
                        <div className="text-[10px] text-slate-400 flex items-center gap-2 mt-0.5">
                          <span>{b.size_mb} MB</span>
                          <span>•</span>
                          <span>{new Date(b.created_at).toLocaleString()}</span>
                        </div>
                      </div>
                      <div className="flex items-center gap-2 shrink-0">
                        <button
                          type="button"
                          onClick={async () => {
                            try {
                              await adminApi.downloadNamedBackup(b.filename);
                              onToast(`Downloaded snapshot ${b.filename}`, 'ok');
                            } catch (err) {
                              onToast(extractErrorMessage(err, 'Failed to download backup snapshot.'), 'err');
                            }
                          }}
                          className="inline-flex items-center gap-1 px-2.5 py-1 rounded bg-slate-100 dark:bg-white/5 hover:bg-slate-200 dark:hover:bg-white/10 text-slate-700 dark:text-slate-300 text-[11px] font-semibold transition cursor-pointer"
                        >
                          <IconDownload className="h-3 w-3" />
                          <span>Download</span>
                        </button>
                      </div>
                    </div>
                  ))}
                </div>
              )}
            </div>
          </div>
        </div>
      )}

      {/* Tab: Cloudflare R2 & Object Storage */}
      {activeTab === 'storage' && (
        <div className="space-y-6 animate-tab-enter gpu-layer">
          {/* Storage Telemetry KPI Row */}
          <div className="grid grid-cols-1 sm:grid-cols-2 lg:grid-cols-4 gap-4">
            <div className="rounded-xl border border-slate-200 dark:border-white/10 bg-white dark:bg-[#141b29] p-4 shadow-xs">
              <div className="flex items-center justify-between">
                <span className="text-[11px] font-semibold uppercase tracking-wider text-slate-500 dark:text-slate-400">
                  Storage Engine
                </span>
                <IconCloud className="h-4 w-4 text-orange-500" />
              </div>
              <div className="mt-2 text-lg font-bold text-slate-900 dark:text-white capitalize">
                {storageProvider === 'r2' ? 'Cloudflare R2' : storageProvider === 's3' ? 'S3 Compatible' : 'Local Disk'}
              </div>
              <div className="mt-1 text-[11px] text-slate-500 dark:text-slate-400">
                {storageProvider === 'r2' ? 'Zero-Egress Object CDN' : storageProvider === 's3' ? 'Custom Object Store' : 'Direct Host Media'}
              </div>
            </div>

            <div className="rounded-xl border border-slate-200 dark:border-white/10 bg-white dark:bg-[#141b29] p-4 shadow-xs">
              <div className="flex items-center justify-between">
                <span className="text-[11px] font-semibold uppercase tracking-wider text-slate-500 dark:text-slate-400">
                  Zero-Hit Caching
                </span>
                <IconZap className={`h-4 w-4 ${storageEnabled ? 'text-emerald-500' : 'text-slate-400'}`} />
              </div>
              <div className="mt-2 flex items-center gap-2">
                <span
                  className={`inline-flex items-center px-2 py-0.5 rounded text-xs font-semibold ${
                    storageEnabled
                      ? 'bg-emerald-500/10 text-emerald-600 dark:text-emerald-400 border border-emerald-500/20'
                      : 'bg-slate-100 dark:bg-white/5 text-slate-600 dark:text-slate-400 border border-slate-200 dark:border-white/10'
                  }`}
                >
                  {storageEnabled ? 'ACTIVE (Protected)' : 'PASS-THROUGH'}
                </span>
              </div>
              <div className="mt-1 text-[11px] text-slate-500 dark:text-slate-400">
                {storageEnabled ? 'Original sources completely shielded' : 'Streaming directly from sources'}
              </div>
            </div>

            <div className="rounded-xl border border-slate-200 dark:border-white/10 bg-white dark:bg-[#141b29] p-4 shadow-xs">
              <div className="flex items-center justify-between">
                <span className="text-[11px] font-semibold uppercase tracking-wider text-slate-500 dark:text-slate-400">
                  Cached in Storage
                </span>
                <IconDatabase className="h-4 w-4 text-blue-500" />
              </div>
              <div className="mt-2 text-lg font-bold text-slate-900 dark:text-white">
                {(storageStatsQuery.data?.cached_covers ?? 0) + (storageStatsQuery.data?.cached_banners ?? 0)}
                <span className="text-xs font-normal text-slate-500 dark:text-slate-400 ml-1.5">assets</span>
              </div>
              <div className="mt-1 text-[11px] text-slate-500 dark:text-slate-400">
                {storageStatsQuery.data?.cached_covers ?? 0} covers &bull; {storageStatsQuery.data?.cached_banners ?? 0} banners
              </div>
            </div>

            <div className="rounded-xl border border-slate-200 dark:border-white/10 bg-white dark:bg-[#141b29] p-4 shadow-xs">
              <div className="flex items-center justify-between">
                <span className="text-[11px] font-semibold uppercase tracking-wider text-slate-500 dark:text-slate-400">
                  Uncached Catalog
                </span>
                <IconServer className="h-4 w-4 text-purple-500" />
              </div>
              <div className="mt-2 text-lg font-bold text-slate-900 dark:text-white">
                {storageStatsQuery.data?.uncached_anime ?? 0}
                <span className="text-xs font-normal text-slate-500 dark:text-slate-400 ml-1.5">
                  / {storageStatsQuery.data?.total_anime ?? 0} anime
                </span>
              </div>
              <div className="mt-1 text-[11px] text-slate-500 dark:text-slate-400">
                {storageStatsQuery.data && storageStatsQuery.data.total_anime > 0
                  ? `${Math.round(
                      ((storageStatsQuery.data.total_anime - storageStatsQuery.data.uncached_anime) /
                        storageStatsQuery.data.total_anime) *
                        100
                    )}% fully shielded`
                  : 'No catalog data yet'}
              </div>
            </div>
          </div>

          {/* Main Grid: Configuration + Batch Backfill */}
          <div className="grid grid-cols-1 xl:grid-cols-3 gap-6">
            {/* Storage Configuration Card */}
            <div className="xl:col-span-2 rounded-xl border border-slate-200 dark:border-white/10 bg-white dark:bg-[#141b29] p-5 space-y-5 shadow-xs">
              <div className="flex flex-col sm:flex-row sm:items-center justify-between gap-3 pb-3 border-b border-slate-100 dark:border-white/5">
                <div>
                  <h3 className="text-sm font-semibold flex items-center gap-2">
                    <IconCloud className="h-4 w-4 text-orange-500" />
                    Storage Provider &amp; CDN Setup
                  </h3>
                  <p className="text-[11px] text-slate-500 dark:text-slate-400 mt-0.5">
                    Configure Cloudflare R2 or S3-compatible credentials to host media assets with zero egress costs.
                  </p>
                </div>

                {/* Master Enable Switch */}
                <div className="flex items-center gap-3">
                  <span className="text-xs font-medium text-slate-700 dark:text-slate-300">
                    Enable Object Storage
                  </span>
                  <SettingSwitch
                    checked={storageEnabled}
                    onChange={() => setStorageEnabled((prev) => !prev)}
                    disabled={!canWriteSettings}
                    ariaLabel="Enable Object Storage"
                    inactiveClassName="bg-slate-200 dark:bg-white/10"
                  />
                </div>
              </div>

              {/* Provider Selector Tabs */}
              <div className="space-y-1.5">
                <label className="text-xs font-semibold text-slate-700 dark:text-slate-300">
                  Storage Backend Engine
                </label>
                <div className="grid grid-cols-3 gap-2">
                  <button
                    type="button"
                    onClick={() => setStorageProvider('r2')}
                    className={`flex flex-col items-center justify-center p-3 rounded-lg border text-xs font-semibold transition ${
                      storageProvider === 'r2'
                        ? 'border-orange-500 bg-orange-500/10 text-orange-600 dark:text-orange-400'
                        : 'border-slate-200 dark:border-white/10 hover:bg-slate-50 dark:hover:bg-white/5 text-slate-600 dark:text-slate-400'
                    }`}
                  >
                    <IconCloud className="h-4 w-4 mb-1" />
                    <span>Cloudflare R2</span>
                    <span className="text-[10px] font-normal text-slate-500 dark:text-slate-400 mt-0.5">
                      Zero-Egress (Best)
                    </span>
                  </button>

                  <button
                    type="button"
                    onClick={() => setStorageProvider('s3')}
                    className={`flex flex-col items-center justify-center p-3 rounded-lg border text-xs font-semibold transition ${
                      storageProvider === 's3'
                        ? 'border-orange-500 bg-orange-500/10 text-orange-600 dark:text-orange-400'
                        : 'border-slate-200 dark:border-white/10 hover:bg-slate-50 dark:hover:bg-white/5 text-slate-600 dark:text-slate-400'
                    }`}
                  >
                    <IconServer className="h-4 w-4 mb-1" />
                    <span>S3 / Compatible</span>
                    <span className="text-[10px] font-normal text-slate-500 dark:text-slate-400 mt-0.5">
                      AWS, MinIO, Wasabi
                    </span>
                  </button>

                  <button
                    type="button"
                    onClick={() => setStorageProvider('local')}
                    className={`flex flex-col items-center justify-center p-3 rounded-lg border text-xs font-semibold transition ${
                      storageProvider === 'local'
                        ? 'border-orange-500 bg-orange-500/10 text-orange-600 dark:text-orange-400'
                        : 'border-slate-200 dark:border-white/10 hover:bg-slate-50 dark:hover:bg-white/5 text-slate-600 dark:text-slate-400'
                    }`}
                  >
                    <IconDatabase className="h-4 w-4 mb-1" />
                    <span>Local Disk</span>
                    <span className="text-[10px] font-normal text-slate-500 dark:text-slate-400 mt-0.5">
                      Server Filesystem
                    </span>
                  </button>
                </div>
              </div>

              {/* Form Fields: Cloudflare R2 */}
              {storageProvider === 'r2' && (
                <div className="space-y-4 pt-1">
                  <div className="grid grid-cols-1 md:grid-cols-2 gap-4">
                    <div className="space-y-1">
                      <label className="text-xs font-medium text-slate-700 dark:text-slate-300">
                        Cloudflare Account ID <span className="text-orange-500">*</span>
                      </label>
                      <input
                        type="text"
                        value={storageAccountId}
                        onChange={(e) => setStorageAccountId(e.target.value.trim())}
                        placeholder="e.g. 0123456789abcdef0123456789abcdef"
                        className="w-full rounded-md border border-slate-200 dark:border-white/10 bg-slate-50 dark:bg-white/[0.03] px-3 py-2 text-xs font-mono outline-none focus:border-orange-500"
                      />
                      <p className="text-[10px] text-slate-500 dark:text-slate-400">
                        From Cloudflare Dashboard &rarr; R2 Overview
                      </p>
                    </div>

                    <div className="space-y-1">
                      <label className="text-xs font-medium text-slate-700 dark:text-slate-300">
                        R2 Bucket Name <span className="text-orange-500">*</span>
                      </label>
                      <input
                        type="text"
                        value={storageBucketName}
                        onChange={(e) => setStorageBucketName(e.target.value.trim())}
                        placeholder="e.g. anilist-media"
                        className="w-full rounded-md border border-slate-200 dark:border-white/10 bg-slate-50 dark:bg-white/[0.03] px-3 py-2 text-xs font-mono outline-none focus:border-orange-500"
                      />
                      <p className="text-[10px] text-slate-500 dark:text-slate-400">
                        Must exist in your Cloudflare R2 dashboard
                      </p>
                    </div>
                  </div>

                  <div className="grid grid-cols-1 md:grid-cols-2 gap-4">
                    <div className="space-y-1">
                      <label className="text-xs font-medium text-slate-700 dark:text-slate-300">
                        R2 Access Key ID <span className="text-orange-500">*</span>
                      </label>
                      <input
                        type="text"
                        value={storageAccessKeyId}
                        onChange={(e) => setStorageAccessKeyId(e.target.value.trim())}
                        placeholder="e.g. 7f9b8c..."
                        className="w-full rounded-md border border-slate-200 dark:border-white/10 bg-slate-50 dark:bg-white/[0.03] px-3 py-2 text-xs font-mono outline-none focus:border-orange-500"
                      />
                      <p className="text-[10px] text-slate-500 dark:text-slate-400">
                        Created via R2 &rarr; Manage R2 API Tokens
                      </p>
                    </div>

                    <div className="space-y-1">
                      <div className="flex items-center justify-between">
                        <label className="text-xs font-medium text-slate-700 dark:text-slate-300">
                          R2 Secret Access Key <span className="text-orange-500">*</span>
                        </label>
                        <button
                          type="button"
                          onClick={() => setShowSecretKey((prev) => !prev)}
                          className="text-[10px] text-orange-600 dark:text-orange-400 hover:underline"
                        >
                          {showSecretKey ? 'Hide' : 'Show'}
                        </button>
                      </div>
                      <input
                        type={showSecretKey ? 'text' : 'password'}
                        value={storageSecretAccessKey}
                        onChange={(e) => setStorageSecretAccessKey(e.target.value.trim())}
                        placeholder="••••••••••••••••••••••••••••••••"
                        className="w-full rounded-md border border-slate-200 dark:border-white/10 bg-slate-50 dark:bg-white/[0.03] px-3 py-2 text-xs font-mono outline-none focus:border-orange-500"
                      />
                      <p className="text-[10px] text-slate-500 dark:text-slate-400">
                        Leave masked (••••) to preserve existing key
                      </p>
                    </div>
                  </div>

                  <div className="grid grid-cols-1 md:grid-cols-2 gap-4">
                    <div className="space-y-1">
                      <label className="text-xs font-medium text-slate-700 dark:text-slate-300">
                        Public CDN Base URL
                      </label>
                      <input
                        type="text"
                        value={storagePublicBaseUrl}
                        onChange={(e) => setStoragePublicBaseUrl(e.target.value.trim())}
                        placeholder="e.g. https://pub-xxx.r2.dev or https://media.yourdomain.com"
                        className="w-full rounded-md border border-slate-200 dark:border-white/10 bg-slate-50 dark:bg-white/[0.03] px-3 py-2 text-xs font-mono outline-none focus:border-orange-500"
                      />
                      <p className="text-[10px] text-slate-500 dark:text-slate-400">
                        Custom domain or r2.dev public URL for serving cached media
                      </p>
                    </div>

                    <div className="space-y-1">
                      <label className="text-xs font-medium text-slate-700 dark:text-slate-300">
                        Resolved Endpoint (Auto-calculated)
                      </label>
                      <div className="w-full rounded-md border border-slate-200 dark:border-white/10 bg-slate-100 dark:bg-white/5 px-3 py-2 text-xs font-mono text-slate-600 dark:text-slate-400 truncate select-all">
                        {storageAccountId
                          ? `https://${storageAccountId}.r2.cloudflarestorage.com`
                          : 'https://<account_id>.r2.cloudflarestorage.com'}
                      </div>
                      <p className="text-[10px] text-slate-500 dark:text-slate-400">
                        Region is locked to &ldquo;auto&rdquo; for global low latency
                      </p>
                    </div>
                  </div>
                </div>
              )}

              {/* Form Fields: S3 Compatible */}
              {storageProvider === 's3' && (
                <div className="space-y-4 pt-1">
                  <div className="grid grid-cols-1 md:grid-cols-2 gap-4">
                    <div className="space-y-1">
                      <label className="text-xs font-medium text-slate-700 dark:text-slate-300">
                        S3 Endpoint URL <span className="text-orange-500">*</span>
                      </label>
                      <input
                        type="text"
                        value={storageEndpointUrl}
                        onChange={(e) => setStorageEndpointUrl(e.target.value.trim())}
                        placeholder="e.g. https://s3.wasabisys.com or https://minio.local:9000"
                        className="w-full rounded-md border border-slate-200 dark:border-white/10 bg-slate-50 dark:bg-white/[0.03] px-3 py-2 text-xs font-mono outline-none focus:border-orange-500"
                      />
                    </div>

                    <div className="space-y-1">
                      <label className="text-xs font-medium text-slate-700 dark:text-slate-300">
                        Bucket Name <span className="text-orange-500">*</span>
                      </label>
                      <input
                        type="text"
                        value={storageBucketName}
                        onChange={(e) => setStorageBucketName(e.target.value.trim())}
                        placeholder="e.g. anilist-media"
                        className="w-full rounded-md border border-slate-200 dark:border-white/10 bg-slate-50 dark:bg-white/[0.03] px-3 py-2 text-xs font-mono outline-none focus:border-orange-500"
                      />
                    </div>
                  </div>

                  <div className="grid grid-cols-1 md:grid-cols-3 gap-4">
                    <div className="space-y-1">
                      <label className="text-xs font-medium text-slate-700 dark:text-slate-300">
                        Access Key ID <span className="text-orange-500">*</span>
                      </label>
                      <input
                        type="text"
                        value={storageAccessKeyId}
                        onChange={(e) => setStorageAccessKeyId(e.target.value.trim())}
                        placeholder="Access key"
                        className="w-full rounded-md border border-slate-200 dark:border-white/10 bg-slate-50 dark:bg-white/[0.03] px-3 py-2 text-xs font-mono outline-none focus:border-orange-500"
                      />
                    </div>

                    <div className="space-y-1">
                      <div className="flex items-center justify-between">
                        <label className="text-xs font-medium text-slate-700 dark:text-slate-300">
                          Secret Key <span className="text-orange-500">*</span>
                        </label>
                        <button
                          type="button"
                          onClick={() => setShowSecretKey((prev) => !prev)}
                          className="text-[10px] text-orange-600 dark:text-orange-400 hover:underline"
                        >
                          {showSecretKey ? 'Hide' : 'Show'}
                        </button>
                      </div>
                      <input
                        type={showSecretKey ? 'text' : 'password'}
                        value={storageSecretAccessKey}
                        onChange={(e) => setStorageSecretAccessKey(e.target.value.trim())}
                        placeholder="••••••••••••••••"
                        className="w-full rounded-md border border-slate-200 dark:border-white/10 bg-slate-50 dark:bg-white/[0.03] px-3 py-2 text-xs font-mono outline-none focus:border-orange-500"
                      />
                    </div>

                    <div className="space-y-1">
                      <label className="text-xs font-medium text-slate-700 dark:text-slate-300">
                        Region
                      </label>
                      <input
                        type="text"
                        value={storageRegion}
                        onChange={(e) => setStorageRegion(e.target.value.trim())}
                        placeholder="e.g. us-east-1"
                        className="w-full rounded-md border border-slate-200 dark:border-white/10 bg-slate-50 dark:bg-white/[0.03] px-3 py-2 text-xs font-mono outline-none focus:border-orange-500"
                      />
                    </div>
                  </div>

                  <div className="space-y-1">
                    <label className="text-xs font-medium text-slate-700 dark:text-slate-300">
                      Public Base URL (Optional)
                    </label>
                    <input
                      type="text"
                      value={storagePublicBaseUrl}
                      onChange={(e) => setStoragePublicBaseUrl(e.target.value.trim())}
                      placeholder="e.g. https://cdn.example.com"
                      className="w-full rounded-md border border-slate-200 dark:border-white/10 bg-slate-50 dark:bg-white/[0.03] px-3 py-2 text-xs font-mono outline-none focus:border-orange-500"
                    />
                  </div>
                </div>
              )}

              {/* Form Fields: Local Disk */}
              {storageProvider === 'local' && (
                <div className="space-y-4 pt-1">
                  <div className="rounded-lg border border-slate-200 dark:border-white/10 bg-slate-50 dark:bg-white/[0.02] p-4 text-xs text-slate-600 dark:text-slate-400 space-y-2">
                    <div className="font-semibold text-slate-800 dark:text-slate-200">
                      Local Filesystem Storage Mode
                    </div>
                    <p>
                      Media files will be cached directly onto your backend server at <code className="px-1.5 py-0.5 rounded bg-slate-200 dark:bg-white/10 font-mono text-[11px]">backend/media/cached/</code>.
                    </p>
                    <p>
                      Images are served statically via <code className="px-1.5 py-0.5 rounded bg-slate-200 dark:bg-white/10 font-mono text-[11px]">/media/cached/...</code>.
                    </p>
                  </div>

                  <div className="space-y-1">
                    <label className="text-xs font-medium text-slate-700 dark:text-slate-300">
                      Public Host Base URL (Optional)
                    </label>
                    <input
                      type="text"
                      value={storagePublicBaseUrl}
                      onChange={(e) => setStoragePublicBaseUrl(e.target.value.trim())}
                      placeholder="e.g. http://localhost:8000 or https://api.yourdomain.com"
                      className="w-full rounded-md border border-slate-200 dark:border-white/10 bg-slate-50 dark:bg-white/[0.03] px-3 py-2 text-xs font-mono outline-none focus:border-orange-500"
                    />
                  </div>
                </div>
              )}

              {/* Auto Cache on Sync Checkbox */}
              <label className="flex items-center gap-2 pt-1 cursor-pointer select-none">
                <input
                  type="checkbox"
                  checked={storageAutoCacheOnSync}
                  onChange={(e) => setStorageAutoCacheOnSync(e.target.checked)}
                  className="rounded border-slate-300 text-orange-600 focus:ring-orange-500"
                />
                <span className="text-xs text-slate-700 dark:text-slate-300 font-medium">
                  Automatically cache anime images to storage during scheduled sync jobs
                </span>
              </label>

              {/* Action Toolbar */}
              <div className="flex flex-wrap items-center gap-3 pt-3 border-t border-slate-100 dark:border-white/5">
                <button
                  type="button"
                  disabled={testStorageMut.isPending}
                  onClick={() =>
                    testStorageMut.mutate({
                      provider: storageProvider,
                      account_id: storageAccountId || undefined,
                      endpoint_url: storageEndpointUrl || undefined,
                      access_key_id: storageAccessKeyId || undefined,
                      secret_access_key: storageSecretAccessKey || undefined,
                      bucket_name: storageBucketName || undefined,
                      region: storageRegion || undefined,
                    })
                  }
                  className="inline-flex items-center gap-2 px-3.5 py-2 rounded-lg border border-slate-300 dark:border-white/20 bg-slate-100 dark:bg-white/5 hover:bg-slate-200 dark:hover:bg-white/10 text-slate-800 dark:text-white text-xs font-semibold transition disabled:opacity-50"
                >
                  <IconZap className={`h-3.5 w-3.5 text-orange-500 ${testStorageMut.isPending ? 'animate-pulse' : ''}`} />
                  <span>{testStorageMut.isPending ? 'Testing Connection...' : 'Test & Verify Connection'}</span>
                </button>

                <AppButton
                  variant="primary"
                  size="md"
                  leftIcon={<IconCheck className="h-3.5 w-3.5" />}
                  isLoading={saveStorageConfigMut.isPending}
                  disabled={!canWriteSettings}
                  onClick={() =>
                    saveStorageConfigMut.mutate({
                      provider: storageProvider,
                      enabled: storageEnabled,
                      account_id: storageAccountId,
                      endpoint_url: storageEndpointUrl,
                      access_key_id: storageAccessKeyId,
                      secret_access_key: storageSecretAccessKey,
                      bucket_name: storageBucketName,
                      public_base_url: storagePublicBaseUrl,
                      region: storageRegion,
                      auto_cache_on_sync: storageAutoCacheOnSync,
                    })
                  }
                >
                  {saveStorageConfigMut.isPending ? 'Saving...' : 'Save Storage Configuration'}
                </AppButton>
              </div>

              {/* Diagnostic Test Results Box */}
              {storageTestResult && (
                <div
                  className={`mt-4 rounded-xl border p-4 space-y-3 ${
                    storageTestResult.success
                      ? 'border-emerald-500/20 bg-emerald-500/5'
                      : 'border-red-500/20 bg-red-500/5'
                  }`}
                >
                  <div className="flex items-center justify-between">
                    <div className="flex items-center gap-2">
                      {storageTestResult.success ? (
                        <IconCheckCircle className="h-4 w-4 text-emerald-500" />
                      ) : (
                        <IconXCircle className="h-4 w-4 text-red-500" />
                      )}
                      <span
                        className={`text-xs font-bold ${
                          storageTestResult.success
                            ? 'text-emerald-700 dark:text-emerald-400'
                            : 'text-red-700 dark:text-red-400'
                        }`}
                      >
                        {storageTestResult.success
                          ? 'Storage Connection & Full Lifecycle Verification Passed'
                          : 'Storage Diagnostic Failed'}
                      </span>
                    </div>

                    {storageTestResult.latency_ms != null && (
                      <span className="text-[11px] font-mono text-slate-500 dark:text-slate-400">
                        RTT: {storageTestResult.latency_ms} ms
                      </span>
                    )}
                  </div>

                  {/* 5-Phase Diagnostic Verification Badges */}
                  <div className="grid grid-cols-2 sm:grid-cols-5 gap-2 pt-1">
                    <div className="flex items-center gap-1.5 text-[11px]">
                      {storageTestResult.checks.endpoint_reachable ? (
                        <IconCheckCircle className="h-3.5 w-3.5 text-emerald-500 shrink-0" />
                      ) : (
                        <IconXCircle className="h-3.5 w-3.5 text-red-500 shrink-0" />
                      )}
                      <span className="truncate">Endpoint Ping</span>
                    </div>

                    <div className="flex items-center gap-1.5 text-[11px]">
                      {storageTestResult.checks.bucket_accessible ? (
                        <IconCheckCircle className="h-3.5 w-3.5 text-emerald-500 shrink-0" />
                      ) : (
                        <IconXCircle className="h-3.5 w-3.5 text-red-500 shrink-0" />
                      )}
                      <span className="truncate">Bucket Access</span>
                    </div>

                    <div className="flex items-center gap-1.5 text-[11px]">
                      {storageTestResult.checks.write_permission ? (
                        <IconCheckCircle className="h-3.5 w-3.5 text-emerald-500 shrink-0" />
                      ) : (
                        <IconXCircle className="h-3.5 w-3.5 text-red-500 shrink-0" />
                      )}
                      <span className="truncate">PutObject</span>
                    </div>

                    <div className="flex items-center gap-1.5 text-[11px]">
                      {storageTestResult.checks.read_permission ? (
                        <IconCheckCircle className="h-3.5 w-3.5 text-emerald-500 shrink-0" />
                      ) : (
                        <IconXCircle className="h-3.5 w-3.5 text-red-500 shrink-0" />
                      )}
                      <span className="truncate">GetObject</span>
                    </div>

                    <div className="flex items-center gap-1.5 text-[11px]">
                      {storageTestResult.checks.delete_permission ? (
                        <IconCheckCircle className="h-3.5 w-3.5 text-emerald-500 shrink-0" />
                      ) : (
                        <IconXCircle className="h-3.5 w-3.5 text-red-500 shrink-0" />
                      )}
                      <span className="truncate">Delete Cleanup</span>
                    </div>
                  </div>

                  {/* Error Diagnostic Message */}
                  {storageTestResult.error_detail && (
                    <div className="text-xs font-mono text-red-600 dark:text-red-400 bg-red-500/10 rounded p-2.5 break-all">
                      {storageTestResult.error_detail}
                    </div>
                  )}
                </div>
              )}
            </div>

            {/* Batch Backfill & Source Shield Card */}
            <div className="space-y-6">
              <div className="rounded-xl border border-slate-200 dark:border-white/10 bg-white dark:bg-[#141b29] p-5 space-y-4 shadow-xs">
                <div>
                  <div className="flex items-center justify-between">
                    <h3 className="text-sm font-semibold flex items-center gap-2">
                      <IconSync className="h-4 w-4 text-orange-500" />
                      Zero-Hit Storage Backfill
                    </h3>
                    {backfillStatus?.is_running && (
                      <span className="inline-flex items-center gap-1.5 px-2 py-0.5 rounded-full text-[10px] font-semibold bg-emerald-500/10 text-emerald-600 dark:text-emerald-400 border border-emerald-500/20">
                        <span className="h-1.5 w-1.5 rounded-full bg-emerald-500 animate-ping" />
                        RPM Safe Active
                      </span>
                    )}
                  </div>
                  <p className="text-[11px] text-slate-500 dark:text-slate-400 mt-0.5">
                    Stream external media assets into storage continuously until the entire catalog is cached without exceeding rate limits.
                  </p>
                </div>

                {/* Source Shield Guarantee Callout */}
                <div className="rounded-lg border border-orange-500/20 bg-orange-500/5 p-3.5 space-y-1.5">
                  <div className="flex items-center gap-1.5 text-xs font-semibold text-orange-700 dark:text-orange-400">
                    <IconLock className="h-3.5 w-3.5 text-orange-500" />
                    Zero-Hit Source Protection Guarantee
                  </div>
                  <p className="text-[11px] text-slate-600 dark:text-slate-400 leading-relaxed">
                    Once images are transferred to your R2 bucket, database URLs are rewritten to your custom CDN domain. Subsequent requests from Flutter mobile, desktop, web apps, or background sync jobs will <strong>never contact AniList, Kitsu, or MyAnimeList</strong> for those assets.
                  </p>
                </div>

                {/* Mode Selector Tabs */}
                <div className="flex rounded-lg bg-slate-100 dark:bg-white/5 p-1 text-xs font-medium">
                  <button
                    type="button"
                    onClick={() => setBackfillMode('continuous')}
                    className={`flex-1 py-1.5 px-3 rounded-md transition text-center ${
                      backfillMode === 'continuous'
                        ? 'bg-white dark:bg-white/10 text-orange-600 dark:text-orange-400 font-semibold shadow-xs'
                        : 'text-slate-600 dark:text-slate-400 hover:text-slate-900 dark:hover:text-white'
                    }`}
                  >
                    Continuous Auto-Run (RPM Safe)
                  </button>
                  <button
                    type="button"
                    onClick={() => setBackfillMode('batch')}
                    className={`flex-1 py-1.5 px-3 rounded-md transition text-center ${
                      backfillMode === 'batch'
                        ? 'bg-white dark:bg-white/10 text-orange-600 dark:text-orange-400 font-semibold shadow-xs'
                        : 'text-slate-600 dark:text-slate-400 hover:text-slate-900 dark:hover:text-white'
                    }`}
                  >
                    Single Batch Run
                  </button>
                </div>

                {backfillMode === 'continuous' ? (
                  /* Continuous Auto-Run Mode */
                  <div className="space-y-4 pt-1">
                    {/* RPM Throttle Selector */}
                    <div className="space-y-1.5">
                      <div className="flex items-center justify-between text-xs">
                        <label className="font-medium text-slate-700 dark:text-slate-300">
                          Rate-Limit Speed &amp; Throttling
                        </label>
                        <span className="font-mono text-[11px] text-orange-600 dark:text-orange-400">
                          {backfillRpm} requests/min
                        </span>
                      </div>
                      <div className="grid grid-cols-3 gap-2">
                        {[
                          { label: 'Safe', rpm: 90, sub: '1.5 req/s • Zero 429' },
                          { label: 'Balanced', rpm: 120, sub: '2.0 req/s • Recommended' },
                          { label: 'Turbo', rpm: 240, sub: '4.0 req/s • High Speed' },
                        ].map((preset) => (
                          <button
                            key={preset.rpm}
                            type="button"
                            disabled={backfillStatus?.is_running}
                            onClick={() => setBackfillRpm(preset.rpm)}
                            className={`p-2 rounded-lg border text-left transition ${
                              backfillRpm === preset.rpm
                                ? 'border-orange-500 bg-orange-500/10 text-orange-700 dark:text-orange-300 font-semibold'
                                : 'border-slate-200 dark:border-white/10 hover:border-slate-300 dark:hover:border-white/20'
                            } ${backfillStatus?.is_running ? 'opacity-50 cursor-not-allowed' : ''}`}
                          >
                            <div className="text-xs">{preset.label} ({preset.rpm})</div>
                            <div className="text-[10px] text-slate-500 dark:text-slate-400 mt-0.5">{preset.sub}</div>
                          </button>
                        ))}
                      </div>
                    </div>

                    {/* Live Progress Card when Running */}
                    {backfillStatus && backfillStatus.is_running && (
                      <div className="rounded-lg border border-emerald-500/20 bg-emerald-500/5 p-3.5 space-y-3">
                        <div className="flex items-center justify-between text-xs">
                          <div className="flex items-center gap-2 font-semibold text-emerald-700 dark:text-emerald-400">
                            <IconRefresh className="h-4 w-4 animate-spin text-emerald-500" />
                            Continuous Auto-Backfill Active
                          </div>
                          <span className="text-[11px] font-mono text-emerald-600 dark:text-emerald-400">
                            {backfillStatus.percent_complete.toFixed(1)}% Complete
                          </span>
                        </div>

                        {/* Progress Bar */}
                        <div className="w-full bg-slate-200 dark:bg-white/10 h-2 rounded-full overflow-hidden">
                          <div
                            className="bg-gradient-to-r from-emerald-500 to-orange-500 h-full rounded-full transition-all duration-500 ease-out"
                            style={{ width: `${Math.min(100, Math.max(0, backfillStatus.percent_complete))}%` }}
                          />
                        </div>

                        {/* Current Title Stream */}
                        {backfillStatus.current_title && (
                          <div className="text-[11px] text-slate-600 dark:text-slate-400 truncate">
                            <span className="text-slate-400 font-mono">Caching: </span>
                            <strong className="text-slate-700 dark:text-slate-200 font-medium">
                              {backfillStatus.current_title}
                            </strong>
                          </div>
                        )}

                        {/* Metrics Grid */}
                        <div className="grid grid-cols-3 gap-2 text-center text-xs pt-1">
                          <div className="rounded bg-white/60 dark:bg-white/5 p-2">
                            <div className="text-[10px] text-slate-500">Uncached Left</div>
                            <div className="font-mono font-bold text-orange-600 dark:text-orange-400">
                              {backfillStatus.uncached_remaining}
                            </div>
                          </div>
                          <div className="rounded bg-white/60 dark:bg-white/5 p-2">
                            <div className="text-[10px] text-slate-500">Cached Assets</div>
                            <div className="font-mono font-bold text-emerald-600 dark:text-emerald-400">
                              {backfillStatus.cached_count}
                            </div>
                          </div>
                          <div className="rounded bg-white/60 dark:bg-white/5 p-2">
                            <div className="text-[10px] text-slate-500">Failed / Retried</div>
                            <div className="font-mono font-bold text-slate-600 dark:text-slate-400">
                              {backfillStatus.failed_count}
                            </div>
                          </div>
                        </div>
                      </div>
                    )}

                    {/* Completion Notice */}
                    {backfillStatus?.status === 'COMPLETED' && !backfillStatus.is_running && (
                      <div className="rounded-lg border border-emerald-500/20 bg-emerald-500/10 p-3 text-xs text-emerald-700 dark:text-emerald-400 flex items-center gap-2">
                        <IconCheckCircle className="h-4 w-4 text-emerald-500 shrink-0" />
                        <span>
                          <strong>100% Backfill Complete!</strong> All catalog media assets are safely stored and shielded from upstream rate limits.
                        </span>
                      </div>
                    )}

                    {/* Action Button: Start / Stop */}
                    {backfillStatus?.is_running ? (
                      <button
                        type="button"
                        disabled={stopContinuousBackfillMut.isPending}
                        onClick={() => stopContinuousBackfillMut.mutate()}
                        className="w-full inline-flex items-center justify-center gap-2 px-4 py-2.5 rounded-lg bg-rose-600 hover:bg-rose-500 text-white text-xs font-semibold shadow-xs transition disabled:opacity-50"
                      >
                        <IconStop className="h-3.5 w-3.5" />
                        <span>
                          {stopContinuousBackfillMut.isPending
                            ? 'Stopping Auto-Backfill...'
                            : 'Pause / Stop Continuous Backfill'}
                        </span>
                      </button>
                    ) : (
                      <button
                        type="button"
                        disabled={startContinuousBackfillMut.isPending || !storageEnabled || (storageStatsQuery.data && storageStatsQuery.data.uncached_anime === 0)}
                        onClick={() => startContinuousBackfillMut.mutate(backfillRpm)}
                        className="w-full inline-flex items-center justify-center gap-2 px-4 py-2.5 rounded-lg bg-orange-600 hover:bg-orange-500 text-white text-xs font-semibold shadow-xs transition disabled:opacity-50"
                      >
                        <IconPlay className="h-3.5 w-3.5" />
                        <span>
                          {startContinuousBackfillMut.isPending
                            ? 'Initializing Continuous Runner...'
                            : storageStatsQuery.data && storageStatsQuery.data.uncached_anime === 0
                            ? 'All Anime Already 100% Shielded'
                            : `Start Continuous Auto-Backfill (${backfillRpm} RPM)`}
                        </span>
                      </button>
                    )}

                    {!storageEnabled && (
                      <p className="text-[10px] text-center text-amber-600 dark:text-amber-400">
                        Storage caching is currently disabled. Toggle &ldquo;Enable Object Storage&rdquo; above and save config first.
                      </p>
                    )}
                  </div>
                ) : (
                  /* Single Batch Mode */
                  <div className="space-y-3 pt-1">
                    <div className="space-y-1">
                      <label className="text-xs font-medium text-slate-700 dark:text-slate-300">
                        Batch Processing Limit
                      </label>
                      <input
                        type="number"
                        min={1}
                        max={1000}
                        value={storageBatchLimit}
                        onChange={(e) => setStorageBatchLimit(Math.max(1, parseInt(e.target.value) || 1))}
                        className="w-full rounded-md border border-slate-200 dark:border-white/10 bg-slate-50 dark:bg-white/[0.03] px-3 py-2 text-xs font-mono outline-none focus:border-orange-500"
                      />
                      <p className="text-[10px] text-slate-500 dark:text-slate-400">
                        Number of uncached anime titles to process per batch run (1 - 1000)
                      </p>
                    </div>

                    <button
                      type="button"
                      disabled={batchCacheMut.isPending || !storageEnabled}
                      onClick={() => batchCacheMut.mutate({ limit: storageBatchLimit })}
                      className="w-full inline-flex items-center justify-center gap-2 px-4 py-2.5 rounded-lg bg-orange-600 hover:bg-orange-500 text-white text-xs font-semibold shadow-xs transition disabled:opacity-50"
                    >
                      <IconDownload className={`h-3.5 w-3.5 ${batchCacheMut.isPending ? 'animate-bounce' : ''}`} />
                      <span>
                        {batchCacheMut.isPending
                          ? 'Streaming Assets to Storage...'
                          : 'Cache Anime Images to Storage'}
                      </span>
                    </button>

                    {!storageEnabled && (
                      <p className="text-[10px] text-center text-amber-600 dark:text-amber-400">
                        Storage caching is currently disabled. Toggle &ldquo;Enable Object Storage&rdquo; above and save config first.
                      </p>
                    )}

                    {/* Batch Result Report */}
                    {storageBatchResult && (
                      <div className="mt-4 rounded-lg border border-slate-200 dark:border-white/10 bg-slate-50 dark:bg-white/[0.02] p-3 space-y-2 text-xs">
                        <div className="font-semibold text-slate-800 dark:text-slate-200 flex items-center justify-between">
                          <span>Batch Execution Summary</span>
                          <span className="text-[10px] text-emerald-600 dark:text-emerald-400 font-mono">
                            {storageBatchResult.message}
                          </span>
                        </div>
                        <div className="grid grid-cols-4 gap-2 text-center pt-1">
                          <div className="rounded bg-white dark:bg-white/5 p-2">
                            <div className="text-[10px] text-slate-500">Scanned</div>
                            <div className="font-mono font-bold">{storageBatchResult.scanned}</div>
                          </div>
                          <div className="rounded bg-emerald-500/10 text-emerald-600 dark:text-emerald-400 p-2">
                            <div className="text-[10px]">Cached</div>
                            <div className="font-mono font-bold">{storageBatchResult.cached}</div>
                          </div>
                          <div className="rounded bg-blue-500/10 text-blue-600 dark:text-blue-400 p-2">
                            <div className="text-[10px]">Skipped</div>
                            <div className="font-mono font-bold">{storageBatchResult.skipped}</div>
                          </div>
                          <div className="rounded bg-red-500/10 text-red-600 dark:text-red-400 p-2">
                            <div className="text-[10px]">Failed</div>
                            <div className="font-mono font-bold">{storageBatchResult.failed}</div>
                          </div>
                        </div>
                      </div>
                    )}
                  </div>
                )}
              </div>

              {/* R2 Setup Quick Reference Guide */}
              <div className="rounded-xl border border-slate-200 dark:border-white/10 bg-white dark:bg-[#141b29] p-5 space-y-3 shadow-xs">
                <h4 className="text-xs font-bold text-slate-800 dark:text-slate-200 uppercase tracking-wider flex items-center gap-1.5">
                  <IconCloud className="h-3.5 w-3.5 text-orange-500" />
                  Cloudflare R2 Quick Setup
                </h4>
                <ol className="text-[11px] text-slate-600 dark:text-slate-400 space-y-2 list-decimal list-inside leading-relaxed">
                  <li>
                    Log in to <strong className="text-slate-700 dark:text-slate-300">dash.cloudflare.com</strong> and click <strong className="text-slate-700 dark:text-slate-300">R2</strong>.
                  </li>
                  <li>
                    Click <strong className="text-slate-700 dark:text-slate-300">Create Bucket</strong> (e.g. <code className="font-mono text-orange-600 dark:text-orange-400">anilist-media</code>).
                  </li>
                  <li>
                    Under <strong className="text-slate-700 dark:text-slate-300">Settings</strong> &rarr; <strong className="text-slate-700 dark:text-slate-300">Public Access</strong>, enable Custom Domain or r2.dev URL.
                  </li>
                  <li>
                    Under <strong className="text-slate-700 dark:text-slate-300">Manage R2 API Tokens</strong>, create a token with <strong className="text-slate-700 dark:text-slate-300">Object Read &amp; Write</strong> permissions.
                  </li>
                  <li>
                    Paste the Account ID, Access Key ID, and Secret Access Key into the form above and click <strong className="text-slate-700 dark:text-slate-300">Test &amp; Verify Connection</strong>.
                  </li>
                </ol>
              </div>
            </div>
          </div>
        </div>
      )}

      {/* Tab: Redis Distributed Cache & Performance */}
      {activeTab === 'redis' && (
        <div className="space-y-6 animate-tab-enter gpu-layer">
          {/* Telemetry KPI Cards */}
          <div className="grid grid-cols-1 sm:grid-cols-2 lg:grid-cols-5 gap-3">
            {/* Engine Status */}
            <div className="rounded-xl border border-slate-200 dark:border-white/10 bg-white dark:bg-[#141b29] p-4 shadow-xs">
              <div className="flex items-center justify-between">
                <span className="text-[11px] font-semibold uppercase tracking-wider text-slate-500 dark:text-slate-400">
                  Cache Engine
                </span>
                <IconDatabase className="h-4 w-4 text-orange-500" />
              </div>
              <div className="mt-2 flex items-center gap-2">
                <span
                  className={`inline-block h-2 w-2 rounded-full ${
                    redisStatsQuery.data?.connected
                      ? 'bg-emerald-500 animate-pulse'
                      : redisStatsQuery.data?.engine === 'in_memory_fallback'
                      ? 'bg-amber-500'
                      : 'bg-slate-400'
                  }`}
                />
                <span className="text-base font-bold text-slate-900 dark:text-white capitalize">
                  {redisStatsQuery.data?.connected
                    ? 'Redis Connected'
                    : 'In-Memory Fallback'}
                </span>
              </div>
              <p className="mt-1 text-[11px] text-slate-500 dark:text-slate-400 truncate">
                {redisStatsQuery.data?.connected
                  ? `v${redisStatsQuery.data.server_version ?? '7.x'}`
                  : 'Process-local TTL storage'}
              </p>
            </div>

            {/* Probe Latency */}
            <div className="rounded-xl border border-slate-200 dark:border-white/10 bg-white dark:bg-[#141b29] p-4 shadow-xs">
              <div className="flex items-center justify-between">
                <span className="text-[11px] font-semibold uppercase tracking-wider text-slate-500 dark:text-slate-400">
                  Socket Latency
                </span>
                <IconZap className="h-4 w-4 text-orange-500" />
              </div>
              <div className="mt-2">
                <span className="font-mono text-base font-bold text-slate-900 dark:text-white">
                  {redisTestResult?.latency_ms !== undefined && redisTestResult?.latency_ms !== null
                    ? `${redisTestResult.latency_ms} ms`
                    : redisStatsQuery.data?.connected
                    ? '< 2.0 ms'
                    : '—'}
                </span>
              </div>
              <p className="mt-1 text-[11px] text-slate-500 dark:text-slate-400">
                {redisTestResult ? 'Verified by probe' : 'Socket round-trip ping'}
              </p>
            </div>

            {/* Memory Footprint */}
            <div className="rounded-xl border border-slate-200 dark:border-white/10 bg-white dark:bg-[#141b29] p-4 shadow-xs">
              <div className="flex items-center justify-between">
                <span className="text-[11px] font-semibold uppercase tracking-wider text-slate-500 dark:text-slate-400">
                  Memory Used
                </span>
                <IconServer className="h-4 w-4 text-orange-500" />
              </div>
              <div className="mt-2">
                <span className="font-mono text-base font-bold text-slate-900 dark:text-white">
                  {redisStatsQuery.data?.used_memory_human ?? '0.5 KB'}
                </span>
              </div>
              <p className="mt-1 text-[11px] text-slate-500 dark:text-slate-400 truncate">
                {redisStatsQuery.data?.uptime_days !== undefined && redisStatsQuery.data?.uptime_days !== null
                  ? `Uptime: ${redisStatsQuery.data.uptime_days} days`
                  : 'Keyspace footprint'}
              </p>
            </div>

            {/* Active Keys */}
            <div className="rounded-xl border border-slate-200 dark:border-white/10 bg-white dark:bg-[#141b29] p-4 shadow-xs">
              <div className="flex items-center justify-between">
                <span className="text-[11px] font-semibold uppercase tracking-wider text-slate-500 dark:text-slate-400">
                  Cached Keys
                </span>
                <IconLayers className="h-4 w-4 text-orange-500" />
              </div>
              <div className="mt-2">
                <span className="font-mono text-base font-bold text-slate-900 dark:text-white">
                  {(redisStatsQuery.data?.total_keys ?? 0).toLocaleString()}
                </span>
              </div>
              <p className="mt-1 text-[11px] text-slate-500 dark:text-slate-400 truncate">
                Prefix: {redisKeyPrefix}
              </p>
            </div>

            {/* Cache Hit Ratio */}
            <div className="rounded-xl border border-slate-200 dark:border-white/10 bg-white dark:bg-[#141b29] p-4 shadow-xs">
              <div className="flex items-center justify-between">
                <span className="text-[11px] font-semibold uppercase tracking-wider text-slate-500 dark:text-slate-400">
                  Hit Ratio
                </span>
                <IconCheckCircle className="h-4 w-4 text-emerald-500" />
              </div>
              <div className="mt-2">
                <span className="font-mono text-base font-bold text-emerald-600 dark:text-emerald-400">
                  {redisStatsQuery.data?.hit_ratio_percent !== undefined
                    ? `${redisStatsQuery.data.hit_ratio_percent.toFixed(1)}%`
                    : '100%'}
                </span>
              </div>
              <p className="mt-1 text-[11px] text-slate-500 dark:text-slate-400 truncate">
                Hits: {(redisStatsQuery.data?.hits ?? 0).toLocaleString()} · Misses: {(redisStatsQuery.data?.misses ?? 0).toLocaleString()}
              </p>
            </div>
          </div>

          {/* Configuration Form Card */}
          <div className="rounded-xl border border-slate-200 dark:border-white/10 bg-white dark:bg-[#141b29] p-5 space-y-5 shadow-xs">
            <div className="flex flex-col sm:flex-row sm:items-center justify-between gap-3 pb-4 border-b border-slate-100 dark:border-white/5">
              <div>
                <h3 className="text-sm font-semibold flex items-center gap-2">
                  <IconDatabase className="h-4 w-4 text-orange-500" />
                  Distributed Redis &amp; Caching Configuration
                </h3>
                <p className="text-[11px] text-slate-500 dark:text-slate-400 mt-0.5">
                  Configure high-throughput distributed memory storage for API response caching, rate limiting, and singleflight concurrency control.
                </p>
              </div>

              <div className="flex items-center gap-2">
                <span className="text-xs text-slate-600 dark:text-slate-300 font-medium">
                  {redisEnabled ? 'Redis Active' : 'Fallback Active'}
                </span>
                <SettingSwitch
                  checked={redisEnabled}
                  onChange={() => setRedisEnabled(!redisEnabled)}
                  disabled={!canWriteSettings}
                  ariaLabel="Toggle Redis Cache"
                />
              </div>
            </div>

            {/* Inputs Grid */}
            <div className="space-y-4">
              {/* Redis Connection URL */}
              <div>
                <div className="flex items-center justify-between mb-1.5">
                  <label className="text-xs font-semibold text-slate-700 dark:text-slate-300">
                    Redis Connection String (URL)
                  </label>
                  <button
                    type="button"
                    onClick={() => setShowRedisPassword(!showRedisPassword)}
                    className="text-[11px] text-orange-600 dark:text-orange-400 hover:underline"
                  >
                    {showRedisPassword ? 'Hide Secret' : 'Reveal Secret'}
                  </button>
                </div>
                <div className="relative">
                  <input
                    type={showRedisPassword ? 'text' : 'password'}
                    value={redisUrl}
                    onChange={(e) => setRedisUrl(e.target.value)}
                    placeholder="redis://:password@host:6379/0 or rediss://default:token@host:6379"
                    className="w-full rounded-lg border border-slate-200 dark:border-white/10 bg-slate-50 dark:bg-white/[0.03] px-3.5 py-2 text-xs font-mono outline-none focus:border-orange-500 focus:ring-1 focus:ring-orange-500 transition"
                  />
                </div>
                <p className="text-[11px] text-slate-500 dark:text-slate-400 mt-1">
                  Supports standard <code className="font-mono text-orange-600 dark:text-orange-400">redis://</code> or secure TLS <code className="font-mono text-orange-600 dark:text-orange-400">rediss://</code> endpoints (Railway, Upstash, AWS, Docker). Passwords remain encrypted and masked.
                </p>
              </div>

              {/* Prefix and TTL */}
              <div className="grid grid-cols-1 sm:grid-cols-2 gap-4">
                <div>
                  <label className="block text-xs font-semibold text-slate-700 dark:text-slate-300 mb-1.5">
                    Keyspace Prefix
                  </label>
                  <input
                    type="text"
                    value={redisKeyPrefix}
                    onChange={(e) => setRedisKeyPrefix(e.target.value)}
                    placeholder="anitrack:"
                    className="w-full rounded-lg border border-slate-200 dark:border-white/10 bg-slate-50 dark:bg-white/[0.03] px-3.5 py-2 text-xs font-mono outline-none focus:border-orange-500 focus:ring-1 focus:ring-orange-500 transition"
                  />
                  <p className="text-[11px] text-slate-500 dark:text-slate-400 mt-1">
                    Namespace prefix prepended to all cached keys to prevent collisions with shared databases.
                  </p>
                </div>

                <div>
                  <label className="block text-xs font-semibold text-slate-700 dark:text-slate-300 mb-1.5">
                    Default TTL (Seconds)
                  </label>
                  <input
                    type="number"
                    min={1}
                    max={86400}
                    value={redisDefaultTtl}
                    onChange={(e) => setRedisDefaultTtl(Number(e.target.value) || 300)}
                    className="w-full rounded-lg border border-slate-200 dark:border-white/10 bg-slate-50 dark:bg-white/[0.03] px-3.5 py-2 text-xs font-mono outline-none focus:border-orange-500 focus:ring-1 focus:ring-orange-500 transition"
                  />
                  <p className="text-[11px] text-slate-500 dark:text-slate-400 mt-1">
                    Default cache retention lifetime before automatic background eviction (e.g. 300 = 5 minutes).
                  </p>
                </div>
              </div>
            </div>

            {/* Diagnostic Probe Results Banner */}
            {redisTestResult && (
              <div
                className={`rounded-xl border p-4 text-xs transition ${
                  redisTestResult.success
                    ? 'border-emerald-500/30 bg-emerald-500/10 text-emerald-800 dark:text-emerald-300'
                    : 'border-rose-500/30 bg-rose-500/10 text-rose-800 dark:text-rose-300'
                }`}
              >
                <div className="flex items-start gap-3">
                  <div className="mt-0.5 shrink-0">
                    {redisTestResult.success ? (
                      <IconCheckCircle className="h-4 w-4 text-emerald-500" />
                    ) : (
                      <IconAlertTriangle className="h-4 w-4 text-rose-500" />
                    )}
                  </div>
                  <div className="space-y-1.5 min-w-0 flex-1">
                    <div className="font-semibold text-xs">
                      {redisTestResult.message}
                    </div>
                    {redisTestResult.error_detail && (
                      <div className="font-mono text-[11px] text-rose-700 dark:text-rose-400 bg-black/10 dark:bg-black/30 p-2 rounded-lg break-words">
                        {redisTestResult.error_detail}
                      </div>
                    )}
                    {redisTestResult.success && (
                      <div className="flex flex-wrap items-center gap-3 text-[11px] font-mono text-emerald-700 dark:text-emerald-300 pt-1">
                        <span>Latency: {redisTestResult.latency_ms ?? 0} ms</span>
                        <span>·</span>
                        <span>Version: {redisTestResult.server_version}</span>
                        <span>·</span>
                        <span>Memory: {redisTestResult.used_memory_human}</span>
                        <span>·</span>
                        <span>Write/Read: Verified</span>
                        <span>·</span>
                        <span>Clients: {redisTestResult.connected_clients}</span>
                      </div>
                    )}
                  </div>
                </div>
              </div>
            )}

            {/* Action Buttons */}
            <div className="flex flex-col sm:flex-row items-center justify-between gap-3 pt-4 border-t border-slate-100 dark:border-white/5">
              <div className="text-[11px] text-slate-500 dark:text-slate-400">
                Source: <span className="font-mono font-semibold uppercase">{redisConfigQuery.data?.source ?? 'database'}</span> · Changes take effect immediately without backend restart.
              </div>

              <div className="flex items-center gap-2 w-full sm:w-auto">
                <AppButton
                  variant="secondary"
                  size="md"
                  leftIcon={<IconZap className={`h-3.5 w-3.5 text-orange-500 ${testRedisMut.isPending ? 'animate-spin' : ''}`} />}
                  disabled={testRedisMut.isPending}
                  onClick={() => testRedisMut.mutate({ redis_url: redisUrl || undefined })}
                  className="flex-1 sm:flex-none"
                >
                  {testRedisMut.isPending ? 'Testing Probe...' : 'Test & Verify Connection'}
                </AppButton>

                <AppButton
                  variant="primary"
                  size="md"
                  leftIcon={<IconCheck className="h-3.5 w-3.5" />}
                  isLoading={saveRedisConfigMut.isPending}
                  disabled={!canWriteSettings}
                  onClick={() =>
                    saveRedisConfigMut.mutate({
                      redis_url: redisUrl,
                      enabled: redisEnabled,
                      key_prefix: redisKeyPrefix,
                      default_ttl: redisDefaultTtl,
                    })
                  }
                  className="flex-1 sm:flex-none"
                >
                  {saveRedisConfigMut.isPending ? 'Saving...' : 'Save Redis Configuration'}
                </AppButton>
              </div>
            </div>
          </div>

          {/* Setup Instructions & Reference Cards */}
          <div className="space-y-4">
            <div>
              <h3 className="text-sm font-semibold flex items-center gap-2">
                <IconServer className="h-4 w-4 text-orange-500" />
                Redis Deployment &amp; Provisioning Quickstart Guide
              </h3>
              <p className="text-[11px] text-slate-500 dark:text-slate-400 mt-0.5">
                Step-by-step instructions for connecting Redis across popular cloud and self-hosted environments.
              </p>
            </div>

            <div className="grid grid-cols-1 md:grid-cols-3 gap-4">
              {/* Option 1: Railway */}
              <div className="rounded-xl border border-slate-200 dark:border-white/10 bg-white dark:bg-[#141b29] p-4 space-y-3 shadow-xs flex flex-col justify-between">
                <div>
                  <div className="flex items-center justify-between">
                    <span className="text-xs font-bold text-slate-900 dark:text-white">
                      Railway Managed Redis
                    </span>
                    <span className="px-2 py-0.5 rounded text-[10px] font-mono font-semibold bg-emerald-500/15 text-emerald-600 dark:text-emerald-400">
                      Recommended
                    </span>
                  </div>
                  <p className="text-[11px] text-slate-500 dark:text-slate-400 mt-1 leading-relaxed">
                    Zero egress fees and sub-millisecond private networking inside your Railway project.
                  </p>

                  <ol className="mt-3 text-[11px] text-slate-600 dark:text-slate-400 space-y-2 list-decimal list-inside leading-relaxed">
                    <li>
                      In Railway, click <strong className="text-slate-800 dark:text-slate-200">+ New</strong> &rarr; <strong className="text-slate-800 dark:text-slate-200">Database</strong> &rarr; <strong className="text-slate-800 dark:text-slate-200">Add Redis</strong>.
                    </li>
                    <li>
                      Click your AniTrack backend service &rarr; <strong className="text-slate-800 dark:text-slate-200">Variables</strong> &rarr; <strong className="text-slate-800 dark:text-slate-200">New Variable</strong>.
                    </li>
                    <li>
                      Set key to <code className="font-mono text-orange-600 dark:text-orange-400">REDIS_URL</code> and reference <code className="font-mono text-orange-600 dark:text-orange-400">${'{'}{'{'}Redis.REDIS_URL{'}'}{'}'}</code>.
                    </li>
                    <li>
                      Or copy the connection URL from the Redis service <strong className="text-slate-800 dark:text-slate-200">Connect</strong> tab and paste it into the form above.
                    </li>
                  </ol>
                </div>

                <div className="pt-2 border-t border-slate-100 dark:border-white/5 font-mono text-[10px] text-slate-400">
                  Private DNS: redis.railway.internal:6379
                </div>
              </div>

              {/* Option 2: Upstash */}
              <div className="rounded-xl border border-slate-200 dark:border-white/10 bg-white dark:bg-[#141b29] p-4 space-y-3 shadow-xs flex flex-col justify-between">
                <div>
                  <div className="flex items-center justify-between">
                    <span className="text-xs font-bold text-slate-900 dark:text-white">
                      Upstash Serverless Redis
                    </span>
                    <span className="px-2 py-0.5 rounded text-[10px] font-mono font-semibold bg-blue-500/15 text-blue-600 dark:text-blue-400">
                      Free Tier
                    </span>
                  </div>
                  <p className="text-[11px] text-slate-500 dark:text-slate-400 mt-1 leading-relaxed">
                    Zero maintenance, pay-per-request serverless Redis with TLS encryption built-in.
                  </p>

                  <ol className="mt-3 text-[11px] text-slate-600 dark:text-slate-400 space-y-2 list-decimal list-inside leading-relaxed">
                    <li>
                      Create a free account at <strong className="text-slate-800 dark:text-slate-200">console.upstash.com</strong>.
                    </li>
                    <li>
                      Click <strong className="text-slate-800 dark:text-slate-200">Create Database</strong> and select your closest cloud region.
                    </li>
                    <li>
                      In the database overview, find <strong className="text-slate-800 dark:text-slate-200">Connect</strong> and copy the <code className="font-mono text-orange-600 dark:text-orange-400">rediss://...</code> URL.
                    </li>
                    <li>
                      Paste the TLS connection string above and click <strong className="text-slate-800 dark:text-slate-200">Test &amp; Verify Connection</strong>.
                    </li>
                  </ol>
                </div>

                <div className="pt-2 border-t border-slate-100 dark:border-white/5 font-mono text-[10px] text-slate-400">
                  TLS URL: rediss://default:TOKEN@...upstash.io:6379
                </div>
              </div>

              {/* Option 3: Local / Docker */}
              <div className="rounded-xl border border-slate-200 dark:border-white/10 bg-white dark:bg-[#141b29] p-4 space-y-3 shadow-xs flex flex-col justify-between">
                <div>
                  <div className="flex items-center justify-between">
                    <span className="text-xs font-bold text-slate-900 dark:text-white">
                      Localhost &amp; Docker
                    </span>
                    <span className="px-2 py-0.5 rounded text-[10px] font-mono font-semibold bg-slate-500/15 text-slate-600 dark:text-slate-400">
                      Development
                    </span>
                  </div>
                  <p className="text-[11px] text-slate-500 dark:text-slate-400 mt-1 leading-relaxed">
                    Run a lightweight Redis container locally on your development machine.
                  </p>

                  <div className="mt-3 space-y-2">
                    <p className="text-[11px] text-slate-600 dark:text-slate-400">
                      Start Redis via Docker CLI:
                    </p>
                    <pre className="rounded-lg bg-slate-900 dark:bg-black/50 p-2 text-[10px] font-mono text-emerald-400 overflow-x-auto select-all">
                      docker run -d -p 6379:6379 --name anitrack-redis redis:7-alpine
                    </pre>
                    <p className="text-[11px] text-slate-600 dark:text-slate-400">
                      Use the local connection URL:
                    </p>
                    <code className="block rounded-lg bg-slate-100 dark:bg-white/[0.04] p-2 text-[10px] font-mono text-orange-600 dark:text-orange-400 select-all">
                      redis://localhost:6379/0
                    </code>
                  </div>
                </div>

                <div className="pt-2 border-t border-slate-100 dark:border-white/5 font-mono text-[10px] text-slate-400">
                  Local Endpoint: redis://localhost:6379/0
                </div>
              </div>
            </div>
          </div>
        </div>
      )}

      {/* Tab: Auth & Identity (Email OTP & OAuth) */}
      {activeTab === 'auth-security' && (
        <div className="space-y-6 animate-tab-enter gpu-layer">
          {/* Top Save Action Bar */}
          <div className="rounded-xl border border-slate-200 dark:border-white/10 bg-white dark:bg-[#141b29] px-5 py-3.5 flex flex-col sm:flex-row sm:items-center justify-between gap-3 shadow-xs">
            <div className="flex items-center gap-2.5 min-w-0">
              <div className="h-8 w-8 rounded-lg bg-orange-500/10 border border-orange-500/20 flex items-center justify-center text-orange-500 shrink-0">
                <IconShield className="h-4 w-4" />
              </div>
              <div className="min-w-0">
                <div className="text-sm font-semibold text-slate-900 dark:text-white">
                  Identity Providers, OTP Gateways &amp; Admin Session Policy
                </div>
                <p className="text-[11px] text-slate-500 dark:text-slate-400">
                  Changes to OAuth providers, Email/SMS OTP, and concurrent session rules apply immediately once saved.
                </p>
              </div>
            </div>
            <AppButton
              variant="primary"
              size="md"
              leftIcon={<IconCheck className="h-4 w-4" />}
              isLoading={saveAuthSecurityMut.isPending}
              disabled={!canWriteSettings}
              onClick={handleSaveAuthSecurity}
              className="shrink-0 self-start sm:self-auto"
            >
              {saveAuthSecurityMut.isPending ? 'Saving...' : 'Save All Auth & Identity Settings'}
            </AppButton>
          </div>

          {/* Telemetry KPI Cards */}
          <div className="grid grid-cols-1 sm:grid-cols-2 lg:grid-cols-4 gap-4">
            <div className="rounded-xl border border-slate-200 dark:border-white/10 bg-white dark:bg-[#141b29] p-4 shadow-xs">
              <div className="flex items-center justify-between">
                <span className="text-[11px] font-semibold uppercase tracking-wider text-slate-500 dark:text-slate-400">
                  Email OTP Policy
                </span>
                <IconMail className="h-4 w-4 text-orange-500" />
              </div>
              <div className="mt-2 flex items-center gap-2">
                <span
                  className={`inline-flex items-center px-2 py-0.5 rounded text-xs font-semibold ${
                    !emailOtpEnabled
                      ? 'bg-slate-100 dark:bg-white/5 text-slate-600 dark:text-slate-400 border border-slate-200 dark:border-white/10'
                      : requireVerificationToLogin
                      ? 'bg-orange-500/10 text-orange-600 dark:text-orange-400 border border-orange-500/20'
                      : 'bg-emerald-500/10 text-emerald-600 dark:text-emerald-400 border border-emerald-500/20'
                  }`}
                >
                  {!emailOtpEnabled
                    ? 'DISABLED'
                    : requireVerificationToLogin
                    ? 'MANDATORY (Login Gated)'
                    : 'ACTIVE (Registration)'}
                </span>
              </div>
              <div className="mt-1 text-[11px] text-slate-500 dark:text-slate-400">
                {!emailOtpEnabled
                  ? 'Email verification is turned off'
                  : requireVerificationToLogin
                  ? 'Unverified users cannot sign in'
                  : 'Verification required on sign-up'}
              </div>
            </div>

            <div className="rounded-xl border border-slate-200 dark:border-white/10 bg-white dark:bg-[#141b29] p-4 shadow-xs">
              <div className="flex items-center justify-between">
                <span className="text-[11px] font-semibold uppercase tracking-wider text-slate-500 dark:text-slate-400">
                  Verified User Ratio
                </span>
                <IconCheckCircle className="h-4 w-4 text-emerald-500" />
              </div>
              <div className="mt-2 text-lg font-bold text-slate-900 dark:text-white">
                {authSecurityStatsQuery.data?.verified_percentage ?? 0}%
              </div>
              <div className="mt-1 text-[11px] text-slate-500 dark:text-slate-400">
                {authSecurityStatsQuery.data?.verified_users ?? 0} of {authSecurityStatsQuery.data?.total_users ?? 0} accounts verified
              </div>
            </div>

            <div className="rounded-xl border border-slate-200 dark:border-white/10 bg-white dark:bg-[#141b29] p-4 shadow-xs">
              <div className="flex items-center justify-between">
                <span className="text-[11px] font-semibold uppercase tracking-wider text-slate-500 dark:text-slate-400">
                  Active OAuth Providers
                </span>
                <IconShield className="h-4 w-4 text-blue-500" />
              </div>
              <div className="mt-2 flex items-center justify-between gap-2">
                <span className="text-lg font-bold text-slate-900 dark:text-white">
                  {[googleEnabled, githubEnabled, discordEnabled, anilistEnabled].filter(Boolean).length} / 4
                </span>
                <button
                  type="button"
                  onClick={() =>
                    document
                      .getElementById('oauth-providers-section')
                      ?.scrollIntoView({ behavior: 'smooth', block: 'start' })
                  }
                  className="text-[11px] font-semibold text-orange-600 dark:text-orange-400 hover:underline cursor-pointer"
                >
                  Configure OAuth
                </button>
              </div>
              <div className="mt-1 text-[11px] text-slate-500 dark:text-slate-400">
                {authSecurityStatsQuery.data?.oauth_users ?? 0} users authenticated · AniList{' '}
                <span className={anilistEnabled ? 'text-emerald-500 font-semibold' : 'text-amber-500 font-semibold'}>
                  {anilistEnabled ? 'ON' : 'OFF'}
                </span>
              </div>
            </div>

            <div className="rounded-xl border border-slate-200 dark:border-white/10 bg-white dark:bg-[#141b29] p-4 shadow-xs">
              <div className="flex items-center justify-between">
                <span className="text-[11px] font-semibold uppercase tracking-wider text-slate-500 dark:text-slate-400">
                  Pending OTP Codes
                </span>
                <IconZap className="h-4 w-4 text-purple-500" />
              </div>
              <div className="mt-2 text-lg font-bold text-slate-900 dark:text-white">
                {authSecurityStatsQuery.data?.pending_otps ?? 0}
              </div>
              <div className="mt-1 text-[11px] text-slate-500 dark:text-slate-400">
                Active unexpired 6-digit verification codes
              </div>
            </div>
          </div>

          {/* OAuth 2.0 Social Identity Providers (Promoted Full-Width 2x2 Grid) */}
          <div id="oauth-providers-section" className="rounded-xl border border-slate-200 dark:border-white/10 bg-white dark:bg-[#141b29] p-5 space-y-5 shadow-xs">
            <div className="flex flex-col sm:flex-row sm:items-center justify-between gap-3 pb-3 border-b border-slate-100 dark:border-white/5">
              <div>
                <h3 className="text-sm font-semibold flex items-center gap-2 text-slate-900 dark:text-white">
                  <IconShield className="h-4 w-4 text-orange-500" />
                  OAuth 2.0 Identity Providers
                </h3>
                <p className="text-[11px] text-slate-500 dark:text-slate-400 mt-0.5">
                  Enable 1-click social sign-in &amp; watchlist sync with AniList, Google, GitHub, or Discord.
                </p>
              </div>
              <AppButton
                variant="primary"
                size="sm"
                leftIcon={<IconCheck className="h-3.5 w-3.5" />}
                isLoading={saveAuthSecurityMut.isPending}
                disabled={!canWriteSettings}
                onClick={handleSaveAuthSecurity}
                className="shrink-0 self-start sm:self-auto"
              >
                {saveAuthSecurityMut.isPending ? 'Saving...' : 'Save OAuth Config'}
              </AppButton>
            </div>

            {/* Safety Guarantee Callout */}
            <div className="rounded-lg border border-orange-500/20 bg-orange-500/5 px-3.5 py-2.5 flex items-start gap-2.5">
              <IconLock className="h-4 w-4 text-orange-500 shrink-0 mt-0.5" />
              <div className="text-[11px] text-slate-600 dark:text-slate-400 leading-relaxed">
                <span className="font-semibold text-orange-700 dark:text-orange-400 mr-1.5">
                  Zero-Exposure UI Security Guarantee:
                </span>
                Client Secrets are masked with <code className="font-mono text-[10px] bg-orange-500/10 px-1 py-0.5 rounded">••••••••</code> and encrypted at rest. Token exchanges occur strictly on your backend server; secrets are <strong>never sent to mobile or web clients</strong>.
              </div>
            </div>

            <div className="grid grid-cols-1 md:grid-cols-2 gap-4">
              {/* AniList OAuth Panel */}
              <div className="rounded-xl border border-slate-200 dark:border-white/10 bg-slate-50/50 dark:bg-white/[0.02] p-4 space-y-3">
                <div className="flex items-center justify-between gap-2">
                  <div className="flex items-center gap-2">
                    <span className="text-xs font-bold text-slate-900 dark:text-white">AniList OAuth 2.0</span>
                    <span
                      className={`text-[10px] px-1.5 py-0.5 rounded font-mono font-semibold ${
                        anilistEnabled
                          ? 'bg-emerald-500/10 text-emerald-600 dark:text-emerald-400'
                          : 'bg-slate-200/70 dark:bg-white/10 text-slate-500 dark:text-slate-400'
                      }`}
                    >
                      {anilistEnabled ? 'ENABLED' : 'DISABLED'}
                    </span>
                  </div>
                  <SettingSwitch
                    checked={anilistEnabled}
                    onChange={() => setAniListEnabled((prev) => !prev)}
                    disabled={!canWriteSettings}
                    ariaLabel="Toggle AniList OAuth 2.0"
                    inactiveClassName="bg-slate-200 dark:bg-white/10"
                  />
                </div>

                <div className="space-y-1">
                  <label className="text-[11px] font-medium text-slate-600 dark:text-slate-400">
                    AniList Client ID
                  </label>
                  <input
                    type="text"
                    value={anilistClientId}
                    onChange={(e) => setAniListClientId(e.target.value.trim())}
                    placeholder="e.g. 24519"
                    className="w-full rounded-lg border border-slate-200 dark:border-white/10 bg-white dark:bg-[#0d111a] px-3 py-1.5 text-xs font-mono outline-none focus:border-orange-500"
                  />
                </div>

                <div className="space-y-1">
                  <div className="flex items-center justify-between">
                    <label className="text-[11px] font-medium text-slate-600 dark:text-slate-400">
                      AniList Client Secret
                    </label>
                    <button
                      type="button"
                      onClick={() => setShowAniListSecret((prev) => !prev)}
                      className="text-[10px] font-semibold text-orange-600 dark:text-orange-400 hover:underline cursor-pointer"
                    >
                      {showAniListSecret ? 'Hide' : 'Show'}
                    </button>
                  </div>
                  <input
                    type={showAniListSecret ? 'text' : 'password'}
                    value={anilistClientSecret}
                    onChange={(e) => setAniListClientSecret(e.target.value.trim())}
                    placeholder="••••••••••••••••"
                    className="w-full rounded-lg border border-slate-200 dark:border-white/10 bg-white dark:bg-[#0d111a] px-3 py-1.5 text-xs font-mono outline-none focus:border-orange-500"
                  />
                </div>

                <div className="space-y-1">
                  <label className="text-[11px] font-medium text-slate-600 dark:text-slate-400">
                    Custom Redirect URI Override (Optional)
                  </label>
                  <input
                    type="text"
                    value={anilistRedirectUri}
                    onChange={(e) => setAniListRedirectUri(e.target.value.trim())}
                    placeholder="anitrack://oauth/anilist/callback"
                    className="w-full rounded-lg border border-slate-200 dark:border-white/10 bg-white dark:bg-[#0d111a] px-3 py-1.5 text-xs font-mono outline-none focus:border-orange-500"
                  />
                </div>

                <div className="space-y-1 pt-0.5">
                  <span className="text-[10px] text-slate-500 dark:text-slate-400 block">
                    Callback URIs (Register in AniList Developer Client):
                  </span>
                  <div className="text-[10px] font-mono bg-slate-100 dark:bg-white/5 px-2 py-1 rounded truncate select-all text-slate-600 dark:text-slate-400">
                    App: {anilistRedirectUri || 'anitrack://oauth/anilist/callback'}
                  </div>
                  <div className="text-[10px] font-mono bg-slate-100 dark:bg-white/5 px-2 py-1 rounded truncate select-all text-slate-600 dark:text-slate-400">
                    Web: {`${getApiOrigin()}/api/v1/auth/oauth/anilist/callback`}
                  </div>
                </div>
              </div>

              {/* Google OAuth Panel */}
              <div className="rounded-xl border border-slate-200 dark:border-white/10 bg-slate-50/50 dark:bg-white/[0.02] p-4 space-y-3">
                <div className="flex items-center justify-between gap-2">
                  <div className="flex items-center gap-2">
                    <span className="text-xs font-bold text-slate-900 dark:text-white">Google OAuth</span>
                    <span
                      className={`text-[10px] px-1.5 py-0.5 rounded font-mono font-semibold ${
                        googleEnabled
                          ? 'bg-emerald-500/10 text-emerald-600 dark:text-emerald-400'
                          : 'bg-slate-200/70 dark:bg-white/10 text-slate-500 dark:text-slate-400'
                      }`}
                    >
                      {googleEnabled ? 'ENABLED' : 'DISABLED'}
                    </span>
                  </div>
                  <SettingSwitch
                    checked={googleEnabled}
                    onChange={() => setGoogleEnabled((prev) => !prev)}
                    disabled={!canWriteSettings}
                    ariaLabel="Toggle Google OAuth"
                    inactiveClassName="bg-slate-200 dark:bg-white/10"
                  />
                </div>

                <div className="space-y-1">
                  <label className="text-[11px] font-medium text-slate-600 dark:text-slate-400">
                    Google Client ID
                  </label>
                  <input
                    type="text"
                    value={googleClientId}
                    onChange={(e) => setGoogleClientId(e.target.value.trim())}
                    placeholder="xxxx.apps.googleusercontent.com"
                    className="w-full rounded-lg border border-slate-200 dark:border-white/10 bg-white dark:bg-[#0d111a] px-3 py-1.5 text-xs font-mono outline-none focus:border-orange-500"
                  />
                </div>

                <div className="space-y-1">
                  <div className="flex items-center justify-between">
                    <label className="text-[11px] font-medium text-slate-600 dark:text-slate-400">
                      Google Client Secret
                    </label>
                    <button
                      type="button"
                      onClick={() => setShowGoogleSecret((prev) => !prev)}
                      className="text-[10px] font-semibold text-orange-600 dark:text-orange-400 hover:underline cursor-pointer"
                    >
                      {showGoogleSecret ? 'Hide' : 'Show'}
                    </button>
                  </div>
                  <input
                    type={showGoogleSecret ? 'text' : 'password'}
                    value={googleClientSecret}
                    onChange={(e) => setGoogleClientSecret(e.target.value.trim())}
                    placeholder="••••••••••••••••"
                    className="w-full rounded-lg border border-slate-200 dark:border-white/10 bg-white dark:bg-[#0d111a] px-3 py-1.5 text-xs font-mono outline-none focus:border-orange-500"
                  />
                </div>

                <div className="space-y-1 pt-0.5">
                  <span className="text-[10px] text-slate-500 dark:text-slate-400 block">
                    Authorized Redirect URI (Add to Google Cloud Console):
                  </span>
                  <div className="text-[10px] font-mono bg-slate-100 dark:bg-white/5 px-2 py-1 rounded truncate select-all text-slate-600 dark:text-slate-400">
                    {`${getApiOrigin()}/api/v1/auth/oauth/google/callback`}
                  </div>
                </div>
              </div>

              {/* GitHub OAuth Panel */}
              <div className="rounded-xl border border-slate-200 dark:border-white/10 bg-slate-50/50 dark:bg-white/[0.02] p-4 space-y-3">
                <div className="flex items-center justify-between gap-2">
                  <div className="flex items-center gap-2">
                    <span className="text-xs font-bold text-slate-900 dark:text-white">GitHub OAuth</span>
                    <span
                      className={`text-[10px] px-1.5 py-0.5 rounded font-mono font-semibold ${
                        githubEnabled
                          ? 'bg-emerald-500/10 text-emerald-600 dark:text-emerald-400'
                          : 'bg-slate-200/70 dark:bg-white/10 text-slate-500 dark:text-slate-400'
                      }`}
                    >
                      {githubEnabled ? 'ENABLED' : 'DISABLED'}
                    </span>
                  </div>
                  <SettingSwitch
                    checked={githubEnabled}
                    onChange={() => setGithubEnabled((prev) => !prev)}
                    disabled={!canWriteSettings}
                    ariaLabel="Toggle GitHub OAuth"
                    inactiveClassName="bg-slate-200 dark:bg-white/10"
                  />
                </div>

                <div className="space-y-1">
                  <label className="text-[11px] font-medium text-slate-600 dark:text-slate-400">
                    GitHub Client ID
                  </label>
                  <input
                    type="text"
                    value={githubClientId}
                    onChange={(e) => setGithubClientId(e.target.value.trim())}
                    placeholder="e.g. Iv1.1234567890abcdef"
                    className="w-full rounded-lg border border-slate-200 dark:border-white/10 bg-white dark:bg-[#0d111a] px-3 py-1.5 text-xs font-mono outline-none focus:border-orange-500"
                  />
                </div>

                <div className="space-y-1">
                  <div className="flex items-center justify-between">
                    <label className="text-[11px] font-medium text-slate-600 dark:text-slate-400">
                      GitHub Client Secret
                    </label>
                    <button
                      type="button"
                      onClick={() => setShowGithubSecret((prev) => !prev)}
                      className="text-[10px] font-semibold text-orange-600 dark:text-orange-400 hover:underline cursor-pointer"
                    >
                      {showGithubSecret ? 'Hide' : 'Show'}
                    </button>
                  </div>
                  <input
                    type={showGithubSecret ? 'text' : 'password'}
                    value={githubClientSecret}
                    onChange={(e) => setGithubClientSecret(e.target.value.trim())}
                    placeholder="••••••••••••••••"
                    className="w-full rounded-lg border border-slate-200 dark:border-white/10 bg-white dark:bg-[#0d111a] px-3 py-1.5 text-xs font-mono outline-none focus:border-orange-500"
                  />
                </div>

                <div className="space-y-1 pt-0.5">
                  <span className="text-[10px] text-slate-500 dark:text-slate-400 block">
                    Authorization Callback URL (Add to GitHub Developer Settings):
                  </span>
                  <div className="text-[10px] font-mono bg-slate-100 dark:bg-white/5 px-2 py-1 rounded truncate select-all text-slate-600 dark:text-slate-400">
                    {`${getApiOrigin()}/api/v1/auth/oauth/github/callback`}
                  </div>
                </div>
              </div>

              {/* Discord OAuth Panel */}
              <div className="rounded-xl border border-slate-200 dark:border-white/10 bg-slate-50/50 dark:bg-white/[0.02] p-4 space-y-3">
                <div className="flex items-center justify-between gap-2">
                  <div className="flex items-center gap-2">
                    <span className="text-xs font-bold text-slate-900 dark:text-white">Discord OAuth</span>
                    <span
                      className={`text-[10px] px-1.5 py-0.5 rounded font-mono font-semibold ${
                        discordEnabled
                          ? 'bg-emerald-500/10 text-emerald-600 dark:text-emerald-400'
                          : 'bg-slate-200/70 dark:bg-white/10 text-slate-500 dark:text-slate-400'
                      }`}
                    >
                      {discordEnabled ? 'ENABLED' : 'DISABLED'}
                    </span>
                  </div>
                  <SettingSwitch
                    checked={discordEnabled}
                    onChange={() => setDiscordEnabled((prev) => !prev)}
                    disabled={!canWriteSettings}
                    ariaLabel="Toggle Discord OAuth"
                    inactiveClassName="bg-slate-200 dark:bg-white/10"
                  />
                </div>

                <div className="space-y-1">
                  <label className="text-[11px] font-medium text-slate-600 dark:text-slate-400">
                    Discord Application / Client ID
                  </label>
                  <input
                    type="text"
                    value={discordClientId}
                    onChange={(e) => setDiscordClientId(e.target.value.trim())}
                    placeholder="e.g. 112233445566778899"
                    className="w-full rounded-lg border border-slate-200 dark:border-white/10 bg-white dark:bg-[#0d111a] px-3 py-1.5 text-xs font-mono outline-none focus:border-orange-500"
                  />
                </div>

                <div className="space-y-1">
                  <div className="flex items-center justify-between">
                    <label className="text-[11px] font-medium text-slate-600 dark:text-slate-400">
                      Discord Client Secret
                    </label>
                    <button
                      type="button"
                      onClick={() => setShowDiscordSecret((prev) => !prev)}
                      className="text-[10px] font-semibold text-orange-600 dark:text-orange-400 hover:underline cursor-pointer"
                    >
                      {showDiscordSecret ? 'Hide' : 'Show'}
                    </button>
                  </div>
                  <input
                    type={showDiscordSecret ? 'text' : 'password'}
                    value={discordClientSecret}
                    onChange={(e) => setDiscordClientSecret(e.target.value.trim())}
                    placeholder="••••••••••••••••"
                    className="w-full rounded-lg border border-slate-200 dark:border-white/10 bg-white dark:bg-[#0d111a] px-3 py-1.5 text-xs font-mono outline-none focus:border-orange-500"
                  />
                </div>

                <div className="space-y-1 pt-0.5">
                  <span className="text-[10px] text-slate-500 dark:text-slate-400 block">
                    Redirect URI (Add to Discord Developer Portal):
                  </span>
                  <div className="text-[10px] font-mono bg-slate-100 dark:bg-white/5 px-2 py-1 rounded truncate select-all text-slate-600 dark:text-slate-400">
                    {`${getApiOrigin()}/api/v1/auth/oauth/discord/callback`}
                  </div>
                </div>
              </div>
            </div>
          </div>

          {/* Admin Session Security & Concurrent Login Lock */}
          <div className="rounded-xl border border-slate-200 dark:border-white/10 bg-white dark:bg-[#141b29] p-5 shadow-xs space-y-4">
            <div className="flex flex-col sm:flex-row sm:items-center justify-between gap-3 pb-3 border-b border-slate-100 dark:border-white/5">
              <div className="space-y-1">
                <div className="flex items-center gap-2">
                  <IconLock className="h-4 w-4 text-orange-500" />
                  <h3 className="text-sm font-semibold text-slate-900 dark:text-white">
                    Admin Session Security &amp; Concurrent Login Lock
                  </h3>
                  <span
                    className={`px-2 py-0.5 rounded text-[10px] font-mono font-bold uppercase tracking-wider ${
                      adminMaxConcurrentSessions === 1
                        ? 'bg-orange-500/10 text-orange-600 dark:text-orange-400 border border-orange-500/20'
                        : 'bg-blue-500/10 text-blue-600 dark:text-blue-400 border border-blue-500/20'
                    }`}
                  >
                    {adminMaxConcurrentSessions === 1
                      ? 'Single Login Lock (Strict)'
                      : `Multi-Session (${adminMaxConcurrentSessions} Max)`}
                  </span>
                </div>
                <p className="text-[11px] text-slate-500 dark:text-slate-400">
                  Configure maximum simultaneous active logins per administrative staff account.
                  When set to 1, any new login from another browser or device immediately revokes older sessions.
                </p>
              </div>

              <AppButton
                variant="primary"
                size="sm"
                leftIcon={<IconCheck className="h-3.5 w-3.5" />}
                isLoading={saveAuthSecurityMut.isPending}
                disabled={!canWriteSettings}
                onClick={handleSaveAuthSecurity}
                className="self-start sm:self-auto shrink-0"
              >
                Save Policy
              </AppButton>
            </div>

            <div className="grid grid-cols-1 md:grid-cols-2 gap-4 items-center">
              <div>
                <label className="text-xs font-medium text-slate-700 dark:text-slate-300 block mb-2">
                  Maximum Concurrent Admin Sessions:
                </label>
                <div className="grid grid-cols-5 gap-2">
                  {[1, 2, 3, 4, 5].map((val) => {
                    const isSelected = adminMaxConcurrentSessions === val;
                    return (
                      <button
                        key={val}
                        type="button"
                        onClick={() => setAdminMaxConcurrentSessions(val)}
                        className={`py-2 px-3 rounded-lg text-xs font-bold transition flex flex-col items-center justify-center gap-1 border cursor-pointer ${
                          isSelected
                            ? 'bg-orange-600 text-white border-orange-600 shadow-xs'
                            : 'bg-slate-50 dark:bg-white/[0.03] text-slate-700 dark:text-slate-300 border-slate-200 dark:border-white/10 hover:border-orange-500/40'
                        }`}
                      >
                        <span className="text-sm font-mono">{val}</span>
                        <span className="text-[9px] font-sans font-normal opacity-80">
                          {val === 1 ? 'Strict Lock' : `${val} Sessions`}
                        </span>
                      </button>
                    );
                  })}
                </div>
              </div>

              <div className="rounded-lg bg-slate-50 dark:bg-white/[0.02] border border-slate-200/80 dark:border-white/[0.06] p-3 text-xs space-y-1.5">
                <div className="font-semibold text-slate-800 dark:text-slate-200 flex items-center gap-1.5">
                  <IconShield className="h-3.5 w-3.5 text-orange-500" />
                  <span>Enforcement Behavior</span>
                </div>
                <p className="text-[11px] text-slate-500 dark:text-slate-400">
                  {adminMaxConcurrentSessions === 1
                    ? 'Strict Single Login: An administrator can only be signed in on one browser/device at a time. Signing in elsewhere terminates the previous session immediately.'
                    : `Permissive Concurrency: An administrator can maintain up to ${adminMaxConcurrentSessions} concurrent sessions. On the ${adminMaxConcurrentSessions + 1}th login, the oldest active session is automatically revoked.`}
                </p>
                <p className="text-[10px] text-slate-400 font-mono">
                  Applies to: super_admin, admin, moderator, catalog_editor, analyst. Regular members are not restricted.
                </p>
              </div>
            </div>
          </div>

          {/* Enterprise 2-Step Verification (MFA / 2FA) & Recovery Credentials */}
          <div className="rounded-xl border border-slate-200 dark:border-white/10 bg-white dark:bg-[#141b29] p-5 shadow-xs space-y-4">
            <div className="flex flex-col sm:flex-row sm:items-center justify-between gap-3 pb-3 border-b border-slate-100 dark:border-white/5">
              <div className="space-y-1">
                <div className="flex items-center gap-2">
                  <IconShield className="h-4 w-4 text-orange-500" />
                  <h3 className="text-sm font-semibold text-slate-900 dark:text-white">
                    Two-Step Verification (2FA / MFA) &amp; Disaster Recovery
                  </h3>
                  {twoFactorQuery.isLoading ? (
                    <span className="inline-flex items-center gap-1 px-2 py-0.5 rounded text-[10px] font-mono font-medium text-slate-400 bg-slate-500/10 border border-slate-500/20">
                      <IconRefresh className="h-2.5 w-2.5 animate-spin text-orange-500" /> Syncing...
                    </span>
                  ) : twoFactorQuery.isError ? (
                    <span className="inline-flex items-center gap-1 px-2 py-0.5 rounded text-[10px] font-mono font-medium text-rose-500 bg-rose-500/10 border border-rose-500/20">
                      <IconAlertTriangle className="h-2.5 w-2.5" /> Sync Error
                    </span>
                  ) : (
                    <span
                      className={`px-2 py-0.5 rounded text-[10px] font-mono font-bold uppercase tracking-wider ${
                        twoFactorQuery.data?.is_two_factor_enabled
                          ? 'bg-emerald-500/10 text-emerald-600 dark:text-emerald-400 border border-emerald-500/20'
                          : 'bg-slate-500/10 text-slate-600 dark:text-slate-400 border border-slate-500/20'
                      }`}
                    >
                      {twoFactorQuery.data?.is_two_factor_enabled ? 'Active / Protected' : 'Not Configured'}
                    </span>
                  )}
                </div>
                <p className="text-[11px] text-slate-500 dark:text-slate-400">
                  Enforce RFC 6238 TOTP authenticator protection with single-use replay prevention and emergency backup recovery codes.
                </p>
              </div>

              <div className="flex items-center gap-2">
                {twoFactorQuery.isLoading ? (
                  <div className="h-8 w-28 rounded-lg bg-slate-100 dark:bg-white/5 animate-pulse" />
                ) : twoFactorQuery.data?.is_two_factor_enabled ? (
                  <>
                    <button
                      type="button"
                      disabled={regenerateRecoveryMut.isPending}
                      onClick={async () => {
                        const ok = await confirm({
                          title: 'Regenerate Emergency Recovery Codes?',
                          message:
                            'This will invalidate all current recovery codes and issue 10 new single-use codes.',
                          confirmLabel: 'Regenerate Codes',
                          variant: 'warning',
                        });
                        if (ok) {
                          regenerateRecoveryMut.mutate();
                        }
                      }}
                      className="inline-flex items-center gap-1.5 px-3 py-1.5 rounded-lg border border-slate-200 dark:border-white/10 hover:bg-slate-50 dark:hover:bg-white/[0.04] text-xs font-semibold text-slate-700 dark:text-slate-300 transition cursor-pointer"
                    >
                      <IconRefresh className="h-3.5 w-3.5" />
                      <span>Regenerate Codes</span>
                    </button>
                    <button
                      type="button"
                      onClick={() => {
                        setDisable2faPassword('');
                        setDisable2faCode('');
                        setDisable2faModalOpen(true);
                      }}
                      className="inline-flex items-center gap-1.5 px-3 py-1.5 rounded-lg border border-rose-500/30 bg-rose-500/10 hover:bg-rose-500/20 text-rose-600 dark:text-rose-400 text-xs font-semibold transition cursor-pointer"
                    >
                      <IconLock className="h-3.5 w-3.5" />
                      <span>Disable 2FA</span>
                    </button>
                  </>
                ) : (
                  <button
                    type="button"
                    disabled={setup2faMut.isPending}
                    onClick={() => setup2faMut.mutate()}
                    className="inline-flex items-center gap-1.5 px-3 py-1.5 rounded-lg bg-orange-600 hover:bg-orange-500 text-white text-xs font-semibold shadow-xs transition disabled:opacity-50 cursor-pointer"
                  >
                    <IconKey className="h-3.5 w-3.5" />
                    <span>{setup2faMut.isPending ? 'Generating Secret...' : 'Enable 2FA Authenticator'}</span>
                  </button>
                )}
              </div>
            </div>

            <div className="grid grid-cols-1 md:grid-cols-3 gap-4">
              <div className="rounded-lg bg-slate-50 dark:bg-white/[0.02] border border-slate-200/80 dark:border-white/[0.06] p-3 space-y-1.5">
                <div className="text-[11px] font-semibold uppercase tracking-wider text-slate-500">
                  Primary Authenticator
                </div>
                <div className="flex items-center gap-2 text-sm font-semibold text-slate-800 dark:text-slate-200">
                  <IconKey className="h-4 w-4 text-orange-500" />
                  <span>
                    {twoFactorQuery.data?.is_two_factor_enabled
                      ? 'TOTP App (RFC 6238)'
                      : 'None configured'}
                  </span>
                </div>
                <p className="text-[10px] text-slate-400">
                  Google Authenticator, Microsoft Authenticator, Bitwarden, or 1Password.
                </p>
              </div>

              <div className="rounded-lg bg-slate-50 dark:bg-white/[0.02] border border-slate-200/80 dark:border-white/[0.06] p-3 space-y-1.5">
                <div className="text-[11px] font-semibold uppercase tracking-wider text-slate-500">
                  Backup Recovery Codes
                </div>
                <div className="flex items-center gap-2 text-sm font-semibold text-slate-800 dark:text-slate-200">
                  <span className="font-mono text-orange-500 font-bold">
                    {twoFactorQuery.data?.recovery_codes_remaining ?? 0}
                  </span>
                  <span>codes remaining</span>
                </div>
                <p className="text-[10px] text-slate-400">
                  Single-use CSPRNG emergency bypass keys with SHA-256 hash storage.
                </p>
              </div>

              <div className="rounded-lg bg-slate-50 dark:bg-white/[0.02] border border-slate-200/80 dark:border-white/[0.06] p-3 space-y-1.5">
                <div className="text-[11px] font-semibold uppercase tracking-wider text-slate-500">
                  Disaster Rescue Fallbacks
                </div>
                <div className="text-xs font-medium text-slate-700 dark:text-slate-300">
                  Super Admin Console &amp; Server CLI
                </div>
                <p className="text-[10px] text-slate-400 font-mono">
                  python -m scripts.reset_2fa --status
                </p>
              </div>
            </div>
          </div>

          {/* 2FA Enrollment & Recovery Codes Modal */}
          {twoFactorModalOpen && (
            <div className="fixed inset-0 z-50 flex items-center justify-center p-4 bg-black/60 backdrop-blur-xs">
              <div className="glass-surface-overlay w-full max-w-lg rounded-2xl border border-slate-200/80 dark:border-white/10 p-6 space-y-5 animate-in fade-in zoom-in-95">
                <div className="flex items-center justify-between pb-3 border-b border-slate-100 dark:border-white/5">
                  <div className="flex items-center gap-2">
                    <IconShield className="h-5 w-5 text-orange-500" />
                    <h3 className="text-base font-bold text-slate-900 dark:text-white">
                      {twoFactorBackupCodes.length > 0
                        ? 'Emergency Backup Recovery Codes'
                        : 'Set Up Authenticator App (2FA)'}
                    </h3>
                  </div>
                  <button
                    type="button"
                    onClick={() => {
                      setTwoFactorModalOpen(false);
                      setTwoFactorSetupData(null);
                      setTwoFactorBackupCodes([]);
                      setTwoFactorEnrollCode('');
                      qc.invalidateQueries({ queryKey: ['admin-2fa-status'] });
                    }}
                    className="p-1 rounded-lg text-slate-400 hover:text-slate-600 dark:hover:text-slate-200 transition"
                  >
                    <IconX className="h-5 w-5" />
                  </button>
                </div>

                {twoFactorBackupCodes.length > 0 ? (
                  /* Step 2/3: Recovery codes display */
                  <div className="space-y-4">
                    <div className="rounded-xl border border-amber-500/30 bg-amber-500/10 p-3 text-xs text-amber-700 dark:text-amber-300 leading-relaxed">
                      <strong>Save these recovery codes immediately.</strong> Each code can be used exactly once to access your account if you lose your phone or authenticator app. They will not be displayed again.
                    </div>

                    <div className="grid grid-cols-2 gap-2 p-3 rounded-xl bg-slate-50 dark:bg-white/[0.03] border border-slate-200 dark:border-white/10 font-mono text-xs font-semibold text-slate-800 dark:text-slate-200">
                      {twoFactorBackupCodes.map((code, idx) => (
                        <div key={idx} className="flex items-center gap-2 py-1 px-2 rounded bg-white dark:bg-white/[0.04] border border-slate-200/60 dark:border-white/5">
                          <span className="text-[10px] text-slate-400 w-4">{idx + 1}.</span>
                          <span className="tracking-wider">{code}</span>
                        </div>
                      ))}
                    </div>

                    <div className="flex items-center justify-between gap-3 pt-2">
                      <div className="flex items-center gap-2">
                        <button
                          type="button"
                          onClick={() => {
                            navigator.clipboard.writeText(twoFactorBackupCodes.join('\n'));
                            setCopiedBackupCodes(true);
                            setTimeout(() => setCopiedBackupCodes(false), 2000);
                          }}
                          className="inline-flex items-center gap-1.5 px-3 py-2 rounded-xl border border-slate-200 dark:border-white/10 hover:bg-slate-50 dark:hover:bg-white/[0.04] text-xs font-semibold text-slate-700 dark:text-slate-300 transition cursor-pointer"
                        >
                          <IconCopy className="h-4 w-4" />
                          <span>{copiedBackupCodes ? 'Copied to Clipboard!' : 'Copy All Codes'}</span>
                        </button>
                        <button
                          type="button"
                          onClick={() => downloadBackupCodes(twoFactorBackupCodes)}
                          className="inline-flex items-center gap-1.5 px-3 py-2 rounded-xl border border-slate-200 dark:border-white/10 hover:bg-slate-50 dark:hover:bg-white/[0.04] text-xs font-semibold text-slate-700 dark:text-slate-300 transition cursor-pointer"
                        >
                          <IconDownload className="h-4 w-4" />
                          <span>Download .txt</span>
                        </button>
                      </div>

                      <button
                        type="button"
                        onClick={() => {
                          setTwoFactorModalOpen(false);
                          setTwoFactorSetupData(null);
                          setTwoFactorBackupCodes([]);
                          setTwoFactorEnrollCode('');
                          qc.invalidateQueries({ queryKey: ['admin-2fa-status'] });
                        }}
                        className="px-4 py-2 rounded-xl bg-orange-600 hover:bg-orange-500 text-white text-xs font-semibold shadow-xs transition"
                      >
                        I Have Stored These Codes
                      </button>
                    </div>
                  </div>
                ) : twoFactorSetupData ? (
                  /* Step 1: Scan QR and confirm */
                  <div className="space-y-4">
                    <p className="text-xs text-slate-600 dark:text-slate-400 leading-relaxed">
                      Open your authenticator app (such as Google Authenticator, Microsoft Authenticator, or Bitwarden) and scan the QR code below:
                    </p>

                    <div className="flex flex-col sm:flex-row items-center gap-5 p-4 rounded-xl bg-slate-50 dark:bg-white/[0.03] border border-slate-200 dark:border-white/10">
                      <div className="p-2 rounded-xl bg-white shadow-xs shrink-0">
                        <img
                          src={twoFactorSetupData.qr_code_data_uri}
                          alt="TOTP QR Code"
                          className="w-36 h-36"
                        />
                      </div>

                      <div className="space-y-2 text-xs">
                        <div className="font-semibold text-slate-700 dark:text-slate-300">
                          Cannot scan the barcode?
                        </div>
                        <p className="text-[11px] text-slate-500">
                          Enter this key into your app manually:
                        </p>
                        <div className="flex items-center gap-2">
                          <code className="px-2.5 py-1.5 rounded-lg bg-white dark:bg-slate-800 border border-slate-200 dark:border-white/10 font-mono font-bold text-xs text-orange-600 dark:text-orange-400 tracking-wider break-all select-all">
                            {twoFactorSetupData.secret}
                          </code>
                          <button
                            type="button"
                            onClick={() => {
                              navigator.clipboard.writeText(twoFactorSetupData.secret);
                              setCopiedSecretKey(true);
                              setTimeout(() => setCopiedSecretKey(false), 2000);
                            }}
                            className="p-1.5 rounded-lg border border-slate-200 dark:border-white/10 hover:bg-slate-100 dark:hover:bg-white/[0.06] text-slate-600 dark:text-slate-300"
                            title="Copy Secret"
                          >
                            <IconCopy className="h-4 w-4" />
                          </button>
                        </div>
                        {copiedSecretKey && (
                          <span className="text-[10px] text-emerald-600 dark:text-emerald-400 block font-medium">
                            Secret key copied!
                          </span>
                        )}
                      </div>
                    </div>

                    <div className="space-y-1.5">
                      <label className="text-xs font-semibold uppercase tracking-wider text-slate-500 dark:text-slate-400">
                        Enter 6-digit confirmation code:
                      </label>
                      <input
                        type="text"
                        autoFocus
                        maxLength={6}
                        placeholder="000000"
                        value={twoFactorEnrollCode}
                        onChange={(e) => setTwoFactorEnrollCode(e.target.value.trim())}
                        className="w-full text-center tracking-[0.4em] font-mono text-xl py-2.5 rounded-xl border border-slate-200 dark:border-white/10 bg-slate-50 dark:bg-white/[0.03] text-slate-900 dark:text-slate-100 placeholder:text-slate-400 outline-none focus:border-orange-500 focus:ring-2 focus:ring-orange-500/20 font-bold"
                      />
                    </div>

                    <div className="flex items-center justify-end gap-2 pt-2">
                      <button
                        type="button"
                        onClick={() => {
                          setTwoFactorModalOpen(false);
                          setTwoFactorSetupData(null);
                          setTwoFactorBackupCodes([]);
                          setTwoFactorEnrollCode('');
                        }}
                        className="px-3.5 py-2 rounded-xl text-xs font-semibold text-slate-600 dark:text-slate-400 hover:text-slate-900 dark:hover:text-slate-200 transition"
                      >
                        Cancel
                      </button>
                      <button
                        type="button"
                        disabled={twoFactorEnrollCode.length !== 6 || confirm2faMut.isPending}
                        onClick={() => confirm2faMut.mutate(twoFactorEnrollCode)}
                        className="inline-flex items-center gap-1.5 px-4 py-2 rounded-xl bg-orange-600 hover:bg-orange-500 disabled:opacity-50 text-white text-xs font-semibold shadow-xs transition"
                      >
                        <IconCheck className="h-4 w-4" />
                        <span>{confirm2faMut.isPending ? 'Verifying Code...' : 'Activate 2FA'}</span>
                      </button>
                    </div>
                  </div>
                ) : null}
              </div>
            </div>
          )}

          {/* Disable 2FA Modal */}
          {disable2faModalOpen && (
            <div className="fixed inset-0 z-50 flex items-center justify-center p-4 bg-black/60 backdrop-blur-xs">
              <div className="glass-surface-overlay w-full max-w-md rounded-2xl border border-slate-200/80 dark:border-white/10 p-6 space-y-4 animate-in fade-in zoom-in-95">
                <div className="flex items-center justify-between pb-3 border-b border-slate-100 dark:border-white/5">
                  <div className="flex items-center gap-2">
                    <IconAlertTriangle className="h-5 w-5 text-rose-500" />
                    <h3 className="text-base font-bold text-slate-900 dark:text-white">
                      Disable Two-Factor Authentication
                    </h3>
                  </div>
                  <button
                    type="button"
                    onClick={() => setDisable2faModalOpen(false)}
                    className="p-1 rounded-lg text-slate-400 hover:text-slate-600 dark:hover:text-slate-200 transition"
                  >
                    <IconX className="h-5 w-5" />
                  </button>
                </div>

                <p className="text-xs text-slate-600 dark:text-slate-400 leading-relaxed">
                  Disabling 2FA reduces account security. For protection, confirm your account password and a current authenticator or recovery code.
                </p>

                <div className="space-y-3">
                  <div>
                    <label className="text-xs font-medium text-slate-600 dark:text-slate-400 block mb-1">
                      Account Password:
                    </label>
                    <input
                      type="password"
                      value={disable2faPassword}
                      onChange={(e) => setDisable2faPassword(e.target.value)}
                      placeholder="••••••••••••"
                      className="w-full text-sm py-2 px-3 rounded-xl border border-slate-200 dark:border-white/10 bg-slate-50 dark:bg-white/[0.03] text-slate-900 dark:text-slate-100 outline-none focus:border-orange-500 transition"
                    />
                  </div>

                  <div>
                    <label className="text-xs font-medium text-slate-600 dark:text-slate-400 block mb-1">
                      6-Digit TOTP or Backup Code:
                    </label>
                    <input
                      type="text"
                      value={disable2faCode}
                      onChange={(e) => setDisable2faCode(e.target.value.trim())}
                      placeholder="000000 or XXXXX-XXXXX"
                      className="w-full font-mono text-sm py-2 px-3 rounded-xl border border-slate-200 dark:border-white/10 bg-slate-50 dark:bg-white/[0.03] text-slate-900 dark:text-slate-100 outline-none focus:border-orange-500 transition"
                    />
                  </div>
                </div>

                <div className="flex items-center justify-end gap-2 pt-2">
                  <button
                    type="button"
                    onClick={() => setDisable2faModalOpen(false)}
                    className="px-3.5 py-2 rounded-xl text-xs font-semibold text-slate-600 dark:text-slate-400 hover:text-slate-900 dark:hover:text-slate-200 transition"
                  >
                    Cancel
                  </button>
                  <button
                    type="button"
                    disabled={!disable2faPassword || !disable2faCode || disable2faMut.isPending}
                    onClick={() =>
                      disable2faMut.mutate({ password: disable2faPassword, code: disable2faCode })
                    }
                    className="inline-flex items-center gap-1.5 px-4 py-2 rounded-xl bg-rose-600 hover:bg-rose-500 disabled:opacity-50 text-white text-xs font-semibold shadow-xs transition"
                  >
                    <IconCheck className="h-4 w-4" />
                    <span>{disable2faMut.isPending ? 'Verifying...' : 'Turn Off 2FA'}</span>
                  </button>
                </div>
              </div>
            </div>
          )}

          {/* Remembered Trusted Devices Card */}
          <div className="rounded-xl border border-slate-200 dark:border-white/10 bg-white dark:bg-[#141b29] p-5 space-y-4 shadow-xs">
            <div className="flex flex-col sm:flex-row sm:items-center justify-between gap-3 pb-3 border-b border-slate-100 dark:border-white/5">
              <div>
                <h3 className="text-sm font-semibold flex items-center gap-2">
                  <IconSmartphone className="h-4 w-4 text-orange-500" />
                  Remembered Trusted Devices
                </h3>
                <p className="text-[11px] text-slate-500 dark:text-slate-400 mt-0.5">
                  Devices that bypass the 2FA code prompt for 30 days. High-privilege operations still enforce step-up authentication.
                </p>
              </div>
              {trustedDevicesQuery.data && trustedDevicesQuery.data.length > 0 && (
                <button
                  type="button"
                  onClick={() => revokeAllDevicesMut.mutate()}
                  disabled={revokeAllDevicesMut.isPending}
                  className="inline-flex items-center gap-1.5 px-3 py-1.5 rounded-lg border border-rose-500/30 text-rose-600 dark:text-rose-400 hover:bg-rose-500/10 text-xs font-medium transition disabled:opacity-50"
                >
                  <IconTrash className="h-3.5 w-3.5" />
                  <span>{revokeAllDevicesMut.isPending ? 'Revoking...' : 'Revoke All Devices'}</span>
                </button>
              )}
            </div>

            {trustedDevicesQuery.isLoading ? (
              <div className="py-6 text-center text-xs text-slate-400 animate-pulse">
                Loading remembered devices...
              </div>
            ) : trustedDevicesQuery.data && trustedDevicesQuery.data.length > 0 ? (
              <div className="divide-y divide-slate-100 dark:divide-white/5">
                {trustedDevicesQuery.data.map((device) => (
                  <div key={device.id} className="py-3 flex items-center justify-between gap-4 first:pt-0 last:pb-0">
                    <div className="flex items-center gap-3 min-w-0">
                      <div className="h-8 w-8 rounded-lg bg-orange-500/10 text-orange-600 dark:text-orange-400 flex items-center justify-center shrink-0">
                        <IconSmartphone className="h-4 w-4" />
                      </div>
                      <div className="min-w-0">
                        <div className="flex items-center gap-2">
                          <span className="text-xs font-semibold text-slate-800 dark:text-slate-200 truncate">
                            {device.device_name}
                          </span>
                          {device.is_current && (
                            <span className="text-[10px] font-medium px-2 py-0.5 rounded-full bg-emerald-500/15 text-emerald-600 dark:text-emerald-400 border border-emerald-500/20">
                              Current Device
                            </span>
                          )}
                        </div>
                        <div className="text-[11px] text-slate-400 mt-0.5 flex items-center gap-2">
                          <span>Last active: {new Date(device.last_used_at).toLocaleDateString()}</span>
                          {device.ip_address && (
                            <>
                              <span>•</span>
                              <span className="font-mono text-[10px]">{device.ip_address}</span>
                            </>
                          )}
                        </div>
                      </div>
                    </div>

                    <button
                      type="button"
                      onClick={() => revokeDeviceMut.mutate(device.id)}
                      disabled={revokeDeviceMut.isPending}
                      className="px-2.5 py-1 text-xs text-slate-500 hover:text-rose-600 dark:hover:text-rose-400 hover:bg-rose-500/10 rounded-md transition font-medium disabled:opacity-50"
                    >
                      Revoke
                    </button>
                  </div>
                ))}
              </div>
            ) : (
              <div className="py-6 text-center text-xs text-slate-500 dark:text-slate-400">
                No remembered devices. Sign in and check &quot;Remember this device for 30 days&quot; to bypass 2FA prompts on your trusted workstations.
              </div>
            )}
          </div>

          {/* Email OTP Verification & SMTP Gateway Card */}
          <div className="rounded-xl border border-slate-200 dark:border-white/10 bg-white dark:bg-[#141b29] p-5 space-y-5 shadow-xs">
              <div className="flex flex-col sm:flex-row sm:items-center justify-between gap-3 pb-3 border-b border-slate-100 dark:border-white/5">
                <div>
                  <h3 className="text-sm font-semibold flex items-center gap-2">
                    <IconMail className="h-4 w-4 text-orange-500" />
                    Email OTP Verification &amp; SMTP Gateway
                  </h3>
                  <p className="text-[11px] text-slate-500 dark:text-slate-400 mt-0.5">
                    Configure transactional SMTP delivery for sending 6-digit verification codes to users.
                  </p>
                </div>

                {/* Master OTP Enable Switch */}
                <div className="flex items-center gap-3">
                  <span className="text-xs font-medium text-slate-700 dark:text-slate-300">
                    Enable Email OTP
                  </span>
                  <SettingSwitch
                    checked={emailOtpEnabled}
                    onChange={() => setEmailOtpEnabled((prev) => !prev)}
                    disabled={!canWriteSettings}
                    ariaLabel="Enable Email OTP"
                    inactiveClassName="bg-slate-200 dark:bg-white/10"
                  />
                </div>
              </div>

              {/* Login Gate Switch Callout */}
              <div className="rounded-lg border border-slate-200 dark:border-white/10 bg-slate-50 dark:bg-white/[0.02] p-3.5 flex items-center justify-between gap-3">
                <div className="space-y-0.5">
                  <div className="text-xs font-semibold text-slate-800 dark:text-slate-200">
                    Require Verified Email for Account Login
                  </div>
                  <p className="text-[11px] text-slate-500 dark:text-slate-400 leading-relaxed">
                    When enabled, accounts that have not verified their email address will be rejected at login with a request to verify their OTP.
                  </p>
                </div>
                <SettingSwitch
                  checked={requireVerificationToLogin}
                  onChange={() => setRequireVerificationToLogin((prev) => !prev)}
                  disabled={!canWriteSettings}
                  ariaLabel="Require Verified Email for Account Login"
                  inactiveClassName="bg-slate-200 dark:bg-white/10"
                />
              </div>

              <div className="rounded-lg border border-slate-200 dark:border-white/10 bg-slate-50 dark:bg-white/[0.02] p-3.5 flex items-center justify-between gap-3">
                <div className="space-y-0.5">
                  <div className="text-xs font-semibold text-slate-800 dark:text-slate-200">
                    Allow Dev Simulation Fallback When SMTP Is Unconfigured
                  </div>
                  <p className="text-[11px] text-slate-500 dark:text-slate-400 leading-relaxed">
                    In development, simulate Email OTP delivery when no SMTP host is set; disable in strict production environments.
                  </p>
                </div>
                <SettingSwitch
                  checked={emailAllowDevSimulation}
                  onChange={() => setEmailAllowDevSimulation((prev) => !prev)}
                  disabled={!canWriteSettings}
                  ariaLabel="Allow Dev Simulation Fallback When SMTP Is Unconfigured"
                  inactiveClassName="bg-slate-200 dark:bg-white/10"
                />
              </div>

              {/* SMTP Quick Presets */}
              <div className="space-y-1.5">
                <label className="text-xs font-semibold text-slate-700 dark:text-slate-300">
                  Quick Provider Presets
                </label>
                <div className="flex flex-wrap gap-2">
                  <button
                    type="button"
                    onClick={() => {
                      setSmtpHost('smtp.gmail.com');
                      setSmtpPort(587);
                      setSmtpUseTls(true);
                      setSmtpUseSsl(false);
                      onToast('Applied Gmail preset. Note: Use a 16-character Google App Password.');
                    }}
                    className="px-2.5 py-1.5 rounded-md border border-slate-200 dark:border-white/10 hover:bg-slate-50 dark:hover:bg-white/5 text-xs text-slate-700 dark:text-slate-300 transition"
                  >
                    Google Gmail
                  </button>
                  <button
                    type="button"
                    onClick={() => {
                      setSmtpHost('smtp.resend.com');
                      setSmtpPort(587);
                      setSmtpUsername('resend');
                      setSmtpUseTls(true);
                      setSmtpUseSsl(false);
                      onToast('Applied Resend preset. Username set to resend.');
                    }}
                    className="px-2.5 py-1.5 rounded-md border border-slate-200 dark:border-white/10 hover:bg-slate-50 dark:hover:bg-white/5 text-xs text-slate-700 dark:text-slate-300 transition"
                  >
                    Resend
                  </button>
                  <button
                    type="button"
                    onClick={() => {
                      setSmtpHost('smtp.sendgrid.net');
                      setSmtpPort(587);
                      setSmtpUsername('apikey');
                      setSmtpUseTls(true);
                      setSmtpUseSsl(false);
                      onToast('Applied SendGrid preset. Username set to apikey.');
                    }}
                    className="px-2.5 py-1.5 rounded-md border border-slate-200 dark:border-white/10 hover:bg-slate-50 dark:hover:bg-white/5 text-xs text-slate-700 dark:text-slate-300 transition"
                  >
                    SendGrid
                  </button>
                  <button
                    type="button"
                    onClick={() => {
                      setSmtpHost('smtp.mailgun.org');
                      setSmtpPort(587);
                      setSmtpUseTls(true);
                      setSmtpUseSsl(false);
                      onToast('Applied Mailgun preset.');
                    }}
                    className="px-2.5 py-1.5 rounded-md border border-slate-200 dark:border-white/10 hover:bg-slate-50 dark:hover:bg-white/5 text-xs text-slate-700 dark:text-slate-300 transition"
                  >
                    Mailgun
                  </button>
                </div>
              </div>

              {/* SMTP Connection Parameters */}
              <div className="grid grid-cols-1 md:grid-cols-3 gap-4">
                <div className="md:col-span-2 space-y-1">
                  <label className="text-xs font-medium text-slate-700 dark:text-slate-300">
                    SMTP Host Server <span className="text-orange-500">*</span>
                  </label>
                  <input
                    type="text"
                    value={smtpHost}
                    onChange={(e) => setSmtpHost(e.target.value.trim())}
                    placeholder="e.g. smtp.gmail.com, smtp.resend.com"
                    className="w-full rounded-md border border-slate-200 dark:border-white/10 bg-slate-50 dark:bg-white/[0.03] px-3 py-2 text-xs font-mono outline-none focus:border-orange-500"
                  />
                </div>

                <div className="space-y-1">
                  <label className="text-xs font-medium text-slate-700 dark:text-slate-300">
                    Port <span className="text-orange-500">*</span>
                  </label>
                  <input
                    type="number"
                    value={smtpPort}
                    onChange={(e) => setSmtpPort(parseInt(e.target.value) || 587)}
                    placeholder="587"
                    className="w-full rounded-md border border-slate-200 dark:border-white/10 bg-slate-50 dark:bg-white/[0.03] px-3 py-2 text-xs font-mono outline-none focus:border-orange-500"
                  />
                </div>
              </div>

              <div className="grid grid-cols-1 md:grid-cols-2 gap-4">
                <div className="space-y-1">
                  <label className="text-xs font-medium text-slate-700 dark:text-slate-300">
                    SMTP Username
                  </label>
                  <input
                    type="text"
                    value={smtpUsername}
                    onChange={(e) => setSmtpUsername(e.target.value.trim())}
                    placeholder="Username or API Key"
                    className="w-full rounded-md border border-slate-200 dark:border-white/10 bg-slate-50 dark:bg-white/[0.03] px-3 py-2 text-xs font-mono outline-none focus:border-orange-500"
                  />
                </div>

                <div className="space-y-1">
                  <div className="flex items-center justify-between">
                    <label className="text-xs font-medium text-slate-700 dark:text-slate-300">
                      SMTP Password / Secret
                    </label>
                    <button
                      type="button"
                      onClick={() => setShowSmtpPassword((prev) => !prev)}
                      className="text-[10px] text-orange-600 dark:text-orange-400 hover:underline"
                    >
                      {showSmtpPassword ? 'Hide' : 'Show'}
                    </button>
                  </div>
                  <input
                    type={showSmtpPassword ? 'text' : 'password'}
                    value={smtpPassword}
                    onChange={(e) => setSmtpPassword(e.target.value.trim())}
                    placeholder="••••••••••••••••"
                    className="w-full rounded-md border border-slate-200 dark:border-white/10 bg-slate-50 dark:bg-white/[0.03] px-3 py-2 text-xs font-mono outline-none focus:border-orange-500"
                  />
                  <p className="text-[10px] text-slate-500 dark:text-slate-400">
                    Leave masked (••••) to keep existing password
                  </p>
                </div>
              </div>

              <div className="grid grid-cols-1 md:grid-cols-2 gap-4">
                <div className="space-y-1">
                  <label className="text-xs font-medium text-slate-700 dark:text-slate-300">
                    From Email Address
                  </label>
                  <input
                    type="email"
                    value={smtpFromEmail}
                    onChange={(e) => setSmtpFromEmail(e.target.value.trim())}
                    placeholder="e.g. noreply@yourdomain.com"
                    className="w-full rounded-md border border-slate-200 dark:border-white/10 bg-slate-50 dark:bg-white/[0.03] px-3 py-2 text-xs font-mono outline-none focus:border-orange-500"
                  />
                </div>

                <div className="space-y-1">
                  <label className="text-xs font-medium text-slate-700 dark:text-slate-300">
                    Sender Display Name
                  </label>
                  <input
                    type="text"
                    value={smtpFromName}
                    onChange={(e) => setSmtpFromName(e.target.value)}
                    placeholder="e.g. AniTrack Verification"
                    className="w-full rounded-md border border-slate-200 dark:border-white/10 bg-slate-50 dark:bg-white/[0.03] px-3 py-2 text-xs outline-none focus:border-orange-500"
                  />
                </div>
              </div>

              {/* Security & Tuning */}
              <div className="grid grid-cols-1 md:grid-cols-3 gap-4">
                <div className="space-y-1">
                  <label className="text-xs font-medium text-slate-700 dark:text-slate-300">
                    Encryption Protocol
                  </label>
                  <div className="flex gap-2">
                    <button
                      type="button"
                      onClick={() => {
                        setSmtpUseTls(true);
                        setSmtpUseSsl(false);
                      }}
                      className={`flex-1 py-1.5 rounded-md border text-xs font-semibold transition ${
                        smtpUseTls && !smtpUseSsl
                          ? 'border-orange-500 bg-orange-500/10 text-orange-600 dark:text-orange-400'
                          : 'border-slate-200 dark:border-white/10 text-slate-600 dark:text-slate-400'
                      }`}
                    >
                      STARTTLS (587)
                    </button>
                    <button
                      type="button"
                      onClick={() => {
                        setSmtpUseTls(false);
                        setSmtpUseSsl(true);
                      }}
                      className={`flex-1 py-1.5 rounded-md border text-xs font-semibold transition ${
                        smtpUseSsl
                          ? 'border-orange-500 bg-orange-500/10 text-orange-600 dark:text-orange-400'
                          : 'border-slate-200 dark:border-white/10 text-slate-600 dark:text-slate-400'
                      }`}
                    >
                      SSL / TLS (465)
                    </button>
                  </div>
                </div>

                <div className="space-y-1">
                  <label className="text-xs font-medium text-slate-700 dark:text-slate-300">
                    OTP Expiration (Minutes)
                  </label>
                  <input
                    type="number"
                    min={1}
                    max={60}
                    value={otpExpireMinutes}
                    onChange={(e) => setOtpExpireMinutes(Math.max(1, parseInt(e.target.value) || 10))}
                    className="w-full rounded-md border border-slate-200 dark:border-white/10 bg-slate-50 dark:bg-white/[0.03] px-3 py-2 text-xs font-mono outline-none focus:border-orange-500"
                  />
                </div>

                <div className="space-y-1">
                  <label className="text-xs font-medium text-slate-700 dark:text-slate-300">
                    Resend Cooldown (Seconds)
                  </label>
                  <input
                    type="number"
                    min={15}
                    max={300}
                    value={otpResendCooldownSeconds}
                    onChange={(e) => setOtpResendCooldownSeconds(Math.max(15, parseInt(e.target.value) || 60))}
                    className="w-full rounded-md border border-slate-200 dark:border-white/10 bg-slate-50 dark:bg-white/[0.03] px-3 py-2 text-xs font-mono outline-none focus:border-orange-500"
                  />
                </div>
              </div>

              {/* Real-time SMTP Diagnostic Sandbox */}
              <div className="rounded-xl border border-slate-200 dark:border-white/10 bg-slate-50 dark:bg-white/[0.02] p-4 space-y-3">
                <div className="flex items-center justify-between">
                  <span className="text-xs font-bold text-slate-800 dark:text-slate-200 uppercase tracking-wider flex items-center gap-1.5">
                    <IconZap className="h-3.5 w-3.5 text-orange-500" />
                    Live Email Delivery Test Sandbox
                  </span>
                  <span className="text-[10px] text-slate-500 dark:text-slate-400">
                    Dispatches a real HTML test verification email
                  </span>
                </div>

                <div className="flex flex-col sm:flex-row gap-2">
                  <input
                    type="email"
                    value={testEmailRecipient}
                    onChange={(e) => setTestEmailRecipient(e.target.value.trim())}
                    placeholder="Enter recipient email (e.g. admin@domain.com)"
                    className="flex-1 rounded-md border border-slate-200 dark:border-white/10 bg-white dark:bg-[#141b29] px-3 py-2 text-xs font-mono outline-none focus:border-orange-500"
                  />
                  <button
                    type="button"
                    disabled={testEmailMut.isPending || !testEmailRecipient}
                    onClick={() =>
                      testEmailMut.mutate({
                        to_email: testEmailRecipient,
                        smtp_config: {
                          smtp_host: smtpHost,
                          smtp_port: smtpPort,
                          smtp_username: smtpUsername,
                          smtp_password: smtpPassword,
                          smtp_from_email: smtpFromEmail,
                          smtp_from_name: smtpFromName,
                          smtp_use_tls: smtpUseTls,
                          smtp_use_ssl: smtpUseSsl,
                        },
                      })
                    }
                    className="inline-flex items-center justify-center gap-2 px-4 py-2 rounded-md bg-slate-900 dark:bg-white/10 hover:bg-slate-800 dark:hover:bg-white/15 text-white text-xs font-semibold transition disabled:opacity-50"
                  >
                    <IconSend className={`h-3.5 w-3.5 ${testEmailMut.isPending ? 'animate-pulse' : ''}`} />
                    <span>{testEmailMut.isPending ? 'Sending Probe...' : 'Send Test Verification Email'}</span>
                  </button>
                </div>

                {/* Diagnostic Result Banner */}
                {testEmailResult && (
                  <div
                    className={`rounded-lg border p-3.5 space-y-2.5 ${
                      testEmailResult.success
                        ? 'border-emerald-500/20 bg-emerald-500/5'
                        : 'border-red-500/20 bg-red-500/5'
                    }`}
                  >
                    <div className="flex items-center justify-between">
                      <div className="flex items-center gap-2">
                        {testEmailResult.success ? (
                          <IconCheckCircle className="h-4 w-4 text-emerald-500" />
                        ) : (
                          <IconXCircle className="h-4 w-4 text-red-500" />
                        )}
                        <span
                          className={`text-xs font-bold ${
                            testEmailResult.success
                              ? 'text-emerald-700 dark:text-emerald-400'
                              : 'text-red-700 dark:text-red-400'
                          }`}
                        >
                          {testEmailResult.message}
                        </span>
                      </div>
                      {testEmailResult.latency_ms != null && (
                        <span className="text-[11px] font-mono text-slate-500 dark:text-slate-400">
                          RTT: {testEmailResult.latency_ms} ms
                        </span>
                      )}
                    </div>

                    <div className="grid grid-cols-2 sm:grid-cols-4 gap-2 pt-1 text-[11px]">
                      <div className="flex items-center gap-1.5">
                        {testEmailResult.checks.endpoint_reachable ? (
                          <IconCheckCircle className="h-3.5 w-3.5 text-emerald-500 shrink-0" />
                        ) : (
                          <IconXCircle className="h-3.5 w-3.5 text-red-500 shrink-0" />
                        )}
                        <span>Endpoint Ping</span>
                      </div>

                      <div className="flex items-center gap-1.5">
                        {testEmailResult.checks.tls_negotiated ? (
                          <IconCheckCircle className="h-3.5 w-3.5 text-emerald-500 shrink-0" />
                        ) : (
                          <IconXCircle className="h-3.5 w-3.5 text-red-500 shrink-0" />
                        )}
                        <span>TLS Handshake</span>
                      </div>

                      <div className="flex items-center gap-1.5">
                        {testEmailResult.checks.auth_successful ? (
                          <IconCheckCircle className="h-3.5 w-3.5 text-emerald-500 shrink-0" />
                        ) : (
                          <IconXCircle className="h-3.5 w-3.5 text-red-500 shrink-0" />
                        )}
                        <span>SMTP Login</span>
                      </div>

                      <div className="flex items-center gap-1.5">
                        {testEmailResult.checks.message_sent ? (
                          <IconCheckCircle className="h-3.5 w-3.5 text-emerald-500 shrink-0" />
                        ) : (
                          <IconXCircle className="h-3.5 w-3.5 text-red-500 shrink-0" />
                        )}
                        <span>Message Sent</span>
                      </div>
                    </div>

                    {testEmailResult.error_detail && (
                      <div className="text-xs font-mono text-red-600 dark:text-red-400 bg-red-500/10 rounded p-2.5 break-all">
                        {testEmailResult.error_detail}
                      </div>
                    )}
                  </div>
                )}
              </div>

              <div className="pt-3 border-t border-slate-100 dark:border-white/5 flex flex-col sm:flex-row sm:items-center justify-between gap-3">
                <span className="text-[11px] text-slate-500 dark:text-slate-400">
                  Save SMTP gateway credentials, Email OTP policy flags, and OAuth provider keys together.
                </span>
                <AppButton
                  variant="primary"
                  size="sm"
                  leftIcon={<IconCheck className="h-3.5 w-3.5" />}
                  isLoading={saveAuthSecurityMut.isPending}
                  disabled={!canWriteSettings}
                  onClick={handleSaveAuthSecurity}
                  className="shrink-0 self-start sm:self-auto"
                >
                  {saveAuthSecurityMut.isPending ? 'Saving Configuration...' : 'Save Auth & Identity Settings'}
                </AppButton>
              </div>
          </div>

          <ServiceVerificationConsole
            smsConfig={smsConfig}
            onChangeSmsConfig={setSmsConfig}
            oauthConfig={{
              google_enabled: googleEnabled,
              google_client_id: googleClientId || null,
              google_client_secret: googleClientSecret || null,
              github_enabled: githubEnabled,
              github_client_id: githubClientId || null,
              github_client_secret: githubClientSecret || null,
              discord_enabled: discordEnabled,
              discord_client_id: discordClientId || null,
              discord_client_secret: discordClientSecret || null,
              anilist_enabled: anilistEnabled,
              anilist_client_id: anilistClientId || null,
              anilist_client_secret: anilistClientSecret || null,
              anilist_redirect_uri: anilistRedirectUri || null,
            }}
            onSaveConfig={handleSaveAuthSecurity}
            isSavingConfig={saveAuthSecurityMut.isPending}
            onToast={onToast}
          />
        </div>
      )}

      {/* Tab 3: System Broadcast & Webhooks */}
      {activeTab === 'broadcast' && (
        <div className="space-y-6 animate-tab-enter gpu-layer">
          <div className="grid grid-cols-1 xl:grid-cols-3 gap-6">
            {/* Live Broadcast Trigger Console */}
            <div className="xl:col-span-2 rounded-xl border border-slate-200 dark:border-white/10 bg-white dark:bg-[#141b29] p-5 space-y-4 shadow-xs">
              <div>
                <h3 className="text-sm font-semibold flex items-center gap-2">
                  <IconSend className="h-4 w-4 text-orange-500" />
                  Live System Announcement Console
                </h3>
                <p className="text-[11px] text-slate-500 dark:text-slate-400 mt-0.5">
                  Publish rich release highlights and system updates directly to connected Discord &amp; Telegram channels.
                </p>
              </div>

              <div className="space-y-3 text-xs">
                <div>
                  <label className="block font-medium text-slate-600 dark:text-slate-400 mb-1">
                    Announcement Headline
                  </label>
                  <input
                    value={broadcastTitle}
                    onChange={(e) => setBroadcastTitle(e.target.value)}
                    placeholder="e.g. AniTrack Season Update: Spring 2025 Airing Schedule Live!"
                    className="w-full rounded-lg border border-slate-200 dark:border-white/10 bg-slate-50 dark:bg-white/[0.03] px-3 py-2 text-xs outline-none focus:border-orange-500"
                  />
                </div>

                <div>
                  <label className="block font-medium text-slate-600 dark:text-slate-400 mb-1">
                    Announcement Message Body (Markdown Supported)
                  </label>
                  <textarea
                    rows={4}
                    value={broadcastMessage}
                    onChange={(e) => setBroadcastMessage(e.target.value)}
                    placeholder="Write announcement details, patch notes, or featured titles..."
                    className="w-full rounded-lg border border-slate-200 dark:border-white/10 bg-slate-50 dark:bg-white/[0.03] p-3 text-xs outline-none focus:border-orange-500 resize-none font-mono"
                  />
                </div>

                <div className="grid grid-cols-1 sm:grid-cols-2 gap-3">
                  <div>
                    <label className="block font-medium text-slate-600 dark:text-slate-400 mb-1">
                      Featured Anime ID (Optional Cover Embed)
                    </label>
                    <input
                      type="number"
                      value={broadcastAnimeId}
                      onChange={(e) => setBroadcastAnimeId(e.target.value)}
                      placeholder="e.g. 1"
                      className="w-full rounded-lg border border-slate-200 dark:border-white/10 bg-slate-50 dark:bg-white/[0.03] px-3 py-1.5 text-xs font-mono outline-none focus:border-orange-500"
                    />
                  </div>

                  <div>
                    <label className="block font-medium text-slate-600 dark:text-slate-400 mb-1">
                      Target Broadcast Channels
                    </label>
                    <div className="flex items-center gap-4 pt-1.5">
                      <label className="inline-flex items-center gap-2 cursor-pointer">
                        <input
                          type="checkbox"
                          checked={targetDiscord}
                          onChange={(e) => setTargetDiscord(e.target.checked)}
                          className="accent-orange-600 rounded"
                        />
                        <span className="font-semibold text-slate-700 dark:text-slate-300">Discord</span>
                      </label>
                      <label className="inline-flex items-center gap-2 cursor-pointer">
                        <input
                          type="checkbox"
                          checked={targetTelegram}
                          onChange={(e) => setTargetTelegram(e.target.checked)}
                          className="accent-orange-600 rounded"
                        />
                        <span className="font-semibold text-slate-700 dark:text-slate-300">Telegram</span>
                      </label>
                      <label className="inline-flex items-center gap-2 cursor-pointer ml-auto">
                        <input
                          type="checkbox"
                          checked={isTestMode}
                          onChange={(e) => setIsTestMode(e.target.checked)}
                          className="accent-orange-600 rounded"
                        />
                        <span className="text-[11px] text-amber-500 font-mono">Dry Run (Test)</span>
                      </label>
                    </div>
                  </div>
                </div>

                <button
                  type="button"
                  disabled={
                    !broadcastTitle.trim() ||
                    !broadcastMessage.trim() ||
                    (!targetDiscord && !targetTelegram) ||
                    broadcastMut.isPending
                  }
                  onClick={() => broadcastMut.mutate()}
                  className="w-full inline-flex items-center justify-center gap-2 rounded-xl bg-orange-600 hover:bg-orange-500 disabled:opacity-50 text-white font-semibold py-2.5 transition shadow-xs"
                >
                  <IconSend className="h-4 w-4" />
                  <span>{broadcastMut.isPending ? 'Broadcasting Announcement...' : 'Send Broadcast Now'}</span>
                </button>

                {/* Broadcast Delivery Feedback */}
                {broadcastResults && (
                  <div className="mt-3 p-3 rounded-lg border border-slate-200 dark:border-white/10 bg-slate-50 dark:bg-white/[0.02] space-y-2">
                    <div className="font-semibold text-slate-800 dark:text-slate-200">Delivery Status</div>
                    <div className="grid grid-cols-1 sm:grid-cols-2 gap-2">
                      {broadcastResults.map((r, i) => (
                        <div
                          key={i}
                          className="rounded border border-slate-200 dark:border-white/10 p-2 flex items-center justify-between"
                        >
                          <div className="flex items-center gap-2">
                            {r.status === 'ok' ? (
                              <IconCheckCircle className="h-4 w-4 text-emerald-500" />
                            ) : (
                              <IconXCircle className="h-4 w-4 text-amber-500" />
                            )}
                            <span className="font-semibold uppercase">{r.platform}</span>
                          </div>
                          <span className="text-[10px] text-slate-400">{r.detail}</span>
                        </div>
                      ))}
                    </div>
                  </div>
                )}
              </div>
            </div>

            {/* Webhook Credentials Configuration */}
            <div className="rounded-xl border border-slate-200 dark:border-white/10 bg-white dark:bg-[#141b29] p-5 space-y-4 shadow-xs">
              <div>
                <h3 className="text-sm font-semibold flex items-center gap-2">
                  <IconLock className="h-4 w-4 text-orange-500" />
                  Webhook Credentials
                </h3>
                <p className="text-[11px] text-slate-500 dark:text-slate-400 mt-0.5">
                  Configure incoming webhooks and bot tokens.
                </p>
              </div>

              <div className="space-y-4 text-xs">
                {/* Discord URL */}
                <div>
                  <label className="block font-medium text-slate-600 dark:text-slate-400 mb-1">
                    Discord Webhook URL
                  </label>
                  <div className="flex gap-2">
                    <input
                      type="password"
                      value={draftStrings['discord_webhook_url'] ?? String(getSetting('discord_webhook_url')?.value ?? '')}
                      onChange={(e) =>
                        setDraftStrings((prev) => ({ ...prev, discord_webhook_url: e.target.value }))
                      }
                      placeholder="https://discord.com/api/webhooks/..."
                      className="flex-1 rounded-lg border border-slate-200 dark:border-white/10 bg-slate-50 dark:bg-white/[0.03] px-2.5 py-1.5 font-mono text-[11px] outline-none focus:border-orange-500"
                    />
                    <AppButton
                      variant="primary"
                      size="sm"
                      disabled={!canWriteSettings}
                      onClick={() => handleSaveStringSetting('discord_webhook_url')}
                    >
                      Save
                    </AppButton>
                  </div>
                </div>

                {/* Telegram Bot Token */}
                <div>
                  <label className="block font-medium text-slate-600 dark:text-slate-400 mb-1">
                    Telegram Bot Token
                  </label>
                  <div className="flex gap-2">
                    <input
                      type="password"
                      value={draftStrings['telegram_bot_token'] ?? String(getSetting('telegram_bot_token')?.value ?? '')}
                      onChange={(e) =>
                        setDraftStrings((prev) => ({ ...prev, telegram_bot_token: e.target.value }))
                      }
                      placeholder="123456789:ABCdefGhIJKlmNoPQRstuVWXyz"
                      className="flex-1 rounded-lg border border-slate-200 dark:border-white/10 bg-slate-50 dark:bg-white/[0.03] px-2.5 py-1.5 font-mono text-[11px] outline-none focus:border-orange-500"
                    />
                    <AppButton
                      variant="primary"
                      size="sm"
                      disabled={!canWriteSettings}
                      onClick={() => handleSaveStringSetting('telegram_bot_token')}
                    >
                      Save
                    </AppButton>
                  </div>
                </div>

                {/* Telegram Channel ID */}
                <div>
                  <label className="block font-medium text-slate-600 dark:text-slate-400 mb-1">
                    Telegram Target Channel ID
                  </label>
                  <div className="flex gap-2">
                    <input
                      value={draftStrings['telegram_channel_id'] ?? String(getSetting('telegram_channel_id')?.value ?? '')}
                      onChange={(e) =>
                        setDraftStrings((prev) => ({ ...prev, telegram_channel_id: e.target.value }))
                      }
                      placeholder="@anitrack_official or -100123456789"
                      className="flex-1 rounded-lg border border-slate-200 dark:border-white/10 bg-slate-50 dark:bg-white/[0.03] px-2.5 py-1.5 font-mono text-[11px] outline-none focus:border-orange-500"
                    />
                    <AppButton
                      variant="primary"
                      size="sm"
                      disabled={!canWriteSettings}
                      onClick={() => handleSaveStringSetting('telegram_channel_id')}
                    >
                      Save
                    </AppButton>
                  </div>
                </div>
              </div>
            </div>
          </div>
        </div>
      )}

      {/* Tab 6: AI & Local LLM APIs */}
      {activeTab === 'ai-llm' && (
        <div className="space-y-6 animate-tab-enter gpu-layer">
          <LlmProviderConfigPanel onToast={onToast} />
        </div>
      )}

      {/* ── App Launch Announcement & Sponsor Card Modal ────────────────── */}
      {showLaunchAdModal && (
        <div className="fixed inset-0 z-[200] flex items-center justify-center bg-slate-950/70 backdrop-blur-sm p-4 overflow-y-auto">
          <div className="glass-surface-overlay relative w-full max-w-2xl rounded-2xl border border-slate-200/80 dark:border-white/10 overflow-hidden animate-scale-in my-8">
            <div className="flex items-center justify-between px-6 py-4 border-b border-slate-100 dark:border-white/5 bg-slate-50/50 dark:bg-white/[0.02]">
              <div>
                <h3 className="text-base font-bold text-slate-900 dark:text-slate-100 flex items-center gap-2">
                  <IconSliders className="h-4 w-4 text-orange-500" />
                  App Launch Announcement &amp; Sponsor Card
                </h3>
                <p className="text-xs text-slate-500 dark:text-slate-400 mt-0.5">
                  Configure the banner, copy, and call-to-action button displayed when users launch the app.
                </p>
              </div>
              <button
                type="button"
                onClick={() => setShowLaunchAdModal(false)}
                className="p-1.5 rounded-lg text-slate-400 hover:text-slate-600 dark:hover:text-slate-200 hover:bg-slate-100 dark:hover:bg-white/5 transition"
              >
                <IconX className="h-5 w-5" />
              </button>
            </div>

            <form onSubmit={handleSaveLaunchAd} className="p-6 space-y-5">
              <div className="grid grid-cols-1 sm:grid-cols-2 gap-4">
                <div className="sm:col-span-2">
                  <label className="block text-xs font-semibold text-slate-700 dark:text-slate-300 mb-1.5">
                    Announcement Title
                  </label>
                  <input
                    type="text"
                    required
                    value={adTitle}
                    onChange={(e) => setAdTitle(e.target.value)}
                    placeholder="e.g. AniTrack Supporter Pro"
                    className="w-full rounded-xl border border-slate-200 dark:border-white/10 bg-slate-50 dark:bg-white/[0.03] px-3.5 py-2 text-xs outline-none focus:border-orange-500 text-slate-900 dark:text-slate-100"
                  />
                </div>

                <div className="sm:col-span-2">
                  <label className="block text-xs font-semibold text-slate-700 dark:text-slate-300 mb-1.5">
                    Announcement Subtitle / Description
                  </label>
                  <textarea
                    rows={2}
                    required
                    value={adSubtitle}
                    onChange={(e) => setAdSubtitle(e.target.value)}
                    placeholder="e.g. Support independent anime tracking & get exclusive badges, custom theme styles, and cloud backups."
                    className="w-full rounded-xl border border-slate-200 dark:border-white/10 bg-slate-50 dark:bg-white/[0.03] px-3.5 py-2 text-xs outline-none focus:border-orange-500 text-slate-900 dark:text-slate-100"
                  />
                </div>

                <div>
                  <label className="block text-xs font-semibold text-slate-700 dark:text-slate-300 mb-1.5">
                    Badge Label
                  </label>
                  <input
                    type="text"
                    value={adBadge}
                    onChange={(e) => setAdBadge(e.target.value)}
                    placeholder="e.g. Sponsored or Announcement"
                    className="w-full rounded-xl border border-slate-200 dark:border-white/10 bg-slate-50 dark:bg-white/[0.03] px-3.5 py-2 text-xs outline-none focus:border-orange-500 text-slate-900 dark:text-slate-100"
                  />
                </div>

                <div>
                  <label className="block text-xs font-semibold text-slate-700 dark:text-slate-300 mb-1.5">
                    Action Button Label
                  </label>
                  <input
                    type="text"
                    value={adActionLabel}
                    onChange={(e) => setAdActionLabel(e.target.value)}
                    placeholder="e.g. Learn More or Upgrade"
                    className="w-full rounded-xl border border-slate-200 dark:border-white/10 bg-slate-50 dark:bg-white/[0.03] px-3.5 py-2 text-xs outline-none focus:border-orange-500 text-slate-900 dark:text-slate-100"
                  />
                </div>

                <div className="sm:col-span-2">
                  <label className="block text-xs font-semibold text-slate-700 dark:text-slate-300 mb-1.5">
                    Banner Image URL
                  </label>
                  <input
                    type="url"
                    value={adImageUrl}
                    onChange={(e) => setAdImageUrl(e.target.value)}
                    placeholder="https://images.unsplash.com/..."
                    className="w-full rounded-xl border border-slate-200 dark:border-white/10 bg-slate-50 dark:bg-white/[0.03] px-3.5 py-2 text-xs font-mono outline-none focus:border-orange-500 text-slate-900 dark:text-slate-100"
                  />
                </div>

                <div className="sm:col-span-2">
                  <label className="block text-xs font-semibold text-slate-700 dark:text-slate-300 mb-1.5">
                    Destination Action URL
                  </label>
                  <input
                    type="text"
                    value={adActionUrl}
                    onChange={(e) => setAdActionUrl(e.target.value)}
                    placeholder="https://github.com or app deep link"
                    className="w-full rounded-xl border border-slate-200 dark:border-white/10 bg-slate-50 dark:bg-white/[0.03] px-3.5 py-2 text-xs font-mono outline-none focus:border-orange-500 text-slate-900 dark:text-slate-100"
                  />
                </div>
              </div>

              {/* Live Preview Box */}
              <div className="rounded-xl border border-slate-200 dark:border-white/10 bg-slate-50 dark:bg-white/[0.02] p-4 space-y-2">
                <span className="text-[10px] font-bold uppercase tracking-wider text-slate-400">
                  Live Preview
                </span>
                <div className="rounded-xl border border-slate-200 dark:border-white/10 bg-white dark:bg-[#141b29] p-4 flex gap-3.5 items-center">
                  {adImageUrl ? (
                    <img
                      src={adImageUrl}
                      alt="Banner Preview"
                      className="w-16 h-16 rounded-lg object-cover border border-slate-200 dark:border-white/10 shrink-0"
                    />
                  ) : (
                    <div className="w-16 h-16 rounded-lg bg-orange-500/10 border border-orange-500/20 flex items-center justify-center shrink-0 text-orange-500 font-bold text-xs uppercase">
                      Banner
                    </div>
                  )}
                  <div className="min-w-0 flex-1">
                    <div className="flex items-center gap-2">
                      <span className="text-[10px] font-bold uppercase tracking-wider px-2 py-0.5 rounded bg-orange-500/15 text-orange-600 dark:text-orange-400">
                        {adBadge || 'Sponsored'}
                      </span>
                      <h4 className="text-xs font-bold text-slate-900 dark:text-slate-100 truncate">
                        {adTitle || 'Title Placeholder'}
                      </h4>
                    </div>
                    <p className="text-[11px] text-slate-500 dark:text-slate-400 mt-1 line-clamp-2">
                      {adSubtitle || 'Subtitle description placeholder text goes here...'}
                    </p>
                  </div>
                  <div className="shrink-0">
                    <span className="px-3 py-1.5 rounded-lg bg-orange-600 text-white text-xs font-semibold">
                      {adActionLabel || 'Action'}
                    </span>
                  </div>
                </div>
              </div>

              <div className="flex items-center justify-end gap-3 pt-3 border-t border-slate-100 dark:border-white/5">
                <button
                  type="button"
                  onClick={() => setShowLaunchAdModal(false)}
                  className="px-4 py-2 rounded-xl text-xs font-semibold text-slate-600 dark:text-slate-400 hover:bg-slate-100 dark:hover:bg-white/5 transition cursor-pointer"
                >
                  Cancel
                </button>
                <button
                  type="submit"
                  disabled={updateSettingMut.isPending}
                  className="px-5 py-2 rounded-xl bg-orange-600 hover:bg-orange-500 disabled:opacity-50 text-white text-xs font-semibold shadow-xs transition cursor-pointer"
                >
                  {updateSettingMut.isPending ? 'Saving...' : 'Save Announcement Payload'}
                </button>
              </div>
            </form>
          </div>
        </div>
      )}

      {/* ── Generic JSON Object Parameter Editor Modal ────────────────── */}
      {editingObjectKey && (
        <div className="fixed inset-0 z-[200] flex items-center justify-center bg-slate-950/70 backdrop-blur-sm p-4 overflow-y-auto">
          <div className="glass-surface-overlay relative w-full max-w-xl rounded-2xl border border-slate-200/80 dark:border-white/10 overflow-hidden animate-scale-in my-8">
            <div className="flex items-center justify-between px-6 py-4 border-b border-slate-100 dark:border-white/5 bg-slate-50/50 dark:bg-white/[0.02]">
              <div>
                <h3 className="text-base font-bold text-slate-900 dark:text-slate-100 flex items-center gap-2">
                  <IconEditMinimal className="h-4 w-4 text-orange-500" />
                  Edit Parameter: <span className="font-mono text-orange-500">{editingObjectKey}</span>
                </h3>
                <p className="text-xs text-slate-500 dark:text-slate-400 mt-0.5">
                  Update structured JSON object value. Ensure correct JSON formatting before saving.
                </p>
              </div>
              <button
                type="button"
                onClick={() => setEditingObjectKey(null)}
                className="p-1.5 rounded-lg text-slate-400 hover:text-slate-600 dark:hover:text-slate-200 hover:bg-slate-100 dark:hover:bg-white/5 transition"
              >
                <IconX className="h-5 w-5" />
              </button>
            </div>

            <form onSubmit={handleSaveObjectJson} className="p-6 space-y-4">
              <div>
                <textarea
                  rows={12}
                  required
                  value={editingObjectJson}
                  onChange={(e) => {
                    setEditingObjectJson(e.target.value);
                    setJsonError(null);
                  }}
                  className="w-full rounded-xl border border-slate-200 dark:border-white/10 bg-slate-50 dark:bg-black/30 p-3.5 text-xs font-mono outline-none focus:border-orange-500 text-slate-800 dark:text-slate-200 leading-relaxed"
                />
              </div>

              {jsonError && (
                <div className="rounded-xl border border-rose-500/30 bg-rose-500/10 p-3 text-xs text-rose-500 flex items-start gap-2">
                  <IconAlertTriangle className="h-4 w-4 shrink-0 mt-0.5" />
                  <div>
                    <span className="font-bold">JSON Syntax Error:</span> {jsonError}
                  </div>
                </div>
              )}

              <div className="flex items-center justify-end gap-3 pt-2 border-t border-slate-100 dark:border-white/5">
                <button
                  type="button"
                  onClick={() => setEditingObjectKey(null)}
                  className="px-4 py-2 rounded-xl text-xs font-semibold text-slate-600 dark:text-slate-400 hover:bg-slate-100 dark:hover:bg-white/5 transition cursor-pointer"
                >
                  Cancel
                </button>
                <button
                  type="submit"
                  disabled={updateSettingMut.isPending}
                  className="px-5 py-2 rounded-xl bg-orange-600 hover:bg-orange-500 disabled:opacity-50 text-white text-xs font-semibold shadow-xs transition cursor-pointer"
                >
                  {updateSettingMut.isPending ? 'Saving...' : 'Save JSON Payload'}
                </button>
              </div>
            </form>
          </div>
        </div>
      )}
    </div>
  );
};
