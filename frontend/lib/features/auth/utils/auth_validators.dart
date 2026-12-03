import 'package:anitrack/l10n/generated/app_localizations.dart';

/// Shared validation rules aligned strictly with backend auth schemas.
class AuthValidators {
  AuthValidators._();

  static final RegExp _emailRegex = RegExp(
    r'^[A-Za-z0-9._%+\-]+@[A-Za-z0-9.\-]+\.[A-Za-z]{2,}$',
  );
  static final RegExp _usernameRegex = RegExp(r'^[A-Za-z0-9_.\-]+$');
  static final RegExp _digitOrSpecialRegex = RegExp(r'[0-9]|[^A-Za-z0-9]');
  static final RegExp _otpRegex = RegExp(r'^\d{6}$');

  static const String usernameRuleHint =
      '3-50 characters using letters, numbers, underscores (_), periods (.), or hyphens (-). No spaces.';
  static const String passwordRuleHint =
      '8-128 characters, at least one number or special character, and no leading or trailing spaces.';

  static bool isValidUsernameFormat(String value) {
    final trimmed = value.trim();
    return trimmed.length >= 3 &&
        trimmed.length <= 50 &&
        !trimmed.contains(RegExp(r'\s')) &&
        _usernameRegex.hasMatch(trimmed);
  }

  static bool hasValidPasswordLength(String value) =>
      value.length >= 8 && value.length <= 128;

  static bool hasPasswordDigitOrSpecial(String value) =>
      _digitOrSpecialRegex.hasMatch(value);

  static bool hasNoEdgeSpaces(String value) => value == value.trim();

  static String? validateEmail(String? val, AppLocalizations l10n) {
    final trimmed = val?.trim() ?? '';
    if (trimmed.isEmpty) return l10n.authEmailRequired;
    if (!_emailRegex.hasMatch(trimmed)) return l10n.authEmailInvalid;
    return null;
  }

  static String? validateUsername(String? val, AppLocalizations l10n) {
    final trimmed = val?.trim() ?? '';
    if (trimmed.length < 3 || trimmed.length > 50) {
      return l10n.authUsernameMinLength;
    }
    if (trimmed.contains(RegExp(r'\s')) || !_usernameRegex.hasMatch(trimmed)) {
      return 'Username can only contain letters, numbers, underscores, periods, and hyphens';
    }
    return null;
  }

  static String? validatePassword(String? val, AppLocalizations l10n) {
    if (val == null || val.isEmpty) return l10n.authPasswordRequired;
    if (!hasNoEdgeSpaces(val)) {
      return 'Password cannot start or end with spaces';
    }
    if (val.length < 8) return l10n.authPasswordMinLength;
    if (val.length > 128) {
      return 'Password must be 8-128 characters in length';
    }
    if (!hasPasswordDigitOrSpecial(val)) {
      return 'Password must contain at least one number or special character';
    }
    return null;
  }

  static String? validateOtpCode(String? val, String requiredOrInvalidMessage) {
    final trimmed = val?.trim() ?? '';
    if (!_otpRegex.hasMatch(trimmed)) {
      return requiredOrInvalidMessage;
    }
    return null;
  }
}
