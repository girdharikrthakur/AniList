import React, { useState } from 'react';
import { useMutation } from '@tanstack/react-query';
import {
  IconSend,
  IconCheckCircle,
  IconXCircle,
  IconLock,
} from '../MinimalistIcons';
import { AppButton } from '../ui';
import { adminApi } from '../../lib/api';
import { extractErrorMessage } from '../../lib/errorUtils';
import type { SystemSettingItem } from '../../types/admin';

interface SettingsBroadcastTabProps {
  canWriteSettings: boolean;
  getSetting: (key: string) => SystemSettingItem | undefined;
  draftStrings: Record<string, string>;
  setDraftStrings: React.Dispatch<React.SetStateAction<Record<string, string>>>;
  handleSaveStringSetting: (key: string) => void;
  onToast: (msg: string, tone?: 'ok' | 'err') => void;
}

export const SettingsBroadcastTab: React.FC<SettingsBroadcastTabProps> = ({
  canWriteSettings,
  getSetting,
  draftStrings,
  setDraftStrings,
  handleSaveStringSetting,
  onToast,
}) => {
  const [broadcastTitle, setBroadcastTitle] = useState('');
  const [broadcastMessage, setBroadcastMessage] = useState('');
  const [broadcastAnimeId, setBroadcastAnimeId] = useState('');
  const [targetDiscord, setTargetDiscord] = useState(true);
  const [targetTelegram, setTargetTelegram] = useState(true);
  const [isTestMode, setIsTestMode] = useState(false);
  const [broadcastResults, setBroadcastResults] = useState<
    { platform: string; status: string; detail: string }[] | null
  >(null);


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

  return (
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
                  <label htmlFor="broadcast-headline" className="block font-medium text-slate-600 dark:text-slate-400 mb-1">
                    Announcement Headline
                  </label>
                  <input
                    id="broadcast-headline"
                    value={broadcastTitle}
                    onChange={(e) => setBroadcastTitle(e.target.value)}
                    placeholder="e.g. AniTrack Season Update: Spring 2025 Airing Schedule Live!"
                    className="w-full rounded-lg border border-slate-200 dark:border-white/10 bg-slate-50 dark:bg-white/[0.03] px-3 py-2 text-xs outline-none focus:border-orange-500"
                  />
                </div>

                <div>
                  <label htmlFor="broadcast-message-body" className="block font-medium text-slate-600 dark:text-slate-400 mb-1">
                    Announcement Message Body (Markdown Supported)
                  </label>
                  <textarea
                    id="broadcast-message-body"
                    rows={4}
                    value={broadcastMessage}
                    onChange={(e) => setBroadcastMessage(e.target.value)}
                    placeholder="Write announcement details, patch notes, or featured titles..."
                    className="w-full rounded-lg border border-slate-200 dark:border-white/10 bg-slate-50 dark:bg-white/[0.03] p-3 text-xs outline-none focus:border-orange-500 resize-none font-mono"
                  />
                </div>

                <div className="grid grid-cols-1 sm:grid-cols-2 gap-3">
                  <div>
                    <label htmlFor="broadcast-anime-id" className="block font-medium text-slate-600 dark:text-slate-400 mb-1">
                      Featured Anime ID (Optional Cover Embed)
                    </label>
                    <input
                      id="broadcast-anime-id"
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
                  <label htmlFor="broadcast-discord-webhook" className="block font-medium text-slate-600 dark:text-slate-400 mb-1">
                    Discord Webhook URL
                  </label>
                  <div className="flex gap-2">
                    <input
                      id="broadcast-discord-webhook"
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
                  <label htmlFor="broadcast-telegram-token" className="block font-medium text-slate-600 dark:text-slate-400 mb-1">
                    Telegram Bot Token
                  </label>
                  <div className="flex gap-2">
                    <input
                      id="broadcast-telegram-token"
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
                  <label htmlFor="broadcast-telegram-channel" className="block font-medium text-slate-600 dark:text-slate-400 mb-1">
                    Telegram Target Channel ID
                  </label>
                  <div className="flex gap-2">
                    <input
                      id="broadcast-telegram-channel"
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
  );
};
