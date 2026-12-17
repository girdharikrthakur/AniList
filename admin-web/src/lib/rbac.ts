import type { NavSection } from '../components/CommandPalette';
import type { UserProfile } from '../types/admin';

export const ROLE_DEFAULT_PERMISSIONS: Record<string, readonly string[]> = {
  user: [],
  analyst: ['analytics:read'],
  moderator: ['analytics:read', 'posts:moderate', 'reports:manage'],
  catalog_editor: [
    'analytics:read',
    'catalog:write',
    'curations:write',
    'posts:publish',
    'sync:trigger',
  ],
  admin: [
    'analytics:read',
    'catalog:write',
    'curations:write',
    'posts:publish',
    'posts:moderate',
    'reports:manage',
    'sync:trigger',
    'settings:read',
  ],
  super_admin: [
    'catalog:write',
    'curations:write',
    'posts:publish',
    'posts:moderate',
    'users:manage',
    'analytics:read',
    'sync:trigger',
    'settings:read',
    'settings:write',
    'backups:create',
    'reports:manage',
  ],
};

export function hasRole(user: UserProfile | null | undefined, roles: readonly string[]): boolean {
  if (!user) return false;
  if (user.role === 'super_admin' && !roles.includes('super_admin_only')) return true;
  return roles.includes(user.role);
}

export function isAdminOrSuper(user: UserProfile | null | undefined): boolean {
  return Boolean(user && (user.role === 'admin' || user.role === 'super_admin'));
}

export function getEffectivePermissions(user: UserProfile | null | undefined): string[] {
  if (!user) return [];
  if (user.role === 'super_admin') {
    return [...ROLE_DEFAULT_PERMISSIONS.super_admin];
  }
  if (Array.isArray(user.permissions)) {
    return user.permissions;
  }
  return [...(ROLE_DEFAULT_PERMISSIONS[user.role] ?? [])];
}

export function hasPermission(user: UserProfile | null | undefined, permission: string): boolean {
  if (!user) return false;
  if (user.role === 'super_admin') return true;
  return getEffectivePermissions(user).includes(permission);
}

export function hasAnyPermission(user: UserProfile | null | undefined, permissions: readonly string[]): boolean {
  if (!user) return false;
  if (user.role === 'super_admin') return true;
  const effective = getEffectivePermissions(user);
  return permissions.some((p) => effective.includes(p));
}

export function canAccessTab(user: UserProfile | null | undefined, tab: NavSection): boolean {
  if (!user) return false;
  if (user.role === 'super_admin') return true;

  switch (tab) {
    case 'overview':
    case 'analytics':
    case 'user-analytics':
    case 'api-telemetry':
      return hasPermission(user, 'analytics:read');
    case 'catalog':
    case 'upcoming':
      return hasPermission(user, 'catalog:write');
    case 'discover':
    case 'curations':
    case 'goblin-studio':
      return hasPermission(user, 'curations:write');
    // Backend /admin/tournaments* strictly requires admin or super_admin
    case 'tournaments':
      return isAdminOrSuper(user);
    case 'posts':
      return hasAnyPermission(user, ['posts:publish', 'posts:moderate']);
    case 'content-studio':
      return hasAnyPermission(user, ['catalog:write', 'posts:publish']);
    case 'users':
      return hasPermission(user, 'users:manage');
    case 'reports':
      return hasPermission(user, 'reports:manage');
    case 'sync':
      return hasAnyPermission(user, ['sync:trigger', 'backups:create']);
    // Backend /admin/security/incidents* and /admin/audit-logs strictly require admin or super_admin
    case 'security-incidents':
    case 'audit':
      return isAdminOrSuper(user);
    case 'services':
    case 'settings':
      return hasAnyPermission(user, ['settings:read', 'settings:write']);
    default:
      return false;
  }
}
