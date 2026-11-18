import React, { useState, useRef, useEffect } from 'react';

export interface TooltipProps {
  content: React.ReactNode;
  children: React.ReactElement;
  side?: 'top' | 'bottom' | 'left' | 'right';
  delayMs?: number;
  disabled?: boolean;
  className?: string;
}

export const Tooltip: React.FC<TooltipProps> = ({
  content,
  children,
  side = 'top',
  delayMs = 120,
  disabled = false,
  className = '',
}) => {
  const [isVisible, setIsVisible] = useState(false);
  const [actualSide, setActualSide] = useState(side);
  const timeoutRef = useRef<ReturnType<typeof setTimeout> | null>(null);
  const triggerRef = useRef<HTMLDivElement | null>(null);

  const calculatePosition = () => {
    if (!triggerRef.current) return;
    const rect = triggerRef.current.getBoundingClientRect();
    if (side === 'top' && rect.top < 45) {
      setActualSide('bottom');
    } else if (side === 'bottom' && window.innerHeight - rect.bottom < 45) {
      setActualSide('top');
    } else {
      setActualSide(side);
    }
  };

  const handleMouseEnter = () => {
    if (disabled || !content) return;
    calculatePosition();
    timeoutRef.current = setTimeout(() => {
      setIsVisible(true);
    }, delayMs);
  };

  const handleMouseLeave = () => {
    if (timeoutRef.current) {
      clearTimeout(timeoutRef.current);
      timeoutRef.current = null;
    }
    setIsVisible(false);
  };

  useEffect(() => {
    return () => {
      if (timeoutRef.current) clearTimeout(timeoutRef.current);
    };
  }, []);

  const getPositionClasses = () => {
    switch (actualSide) {
      case 'bottom':
        return 'top-full mt-1.5 left-1/2 -translate-x-1/2';
      case 'left':
        return 'right-full mr-1.5 top-1/2 -translate-y-1/2';
      case 'right':
        return 'left-full ml-1.5 top-1/2 -translate-y-1/2';
      case 'top':
      default:
        return 'bottom-full mb-1.5 left-1/2 -translate-x-1/2';
    }
  };

  const getArrowClasses = () => {
    switch (actualSide) {
      case 'bottom':
        return 'bottom-full left-1/2 -translate-x-1/2 border-b-[#0b0f19] dark:border-b-[#0b0f19] border-t-transparent border-x-transparent';
      case 'left':
        return 'left-full top-1/2 -translate-y-1/2 border-l-[#0b0f19] dark:border-l-[#0b0f19] border-r-transparent border-y-transparent';
      case 'right':
        return 'right-full top-1/2 -translate-y-1/2 border-r-[#0b0f19] dark:border-r-[#0b0f19] border-l-transparent border-y-transparent';
      case 'top':
      default:
        return 'top-full left-1/2 -translate-x-1/2 border-t-[#0b0f19] dark:border-t-[#0b0f19] border-b-transparent border-x-transparent';
    }
  };

  return (
    <div
      ref={triggerRef}
      onMouseEnter={handleMouseEnter}
      onMouseLeave={handleMouseLeave}
      className={`relative inline-flex ${className}`}
    >
      {children}
      {isVisible && content && (
        <div
          role="tooltip"
          className={`pointer-events-none absolute z-50 whitespace-nowrap rounded-md border border-slate-700/60 dark:border-white/10 bg-[#0b0f19]/95 px-2 py-1 text-[11px] font-medium text-slate-100 shadow-xl backdrop-blur-md transition-all duration-150 animate-in fade-in-0 zoom-in-95 ${getPositionClasses()}`}
        >
          {content}
          <div
            className={`absolute h-0 w-0 border-4 ${getArrowClasses()}`}
            aria-hidden="true"
          />
        </div>
      )}
    </div>
  );
};
