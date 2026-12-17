import React, { useMemo, useState } from 'react';
import {
  GOBLIN_TAB_ICON_CATALOG,
  getGoblinTabIconMeta,
  type GoblinIconCategory,
} from './GoblinIcons';
import { IconCheck, IconSearchMinimal } from '../MinimalistIcons';

export interface GoblinIconPickerProps {
  value: string;
  onChange: (iconKey: string) => void;
}

const CATEGORY_TABS: Array<{ key: 'all' | GoblinIconCategory; label: string }> = [
  { key: 'all', label: 'All' },
  { key: 'kin', label: 'Goblin Kin' },
  { key: 'weapon', label: 'Weapons' },
  { key: 'relic', label: 'Hoard & Relics' },
];

export const GoblinIconPicker: React.FC<GoblinIconPickerProps> = ({ value, onChange }) => {
  const [categoryFilter, setCategoryFilter] = useState<'all' | GoblinIconCategory>('all');
  const [search, setSearch] = useState('');

  const selectedMeta = useMemo(() => getGoblinTabIconMeta(value), [value]);

  const filteredIcons = useMemo(() => {
    const q = search.trim().toLowerCase();
    return GOBLIN_TAB_ICON_CATALOG.filter((item) => {
      if (categoryFilter !== 'all' && item.category !== categoryFilter) {
        return false;
      }
      if (!q) return true;
      return (
        item.label.toLowerCase().includes(q) ||
        item.key.toLowerCase().includes(q) ||
        item.description.toLowerCase().includes(q)
      );
    });
  }, [categoryFilter, search]);

  return (
    <div className="space-y-2.5">
      {/* Live Selected Preview */}
      <div className="flex items-center justify-between gap-2 rounded-xl border border-slate-200 dark:border-white/10 bg-slate-50/90 dark:bg-[#0b101b] px-3 py-2">
        <div className="flex items-center gap-2.5 min-w-0">
          <span className="inline-flex h-8 w-8 shrink-0 items-center justify-center rounded-lg bg-orange-500/15 text-orange-600 dark:text-orange-400 border border-orange-500/30">
            {selectedMeta.render({ className: 'w-4 h-4', size: 18 })}
          </span>
          <div className="min-w-0">
            <div className="text-xs font-bold text-slate-900 dark:text-slate-100 truncate">
              {selectedMeta.label}
            </div>
            <div className="text-[11px] text-slate-500 dark:text-slate-400 truncate">
              {selectedMeta.description}
            </div>
          </div>
        </div>
        <span className="text-[10px] font-mono text-slate-400 shrink-0">
          {GOBLIN_TAB_ICON_CATALOG.length} icons
        </span>
      </div>

      {/* Category Filter Pills + Search */}
      <div className="flex flex-wrap items-center gap-1.5">
        {CATEGORY_TABS.map((cat) => {
          const active = categoryFilter === cat.key;
          return (
            <button
              key={cat.key}
              type="button"
              onClick={() => setCategoryFilter(cat.key)}
              className={`px-2.5 py-1 rounded-lg text-[11px] font-semibold transition-colors cursor-pointer ${
                active
                  ? 'bg-orange-600 text-white'
                  : 'bg-slate-100 dark:bg-white/[0.06] text-slate-600 dark:text-slate-300 hover:bg-slate-200 dark:hover:bg-white/10'
              }`}
            >
              {cat.label}
            </button>
          );
        })}
        <div className="relative flex-1 min-w-[140px]">
          <IconSearchMinimal className="w-3.5 h-3.5 text-slate-400 absolute left-2.5 top-2" />
          <input
            aria-label="Filter goblin tab icons"
            value={search}
            onChange={(e) => setSearch(e.target.value)}
            placeholder="Filter icons (e.g. king, bow)..."
            className="w-full pl-8 pr-2.5 py-1 rounded-lg border border-slate-200 dark:border-white/10 bg-slate-50 dark:bg-[#0b101b] text-xs text-slate-900 dark:text-slate-100"
          />
        </div>
      </div>

      {/* Visual Icon Tile Grid */}
      <div
        role="listbox"
        aria-label="Goblin tab icons"
        className="grid grid-cols-4 sm:grid-cols-6 gap-2 max-h-56 overflow-y-auto p-1.5 rounded-xl border border-slate-200 dark:border-white/10 bg-slate-50/70 dark:bg-[#0b101b]/75"
      >
        {filteredIcons.map((item) => {
          const isSelected = item.key === value;
          return (
            <button
              key={item.key}
              type="button"
              role="option"
              aria-selected={isSelected}
              title={item.description}
              onClick={() => onChange(item.key)}
              className={`relative flex flex-col items-center justify-center gap-1 rounded-xl border p-2 transition-all cursor-pointer ${
                isSelected
                  ? 'border-orange-500 bg-orange-500/15 text-orange-600 dark:text-orange-300 ring-2 ring-orange-500/35'
                  : 'border-slate-200/80 dark:border-white/10 bg-white dark:bg-[#141b29] text-slate-700 dark:text-slate-200 hover:border-orange-400/60 hover:bg-orange-500/5'
              }`}
            >
              {isSelected && (
                <span className="absolute right-1 top-1 inline-flex h-3.5 w-3.5 items-center justify-center rounded-full bg-orange-500 text-white">
                  <IconCheck className="w-2.5 h-2.5" size={10} />
                </span>
              )}
              <span className="inline-flex h-6 w-6 items-center justify-center">
                {item.render({ className: 'w-5 h-5', size: 22 })}
              </span>
              <span className="text-[10px] font-semibold leading-tight truncate max-w-full">
                {item.label}
              </span>
            </button>
          );
        })}

        {filteredIcons.length === 0 && (
          <div className="col-span-full py-6 text-center text-xs text-slate-400">
            No Goblin icons match &ldquo;{search}&rdquo;.
          </div>
        )}
      </div>
    </div>
  );
};
