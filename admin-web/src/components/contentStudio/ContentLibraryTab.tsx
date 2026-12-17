import React, { useState, useMemo } from 'react';
import { CustomSelect } from '../CustomDropdown';
import { AppDialog } from '../ui/AppDialog';
import {
  IconPosts,
  IconTrash,
  IconLayers,
  IconRefresh,
  IconArrowRight,
} from '../MinimalistIcons';
import {
  STUDIO_PLATFORMS,
  renderPlatformIcon,
  parseBackendDate,
  safeExportFilename,
  triggerBlobDownload,
} from './studioUtils';
import { useConfirm } from '../ConfirmModal';
import type {
  GeneratedContentItem,
  ContentStatus,
} from '../../types/admin';

interface ContentLibraryTabProps {
  drafts: GeneratedContentItem[];
  isLoading: boolean;
  onRefresh: () => void;
  onEditDraft: (draft: GeneratedContentItem) => void;
  onDeleteDraft: (id: number) => void;
  onUpdateStatus: (id: number, status: ContentStatus) => void;
  onFetchVersions: (id: number) => Promise<GeneratedContentItem[]>;
  onToast: (msg: string, type?: 'success' | 'error') => void;
}

export const ContentLibraryTab: React.FC<ContentLibraryTabProps> = ({
  drafts,
  isLoading,
  onRefresh,
  onEditDraft,
  onDeleteDraft,
  onUpdateStatus,
  onFetchVersions,
  onToast,
}) => {
  const confirm = useConfirm();
  const [statusFilter, setStatusFilter] = useState<string>('all');
  const [platformFilter, setPlatformFilter] = useState<string>('all');
  const [searchQuery, setSearchQuery] = useState<string>('');
  const [viewMode, setViewMode] = useState<'grid' | 'table'>('grid');

  // Version history modal state
  const [versionsModalOpen, setVersionsModalOpen] = useState<boolean>(false);
  const [loadingVersions, setLoadingVersions] = useState<boolean>(false);
  const [selectedVersions, setSelectedVersions] = useState<GeneratedContentItem[]>([]);
  const [activeDraftForVersions, setActiveDraftForVersions] = useState<GeneratedContentItem | null>(null);

  const filteredDrafts = useMemo(() => {
    return drafts.filter((d) => {
      if (statusFilter !== 'all' && d.status !== statusFilter) return false;
      if (platformFilter !== 'all' && d.platform !== platformFilter) return false;
      if (searchQuery.trim()) {
        const q = searchQuery.toLowerCase();
        const matchTitle = d.title.toLowerCase().includes(q);
        const matchTopic = d.topic.toLowerCase().includes(q);
        if (!matchTitle && !matchTopic) return false;
      }
      return true;
    });
  }, [drafts, statusFilter, platformFilter, searchQuery]);

  const handleOpenVersions = async (draft: GeneratedContentItem) => {
    setActiveDraftForVersions(draft);
    setSelectedVersions([]);
    setLoadingVersions(true);
    setVersionsModalOpen(true);
    try {
      const vers = await onFetchVersions(draft.id);
      setSelectedVersions(vers);
    } catch {
      onToast('Could not load version history', 'error');
    } finally {
      setLoadingVersions(false);
    }
  };

  const handleExportSingle = (draft: GeneratedContentItem, format: 'md' | 'json') => {
    if (format === 'md') {
      const content = `# ${draft.title}\n\nPlatform: ${draft.platform}\nTopic: ${draft.topic}\nStatus: ${draft.status}\n\n${draft.script_body}\n`;
      triggerBlobDownload(content, 'text/markdown', safeExportFilename(draft.title, 'md'));
    } else {
      triggerBlobDownload(
        JSON.stringify(draft, null, 2),
        'application/json',
        safeExportFilename(draft.title, 'json')
      );
    }
    onToast(`Exported draft as ${format.toUpperCase()}`, 'success');
  };

  return (
    <div className="space-y-6">
      {/* Filters & Actions Bar */}
      <div className="flex flex-col gap-4 lg:flex-row lg:items-center lg:justify-between rounded-2xl border border-slate-200/80 dark:border-white/[0.08] bg-white/70 dark:bg-[#141b29]/80 p-5 backdrop-blur-md shadow-xs">
        <div>
          <div className="flex items-center gap-2">
            <div className="flex h-8 w-8 items-center justify-center rounded-xl bg-purple-500/10 text-purple-600 dark:text-purple-400">
              <IconPosts size={18} />
            </div>
            <h2 className="text-base font-bold text-slate-900 dark:text-white">
              Content Library &amp; Version Archives
            </h2>
          </div>
          <p className="mt-1 text-xs text-slate-500 dark:text-slate-400">
            Multi-platform editorial drafts, review stages, approval workflows, and changelog history
          </p>
        </div>

        <div className="flex flex-wrap items-center gap-2">
          {/* Status filter */}
          <div className="flex flex-wrap items-center rounded-xl border border-slate-200 dark:border-white/10 bg-slate-100/80 dark:bg-slate-900/80 p-1">
            {['all', 'idea', 'draft', 'in_review', 'approved', 'scheduled', 'published'].map((st) => (
              <button
                key={st}
                onClick={() => setStatusFilter(st)}
                className={`rounded-lg px-2.5 py-1 text-xs font-semibold capitalize transition-all ${
                  statusFilter === st
                    ? 'bg-purple-600 text-white shadow-xs'
                    : 'text-slate-600 dark:text-slate-400 hover:text-slate-900 dark:hover:text-white'
                }`}
              >
                {st.replace('_', ' ')}
              </button>
            ))}
          </div>

          {/* Platform filter */}
          <CustomSelect
            value={platformFilter}
            onChange={setPlatformFilter}
            align="right"
            className="min-w-[140px]"
            options={[
              { value: 'all', label: 'All Platforms' },
              ...STUDIO_PLATFORMS.map((p) => ({ value: p.id, label: p.shortLabel })),
            ]}
          />

          <div className="inline-flex items-center rounded-xl border border-slate-200 dark:border-white/10 bg-slate-100/80 dark:bg-slate-900/80 p-1">
            {(['grid', 'table'] as const).map((mode) => (
              <button
                key={mode}
                type="button"
                onClick={() => setViewMode(mode)}
                className={`rounded-lg px-2.5 py-1 text-xs font-semibold capitalize transition ${
                  viewMode === mode
                    ? 'bg-purple-600 text-white shadow-xs'
                    : 'text-slate-600 dark:text-slate-400 hover:text-slate-900 dark:hover:text-white'
                }`}
              >
                {mode}
              </button>
            ))}
          </div>

          <button
            type="button"
            onClick={onRefresh}
            disabled={isLoading}
            aria-label="Refresh library"
            className="inline-flex items-center gap-1 rounded-xl border border-slate-200 dark:border-white/10 bg-white dark:bg-slate-900 px-2.5 py-2 text-xs font-semibold text-slate-700 dark:text-slate-300 hover:bg-slate-50 dark:hover:bg-slate-800 transition disabled:opacity-50"
          >
            <IconRefresh size={13} className={isLoading ? 'animate-spin' : ''} />
          </button>
        </div>
      </div>

      {/* Search Input Bar */}
      <div className="flex items-center justify-between gap-3">
        <div className="relative w-full max-w-md">
          <input
            type="text"
            aria-label="Search drafts by title, subject, or anime"
            value={searchQuery}
            onChange={(e) => setSearchQuery(e.target.value)}
            placeholder="Search drafts by title, subject, or anime..."
            className="w-full rounded-xl border border-slate-200 dark:border-white/10 bg-white dark:bg-[#141b29] px-4 py-2 text-xs text-slate-900 dark:text-white placeholder:text-slate-400 focus:outline-none focus:ring-1 focus:ring-purple-500"
          />
        </div>

        <div className="text-xs font-mono text-slate-500">
          {filteredDrafts.length} items found
        </div>
      </div>

      {/* Drafts Grid or Table */}
      {viewMode === 'table' && filteredDrafts.length > 0 ? (
        <div className="rounded-2xl border border-slate-200/80 dark:border-white/[0.08] bg-white/70 dark:bg-[#141b29]/80 p-4 backdrop-blur-md shadow-xs overflow-x-auto">
          <table className="w-full text-left text-xs">
            <thead className="border-b border-slate-200/80 dark:border-white/[0.08] text-[10px] font-bold uppercase tracking-wider text-slate-400">
              <tr>
                <th className="pb-2 pr-3">Platform</th>
                <th className="pb-2 pr-3">Title</th>
                <th className="pb-2 pr-3">Topic</th>
                <th className="pb-2 pr-3">Ver</th>
                <th className="pb-2 pr-3">Status</th>
                <th className="pb-2 text-right">Actions</th>
              </tr>
            </thead>
            <tbody className="divide-y divide-slate-200/60 dark:divide-white/[0.05]">
              {filteredDrafts.map((draft) => (
                <tr key={draft.id} className="hover:bg-slate-50/50 dark:hover:bg-white/[0.02]">
                  <td className="py-2.5 pr-3">
                    <span className="inline-flex items-center gap-1.5 capitalize">
                      {renderPlatformIcon(draft.platform)}
                      <span>{draft.platform.replace('_', ' ')}</span>
                    </span>
                  </td>
                  <td className="py-2.5 pr-3 font-semibold text-slate-900 dark:text-white max-w-xs truncate">
                    {draft.title}
                  </td>
                  <td className="py-2.5 pr-3 text-slate-500 dark:text-slate-400 max-w-xs truncate">
                    {draft.topic}
                  </td>
                  <td className="py-2.5 pr-3 font-mono text-slate-400">v{draft.version}</td>
                  <td className="py-2.5 pr-3 capitalize">{draft.status.replace('_', ' ')}</td>
                  <td className="py-2.5 text-right space-x-2">
                    <button
                      type="button"
                      onClick={() => handleOpenVersions(draft)}
                      className="text-slate-500 hover:text-purple-500 font-medium"
                    >
                      History
                    </button>
                    <button
                      type="button"
                      onClick={() => onEditDraft(draft)}
                      className="text-purple-600 dark:text-purple-400 font-semibold hover:underline"
                    >
                      Edit
                    </button>
                  </td>
                </tr>
              ))}
            </tbody>
          </table>
        </div>
      ) : (
        <div className="grid grid-cols-1 md:grid-cols-2 lg:grid-cols-3 gap-4">
          {filteredDrafts.map((draft) => (
            <div
              key={draft.id}
              className="rounded-2xl border border-slate-200/80 dark:border-white/[0.08] bg-white/70 dark:bg-[#141b29]/80 p-5 backdrop-blur-md shadow-xs hover:border-purple-500/30 transition flex flex-col justify-between space-y-4"
            >
              <div className="space-y-3">
                <div className="flex items-start justify-between gap-2">
                  <div className="flex items-center gap-2">
                    <div className="p-1.5 rounded-lg border border-slate-200 dark:border-white/10 bg-slate-50 dark:bg-slate-800">
                      {renderPlatformIcon(draft.platform)}
                    </div>
                    <span className="text-[11px] font-bold uppercase tracking-wider text-slate-400 capitalize">
                      {draft.platform.replace('_', ' ')}
                    </span>
                  </div>
                  <div className="flex items-center gap-1.5">
                    <span className="text-[10px] font-mono text-slate-400">v{draft.version}</span>
                    <CustomSelect
                      value={draft.status}
                      onChange={(val) => onUpdateStatus(draft.id, val as ContentStatus)}
                      align="right"
                      className="min-w-[115px]"
                      buttonClassName="!py-1 !min-h-[26px] !text-[10px] !font-bold"
                      options={[
                        { value: 'idea', label: 'IDEA' },
                        { value: 'draft', label: 'DRAFT' },
                        { value: 'in_review', label: 'IN REVIEW' },
                        { value: 'approved', label: 'APPROVED' },
                        { value: 'scheduled', label: 'SCHEDULED' },
                        { value: 'published', label: 'PUBLISHED' },
                        { value: 'archived', label: 'ARCHIVED' },
                      ]}
                    />
                  </div>
                </div>

                <div>
                  <h3 className="text-sm font-bold text-slate-900 dark:text-white line-clamp-2 leading-snug">
                    {draft.title}
                  </h3>
                  <p className="mt-1 text-xs text-slate-500 dark:text-slate-400 line-clamp-1">
                    Topic: {draft.topic}
                  </p>
                </div>

                {draft.hook && (
                  <p className="text-xs text-slate-600 dark:text-slate-300 italic line-clamp-2 bg-slate-50 dark:bg-white/[0.02] p-2.5 rounded-xl border border-slate-200/60 dark:border-white/[0.04]">
                    &quot;{draft.hook}&quot;
                  </p>
                )}
              </div>

              <div className="pt-3 border-t border-slate-200/60 dark:border-white/[0.05] flex items-center justify-between text-xs">
                <div className="flex items-center gap-2">
                  <button
                    type="button"
                    onClick={() => handleOpenVersions(draft)}
                    className="text-slate-500 hover:text-purple-600 dark:hover:text-purple-400 font-medium"
                  >
                    History
                  </button>
                  <span>•</span>
                  <button
                    type="button"
                    onClick={() => handleExportSingle(draft, 'md')}
                    className="text-slate-500 hover:text-slate-800 dark:hover:text-white font-medium"
                  >
                    .MD
                  </button>
                  <span>•</span>
                  <button
                    type="button"
                    onClick={() => handleExportSingle(draft, 'json')}
                    className="text-slate-500 hover:text-slate-800 dark:hover:text-white font-medium"
                  >
                    JSON
                  </button>
                  <span>•</span>
                  <button
                    type="button"
                    onClick={async () => {
                      const ok = await confirm({
                        title: 'Delete Draft?',
                        message: `Are you sure you want to delete "${draft.title}"?`,
                        confirmLabel: 'Delete Draft',
                        variant: 'danger',
                      });
                      if (ok) {
                        onDeleteDraft(draft.id);
                      }
                    }}
                    className="text-slate-400 hover:text-rose-500 dark:hover:text-rose-400 transition"
                    title="Delete draft"
                  >
                    <IconTrash size={12} />
                  </button>
                </div>

                <div className="flex items-center gap-2">
                  <button
                    type="button"
                    onClick={() => onEditDraft(draft)}
                    className="inline-flex items-center gap-1 rounded-xl bg-purple-600 px-3 py-1.5 text-xs font-semibold text-white shadow-xs hover:bg-purple-500 transition"
                  >
                    <span>Edit in Studio</span>
                    <IconArrowRight size={12} />
                  </button>
                </div>
              </div>
            </div>
          ))}

          {filteredDrafts.length === 0 && (
            <div className="col-span-full rounded-2xl border border-dashed border-slate-200 dark:border-white/10 p-12 text-center space-y-3">
              <IconPosts size={32} className="mx-auto text-slate-400" />
              <h4 className="text-sm font-bold text-slate-900 dark:text-white">
                No content drafts found
              </h4>
              <p className="text-xs text-slate-500 dark:text-slate-400 max-w-sm mx-auto">
                Create your first draft using the Content Generator or adjust your filters above.
              </p>
            </div>
          )}
        </div>
      )}

      {/* Version History Modal */}
      <AppDialog
        open={Boolean(versionsModalOpen && activeDraftForVersions)}
        onClose={() => setVersionsModalOpen(false)}
        title="Version Changelog History"
        subtitle={activeDraftForVersions?.title}
        icon={<IconLayers size={16} />}
        maxWidthClass="max-w-2xl"
      >
        {loadingVersions ? (
          <div className="py-10 text-center space-y-2">
            <IconRefresh className="h-5 w-5 animate-spin mx-auto text-purple-500" />
            <p className="text-xs text-slate-400">Loading version lineage...</p>
          </div>
        ) : (
          <div className="space-y-3">
            {selectedVersions.map((v) => (
              <div
                key={v.id}
                className="rounded-xl border border-slate-200/80 dark:border-white/[0.08] bg-slate-50 dark:bg-white/[0.02] p-4 space-y-2"
              >
                <div className="flex items-center justify-between">
                  <span className="font-mono text-xs font-bold text-purple-600 dark:text-purple-400">
                    Version {v.version}
                  </span>
                  <span className="text-[10px] text-slate-400">
                    {parseBackendDate(v.created_at).toLocaleString()}
                  </span>
                </div>
                <div className="text-xs font-semibold text-slate-800 dark:text-slate-200">
                  {v.title}
                </div>
                <p className="text-xs text-slate-600 dark:text-slate-400 line-clamp-3 font-mono bg-black/5 dark:bg-black/30 p-2.5 rounded-lg">
                  {v.script_body}
                </p>
                <div className="flex items-center justify-end pt-1">
                  <button
                    type="button"
                    onClick={() => {
                      onEditDraft(v);
                      setVersionsModalOpen(false);
                    }}
                    className="text-xs font-semibold text-purple-600 dark:text-purple-400 hover:underline"
                  >
                    Restore this Version
                  </button>
                </div>
              </div>
            ))}
          </div>
        )}
      </AppDialog>
    </div>
  );
};
