import 'package:cached_network_image/cached_network_image.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_symbols_icons/symbols.dart';
import 'package:anitrack/features/admin/models/admin_models.dart';
import 'package:anitrack/features/admin/providers/admin_provider.dart';
import 'package:anitrack/features/admin/widgets/admin_icons.dart';
import 'package:anitrack/features/admin/widgets/admin_ui.dart';
import 'package:anitrack/features/auth/models/user_model.dart';
import 'package:anitrack/features/community/providers/tournament_provider.dart';
import 'package:anitrack/shared/design_system/design_system.dart';
import 'package:anitrack/shared/widgets/anime_catalog_picker_dialog.dart';
import 'package:anitrack/shared/widgets/error_state.dart';
import 'package:anitrack/shared/widgets/loading_shimmer.dart';

class AdminTournamentsPanel extends ConsumerStatefulWidget {
  final UserModel currentUser;

  const AdminTournamentsPanel({super.key, required this.currentUser});

  @override
  ConsumerState<AdminTournamentsPanel> createState() => _AdminTournamentsPanelState();
}

class _AdminTournamentsPanelState extends ConsumerState<AdminTournamentsPanel> {
  Future<void> _openTournamentEditor({AdminTournamentModel? existing}) async {
    final titleCtrl = TextEditingController(
      text: existing?.title ?? '${DateTime.now().year} Community Anime Championship',
    );
    var season = existing?.season ?? 'FALL';
    final yearCtrl = TextEditingController(
      text: '${existing?.year ?? DateTime.now().year}',
    );
    var status = existing?.status ?? 'active';
    final competitors = <({int id, String title, String? cover})>[
      if (existing != null)
        for (final c in existing.competitors)
          (id: c.animeId, title: c.title, cover: c.coverImage),
    ];
    var saving = false;

    await AniDialog.show<void>(
      context: context,
      icon: Symbols.emoji_events,
      title: existing == null ? 'Create Tournament Bracket' : 'Edit Tournament',
      maxWidth: 580,
      child: StatefulBuilder(
        builder: (ctx, setModalState) {
          final p = AdminPalette.of(ctx);
          final validBracketSize =
              competitors.length == 2 || competitors.length == 4 || competitors.length == 8;

          return SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                TextField(
                  controller: titleCtrl,
                  decoration: const InputDecoration(
                    labelText: 'Tournament Title *',
                    hintText: 'Spring 2026 Showdown',
                    isDense: true,
                  ),
                ),
                const SizedBox(height: 10),
                Row(
                  children: [
                    Expanded(
                      child: AniDropdownFormField<String>(
                        value: const ['WINTER', 'SPRING', 'SUMMER', 'FALL'].contains(season)
                            ? season
                            : 'FALL',
                        label: 'Season',
                        items: const [
                          AniDropdownItem(value: 'WINTER', label: 'WINTER'),
                          AniDropdownItem(value: 'SPRING', label: 'SPRING'),
                          AniDropdownItem(value: 'SUMMER', label: 'SUMMER'),
                          AniDropdownItem(value: 'FALL', label: 'FALL'),
                        ],
                        onChanged: (v) => setModalState(() => season = v),
                      ),
                    ),
                    const SizedBox(width: 10),
                    SizedBox(
                      width: 100,
                      child: TextField(
                        controller: yearCtrl,
                        keyboardType: TextInputType.number,
                        decoration: const InputDecoration(labelText: 'Year', isDense: true),
                      ),
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: AniDropdownFormField<String>(
                        value: status,
                        label: 'Status',
                        items: const [
                          AniDropdownItem(value: 'active', label: 'Active (Live)'),
                          AniDropdownItem(value: 'draft', label: 'Draft (Hidden)'),
                          AniDropdownItem(value: 'completed', label: 'Completed'),
                        ],
                        onChanged: (v) => setModalState(() => status = v),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 14),
                Row(
                  children: [
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            'Bracket Competitors (${competitors.length}/8)',
                            style: TextStyle(
                              fontSize: 13,
                              fontWeight: FontWeight.w700,
                              color: p.textPrimary,
                            ),
                          ),
                          Text(
                            'Pick 2 (Final), 4 (Semifinals), or 8 (Quarterfinals) seeded anime.',
                            style: TextStyle(fontSize: 11, color: p.textMuted),
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(width: 8),
                    AniButton.tonal(
                      size: AniButtonSize.small,
                      icon: Symbols.add,
                      label: 'Add Anime',
                      onPressed: competitors.length >= 8
                          ? null
                          : () async {
                              final picked = await AnimeCatalogPickerDialog.show(
                                ctx,
                                ref,
                                title: 'Select Competitor #${competitors.length + 1}',
                              );
                              if (picked == null) return;
                              if (competitors.any((c) => c.id == picked.id)) {
                                if (ctx.mounted) {
                                  AniToast.info(ctx, '${picked.displayTitle} is already in this bracket.');
                                }
                                return;
                              }
                              setModalState(() {
                                competitors.add((
                                  id: picked.id,
                                  title: picked.displayTitle,
                                  cover: picked.coverImageMedium ?? picked.coverImageLarge,
                                ));
                              });
                            },
                    ),
                  ],
                ),
                const SizedBox(height: 10),
                if (competitors.isEmpty)
                  Container(
                    padding: const EdgeInsets.all(16),
                    decoration: BoxDecoration(
                      borderRadius: BorderRadius.circular(10),
                      border: Border.all(color: p.border),
                    ),
                    alignment: Alignment.center,
                    child: Text(
                      'No competitors selected yet. Add 2, 4, or 8 anime from the catalog.',
                      style: TextStyle(fontSize: 12, color: p.textMuted),
                    ),
                  )
                else
                  Column(
                    children: List.generate(competitors.length, (i) {
                      final comp = competitors[i];
                      return Container(
                        margin: const EdgeInsets.only(bottom: 6),
                        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
                        decoration: BoxDecoration(
                          color: p.surfaceElevated,
                          borderRadius: BorderRadius.circular(8),
                          border: Border.all(color: p.border),
                        ),
                        child: Row(
                          children: [
                            Text(
                              '#${i + 1}',
                              style: TextStyle(
                                fontSize: 11.5,
                                fontFamily: 'monospace',
                                fontWeight: FontWeight.w700,
                                color: p.brand,
                              ),
                            ),
                            const SizedBox(width: 8),
                            if (comp.cover != null && comp.cover!.isNotEmpty)
                              ClipRRect(
                                borderRadius: BorderRadius.circular(4),
                                child: CachedNetworkImage(
                                  imageUrl: comp.cover!,
                                  width: 24,
                                  height: 34,
                                  fit: BoxFit.cover,
                                  errorWidget: (_, _, _) => const SizedBox(width: 24, height: 34),
                                ),
                              ),
                            const SizedBox(width: 8),
                            Expanded(
                              child: Text(
                                comp.title,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: TextStyle(fontSize: 12.5, fontWeight: FontWeight.w600, color: p.textPrimary),
                              ),
                            ),
                            IconButton(
                              tooltip: 'Remove',
                              visualDensity: VisualDensity.compact,
                              icon: const Icon(Symbols.close, size: 16),
                              onPressed: () => setModalState(() => competitors.removeAt(i)),
                            ),
                          ],
                        ),
                      );
                    }),
                  ),
                if (competitors.isNotEmpty && !validBracketSize)
                  Padding(
                    padding: const EdgeInsets.only(top: 6),
                    child: Text(
                      'Select 2, 4, or 8 competitors to form a balanced elimination bracket.',
                      style: const TextStyle(fontSize: 11.5, color: AdminPalette.amber, fontWeight: FontWeight.w600),
                    ),
                  ),
                const SizedBox(height: 16),
                Row(
                  mainAxisAlignment: MainAxisAlignment.end,
                  children: [
                    AniButton.ghost(
                      onPressed: saving ? null : () => Navigator.of(ctx, rootNavigator: true).pop(),
                      label: 'Cancel',
                    ),
                    const SizedBox(width: 8),
                    AniButton.primary(
                      isLoading: saving,
                      label: saving
                          ? 'Saving...'
                          : (existing == null ? 'Create Tournament' : 'Save Changes'),
                      onPressed: (saving || !validBracketSize)
                          ? null
                          : () async {
                              final title = titleCtrl.text.trim();
                              final year = int.tryParse(yearCtrl.text.trim()) ?? DateTime.now().year;
                              if (title.length < 2) {
                                AniToast.warning(ctx, 'Enter a tournament title.');
                                return;
                              }
                              setModalState(() => saving = true);
                              final notifier = ref.read(adminActionsProvider.notifier);
                              final ok = existing == null
                                  ? await notifier.createTournament(
                                      title: title,
                                      season: season,
                                      year: year,
                                      status: status,
                                      animeIds: competitors.map((c) => c.id).toList(),
                                    )
                                  : await notifier.updateTournament(
                                      tournamentId: existing.id,
                                      title: title,
                                      season: season,
                                      year: year,
                                      status: status,
                                      animeIds: competitors.map((c) => c.id).toList(),
                                    );
                              if (!ctx.mounted) return;
                              setModalState(() => saving = false);
                              if (ok) {
                                ref.invalidate(seasonalTournamentProvider);
                                ref.invalidate(communityTournamentsProvider);
                                Navigator.of(ctx, rootNavigator: true).pop();
                                if (mounted) {
                                  AniToast.success(
                                    context,
                                    existing == null ? 'Tournament created!' : 'Tournament updated!',
                                  );
                                }
                              } else {
                                AniToast.error(
                                  ctx,
                                  notifier.lastError ?? 'Failed to save tournament',
                                );
                              }
                            },
                    ),
                  ],
                ),
              ],
            ),
          );
        },
      ),
    );

    Future.delayed(const Duration(milliseconds: 250), () {
      titleCtrl.dispose();
      yearCtrl.dispose();
    });
  }

  @override
  Widget build(BuildContext context) {
    final p = AdminPalette.of(context);
    final tournamentsAsync = ref.watch(adminTournamentsProvider);
    final canManage = widget.currentUser.canManageCatalog;

    return Padding(
      padding: const EdgeInsets.all(16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          AdminPageHeader(
            title: 'Seasonal & Community Tournaments',
            subtitle: 'Create custom bracket faceoffs, seed 2/4/8 catalog contenders, activate live voting, or reset rounds.',
            icon: AdminIconKind.trophy,
            iconColor: AdminPalette.amber,
            actions: [
              AdminActionButton(
                label: 'Refresh',
                icon: AdminIconKind.refresh,
                onPressed: () => ref.invalidate(adminTournamentsProvider),
              ),
              if (canManage)
                AdminActionButton(
                  label: 'New Tournament',
                  icon: AdminIconKind.plus,
                  isPrimary: true,
                  onPressed: () => _openTournamentEditor(),
                ),
            ],
          ),
          const SizedBox(height: 14),
          Expanded(
            child: tournamentsAsync.when(
              loading: () => const ShimmerAdminListSkeleton(),
              error: (e, _) => ErrorStateWidget.fromError(
                error: e,
                subject: 'tournaments',
                compact: true,
                onRetry: () => ref.invalidate(adminTournamentsProvider),
              ),
              data: (items) {
                if (items.isEmpty) {
                  return const SingleChildScrollView(
                    child: AdminEmptyState(
                      icon: AdminIconKind.trophy,
                      title: 'No Tournaments Configured',
                      message: 'Create a custom tournament bracket with 2, 4, or 8 anime competitors.',
                    ),
                  );
                }

                return ListView.separated(
                  itemCount: items.length,
                  separatorBuilder: (_, _) => const SizedBox(height: 10),
                  itemBuilder: (_, idx) {
                    final t = items[idx];
                    final statusColor = switch (t.status) {
                      'active' => AdminPalette.emerald,
                      'completed' => AdminPalette.sky,
                      _ => p.textMuted,
                    };
                    return AdminCard(
                      padding: const EdgeInsets.all(14),
                      borderColor: t.status == 'active' ? AdminPalette.emerald.withValues(alpha: 0.35) : null,
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Row(
                            children: [
                              Expanded(
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Wrap(
                                      spacing: 8,
                                      runSpacing: 4,
                                      crossAxisAlignment: WrapCrossAlignment.center,
                                      children: [
                                        AdminStatusPill(
                                          label: t.status.toUpperCase(),
                                          color: statusColor,
                                        ),
                                        AdminStatusPill(
                                          label: '${t.season} ${t.year}',
                                          color: p.brand,
                                        ),
                                        AdminStatusPill(
                                          label: '${t.competitors.length} seeds · ${t.totalVotes} votes',
                                          color: AdminPalette.indigo,
                                        ),
                                      ],
                                    ),
                                    const SizedBox(height: 8),
                                    Text(
                                      t.title,
                                      style: TextStyle(
                                        fontSize: 14.5,
                                        fontWeight: FontWeight.w700,
                                        color: p.textPrimary,
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                              if (canManage)
                                Wrap(
                                  spacing: 6,
                                  runSpacing: 6,
                                  children: [
                                    if (t.status != 'active')
                                      AdminActionButton(
                                        label: 'Set Active',
                                        icon: AdminIconKind.play,
                                        iconColor: AdminPalette.emerald,
                                        onPressed: () async {
                                          final ok = await ref
                                              .read(adminActionsProvider.notifier)
                                              .activateTournament(t.id);
                                          if (!context.mounted) return;
                                          if (ok) {
                                            ref.invalidate(seasonalTournamentProvider);
                                            ref.invalidate(communityTournamentsProvider);
                                            AniToast.success(context, 'Activated "${t.title}"');
                                          } else {
                                            AniToast.error(context, 'Failed to activate tournament');
                                          }
                                        },
                                      ),
                                    AdminActionButton(
                                      label: 'Edit',
                                      icon: AdminIconKind.edit,
                                      onPressed: () => _openTournamentEditor(existing: t),
                                    ),
                                    AdminActionButton(
                                      label: 'Reset Votes',
                                      icon: AdminIconKind.refresh,
                                      onPressed: () async {
                                        final confirmed = await AniDialog.confirm(
                                          context: context,
                                          icon: Symbols.restart_alt,
                                          title: 'Reset Tournament Votes?',
                                          message: 'Clear all ${t.totalVotes} cast votes in "${t.title}"?',
                                          confirmLabel: 'Reset Votes',
                                          isDestructive: true,
                                        );
                                        if (!confirmed || !context.mounted) return;
                                        final ok = await ref
                                            .read(adminActionsProvider.notifier)
                                            .resetTournamentVotes(t.id);
                                        if (!context.mounted) return;
                                        if (ok) {
                                          ref.invalidate(seasonalTournamentProvider);
                                          ref.invalidate(communityTournamentsProvider);
                                          AniToast.success(context, 'Votes cleared');
                                        } else {
                                          AniToast.error(context, 'Failed to reset votes');
                                        }
                                      },
                                    ),
                                    IconButton(
                                      tooltip: 'Delete Tournament',
                                      icon: const AdminIcon(AdminIconKind.trash, size: 15, color: AdminPalette.rose),
                                      onPressed: () async {
                                        final confirmed = await AniDialog.confirm(
                                          context: context,
                                          icon: Symbols.delete,
                                          title: 'Delete Tournament?',
                                          message: 'Permanently remove "${t.title}"?',
                                          confirmLabel: 'Delete',
                                          isDestructive: true,
                                        );
                                        if (!confirmed || !context.mounted) return;
                                        final ok = await ref
                                            .read(adminActionsProvider.notifier)
                                            .deleteTournament(t.id);
                                        if (!context.mounted) return;
                                        if (ok) {
                                          ref.invalidate(seasonalTournamentProvider);
                                          ref.invalidate(communityTournamentsProvider);
                                          AniToast.success(context, 'Deleted tournament');
                                        } else {
                                          AniToast.error(context, 'Delete failed');
                                        }
                                      },
                                    ),
                                  ],
                                ),
                            ],
                          ),
                          const SizedBox(height: 10),
                          Wrap(
                            spacing: 6,
                            runSpacing: 6,
                            children: t.competitors.map((c) {
                              return Container(
                                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                                decoration: BoxDecoration(
                                  color: p.surfaceElevated,
                                  borderRadius: BorderRadius.circular(6),
                                  border: Border.all(color: p.border),
                                ),
                                child: Text(
                                  '#${c.seed} ${c.title}',
                                  style: TextStyle(fontSize: 11.5, color: p.textSecondary),
                                ),
                              );
                            }).toList(),
                          ),
                        ],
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
}
