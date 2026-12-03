import React, { useEffect, useState } from 'react';
import { IconTrash, IconX, IconAlertTriangle } from './MinimalistIcons';

interface BulkActionBarProps {
  selectedCount: number;
  entityLabel: string;
  onClear: () => void;
  onBulkDelete: () => void;
  isDeleting?: boolean;
  deleteDisabled?: boolean;
  deleteDisabledReason?: string;
  extraActions?: React.ReactNode;
}

/** Shared sticky bulk selection action bar with two-step inline delete confirmation. */
export const BulkActionBar: React.FC<BulkActionBarProps> = ({
  selectedCount,
  entityLabel,
  onClear,
  onBulkDelete,
  isDeleting = false,
  deleteDisabled = false,
  deleteDisabledReason,
  extraActions,
}) => {
  const [confirming, setConfirming] = useState(false);

  useEffect(() => {
    if (selectedCount === 0) setConfirming(false);
  }, [selectedCount]);

  if (selectedCount === 0) return null;

  return (
    <div className="rounded-xl border border-orange-500/30 bg-orange-500/[0.08] dark:bg-orange-500/10 px-3.5 sm:px-4 py-2.5 flex flex-col sm:flex-row sm:items-center justify-between gap-3 text-xs shadow-xs animate-slide-up gpu-layer">
      <div className="flex items-center justify-between sm:justify-start gap-2 font-semibold text-orange-700 dark:text-orange-300 w-full sm:w-auto">
        <div className="flex items-center gap-2">
          <span className="inline-flex h-5 min-w-5 items-center justify-center rounded-full bg-orange-600 px-1.5 text-[11px] font-bold text-white tabular-nums">
            {selectedCount}
          </span>
          <span>
            {entityLabel} selected
          </span>
        </div>
        <button
          type="button"
          onClick={() => {
            setConfirming(false);
            onClear();
          }}
          className="inline-flex items-center gap-1 rounded-md px-2 py-0.5 text-[11px] font-medium text-slate-600 dark:text-slate-300 hover:bg-white/60 dark:hover:bg-white/10 transition"
        >
          <IconX className="h-3 w-3" /> Clear
        </button>
      </div>

      <div className="flex flex-col sm:flex-row items-stretch sm:items-center gap-2 w-full sm:w-auto">
        {extraActions}
        {confirming ? (
          <div className="flex flex-col sm:flex-row items-stretch sm:items-center gap-2 rounded-lg border border-rose-500/40 bg-rose-500/15 p-2 sm:px-2.5 sm:py-1 w-full sm:w-auto">
            <div className="flex items-center gap-1.5">
              <IconAlertTriangle className="h-3.5 w-3.5 text-rose-500 shrink-0" />
              <span className="font-semibold text-rose-600 dark:text-rose-300">
                Permanently delete {selectedCount}?
              </span>
            </div>
            <div className="flex items-center gap-1.5 w-full sm:w-auto">
              <button
                type="button"
                disabled={isDeleting}
                onClick={() => {
                  onBulkDelete();
                  setConfirming(false);
                }}
                className="flex-1 sm:flex-initial rounded-md bg-rose-600 hover:bg-rose-500 disabled:opacity-50 px-2.5 py-1 font-semibold text-white transition text-center"
              >
                {isDeleting ? 'Deleting...' : 'Confirm'}
              </button>
              <button
                type="button"
                onClick={() => setConfirming(false)}
                className="flex-1 sm:flex-initial rounded-md px-2 py-1 text-slate-600 dark:text-slate-300 hover:bg-white/40 dark:hover:bg-white/10 text-center"
              >
                Cancel
              </button>
            </div>
          </div>
        ) : deleteDisabled ? (
          <div
            title={deleteDisabledReason || 'Deletion requires higher privileges'}
            className="inline-flex items-center justify-center gap-1.5 rounded-lg bg-slate-200 dark:bg-white/10 px-3.5 py-2 sm:py-1.5 font-semibold text-slate-400 dark:text-slate-500 cursor-not-allowed w-full sm:w-auto shadow-xs text-xs"
          >
            <IconTrash className="h-3.5 w-3.5" />
            <span>Delete Locked ({deleteDisabledReason || 'Admin Only'})</span>
          </div>
        ) : (
          <button
            type="button"
            disabled={isDeleting}
            onClick={() => setConfirming(true)}
            className="inline-flex items-center justify-center gap-1.5 rounded-lg bg-rose-600 hover:bg-rose-500 disabled:opacity-50 px-3.5 py-2 sm:py-1.5 font-semibold text-white transition w-full sm:w-auto shadow-xs"
          >
            <IconTrash className="h-3.5 w-3.5" />
            Bulk Delete ({selectedCount})
          </button>
        )}
      </div>
    </div>
  );
};
