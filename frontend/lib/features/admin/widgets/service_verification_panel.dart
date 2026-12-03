import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_symbols_icons/symbols.dart';
import 'package:anitrack/core/constants/app_breakpoints.dart';
import 'package:anitrack/features/admin/models/auth_security_config_model.dart';
import 'package:anitrack/features/admin/providers/admin_provider.dart';
import 'package:anitrack/features/auth/models/user_model.dart';
import 'package:anitrack/shared/design_system/design_system.dart';
import 'package:anitrack/shared/widgets/error_state.dart';
import 'package:anitrack/shared/widgets/loading_shimmer.dart';

class ServiceVerificationPanel extends ConsumerStatefulWidget {
  final UserModel currentUser;

  const ServiceVerificationPanel({
    super.key,
    required this.currentUser,
  });

  @override
  ConsumerState<ServiceVerificationPanel> createState() =>
      _ServiceVerificationPanelState();
}

class _ServiceVerificationPanelState
    extends ConsumerState<ServiceVerificationPanel> {
  String _selectedCategory = 'all';
  bool _issuesOnly = false;
  String _selectedServiceType = 'all';
  String _selectedStatus = 'all';
  String _search = '';
  final TextEditingController _searchCtrl = TextEditingController();
  final TextEditingController _testEmailCtrl = TextEditingController();
  final TextEditingController _testPhoneCtrl = TextEditingController();
  String? _activeProbeKey;
  bool _checkingAll = false;

  @override
  void initState() {
    super.initState();
    _testEmailCtrl.text = widget.currentUser.email;
  }

  @override
  void dispose() {
    _searchCtrl.dispose();
    _testEmailCtrl.dispose();
    _testPhoneCtrl.dispose();
    super.dispose();
  }

  Color _healthColor(BuildContext context, String state) {
    final cs = Theme.of(context).colorScheme;
    return switch (state) {
      'healthy' || 'sent' || 'verified' => Colors.green,
      'degraded' || 'simulated' => Colors.amber,
      'failing' || 'failed' || 'blocked' => cs.error,
      'disabled' => cs.onSurfaceVariant,
      _ => cs.outline,
    };
  }

  Future<void> _runProbe(String key, String endpoint, Map<String, dynamic> payload) async {
    if (_activeProbeKey != null) return;
    setState(() => _activeProbeKey = key);
    final res = await ref.read(adminActionsProvider.notifier).probeService(
          endpoint: endpoint,
          data: payload,
        );
    if (!mounted) return;
    setState(() => _activeProbeKey = null);

    if (res == null) {
      InAppNotification.error(
        context,
        ref.read(adminActionsProvider.notifier).lastError ??
            'Verification probe failed.',
      );
      return;
    }

    if (res.success) {
      InAppNotification.success(context, res.message);
    } else {
      InAppNotification.error(
        context,
        res.errorDetail != null && res.errorDetail!.isNotEmpty
            ? '${res.message} — ${res.errorDetail}'
            : res.message,
      );
    }
  }

  Future<void> _runCheckAll() async {
    if (_checkingAll) return;
    setState(() => _checkingAll = true);
    final res = await ref.read(adminActionsProvider.notifier).runLiveServiceChecks();
    if (!mounted) return;
    setState(() => _checkingAll = false);
    if (res == null) {
      InAppNotification.error(
        context,
        ref.read(adminActionsProvider.notifier).lastError ??
            'Failed running live service checks.',
      );
      return;
    }
    if (res.failedProbes > 0) {
      InAppNotification.warning(
        context,
        'Checked ${res.probedCount} service(s): ${res.failedProbes} failed. Review diagnostics below.',
      );
    } else {
      InAppNotification.success(
        context,
        'Live check passed across ${res.probedCount} configured service(s).',
      );
    }
  }

  Future<void> _openOAuthConfigDialog() async {
    final notifier = ref.read(adminActionsProvider.notifier);
    final loaded = await notifier.fetchAuthSecurityConfig();
    if (!mounted) return;
    if (loaded == null) {
      InAppNotification.error(
        context,
        notifier.lastError ?? 'Failed to load OAuth configuration.',
      );
      return;
    }

    await showDialog<void>(
      context: context,
      builder: (_) => _OAuthConfigDialog(
        initialConfig: loaded,
        onSave: (payload) async {
          final updated = await notifier.saveAuthSecurityConfig(payload);
          return (updated != null, notifier.lastError);
        },
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final cs = theme.colorScheme;
    final overviewAsync = ref.watch(serviceVerificationOverviewProvider);
    final logsAsync = ref.watch(
      serviceDeliveryLogsProvider((
        serviceType: _selectedServiceType,
        statusFilter: _selectedStatus,
        search: _search,
      )),
    );
    final canTest = widget.currentUser.isSuperAdmin || widget.currentUser.isAdmin;

    return SingleChildScrollView(
      padding: const EdgeInsets.all(20),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'Services Status & Diagnostics',
                      style: theme.textTheme.titleLarge?.copyWith(
                        fontWeight: FontWeight.w800,
                      ),
                    ),
                    const SizedBox(height: 4),
                    Text(
                      'Live operational status of Database, Redis, Scheduler, Storage, Email SMTP, SMS, OAuth, Webhooks, LLM AI, and Sync APIs — showing whether each is running and why.',
                      style: theme.textTheme.bodySmall?.copyWith(
                        color: cs.onSurfaceVariant,
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 8),
              Wrap(
                spacing: 8,
                runSpacing: 8,
                children: [
                  AniButton.outline(
                    size: AniButtonSize.small,
                    icon: Symbols.refresh,
                    label: 'Refresh',
                    onPressed: () {
                      ref.invalidate(serviceVerificationOverviewProvider);
                      ref.invalidate(serviceDeliveryLogsProvider);
                    },
                  ),
                  if (canTest) ...[
                    AniButton.tonal(
                      size: AniButtonSize.small,
                      icon: Symbols.key,
                      label: 'Configure OAuth',
                      onPressed: _openOAuthConfigDialog,
                    ),
                    AniButton.primary(
                      size: AniButtonSize.small,
                      icon: Symbols.network_check,
                      isLoading: _checkingAll,
                      label: 'Check All',
                      onPressed: _checkingAll ? null : _runCheckAll,
                    ),
                  ],
                ],
              ),
            ],
          ),
          const SizedBox(height: 16),

          // Health Overview Cards
          overviewAsync.when(
            loading: () => const ShimmerAdminListSkeleton(
              itemCount: 3,
              shrinkWrap: true,
              padding: EdgeInsets.zero,
            ),
            error: (e, _) => ErrorStateWidget.fromError(
              error: e,
              subject: 'service verification status',
              compact: true,
              onRetry: () => ref.invalidate(serviceVerificationOverviewProvider),
            ),
            data: (overview) {
              final isMobile = AppBreakpoints.isMobile(context);
              final filteredServices = overview.services.where((svc) {
                if (_selectedCategory != 'all' && svc.category != _selectedCategory) {
                  return false;
                }
                if (_issuesOnly && svc.running && svc.healthState == 'healthy') {
                  return false;
                }
                return true;
              }).toList();
              final notConfiguredOrDisabled =
                  overview.unconfiguredServices + overview.disabledServices;
              return Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Wrap(
                    spacing: 10,
                    runSpacing: 10,
                    children: [
                      _summaryPill(
                        context,
                        icon: Symbols.play_circle,
                        label: 'Running',
                        value: '${overview.runningServices} / ${overview.totalServices}',
                        color: overview.runningServices > 0 ? Colors.green : Colors.amber,
                      ),
                      _summaryPill(
                        context,
                        icon: Symbols.error,
                        label: 'Failing / Errors',
                        value: '${overview.failingServices}',
                        color: overview.failingServices > 0 ? cs.error : Colors.green,
                      ),
                      _summaryPill(
                        context,
                        icon: Symbols.settings_alert,
                        label: 'Not Configured / Off',
                        value: '$notConfiguredOrDisabled',
                        color: notConfiguredOrDisabled > 0 ? Colors.amber : cs.onSurfaceVariant,
                      ),
                      _summaryPill(
                        context,
                        icon: Symbols.outgoing_mail,
                        label: 'Events (24h)',
                        value: '${overview.totalEvents24h}',
                        color: cs.primary,
                      ),
                    ],
                  ),
                  const SizedBox(height: 12),
                  Wrap(
                    spacing: 8,
                    runSpacing: 8,
                    children: [
                      for (final cat in [
                        ('all', 'All'),
                        ('infrastructure', 'Infrastructure'),
                        ('auth', 'Auth & OAuth'),
                        ('webhooks', 'Webhooks'),
                        ('external_api', 'External APIs & AI'),
                      ])
                        AniFilterChip(
                          label: cat.$2,
                          isSelected: _selectedCategory == cat.$1,
                          onSelected: (_) => setState(() => _selectedCategory = cat.$1),
                        ),
                      AniFilterChip(
                        label: 'Issues Only',
                        isSelected: _issuesOnly,
                        onSelected: (v) => setState(() => _issuesOnly = v),
                      ),
                    ],
                  ),
                  const SizedBox(height: 14),
                  if (filteredServices.isEmpty)
                    Container(
                      width: double.infinity,
                      padding: const EdgeInsets.all(20),
                      decoration: BoxDecoration(
                        color: cs.surfaceContainerLow,
                        borderRadius: BorderRadius.circular(14),
                      ),
                      child: Text(
                        'No services match the current filter.',
                        style: theme.textTheme.bodyMedium?.copyWith(color: cs.onSurfaceVariant),
                      ),
                    )
                  else
                  Wrap(
                    spacing: 12,
                    runSpacing: 12,
                    children: filteredServices.map((svc) {
                      final color = _healthColor(context, svc.healthState);
                      return SizedBox(
                        width: isMobile ? double.infinity : 310,
                        child: Container(
                          padding: const EdgeInsets.all(14),
                          decoration: BoxDecoration(
                            color: cs.surfaceContainerLow,
                            borderRadius: BorderRadius.circular(14),
                            border: Border.all(
                              color: color.withValues(alpha: 0.35),
                            ),
                          ),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Row(
                                children: [
                                  Container(
                                    width: 8,
                                    height: 8,
                                    margin: const EdgeInsets.only(right: 8),
                                    decoration: BoxDecoration(
                                      shape: BoxShape.circle,
                                      color: svc.running
                                          ? (svc.healthState == 'degraded'
                                              ? Colors.amber
                                              : Colors.green)
                                          : (svc.healthState == 'failing'
                                              ? cs.error
                                              : cs.onSurfaceVariant),
                                    ),
                                  ),
                                  Expanded(
                                    child: Text(
                                      svc.label,
                                      style: theme.textTheme.titleSmall?.copyWith(
                                        fontWeight: FontWeight.w700,
                                      ),
                                    ),
                                  ),
                                  Container(
                                    padding: const EdgeInsets.symmetric(
                                      horizontal: 8,
                                      vertical: 3,
                                    ),
                                    decoration: BoxDecoration(
                                      color: color.withValues(alpha: 0.14),
                                      borderRadius: BorderRadius.circular(999),
                                    ),
                                    child: Text(
                                      svc.running
                                          ? 'RUNNING · ${svc.healthState.toUpperCase()}'
                                          : svc.healthState.toUpperCase(),
                                      style: TextStyle(
                                        fontSize: 9.5,
                                        fontWeight: FontWeight.w800,
                                        color: color,
                                      ),
                                    ),
                                  ),
                                ],
                              ),
                              const SizedBox(height: 6),
                              Text(
                                'Provider: ${svc.provider} · Success: ${svc.successRate.toStringAsFixed(0)}%'
                                '${svc.avgLatencyMs != null ? ' · ${svc.avgLatencyMs}ms' : ''}',
                                style: theme.textTheme.bodySmall?.copyWith(
                                  color: cs.onSurfaceVariant,
                                  fontSize: 11.5,
                                ),
                              ),
                              if (svc.statusReason.isNotEmpty) ...[
                                const SizedBox(height: 6),
                                Text(
                                  'Why: ${svc.statusReason}',
                                  maxLines: 3,
                                  overflow: TextOverflow.ellipsis,
                                  style: theme.textTheme.bodySmall?.copyWith(
                                    fontSize: 11.5,
                                    color: svc.running ? cs.onSurface : color,
                                    fontWeight: FontWeight.w500,
                                  ),
                                ),
                              ],
                              if (svc.missingConfig.isNotEmpty) ...[
                                const SizedBox(height: 6),
                                Text(
                                  'Missing config: ${svc.missingConfig.join(', ')}',
                                  maxLines: 2,
                                  overflow: TextOverflow.ellipsis,
                                  style: const TextStyle(
                                    fontSize: 10.5,
                                    fontWeight: FontWeight.w600,
                                    color: Colors.amber,
                                  ),
                                ),
                              ],
                              const SizedBox(height: 4),
                              Text(
                                'Sent: ${svc.succeeded24h} · Sim: ${svc.simulated24h} · Failed: ${svc.failed24h}',
                                style: theme.textTheme.bodySmall?.copyWith(
                                  color: cs.onSurfaceVariant,
                                  fontSize: 11,
                                ),
                              ),
                              if (svc.lastError != null &&
                                  svc.lastError!.isNotEmpty &&
                                  !svc.statusReason.contains(svc.lastError!)) ...[
                                const SizedBox(height: 6),
                                Text(
                                  svc.lastError!,
                                  maxLines: 2,
                                  overflow: TextOverflow.ellipsis,
                                  style: TextStyle(fontSize: 11, color: cs.error),
                                ),
                              ],
                              if (canTest &&
                                  (svc.serviceType.startsWith('oauth_') ||
                                      svc.serviceType == 'email_smtp' ||
                                      svc.serviceType == 'sms_gateway')) ...[
                                const SizedBox(height: 10),
                                Align(
                                  alignment: Alignment.centerRight,
                                  child: AniButton.tonal(
                                    size: AniButtonSize.small,
                                    icon: Symbols.network_check,
                                    isLoading: _activeProbeKey == svc.serviceType,
                                    label: 'Verify Now',
                                    onPressed: _activeProbeKey != null
                                        ? null
                                        : () {
                                            if (svc.serviceType == 'email_smtp') {
                                              final to = _testEmailCtrl.text.trim();
                                              _runProbe(
                                                'email_smtp',
                                                '/admin/auth-security/test-email',
                                                {'to_email': to.isNotEmpty ? to : widget.currentUser.email},
                                              );
                                            } else if (svc.serviceType == 'sms_gateway') {
                                              final phone = _testPhoneCtrl.text.trim();
                                              _runProbe(
                                                'sms_gateway',
                                                '/admin/auth-security/test-sms',
                                                {if (phone.isNotEmpty) 'to_phone': phone},
                                              );
                                            } else {
                                              final prov = svc.serviceType.replaceFirst('oauth_', '');
                                              _runProbe(
                                                svc.serviceType,
                                                '/admin/auth-security/test-oauth',
                                                {'provider': prov},
                                              );
                                            }
                                          },
                                  ),
                                ),
                              ],
                            ],
                          ),
                        ),
                      );
                    }).toList(),
                  ),
                ],
              );
            },
          ),

          if (canTest) ...[
            const SizedBox(height: 18),
            Wrap(
              spacing: 12,
              runSpacing: 12,
              crossAxisAlignment: WrapCrossAlignment.end,
              children: [
                SizedBox(
                  width: 260,
                  child: AniTextField(
                    controller: _testEmailCtrl,
                    labelText: 'Diagnostic Test Email Target',
                    hintText: 'admin@example.com',
                    prefixIcon: Symbols.mail,
                  ),
                ),
                SizedBox(
                  width: 240,
                  child: AniTextField(
                    controller: _testPhoneCtrl,
                    labelText: 'Diagnostic Test SMS Phone (Optional)',
                    hintText: '+15551234567',
                    prefixIcon: Symbols.sms,
                  ),
                ),
              ],
            ),
          ],

          const SizedBox(height: 24),
          Text(
            'Delivery & Verification Log Stream',
            style: theme.textTheme.titleMedium?.copyWith(fontWeight: FontWeight.w700),
          ),
          const SizedBox(height: 10),

          Wrap(
            spacing: 8,
            runSpacing: 8,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              SizedBox(
                width: 240,
                child: AniTextField(
                  controller: _searchCtrl,
                  hintText: 'Filter operation, provider, error...',
                  prefixIcon: Symbols.search,
                  onChanged: (v) => setState(() => _search = v.trim()),
                ),
              ),
              for (final st in [
                ('all', 'All Services'),
                ('email_smtp', 'Email SMTP'),
                ('sms_gateway', 'SMS'),
                ('oauth_anilist', 'AniList'),
                ('oauth_google', 'Google'),
                ('oauth_github', 'GitHub'),
                ('oauth_discord', 'Discord'),
              ])
                AniFilterChip(
                  label: st.$2,
                  isSelected: _selectedServiceType == st.$1,
                  onSelected: (_) => setState(() => _selectedServiceType = st.$1),
                ),
              for (final statusOpt in [
                ('all', 'Any Status'),
                ('sent', 'Sent'),
                ('verified', 'Verified'),
                ('simulated', 'Simulated'),
                ('failed', 'Failed'),
              ])
                AniFilterChip(
                  label: statusOpt.$2,
                  isSelected: _selectedStatus == statusOpt.$1,
                  onSelected: (_) => setState(() => _selectedStatus = statusOpt.$1),
                ),
            ],
          ),
          const SizedBox(height: 12),

          logsAsync.when(
            loading: () => const ShimmerAdminListSkeleton(
              itemCount: 5,
              shrinkWrap: true,
              padding: EdgeInsets.zero,
            ),
            error: (e, _) => ErrorStateWidget.fromError(
              error: e,
              subject: 'delivery logs',
              compact: true,
              onRetry: () => ref.invalidate(serviceDeliveryLogsProvider),
            ),
            data: (page) {
              if (page.items.isEmpty) {
                return Card(
                  child: Padding(
                    padding: const EdgeInsets.all(24),
                    child: Center(
                      child: Text(
                        'No service verification or delivery logs match your filter yet.',
                        style: theme.textTheme.bodyMedium?.copyWith(
                          color: cs.onSurfaceVariant,
                        ),
                      ),
                    ),
                  ),
                );
              }
              return Card(
                child: ListView.separated(
                  shrinkWrap: true,
                  physics: const NeverScrollableScrollPhysics(),
                  itemCount: page.items.length,
                  separatorBuilder: (_, _) => const Divider(height: 1, thickness: 0.5),
                  itemBuilder: (context, idx) {
                    final log = page.items[idx];
                    final statusColor = _healthColor(context, log.status);
                    return ListTile(
                      dense: true,
                      leading: Container(
                        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                        decoration: BoxDecoration(
                          color: statusColor.withValues(alpha: 0.14),
                          borderRadius: BorderRadius.circular(8),
                        ),
                        child: Text(
                          log.status.toUpperCase(),
                          style: TextStyle(
                            fontSize: 10,
                            fontWeight: FontWeight.w800,
                            color: statusColor,
                          ),
                        ),
                      ),
                      title: Text(
                        '${log.serviceType} · ${log.operation}',
                        style: const TextStyle(fontWeight: FontWeight.w600, fontSize: 13),
                      ),
                      subtitle: Text(
                        [
                          'provider=${log.provider}',
                          if (log.targetMasked != null) 'target=${log.targetMasked}',
                          if (log.latencyMs != null) '${log.latencyMs}ms',
                          if (log.errorDetail != null) 'error=${log.errorDetail}',
                        ].join(' · '),
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          fontSize: 11.5,
                          color: log.status == 'failed' ? cs.error : cs.onSurfaceVariant,
                        ),
                      ),
                      trailing: Text(
                        log.createdAt.split('.').first.replaceFirst('T', ' '),
                        style: theme.textTheme.labelSmall?.copyWith(
                          color: cs.onSurfaceVariant,
                        ),
                      ),
                    );
                  },
                ),
              );
            },
          ),
        ],
      ),
    );
  }

  Widget _summaryPill(
    BuildContext context, {
    required IconData icon,
    required String label,
    required String value,
    required Color color,
  }) {
    final cs = Theme.of(context).colorScheme;
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
      decoration: BoxDecoration(
        color: cs.surfaceContainerLow,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: color.withValues(alpha: 0.3)),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(icon, size: 18, color: color),
          const SizedBox(width: 8),
          Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                label,
                style: TextStyle(fontSize: 11, color: cs.onSurfaceVariant),
              ),
              Text(
                value,
                style: TextStyle(
                  fontSize: 15,
                  fontWeight: FontWeight.w800,
                  color: cs.onSurface,
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

class _OAuthConfigDialog extends StatefulWidget {
  final AuthSecurityConfigModel initialConfig;
  final Future<(bool, String?)> Function(Map<String, dynamic> payload) onSave;

  const _OAuthConfigDialog({
    required this.initialConfig,
    required this.onSave,
  });

  @override
  State<_OAuthConfigDialog> createState() => _OAuthConfigDialogState();
}

class _OAuthConfigDialogState extends State<_OAuthConfigDialog> {
  late bool _anilistEnabled;
  late bool _googleEnabled;
  late bool _githubEnabled;
  late bool _discordEnabled;
  late int _maxSessions;

  late final TextEditingController _anilistClientIdCtrl;
  late final TextEditingController _anilistSecretCtrl;
  late final TextEditingController _anilistRedirectCtrl;
  late final TextEditingController _googleClientIdCtrl;
  late final TextEditingController _googleSecretCtrl;
  late final TextEditingController _githubClientIdCtrl;
  late final TextEditingController _githubSecretCtrl;
  late final TextEditingController _discordClientIdCtrl;
  late final TextEditingController _discordSecretCtrl;

  bool _saving = false;

  @override
  void initState() {
    super.initState();
    final o = widget.initialConfig.oauth;
    _anilistEnabled = o.anilistEnabled;
    _googleEnabled = o.googleEnabled;
    _githubEnabled = o.githubEnabled;
    _discordEnabled = o.discordEnabled;
    _maxSessions = widget.initialConfig.adminMaxConcurrentSessions.clamp(1, 5);

    _anilistClientIdCtrl = TextEditingController(text: o.anilistClientId ?? '');
    _anilistSecretCtrl = TextEditingController();
    _anilistRedirectCtrl = TextEditingController(
      text: (o.anilistRedirectUri != null && o.anilistRedirectUri!.isNotEmpty)
          ? o.anilistRedirectUri!
          : 'anitrack://oauth/anilist/callback',
    );
    _googleClientIdCtrl = TextEditingController(text: o.googleClientId ?? '');
    _googleSecretCtrl = TextEditingController();
    _githubClientIdCtrl = TextEditingController(text: o.githubClientId ?? '');
    _githubSecretCtrl = TextEditingController();
    _discordClientIdCtrl = TextEditingController(text: o.discordClientId ?? '');
    _discordSecretCtrl = TextEditingController();
  }

  @override
  void dispose() {
    _anilistClientIdCtrl.dispose();
    _anilistSecretCtrl.dispose();
    _anilistRedirectCtrl.dispose();
    _googleClientIdCtrl.dispose();
    _googleSecretCtrl.dispose();
    _githubClientIdCtrl.dispose();
    _githubSecretCtrl.dispose();
    _discordClientIdCtrl.dispose();
    _discordSecretCtrl.dispose();
    super.dispose();
  }

  String? _resolveSecret(TextEditingController ctrl, String? existingMasked) {
    final raw = ctrl.text.trim();
    if (raw.isNotEmpty) return raw;
    return existingMasked;
  }

  Future<void> _submit() async {
    setState(() => _saving = true);
    final orig = widget.initialConfig.oauth;
    final updatedOAuth = OAuthConfigModel(
      anilistEnabled: _anilistEnabled,
      anilistClientId: _anilistClientIdCtrl.text.trim().isEmpty
          ? null
          : _anilistClientIdCtrl.text.trim(),
      anilistClientSecret:
          _resolveSecret(_anilistSecretCtrl, orig.anilistClientSecret),
      anilistRedirectUri: _anilistRedirectCtrl.text.trim().isEmpty
          ? 'anitrack://oauth/anilist/callback'
          : _anilistRedirectCtrl.text.trim(),
      googleEnabled: _googleEnabled,
      googleClientId: _googleClientIdCtrl.text.trim().isEmpty
          ? null
          : _googleClientIdCtrl.text.trim(),
      googleClientSecret:
          _resolveSecret(_googleSecretCtrl, orig.googleClientSecret),
      githubEnabled: _githubEnabled,
      githubClientId: _githubClientIdCtrl.text.trim().isEmpty
          ? null
          : _githubClientIdCtrl.text.trim(),
      githubClientSecret:
          _resolveSecret(_githubSecretCtrl, orig.githubClientSecret),
      discordEnabled: _discordEnabled,
      discordClientId: _discordClientIdCtrl.text.trim().isEmpty
          ? null
          : _discordClientIdCtrl.text.trim(),
      discordClientSecret:
          _resolveSecret(_discordSecretCtrl, orig.discordClientSecret),
    );
    final (ok, err) = await widget.onSave(
      widget.initialConfig.toPayload(
        updatedOAuth: updatedOAuth,
        maxSessions: _maxSessions,
      ),
    );
    if (!mounted) return;
    setState(() => _saving = false);
    if (ok) {
      InAppNotification.success(
        context,
        'OAuth credentials and session security updated.',
      );
      Navigator.of(context).pop();
    } else {
      InAppNotification.error(
        context,
        err ?? 'Failed to save OAuth configuration.',
      );
    }
  }

  Widget _providerBlock({
    required String title,
    required bool enabled,
    required ValueChanged<bool> onToggle,
    required TextEditingController clientIdCtrl,
    required TextEditingController secretCtrl,
    required String? maskedSecret,
    TextEditingController? extraCtrl,
    String? extraLabel,
  }) {
    final hasSavedSecret =
        maskedSecret != null && maskedSecret.trim().isNotEmpty;
    return Container(
      margin: const EdgeInsets.only(bottom: 12),
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(10),
        border: Border.all(
          color: Theme.of(context).colorScheme.outlineVariant,
        ),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Expanded(
                child: Text(
                  title,
                  style: const TextStyle(
                    fontWeight: FontWeight.w700,
                    fontSize: 13.5,
                  ),
                ),
              ),
              Switch(value: enabled, onChanged: onToggle),
            ],
          ),
          const SizedBox(height: 8),
          AniTextField(
            controller: clientIdCtrl,
            labelText: 'Client ID',
            hintText: 'OAuth Client ID',
          ),
          const SizedBox(height: 8),
          AniTextField(
            controller: secretCtrl,
            isPassword: true,
            labelText: hasSavedSecret
                ? 'Client Secret (Stored: $maskedSecret)'
                : 'Client Secret',
            hintText: hasSavedSecret
                ? 'Leave blank to preserve encrypted secret'
                : 'Paste client secret',
          ),
          if (extraCtrl != null) ...[
            const SizedBox(height: 8),
            AniTextField(
              controller: extraCtrl,
              labelText: extraLabel ?? 'Redirect URI',
              hintText: 'anitrack://oauth/anilist/callback',
            ),
          ],
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final o = widget.initialConfig.oauth;
    return Dialog(
      insetPadding: const EdgeInsets.all(24),
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 560, maxHeight: 680),
        child: Column(
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(20, 16, 12, 12),
              child: Row(
                children: [
                  const Icon(Symbols.shield_lock, size: 22),
                  const SizedBox(width: 8),
                  const Expanded(
                    child: Text(
                      'OAuth Providers & Admin Session Policy',
                      style: TextStyle(
                        fontSize: 16,
                        fontWeight: FontWeight.bold,
                      ),
                    ),
                  ),
                  IconButton(
                    icon: const Icon(Symbols.close),
                    onPressed: _saving ? null : () => Navigator.of(context).pop(),
                  ),
                ],
              ),
            ),
            const Divider(height: 1),
            Expanded(
              child: ListView(
                padding: const EdgeInsets.all(16),
                children: [
                  _providerBlock(
                    title: 'AniList OAuth2 (Watchlist Sync & Login)',
                    enabled: _anilistEnabled,
                    onToggle: (v) => setState(() => _anilistEnabled = v),
                    clientIdCtrl: _anilistClientIdCtrl,
                    secretCtrl: _anilistSecretCtrl,
                    maskedSecret: o.anilistClientSecret,
                    extraCtrl: _anilistRedirectCtrl,
                    extraLabel: 'Redirect URI',
                  ),
                  _providerBlock(
                    title: 'Google OAuth2',
                    enabled: _googleEnabled,
                    onToggle: (v) => setState(() => _googleEnabled = v),
                    clientIdCtrl: _googleClientIdCtrl,
                    secretCtrl: _googleSecretCtrl,
                    maskedSecret: o.googleClientSecret,
                  ),
                  _providerBlock(
                    title: 'GitHub OAuth2',
                    enabled: _githubEnabled,
                    onToggle: (v) => setState(() => _githubEnabled = v),
                    clientIdCtrl: _githubClientIdCtrl,
                    secretCtrl: _githubSecretCtrl,
                    maskedSecret: o.githubClientSecret,
                  ),
                  _providerBlock(
                    title: 'Discord OAuth2',
                    enabled: _discordEnabled,
                    onToggle: (v) => setState(() => _discordEnabled = v),
                    clientIdCtrl: _discordClientIdCtrl,
                    secretCtrl: _discordSecretCtrl,
                    maskedSecret: o.discordClientSecret,
                  ),
                  const SizedBox(height: 4),
                  Row(
                    children: [
                      const Expanded(
                        child: Text(
                          'Max Concurrent Admin Sessions (1-5)',
                          style: TextStyle(fontSize: 13, fontWeight: FontWeight.w600),
                        ),
                      ),
                      DropdownButton<int>(
                        value: _maxSessions,
                        items: [1, 2, 3, 4, 5]
                            .map((n) => DropdownMenuItem(value: n, child: Text('$n')))
                            .toList(),
                        onChanged: (v) {
                          if (v != null) setState(() => _maxSessions = v);
                        },
                      ),
                    ],
                  ),
                ],
              ),
            ),
            const Divider(height: 1),
            Padding(
              padding: const EdgeInsets.all(14),
              child: Row(
                mainAxisAlignment: MainAxisAlignment.end,
                children: [
                  AniButton.ghost(
                    label: 'Cancel',
                    onPressed: _saving ? null : () => Navigator.of(context).pop(),
                  ),
                  const SizedBox(width: 8),
                  AniButton.primary(
                    label: 'Save Configuration',
                    icon: Symbols.save,
                    isLoading: _saving,
                    onPressed: _saving ? null : _submit,
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}
