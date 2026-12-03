import React from 'react';

export interface AppTabItem<T extends string = string> {
  id: T;
  label: string;
  icon?: React.ReactNode;
  badge?: string | number;
}

export interface AppTabsProps<T extends string = string> {
  items: readonly AppTabItem<T>[];
  value: T;
  onChange: (value: T) => void;
  size?: 'sm' | 'md';
  className?: string;
}

export function AppTabs<T extends string = string>({
  items,
  value,
  onChange,
  size = 'sm',
  className = '',
}: AppTabsProps<T>) {
  const heightCls = size === 'md' ? 'app-control-md' : 'app-control-sm';
  return (
    <div
      role="tablist"
      className={`inline-flex items-center gap-1 rounded-[10px] border border-slate-200/80 dark:border-white/10 bg-slate-100/70 dark:bg-white/[0.03] p-0.5 overflow-x-auto no-scrollbar ${heightCls} ${className}`}
    >
      {items.map((item) => {
        const active = item.id === value;
        return (
          <button
            key={item.id}
            type="button"
            role="tab"
            aria-selected={active}
            onClick={() => onChange(item.id)}
            className={`h-full inline-flex items-center justify-center gap-1.5 rounded-lg px-2.5 text-xs whitespace-nowrap transition-colors cursor-pointer ${
              active
                ? 'bg-orange-600 text-white font-semibold shadow-xs'
                : 'text-slate-600 dark:text-slate-300 hover:bg-slate-200/70 dark:hover:bg-white/[0.06] font-medium'
            }`}
          >
            {item.icon && <span className="inline-flex shrink-0 items-center">{item.icon}</span>}
            <span>{item.label}</span>
            {item.badge !== undefined && (
              <span
                className={`px-1.5 py-0.2 rounded-full text-[10px] font-mono ${
                  active
                    ? 'bg-white/20 text-white'
                    : 'bg-slate-200/80 dark:bg-white/10 text-slate-600 dark:text-slate-300'
                }`}
              >
                {item.badge}
              </span>
            )}
          </button>
        );
      })}
    </div>
  );
}
