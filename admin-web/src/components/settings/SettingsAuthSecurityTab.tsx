import React, { useEffect, useId, useRef, useState } from 'react';
import { useMutation, useQuery, useQueryClient } from '@tanstack/react-query';
import { useDialogAccessibility } from '../../hooks/useDialogAccessibility';
import {
  IconSend,
  IconCheckCircle,
  IconXCircle,
  IconLock,
  IconZap,
  IconDownload,
  IconAlertTriangle,
  IconRefresh,
  IconX,
  IconCheck,
  IconShield,
  IconMail,
  IconKey,
  IconSmartphone,
  IconCopy,
  IconTrash,
} from '../MinimalistIcons';
import { ServiceVerificationConsole } from '../ServiceVerificationConsole';
import { AppButton } from '../ui';
import { SettingSwitch } from './SettingSwitch';
import { useConfirm } from '../ConfirmModal';
import { useActiveTabPolling } from '../../context/TabVisibilityContext';
import { copyTextToClipboard } from '../../lib/clipboard';
import { extractErrorMessage } from '../../lib/errorUtils';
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
} from '../../lib/api';
import type {
  AuthSecurityConfig,
  AuthSecurityTestEmailRequest,
  AuthSecurityTestEmailResponse,
  SmsAuthConfig,
  TwoFactorSetupData,
  TwoFactorStatus,
} from '../../types/admin';

interface SettingsAuthSecurityTabProps {
  canReadSensitiveSettings: boolean;
  canWriteSettings: boolean;
  onToast: (msg: string, tone?: 'ok' | 'err') => void;
}

export const SettingsAuthSecurityTab: React.FC<SettingsAuthSecurityTabProps> = ({
  canReadSensitiveSettings,
  canWriteSettings,
  onToast,
}) => {
  const qc = useQueryClient();
  const confirm = useConfirm();
  const activeTab = 'auth-security';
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
      canReadSensitiveSettings,
  });

  const pollAuthSecurityStats = useActiveTabPolling(8000, activeTab === 'auth-security');

  const authSecurityStatsQuery = useQuery({
    queryKey: ['admin-auth-security-stats'],
    queryFn: adminApi.getAuthSecurityStats,
    enabled: true,
    refetchInterval: pollAuthSecurityStats,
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

  const twoFactorModalRef = useRef<HTMLDivElement>(null);
  const disable2faModalRef = useRef<HTMLDivElement>(null);
  const twoFactorTitleId = useId();
  const disable2faTitleId = useId();
  const twoFactorCodeInputId = useId();
  const disable2faPassInputId = useId();
  const disable2faCodeInputId = useId();

  useDialogAccessibility({
    isOpen: twoFactorModalOpen,
    onClose: () => {
      setTwoFactorModalOpen(false);
      setTwoFactorSetupData(null);
      setTwoFactorBackupCodes([]);
      setTwoFactorEnrollCode('');
      qc.invalidateQueries({ queryKey: ['admin-2fa-status'] });
    },
    containerRef: twoFactorModalRef,
  });
  useDialogAccessibility({
    isOpen: disable2faModalOpen,
    onClose: () => setDisable2faModalOpen(false),
    containerRef: disable2faModalRef,
  });

  const twoFactorQuery = useQuery({
    queryKey: ['admin-2fa-status'],
    queryFn: getTwoFactorStatus,
    enabled: true,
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
    enabled: true,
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

  return (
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
                  <label htmlFor="oauth-anilist-client-id" className="text-[11px] font-medium text-slate-600 dark:text-slate-400">
                    AniList Client ID
                  </label>
                  <input
                    id="oauth-anilist-client-id"
                    type="text"
                    value={anilistClientId}
                    onChange={(e) => setAniListClientId(e.target.value.trim())}
                    placeholder="e.g. 24519"
                    className="w-full rounded-lg border border-slate-200 dark:border-white/10 bg-white dark:bg-[#0d111a] px-3 py-1.5 text-xs font-mono outline-none focus:border-orange-500"
                  />
                </div>

                <div className="space-y-1">
                  <div className="flex items-center justify-between">
                    <label htmlFor="oauth-anilist-client-secret" className="text-[11px] font-medium text-slate-600 dark:text-slate-400">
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
                    id="oauth-anilist-client-secret"
                    type={showAniListSecret ? 'text' : 'password'}
                    value={anilistClientSecret}
                    onChange={(e) => setAniListClientSecret(e.target.value.trim())}
                    placeholder="••••••••••••••••"
                    className="w-full rounded-lg border border-slate-200 dark:border-white/10 bg-white dark:bg-[#0d111a] px-3 py-1.5 text-xs font-mono outline-none focus:border-orange-500"
                  />
                </div>

                <div className="space-y-1">
                  <label htmlFor="oauth-anilist-redirect-uri" className="text-[11px] font-medium text-slate-600 dark:text-slate-400">
                    Custom Redirect URI Override (Optional)
                  </label>
                  <input
                    id="oauth-anilist-redirect-uri"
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
                  <label htmlFor="oauth-google-client-id" className="text-[11px] font-medium text-slate-600 dark:text-slate-400">
                    Google Client ID
                  </label>
                  <input
                    id="oauth-google-client-id"
                    type="text"
                    value={googleClientId}
                    onChange={(e) => setGoogleClientId(e.target.value.trim())}
                    placeholder="xxxx.apps.googleusercontent.com"
                    className="w-full rounded-lg border border-slate-200 dark:border-white/10 bg-white dark:bg-[#0d111a] px-3 py-1.5 text-xs font-mono outline-none focus:border-orange-500"
                  />
                </div>

                <div className="space-y-1">
                  <div className="flex items-center justify-between">
                    <label htmlFor="oauth-google-client-secret" className="text-[11px] font-medium text-slate-600 dark:text-slate-400">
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
                    id="oauth-google-client-secret"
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
                  <label htmlFor="oauth-github-client-id" className="text-[11px] font-medium text-slate-600 dark:text-slate-400">
                    GitHub Client ID
                  </label>
                  <input
                    id="oauth-github-client-id"
                    type="text"
                    value={githubClientId}
                    onChange={(e) => setGithubClientId(e.target.value.trim())}
                    placeholder="e.g. Iv1.1234567890abcdef"
                    className="w-full rounded-lg border border-slate-200 dark:border-white/10 bg-white dark:bg-[#0d111a] px-3 py-1.5 text-xs font-mono outline-none focus:border-orange-500"
                  />
                </div>

                <div className="space-y-1">
                  <div className="flex items-center justify-between">
                    <label htmlFor="oauth-github-client-secret" className="text-[11px] font-medium text-slate-600 dark:text-slate-400">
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
                    id="oauth-github-client-secret"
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
                  <label htmlFor="oauth-discord-client-id" className="text-[11px] font-medium text-slate-600 dark:text-slate-400">
                    Discord Application / Client ID
                  </label>
                  <input
                    id="oauth-discord-client-id"
                    type="text"
                    value={discordClientId}
                    onChange={(e) => setDiscordClientId(e.target.value.trim())}
                    placeholder="e.g. 112233445566778899"
                    className="w-full rounded-lg border border-slate-200 dark:border-white/10 bg-white dark:bg-[#0d111a] px-3 py-1.5 text-xs font-mono outline-none focus:border-orange-500"
                  />
                </div>

                <div className="space-y-1">
                  <div className="flex items-center justify-between">
                    <label htmlFor="oauth-discord-client-secret" className="text-[11px] font-medium text-slate-600 dark:text-slate-400">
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
                    id="oauth-discord-client-secret"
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
                  Staff only: super_admin, admin, moderator, catalog_editor, analyst. Regular members allow unlimited device logins with per-device tracking, token-family isolation, and security logging.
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
            <div
              ref={twoFactorModalRef}
              role="dialog"
              aria-modal="true"
              aria-labelledby={twoFactorTitleId}
              tabIndex={-1}
              onMouseDown={(e) => {
                if (e.target === e.currentTarget) {
                  setTwoFactorModalOpen(false);
                  setTwoFactorSetupData(null);
                  setTwoFactorBackupCodes([]);
                  setTwoFactorEnrollCode('');
                  qc.invalidateQueries({ queryKey: ['admin-2fa-status'] });
                }
              }}
              className="fixed inset-0 z-50 flex items-center justify-center p-4 bg-black/60 backdrop-blur-xs"
            >
              <div className="glass-surface-overlay w-full max-w-lg rounded-2xl border border-slate-200/80 dark:border-white/10 p-6 space-y-5 animate-in fade-in zoom-in-95">
                <div className="flex items-center justify-between pb-3 border-b border-slate-100 dark:border-white/5">
                  <div className="flex items-center gap-2">
                    <IconShield className="h-5 w-5 text-orange-500" />
                    <h3 id={twoFactorTitleId} className="text-base font-bold text-slate-900 dark:text-white">
                      {twoFactorBackupCodes.length > 0
                        ? 'Emergency Backup Recovery Codes'
                        : 'Set Up Authenticator App (2FA)'}
                    </h3>
                  </div>
                  <button
                    type="button"
                    aria-label="Close 2FA setup dialog"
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
                            void copyTextToClipboard(twoFactorBackupCodes.join('\n'), {
                              onSuccess: () => {
                                setCopiedBackupCodes(true);
                                setTimeout(() => setCopiedBackupCodes(false), 2000);
                              },
                              onError: () => onToast('Clipboard unavailable — please use Download .txt', 'err'),
                            });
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
                              void copyTextToClipboard(twoFactorSetupData.secret, {
                                onSuccess: () => {
                                  setCopiedSecretKey(true);
                                  setTimeout(() => setCopiedSecretKey(false), 2000);
                                },
                                onError: () => onToast('Clipboard unavailable — please select the secret key manually', 'err'),
                              });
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
                      <label htmlFor={twoFactorCodeInputId} className="text-xs font-semibold uppercase tracking-wider text-slate-500 dark:text-slate-400">
                        Enter 6-digit confirmation code:
                      </label>
                      <input
                        id={twoFactorCodeInputId}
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
            <div
              ref={disable2faModalRef}
              role="dialog"
              aria-modal="true"
              aria-labelledby={disable2faTitleId}
              tabIndex={-1}
              onMouseDown={(e) => {
                if (e.target === e.currentTarget) setDisable2faModalOpen(false);
              }}
              className="fixed inset-0 z-50 flex items-center justify-center p-4 bg-black/60 backdrop-blur-xs"
            >
              <div className="glass-surface-overlay w-full max-w-md rounded-2xl border border-slate-200/80 dark:border-white/10 p-6 space-y-4 animate-in fade-in zoom-in-95">
                <div className="flex items-center justify-between pb-3 border-b border-slate-100 dark:border-white/5">
                  <div className="flex items-center gap-2">
                    <IconAlertTriangle className="h-5 w-5 text-rose-500" />
                    <h3 id={disable2faTitleId} className="text-base font-bold text-slate-900 dark:text-white">
                      Disable Two-Factor Authentication
                    </h3>
                  </div>
                  <button
                    type="button"
                    aria-label="Close disable 2FA dialog"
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
                    <label htmlFor={disable2faPassInputId} className="text-xs font-medium text-slate-600 dark:text-slate-400 block mb-1">
                      Account Password:
                    </label>
                    <input
                      id={disable2faPassInputId}
                      type="password"
                      value={disable2faPassword}
                      onChange={(e) => setDisable2faPassword(e.target.value)}
                      placeholder="••••••••••••"
                      className="w-full text-sm py-2 px-3 rounded-xl border border-slate-200 dark:border-white/10 bg-slate-50 dark:bg-white/[0.03] text-slate-900 dark:text-slate-100 outline-none focus:border-orange-500 transition"
                    />
                  </div>

                  <div>
                    <label htmlFor={disable2faCodeInputId} className="text-xs font-medium text-slate-600 dark:text-slate-400 block mb-1">
                      6-Digit TOTP or Backup Code:
                    </label>
                    <input
                      id={disable2faCodeInputId}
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
                  <label htmlFor="smtp-host-server" className="text-xs font-medium text-slate-700 dark:text-slate-300">
                    SMTP Host Server <span className="text-orange-500">*</span>
                  </label>
                  <input
                    id="smtp-host-server"
                    type="text"
                    value={smtpHost}
                    onChange={(e) => setSmtpHost(e.target.value.trim())}
                    placeholder="e.g. smtp.gmail.com, smtp.resend.com"
                    className="w-full rounded-md border border-slate-200 dark:border-white/10 bg-slate-50 dark:bg-white/[0.03] px-3 py-2 text-xs font-mono outline-none focus:border-orange-500"
                  />
                </div>

                <div className="space-y-1">
                  <label htmlFor="smtp-port" className="text-xs font-medium text-slate-700 dark:text-slate-300">
                    Port <span className="text-orange-500">*</span>
                  </label>
                  <input
                    id="smtp-port"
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
                  <label htmlFor="smtp-username" className="text-xs font-medium text-slate-700 dark:text-slate-300">
                    SMTP Username
                  </label>
                  <input
                    id="smtp-username"
                    type="text"
                    value={smtpUsername}
                    onChange={(e) => setSmtpUsername(e.target.value.trim())}
                    placeholder="Username or API Key"
                    className="w-full rounded-md border border-slate-200 dark:border-white/10 bg-slate-50 dark:bg-white/[0.03] px-3 py-2 text-xs font-mono outline-none focus:border-orange-500"
                  />
                </div>

                <div className="space-y-1">
                  <div className="flex items-center justify-between">
                    <label htmlFor="smtp-password" className="text-xs font-medium text-slate-700 dark:text-slate-300">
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
                    id="smtp-password"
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
                  <label htmlFor="smtp-from-email" className="text-xs font-medium text-slate-700 dark:text-slate-300">
                    From Email Address
                  </label>
                  <input
                    id="smtp-from-email"
                    type="email"
                    value={smtpFromEmail}
                    onChange={(e) => setSmtpFromEmail(e.target.value.trim())}
                    placeholder="e.g. noreply@yourdomain.com"
                    className="w-full rounded-md border border-slate-200 dark:border-white/10 bg-slate-50 dark:bg-white/[0.03] px-3 py-2 text-xs font-mono outline-none focus:border-orange-500"
                  />
                </div>

                <div className="space-y-1">
                  <label htmlFor="smtp-from-name" className="text-xs font-medium text-slate-700 dark:text-slate-300">
                    Sender Display Name
                  </label>
                  <input
                    id="smtp-from-name"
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
                  <label htmlFor="smtp-otp-expiration" className="text-xs font-medium text-slate-700 dark:text-slate-300">
                    OTP Expiration (Minutes)
                  </label>
                  <input
                    id="smtp-otp-expiration"
                    type="number"
                    min={1}
                    max={60}
                    value={otpExpireMinutes}
                    onChange={(e) => setOtpExpireMinutes(Math.max(1, parseInt(e.target.value) || 10))}
                    className="w-full rounded-md border border-slate-200 dark:border-white/10 bg-slate-50 dark:bg-white/[0.03] px-3 py-2 text-xs font-mono outline-none focus:border-orange-500"
                  />
                </div>

                <div className="space-y-1">
                  <label htmlFor="smtp-resend-cooldown" className="text-xs font-medium text-slate-700 dark:text-slate-300">
                    Resend Cooldown (Seconds)
                  </label>
                  <input
                    id="smtp-resend-cooldown"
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
                    aria-label="Test verification email recipient address"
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
  );
};
