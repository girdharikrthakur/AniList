// ignore: unused_import
import 'package:intl/intl.dart' as intl;
import 'app_localizations.dart';

// ignore_for_file: type=lint

/// The translations for English (`en`).
class AppLocalizationsEn extends AppLocalizations {
  AppLocalizationsEn([String locale = 'en']) : super(locale);

  @override
  String get appTitle => 'AniTrack';

  @override
  String get navAppSubtitle => 'ANIME TRACKER';

  @override
  String get navDiscover => 'Discover';

  @override
  String get navDiscoverTooltip => 'Discover & Trending';

  @override
  String get navFeed => 'Feed';

  @override
  String get navFeedTooltip => 'Anime News & Official Feed';

  @override
  String get navSocial => 'Social';

  @override
  String get navSocialTooltip => 'Community Social Feed';

  @override
  String get navSearch => 'Search';

  @override
  String get navSearchTooltip => 'Search Anime Universe';

  @override
  String get navMyList => 'My List';

  @override
  String get navMyListTooltip => 'My Anime Watchlist';

  @override
  String get navSettings => 'Settings';

  @override
  String get navSettingsTooltip => 'Settings';

  @override
  String get collapseSidebar => 'Collapse sidebar';

  @override
  String get expandSidebar => 'Expand sidebar';

  @override
  String get switchAppearance => 'Switch appearance';

  @override
  String get lightTheme => 'Light Theme';

  @override
  String get darkTheme => 'Dark Theme';

  @override
  String get backToTop => 'Back to top';

  @override
  String get pressBackAgainToExit => 'Press back again to exit';

  @override
  String get backgroundActivity => 'Background Activity...';

  @override
  String get back => 'Back';

  @override
  String get cancel => 'Cancel';

  @override
  String get confirm => 'Confirm';

  @override
  String get save => 'Save';

  @override
  String get close => 'Close';

  @override
  String get done => 'Done';

  @override
  String get retry => 'Retry';

  @override
  String get returnHome => 'Return Home';

  @override
  String get search => 'Search';

  @override
  String get loading => 'Loading...';

  @override
  String get errorDisplayRenderingException => 'Display Rendering Exception';

  @override
  String get settingsTitle => 'Settings';

  @override
  String get settingsAndPreferences => 'Settings & Preferences';

  @override
  String get settingsCatAccount => 'Account & Security';

  @override
  String get settingsCatAppearance => 'Personalization';

  @override
  String get settingsCatPlayback => 'Streaming & Playback';

  @override
  String get settingsCatContent => 'Content & Safety';

  @override
  String get settingsCatPrivacy => 'Viewing Insights & Privacy';

  @override
  String get settingsCatStorage => 'Data, Storage & Backup';

  @override
  String get settingsCatActivity => 'Background Activity';

  @override
  String get settingsCatSystem => 'System & Information';

  @override
  String get settingsSummaryGuest => 'Guest Mode · Sign in to sync';

  @override
  String get settingsSummaryVerified => 'Verified';

  @override
  String get settingsSummaryUnverified => 'Unverified';

  @override
  String settingsSummaryAccount(String email, String verificationStatus) {
    return '$email · $verificationStatus';
  }

  @override
  String get settingsSummaryModeDark => 'Dark';

  @override
  String get settingsSummaryModeLight => 'Light';

  @override
  String get settingsSummaryModeSystem => 'System';

  @override
  String settingsSummaryAppearance(
    String presetName,
    String modeLabel,
    String fontName,
  ) {
    return '$presetName · $modeLabel Mode · $fontName';
  }

  @override
  String get settingsSummaryAuto => 'Auto';

  @override
  String get settingsSummaryAutoTrailersOn => 'Auto-trailers ON';

  @override
  String get settingsSummaryAutoTrailersOff => 'Auto-trailers OFF';

  @override
  String settingsSummaryPlayback(String provider, String trailerStatus) {
    return '$provider · $trailerStatus';
  }

  @override
  String get settingsSummarySafeFiltered => 'Safe Mode (18+ Filtered)';

  @override
  String get settingsSummarySafeUnfiltered => 'Safe Mode (Unfiltered)';

  @override
  String get settingsSummaryPrivacyOn =>
      'Personalized Learning ON · Taste Insights';

  @override
  String get settingsSummaryPrivacyOff => 'Learning Paused · Private Mode';

  @override
  String get settingsSummaryStorage => 'Cloud Sync · Cache & JSON Backup';

  @override
  String settingsSummaryActivityRunning(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count background tasks running',
      one: '1 background task running',
    );
    return '$_temp0';
  }

  @override
  String get settingsSummaryActivityIdle => 'All services up to date';

  @override
  String settingsSummarySystem(String version) {
    return 'v$version · Licenses & Legal';
  }

  @override
  String get appearanceThemeMode => 'Theme Mode';

  @override
  String get appearanceThemeModeDarkDesc => 'Dark mode (Aesthetic anime slate)';

  @override
  String get appearanceThemeModeLightDesc => 'Light mode (Crisp clean)';

  @override
  String get appearanceThemeModeSystemDesc => 'Follow system settings';

  @override
  String get appearanceChooseThemeMode => 'Choose Theme Mode';

  @override
  String get appearanceDarkMode => 'Dark Mode';

  @override
  String get appearanceDarkModeSub => 'Deep slate anime aesthetic';

  @override
  String get appearanceLightMode => 'Light Mode';

  @override
  String get appearanceLightModeSub => 'Crisp bright styling';

  @override
  String get appearanceSystemDefault => 'System Default';

  @override
  String get appearanceSystemDefaultSub => 'Follows OS appearance';

  @override
  String get appearanceAccentPreset => 'Accent Preset';

  @override
  String get appearanceOledTitle => 'OLED Pure Black Mode';

  @override
  String get appearanceOledSub =>
      'Pitch-black (#000000) for OLED panels & infinite contrast';

  @override
  String get appearanceGlassmorphismTitle => 'Frosted Glassmorphism';

  @override
  String get appearanceGlassmorphismSub =>
      'Borderless translucent cards with soft ambient glow & backdrop blur';

  @override
  String get appearanceTypographyTitle => 'Typography & Font Family';

  @override
  String get appearanceTypographyDialogTitle => 'Choose Typography';

  @override
  String get appearanceTypographyDialogSub =>
      'Select font family for titles, text, and labels';

  @override
  String get appearanceFontSizeTitle => 'Text & Font Size';

  @override
  String get appearanceFontSizeSub =>
      'Adjust text scale across cards, menus, and details';

  @override
  String get appearanceFontSizeReset => 'Reset';

  @override
  String get appearanceAppLanguageTitle => 'App Language';

  @override
  String get appearanceAppLanguageDialogTitle => 'Choose App Language';

  @override
  String get appearanceAppLanguageDialogSub =>
      'Sets the language for menus, labels, and navigation';

  @override
  String get appearanceAppLanguageSystem => 'System Default';

  @override
  String appearanceAppLanguageSystemSub(String resolvedName) {
    return 'Follow device language ($resolvedName)';
  }

  @override
  String appearanceLanguageApplied(String languageName) {
    return 'App language changed to $languageName';
  }

  @override
  String get appearanceTitleLanguageTitle => 'Preferred Title Language';

  @override
  String get appearanceTitleLanguageDialogTitle => 'Title Display Language';

  @override
  String get appearanceTitleLanguageRomaji => 'Romaji';

  @override
  String get appearanceTitleLanguageRomajiDesc =>
      'Romaji (e.g. Sousou no Frieren)';

  @override
  String get appearanceTitleLanguageEnglish => 'English';

  @override
  String get appearanceTitleLanguageEnglishDesc =>
      'English (e.g. Frieren: Beyond Journey\'s End)';

  @override
  String get appearanceTitleLanguageNative => 'Native Japanese';

  @override
  String get appearanceTitleLanguageNativeDesc =>
      'Native Japanese (e.g. 葬送のフリーレン)';

  @override
  String get appearanceLivePreviewTitle => 'Live Theme & Font Preview';

  @override
  String appearanceLivePreviewSampleMeta(String genres, String episodes) {
    return '$genres · $episodes';
  }

  @override
  String episodeCount(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count Episodes',
      one: '1 Episode',
    );
    return '$_temp0';
  }

  @override
  String get statusReleasing => 'Airing';

  @override
  String get statusFinished => 'Finished';

  @override
  String get statusNotYetReleased => 'Upcoming';

  @override
  String get statusCancelled => 'Cancelled';

  @override
  String get statusHiatus => 'On Hiatus';

  @override
  String get formatTv => 'TV';

  @override
  String get formatTvShort => 'TV Short';

  @override
  String get formatMovie => 'Movie';

  @override
  String get formatSpecial => 'Special';

  @override
  String get formatOva => 'OVA';

  @override
  String get formatOna => 'ONA';

  @override
  String get formatMusic => 'Music';

  @override
  String get seasonSpring => 'Spring';

  @override
  String get seasonSummer => 'Summer';

  @override
  String get seasonFall => 'Fall';

  @override
  String get seasonWinter => 'Winter';

  @override
  String get watchlistWatching => 'Watching';

  @override
  String get watchlistCompleted => 'Completed';

  @override
  String get watchlistPlanToWatch => 'Plan to Watch';

  @override
  String get watchlistPaused => 'Paused';

  @override
  String get watchlistDropped => 'Dropped';

  @override
  String get genreAction => 'Action';

  @override
  String get genreAdventure => 'Adventure';

  @override
  String get genreComedy => 'Comedy';

  @override
  String get genreDrama => 'Drama';

  @override
  String get genreEcchi => 'Ecchi';

  @override
  String get genreFantasy => 'Fantasy';

  @override
  String get genreHorror => 'Horror';

  @override
  String get genreMahouShoujo => 'Mahou Shoujo';

  @override
  String get genreMecha => 'Mecha';

  @override
  String get genreMusic => 'Music';

  @override
  String get genreMystery => 'Mystery';

  @override
  String get genrePsychological => 'Psychological';

  @override
  String get genreRomance => 'Romance';

  @override
  String get genreSciFi => 'Sci-Fi';

  @override
  String get genreSliceOfLife => 'Slice of Life';

  @override
  String get genreSports => 'Sports';

  @override
  String get genreSupernatural => 'Supernatural';

  @override
  String get genreThriller => 'Thriller';

  @override
  String epsShort(int count) {
    return '$count eps';
  }

  @override
  String get quickPeek => 'Quick Peek';

  @override
  String get releaseTagInProduction => 'In Production';

  @override
  String get releaseTagJustAnnounced => 'Just Announced';

  @override
  String get tryAgain => 'Try Again';

  @override
  String get reportIssue => 'Report Issue';

  @override
  String hoursShort(String hours) {
    return '$hours h';
  }

  @override
  String get discoverLoadingCatalog => 'Loading anime catalog...';

  @override
  String get discoverSearchTooltip => 'Search Anime';

  @override
  String get discoverWeeklySchedule => 'Weekly Airing Schedule';

  @override
  String get discoverWeeklyScheduleSub =>
      'Track simulcasts, release countdowns, and upcoming episodes today';

  @override
  String get discoverOpenCalendar => 'Open Calendar';

  @override
  String get discoverUpcomingAnime => 'Upcoming Anime';

  @override
  String get discoverTournaments => 'Tournaments';

  @override
  String get discoverTierListStudio => 'Tier List Studio';

  @override
  String get discoverVersusCompare => 'Versus Compare';

  @override
  String get discoverVibeSearch => 'Vibe Search';

  @override
  String get discoverWatchParty => 'Watch Party';

  @override
  String get discoverSeeAll => 'See All';

  @override
  String get discoverNoAnimeFound => 'No anime found';

  @override
  String get discoverPicksTonight => 'Standout Picks For Tonight';

  @override
  String get discoverPickedForYou => 'Picked For You · Learned Taste';

  @override
  String discoverSignalsCount(int count) {
    return '$count signals';
  }

  @override
  String get discoverTrendingNow => 'Trending Now';

  @override
  String get discoverTrendingAnime => 'Trending Anime';

  @override
  String get discoverFall2024Popular => 'Fall 2024 Popular';

  @override
  String get discoverFall2024Anime => 'Fall 2024 Anime';

  @override
  String get discoverTopActionAdventure => 'Top Action & Adventure';

  @override
  String get discoverActionAdventure => 'Action & Adventure';

  @override
  String get discoverRomanceDramaHits => 'Romance & Drama Hits';

  @override
  String get discoverRomanceDrama => 'Romance & Drama';

  @override
  String get discoverAllTimeMasterpieces => 'All-Time Masterpieces';

  @override
  String get discoverSliceOfLifeRelaxing => 'Slice of Life & Relaxing';

  @override
  String get discoverSliceOfLifeAnime => 'Slice of Life Anime';

  @override
  String get discoverPsychologicalMindGames => 'Psychological & Mind Games';

  @override
  String get discoverPsychologicalAnime => 'Psychological Anime';

  @override
  String get discoverSciFiCyberpunk => 'Sci-Fi & Cyberpunk';

  @override
  String get discoverSciFiAnime => 'Sci-Fi Anime';

  @override
  String get watchlistTitle => 'My Watchlist';

  @override
  String get watchlistCloseSearch => 'Close search';

  @override
  String get watchlistFilterTooltip => 'Filter in watchlist';

  @override
  String get watchlistSignIn => 'Sign In';

  @override
  String get watchlistRefresh => 'Refresh';

  @override
  String get watchlistStatTotal => 'Total';

  @override
  String get watchlistStatEpisodes => 'Episodes';

  @override
  String get watchlistStatHours => 'Hours';

  @override
  String get watchlistStatRating => 'Rating';

  @override
  String get watchlistFilterHint => 'Filter current list by title...';

  @override
  String watchlistEmptyTitle(String statusLabel) {
    return 'No anime in $statusLabel';
  }

  @override
  String get watchlistEmptyGuest =>
      'Sign in to sync and manage your personal anime watchlist across all your devices.';

  @override
  String get watchlistEmptyAuth =>
      'Add titles to this list from Discover, Search, or the trending shelf below.';

  @override
  String get watchlistSignInNow => 'Sign In Now';

  @override
  String get watchlistInspirationHeader => 'Need Inspiration? Trending Anime';

  @override
  String get watchlistExploreMore => 'Explore More';

  @override
  String get watchlistWatchAction => 'Watch';

  @override
  String get watchlistAddAction => 'Add';

  @override
  String watchlistAddedToast(String title, String statusLabel) {
    return 'Added \"$title\" to $statusLabel';
  }

  @override
  String watchlistAddFailedToast(String title, String statusLabel) {
    return 'Could not add \"$title\" to $statusLabel';
  }

  @override
  String get watchlistSignInToSaveToast =>
      'Sign in to save anime to your cloud watchlist';

  @override
  String get searchInputHint => 'Search anime by title, tag, genre...';

  @override
  String get searchClearTooltip => 'Clear search';

  @override
  String get searchFilteredLabel => 'Filtered';

  @override
  String get searchFiltersLabel => 'Filters';

  @override
  String get searchFilterModalTitle => 'Filter & Sort Anime';

  @override
  String get searchResetAll => 'Reset All';

  @override
  String get searchSortOrder => 'Sort Order';

  @override
  String get searchSortPopularity => 'Popularity';

  @override
  String get searchSortScore => 'Highest Score';

  @override
  String get searchSortTrending => 'Trending';

  @override
  String get searchSortYear => 'Release Year';

  @override
  String get searchSortTitle => 'Title (A-Z)';

  @override
  String get searchGenresLabel => 'Genres';

  @override
  String searchSelectedCount(int count) {
    return '$count selected';
  }

  @override
  String get searchTropesTagsLabel => 'Tropes & Tags';

  @override
  String get searchFormatLabel => 'Format';

  @override
  String get searchStatusLabel => 'Status';

  @override
  String get searchSeasonLabel => 'Season';

  @override
  String get searchMinScoreLabel => 'Minimum Score';

  @override
  String get searchScoreAny => 'Any';

  @override
  String get searchApplyFilters => 'Apply Filters';

  @override
  String get searchNoMatchesTitle => 'No anime matches found';

  @override
  String searchNoMatchesMessage(String query) {
    return 'No results for \"$query\". Try adjusting filters or keywords.';
  }

  @override
  String searchFoundResults(int total, String query) {
    return 'Found $total results for \"$query\"';
  }

  @override
  String searchShowingFiltered(int total) {
    return 'Showing $total filtered anime';
  }

  @override
  String get searchClearFilters => 'Clear filters';

  @override
  String get searchClearAll => 'Clear All';

  @override
  String get searchLoadingMore => 'Loading more anime...';

  @override
  String searchAllLoaded(int count) {
    return 'All results loaded ($count titles)';
  }

  @override
  String get searchChipAll => 'All';

  @override
  String get searchChipTvSeries => 'TV Series';

  @override
  String get searchChipMovies => 'Movies';

  @override
  String get searchChipTopAiring => 'Top Airing';

  @override
  String get searchChipCompleted => 'Completed';

  @override
  String get searchRecentSearches => 'Recent Searches';

  @override
  String get searchTrendingSearches => 'Trending Searches';

  @override
  String get searchExploreByGenre => 'Explore by Genre';

  @override
  String searchCategoriesCount(int count) {
    return '$count Categories';
  }

  @override
  String get searchExploreByTropeTag => 'Explore by Trope & Tag';

  @override
  String get searchPopularRightNow => 'Popular Right Now';

  @override
  String searchFilterPrefixGenre(String value) {
    return 'Genre: $value';
  }

  @override
  String searchFilterPrefixTag(String value) {
    return 'Tag: $value';
  }

  @override
  String searchFilterPrefixFormat(String value) {
    return 'Format: $value';
  }

  @override
  String searchFilterPrefixStatus(String value) {
    return 'Status: $value';
  }

  @override
  String searchFilterPrefixSeason(String value) {
    return 'Season: $value';
  }

  @override
  String searchFilterPrefixSort(String value) {
    return 'Sort: $value';
  }

  @override
  String searchFilterPrefixMin(int percent) {
    return 'Min: $percent%';
  }

  @override
  String get authSignIn => 'Sign In';

  @override
  String get authSignedInSuccess => 'Signed in successfully';

  @override
  String authWelcomeBack(String appName) {
    return 'Welcome back to $appName';
  }

  @override
  String get authLoginSubtitle =>
      'Track anime, sync your watch progress across all devices.';

  @override
  String get authEmailAddress => 'Email Address';

  @override
  String get authEmailRequired => 'Please enter your email';

  @override
  String get authEmailInvalid => 'Enter a valid email address';

  @override
  String get authPassword => 'Password';

  @override
  String get authPasswordHint => 'Enter your password';

  @override
  String get authPasswordRequired => 'Please enter your password';

  @override
  String get authForgotPassword => 'Forgot password?';

  @override
  String get authNoAccount => 'Don\'t have an account?';

  @override
  String get authCreateAccount => 'Create Account';

  @override
  String authJoinApp(String appName) {
    return 'Join $appName';
  }

  @override
  String get authRegisterSubtitle =>
      'Track, discover, and organize your anime journey.';

  @override
  String get authUsername => 'Username';

  @override
  String get authUsernameMinLength => 'Username must be at least 3 characters';

  @override
  String get authUsernameInvalidChars => '3-50 characters with no spaces';

  @override
  String get authUsernameTaken =>
      'This username is already taken. Please choose another.';

  @override
  String get authEmailRegistered =>
      'This email is already registered. Please sign in instead.';

  @override
  String get authAccountCreated =>
      'Account created! Enter the verification code sent to your email.';

  @override
  String get authPasswordMinHint => 'Min 8 characters';

  @override
  String get authPasswordMinLength => 'Password must be at least 8 characters';

  @override
  String get authTermsNotice =>
      'By creating an account, you agree to AniTrack\'s Terms of Service and Privacy Policy.';

  @override
  String get authHaveAccount => 'Already have an account?';

  @override
  String get scheduleAiringCalendar => 'Airing Calendar';

  @override
  String get scheduleSubtitle => 'Simulcast schedule & live episode countdowns';

  @override
  String get scheduleRefreshTooltip => 'Refresh schedule';

  @override
  String scheduleAiredMinutesAgo(int minutes) {
    return 'Aired ${minutes}m ago';
  }

  @override
  String scheduleAiredHoursAgo(int hours, int minutes) {
    return 'Aired ${hours}h ${minutes}m ago';
  }

  @override
  String get scheduleAired => 'Aired';

  @override
  String scheduleInDaysHours(int days, int hours) {
    return 'In ${days}d ${hours}h';
  }

  @override
  String scheduleInHoursMinutes(int hours, int minutes) {
    return 'In ${hours}h ${minutes}m';
  }

  @override
  String scheduleInMinutes(int minutes) {
    return 'In ${minutes}m';
  }

  @override
  String get scheduleAiringNow => 'Airing now!';

  @override
  String get upcomingTitle => 'Upcoming Anime';

  @override
  String get upcomingLoading => 'Discovering upcoming anime & release dates...';

  @override
  String get upcomingLoadError =>
      'Unable to load upcoming anime. Please check your connection.';

  @override
  String upcomingTitlesCount(int count) {
    return '$count Titles';
  }

  @override
  String get upcomingRefreshTooltip => 'Refresh Upcoming Releases';

  @override
  String get upcomingSubtitle =>
      'Track scheduled release years, studio production progress, and newly announced projects.';

  @override
  String get upcomingFilterAll => 'All';

  @override
  String get upcomingFilterScheduled => 'Scheduled';

  @override
  String get upcomingFilterInProduction => 'In Production';

  @override
  String get upcomingFilterJustAnnounced => 'Just Announced';

  @override
  String get upcomingFilterMovies => 'Movies';

  @override
  String get goBack => 'Go Back';

  @override
  String get scheduleToday => 'Today';

  @override
  String get scheduleYesterday => 'Yesterday';

  @override
  String get scheduleTomorrow => 'Tomorrow';

  @override
  String get scheduleNoBroadcastsTitle =>
      'No broadcasts scheduled for this day';

  @override
  String get scheduleNoBroadcastsMsg =>
      'Check adjacent days or check back during seasonal premieres.';

  @override
  String epShort(int episode) {
    return 'Ep $episode';
  }

  @override
  String upcomingNoTitlesForFilter(String filter) {
    return 'No titles found for \"$filter\"';
  }

  @override
  String get upcomingViewAll => 'View All Upcoming';

  @override
  String get upcomingViewAllShort => 'View All';

  @override
  String get upcomingBackToHome => 'Back to Upcoming Home';

  @override
  String get quickPeekCloseTooltip => 'Close quick peek';

  @override
  String get quickPeekScore => 'Score';

  @override
  String get quickPeekRating => 'Rating';

  @override
  String get quickPeekMatch => 'Match';

  @override
  String get quickPeekTrailer => 'Trailer';

  @override
  String get quickPeekFullDetails => 'Full Details';

  @override
  String get quickPeekStartWatching => 'Start Watching';

  @override
  String get quickPeekDecrementEp => 'Decrement episode';

  @override
  String get quickPeekIncrementEp => 'Increment episode';

  @override
  String quickPeekEpisodeRecorded(int episode) {
    return 'Episode $episode recorded';
  }

  @override
  String get quickPeekSignInPrompt => 'Sign in to add anime to your watchlist';

  @override
  String quickPeekAddedTo(String statusLabel) {
    return 'Added to $statusLabel';
  }

  @override
  String get quickPeekUpdateFailed => 'Could not update watchlist';

  @override
  String get playbackPreferredProvider => 'Preferred Streaming Provider';

  @override
  String playbackDefaultOn(String site) {
    return 'Default playback on $site';
  }

  @override
  String get playbackAutoTrailersTitle =>
      'Auto-open Trailers in External Player';

  @override
  String get playbackAutoTrailersSub =>
      'Launch official trailers in YouTube or default external browser';

  @override
  String get contentFilter18PlusTitle => 'Filter 18+ Adult Content';

  @override
  String get contentFilter18PlusSub =>
      'Hide mature, adult, and 18+ NSFW anime titles across Discover, Search, and Catalog (Safe Mode)';

  @override
  String get contentFilter18PlusEnabledToast =>
      '18+ content filter enabled (Safe Mode)';

  @override
  String get contentFilter18PlusDisabledToast =>
      '18+ content filter disabled (All titles visible)';

  @override
  String get contentSafeModeNotice =>
      'AniTrack automatically hides graphic or explicit metadata when Safe Mode is engaged. Toggle off only if you wish to see uncensored series in catalog queries.';

  @override
  String get privacyLearningTitle => 'Personalized Behavior Learning';

  @override
  String get privacyLearningSub =>
      'Learn from searches, dwell time & watchlist habits to improve recommendations';

  @override
  String get privacyLearningEnabledToast => 'Behavior learning enabled';

  @override
  String get privacyLearningPausedToast =>
      'Behavior learning paused — signals will not be recorded';

  @override
  String get privacyTasteInsightsTitle => 'Learned Behavior & Taste Insights';

  @override
  String get privacyTasteInsightsEmpty =>
      'Tap to view your adaptive activity insights & taste archetype';

  @override
  String privacyTasteInsightsSummary(int count, String archetype) {
    return '$count signals · Archetype: $archetype';
  }

  @override
  String privacyTopLearned(String genres) {
    return 'Top learned: $genres';
  }

  @override
  String get privacyClearHistoryTitle => 'Clear Learned Behavior History';

  @override
  String get privacyClearHistorySub =>
      'Wipes stored behavior events & resets learned recommendation weights';

  @override
  String get privacyClearHistoryDialogTitle => 'Clear Behavior History?';

  @override
  String get privacyClearHistoryDialogMsg =>
      'Delete all recorded behavioral events and reset your learned recommendations profile?';

  @override
  String get privacyClearHistoryConfirm => 'Clear History';

  @override
  String get privacyClearHistorySuccess => 'Behavior history cleared';

  @override
  String get accountGuestMode => 'Guest Mode';

  @override
  String get accountGuestSubtitle =>
      'Sign in to sync your anime watchlist, ratings, and preferences across devices.';

  @override
  String get accountResetPassword => 'Reset Password';

  @override
  String get accountResetPasswordSub =>
      'Recover access to an existing AniTrack account';

  @override
  String get accountEmailVerified => 'Email Verified';

  @override
  String get accountEmailUnverified => 'Email Unverified';

  @override
  String get accountEmailVerifiedSub =>
      'Your account email is verified for security alerts and recovery.';

  @override
  String get accountEmailUnverifiedSub =>
      'Verify your email address to enable full account recovery.';

  @override
  String get accountVerifyNow => 'Verify Now';

  @override
  String get accountChangeResetPassword => 'Change or Reset Password';

  @override
  String get accountChangeResetPasswordSub =>
      'Send a password reset code to your registered email';

  @override
  String get accountSignOut => 'Sign Out';

  @override
  String get accountSignOutSub => 'End current session on this device';

  @override
  String get accountSignedOutToast => 'Signed out successfully';

  @override
  String get storageImportTitle => 'Import Anime Watchlist';

  @override
  String get storageImportSub =>
      'Paste exported JSON backup or formatted anime list';

  @override
  String get storagePasteClipboard => 'Paste from Clipboard';

  @override
  String get storageImportItems => 'Import Items';

  @override
  String get storagePasteJsonFirst => 'Please paste JSON data first';

  @override
  String get storageNoValidItems =>
      'No valid anime items found in JSON payload';

  @override
  String storageImportingCount(int count) {
    return 'Importing $count items to your local watchlist...';
  }

  @override
  String storageImportedCount(int count) {
    return 'Successfully imported $count anime entries';
  }

  @override
  String storageInvalidJson(String error) {
    return 'Invalid JSON format: $error';
  }

  @override
  String get storageForceSyncTitle =>
      'Force Sync Catalog, Settings & Watchlist';

  @override
  String get storageSyncGuestSub => 'Saved locally · sign in for cloud sync';

  @override
  String get storageSyncingSub =>
      'Synchronizing preferences and account data...';

  @override
  String get storagePendingSyncSub => 'Local changes waiting for cloud sync';

  @override
  String get storageSyncedSub =>
      'Settings & watchlist synchronized with cloud account';

  @override
  String get storageRefreshedSuccess => 'Refreshed successfully';

  @override
  String get storageClearCacheTitle => 'Clear Offline Image & Detail Cache';

  @override
  String get storageClearCacheSub =>
      'Frees up local disk storage without deleting your saved watchlist';

  @override
  String get storageClearButton => 'Clear';

  @override
  String get storageCacheCleared => 'Offline anime cache cleared successfully';

  @override
  String get storageExportWatchlistTitle => 'Export Watchlist as JSON';

  @override
  String get storageExportWatchlistSub =>
      'Backup your complete anime tracking records to clipboard';

  @override
  String storageExportedCount(int count) {
    return 'Exported $count watchlist items to clipboard';
  }

  @override
  String get storageImportWatchlistTitle => 'Import Watchlist from JSON';

  @override
  String get storageImportWatchlistSub =>
      'Restore or migrate anime list from JSON backup';

  @override
  String get storageExportGdprTitle => 'Export Personal Data Archive (GDPR)';

  @override
  String get storageExportGdprSub =>
      'Download your complete profile, ratings, notes, and watchlist data as JSON';

  @override
  String get storageGdprCopied =>
      'GDPR Personal Data Archive copied to clipboard';

  @override
  String get systemAdminDashboard => 'Admin Dashboard';

  @override
  String get systemAdminDashboardSub =>
      'Manage catalog items, curate shelves, and trigger catalog syncs';

  @override
  String get systemReportIssue => 'Report an Issue or Feedback';

  @override
  String get systemReportIssueSub =>
      'Report bugs, UI/UX glitches, data inaccuracies, or feature ideas';

  @override
  String get systemPrivacyPolicy => 'Privacy Policy';

  @override
  String get systemPrivacyPolicySub =>
      'How AniTrack protects and processes your data';

  @override
  String get systemTerms => 'Terms of Service';

  @override
  String get systemTermsSub => 'Usage terms, fair use, and platform policies';

  @override
  String get systemLicenses => 'Third-Party Open Source Licenses';

  @override
  String get systemLicensesSub =>
      'View licenses for Flutter, packages, and frameworks';

  @override
  String get systemAboutTitle => 'About AniTrack';

  @override
  String get authResetPasswordTitle => 'Reset Password';

  @override
  String get authForgotPasswordHeading => 'Forgot Password';

  @override
  String get authForgotPasswordDesc =>
      'Enter your registered email address and we will send you a 6-digit code to reset your password.';

  @override
  String get authSendResetCode => 'Send Reset Code';

  @override
  String authWaitSeconds(int seconds) {
    return 'Wait ${seconds}s';
  }

  @override
  String get authBackToSignIn => 'Back to Sign In';

  @override
  String get authCreateNewPassword => 'Create New Password';

  @override
  String authCodeSentTo(String email) {
    return 'We sent a verification code to $email.';
  }

  @override
  String get authSixDigitResetCode => '6-Digit Reset Code';

  @override
  String get authNewPassword => 'New Password';

  @override
  String get authConfirmPassword => 'Confirm Password';

  @override
  String get authPasswordsMismatch => 'Passwords do not match';

  @override
  String authResendInSeconds(int seconds) {
    return 'Resend in ${seconds}s';
  }

  @override
  String get authResendCode => 'Resend Code';

  @override
  String get authChangeEmail => 'Change Email';

  @override
  String get authVerifyEmailTitle => 'Verify Email';

  @override
  String get authCheckInbox => 'Check Your Inbox';

  @override
  String authEnterSixDigitEmail(String email) {
    return 'Enter the 6-digit verification code sent to $email.';
  }

  @override
  String get authEnterSixDigitGeneric =>
      'Enter the 6-digit verification code sent to your email.';

  @override
  String get authSixDigitVerificationCode => '6-Digit Verification Code';

  @override
  String get authVerifyLater => 'Verify Later';

  @override
  String get authEmailVerifiedSuccess => 'Email verified successfully';

  @override
  String get authCodeSentToast => 'Verification code sent to your email';

  @override
  String get feedTitle => 'Anime Feed & News';

  @override
  String get feedPublishNews => 'Publish News';

  @override
  String get feedPublish => 'Publish';

  @override
  String get feedRefreshTooltip => 'Refresh Feed';

  @override
  String get feedSearchHint => 'Search headlines, announcements...';

  @override
  String get feedNoPostsTitle => 'No feed posts found';

  @override
  String get feedEmptySaved => 'Bookmark articles or posts to keep them here.';

  @override
  String get feedEmptyDefault =>
      'Check back later or publish official news from the Admin Studio.';

  @override
  String get socialTitle => 'Social Community';

  @override
  String get socialWritePost => 'Write Post';

  @override
  String get socialRefreshTooltip => 'Refresh Social Feed';

  @override
  String get socialSearchHint => 'Search community posts...';

  @override
  String get socialNoDrafts => 'No saved drafts yet';

  @override
  String get socialStartConversation => 'Start the Conversation';

  @override
  String get socialFollowingEmpty =>
      'Follow creators on Social posts to build your personalized stream.';

  @override
  String get socialDefaultEmpty =>
      'Share anime thoughts, hot takes, screenshots, or episode discussions!';

  @override
  String get socialOpenStudio => 'Create Post';

  @override
  String get segmentLatest => 'Latest';

  @override
  String get segmentTrending => 'Trending';

  @override
  String get segmentFollowing => 'Following';

  @override
  String get segmentSaved => 'Saved';

  @override
  String get segmentDrafts => 'Drafts';

  @override
  String get paginationPrevious => 'Previous';

  @override
  String get paginationNext => 'Next';

  @override
  String paginationPageOf(int page, int total) {
    return 'Page $page of $total';
  }

  @override
  String get detailTitle => 'Anime Details';

  @override
  String get detailBackToDiscover => 'Back to Discover';

  @override
  String get detailRefreshTooltip => 'Refresh Details';

  @override
  String get detailReportTooltip => 'Report Inaccurate Data or Issue';

  @override
  String get detailWatchlistStatus => 'Watchlist Status';

  @override
  String get detailAddToWatchlist => 'Add to Watchlist';

  @override
  String get detailWatchTrailer => 'Watch Trailer';

  @override
  String get detailUpdateProgressTitle => 'Update Episode Progress';

  @override
  String get detailSaveProgress => 'Save Progress';

  @override
  String get detailSynopsis => 'Synopsis';

  @override
  String get detailReadMore => 'Read More';

  @override
  String get detailShowLess => 'Show Less';

  @override
  String get detailPopularTags => 'Popular Tags';

  @override
  String get detailScreenshots => 'Screenshots & Stills';

  @override
  String get detailCharactersCast => 'Characters & Voice Cast';

  @override
  String detailFullCast(int count) {
    return 'Full Cast ($count)';
  }

  @override
  String get detailStudio => 'Studio';

  @override
  String get detailPremiered => 'Premiered';

  @override
  String get detailEpisodes => 'Episodes';

  @override
  String get detailDuration => 'Duration';

  @override
  String get detailSource => 'Source';

  @override
  String get detailAiredPeriod => 'Aired Period';

  @override
  String get privacyDeleteAccountTitle => 'Delete Account & Personal Data';

  @override
  String get privacyDeleteAccountSub =>
      'Permanently erase account, watchlists, ratings, and cloud records (GDPR)';

  @override
  String get privacyDeleteConfirmTitle => 'Permanently Delete Account?';

  @override
  String get privacyDeleteConfirmMsg =>
      'This action is irreversible. All your profile records, watchlist entries, ratings, notes, and activity history will be permanently wiped.';

  @override
  String get privacyDeleteConfirmBtn => 'Delete Forever';

  @override
  String get privacyDeleteSuccess =>
      'Account and personal data successfully deleted';

  @override
  String get compareMatrixTitle => 'Anime Versus Matrix';

  @override
  String get compareSwapSides => 'Swap Sides';

  @override
  String get compareRefresh => 'Refresh Comparison';

  @override
  String get castNoMatchingCharacters => 'No matching characters found';

  @override
  String get episodeNoteRatingLabel => 'Episode Rating:';

  @override
  String get episodeNoteUnrated => 'Unrated';

  @override
  String get episodeNoteSpoilerLabel => 'Contains major plot spoilers';

  @override
  String get episodeNoteSave => 'Save Episode Note';

  @override
  String get episodeNoteUpdate => 'Update Note';

  @override
  String get reportCategoryLabel => 'Issue Category';

  @override
  String get reportTitleLabel => 'Title';

  @override
  String get reportDetailsLabel => 'Details & Description';

  @override
  String get communityTournamentsTitle => 'Anime Bracket Tournaments';

  @override
  String get communityTierListTitle => 'Tier List Studio';

  @override
  String get communityWatchPartyTitle => 'Synced Watch Party Room';

  @override
  String get communityPostTitle => 'Post';

  @override
  String get communityEditPostTitle => 'Edit Post';

  @override
  String get watchlistEditEntryTitle => 'Edit Watchlist Entry';

  @override
  String get watchlistEpisodeProgress => 'Episode Progress';

  @override
  String get watchlistMyScore => 'My Score';

  @override
  String get watchlistTotalRewatches => 'Total Rewatches';

  @override
  String get watchlistPrivateEntry => 'Private Entry';

  @override
  String get watchlistPrivateEntrySub =>
      'Hide from public profile & activity feeds';

  @override
  String get watchlistRemove => 'Remove';

  @override
  String get watchlistSaving => 'Saving...';

  @override
  String get newEpisodesTitle => 'New Episodes Dropped';

  @override
  String get newEpisodesToday => 'Today';

  @override
  String get newEpisodesLast3Days => 'Last 3 Days';

  @override
  String get newEpisodesThisWeek => 'This Week';

  @override
  String get goblinListHeaderTag => 'GOBLIN LIST';

  @override
  String get goblinListSubtitle => 'Weekly Curated Recommendations';

  @override
  String get goblinViewGrid => 'Grid View';

  @override
  String get goblinViewList => 'List View';

  @override
  String get goblinConspiracyTitle => 'Goblin Conspiracy';

  @override
  String get goblinConspiracyBadge => 'GOBLIN CLUES DETECTIVE GAME';

  @override
  String get goblinMysteryOffline => 'Mystery Board Offline';

  @override
  String get goblinMysteryOfflineSub =>
      'Could not load Goblin Clues right now.';

  @override
  String goblinMysteryBoardTab(int count) {
    return 'Mystery Board ($count)';
  }

  @override
  String goblinGossipTab(int count) {
    return 'Goblin Gossip ($count)';
  }

  @override
  String get profilePublicProfilesTitle => 'Public Profiles';

  @override
  String get profilePublicProfilesDisabled => 'Public Profiles Disabled';

  @override
  String get profilePublicProfilesDisabledMsg =>
      'Public user profiles have been temporarily turned off by an administrator.';

  @override
  String get profileTabPosts => 'Posts';

  @override
  String get profileTabReplies => 'Replies';

  @override
  String get profileTabMedia => 'Media';

  @override
  String get profileTabLikes => 'Likes';

  @override
  String get profileTabAnimeLists => 'Anime & Lists';

  @override
  String get voiceActorProfileTitle => 'Voice Actor Profile';

  @override
  String get voiceActorNoRolesTitle => 'No Recorded Roles';

  @override
  String get voiceActorNoRolesMsg =>
      'No voiced roles currently cataloged for this artist.';

  @override
  String get onboardingPersonalizeTitle => 'Personalize Your Account';

  @override
  String get onboardingPersonalizeSubtitle =>
      'Upload a profile photo, pick your handle, and choose your region to finish setting up AniTrack.';

  @override
  String get onboardingFinishContinue => 'Finish & Continue';

  @override
  String get onboardingSavingSetup => 'Saving Setup...';

  @override
  String get anilistCompletingSignIn => 'Completing AniList Sign-In';

  @override
  String get anilistConnectionIssue => 'AniList Connection Issue';

  @override
  String get anilistReturnToSignIn => 'Return to Sign In';
}
