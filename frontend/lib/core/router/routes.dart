class AppRoutes {
  static const String splash = '/splash';
  static const String login = '/auth/login';
  static const String register = '/auth/register';
  static const String verifyEmail = '/auth/verify-email';
  static const String onboarding = '/auth/onboarding';
  static const String forgotPassword = '/auth/forgot-password';
  static const String anilistOAuthCallback = '/oauth/anilist/callback';

  // Main shell destinations
  static const String discover = '/discover';
  static const String community = '/community';
  static const String feed = '/feed';
  static const String social = '/social';
  static const String search = '/search';
  static const String watchlist = '/watchlist';
  static const String goblinList = '/goblin-list';
  static const String goblinConspiracy = '/goblin-conspiracy';
  static const String profile = '/profile';
  static const String mySocialProfile = '/u/me';
  static const String userProfile = '/u/:identifier';

  // Community Full-Page & Rich Post Studio
  static const String postEditor = '/post/editor';
  static const String postDetail = '/post/:id';
  static const String postEdit = '/post/:id/edit';

  // Details
  static const String animeDetail = '/anime/:id';
  static const String voiceActorDetail = '/voice-actor/:id';
  static const String category = '/category';
  static const String newEpisodes = '/new-episodes';
  static const String schedule = '/schedule';
  static const String upcoming = '/upcoming';
  static const String tierList = '/tier-list';
  static const String tournaments = '/tournaments';
  static const String compare = '/compare';
  static const String watchParty = '/watch-party';
  static const String settings = '/settings/:category';

  static String animeDetailRoute(int id) => '/anime/$id';
  static String postDetailRoute(int id) => '/post/$id';
  static String postEditRoute(int id) => '/post/$id/edit';
  static String userProfileRoute(String identifier) {
    final clean = identifier.trim().replaceFirst(RegExp(r'^@+'), '');
    return '/u/${Uri.encodeComponent(clean.isEmpty ? 'me' : clean)}';
  }
  static String settingsRoute(String category) => '/settings/$category';

  static const Set<String> _staticAllowedDeepLinks = {
    discover,
    community,
    feed,
    social,
    search,
    watchlist,
    goblinList,
    goblinConspiracy,
    profile,
    mySocialProfile,
    postEditor,
    category,
    newEpisodes,
    schedule,
    upcoming,
    tierList,
    tournaments,
    compare,
    watchParty,
  };

  static final RegExp _animeDetailPattern = RegExp(r'^/anime/\d{1,10}$');
  static final RegExp _voiceActorPattern = RegExp(r'^/voice-actor/\d{1,10}$');
  static final RegExp _postDetailPattern =
      RegExp(r'^/post/\d{1,10}(?:/edit)?$');
  static final RegExp _legacyCommunityPostPattern =
      RegExp(r'^/community/post/(\d{1,10})$');
  static final RegExp _userProfilePattern =
      RegExp(r'^/u/[A-Za-z0-9._%@~-]{1,80}$');
  static final RegExp _settingsCategoryPattern =
      RegExp(r'^/settings/[a-zA-Z0-9_-]{1,40}$');

  /// Validates an internal deep-link [rawRoute] (e.g. from OS notification taps)
  /// against an explicit allowlist of app routes, rejecting open redirects,
  /// scheme injections, backslashes, path traversal, and unknown paths.
  static String? sanitizeInternalDeepLink(String? rawRoute) {
    if (rawRoute == null) return null;
    final trimmed = rawRoute.trim();
    if (trimmed.isEmpty ||
        !trimmed.startsWith('/') ||
        trimmed.startsWith('//') ||
        trimmed.contains('\\') ||
        trimmed.contains('..') ||
        RegExp(r'[\r\n\x00]').hasMatch(trimmed)) {
      return null;
    }

    final parsed = Uri.tryParse(trimmed);
    if (parsed == null ||
        parsed.hasScheme ||
        parsed.hasAuthority ||
        parsed.host.isNotEmpty) {
      return null;
    }

    var path = parsed.path;
    if (path.contains('..') || path.contains('\\') || path.contains('//')) {
      return null;
    }
    if (path.length > 1 && path.endsWith('/')) {
      path = path.substring(0, path.length - 1);
    }

    final legacyPostMatch = _legacyCommunityPostPattern.firstMatch(path);
    if (legacyPostMatch != null) {
      path = '/post/${legacyPostMatch.group(1)}';
    }

    final isAllowed = _staticAllowedDeepLinks.contains(path) ||
        _animeDetailPattern.hasMatch(path) ||
        _voiceActorPattern.hasMatch(path) ||
        _postDetailPattern.hasMatch(path) ||
        _userProfilePattern.hasMatch(path) ||
        _settingsCategoryPattern.hasMatch(path);
    if (!isAllowed) {
      return null;
    }

    // Only forward harmless, non-credential query parameters for category/search/post links
    if (parsed.hasQuery) {
      final safeQuery = <String, String>{};
      for (final entry in parsed.queryParameters.entries) {
        final k = entry.key;
        if (k == 'q' ||
            k == 'genre' ||
            k == 'title' ||
            k == 'tab' ||
            k == 'comment' ||
            k == 'filter') {
          safeQuery[k] = entry.value;
        }
      }
      return Uri(path: path, queryParameters: safeQuery.isEmpty ? null : safeQuery)
          .toString();
    }
    return path;
  }
}
