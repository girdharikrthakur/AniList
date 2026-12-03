import 'dart:math';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_symbols_icons/symbols.dart';
import 'package:anitrack/core/constants/app_spacing.dart';
import 'package:anitrack/core/theme/app_transitions.dart';
import 'package:anitrack/features/admin/models/admin_models.dart';
import 'package:anitrack/features/admin/providers/admin_provider.dart';
import 'package:anitrack/features/admin/widgets/admin_icons.dart';
import 'package:anitrack/features/admin/widgets/admin_ui.dart';
import 'package:anitrack/features/auth/models/user_model.dart';
import 'package:anitrack/shared/design_system/design_system.dart';
import 'package:anitrack/shared/widgets/error_state.dart';
import 'package:anitrack/shared/widgets/loading_shimmer.dart';

class AdminUsersPanel extends ConsumerStatefulWidget {
  final UserModel currentUser;

  const AdminUsersPanel({super.key, required this.currentUser});

  @override
  ConsumerState<AdminUsersPanel> createState() => _AdminUsersPanelState();
}

class _AdminUsersPanelState extends ConsumerState<AdminUsersPanel> {
  final TextEditingController _searchCtrl = TextEditingController();
  String _search = '';
  final Set<int> _selectedIds = <int>{};

  @override
  void dispose() {
    _searchCtrl.dispose();
    super.dispose();
  }

  String _generateStrongPassword() {
    const chars = 'ABCDEFGHJKLMNPQRSTUVWXYZabcdefghijkmnopqrstuvwxyz23456789!@#\$%&*';
    final rng = Random.secure();
    return List.generate(14, (_) => chars[rng.nextInt(chars.length)]).join();
  }

  void _reportAction(bool ok, String successMsg, String fallbackErr) {
    if (!mounted) return;
    if (ok) {
      AniToast.success(context, successMsg);
    } else {
      AniToast.error(context, ref.read(adminActionsProvider.notifier).lastError ?? fallbackErr);
    }
  }

  @override
  Widget build(BuildContext context) {
    final p = AdminPalette.of(context);
    final usersAsync = ref.watch(adminUsersProvider(_search));
    final catalog = ref.watch(adminPermissionsCatalogProvider).valueOrNull;
    const roles = ['user', 'analyst', 'moderator', 'catalog_editor', 'admin', 'super_admin'];
    final canManageUsers = widget.currentUser.isSuperAdmin;
    final canModerate = widget.currentUser.canModerate;

    return Padding(
      padding: const EdgeInsets.all(16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          AdminPageHeader(
            title: 'Users & RBAC Permissions',
            subtitle: 'Manage staff roles, granular permission overrides, account status, and bulk moderation.',
            icon: AdminIconKind.users,
            actions: [
              AdminActionButton(
                label: 'Refresh',
                icon: AdminIconKind.refresh,
                onPressed: () => ref.invalidate(adminUsersProvider),
              ),
              if (canManageUsers)
                AdminActionButton(
                  label: 'Create User',
                  icon: AdminIconKind.plus,
                  isPrimary: true,
                  onPressed: () => _showCreateUserDialog(catalog),
                ),
            ],
          ),
          const SizedBox(height: 14),

          AdminCard(
            padding: const EdgeInsets.all(12),
            child: Row(
              children: [
                Expanded(
                  child: AdminSearchInput(
                    controller: _searchCtrl,
                    hintText: 'Search users by username, email, or role...',
                    onSubmitted: (v) => setState(() => _search = v.trim()),
                    onClear: () => setState(() => _search = ''),
                  ),
                ),
                const SizedBox(width: 8),
                AdminActionButton(
                  label: 'Filter',
                  icon: AdminIconKind.search,
                  isPrimary: true,
                  onPressed: () => setState(() => _search = _searchCtrl.text.trim()),
                ),
              ],
            ),
          ),
          const SizedBox(height: 12),

          if (canManageUsers && _selectedIds.isNotEmpty) ...[
            AdminCard(
              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
              borderColor: p.brandBorder,
              backgroundColor: p.brandSoft,
              child: Wrap(
                spacing: 8,
                runSpacing: 8,
                crossAxisAlignment: WrapCrossAlignment.center,
                children: [
                  Text(
                    '${_selectedIds.length} user(s) selected',
                    style: TextStyle(fontSize: 12.5, fontWeight: FontWeight.w700, color: p.textPrimary),
                  ),
                  AdminActionButton(
                    label: 'Clear',
                    onPressed: () => setState(() => _selectedIds.clear()),
                  ),
                  AdminActionButton(
                    label: 'Suspend',
                    icon: AdminIconKind.lock,
                    onPressed: () async {
                      final ok = await ref
                          .read(adminActionsProvider.notifier)
                          .bulkUserAction(_selectedIds.toList(), 'suspend');
                      if (!mounted) return;
                      if (ok) setState(() => _selectedIds.clear());
                      _reportAction(ok, 'Suspended selected users', 'Bulk suspend denied');
                    },
                  ),
                  AdminActionButton(
                    label: 'Bulk Delete (${_selectedIds.length})',
                    icon: AdminIconKind.trash,
                    isPrimary: true,
                    isDestructive: true,
                    onPressed: () async {
                      final confirmed = await AniDialog.confirm(
                        context: context,
                        icon: Symbols.delete,
                        title: 'Delete ${_selectedIds.length} user(s)?',
                        message: 'This permanently deletes the selected accounts.',
                        confirmLabel: 'Delete',
                        isDestructive: true,
                      );
                      if (!confirmed || !mounted) return;
                      final ok = await ref
                          .read(adminActionsProvider.notifier)
                          .bulkUserAction(_selectedIds.toList(), 'delete');
                      if (!mounted) return;
                      if (ok) setState(() => _selectedIds.clear());
                      _reportAction(ok, 'Deleted selected users', 'Bulk user delete denied');
                    },
                  ),
                ],
              ),
            ),
            const SizedBox(height: 10),
          ],

          Expanded(
            child: usersAsync.when(
              loading: () => const ShimmerAdminListSkeleton(),
              error: (e, _) => ErrorStateWidget.fromError(
                error: e,
                subject: 'users',
                compact: true,
                onRetry: () => ref.invalidate(adminUsersProvider),
              ),
              data: (users) {
                if (users.isEmpty) {
                  return const SingleChildScrollView(
                    child: AdminEmptyState(
                      icon: AdminIconKind.users,
                      title: 'No Users Found',
                      message: 'Adjust your search query to find accounts.',
                    ),
                  );
                }
                return ListView.separated(
                  itemCount: users.length,
                  separatorBuilder: (_, _) => const SizedBox(height: 8),
                  itemBuilder: (_, idx) {
                    final u = users[idx];
                    final selected = _selectedIds.contains(u.id);
                    final canToggleStatus = canModerate &&
                        u.id != widget.currentUser.id &&
                        (canManageUsers || (u.role != 'admin' && u.role != 'super_admin'));

                    final actions = Wrap(
                      spacing: 8,
                      runSpacing: 8,
                      crossAxisAlignment: WrapCrossAlignment.center,
                      children: [
                        if (canManageUsers)
                          AniDropdown<String>(
                            value: roles.contains(u.role) ? u.role : 'user',
                            width: 140,
                            height: 32,
                            enabled: u.id != widget.currentUser.id,
                            prefixIcon: Symbols.admin_panel_settings,
                            menuAlign: Alignment.centerRight,
                            menuMinWidth: 185,
                            items: roles.map((r) => AniDropdownItem(value: r, label: r)).toList(),
                            onChanged: (newRole) async {
                              if (newRole == u.role) return;
                              final confirmed = await AniDialog.confirm(
                                context: context,
                                icon: Symbols.admin_panel_settings,
                                title: 'Change User Role',
                                message: 'Change ${u.username} from "${u.role}" to "$newRole"?',
                                confirmLabel: 'Update Role',
                              );
                              if (!confirmed || !mounted) return;
                              final ok = await ref
                                  .read(adminActionsProvider.notifier)
                                  .updateUserRole(u.id, newRole);
                              _reportAction(ok, 'Updated ${u.username} to $newRole', 'Role update denied');
                            },
                          )
                        else
                          AdminStatusPill(label: u.role.toUpperCase(), color: AdminPalette.indigo),
                        if (canManageUsers)
                          AdminActionButton(
                            label: 'Permissions',
                            icon: AdminIconKind.key,
                            onPressed: () => _showEditPermissionsDialog(u, catalog),
                          ),
                        if (canToggleStatus)
                          AdminActionButton(
                            label: u.isActive ? 'Suspend' : 'Activate',
                            isDestructive: u.isActive,
                            onPressed: () async {
                              final nextActive = !u.isActive;
                              final confirmed = await AniDialog.confirm(
                                context: context,
                                icon: nextActive ? Symbols.check_circle : Symbols.block,
                                title: nextActive ? 'Activate User' : 'Suspend User',
                                message: '${nextActive ? 'Reactivate' : 'Suspend'} account "${u.username}"?',
                                confirmLabel: nextActive ? 'Activate' : 'Suspend',
                                isDestructive: !nextActive,
                              );
                              if (!confirmed || !mounted) return;
                              final ok = await ref
                                  .read(adminActionsProvider.notifier)
                                  .updateUserStatus(u.id, nextActive);
                              _reportAction(
                                ok,
                                '${u.username} ${nextActive ? 'activated' : 'suspended'}',
                                'Action denied',
                              );
                            },
                          ),
                      ],
                    );

                    final info = Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Row(
                          children: [
                            Flexible(
                              child: Text(
                                '${u.username} (${u.email})',
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: TextStyle(fontSize: 13, fontWeight: FontWeight.w600, color: p.textPrimary),
                              ),
                            ),
                            if (u.countryCode != null && u.countryCode!.isNotEmpty) ...[
                              const SizedBox(width: 6),
                              AdminStatusPill(label: u.countryCode!.toUpperCase(), color: p.brand),
                            ],
                          ],
                        ),
                        const SizedBox(height: 3),
                        Text(
                          '${u.watchlistCount} watchlist · ${u.ratingsCount} ratings · ${u.isActive ? 'Active' : 'Suspended'} · ${u.permissions.length} perms${u.hasCustomPermissions ? ' (custom)' : ''}',
                          style: TextStyle(fontSize: 11.5, color: p.textMuted),
                        ),
                      ],
                    );

                    return AdminCard(
                      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
                      borderColor: selected ? p.brandBorder : null,
                      child: LayoutBuilder(
                        builder: (context, constraints) {
                          if (constraints.maxWidth < 740) {
                            return Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Row(
                                  children: [
                                    if (canManageUsers)
                                      Checkbox(
                                        value: selected,
                                        activeColor: AdminPalette.orange,
                                        onChanged: (_) => setState(() {
                                          if (selected) {
                                            _selectedIds.remove(u.id);
                                          } else {
                                            _selectedIds.add(u.id);
                                          }
                                        }),
                                      ),
                                    Expanded(child: info),
                                  ],
                                ),
                                const SizedBox(height: 8),
                                actions,
                              ],
                            );
                          }
                          return Row(
                            children: [
                              if (canManageUsers)
                                Checkbox(
                                  value: selected,
                                  activeColor: AdminPalette.orange,
                                  onChanged: (_) => setState(() {
                                    if (selected) {
                                      _selectedIds.remove(u.id);
                                    } else {
                                      _selectedIds.add(u.id);
                                    }
                                  }),
                                ),
                              Expanded(child: info),
                              const SizedBox(width: 12),
                              actions,
                            ],
                          );
                        },
                      ),
                    );
                  },
                );
              },
            ),
          ),
        ],
      ),
    );
  }

  Future<void> _showCreateUserDialog(AdminPermissionsCatalogModel? catalog) async {
    final emailCtrl = TextEditingController();
    final usernameCtrl = TextEditingController();
    final passwordCtrl = TextEditingController(text: _generateStrongPassword());
    const roles = ['user', 'analyst', 'moderator', 'catalog_editor', 'admin', 'super_admin'];
    var selectedRole = 'user';
    var isActive = true;
    var isVerified = true;
    var customPerms = <String>{...(catalog?.roleDefaults['user'] ?? const <String>[])};
    var useCustom = false;
    var saving = false;

    await showAniDialog<void>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setModalState) => AniDialog(
          icon: Symbols.person_add,
          title: 'Create User & Permissions',
          maxWidth: 540,
          actions: [
            AniButton.ghost(onPressed: saving ? null : () => Navigator.pop(ctx), label: 'Cancel'),
            AniButton.primary(
              isLoading: saving,
              label: saving ? 'Creating...' : 'Create User',
              onPressed: saving
                  ? null
                  : () async {
                      final email = emailCtrl.text.trim();
                      final username = usernameCtrl.text.trim();
                      final password = passwordCtrl.text;
                      if (email.isEmpty || !email.contains('@') || username.length < 3 || password.length < 8) {
                        AniToast.warning(ctx, 'Enter valid email, 3+ char username, and 8+ char password');
                        return;
                      }
                      setModalState(() => saving = true);
                      final ok = await ref.read(adminActionsProvider.notifier).createUser({
                        'email': email,
                        'username': username,
                        'password': password,
                        'role': selectedRole,
                        'is_active': isActive,
                        'is_verified': isVerified,
                        'permissions': useCustom ? customPerms.toList() : null,
                      });
                      if (!ctx.mounted) return;
                      setModalState(() => saving = false);
                      if (ok) {
                        Navigator.pop(ctx);
                        if (mounted) AniToast.success(context, 'Created user $username');
                      } else {
                        _reportAction(false, '', 'Failed to create user');
                      }
                    },
            ),
          ],
          child: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                TextField(controller: emailCtrl, decoration: const InputDecoration(labelText: 'Email *', isDense: true)),
                const SizedBox(height: 10),
                TextField(controller: usernameCtrl, decoration: const InputDecoration(labelText: 'Username *', isDense: true)),
                const SizedBox(height: 10),
                Row(
                  children: [
                    Expanded(
                      child: TextField(
                        controller: passwordCtrl,
                        decoration: const InputDecoration(labelText: 'Initial Password *', isDense: true),
                      ),
                    ),
                    const SizedBox(width: 8),
                    IconButton(
                      tooltip: 'Generate password',
                      icon: const Icon(Symbols.refresh),
                      onPressed: () => setModalState(() => passwordCtrl.text = _generateStrongPassword()),
                    ),
                  ],
                ),
                const SizedBox(height: 10),
                AniDropdownFormField<String>(
                  value: selectedRole,
                  label: 'Base Role Preset',
                  prefixIcon: Symbols.badge,
                  isDense: true,
                  height: AppDimensions.controlMd,
                  items: roles.map((r) => AniDropdownItem(value: r, label: r)).toList(),
                  onChanged: (v) {
                    setModalState(() {
                      selectedRole = v;
                      useCustom = false;
                      customPerms = {...(catalog?.roleDefaults[v] ?? const <String>[])};
                    });
                  },
                ),
                const SizedBox(height: 8),
                Wrap(
                  spacing: 12,
                  runSpacing: 8,
                  children: [
                    AniFilterChip(
                      label: 'Active',
                      isSelected: isActive,
                      onSelected: (v) => setModalState(() => isActive = v),
                    ),
                    AniFilterChip(
                      label: 'Email Verified',
                      isSelected: isVerified,
                      onSelected: (v) => setModalState(() => isVerified = v),
                    ),
                  ],
                ),
                if (catalog != null) ...[
                  const SizedBox(height: 12),
                  const Text('Permissions', style: TextStyle(fontWeight: FontWeight.w700)),
                  for (final perm in catalog.permissions)
                    CheckboxListTile(
                      dense: true,
                      contentPadding: EdgeInsets.zero,
                      value: selectedRole == 'super_admin' || customPerms.contains(perm.key),
                      title: Text(perm.label, style: const TextStyle(fontSize: 13)),
                      subtitle: Text(perm.description, style: const TextStyle(fontSize: 11)),
                      onChanged: selectedRole == 'super_admin'
                          ? null
                          : (checked) {
                              setModalState(() {
                                useCustom = true;
                                if (checked == true) {
                                  customPerms.add(perm.key);
                                } else {
                                  customPerms.remove(perm.key);
                                }
                              });
                            },
                    ),
                ],
              ],
            ),
          ),
        ),
      ),
    ).whenComplete(() {
      emailCtrl.dispose();
      usernameCtrl.dispose();
      passwordCtrl.dispose();
    });
  }

  Future<void> _showEditPermissionsDialog(AdminUserItemModel user, AdminPermissionsCatalogModel? catalog) async {
    if (catalog == null) {
      AniToast.warning(context, 'Permissions catalog not loaded yet');
      return;
    }
    var selected = <String>{...user.permissions};
    var saving = false;

    await showAniDialog<void>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setModalState) => AniDialog(
          icon: Symbols.key,
          title: 'Permissions · ${user.username} (${user.role})',
          maxWidth: 520,
          actions: [
            if (user.role != 'super_admin')
              AniButton.ghost(
                label: 'Reset Defaults',
                onPressed: saving
                    ? null
                    : () async {
                        setModalState(() => saving = true);
                        final ok = await ref
                            .read(adminActionsProvider.notifier)
                            .updateUserPermissions(user.id, null);
                        if (!ctx.mounted) return;
                        Navigator.pop(ctx);
                        _reportAction(ok, 'Reset ${user.username} permissions', 'Failed to reset permissions');
                      },
              ),
            AniButton.ghost(onPressed: saving ? null : () => Navigator.pop(ctx), label: 'Cancel'),
            AniButton.primary(
              isLoading: saving,
              label: 'Save',
              onPressed: saving || user.role == 'super_admin'
                  ? null
                  : () async {
                      setModalState(() => saving = true);
                      final ok = await ref
                          .read(adminActionsProvider.notifier)
                          .updateUserPermissions(user.id, selected.toList());
                      if (!ctx.mounted) return;
                      Navigator.pop(ctx);
                      _reportAction(ok, 'Saved permissions for ${user.username}', 'Failed to update permissions');
                    },
            ),
          ],
          child: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                for (final perm in catalog.permissions)
                  CheckboxListTile(
                    dense: true,
                    contentPadding: EdgeInsets.zero,
                    value: user.role == 'super_admin' || selected.contains(perm.key),
                    title: Text(perm.label, style: const TextStyle(fontSize: 13)),
                    subtitle: Text(perm.description, style: const TextStyle(fontSize: 11)),
                    onChanged: user.role == 'super_admin'
                        ? null
                        : (checked) {
                            setModalState(() {
                              if (checked == true) {
                                selected.add(perm.key);
                              } else {
                                selected.remove(perm.key);
                              }
                            });
                          },
                  ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
