import React from 'react';
import { AppButton } from './AppButton';
import { IconChevronLeft, IconChevronRight } from '../MinimalistIcons';

export interface AppPaginationProps {
  page: number;
  totalPages: number;
  totalItems?: number;
  itemLabel?: string;
  isUpdating?: boolean;
  onPageChange: (nextPage: number) => void;
  className?: string;
}

export const AppPagination: React.FC<AppPaginationProps> = ({
  page,
  totalPages,
  totalItems,
  itemLabel = 'items',
  isUpdating = false,
  onPageChange,
  className = '',
}) => {
  const safeTotalPages = Math.max(1, totalPages);
  return (
    <div
      className={`border-t border-slate-200/80 dark:border-white/10 px-4 py-2.5 flex flex-wrap items-center justify-between gap-2 text-xs text-slate-500 dark:text-slate-400 ${className}`}
    >
      <span>
        Page <strong className="text-slate-800 dark:text-slate-200">{page}</strong> of{' '}
        <strong className="text-slate-800 dark:text-slate-200">{safeTotalPages}</strong>
        {totalItems !== undefined && (
          <span className="ml-1.5 font-mono text-[11px] text-slate-400">
            ({totalItems.toLocaleString()} {itemLabel}
            {isUpdating ? ' · updating...' : ''})
          </span>
        )}
      </span>
      <div className="flex items-center gap-1.5">
        <AppButton
          size="sm"
          variant="secondary"
          disabled={page <= 1}
          onClick={() => onPageChange(Math.max(1, page - 1))}
          leftIcon={<IconChevronLeft className="h-3.5 w-3.5" />}
        >
          Prev
        </AppButton>
        <AppButton
          size="sm"
          variant="secondary"
          disabled={page >= safeTotalPages}
          onClick={() => onPageChange(Math.min(safeTotalPages, page + 1))}
          rightIcon={<IconChevronRight className="h-3.5 w-3.5" />}
        >
          Next
        </AppButton>
      </div>
    </div>
  );
};
