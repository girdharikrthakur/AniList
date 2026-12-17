import React, { useState, useRef, useEffect, useMemo, useCallback } from 'react';
import { createPortal } from 'react-dom';
import { IconChevronDown, IconCheckCircle, IconSearchMinimal } from './MinimalistIcons';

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
  align?: 'left' | 'right';
  size?: 'sm' | 'md' | 'lg';
  className?: string;
  buttonClassName?: string;
  menuClassName?: string;
  disabled?: boolean;
  ariaLabel?: string;
  customAction?: {
    label: string;
    onClick: () => void;
  };
}

interface MenuCoords {
  left: number;
  top: number;
  bottom: number;
  minWidth: number;
  maxWidth: number;
  maxHeight: number;
  direction: 'top' | 'bottom';
}

export const CustomSelect: React.FC<CustomSelectProps> = ({
  value,
  onChange,
  options = [],
  groups = [],
  placeholder = 'Select option...',
  searchable,
  placement = 'auto',
  align = 'left',
  size = 'sm',
  className = '',
  buttonClassName = '',
  menuClassName = '',
  disabled = false,
  ariaLabel,
  customAction,
}) => {
  const [isOpen, setIsOpen] = useState(false);
  const [searchQuery, setSearchQuery] = useState('');
  const [highlightedIndex, setHighlightedIndex] = useState<number>(-1);
  const [menuCoords, setMenuCoords] = useState<MenuCoords | null>(null);

  const containerRef = useRef<HTMLDivElement | null>(null);
  const triggerRef = useRef<HTMLButtonElement | null>(null);
  const menuRef = useRef<HTMLDivElement | null>(null);
  const searchInputRef = useRef<HTMLInputElement | null>(null);

  const allOptions = useMemo(() => {
    const list: SelectOption[] = [...options];
    for (const g of groups) {
      list.push(...g.items);
    }
    return list;
  }, [options, groups]);

  const selectedOption = allOptions.find((o) => o.value === value);
  const isSearchable = searchable ?? allOptions.length > 10;

  const filteredOptions = useMemo(() => {
    if (!searchQuery.trim()) return options;
    const q = searchQuery.toLowerCase();
    return options.filter(
      (o) =>
        o.label.toLowerCase().includes(q) ||
        o.value.toLowerCase().includes(q) ||
        (o.hint && o.hint.toLowerCase().includes(q))
    );
  }, [options, searchQuery]);

  const filteredGroups = useMemo(() => {
    if (!searchQuery.trim()) return groups;
    const q = searchQuery.toLowerCase();
    return groups
      .map((g) => ({
        ...g,
        items: g.items.filter(
          (o) =>
            o.label.toLowerCase().includes(q) ||
            o.value.toLowerCase().includes(q) ||
            (o.hint && o.hint.toLowerCase().includes(q))
        ),
      }))
      .filter((g) => g.items.length > 0);
  }, [groups, searchQuery]);

  const flatVisibleOptions = useMemo(() => {
    const list: SelectOption[] = [...filteredOptions];
    for (const g of filteredGroups) {
      list.push(...g.items);
    }
    return list;
  }, [filteredOptions, filteredGroups]);

  const computeMenuCoords = useCallback((): MenuCoords | null => {
    const el = triggerRef.current;
    if (!el) return null;
    const rect = el.getBoundingClientRect();
    const vw = window.innerWidth;
    const vh = window.innerHeight;
    const margin = 12;

    const spaceBelow = Math.max(0, vh - rect.bottom - margin);
    const spaceAbove = Math.max(0, rect.top - margin);

    let direction: 'top' | 'bottom' = 'bottom';
    if (placement === 'top' || placement === 'bottom') {
      direction = placement;
    } else if (spaceBelow < 220 && spaceAbove > spaceBelow) {
      direction = 'top';
    }

    const availableVertical = direction === 'top' ? spaceAbove : spaceBelow;
    const maxHeight = Math.max(140, Math.min(280, availableVertical - 8));

    const minWidth = Math.min(Math.max(rect.width, 200), vw - margin * 2);
    const maxWidth = Math.min(Math.max(rect.width, 360), vw - margin * 2);

    let left = align === 'right' ? rect.right - minWidth : rect.left;
    left = Math.max(margin, Math.min(left, vw - minWidth - margin));

    return {
      left,
      top: rect.bottom + 6,
      bottom: vh - rect.top + 6,
      minWidth,
      maxWidth,
      maxHeight,
      direction,
    };
  }, [align, placement]);

  const handleToggle = () => {
    if (disabled) return;
    if (!isOpen) {
      const coords = computeMenuCoords();
      setMenuCoords(coords);
      setSearchQuery('');
      const currentIdx = allOptions.findIndex((o) => o.value === value && !o.disabled);
      setHighlightedIndex(currentIdx);
      setIsOpen(true);
      setTimeout(() => {
        searchInputRef.current?.focus();
      }, 30);
    } else {
      setIsOpen(false);
    }
  };

  useEffect(() => {
    if (!isOpen) return;

    const updatePosition = () => {
      const next = computeMenuCoords();
      if (next) setMenuCoords(next);
    };

    const handleClickOutside = (e: MouseEvent) => {
      const target = e.target as Node;
      const insideTrigger = containerRef.current?.contains(target);
      const insideMenu = menuRef.current?.contains(target);
      if (!insideTrigger && !insideMenu) {
        setIsOpen(false);
      }
    };

    const handleKeyDown = (e: KeyboardEvent) => {
      if (e.key === 'Escape') {
        e.preventDefault();
        setIsOpen(false);
        triggerRef.current?.focus();
        return;
      }
      if (flatVisibleOptions.length === 0) return;

      if (e.key === 'ArrowDown') {
        e.preventDefault();
        setHighlightedIndex((prev) => {
          let next = prev + 1;
          while (next < flatVisibleOptions.length && flatVisibleOptions[next]?.disabled) {
            next += 1;
          }
          if (next >= flatVisibleOptions.length) {
            const firstEnabled = flatVisibleOptions.findIndex((o) => !o.disabled);
            return firstEnabled;
          }
          return next;
        });
      } else if (e.key === 'ArrowUp') {
        e.preventDefault();
        setHighlightedIndex((prev) => {
          let next = prev <= 0 ? flatVisibleOptions.length - 1 : prev - 1;
          while (next >= 0 && flatVisibleOptions[next]?.disabled) {
            next -= 1;
          }
          return next < 0 ? flatVisibleOptions.findIndex((o) => !o.disabled) : next;
        });
      } else if (e.key === 'Enter' && highlightedIndex >= 0) {
        const candidate = flatVisibleOptions[highlightedIndex];
        if (candidate && !candidate.disabled) {
          e.preventDefault();
          onChange(candidate.value);
          setIsOpen(false);
          triggerRef.current?.focus();
        }
      }
    };

    document.addEventListener('mousedown', handleClickOutside);
    document.addEventListener('keydown', handleKeyDown);
    window.addEventListener('scroll', updatePosition, true);
    window.addEventListener('resize', updatePosition);
    return () => {
      document.removeEventListener('mousedown', handleClickOutside);
      document.removeEventListener('keydown', handleKeyDown);
      window.removeEventListener('scroll', updatePosition, true);
      window.removeEventListener('resize', updatePosition);
    };
  }, [isOpen, computeMenuCoords, flatVisibleOptions, highlightedIndex, onChange]);

  const handleSelect = (val: string) => {
    onChange(val);
    setIsOpen(false);
  };

  const sizeClasses =
    size === 'sm'
      ? 'px-2.5 text-xs app-control-sm'
      : size === 'lg'
        ? 'px-3.5 text-sm app-control-lg'
        : 'px-3 text-xs sm:text-[13px] app-control-md';

  const renderOptionButton = (opt: SelectOption, flatIdx: number) => {
    const isSelected = opt.value === value;
    const isHighlighted = flatIdx === highlightedIndex;
    return (
      <button
        key={opt.value}
        type="button"
        role="option"
        aria-selected={isSelected}
        disabled={opt.disabled}
        onMouseEnter={() => setHighlightedIndex(flatIdx)}
        onClick={() => handleSelect(opt.value)}
        className={`w-full flex items-center justify-between gap-2.5 px-2.5 py-1.5 rounded-lg text-left transition-colors ${
          isSelected
            ? 'bg-orange-500/12 text-orange-600 dark:text-orange-400 font-semibold'
            : isHighlighted
              ? 'bg-slate-100 dark:bg-white/8 text-slate-900 dark:text-white'
              : 'text-slate-700 dark:text-slate-200 hover:bg-slate-100 dark:hover:bg-white/5'
        } ${opt.disabled ? 'opacity-40 cursor-not-allowed' : 'cursor-pointer'}`}
      >
        <span className="min-w-0 flex-1 flex items-center gap-2">
          {opt.icon && <span className="shrink-0">{opt.icon}</span>}
          <span className="min-w-0 flex-1">
            <span className="block truncate">{opt.label}</span>
            {opt.hint && (
              <span className="block truncate text-[10px] font-normal text-slate-400 dark:text-slate-500">
                {opt.hint}
              </span>
            )}
          </span>
        </span>
        {isSelected && (
          <IconCheckCircle className="h-3.5 w-3.5 text-orange-600 dark:text-orange-400 shrink-0" />
        )}
      </button>
    );
  };

  let flatCursor = 0;

  const portalMenu =
    isOpen && menuCoords
      ? createPortal(
          <div
            ref={menuRef}
            role="listbox"
            style={{
              position: 'fixed',
              left: `${menuCoords.left}px`,
              ...(menuCoords.direction === 'top'
                ? { bottom: `${menuCoords.bottom}px` }
                : { top: `${menuCoords.top}px` }),
              minWidth: `${menuCoords.minWidth}px`,
              maxWidth: `${menuCoords.maxWidth}px`,
              zIndex: 9999,
            }}
            className={`glass-surface-overlay rounded-xl border border-slate-200/90 dark:border-white/12 overflow-hidden ${menuClassName}`}
          >
            {isSearchable && (
              <div className="p-2 border-b border-slate-100 dark:border-white/8 bg-slate-50/70 dark:bg-white/[0.02]">
                <div className="relative flex items-center">
                  <IconSearchMinimal className="absolute left-2.5 h-3.5 w-3.5 text-slate-400" />
                  <input
                    ref={searchInputRef}
                    aria-label="Filter dropdown options"
                    value={searchQuery}
                    onChange={(e) => {
                      setSearchQuery(e.target.value);
                      setHighlightedIndex(0);
                    }}
                    placeholder="Filter options..."
                    className="w-full rounded-lg border border-slate-200 dark:border-white/10 bg-white dark:bg-[#1c2436] pl-8 pr-2.5 py-1.5 text-xs outline-none focus:border-orange-500 text-slate-800 dark:text-slate-200 placeholder:text-slate-400"
                  />
                </div>
              </div>
            )}

            <div
              style={{ maxHeight: `${menuCoords.maxHeight}px` }}
              className="overflow-y-auto p-1.5 text-xs space-y-1"
            >
              {filteredOptions.length > 0 && (
                <div className="space-y-0.5">
                  {filteredOptions.map((opt) => {
                    const idx = flatCursor++;
                    return renderOptionButton(opt, idx);
                  })}
                </div>
              )}

              {filteredGroups.map((group) => (
                <div key={group.name} className="pt-1 first:pt-0">
                  <div className="px-2.5 py-1 text-[10px] font-bold uppercase tracking-wider text-slate-400 dark:text-slate-500 bg-slate-50/70 dark:bg-white/[0.03] rounded-md">
                    {group.name}
                  </div>
                  <div className="mt-0.5 space-y-0.5">
                    {group.items.map((opt) => {
                      const idx = flatCursor++;
                      return renderOptionButton(opt, idx);
                    })}
                  </div>
                </div>
              ))}

              {filteredOptions.length === 0 && filteredGroups.length === 0 && (
                <div className="py-5 text-center text-[11px] text-slate-400">
                  No matching options found
                </div>
              )}
            </div>

            {customAction && (
              <div className="p-1.5 border-t border-slate-100 dark:border-white/8 bg-slate-50/70 dark:bg-white/[0.02]">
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
          </div>,
          document.body
        )
      : null;

  return (
    <div ref={containerRef} className={`relative inline-block text-left ${className}`}>
      <button
        ref={triggerRef}
        type="button"
        role="combobox"
        aria-label={ariaLabel || selectedOption?.label || placeholder || 'Select option'}
        aria-expanded={isOpen}
        aria-haspopup="listbox"
        onClick={handleToggle}
        disabled={disabled}
        className={`w-full inline-flex items-center justify-between gap-2 rounded-lg border transition-all focus:outline-none disabled:opacity-50 disabled:cursor-not-allowed cursor-pointer ${
          isOpen
            ? 'border-orange-500/80 ring-2 ring-orange-500/20 bg-white dark:bg-[#192233] text-slate-900 dark:text-white shadow-sm'
            : 'border-slate-200 dark:border-white/10 bg-slate-50 dark:bg-white/[0.03] text-slate-800 dark:text-slate-200 hover:border-orange-500/50 hover:bg-slate-100/80 dark:hover:bg-white/[0.06]'
        } ${sizeClasses} ${buttonClassName}`}
      >
        <span className="truncate flex items-center gap-1.5 font-medium">
          {selectedOption?.icon && <span className="shrink-0">{selectedOption.icon}</span>}
          <span className={selectedOption ? '' : 'text-slate-400 dark:text-slate-500 font-normal'}>
            {selectedOption?.label || placeholder}
          </span>
        </span>
        <span
          className={`shrink-0 transition-transform duration-200 ${
            isOpen ? 'rotate-180 text-orange-500' : 'text-slate-400 dark:text-slate-500'
          }`}
        >
          <IconChevronDown className="h-3.5 w-3.5" />
        </span>
      </button>
      {portalMenu}
    </div>
  );
};
