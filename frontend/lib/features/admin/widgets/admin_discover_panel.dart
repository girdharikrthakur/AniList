import 'dart:convert';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:anitrack/core/theme/app_transitions.dart';
import 'package:anitrack/features/admin/models/admin_models.dart';
import 'package:anitrack/features/admin/providers/admin_provider.dart';
import 'package:anitrack/features/admin/widgets/admin_icons.dart';
import 'package:anitrack/features/admin/widgets/admin_ui.dart';
import 'package:anitrack/features/auth/models/user_model.dart';
import 'package:anitrack/shared/design_system/design_system.dart';
import 'package:anitrack/shared/widgets/error_state.dart';
import 'package:anitrack/shared/widgets/loading_shimmer.dart';

class AdminDiscoverPanel extends ConsumerStatefulWidget {
  final UserModel currentUser;

  const AdminDiscoverPanel({super.key, required this.currentUser});

  @override
  ConsumerState<AdminDiscoverPanel> createState() => _AdminDiscoverPanelState();
}

class _AdminDiscoverPanelState extends ConsumerState<AdminDiscoverPanel> {
  List<DiscoverRailConfigModel>? _draftRails;
  bool _dirty = false;
  bool _saving = false;

  List<DiscoverRailConfigModel> _parseRails(List<SystemSettingModel> settings) {
    final configSetting = settings.where((s) => s.key == 'discover_rails_config').firstOrNull;
    if (configSetting == null) return _defaultRails();
    final raw = configSetting.value;
    dynamic decoded = raw;
    if (raw is String) {
      try {
        decoded = jsonDecode(raw);
      } catch (_) {
        return _defaultRails();
      }
    }
    if (decoded is Map && decoded['rails'] is List) {
      return (decoded['rails'] as List)
          .whereType<Map>()
          .map((e) => DiscoverRailConfigModel.fromJson(Map<String, dynamic>.from(e)))
          .toList();
    }
    if (decoded is List) {
      return decoded
          .whereType<Map>()
          .map((e) => DiscoverRailConfigModel.fromJson(Map<String, dynamic>.from(e)))
          .toList();
    }
    return _defaultRails();
  }

  List<DiscoverRailConfigModel> _defaultRails() => const [
        DiscoverRailConfigModel(id: 'trending', title: 'Trending Now', type: 'builtin', enabled: true, limit: 15, icon: 'flame'),
        DiscoverRailConfigModel(id: 'seasonal', title: 'Popular This Season', type: 'builtin', enabled: true, limit: 15, icon: 'tv'),
        DiscoverRailConfigModel(id: 'top_rated', title: 'All-Time Masterpieces', type: 'builtin', enabled: true, limit: 20, icon: 'trophy'),
      ];

  Future<void> _saveRails() async {
    if (_draftRails == null) return;
    setState(() => _saving = true);
    final payload = _draftRails!.map((r) => r.toJson()).toList();
    final ok = await ref.read(adminActionsProvider.notifier).updateSetting('discover_rails_config', payload);
    if (!mounted) return;
    setState(() {
      _saving = false;
      if (ok) _dirty = false;
    });
    if (ok) {
      AniToast.success(context, 'Saved Discover rails configuration');
    } else {
      AniToast.error(
        context,
        ref.read(adminActionsProvider.notifier).lastError ?? 'Failed to save Discover rails (Super Admin required)',
      );
    }
  }

  Future<void> _showAddRailDialog() async {
    final titleCtrl = TextEditingController();
    final genreCtrl = TextEditingController();
    final tagsCtrl = TextEditingController();
    final limitCtrl = TextEditingController(text: '15');

    await showAniDialog<void>(
      context: context,
      builder: (ctx) => AniDialog(
        title: 'Add Custom Discover Rail',
        maxWidth: 460,
        actions: [
          AniButton.ghost(onPressed: () => Navigator.pop(ctx), label: 'Cancel'),
          AniButton.primary(
            label: 'Add Rail',
            onPressed: () {
              final title = titleCtrl.text.trim();
              if (title.isEmpty) {
                AniToast.warning(ctx, 'Enter a rail title');
                return;
              }
              final tags = tagsCtrl.text
                  .split(',')
                  .map((e) => e.trim())
                  .where((e) => e.isNotEmpty)
                  .toList();
              final rail = DiscoverRailConfigModel(
                id: 'custom_${DateTime.now().millisecondsSinceEpoch}',
                title: title,
                type: tags.isNotEmpty ? 'custom' : 'genre',
                genre: genreCtrl.text.trim().isEmpty ? null : genreCtrl.text.trim(),
                tags: tags,
                enabled: true,
                limit: int.tryParse(limitCtrl.text.trim()) ?? 15,
              );
              setState(() {
                _draftRails = [...?_draftRails, rail];
                _dirty = true;
              });
              Navigator.pop(ctx);
            },
          ),
        ],
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            TextField(
              controller: titleCtrl,
              decoration: const InputDecoration(labelText: 'Rail Title *', isDense: true),
            ),
            const SizedBox(height: 10),
            TextField(
              controller: genreCtrl,
              decoration: const InputDecoration(labelText: 'Genre Filter (e.g. Action)', isDense: true),
            ),
            const SizedBox(height: 10),
            TextField(
              controller: tagsCtrl,
              decoration: const InputDecoration(labelText: 'Tags (comma separated)', isDense: true),
            ),
            const SizedBox(height: 10),
            TextField(
              controller: limitCtrl,
              keyboardType: TextInputType.number,
              decoration: const InputDecoration(labelText: 'Items Limit', isDense: true),
            ),
          ],
        ),
      ),
    ).whenComplete(() {
      titleCtrl.dispose();
      genreCtrl.dispose();
      tagsCtrl.dispose();
      limitCtrl.dispose();
    });
  }

  @override
  Widget build(BuildContext context) {
    final p = AdminPalette.of(context);
    final settingsAsync = ref.watch(adminSettingsProvider);
    final genresAsync = ref.watch(adminAnimeGenresProvider);
    final canEdit = widget.currentUser.isSuperAdmin;

    return SingleChildScrollView(
      padding: const EdgeInsets.all(16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          AdminPageHeader(
            title: 'Discover Rails & Shelves',
            subtitle: 'Configure the ordering, visibility, and genre/tag shelves displayed on the Discover home.',
            icon: AdminIconKind.sliders,
            actions: [
              AdminActionButton(
                label: 'Reload',
                icon: AdminIconKind.refresh,
                onPressed: () {
                  setState(() {
                    _draftRails = null;
                    _dirty = false;
                  });
                  ref.invalidate(adminSettingsProvider);
                },
              ),
              if (canEdit) ...[
                AdminActionButton(
                  label: 'Add Rail',
                  icon: AdminIconKind.plus,
                  onPressed: _draftRails != null ? _showAddRailDialog : null,
                ),
                AdminActionButton(
                  label: _saving ? 'Saving...' : 'Save Order & Visibility',
                  icon: AdminIconKind.checkCircle,
                  isPrimary: true,
                  isLoading: _saving,
                  onPressed: (_dirty && !_saving) ? _saveRails : null,
                ),
              ],
            ],
          ),
          const SizedBox(height: 16),

          settingsAsync.when(
            loading: () => const ShimmerAdminListSkeleton(itemCount: 5, shrinkWrap: true, padding: EdgeInsets.zero),
            error: (e, _) => ErrorStateWidget.fromError(
              error: e,
              subject: 'discover rails',
              compact: true,
              onRetry: () => ref.invalidate(adminSettingsProvider),
            ),
            data: (settings) {
              _draftRails ??= _parseRails(settings);
              final rails = _draftRails!;

              return Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  if (!canEdit) ...[
                    AdminCard(
                      padding: const EdgeInsets.all(12),
                      borderColor: AdminPalette.amber.withValues(alpha: 0.35),
                      backgroundColor: AdminPalette.amber.withValues(alpha: 0.08),
                      child: Row(
                        children: [
                          const AdminIcon(AdminIconKind.lock, size: 15, color: AdminPalette.amber),
                          const SizedBox(width: 8),
                          Expanded(
                            child: Text(
                              'Read-only preview. Super Admin privileges are required to persist Discover rail updates.',
                              style: TextStyle(fontSize: 12, color: p.textSecondary),
                            ),
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(height: 12),
                  ],
                  ListView.separated(
                    shrinkWrap: true,
                    physics: const NeverScrollableScrollPhysics(),
                    itemCount: rails.length,
                    separatorBuilder: (_, _) => const SizedBox(height: 8),
                    itemBuilder: (_, idx) {
                      final rail = rails[idx];
                      return AdminCard(
                        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
                        child: Row(
                          children: [
                            Container(
                              width: 28,
                              height: 28,
                              alignment: Alignment.center,
                              decoration: BoxDecoration(
                                color: p.brandSoft,
                                borderRadius: BorderRadius.circular(7),
                              ),
                              child: Text(
                                '${idx + 1}',
                                style: TextStyle(
                                  fontSize: 12,
                                  fontWeight: FontWeight.w700,
                                  color: p.brand,
                                  fontFeatures: const [FontFeature.tabularFigures()],
                                ),
                              ),
                            ),
                            const SizedBox(width: 12),
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Row(
                                    children: [
                                      Flexible(
                                        child: Text(
                                          rail.title,
                                          maxLines: 1,
                                          overflow: TextOverflow.ellipsis,
                                          style: TextStyle(
                                            fontSize: 13.5,
                                            fontWeight: FontWeight.w600,
                                            color: p.textPrimary,
                                          ),
                                        ),
                                      ),
                                      const SizedBox(width: 8),
                                      AdminStatusPill(
                                        label: rail.type.toUpperCase(),
                                        color: rail.type == 'builtin' ? AdminPalette.sky : AdminPalette.indigo,
                                      ),
                                    ],
                                  ),
                                  const SizedBox(height: 3),
                                  Text(
                                    [
                                      if (rail.genre != null && rail.genre!.isNotEmpty) 'Genre: ${rail.genre}',
                                      if (rail.tags.isNotEmpty) 'Tags: ${rail.tags.join(', ')}',
                                      'Limit: ${rail.unlimited ? 'Unlimited' : rail.limit}',
                                    ].join(' · '),
                                    style: TextStyle(fontSize: 11.5, color: p.textMuted),
                                  ),
                                ],
                              ),
                            ),
                            if (canEdit) ...[
                              IconButton(
                                tooltip: 'Move Up',
                                icon: AdminIcon(AdminIconKind.chevronLeft, size: 15, color: p.textMuted),
                                onPressed: idx > 0
                                    ? () {
                                        setState(() {
                                          final item = rails.removeAt(idx);
                                          rails.insert(idx - 1, item);
                                          _dirty = true;
                                        });
                                      }
                                    : null,
                              ),
                              IconButton(
                                tooltip: 'Move Down',
                                icon: AdminIcon(AdminIconKind.chevronRight, size: 15, color: p.textMuted),
                                onPressed: idx < rails.length - 1
                                    ? () {
                                        setState(() {
                                          final item = rails.removeAt(idx);
                                          rails.insert(idx + 1, item);
                                          _dirty = true;
                                        });
                                      }
                                    : null,
                              ),
                              Switch.adaptive(
                                value: rail.enabled,
                                activeTrackColor: AdminPalette.orange.withValues(alpha: 0.45),
                                activeThumbColor: AdminPalette.orange,
                                onChanged: (v) => setState(() {
                                  rails[idx] = rail.copyWith(enabled: v);
                                  _dirty = true;
                                }),
                              ),
                              if (rail.type != 'builtin')
                                IconButton(
                                  tooltip: 'Remove Rail',
                                  icon: const AdminIcon(AdminIconKind.trash, size: 15, color: AdminPalette.rose),
                                  onPressed: () => setState(() {
                                    rails.removeAt(idx);
                                    _dirty = true;
                                  }),
                                ),
                            ] else
                              AdminStatusPill(
                                label: rail.enabled ? 'ENABLED' : 'HIDDEN',
                                color: rail.enabled ? AdminPalette.emerald : p.textMuted,
                              ),
                          ],
                        ),
                      );
                    },
                  ),
                  const SizedBox(height: 16),
                  genresAsync.when(
                    loading: () => const SizedBox.shrink(),
                    error: (_, _) => const SizedBox.shrink(),
                    data: (genres) => AdminCard(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            'Catalog Genre Coverage',
                            style: TextStyle(fontSize: 13.5, fontWeight: FontWeight.w600, color: p.textPrimary),
                          ),
                          const SizedBox(height: 8),
                          Wrap(
                            spacing: 8,
                            runSpacing: 8,
                            children: genres.take(18).map((g) {
                              return AdminStatusPill(
                                label: '${g.name} (${g.count})',
                                color: p.textSecondary,
                              );
                            }).toList(),
                          ),
                        ],
                      ),
                    ),
                  ),
                ],
              );
            },
          ),
        ],
      ),
    );
  }
}
