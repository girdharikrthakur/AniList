import React from 'react';
import { IconServerAlert, IconRefresh } from './MinimalistIcons';

export interface ErrorStateCardProps {
  title?: string;
  message?: string;
  statusCode?: number | string;
  onRetry?: () => void;
  retryLabel?: string;
  secondaryAction?: {
    label: string;
    onClick: () => void;
  };
  compact?: boolean;
  className?: string;
}

export const ErrorStateCard: React.FC<ErrorStateCardProps> = ({
  title = 'Failed to Load Data',
  message = 'The AniTrack backend service could not be reached or returned an internal exception.',
  statusCode,
  onRetry,
  retryLabel = 'Retry Request',
  secondaryAction,
  compact = false,
  className = '',
}) => {
  if (compact) {
    return (
      <div
        className={`flex items-center justify-between gap-3 p-3 rounded-xl border border-rose-500/30 bg-rose-500/[0.04] dark:bg-rose-950/20 text-xs ${className}`}
      >
        <div className="flex items-center gap-2.5 min-w-0">
          <div className="h-7 w-7 rounded-lg bg-rose-500/10 text-rose-500 dark:text-rose-400 flex items-center justify-center shrink-0">
            <IconServerAlert size={14} />
          </div>
          <div className="truncate">
            <span className="font-semibold text-rose-700 dark:text-rose-300">{title}</span>
            <span className="text-slate-500 dark:text-slate-400 ml-1.5 truncate">
              {message}
            </span>
          </div>
        </div>

        {onRetry && (
          <button
            type="button"
            onClick={onRetry}
            className="inline-flex items-center gap-1.5 shrink-0 rounded-lg border border-rose-500/30 bg-white dark:bg-[#141b29] hover:bg-rose-50 dark:hover:bg-rose-950/40 px-2.5 py-1 text-xs font-medium text-rose-600 dark:text-rose-300 transition"
          >
            <IconRefresh size={12} />
            <span>{retryLabel}</span>
          </button>
        )}
      </div>
    );
  }

  return (
    <div
      className={`flex flex-col items-center justify-center py-12 px-4 text-center rounded-2xl border border-rose-500/20 bg-rose-500/[0.02] dark:bg-rose-950/15 ${className}`}
    >
      <div className="relative mb-3.5">
        <div className="h-14 w-14 rounded-2xl bg-rose-500/10 border border-rose-500/30 text-rose-600 dark:text-rose-400 flex items-center justify-center shadow-xs">
          <IconServerAlert size={26} className="stroke-[1.6]" />
        </div>
        {statusCode && (
          <span className="absolute -bottom-1 -right-1 font-mono text-[9px] font-bold px-1.5 py-0.5 rounded-md bg-rose-600 text-white shadow-xs">
            {statusCode}
          </span>
        )}
      </div>

      <h3 className="text-sm font-bold text-slate-800 dark:text-slate-200 tracking-tight">
        {title}
      </h3>

      <p className="mt-1 text-xs text-slate-500 dark:text-slate-400 max-w-md leading-relaxed">
        {message}
      </p>

      {(onRetry || secondaryAction) && (
        <div className="mt-4 flex flex-wrap items-center justify-center gap-2">
          {secondaryAction && (
            <button
              type="button"
              onClick={secondaryAction.onClick}
              className="inline-flex items-center justify-center rounded-xl border border-slate-200 dark:border-white/10 bg-white dark:bg-[#141b29] px-3.5 py-1.5 text-xs font-medium text-slate-600 dark:text-slate-300 hover:bg-slate-50 dark:hover:bg-white/5 transition"
            >
              {secondaryAction.label}
            </button>
          )}

          {onRetry && (
            <button
              type="button"
              onClick={onRetry}
              className="inline-flex items-center justify-center gap-1.5 rounded-xl bg-orange-600 hover:bg-orange-500 text-white px-3.5 py-1.5 text-xs font-semibold shadow-xs shadow-orange-600/30 transition"
            >
              <IconRefresh size={13} />
              <span>{retryLabel}</span>
            </button>
          )}
        </div>
      )}
    </div>
  );
};
