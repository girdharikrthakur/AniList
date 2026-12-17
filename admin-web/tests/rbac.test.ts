import test from 'node:test';
import assert from 'node:assert/strict';
import fs from 'node:fs';
import path from 'node:path';
import { fileURLToPath } from 'node:url';

import {
  ROLE_DEFAULT_PERMISSIONS,
  canAccessTab,
  getEffectivePermissions,
  hasAnyPermission,
  hasPermission,
  hasRole,
  isAdminOrSuper,
} from '../src/lib/rbac.ts';

function makeUser(overrides: Record<string, unknown> = {}) {
  return {
    id: 1,
    email: 'staff@anitrack.local',
    username: 'staff',
    role: 'moderator',
    is_active: true,
    is_verified: true,
    created_at: '2026-01-01T00:00:00Z',
    ...overrides,
  } as any;
}

test('explicit empty custom permissions override role defaults without leaking privileges', () => {
  const restrictedAdmin = makeUser({ role: 'admin', permissions: [] });
  assert.deepEqual(getEffectivePermissions(restrictedAdmin), []);
  assert.equal(hasPermission(restrictedAdmin, 'analytics:read'), false);
  assert.equal(hasPermission(restrictedAdmin, 'catalog:write'), false);
  assert.equal(canAccessTab(restrictedAdmin, 'settings'), false);
});

test('custom permission list strictly gates tab access', () => {
  const customEditor = makeUser({
    role: 'catalog_editor',
    permissions: ['catalog:write'],
  });
  assert.equal(canAccessTab(customEditor, 'catalog'), true);
  assert.equal(canAccessTab(customEditor, 'content-studio'), true);
  assert.equal(canAccessTab(customEditor, 'discover'), false);
  assert.equal(canAccessTab(customEditor, 'sync'), false);
  assert.equal(canAccessTab(customEditor, 'users'), false);
});

test('moderator defaults deny privileged admin tabs and allow moderation tabs', () => {
  const moderator = makeUser({ role: 'moderator' });
  assert.deepEqual(getEffectivePermissions(moderator), [...ROLE_DEFAULT_PERMISSIONS.moderator]);
  assert.equal(hasAnyPermission(moderator, ['posts:moderate', 'settings:write']), true);
  assert.equal(canAccessTab(moderator, 'overview'), true);
  assert.equal(canAccessTab(moderator, 'posts'), true);
  assert.equal(canAccessTab(moderator, 'reports'), true);
  assert.equal(canAccessTab(moderator, 'users'), false);
  assert.equal(canAccessTab(moderator, 'settings'), false);
  assert.equal(canAccessTab(moderator, 'sync'), false);
  assert.equal(canAccessTab(moderator, 'tournaments'), false);
  assert.equal(canAccessTab(moderator, 'security-incidents'), false);
  assert.equal(canAccessTab(moderator, 'audit'), false);

  const catalogEditor = makeUser({ role: 'catalog_editor' });
  assert.equal(canAccessTab(catalogEditor, 'catalog'), true);
  assert.equal(canAccessTab(catalogEditor, 'tournaments'), false);
  assert.equal(canAccessTab(catalogEditor, 'security-incidents'), false);
  assert.equal(canAccessTab(catalogEditor, 'audit'), false);
});

test('super_admin retains full access while super_admin_only role flag stays strict', () => {
  const superAdmin = makeUser({ role: 'super_admin', permissions: [] });
  const admin = makeUser({ role: 'admin' });
  assert.equal(isAdminOrSuper(superAdmin), true);
  assert.equal(hasPermission(superAdmin, 'settings:write'), true);
  assert.equal(canAccessTab(superAdmin, 'users'), true);
  assert.equal(canAccessTab(superAdmin, 'tournaments'), true);
  assert.equal(hasRole(admin, ['admin']), true);
  assert.equal(hasRole(admin, ['super_admin_only']), false);
});

test('admin-web src contains no native window.confirm calls', () => {
  const here = path.dirname(fileURLToPath(import.meta.url));
  const srcRoot = path.resolve(here, '..', 'src');
  const stack = [srcRoot];
  const offenders: string[] = [];

  while (stack.length > 0) {
    const dir = stack.pop()!;
    for (const entry of fs.readdirSync(dir, { withFileTypes: true })) {
      const fullPath = path.join(dir, entry.name);
      if (entry.isDirectory()) {
        stack.push(fullPath);
      } else if (/\.(ts|tsx)$/.test(entry.name)) {
        const text = fs.readFileSync(fullPath, 'utf8');
        if (text.includes('window.confirm(')) {
          offenders.push(path.relative(srcRoot, fullPath));
        }
      }
    }
  }

  assert.deepEqual(offenders, []);
});
