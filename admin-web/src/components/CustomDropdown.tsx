import React, { useState, useRef, useEffect, useMemo } from 'react';
import { IconChevronDown, IconChevronUp, IconCheckCircle, IconSearchMinimal } from './MinimalistIcons';

export interface SelectOption {
  value: string;
  label: string;
  icon?: React.ReactNode;
  hint?: string;
  disabled?: boolean;
}

export interface SelectGroup {
  name: string;
  items: SelectOption[];
}

export interface CustomSelectProps {
  value: string;
  onChange: (value: string) => void;
  options?: SelectOption[];
  groups?: SelectGroup[];
  placeholder?: string;
  searchable?: boolean;
  placement?: 'auto' | 'top' | 'bottom';
  size?: 'sm' | 'md';
  className?: string;
  buttonClassName?: string;
  menuClassName?: string;
  disabled?: boolean;
  customAction?: {
    label: string;
    onClick: () => void;
  };
}

export const CustomSelect: React.FC<CustomSelectProps> = ({
  value,
  onChange,
  options = [],
  groups = [],
  placeholder = 'Select option...',
  searchable,
  placement = 'auto',
  size = 'sm',
  className = '',
  buttonClassName = '',
  menuClassName = '',
  disabled = false,
  customAction,
}) => {
  const [isOpen, setIsOpen] = useState(false);
  const [searchQuery, setSearchQuery] = useState('');
  const [resolvedDirection, setResolvedDirection] = useState<'top' | 'bottom'>('bottom');
  const containerRef = useRef<HTMLDivElement | null>(null);
  const triggerRef = useRef<HTMLButtonElement | null>(null);
  const searchInputRef = useRef<HTMLInputElement | null>(null);

  // Flatten options for easy label lookup
  const allOptions = useMemo(() => {
    const list: SelectOption[] = [...options];
    for (const g of groups) {
      list.push(...g.items);
    }
    return list;
  }, [options, groups]);

  const selectedOption = allOptions.find((o) => o.value === value);

  // Determine if searchable should be enabled (auto-enable for > 12 options)
  const isSearchable = searchable ?? allOptions.length > 12;

  // Filter options based on search query
  const filteredOptions = useMemo(() => {
    if (!searchQuery.trim()) return options;
    const q = searchQuery.toLowerCase();
    return options.filter(
      (o) => o.label.toLowerCase().includes(q) || o.value.toLowerCase().includes(q)
    );
  }, [options, searchQuery]);

  const filteredGroups = useMemo(() => {
    if (!searchQuery.trim()) return groups;
    const q = searchQuery.toLowerCase();
    return groups
      .map((g) => ({
        ...g,
        items: g.items.filter(
          (o) => o.label.toLowerCase().includes(q) || o.value.toLowerCase().includes(q)
        ),
      }))
      .filter((g) => g.items.length > 0);
  }, [groups, searchQuery]);

  // Viewport calculation for smart open above/below placement
  const calculateDirection = () => {
    if (placement !== 'auto') {
      setResolvedDirection(placement);
      return;
    }
    if (!triggerRef.current) return;
    const rect = triggerRef.current.getBoundingClientRect();
    const spaceBelow = window.innerHeight - rect.bottom;
    const spaceAbove = rect.top;

    if (spaceBelow < 260 && spaceAbove > 260) {
      setResolvedDirection('top');
    } else {
      setResolvedDirection('bottom');
    }
  };

  const handleToggle = () => {
    if (disabled) return;
    if (!isOpen) {
      calculateDirection();
      setSearchQuery('');
      setIsOpen(true);
      setTimeout(() => {
        if (searchInputRef.current) {
          searchInputRef.current.focus();
        }
      }, 50);
    } else {
      setIsOpen(false);
    }
  };

  // Close on outside click
  useEffect(() => {
    const handleClickOutside = (e: MouseEvent) => {
      if (containerRef.current && !containerRef.current.contains(e.target as Node)) {
        setIsOpen(false);
      }
    };
    const handleKeyDown = (e: KeyboardEvent) => {
      if (e.key === 'Escape') {
        setIsOpen(false);
      }
    };

    if (isOpen) {
      document.addEventListener('mousedown', handleClickOutside);
      document.addEventListener('keydown', handleKeyDown);
    }
    return () => {
      document.removeEventListener('mousedown', handleClickOutside);
      document.removeEventListener('keydown', handleKeyDown);
    };
  }, [isOpen]);

  const handleSelect = (val: string) => {
    onChange(val);
    setIsOpen(false);
  };

  const sizeClasses =
    size === 'sm'
      ? 'px-2.5 py-1.5 text-xs min-h-[30px]'
      : 'px-3 py-2 text-xs sm:text-sm min-h-[36px]';

  return (
    <div ref={containerRef} className={`relative inline-block text-left ${className}`}>
      {/* Trigger Button */}
      <button
        ref={triggerRef}
        type="button"
        onClick={handleToggle}
        disabled={disabled}
        className={`w-full inline-flex items-center justify-between gap-2 rounded-lg border border-slate-200 dark:border-white/10 bg-slate-50 dark:bg-white/[0.03] text-slate-800 dark:text-slate-200 hover:border-orange-500/50 hover:bg-slate-100 dark:hover:bg-white/[0.05] transition-colors focus:outline-none focus:ring-1 focus:ring-orange-500/30 disabled:opacity-50 disabled:cursor-not-allowed ${sizeClasses} ${buttonClassName}`}
      >
        <span className="truncate flex items-center gap-1.5 font-medium">
          {selectedOption?.icon && <span className="shrink-0">{selectedOption.icon}</span>}
          {selectedOption?.label || placeholder}
        </span>
        <span className="shrink-0 text-slate-400 dark:text-slate-500">
          {isOpen && resolvedDirection === 'top' ? (
            <IconChevronUp className="h-3.5 w-3.5" />
          ) : (
            <IconChevronDown className="h-3.5 w-3.5" />
          )}
        </span>
      </button>

      {/* Dropdown Menu Panel (Smart Positioned Above or Below) */}
      {isOpen && (
        <div
          className={`absolute left-0 z-50 w-full min-w-[200px] max-w-sm rounded-xl border border-slate-200 dark:border-white/10 bg-white dark:bg-[#141b29] shadow-xl backdrop-blur-md overflow-hidden animate-in fade-in-0 zoom-in-95 duration-100 ${
            resolvedDirection === 'top' ? 'bottom-full mb-1.5' : 'top-full mt-1.5'
          } ${menuClassName}`}
        >
          {/* Quick Search Header if Searchable */}
          {isSearchable && (
            <div className="p-2 border-b border-slate-100 dark:border-white/5 bg-slate-50/50 dark:bg-white/[0.02]">
              <div className="relative flex items-center">
                <IconSearchMinimal className="absolute left-2.5 h-3.5 w-3.5 text-slate-400" />
                <input
                  ref={searchInputRef}
                  value={searchQuery}
                  onChange={(e) => setSearchQuery(e.target.value)}
                  placeholder="Filter options..."
                  className="w-full rounded-md border border-slate-200 dark:border-white/10 bg-white dark:bg-[#1c2436] pl-8 pr-2.5 py-1 text-xs outline-none focus:border-orange-500 text-slate-800 dark:text-slate-200 placeholder:text-slate-400"
                />
              </div>
            </div>
          )}

          {/* Options Scroll Container */}
          <div className="max-h-60 overflow-y-auto p-1 text-xs divide-y divide-slate-100/50 dark:divide-white/[0.02]">
            {/* Flat Options */}
            {filteredOptions.length > 0 && (
              <div className="space-y-0.5">
                {filteredOptions.map((opt) => {
                  const isSelected = opt.value === value;
                  return (
                    <button
                      key={opt.value}
                      type="button"
                      disabled={opt.disabled}
                      onClick={() => handleSelect(opt.value)}
                      className={`w-full flex items-center justify-between gap-2 px-2.5 py-1.5 rounded-lg text-left transition ${
                        isSelected
                          ? 'bg-orange-500/10 text-orange-600 dark:text-orange-400 font-semibold'
                          : 'text-slate-700 dark:text-slate-200 hover:bg-slate-100 dark:hover:bg-white/5'
                      } ${opt.disabled ? 'opacity-40 cursor-not-allowed' : 'cursor-pointer'}`}
                    >
                      <span className="truncate flex items-center gap-1.5">
                        {opt.icon && <span className="shrink-0">{opt.icon}</span>}
                        {opt.label}
                      </span>
                      {isSelected && (
                        <IconCheckCircle className="h-3.5 w-3.5 text-orange-600 dark:text-orange-400 shrink-0" />
                      )}
                    </button>
                  );
                })}
              </div>
            )}

            {/* Grouped Options */}
            {filteredGroups.map((group) => (
              <div key={group.name} className="pt-1.5 first:pt-0">
                <div className="px-2.5 py-1 text-[10px] font-bold uppercase tracking-wider text-slate-400 dark:text-slate-500 bg-slate-50/50 dark:bg-white/[0.02] rounded">
                  {group.name}
                </div>
                <div className="mt-0.5 space-y-0.5">
                  {group.items.map((opt) => {
                    const isSelected = opt.value === value;
                    return (
                      <button
                        key={opt.value}
                        type="button"
                        disabled={opt.disabled}
                        onClick={() => handleSelect(opt.value)}
                        className={`w-full flex items-center justify-between gap-2 px-2.5 py-1.5 rounded-lg text-left transition ${
                          isSelected
                            ? 'bg-orange-500/10 text-orange-600 dark:text-orange-400 font-semibold'
                            : 'text-slate-700 dark:text-slate-200 hover:bg-slate-100 dark:hover:bg-white/5'
                        } ${opt.disabled ? 'opacity-40 cursor-not-allowed' : 'cursor-pointer'}`}
                      >
                        <span className="truncate flex items-center gap-1.5">
                          {opt.icon && <span className="shrink-0">{opt.icon}</span>}
                          {opt.label}
                        </span>
                        {isSelected && (
                          <IconCheckCircle className="h-3.5 w-3.5 text-orange-600 dark:text-orange-400 shrink-0" />
                        )}
                      </button>
                    );
                  })}
                </div>
              </div>
            ))}

            {/* Empty Search State */}
            {filteredOptions.length === 0 && filteredGroups.length === 0 && (
              <div className="py-4 text-center text-[11px] text-slate-400">
                No matching options found
              </div>
            )}
          </div>

          {/* Optional Custom Action Footer */}
          {customAction && (
            <div className="p-1 border-t border-slate-100 dark:border-white/5 bg-slate-50/70 dark:bg-white/[0.02]">
              <button
                type="button"
                onClick={() => {
                  setIsOpen(false);
                  customAction.onClick();
                }}
                className="w-full flex items-center justify-center gap-1.5 px-2.5 py-1.5 rounded-lg text-xs font-semibold text-orange-600 dark:text-orange-400 hover:bg-orange-500/10 transition"
              >
                {customAction.label}
              </button>
            </div>
          )}
        </div>
      )}
    </div>
  );
};
