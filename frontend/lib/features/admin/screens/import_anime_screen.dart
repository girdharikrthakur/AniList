import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_symbols_icons/symbols.dart';
import 'package:anitrack/core/constants/app_spacing.dart';
import 'package:anitrack/features/admin/providers/admin_provider.dart';
import 'package:anitrack/features/anime_detail/models/anime_detail_model.dart';
import 'package:anitrack/shared/design_system/design_system.dart';
import 'package:anitrack/shared/widgets/anime_card_compact.dart';

class ImportAnimeScreen extends ConsumerStatefulWidget {
  const ImportAnimeScreen({super.key});

  @override
  ConsumerState<ImportAnimeScreen> createState() => _ImportAnimeScreenState();
}

class _ImportAnimeScreenState extends ConsumerState<ImportAnimeScreen> {
  final _idController = TextEditingController();
  AnimeDetailModel? _importedResult;

  @override
  void dispose() {
    _idController.dispose();
    super.dispose();
  }

  Future<void> _handleImport() async {
    final raw = _idController.text.trim();
    final anilistId = int.tryParse(raw);
    if (anilistId == null || anilistId <= 0) {
      InAppNotification.warning(context, 'Please enter a valid numeric ID');
      return;
    }

    final anime = await ref.read(adminActionsProvider.notifier).importFromAniList(anilistId);
    if (!mounted) return;
    if (anime != null) {
      setState(() => _importedResult = anime);
      InAppNotification.success(context, 'Successfully imported "${anime.displayTitle}"!');
    } else {
      InAppNotification.error(
        context,
        ref.read(adminActionsProvider.notifier).lastError ?? 'Failed to import ID $anilistId',
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    final actionState = ref.watch(adminActionsProvider);
    final isLoading = actionState.isLoading;

    return Scaffold(
      appBar: AppBar(
        title: const Text('Import Anime by ID'),
      ),
      body: Padding(
        padding: const EdgeInsets.all(20),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Card(
              child: Padding(
                padding: const EdgeInsets.all(16),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const Text(
                      'Direct Import by ID',
                      style: TextStyle(fontSize: 16, fontWeight: FontWeight.bold),
                    ),
                    const SizedBox(height: 6),
                    Text(
                      'Enter any anime catalog ID (e.g. 1535 for Death Note, 16498 for Attack on Titan).',
                      style: TextStyle(color: Theme.of(context).colorScheme.onSurfaceVariant),
                    ),
                    const SizedBox(height: 16),
                    LayoutBuilder(
                      builder: (context, constraints) {
                        final input = AniTextField(
                          controller: _idController,
                          keyboardType: TextInputType.number,
                          labelText: 'Anime ID',
                          hintText: 'e.g. 1535',
                          prefixIcon: Symbols.tag,
                          height: AppDimensions.controlLg,
                        );
                        final btn = AniButton.primary(
                          onPressed: isLoading ? null : _handleImport,
                          isLoading: isLoading,
                          icon: Symbols.download,
                          label: 'Import',
                          size: AniButtonSize.large,
                        );
                        if (constraints.maxWidth < 400) {
                          return Column(
                            crossAxisAlignment: CrossAxisAlignment.stretch,
                            children: [
                              input,
                              const SizedBox(height: 12),
                              btn,
                            ],
                          );
                        }
                        return Row(
                          crossAxisAlignment: CrossAxisAlignment.end,
                          children: [
                            Expanded(child: input),
                            const SizedBox(width: 12),
                            btn,
                          ],
                        );
                      },
                    ),
                  ],
                ),
              ),
            ),
            const SizedBox(height: 24),
            if (_importedResult != null) ...[
              const Text(
                'Recently Imported:',
                style: TextStyle(fontSize: 16, fontWeight: FontWeight.bold),
              ),
              const SizedBox(height: 12),
              AnimeCardCompact(anime: _importedResult!),
            ],
          ],
        ),
      ),
    );
  }
}
