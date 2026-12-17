import React, { useState, useEffect } from 'react';
import {
  IconSettings,
  IconRefresh,
  IconAlertTriangle,
} from '../MinimalistIcons';
import { CustomSelect } from '../CustomDropdown';
import { LlmProviderConfigPanel } from '../LlmProviderConfigPanel';
import type { ContentStudioSettings, LlmProviderType } from '../../types/admin';

interface ContentSettingsTabProps {
  settings?: ContentStudioSettings;
  isLoading: boolean;
  isSaving?: boolean;
  canEdit?: boolean;
  onSaveSettings: (settings: Partial<ContentStudioSettings>) => void;
  onToast: (msg: string, type?: 'success' | 'error') => void;
}

export const ContentSettingsTab: React.FC<ContentSettingsTabProps> = ({
  settings,
  isLoading,
  isSaving = false,
  canEdit = true,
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
  const [minOpportunityScore, setMinOpportunityScore] = useState<number>(
    settings?.min_opportunity_score ?? 75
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
      setMinOpportunityScore(settings.min_opportunity_score ?? 75);
      setAutoFactCheck(settings.auto_fact_check);
    }
  }, [settings]);

  const totalWeight = Number(
    (
      internalInterest +
      momentum +
      externalSignals +
      contentGap +
      searchInterest +
      freshness
    ).toFixed(2)
  );

  const handleSave = (e: React.FormEvent) => {
    e.preventDefault();
    if (!canEdit) {
      onToast('You do not have permission (settings:write) to save Content Studio settings', 'error');
      return;
    }
    if (Math.abs(totalWeight - 100) > 0.01) {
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
      min_opportunity_score: minOpportunityScore,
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
          type="button"
          disabled={!canEdit}
          onClick={handleResetDefaults}
          className="inline-flex items-center gap-1.5 rounded-xl border border-slate-200 dark:border-white/10 bg-white dark:bg-slate-900 px-3.5 py-2 text-xs font-semibold text-slate-700 dark:text-slate-200 hover:bg-slate-50 dark:hover:bg-slate-800 transition disabled:opacity-50"
        >
          <IconRefresh size={13} />
          <span>Restore Default Weights</span>
        </button>
      </div>

      {!canEdit && (
        <div className="rounded-xl border border-amber-500/30 bg-amber-500/10 px-4 py-3 text-xs text-amber-700 dark:text-amber-300 flex items-center gap-2">
          <IconAlertTriangle size={15} className="shrink-0" />
          <span>
            Read-only mode: your role does not include <code>settings:write</code> permission. Contact a Super Admin to save configuration changes.
          </span>
        </div>
      )}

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
                aria-label="Internal User Interest weight percentage"
                min="0"
                max="100"
                disabled={!canEdit}
                value={internalInterest}
                onChange={(e) => setInternalInterest(Number(e.target.value))}
                className="w-full accent-orange-600 cursor-pointer disabled:opacity-50"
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
                aria-label="Momentum and Velocity weight percentage"
                min="0"
                max="100"
                disabled={!canEdit}
                value={momentum}
                onChange={(e) => setMomentum(Number(e.target.value))}
                className="w-full accent-emerald-600 cursor-pointer disabled:opacity-50"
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
                aria-label="External Signals weight percentage"
                min="0"
                max="100"
                disabled={!canEdit}
                value={externalSignals}
                onChange={(e) => setExternalSignals(Number(e.target.value))}
                className="w-full accent-blue-600 cursor-pointer disabled:opacity-50"
              />
              <p className="text-[11px] text-slate-500">
                AniList/MAL average rating, tracking popularity, trending rank, and IMDb score.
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
                aria-label="Content Gap and Underserved Topics weight percentage"
                min="0"
                max="100"
                disabled={!canEdit}
                value={contentGap}
                onChange={(e) => setContentGap(Number(e.target.value))}
                className="w-full accent-purple-600 cursor-pointer disabled:opacity-50"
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
                aria-label="Search Intent and Queries weight percentage"
                min="0"
                max="100"
                disabled={!canEdit}
                value={searchInterest}
                onChange={(e) => setSearchInterest(Number(e.target.value))}
                className="w-full accent-amber-600 cursor-pointer disabled:opacity-50"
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
                aria-label="Freshness and News Recency weight percentage"
                min="0"
                max="100"
                disabled={!canEdit}
                value={freshness}
                onChange={(e) => setFreshness(Number(e.target.value))}
                className="w-full accent-rose-600 cursor-pointer disabled:opacity-50"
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
          disabled={!canEdit}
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

        {/* Editorial Generation Defaults */}
        <div className="rounded-2xl border border-slate-200/80 dark:border-white/[0.08] bg-white/70 dark:bg-[#141b29]/80 p-5 backdrop-blur-md shadow-xs space-y-4">
          <div>
            <h3 className="text-sm font-bold text-slate-900 dark:text-white">
              Default Production &amp; Filtering Preferences
            </h3>
            <p className="text-xs text-slate-500 dark:text-slate-400">
              Defaults pre-filled in Content Generator and opportunity thresholds
            </p>
          </div>

          <div className="grid grid-cols-1 md:grid-cols-3 gap-4 text-xs">
            <div className="space-y-1">
              <label className="font-semibold text-slate-700 dark:text-slate-300">
                Default Editorial Tone
              </label>
              <CustomSelect
                value={defaultTone}
                onChange={setDefaultTone}
                disabled={!canEdit}
                size="md"
                className="w-full"
                options={[
                  { value: 'analytical', label: 'Analytical & Insightful' },
                  { value: 'hype', label: 'High Energy & Hype' },
                  { value: 'storyteller', label: 'Narrative & Emotion-Driven' },
                  { value: 'critical', label: 'Debate Trigger & Critical' },
                ]}
              />
            </div>

            <div className="space-y-1">
              <label className="font-semibold text-slate-700 dark:text-slate-300">
                Default Target Audience
              </label>
              <CustomSelect
                value={defaultAudience}
                onChange={setDefaultAudience}
                disabled={!canEdit}
                size="md"
                className="w-full"
                options={[
                  { value: 'general', label: 'General / Casual Anime Watchers' },
                  { value: 'lore', label: 'Lore Enthusiasts & Manga Readers' },
                  { value: 'hardcore', label: 'Battle Power Scalers & Critics' },
                  { value: 'industry', label: 'Animation Sakuga & Studio Craft' },
                ]}
              />
            </div>

            <div className="space-y-1">
              <label htmlFor="csettings-min-opp-score" className="font-semibold text-slate-700 dark:text-slate-300">
                Min Opportunity Score ({minOpportunityScore})
              </label>
              <input
                id="csettings-min-opp-score"
                type="number"
                min={0}
                max={100}
                disabled={!canEdit}
                value={minOpportunityScore}
                onChange={(e) => setMinOpportunityScore(Math.max(0, Math.min(100, Number(e.target.value))))}
                className="w-full rounded-xl border border-slate-200 dark:border-white/10 bg-slate-50 dark:bg-white/[0.03] p-2.5 text-xs font-mono text-slate-900 dark:text-white disabled:opacity-50"
              />
            </div>
          </div>

          <label className="inline-flex items-center gap-2 text-xs font-semibold text-slate-700 dark:text-slate-300 cursor-pointer pt-1">
            <input
              type="checkbox"
              disabled={!canEdit}
              checked={autoFactCheck}
              onChange={(e) => setAutoFactCheck(e.target.checked)}
              className="h-4 w-4 rounded border-slate-300 text-orange-600 focus:ring-orange-500 disabled:opacity-50"
            />
            <span>Automated Cross-Verification Against Fact-Check Database</span>
          </label>
        </div>

        {/* Save Button */}
        <div className="flex items-center justify-end gap-3">
          <button
            type="submit"
            disabled={!canEdit || isSaving || isLoading}
            className="inline-flex items-center gap-2 rounded-xl bg-orange-600 px-6 py-2.5 text-xs font-semibold text-white shadow-xs hover:bg-orange-500 transition disabled:opacity-50"
          >
            {isSaving && <IconRefresh size={13} className="animate-spin" />}
            <span>{isSaving ? 'Saving Configuration...' : 'Save Configuration'}</span>
          </button>
        </div>
      </form>
    </div>
  );
};
