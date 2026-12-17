import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_symbols_icons/symbols.dart';

import 'package:anitrack/core/constants/app_constants.dart';
import 'package:anitrack/core/providers/dio_provider.dart';
import 'package:anitrack/core/providers/feature_flags_provider.dart';
import 'package:anitrack/features/auth/providers/auth_state_provider.dart';
import 'package:anitrack/features/scrobble/providers/scrobble_provider.dart';
import 'package:anitrack/features/settings/utils/setting_availability.dart';
import 'package:anitrack/features/watchlist/providers/watchlist_provider.dart';
import 'package:anitrack/shared/design_system/design_system.dart';

/// Settings card and modal dialog allowing runtime configuration of a local-network
/// backend host/IP and port (e.g. `192.168.1.50:8000` or `10.0.2.2:8000`).
class LocalBackendConfigCard extends ConsumerStatefulWidget {
  final bool inDialog;
  final VoidCallback? onSaved;

  const LocalBackendConfigCard({
    super.key,
    this.inDialog = false,
    this.onSaved,
  });

  @override
  ConsumerState<LocalBackendConfigCard> createState() =>
      _LocalBackendConfigCardState();
}

class _LocalBackendConfigCardState
    extends ConsumerState<LocalBackendConfigCard> {
  late final TextEditingController _hostCtrl;
  late final TextEditingController _portCtrl;
  String _scheme = 'http';
  bool _testing = false;
  bool _saving = false;
  ({bool ok, int? latencyMs, String message})? _probeResult;

  @override
  void initState() {
    super.initState();
    final endpoint = ref.read(backendEndpointProvider);
    final uri = Uri.tryParse(endpoint.effectiveOrigin);
    _scheme = (uri?.scheme == 'https') ? 'https' : 'http';
    _hostCtrl = TextEditingController(
      text: (uri != null && uri.host.isNotEmpty) ? uri.host : '127.0.0.1',
    );
    _portCtrl = TextEditingController(
      text: (uri != null && uri.hasPort) ? '${uri.port}' : '8000',
    );
  }

  @override
  void dispose() {
    _hostCtrl.dispose();
    _portCtrl.dispose();
    super.dispose();
  }

  String? _buildCandidateOrigin() {
    final host = _hostCtrl.text.trim();
    final portText = _portCtrl.text.trim();
    if (host.isEmpty || host.contains(RegExp(r'[\s/\\]'))) return null;
    if (portText.isNotEmpty) {
      final portNum = int.tryParse(portText);
      if (portNum == null || portNum < 1 || portNum > 65535) return null;
      return AppConstants.normalizeOriginInput('$_scheme://$host:$portNum');
    }
    return AppConstants.normalizeOriginInput('$_scheme://$host');
  }

  void _applyPreset(String host, String port) {
    setState(() {
      _scheme = 'http';
      _hostCtrl.text = host;
      _portCtrl.text = port;
      _probeResult = null;
    });
  }

  Future<void> _testConnection() async {
    final origin = _buildCandidateOrigin();
    final validationError = AppConstants.validateCustomBackendOrigin(origin);
    if (origin == null || validationError != null) {
      InAppNotification.warning(
        context,
        validationError ?? 'Enter a valid host/IP and port between 1 and 65535.',
      );
      return;
    }
    setState(() {
      _testing = true;
      _probeResult = null;
    });
    final res = await ref
        .read(backendEndpointProvider.notifier)
        .testConnection(origin);
    if (!mounted) return;
    setState(() {
      _testing = false;
      _probeResult = res;
    });
    if (res.ok) {
      InAppNotification.success(context, res.message);
    } else {
      InAppNotification.error(context, res.message);
    }
  }

  Future<void> _saveEndpoint() async {
    final origin = _buildCandidateOrigin();
    final validationError = AppConstants.validateCustomBackendOrigin(origin);
    if (origin == null || validationError != null) {
      InAppNotification.warning(
        context,
        validationError ?? 'Enter a valid host/IP and port between 1 and 65535.',
      );
      return;
    }
    if (!kReleaseMode && AppConstants.isCleartextRemoteHttp(origin)) {
      final confirmed = await AniDialog.confirm(
        context: context,
        icon: Symbols.warning,
        title: 'Insecure Remote HTTP Warning',
        message:
            'Connecting to a non-LAN server ($origin) over plain HTTP sends authentication tokens unencrypted. Use HTTPS outside local networks.',
        confirmLabel: 'Use Anyway (Testing)',
        isDestructive: true,
      );
      if (!confirmed || !mounted) return;
    }
    setState(() => _saving = true);
    final ok = await ref
        .read(backendEndpointProvider.notifier)
        .setCustomOrigin(origin);
    if (!mounted) return;
    setState(() => _saving = false);
    if (!ok) {
      InAppNotification.error(context, 'Invalid or blocked backend URL.');
      return;
    }
    ref.invalidate(featureFlagsProvider);
    ref.invalidate(scrobbleProvider);
    ref.invalidate(watchlistProvider);
    ref.invalidate(watchlistStatsProvider);
    await ref.read(authStateProvider.notifier).refreshUserIfNeeded();
    if (!mounted) return;
    InAppNotification.success(
      context,
      'Backend switched to $origin/api/v1',
    );
    widget.onSaved?.call();
  }

  Future<void> _resetToDefault() async {
    setState(() => _saving = true);
    await ref.read(backendEndpointProvider.notifier).resetToDefault();
    if (!mounted) return;
    final defaultUri = Uri.tryParse(AppConstants.defaultOrigin);
    setState(() {
      _saving = false;
      _scheme = (defaultUri?.scheme == 'https') ? 'https' : 'http';
      _hostCtrl.text = defaultUri?.host.isNotEmpty == true
          ? defaultUri!.host
          : '127.0.0.1';
      _portCtrl.text = (defaultUri != null && defaultUri.hasPort)
          ? '${defaultUri.port}'
          : '8000';
      _probeResult = null;
    });
    ref.invalidate(featureFlagsProvider);
    ref.invalidate(scrobbleProvider);
    ref.invalidate(watchlistProvider);
    ref.invalidate(watchlistStatsProvider);
    await ref.read(authStateProvider.notifier).refreshUserIfNeeded();
    if (!mounted) return;
    InAppNotification.info(
      context,
      'Restored default backend (${AppConstants.effectiveApiBaseUrl})',
    );
    widget.onSaved?.call();
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colorScheme = theme.colorScheme;
    final endpoint = ref.watch(backendEndpointProvider);
    final candidateOrigin = _buildCandidateOrigin();

    final content = Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      mainAxisSize: MainAxisSize.min,
      children: [
        Row(
          children: [
            Container(
              width: 34,
              height: 34,
              decoration: BoxDecoration(
                color: colorScheme.primary.withValues(alpha: 0.14),
                borderRadius: AniSurfaceStyle.mediaBorderRadiusOf(
                  context,
                  compact: true,
                ),
              ),
              child: Icon(Symbols.dns, size: 18, color: colorScheme.primary),
            ),
            const SizedBox(width: 10),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    'Local Network Backend',
                    style: theme.textTheme.titleSmall?.copyWith(
                      fontWeight: FontWeight.bold,
                    ),
                  ),
                  Text(
                    'Point the app to a local LAN IP and port for testing',
                    style: theme.textTheme.bodySmall?.copyWith(
                      color: colorScheme.onSurfaceVariant,
                      fontSize: 11.5,
                    ),
                  ),
                ],
              ),
            ),
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
              decoration: BoxDecoration(
                color: (endpoint.isCustom
                        ? colorScheme.primary
                        : colorScheme.surfaceContainerHighest)
                    .withValues(alpha: endpoint.isCustom ? 0.16 : 0.7),
                borderRadius: AniSurfaceStyle.badgeBorderRadiusOf(context),
              ),
              child: Text(
                endpoint.isCustom ? 'CUSTOM LAN' : 'DEFAULT',
                style: TextStyle(
                  fontSize: 10,
                  fontWeight: FontWeight.w800,
                  letterSpacing: 0.5,
                  color: endpoint.isCustom
                      ? colorScheme.primary
                      : colorScheme.onSurfaceVariant,
                ),
              ),
            ),
          ],
        ),
        const SizedBox(height: 12),

        // Quick Presets
        Wrap(
          spacing: 6,
          runSpacing: 6,
          children: [
            AniFilterChip(
              icon: Symbols.computer,
              label: 'Localhost (127.0.0.1:8000)',
              onTap: () => _applyPreset('127.0.0.1', '8000'),
            ),
            if (SettingAvailability.supportsAndroidEmulatorPreset())
              AniFilterChip(
                icon: Symbols.phone_android,
                label: 'Android Emulator (10.0.2.2:8000)',
                onTap: () => _applyPreset('10.0.2.2', '8000'),
              ),
            AniFilterChip(
              icon: Symbols.lan,
              label: 'LAN IP (192.168.1.x)',
              onTap: () => _applyPreset('192.168.1.', '8000'),
            ),
          ],
        ),
        const SizedBox(height: 12),

        // Scheme + Host/IP + Port Row
        Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            SizedBox(
              width: 98,
              child: DropdownButtonFormField<String>(
                initialValue: _scheme,
                isExpanded: true,
                decoration: const InputDecoration(
                  labelText: 'Proto',
                  isDense: true,
                  contentPadding: EdgeInsets.symmetric(
                    horizontal: 10,
                    vertical: 10,
                  ),
                ),
                items: const [
                  DropdownMenuItem(value: 'http', child: Text('http')),
                  DropdownMenuItem(value: 'https', child: Text('https')),
                ],
                onChanged: (val) {
                  if (val != null) {
                    setState(() {
                      _scheme = val;
                      _probeResult = null;
                    });
                  }
                },
              ),
            ),
            const SizedBox(width: 8),
            Expanded(
              flex: 3,
              child: AniInputScrollGuard(
                child: TextField(
                  controller: _hostCtrl,
                  scrollPhysics: aniInputScrollPhysics,
                  onChanged: (_) => setState(() => _probeResult = null),
                  decoration: const InputDecoration(
                    labelText: 'Host / LAN IP',
                    hintText: '192.168.1.50',
                    isDense: true,
                    contentPadding: EdgeInsets.symmetric(
                      horizontal: 10,
                      vertical: 12,
                    ),
                  ),
                ),
              ),
            ),
            const SizedBox(width: 8),
            SizedBox(
              width: 84,
              child: AniInputScrollGuard(
                child: TextField(
                  controller: _portCtrl,
                  scrollPhysics: aniInputScrollPhysics,
                  keyboardType: TextInputType.number,
                  inputFormatters: [
                    FilteringTextInputFormatter.digitsOnly,
                    LengthLimitingTextInputFormatter(5),
                  ],
                  onChanged: (_) => setState(() => _probeResult = null),
                  decoration: const InputDecoration(
                    labelText: 'Port',
                    hintText: '8000',
                    isDense: true,
                    contentPadding: EdgeInsets.symmetric(
                      horizontal: 10,
                      vertical: 12,
                    ),
                  ),
                ),
              ),
            ),
          ],
        ),
        const SizedBox(height: 10),

        // Active & Preview URL Info
        Container(
          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
          decoration: AppSurfaces.cardDecoration(
            context,
            radius: AniSurfaceStyle.panelRadiusOf(context),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                'Active: ${endpoint.apiBaseUrl}',
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: theme.textTheme.labelSmall?.copyWith(
                  fontFamily: 'monospace',
                  color: colorScheme.onSurface,
                  fontWeight: FontWeight.w600,
                ),
              ),
              if (candidateOrigin != null &&
                  '$candidateOrigin/api/v1' != endpoint.apiBaseUrl) ...[
                const SizedBox(height: 2),
                Text(
                  'Pending: $candidateOrigin/api/v1',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: theme.textTheme.labelSmall?.copyWith(
                    fontFamily: 'monospace',
                    color: colorScheme.primary,
                  ),
                ),
              ],
            ],
          ),
        ),

        if (_probeResult != null) ...[
          const SizedBox(height: 8),
          Row(
            children: [
              Icon(
                _probeResult!.ok ? Symbols.check_circle : Symbols.error,
                size: 16,
                color: _probeResult!.ok ? Colors.green : colorScheme.error,
              ),
              const SizedBox(width: 6),
              Expanded(
                child: Text(
                  _probeResult!.message,
                  style: theme.textTheme.labelSmall?.copyWith(
                    color: _probeResult!.ok ? Colors.green : colorScheme.error,
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ),
            ],
          ),
        ],

        const SizedBox(height: 12),

        // Action Buttons
        Wrap(
          spacing: 8,
          runSpacing: 8,
          alignment: WrapAlignment.end,
          children: [
            if (endpoint.isCustom)
              AniButton.ghost(
                size: AniButtonSize.small,
                icon: Symbols.restart_alt,
                label: 'Reset Default',
                onPressed: _saving ? null : _resetToDefault,
              ),
            AniButton.outline(
              size: AniButtonSize.small,
              icon: Symbols.network_check,
              label: _testing ? 'Testing...' : 'Test Connection',
              isLoading: _testing,
              onPressed: (_testing || _saving) ? null : _testConnection,
            ),
            AniButton.primary(
              size: AniButtonSize.small,
              icon: Symbols.save,
              label: 'Save & Apply',
              isLoading: _saving,
              onPressed: (_testing || _saving) ? null : _saveEndpoint,
            ),
          ],
        ),
      ],
    );

    if (widget.inDialog) return content;

    return Container(
      padding: const EdgeInsets.all(14),
      decoration: AppSurfaces.cardDecoration(context),
      child: content,
    );
  }
}

class LocalBackendDialog {
  const LocalBackendDialog._();

  static Future<void> show(BuildContext context) {
    return AniDialog.show<void>(
      context: context,
      maxWidth: 480,
      title: 'Backend Server Endpoint',
      child: Builder(
        builder: (dialogCtx) => LocalBackendConfigCard(
          inDialog: true,
          onSaved: () => Navigator.of(dialogCtx, rootNavigator: true).maybePop(),
        ),
      ),
    );
  }
}
