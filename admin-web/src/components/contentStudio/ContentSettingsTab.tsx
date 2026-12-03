import React, { useState, useEffect } from 'react';
import {
  IconSettings,
  IconCheckCircle,
  IconAlertTriangle,
  IconRefresh,
  IconLayers,
  IconSliders,
} from '../MinimalistIcons';
import { LlmProviderConfigPanel } from '../LlmProviderConfigPanel';
import type { ContentStudioSettings, LlmProviderType } from '../../types/admin';

interface ContentSettingsTabProps {
  settings?: ContentStudioSettings;
  isLoading: boolean;
  onSaveSettings: (settings: Partial<ContentStudioSettings>) => void;
  onToast: (msg: string, type?: 'success' | 'error') => void;
}

export const ContentSettingsTab: React.FC<ContentSettingsTabProps> = ({
  settings,
  isLoading,
  onSaveSettings,
  onToast,
}) => {
  const [internalInterest, setInternalInterest] = useState<number>(settings?.weights.internal_interest ?? 25);
  const [momentum, setMomentum] = useState<number>(settings?.weights.momentum ?? 20);
  const [externalSignals, setExternalSignals] = useState<number>(settings?.weights.external_signals ?? 20);
  const [contentGap, setContentGap] = useState<number>(settings?.weights.content_gap ?? 15);
  const [searchInterest, setSearchInterest] = useState<number>(settings?.weights.search_interest ?? 10);
  const [freshness, setFreshness] = useState<number>(settings?.weights.freshness ?? 10);

  const [llmProvider, setLlmProvider] = useState<LlmProviderType>(
    settings?.llm_provider ?? 'ollama'
  );
  const [llmEndpoint, setLlmEndpoint] = useState<string>(
    settings?.llm_endpoint ?? settings?.ollama_endpoint ?? 'http://localhost:11434'
  );
  const [llmModel, setLlmModel] = useState<string>(settings?.llm_model ?? '');
  const [llmApiKey, setLlmApiKey] = useState<string>('');
  const [clearApiKey, setClearApiKey] = useState<boolean>(false);
  const [llmTemperature, setLlmTemperature] = useState<number>(settings?.llm_temperature ?? 0.7);
  const [llmMaxTokens, setLlmMaxTokens] = useState<number>(settings?.llm_max_tokens ?? 4096);
  const [ollamaEndpoint, setOllamaEndpoint] = useState<string>(
    settings?.ollama_endpoint ?? 'http://localhost:11434'
  );
  const [defaultTone, setDefaultTone] = useState<string>(
    settings?.default_tone ?? 'analytical'
  );
  const [defaultAudience, setDefaultAudience] = useState<string>(
    settings?.default_audience ?? 'lore'
  );
  const [autoFactCheck, setAutoFactCheck] = useState<boolean>(
    settings?.auto_fact_check ?? true
  );

  useEffect(() => {
    if (settings) {
      setInternalInterest(settings.weights.internal_interest);
      setMomentum(settings.weights.momentum);
      setExternalSignals(settings.weights.external_signals);
      setContentGap(settings.weights.content_gap);
      setSearchInterest(settings.weights.search_interest);
      setFreshness(settings.weights.freshness);
      setLlmProvider(settings.llm_provider);
      setLlmEndpoint(settings.llm_endpoint || settings.ollama_endpoint || '');
      setLlmModel(settings.llm_model || '');
      setLlmTemperature(settings.llm_temperature ?? 0.7);
      setLlmMaxTokens(settings.llm_max_tokens ?? 4096);
      setLlmApiKey('');
      setClearApiKey(false);
      setOllamaEndpoint(settings.ollama_endpoint);
      setDefaultTone(settings.default_tone);
      setDefaultAudience(settings.default_audience);
      setAutoFactCheck(settings.auto_fact_check);
    }
  }, [settings]);

  const totalWeight =
    internalInterest +
    momentum +
    externalSignals +
    contentGap +
    searchInterest +
    freshness;

  const handleSave = (e: React.FormEvent) => {
    e.preventDefault();
    if (totalWeight !== 100) {
      onToast(`Signal weights must sum to exactly 100% (currently ${totalWeight}%)`, 'error');
      return;
    }

    onSaveSettings({
      weights: {
        internal_interest: internalInterest,
        momentum,
        external_signals: externalSignals,
        content_gap: contentGap,
        search_interest: searchInterest,
        freshness,
      },
      llm_provider: llmProvider,
      llm_endpoint: llmEndpoint,
      llm_model: llmModel,
      ...(clearApiKey ? { clear_api_key: true } : llmApiKey.trim() ? { llm_api_key: llmApiKey.trim() } : {}),
      llm_temperature: llmTemperature,
      llm_max_tokens: llmMaxTokens,
      ollama_endpoint: ollamaEndpoint,
      default_tone: defaultTone,
      default_audience: defaultAudience,
      auto_fact_check: autoFactCheck,
    });
  };

  const handleResetDefaults = () => {
    setInternalInterest(25);
    setMomentum(20);
    setExternalSignals(20);
    setContentGap(15);
    setSearchInterest(10);
    setFreshness(10);
    onToast('Reset signal weights to balanced default ratios', 'success');
  };

  return (
    <div className="space-y-6">
      {/* Header Bar */}
      <div className="flex flex-col gap-4 sm:flex-row sm:items-center sm:justify-between rounded-2xl border border-slate-200/80 dark:border-white/[0.08] bg-white/70 dark:bg-[#141b29]/80 p-5 backdrop-blur-md shadow-xs">
        <div>
          <div className="flex items-center gap-2">
            <div className="flex h-8 w-8 items-center justify-center rounded-xl bg-orange-500/10 text-orange-600 dark:text-orange-400">
              <IconSettings size={18} />
            </div>
            <h2 className="text-base font-bold text-slate-900 dark:text-white">
              Studio Configuration &amp; Signal Weight Tuning
            </h2>
          </div>
          <p className="mt-1 text-xs text-slate-500 dark:text-slate-400">
            Calibrate algorithmic scoring multipliers, fact-checking policies, and LLM inference providers
          </p>
        </div>

        <button
          onClick={handleResetDefaults}
          className="inline-flex items-center gap-1.5 rounded-xl border border-slate-200 dark:border-white/10 bg-white dark:bg-slate-900 px-3.5 py-2 text-xs font-semibold text-slate-700 dark:text-slate-200 hover:bg-slate-50 dark:hover:bg-slate-800 transition"
        >
          <IconRefresh size={13} />
          <span>Restore Default Weights</span>
        </button>
      </div>

      <form onSubmit={handleSave} className="space-y-6">
        {/* Signal Weight Tuning Card */}
        <div className="rounded-2xl border border-slate-200/80 dark:border-white/[0.08] bg-white/70 dark:bg-[#141b29]/80 p-5 backdrop-blur-md shadow-xs space-y-4">
          <div className="flex items-center justify-between pb-2 border-b border-slate-200/80 dark:border-white/[0.08]">
            <div>
              <h3 className="text-sm font-bold text-slate-900 dark:text-white">
                Deterministic Opportunity Scoring Formula
              </h3>
              <p className="text-xs text-slate-500 dark:text-slate-400">
                Adjust the sensitivity of the 6 core discovery vectors. Total allocation must equal 100%.
              </p>
            </div>
            <div className="flex items-center gap-2">
              <span className="text-xs text-slate-400">Total:</span>
              <span
                className={`font-mono text-sm font-bold ${
                  totalWeight === 100
                    ? 'text-emerald-500'
                    : 'text-rose-500'
                }`}
              >
                {totalWeight}%
              </span>
            </div>
          </div>

          <div className="grid grid-cols-1 md:grid-cols-2 gap-6">
            {/* 1. Internal Interest */}
            <div className="space-y-2">
              <div className="flex justify-between text-xs">
                <span className="font-semibold text-slate-800 dark:text-slate-200">
                  Internal User Interest (25% default)
                </span>
                <span className="font-mono font-bold text-orange-600 dark:text-orange-400">
                  {internalInterest}%
                </span>
              </div>
              <input
                type="range"
                min="0"
                max="50"
                value={internalInterest}
                onChange={(e) => setInternalInterest(Number(e.target.value))}
                className="w-full accent-orange-600 cursor-pointer"
              />
              <p className="text-[11px] text-slate-500">
                Watchlist adds, anime catalog page views, and character bookmark rates.
              </p>
            </div>

            {/* 2. Momentum Velocity */}
            <div className="space-y-2">
              <div className="flex justify-between text-xs">
                <span className="font-semibold text-slate-800 dark:text-slate-200">
                  Momentum &amp; Velocity (20% default)
                </span>
                <span className="font-mono font-bold text-emerald-600 dark:text-emerald-400">
                  {momentum}%
                </span>
              </div>
              <input
                type="range"
                min="0"
                max="50"
                value={momentum}
                onChange={(e) => setMomentum(Number(e.target.value))}
                className="w-full accent-emerald-600 cursor-pointer"
              />
              <p className="text-[11px] text-slate-500">
                Week-over-week growth acceleration across user activity events.
              </p>
            </div>

            {/* 3. External Signals */}
            <div className="space-y-2">
              <div className="flex justify-between text-xs">
                <span className="font-semibold text-slate-800 dark:text-slate-200">
                  External Signals (20% default)
                </span>
                <span className="font-mono font-bold text-blue-600 dark:text-blue-400">
                  {externalSignals}%
                </span>
              </div>
              <input
                type="range"
                min="0"
                max="50"
                value={externalSignals}
                onChange={(e) => setExternalSignals(Number(e.target.value))}
                className="w-full accent-blue-600 cursor-pointer"
              />
              <p className="text-[11px] text-slate-500">
                Reddit discussions, AniList trending tags, and social volume.
              </p>
            </div>

            {/* 4. Content Gap */}
            <div className="space-y-2">
              <div className="flex justify-between text-xs">
                <span className="font-semibold text-slate-800 dark:text-slate-200">
                  Content Gap &amp; Underserved Topics (15% default)
                </span>
                <span className="font-mono font-bold text-purple-600 dark:text-purple-400">
                  {contentGap}%
                </span>
              </div>
              <input
                type="range"
                min="0"
                max="50"
                value={contentGap}
                onChange={(e) => setContentGap(Number(e.target.value))}
                className="w-full accent-purple-600 cursor-pointer"
              />
              <p className="text-[11px] text-slate-500">
                High user search volume with low competition and few published guides.
              </p>
            </div>

            {/* 5. Search Intent */}
            <div className="space-y-2">
              <div className="flex justify-between text-xs">
                <span className="font-semibold text-slate-800 dark:text-slate-200">
                  Search Intent &amp; Queries (10% default)
                </span>
                <span className="font-mono font-bold text-amber-600 dark:text-amber-400">
                  {searchInterest}%
                </span>
              </div>
              <input
                type="range"
                min="0"
                max="50"
                value={searchInterest}
                onChange={(e) => setSearchInterest(Number(e.target.value))}
                className="w-full accent-amber-600 cursor-pointer"
              />
              <p className="text-[11px] text-slate-500">
                Direct in-app search query frequency and zero-result search spikes.
              </p>
            </div>

            {/* 6. Freshness */}
            <div className="space-y-2">
              <div className="flex justify-between text-xs">
                <span className="font-semibold text-slate-800 dark:text-slate-200">
                  Freshness &amp; News Recency (10% default)
                </span>
                <span className="font-mono font-bold text-rose-600 dark:text-rose-400">
                  {freshness}%
                </span>
              </div>
              <input
                type="range"
                min="0"
                max="50"
                value={freshness}
                onChange={(e) => setFreshness(Number(e.target.value))}
                className="w-full accent-rose-600 cursor-pointer"
              />
              <p className="text-[11px] text-slate-500">
                Recency of official releases, trailers, or studio broadcast announcements.
              </p>
            </div>
          </div>
        </div>

        {/* LLM & Model Settings Card (Shared Multi-Provider Panel with Dynamic Model Discovery) */}
        <LlmProviderConfigPanel
          externalSettings={settings}
          showSaveButton={false}
          onToast={(msg, tone) => onToast(msg, tone === 'err' ? 'error' : 'success')}
          onFieldChange={(partial) => {
            if (partial.llm_provider) setLlmProvider(partial.llm_provider);
            if (partial.llm_endpoint !== undefined) setLlmEndpoint(partial.llm_endpoint || '');
            if (partial.llm_model !== undefined) setLlmModel(partial.llm_model);
            if (partial.ollama_endpoint !== undefined) setOllamaEndpoint(partial.ollama_endpoint);
            if (partial.llm_api_key !== undefined) setLlmApiKey(partial.llm_api_key);
            if (partial.clear_api_key !== undefined) setClearApiKey(partial.clear_api_key);
            if (partial.llm_temperature !== undefined) setLlmTemperature(partial.llm_temperature);
            if (partial.llm_max_tokens !== undefined) setLlmMaxTokens(partial.llm_max_tokens);
          }}
        />

        <div className="rounded-2xl border border-slate-200/80 dark:border-white/[0.08] bg-white/70 dark:bg-[#141b29]/80 p-5 backdrop-blur-md shadow-xs">
          <label className="inline-flex items-center gap-2 text-xs font-semibold text-slate-700 dark:text-slate-300 cursor-pointer">
            <input
              type="checkbox"
              checked={autoFactCheck}
              onChange={(e) => setAutoFactCheck(e.target.checked)}
              className="h-4 w-4 rounded border-slate-300 text-orange-600 focus:ring-orange-500"
            />
            <span>Automated Cross-Verification Against Fact-Check Database</span>
          </label>
        </div>

        {/* Save Button */}
        <div className="flex items-center justify-end gap-3">
          <button
            type="submit"
            className="rounded-xl bg-orange-600 px-6 py-2.5 text-xs font-semibold text-white shadow-xs hover:bg-orange-500 transition"
          >
            Save Configuration
          </button>
        </div>
      </form>
    </div>
  );
};
