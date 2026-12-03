import React from 'react';
import { IconLoader } from '../MinimalistIcons';

export type AppButtonVariant =
  | 'primary'
  | 'secondary'
  | 'subtle'
  | 'destructive'
  | 'icon'
  | 'ghost';

export type AppButtonSize = 'sm' | 'md' | 'lg';

export interface AppButtonProps extends React.ButtonHTMLAttributes<HTMLButtonElement> {
  variant?: AppButtonVariant;
  size?: AppButtonSize;
  leftIcon?: React.ReactNode;
  rightIcon?: React.ReactNode;
  isLoading?: boolean;
  fullWidth?: boolean;
}

const SIZE_CLASSES: Record<AppButtonSize, string> = {
  sm: 'app-control-sm px-2.5 text-xs rounded-[10px] gap-1.5',
  md: 'app-control-md px-3.5 text-xs font-semibold rounded-[10px] gap-1.5',
  lg: 'app-control-lg px-4 text-sm font-semibold rounded-xl gap-2',
};

const ICON_SIZE_CLASSES: Record<AppButtonSize, string> = {
  sm: 'app-control-sm w-8 px-0 rounded-[10px]',
  md: 'app-control-md w-9 px-0 rounded-[10px]',
  lg: 'app-control-lg w-[42px] px-0 rounded-xl',
};

const VARIANT_CLASSES: Record<AppButtonVariant, string> = {
  primary:
    'bg-orange-600 hover:bg-orange-500 text-white border border-orange-500/40 shadow-xs font-semibold',
  secondary:
    'bg-white/95 dark:bg-white/[0.05] hover:bg-slate-50 dark:hover:bg-white/[0.09] text-slate-700 dark:text-slate-200 border border-slate-200/90 dark:border-white/12 font-medium',
  subtle:
    'bg-slate-100/80 dark:bg-white/[0.04] hover:bg-slate-200/70 dark:hover:bg-white/[0.08] text-slate-700 dark:text-slate-200 border border-transparent font-medium',
  destructive:
    'bg-rose-500/10 hover:bg-rose-500/20 text-rose-600 dark:text-rose-400 border border-rose-500/30 font-semibold',
  icon:
    'bg-transparent hover:bg-slate-100 dark:hover:bg-white/[0.06] text-slate-600 dark:text-slate-300 border border-slate-200/80 dark:border-white/[0.08]',
  ghost:
    'bg-transparent hover:bg-slate-100 dark:hover:bg-white/[0.05] text-slate-600 dark:text-slate-300 border border-transparent font-medium',
};

export const AppButton = React.forwardRef<HTMLButtonElement, AppButtonProps>(
  (
    {
      variant = 'secondary',
      size = 'sm',
      leftIcon,
      rightIcon,
      isLoading = false,
      fullWidth = false,
      disabled,
      className = '',
      type = 'button',
      children,
      ...props
    },
    ref
  ) => {
    const dimClasses = variant === 'icon' ? ICON_SIZE_CLASSES[size] : SIZE_CLASSES[size];
    return (
      <button
        ref={ref}
        type={type}
        disabled={disabled || isLoading}
        className={`inline-flex items-center justify-center shrink-0 whitespace-nowrap transition-colors focus-visible:outline-none focus-visible:ring-2 focus-visible:ring-orange-500/40 disabled:opacity-45 disabled:cursor-not-allowed cursor-pointer ${dimClasses} ${VARIANT_CLASSES[variant]} ${fullWidth ? 'w-full' : ''} ${className}`}
        {...props}
      >
        {isLoading ? (
          <IconLoader className="h-3.5 w-3.5 animate-spin shrink-0" />
        ) : (
          leftIcon && <span className="inline-flex shrink-0 items-center">{leftIcon}</span>
        )}
        {children}
        {!isLoading && rightIcon && (
          <span className="inline-flex shrink-0 items-center">{rightIcon}</span>
        )}
      </button>
    );
  }
);
AppButton.displayName = 'AppButton';
