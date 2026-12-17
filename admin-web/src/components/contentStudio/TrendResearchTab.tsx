import React, { useState } from 'react';
import {
  IconCompass,
  IconCheckCircle,
  IconAlertTriangle,
  IconRefresh,
  IconArrowRight,
  IconLayers,
  IconGlobe,
  IconDownload,
  IconTrash,
} from '../MinimalistIcons';
import { useConfirm } from '../ConfirmModal';
import { sanitizeSafeUrl } from '../../lib/urlSafety';
import type {
  ContentResearchRecord,
  ResearchFindingItem,
  VerificationStatus,
} from '../../types/admin';

interface TrendResearchTabProps {
  records: ContentResearchRecord[];
  initialQuery?: string;
  isLoading: boolean;
  onExecuteResearch: (query: string, sources: string[]) => void;
  isSearching: boolean;
  onExtractFindings: (recordId: number) => Promise<ResearchFindingItem[]>;
  onDeleteRecord?: (recordId: number) => Promise<void>;
  onSendFindingsToGenerator: (findingsSummary: string, topic: string) => void;
  onToast: (msg: string, type?: 'success' | 'error') => void;
}

const RESEARCH_SOURCES = [
  { id: 'toho', label: 'Official Production Committee (TOHO / Aniplex / Kadokawa)' },
  { id: 'jikan', label: 'Jikan & MyAnimeList Verified News Feed' },
  { id: 'editorial', label: 'Manga Editorial & Weekly Shonen Magazine' },
  { id: 'sakuga', label: 'Sakuga Blog & Industry Animator Schedules' },
];

const isSafeUrl = (url?: string): boolean => {
  if (!url) return false;
  try {
    const parsed = new URL(url, window.location.origin);
    return parsed.protocol === 'http:' || parsed.protocol === 'https:';
  } catch {
    return false;
  }
};

export const TrendResearchTab: React.FC<TrendResearchTabProps> = ({
  records,
  initialQuery,
  isLoading,
  onExecuteResearch,
  isSearching,
  onExtractFindings,
  onDeleteRecord,
  onSendFindingsToGenerator,
  onToast,
}) => {
  const confirm = useConfirm();
  const [query, setQuery] = useState<string>(initialQuery || '');

  React.useEffect(() => {
    if (initialQuery) {
      setQuery(initialQuery);
    }
  }, [initialQuery]);
  const [selectedSources, setSelectedSources] = useState<string[]>(['toho', 'jikan', 'editorial']);
  const [statusFilter, setStatusFilter] = useState<string>('all');
  const [extractedFacts, setExtractedFacts] = useState<ResearchFindingItem[]>([]);
  const [extractedTopic, setExtractedTopic] = useState<string>('');
  const [isExtracting, setIsExtracting] = useState<boolean>(false);

  const toggleSource = (id: string) => {
    setSelectedSources((prev) =>
      prev.includes(id) ? prev.filter((s) => s !== id) : [...prev, id]
    );
  };

  const handleResearch = (e: React.FormEvent) => {
    e.preventDefault();
    if (!query.trim()) {
      onToast('Please enter a research topic or query', 'error');
      return;
    }
    onExecuteResearch(query.trim(), selectedSources);
  };

  const normalizeFinding = (item: ResearchFindingItem, fallbackSource?: string): ResearchFindingItem => ({
    ...item,
    claim: item.claim || item.statement || '',
    context: item.context || item.notes,
    source_name: item.source_name || item.source || fallbackSource,
  });

  const formatReliabilityPct = (score: number): number => {
    if (!Number.isFinite(score)) return 0;
    return score <= 1 ? Math.round(score * 100) : Math.round(score);
  };

  const parseFindings = (findingsJson: ContentResearchRecord['findings_json'], fallbackSource?: string): ResearchFindingItem[] => {
    if (!findingsJson) return [];
    if (Array.isArray(findingsJson)) {
      return (findingsJson as ResearchFindingItem[])
        .map((item) => normalizeFinding(item, fallbackSource))
        .filter((f) => Boolean(f.claim?.trim()));
    }
    if (typeof findingsJson === 'string') {
      try {
        const parsed = JSON.parse(findingsJson);
        if (Array.isArray(parsed)) {
          return parsed
            .map((item: ResearchFindingItem) => normalizeFinding(item, fallbackSource))
            .filter((f) => Boolean(f.claim?.trim()));
        }
        if (Array.isArray(parsed?.claims)) {
          return parsed.claims
            .map((item: ResearchFindingItem) => normalizeFinding(item, fallbackSource))
            .filter((f: ResearchFindingItem) => Boolean(f.claim?.trim()));
        }
      } catch {
        return [];
      }
    }
    return [];
  };

  const getVerificationBadge = (status: VerificationStatus) => {
    switch (status) {
      case 'verified_fact':
        return (
          <span className="inline-flex items-center gap-1 px-2.5 py-0.5 rounded-full text-[11px] font-semibold bg-emerald-500/10 text-emerald-500 border border-emerald-500/20">
            <IconCheckCircle size={11} />
            Verified Fact
          </span>
        );
      case 'theory':
        return (
          <span className="inline-flex items-center gap-1 px-2.5 py-0.5 rounded-full text-[11px] font-semibold bg-amber-500/10 text-amber-500 border border-amber-500/20">
            <IconAlertTriangle size={11} />
            Supported Theory
          </span>
        );
      case 'speculation':
        return (
          <span className="inline-flex items-center gap-1 px-2.5 py-0.5 rounded-full text-[11px] font-semibold bg-indigo-500/10 text-indigo-400 border border-indigo-500/20">
            <IconCompass size={11} />
            Speculation / Rumor
          </span>
        );
    }
  };

  const handleExtractSummary = async () => {
    setIsExtracting(true);
    try {
      const targetList = filteredRecords.length > 0 ? filteredRecords : records;
      const allFindings: ResearchFindingItem[] = [];
      targetList.forEach((r) => {
        const items = parseFindings(r.findings_json, r.source_name);
        allFindings.push(...items);
      });

      if (allFindings.length === 0 && targetList.length > 0 && onExtractFindings) {
        const extracted = await onExtractFindings(targetList[0].id);
        if (Array.isArray(extracted)) {
          extracted.forEach((item) => {
            const normalized = normalizeFinding(item, targetList[0].source_name);
            if (normalized.claim?.trim()) {
              allFindings.push(normalized);
            }
          });
        }
      }

      setExtractedFacts(allFindings);
      setExtractedTopic(query.trim() || targetList[0]?.query || '');
      if (allFindings.length > 0) {
        onToast('Research findings extracted and synthesized successfully', 'success');
      } else {
        onToast('No findings extracted from selected sources yet', 'error');
      }
    } catch {
      onToast('Failed to extract findings', 'error');
    } finally {
      setIsExtracting(false);
    }
  };

  const filteredRecords = records.filter((r) => {
    if (statusFilter === 'all') return true;
    return r.verification_status === statusFilter;
  });

  return (
    <div className="space-y-6">
      {/* Research Topic Query Panel */}
      <div className="rounded-2xl border border-slate-200/80 dark:border-white/[0.08] bg-white/70 dark:bg-[#141b29]/80 p-5 backdrop-blur-md shadow-xs space-y-4">
        <div>
          <div className="flex items-center gap-2">
            <div className="flex h-8 w-8 items-center justify-center rounded-xl bg-blue-500/10 text-blue-600 dark:text-blue-400">
              <IconCompass size={18} />
            </div>
            <h2 className="text-base font-bold text-slate-900 dark:text-white">
              Trend Discovery &amp; Topic Fact Verification
            </h2>
          </div>
          <p className="mt-1 text-xs text-slate-500 dark:text-slate-400">
            Synthesize verified news, manga editorial timelines, and community leaks with prompt-injection defense
          </p>
        </div>

        <form onSubmit={handleResearch} className="space-y-4">
          <div className="flex flex-col sm:flex-row items-stretch gap-2.5">
            <div className="relative flex-1">
              <input
                type="text"
                aria-label="Enter anime, character, manga chapter, or controversy to research"
                value={query}
                onChange={(e) => setQuery(e.target.value)}
                placeholder="Enter anime, character, manga chapter, or controversy to research..."
                className="w-full rounded-xl border border-slate-200 dark:border-white/10 bg-white dark:bg-slate-900 px-4 py-2.5 text-xs text-slate-900 dark:text-white placeholder:text-slate-400 focus:outline-none focus:ring-1 focus:ring-blue-500"
              />
            </div>
            <button
              type="submit"
              disabled={isSearching}
              className="inline-flex items-center justify-center gap-2 rounded-xl bg-blue-600 px-5 py-2.5 text-xs font-semibold text-white shadow-xs hover:bg-blue-500 transition disabled:opacity-50"
            >
              <IconRefresh className={`h-3.5 w-3.5 ${isSearching ? 'animate-spin' : ''}`} />
              <span>{isSearching ? 'Deep Researching...' : 'Execute Deep Research'}</span>
            </button>
          </div>

          {/* Source Checkboxes */}
          <div className="flex flex-wrap items-center gap-2 pt-1">
            <span className="text-[11px] font-semibold text-slate-400 uppercase tracking-wider">
              Verification Sources:
            </span>
            {RESEARCH_SOURCES.map((source) => {
              const active = selectedSources.includes(source.id);
              return (
                <button
                  type="button"
                  key={source.id}
                  onClick={() => toggleSource(source.id)}
                  className={`inline-flex items-center gap-1.5 px-3 py-1 rounded-xl text-xs font-medium transition ${
                    active
                      ? 'bg-blue-500/10 text-blue-600 dark:text-blue-400 border border-blue-500/20'
                      : 'bg-slate-100 dark:bg-slate-800 text-slate-500 dark:text-slate-400 border border-transparent hover:bg-slate-200 dark:hover:bg-slate-700'
                  }`}
                >
                  <span className={`h-1.5 w-1.5 rounded-full ${active ? 'bg-blue-500' : 'bg-slate-400'}`} />
                  <span>{source.label}</span>
                </button>
              );
            })}
          </div>
        </form>
      </div>

      {/* Extracted Findings Synthesizer Panel */}
      {extractedFacts.length > 0 && (
        <div className="rounded-2xl border border-emerald-500/30 bg-emerald-500/[0.03] p-5 shadow-xs space-y-4">
          <div className="flex items-center justify-between pb-2 border-b border-emerald-500/20">
            <div className="flex items-center gap-2">
              <IconCheckCircle size={16} className="text-emerald-500" />
              <h3 className="text-sm font-bold text-slate-900 dark:text-white">
                Extracted Fact Dossier ({extractedFacts.length} claims verified)
              </h3>
            </div>
            <button
              onClick={() => {
                const summary = extractedFacts
                  .map((f) => `[${f.verification_status.toUpperCase()}] ${f.claim || f.statement || ''}`)
                  .filter(Boolean)
                  .join('\n');
                onSendFindingsToGenerator(summary, query.trim() || extractedTopic || 'Anime Research');
              }}
              className="inline-flex items-center gap-1.5 rounded-xl bg-emerald-600 px-3.5 py-1.5 text-xs font-semibold text-white shadow-xs hover:bg-emerald-500 transition"
            >
              <span>Send Findings to Studio Generator</span>
              <IconArrowRight size={13} />
            </button>
          </div>

          <div className="grid grid-cols-1 md:grid-cols-2 gap-3">
            {extractedFacts.map((fact, idx) => (
              <div
                key={idx}
                className="rounded-xl border border-slate-200/80 dark:border-white/[0.08] bg-white/70 dark:bg-[#141b29]/70 p-3.5 space-y-1.5"
              >
                <div className="flex items-center justify-between gap-2">
                  {getVerificationBadge(fact.verification_status)}
                  {fact.source_name && (
                    <span className="text-[10px] text-slate-400 truncate max-w-[150px]">
                      {fact.source_name}
                    </span>
                  )}
                </div>
                <p className="text-xs font-medium text-slate-800 dark:text-slate-200 leading-relaxed">
                  {fact.claim || fact.statement}
                </p>
                {fact.context && (
                  <p className="text-[11px] text-slate-500 dark:text-slate-400">
                    Context: {fact.context}
                  </p>
                )}
              </div>
            ))}
          </div>
        </div>
      )}

      {/* Citations & Evidence Records */}
      <div className="space-y-4">
        <div className="flex flex-col sm:flex-row sm:items-center sm:justify-between gap-3">
          <div className="flex items-center gap-2">
            <h3 className="text-sm font-bold text-slate-900 dark:text-white">
              Citations &amp; Source Evidences ({filteredRecords.length})
            </h3>
            {/* Filter pills */}
            <div className="flex items-center gap-1">
              {['all', 'verified_fact', 'theory', 'speculation'].map((status) => (
                <button
                  key={status}
                  onClick={() => setStatusFilter(status)}
                  className={`px-2 py-0.5 rounded-lg text-[10px] font-semibold transition ${
                    statusFilter === status
                      ? 'bg-blue-600 text-white'
                      : 'text-slate-500 hover:text-slate-800 dark:hover:text-white'
                  }`}
                >
                  {status === 'all' ? 'All' : status.replace('_', ' ')}
                </button>
              ))}
            </div>
          </div>

          <button
            onClick={handleExtractSummary}
            disabled={isExtracting}
            className="inline-flex items-center gap-1.5 rounded-xl border border-slate-200 dark:border-white/10 bg-white dark:bg-slate-900 px-3 py-1.5 text-xs font-semibold text-slate-700 dark:text-slate-200 hover:bg-slate-50 dark:hover:bg-slate-800 transition disabled:opacity-50"
          >
            <IconDownload size={13} className="text-blue-500" />
            <span>{isExtracting ? 'Extracting...' : 'Extract Key Findings'}</span>
          </button>
        </div>

        <div className="space-y-3">
          {filteredRecords.map((record) => {
            const findings = parseFindings(record.findings_json, record.source_name);

            return (
              <div
                key={record.id}
                className="rounded-2xl border border-slate-200/80 dark:border-white/[0.08] bg-white/70 dark:bg-[#141b29]/80 p-5 backdrop-blur-md shadow-xs space-y-3"
              >
                <div className="flex flex-col sm:flex-row sm:items-center sm:justify-between gap-2 pb-2 border-b border-slate-200/80 dark:border-white/[0.08]">
                  <div className="space-y-0.5 min-w-0">
                    <div className="flex flex-wrap items-center gap-2">
                      {getVerificationBadge(record.verification_status)}
                      <h4 className="text-xs font-bold text-slate-900 dark:text-white truncate">
                        {record.query}
                      </h4>
                    </div>
                    <div className="flex flex-wrap items-center gap-2 text-[10px] text-slate-400">
                      <span>Sources: {record.source_name}</span>
                      {record.publication_date && (
                        <span>• Published: {record.publication_date}</span>
                      )}
                    </div>
                  </div>

                  <div className="flex items-center gap-2 shrink-0">
                    <div className="flex items-center gap-1 px-2.5 py-1 rounded-lg bg-slate-100 dark:bg-slate-800 text-xs font-semibold text-slate-700 dark:text-slate-300">
                      <span>Reliability:</span>
                      <span className="font-mono text-blue-600 dark:text-blue-400">
                        {formatReliabilityPct(record.reliability_score)}%
                      </span>
                    </div>

                    {(() => {
                      const safeUrl = sanitizeSafeUrl(record.url);
                      return safeUrl ? (
                        <a
                          href={safeUrl}
                          target="_blank"
                          rel="noopener noreferrer"
                          className="inline-flex items-center gap-1 text-xs text-blue-600 dark:text-blue-400 hover:underline"
                        >
                          <IconGlobe size={13} />
                          <span>Source Link</span>
                        </a>
                      ) : null;
                    })()}

                    {onDeleteRecord && (
                      <button
                        type="button"
                        onClick={async () => {
                          const ok = await confirm({
                            title: 'Delete Research Record?',
                            message: `Remove dossier for "${record.query}"?`,
                            confirmLabel: 'Delete',
                            variant: 'danger',
                          });
                          if (ok) {
                            await onDeleteRecord(record.id);
                          }
                        }}
                        className="p-1.5 rounded-lg text-slate-400 hover:text-rose-500 hover:bg-rose-500/10 transition"
                        title="Delete research record"
                        aria-label="Delete research record"
                      >
                        <IconTrash size={13} />
                      </button>
                    )}
                  </div>
                </div>

                {/* Findings list */}
                {findings.length > 0 && (
                  <div className="space-y-2">
                    {findings.map((item, idx) => (
                      <div
                        key={idx}
                        className="rounded-xl border border-slate-200/60 dark:border-white/[0.04] bg-slate-50/60 dark:bg-white/[0.01] p-3 text-xs space-y-1"
                      >
                        <div className="font-medium text-slate-800 dark:text-slate-200">
                          {item.claim || item.statement}
                        </div>
                        {item.context && (
                          <div className="text-[11px] text-slate-500 dark:text-slate-400">
                            {item.context}
                          </div>
                        )}
                        {item.source_quote && (
                          <div className="text-[11px] text-slate-500 italic pl-2 border-l border-blue-500/40">
                            &quot;{item.source_quote}&quot;
                          </div>
                        )}
                      </div>
                    ))}
                  </div>
                )}
              </div>
            );
          })}
        </div>
      </div>
    </div>
  );
};
