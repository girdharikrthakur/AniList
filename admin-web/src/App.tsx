import React, { useEffect, useState, useCallback, useRef } from 'react';
import { createPortal } from 'react-dom';
import { QueryClient, QueryClientProvider } from '@tanstack/react-query';
import { useDialogAccessibility } from './hooks/useDialogAccessibility';
import {
  IconDashboard,
  IconAnalytics,
  IconCatalog,
  IconSpotlights,
  IconPosts,
  IconUsers,
  IconSync,
  IconAudit,
  IconSliders,
  IconCommand,
  IconSun,
  IconMoon,
  IconLogOut,
  IconCheckCircle,
  IconXCircle,
  IconX,
  IconMenu,
  IconFlag,
  IconSettings,
  IconTarget,
  IconContentStudio,
  IconActivity,
  IconShield,
  IconChevronLeft,
  IconChevronRight,
  IconPalette,
  IconServer,
  IconTrophy,
  IconCalendar,
  IconGoblinCrest,
} from './components/MinimalistIcons';
import {
  SESSION_STATE_KEY,
  adminApi,
  fetchCurrentAdmin,
  isSessionActiveHint,
  markSessionState,
  refreshAdminSession,
  logoutAdmin,
  setOnUnauthorizedHandler,
} from './lib/api';
import type { UserProfile } from './types/admin';
import { canAccessTab, hasPermission } from './lib/rbac';
import { CommandPalette, type NavSection } from './components/CommandPalette';
import { AdminErrorBoundary } from './components/AdminErrorBoundary';
import { ServerOfflineBanner } from './components/ServerOfflineBanner';
import { ThemeCustomizerProvider, useThemeCustomizer } from './context/ThemeCustomizerContext';
import { TabVisibilityProvider } from './context/TabVisibilityContext';
import { lazyWithRetry } from './lib/lazyWithRetry';
import { ThemeCustomizerModal } from './components/ThemeCustomizerModal';
import { ConfirmProvider } from './components/ConfirmModal';

import { LoginPage } from './pages/LoginPage';

const AnimeInspectorDrawer = lazyWithRetry(() => import('./components/AnimeInspectorDrawer'), 'AnimeInspectorDrawer');
const BulkImportModal = lazyWithRetry(() => import('./components/CatalogModals'), 'BulkImportModal');
const CreateAnimeModal = lazyWithRetry(() => import('./components/CatalogModals'), 'CreateAnimeModal');
const CatalogReverifyModal = lazyWithRetry(() => import('./components/CatalogReverifyModal'), 'CatalogReverifyModal');

const OverviewPage = lazyWithRetry(() => import('./pages/OverviewPage'), 'OverviewPage');
const AnalyticsPage = lazyWithRetry(() => import('./pages/AnalyticsPage'), 'AnalyticsPage');
const CatalogPage = lazyWithRetry(() => import('./pages/CatalogPage'), 'CatalogPage');
const UpcomingSchedulePage = lazyWithRetry(() => import('./pages/UpcomingSchedulePage'), 'UpcomingSchedulePage');
const DiscoverCustomizerPage = lazyWithRetry(() => import('./pages/DiscoverCustomizerPage'), 'DiscoverCustomizerPage');
const CurationsPage = lazyWithRetry(() => import('./pages/CurationsPage'), 'CurationsPage');
const GoblinStudioPage = lazyWithRetry(() => import('./pages/GoblinStudioPage'), 'GoblinStudioPage');
const TournamentsConsole = lazyWithRetry(() => import('./components/TournamentsConsole'), 'TournamentsConsole');
const UsersRatingsPage = lazyWithRetry(() => import('./pages/UsersRatingsPage'), 'UsersRatingsPage');
const UserAnalyticsPage = lazyWithRetry(() => import('./pages/UserAnalyticsPage'), 'UserAnalyticsPage');
const SyncTelemetryPage = lazyWithRetry(() => import('./pages/SyncTelemetryPage'), 'SyncTelemetryPage');
const ServicesStatusPage = lazyWithRetry(() => import('./pages/ServicesStatusPage'), 'ServicesStatusPage');
const ApiTelemetryPage = lazyWithRetry(() => import('./pages/ApiTelemetryPage'), 'ApiTelemetryPage');
const SecurityIncidentsPage = lazyWithRetry(() => import('./pages/SecurityIncidentsPage'), 'SecurityIncidentsPage');
const AuditPage = lazyWithRetry(() => import('./pages/AuditPage'), 'AuditPage');
const SettingsPage = lazyWithRetry(() => import('./pages/SettingsPage'), 'SettingsPage');
const PostsStudioPage = lazyWithRetry(() => import('./pages/PostsStudioPage'), 'PostsStudioPage');
const ContentStudioPage = lazyWithRetry(() => import('./pages/ContentStudioPage'), 'ContentStudioPage');
const ReportsPage = lazyWithRetry(() => import('./pages/ReportsPage'), 'ReportsPage');

function TabLoadingFallback({ title }: { title: string }) {
  return (
    <div className="rounded-2xl border border-slate-200/80 dark:border-white/[0.08] bg-white/60 dark:bg-[#141b29]/60 p-8 flex flex-col items-center justify-center min-h-[260px] gap-2">
      <div className="h-5 w-5 rounded-full border-2 border-orange-500 border-t-transparent animate-spin" />
      <p className="text-xs font-medium text-slate-500 dark:text-slate-400">
        Loading {title}...
      </p>
    </div>
  );
}

function TabPanelGuard({
  tabKey,
  title,
  active,
  retrySeed,
  onRetry,
  children,
}: {
  tabKey: NavSection;
  title: string;
  active: boolean;
  retrySeed: number;
  onRetry: (tab: NavSection) => void;
  children: React.ReactNode;
}) {
  return (
    <div className={active ? 'block' : 'hidden'}>
      <TabVisibilityProvider active={active}>
        <AdminErrorBoundary
          key={`${tabKey}-${retrySeed}`}
          fallbackTitle={`${title} Error`}
          onReset={() => onRetry(tabKey)}
        >
          <React.Suspense fallback={<TabLoadingFallback title={title} />}>
            {children}
          </React.Suspense>
        </AdminErrorBoundary>
      </TabVisibilityProvider>
    </div>
  );
}

const queryClient = new QueryClient({
  defaultOptions: {
    queries: {
      refetchOnWindowFocus: false,
      staleTime: 10_000,
    },
  },
});

interface ToastItem {
  id: number;
  msg: string;
  tone: 'ok' | 'err';
}

const NAV_ITEMS: { id: NavSection; label: string; icon: React.ComponentType<{ className?: string; size?: number }> }[] = [
  { id: 'overview', label: 'Executive Overview', icon: IconDashboard },
  { id: 'analytics', label: 'Analytics & BI', icon: IconAnalytics },
  { id: 'catalog', label: 'Catalog Grid', icon: IconCatalog },
  { id: 'upcoming', label: 'Upcoming & Schedule', icon: IconCalendar },
  { id: 'discover', label: 'Discover Rails & Shelves', icon: IconSliders },
  { id: 'curations', label: 'Spotlights & Pins', icon: IconSpotlights },
  { id: 'goblin-studio', label: 'Goblin Studio', icon: IconGoblinCrest },
  { id: 'tournaments', label: 'Tournaments', icon: IconTrophy },
  { id: 'posts', label: 'Feed & Post Studio', icon: IconPosts },
  { id: 'content-studio', label: 'Content Studio', icon: IconContentStudio },
  { id: 'users', label: 'Users & Permissions', icon: IconUsers },
  { id: 'user-analytics', label: 'User & Telemetry Analytics', icon: IconTarget },
  { id: 'reports', label: 'Issue Reports', icon: IconFlag },
  { id: 'sync', label: 'Sync & Backups', icon: IconSync },
  { id: 'services', label: 'Services Status', icon: IconServer },
  { id: 'api-telemetry', label: 'API Gateway Telemetry', icon: IconActivity },
  { id: 'security-incidents', label: 'Security Incident Flow', icon: IconShield },
  { id: 'audit', label: 'Audit Logs & Telemetry', icon: IconAudit },
  { id: 'settings', label: 'System Settings', icon: IconSettings },
];

const VALID_TABS: NavSection[] = [
  'overview',
  'analytics',
  'catalog',
  'upcoming',
  'discover',
  'curations',
  'goblin-studio',
  'tournaments',
  'posts',
  'content-studio',
  'users',
  'user-analytics',
  'reports',
  'sync',
  'services',
  'api-telemetry',
  'security-incidents',
  'audit',
  'settings',
];

function getInitialTab(): NavSection {
  const hash = window.location.hash.replace('#', '') as NavSection;
  if (VALID_TABS.includes(hash)) return hash;
  const saved = localStorage.getItem('anitrack_admin_active_tab') as NavSection;
  if (VALID_TABS.includes(saved)) return saved;
  try {
    const rawTheme = localStorage.getItem('anitrack_admin_workspace_theme');
    if (rawTheme) {
      const parsed = JSON.parse(rawTheme);
      if (parsed?.defaultTab && VALID_TABS.includes(parsed.defaultTab)) {
        return parsed.defaultTab as NavSection;
      }
    }
  } catch {
    // Ignore storage errors
  }
  return 'overview';
}

const AdminShell: React.FC = () => {
  const [user, setUser] = useState<UserProfile | null>(null);
  const [booting, setBooting] = useState(true);
  const [activeTab, setActiveTabState] = useState<NavSection>(getInitialTab);
  const [settingsSubTabRequest, setSettingsSubTabRequest] = useState<{
    subTab: string;
    nonce: number;
  } | null>(null);
  const [tabRetrySeeds, setTabRetrySeeds] = useState<Partial<Record<NavSection, number>>>({});

  const retryTabSection = useCallback((tab: NavSection) => {
    setTabRetrySeeds((prev) => ({ ...prev, [tab]: (prev[tab] ?? 0) + 1 }));
  }, []);

  const setActiveTab = useCallback((tab: NavSection) => {
    setActiveTabState(tab);
    if (window.location.hash.replace('#', '') !== tab) {
      window.location.hash = tab;
    }
    localStorage.setItem('anitrack_admin_active_tab', tab);
  }, []);

  const navigateWithSubTab = useCallback(
    (tab: NavSection, subTab?: string) => {
      if (subTab && tab === 'settings') {
        setSettingsSubTabRequest({ subTab, nonce: Date.now() });
      }
      setActiveTab(tab);
    },
    [setActiveTab]
  );

  useEffect(() => {
    if (!window.location.hash || window.location.hash.replace('#', '') !== activeTab) {
      window.location.hash = activeTab;
    }

    const onHashChange = () => {
      const hash = window.location.hash.replace('#', '') as NavSection;
      if (VALID_TABS.includes(hash)) {
        setActiveTabState(hash);
        localStorage.setItem('anitrack_admin_active_tab', hash);
      }
    };
    window.addEventListener('hashchange', onHashChange);
    return () => window.removeEventListener('hashchange', onHashChange);
  }, [activeTab]);
  const [paletteOpen, setPaletteOpen] = useState(false);
  const [visitedTabs, setVisitedTabs] = useState<Set<NavSection>>(() => new Set([activeTab]));

  useEffect(() => {
    setVisitedTabs((prev) => {
      if (prev.has(activeTab)) return prev;
      const next = new Set(prev);
      next.add(activeTab);
      return next;
    });
  }, [activeTab]);
  const [mobileNavOpen, setMobileNavOpen] = useState(false);
  const mobileNavRef = useRef<HTMLDivElement>(null);
  useDialogAccessibility({
    isOpen: mobileNavOpen,
    onClose: () => setMobileNavOpen(false),
    containerRef: mobileNavRef,
  });
  const [sidebarCollapsed, setSidebarCollapsed] = useState<boolean>(() => {
    try {
      return localStorage.getItem('anitrack_admin_sidebar_collapsed') === 'true';
    } catch {
      return false;
    }
  });

  const toggleSidebar = useCallback(() => {
    setSidebarCollapsed((prev) => {
      const next = !prev;
      try {
        localStorage.setItem('anitrack_admin_sidebar_collapsed', String(next));
      } catch {
        // Ignore storage exceptions
      }
      return next;
    });
  }, []);
  const [inspectAnimeId, setInspectAnimeId] = useState<number | null>(null);
  const [telemetryFilterQuery, setTelemetryFilterQuery] = useState<string | undefined>(undefined);
  const [createOpen, setCreateOpen] = useState(false);
  const [bulkOpen, setBulkOpen] = useState(false);
  const [reverifyOpen, setReverifyOpen] = useState(false);
  const [toasts, setToasts] = useState<ToastItem[]>([]);
  const {
    config,
    isCustomizerOpen,
    setIsCustomizerOpen,
    toggleQuickThemeMode,
  } = useThemeCustomizer();

  const [systemPrefersDark, setSystemPrefersDark] = useState<boolean>(() =>
    typeof window !== 'undefined' && window.matchMedia
      ? window.matchMedia('(prefers-color-scheme: dark)').matches
      : true
  );

  useEffect(() => {
    if (typeof window === 'undefined' || !window.matchMedia) return;
    const mq = window.matchMedia('(prefers-color-scheme: dark)');
    const onChange = (e: MediaQueryListEvent) => setSystemPrefersDark(e.matches);
    mq.addEventListener('change', onChange);
    return () => mq.removeEventListener('change', onChange);
  }, []);

  const isDark =
    config.mode === 'dark' ||
    config.mode === 'oled' ||
    (config.mode === 'system' && systemPrefersDark);

  useEffect(() => {
    if (!user) return;
    if (!canAccessTab(user, activeTab)) {
      const firstAllowed = NAV_ITEMS.find((item) => canAccessTab(user, item.id))?.id || 'overview';
      setActiveTab(firstAllowed);
    }
  }, [user, activeTab, setActiveTab]);

  const removeToast = useCallback((id: number) => {
    setToasts((prev) => prev.filter((t) => t.id !== id));
  }, []);

  const pushToast = useCallback(
    (msg: string, tone: 'ok' | 'err' | 'success' | 'error' = 'success') => {
      const normalized: 'ok' | 'err' =
        tone === 'err' || tone === 'error' ? 'err' : 'ok';
      const id = Date.now() + Math.floor(Math.random() * 1000);
      setToasts((prev) => {
        // Deduplicate identical message: remove existing match and push fresh
        const deduplicated = prev.filter((t) => t.msg !== msg);
        // Cap maximum visible toasts to 3 (drop oldest)
        const capped = deduplicated.slice(-2);
        return [...capped, { id, msg, tone: normalized }];
      });
      setTimeout(() => {
        setToasts((prev) => prev.filter((t) => t.id !== id));
      }, 3500);
    },
    []
  );

  const handleLogout = useCallback(
    (reason?: string | unknown) => {
      logoutAdmin();
      setUser(null);
      queryClient.clear();
      if (typeof reason === 'string' && reason.trim().length > 0) {
        pushToast(reason, 'err');
      }
    },
    [pushToast]
  );

  useEffect(() => {
    // 1. Reactive 401 response interceptor hook
    const unbind = setOnUnauthorizedHandler((message) => {
      handleLogout(message);
    });

    // 2. Validate active HttpOnly cookie session or refresh silently on boot
    const initAuth = async () => {
      try {
        const u = await fetchCurrentAdmin();
        markSessionState(true);
        setUser(u);
        setBooting(false);
        return;
      } catch (meErr: unknown) {
        const meStatus = (meErr as { response?: { status?: number } })?.response?.status;
        if (meErr instanceof Error && meErr.message === 'Insufficient permissions') {
          handleLogout(meErr.message);
          setBooting(false);
          return;
        }
        if (meStatus && meStatus !== 401) {
          if (isSessionActiveHint()) {
            // Preserve session screen state on transient backend restart/5xx
            setBooting(false);
            return;
          }
        }
      }

      const refreshRes = await refreshAdminSession();
      if (refreshRes.status === 'refreshed') {
        try {
          const u = await fetchCurrentAdmin();
          markSessionState(true);
          setUser(u);
          setBooting(false);
          return;
        } catch (meErr: unknown) {
          const meStatus = (meErr as { response?: { status?: number } })?.response?.status;
          const isPermDenied =
            (meErr instanceof Error && meErr.message === 'Insufficient permissions') ||
            meStatus === 401 ||
            meStatus === 403;
          if (!isPermDenied) {
            setBooting(false);
            return;
          }
        }
      }
      if (refreshRes.status === 'transient' && isSessionActiveHint()) {
        setBooting(false);
        return;
      }

      markSessionState(false);
      setUser(null);
      setBooting(false);
    };

    initAuth();

    const ensureFreshSession = () => {
      if (!isSessionActiveHint()) return;
      refreshAdminSession().then((res) => {
        if (res.status === 'rejected') {
          handleLogout(res.message);
        }
      });
    };

    // 3. Proactive session maintenance on visibility change (tab focus)
    const onVisibilityChange = () => {
      if (document.visibilityState === 'visible') {
        ensureFreshSession();
      }
    };

    // 4. Periodic background session keep-alive when tab is visible
    const interval = setInterval(() => {
      if (document.visibilityState === 'visible') {
        ensureFreshSession();
      }
    }, 5 * 60_000);

    // 5. Sync explicit sign-outs across tabs sharing the same origin (without storing secrets)
    const onStorageChange = (e: StorageEvent) => {
      if (e.key === SESSION_STATE_KEY && e.newValue === 'signed_out') {
        setUser(null);
        queryClient.clear();
      }
    };

    document.addEventListener('visibilitychange', onVisibilityChange);
    window.addEventListener('storage', onStorageChange);

    return () => {
      unbind();
      document.removeEventListener('visibilitychange', onVisibilityChange);
      window.removeEventListener('storage', onStorageChange);
      clearInterval(interval);
    };
  }, [handleLogout]);

  useEffect(() => {
    const onKeyDown = (e: KeyboardEvent) => {
      if ((e.metaKey || e.ctrlKey) && e.key.toLowerCase() === 'k') {
        e.preventDefault();
        setPaletteOpen((prev) => !prev);
      }
    };
    window.addEventListener('keydown', onKeyDown);
    return () => window.removeEventListener('keydown', onKeyDown);
  }, []);

  // Lock body scroll and listen for Escape key when mobile navigation is open
  useEffect(() => {
    if (!mobileNavOpen) return;

    const originalOverflow = document.body.style.overflow;
    document.body.style.overflow = 'hidden';

    const onKeyDown = (e: KeyboardEvent) => {
      if (e.key === 'Escape') {
        setMobileNavOpen(false);
      }
    };

    window.addEventListener('keydown', onKeyDown);
    return () => {
      document.body.style.overflow = originalOverflow;
      window.removeEventListener('keydown', onKeyDown);
    };
  }, [mobileNavOpen]);

  const handleTriggerSync = async (job: 'all' | 'trending' | 'airing' | 'metadata') => {
    try {
      const res = await adminApi.triggerSync(job);
      queryClient.invalidateQueries({ queryKey: ['admin-sync-logs'] });
      queryClient.invalidateQueries({ queryKey: ['admin-analytics-overview'] });
      pushToast(`Sync (${job}): ${res.message}`);
    } catch {
      pushToast('Failed to trigger sync job', 'err');
    }
  };

  const handleRepairAssets = () => {
    setReverifyOpen(true);
  };

  if (booting) {
    return (
      <div className="min-h-screen bg-transparent flex items-center justify-center text-sm text-slate-400">
        Initializing AniTrack Control Plane...
      </div>
    );
  }

  if (!user) {
    return <LoginPage onSuccess={(u) => setUser(u)} />;
  }

  return (
    <div className="min-h-screen bg-transparent text-slate-900 dark:text-slate-100 flex">
      {/* Persistent Left Sidebar (visible on lg screens >= 1024px) */}
      <aside
        className={`glass-surface-overlay shrink-0 border-r border-slate-200/80 dark:border-white/[0.08] hidden lg:flex flex-col sticky top-0 h-screen z-30 transition-all duration-300 ease-in-out ${
          sidebarCollapsed ? 'w-[72px]' : 'w-60'
        }`}
      >
        <div
          className={`h-14 border-b border-slate-200/80 dark:border-white/[0.08] flex items-center ${
            sidebarCollapsed ? 'px-2 justify-center' : 'px-4 justify-between'
          }`}
        >
          {!sidebarCollapsed ? (
            <>
              <div className="flex items-center gap-2.5 min-w-0">
                <img
                  src={`${import.meta.env.BASE_URL}logo.png`}
                  alt="AniTrack"
                  className="h-8 w-8 object-contain shrink-0 drop-shadow-sm"
                />
                <div className="min-w-0">
                  <div className="text-sm font-bold leading-none tracking-tight truncate">AniTrack</div>
                  <div className="text-[10px] font-semibold uppercase tracking-wider text-orange-600 dark:text-orange-400 mt-0.5 truncate">
                    Enterprise Admin
                  </div>
                </div>
              </div>
              <button
                onClick={toggleSidebar}
                className="rounded-xl border border-slate-200/80 dark:border-white/[0.08] p-1.5 text-slate-500 hover:text-slate-900 dark:hover:text-white hover:bg-slate-100 dark:hover:bg-white/5 transition shrink-0"
                title="Collapse sidebar"
                aria-label="Collapse sidebar"
              >
                <IconChevronLeft size={16} />
              </button>
            </>
          ) : (
            <div className="flex items-center justify-center w-full">
              <img
                src={`${import.meta.env.BASE_URL}logo.png`}
                alt="AniTrack"
                className="h-8 w-8 object-contain drop-shadow-sm"
              />
            </div>
          )}
        </div>

        <nav className={`flex-1 space-y-1 overflow-y-auto overflow-x-hidden stable-scrollbar-gutter ${sidebarCollapsed ? 'p-2' : 'p-3'}`}>
          {NAV_ITEMS.filter((item) => canAccessTab(user, item.id)).map((item) => {
            const Icon = item.icon;
            const active = activeTab === item.id;
            return (
              <button
                key={item.id}
                onClick={() => setActiveTab(item.id)}
                title={sidebarCollapsed ? item.label : undefined}
                className={`w-full flex items-center rounded-xl text-xs font-medium transition-all ${
                  sidebarCollapsed ? 'justify-center p-2.5' : 'gap-2.5 px-3 py-2'
                } ${
                  active
                    ? 'bg-orange-500/15 text-orange-600 dark:text-orange-400 border border-orange-500/30 font-semibold shadow-xs'
                    : 'text-slate-600 dark:text-slate-300 hover:text-slate-900 dark:hover:text-white hover:bg-slate-100 dark:hover:bg-white/[0.04]'
                }`}
              >
                <Icon size={18} className={`shrink-0 ${active ? 'text-orange-600 dark:text-orange-400' : 'text-slate-400'}`} />
                {!sidebarCollapsed && <span className="truncate">{item.label}</span>}
              </button>
            );
          })}
        </nav>

        <div className={`border-t border-slate-200/80 dark:border-white/[0.08] space-y-2 ${sidebarCollapsed ? 'p-2 flex flex-col items-center' : 'p-3'}`}>
          {!sidebarCollapsed ? (
            <>
              <div className="rounded-xl bg-slate-50 dark:bg-white/[0.03] border border-slate-200/80 dark:border-white/[0.08] px-3 py-2 flex items-center gap-2.5">
                <img src={`${import.meta.env.BASE_URL}logo.png`} alt="Admin Avatar" className="w-8 h-8 rounded-full object-contain bg-slate-100 dark:bg-white/5 border border-slate-200/60 dark:border-white/10 p-0.5 shrink-0" />
                <div className="min-w-0 flex-1">
                  <div className="text-xs font-semibold truncate text-slate-800 dark:text-slate-200">{user.username}</div>
                  <div className="text-[10px] font-mono text-orange-600 dark:text-orange-400 uppercase tracking-wider">{user.role}</div>
                </div>
              </div>
              <button
                onClick={() => handleLogout()}
                className="w-full flex items-center justify-center gap-1.5 rounded-xl border border-slate-200/80 dark:border-white/[0.08] py-1.5 text-xs font-medium text-slate-600 dark:text-slate-400 hover:bg-rose-500/10 hover:text-rose-500 hover:border-rose-500/30 transition"
              >
                <IconLogOut className="h-3.5 w-3.5" /> Sign Out
              </button>
            </>
          ) : (
            <>
              <div className="p-1" title={`${user.username} (${user.role})`}>
                <img src={`${import.meta.env.BASE_URL}logo.png`} alt="Admin Avatar" className="w-8 h-8 rounded-full object-contain bg-slate-100 dark:bg-white/5 border border-slate-200/60 dark:border-white/10 p-0.5" />
              </div>
              <button
                onClick={() => handleLogout()}
                className="p-2 w-full rounded-xl border border-slate-200/80 dark:border-white/[0.08] text-slate-600 dark:text-slate-400 hover:bg-rose-500/10 hover:text-rose-500 hover:border-rose-500/30 transition flex items-center justify-center"
                title="Sign Out"
                aria-label="Sign Out"
              >
                <IconLogOut className="h-4 w-4" />
              </button>
            </>
          )}
        </div>
      </aside>

      {/* Viewport-Portalled Mobile Slide-Over Sidebar Drawer */}
      {mobileNavOpen &&
        createPortal(
          <div
            ref={mobileNavRef}
            tabIndex={-1}
            className="fixed inset-0 z-[100] lg:hidden flex"
            role="dialog"
            aria-modal="true"
            aria-label="Navigation drawer"
          >
            {/* Backdrop with click-to-close */}
            <div
              aria-hidden="true"
              className="fixed inset-0 bg-black/60 backdrop-blur-xs animate-fade-in-backdrop transition-opacity"
              onMouseDown={() => setMobileNavOpen(false)}
            />

            {/* Slide Drawer */}
            <aside className="glass-surface-overlay relative z-10 w-72 max-w-[85vw] border-r border-slate-200/80 dark:border-white/[0.08] flex flex-col h-full animate-drawer-slide-in">
              <div className="h-14 px-4 border-b border-slate-200/80 dark:border-white/[0.08] flex items-center justify-between shrink-0">
                <div className="flex items-center gap-2.5">
                  <img
                    src={`${import.meta.env.BASE_URL}logo.png`}
                    alt="AniTrack"
                    className="h-8 w-8 object-contain shrink-0 drop-shadow-sm"
                  />
                  <div>
                    <div className="text-sm font-bold leading-none tracking-tight">AniTrack</div>
                    <div className="text-[10px] font-semibold uppercase tracking-wider text-orange-600 dark:text-orange-400 mt-0.5">
                      Enterprise Admin
                    </div>
                  </div>
                </div>
                <button
                  onClick={() => setMobileNavOpen(false)}
                  className="rounded-xl p-2 text-slate-500 hover:text-slate-900 dark:hover:text-white hover:bg-slate-100 dark:hover:bg-white/5 transition"
                  aria-label="Close navigation"
                >
                  <IconX size={16} />
                </button>
              </div>

              <nav className="flex-1 p-3 space-y-1 overflow-y-auto stable-scrollbar-gutter">
                {NAV_ITEMS.filter((item) => canAccessTab(user, item.id)).map((item) => {
                  const Icon = item.icon;
                  const active = activeTab === item.id;
                  return (
                    <button
                      key={item.id}
                      onClick={() => {
                        setActiveTab(item.id);
                        setMobileNavOpen(false);
                      }}
                      className={`w-full flex items-center gap-2.5 rounded-xl px-3 py-2.5 text-xs font-medium transition-all ${
                        active
                          ? 'bg-orange-500/15 text-orange-600 dark:text-orange-400 border border-orange-500/30 font-semibold shadow-xs'
                          : 'text-slate-600 dark:text-slate-300 hover:text-slate-900 dark:hover:text-white hover:bg-slate-100 dark:hover:bg-white/[0.04]'
                      }`}
                    >
                      <Icon
                        size={18}
                        className={`shrink-0 ${
                          active ? 'text-orange-600 dark:text-orange-400' : 'text-slate-400'
                        }`}
                      />
                      <span>{item.label}</span>
                    </button>
                  );
                })}
              </nav>

              <div className="p-3 border-t border-slate-200/80 dark:border-white/[0.08] space-y-2 shrink-0">
                <div className="rounded-xl bg-slate-50 dark:bg-white/[0.03] border border-slate-200/80 dark:border-white/[0.08] px-3 py-2 flex items-center gap-2.5">
                  <img src={`${import.meta.env.BASE_URL}logo.png`} alt="Admin Avatar" className="w-8 h-8 rounded-full object-contain bg-slate-100 dark:bg-white/5 border border-slate-200/60 dark:border-white/10 p-0.5 shrink-0" />
                  <div className="min-w-0 flex-1">
                    <div className="text-xs font-semibold truncate text-slate-800 dark:text-slate-200">
                      {user.username}
                    </div>
                    <div className="text-[10px] font-mono text-orange-600 dark:text-orange-400 uppercase tracking-wider">
                      {user.role}
                    </div>
                  </div>
                </div>
                <button
                  onClick={() => handleLogout()}
                  className="w-full flex items-center justify-center gap-1.5 rounded-xl border border-slate-200/80 dark:border-white/[0.08] py-2 text-xs font-medium text-slate-600 dark:text-slate-400 hover:bg-rose-500/10 hover:text-rose-500 hover:border-rose-500/30 transition"
                >
                  <IconLogOut className="h-3.5 w-3.5" /> Sign Out
                </button>
              </div>
            </aside>
          </div>,
          document.body
        )}

      {/* Main Content Workspace */}
      <div className="flex-1 min-w-0 flex flex-col overflow-x-clip">
        {/* Top Command Header */}
        <header className="glass-surface-overlay h-14 shrink-0 border-b border-slate-200/80 dark:border-white/[0.08] px-3 sm:px-4 lg:px-6 flex items-center justify-between gap-2 sm:gap-3 sticky top-0 z-30">
          <div className="flex items-center gap-2 sm:gap-2.5 lg:hidden min-w-0 max-w-[60vw]">
            <button
              type="button"
              onClick={() => setMobileNavOpen(true)}
              className="app-control-sm w-8 shrink-0 rounded-[10px] border border-slate-200/80 dark:border-white/[0.08] text-slate-600 dark:text-slate-300 hover:text-slate-900 dark:hover:text-white hover:bg-slate-100 dark:hover:bg-white/5 transition flex items-center justify-center cursor-pointer"
              aria-label="Open navigation menu"
            >
              <IconMenu size={16} />
            </button>
            <span className="text-xs font-semibold text-slate-900 dark:text-slate-100 truncate">
              {NAV_ITEMS.find((i) => i.id === activeTab)?.label}
            </span>
          </div>

          <div className="hidden lg:flex items-center gap-2 text-xs text-slate-500 dark:text-slate-400">
            <button
              type="button"
              onClick={toggleSidebar}
              className="app-control-sm w-8 inline-flex items-center justify-center rounded-[10px] border border-slate-200/80 dark:border-white/[0.08] text-slate-500 hover:text-slate-900 dark:hover:text-white hover:bg-slate-100 dark:hover:bg-white/5 transition mr-1 cursor-pointer"
              title={sidebarCollapsed ? "Expand sidebar" : "Collapse sidebar"}
              aria-label={sidebarCollapsed ? "Expand sidebar" : "Collapse sidebar"}
            >
              {sidebarCollapsed ? <IconChevronRight size={14} /> : <IconChevronLeft size={14} />}
            </button>
            <span>Control Plane</span>
            <span>/</span>
            <span className="font-semibold text-slate-900 dark:text-slate-100">
              {NAV_ITEMS.find((i) => i.id === activeTab)?.label}
            </span>
          </div>

          <div className="flex items-center gap-1.5 sm:gap-2">
            <button
              type="button"
              onClick={() => setPaletteOpen(true)}
              className="app-control-sm inline-flex items-center gap-1.5 sm:gap-2 rounded-[10px] border border-slate-200/80 dark:border-white/[0.08] bg-slate-50/80 dark:bg-white/[0.03] px-2.5 sm:px-3 text-xs text-slate-500 dark:text-slate-400 hover:border-orange-500/50 transition cursor-pointer"
              aria-label="Quick Command"
            >
              <IconCommand size={14} className="shrink-0" />
              <span className="hidden sm:inline">Quick Command...</span>
              <kbd className="hidden sm:inline-block rounded-md bg-slate-200/80 dark:bg-white/10 px-1.5 py-0.5 font-mono text-[10px]">
                Ctrl K
              </kbd>
            </button>

            <button
              type="button"
              onClick={toggleQuickThemeMode}
              title="Toggle Light / Dark Theme"
              className="app-control-sm w-8 inline-flex items-center justify-center rounded-[10px] border border-slate-200/80 dark:border-white/[0.08] hover:bg-slate-100 dark:hover:bg-white/5 transition shrink-0 cursor-pointer"
              aria-label="Toggle Theme Mode"
            >
              {isDark ? <IconSun className="h-4 w-4 text-amber-400" /> : <IconMoon className="h-4 w-4 text-orange-500" />}
            </button>

            <button
              type="button"
              onClick={() => setIsCustomizerOpen(true)}
              title="Workspace & Theme Studio"
              className="app-control-sm w-8 inline-flex items-center justify-center rounded-[10px] border border-slate-200/80 dark:border-white/[0.08] hover:bg-slate-100 dark:hover:bg-white/5 text-slate-600 dark:text-slate-300 hover:text-orange-500 dark:hover:text-orange-400 transition shrink-0 cursor-pointer"
              aria-label="Customize Workspace and Theme"
            >
              <IconPalette size={16} />
            </button>
          </div>
        </header>

        {/* Active View */}
        <main
          className={`flex-1 p-4 sm:p-6 lg:p-8 w-full mx-auto transition-[max-width] duration-200 ${
            config.contentWidth === 'full' ? 'max-w-none' : 'max-w-[1600px]'
          }`}
        >
          {visitedTabs.has('overview') && canAccessTab(user, 'overview') && (
            <TabPanelGuard
              tabKey="overview"
              title="Executive Overview"
              active={activeTab === 'overview'}
              retrySeed={tabRetrySeeds.overview ?? 0}
              onRetry={retryTabSection}
            >
              <OverviewPage
                onNavigate={setActiveTab}
                onCreateAnime={() => setCreateOpen(true)}
                onBulkImport={() => setBulkOpen(true)}
                onRepairAssets={handleRepairAssets}
                canWriteCatalog={hasPermission(user, 'catalog:write')}
                canSync={hasPermission(user, 'sync:trigger')}
              />
            </TabPanelGuard>
          )}
          {visitedTabs.has('analytics') && canAccessTab(user, 'analytics') && (
            <TabPanelGuard
              tabKey="analytics"
              title="Analytics & BI"
              active={activeTab === 'analytics'}
              retrySeed={tabRetrySeeds.analytics ?? 0}
              onRetry={retryTabSection}
            >
              <AnalyticsPage
                onToast={pushToast}
                onNavigate={setActiveTab}
              />
            </TabPanelGuard>
          )}
          {visitedTabs.has('catalog') && canAccessTab(user, 'catalog') && (
            <TabPanelGuard
              tabKey="catalog"
              title="Catalog Grid"
              active={activeTab === 'catalog'}
              retrySeed={tabRetrySeeds.catalog ?? 0}
              onRetry={retryTabSection}
            >
              <CatalogPage
                currentUserRole={user.role}
                onInspectAnime={(id) => setInspectAnimeId(id)}
                onCreateAnime={() => setCreateOpen(true)}
                onBulkImport={() => setBulkOpen(true)}
                onRepairAssets={handleRepairAssets}
                onToast={pushToast}
              />
            </TabPanelGuard>
          )}
          {visitedTabs.has('upcoming') && canAccessTab(user, 'upcoming') && (
            <TabPanelGuard
              tabKey="upcoming"
              title="Upcoming & Schedule"
              active={activeTab === 'upcoming'}
              retrySeed={tabRetrySeeds.upcoming ?? 0}
              onRetry={retryTabSection}
            >
              <UpcomingSchedulePage
                currentUserRole={user.role}
                onInspectAnime={(id) => setInspectAnimeId(id)}
                onBulkImport={() => setBulkOpen(true)}
                onToast={pushToast}
              />
            </TabPanelGuard>
          )}
          {visitedTabs.has('discover') && canAccessTab(user, 'discover') && (
            <TabPanelGuard
              tabKey="discover"
              title="Discover Rails & Shelves"
              active={activeTab === 'discover'}
              retrySeed={tabRetrySeeds.discover ?? 0}
              onRetry={retryTabSection}
            >
              <DiscoverCustomizerPage
                onToast={pushToast}
                onNavigate={(tab) => setActiveTab(tab as NavSection)}
              />
            </TabPanelGuard>
          )}
          {visitedTabs.has('curations') && canAccessTab(user, 'curations') && (
            <TabPanelGuard
              tabKey="curations"
              title="Spotlights & Pins"
              active={activeTab === 'curations'}
              retrySeed={tabRetrySeeds.curations ?? 0}
              onRetry={retryTabSection}
            >
              <CurationsPage
                currentUserRole={user.role}
                onToast={pushToast}
                onInspectAnime={(id) => setInspectAnimeId(id)}
                onNavigate={(tab) => setActiveTab(tab as NavSection)}
              />
            </TabPanelGuard>
          )}
          {visitedTabs.has('tournaments') && canAccessTab(user, 'tournaments') && (
            <TabPanelGuard
              tabKey="tournaments"
              title="Tournaments"
              active={activeTab === 'tournaments'}
              retrySeed={tabRetrySeeds.tournaments ?? 0}
              onRetry={retryTabSection}
            >
              <TournamentsConsole
                onToast={pushToast}
                canManage={user.role === 'admin' || user.role === 'super_admin'}
              />
            </TabPanelGuard>
          )}
          {visitedTabs.has('goblin-studio') && canAccessTab(user, 'goblin-studio') && (
            <TabPanelGuard
              tabKey="goblin-studio"
              title="Goblin Studio"
              active={activeTab === 'goblin-studio'}
              retrySeed={tabRetrySeeds['goblin-studio'] ?? 0}
              onRetry={retryTabSection}
            >
              <GoblinStudioPage
                currentUserRole={user.role}
                canWriteFlags={hasPermission(user, 'settings:write')}
                onToast={pushToast}
                onInspectAnime={(id) => setInspectAnimeId(id)}
              />
            </TabPanelGuard>
          )}
          {visitedTabs.has('posts') && canAccessTab(user, 'posts') && (
            <TabPanelGuard
              tabKey="posts"
              title="Feed & Post Studio"
              active={activeTab === 'posts'}
              retrySeed={tabRetrySeeds.posts ?? 0}
              onRetry={retryTabSection}
            >
              <PostsStudioPage
                currentUser={user}
                currentUserRole={user.role}
                onToast={pushToast}
                onNavigate={(tab) => setActiveTab(tab as NavSection)}
              />
            </TabPanelGuard>
          )}
          {visitedTabs.has('content-studio') && canAccessTab(user, 'content-studio') && (
            <TabPanelGuard
              tabKey="content-studio"
              title="Content Studio"
              active={activeTab === 'content-studio'}
              retrySeed={tabRetrySeeds['content-studio'] ?? 0}
              onRetry={retryTabSection}
            >
              <ContentStudioPage
                currentUser={user}
                onToast={pushToast}
                onNavigate={(tab) => setActiveTab(tab as NavSection)}
              />
            </TabPanelGuard>
          )}
          {visitedTabs.has('users') && canAccessTab(user, 'users') && (
            <TabPanelGuard
              tabKey="users"
              title="Users & Permissions"
              active={activeTab === 'users'}
              retrySeed={tabRetrySeeds.users ?? 0}
              onRetry={retryTabSection}
            >
              <UsersRatingsPage
                currentUserId={user.id}
                canManageUsers={hasPermission(user, 'users:manage')}
                onToast={pushToast}
              />
            </TabPanelGuard>
          )}
          {visitedTabs.has('user-analytics') && canAccessTab(user, 'user-analytics') && (
            <TabPanelGuard
              tabKey="user-analytics"
              title="User & Telemetry Analytics"
              active={activeTab === 'user-analytics'}
              retrySeed={tabRetrySeeds['user-analytics'] ?? 0}
              onRetry={retryTabSection}
            >
              <UserAnalyticsPage
                onToast={pushToast}
                onNavigate={(tab) => setActiveTab(tab as NavSection)}
              />
            </TabPanelGuard>
          )}
          {visitedTabs.has('reports') && canAccessTab(user, 'reports') && (
            <TabPanelGuard
              tabKey="reports"
              title="Issue Reports"
              active={activeTab === 'reports'}
              retrySeed={tabRetrySeeds.reports ?? 0}
              onRetry={retryTabSection}
            >
              <ReportsPage
                onToast={pushToast}
                onNavigate={(tab) => setActiveTab(tab as NavSection)}
                onInspectAnime={(id) => setInspectAnimeId(id)}
              />
            </TabPanelGuard>
          )}
          {visitedTabs.has('sync') && canAccessTab(user, 'sync') && (
            <TabPanelGuard
              tabKey="sync"
              title="Sync & Backups"
              active={activeTab === 'sync'}
              retrySeed={tabRetrySeeds.sync ?? 0}
              onRetry={retryTabSection}
            >
              <SyncTelemetryPage onToast={pushToast} />
            </TabPanelGuard>
          )}
          {visitedTabs.has('services') && canAccessTab(user, 'services') && (
            <TabPanelGuard
              tabKey="services"
              title="Services Status"
              active={activeTab === 'services'}
              retrySeed={tabRetrySeeds.services ?? 0}
              onRetry={retryTabSection}
            >
              <ServicesStatusPage
                onToast={pushToast}
                onNavigate={navigateWithSubTab}
                canRunProbes={hasPermission(user, 'settings:write')}
              />
            </TabPanelGuard>
          )}
          {visitedTabs.has('api-telemetry') && canAccessTab(user, 'api-telemetry') && (
            <TabPanelGuard
              tabKey="api-telemetry"
              title="API Gateway Telemetry"
              active={activeTab === 'api-telemetry'}
              retrySeed={tabRetrySeeds['api-telemetry'] ?? 0}
              onRetry={retryTabSection}
            >
              <ApiTelemetryPage
                onToast={pushToast}
                onNavigateToSecurity={() => setActiveTab('security-incidents')}
                initialSearch={telemetryFilterQuery}
              />
            </TabPanelGuard>
          )}
          {visitedTabs.has('security-incidents') && canAccessTab(user, 'security-incidents') && (
            <TabPanelGuard
              tabKey="security-incidents"
              title="Security Incident Flow"
              active={activeTab === 'security-incidents'}
              retrySeed={tabRetrySeeds['security-incidents'] ?? 0}
              onRetry={retryTabSection}
            >
              <SecurityIncidentsPage
                onToast={pushToast}
                onNavigateToTelemetry={(filterQuery) => {
                  setTelemetryFilterQuery(filterQuery || '');
                  setActiveTab('api-telemetry');
                }}
              />
            </TabPanelGuard>
          )}
          {visitedTabs.has('audit') && canAccessTab(user, 'audit') && (
            <TabPanelGuard
              tabKey="audit"
              title="Audit Logs & Telemetry"
              active={activeTab === 'audit'}
              retrySeed={tabRetrySeeds.audit ?? 0}
              onRetry={retryTabSection}
            >
              <AuditPage
                onToast={pushToast}
                onNavigate={(tab) => setActiveTab(tab as NavSection)}
              />
            </TabPanelGuard>
          )}
          {visitedTabs.has('settings') && canAccessTab(user, 'settings') && (
            <TabPanelGuard
              tabKey="settings"
              title="System Settings"
              active={activeTab === 'settings'}
              retrySeed={tabRetrySeeds.settings ?? 0}
              onRetry={retryTabSection}
            >
              <SettingsPage
                currentUser={user}
                onToast={pushToast}
                onNavigate={(tab) => setActiveTab(tab as NavSection)}
                requestedSubTab={settingsSubTabRequest}
              />
            </TabPanelGuard>
          )}
        </main>
      </div>

      {/* Overlays & Global Modals */}
      <CommandPalette
        open={paletteOpen}
        onOpenChange={setPaletteOpen}
        onNavigate={(tab) => {
          if (canAccessTab(user, tab)) setActiveTab(tab);
        }}
        onToggleTheme={toggleQuickThemeMode}
        onOpenCustomizer={() => setIsCustomizerOpen(true)}
        isDark={isDark}
        onCreateAnime={() => setCreateOpen(true)}
        onBulkImport={() => setBulkOpen(true)}
        onTriggerSync={() => handleTriggerSync('all')}
        onRepairAssets={handleRepairAssets}
      />

      <ThemeCustomizerModal
        open={isCustomizerOpen}
        onClose={() => setIsCustomizerOpen(false)}
        onToast={pushToast}
      />

      <React.Suspense fallback={null}>
        <AnimeInspectorDrawer
          animeId={inspectAnimeId}
          onClose={() => setInspectAnimeId(null)}
          onToast={pushToast}
        />

        <CreateAnimeModal
          open={createOpen}
          onClose={() => setCreateOpen(false)}
          onToast={pushToast}
        />

        <BulkImportModal
          open={bulkOpen}
          onClose={() => setBulkOpen(false)}
          onToast={pushToast}
        />

        <CatalogReverifyModal
          open={reverifyOpen}
          onClose={() => setReverifyOpen(false)}
          onOpen={() => setReverifyOpen(true)}
          onToast={(msg, type) => pushToast(msg, type === 'error' ? 'err' : 'ok')}
        />
      </React.Suspense>

      {/* Toast Stack */}
      <div
        aria-live="polite"
        aria-relevant="additions text"
        className="fixed bottom-4 right-4 z-50 flex flex-col gap-2 max-w-sm pointer-events-none"
      >
        {toasts.map((t) => (
          <div
            key={t.id}
            role={t.tone === 'err' ? 'alert' : 'status'}
            onClick={() => removeToast(t.id)}
            className={`pointer-events-auto flex items-center justify-between gap-3 rounded-xl border px-3.5 py-2.5 text-xs font-medium shadow-xl backdrop-blur transition-all duration-200 cursor-pointer animate-toast-enter gpu-layer hover:opacity-90 ${
              t.tone === 'ok'
                ? 'border-emerald-500/30 bg-[#0f141f]/95 text-emerald-300'
                : 'border-rose-500/30 bg-[#0f141f]/95 text-rose-300'
            }`}
            title="Click to dismiss"
          >
            <div className="flex items-center gap-2 min-w-0">
              {t.tone === 'ok' ? (
                <IconCheckCircle className="h-4 w-4 shrink-0 text-emerald-400" />
              ) : (
                <IconXCircle className="h-4 w-4 shrink-0 text-rose-400" />
              )}
              <span className="truncate">{t.msg}</span>
            </div>
            <button
              type="button"
              onClick={(e) => {
                e.stopPropagation();
                removeToast(t.id);
              }}
              className="p-1 -mr-1 rounded hover:bg-white/10 text-slate-400 hover:text-white transition shrink-0 cursor-pointer"
              title="Dismiss notification"
              aria-label="Dismiss notification"
            >
              <IconX className="h-3 w-3" />
            </button>
          </div>
        ))}
      </div>
    </div>
  );
};

export function App() {
  return (
    <AdminErrorBoundary>
      <QueryClientProvider client={queryClient}>
        <ThemeCustomizerProvider>
          <ConfirmProvider>
            <ServerOfflineBanner />
            <AdminShell />
          </ConfirmProvider>
        </ThemeCustomizerProvider>
      </QueryClientProvider>
    </AdminErrorBoundary>
  );
}

export default App;
