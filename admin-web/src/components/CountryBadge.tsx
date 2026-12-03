import React from 'react';
import { CountryFlagSvg } from './CountryFlagSvg';
import { Tooltip } from './CustomTooltip';

export const ISO_COUNTRY_NAMES: Record<string, string> = {
  US: 'United States',
  IN: 'India',
  JP: 'Japan',
  GB: 'United Kingdom',
  CA: 'Canada',
  DE: 'Germany',
  FR: 'France',
  BR: 'Brazil',
  AU: 'Australia',
  PH: 'Philippines',
  ID: 'Indonesia',
  MX: 'Mexico',
  KR: 'South Korea',
  ES: 'Spain',
  IT: 'Italy',
  VN: 'Vietnam',
  TH: 'Thailand',
  MY: 'Malaysia',
  SG: 'Singapore',
  NL: 'Netherlands',
  SE: 'Sweden',
  PL: 'Poland',
  RU: 'Russia',
  TR: 'Turkey',
  GLOBAL: 'International / Global',
};

interface CountryBadgeProps {
  countryCode?: string | null;
  className?: string;
  showName?: boolean;
}

export const CountryBadge: React.FC<CountryBadgeProps> = ({
  countryCode,
  className = '',
  showName = false,
}) => {
  const code = (countryCode || '').trim().toUpperCase();
  if (!code) {
    return (
      <span className={`inline-flex items-center gap-1.5 px-1.5 py-0.5 rounded text-[10px] font-mono font-medium text-slate-400 bg-slate-100 dark:bg-white/5 border border-slate-200 dark:border-white/10 ${className}`}>
        <CountryFlagSvg countryCode="GLOBAL" width={16} height={11} />
        <span>Global</span>
      </span>
    );
  }

  const countryName = ISO_COUNTRY_NAMES[code] || code;

  return (
    <Tooltip content={`${countryName} (${code})`} side="top">
      <span
        className={`inline-flex items-center gap-1.5 px-1.5 py-0.5 rounded text-[10px] font-mono font-semibold tracking-wider text-slate-700 dark:text-slate-200 bg-slate-100/90 dark:bg-white/[0.06] border border-slate-200 dark:border-white/10 cursor-default select-none ${className}`}
      >
        <CountryFlagSvg countryCode={code} width={16} height={11} />
        <span>{code}</span>
        {showName && <span className="font-sans text-[11px] font-normal text-slate-600 dark:text-slate-300 ml-0.5">{countryName}</span>}
      </span>
    </Tooltip>
  );
};
