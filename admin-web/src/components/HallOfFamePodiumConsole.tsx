import React, { useId, useRef, useState } from 'react';
import { useMutation, useQuery, useQueryClient } from '@tanstack/react-query';
import { useDialogAccessibility } from '../hooks/useDialogAccessibility';
import {
  IconTrophy,
  IconPin,
  IconRefresh,
  IconPlus,
  IconCheck,
  IconX,
  IconSearchMinimal,
  IconLayers,
} from './MinimalistIcons';
import { adminApi, resolveMediaUrl } from '../lib/api';
import { extractErrorMessage } from '../lib/errorUtils';
import type { AdminHallOfFameSlotItem } from '../types/admin';

interface HallOfFamePodiumConsoleProps {
  onToast: (msg: string, tone?: 'ok' | 'err') => void;
  onInspectAnime: (animeId: number) => void;
}

const DEFAULT_ERAS = [
  '2026',
  '2025',
  '2024',
  '2023',
  '2022',
  '2021',
  '2020',
  '2010s',
  'Classics',
];

export const HallOfFamePodiumConsole: React.FC<HallOfFamePodiumConsoleProps> = ({
  onToast,
  onInspectAnime,
}) => {
  const qc = useQueryClient();
  const [selectedEra, setSelectedEra] = useState<string>('2026');
  const [erasList, setErasList] = useState<string[]>(DEFAULT_ERAS);
  const [customEraInput, setCustomEraInput] = useState<string>('');
  const [showCustomModal, setShowCustomModal] = useState<boolean>(false);

  // Assignment Modal State
  const [assignTargetRank, setAssignTargetRank] = useState<number | null>(null);
  const [searchQuery, setSearchQuery] = useState<string>('');
  const [selectedAnimeId, setSelectedAnimeId] = useState<number | null>(null);
  const [selectedAnimeTitle, setSelectedAnimeTitle] = useState<string>('');
  const [customHeadline, setCustomHeadline] = useState<string>('');
  const eraModalRef = useRef<HTMLDivElement>(null);
  const assignModalRef = useRef<HTMLDivElement>(null);
  const eraTitleId = useId();
  const eraInputId = useId();
  const assignTitleId = useId();
  const searchInputId = useId();
  const headlineInputId = useId();

  useDialogAccessibility({
    isOpen: showCustomModal,
    onClose: () => setShowCustomModal(false),
    containerRef: eraModalRef,
  });
  useDialogAccessibility({
    isOpen: assignTargetRank !== null,
    onClose: () => setAssignTargetRank(null),
    containerRef: assignModalRef,
  });

  const {
    data: hofData,
    isLoading,
    isError,
    refetch,
    isFetching,
  } = useQuery({
    queryKey: ['admin-hall-of-fame', selectedEra],
    queryFn: () => adminApi.getHallOfFame(selectedEra),
  });

  const { data: searchResults, isFetching: isSearching } = useQuery({
    queryKey: ['admin-anime-assign-search', searchQuery],
    queryFn: () => adminApi.listAnime({ q: searchQuery, per_page: 8 }),
    enabled: searchQuery.trim().length >= 2,
  });

  const setSlotMut = useMutation({
    mutationFn: (payload: { anime_id: number; era: string; rank: number; custom_title?: string | null }) =>
      adminApi.setHallOfFameSlot(payload),
    onSuccess: (_, variables) => {
      qc.invalidateQueries({ queryKey: ['admin-hall-of-fame', selectedEra] });
      qc.invalidateQueries({ queryKey: ['admin-curations'] });
      setAssignTargetRank(null);
      setSearchQuery('');
      setSelectedAnimeId(null);
      setSelectedAnimeTitle('');
      setCustomHeadline('');
      onToast(`Pinned #${variables.rank} podium champion for ${variables.era}!`);
    },
    onError: (err: unknown) => {
      const msg = extractErrorMessage(err, 'Failed to set podium slot');
      onToast(msg, 'err');
    },
  });

  const clearSlotMut = useMutation({
    mutationFn: ({ curationId, era }: { curationId: number; era: string }) =>
      adminApi.clearHallOfFameSlot(curationId, era),
    onSuccess: () => {
      qc.invalidateQueries({ queryKey: ['admin-hall-of-fame', selectedEra] });
      qc.invalidateQueries({ queryKey: ['admin-curations'] });
      onToast(`Reverted slot in ${selectedEra} to natural algorithmic ranking.`);
    },
    onError: (err: unknown) => {
      const msg = extractErrorMessage(err, 'Failed to revert podium slot');
      onToast(msg, 'err');
    },
  });

  const allEras = Array.from(
    new Set([...erasList, ...(hofData?.available_eras || [])])
  );

  const handleApplyCustomEra = (e: React.FormEvent) => {
    e.preventDefault();
    const clean = customEraInput.trim();
    if (clean) {
      if (!erasList.includes(clean)) {
        setErasList((prev) => [clean, ...prev]);
      }
      setSelectedEra(clean);
      setCustomEraInput('');
      setShowCustomModal(false);
    }
  };

  const slots = hofData?.slots || [];
  const slot1 = slots.find((s) => s.rank === 1);
  const slot2 = slots.find((s) => s.rank === 2);
  const slot3 = slots.find((s) => s.rank === 3);

  const openAssignModal = (rank: number, currentSlot?: AdminHallOfFameSlotItem) => {
    setAssignTargetRank(rank);
    setSearchQuery('');
    setCustomHeadline(currentSlot?.custom_title || '');
    if (currentSlot?.anime) {
      setSelectedAnimeId(currentSlot.anime.id);
      setSelectedAnimeTitle(currentSlot.anime.title_english || currentSlot.anime.title_romaji);
    } else {
      setSelectedAnimeId(null);
      setSelectedAnimeTitle('');
    }
  };

  const renderSlotCard = (
    rank: number,
    slot: AdminHallOfFameSlotItem | undefined,
    colorStyle: {
      border: string;
      accentBg: string;
      badgeText: string;
      label: string;
    }
  ) => {
    const isChampion = rank === 1;
    const anime = slot?.anime;
    const isPinned = slot?.is_pinned;

    return (
      <div
        className={`relative flex flex-col justify-between rounded-xl border bg-white dark:bg-[#141b29] p-4 transition shadow-xs ${
          colorStyle.border
        } ${isChampion ? 'xl:-translate-y-2 ring-1 ring-amber-500/30' : ''}`}
      >
        {/* Slot Header */}
        <div className="flex items-center justify-between gap-2 mb-3">
          <div className="flex items-center gap-1.5">
            <span
              className={`inline-flex items-center gap-1 px-2 py-0.5 rounded text-[11px] font-bold ${colorStyle.accentBg} ${colorStyle.badgeText}`}
            >
              <IconTrophy className="h-3 w-3" />
              {colorStyle.label}
            </span>
          </div>

          <div>
            {isPinned ? (
              <span className="inline-flex items-center gap-1 rounded bg-orange-500/15 px-2 py-0.5 text-[10px] font-bold uppercase text-orange-600 dark:text-orange-400">
                <IconPin className="h-2.5 w-2.5" />
                Pinned
              </span>
            ) : (
              <span className="rounded bg-slate-100 dark:bg-white/10 px-2 py-0.5 text-[10px] font-medium text-slate-600 dark:text-slate-300">
                Algorithmic
              </span>
            )}
          </div>
        </div>

        {/* Content */}
        {anime ? (
          <div className="space-y-3">
            <div className="flex gap-3">
              {anime.cover_image_large ? (
                <img
                  src={resolveMediaUrl(anime.cover_image_large)}
                  alt={anime.title_romaji}
                  className="h-24 w-16 rounded-lg object-cover shrink-0 border border-slate-200 dark:border-white/10 shadow-xs cursor-pointer"
                  onClick={() => onInspectAnime(anime.id)}
                />
              ) : (
                <div className="h-24 w-16 rounded-lg bg-slate-100 dark:bg-white/5 shrink-0 flex items-center justify-center">
                  <IconLayers className="h-5 w-5 text-slate-400" />
                </div>
              )}

              <div className="min-w-0 flex-1 space-y-1">
                <button
                  type="button"
                  onClick={() => onInspectAnime(anime.id)}
                  className="font-bold text-xs hover:text-orange-500 transition line-clamp-2 text-left"
                >
                  {anime.title_english || anime.title_romaji}
                </button>
                {anime.title_english && (
                  <p className="text-[10px] text-slate-500 dark:text-slate-400 truncate">{anime.title_romaji}</p>
                )}

                <div className="flex items-center gap-2 pt-1 flex-wrap">
                  <span className="inline-flex items-center px-1.5 py-0.5 rounded text-[10px] font-mono font-bold bg-amber-500/15 text-amber-600 dark:text-amber-400">
                    {anime.avg_score != null ? anime.avg_score.toFixed(1) : 'N/A'}
                  </span>
                  <span className="text-[11px] text-slate-500 dark:text-slate-400">
                    {anime.format || 'TV'} · {anime.season_year || selectedEra}
                  </span>
                </div>

                {slot?.custom_title && (
                  <div className="text-[10px] italic text-orange-500 truncate pt-0.5">
                    &ldquo;{slot.custom_title}&rdquo;
                  </div>
                )}
              </div>
            </div>
          </div>
        ) : (
          <div className="py-6 text-center text-xs text-slate-500 dark:text-slate-400">
            No anime assigned to this podium slot.
          </div>
        )}

        {/* Default Title Preview when Overridden */}
        {isPinned && slot?.default_anime && (
          <div className="mt-2.5 rounded-lg bg-slate-50 dark:bg-white/5 border border-slate-200 dark:border-white/10 px-2.5 py-1.5 text-[11px] flex items-center justify-between gap-2">
            <div className="min-w-0 flex-1 truncate">
              <span className="font-semibold text-slate-500 dark:text-slate-400">Default: </span>
              <span className="font-medium text-slate-700 dark:text-slate-300">
                {slot.default_anime.title_english || slot.default_anime.title_romaji}
              </span>
            </div>
            {slot.default_anime.avg_score != null && (
              <span className="text-[10px] font-mono font-bold text-amber-600 dark:text-amber-400 shrink-0">
                {slot.default_anime.avg_score.toFixed(1)}
              </span>
            )}
          </div>
        )}

        {/* Action Controls */}
        <div className="mt-4 pt-3 border-t border-slate-100 dark:border-white/5 flex items-center gap-2">
          <button
            type="button"
            onClick={() => openAssignModal(rank, slot)}
            className="flex-1 inline-flex items-center justify-center gap-1 rounded-lg border border-slate-200 dark:border-white/10 px-2.5 py-1.5 text-xs font-semibold hover:bg-slate-50 dark:hover:bg-white/5 transition"
          >
            <IconPin className="h-3 w-3 text-orange-500" />
            {isPinned ? 'Change Pin' : 'Override Slot'}
          </button>

          {isPinned && slot?.curation_id && (
            <button
              type="button"
              onClick={() =>
                clearSlotMut.mutate({
                  curationId: slot.curation_id!,
                  era: selectedEra,
                })
              }
              disabled={clearSlotMut.isPending}
              className="inline-flex items-center justify-center gap-1 rounded-lg border border-rose-200 dark:border-rose-900/50 bg-rose-50 dark:bg-rose-500/10 px-2 py-1.5 text-xs font-semibold text-rose-600 dark:text-rose-400 hover:bg-rose-100 dark:hover:bg-rose-500/20 transition"
              title="Revert to Natural Algorithmic Ranking"
            >
              Revert
            </button>
          )}
        </div>
      </div>
    );
  };

  return (
    <div className="rounded-xl border border-slate-200 dark:border-white/10 bg-white dark:bg-[#141b29] p-5 space-y-5 shadow-xs">
      {/* Header */}
      <div className="flex flex-col sm:flex-row sm:items-center justify-between gap-3">
        <div className="flex items-center gap-2">
          <div className="h-8 w-8 rounded-lg bg-amber-500/10 text-amber-500 flex items-center justify-center shrink-0">
            <IconTrophy className="h-4 w-4" />
          </div>
          <div>
            <h3 className="text-sm font-bold tracking-tight">Hall of Fame &amp; Era Podiums Manager</h3>
            <p className="text-xs text-slate-500 dark:text-slate-400">
              Curate top 3 Gold, Silver, and Bronze titles for any year or era.
            </p>
          </div>
        </div>

        <div className="flex items-center gap-2">
          <button
            type="button"
            onClick={() => refetch()}
            disabled={isFetching}
            className="inline-flex items-center gap-1.5 px-3 py-1.5 rounded-lg border border-slate-200 dark:border-white/10 text-xs font-medium hover:bg-slate-50 dark:hover:bg-white/5 transition"
          >
            <IconRefresh className={`h-3.5 w-3.5 ${isFetching ? 'animate-spin' : ''}`} />
            Refresh
          </button>
        </div>
      </div>

      {/* Era Selector Rail */}
      <div className="flex items-center gap-1.5 flex-wrap">
        <span className="text-xs font-semibold text-slate-500 dark:text-slate-400 mr-1">
          Era / Year:
        </span>
        {allEras.map((era) => (
          <button
            key={era}
            type="button"
            onClick={() => setSelectedEra(era)}
            className={`rounded-lg px-2.5 py-1 text-xs font-semibold transition border ${
              selectedEra === era
                ? 'border-orange-500 bg-orange-500/15 text-orange-600 dark:text-orange-400'
                : 'border-slate-200 dark:border-white/10 hover:bg-slate-50 dark:hover:bg-white/5 text-slate-600 dark:text-slate-300'
            }`}
          >
            {era}
          </button>
        ))}
        <button
          type="button"
          onClick={() => setShowCustomModal(true)}
          className="inline-flex items-center gap-1 rounded-lg border border-dashed border-slate-300 dark:border-white/20 px-2.5 py-1 text-xs font-medium text-slate-500 hover:text-orange-500 hover:border-orange-500 transition"
        >
          <IconPlus className="h-3 w-3" />
          Custom Year
        </button>
      </div>

      {/* Podium Cards Grid */}
      {isError ? (
        <div className="rounded-xl border border-rose-200 dark:border-rose-900/40 bg-rose-50 dark:bg-rose-500/5 p-4 text-xs text-rose-600 dark:text-rose-400 text-center">
          Failed to load podium data for {selectedEra}.
        </div>
      ) : isLoading ? (
        <div className="grid grid-cols-1 md:grid-cols-3 gap-4">
          {[1, 2, 3].map((i) => (
            <div
              key={i}
              className="h-44 rounded-xl bg-slate-100 dark:bg-white/5 animate-pulse"
            />
          ))}
        </div>
      ) : (
        <div className="grid grid-cols-1 md:grid-cols-3 gap-4">
          {/* #2 Silver (Left) */}
          {renderSlotCard(2, slot2, {
            border: slot2?.is_pinned ? 'border-orange-500/40' : 'border-slate-200 dark:border-white/10',
            accentBg: 'bg-slate-400/15',
            badgeText: 'text-slate-600 dark:text-slate-300',
            label: '#2 Silver',
          })}

          {/* #1 Champion Gold (Center) */}
          {renderSlotCard(1, slot1, {
            border: slot1?.is_pinned ? 'border-amber-500' : 'border-amber-500/50',
            accentBg: 'bg-amber-500/20',
            badgeText: 'text-amber-600 dark:text-amber-400',
            label: '#1 Champion',
          })}

          {/* #3 Bronze (Right) */}
          {renderSlotCard(3, slot3, {
            border: slot3?.is_pinned ? 'border-orange-500/40' : 'border-slate-200 dark:border-white/10',
            accentBg: 'bg-amber-700/15',
            badgeText: 'text-amber-700 dark:text-amber-500',
            label: '#3 Bronze',
          })}
        </div>
      )}

      {/* Custom Era Modal */}
      {showCustomModal && (
        <div
          ref={eraModalRef}
          role="dialog"
          aria-modal="true"
          aria-labelledby={eraTitleId}
          tabIndex={-1}
          onMouseDown={(e) => {
            if (e.target === e.currentTarget) setShowCustomModal(false);
          }}
          className="fixed inset-0 z-50 flex items-center justify-center bg-black/60 backdrop-blur-xs p-4"
        >
          <div className="w-full max-w-sm rounded-xl border border-slate-200 dark:border-white/10 bg-white dark:bg-[#141b29] p-5 space-y-4 shadow-xl">
            <div className="flex items-center justify-between">
              <h4 id={eraTitleId} className="font-bold text-sm">Select Custom Year / Era</h4>
              <button
                type="button"
                aria-label="Close custom era dialog"
                onClick={() => setShowCustomModal(false)}
                className="text-slate-400 hover:text-slate-200"
              >
                <IconX className="h-4 w-4" />
              </button>
            </div>
            <form onSubmit={handleApplyCustomEra} className="space-y-3">
              <div>
                <label htmlFor={eraInputId} className="block text-xs font-medium text-slate-500 mb-1">
                  Year (e.g. 2027, 2019) or Era Keyword
                </label>
                <input
                  id={eraInputId}
                  type="text"
                  value={customEraInput}
                  onChange={(e) => setCustomEraInput(e.target.value)}
                  placeholder="e.g. 2027"
                  autoFocus
                  className="w-full rounded-lg border border-slate-200 dark:border-white/10 bg-slate-50 dark:bg-white/[0.03] px-3 py-2 text-xs outline-none focus:border-orange-500"
                />
              </div>
              <div className="flex justify-end gap-2 pt-2">
                <button
                  type="button"
                  onClick={() => setShowCustomModal(false)}
                  className="rounded-lg border border-slate-200 dark:border-white/10 px-3 py-1.5 text-xs font-medium hover:bg-slate-50 dark:hover:bg-white/5 transition"
                >
                  Cancel
                </button>
                <button
                  type="submit"
                  className="rounded-lg bg-orange-600 text-white px-3 py-1.5 text-xs font-semibold hover:bg-orange-500 transition"
                >
                  Apply
                </button>
              </div>
            </form>
          </div>
        </div>
      )}

      {/* Assign Anime Modal */}
      {assignTargetRank !== null && (
        <div
          ref={assignModalRef}
          role="dialog"
          aria-modal="true"
          aria-labelledby={assignTitleId}
          tabIndex={-1}
          onMouseDown={(e) => {
            if (e.target === e.currentTarget) setAssignTargetRank(null);
          }}
          className="fixed inset-0 z-50 flex items-center justify-center bg-black/60 backdrop-blur-xs p-4"
        >
          <div className="w-full max-w-md rounded-xl border border-slate-200 dark:border-white/10 bg-white dark:bg-[#141b29] p-5 space-y-4 shadow-xl max-h-[90vh] flex flex-col">
            <div className="flex items-center justify-between">
              <div>
                <h4 id={assignTitleId} className="font-bold text-sm">
                  Assign Podium Slot #{assignTargetRank} · {selectedEra}
                </h4>
                <p className="text-xs text-slate-500 dark:text-slate-400">
                  Search catalog to pin a title to rank #{assignTargetRank}.
                </p>
              </div>
              <button
                type="button"
                aria-label="Close assign anime dialog"
                onClick={() => setAssignTargetRank(null)}
                className="text-slate-400 hover:text-slate-200"
              >
                <IconX className="h-4 w-4" />
              </button>
            </div>

            <div className="space-y-3 flex-1 overflow-y-auto">
              <div>
                <label htmlFor={searchInputId} className="block text-xs font-medium text-slate-500 mb-1">
                  Search Title
                </label>
                <div className="relative">
                  <IconSearchMinimal className="absolute left-3 top-2.5 h-3.5 w-3.5 text-slate-400" />
                  <input
                    id={searchInputId}
                    type="text"
                    value={searchQuery}
                    onChange={(e) => setSearchQuery(e.target.value)}
                    placeholder="Search by romaji or english title..."
                    autoFocus
                    className="w-full rounded-lg border border-slate-200 dark:border-white/10 bg-slate-50 dark:bg-white/[0.03] pl-9 pr-3 py-2 text-xs outline-none focus:border-orange-500"
                  />
                </div>
              </div>

              {/* Selected Anime Pill */}
              {selectedAnimeId && (
                <div className="rounded-lg border border-orange-500/40 bg-orange-500/10 p-2.5 flex items-center justify-between text-xs">
                  <div className="min-w-0 flex-1">
                    <span className="font-bold truncate block">{selectedAnimeTitle}</span>
                    <span className="text-[10px] text-slate-500 dark:text-slate-400 font-mono">ID: #{selectedAnimeId}</span>
                  </div>
                  <IconCheck className="h-4 w-4 text-orange-500 shrink-0" />
                </div>
              )}

              {/* Search Results List */}
              {isSearching && (
                <div className="text-xs text-slate-500 dark:text-slate-400 text-center py-4">Searching catalog...</div>
              )}

              {searchResults && searchResults.items.length > 0 && (
                <div className="space-y-1 max-h-48 overflow-y-auto rounded-lg border border-slate-200 dark:border-white/10 p-1">
                  {searchResults.items.map((r) => (
                    <button
                      key={r.id}
                      type="button"
                      onClick={() => {
                        setSelectedAnimeId(r.id);
                        setSelectedAnimeTitle(r.title_english || r.title_romaji || '');
                      }}
                      className={`w-full text-left p-2 rounded flex items-center gap-2.5 transition text-xs ${
                        selectedAnimeId === r.id
                          ? 'bg-orange-500/15 text-orange-500'
                          : 'hover:bg-slate-50 dark:hover:bg-white/5'
                      }`}
                    >
                      {r.cover_image_large ? (
                        <img
                          src={resolveMediaUrl(r.cover_image_large)}
                          alt=""
                          className="h-9 w-6 rounded object-cover shrink-0"
                        />
                      ) : (
                        <div className="h-9 w-6 rounded bg-slate-100 dark:bg-white/5 shrink-0" />
                      )}
                      <div className="min-w-0 flex-1">
                        <div className="font-semibold truncate">{r.title_english || r.title_romaji}</div>
                        <div className="text-[10px] text-slate-500 dark:text-slate-400">
                          {r.format || 'TV'} · {r.season_year || 'N/A'} · Score: {r.avg_score != null ? r.avg_score.toFixed(1) : 'N/A'}
                        </div>
                      </div>
                    </button>
                  ))}
                </div>
              )}

              <div>
                <label htmlFor={headlineInputId} className="block text-xs font-medium text-slate-500 mb-1">
                  Custom Headline Pitch (optional)
                </label>
                <input
                  id={headlineInputId}
                  type="text"
                  value={customHeadline}
                  onChange={(e) => setCustomHeadline(e.target.value)}
                  placeholder="e.g. Masterpiece of 2026"
                  className="w-full rounded-lg border border-slate-200 dark:border-white/10 bg-slate-50 dark:bg-white/[0.03] px-3 py-2 text-xs outline-none focus:border-orange-500"
                />
              </div>
            </div>

            <div className="flex justify-end gap-2 pt-3 border-t border-slate-100 dark:border-white/5">
              <button
                type="button"
                onClick={() => setAssignTargetRank(null)}
                className="rounded-lg border border-slate-200 dark:border-white/10 px-3 py-1.5 text-xs font-medium hover:bg-slate-50 dark:hover:bg-white/5 transition"
              >
                Cancel
              </button>
              <button
                type="button"
                disabled={!selectedAnimeId || setSlotMut.isPending}
                onClick={() => {
                  if (selectedAnimeId && assignTargetRank) {
                    setSlotMut.mutate({
                      anime_id: selectedAnimeId,
                      era: selectedEra,
                      rank: assignTargetRank,
                      custom_title: customHeadline.trim() || null,
                    });
                  }
                }}
                className="rounded-lg bg-orange-600 disabled:opacity-50 text-white px-3.5 py-1.5 text-xs font-semibold hover:bg-orange-500 transition"
              >
                {setSlotMut.isPending ? 'Saving...' : 'Pin to Slot'}
              </button>
            </div>
          </div>
        </div>
      )}
    </div>
  );
};
