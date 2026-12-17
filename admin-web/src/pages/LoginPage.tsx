import React, { useEffect, useState } from 'react';
import {
  IconShield,
  IconLock,
  IconMail,
  IconKey,
  IconSmartphone,
  IconAlertTriangle,
  IconCheck,
  IconRefresh,
  IconChevronRight,
  IconChevronLeft,
} from '../components/MinimalistIcons';
import { loginAdmin, verifyTwoFactorLogin, sendTwoFactorOTP } from '../lib/api';
import { extractErrorMessage } from '../lib/errorUtils';
import { AppButton, AppInput } from '../components/ui';
import type { UserProfile } from '../types/admin';

interface LoginPageProps {
  onSuccess: (user: UserProfile) => void;
}

interface MFAChallenge {
  mfa_token: string;
  allowed_methods: string[];
  primary_method: string;
  masked_email?: string | null;
  masked_phone?: string | null;
}

export const LoginPage: React.FC<LoginPageProps> = ({ onSuccess }) => {
  const [email, setEmail] = useState('');
  const [password, setPassword] = useState('');
  const [showPassword, setShowPassword] = useState(false);
  const [error, setError] = useState<string | null>(null);
  const [loading, setLoading] = useState(false);

  // 2-Step Verification State
  const [mfaChallenge, setMfaChallenge] = useState<MFAChallenge | null>(null);
  const [selectedFactor, setSelectedFactor] = useState<string>('totp');
  const [showTryAnotherWay, setShowTryAnotherWay] = useState<boolean>(false);
  const [destinationInput, setDestinationInput] = useState<string>('');
  const [otpSentForFactor, setOtpSentForFactor] = useState<string | null>(null);
  const [otpCode, setOtpCode] = useState('');
  const [rememberDevice, setRememberDevice] = useState(true);
  const [resendCooldown, setResendCooldown] = useState(0);
  const [sendingOTP, setSendingOTP] = useState(false);

  useEffect(() => {
    if (resendCooldown <= 0) return;
    const timer = setInterval(() => {
      setResendCooldown((prev) => Math.max(0, prev - 1));
    }, 1000);
    return () => clearInterval(timer);
  }, [resendCooldown]);

  const handleSubmit = async (e: React.FormEvent) => {
    e.preventDefault();
    setError(null);
    setLoading(true);
    try {
      const res = await loginAdmin(email.trim(), password);
      if (res.requires_2fa) {
        setMfaChallenge({
          mfa_token: res.mfa_token,
          allowed_methods: res.allowed_methods,
          primary_method: res.primary_method,
          masked_email: res.masked_email,
          masked_phone: res.masked_phone,
        });
        // Default to totp if available, else primary method or first available factor
        const defaultFactor = res.allowed_methods.includes('totp')
          ? 'totp'
          : res.primary_method || res.allowed_methods[0] || 'totp';
        setSelectedFactor(defaultFactor);
        setShowTryAnotherWay(false);
        setOtpSentForFactor(null);
        setDestinationInput('');
        setOtpCode('');
      } else {
        onSuccess(res.user);
      }
    } catch (err: unknown) {
      setError(extractErrorMessage(err, 'Could not sign in. Please check your email and password.'));
    } finally {
      setLoading(false);
    }
  };

  const handleVerify2FA = async (e: React.FormEvent) => {
    e.preventDefault();
    if (!mfaChallenge) return;
    setError(null);
    setLoading(true);
    try {
      const { user } = await verifyTwoFactorLogin(
        mfaChallenge.mfa_token,
        selectedFactor,
        otpCode.trim(),
        rememberDevice
      );
      onSuccess(user);
    } catch (err: unknown) {
      setError(extractErrorMessage(err, 'Verification failed. Please check the code and try again.'));
    } finally {
      setLoading(false);
    }
  };

  const handleSendOTP = async (e?: React.FormEvent) => {
    if (e) e.preventDefault();
    if (!mfaChallenge || sendingOTP || resendCooldown > 0) return;

    if (!destinationInput.trim()) {
      setError(
        `Please enter your full ${
          selectedFactor === 'email' ? 'email address' : 'phone number'
        } to confirm ownership.`
      );
      return;
    }

    setError(null);
    setSendingOTP(true);
    try {
      const res = await sendTwoFactorOTP(
        mfaChallenge.mfa_token,
        selectedFactor,
        destinationInput.trim()
      );
      setOtpSentForFactor(selectedFactor);
      setResendCooldown(res.cooldown_seconds || 60);
      setOtpCode('');
    } catch (err: unknown) {
      setError(extractErrorMessage(err, 'Failed to verify destination. Please check and try again.'));
    } finally {
      setSendingOTP(false);
    }
  };

  const handleResendOTP = async () => {
    if (!mfaChallenge || sendingOTP || resendCooldown > 0) return;
    setError(null);
    setSendingOTP(true);
    try {
      const res = await sendTwoFactorOTP(
        mfaChallenge.mfa_token,
        selectedFactor,
        destinationInput.trim() || undefined
      );
      setResendCooldown(res.cooldown_seconds || 60);
    } catch (err: unknown) {
      setError(extractErrorMessage(err, 'Failed to resend verification code. Please try again.'));
    } finally {
      setSendingOTP(false);
    }
  };

  const handleSelectAlternativeFactor = (factor: string) => {
    setSelectedFactor(factor);
    setShowTryAnotherWay(false);
    setError(null);
    setOtpCode('');
    setDestinationInput('');
  };

  const getFactorMeta = (factor: string) => {
    switch (factor) {
      case 'totp':
        return {
          title: 'Google Authenticator',
          subtitle: 'Get a verification code from your authenticator app',
          icon: IconShield,
        };
      case 'email':
        return {
          title: 'Email verification code',
          subtitle: mfaChallenge?.masked_email
            ? `Send a verification code to ${mfaChallenge.masked_email}`
            : 'Get a verification code sent to your registered email',
          icon: IconMail,
        };
      case 'sms':
        return {
          title: 'SMS verification code',
          subtitle: mfaChallenge?.masked_phone
            ? `Send a verification code to ${mfaChallenge.masked_phone}`
            : 'Get a verification code sent to your registered phone',
          icon: IconSmartphone,
        };
      case 'recovery_code':
        return {
          title: 'Emergency backup recovery code',
          subtitle: 'Use one of your 10-character emergency recovery codes',
          icon: IconKey,
        };
      default:
        return {
          title: factor,
          subtitle: 'Secondary verification method',
          icon: IconKey,
        };
    }
  };

  return (
    <div className="min-h-screen bg-slate-50 dark:bg-[#090d14] text-slate-900 dark:text-slate-100 flex items-center justify-center p-6">
      <div className="w-full max-w-md space-y-6">
        <div className="text-center space-y-2">
          <div className="inline-flex h-16 w-16 items-center justify-center rounded-2xl bg-slate-100 dark:bg-white/[0.04] border border-slate-200 dark:border-white/10 p-2 shadow-lg shadow-orange-500/10">
            <img src={`${import.meta.env.BASE_URL}logo.png`} alt="AniTrack" className="h-full w-full object-contain drop-shadow-sm" />
          </div>
          <h1 className="text-2xl font-bold tracking-tight">AniTrack Control Plane</h1>
          <p className="text-sm text-slate-500 dark:text-slate-400">
            {mfaChallenge
              ? 'Multi-factor authentication check in progress'
              : 'Sign in with a privileged staff account to manage catalog, curations, users, and telemetry.'}
          </p>
        </div>

        {/* 2FA Challenge View */}
        {mfaChallenge ? (
          showTryAnotherWay ? (
            /* Try Another Way Method Picker */
            <div className="rounded-2xl border border-slate-200 dark:border-white/10 bg-white dark:bg-[#141b29] p-6 shadow-xl shadow-slate-900/5 dark:shadow-black/40 space-y-4">
              <div className="border-b border-slate-100 dark:border-white/5 pb-3">
                <h2 className="text-sm font-semibold tracking-wide text-slate-800 dark:text-slate-200">
                  Choose how you want to sign in
                </h2>
                <p className="text-xs text-slate-500 dark:text-slate-400 mt-0.5">
                  Select an alternative verification method to confirm your identity.
                </p>
              </div>

              <div className="space-y-2">
                {mfaChallenge.allowed_methods
                  .filter((f) => f !== selectedFactor)
                  .map((f) => {
                    const meta = getFactorMeta(f);
                    const Icon = meta.icon;
                    return (
                      <button
                        key={f}
                        type="button"
                        onClick={() => handleSelectAlternativeFactor(f)}
                        className="w-full text-left p-3.5 rounded-xl border border-slate-200 dark:border-white/10 hover:border-orange-500/40 bg-slate-50/50 dark:bg-white/[0.02] hover:bg-orange-50/30 dark:hover:bg-orange-500/5 transition flex items-center justify-between group"
                      >
                        <div className="flex items-center gap-3 min-w-0">
                          <div className="h-9 w-9 rounded-lg bg-orange-500/10 border border-orange-500/20 flex items-center justify-center shrink-0 text-orange-600 dark:text-orange-400">
                            <Icon className="h-4 w-4" />
                          </div>
                          <div className="min-w-0">
                            <div className="text-xs font-semibold text-slate-800 dark:text-slate-200 group-hover:text-orange-600 dark:group-hover:text-orange-400 transition">
                              {meta.title}
                            </div>
                            <div className="text-[11px] text-slate-500 dark:text-slate-400 truncate mt-0.5">
                              {meta.subtitle}
                            </div>
                          </div>
                        </div>
                        <IconChevronRight className="h-4 w-4 text-slate-400 group-hover:text-orange-500 transition shrink-0 ml-2" />
                      </button>
                    );
                  })}
              </div>

              <div className="pt-2">
                <button
                  type="button"
                  onClick={() => setShowTryAnotherWay(false)}
                  className="w-full py-2.5 rounded-xl border border-slate-200 dark:border-white/10 text-xs font-medium text-slate-600 dark:text-slate-300 hover:bg-slate-100 dark:hover:bg-white/5 transition flex items-center justify-center gap-1.5"
                >
                  <IconChevronLeft className="h-3.5 w-3.5" />
                  Back to {getFactorMeta(selectedFactor).title}
                </button>
              </div>
            </div>
          ) : (selectedFactor === 'email' && otpSentForFactor !== 'email') ||
            (selectedFactor === 'sms' && otpSentForFactor !== 'sms') ? (
            /* Destination Confirmation Challenge (Google-style confirmation before sending OTP) */
            <form
              onSubmit={handleSendOTP}
              className="rounded-2xl border border-slate-200 dark:border-white/10 bg-white dark:bg-[#141b29] p-6 shadow-xl shadow-slate-900/5 dark:shadow-black/40 space-y-4"
            >
              <div className="flex items-center justify-between border-b border-slate-100 dark:border-white/5 pb-3">
                <div className="flex items-center gap-2">
                  {selectedFactor === 'email' ? (
                    <IconMail className="h-4 w-4 text-orange-500" />
                  ) : (
                    <IconSmartphone className="h-4 w-4 text-orange-500" />
                  )}
                  <h2 className="text-sm font-semibold tracking-wide text-slate-800 dark:text-slate-200">
                    {selectedFactor === 'email' ? 'Confirm your email address' : 'Confirm your phone number'}
                  </h2>
                </div>
                <span className="text-[11px] font-mono px-2 py-0.5 rounded-full bg-orange-500/10 text-orange-600 dark:text-orange-400 border border-orange-500/20">
                  Security Check
                </span>
              </div>

              {error && (
                <div className="flex items-start gap-2.5 rounded-xl border border-rose-500/30 bg-rose-500/10 p-3 text-xs text-rose-600 dark:text-rose-300">
                  <IconAlertTriangle className="h-4 w-4 shrink-0 mt-0.5" />
                  <span>{error}</span>
                </div>
              )}

              <div className="text-xs text-slate-600 dark:text-slate-400 leading-relaxed space-y-2">
                <p>
                  To get a verification code, first confirm the{' '}
                  {selectedFactor === 'email' ? 'email address' : 'phone number'} you added to your account:
                </p>
                <div className="text-center font-mono text-sm font-bold tracking-wide text-slate-800 dark:text-slate-100 bg-slate-100 dark:bg-white/[0.04] p-2.5 rounded-xl border border-slate-200 dark:border-white/10">
                  {selectedFactor === 'email' ? mfaChallenge.masked_email : mfaChallenge.masked_phone}
                </div>
              </div>

              <div>
                <label
                  htmlFor="destination-input"
                  className="block text-xs font-semibold text-slate-600 dark:text-slate-400 mb-1.5"
                >
                  {selectedFactor === 'email' ? 'Enter your full email address' : 'Enter your full phone number'}
                </label>
                <input
                  id="destination-input"
                  type={selectedFactor === 'email' ? 'email' : 'tel'}
                  autoFocus
                  required
                  value={destinationInput}
                  onChange={(e) => setDestinationInput(e.target.value)}
                  placeholder={selectedFactor === 'email' ? 'name@example.com' : '+1 555-019-2834'}
                  className="w-full text-sm px-3.5 py-2.5 rounded-xl border border-slate-200 dark:border-white/10 bg-slate-50 dark:bg-white/[0.03] text-slate-900 dark:text-slate-100 placeholder:text-slate-400 dark:placeholder:text-slate-600 outline-none focus:border-orange-500 focus:ring-2 focus:ring-orange-500/20 transition font-medium"
                />
              </div>

              <div className="space-y-2.5 pt-1">
                <button
                  type="submit"
                  disabled={sendingOTP || !destinationInput.trim()}
                  className="w-full rounded-xl bg-orange-600 hover:bg-orange-500 disabled:opacity-60 text-white font-semibold py-2.5 text-sm shadow-sm shadow-orange-600/25 transition flex items-center justify-center gap-2"
                >
                  <IconCheck className="h-4 w-4" />
                  {sendingOTP ? 'Verifying & Dispatching Code...' : 'Send Verification Code'}
                </button>

                {mfaChallenge.allowed_methods.length > 1 && (
                  <button
                    type="button"
                    onClick={() => {
                      setShowTryAnotherWay(true);
                      setError(null);
                    }}
                    className="w-full py-1.5 text-xs font-semibold text-orange-600 dark:text-orange-400 hover:underline transition"
                  >
                    Try another way
                  </button>
                )}

                <button
                  type="button"
                  onClick={() => {
                    setMfaChallenge(null);
                    setError(null);
                    setOtpCode('');
                    setDestinationInput('');
                    setOtpSentForFactor(null);
                  }}
                  className="w-full py-1.5 text-xs font-medium text-slate-500 hover:text-slate-700 dark:text-slate-400 dark:hover:text-slate-200 transition"
                >
                  Cancel and return to password login
                </button>
              </div>
            </form>
          ) : (
            /* Active Factor Code Verification Form */
            <form
              onSubmit={handleVerify2FA}
              className="rounded-2xl border border-slate-200 dark:border-white/10 bg-white dark:bg-[#141b29] p-6 shadow-xl shadow-slate-900/5 dark:shadow-black/40 space-y-4"
            >
              <div className="flex items-center justify-between border-b border-slate-100 dark:border-white/5 pb-3">
                <div className="flex items-center gap-2">
                  {selectedFactor === 'totp' && <IconShield className="h-4 w-4 text-orange-500" />}
                  {selectedFactor === 'email' && <IconMail className="h-4 w-4 text-orange-500" />}
                  {selectedFactor === 'sms' && <IconSmartphone className="h-4 w-4 text-orange-500" />}
                  {selectedFactor === 'recovery_code' && <IconKey className="h-4 w-4 text-orange-500" />}
                  <h2 className="text-sm font-semibold tracking-wide text-slate-800 dark:text-slate-200">
                    {selectedFactor === 'totp' && 'Authenticator App'}
                    {selectedFactor === 'email' && 'Email Verification'}
                    {selectedFactor === 'sms' && 'SMS Verification'}
                    {selectedFactor === 'recovery_code' && 'Backup Recovery Code'}
                  </h2>
                </div>
                <span className="text-[11px] font-mono px-2 py-0.5 rounded-full bg-orange-500/10 text-orange-600 dark:text-orange-400 border border-orange-500/20">
                  NIST SP 800-63B
                </span>
              </div>

              {error && (
                <div className="flex items-start gap-2.5 rounded-xl border border-rose-500/30 bg-rose-500/10 p-3 text-xs text-rose-600 dark:text-rose-300">
                  <IconAlertTriangle className="h-4 w-4 shrink-0 mt-0.5" />
                  <span>{error}</span>
                </div>
              )}

              {/* Factor Instructions */}
              <div className="text-xs text-slate-600 dark:text-slate-400 leading-relaxed">
                {selectedFactor === 'totp' && (
                  <p>
                    Enter the 6-digit verification code from your authenticator app (Google Authenticator, Microsoft Authenticator, or Bitwarden).
                  </p>
                )}
                {selectedFactor === 'email' && (
                  <div className="space-y-1.5">
                    <p>
                      Enter the 6-digit verification code sent to{' '}
                      <strong className="text-slate-800 dark:text-slate-200 font-mono">
                        {destinationInput || mfaChallenge.masked_email || 'your email'}
                      </strong>.
                    </p>
                    <button
                      type="button"
                      onClick={handleResendOTP}
                      disabled={sendingOTP || resendCooldown > 0}
                      className="text-xs font-medium text-orange-600 dark:text-orange-400 hover:underline disabled:opacity-50 disabled:no-underline flex items-center gap-1"
                    >
                      <IconRefresh className={`h-3 w-3 ${sendingOTP ? 'animate-spin' : ''}`} />
                      {resendCooldown > 0 ? `Resend code in ${resendCooldown}s` : 'Resend Code'}
                    </button>
                  </div>
                )}
                {selectedFactor === 'sms' && (
                  <div className="space-y-1.5">
                    <p>
                      Enter the 6-digit SMS verification code sent to{' '}
                      <strong className="text-slate-800 dark:text-slate-200 font-mono">
                        {destinationInput || mfaChallenge.masked_phone || 'your phone'}
                      </strong>.
                    </p>
                    <button
                      type="button"
                      onClick={handleResendOTP}
                      disabled={sendingOTP || resendCooldown > 0}
                      className="text-xs font-medium text-orange-600 dark:text-orange-400 hover:underline disabled:opacity-50 disabled:no-underline flex items-center gap-1"
                    >
                      <IconRefresh className={`h-3 w-3 ${sendingOTP ? 'animate-spin' : ''}`} />
                      {resendCooldown > 0 ? `Resend code in ${resendCooldown}s` : 'Resend SMS Code'}
                    </button>
                  </div>
                )}
                {selectedFactor === 'recovery_code' && (
                  <p>
                    Enter one of your 10-character emergency backup recovery codes (e.g.{' '}
                    <span className="font-mono font-semibold">A1B2C-D3E4F</span>). Each code can only be used once.
                  </p>
                )}
              </div>

              {/* Code Input */}
              <div>
                <label htmlFor="two-factor-code" className="sr-only">
                  Two-factor verification or recovery code
                </label>
                <input
                  id="two-factor-code"
                  type="text"
                  autoFocus
                  required
                  autoComplete="one-time-code"
                  value={otpCode}
                  onChange={(e) => {
                    const val = selectedFactor === 'recovery_code' ? e.target.value.toUpperCase() : e.target.value.trim();
                    setOtpCode(val);
                  }}
                  maxLength={selectedFactor === 'recovery_code' ? 12 : 6}
                  placeholder={selectedFactor === 'recovery_code' ? 'XXXXX-XXXXX' : '000000'}
                  className="w-full text-center tracking-[0.3em] font-mono text-xl py-3 rounded-xl border border-slate-200 dark:border-white/10 bg-slate-50 dark:bg-white/[0.03] text-slate-900 dark:text-slate-100 placeholder:text-slate-400 dark:placeholder:text-slate-600 outline-none focus:border-orange-500 focus:ring-2 focus:ring-orange-500/20 transition font-bold"
                />
              </div>

              {/* Remember This Device Option */}
              <label className="flex items-center gap-2.5 cursor-pointer text-xs text-slate-600 dark:text-slate-300 select-none py-1">
                <input
                  type="checkbox"
                  checked={rememberDevice}
                  onChange={(e) => setRememberDevice(e.target.checked)}
                  className="h-4 w-4 rounded border-slate-300 dark:border-white/20 text-orange-600 focus:ring-orange-500/30 accent-orange-600 cursor-pointer"
                />
                <span>Remember this device for 30 days</span>
              </label>

              <div className="space-y-2.5 pt-1">
                <button
                  type="submit"
                  disabled={loading || !otpCode}
                  className="w-full rounded-xl bg-orange-600 hover:bg-orange-500 disabled:opacity-60 text-white font-semibold py-2.5 text-sm shadow-sm shadow-orange-600/25 transition flex items-center justify-center gap-2"
                >
                  <IconCheck className="h-4 w-4" />
                  {loading ? 'Verifying 2nd Factor...' : 'Confirm & Authenticate'}
                </button>

                {mfaChallenge.allowed_methods.length > 1 && (
                  <button
                    type="button"
                    onClick={() => {
                      setShowTryAnotherWay(true);
                      setError(null);
                    }}
                    className="w-full py-1.5 text-xs font-semibold text-orange-600 dark:text-orange-400 hover:underline transition"
                  >
                    Try another way
                  </button>
                )}

                <button
                  type="button"
                  onClick={() => {
                    setMfaChallenge(null);
                    setError(null);
                    setOtpCode('');
                    setDestinationInput('');
                    setOtpSentForFactor(null);
                  }}
                  className="w-full py-1.5 text-xs font-medium text-slate-500 hover:text-slate-700 dark:text-slate-400 dark:hover:text-slate-200 transition"
                >
                  Cancel and return to password login
                </button>
              </div>
            </form>
          )
        ) : (
          /* Primary Login Form */
          <form
            onSubmit={handleSubmit}
            className="rounded-2xl border border-slate-200 dark:border-white/10 bg-white dark:bg-[#141b29] p-6 shadow-xl shadow-slate-900/5 dark:shadow-black/40 space-y-4"
          >
            {error && (
              <div className="flex items-start gap-2.5 rounded-xl border border-rose-500/30 bg-rose-500/10 p-3 text-xs text-rose-600 dark:text-rose-300">
                <IconAlertTriangle className="h-4 w-4 shrink-0 mt-0.5" />
                <span>{error}</span>
              </div>
            )}

            <div>
              <label
                htmlFor="staff-email"
                className="block text-xs font-semibold uppercase tracking-wider text-slate-500 dark:text-slate-400 mb-1.5"
              >
                Staff Email
              </label>
              <AppInput
                id="staff-email"
                controlSize="lg"
                type="email"
                autoFocus
                required
                value={email}
                onChange={(e) => setEmail(e.target.value)}
                placeholder="admin@anitrack.local"
                prefixIcon={<IconMail className="h-4 w-4" />}
              />
            </div>

            <div>
              <label
                htmlFor="staff-password"
                className="block text-xs font-semibold uppercase tracking-wider text-slate-500 dark:text-slate-400 mb-1.5"
              >
                Password
              </label>
              <AppInput
                id="staff-password"
                controlSize="lg"
                type={showPassword ? 'text' : 'password'}
                required
                value={password}
                onChange={(e) => setPassword(e.target.value)}
                placeholder="••••••••••••"
                prefixIcon={<IconLock className="h-4 w-4" />}
                suffixAction={
                  <button
                    type="button"
                    onClick={() => setShowPassword(!showPassword)}
                    className="px-1.5 py-1 text-xs font-medium text-slate-400 hover:text-slate-600 dark:hover:text-slate-200 transition cursor-pointer"
                  >
                    {showPassword ? 'Hide' : 'Show'}
                  </button>
                }
              />
            </div>

            <AppButton
              type="submit"
              variant="primary"
              size="lg"
              fullWidth
              isLoading={loading}
              leftIcon={!loading ? <IconShield className="h-4 w-4" /> : undefined}
              className="mt-2"
            >
              {loading ? 'Authenticating...' : 'Sign In to Control Plane'}
            </AppButton>
          </form>
        )}

        <div className="text-center text-xs text-slate-600 dark:text-slate-400 space-y-1">
          <div>AniTrack High-Performance Anime Telemetry & Catalog Architecture</div>
          <div className="font-mono text-[11px] text-slate-600 dark:text-slate-400">
            Encrypted TLS • Session Guard • Zero Emojis
          </div>
        </div>
      </div>
    </div>
  );
};
