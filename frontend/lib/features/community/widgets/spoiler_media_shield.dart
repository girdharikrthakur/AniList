import 'dart:ui';
import 'package:flutter/material.dart';
import 'package:material_symbols_icons/symbols.dart';

/// Shared media spoiler veil that obscures sensitive covers, galleries,
/// uploaded videos, and YouTube embeds until explicitly revealed by the viewer.
class SpoilerMediaShield extends StatefulWidget {
  final Widget child;
  final bool enabled;
  final String? label;
  final Color? accentColor;
  final BorderRadius? borderRadius;

  const SpoilerMediaShield({
    super.key,
    required this.child,
    required this.enabled,
    this.label,
    this.accentColor,
    this.borderRadius,
  });

  @override
  State<SpoilerMediaShield> createState() => _SpoilerMediaShieldState();
}

class _SpoilerMediaShieldState extends State<SpoilerMediaShield> {
  bool _revealed = false;

  @override
  void didUpdateWidget(covariant SpoilerMediaShield oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (!widget.enabled && oldWidget.enabled) {
      _revealed = false;
    }
  }

  @override
  Widget build(BuildContext context) {
    if (!widget.enabled || _revealed) {
      return widget.child;
    }
    final cs = Theme.of(context).colorScheme;
    final accent = widget.accentColor ?? cs.primary;
    final caption = (widget.label ?? '').trim().isNotEmpty
        ? widget.label!.trim()
        : 'Episode Spoiler Shield';

    final content = Stack(
      alignment: Alignment.center,
      children: [
        AbsorbPointer(child: widget.child),
        Positioned.fill(
          child: GestureDetector(
            behavior: HitTestBehavior.opaque,
            onTap: () {},
            child: ClipRect(
              child: BackdropFilter(
                filter: ImageFilter.blur(sigmaX: 22, sigmaY: 22),
                child: Container(
                  key: const Key('spoiler_media_veil'),
                  color: Colors.black.withValues(alpha: 0.56),
                  alignment: Alignment.center,
                  padding: const EdgeInsets.all(14),
                  child: FittedBox(
                    fit: BoxFit.scaleDown,
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Container(
                          padding: const EdgeInsets.all(10),
                          decoration: BoxDecoration(
                            color: Colors.white.withValues(alpha: 0.14),
                            shape: BoxShape.circle,
                          ),
                          child: const Icon(
                            Symbols.visibility_off,
                            size: 24,
                            color: Colors.white,
                          ),
                        ),
                        const SizedBox(height: 8),
                        ConstrainedBox(
                          constraints: const BoxConstraints(maxWidth: 280),
                          child: Text(
                            caption,
                            textAlign: TextAlign.center,
                            maxLines: 2,
                            overflow: TextOverflow.ellipsis,
                            style: const TextStyle(
                              color: Colors.white,
                              fontSize: 13.5,
                              fontWeight: FontWeight.w800,
                            ),
                          ),
                        ),
                        const SizedBox(height: 10),
                        FilledButton.icon(
                          key: const Key('spoiler_media_reveal_button'),
                          style: FilledButton.styleFrom(
                            backgroundColor: accent,
                            foregroundColor: accent.computeLuminance() > 0.45
                                ? const Color(0xFF0F172A)
                                : Colors.white,
                          ),
                          onPressed: () => setState(() => _revealed = true),
                          icon: const Icon(Symbols.visibility, size: 16),
                          label: const Text('Reveal Media'),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
            ),
          ),
        ),
      ],
    );

    if (widget.borderRadius != null) {
      return ClipRRect(
        borderRadius: widget.borderRadius!,
        child: content,
      );
    }
    return content;
  }
}
