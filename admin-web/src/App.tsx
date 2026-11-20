import React, { useEffect, useState, useCallback } from 'react';
import { QueryClient, QueryClientProvider } from '@tanstack/react-query';
import {
  Menu,
  X,
} from 'lucide-react';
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
  IconFlag,
  IconSettings,
  IconTarget,
} from './components/MinimalistIcons';
import {
  adminApi,
  fetchCurrentAdmin,
  getStoredToken,
  setStoredToken,
  isTokenExpired,
  setOnUnauthorizedHandler,
} from './lib/api';
import type { UserProfile } from './types/admin';
import { CommandPalette, type NavSection } from './components/CommandPalette';
import { AnimeInspectorDrawer } from './components/AnimeInspectorDrawer';
import { BulkImportModal, CreateAnimeModal } from './components/CatalogModals';
import { AdminErrorBoundary } from './components/AdminErrorBoundary';
import { ServerOfflineBanner } from './components/ServerOfflineBanner';
import { LoginPage } from './pages/LoginPage';
import { OverviewPage } from './pages/OverviewPage';
import { AnalyticsPage } from './pages/AnalyticsPage';
import { CatalogPage } from './pages/CatalogPage';
import { DiscoverCustomizerPage } from './pages/DiscoverCustomizerPage';
import { CurationsPage } from './pages/CurationsPage';
import { UsersRatingsPage } from './pages/UsersRatingsPage';
import { UserAnalyticsPage } from './pages/UserAnalyticsPage';
import { SyncTelemetryPage } from './pages/SyncTelemetryPage';
import { AuditPage } from './pages/AuditPage';
import { SettingsPage } from './pages/SettingsPage';
import { PostsStudioPage } from './pages/PostsStudioPage';
import { ReportsPage } from './pages/ReportsPage';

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
  { id: 'discover', label: 'Discover Rails & Shelves', icon: IconSliders },
  { id: 'curations', label: 'Spotlights & Pins', icon: IconSpotlights },
  { id: 'posts', label: 'Feed & Post Studio', icon: IconPosts },
  { id: 'users', label: 'Users & Permissions', icon: IconUsers },
  { id: 'user-analytics', label: 'User & Telemetry Analytics', icon: IconTarget },
  { id: 'reports', label: 'Issue Reports', icon: IconFlag },
  { id: 'sync', label: 'Sync & Backups', icon: IconSync },
  { id: 'audit', label: 'Audit Logs & Telemetry', icon: IconAudit },
  { id: 'settings', label: 'System Settings', icon: IconSettings },
];

const VALID_TABS: NavSection[] = [
  'overview',
  'analytics',
  'catalog',
  'discover',
  'curations',
  'posts',
  'users',
  'user-analytics',
  'reports',
  'sync',
  'audit',
  'settings',
];

function getInitialTab(): NavSection {
  const hash = window.location.hash.replace('#', '') as NavSection;
  if (VALID_TABS.includes(hash)) return hash;
  const saved = localStorage.getItem('anitrack_admin_active_tab') as NavSection;
  if (VALID_TABS.includes(saved)) return saved;
  return 'overview';
}

const AdminShell: React.FC = () => {
  const [user, setUser] = useState<UserProfile | null>(null);
  const [booting, setBooting] = useState(true);
  const [activeTab, setActiveTabState] = useState<NavSection>(getInitialTab);

  const setActiveTab = useCallback((tab: NavSection) => {
    setActiveTabState(tab);
    if (window.location.hash.replace('#', '') !== tab) {
      window.location.hash = tab;
    }
    localStorage.setItem('anitrack_admin_active_tab', tab);
  }, []);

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
  const [mobileNavOpen, setMobileNavOpen] = useState(false);
  const [inspectAnimeId, setInspectAnimeId] = useState<number | null>(null);
  const [createOpen, setCreateOpen] = useState(false);
  const [bulkOpen, setBulkOpen] = useState(false);
  const [toasts, setToasts] = useState<ToastItem[]>([]);
  const [isDark, setIsDark] = useState(() => {
    const saved = localStorage.getItem('anitrack_admin_theme');
    return saved ? saved === 'dark' : true;
  });

  useEffect(() => {
    const root = document.documentElement;
    const meta = document.querySelector('meta[name="color-scheme"]');
    if (isDark) {
      root.classList.add('dark');
      if (meta) meta.setAttribute('content', 'dark');
    } else {
      root.classList.remove('dark');
      if (meta) meta.setAttribute('content', 'light');
    }
    localStorage.setItem('anitrack_admin_theme', isDark ? 'dark' : 'light');
  }, [isDark]);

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
      setStoredToken(null);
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

    // 2. Validate current stored token
    const token = getStoredToken();
    if (!token || isTokenExpired(token)) {
      if (token) setStoredToken(null);
      setBooting(false);
      return;
    }

    fetchCurrentAdmin()
      .then((u) => setUser(u))
      .catch(() => {
        setStoredToken(null);
        setUser(null);
      })
      .finally(() => setBooting(false));

    // 3. Proactive session expiration check on visibility change (tab focus)
    const onVisibilityChange = () => {
      if (document.visibilityState === 'visible') {
        const currentToken = getStoredToken();
        if (currentToken && isTokenExpired(currentToken)) {
          handleLogout('Your session has expired. Please sign in again.');
        }
      }
    };

    // 4. Periodic background session expiration check (every 30 seconds)
    const interval = setInterval(() => {
      const currentToken = getStoredToken();
      if (currentToken && isTokenExpired(currentToken)) {
        handleLogout('Your session has expired. Please sign in again.');
      }
    }, 30000);

    document.addEventListener('visibilitychange', onVisibilityChange);

    return () => {
      unbind();
      document.removeEventListener('visibilitychange', onVisibilityChange);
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

  const handleRepairAssets = async () => {
    try {
      const res = await adminApi.repairMissingAssets(15);
      queryClient.invalidateQueries({ queryKey: ['admin-analytics-overview'] });
      queryClient.invalidateQueries({ queryKey: ['admin-catalog'] });
      pushToast(`Asset repair scanned ${res.scanned} titles, healed ${res.repaired}.`);
    } catch {
      pushToast('Asset repair request failed', 'err');
    }
  };

  if (booting) {
    return (
      <div className="min-h-screen bg-slate-50 dark:bg-[#090d14] flex items-center justify-center text-sm text-slate-400">
        Initializing AniTrack Control Plane...
      </div>
    );
  }

  if (!user) {
    return <LoginPage onSuccess={(u) => setUser(u)} />;
  }

  return (
    <div className="min-h-screen bg-slate-50 dark:bg-[#090d14] text-slate-900 dark:text-slate-100 flex">
      {/* Persistent Left Sidebar */}
      <aside className="w-60 shrink-0 border-r border-slate-200/80 dark:border-white/[0.08] bg-white dark:bg-[#0f141f] hidden md:flex flex-col sticky top-0 h-screen z-30">
        <div className="h-14 px-4 border-b border-slate-200/80 dark:border-white/[0.08] flex items-center gap-2.5">
          <div className="h-8 w-8 rounded-xl bg-gradient-to-br from-orange-500 to-orange-600 text-white flex items-center justify-center shadow-sm shadow-orange-500/25">
            <span className="font-black text-xs tracking-tighter">AT</span>
          </div>
          <div>
            <div className="text-sm font-bold leading-none tracking-tight">AniTrack</div>
            <div className="text-[10px] font-semibold uppercase tracking-wider text-orange-600 dark:text-orange-400 mt-0.5">
              Enterprise Admin
            </div>
          </div>
        </div>

        <nav className="flex-1 p-3 space-y-1 overflow-y-auto">
          {NAV_ITEMS.map((item) => {
            const Icon = item.icon;
            const active = activeTab === item.id;
            return (
              <button
                key={item.id}
                onClick={() => setActiveTab(item.id)}
                className={`w-full flex items-center gap-2.5 rounded-xl px-3 py-2 text-xs font-medium transition-all ${
                  active
                    ? 'bg-orange-500/15 text-orange-600 dark:text-orange-400 border border-orange-500/30 font-semibold shadow-xs'
                    : 'text-slate-600 dark:text-slate-300 hover:text-slate-900 dark:hover:text-white hover:bg-slate-100 dark:hover:bg-white/[0.04]'
                }`}
              >
                <Icon size={16} className={`shrink-0 ${active ? 'text-orange-600 dark:text-orange-400' : 'text-slate-400'}`} />
                <span>{item.label}</span>
              </button>
            );
          })}
        </nav>

        <div className="p-3 border-t border-slate-200/80 dark:border-white/[0.08] space-y-2">
          <div className="rounded-xl bg-slate-50 dark:bg-white/[0.03] border border-slate-200/80 dark:border-white/[0.08] px-3 py-2">
            <div className="text-xs font-semibold truncate text-slate-800 dark:text-slate-200">{user.username}</div>
            <div className="text-[10px] font-mono text-orange-600 dark:text-orange-400 uppercase tracking-wider">{user.role}</div>
          </div>
          <button
            onClick={() => handleLogout()}
            className="w-full flex items-center justify-center gap-1.5 rounded-xl border border-slate-200/80 dark:border-white/[0.08] py-1.5 text-xs font-medium text-slate-600 dark:text-slate-400 hover:bg-rose-500/10 hover:text-rose-500 hover:border-rose-500/30 transition"
          >
            <IconLogOut className="h-3.5 w-3.5" /> Sign Out
          </button>
        </div>
      </aside>

      {/* Mobile Slide-Over Sidebar Drawer */}
      {mobileNavOpen && (
        <div className="fixed inset-0 z-40 md:hidden flex">
          <div
            className="fixed inset-0 bg-black/60 backdrop-blur-xs"
            onClick={() => setMobileNavOpen(false)}
          />
          <aside className="relative z-10 w-64 max-w-[80vw] bg-white dark:bg-[#0f141f] border-r border-slate-200/80 dark:border-white/[0.08] flex flex-col h-full">
            <div className="h-14 px-4 border-b border-slate-200/80 dark:border-white/[0.08] flex items-center justify-between">
              <div className="flex items-center gap-2.5">
                <div className="h-8 w-8 rounded-xl bg-gradient-to-br from-orange-500 to-orange-600 text-white flex items-center justify-center shadow-sm">
                  <span className="font-black text-xs tracking-tighter">AT</span>
                </div>
                <div className="text-sm font-bold leading-none">AniTrack Admin</div>
              </div>
              <button
                onClick={() => setMobileNavOpen(false)}
                className="rounded-lg p-1.5 text-slate-500 hover:bg-slate-100 dark:hover:bg-white/5"
                aria-label="Close navigation"
              >
                <X className="h-4 w-4" />
              </button>
            </div>
            <nav className="flex-1 p-3 space-y-1 overflow-y-auto">
              {NAV_ITEMS.map((item) => {
                const Icon = item.icon;
                const active = activeTab === item.id;
                return (
                  <button
                    key={item.id}
                    onClick={() => {
                      setActiveTab(item.id);
                      setMobileNavOpen(false);
                    }}
                    className={`w-full flex items-center gap-2.5 rounded-xl px-3 py-2 text-xs font-medium transition ${
                      active
                        ? 'bg-orange-500/15 text-orange-600 dark:text-orange-400 border border-orange-500/30 font-semibold shadow-xs'
                        : 'text-slate-600 dark:text-slate-300 hover:text-slate-900 dark:hover:text-white hover:bg-slate-100 dark:hover:bg-white/5'
                    }`}
                  >
                    <Icon size={16} className={`shrink-0 ${active ? 'text-orange-600 dark:text-orange-400' : 'text-slate-400'}`} />
                    <span>{item.label}</span>
                  </button>
                );
              })}
            </nav>
            <div className="p-3 border-t border-slate-200/80 dark:border-white/[0.08] space-y-2">
              <div className="rounded-xl bg-slate-50 dark:bg-white/[0.03] border border-slate-200/80 dark:border-white/[0.08] px-3 py-2">
                <div className="text-xs font-semibold truncate text-slate-800 dark:text-slate-200">{user.username}</div>
                <div className="text-[10px] font-mono text-orange-600 dark:text-orange-400 uppercase">{user.role}</div>
              </div>
              <button
                onClick={() => handleLogout()}
                className="w-full flex items-center justify-center gap-1.5 rounded-xl border border-slate-200/80 dark:border-white/[0.08] py-1.5 text-xs font-medium text-slate-600 dark:text-slate-400 hover:bg-rose-500/10 hover:text-rose-500 transition"
              >
                <IconLogOut className="h-3.5 w-3.5" /> Sign Out
              </button>
            </div>
          </aside>
        </div>
      )}

      {/* Main Content Workspace */}
      <div className="flex-1 min-w-0 flex flex-col overflow-x-hidden">
        {/* Top Command Header */}
        <header className="h-14 shrink-0 border-b border-slate-200/80 dark:border-white/[0.08] bg-white/90 dark:bg-[#0f141f]/90 backdrop-blur-md px-3 sm:px-4 lg:px-6 flex items-center justify-between gap-2 sm:gap-3 sticky top-0 z-20">
          <div className="flex items-center gap-2 sm:gap-2.5 md:hidden min-w-0 max-w-[60vw]">
            <button
              onClick={() => setMobileNavOpen(true)}
              className="shrink-0 rounded-xl border border-slate-200/80 dark:border-white/[0.08] p-1.5 hover:bg-slate-100 dark:hover:bg-white/5 transition"
              aria-label="Open menu"
            >
              <Menu className="h-4 w-4" />
            </button>
            <span className="text-xs font-semibold text-slate-900 dark:text-slate-100 truncate">
              {NAV_ITEMS.find((i) => i.id === activeTab)?.label}
            </span>
          </div>

          <div className="hidden md:flex items-center gap-2 text-xs text-slate-500 dark:text-slate-400">
            <span>Control Plane</span>
            <span>/</span>
            <span className="font-semibold text-slate-900 dark:text-slate-100">
              {NAV_ITEMS.find((i) => i.id === activeTab)?.label}
            </span>
          </div>

          <div className="flex items-center gap-1.5 sm:gap-2">
            <button
              onClick={() => setPaletteOpen(true)}
              className="inline-flex items-center gap-1.5 sm:gap-2 rounded-xl border border-slate-200/80 dark:border-white/[0.08] bg-slate-50 dark:bg-white/[0.03] px-2.5 sm:px-3 py-1.5 text-xs text-slate-500 dark:text-slate-400 hover:border-orange-500/50 transition"
              aria-label="Quick Command"
            >
              <IconCommand size={14} className="shrink-0" />
              <span className="hidden sm:inline">Quick Command...</span>
              <kbd className="hidden sm:inline-block rounded-md bg-slate-200/80 dark:bg-white/10 px-1.5 py-0.5 font-mono text-[10px]">
                Ctrl K
              </kbd>
            </button>

            <button
              onClick={() => setIsDark((d) => !d)}
              title="Toggle Light / Dark Theme"
              className="rounded-xl border border-slate-200/80 dark:border-white/[0.08] p-1.5 hover:bg-slate-100 dark:hover:bg-white/5 transition shrink-0"
            >
              {isDark ? <IconSun className="h-4 w-4 text-amber-400" /> : <IconMoon className="h-4 w-4 text-orange-500" />}
            </button>
          </div>
        </header>

        {/* Active View */}
        <main
          key={activeTab}
          className="flex-1 p-3 sm:p-4 lg:p-6 max-w-[1600px] w-full mx-auto animate-page-enter gpu-layer"
        >
          <AdminErrorBoundary fallbackTitle="Section Error">
            {activeTab === 'overview' && (
              <OverviewPage
                onNavigate={setActiveTab}
                onCreateAnime={() => setCreateOpen(true)}
                onBulkImport={() => setBulkOpen(true)}
                onRepairAssets={handleRepairAssets}
              />
            )}
            {activeTab === 'analytics' && (
              <AnalyticsPage
                onToast={pushToast}
                onNavigate={setActiveTab}
              />
            )}
            {activeTab === 'catalog' && (
              <CatalogPage
                onInspectAnime={(id) => setInspectAnimeId(id)}
                onCreateAnime={() => setCreateOpen(true)}
                onBulkImport={() => setBulkOpen(true)}
                onRepairAssets={handleRepairAssets}
                onToast={pushToast}
              />
            )}
            {activeTab === 'discover' && (
              <DiscoverCustomizerPage
                onToast={pushToast}
                onNavigate={(tab) => setActiveTab(tab as NavSection)}
              />
            )}
            {activeTab === 'curations' && (
              <CurationsPage
                onToast={pushToast}
                onInspectAnime={(id) => setInspectAnimeId(id)}
                onNavigate={(tab) => setActiveTab(tab as NavSection)}
              />
            )}
            {activeTab === 'posts' && (
              <PostsStudioPage
                onToast={pushToast}
                onNavigate={(tab) => setActiveTab(tab as NavSection)}
              />
            )}
            {activeTab === 'users' && (
              <UsersRatingsPage currentUserId={user.id} onToast={pushToast} />
            )}
            {activeTab === 'user-analytics' && (
              <UserAnalyticsPage
                onToast={pushToast}
                onNavigate={(tab) => setActiveTab(tab as NavSection)}
              />
            )}
            {activeTab === 'reports' && (
              <ReportsPage
                onToast={pushToast}
                onNavigate={(tab) => setActiveTab(tab as NavSection)}
              />
            )}
            {activeTab === 'sync' && <SyncTelemetryPage onToast={pushToast} />}
            {activeTab === 'audit' && (
              <AuditPage
                onToast={pushToast}
                onNavigate={(tab) => setActiveTab(tab as NavSection)}
              />
            )}
            {activeTab === 'settings' && (
              <SettingsPage
                onToast={pushToast}
                onNavigate={(tab) => setActiveTab(tab as NavSection)}
              />
            )}
          </AdminErrorBoundary>
        </main>
      </div>

      {/* Overlays & Global Modals */}
      <CommandPalette
        open={paletteOpen}
        onOpenChange={setPaletteOpen}
        onNavigate={setActiveTab}
        onToggleTheme={() => setIsDark((d) => !d)}
        isDark={isDark}
        onCreateAnime={() => setCreateOpen(true)}
        onBulkImport={() => setBulkOpen(true)}
        onTriggerSync={() => handleTriggerSync('all')}
        onRepairAssets={handleRepairAssets}
      />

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

      {/* Toast Stack */}
      <div className="fixed bottom-4 right-4 z-50 flex flex-col gap-2 max-w-sm pointer-events-none">
        {toasts.map((t) => (
          <div
            key={t.id}
            role="status"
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
        <ServerOfflineBanner />
        <AdminShell />
      </QueryClientProvider>
    </AdminErrorBoundary>
  );
}

export default App;
