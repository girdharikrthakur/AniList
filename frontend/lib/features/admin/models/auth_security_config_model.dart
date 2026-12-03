class OAuthConfigModel {
  final bool googleEnabled;
  final String? googleClientId;
  final String? googleClientSecret;
  final bool githubEnabled;
  final String? githubClientId;
  final String? githubClientSecret;
  final bool discordEnabled;
  final String? discordClientId;
  final String? discordClientSecret;
  final bool anilistEnabled;
  final String? anilistClientId;
  final String? anilistClientSecret;
  final String? anilistRedirectUri;

  const OAuthConfigModel({
    this.googleEnabled = false,
    this.googleClientId,
    this.googleClientSecret,
    this.githubEnabled = false,
    this.githubClientId,
    this.githubClientSecret,
    this.discordEnabled = false,
    this.discordClientId,
    this.discordClientSecret,
    this.anilistEnabled = false,
    this.anilistClientId,
    this.anilistClientSecret,
    this.anilistRedirectUri,
  });

  factory OAuthConfigModel.fromJson(Map<String, dynamic> json) {
    return OAuthConfigModel(
      googleEnabled: json['google_enabled'] as bool? ?? false,
      googleClientId: json['google_client_id'] as String?,
      googleClientSecret: json['google_client_secret'] as String?,
      githubEnabled: json['github_enabled'] as bool? ?? false,
      githubClientId: json['github_client_id'] as String?,
      githubClientSecret: json['github_client_secret'] as String?,
      discordEnabled: json['discord_enabled'] as bool? ?? false,
      discordClientId: json['discord_client_id'] as String?,
      discordClientSecret: json['discord_client_secret'] as String?,
      anilistEnabled: json['anilist_enabled'] as bool? ?? false,
      anilistClientId: json['anilist_client_id'] as String?,
      anilistClientSecret: json['anilist_client_secret'] as String?,
      anilistRedirectUri: json['anilist_redirect_uri'] as String?,
    );
  }

  Map<String, dynamic> toJson() => {
        'google_enabled': googleEnabled,
        'google_client_id': googleClientId,
        'google_client_secret': googleClientSecret,
        'github_enabled': githubEnabled,
        'github_client_id': githubClientId,
        'github_client_secret': githubClientSecret,
        'discord_enabled': discordEnabled,
        'discord_client_id': discordClientId,
        'discord_client_secret': discordClientSecret,
        'anilist_enabled': anilistEnabled,
        'anilist_client_id': anilistClientId,
        'anilist_client_secret': anilistClientSecret,
        'anilist_redirect_uri': anilistRedirectUri,
      };
}

class AuthSecurityConfigModel {
  final Map<String, dynamic> rawEmail;
  final Map<String, dynamic> rawSms;
  final OAuthConfigModel oauth;
  final int adminMaxConcurrentSessions;

  const AuthSecurityConfigModel({
    this.rawEmail = const {},
    this.rawSms = const {},
    this.oauth = const OAuthConfigModel(),
    this.adminMaxConcurrentSessions = 1,
  });

  factory AuthSecurityConfigModel.fromJson(Map<String, dynamic> json) {
    return AuthSecurityConfigModel(
      rawEmail: json['email'] is Map
          ? Map<String, dynamic>.from(json['email'] as Map)
          : const {},
      rawSms: json['sms'] is Map
          ? Map<String, dynamic>.from(json['sms'] as Map)
          : const {},
      oauth: json['oauth'] is Map
          ? OAuthConfigModel.fromJson(
              Map<String, dynamic>.from(json['oauth'] as Map),
            )
          : const OAuthConfigModel(),
      adminMaxConcurrentSessions:
          (json['admin_max_concurrent_sessions'] as num?)?.toInt() ?? 1,
    );
  }

  Map<String, dynamic> toPayload({
    required OAuthConfigModel updatedOAuth,
    int? maxSessions,
  }) =>
      {
        'email': rawEmail,
        'sms': rawSms,
        'oauth': updatedOAuth.toJson(),
        'admin_max_concurrent_sessions':
            maxSessions ?? adminMaxConcurrentSessions,
      };
}
