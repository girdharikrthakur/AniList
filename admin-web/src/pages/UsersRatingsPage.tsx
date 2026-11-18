import React, { useMemo, useState } from 'react';
import { useMutation, useQuery, useQueryClient } from '@tanstack/react-query';
import {
  Users,
  Search,
  Shield,
  Ban,
  CheckCircle2,
  Trash2,
  UserPlus,
  KeyRound,
  RefreshCw,
  X,
  Check,
} from 'lucide-react';
import { adminApi } from '../lib/api';
import { BulkActionBar } from '../components/BulkActionBar';
import { PermissionMatrix } from '../components/PermissionMatrix';
import { IconAnalytics, IconUsers, IconTrophy } from '../components/MinimalistIcons';
import { UserAnalyticsDrawer } from '../components/UserAnalyticsDrawer';
import { CustomSelect } from '../components/CustomDropdown';
import { Tooltip } from '../components/CustomTooltip';
import { EmptyState } from '../components/EmptyState';
import { ErrorStateCard } from '../components/ErrorStateCard';
import type { AdminUserItem } from '../types/admin';

interface UsersRatingsPageProps {
  currentUserId: number;
  onToast: (msg: string, tone?: 'ok' | 'err') => void;
}

const ROLES = ['user', 'analyst', 'moderator', 'catalog_editor', 'admin', 'super_admin'];

function generateStrongPassword(): string {
  const chars = 'ABCDEFGHJKLMNPQRSTUVWXYZabcdefghijkmnopqrstuvwxyz23456789!@#$%&*';
  const buf = new Uint32Array(14);
  window.crypto.getRandomValues(buf);
  return Array.from(buf, (n) => chars[n % chars.length]).join('');
}

export const UsersRatingsPage: React.FC<UsersRatingsPageProps> = ({ currentUserId, onToast }) => {
  const qc = useQueryClient();
  const [subTab, setSubTab] = useState<'users' | 'ratings'>('users');
  const [userSearch, setUserSearch] = useState('');
  const [roleFilter, setRoleFilter] = useState('');
  const [userPage, setUserPage] = useState(1);

  const [ratingSearch, setRatingSearch] = useState('');
  const [ratingPage, setRatingPage] = useState(1);

  const [selectedUserIds, setSelectedUserIds] = useState<Set<number>>(new Set());
  const [selectedRatingIds, setSelectedRatingIds] = useState<Set<number>>(new Set());

  // User Behavioral Analytics & Timeline Drawer
  const [inspectAnalyticsUserId, setInspectAnalyticsUserId] = useState<number | null>(null);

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

  const catalogQuery = useQuery({
    queryKey: ['admin-permissions-catalog'],
    queryFn: () => adminApi.getPermissionsCatalog(),
  });

  const usersQuery = useQuery({
    queryKey: ['admin-users', userSearch, roleFilter, userPage],
    queryFn: () =>
      adminApi.listUsers({
        q: userSearch || undefined,
        role: roleFilter || undefined,
        page: userPage,
        per_page: 20,
      }),
    enabled: subTab === 'users',
  });

  const ratingsQuery = useQuery({
    queryKey: ['admin-ratings', ratingSearch, ratingPage],
    queryFn: () =>
      adminApi.listRatings({
        q: ratingSearch || undefined,
        page: ratingPage,
        per_page: 20,
      }),
    enabled: subTab === 'ratings',
  });

  const permCatalog = catalogQuery.data?.permissions ?? [];
  const roleDefaults = catalogQuery.data?.role_defaults ?? {};

  const errMsg = (err: unknown, fallback: string) =>
    (err as { response?: { data?: { detail?: string } } })?.response?.data?.detail || fallback;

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

  const deleteRatingMut = useMutation({
    mutationFn: (id: number) => adminApi.deleteRating(id),
    onSuccess: () => {
      qc.invalidateQueries({ queryKey: ['admin-ratings'] });
      onToast('Removed community rating');
    },
  });

  const bulkDeleteRatingsMut = useMutation({
    mutationFn: (ids: number[]) => adminApi.bulkDeleteRatings(ids),
    onSuccess: (res) => {
      setSelectedRatingIds(new Set());
      qc.invalidateQueries({ queryKey: ['admin-ratings'] });
      onToast(res.message);
    },
    onError: (err: unknown) => onToast(errMsg(err, 'Bulk rating delete failed'), 'err'),
  });

  const selectableUserIds = useMemo(
    () => (usersQuery.data?.items ?? []).filter((u) => u.id !== currentUserId).map((u) => u.id),
    [usersQuery.data?.items, currentUserId]
  );
  const allUsersSelected =
    selectableUserIds.length > 0 && selectableUserIds.every((id) => selectedUserIds.has(id));

  const pageRatingIds = useMemo(
    () => (ratingsQuery.data?.items ?? []).map((r) => r.id),
    [ratingsQuery.data?.items]
  );
  const allRatingsSelected =
    pageRatingIds.length > 0 && pageRatingIds.every((id) => selectedRatingIds.has(id));

  const openCreateModal = () => {
    setNewRole('user');
    setNewPerms(roleDefaults['user'] ?? []);
    setNewUseCustomPerms(false);
    setNewPassword(generateStrongPassword());
    setCreateOpen(true);
  };

  return (
    <div className="space-y-4">
      <div className="flex flex-col sm:flex-row sm:items-center justify-between gap-3">
        <div>
          <h2 className="text-xl font-bold tracking-tight">Users, Permissions &amp; Ratings Moderation</h2>
          <p className="text-xs text-slate-500 dark:text-slate-400">
            Create staff/member accounts, delegate granular RBAC permissions, and bulk moderate accounts or scores.
          </p>
        </div>

        <div className="flex flex-col sm:flex-row items-stretch sm:items-center gap-2 w-full sm:w-auto">
          <button
            type="button"
            onClick={openCreateModal}
            className="inline-flex items-center justify-center gap-1.5 rounded-xl bg-orange-600 hover:bg-orange-500 text-white px-3.5 py-2 text-xs font-semibold shadow-sm transition w-full sm:w-auto"
          >
            <UserPlus className="h-3.5 w-3.5" /> Create User
          </button>

          <div className="grid grid-cols-2 sm:inline-flex rounded-xl border border-slate-200 dark:border-white/10 bg-white dark:bg-[#141b29] p-1 text-xs w-full sm:w-auto">
            <button
              onClick={() => setSubTab('users')}
              className={`inline-flex items-center justify-center gap-1.5 rounded-lg px-3 py-1.5 font-medium transition ${
                subTab === 'users'
                  ? 'bg-orange-600 text-white font-semibold shadow-xs'
                  : 'text-slate-600 dark:text-slate-300 hover:bg-slate-100 dark:hover:bg-white/5'
              }`}
            >
              <Users className="h-3.5 w-3.5" /> Users &amp; RBAC
            </button>
            <button
              onClick={() => setSubTab('ratings')}
              className={`inline-flex items-center justify-center gap-1.5 rounded-lg px-3 py-1.5 font-medium transition ${
                subTab === 'ratings'
                  ? 'bg-orange-600 text-white font-semibold shadow-xs'
                  : 'text-slate-600 dark:text-slate-300 hover:bg-slate-100 dark:hover:bg-white/5'
              }`}
            >
              <IconTrophy className="h-3.5 w-3.5 text-amber-400" /> Ratings Feed
            </button>
          </div>
        </div>
      </div>

      {subTab === 'users' ? (
        <div className="space-y-3">
          <div className="rounded-xl border border-slate-200 dark:border-white/10 bg-white dark:bg-[#141b29] p-3 flex flex-col sm:flex-row items-stretch sm:items-center justify-between gap-2">
            <div className="relative flex-1 w-full sm:max-w-sm">
              <Search className="absolute left-2.5 top-1/2 -translate-y-1/2 h-3.5 w-3.5 text-slate-400" />
              <input
                value={userSearch}
                onChange={(e) => {
                  setUserSearch(e.target.value);
                  setUserPage(1);
                }}
                placeholder="Search email or username..."
                className="w-full rounded-lg border border-slate-200 dark:border-white/10 bg-slate-50 dark:bg-white/[0.03] pl-8 pr-3 py-1.5 text-xs outline-none focus:border-orange-500"
              />
            </div>

            <div className="flex items-center justify-between sm:justify-start gap-2 text-xs w-full sm:w-auto">
              <div className="inline-flex items-center gap-1.5 text-slate-500">
                <Shield className="h-3.5 w-3.5 text-orange-500" />
                <span className="sm:hidden text-[11px]">Role filter:</span>
              </div>
              <CustomSelect
                value={roleFilter}
                onChange={(val) => {
                  setRoleFilter(val);
                  setUserPage(1);
                }}
                options={[
                  { value: '', label: 'All Roles' },
                  ...ROLES.map((r) => ({ value: r, label: r })),
                ]}
                placement="auto"
                size="sm"
                className="w-36"
              />
            </div>
          </div>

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
                  <CheckCircle2 className="h-3.5 w-3.5" /> Activate
                </button>
                <button
                  type="button"
                  disabled={bulkUsersMut.isPending}
                  onClick={() =>
                    bulkUsersMut.mutate({ ids: Array.from(selectedUserIds), action: 'suspend' })
                  }
                  className="inline-flex items-center gap-1 rounded-lg border border-amber-500/30 bg-amber-500/10 px-2.5 py-1.5 font-semibold text-amber-600 dark:text-amber-300 hover:bg-amber-500/20"
                >
                  <Ban className="h-3.5 w-3.5" /> Suspend
                </button>
              </>
            }
          />

          <div className="rounded-xl border border-slate-200 dark:border-white/10 bg-white dark:bg-[#141b29] overflow-hidden">
            <div className="overflow-x-auto" tabIndex={0} role="region" aria-label="User directory table">
              <table className="w-full text-left border-collapse text-xs">
                <thead>
                  <tr className="border-b border-slate-200 dark:border-white/10 bg-slate-50/70 dark:bg-white/[0.02] text-[11px] font-semibold uppercase tracking-wider text-slate-500">
                    <th className="px-4 py-3 w-8">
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
                    <th className="px-4 py-3">User</th>
                    <th className="px-4 py-3">RBAC Role</th>
                    <th className="px-4 py-3">Permissions</th>
                    <th className="px-4 py-3">Activity</th>
                    <th className="px-4 py-3">Status</th>
                    <th className="px-4 py-3 text-right">Actions</th>
                  </tr>
                </thead>
                <tbody
                  key={userPage}
                  className="divide-y divide-slate-100 dark:divide-white/5 animate-table-swap gpu-layer"
                >
                  {usersQuery.isError ? (
                    <tr>
                      <td colSpan={6} className="p-6">
                        <ErrorStateCard
                          title="Failed to Load Users Directory"
                          message="Could not retrieve user profiles and RBAC role assignments from the server."
                          onRetry={() => usersQuery.refetch()}
                        />
                      </td>
                    </tr>
                  ) : usersQuery.isLoading ? (
                    <tr>
                      <td colSpan={6} className="py-12 text-center text-xs text-slate-400">
                        Loading user directory...
                      </td>
                    </tr>
                  ) : (usersQuery.data?.items?.length ?? 0) === 0 ? (
                    <tr>
                      <td colSpan={6} className="p-6">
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
                            disabled={isSelf}
                            checked={selectedUserIds.has(u.id)}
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
                          <div className="font-semibold text-sm">
                            {u.username}{' '}
                            {isSelf && (
                              <span className="ml-1 rounded bg-orange-500/15 text-orange-600 dark:text-orange-400 font-semibold px-1.5 py-0.5 text-[10px]">
                                YOU
                              </span>
                            )}
                          </div>
                          <div className="text-slate-400">{u.email}</div>
                        </td>
                        <td className="px-4 py-3">
                          <CustomSelect
                            disabled={isSelf || roleMut.isPending}
                            value={u.role}
                            onChange={(val) => roleMut.mutate({ id: u.id, role: val })}
                            options={ROLES.map((r) => ({ value: r, label: r }))}
                            placement="auto"
                            size="sm"
                            className="w-32"
                          />
                        </td>
                        <td className="px-4 py-3">
                          <button
                            type="button"
                            onClick={() => {
                              setPermModalUser(u);
                              setModalPerms(u.permissions);
                            }}
                            className={`inline-flex items-center gap-1 rounded-lg border px-2 py-1 text-[11px] font-medium transition ${
                              u.has_custom_permissions
                                ? 'border-amber-500/40 bg-amber-500/10 text-amber-600 dark:text-amber-300'
                                : 'border-slate-200 dark:border-white/10 text-slate-600 dark:text-slate-300 hover:border-orange-500/40'
                            }`}
                          >
                            <KeyRound className="h-3 w-3" />
                            {u.permissions.length} {u.has_custom_permissions ? 'custom' : 'role'}
                          </button>
                        </td>
                        <td className="px-4 py-3 tabular-nums text-slate-500 dark:text-slate-400">
                          {u.watchlist_count} watchlist · {u.ratings_count} ratings
                        </td>
                        <td className="px-4 py-3">
                          {u.is_active ? (
                            <span className="inline-flex items-center gap-1 rounded-full bg-emerald-500/10 text-emerald-500 px-2 py-0.5 font-semibold">
                              <CheckCircle2 className="h-3 w-3" /> Active
                            </span>
                          ) : (
                            <span className="inline-flex items-center gap-1 rounded-full bg-rose-500/10 text-rose-500 px-2 py-0.5 font-semibold">
                              <Ban className="h-3 w-3" /> Suspended
                            </span>
                          )}
                        </td>
                        <td className="px-4 py-3 text-right">
                          <div className="inline-flex items-center justify-end gap-1.5">
                            <Tooltip content="User Behavioral Insights & Telemetry Stream" side="left">
                              <button
                                type="button"
                                onClick={() => setInspectAnalyticsUserId(u.id)}
                                className="inline-flex items-center gap-1 rounded-lg border border-orange-500/30 bg-orange-500/10 hover:bg-orange-500/20 text-orange-600 dark:text-orange-400 px-2 py-1 text-[11px] font-medium transition cursor-pointer"
                              >
                                <IconAnalytics className="h-3.5 w-3.5 text-orange-400" />
                                <span>Insights</span>
                              </button>
                            </Tooltip>
                            <button
                              disabled={isSelf || statusMut.isPending}
                              onClick={() => statusMut.mutate({ id: u.id, is_active: !u.is_active })}
                              className={`rounded-lg border px-2.5 py-1 font-medium disabled:opacity-40 transition ${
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
              <div className="border-t border-slate-200 dark:border-white/10 px-4 py-2.5 flex items-center justify-between text-xs text-slate-400">
                <span>
                  Page {usersQuery.data.page} of {usersQuery.data.total_pages} ({usersQuery.data.total} users)
                </span>
                <div className="flex gap-1.5">
                  <button
                    disabled={userPage <= 1}
                    onClick={() => setUserPage((p) => p - 1)}
                    className="rounded border border-slate-200 dark:border-white/10 px-2.5 py-1 disabled:opacity-40"
                  >
                    Prev
                  </button>
                  <button
                    disabled={userPage >= usersQuery.data.total_pages}
                    onClick={() => setUserPage((p) => p + 1)}
                    className="rounded border border-slate-200 dark:border-white/10 px-2.5 py-1 disabled:opacity-40"
                  >
                    Next
                  </button>
                </div>
              </div>
            )}
          </div>
        </div>
      ) : (
        <div className="space-y-3">
          <div className="rounded-xl border border-slate-200 dark:border-white/10 bg-white dark:bg-[#141b29] p-3">
            <div className="relative max-w-sm">
              <Search className="absolute left-2.5 top-1/2 -translate-y-1/2 h-3.5 w-3.5 text-slate-400" />
              <input
                value={ratingSearch}
                onChange={(e) => {
                  setRatingSearch(e.target.value);
                  setRatingPage(1);
                }}
                placeholder="Filter by anime title or username..."
                className="w-full rounded-lg border border-slate-200 dark:border-white/10 bg-slate-50 dark:bg-white/[0.03] pl-8 pr-3 py-1.5 text-xs outline-none focus:border-orange-500"
              />
            </div>
          </div>

          <BulkActionBar
            selectedCount={selectedRatingIds.size}
            entityLabel="community rating(s)"
            onClear={() => setSelectedRatingIds(new Set())}
            onBulkDelete={() => bulkDeleteRatingsMut.mutate(Array.from(selectedRatingIds))}
            isDeleting={bulkDeleteRatingsMut.isPending}
          />

          <div className="rounded-xl border border-slate-200 dark:border-white/10 bg-white dark:bg-[#141b29] overflow-hidden">
            <div className="overflow-x-auto" tabIndex={0} role="region" aria-label="Community ratings table">
              <table className="w-full text-left border-collapse text-xs">
              <thead>
                <tr className="border-b border-slate-200 dark:border-white/10 bg-slate-50/70 dark:bg-white/[0.02] text-[11px] font-semibold uppercase tracking-wider text-slate-500">
                  <th className="px-4 py-3 w-8">
                    <input
                      type="checkbox"
                      checked={allRatingsSelected}
                      onChange={() => {
                        setSelectedRatingIds((prev) => {
                          const next = new Set(prev);
                          if (allRatingsSelected) pageRatingIds.forEach((id) => next.delete(id));
                          else pageRatingIds.forEach((id) => next.add(id));
                          return next;
                        });
                      }}
                      aria-label="Select all ratings"
                      className="h-3.5 w-3.5 rounded accent-orange-600 cursor-pointer"
                    />
                  </th>
                  <th className="px-4 py-3">User</th>
                  <th className="px-4 py-3">Anime Title</th>
                  <th className="px-4 py-3">Rating</th>
                  <th className="px-4 py-3">Submitted</th>
                  <th className="px-4 py-3 text-right">Moderation</th>
                </tr>
              </thead>
              <tbody
                key={ratingPage}
                className="divide-y divide-slate-100 dark:divide-white/5 animate-table-swap gpu-layer"
              >
                {ratingsQuery.isError ? (
                  <tr>
                    <td colSpan={6} className="p-6">
                      <ErrorStateCard
                        title="Failed to Load Ratings Feed"
                        message="Unable to retrieve user ratings and community reviews from the database."
                        onRetry={() => ratingsQuery.refetch()}
                      />
                    </td>
                  </tr>
                ) : ratingsQuery.isLoading ? (
                  <tr>
                    <td colSpan={6} className="py-12 text-center text-xs text-slate-400">
                      Loading ratings stream...
                    </td>
                  </tr>
                ) : (ratingsQuery.data?.items?.length ?? 0) === 0 ? (
                  <tr>
                    <td colSpan={6} className="p-6">
                      <EmptyState
                        icon={IconTrophy}
                        title="No Ratings Recorded"
                        description={ratingSearch ? `No ratings matching "${ratingSearch}".` : 'No user ratings have been submitted yet.'}
                        action={{
                          label: 'Clear Search',
                          onClick: () => {
                            setRatingSearch('');
                            setRatingPage(1);
                          },
                        }}
                      />
                    </td>
                  </tr>
                ) : (
                  ratingsQuery.data?.items.map((r) => (
                    <tr key={r.id} className="hover:bg-slate-50 dark:hover:bg-white/[0.02]">
                      <td className="px-4 py-3">
                        <input
                          type="checkbox"
                          checked={selectedRatingIds.has(r.id)}
                          onChange={() =>
                            setSelectedRatingIds((prev) => {
                              const next = new Set(prev);
                              if (next.has(r.id)) next.delete(r.id);
                              else next.add(r.id);
                              return next;
                            })
                          }
                          className="h-3.5 w-3.5 rounded accent-orange-600 cursor-pointer"
                        />
                      </td>
                      <td className="px-4 py-3">
                        <div className="font-semibold">{r.username}</div>
                        <div className="text-[11px] text-slate-400">{r.user_email}</div>
                      </td>
                      <td className="px-4 py-3 font-medium">
                        {r.anime_title} <span className="text-slate-400">(#{r.anime_id})</span>
                      </td>
                      <td className="px-4 py-3">
                        <span className="inline-flex items-center px-2 py-0.5 rounded-md font-mono text-xs font-bold bg-amber-500/15 text-amber-500 dark:text-amber-400 border border-amber-500/30">
                          {r.rating}/10
                        </span>
                      </td>
                      <td className="px-4 py-3 text-slate-400">
                        {new Date(r.created_at).toLocaleString()}
                      </td>
                      <td className="px-4 py-3 text-right">
                        <button
                          onClick={() => deleteRatingMut.mutate(r.id)}
                          className="inline-flex items-center gap-1 rounded-lg border border-rose-500/30 text-rose-500 hover:bg-rose-500/10 px-2.5 py-1"
                        >
                          <Trash2 className="h-3 w-3" /> Delete
                        </button>
                      </td>
                    </tr>
                  ))
                )}
              </tbody>
            </table>
          </div>
          {ratingsQuery.data && (
            <div className="border-t border-slate-200 dark:border-white/10 px-4 py-2.5 flex items-center justify-between text-xs text-slate-400">
              <span>
                Page {ratingsQuery.data.page} of {ratingsQuery.data.total_pages} ({ratingsQuery.data.total} ratings)
              </span>
              <div className="flex gap-1.5">
                <button
                  disabled={ratingPage <= 1}
                  onClick={() => setRatingPage((p) => p - 1)}
                  className="rounded border border-slate-200 dark:border-white/10 px-2.5 py-1 disabled:opacity-40"
                >
                  Prev
                </button>
                <button
                  disabled={ratingPage >= ratingsQuery.data.total_pages}
                  onClick={() => setRatingPage((p) => p + 1)}
                  className="rounded border border-slate-200 dark:border-white/10 px-2.5 py-1 disabled:opacity-40"
                >
                  Next
                </button>
              </div>
            </div>
          )}
        </div>
      </div>
    )}

      {/* Create User + Permissions Modal */}
      {createOpen && (
        <div className="fixed inset-0 z-50 flex items-center justify-center bg-black/60 p-4 backdrop-blur-sm">
          <div className="w-full max-w-2xl rounded-2xl border border-slate-200 dark:border-white/10 bg-white dark:bg-[#141b29] shadow-2xl overflow-hidden">
            <div className="flex items-center justify-between border-b border-slate-200 dark:border-white/10 px-5 py-3.5">
              <div className="flex items-center gap-2 font-bold text-sm">
                <UserPlus className="h-4 w-4 text-orange-500" />
                Create User &amp; Assign Permissions
              </div>
              <button
                type="button"
                onClick={() => setCreateOpen(false)}
                className="rounded-lg p-1 text-slate-400 hover:bg-slate-100 dark:hover:bg-white/5"
              >
                <X className="h-4 w-4" />
              </button>
            </div>

            <div className="p-5 space-y-4 max-h-[80vh] overflow-y-auto text-xs">
              <div className="grid grid-cols-1 sm:grid-cols-2 gap-3">
                <div>
                  <label className="block font-medium text-slate-500 mb-1">Email *</label>
                  <input
                    type="email"
                    value={newEmail}
                    onChange={(e) => setNewEmail(e.target.value)}
                    placeholder="editor@anitrack.local"
                    className="w-full rounded-lg border border-slate-200 dark:border-white/10 bg-slate-50 dark:bg-white/[0.03] px-3 py-2 outline-none focus:border-orange-500"
                  />
                </div>
                <div>
                  <label className="block font-medium text-slate-500 mb-1">Username *</label>
                  <input
                    value={newUsername}
                    onChange={(e) => setNewUsername(e.target.value)}
                    placeholder="editorial_lead"
                    className="w-full rounded-lg border border-slate-200 dark:border-white/10 bg-slate-50 dark:bg-white/[0.03] px-3 py-2 outline-none focus:border-orange-500"
                  />
                </div>
                <div>
                  <label className="block font-medium text-slate-500 mb-1">Initial Password *</label>
                  <div className="flex gap-1.5">
                    <input
                      value={newPassword}
                      onChange={(e) => setNewPassword(e.target.value)}
                      className="flex-1 rounded-lg border border-slate-200 dark:border-white/10 bg-slate-50 dark:bg-white/[0.03] px-3 py-2 font-mono outline-none focus:border-orange-500"
                    />
                    <Tooltip content="Generate random strong password" side="top">
                      <button
                        type="button"
                        onClick={() => setNewPassword(generateStrongPassword())}
                        className="inline-flex items-center gap-1 rounded-lg border border-slate-200 dark:border-white/10 px-2.5 py-2 hover:bg-slate-50 dark:hover:bg-white/5 cursor-pointer"
                      >
                        <RefreshCw className="h-3.5 w-3.5 text-orange-500" />
                      </button>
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
                <Check className="h-3.5 w-3.5" />
                {createUserMut.isPending ? 'Creating...' : 'Create Account'}
              </button>
            </div>
          </div>
        </div>
      )}

      {/* Edit Existing User Permissions Modal */}
      {permModalUser && (
        <div className="fixed inset-0 z-50 flex items-center justify-center bg-black/60 p-4 backdrop-blur-sm">
          <div className="w-full max-w-2xl rounded-2xl border border-slate-200 dark:border-white/10 bg-white dark:bg-[#141b29] shadow-2xl overflow-hidden">
            <div className="flex items-center justify-between border-b border-slate-200 dark:border-white/10 px-5 py-3.5">
              <div>
                <div className="font-bold text-sm flex items-center gap-2">
                  <KeyRound className="h-4 w-4 text-orange-500" />
                  Permissions for {permModalUser.username}
                </div>
                <div className="text-[11px] text-slate-400">
                  Role: {permModalUser.role} · {permModalUser.email}
                </div>
              </div>
              <button
                type="button"
                onClick={() => setPermModalUser(null)}
                className="rounded-lg p-1 text-slate-400 hover:bg-slate-100 dark:hover:bg-white/5"
              >
                <X className="h-4 w-4" />
              </button>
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

            <div className="flex items-center justify-end gap-2 border-t border-slate-200 dark:border-white/10 px-5 py-3 text-xs">
              <button
                type="button"
                onClick={() => setPermModalUser(null)}
                className="rounded-lg border border-slate-200 dark:border-white/10 px-3 py-1.5 font-medium"
              >
                Cancel
              </button>
              <button
                type="button"
                disabled={permModalUser.role === 'super_admin' || savePermsMut.isPending}
                onClick={() =>
                  savePermsMut.mutate({ userId: permModalUser.id, permissions: modalPerms })
                }
                className="inline-flex items-center gap-1.5 rounded-lg bg-orange-600 hover:bg-orange-500 disabled:opacity-50 px-4 py-1.5 font-semibold text-white"
              >
                <Check className="h-3.5 w-3.5" />
                {savePermsMut.isPending ? 'Saving...' : 'Save Permissions'}
              </button>
            </div>
          </div>
        </div>
      )}

      {/* User Behavioral Analytics & Activity Stream Inspector Drawer */}
      <UserAnalyticsDrawer
        userId={inspectAnalyticsUserId}
        onClose={() => setInspectAnalyticsUserId(null)}
        onToast={onToast}
      />
    </div>
  );
};
