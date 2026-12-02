import 'package:flutter/widgets.dart';
import 'package:url_launcher/url_launcher.dart';
import 'package:anitrack/shared/design_system/in_app_notification.dart';

/// Parses [rawUrl] and returns a [Uri] only when it uses `http` or `https`
/// with a non-empty host.
Uri? parseExternalWebUri(String? rawUrl) {
  final trimmed = rawUrl?.trim();
  if (trimmed == null || trimmed.isEmpty) return null;
  final uri = Uri.tryParse(trimmed);
  if (uri == null) return null;
  final scheme = uri.scheme.toLowerCase();
  if ((scheme != 'https' && scheme != 'http') || uri.host.isEmpty) {
    return null;
  }
  return uri;
}

/// Safely launches an external `http`/`https` URL without relying on Android 11+
/// `canLaunchUrl` package visibility queries, reporting failures via
/// [InAppNotification] when [context] is provided.
Future<bool> safeLaunchExternalUrl(
  String? rawUrl, {
  BuildContext? context,
  String failureMessage = 'Could not open external link.',
  bool Function(Uri uri)? uriValidator,
}) async {
  final uri = parseExternalWebUri(rawUrl);
  if (uri == null || (uriValidator != null && !uriValidator(uri))) {
    if (context != null && context.mounted) {
      InAppNotification.warning(context, failureMessage);
    }
    return false;
  }
  return safeLaunchExternalUri(
    uri,
    context: context,
    failureMessage: failureMessage,
  );
}

/// Safely launches a pre-parsed external [uri] (restricted to `http`/`https`).
Future<bool> safeLaunchExternalUri(
  Uri uri, {
  BuildContext? context,
  String failureMessage = 'Could not open external link.',
}) async {
  final scheme = uri.scheme.toLowerCase();
  if ((scheme != 'https' && scheme != 'http') || uri.host.isEmpty) {
    if (context != null && context.mounted) {
      InAppNotification.warning(context, failureMessage);
    }
    return false;
  }
  try {
    final launched = await launchUrl(
      uri,
      mode: LaunchMode.externalApplication,
    );
    if (!launched && context != null && context.mounted) {
      InAppNotification.warning(context, failureMessage);
    }
    return launched;
  } catch (_) {
    if (context != null && context.mounted) {
      InAppNotification.warning(context, failureMessage);
    }
    return false;
  }
}
