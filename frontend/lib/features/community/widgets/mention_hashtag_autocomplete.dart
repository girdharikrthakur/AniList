import 'dart:async';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_symbols_icons/symbols.dart';
import 'package:anitrack/core/providers/dio_provider.dart';
import 'package:anitrack/features/community/models/community_models.dart';
import 'package:anitrack/shared/design_system/design_system.dart';
import 'package:anitrack/shared/widgets/ani_network_image.dart';

/// Instagram-style @mention and Twitter/X-style #hashtag autocomplete wrapper.
/// Monitors the attached [controller] cursor and fetches live suggestions from the backend.
class MentionHashtagAutocomplete extends ConsumerStatefulWidget {
  final TextEditingController controller;
  final Widget child;
  final bool showAbove;
  final Color? accentColor;

  const MentionHashtagAutocomplete({
    super.key,
    required this.controller,
    required this.child,
    this.showAbove = false,
    this.accentColor,
  });

  @override
  ConsumerState<MentionHashtagAutocomplete> createState() =>
      _MentionHashtagAutocompleteState();
}

class _MentionHashtagAutocompleteState
    extends ConsumerState<MentionHashtagAutocomplete> {
  static final RegExp _activeTokenRe = RegExp(
    r'(?:^|[\s\n])([@#])([A-Za-z0-9_]{0,40})$',
  );

  Timer? _debounce;
  String? _trigger; // '@' | '#'
  String _query = '';
  int _tokenStart = -1;
  int _tokenEnd = -1;
  bool _loading = false;
  List<MentionSuggestionModel> _mentions = const [];
  List<HashtagSuggestionModel> _hashtags = const [];
  int _epoch = 0;

  @override
  void initState() {
    super.initState();
    widget.controller.addListener(_onTextChanged);
  }

  @override
  void didUpdateWidget(covariant MentionHashtagAutocomplete oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.controller != widget.controller) {
      oldWidget.controller.removeListener(_onTextChanged);
      widget.controller.addListener(_onTextChanged);
    }
  }

  @override
  void dispose() {
    _debounce?.cancel();
    widget.controller.removeListener(_onTextChanged);
    super.dispose();
  }

  void _clear() {
    if (_trigger == null && _mentions.isEmpty && _hashtags.isEmpty) return;
    setState(() {
      _trigger = null;
      _query = '';
      _tokenStart = -1;
      _tokenEnd = -1;
      _mentions = const [];
      _hashtags = const [];
      _loading = false;
    });
  }

  void _onTextChanged() {
    final text = widget.controller.text;
    final sel = widget.controller.selection;
    if (!sel.isValid || !sel.isCollapsed) {
      _clear();
      return;
    }
    final cursor = sel.baseOffset.clamp(0, text.length);
    final prefix = text.substring(0, cursor);
    final match = _activeTokenRe.firstMatch(prefix);
    if (match == null) {
      _clear();
      return;
    }
    final trigger = match.group(1)!;
    final query = match.group(2) ?? '';
    final tokenStart = cursor - query.length - 1;
    if (tokenStart < 0) {
      _clear();
      return;
    }

    _trigger = trigger;
    _query = query;
    _tokenStart = tokenStart;
    _tokenEnd = cursor;

    _debounce?.cancel();
    _debounce = Timer(const Duration(milliseconds: 180), () => _fetchSuggestions(trigger, query));
  }

  Future<void> _fetchSuggestions(String trigger, String query) async {
    final reqEpoch = ++_epoch;
    if (mounted) setState(() => _loading = true);
    try {
      final dio = ref.read(dioProvider);
      if (trigger == '@') {
        final res = await dio.get(
          '/community/mentions/suggest',
          queryParameters: {'q': query, 'limit': 6},
        );
        if (!mounted || reqEpoch != _epoch) return;
        final raw = (res.data as Map?)?['items'] as List<dynamic>? ?? const [];
        setState(() {
          _loading = false;
          _mentions = raw
              .whereType<Map>()
              .map((e) => MentionSuggestionModel.fromJson(Map<String, dynamic>.from(e)))
              .toList();
          _hashtags = const [];
        });
      } else {
        final res = await dio.get(
          '/community/hashtags/suggest',
          queryParameters: {'q': query, 'limit': 6},
        );
        if (!mounted || reqEpoch != _epoch) return;
        final raw = (res.data as Map?)?['items'] as List<dynamic>? ?? const [];
        setState(() {
          _loading = false;
          _hashtags = raw
              .whereType<Map>()
              .map((e) => HashtagSuggestionModel.fromJson(Map<String, dynamic>.from(e)))
              .toList();
          _mentions = const [];
        });
      }
    } catch (_) {
      if (!mounted || reqEpoch != _epoch) return;
      setState(() {
        _loading = false;
        _mentions = const [];
        _hashtags = const [];
      });
    }
  }

  void _insertToken(String value) {
    if (_trigger == null || _tokenStart < 0 || _tokenEnd < _tokenStart) return;
    final text = widget.controller.text;
    final start = _tokenStart.clamp(0, text.length);
    final end = _tokenEnd.clamp(start, text.length);
    final inserted = '$_trigger$value ';
    final updated = text.replaceRange(start, end, inserted);
    final nextCursor = start + inserted.length;
    widget.controller.value = TextEditingValue(
      text: updated,
      selection: TextSelection.collapsed(offset: nextCursor),
    );
    _clear();
  }

  @override
  Widget build(BuildContext context) {
    final hasResults =
        _trigger != null && (_loading || _mentions.isNotEmpty || _hashtags.isNotEmpty);
    final theme = Theme.of(context);
    final cs = theme.colorScheme;
    final accent = widget.accentColor ?? cs.primary;

    final panel = hasResults
        ? Container(
            key: const Key('mention_hashtag_suggestions_panel'),
            margin: EdgeInsets.only(
              top: widget.showAbove ? 0 : 6,
              bottom: widget.showAbove ? 6 : 0,
            ),
            constraints: const BoxConstraints(maxHeight: 220),
            decoration: BoxDecoration(
              color: cs.surfaceContainerHigh,
              borderRadius: AniSurfaceStyle.panelBorderRadiusOf(context),
              border: Border.all(
                color: cs.outlineVariant.withValues(alpha: 0.45),
              ),
              boxShadow: [
                BoxShadow(
                  color: Colors.black.withValues(alpha: 0.14),
                  blurRadius: 12,
                  offset: const Offset(0, 4),
                ),
              ],
            ),
            clipBehavior: Clip.antiAlias,
            child: _loading && _mentions.isEmpty && _hashtags.isEmpty
                ? const Padding(
                    padding: EdgeInsets.all(12),
                    child: Center(
                      child: SizedBox(
                        width: 18,
                        height: 18,
                        child: CircularProgressIndicator(strokeWidth: 2),
                      ),
                    ),
                  )
                : ListView(
                    shrinkWrap: true,
                    padding: const EdgeInsets.symmetric(vertical: 4),
                    children: [
                      if (_trigger == '@')
                        for (final u in _mentions)
                          ListTile(
                            dense: true,
                            visualDensity: VisualDensity.compact,
                            leading: CircleAvatar(
                              radius: 14,
                              backgroundColor: accent.withValues(alpha: 0.18),
                              child: u.avatarUrl != null
                                  ? ClipOval(
                                      child: AniNetworkImage(
                                        imageUrl: u.avatarUrl!,
                                        width: 28,
                                        height: 28,
                                        fit: BoxFit.cover,
                                        showRetryOnError: false,
                                      ),
                                    )
                                  : Text(
                                      u.username.isNotEmpty
                                          ? u.username[0].toUpperCase()
                                          : '?',
                                      style: TextStyle(
                                        fontSize: 11,
                                        fontWeight: FontWeight.bold,
                                        color: accent,
                                      ),
                                    ),
                            ),
                            title: Row(
                              children: [
                                Flexible(
                                  child: Text(
                                    '@${u.username}',
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                    style: theme.textTheme.bodySmall?.copyWith(
                                      fontWeight: FontWeight.w700,
                                    ),
                                  ),
                                ),
                                if (u.isStaff) ...[
                                  const SizedBox(width: 4),
                                  Icon(Symbols.verified, size: 13, color: accent, fill: 1),
                                ],
                                if (u.isPro) ...[
                                  const SizedBox(width: 5),
                                  Container(
                                    padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 1),
                                    decoration: BoxDecoration(
                                      color: const Color(0xFFF59E0B).withValues(alpha: 0.18),
                                      borderRadius: BorderRadius.circular(4),
                                    ),
                                    child: const Text(
                                      'PRO',
                                      style: TextStyle(
                                        fontSize: 8.5,
                                        fontWeight: FontWeight.w800,
                                        color: Color(0xFFD97706),
                                      ),
                                    ),
                                  ),
                                ],
                              ],
                            ),
                            subtitle: (u.displayName ?? '').trim().isNotEmpty
                                ? Text(
                                    u.displayName!,
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                  )
                                : null,
                            onTap: () => _insertToken(u.username),
                          ),
                      if (_trigger == '#')
                        for (final h in _hashtags)
                          ListTile(
                            dense: true,
                            visualDensity: VisualDensity.compact,
                            leading: Icon(Symbols.tag, size: 18, color: accent),
                            title: Text(
                              '#${h.tag}',
                              style: theme.textTheme.bodySmall?.copyWith(
                                fontWeight: FontWeight.w700,
                              ),
                            ),
                            trailing: Text(
                              '${h.postsCount} post${h.postsCount == 1 ? '' : 's'}',
                              style: theme.textTheme.labelSmall?.copyWith(
                                color: cs.onSurfaceVariant,
                              ),
                            ),
                            onTap: () => _insertToken(h.tag),
                          ),
                      if (_trigger == '#' && _hashtags.isEmpty && _query.trim().length >= 2)
                        ListTile(
                          dense: true,
                          visualDensity: VisualDensity.compact,
                          leading: Icon(Symbols.add, size: 18, color: accent),
                          title: Text('Use #${_query.toLowerCase()}'),
                          onTap: () => _insertToken(_query.toLowerCase()),
                        ),
                    ],
                  ),
          )
        : null;

    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (widget.showAbove && panel != null) panel,
        widget.child,
        if (!widget.showAbove && panel != null) panel,
      ],
    );
  }
}
