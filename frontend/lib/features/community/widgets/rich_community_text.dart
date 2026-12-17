import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:anitrack/core/router/guarded_navigation.dart';
import 'package:anitrack/core/utils/external_url_launcher.dart';

/// Safe TextSpan renderer highlighting @mentions, #hashtags, and http(s) URLs.
/// Zero HTML rendering — strictly plain TextSpan tokens with explicit TapGestureRecognizers.
class RichCommunityText extends ConsumerStatefulWidget {
  final String text;
  final TextStyle? style;
  final Color? accentColor;
  final int? maxLines;
  final TextOverflow overflow;
  final ValueChanged<String>? onHashtagTap;
  final VoidCallback? onLinkTapOverride;

  const RichCommunityText({
    super.key,
    required this.text,
    this.style,
    this.accentColor,
    this.maxLines,
    this.overflow = TextOverflow.clip,
    this.onHashtagTap,
    this.onLinkTapOverride,
  });

  @override
  ConsumerState<RichCommunityText> createState() => _RichCommunityTextState();
}

class _RichCommunityTextState extends ConsumerState<RichCommunityText> {
  static final RegExp _tokenRegex = RegExp(
    r'(https?://[^\s<>]+|(?<![\w.@])@[A-Za-z0-9_]{3,50}\b|(?<![\w#&])#[A-Za-z][A-Za-z0-9_]{1,48}\b)',
  );

  final List<TapGestureRecognizer> _recognizers = [];

  void _disposeRecognizers() {
    for (final r in _recognizers) {
      r.dispose();
    }
    _recognizers.clear();
  }

  @override
  void dispose() {
    _disposeRecognizers();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    _disposeRecognizers();
    final theme = Theme.of(context);
    final cs = theme.colorScheme;
    final baseStyle = widget.style ?? theme.textTheme.bodyMedium;
    final linkColor = widget.accentColor ?? cs.primary;
    final text = widget.text;

    final spans = <InlineSpan>[];
    int cursor = 0;
    for (final match in _tokenRegex.allMatches(text)) {
      if (match.start > cursor) {
        spans.add(TextSpan(text: text.substring(cursor, match.start)));
      }
      final token = match.group(0)!;
      if (token.startsWith('@')) {
        final handle = token.substring(1);
        final rec = TapGestureRecognizer()
          ..onTap = () => GuardedNavigation.openUserProfile(
                context,
                ref,
                identifier: handle,
              );
        _recognizers.add(rec);
        spans.add(
          TextSpan(
            text: token,
            recognizer: rec,
            style: TextStyle(color: linkColor, fontWeight: FontWeight.w700),
          ),
        );
      } else if (token.startsWith('#')) {
        final tag = token.substring(1).toLowerCase();
        final rec = TapGestureRecognizer()
          ..onTap = () {
            if (widget.onHashtagTap != null) {
              widget.onHashtagTap!(tag);
            } else {
              GuardedNavigation.openCommunityHashtag(context, tag);
            }
          };
        _recognizers.add(rec);
        spans.add(
          TextSpan(
            text: token,
            recognizer: rec,
            style: TextStyle(color: linkColor, fontWeight: FontWeight.w600),
          ),
        );
      } else {
        final rec = TapGestureRecognizer()
          ..onTap = () {
            if (widget.onLinkTapOverride != null) {
              widget.onLinkTapOverride!();
              return;
            }
            safeLaunchExternalUrl(
              token,
              context: context,
              failureMessage: 'Could not open external link safely.',
              uriValidator: (uri) =>
                  (uri.scheme == 'http' || uri.scheme == 'https') &&
                  uri.host.isNotEmpty,
            );
          };
        _recognizers.add(rec);
        spans.add(
          TextSpan(
            text: token,
            recognizer: rec,
            style: TextStyle(
              color: linkColor,
              decoration: TextDecoration.underline,
            ),
          ),
        );
      }
      cursor = match.end;
    }
    if (cursor < text.length) {
      spans.add(TextSpan(text: text.substring(cursor)));
    }

    return Text.rich(
      TextSpan(style: baseStyle, children: spans),
      maxLines: widget.maxLines,
      overflow: widget.overflow,
    );
  }
}
