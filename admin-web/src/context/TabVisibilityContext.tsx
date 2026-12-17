import React, { createContext, useContext, useEffect, useState } from 'react';

const TabActiveContext = createContext<boolean>(true);

export const TabVisibilityProvider: React.FC<{
  active: boolean;
  children: React.ReactNode;
}> = ({ active, children }) => (
  <TabActiveContext.Provider value={active}>{children}</TabActiveContext.Provider>
);

export function useIsTabActive(): boolean {
  return useContext(TabActiveContext);
}

/**
 * Tracks browser tab visibility so backgrounded browser windows pause polling immediately.
 */
export function useDocumentVisible(): boolean {
  const [visible, setVisible] = useState<boolean>(() =>
    typeof document === 'undefined' ? true : document.visibilityState !== 'hidden'
  );

  useEffect(() => {
    if (typeof document === 'undefined') return;
    const onVisibilityChange = () => {
      setVisible(document.visibilityState !== 'hidden');
    };
    document.addEventListener('visibilitychange', onVisibilityChange);
    return () => document.removeEventListener('visibilitychange', onVisibilityChange);
  }, []);

  return visible;
}

/**
 * Computes a React Query `refetchInterval` gated on BOTH active workspace tab AND visible browser window.
 */
export function useActiveTabPolling(
  intervalMs: number | false,
  enabled: boolean = true
): number | false {
  const isTabActive = useIsTabActive();
  const isDocVisible = useDocumentVisible();
  if (!enabled || intervalMs === false || !isTabActive || !isDocVisible) {
    return false;
  }
  return intervalMs;
}
