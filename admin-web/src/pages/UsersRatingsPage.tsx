import React, { useId, useMemo, useRef, useState } from 'react';
import { useMutation, useQuery, useQueryClient } from '@tanstack/react-query';
import { useDialogAccessibility } from '../hooks/useDialogAccessibility';
import {
  adminApi,
  getAdminUserSessions,
  resetUserTwoFactor,
  revokeAdminUserSession,
  revokeAllAdminUserSessions,
  updateUserProStatus,
} from '../lib/api';
import { extractErrorMessage } from '../lib/errorUtils';
import { BulkActionBar } from '../components/BulkActionBar';
import { PermissionMatrix } from '../components/PermissionMatrix';
import {
  IconBan,
  IconCheck,
  IconCheckCircle,
  IconKeyRound,
  IconRefresh,
  IconShield,
  IconUserPlus,
  IconUsers,
  IconX,
} from '../components/MinimalistIcons';
import { CustomSelect } from '../components/CustomDropdown';
import { Tooltip } from '../components/CustomTooltip';
import { EmptyState } from '../components/EmptyState';
import { ErrorStateCard } from '../components/ErrorStateCard';
import { CountryBadge } from '../components/CountryBadge';
import { useConfirm } from '../components/ConfirmModal';
import { AppButton, AppPagination, AppSearchField } from '../components/ui';
import type { AdminUserItem } from '../types/admin';

interface UsersRatingsPageProps {
  currentUserId: number;
  canManageUsers?: boolean;
  onToast: (msg: string, tone?: 'ok' | 'err') => void;
}

const STAFF_ROLES = ['super_admin', 'admin', 'moderator', 'catalog_editor', 'analyst'];
const ROLES = ['user', 'analyst', 'moderator', 'catalog_editor', 'admin', 'super_admin'];

function generateStrongPassword(): string {
  const chars = 'ABCDEFGHJKLMNPQRSTUVWXYZabcdefghijkmnopqrstuvwxyz23456789!@#$%&*';
  const buf = new Uint32Array(14);
  window.crypto.getRandomValues(buf);
  return Array.from(buf, (n) => chars[n % chars.length]).join('');
}

export const UsersRatingsPage: React.FC<UsersRatingsPageProps> = ({
  currentUserId,
  canManageUsers = true,
  onToast,
}) => {
  const qc = useQueryClient();
  const confirm = useConfirm();
  const [categoryTab, setCategoryTab] = useState<'staff' | 'regular' | 'all'>('staff');
  const [userSearch, setUserSearch] = useState('');
  const [roleFilter, setRoleFilter] = useState('');
  const [userPage, setUserPage] = useState(1);
  const [selectedUserIds, setSelectedUserIds] = useState<Set<number>>(new Set());

  // Create user modal state
  const [createOpen, setCreateOpen] = useState(false);
  const [newEmail, setNewEmail] = useState('');
  const [newUsername, setNewUsername] = useState('');
  const [newPassword, setNewPassword] = useState('');
  const [newRole, setNewRole] = useState('user');
  const [newIsActive, setNewIsActive] = useState(true);
  const [newIsVerified, setNewIsVerified] = useState(true);
  const [newPerms, setNewPerms] = useState<string[]>([]);
  const [newUseCustomPerms, setNewUseCustomPerms] = useState(false);

  // Edit permissions modal state
  const [permModalUser, setPermModalUser] = useState<AdminUserItem | null>(null);
  const [modalPerms, setModalPerms] = useState<string[]>([]);

  // Active sessions & security events modal state
  const [sessionsModalUser, setSessionsModalUser] = useState<AdminUserItem | null>(null);

  const createDialogRef = useRef<HTMLDivElement>(null);
  const permDialogRef = useRef<HTMLDivElement>(null);
  const sessionsDialogRef = useRef<HTMLDivElement>(null);
  const createTitleId = useId();
  const permTitleId = useId();
  const sessionsTitleId = useId();
  const newEmailId = useId();
  const newUsernameId = useId();
  const newPasswordId = useId();

  useDialogAccessibility({
    isOpen: createOpen,
    onClose: () => setCreateOpen(false),
    containerRef: createDialogRef,
  });
  useDialogAccessibility({
    isOpen: Boolean(permModalUser),
    onClose: () => setPermModalUser(null),
    containerRef: permDialogRef,
  });
  useDialogAccessibility({
    isOpen: Boolean(sessionsModalUser),
    onClose: () => setSessionsModalUser(null),
    containerRef: sessionsDialogRef,
  });

  const catalogQuery = useQuery({
    queryKey: ['admin-permissions-catalog'],
    queryFn: () => adminApi.getPermissionsCatalog(),
  });

  const effectiveRole =
    categoryTab === 'staff'
      ? roleFilter || 'staff'
      : categoryTab === 'regular'
      ? 'regular'
      : roleFilter || undefined;

  const usersQuery = useQuery({
    queryKey: ['admin-users', userSearch, effectiveRole, userPage],
    queryFn: () =>
      adminApi.listUsers({
        q: userSearch || undefined,
        role: effectiveRole,
        page: userPage,
        per_page: 20,
      }),
  });

  const permCatalog = catalogQuery.data?.permissions ?? [];
  const roleDefaults = catalogQuery.data?.role_defaults ?? {};

  const errMsg = (err: unknown, fallback: string) => extractErrorMessage(err, fallback);

  const roleMut = useMutation({
    mutationFn: ({ id, role }: { id: number; role: string }) => adminApi.updateUserRole(id, role),
    onSuccess: (u) => {
      qc.invalidateQueries({ queryKey: ['admin-users'] });
      onToast(`Updated ${u.username} role to ${u.role}`);
    },
    onError: (err: unknown) => onToast(errMsg(err, 'Role change failed'), 'err'),
  });

  const statusMut = useMutation({
    mutationFn: ({ id, is_active }: { id: number; is_active: boolean }) =>
      adminApi.updateUserStatus(id, is_active),
    onSuccess: (u) => {
      qc.invalidateQueries({ queryKey: ['admin-users'] });
      onToast(`${u.username} is now ${u.is_active ? 'active' : 'suspended'}`);
    },
    onError: (err: unknown) => onToast(errMsg(err, 'Status change failed'), 'err'),
  });

  const reset2faMut = useMutation({
    mutationFn: (userId: number) => resetUserTwoFactor(userId),
    onSuccess: (res) => {
      qc.invalidateQueries({ queryKey: ['admin-users'] });
      onToast(res.message);
    },
    onError: (err: unknown) => onToast(errMsg(err, 'Failed to reset 2FA'), 'err'),
  });

  const proMut = useMutation({
    mutationFn: ({ userId, isPro }: { userId: number; isPro: boolean }) =>
      updateUserProStatus(userId, isPro),
    onSuccess: (u) => {
      qc.invalidateQueries({ queryKey: ['admin-users'] });
      onToast(`${u.username} Pro status: ${u.is_pro ? 'Enabled' : 'Disabled'}`);
    },
    onError: (err: unknown) => onToast(errMsg(err, 'Failed to update Pro status'), 'err'),
  });

  const sessionsQuery = useQuery({
    queryKey: ['admin-user-sessions', sessionsModalUser?.id],
    queryFn: () => getAdminUserSessions(sessionsModalUser!.id),
    enabled: Boolean(sessionsModalUser),
  });

  const revokeOneSessionMut = useMutation({
    mutationFn: ({ userId, sessionId }: { userId: number; sessionId: number }) =>
      revokeAdminUserSession(userId, sessionId),
    onSuccess: (res) => {
      qc.invalidateQueries({ queryKey: ['admin-user-sessions', sessionsModalUser?.id] });
      onToast(res.message);
    },
    onError: (err: unknown) => onToast(errMsg(err, 'Failed to revoke session'), 'err'),
  });

  const revokeAllSessionsMut = useMutation({
    mutationFn: (userId: number) => revokeAllAdminUserSessions(userId),
    onSuccess: (res) => {
      qc.invalidateQueries({ queryKey: ['admin-user-sessions', sessionsModalUser?.id] });
      onToast(res.message);
    },
    onError: (err: unknown) => onToast(errMsg(err, 'Failed to revoke sessions'), 'err'),
  });

  const createUserMut = useMutation({
    mutationFn: () =>
      adminApi.createUser({
        email: newEmail.trim(),
        username: newUsername.trim(),
        password: newPassword,
        role: newRole,
        is_active: newIsActive,
        is_verified: newIsVerified,
        permissions: newUseCustomPerms ? newPerms : null,
      }),
    onSuccess: (u) => {
      qc.invalidateQueries({ queryKey: ['admin-users'] });
      setCreateOpen(false);
      setNewEmail('');
      setNewUsername('');
      setNewPassword('');
      setNewRole('user');
      setNewPerms([]);
      setNewUseCustomPerms(false);
      onToast(`Created user '${u.username}' (${u.role})`);
    },
    onError: (err: unknown) => onToast(errMsg(err, 'Failed to create user'), 'err'),
  });

  const savePermsMut = useMutation({
    mutationFn: ({ userId, permissions }: { userId: number; permissions: string[] | null }) =>
      adminApi.updateUserPermissions(userId, permissions),
    onSuccess: (u) => {
      qc.invalidateQueries({ queryKey: ['admin-users'] });
      setPermModalUser(null);
      onToast(`Saved permissions for '${u.username}' (${u.permissions.length} granted)`);
    },
    onError: (err: unknown) => onToast(errMsg(err, 'Failed to update permissions'), 'err'),
  });

  const bulkUsersMut = useMutation({
    mutationFn: ({ ids, action }: { ids: number[]; action: 'activate' | 'suspend' | 'delete' }) =>
      adminApi.bulkUserAction(ids, action),
    onSuccess: (res) => {
      setSelectedUserIds(new Set());
      qc.invalidateQueries({ queryKey: ['admin-users'] });
      onToast(res.message);
    },
    onError: (err: unknown) => onToast(errMsg(err, 'Bulk user action failed'), 'err'),
  });

  const selectableUserIds = useMemo(
    () => (usersQuery.data?.items ?? []).filter((u) => u.id !== currentUserId).map((u) => u.id),
    [usersQuery.data?.items, currentUserId]
  );
  const allUsersSelected =
    selectableUserIds.length > 0 && selectableUserIds.every((id) => selectedUserIds.has(id));

  const openCreateModal = () => {
    setNewRole('user');
    setNewPerms(roleDefaults['user'] ?? []);
    setNewUseCustomPerms(false);
    setNewPassword(generateStrongPassword());
    setCreateOpen(true);
  };

  return (
    <div className="flex flex-col min-h-[calc(100vh-6.5rem)] space-y-4">
      <div className="shrink-0 flex flex-col sm:flex-row sm:items-center justify-between gap-3">
        <div>
          <h2 className="text-xl font-bold tracking-tight">Users &amp; RBAC Permissions</h2>
          <p className="text-xs text-slate-500 dark:text-slate-400">
            Manage user accounts, assign roles, configure custom permission overrides, generate secure credentials, and enforce access controls.
          </p>
        </div>

        <AppButton
          type="button"
          size="md"
          disabled={!canManageUsers}
          title={!canManageUsers ? 'Requires users:manage permission' : undefined}
          onClick={openCreateModal}
          leftIcon={<IconUserPlus className="h-3.5 w-3.5" />}
          className="self-start sm:self-auto"
        >
          Create User
        </AppButton>
      </div>

      {!canManageUsers && (
        <div className="shrink-0 rounded-xl border border-amber-500/30 bg-amber-500/10 px-4 py-2.5 text-xs text-amber-700 dark:text-amber-300">
          Read-only access: your role can inspect user accounts, while creating users, changing roles, and suspending accounts require <span className="font-mono font-semibold">users:manage</span>.
        </div>
      )}

      {/* Top Segmented Category Switcher */}
      <div className="shrink-0 flex flex-wrap items-center justify-between gap-3 p-1.5 rounded-xl border border-slate-200/80 dark:border-white/10 bg-slate-100/70 dark:bg-[#141b29]">
        <div className="flex items-center gap-1.5 flex-wrap">
          <button
            type="button"
            onClick={() => {
              setCategoryTab('staff');
              setRoleFilter('');
              setUserPage(1);
              setSelectedUserIds(new Set());
            }}
            className={`app-control-md inline-flex items-center gap-2 px-3 rounded-lg text-xs font-bold transition cursor-pointer ${
              categoryTab === 'staff'
                ? 'bg-white dark:bg-[#1f283d] text-orange-600 dark:text-orange-400 shadow-xs border border-slate-200/80 dark:border-white/10'
                : 'text-slate-600 dark:text-slate-400 hover:text-slate-900 dark:hover:text-slate-200'
            }`}
          >
            <IconShield className="h-3.5 w-3.5 text-orange-500" />
            <span>Staff &amp; Administrators</span>
            {usersQuery.data?.staff_count !== undefined && (
              <span className="rounded-full bg-orange-500/10 text-orange-600 dark:text-orange-400 border border-orange-500/20 px-2 py-0.2 text-[10px] font-mono font-bold">
                {usersQuery.data.staff_count}
              </span>
            )}
          </button>

          <button
            type="button"
            onClick={() => {
              setCategoryTab('regular');
              setRoleFilter('');
              setUserPage(1);
              setSelectedUserIds(new Set());
            }}
            className={`app-control-md inline-flex items-center gap-2 px-3 rounded-lg text-xs font-bold transition cursor-pointer ${
              categoryTab === 'regular'
                ? 'bg-white dark:bg-[#1f283d] text-orange-600 dark:text-orange-400 shadow-xs border border-slate-200/80 dark:border-white/10'
                : 'text-slate-600 dark:text-slate-400 hover:text-slate-900 dark:hover:text-slate-200'
            }`}
          >
            <IconUsers className="h-3.5 w-3.5 text-blue-500" />
            <span>Community Members</span>
            {usersQuery.data?.regular_count !== undefined && (
              <span className="rounded-full bg-blue-500/10 text-blue-600 dark:text-blue-400 border border-blue-500/20 px-2 py-0.2 text-[10px] font-mono font-bold">
                {usersQuery.data.regular_count}
              </span>
            )}
          </button>

          <button
            type="button"
            onClick={() => {
              setCategoryTab('all');
              setRoleFilter('');
              setUserPage(1);
              setSelectedUserIds(new Set());
            }}
            className={`app-control-md inline-flex items-center gap-1.5 px-3 rounded-lg text-xs font-medium transition cursor-pointer ${
              categoryTab === 'all'
                ? 'bg-white dark:bg-[#1f283d] text-slate-900 dark:text-white shadow-xs border border-slate-200/80 dark:border-white/10'
                : 'text-slate-500 hover:text-slate-800 dark:hover:text-slate-300'
            }`}
          >
            <span>All Directory</span>
          </button>
        </div>

        <div className="text-[11px] text-slate-500 dark:text-slate-400 px-2 font-mono">
          {categoryTab === 'staff'
            ? 'Administrative team & permission overrides'
            : categoryTab === 'regular'
            ? 'Standard registered users & moderation'
            : 'Combined system directory'}
        </div>
      </div>

      <div className="flex-1 flex flex-col space-y-3 min-h-0">
          <div className="shrink-0 rounded-xl border border-slate-200/80 dark:border-white/10 bg-white dark:bg-[#141b29] p-2.5 sm:p-3 flex flex-col sm:flex-row items-stretch sm:items-center justify-between gap-2">
            <AppSearchField
              controlSize="sm"
              value={userSearch}
              onChange={(e) => {
                setUserSearch(e.target.value);
                setUserPage(1);
              }}
              onClear={
                userSearch
                  ? () => {
                      setUserSearch('');
                      setUserPage(1);
                    }
                  : undefined
              }
              placeholder="Search email or username..."
              containerClassName="flex-1 w-full sm:max-w-sm"
            />

            <div className="flex items-center justify-between sm:justify-start gap-2 text-xs w-full sm:w-auto">
              <div className="inline-flex items-center gap-1.5 text-slate-500">
                <IconShield className="h-3.5 w-3.5 text-orange-500" />
                <span className="sm:hidden text-[11px]">Role filter:</span>
              </div>
              {categoryTab === 'regular' ? (
                <span className="app-control-sm inline-flex items-center rounded-lg bg-slate-100 dark:bg-white/5 border border-slate-200 dark:border-white/10 px-2.5 text-[11px] font-mono text-slate-600 dark:text-slate-300">
                  Role: user (Member)
                </span>
              ) : (
                <CustomSelect
                  value={roleFilter}
                  onChange={(val) => {
                    setRoleFilter(val);
                    setUserPage(1);
                  }}
                  options={
                    categoryTab === 'staff'
                      ? [
                          { value: '', label: 'All Staff Roles' },
                          ...STAFF_ROLES.map((r) => ({ value: r, label: r })),
                        ]
                      : [
                          { value: '', label: 'All Roles' },
                          ...ROLES.map((r) => ({ value: r, label: r })),
                        ]
                  }
                  placement="auto"
                  size="sm"
                  className="w-36"
                />
              )}
            </div>
          </div>

          {canManageUsers && (
            <BulkActionBar
              selectedCount={selectedUserIds.size}
              entityLabel="user account(s)"
              onClear={() => setSelectedUserIds(new Set())}
              onBulkDelete={() =>
                bulkUsersMut.mutate({ ids: Array.from(selectedUserIds), action: 'delete' })
              }
              isDeleting={bulkUsersMut.isPending}
              extraActions={
                <>
                  <button
                    type="button"
                    disabled={bulkUsersMut.isPending}
                    onClick={() =>
                      bulkUsersMut.mutate({ ids: Array.from(selectedUserIds), action: 'activate' })
                    }
                    className="inline-flex items-center gap-1 rounded-lg border border-emerald-500/30 bg-emerald-500/10 px-2.5 py-1.5 font-semibold text-emerald-600 dark:text-emerald-300 hover:bg-emerald-500/20"
                  >
                    <IconCheckCircle className="h-3.5 w-3.5" /> Activate
                  </button>
                  <button
                    type="button"
                    disabled={bulkUsersMut.isPending}
                    onClick={() =>
                      bulkUsersMut.mutate({ ids: Array.from(selectedUserIds), action: 'suspend' })
                    }
                    className="inline-flex items-center gap-1 rounded-lg border border-amber-500/30 bg-amber-500/10 px-2.5 py-1.5 font-semibold text-amber-600 dark:text-amber-300 hover:bg-amber-500/20"
                  >
                    <IconBan className="h-3.5 w-3.5" /> Suspend
                  </button>
                </>
              }
            />
          )}

          <div className="flex-1 flex flex-col min-h-[460px] rounded-xl border border-slate-200 dark:border-white/10 bg-white dark:bg-[#141b29] shadow-xs overflow-hidden">
            <div className="flex-1 overflow-auto focus:outline-none" tabIndex={0} role="region" aria-label="User directory table">
              <table className="w-full text-left border-collapse text-xs">
                <thead className="sticky top-0 z-20 bg-slate-50 dark:bg-[#141b29] border-b border-slate-200 dark:border-white/10 shadow-xs">
                  <tr className="bg-slate-50 dark:bg-[#141b29] text-[11px] font-semibold uppercase tracking-wider text-slate-600 dark:text-slate-300">
                    <th className="px-4 py-3 w-8 bg-slate-50 dark:bg-[#141b29]">
                      <input
                        type="checkbox"
                        checked={allUsersSelected}
                        onChange={() => {
                          setSelectedUserIds((prev) => {
                            const next = new Set(prev);
                            if (allUsersSelected) selectableUserIds.forEach((id) => next.delete(id));
                            else selectableUserIds.forEach((id) => next.add(id));
                            return next;
                          });
                        }}
                        aria-label="Select all users"
                        className="h-3.5 w-3.5 rounded accent-orange-600 cursor-pointer"
                      />
                    </th>
                    <th className="px-4 py-3 bg-slate-50 dark:bg-[#141b29]">User</th>
                    <th className="px-4 py-3 bg-slate-50 dark:bg-[#141b29]">{categoryTab === 'regular' ? 'Account Role' : 'RBAC Role'}</th>
                    <th className="px-4 py-3 bg-slate-50 dark:bg-[#141b29]">{categoryTab === 'regular' ? 'Email Status' : 'Permissions'}</th>
                    <th className="px-4 py-3 bg-slate-50 dark:bg-[#141b29]">Activity</th>
                    <th className="px-4 py-3 bg-slate-50 dark:bg-[#141b29]">Status</th>
                    <th className="px-4 py-3 text-right bg-slate-50 dark:bg-[#141b29]">Actions</th>
                  </tr>
                </thead>
                <tbody
                  key={userPage}
                  className="divide-y divide-slate-100 dark:divide-white/5 animate-table-swap gpu-layer"
                >
                  {usersQuery.isError ? (
                    <tr>
                      <td colSpan={7} className="p-6">
                        <ErrorStateCard
                          title="Failed to Load Users Directory"
                          message="Could not retrieve user profiles and RBAC role assignments from the server."
                          onRetry={() => usersQuery.refetch()}
                        />
                      </td>
                    </tr>
                  ) : usersQuery.isLoading ? (
                    <tr>
                      <td colSpan={7} className="py-12 text-center text-xs text-slate-400">
                        Loading user directory...
                      </td>
                    </tr>
                  ) : (usersQuery.data?.items?.length ?? 0) === 0 ? (
                    <tr>
                      <td colSpan={7} className="p-6">
                        <EmptyState
                          icon={IconUsers}
                          title="No Users Found"
                          description={userSearch ? `No users matching "${userSearch}".` : 'No user records match current filter criteria.'}
                          action={{
                            label: 'Reset Filters',
                            onClick: () => {
                              setUserSearch('');
                              setRoleFilter('');
                              setUserPage(1);
                            },
                          }}
                        />
                      </td>
                    </tr>
                  ) : (
                    usersQuery.data?.items.map((u) => {
                    const isSelf = u.id === currentUserId;
                    return (
                      <tr key={u.id} className="hover:bg-slate-50 dark:hover:bg-white/[0.02]">
                        <td className="px-4 py-3">
                          <input
                            type="checkbox"
                            disabled={!canManageUsers || isSelf}
                            checked={selectedUserIds.has(u.id)}
                            aria-label={`Select user ${u.username}`}
                            onChange={() =>
                              setSelectedUserIds((prev) => {
                                const next = new Set(prev);
                                if (next.has(u.id)) next.delete(u.id);
                                else next.add(u.id);
                                return next;
                              })
                            }
                            className="h-3.5 w-3.5 rounded accent-orange-600 cursor-pointer disabled:opacity-30"
                          />
                        </td>
                        <td className="px-4 py-3">
                          <div className="font-semibold text-sm flex items-center gap-1.5 flex-wrap">
                            <span>{u.username}</span>
                            <CountryBadge countryCode={u.country_code} />
                            {isSelf && (
                              <span className="rounded bg-orange-500/15 text-orange-600 dark:text-orange-400 font-semibold px-1.5 py-0.5 text-[10px]">
                                YOU
                              </span>
                            )}
                          </div>
                          <div className="text-slate-400">{u.email}</div>
                        </td>
                        <td className="px-4 py-3">
                          {categoryTab === 'regular' ? (
                            <span className="inline-flex items-center gap-1 rounded-md bg-slate-100 dark:bg-white/5 border border-slate-200 dark:border-white/10 px-2 py-0.5 text-[11px] font-mono font-medium text-slate-600 dark:text-slate-300">
                              Community Member
                            </span>
                          ) : (
                            <CustomSelect
                              ariaLabel={`Change role for ${u.username}`}
                              disabled={!canManageUsers || isSelf || roleMut.isPending}
                              value={u.role}
                              onChange={(val) => roleMut.mutate({ id: u.id, role: val })}
                              options={
                                categoryTab === 'staff'
                                  ? [
                                      ...STAFF_ROLES.map((r) => ({ value: r, label: r })),
                                      { value: 'user', label: 'Demote to User' },
                                    ]
                                  : ROLES.map((r) => ({ value: r, label: r }))
                              }
                              placement="auto"
                              size="sm"
                              className="w-32"
                            />
                          )}
                        </td>
                        <td className="px-4 py-3">
                          {categoryTab === 'regular' ? (
                            <span
                              className={`inline-flex items-center gap-1 rounded-full px-2 py-0.5 text-[10px] font-semibold border ${
                                u.is_verified
                                  ? 'bg-emerald-500/10 text-emerald-600 dark:text-emerald-400 border-emerald-500/20'
                                  : 'bg-amber-500/10 text-amber-600 dark:text-amber-400 border-amber-500/20'
                              }`}
                            >
                              <IconCheckCircle className="h-3 w-3" />
                              {u.is_verified ? 'Verified Email' : 'Unverified'}
                            </span>
                          ) : (
                            <button
                              type="button"
                              disabled={!canManageUsers}
                              title={!canManageUsers ? 'Requires users:manage permission' : undefined}
                              onClick={() => {
                                setPermModalUser(u);
                                setModalPerms(u.permissions);
                              }}
                              className={`inline-flex items-center gap-1 rounded-lg border px-2 py-1 text-[11px] font-medium transition disabled:opacity-50 disabled:cursor-not-allowed ${
                                u.has_custom_permissions
                                  ? 'border-amber-500/40 bg-amber-500/10 text-amber-600 dark:text-amber-300'
                                  : 'border-slate-200 dark:border-white/10 text-slate-600 dark:text-slate-300 hover:border-orange-500/40'
                              }`}
                            >
                              <IconKeyRound className="h-3 w-3" />
                              {u.permissions.length} {u.has_custom_permissions ? 'custom' : 'role'}
                            </button>
                          )}
                        </td>
                        <td className="px-4 py-3 tabular-nums text-slate-500 dark:text-slate-400">
                          {u.watchlist_count} watchlist · {u.ratings_count} ratings
                        </td>
                        <td className="px-4 py-3">
                          <div className="flex items-center gap-1.5 flex-wrap">
                            {u.is_active ? (
                              <span className="inline-flex items-center gap-1 rounded-full bg-emerald-500/10 text-emerald-500 px-2 py-0.5 font-semibold">
                                <IconCheckCircle className="h-3 w-3" /> Active
                              </span>
                            ) : (
                              <span className="inline-flex items-center gap-1 rounded-full bg-rose-500/10 text-rose-500 px-2 py-0.5 font-semibold">
                                <IconBan className="h-3 w-3" /> Suspended
                              </span>
                            )}
                            {u.is_two_factor_enabled && (
                              <span
                                className="inline-flex items-center gap-1 rounded-full bg-blue-500/10 text-blue-600 dark:text-blue-400 border border-blue-500/20 px-2 py-0.5 text-[10px] font-semibold"
                                title="Two-factor authentication is active on this account"
                              >
                                <IconShield className="h-2.5 w-2.5" /> 2FA
                              </span>
                            )}
                          </div>
                        </td>
                        <td className="px-4 py-3 text-right">
                          <div className="inline-flex items-center justify-end gap-1.5">
                            {canManageUsers && (
                              <button
                                type="button"
                                disabled={proMut.isPending && proMut.variables?.userId === u.id}
                                onClick={() =>
                                  proMut.mutate({ userId: u.id, isPro: !u.is_pro })
                                }
                                className={`rounded-lg border px-2.5 py-1 text-xs font-semibold transition cursor-pointer disabled:opacity-50 ${
                                  u.is_pro
                                    ? 'border-amber-500/40 bg-amber-500/15 text-amber-600 dark:text-amber-400 hover:bg-amber-500/25'
                                    : 'border-slate-300/80 dark:border-white/15 text-slate-600 dark:text-slate-300 hover:bg-slate-200/70 dark:hover:bg-white/10'
                                }`}
                                title="Toggle Pro membership (unlimited edits & PRO badge)"
                              >
                                {proMut.isPending && proMut.variables?.userId === u.id
                                  ? '...'
                                  : u.is_pro
                                    ? 'PRO'
                                    : 'Set Pro'}
                              </button>
                            )}
                            {canManageUsers && (
                              <button
                                type="button"
                                onClick={() => setSessionsModalUser(u)}
                                className="rounded-lg border border-slate-300/80 dark:border-white/15 bg-slate-100/70 dark:bg-white/[0.04] hover:bg-slate-200/80 dark:hover:bg-white/10 text-slate-700 dark:text-slate-200 px-2.5 py-1 text-xs font-medium transition cursor-pointer"
                                title="Inspect active device sessions and security log"
                              >
                                Sessions
                              </button>
                            )}
                            {canManageUsers && u.is_two_factor_enabled && (
                              <button
                                type="button"
                                disabled={reset2faMut.isPending}
                                onClick={async () => {
                                  const ok = await confirm({
                                    title: `Reset 2FA for "${u.username}"?`,
                                    message:
                                      'This will remove all multi-factor authentication restrictions and allow direct password login.',
                                    confirmLabel: 'Reset 2FA',
                                    variant: 'warning',
                                  });
                                  if (ok) {
                                    reset2faMut.mutate(u.id);
                                  }
                                }}
                                className="rounded-lg border border-orange-500/30 bg-orange-500/10 hover:bg-orange-500/20 text-orange-600 dark:text-orange-400 px-2.5 py-1 text-xs font-medium transition cursor-pointer"
                                title="Reset 2-Step Verification"
                              >
                                Reset 2FA
                              </button>
                            )}
                            <button
                              disabled={!canManageUsers || isSelf || statusMut.isPending}
                              onClick={() => statusMut.mutate({ id: u.id, is_active: !u.is_active })}
                              className={`rounded-lg border px-2.5 py-1 font-medium disabled:opacity-40 transition cursor-pointer ${
                                u.is_active
                                  ? 'border-rose-500/30 text-rose-500 hover:bg-rose-500/10'
                                  : 'border-emerald-500/30 text-emerald-500 hover:bg-emerald-500/10'
                              }`}
                            >
                              {u.is_active ? 'Suspend' : 'Activate'}
                            </button>
                          </div>
                        </td>
                      </tr>
                    );
                  })
                )}
              </tbody>
              </table>
            </div>
            {usersQuery.data && (
              <AppPagination
                page={usersQuery.data.page}
                totalPages={usersQuery.data.total_pages}
                totalItems={usersQuery.data.total}
                itemLabel="users"
                isUpdating={usersQuery.isFetching}
                onPageChange={(next) => setUserPage(next)}
                className="shrink-0 sticky bottom-0 z-10 px-4 py-2.5"
              />
            )}
          </div>
        </div>

      {/* Create User + Permissions Modal */}
      {createOpen && (
        <div
          ref={createDialogRef}
          role="dialog"
          aria-modal="true"
          aria-labelledby={createTitleId}
          tabIndex={-1}
          onMouseDown={(e) => {
            if (e.target === e.currentTarget) setCreateOpen(false);
          }}
          className="fixed inset-0 z-50 flex items-center justify-center bg-black/60 p-4 backdrop-blur-sm"
        >
          <div className="glass-surface-overlay w-full max-w-2xl rounded-2xl border border-slate-200 dark:border-white/10 overflow-hidden">
            <div className="flex items-center justify-between border-b border-slate-200/80 dark:border-white/10 px-5 py-3.5">
              <h3 id={createTitleId} className="flex items-center gap-2 font-bold text-sm text-slate-900 dark:text-white">
                <IconUserPlus className="h-4 w-4 text-orange-500" />
                Create User &amp; Assign Permissions
              </h3>
              <AppButton
                type="button"
                variant="icon"
                size="sm"
                onClick={() => setCreateOpen(false)}
                aria-label="Close create user dialog"
              >
                <IconX className="h-4 w-4" />
              </AppButton>
            </div>

            <div className="p-5 space-y-4 max-h-[80vh] overflow-y-auto text-xs">
              <div className="grid grid-cols-1 sm:grid-cols-2 gap-3">
                <div>
                  <label htmlFor={newEmailId} className="block font-medium text-slate-500 mb-1">Email *</label>
                  <input
                    id={newEmailId}
                    type="email"
                    value={newEmail}
                    onChange={(e) => setNewEmail(e.target.value)}
                    placeholder="editor@anitrack.local"
                    className="w-full rounded-lg border border-slate-200 dark:border-white/10 bg-slate-50 dark:bg-white/[0.03] px-3 py-2 outline-none focus:border-orange-500"
                  />
                </div>
                <div>
                  <label htmlFor={newUsernameId} className="block font-medium text-slate-500 mb-1">Username *</label>
                  <input
                    id={newUsernameId}
                    value={newUsername}
                    onChange={(e) => setNewUsername(e.target.value)}
                    placeholder="editorial_lead"
                    className="w-full rounded-lg border border-slate-200 dark:border-white/10 bg-slate-50 dark:bg-white/[0.03] px-3 py-2 outline-none focus:border-orange-500"
                  />
                </div>
                <div>
                  <label htmlFor={newPasswordId} className="block font-medium text-slate-500 mb-1">Initial Password *</label>
                  <div className="flex gap-1.5">
                    <input
                      id={newPasswordId}
                      value={newPassword}
                      onChange={(e) => setNewPassword(e.target.value)}
                      className="flex-1 rounded-lg border border-slate-200 dark:border-white/10 bg-slate-50 dark:bg-white/[0.03] px-3 py-2 font-mono outline-none focus:border-orange-500"
                    />
                    <Tooltip content="Generate random strong password" side="top">
                      <AppButton
                        type="button"
                        variant="secondary"
                        size="sm"
                        onClick={() => setNewPassword(generateStrongPassword())}
                        aria-label="Generate random strong password"
                      >
                        <IconRefresh className="h-3.5 w-3.5 text-orange-500" />
                      </AppButton>
                    </Tooltip>
                  </div>
                </div>
                <div>
                  <label className="block font-medium text-slate-500 mb-1 text-xs">Base Role Preset</label>
                  <CustomSelect
                    value={newRole}
                    onChange={(nextRole) => {
                      setNewRole(nextRole);
                      setNewPerms(roleDefaults[nextRole] ?? []);
                      setNewUseCustomPerms(false);
                    }}
                    options={ROLES.map((r) => ({ value: r, label: r }))}
                    placement="auto"
                    size="md"
                    className="w-full"
                  />
                </div>
              </div>

              <div className="flex flex-wrap gap-4">
                <label className="inline-flex items-center gap-2 cursor-pointer">
                  <input
                    type="checkbox"
                    checked={newIsActive}
                    onChange={(e) => setNewIsActive(e.target.checked)}
                    className="accent-orange-600"
                  />
                  Active immediately
                </label>
                <label className="inline-flex items-center gap-2 cursor-pointer">
                  <input
                    type="checkbox"
                    checked={newIsVerified}
                    onChange={(e) => setNewIsVerified(e.target.checked)}
                    className="accent-orange-600"
                  />
                  Mark email verified
                </label>
              </div>

              <PermissionMatrix
                catalog={permCatalog}
                selected={newRole === 'super_admin' ? permCatalog.map((p) => p.key) : newPerms}
                roleDefaults={roleDefaults[newRole] ?? []}
                disabled={newRole === 'super_admin'}
                onChange={(next) => {
                  setNewPerms(next);
                  setNewUseCustomPerms(true);
                }}
                onResetToDefaults={() => {
                  setNewPerms(roleDefaults[newRole] ?? []);
                  setNewUseCustomPerms(false);
                }}
              />
            </div>

            <div className="flex items-center justify-end gap-2 border-t border-slate-200 dark:border-white/10 px-5 py-3 text-xs">
              <button
                type="button"
                onClick={() => setCreateOpen(false)}
                className="rounded-lg border border-slate-200 dark:border-white/10 px-3 py-1.5 font-medium"
              >
                Cancel
              </button>
              <button
                type="button"
                disabled={
                  !newEmail.trim() ||
                  !newUsername.trim() ||
                  newPassword.length < 8 ||
                  createUserMut.isPending
                }
                onClick={() => createUserMut.mutate()}
                className="inline-flex items-center gap-1.5 rounded-lg bg-orange-600 hover:bg-orange-500 disabled:opacity-50 px-4 py-1.5 font-semibold text-white"
              >
                <IconCheck className="h-3.5 w-3.5" />
                {createUserMut.isPending ? 'Creating...' : 'Create Account'}
              </button>
            </div>
          </div>
        </div>
      )}

      {/* Edit Existing User Permissions Modal */}
      {permModalUser && (
        <div
          ref={permDialogRef}
          role="dialog"
          aria-modal="true"
          aria-labelledby={permTitleId}
          tabIndex={-1}
          onMouseDown={(e) => {
            if (e.target === e.currentTarget) setPermModalUser(null);
          }}
          className="fixed inset-0 z-50 flex items-center justify-center bg-black/60 p-4 backdrop-blur-sm"
        >
          <div className="glass-surface-overlay w-full max-w-2xl rounded-2xl border border-slate-200 dark:border-white/10 overflow-hidden">
            <div className="flex items-center justify-between border-b border-slate-200/80 dark:border-white/10 px-5 py-3.5">
              <div>
                <h3 id={permTitleId} className="font-bold text-sm flex items-center gap-2 text-slate-900 dark:text-white">
                  <IconKeyRound className="h-4 w-4 text-orange-500" />
                  Permissions for {permModalUser.username}
                </h3>
                <div className="text-[11px] text-slate-400">
                  Role: {permModalUser.role} · {permModalUser.email}
                </div>
              </div>
              <AppButton
                type="button"
                variant="icon"
                size="sm"
                onClick={() => setPermModalUser(null)}
                aria-label="Close permissions dialog"
              >
                <IconX className="h-4 w-4" />
              </AppButton>
            </div>

            <div className="p-5 text-xs">
              {permModalUser.role === 'super_admin' && (
                <div className="mb-3 rounded-xl border border-orange-500/30 bg-orange-500/10 p-3 text-orange-700 dark:text-orange-300">
                  Super Admins retain all system permissions. Change the base role first if you want scoped access.
                </div>
              )}
              <PermissionMatrix
                catalog={permCatalog}
                selected={modalPerms}
                roleDefaults={roleDefaults[permModalUser.role] ?? []}
                disabled={permModalUser.role === 'super_admin'}
                onChange={setModalPerms}
                onResetToDefaults={() =>
                  savePermsMut.mutate({ userId: permModalUser.id, permissions: null })
                }
              />
            </div>

            <div className="flex items-center justify-end gap-2 border-t border-slate-200/80 dark:border-white/10 px-5 py-3 text-xs">
              <AppButton
                type="button"
                variant="secondary"
                size="sm"
                onClick={() => setPermModalUser(null)}
              >
                Cancel
              </AppButton>
              <AppButton
                type="button"
                size="sm"
                disabled={permModalUser.role === 'super_admin' || savePermsMut.isPending}
                onClick={() =>
                  savePermsMut.mutate({ userId: permModalUser.id, permissions: modalPerms })
                }
                isLoading={savePermsMut.isPending}
                leftIcon={!savePermsMut.isPending ? <IconCheck className="h-3.5 w-3.5" /> : undefined}
              >
                {savePermsMut.isPending ? 'Saving...' : 'Save Permissions'}
              </AppButton>
            </div>
          </div>
        </div>
      )}

      {sessionsModalUser && (
        <div
          ref={sessionsDialogRef}
          role="dialog"
          aria-modal="true"
          aria-labelledby={sessionsTitleId}
          tabIndex={-1}
          onMouseDown={(e) => {
            if (e.target === e.currentTarget) setSessionsModalUser(null);
          }}
          className="fixed inset-0 z-50 flex items-center justify-center bg-black/50 p-4 backdrop-blur-sm"
        >
          <div className="glass-surface-overlay w-full max-w-2xl rounded-2xl border border-slate-200/80 dark:border-white/10 overflow-hidden">
            <div className="flex items-center justify-between border-b border-slate-200/80 dark:border-white/10 px-5 py-3.5">
              <div className="space-y-0.5">
                <h3 id={sessionsTitleId} className="text-sm font-semibold text-slate-900 dark:text-white flex items-center gap-2">
                  <IconShield className="h-4 w-4 text-orange-500" />
                  <span>Active Sessions — {sessionsModalUser.username}</span>
                </h3>
                <p className="text-[11px] text-slate-500 dark:text-slate-400">
                  {sessionsQuery.data?.is_staff_capped
                    ? `Staff role (${sessionsModalUser.role}): capped at ${sessionsQuery.data.max_concurrent_sessions ?? 5} concurrent device(s).`
                    : `Member role (${sessionsModalUser.role}): unlimited concurrent devices with isolated token families.`}
                </p>
              </div>
              <button
                type="button"
                onClick={() => setSessionsModalUser(null)}
                className="rounded-lg p-1 text-slate-500 hover:bg-slate-200/60 dark:hover:bg-white/10 cursor-pointer"
                aria-label="Close sessions dialog"
              >
                <IconX className="h-4 w-4" />
              </button>
            </div>

            <div className="max-h-[65vh] overflow-y-auto p-5 space-y-4 text-xs">
              {sessionsQuery.isLoading ? (
                <div className="py-6 text-center text-slate-500">Loading sessions...</div>
              ) : sessionsQuery.isError ? (
                <div className="py-4 text-rose-500">
                  {errMsg(sessionsQuery.error, 'Failed to load sessions')}
                </div>
              ) : (
                <>
                  <div className="space-y-2">
                    <div className="flex items-center justify-between">
                      <span className="font-semibold text-slate-800 dark:text-slate-200">
                        Active Devices ({sessionsQuery.data?.sessions.length ?? 0})
                      </span>
                      {(sessionsQuery.data?.sessions.length ?? 0) > 0 && (
                        <AppButton
                          type="button"
                          variant="destructive"
                          size="sm"
                          isLoading={revokeAllSessionsMut.isPending}
                          onClick={async () => {
                            const ok = await confirm({
                              title: `Sign out all devices for "${sessionsModalUser.username}"?`,
                              message: 'Every active refresh token and session ID will be immediately revoked.',
                              confirmLabel: 'Revoke All',
                              variant: 'danger',
                            });
                            if (ok) {
                              revokeAllSessionsMut.mutate(sessionsModalUser.id);
                            }
                          }}
                        >
                          Revoke All
                        </AppButton>
                      )}
                    </div>
                    {(sessionsQuery.data?.sessions.length ?? 0) === 0 ? (
                      <div className="rounded-lg border border-slate-200/70 dark:border-white/10 px-3 py-3 text-slate-500">
                        No active device sessions.
                      </div>
                    ) : (
                      <div className="divide-y divide-slate-200/70 dark:divide-white/10 rounded-lg border border-slate-200/70 dark:border-white/10">
                        {sessionsQuery.data!.sessions.map((s) => (
                          <div key={s.id} className="flex items-center justify-between gap-3 px-3 py-2.5">
                            <div className="min-w-0">
                              <div className="font-medium text-slate-900 dark:text-slate-100 truncate">
                                {s.device_name} <span className="text-[10px] font-mono text-slate-400 uppercase">{s.device_type}</span>
                              </div>
                              <div className="text-[11px] text-slate-500 dark:text-slate-400 font-mono">
                                IP: {s.last_ip_address || s.ip_address || 'Unknown'} | Active: {new Date(s.last_used_at || s.created_at).toLocaleString()}
                              </div>
                            </div>
                            <button
                              type="button"
                              disabled={revokeOneSessionMut.isPending}
                              onClick={() => revokeOneSessionMut.mutate({ userId: sessionsModalUser.id, sessionId: s.id })}
                              className="shrink-0 rounded-lg border border-rose-500/30 px-2.5 py-1 text-[11px] font-medium text-rose-500 hover:bg-rose-500/10 cursor-pointer"
                            >
                              Revoke
                            </button>
                          </div>
                        ))}
                      </div>
                    )}
                  </div>

                  <div className="space-y-2">
                    <span className="font-semibold text-slate-800 dark:text-slate-200 block">
                      Recent Security Events ({sessionsQuery.data?.security_events.length ?? 0})
                    </span>
                    {(sessionsQuery.data?.security_events.length ?? 0) === 0 ? (
                      <div className="rounded-lg border border-slate-200/70 dark:border-white/10 px-3 py-3 text-slate-500">
                        No security events recorded yet.
                      </div>
                    ) : (
                      <div className="divide-y divide-slate-200/70 dark:divide-white/10 rounded-lg border border-slate-200/70 dark:border-white/10">
                        {sessionsQuery.data!.security_events.map((ev) => (
                          <div key={ev.id} className="px-3 py-2 flex items-start justify-between gap-2">
                            <div className="min-w-0">
                              <div className="flex items-center gap-1.5">
                                <span
                                  className={`px-1.5 py-0.5 rounded text-[9px] font-mono font-bold uppercase ${
                                    ev.severity === 'critical'
                                      ? 'bg-rose-500/15 text-rose-500'
                                      : ev.severity === 'warning'
                                      ? 'bg-amber-500/15 text-amber-500'
                                      : 'bg-blue-500/15 text-blue-500'
                                  }`}
                                >
                                  {ev.severity}
                                </span>
                                <span className="font-medium text-slate-800 dark:text-slate-200">
                                  {ev.event_type}
                                </span>
                              </div>
                              <div className="text-[11px] text-slate-500 dark:text-slate-400 font-mono truncate">
                                {ev.device_name || 'Unknown Device'} | {ev.ip_address || 'Unknown IP'}
                              </div>
                            </div>
                            <span className="shrink-0 text-[10px] font-mono text-slate-400">
                              {new Date(ev.created_at).toLocaleString()}
                            </span>
                          </div>
                        ))}
                      </div>
                    )}
                  </div>
                </>
              )}
            </div>

            <div className="flex items-center justify-end gap-2 border-t border-slate-200/80 dark:border-white/10 px-5 py-3 text-xs">
              <AppButton
                type="button"
                variant="secondary"
                size="sm"
                leftIcon={<IconRefresh className="h-3.5 w-3.5" />}
                onClick={() => sessionsQuery.refetch()}
              >
                Refresh
              </AppButton>
              <AppButton
                type="button"
                size="sm"
                onClick={() => setSessionsModalUser(null)}
              >
                Done
              </AppButton>
            </div>
          </div>
        </div>
      )}
    </div>
  );
};
