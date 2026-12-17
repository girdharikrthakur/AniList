import { useRef } from 'react';
import { Command } from 'cmdk';
import { useDialogAccessibility } from '../hooks/useDialogAccessibility';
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
  IconPlus,
  IconUpload,
  IconRefresh,
  IconWrench,
  IconSun,
  IconMoon,
  IconSettings,
  IconTarget,
  IconFlag,
  IconContentStudio,
  IconActivity,
  IconShield,
  IconPalette,
  IconServer,
  IconTrophy,
  IconCalendar,
  IconGoblinCrest,
} from './MinimalistIcons';

export type NavSection =
  | 'overview'
  | 'analytics'
  | 'catalog'
  | 'upcoming'
  | 'discover'
  | 'curations'
  | 'goblin-studio'
  | 'tournaments'
  | 'posts'
  | 'content-studio'
  | 'users'
  | 'user-analytics'
  | 'reports'
  | 'sync'
  | 'services'
  | 'api-telemetry'
  | 'security-incidents'
  | 'audit'
  | 'settings';

interface CommandPaletteProps {
  open: boolean;
  onOpenChange: (open: boolean) => void;
  onNavigate: (section: NavSection) => void;
  onToggleTheme: () => void;
  isDark: boolean;
  onOpenCustomizer?: () => void;
  onCreateAnime: () => void;
  onBulkImport: () => void;
  onTriggerSync: () => void;
  onRepairAssets: () => void;
}

export function CommandPalette({
  open,
  onOpenChange,
  onNavigate,
  onToggleTheme,
  isDark,
  onOpenCustomizer,
  onCreateAnime,
  onBulkImport,
  onTriggerSync,
  onRepairAssets,
}: CommandPaletteProps) {
  const paletteRef = useRef<HTMLDivElement>(null);
  useDialogAccessibility({
    isOpen: open,
    onClose: () => onOpenChange(false),
    containerRef: paletteRef,
  });

  if (!open) return null;

  const run = (fn: () => void) => {
    onOpenChange(false);
    fn();
  };

  return (
    <div
      ref={paletteRef}
      role="dialog"
      aria-modal="true"
      aria-label="Command palette"
      tabIndex={-1}
      className="fixed inset-0 z-50 flex items-start justify-center bg-black/60 backdrop-blur-sm pt-[14vh] px-4 animate-modal-backdrop gpu-layer"
      onMouseDown={(e) => {
        if (e.target === e.currentTarget) onOpenChange(false);
      }}
    >
      <div
        className="glass-surface-overlay w-full max-w-xl overflow-hidden rounded-xl border border-slate-200/80 dark:border-white/[0.08] animate-modal-dialog gpu-layer"
      >
        <Command label="Command Palette" className="flex flex-col">
          <div className="flex items-center border-b border-slate-200/80 dark:border-white/[0.08] px-3">
            <Command.Input
              aria-label="Command palette search"
              autoFocus
              placeholder="Jump to module, run action, or toggle theme..."
              className="w-full bg-transparent py-3.5 text-sm text-slate-900 dark:text-slate-100 placeholder:text-slate-400 focus:outline-none"
            />
            <kbd className="rounded border border-slate-200 dark:border-white/10 px-1.5 py-0.5 font-mono text-[10px] text-slate-400">
              ESC
            </kbd>
          </div>
          <Command.List className="max-h-80 overflow-y-auto p-2 text-sm">
            <Command.Empty className="py-8 text-center text-xs text-slate-400">
              No matching commands found.
            </Command.Empty>

            <Command.Group
              heading="Navigation"
              className="px-2 py-1.5 text-[11px] font-semibold uppercase tracking-wider text-slate-400"
            >
              <Item
                icon={<IconDashboard className="h-4 w-4 text-orange-500" />}
                label="Executive Overview"
                onSelect={() => run(() => onNavigate('overview'))}
              />
              <Item
                icon={<IconAnalytics className="h-4 w-4 text-orange-500" />}
                label="Analytics & Behavioral Telemetry"
                onSelect={() => run(() => onNavigate('analytics'))}
              />
              <Item
                icon={<IconCatalog className="h-4 w-4 text-orange-500" />}
                label="Catalog & Metadata Studio"
                onSelect={() => run(() => onNavigate('catalog'))}
              />
              <Item
                icon={<IconCalendar className="h-4 w-4 text-orange-500" />}
                label="Upcoming Anime & Weekly Schedule"
                onSelect={() => run(() => onNavigate('upcoming'))}
              />
              <Item
                icon={<IconSliders className="h-4 w-4 text-orange-500" />}
                label="Discover Rails & Category Shelves"
                onSelect={() => run(() => onNavigate('discover'))}
              />
              <Item
                icon={<IconSpotlights className="h-4 w-4 text-orange-500" />}
                label="Editorial Curations (Hero & Podium)"
                onSelect={() => run(() => onNavigate('curations'))}
              />
              <Item
                icon={<IconGoblinCrest className="h-4 w-4 text-emerald-500" />}
                label="Goblin List & Conspiracy Studio"
                onSelect={() => run(() => onNavigate('goblin-studio'))}
              />
              <Item
                icon={<IconTrophy className="h-4 w-4 text-orange-500" />}
                label="Community Tournaments (Admin Only)"
                onSelect={() => run(() => onNavigate('tournaments'))}
              />
              <Item
                icon={<IconPosts className="h-4 w-4 text-orange-500" />}
                label="News Feed & Rich Post Studio"
                onSelect={() => run(() => onNavigate('posts'))}
              />
              <Item
                icon={<IconContentStudio className="h-4 w-4 text-orange-500" />}
                label="Content Studio (AI Growth & Production)"
                onSelect={() => run(() => onNavigate('content-studio'))}
              />
              <Item
                icon={<IconUsers className="h-4 w-4 text-orange-500" />}
                label="Users & RBAC Permissions"
                onSelect={() => run(() => onNavigate('users'))}
              />
              <Item
                icon={<IconTarget className="h-4 w-4 text-orange-500" />}
                label="User Behavioral Analytics & Intelligence"
                onSelect={() => run(() => onNavigate('user-analytics'))}
              />
              <Item
                icon={<IconFlag className="h-4 w-4 text-rose-500" />}
                label="Issue & Feedback Reports"
                onSelect={() => run(() => onNavigate('reports'))}
              />
              <Item
                icon={<IconSync className="h-4 w-4 text-orange-500" />}
                label="Sync Pipeline & Backups"
                onSelect={() => run(() => onNavigate('sync'))}
              />
              <Item
                icon={<IconServer className="h-4 w-4 text-emerald-500" />}
                label="Services & Runtime Status"
                onSelect={() => run(() => onNavigate('services'))}
              />
              <Item
                icon={<IconActivity className="h-4 w-4 text-indigo-500" />}
                label="API Gateway Telemetry & Performance"
                onSelect={() => run(() => onNavigate('api-telemetry'))}
              />
              <Item
                icon={<IconShield className="h-4 w-4 text-rose-500" />}
                label="Security Incident Flow & Threat Intelligence"
                onSelect={() => run(() => onNavigate('security-incidents'))}
              />
              <Item
                icon={<IconAudit className="h-4 w-4 text-orange-500" />}
                label="Audit Trail & Server Telemetry"
                onSelect={() => run(() => onNavigate('audit'))}
              />
              <Item
                icon={<IconSettings className="h-4 w-4 text-orange-500" />}
                label="System Settings & Remote Config"
                onSelect={() => run(() => onNavigate('settings'))}
              />
            </Command.Group>

            <Command.Separator className="my-1.5 h-px bg-slate-200/80 dark:bg-white/[0.08]" />

            <Command.Group
              heading="Quick Actions"
              className="px-2 py-1.5 text-[11px] font-semibold uppercase tracking-wider text-slate-400"
            >
              <Item
                icon={<IconPlus className="h-4 w-4 text-orange-500" />}
                label="Create Custom Anime"
                onSelect={() => run(onCreateAnime)}
              />
              <Item
                icon={<IconUpload className="h-4 w-4 text-orange-500" />}
                label="Bulk Import from AniList IDs"
                onSelect={() => run(onBulkImport)}
              />
              <Item
                icon={<IconRefresh className="h-4 w-4 text-emerald-500" />}
                label="Trigger Full Background Sync"
                onSelect={() => run(onTriggerSync)}
              />
              <Item
                icon={<IconWrench className="h-4 w-4 text-sky-500" />}
                label="Scan & Repair Missing Artwork"
                onSelect={() => run(onRepairAssets)}
              />
              <Item
                icon={isDark ? <IconSun className="h-4 w-4 text-amber-400" /> : <IconMoon className="h-4 w-4 text-orange-500" />}
                label={`Switch to ${isDark ? 'Light' : 'Dark'} Theme`}
                onSelect={() => run(onToggleTheme)}
              />
              {onOpenCustomizer && (
                <Item
                  icon={<IconPalette className="h-4 w-4 text-orange-500" />}
                  label="Customize Workspace, Colors & Density..."
                  onSelect={() => run(onOpenCustomizer)}
                />
              )}
            </Command.Group>
          </Command.List>
        </Command>
      </div>
    </div>
  );
}

function Item({
  icon,
  label,
  onSelect,
}: {
  icon: React.ReactNode;
  label: string;
  onSelect: () => void;
}) {
  return (
    <Command.Item
      onSelect={onSelect}
      className="flex cursor-pointer items-center gap-2.5 rounded-lg px-2.5 py-2 text-slate-700 dark:text-slate-200 aria-selected:bg-orange-500/15 aria-selected:text-orange-600 dark:aria-selected:text-orange-400 transition"
    >
      {icon}
      <span className="font-medium">{label}</span>
    </Command.Item>
  );
}
