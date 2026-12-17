import React, { useMemo, useState, useEffect, useRef } from 'react';
import { useMutation, useQuery, useInfiniteQuery, useQueryClient } from '@tanstack/react-query';
import {
  useReactTable,
  getCoreRowModel,
  flexRender,
  createColumnHelper,
} from '@tanstack/react-table';
import {
  IconPlus,
  IconDownload,
  IconWrench,
  IconImageOff,
  IconSliders,
  IconExternalLink,
  IconLayoutGrid,
  IconTable,
  IconSearchOff,
  IconLayers,
  IconInfinity,
  IconArrowUp,
  IconRefresh,
} from '../components/MinimalistIcons';
import { adminApi, resolveMediaUrl } from '../lib/api';
import { extractErrorMessage } from '../lib/errorUtils';
import { BulkActionBar } from '../components/BulkActionBar';
import { CustomSelect } from '../components/CustomDropdown';
import { AppButton, AppPagination, AppSearchField } from '../components/ui';
import { Tooltip } from '../components/CustomTooltip';
import { EmptyState } from '../components/EmptyState';
import { ErrorStateCard } from '../components/ErrorStateCard';
import type { AdminAnimeRow } from '../types/admin';

interface CatalogPageProps {
  currentUserRole?: string;
  onInspectAnime: (id: number) => void;
  onCreateAnime: () => void;
  onBulkImport: () => void;
  onRepairAssets: () => void;
  onToast?: (msg: string, tone?: 'ok' | 'err') => void;
}

const FILTER_TABS = [
  { id: 'all', label: 'All Titles' },
  { id: 'trending', label: 'Trending' },
  { id: 'custom', label: 'Custom' },
  { id: 'missing_cover', label: 'No Cover' },
  { id: 'missing_banner', label: 'No Banner' },
  { id: 'releasing', label: 'Releasing' },
  { id: 'finished', label: 'Finished' },
  { id: 'trash', label: 'Trash' },
];

const SORT_OPTIONS = [
  { id: 'updated_desc', label: 'Recently Updated' },
  { id: 'trending_desc', label: 'Trending Rank' },
  { id: 'popularity_desc', label: 'Most Popular' },
  { id: 'score_desc', label: 'Highest Score' },
  { id: 'year_desc', label: 'Newest Year' },
  { id: 'title_asc', label: 'Title A–Z' },
];

const columnHelper = createColumnHelper<AdminAnimeRow>();

export const CatalogPage: React.FC<CatalogPageProps> = ({
  currentUserRole,
  onInspectAnime,
  onCreateAnime,
  onBulkImport,
  onRepairAssets,
  onToast,
}) => {
  const qc = useQueryClient();
  const canWrite =
    !currentUserRole ||
    currentUserRole === 'super_admin' ||
    currentUserRole === 'admin' ||
    currentUserRole === 'catalog_editor';
  const canDelete = currentUserRole === 'admin' || currentUserRole === 'super_admin';

  const integritySummaryQuery = useQuery({
    queryKey: ['admin-catalog-integrity-summary'],
    queryFn: () => adminApi.getCatalogIntegritySummary(),
    staleTime: 30_000,
  });

  const syncTagsMutation = useMutation({
    mutationFn: () => adminApi.syncCatalogTags(),
    onSuccess: (res) => {
      qc.invalidateQueries({ queryKey: ['admin-catalog'] });
      onToast?.(`Synced ${res.synced_count} micro-trope tags from AniList.`, 'ok');
    },
    onError: (err: unknown) => {
      onToast?.(extractErrorMessage(err, 'Failed to sync AniList tag taxonomy'), 'err');
    },
  });
  const [search, setSearch] = useState('');
  const [debouncedSearch, setDebouncedSearch] = useState('');
  const [filterBy, setFilterBy] = useState('all');
  const [genreFilter, setGenreFilter] = useState('');
  const [sortBy, setSortBy] = useState('updated_desc');
  const [page, setPage] = useState(1);
  const [selectedIds, setSelectedIds] = useState<Set<number>>(new Set());
  const [viewMode, setViewMode] = useState<'table' | 'grid'>(() => {
    const saved = localStorage.getItem('anitrack_catalog_view_mode');
    return saved === 'grid' ? 'grid' : 'table';
  });
  const [scrollMode, setScrollMode] = useState<'pagination' | 'infinite'>(() => {
    const saved = localStorage.getItem('anitrack_catalog_scroll_mode');
    return saved === 'infinite' ? 'infinite' : 'pagination';
  });
  const [showScrollTop, setShowScrollTop] = useState(false);
  const sentinelRef = useRef<HTMLDivElement | null>(null);

  const handleSetViewMode = (mode: 'table' | 'grid') => {
    setViewMode(mode);
    localStorage.setItem('anitrack_catalog_view_mode', mode);
  };

  const handleSetScrollMode = (mode: 'pagination' | 'infinite') => {
    setScrollMode(mode);
    localStorage.setItem('anitrack_catalog_scroll_mode', mode);
  };

  const handleSortChange = (val: string) => {
    setSortBy(val);
    setPage(1);
    if (scrollMode === 'infinite') {
      qc.invalidateQueries({ queryKey: ['admin-catalog-infinite'] });
    } else {
      qc.invalidateQueries({ queryKey: ['admin-catalog'] });
    }
  };

  const handleGenreChange = (val: string) => {
    setGenreFilter(val);
    setPage(1);
  };

  const { data: genresList = [] } = useQuery({
    queryKey: ['admin-catalog-genres'],
    queryFn: adminApi.listGenres,
    staleTime: 60_000,
  });

  const genreOptions = useMemo(
    () => [
      { value: '', label: 'All Genres' },
      ...genresList.map((g) => ({
        value: g.genre,
        label: `${g.genre} (${g.count})`,
      })),
    ],
    [genresList]
  );

  useEffect(() => {
    const handleScroll = () => {
      setShowScrollTop(window.scrollY > 400);
    };
    window.addEventListener('scroll', handleScroll, { passive: true });
    return () => window.removeEventListener('scroll', handleScroll);
  }, []);

  React.useEffect(() => {
    const t = setTimeout(() => {
      setDebouncedSearch(search);
      setPage(1);
    }, 250);
    return () => clearTimeout(t);
  }, [search]);

  // Standard Pagination Query
  const {
    data: pagedData,
    isLoading: isPagedLoading,
    isError: isPagedError,
    refetch: refetchPaged,
    isFetching: isPagedFetching,
  } = useQuery({
    queryKey: ['admin-catalog', debouncedSearch, filterBy, genreFilter, sortBy, page],
    queryFn: () =>
      adminApi.listAnime({
        q: debouncedSearch || undefined,
        filter_by: filterBy,
        genre: genreFilter || undefined,
        sort_by: sortBy,
        page,
        per_page: 20,
      }),
    enabled: scrollMode === 'pagination',
    placeholderData: (prev) => prev,
  });

  // Continuous Infinite Scroll Query
  const {
    data: infiniteData,
    isLoading: isInfiniteLoading,
    isError: isInfiniteError,
    refetch: refetchInfinite,
    fetchNextPage,
    hasNextPage,
    isFetchingNextPage,
    isFetching: isInfiniteFetching,
  } = useInfiniteQuery({
    queryKey: ['admin-catalog-infinite', debouncedSearch, filterBy, genreFilter, sortBy],
    queryFn: ({ pageParam = 1 }) =>
      adminApi.listAnime({
        q: debouncedSearch || undefined,
        filter_by: filterBy,
        genre: genreFilter || undefined,
        sort_by: sortBy,
        page: pageParam as number,
        per_page: 24,
      }),
    initialPageParam: 1,
    getNextPageParam: (lastPage) =>
      lastPage.page < lastPage.total_pages ? lastPage.page + 1 : undefined,
    enabled: scrollMode === 'infinite',
  });

  // Unified items & metrics
  const items: AdminAnimeRow[] = useMemo(() => {
    if (scrollMode === 'infinite') {
      return infiniteData?.pages.flatMap((p) => p.items) ?? [];
    }
    return pagedData?.items ?? [];
  }, [scrollMode, infiniteData?.pages, pagedData?.items]);

  const totalTitles =
    scrollMode === 'infinite'
      ? (infiniteData?.pages[0]?.total ?? 0)
      : (pagedData?.total ?? 0);

  const totalPages =
    scrollMode === 'infinite'
      ? (infiniteData?.pages[0]?.total_pages ?? 1)
      : (pagedData?.total_pages ?? 1);

  const currentPage =
    scrollMode === 'infinite'
      ? (infiniteData?.pages[infiniteData.pages.length - 1]?.page ?? 1)
      : (pagedData?.page ?? 1);

  const isLoading = scrollMode === 'infinite' ? isInfiniteLoading : isPagedLoading;
  const isError = scrollMode === 'infinite' ? isInfiniteError : isPagedError;
  const isFetching = scrollMode === 'infinite' ? isInfiniteFetching : isPagedFetching;
  const refetch = () => {
    if (scrollMode === 'infinite') refetchInfinite();
    else refetchPaged();
  };

  // Infinite Scroll IntersectionObserver trigger
  useEffect(() => {
    if (scrollMode !== 'infinite' || !hasNextPage || isFetchingNextPage) return;

    const el = sentinelRef.current;
    if (!el) return;

    const observer = new IntersectionObserver(
      (entries) => {
        if (entries[0].isIntersecting && hasNextPage && !isFetchingNextPage) {
          fetchNextPage();
        }
      },
      { rootMargin: '350px' }
    );

    observer.observe(el);
    return () => observer.disconnect();
  }, [scrollMode, hasNextPage, isFetchingNextPage, fetchNextPage]);

  const bulkDeleteMut = useMutation({
    mutationFn: (ids: number[]) => adminApi.bulkDeleteAnime(ids),
    onSuccess: (res) => {
      setSelectedIds(new Set());
      qc.invalidateQueries({ queryKey: ['admin-catalog'] });
      qc.invalidateQueries({ queryKey: ['admin-catalog-infinite'] });
      qc.invalidateQueries({ queryKey: ['admin-dashboard'] });
      onToast?.(res.message);
    },
    onError: (err: unknown) => {
      const msg = extractErrorMessage(err, 'Bulk delete failed');
      onToast?.(msg, 'err');
    },
  });

  const restoreMut = useMutation({
    mutationFn: (id: number) => adminApi.restoreAnime(id),
    onSuccess: (restored) => {
      qc.invalidateQueries({ queryKey: ['admin-catalog'] });
      qc.invalidateQueries({ queryKey: ['admin-catalog-infinite'] });
      qc.invalidateQueries({ queryKey: ['admin-dashboard'] });
      onToast?.(`Restored "${restored.title_romaji || `#${restored.id}`}" from Recycle Bin.`);
    },
    onError: (err: unknown) => {
      const msg = extractErrorMessage(err, 'Failed to restore anime');
      onToast?.(msg, 'err');
    },
  });

  const pageIds = useMemo(() => items.map((r) => r.id), [items]);
  const allPageSelected = pageIds.length > 0 && pageIds.every((id) => selectedIds.has(id));

  const toggleSelectAll = () => {
    setSelectedIds((prev) => {
      const next = new Set(prev);
      if (allPageSelected) {
        pageIds.forEach((id) => next.delete(id));
      } else {
        pageIds.forEach((id) => next.add(id));
      }
      return next;
    });
  };

  const toggleRow = (id: number) => {
    setSelectedIds((prev) => {
      const next = new Set(prev);
      if (next.has(id)) next.delete(id);
      else next.add(id);
      return next;
    });
  };

  const columns = useMemo(
    () => [
      columnHelper.display({
        id: 'select',
        header: () => (
          <input
            type="checkbox"
            checked={allPageSelected}
            onChange={toggleSelectAll}
            aria-label="Select all titles on page"
            className="h-3.5 w-3.5 rounded border-slate-300 dark:border-white/20 accent-orange-600 cursor-pointer"
          />
        ),
        cell: (info) => {
          const id = info.row.original.id;
          return (
            <input
              type="checkbox"
              checked={selectedIds.has(id)}
              onClick={(e) => e.stopPropagation()}
              onChange={() => toggleRow(id)}
              aria-label={`Select ${info.row.original.title_romaji}`}
              className="h-3.5 w-3.5 rounded border-slate-300 dark:border-white/20 accent-orange-600 cursor-pointer"
            />
          );
        },
      }),
      columnHelper.accessor('title_romaji', {
        header: 'Anime Title',
        cell: (info) => {
          const row = info.row.original;
          return (
            <div className="flex items-center gap-3 min-w-[240px]">
              {row.cover_image_large ? (
                <img
                  src={resolveMediaUrl(row.cover_image_large)}
                  alt={row.title_romaji}
                  className="h-10 w-8 rounded object-cover shrink-0 border border-slate-200 dark:border-white/10"
                  loading="lazy"
                  onError={(e) => {
                    (e.target as HTMLElement).style.display = 'none';
                  }}
                />
              ) : (
                <div className="h-10 w-8 rounded bg-slate-100 dark:bg-white/5 flex items-center justify-center shrink-0 text-slate-400">
                  <IconImageOff size={14} />
                </div>
              )}
              <div className="min-w-0">
                <button
                  type="button"
                  onClick={() => onInspectAnime(row.id)}
                  className="text-left font-semibold text-slate-900 dark:text-slate-100 hover:text-orange-600 dark:hover:text-orange-400 hover:underline focus:underline truncate text-xs cursor-pointer block max-w-full"
                >
                  {row.title_english || row.title_romaji}
                </button>
                {row.title_english && row.title_english !== row.title_romaji && (
                  <div className="text-[11px] text-slate-400 truncate font-mono">
                    {row.title_romaji}
                  </div>
                )}
                <div className="text-[10px] text-slate-500 dark:text-slate-400 mt-0.5">
                  ID #{row.id} · AL#{row.anilist_id ?? 'custom'}
                  {row.is_custom && (
                    <span className="ml-1.5 rounded bg-orange-500/15 text-orange-600 dark:text-orange-400 px-1 py-0.2 font-mono text-[9px] font-bold uppercase">
                      custom
                    </span>
                  )}
                </div>
              </div>
            </div>
          );
        },
      }),
      columnHelper.accessor('format', {
        header: 'Format / Status',
        cell: (info) => {
          const row = info.row.original;
          return (
            <div className="text-xs">
              <span className="font-semibold text-slate-800 dark:text-slate-200">
                {row.format || 'TV'}
              </span>
              <span className="text-slate-400"> · {row.episodes ?? '?'} eps</span>
              <div className="text-[11px] text-slate-500 dark:text-slate-400 capitalize">
                {row.status?.toLowerCase().replace('_', ' ') || 'unknown'}
              </div>
            </div>
          );
        },
      }),
      columnHelper.accessor('season_year', {
        header: 'Season / Year',
        cell: (info) => {
          const row = info.row.original;
          return (
            <div className="text-xs font-mono text-slate-600 dark:text-slate-300">
              {row.season_year ? `${row.season_year}` : '—'}
            </div>
          );
        },
      }),
      columnHelper.accessor('avg_score', {
        header: 'Score / Pop',
        cell: (info) => {
          const row = info.row.original;
          const normalizedScore =
            row.avg_score != null
              ? row.avg_score > 10
                ? row.avg_score / 10
                : row.avg_score
              : null;
          return (
            <div className="text-xs font-mono">
              <span
                className={`font-semibold ${
                  (normalizedScore ?? 0) >= 8
                    ? 'text-emerald-500'
                    : (normalizedScore ?? 0) >= 6.5
                    ? 'text-amber-500'
                    : 'text-slate-400'
                }`}
              >
                {normalizedScore != null ? `${normalizedScore.toFixed(1)}/10` : 'N/A'}
              </span>
              <div className="text-[10px] text-slate-400">
                {(row.popularity ?? 0).toLocaleString()} users
              </div>
            </div>
          );
        },
      }),
      columnHelper.display({
        id: 'artwork_health',
        header: 'Artwork',
        cell: (info) => {
          const row = info.row.original;
          const hasCover = Boolean(row.cover_image_large);
          const hasBanner = Boolean(row.banner_image);
          return (
            <div className="flex items-center gap-1.5 text-[10px] font-mono">
              <span
                className={`rounded px-1.5 py-0.5 border ${
                  hasCover
                    ? 'bg-emerald-500/10 text-emerald-600 dark:text-emerald-300 border-emerald-500/20'
                    : 'bg-rose-500/10 text-rose-500 border-rose-500/20'
                }`}
              >
                {hasCover ? 'Cover OK' : 'No Cover'}
              </span>
              {hasBanner ? (
                <span className="rounded px-1.5 py-0.5 border bg-sky-500/10 text-sky-600 dark:text-sky-300 border-sky-500/20">
                  Banner OK
                </span>
              ) : (
                <span className="rounded px-1.5 py-0.5 border bg-slate-100 dark:bg-white/5 text-slate-400 border-slate-200 dark:border-white/10">
                  No Banner
                </span>
              )}
            </div>
          );
        },
      }),
      columnHelper.display({
        id: 'actions',
        header: '',
        cell: (info) => {
          const row = info.row.original;
          const isDeleted = filterBy === 'trash' || Boolean(row.is_deleted);
          return isDeleted ? (
            <button
              disabled={restoreMut.isPending || !canDelete}
              onClick={(e) => {
                e.stopPropagation();
                restoreMut.mutate(row.id);
              }}
              title="Restore this title from the Recycle Bin"
              className="inline-flex items-center gap-1 rounded-lg border border-emerald-500/30 bg-emerald-500/10 hover:bg-emerald-500/20 text-emerald-600 dark:text-emerald-400 px-2.5 py-1 text-[11px] font-medium transition cursor-pointer disabled:opacity-40"
            >
              <span>Restore</span>
              <IconRefresh className={`h-3 w-3 ${restoreMut.isPending ? 'animate-spin' : ''}`} />
            </button>
          ) : (
            <button
              onClick={(e) => {
                e.stopPropagation();
                onInspectAnime(row.id);
              }}
              className="inline-flex items-center gap-1 rounded-lg border border-slate-200 dark:border-white/10 px-2.5 py-1 text-[11px] font-medium hover:bg-orange-600 hover:text-white hover:border-orange-600 transition cursor-pointer"
            >
              <span>Inspect</span>
              <IconExternalLink className="h-3 w-3" />
            </button>
          );
        },
      }),
    ],
    [onInspectAnime, selectedIds, allPageSelected, filterBy, canDelete, restoreMut]
  );

  const table = useReactTable({
    data: items,
    columns,
    getCoreRowModel: getCoreRowModel(),
  });

  return (
    <div className="space-y-4">
      {/* Sticky Header & Filter Controls Area */}
      <div className="glass-surface-overlay sticky top-14 z-20 -mt-3 sm:-mt-4 lg:-mt-6 -mx-3 sm:-mx-4 lg:-mx-6 px-3 sm:px-4 lg:px-6 pt-3 sm:pt-4 lg:pt-4 pb-3 space-y-3 border-b border-slate-200/70 dark:border-white/[0.08] transition-colors">
        {/* Toolbar Header (Title & Main Action Buttons) */}
        <div className="flex flex-col sm:flex-row sm:items-center justify-between gap-3 min-w-0">
          <div className="min-w-0 space-y-1.5">
            <h2 className="text-xl font-bold tracking-tight">Catalog Data Grid</h2>
            <p className="text-xs text-slate-500 dark:text-slate-400">
              Click any title to open the Slide-Over Inspector Drawer (metadata, episodes, streaming links).
            </p>
            {integritySummaryQuery.data && (
              <button
                type="button"
                onClick={onRepairAssets}
                className="inline-flex max-w-full flex-wrap items-center gap-x-2.5 gap-y-1 rounded-lg border border-slate-200/80 dark:border-white/10 bg-white/70 dark:bg-white/[0.03] px-2.5 py-1 text-[11px] font-medium text-slate-700 dark:text-slate-300 hover:border-orange-500/40 transition cursor-pointer"
              >
                <span className="font-bold text-orange-600 dark:text-orange-400 tabular-nums">
                  {integritySummaryQuery.data.average_completeness_score.toFixed(1)}% Completeness
                </span>
                <span className="text-emerald-600 dark:text-emerald-400 tabular-nums">
                  {integritySummaryQuery.data.healthy_count} Healthy
                </span>
                {integritySummaryQuery.data.needs_repair_count > 0 && (
                  <span className="text-amber-600 dark:text-amber-400 tabular-nums">
                    {integritySummaryQuery.data.needs_repair_count} Needs Repair
                  </span>
                )}
                <span className="text-slate-400 tabular-nums">
                  {integritySummaryQuery.data.storage_verified_count}/{integritySummaryQuery.data.total_active_anime} Storage OK
                </span>
              </button>
            )}
          </div>

          <div className="grid grid-cols-1 sm:grid-cols-2 lg:grid-cols-4 items-center gap-2 w-full sm:w-auto">
            {canWrite && (
              <Tooltip content="Sync canonical micro-trope tags from AniList MediaTagCollection" side="bottom">
                <AppButton
                  type="button"
                  variant="secondary"
                  size="sm"
                  fullWidth
                  disabled={syncTagsMutation.isPending}
                  onClick={() => syncTagsMutation.mutate()}
                  leftIcon={
                    <IconRefresh
                      className={`h-3.5 w-3.5 text-indigo-500 ${
                        syncTagsMutation.isPending ? 'animate-spin' : ''
                      }`}
                    />
                  }
                >
                  {syncTagsMutation.isPending ? 'Syncing Tags...' : 'Sync Tags'}
                </AppButton>
              </Tooltip>
            )}
            <Tooltip content="Audit and repair missing banners, covers, and links" side="bottom">
              <AppButton
                type="button"
                variant="secondary"
                size="sm"
                fullWidth
                onClick={onRepairAssets}
                leftIcon={<IconWrench className="h-3.5 w-3.5 text-orange-500" />}
              >
                Repair Assets
              </AppButton>
            </Tooltip>
            <Tooltip content="Import catalog records from AniList, MAL, or CSV" side="bottom">
              <AppButton
                type="button"
                variant="secondary"
                size="sm"
                fullWidth
                onClick={onBulkImport}
                leftIcon={<IconDownload className="h-3.5 w-3.5 text-sky-500" />}
              >
                Bulk Import
              </AppButton>
            </Tooltip>
            <Tooltip content="Manually create a new custom anime record" side="bottom">
              <AppButton
                type="button"
                variant="primary"
                size="sm"
                fullWidth
                onClick={onCreateAnime}
                leftIcon={<IconPlus className="h-3.5 w-3.5" />}
              >
                Create Custom
              </AppButton>
            </Tooltip>
          </div>
        </div>

        {/* Filters & Search Toolbar — unified 32px row */}
        <div className="glass-nested-plain rounded-xl border border-slate-200/80 dark:border-white/10 p-2 sm:p-2.5 flex flex-wrap xl:flex-nowrap items-center justify-between gap-2">
          <div className="flex items-center gap-1 overflow-x-auto no-scrollbar min-w-0 flex-1">
            {FILTER_TABS.map((t) => (
              <button
                key={t.id}
                type="button"
                onClick={() => {
                  setFilterBy(t.id);
                  setPage(1);
                }}
                className={`app-control-sm shrink-0 rounded-lg px-2.5 text-xs font-medium transition inline-flex items-center cursor-pointer ${
                  filterBy === t.id
                    ? 'bg-orange-600 text-white shadow-xs font-semibold'
                    : 'text-slate-600 dark:text-slate-300 hover:bg-slate-100 dark:hover:bg-white/5'
                }`}
              >
                {t.label}
              </button>
            ))}
          </div>

          <div className="flex items-center gap-1.5 shrink-0 flex-wrap sm:flex-nowrap">
            <AppSearchField
              controlSize="sm"
              value={search}
              onChange={(e) => setSearch(e.target.value)}
              onClear={search ? () => setSearch('') : undefined}
              placeholder="Search catalog..."
              containerClassName="w-36 sm:w-40 lg:w-44"
            />

            <div className="flex items-center">
              <CustomSelect
                value={genreFilter}
                onChange={handleGenreChange}
                options={genreOptions}
                placeholder="All Genres"
                placement="bottom"
                align="right"
                size="sm"
                className="w-36 sm:w-40"
              />
            </div>

            <div className="flex items-center">
              <CustomSelect
                value={sortBy}
                onChange={handleSortChange}
                options={SORT_OPTIONS.map((opt) => ({ value: opt.id, label: opt.label }))}
                placement="bottom"
                align="right"
                size="sm"
                className="w-36"
              />
            </div>

            {/* Scroll Mode Toggle (Pagination / Infinite) */}
            <div className="app-control-sm inline-flex items-center rounded-lg border border-slate-200 dark:border-white/10 bg-slate-50/80 dark:bg-white/[0.03] p-0.5 shrink-0">
              <Tooltip content="Classic Page-by-Page View" side="top">
                <button
                  type="button"
                  onClick={() => handleSetScrollMode('pagination')}
                  className={`inline-flex h-full items-center gap-1 px-2 rounded-md text-xs font-medium transition cursor-pointer ${
                    scrollMode === 'pagination'
                      ? 'bg-white dark:bg-[#1c2436] text-orange-600 dark:text-orange-400 shadow-xs font-semibold'
                      : 'text-slate-500 hover:text-slate-800 dark:hover:text-slate-200'
                  }`}
                >
                  <IconLayers className="h-3.5 w-3.5" />
                  <span className="hidden 2xl:inline">Pages</span>
                </button>
              </Tooltip>
              <Tooltip content="Continuous Infinite Scroll Stream" side="top">
                <button
                  type="button"
                  onClick={() => handleSetScrollMode('infinite')}
                  className={`inline-flex h-full items-center gap-1 px-2 rounded-md text-xs font-medium transition cursor-pointer ${
                    scrollMode === 'infinite'
                      ? 'bg-white dark:bg-[#1c2436] text-orange-600 dark:text-orange-400 shadow-xs font-semibold'
                      : 'text-slate-500 hover:text-slate-800 dark:hover:text-slate-200'
                  }`}
                >
                  <IconInfinity className="h-3.5 w-3.5" />
                  <span className="hidden 2xl:inline">Infinite</span>
                </button>
              </Tooltip>
            </div>

            {/* View Mode Toggle (Table / Grid) */}
            <div className="app-control-sm inline-flex items-center rounded-lg border border-slate-200 dark:border-white/10 bg-slate-50/80 dark:bg-white/[0.03] p-0.5 shrink-0">
              <Tooltip content="Dense Table Data View" side="top">
                <button
                  type="button"
                  onClick={() => handleSetViewMode('table')}
                  className={`inline-flex h-full items-center gap-1 px-2 rounded-md text-xs font-medium transition cursor-pointer ${
                    viewMode === 'table'
                      ? 'bg-white dark:bg-[#1c2436] text-orange-600 dark:text-orange-400 shadow-xs font-semibold'
                      : 'text-slate-500 hover:text-slate-800 dark:hover:text-slate-200'
                  }`}
                >
                  <IconTable className="h-3.5 w-3.5" />
                  <span className="hidden 2xl:inline">Table</span>
                </button>
              </Tooltip>
              <Tooltip content="Visual Poster Grid View" side="top">
                <button
                  type="button"
                  onClick={() => handleSetViewMode('grid')}
                  className={`inline-flex h-full items-center gap-1 px-2 rounded-md text-xs font-medium transition cursor-pointer ${
                    viewMode === 'grid'
                      ? 'bg-white dark:bg-[#1c2436] text-orange-600 dark:text-orange-400 shadow-xs font-semibold'
                      : 'text-slate-500 hover:text-slate-800 dark:hover:text-slate-200'
                  }`}
                >
                  <IconLayoutGrid className="h-3.5 w-3.5" />
                  <span className="hidden 2xl:inline">Grid</span>
                </button>
              </Tooltip>
            </div>
          </div>
        </div>

        {/* Bulk Action Bar */}
        <BulkActionBar
          selectedCount={selectedIds.size}
          entityLabel="anime title(s)"
          onClear={() => setSelectedIds(new Set())}
          onBulkDelete={() => bulkDeleteMut.mutate(Array.from(selectedIds))}
          isDeleting={bulkDeleteMut.isPending}
          deleteDisabled={!canDelete}
          deleteDisabledReason="Admin / Super Admin role required"
        />
      </div>

      {/* Main Content: Table or Grid */}
      {viewMode === 'grid' ? (
        <div className="rounded-xl border border-slate-200 dark:border-white/10 bg-white dark:bg-[#141b29] p-3 sm:p-4 shadow-xs">
          {isError ? (
            <ErrorStateCard
              title="Failed to Load Catalog Grid"
              message="Could not retrieve anime titles from the server. Check your connection or verify the database service is running."
              onRetry={() => refetch()}
            />
          ) : isLoading ? (
            <div className="py-20 text-center text-xs text-slate-400">Loading catalog records...</div>
          ) : items.length === 0 ? (
            <EmptyState
              icon={IconSearchOff}
              title="No anime records found"
              description={
                debouncedSearch
                  ? `No titles matched "${debouncedSearch}". Check for typos or reset your search.`
                  : 'No anime match this specific category filter.'
              }
              action={{
                label: 'Reset Filters',
                onClick: () => {
                  setSearch('');
                  setDebouncedSearch('');
                  setFilterBy('all');
                  setPage(1);
                },
              }}
            />
          ) : (
            <>
              <div
                key={scrollMode === 'pagination' ? `${filterBy}-${sortBy}-${page}` : `${filterBy}-${sortBy}-infinite`}
                className={`grid grid-cols-2 sm:grid-cols-3 md:grid-cols-4 lg:grid-cols-6 xl:grid-cols-8 2xl:grid-cols-10 gap-2.5 sm:gap-3 animate-table-swap gpu-layer ${
                  isFetching ? 'opacity-70 transition-opacity' : 'transition-opacity'
                }`}
              >
                {items.map((anime) => {
                  const isSelected = selectedIds.has(anime.id);
                  const hasCover = Boolean(anime.cover_image_large);
                  const title = anime.title_english || anime.title_romaji || 'Untitled';
                  const score =
                    anime.avg_score != null
                      ? anime.avg_score > 10
                        ? anime.avg_score / 10
                        : anime.avg_score
                      : null;
                  return (
                    <div
                      key={anime.id}
                      className={`group relative flex flex-col rounded-xl overflow-hidden border transition duration-150 bg-slate-50 dark:bg-white/[0.02] hover:border-orange-500/50 hover:shadow-md ${
                        isSelected
                          ? 'border-orange-500 ring-2 ring-orange-500/30'
                          : 'border-slate-200 dark:border-white/10'
                      }`}
                    >
                      {/* Poster Image (3:4 ratio) */}
                      <div className="relative aspect-[3/4] w-full overflow-hidden bg-slate-200 dark:bg-white/5">
                        <button
                          type="button"
                          onClick={() => onInspectAnime(anime.id)}
                          aria-label={`Inspect ${title}`}
                          className="block w-full h-full cursor-pointer"
                        >
                          {hasCover ? (
                            <img
                              src={resolveMediaUrl(anime.cover_image_large)}
                              alt={title}
                              loading="lazy"
                              onError={(e) => {
                                (e.target as HTMLElement).style.display = 'none';
                              }}
                              className="h-full w-full object-cover transition-transform duration-300 group-hover:scale-105"
                            />
                          ) : (
                            <div className="flex h-full w-full items-center justify-center text-slate-400">
                              <IconImageOff className="h-8 w-8 stroke-1" />
                            </div>
                          )}
                        </button>

                        {/* Top Badges & Checkbox Overlay */}
                        <div className="absolute top-1.5 inset-x-1.5 flex items-center justify-between gap-1 z-10 pointer-events-none">
                          <label className="pointer-events-auto h-5 w-5 rounded bg-black/60 backdrop-blur-xs flex items-center justify-center cursor-pointer border border-white/20 hover:border-orange-400 transition">
                            <input
                              type="checkbox"
                              checked={isSelected}
                              onClick={(e) => e.stopPropagation()}
                              onChange={() => toggleRow(anime.id)}
                              aria-label={`Select ${title}`}
                              className="accent-orange-600 h-3 w-3 rounded cursor-pointer"
                            />
                          </label>

                          <div className="flex items-center gap-1">
                            {anime.is_custom && (
                              <span className="rounded bg-amber-500 text-black text-[8px] font-bold px-1 py-0.5 tracking-tight uppercase shadow-xs">
                                Custom
                              </span>
                            )}
                            <span className="rounded bg-black/75 backdrop-blur-xs text-white text-[9px] font-mono px-1.5 py-0.5">
                              {anime.format || 'TV'}
                            </span>
                          </div>
                        </div>

                        {/* Score Pill */}
                        {score !== null && score !== undefined && (
                          <div className="absolute bottom-1.5 right-1.5 z-10">
                            <span
                              className={`rounded px-1.5 py-0.5 text-[9px] font-mono font-bold backdrop-blur-xs shadow-xs ${
                                score >= 8.0
                                  ? 'bg-emerald-500/90 text-white'
                                  : score >= 6.5
                                  ? 'bg-amber-500/90 text-white'
                                  : 'bg-black/75 text-slate-300'
                              }`}
                            >
                              {score.toFixed(1)}
                            </span>
                          </div>
                        )}
                      </div>

                      {/* Meta info */}
                      <div className="p-2 flex-1 flex flex-col justify-between">
                        <div>
                          <button
                            type="button"
                            onClick={() => onInspectAnime(anime.id)}
                            title={title}
                            className="text-left text-[11px] font-semibold line-clamp-2 text-slate-900 dark:text-slate-100 group-hover:text-orange-600 dark:group-hover:text-orange-400 hover:underline focus:underline transition leading-snug cursor-pointer"
                          >
                            {title}
                          </button>
                          <div className="text-[10px] text-slate-500 dark:text-slate-400 mt-0.5 truncate">
                            {anime.season_year ? `${anime.season_year} · ` : ''}
                            {anime.episodes ? `${anime.episodes} eps` : anime.status?.toLowerCase().replace('_', ' ') || 'unknown'}
                          </div>
                        </div>

                        <div className="mt-1.5 pt-1.5 border-t border-slate-200/80 dark:border-white/5 flex items-center justify-between text-[9px] text-slate-400">
                          <span className="font-mono">#{anime.id}</span>
                          {(filterBy === 'trash' || anime.is_deleted) ? (
                            <button
                              disabled={restoreMut.isPending || !canDelete}
                              onClick={(e) => {
                                e.stopPropagation();
                                restoreMut.mutate(anime.id);
                              }}
                              className="inline-flex items-center gap-1 rounded bg-emerald-500/10 hover:bg-emerald-500/20 text-emerald-600 dark:text-emerald-400 border border-emerald-500/30 px-1.5 py-0.5 font-semibold transition cursor-pointer disabled:opacity-40"
                              title="Restore title from Recycle Bin"
                            >
                              <span>Restore</span>
                              <IconRefresh className={`h-2.5 w-2.5 ${restoreMut.isPending ? 'animate-spin' : ''}`} />
                            </button>
                          ) : (
                            <span className="capitalize text-slate-500 dark:text-slate-400 truncate max-w-[70px]">
                              {anime.status?.toLowerCase().replace('_', ' ') || ''}
                            </span>
                          )}
                        </div>
                      </div>
                    </div>
                  );
                })}
              </div>

              {/* Infinite Scroll Loaders & Footer */}
              {scrollMode === 'infinite' ? (
                <div className="mt-6 space-y-4">
                  {/* Bottom sentinel for automatic intersection fetching */}
                  <div ref={sentinelRef} className="h-6 w-full" />

                  {isFetchingNextPage && (
                    <div className="grid grid-cols-2 sm:grid-cols-3 md:grid-cols-4 lg:grid-cols-6 xl:grid-cols-8 gap-2.5 sm:gap-3">
                      {[1, 2, 3, 4, 5, 6].map((idx) => (
                        <div
                          key={idx}
                          className="h-44 rounded-xl bg-slate-100 dark:bg-white/5 animate-pulse"
                        />
                      ))}
                    </div>
                  )}

                  <div className="border-t border-slate-200 dark:border-white/10 pt-4 flex flex-col sm:flex-row items-center justify-between gap-3 text-xs text-slate-500 dark:text-slate-400">
                    <div>
                      Loaded <span className="font-semibold text-slate-800 dark:text-slate-200">{items.length}</span> of{' '}
                      <span className="font-semibold text-slate-800 dark:text-slate-200">{totalTitles.toLocaleString()}</span> titles
                      {isInfiniteFetching ? ' · syncing...' : ''}
                    </div>

                    {hasNextPage && !isFetchingNextPage && (
                      <button
                        type="button"
                        onClick={() => fetchNextPage()}
                        className="inline-flex items-center gap-1.5 rounded-lg border border-slate-200 dark:border-white/10 px-3.5 py-1.5 font-medium hover:border-orange-500 hover:text-orange-500 transition"
                      >
                        <IconRefresh className="h-3.5 w-3.5" />
                        <span>Load Next Batch</span>
                      </button>
                    )}

                    {!hasNextPage && items.length > 0 && (
                      <span className="text-[11px] text-slate-400">
                        You have reached the end of the catalog
                      </span>
                    )}
                  </div>
                </div>
              ) : (
                /* Grid Pagination Footer */
                <AppPagination
                  page={currentPage}
                  totalPages={totalPages}
                  totalItems={totalTitles}
                  itemLabel="titles"
                  isUpdating={isFetching}
                  onPageChange={(next) => setPage(next)}
                  className="mt-4"
                />
              )}
            </>
          )}
        </div>
      ) : (
        /* Table Container */
        <div className="rounded-xl border border-slate-200 dark:border-white/10 bg-white dark:bg-[#141b29] overflow-hidden shadow-xs">
          <div tabIndex={0} role="region" aria-label="Anime catalog entries table" className="overflow-x-auto focus:outline-none focus:ring-1 focus:ring-orange-500/50">
            <table className="w-full text-left border-collapse">
              <thead>
                {table.getHeaderGroups().map((hg) => (
                  <tr
                    key={hg.id}
                    className="border-b border-slate-200 dark:border-white/10 bg-slate-50/70 dark:bg-white/[0.02] text-[11px] font-semibold uppercase tracking-wider text-slate-500 dark:text-slate-400"
                  >
                    {hg.headers.map((header) => (
                      <th key={header.id} className="px-4 py-3">
                        {header.isPlaceholder
                          ? null
                          : flexRender(header.column.columnDef.header, header.getContext())}
                      </th>
                    ))}
                  </tr>
                ))}
              </thead>
              <tbody
                key={scrollMode === 'pagination' ? `${filterBy}-${sortBy}-${page}` : `${filterBy}-${sortBy}-infinite-table`}
                className={`divide-y divide-slate-100 dark:divide-white/5 text-sm animate-table-swap gpu-layer ${
                  isFetching ? 'opacity-70 transition-opacity' : 'transition-opacity'
                }`}
              >
                {isError ? (
                  <tr>
                    <td colSpan={7} className="p-6">
                      <ErrorStateCard
                        title="Failed to Load Catalog Table"
                        message="Unable to communicate with the AniTrack catalog database. Check backend connection."
                        onRetry={() => refetch()}
                      />
                    </td>
                  </tr>
                ) : isLoading ? (
                  <tr>
                    <td colSpan={7} className="px-4 py-12 text-center text-xs text-slate-400">
                      Loading catalog records...
                    </td>
                  </tr>
                ) : table.getRowModel().rows.length === 0 ? (
                  <tr>
                    <td colSpan={7} className="p-6">
                      <EmptyState
                        icon={IconSearchOff}
                        title="No anime records found"
                        description={
                          debouncedSearch
                            ? `No titles matched "${debouncedSearch}". Check for typos or reset your search.`
                            : 'No anime match this specific category filter.'
                        }
                        action={{
                          label: 'Reset Filters',
                          onClick: () => {
                            setSearch('');
                            setDebouncedSearch('');
                            setFilterBy('all');
                            setPage(1);
                          },
                        }}
                      />
                    </td>
                  </tr>
                ) : (
                  table.getRowModel().rows.map((row) => (
                    <tr
                      key={row.id}
                      className="hover:bg-slate-50 dark:hover:bg-white/[0.03] transition"
                    >
                      {row.getVisibleCells().map((cell) => (
                        <td key={cell.id} className="px-4 py-2.5 align-middle">
                          {flexRender(cell.column.columnDef.cell, cell.getContext())}
                        </td>
                      ))}
                    </tr>
                  ))
                )}
              </tbody>
            </table>
          </div>

          {/* Table Footer (Infinite or Paged) */}
          {scrollMode === 'infinite' ? (
            <div className="border-t border-slate-200 dark:border-white/10 px-4 py-3 flex flex-col sm:flex-row items-center justify-between gap-3 text-xs text-slate-500 dark:text-slate-400">
              <div ref={sentinelRef} className="h-1 w-full" />
              <div>
                Loaded <span className="font-semibold text-slate-800 dark:text-slate-200">{items.length}</span> of{' '}
                <span className="font-semibold text-slate-800 dark:text-slate-200">{totalTitles.toLocaleString()}</span> titles
                {isFetchingNextPage ? ' · loading next batch...' : ''}
              </div>

              {hasNextPage && !isFetchingNextPage && (
                <button
                  type="button"
                  onClick={() => fetchNextPage()}
                  className="inline-flex items-center gap-1.5 rounded-lg border border-slate-200 dark:border-white/10 px-3 py-1 font-medium hover:border-orange-500 hover:text-orange-500 transition"
                >
                  <IconRefresh className="h-3.5 w-3.5" />
                  <span>Load More</span>
                </button>
              )}

              {!hasNextPage && items.length > 0 && (
                <span className="text-[11px] text-slate-400">End of catalog records</span>
              )}
            </div>
          ) : (
            <AppPagination
              page={currentPage}
              totalPages={totalPages}
              totalItems={totalTitles}
              itemLabel="titles"
              isUpdating={isFetching}
              onPageChange={(next) => setPage(next)}
              className="px-4 py-2.5"
            />
          )}
        </div>
      )}

      {/* Floating Scroll to Top Quick Action */}
      {showScrollTop && (
        <button
          type="button"
          onClick={() => window.scrollTo({ top: 0, behavior: 'smooth' })}
          className="fixed bottom-6 right-6 z-40 p-3 rounded-full bg-orange-600 hover:bg-orange-500 text-white shadow-lg transition-all transform hover:scale-110 active:scale-95 border border-white/20"
          title="Scroll to Top"
        >
          <IconArrowUp className="h-4 w-4" />
        </button>
      )}
    </div>
  );
};
