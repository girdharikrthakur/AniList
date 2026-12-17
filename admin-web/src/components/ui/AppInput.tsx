import React from 'react';
import { IconSearchMinimal, IconX } from '../MinimalistIcons';

export type AppInputSize = 'sm' | 'md' | 'lg';

const INPUT_SIZE_CLASSES: Record<AppInputSize, string> = {
  sm: 'app-control-sm text-xs rounded-[10px]',
  md: 'app-control-md text-xs sm:text-[13px] rounded-[10px]',
  lg: 'app-control-lg text-sm rounded-xl',
};

export interface AppInputProps
  extends Omit<React.InputHTMLAttributes<HTMLInputElement>, 'size'> {
  controlSize?: AppInputSize;
  prefixIcon?: React.ReactNode;
  suffixAction?: React.ReactNode;
  containerClassName?: string;
}

export const AppInput = React.forwardRef<HTMLInputElement, AppInputProps>(
  (
    {
      controlSize = 'sm',
      prefixIcon,
      suffixAction,
      containerClassName = '',
      className = '',
      ...props
    },
    ref
  ) => {
    const sizeCls = INPUT_SIZE_CLASSES[controlSize];
    return (
      <div
        className={`relative flex items-center border border-slate-200/90 dark:border-white/10 bg-slate-50/90 dark:bg-white/[0.03] focus-within:border-orange-500 focus-within:ring-2 focus-within:ring-orange-500/15 transition-colors ${sizeCls} ${containerClassName}`}
      >
        {prefixIcon && (
          <span className="pl-2.5 pr-1.5 text-slate-400 inline-flex items-center shrink-0 pointer-events-none">
            {prefixIcon}
          </span>
        )}
        <input
          ref={ref}
          aria-label={
            !props.id && !props['aria-label'] && !props['aria-labelledby'] && props.placeholder
              ? props.placeholder
              : props['aria-label']
          }
          className={`w-full h-full bg-transparent outline-none text-slate-800 dark:text-slate-100 placeholder:text-slate-400 dark:placeholder:text-slate-500 ${
            prefixIcon ? 'pl-0.5' : 'pl-3'
          } ${suffixAction ? 'pr-1' : 'pr-3'} ${className}`}
          {...props}
        />
        {suffixAction && (
          <span className="pr-1.5 inline-flex items-center shrink-0">{suffixAction}</span>
        )}
      </div>
    );
  }
);
AppInput.displayName = 'AppInput';

export interface AppSearchFieldProps
  extends Omit<AppInputProps, 'prefixIcon' | 'suffixAction'> {
  onClear?: () => void;
}

export const AppSearchField = React.forwardRef<HTMLInputElement, AppSearchFieldProps>(
  ({ value, onClear, placeholder = 'Search...', ...props }, ref) => {
    const hasValue = typeof value === 'string' && value.length > 0;
    return (
      <AppInput
        ref={ref}
        value={value}
        placeholder={placeholder}
        prefixIcon={<IconSearchMinimal className="h-3.5 w-3.5" />}
        suffixAction={
          hasValue && onClear ? (
            <button
              type="button"
              onClick={onClear}
              aria-label="Clear search"
              className="rounded-md p-1 text-slate-400 hover:text-slate-700 dark:hover:text-white hover:bg-slate-200/70 dark:hover:bg-white/10 transition cursor-pointer"
            >
              <IconX className="h-3 w-3" />
            </button>
          ) : undefined
        }
        {...props}
      />
    );
  }
);
AppSearchField.displayName = 'AppSearchField';
