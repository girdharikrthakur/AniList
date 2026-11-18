import React from 'react';
import { IconInboxEmpty } from './MinimalistIcons';

export interface EmptyStateProps {
  icon?: React.ComponentType<{ className?: string; size?: number }>;
  title: string;
  description?: string;
  action?: {
    label: string;
    onClick: () => void;
    icon?: React.ComponentType<{ className?: string; size?: number }>;
  };
  secondaryAction?: {
    label: string;
    onClick: () => void;
  };
  compact?: boolean;
  className?: string;
}

export const EmptyState: React.FC<EmptyStateProps> = ({
  icon: Icon = IconInboxEmpty,
  title,
  description,
  action,
  secondaryAction,
  compact = false,
  className = '',
}) => {
  if (compact) {
    return (
      <div
        className={`flex items-center justify-center gap-3 py-6 px-4 text-center rounded-xl border border-dashed border-slate-200 dark:border-white/10 bg-slate-50/50 dark:bg-white/[0.01] ${className}`}
      >
        <div className="h-8 w-8 rounded-lg bg-slate-100 dark:bg-white/[0.04] text-slate-400 flex items-center justify-center shrink-0">
          <Icon size={16} />
        </div>
        <div className="text-left">
          <div className="text-xs font-semibold text-slate-700 dark:text-slate-300">{title}</div>
          {description && (
            <div className="text-[11px] text-slate-500 dark:text-slate-400 mt-0.5">{description}</div>
          )}
        </div>
        {action && (
          <button
            type="button"
            onClick={action.onClick}
            className="ml-auto inline-flex items-center gap-1.5 rounded-lg border border-orange-500/30 bg-orange-500/10 hover:bg-orange-500/20 px-2.5 py-1 text-xs font-medium text-orange-600 dark:text-orange-400 transition"
          >
            {action.icon && <action.icon size={12} />}
            <span>{action.label}</span>
          </button>
        )}
      </div>
    );
  }

  return (
    <div
      className={`flex flex-col items-center justify-center py-14 px-4 text-center rounded-2xl border border-dashed border-slate-200 dark:border-white/10 bg-slate-50/40 dark:bg-white/[0.01] ${className}`}
    >
      <div className="h-14 w-14 rounded-2xl bg-gradient-to-br from-slate-100 to-slate-200 dark:from-white/[0.04] dark:to-white/[0.01] border border-slate-200/80 dark:border-white/[0.06] text-slate-400 dark:text-slate-500 flex items-center justify-center mb-3.5 shadow-xs">
        <Icon size={24} className="stroke-[1.5]" />
      </div>

      <h3 className="text-sm font-semibold text-slate-800 dark:text-slate-200 tracking-tight">
        {title}
      </h3>

      {description && (
        <p className="mt-1 text-xs text-slate-500 dark:text-slate-400 max-w-md leading-relaxed">
          {description}
        </p>
      )}

      {(action || secondaryAction) && (
        <div className="mt-4 flex flex-wrap items-center justify-center gap-2">
          {secondaryAction && (
            <button
              type="button"
              onClick={secondaryAction.onClick}
              className="inline-flex items-center justify-center rounded-xl border border-slate-200 dark:border-white/10 bg-white dark:bg-[#141b29] px-3 py-1.5 text-xs font-medium text-slate-600 dark:text-slate-300 hover:bg-slate-50 dark:hover:bg-white/5 transition"
            >
              {secondaryAction.label}
            </button>
          )}

          {action && (
            <button
              type="button"
              onClick={action.onClick}
              className="inline-flex items-center justify-center gap-1.5 rounded-xl bg-orange-600 hover:bg-orange-500 text-white px-3.5 py-1.5 text-xs font-semibold shadow-xs shadow-orange-600/30 transition"
            >
              {action.icon && <action.icon size={13} />}
              <span>{action.label}</span>
            </button>
          )}
        </div>
      )}
    </div>
  );
};
