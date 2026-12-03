class AppRoutes {
  static const String splash = '/splash';
  static const String login = '/auth/login';
  static const String register = '/auth/register';
  static const String verifyEmail = '/auth/verify-email';
  static const String forgotPassword = '/auth/forgot-password';
  static const String anilistOAuthCallback = '/oauth/anilist/callback';

  // Main shell destinations
  static const String discover = '/discover';
  static const String feed = '/feed';
  static const String social = '/social';
  static const String search = '/search';
  static const String watchlist = '/watchlist';
  static const String profile = '/profile';

  // Community Full-Page & Rich Post Studio
  static const String postEditor = '/post/editor';
  static const String postDetail = '/post/:id';
  static const String postEdit = '/post/:id/edit';

  // Details & Admin
  static const String animeDetail = '/anime/:id';
  static const String voiceActorDetail = '/voice-actor/:id';
  static const String category = '/category';
  static const String schedule = '/schedule';
  static const String upcoming = '/upcoming';
  static const String tierList = '/tier-list';
  static const String tournaments = '/tournaments';
  static const String compare = '/compare';
  static const String watchParty = '/watch-party';
  static const String adminDashboard = '/admin/dashboard';
  static const String settings = '/settings/:category';

  static String animeDetailRoute(int id) => '/anime/$id';
  static String postDetailRoute(int id) => '/post/$id';
  static String postEditRoute(int id) => '/post/$id/edit';
  static String settingsRoute(String category) => '/settings/$category';
}
