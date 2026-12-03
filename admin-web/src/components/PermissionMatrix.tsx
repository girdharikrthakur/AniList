import React from 'react';
import { IconCheck, IconRotateCcw } from './MinimalistIcons';
import type { AdminPermissionMeta } from '../types/admin';

interface PermissionMatrixProps {
  catalog: AdminPermissionMeta[];
  selected: string[];
  roleDefaults?: string[];
  disabled?: boolean;
  onChange: (next: string[]) => void;
  onResetToDefaults?: () => void;
}

/** Interactive permission checkbox grid with optional reset to role defaults. */
export const PermissionMatrix: React.FC<PermissionMatrixProps> = ({
  catalog,
  selected,
  roleDefaults = [],
  disabled = false,
  onChange,
  onResetToDefaults,
}) => {
  const selectedSet = new Set(selected);
  const defaultSet = new Set(roleDefaults);

  const toggle = (key: string) => {
    if (disabled) return;
    const next = new Set(selectedSet);
    if (next.has(key)) next.delete(key);
    else next.add(key);
    onChange(catalog.map((p) => p.key).filter((k) => next.has(k)));
  };

  return (
    <div className="space-y-2.5">
      <div className="flex items-center justify-between text-[11px]">
        <span className="font-semibold uppercase tracking-wider text-slate-500 dark:text-slate-400">
          Granular Permissions ({selected.length}/{catalog.length})
        </span>
        {onResetToDefaults && !disabled && (
          <button
            type="button"
            onClick={onResetToDefaults}
            className="inline-flex items-center gap-1 rounded-md border border-slate-200 dark:border-white/10 px-2 py-0.5 text-[11px] font-medium text-orange-500 hover:bg-orange-500/10 transition"
          >
            <IconRotateCcw className="h-3 w-3" /> Reset to role defaults
          </button>
        )}
      </div>

      <div className="grid grid-cols-1 sm:grid-cols-2 gap-2 max-h-64 overflow-y-auto pr-1">
        {catalog.map((perm) => {
          const checked = selectedSet.has(perm.key);
          const isDefault = defaultSet.has(perm.key);
          return (
            <button
              key={perm.key}
              type="button"
              disabled={disabled}
              onClick={() => toggle(perm.key)}
              className={`text-left rounded-xl border p-2.5 transition flex items-start gap-2.5 ${
                checked
                  ? 'border-orange-500/50 bg-orange-500/[0.08]'
                  : 'border-slate-200 dark:border-white/10 bg-slate-50/50 dark:bg-white/[0.02] hover:border-slate-300 dark:hover:border-white/20'
              } ${disabled ? 'opacity-60 cursor-not-allowed' : 'cursor-pointer'}`}
            >
              <span
                className={`mt-0.5 flex h-4 w-4 shrink-0 items-center justify-center rounded border ${
                  checked
                    ? 'border-orange-600 bg-orange-600 text-white'
                    : 'border-slate-300 dark:border-white/20 bg-white dark:bg-[#0d111a]'
                }`}
              >
                {checked && <IconCheck className="h-3 w-3 stroke-[3]" />}
              </span>
              <span className="min-w-0 flex-1">
                <span className="flex items-center gap-1.5 text-xs font-semibold text-slate-800 dark:text-slate-100">
                  <span className="truncate">{perm.label}</span>
                  {isDefault && (
                    <span className="rounded bg-slate-200/80 dark:bg-white/10 px-1 py-0.2 text-[9px] font-mono text-slate-500 dark:text-slate-300">
                      default
                    </span>
                  )}
                </span>
                <span className="mt-0.5 block text-[11px] leading-snug text-slate-500 dark:text-slate-400">
                  {perm.description}
                </span>
              </span>
            </button>
          );
        })}
      </div>
    </div>
  );
};
