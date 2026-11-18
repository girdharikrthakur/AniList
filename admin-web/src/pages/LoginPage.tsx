import React, { useState } from 'react';
import {
  IconShield,
  IconLock,
  IconMail,
  IconAlertTriangle,
  IconCheck,
} from '../components/MinimalistIcons';
import { loginAdmin } from '../lib/api';
import type { UserProfile } from '../types/admin';

interface LoginPageProps {
  onSuccess: (user: UserProfile) => void;
}

export const LoginPage: React.FC<LoginPageProps> = ({ onSuccess }) => {
  const [email, setEmail] = useState('');
  const [password, setPassword] = useState('');
  const [showPassword, setShowPassword] = useState(false);
  const [error, setError] = useState<string | null>(null);
  const [loading, setLoading] = useState(false);

  const handleSubmit = async (e: React.FormEvent) => {
    e.preventDefault();
    setError(null);
    setLoading(true);
    try {
      const { user } = await loginAdmin(email.trim(), password);
      onSuccess(user);
    } catch (err: unknown) {
      const msg =
        (err as { response?: { data?: { detail?: string } }; message?: string })?.response?.data
          ?.detail ||
        (err as Error)?.message ||
        'Authentication failed';
      setError(msg);
    } finally {
      setLoading(false);
    }
  };

  return (
    <div className="min-h-screen bg-slate-50 dark:bg-[#090d14] text-slate-900 dark:text-slate-100 flex items-center justify-center p-6">
      <div className="w-full max-w-md space-y-6">
        <div className="text-center space-y-2">
          <div className="inline-flex h-12 w-12 items-center justify-center rounded-2xl bg-gradient-to-br from-orange-500 to-orange-600 text-white shadow-lg shadow-orange-500/25">
            <IconShield className="h-6 w-6" />
          </div>
          <h1 className="text-2xl font-bold tracking-tight">AniTrack Control Plane</h1>
          <p className="text-sm text-slate-500 dark:text-slate-400">
            Sign in with a privileged staff account to manage catalog, curations, users, and telemetry.
          </p>
        </div>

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
            <div className="relative">
              <IconMail className="absolute left-3 top-1/2 -translate-y-1/2 h-4 w-4 text-slate-400" />
              <input
                id="staff-email"
                name="username"
                type="email"
                required
                autoComplete="username"
                spellCheck={false}
                enterKeyHint="next"
                value={email}
                onChange={(e) => setEmail(e.target.value)}
                placeholder="admin@anitrack.local"
                className="w-full rounded-xl border border-slate-200 dark:border-white/10 bg-slate-50 dark:bg-white/[0.03] pl-9 pr-3 py-2.5 text-sm outline-none focus:border-orange-500 focus:ring-2 focus:ring-orange-500/20 transition"
              />
            </div>
          </div>

          <div>
            <div className="flex items-center justify-between mb-1.5">
              <label
                htmlFor="staff-password"
                className="block text-xs font-semibold uppercase tracking-wider text-slate-500 dark:text-slate-400"
              >
                Password
              </label>
              <button
                type="button"
                onClick={() => setShowPassword(!showPassword)}
                className="text-[11px] font-medium text-orange-600 dark:text-orange-400 hover:underline"
              >
                {showPassword ? 'Hide' : 'Show'}
              </button>
            </div>
            <div className="relative">
              <IconLock className="absolute left-3 top-1/2 -translate-y-1/2 h-4 w-4 text-slate-400" />
              <input
                id="staff-password"
                name="current-password"
                type={showPassword ? 'text' : 'password'}
                required
                autoComplete="current-password"
                enterKeyHint="done"
                value={password}
                onChange={(e) => setPassword(e.target.value)}
                placeholder="••••••••••••"
                className="w-full rounded-xl border border-slate-200 dark:border-white/10 bg-slate-50 dark:bg-white/[0.03] pl-9 pr-14 py-2.5 text-sm outline-none focus:border-orange-500 focus:ring-2 focus:ring-orange-500/20 transition"
              />
            </div>
          </div>

          <button
            type="submit"
            disabled={loading}
            className="w-full rounded-xl bg-orange-600 hover:bg-orange-500 disabled:opacity-60 text-white font-semibold py-2.5 text-sm shadow-sm shadow-orange-600/25 transition flex items-center justify-center gap-2"
          >
            <IconCheck className="h-4 w-4" />
            {loading ? 'Verifying RBAC session...' : 'Enter Control Plane'}
          </button>
        </form>

        <div className="rounded-xl border border-slate-200 dark:border-white/10 bg-white/70 dark:bg-white/[0.02] p-4 text-xs text-slate-600 dark:text-slate-400 space-y-1.5">
          <div className="flex items-center gap-1.5 font-semibold text-slate-800 dark:text-slate-200">
            <span className="font-mono text-orange-500 font-bold">$</span>
            First-time Admin Bootstrap
          </div>
          <p className="leading-relaxed">
            Create or promote a <code className="font-mono text-orange-600 dark:text-orange-400">super_admin</code> via CLI inside{' '}
            <code className="font-mono">backend/</code>:
          </p>
          <pre className="rounded-lg bg-slate-900 text-slate-100 p-2.5 font-mono text-[11px] overflow-x-auto">
            python -m scripts.create_admin --email admin@anitrack.local --username admin --role super_admin
          </pre>
        </div>
      </div>
    </div>
  );
};
