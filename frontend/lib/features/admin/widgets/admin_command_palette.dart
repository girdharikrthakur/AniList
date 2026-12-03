import 'package:flutter/material.dart';
import 'package:anitrack/features/admin/widgets/admin_icons.dart';
import 'package:anitrack/features/admin/widgets/admin_ui.dart';

class AdminCommandEntry {
  final String id;
  final String group;
  final String label;
  final String? shortcut;
  final AdminIconKind icon;
  final Color iconColor;
  final VoidCallback onSelect;

  const AdminCommandEntry({
    required this.id,
    required this.group,
    required this.label,
    this.shortcut,
    required this.icon,
    required this.iconColor,
    required this.onSelect,
  });
}

class AdminCommandPaletteDialog extends StatefulWidget {
  final List<AdminCommandEntry> entries;

  const AdminCommandPaletteDialog({super.key, required this.entries});

  static Future<void> show(
    BuildContext context, {
    required List<AdminCommandEntry> entries,
  }) {
    return showDialog<void>(
      context: context,
      barrierColor: Colors.black.withValues(alpha: 0.60),
      builder: (_) => AdminCommandPaletteDialog(entries: entries),
    );
  }

  @override
  State<AdminCommandPaletteDialog> createState() => _AdminCommandPaletteDialogState();
}

class _AdminCommandPaletteDialogState extends State<AdminCommandPaletteDialog> {
  final TextEditingController _searchCtrl = TextEditingController();
  String _query = '';

  @override
  void dispose() {
    _searchCtrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final p = AdminPalette.of(context);
    final filtered = widget.entries.where((e) {
      if (_query.isEmpty) return true;
      final q = _query.toLowerCase();
      return e.label.toLowerCase().contains(q) || e.group.toLowerCase().contains(q);
    }).toList();

    final grouped = <String, List<AdminCommandEntry>>{};
    for (final item in filtered) {
      grouped.putIfAbsent(item.group, () => []).add(item);
    }

    return Dialog(
      backgroundColor: Colors.transparent,
      insetPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 48),
      alignment: Alignment.topCenter,
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 560, maxHeight: 460),
        child: Container(
          decoration: BoxDecoration(
            color: p.surface,
            borderRadius: BorderRadius.circular(14),
            border: Border.all(color: p.borderStrong),
            boxShadow: [
              BoxShadow(
                color: Colors.black.withValues(alpha: 0.45),
                blurRadius: 28,
                offset: const Offset(0, 12),
              ),
            ],
          ),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 4),
                decoration: BoxDecoration(
                  border: Border(bottom: BorderSide(color: p.border)),
                ),
                child: Row(
                  children: [
                    AdminIcon(AdminIconKind.search, size: 16, color: p.textMuted),
                    const SizedBox(width: 10),
                    Expanded(
                      child: TextField(
                        controller: _searchCtrl,
                        autofocus: true,
                        onChanged: (v) => setState(() => _query = v.trim()),
                        style: TextStyle(fontSize: 13.5, color: p.textPrimary),
                        decoration: InputDecoration(
                          hintText: 'Jump to module, run action, or toggle theme...',
                          hintStyle: TextStyle(fontSize: 13.5, color: p.textMuted),
                          border: InputBorder.none,
                          contentPadding: const EdgeInsets.symmetric(vertical: 12),
                        ),
                      ),
                    ),
                    Container(
                      padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 3),
                      decoration: BoxDecoration(
                        borderRadius: BorderRadius.circular(5),
                        border: Border.all(color: p.border),
                      ),
                      child: Text(
                        'ESC',
                        style: TextStyle(
                          fontSize: 10,
                          fontFamily: 'monospace',
                          color: p.textMuted,
                        ),
                      ),
                    ),
                  ],
                ),
              ),
              Flexible(
                child: filtered.isEmpty
                    ? Padding(
                        padding: const EdgeInsets.symmetric(vertical: 32),
                        child: Text(
                          'No matching commands found.',
                          style: TextStyle(fontSize: 12.5, color: p.textMuted),
                        ),
                      )
                    : ListView(
                        padding: const EdgeInsets.all(8),
                        shrinkWrap: true,
                        children: [
                          for (final entry in grouped.entries) ...[
                            Padding(
                              padding: const EdgeInsets.fromLTRB(10, 8, 10, 4),
                              child: Text(
                                entry.key.toUpperCase(),
                                style: TextStyle(
                                  fontSize: 10.5,
                                  fontWeight: FontWeight.w700,
                                  letterSpacing: 0.7,
                                  color: p.textMuted,
                                ),
                              ),
                            ),
                            for (final cmd in entry.value)
                              InkWell(
                                borderRadius: BorderRadius.circular(8),
                                onTap: () {
                                  Navigator.of(context).pop();
                                  cmd.onSelect();
                                },
                                child: Padding(
                                  padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 9),
                                  child: Row(
                                    children: [
                                      AdminIcon(cmd.icon, size: 16, color: cmd.iconColor),
                                      const SizedBox(width: 10),
                                      Expanded(
                                        child: Text(
                                          cmd.label,
                                          style: TextStyle(
                                            fontSize: 13,
                                            fontWeight: FontWeight.w500,
                                            color: p.textPrimary,
                                          ),
                                        ),
                                      ),
                                      if (cmd.shortcut != null)
                                        Text(
                                          cmd.shortcut!,
                                          style: TextStyle(
                                            fontSize: 11,
                                            fontFamily: 'monospace',
                                            color: p.textMuted,
                                          ),
                                        ),
                                    ],
                                  ),
                                ),
                              ),
                          ],
                        ],
                      ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
