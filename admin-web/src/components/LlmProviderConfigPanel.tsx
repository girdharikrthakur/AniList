import React, { useState, useEffect, useRef } from 'react';
import { useMutation, useQuery, useQueryClient } from '@tanstack/react-query';
import {
  IconZap,
  IconServer,
  IconKey,
  IconCheckCircle,
  IconXCircle,
  IconRefresh,
  IconTrash,
  IconEye,
  IconEyeOff,
} from './MinimalistIcons';
import { contentStudioApi } from '../lib/api';
import { extractErrorMessage } from '../lib/errorUtils';
import { CustomSelect } from './CustomDropdown';
import type {
  ContentStudioSettings,
  ContentStudioTestLlmResponse,
  LlmProviderType,
} from '../types/admin';

interface LlmPreset {
  id: string;
  label: string;
  badge: string;
  provider: LlmProviderType;
  endpoint: string;
}

const LLM_PRESETS: LlmPreset[] = [
  { id: 'ollama', label: 'Ollama (Local)', badge: 'Local', provider: 'ollama', endpoint: 'http://localhost:11434' },
  { id: 'lmstudio', label: 'LM Studio', badge: 'Local', provider: 'openai_compatible', endpoint: 'http://localhost:1234/v1' },
  { id: 'vllm', label: 'vLLM / llama.cpp', badge: 'Local', provider: 'openai_compatible', endpoint: 'http://localhost:8000/v1' },
  { id: 'gemini', label: 'Google Gemini', badge: 'Cloud', provider: 'gemini', endpoint: 'https://generativelanguage.googleapis.com' },
  { id: 'openai', label: 'OpenAI', badge: 'Cloud', provider: 'openai', endpoint: 'https://api.openai.com/v1' },
  { id: 'anthropic', label: 'Anthropic Claude', badge: 'Cloud', provider: 'anthropic', endpoint: 'https://api.anthropic.com' },
  { id: 'groq', label: 'Groq', badge: 'Cloud', provider: 'openai', endpoint: 'https://api.groq.com/openai/v1' },
  { id: 'openrouter', label: 'OpenRouter', badge: 'Cloud', provider: 'openai', endpoint: 'https://openrouter.ai/api/v1' },
  { id: 'deepseek', label: 'DeepSeek', badge: 'Cloud', provider: 'openai', endpoint: 'https://api.deepseek.com/v1' },
];

const PROVIDER_LABELS: Record<LlmProviderType, string> = {
  ollama: 'Ollama Local API (/api/tags & /api/generate)',
  openai_compatible: 'Local OpenAI-Compatible (LM Studio, vLLM, llama.cpp, LocalAI)',
  gemini: 'Google Gemini API (generativelanguage.googleapis.com)',
  openai: 'OpenAI & Compatible Cloud APIs (/v1/models & /chat/completions)',
  anthropic: 'Anthropic Claude Messages API (/v1/models & /v1/messages)',
};

const DEFAULT_ENDPOINTS: Record<LlmProviderType, string> = {
  ollama: 'http://localhost:11434',
  openai_compatible: 'http://localhost:1234/v1',
  gemini: 'https://generativelanguage.googleapis.com',
  openai: 'https://api.openai.com/v1',
  anthropic: 'https://api.anthropic.com',
};

interface LlmProviderConfigPanelProps {
  externalSettings?: ContentStudioSettings;
  showSaveButton?: boolean;
  disabled?: boolean;
  onToast: (msg: string, tone?: 'ok' | 'err') => void;
  onFieldChange?: (partial: Partial<ContentStudioSettings>) => void;
}

export const LlmProviderConfigPanel: React.FC<LlmProviderConfigPanelProps> = ({
  externalSettings,
  showSaveButton = true,
  disabled = false,
  onToast,
  onFieldChange,
}) => {
  const qc = useQueryClient();
  const hydratedRef = useRef(false);

  const settingsQuery = useQuery({
    queryKey: ['content-studio-settings'],
    queryFn: contentStudioApi.getSettings,
    enabled: !externalSettings,
  });

  const activeSettings = externalSettings || settingsQuery.data;

  const [provider, setProvider] = useState<LlmProviderType>(
    activeSettings?.llm_provider || 'ollama'
  );
  const [endpoint, setEndpoint] = useState<string>(
    activeSettings?.llm_endpoint || activeSettings?.ollama_endpoint || 'http://localhost:11434'
  );
  const [model, setModel] = useState<string>(activeSettings?.llm_model || '');
  const [customModelMode, setCustomModelMode] = useState<boolean>(false);
  const [apiKeyInput, setApiKeyInput] = useState<string>('');
  const [showApiKey, setShowApiKey] = useState<boolean>(false);
  const [clearSavedKey, setClearSavedKey] = useState<boolean>(false);
  const [temperature, setTemperature] = useState<number>(activeSettings?.llm_temperature ?? 0.7);
  const [maxTokens, setMaxTokens] = useState<number>(activeSettings?.llm_max_tokens ?? 4096);
  const [testResult, setTestResult] = useState<ContentStudioTestLlmResponse | null>(null);
  const [discoveredModels, setDiscoveredModels] = useState<string[]>([]);

  useEffect(() => {
    if (activeSettings && !hydratedRef.current) {
      const nextProvider = activeSettings.llm_provider || 'ollama';
      const nextEndpoint =
        activeSettings.llm_endpoint ||
        activeSettings.ollama_endpoint ||
        DEFAULT_ENDPOINTS[nextProvider];
      setProvider(nextProvider);
      setEndpoint(nextEndpoint);
      setModel(activeSettings.llm_model || '');
      setTemperature(activeSettings.llm_temperature ?? 0.7);
      setMaxTokens(activeSettings.llm_max_tokens ?? 4096);
      setApiKeyInput('');
      setClearSavedKey(false);
      hydratedRef.current = true;
    }
  }, [activeSettings]);

  const probeMut = useMutation({
    mutationFn: (override?: { provider: LlmProviderType; endpoint: string }) =>
      contentStudioApi.testLlmConnection({
        provider: override?.provider ?? provider,
        endpoint: (override?.endpoint ?? endpoint).trim() || null,
        model: model.trim() || undefined,
        api_key: apiKeyInput.trim() || undefined,
        temperature,
        max_tokens: maxTokens,
      }),
    onSuccess: (res, override) => {
      setTestResult(res);
      setDiscoveredModels(res.models_available || []);
      if (res.success) {
        onToast(`${res.message} (${res.latency_ms}ms)`, 'ok');
        const list = res.models_available || [];
        if (list.length > 0 && (!model.trim() || !list.includes(model.trim()))) {
          const picked = list[0];
          setModel(picked);
          setCustomModelMode(false);
          onFieldChange?.({
            llm_provider: override?.provider ?? provider,
            llm_endpoint: (override?.endpoint ?? endpoint).trim(),
            llm_model: picked,
          });
        }
      } else {
        onToast(res.message || res.error_detail || 'Failed to reach LLM API', 'err');
      }
    },
    onError: (err: unknown) => {
      onToast(extractErrorMessage(err, 'Failed to query LLM API models'), 'err');
    },
  });

  const saveMut = useMutation({
    mutationFn: (payload: Partial<ContentStudioSettings>) =>
      contentStudioApi.updateSettings(payload),
    onSuccess: (saved) => {
      hydratedRef.current = false;
      setApiKeyInput('');
      setClearSavedKey(false);
      qc.setQueryData(['content-studio-settings'], saved);
      qc.invalidateQueries({ queryKey: ['content-studio-settings'] });
      onToast('AI & Local LLM API configuration saved and activated', 'ok');
    },
    onError: (err: unknown) => {
      onToast(extractErrorMessage(err, 'Failed to save LLM API configuration'), 'err');
    },
  });

  // Automatically discover models on initial mount when using local endpoints or saved cloud key
  const autoFetchedOnceRef = useRef(false);
  useEffect(() => {
    if (!activeSettings || autoFetchedOnceRef.current) return;
    autoFetchedOnceRef.current = true;
    const initProvider = activeSettings.llm_provider || 'ollama';
    const isLocal = initProvider === 'ollama' || initProvider === 'openai_compatible';
    if (isLocal || activeSettings.has_api_key) {
      const initEndpoint =
        activeSettings.llm_endpoint ||
        activeSettings.ollama_endpoint ||
        DEFAULT_ENDPOINTS[initProvider];
      contentStudioApi
        .testLlmConnection({
          provider: initProvider,
          endpoint: initEndpoint,
          model: activeSettings.llm_model || undefined,
        })
        .then((res) => {
          if (res.models_available?.length) {
            setDiscoveredModels(res.models_available);
            if (!activeSettings.llm_model) {
              setModel(res.models_available[0]);
              onFieldChange?.({ llm_model: res.models_available[0] });
            }
          }
        })
        .catch(() => {
          // Ignore silent background discovery errors on mount
        });
    }
  }, [activeSettings]);

  const applyPreset = (preset: LlmPreset) => {
    setProvider(preset.provider);
    setEndpoint(preset.endpoint);
    setModel('');
    setDiscoveredModels([]);
    setCustomModelMode(false);
    setTestResult(null);
    onFieldChange?.({
      llm_provider: preset.provider,
      llm_endpoint: preset.endpoint,
      llm_model: '',
      ollama_endpoint: preset.provider === 'ollama' ? preset.endpoint : endpoint,
    });
    if (preset.badge === 'Local' || (activeSettings?.has_api_key && !clearSavedKey) || apiKeyInput.trim()) {
      probeMut.mutate({ provider: preset.provider, endpoint: preset.endpoint });
    }
  };

  const handleProviderSelect = (next: LlmProviderType) => {
    const nextEp = DEFAULT_ENDPOINTS[next];
    setProvider(next);
    setEndpoint(nextEp);
    setModel('');
    setDiscoveredModels([]);
    setCustomModelMode(false);
    setTestResult(null);
    onFieldChange?.({
      llm_provider: next,
      llm_endpoint: nextEp,
      llm_model: '',
    });
    if (next === 'ollama' || next === 'openai_compatible') {
      probeMut.mutate({ provider: next, endpoint: nextEp });
    }
  };

  const handleSave = () => {
    const payload: Partial<ContentStudioSettings> = {
      llm_provider: provider,
      llm_endpoint: endpoint.trim() || DEFAULT_ENDPOINTS[provider],
      llm_model: model.trim(),
      ollama_endpoint:
        provider === 'ollama'
          ? endpoint.trim() || 'http://localhost:11434'
          : activeSettings?.ollama_endpoint || 'http://localhost:11434',
      llm_temperature: temperature,
      llm_max_tokens: maxTokens,
    };
    if (clearSavedKey) {
      payload.clear_api_key = true;
    } else if (apiKeyInput.trim()) {
      payload.llm_api_key = apiKeyInput.trim();
    }
    saveMut.mutate(payload);
  };

  const isLocalProvider = provider === 'ollama' || provider === 'openai_compatible';
  const selectOptions = Array.from(
    new Set([...(model && !customModelMode ? [model] : []), ...discoveredModels].filter(Boolean))
  );

  return (
    <div className="rounded-xl border border-slate-200 dark:border-white/10 bg-white dark:bg-[#141b29] p-5 space-y-5 shadow-xs">
      <div className="flex flex-col sm:flex-row sm:items-center justify-between gap-3 pb-3 border-b border-slate-100 dark:border-white/5">
        <div>
          <h3 className="text-sm font-semibold flex items-center gap-2 text-slate-900 dark:text-white">
            <IconZap className="h-4 w-4 text-orange-500" />
            AI &amp; Local LLM Gateway Configuration
          </h3>
          <p className="text-[11px] text-slate-500 dark:text-slate-400 mt-0.5">
            Connect local servers (Ollama, LM Studio, vLLM, llama.cpp) or cloud APIs (Gemini, OpenAI, Anthropic Claude, Groq, OpenRouter, DeepSeek) with live dynamic model discovery.
          </p>
        </div>

        <div className="flex items-center gap-2 shrink-0">
          {activeSettings?.has_api_key && !clearSavedKey && (
            <span className="inline-flex items-center gap-1 rounded-full bg-emerald-500/10 border border-emerald-500/25 px-2.5 py-0.5 text-[10px] font-mono text-emerald-600 dark:text-emerald-400">
              Key Saved ({activeSettings.api_key_masked})
            </span>
          )}
          <span
            className={`rounded-full px-2.5 py-0.5 text-[10px] font-mono font-semibold border ${
              isLocalProvider
                ? 'bg-sky-500/10 text-sky-600 dark:text-sky-400 border-sky-500/25'
                : 'bg-purple-500/10 text-purple-600 dark:text-purple-400 border-purple-500/25'
            }`}
          >
            {isLocalProvider ? 'LOCAL API' : 'CLOUD API'}
          </span>
        </div>
      </div>

      {/* Quick Presets */}
      <div className="space-y-2">
        <div className="text-[11px] font-bold uppercase tracking-wider text-slate-500 dark:text-slate-400">
          Quick API Endpoint Presets (Local &amp; Cloud)
        </div>
        <div className="flex flex-wrap gap-1.5">
          {LLM_PRESETS.map((p) => {
            const isActivePreset =
              provider === p.provider &&
              endpoint.trim().replace(/\/+$/, '') === p.endpoint.replace(/\/+$/, '');
            return (
              <button
                key={p.id}
                type="button"
                onClick={() => applyPreset(p)}
                className={`inline-flex items-center gap-1.5 px-2.5 py-1.5 rounded-lg border text-[11px] font-semibold transition ${
                  isActivePreset
                    ? 'border-orange-500 bg-orange-500/10 text-orange-600 dark:text-orange-400'
                    : 'border-slate-200 dark:border-white/10 bg-slate-50 dark:bg-white/[0.02] text-slate-700 dark:text-slate-300 hover:border-slate-300 dark:hover:border-white/20'
                }`}
              >
                <span>{p.label}</span>
                <span
                  className={`text-[9px] px-1.5 py-0.5 rounded font-mono ${
                    p.badge === 'Local'
                      ? 'bg-sky-500/15 text-sky-600 dark:text-sky-400'
                      : 'bg-slate-200/80 dark:bg-white/10 text-slate-500 dark:text-slate-400'
                  }`}
                >
                  {p.badge}
                </span>
              </button>
            );
          })}
        </div>
      </div>

      {/* Core Fields Grid */}
      <div className="grid grid-cols-1 md:grid-cols-2 gap-4 text-xs">
        <div className="space-y-1">
          <label className="font-semibold text-slate-700 dark:text-slate-300 flex items-center gap-1.5">
            <IconServer className="h-3.5 w-3.5 text-slate-400" />
            API Protocol / Provider
          </label>
          <CustomSelect
            value={provider}
            onChange={(val) => handleProviderSelect(val as LlmProviderType)}
            size="md"
            className="w-full"
            options={(Object.keys(PROVIDER_LABELS) as LlmProviderType[]).map((key) => ({
              value: key,
              label: PROVIDER_LABELS[key],
            }))}
          />
        </div>

        <div className="space-y-1">
          <label htmlFor="llm-endpoint-url" className="font-semibold text-slate-700 dark:text-slate-300">
            Endpoint Base URL
          </label>
          <input
            id="llm-endpoint-url"
            type="text"
            value={endpoint}
            onChange={(e) => {
              setEndpoint(e.target.value);
              onFieldChange?.({
                llm_endpoint: e.target.value,
                ollama_endpoint: provider === 'ollama' ? e.target.value : undefined,
              });
            }}
            placeholder={DEFAULT_ENDPOINTS[provider]}
            className="w-full rounded-xl border border-slate-200 dark:border-white/10 bg-slate-50 dark:bg-white/[0.03] p-2.5 text-xs font-mono text-slate-900 dark:text-white outline-none focus:border-orange-500"
          />
        </div>

        <div className="space-y-1">
          <label htmlFor="llm-api-key" className="font-semibold text-slate-700 dark:text-slate-300 flex items-center justify-between">
            <span className="flex items-center gap-1.5">
              <IconKey className="h-3.5 w-3.5 text-slate-400" />
              API Key {isLocalProvider ? '(Optional for Local)' : '(Required for Cloud)'}
            </span>
            {activeSettings?.has_api_key && !clearSavedKey && (
              <button
                type="button"
                onClick={() => {
                  setClearSavedKey(true);
                  setApiKeyInput('');
                  onFieldChange?.({ clear_api_key: true, llm_api_key: '' });
                }}
                className="inline-flex items-center gap-1 text-[10px] text-rose-500 hover:underline"
              >
                <IconTrash className="h-3 w-3" />
                Clear Saved Key
              </button>
            )}
          </label>
          <div className="relative flex items-center">
            <input
              id="llm-api-key"
              type={showApiKey ? 'text' : 'password'}
              value={apiKeyInput}
              onChange={(e) => {
                setApiKeyInput(e.target.value);
                if (clearSavedKey) setClearSavedKey(false);
                onFieldChange?.({ llm_api_key: e.target.value, clear_api_key: false });
              }}
              placeholder={
                activeSettings?.has_api_key && !clearSavedKey
                  ? `Leave blank to keep saved (${activeSettings.api_key_masked})`
                  : isLocalProvider
                  ? 'Optional bearer token for secured local gateway'
                  : 'Paste provider API key...'
              }
              className="w-full rounded-xl border border-slate-200 dark:border-white/10 bg-slate-50 dark:bg-white/[0.03] p-2.5 pr-9 text-xs font-mono text-slate-900 dark:text-white outline-none focus:border-orange-500"
            />
            <button
              type="button"
              onClick={() => setShowApiKey((v) => !v)}
              className="absolute right-2.5 text-slate-400 hover:text-slate-700 dark:hover:text-slate-200"
              aria-label={showApiKey ? 'Hide API key' : 'Show API key'}
            >
              {showApiKey ? <IconEyeOff className="h-4 w-4" /> : <IconEye className="h-4 w-4" />}
            </button>
          </div>
        </div>

        {/* Dynamic Model Selector */}
        <div className="space-y-1">
          <div className="flex items-center justify-between">
            <label className="font-semibold text-slate-700 dark:text-slate-300">
              Active Model ({discoveredModels.length > 0 ? `${discoveredModels.length} live` : 'Dynamic'})
            </label>
            <div className="flex items-center gap-2">
              <button
                type="button"
                disabled={probeMut.isPending}
                onClick={() => probeMut.mutate(undefined)}
                className="inline-flex items-center gap-1 text-[10px] font-semibold text-orange-600 dark:text-orange-400 hover:underline disabled:opacity-50"
              >
                <IconRefresh className={`h-3 w-3 ${probeMut.isPending ? 'animate-spin' : ''}`} />
                Fetch Models
              </button>
              <button
                type="button"
                onClick={() => setCustomModelMode((v) => !v)}
                className="text-[10px] text-slate-500 hover:text-slate-800 dark:hover:text-slate-200 underline"
              >
                {customModelMode ? 'Use Dropdown' : 'Enter Custom ID'}
              </button>
            </div>
          </div>

          {!customModelMode && selectOptions.length > 0 ? (
            <CustomSelect
              value={model}
              onChange={(val) => {
                setModel(val);
                onFieldChange?.({ llm_model: val });
              }}
              size="md"
              searchable={true}
              placeholder="-- Select a fetched model --"
              className="w-full"
              buttonClassName="font-mono"
              options={selectOptions.map((m) => ({
                value: m,
                label: m,
              }))}
            />
          ) : (
            <input
              type="text"
              aria-label="LLM model identifier"
              value={model}
              onChange={(e) => {
                setModel(e.target.value);
                onFieldChange?.({ llm_model: e.target.value });
              }}
              placeholder="Click 'Fetch Models' or type model identifier..."
              className="w-full rounded-xl border border-slate-200 dark:border-white/10 bg-slate-50 dark:bg-white/[0.03] p-2.5 text-xs font-mono text-slate-900 dark:text-white outline-none focus:border-orange-500"
            />
          )}
        </div>

        <div className="space-y-1">
          <div className="flex justify-between">
            <label htmlFor="llm-sampling-temp" className="font-semibold text-slate-700 dark:text-slate-300">
              Sampling Temperature
            </label>
            <span className="font-mono font-bold text-orange-500">{temperature.toFixed(1)}</span>
          </div>
          <input
            id="llm-sampling-temp"
            type="range"
            min="0"
            max="2"
            step="0.1"
            value={temperature}
            onChange={(e) => {
              const next = Number(e.target.value);
              setTemperature(next);
              onFieldChange?.({ llm_temperature: next });
            }}
            className="w-full accent-orange-600 cursor-pointer"
          />
        </div>

        <div className="space-y-1">
          <label htmlFor="llm-max-tokens" className="font-semibold text-slate-700 dark:text-slate-300">
            Max Output Tokens
          </label>
          <input
            id="llm-max-tokens"
            type="number"
            min={128}
            max={32768}
            step={128}
            value={maxTokens}
            onChange={(e) => {
              const next = Number(e.target.value);
              setMaxTokens(next);
              onFieldChange?.({ llm_max_tokens: next });
            }}
            className="w-full rounded-xl border border-slate-200 dark:border-white/10 bg-slate-50 dark:bg-white/[0.03] p-2.5 text-xs font-mono text-slate-900 dark:text-white outline-none focus:border-orange-500"
          />
        </div>
      </div>

      {/* Live Test & Discovery Status */}
      {testResult && (
        <div
          className={`rounded-xl border p-3 text-xs space-y-2 ${
            testResult.success
              ? 'border-emerald-500/30 bg-emerald-500/10 text-emerald-700 dark:text-emerald-300'
              : 'border-rose-500/30 bg-rose-500/10 text-rose-700 dark:text-rose-300'
          }`}
        >
          <div className="flex items-center justify-between gap-2">
            <span className="font-semibold flex items-center gap-1.5">
              {testResult.success ? (
                <IconCheckCircle className="h-4 w-4 shrink-0" />
              ) : (
                <IconXCircle className="h-4 w-4 shrink-0" />
              )}
              {testResult.message}
            </span>
            <span className="font-mono text-[10px] shrink-0">{testResult.latency_ms}ms</span>
          </div>
          {discoveredModels.length > 0 && (
            <div className="flex flex-wrap gap-1 pt-1">
              {discoveredModels.slice(0, 15).map((m) => (
                <button
                  key={m}
                  type="button"
                  onClick={() => {
                    setModel(m);
                    setCustomModelMode(false);
                    onFieldChange?.({ llm_model: m });
                  }}
                  className={`px-2 py-0.5 rounded font-mono text-[10px] border transition ${
                    model === m
                      ? 'bg-emerald-600 text-white border-emerald-600'
                      : 'bg-white/60 dark:bg-black/30 border-emerald-500/20 hover:border-emerald-500/50'
                  }`}
                >
                  {m}
                </button>
              ))}
            </div>
          )}
        </div>
      )}

      {/* Action Buttons */}
      <div className="flex flex-wrap items-center justify-end gap-2.5 pt-2 border-t border-slate-100 dark:border-white/5">
        <button
          type="button"
          disabled={disabled || probeMut.isPending}
          onClick={() => probeMut.mutate(undefined)}
          className="inline-flex items-center gap-1.5 rounded-xl border border-slate-200 dark:border-white/10 bg-slate-50 dark:bg-white/[0.03] hover:bg-slate-100 dark:hover:bg-white/[0.08] px-4 py-2 text-xs font-semibold text-slate-700 dark:text-slate-200 transition disabled:opacity-50"
        >
          <IconRefresh className={`h-3.5 w-3.5 ${probeMut.isPending ? 'animate-spin' : ''}`} />
          <span>{probeMut.isPending ? 'Fetching Models...' : 'Test & Fetch Models'}</span>
        </button>

        {showSaveButton && (
          <button
            type="button"
            disabled={disabled || saveMut.isPending}
            onClick={handleSave}
            className="inline-flex items-center gap-1.5 rounded-xl bg-orange-600 hover:bg-orange-500 disabled:opacity-50 px-5 py-2 text-xs font-semibold text-white shadow-xs transition"
          >
            <span>{saveMut.isPending ? 'Saving...' : 'Save LLM Configuration'}</span>
          </button>
        )}
      </div>
    </div>
  );
};
