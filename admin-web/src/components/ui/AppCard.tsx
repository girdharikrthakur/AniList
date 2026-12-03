import React from 'react';

export type AppCardTier = 'primary' | 'secondary' | 'nested';
export type AppCardPadding = 'none' | 'sm' | 'md' | 'lg';

const TIER_CLASSES: Record<AppCardTier, string> = {
  primary: 'glass-surface-primary rounded-2xl border border-slate-200/80 dark:border-white/[0.08]',
  secondary: 'glass-surface-secondary rounded-xl border border-slate-200/70 dark:border-white/[0.07]',
  nested: 'glass-nested-plain rounded-xl border border-slate-200/70 dark:border-white/[0.07]',
};

const PADDING_CLASSES: Record<AppCardPadding, string> = {
  none: '',
  sm: 'p-3',
  md: 'p-4',
  lg: 'p-5',
};

export interface AppCardProps extends React.HTMLAttributes<HTMLDivElement> {
  tier?: AppCardTier;
  padding?: AppCardPadding;
}

export const AppCard: React.FC<AppCardProps> = ({
  tier = 'primary',
  padding = 'md',
  className = '',
  children,
  ...props
}) => {
  return (
    <div
      className={`${TIER_CLASSES[tier]} ${PADDING_CLASSES[padding]} ${className}`}
      {...props}
    >
      {children}
    </div>
  );
};
