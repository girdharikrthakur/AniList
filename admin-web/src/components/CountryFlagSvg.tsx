import React from 'react';

interface CountryFlagSvgProps {
  countryCode?: string | null;
  className?: string;
  width?: number;
  height?: number;
}

export const CountryFlagSvg: React.FC<CountryFlagSvgProps> = ({
  countryCode,
  className = '',
  width = 16,
  height = 11,
}) => {
  const code = (countryCode || '').trim().toUpperCase();

  const baseSvgProps = {
    width,
    height,
    viewBox: '0 0 16 11',
    fill: 'none',
    xmlns: 'http://www.w3.org/2000/svg',
    className: `inline-block align-middle rounded-[2px] border border-black/15 dark:border-white/20 shadow-xs shrink-0 select-none overflow-hidden ${className}`,
  };

  switch (code) {
    case 'JP':
      // Japan: White background, central scarlet red circle
      return (
        <svg {...baseSvgProps} aria-label="Japan Flag">
          <rect width="16" height="11" fill="#FFFFFF" />
          <circle cx="8" cy="5.5" r="3.2" fill="#BC002D" />
        </svg>
      );

    case 'US':
      // United States: 13 stripes with blue canton and clean geometric grid dots (no star shapes)
      return (
        <svg {...baseSvgProps} aria-label="United States Flag">
          <rect width="16" height="11" fill="#B22234" />
          <rect y="1.2" width="16" height="1.1" fill="#FFFFFF" />
          <rect y="3.4" width="16" height="1.1" fill="#FFFFFF" />
          <rect y="5.6" width="16" height="1.1" fill="#FFFFFF" />
          <rect y="7.8" width="16" height="1.1" fill="#FFFFFF" />
          <rect y="9.9" width="16" height="1.1" fill="#FFFFFF" />
          <rect width="7.5" height="5.5" fill="#3C3B6E" />
          {/* Minimalist dot grid */}
          <circle cx="2" cy="1.6" r="0.45" fill="#FFFFFF" />
          <circle cx="3.8" cy="1.6" r="0.45" fill="#FFFFFF" />
          <circle cx="5.6" cy="1.6" r="0.45" fill="#FFFFFF" />
          <circle cx="2.9" cy="2.8" r="0.45" fill="#FFFFFF" />
          <circle cx="4.7" cy="2.8" r="0.45" fill="#FFFFFF" />
          <circle cx="2" cy="4" r="0.45" fill="#FFFFFF" />
          <circle cx="3.8" cy="4" r="0.45" fill="#FFFFFF" />
          <circle cx="5.6" cy="4" r="0.45" fill="#FFFFFF" />
        </svg>
      );

    case 'IN':
      // India: Saffron, White with Ashoka Chakra disc, Green
      return (
        <svg {...baseSvgProps} aria-label="India Flag">
          <rect width="16" height="3.7" fill="#FF9933" />
          <rect y="3.7" width="16" height="3.7" fill="#FFFFFF" />
          <rect y="7.3" width="16" height="3.7" fill="#138808" />
          <circle cx="8" cy="5.5" r="1.4" stroke="#000080" strokeWidth="0.5" fill="none" />
          <circle cx="8" cy="5.5" r="0.4" fill="#000080" />
        </svg>
      );

    case 'GB':
    case 'UK':
      // United Kingdom: Union Jack
      return (
        <svg {...baseSvgProps} aria-label="United Kingdom Flag">
          <rect width="16" height="11" fill="#012169" />
          <path d="M0 0 L16 11 M16 0 L0 11" stroke="#FFFFFF" strokeWidth="2.2" />
          <path d="M0 0 L16 11 M16 0 L0 11" stroke="#C8102E" strokeWidth="1" />
          <path d="M8 0 V11 M0 5.5 H16" stroke="#FFFFFF" strokeWidth="3.4" />
          <path d="M8 0 V11 M0 5.5 H16" stroke="#C8102E" strokeWidth="1.8" />
        </svg>
      );

    case 'DE':
      // Germany: Black, Red, Gold
      return (
        <svg {...baseSvgProps} aria-label="Germany Flag">
          <rect width="16" height="3.7" fill="#1A1A1A" />
          <rect y="3.7" width="16" height="3.7" fill="#DD0000" />
          <rect y="7.3" width="16" height="3.7" fill="#FFCE00" />
        </svg>
      );

    case 'FR':
      // France: Blue, White, Red
      return (
        <svg {...baseSvgProps} aria-label="France Flag">
          <rect width="5.33" height="11" fill="#0055A4" />
          <rect x="5.33" width="5.34" height="11" fill="#FFFFFF" />
          <rect x="10.67" width="5.33" height="11" fill="#EF4135" />
        </svg>
      );

    case 'IT':
      // Italy: Green, White, Red
      return (
        <svg {...baseSvgProps} aria-label="Italy Flag">
          <rect width="5.33" height="11" fill="#009246" />
          <rect x="5.33" width="5.34" height="11" fill="#FFFFFF" />
          <rect x="10.67" width="5.33" height="11" fill="#CE2B37" />
        </svg>
      );

    case 'CA':
      // Canada: Red, White with stylized maple motif, Red
      return (
        <svg {...baseSvgProps} aria-label="Canada Flag">
          <rect width="4" height="11" fill="#D80027" />
          <rect x="4" width="8" height="11" fill="#FFFFFF" />
          <rect x="12" width="4" height="11" fill="#D80027" />
          <path d="M8 3.2 L8.8 4.6 L9.8 4.3 L9.3 5.3 L10.1 5.9 L8.7 6.4 L8.8 7.4 L8 6.9 L7.2 7.4 L7.3 6.4 L5.9 5.9 L6.7 5.3 L6.2 4.3 L7.2 4.6 Z" fill="#D80027" />
        </svg>
      );

    case 'BR':
      // Brazil: Green with Yellow rhombus and Blue disc
      return (
        <svg {...baseSvgProps} aria-label="Brazil Flag">
          <rect width="16" height="11" fill="#009C3B" />
          <polygon points="8,1.2 14.2,5.5 8,9.8 1.8,5.5" fill="#FFDF00" />
          <circle cx="8" cy="5.5" r="2.2" fill="#002776" />
          <path d="M6.2 5.8 Q8 5 9.8 5.8" stroke="#FFFFFF" strokeWidth="0.4" fill="none" />
        </svg>
      );

    case 'AU':
      // Australia: Navy blue with Union Jack canton and constellation dots
      return (
        <svg {...baseSvgProps} aria-label="Australia Flag">
          <rect width="16" height="11" fill="#00008B" />
          <g>
            <rect width="7.5" height="5.5" fill="#012169" />
            <path d="M0 0 L7.5 5.5 M7.5 0 L0 5.5" stroke="#FFFFFF" strokeWidth="1.2" />
            <path d="M0 0 L7.5 5.5 M7.5 0 L0 5.5" stroke="#C8102E" strokeWidth="0.6" />
            <path d="M3.75 0 V5.5 M0 2.75 H7.5" stroke="#FFFFFF" strokeWidth="1.8" />
            <path d="M3.75 0 V5.5 M0 2.75 H7.5" stroke="#C8102E" strokeWidth="0.9" />
          </g>
          {/* Commonwealth large disc */}
          <circle cx="3.8" cy="8.2" r="1.1" fill="#FFFFFF" />
          {/* Southern cross dots */}
          <circle cx="12" cy="2.2" r="0.45" fill="#FFFFFF" />
          <circle cx="10.8" cy="4.8" r="0.45" fill="#FFFFFF" />
          <circle cx="13.2" cy="4.2" r="0.45" fill="#FFFFFF" />
          <circle cx="12.4" cy="6.2" r="0.38" fill="#FFFFFF" />
          <circle cx="12" cy="8.5" r="0.45" fill="#FFFFFF" />
        </svg>
      );

    case 'ES':
      // Spain: Red, Yellow (wide), Red
      return (
        <svg {...baseSvgProps} aria-label="Spain Flag">
          <rect width="16" height="2.8" fill="#AA151B" />
          <rect y="2.8" width="16" height="5.5" fill="#F1BF00" />
          <rect y="8.2" width="16" height="2.8" fill="#AA151B" />
          <rect x="3.5" y="4.2" width="1.8" height="2.5" rx="0.5" fill="#AA151B" />
        </svg>
      );

    case 'KR':
      // South Korea: White with Taegeuk circle
      return (
        <svg {...baseSvgProps} aria-label="South Korea Flag">
          <rect width="16" height="11" fill="#FFFFFF" />
          <circle cx="8" cy="5.5" r="2.6" fill="#C60C30" />
          <path d="M8 2.9 A2.6 2.6 0 0 1 8 8.1 A1.3 1.3 0 0 1 8 5.5 A1.3 1.3 0 0 0 8 2.9" fill="#003478" />
          <rect x="2.5" y="2.5" width="1.8" height="0.4" fill="#000000" />
          <rect x="2.5" y="3.3" width="1.8" height="0.4" fill="#000000" />
          <rect x="11.7" y="7.3" width="1.8" height="0.4" fill="#000000" />
          <rect x="11.7" y="8.1" width="1.8" height="0.4" fill="#000000" />
        </svg>
      );

    case 'PH':
      // Philippines: Blue top, Red bottom, White hoist triangle with golden sun disc
      return (
        <svg {...baseSvgProps} aria-label="Philippines Flag">
          <rect width="16" height="5.5" fill="#0038A8" />
          <rect y="5.5" width="16" height="5.5" fill="#CE1126" />
          <polygon points="0,0 7,5.5 0,11" fill="#FFFFFF" />
          <circle cx="2.6" cy="5.5" r="1.1" fill="#FCD116" />
        </svg>
      );

    case 'ID':
    case 'MC':
      // Indonesia / Monaco: Red top, White bottom
      return (
        <svg {...baseSvgProps} aria-label="Indonesia Flag">
          <rect width="16" height="5.5" fill="#CE1126" />
          <rect y="5.5" width="16" height="5.5" fill="#FFFFFF" />
        </svg>
      );

    case 'PL':
      // Poland: White top, Red bottom
      return (
        <svg {...baseSvgProps} aria-label="Poland Flag">
          <rect width="16" height="5.5" fill="#FFFFFF" />
          <rect y="5.5" width="16" height="5.5" fill="#DC143C" />
        </svg>
      );

    case 'NL':
      // Netherlands: Red, White, Blue
      return (
        <svg {...baseSvgProps} aria-label="Netherlands Flag">
          <rect width="16" height="3.7" fill="#AE1C28" />
          <rect y="3.7" width="16" height="3.7" fill="#FFFFFF" />
          <rect y="7.3" width="16" height="3.7" fill="#21468B" />
        </svg>
      );

    case 'SE':
      // Sweden: Blue with Yellow Nordic cross
      return (
        <svg {...baseSvgProps} aria-label="Sweden Flag">
          <rect width="16" height="11" fill="#006AA7" />
          <rect x="4.5" width="2" height="11" fill="#FECC00" />
          <rect y="4.5" width="16" height="2" fill="#FECC00" />
        </svg>
      );

    case 'VN':
      // Vietnam: Red with golden central emblem disc
      return (
        <svg {...baseSvgProps} aria-label="Vietnam Flag">
          <rect width="16" height="11" fill="#DA251D" />
          <circle cx="8" cy="5.5" r="2.8" fill="#FFFF00" />
        </svg>
      );

    case 'TH':
      // Thailand: Red, White, Blue, White, Red
      return (
        <svg {...baseSvgProps} aria-label="Thailand Flag">
          <rect width="16" height="1.8" fill="#A51931" />
          <rect y="1.8" width="16" height="1.8" fill="#F4F5F8" />
          <rect y="3.6" width="16" height="3.8" fill="#2D2A4A" />
          <rect y="7.4" width="16" height="1.8" fill="#F4F5F8" />
          <rect y="9.2" width="16" height="1.8" fill="#A51931" />
        </svg>
      );

    case 'MY':
      // Malaysia: Red & white stripes with blue canton and yellow crescent
      return (
        <svg {...baseSvgProps} aria-label="Malaysia Flag">
          <rect width="16" height="11" fill="#CC0000" />
          <rect y="1.4" width="16" height="1.2" fill="#FFFFFF" />
          <rect y="3.8" width="16" height="1.2" fill="#FFFFFF" />
          <rect y="6.2" width="16" height="1.2" fill="#FFFFFF" />
          <rect y="8.6" width="16" height="1.2" fill="#FFFFFF" />
          <rect width="8" height="5.8" fill="#000066" />
          <circle cx="3.8" cy="2.9" r="1.6" fill="#FFCC00" />
          <circle cx="4.3" cy="2.9" r="1.4" fill="#000066" />
          <circle cx="5.5" cy="2.9" r="0.7" fill="#FFCC00" />
        </svg>
      );

    case 'SG':
      // Singapore: Red top with white crescent/dots, White bottom
      return (
        <svg {...baseSvgProps} aria-label="Singapore Flag">
          <rect width="16" height="5.5" fill="#ED2939" />
          <rect y="5.5" width="16" height="5.5" fill="#FFFFFF" />
          <circle cx="2.6" cy="2.8" r="1.3" fill="#FFFFFF" />
          <circle cx="3.0" cy="2.8" r="1.1" fill="#ED2939" />
          <circle cx="4.0" cy="2.8" r="0.3" fill="#FFFFFF" />
        </svg>
      );

    case 'RU':
      // Russia: White, Blue, Red
      return (
        <svg {...baseSvgProps} aria-label="Russia Flag">
          <rect width="16" height="3.7" fill="#FFFFFF" />
          <rect y="3.7" width="16" height="3.7" fill="#0039A6" />
          <rect y="7.3" width="16" height="3.7" fill="#D52B1E" />
        </svg>
      );

    case 'MX':
      // Mexico: Green, White with emblem, Red
      return (
        <svg {...baseSvgProps} aria-label="Mexico Flag">
          <rect width="5.33" height="11" fill="#006847" />
          <rect x="5.33" width="5.34" height="11" fill="#FFFFFF" />
          <rect x="10.67" width="5.33" height="11" fill="#CE1126" />
          <circle cx="8" cy="5.5" r="1.2" fill="#B8860B" />
        </svg>
      );

    default:
      // Global / Fallback: Minimalist indigo/slate flag with clean latitude/longitude globe
      return (
        <svg {...baseSvgProps} aria-label={code ? `${code} Flag` : 'Global'}>
          <rect width="16" height="11" fill="#1E293B" />
          <circle cx="8" cy="5.5" r="3.2" stroke="#60A5FA" strokeWidth="0.6" fill="none" />
          <line x1="4.8" y1="5.5" x2="11.2" y2="5.5" stroke="#60A5FA" strokeWidth="0.5" />
          <ellipse cx="8" cy="5.5" rx="1.6" ry="3.2" stroke="#60A5FA" strokeWidth="0.5" fill="none" />
        </svg>
      );
  }
};
