// ignore: unused_import
import 'package:intl/intl.dart' as intl;
import 'app_localizations.dart';

// ignore_for_file: type=lint

/// The translations for Hindi (`hi`).
class AppLocalizationsHi extends AppLocalizations {
  AppLocalizationsHi([String locale = 'hi']) : super(locale);

  @override
  String get appTitle => 'AniTrack';

  @override
  String get navAppSubtitle => 'एनिमे ट्रैकर';

  @override
  String get navDiscover => 'खोजें';

  @override
  String get navDiscoverTooltip => 'खोजें और ट्रेंडिंग';

  @override
  String get navFeed => 'फ़ीड';

  @override
  String get navFeedTooltip => 'एनिमे समाचार और आधिकारिक फ़ीड';

  @override
  String get navSocial => 'समुदाय';

  @override
  String get navSocialTooltip => 'समुदाय लाउंज और पोस्ट';

  @override
  String get navSearch => 'खोज';

  @override
  String get navSearchTooltip => 'एनिमे ब्रह्मांड में खोजें';

  @override
  String get navMyList => 'मेरी सूची';

  @override
  String get navMyListTooltip => 'मेरी एनिमे वॉचलिस्ट';

  @override
  String get navSettings => 'सेटिंग्स';

  @override
  String get navSettingsTooltip => 'सेटिंग्स';

  @override
  String get collapseSidebar => 'साइडबार छोटा करें';

  @override
  String get expandSidebar => 'साइडबार बड़ा करें';

  @override
  String get switchAppearance => 'रूप बदलें';

  @override
  String get lightTheme => 'लाइट थीम';

  @override
  String get darkTheme => 'डार्क थीम';

  @override
  String get backToTop => 'ऊपर जाएं';

  @override
  String get pressBackAgainToExit => 'बाहर निकलने के लिए फिर से बैक दबाएं';

  @override
  String get backgroundActivity => 'बैकग्राउंड गतिविधि...';

  @override
  String get back => 'पीछे';

  @override
  String get cancel => 'रद्द करें';

  @override
  String get confirm => 'पुष्टि करें';

  @override
  String get save => 'सहेजें';

  @override
  String get close => 'बंद करें';

  @override
  String get done => 'पूर्ण';

  @override
  String get retry => 'पुनः प्रयास करें';

  @override
  String get returnHome => 'होम पर लौटें';

  @override
  String get search => 'खोजें';

  @override
  String get loading => 'लोड हो रहा है...';

  @override
  String get errorDisplayRenderingException => 'डिस्प्ले रेंडरिंग त्रुटि';

  @override
  String get settingsTitle => 'सेटिंग्स';

  @override
  String get settingsAndPreferences => 'सेटिंग्स और प्राथमिकताएं';

  @override
  String get settingsCatAccount => 'खाता और सुरक्षा';

  @override
  String get settingsCatAppearance => 'रूप और थीम';

  @override
  String get settingsCatPlayback => 'स्ट्रीमिंग और प्लेबैक';

  @override
  String get settingsCatContent => 'सामग्री और सुरक्षा';

  @override
  String get settingsCatPrivacy => 'देखने के आंकड़े और गोपनीयता';

  @override
  String get settingsCatStorage => 'डेटा, स्टोरेज और बैकअप';

  @override
  String get settingsCatActivity => 'बैकग्राउंड गतिविधि';

  @override
  String get settingsCatSystem => 'सिस्टम और जानकारी';

  @override
  String get settingsSummaryGuest =>
      'अतिथि मोड · सिंक करने के लिए साइन इन करें';

  @override
  String get settingsSummaryVerified => 'सत्यापित';

  @override
  String get settingsSummaryUnverified => 'असत्यापित';

  @override
  String settingsSummaryAccount(String email, String verificationStatus) {
    return '$email · $verificationStatus';
  }

  @override
  String get settingsSummaryModeDark => 'डार्क';

  @override
  String get settingsSummaryModeLight => 'लाइट';

  @override
  String get settingsSummaryModeSystem => 'सिस्टम';

  @override
  String settingsSummaryAppearance(
    String presetName,
    String modeLabel,
    String fontName,
  ) {
    return '$presetName · $modeLabel मोड · $fontName';
  }

  @override
  String get settingsSummaryAuto => 'ऑटो';

  @override
  String get settingsSummaryAutoTrailersOn => 'ऑटो-ट्रेलर चालू';

  @override
  String get settingsSummaryAutoTrailersOff => 'ऑटो-ट्रेलर बंद';

  @override
  String settingsSummaryPlayback(String provider, String trailerStatus) {
    return '$provider · $trailerStatus';
  }

  @override
  String get settingsSummarySafeFiltered => 'सुरक्षित मोड (18+ फ़िल्टर चालू)';

  @override
  String get settingsSummarySafeUnfiltered => 'सुरक्षित मोड (बिना फ़िल्टर)';

  @override
  String get settingsSummaryPrivacyOn =>
      'व्यक्तिगत पसंद सीखना चालू · टेस्ट विश्लेषण';

  @override
  String get settingsSummaryPrivacyOff => 'सीखना रुका हुआ · निजी मोड';

  @override
  String get settingsSummaryStorage => 'क्लाउड सिंक · कैश और JSON बैकअप';

  @override
  String settingsSummaryActivityRunning(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count बैकग्राउंड कार्य चल रहे हैं',
      one: '1 बैकग्राउंड कार्य चल रहा है',
    );
    return '$_temp0';
  }

  @override
  String get settingsSummaryActivityIdle => 'सभी सेवाएं अप-टू-डेट हैं';

  @override
  String settingsSummarySystem(String version) {
    return 'v$version · लाइसेंस और कानूनी जानकारी';
  }

  @override
  String get appearanceThemeMode => 'थीम मोड';

  @override
  String get appearanceThemeModeDarkDesc => 'डार्क मोड (आधुनिक एनिमे स्लेट)';

  @override
  String get appearanceThemeModeLightDesc => 'लाइट मोड (साफ़ और उजला)';

  @override
  String get appearanceThemeModeSystemDesc => 'सिस्टम सेटिंग्स का पालन करें';

  @override
  String get appearanceChooseThemeMode => 'थीम मोड चुनें';

  @override
  String get appearanceDarkMode => 'डार्क मोड';

  @override
  String get appearanceDarkModeSub => 'गहरा स्लेट एनिमे लुक';

  @override
  String get appearanceLightMode => 'लाइट मोड';

  @override
  String get appearanceLightModeSub => 'उजली और साफ़ शैली';

  @override
  String get appearanceSystemDefault => 'सिस्टम डिफ़ॉल्ट';

  @override
  String get appearanceSystemDefaultSub => 'OS की उपस्थिति का पालन करता है';

  @override
  String get appearanceAccentPreset => 'एक्सेंट रंग';

  @override
  String get appearanceOledTitle => 'OLED प्योर ब्लैक मोड';

  @override
  String get appearanceOledSub =>
      'OLED स्क्रीन और असीम कॉन्ट्रास्ट के लिए पूर्ण काला (#000000)';

  @override
  String get appearanceGlassmorphismTitle => 'फ़्रॉस्टेड ग्लासमॉर्फ़िज़्म';

  @override
  String get appearanceGlassmorphismSub =>
      'सॉफ्ट शैडो, हल्के ग्रेडिएंट और ब्लर के साथ बॉर्डर-रहित पारदर्शी कार्ड';

  @override
  String get appearanceTypographyTitle => 'टाइपोग्राफी और फ़ॉन्ट';

  @override
  String get appearanceTypographyDialogTitle => 'फ़ॉन्ट चुनें';

  @override
  String get appearanceTypographyDialogSub =>
      'शीर्षक, टेक्स्ट और लेबल के लिए फ़ॉन्ट परिवार चुनें';

  @override
  String get appearanceFontSizeTitle => 'टेक्स्ट और फ़ॉन्ट आकार';

  @override
  String get appearanceFontSizeSub =>
      'कार्ड, मेनू और विवरण में टेक्स्ट का आकार समायोजित करें';

  @override
  String get appearanceFontSizeReset => 'रीसेट';

  @override
  String get appearanceAppLanguageTitle => 'ऐप की भाषा';

  @override
  String get appearanceAppLanguageDialogTitle => 'ऐप की भाषा चुनें';

  @override
  String get appearanceAppLanguageDialogSub =>
      'मेनू, लेबल और नेविगेशन की भाषा सेट करता है';

  @override
  String get appearanceAppLanguageSystem => 'सिस्टम डिफ़ॉल्ट';

  @override
  String appearanceAppLanguageSystemSub(String resolvedName) {
    return 'डिवाइस भाषा का पालन करें ($resolvedName)';
  }

  @override
  String appearanceLanguageApplied(String languageName) {
    return 'ऐप की भाषा $languageName में बदल दी गई';
  }

  @override
  String get appearanceTitleLanguageTitle => 'पसंदीदा शीर्षक भाषा';

  @override
  String get appearanceTitleLanguageDialogTitle => 'शीर्षक प्रदर्शन भाषा';

  @override
  String get appearanceTitleLanguageRomaji => 'रोमाजी';

  @override
  String get appearanceTitleLanguageRomajiDesc =>
      'रोमाजी (जैसे Sousou no Frieren)';

  @override
  String get appearanceTitleLanguageEnglish => 'अंग्रेज़ी';

  @override
  String get appearanceTitleLanguageEnglishDesc =>
      'अंग्रेज़ी (जैसे Frieren: Beyond Journey\'s End)';

  @override
  String get appearanceTitleLanguageNative => 'मूल जापानी';

  @override
  String get appearanceTitleLanguageNativeDesc => 'मूल जापानी (जैसे 葬送のフリーレン)';

  @override
  String get appearanceLivePreviewTitle => 'लाइव थीम और फ़ॉन्ट पूर्वावलोकन';

  @override
  String appearanceLivePreviewSampleMeta(String genres, String episodes) {
    return '$genres · $episodes';
  }

  @override
  String episodeCount(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count एपिसोड',
      one: '1 एपिसोड',
    );
    return '$_temp0';
  }

  @override
  String get statusReleasing => 'प्रसारित हो रहा है';

  @override
  String get statusFinished => 'पूर्ण';

  @override
  String get statusNotYetReleased => 'आगामी';

  @override
  String get statusCancelled => 'रद्द';

  @override
  String get statusHiatus => 'विराम पर';

  @override
  String get formatTv => 'TV';

  @override
  String get formatTvShort => 'TV शॉर्ट';

  @override
  String get formatMovie => 'फ़िल्म';

  @override
  String get formatSpecial => 'विशेष';

  @override
  String get formatOva => 'OVA';

  @override
  String get formatOna => 'ONA';

  @override
  String get formatMusic => 'संगीत';

  @override
  String get seasonSpring => 'वसंत';

  @override
  String get seasonSummer => 'ग्रीष्म';

  @override
  String get seasonFall => 'शरद';

  @override
  String get seasonWinter => 'शीत';

  @override
  String get watchlistWatching => 'देख रहे हैं';

  @override
  String get watchlistCompleted => 'पूर्ण';

  @override
  String get watchlistPlanToWatch => 'देखने की योजना';

  @override
  String get watchlistPaused => 'रुका हुआ';

  @override
  String get watchlistDropped => 'छोड़ा हुआ';

  @override
  String get genreAction => 'एक्शन';

  @override
  String get genreAdventure => 'रोमांच';

  @override
  String get genreComedy => 'कॉमेडी';

  @override
  String get genreDrama => 'ड्रामा';

  @override
  String get genreEcchi => 'एच्ची';

  @override
  String get genreFantasy => 'फ़ैंटेसी';

  @override
  String get genreHorror => 'हॉरर';

  @override
  String get genreMahouShoujo => 'जादुई लड़की';

  @override
  String get genreMecha => 'मेका';

  @override
  String get genreMusic => 'संगीत';

  @override
  String get genreMystery => 'रहस्य';

  @override
  String get genrePsychological => 'मनोवैज्ञानिक';

  @override
  String get genreRomance => 'रोमांस';

  @override
  String get genreSciFi => 'साइ-फ़ाई';

  @override
  String get genreSliceOfLife => 'स्लाइस ऑफ़ लाइफ़';

  @override
  String get genreSports => 'खेल';

  @override
  String get genreSupernatural => 'अलौकिक';

  @override
  String get genreThriller => 'थ्रिलर';

  @override
  String epsShort(int count) {
    return '$count एपिसोड';
  }

  @override
  String get quickPeek => 'त्वरित झलक';

  @override
  String get releaseTagInProduction => 'निर्माण में';

  @override
  String get releaseTagJustAnnounced => 'अभी घोषित';

  @override
  String get tryAgain => 'पुनः प्रयास करें';

  @override
  String get reportIssue => 'समस्या रिपोर्ट करें';

  @override
  String hoursShort(String hours) {
    return '$hours घंटे';
  }

  @override
  String get discoverLoadingCatalog => 'एनिमे कैटलॉग लोड हो रहा है...';

  @override
  String get discoverSearchTooltip => 'एनिमे खोजें';

  @override
  String get discoverWeeklySchedule => 'साप्ताहिक प्रसारण समय-सारणी';

  @override
  String get discoverWeeklyScheduleSub =>
      'सिमलकास्ट, रिलीज़ काउंटडाउन और आज के आने वाले एपिसोड ट्रैक करें';

  @override
  String get discoverOpenCalendar => 'कैलेंडर खोलें';

  @override
  String get discoverUpcomingAnime => 'आगामी एनिमे';

  @override
  String get discoverTournaments => 'टूर्नामेंट';

  @override
  String get discoverTierListStudio => 'टियर लिस्ट स्टूडियो';

  @override
  String get discoverVersusCompare => 'तुलना करें';

  @override
  String get discoverVibeSearch => 'वाइब खोज';

  @override
  String get discoverWatchParty => 'वॉच पार्टी';

  @override
  String get discoverSeeAll => 'सभी देखें';

  @override
  String get discoverNoAnimeFound => 'कोई एनिमे नहीं मिला';

  @override
  String get discoverPicksTonight => 'आज रात के लिए खास चुनाव';

  @override
  String get discoverPickedForYou => 'आपके लिए चुने गए · आपकी पसंद';

  @override
  String discoverSignalsCount(int count) {
    return '$count संकेत';
  }

  @override
  String get discoverTrendingNow => 'अभी ट्रेंडिंग';

  @override
  String get discoverTrendingAnime => 'ट्रेंडिंग एनिमे';

  @override
  String get discoverFall2024Popular => 'शरद 2024 लोकप्रिय';

  @override
  String get discoverFall2024Anime => 'शरद 2024 एनिमे';

  @override
  String get discoverTopActionAdventure => 'शीर्ष एक्शन और रोमांच';

  @override
  String get discoverActionAdventure => 'एक्शन और रोमांच';

  @override
  String get discoverRomanceDramaHits => 'रोमांस और ड्रामा हिट्स';

  @override
  String get discoverRomanceDrama => 'रोमांस और ड्रामा';

  @override
  String get discoverAllTimeMasterpieces => 'सर्वकालिक सर्वश्रेष्ठ';

  @override
  String get discoverSliceOfLifeRelaxing => 'स्लाइस ऑफ़ लाइफ़ और सुकून';

  @override
  String get discoverSliceOfLifeAnime => 'स्लाइस ऑफ़ लाइफ़ एनिमे';

  @override
  String get discoverPsychologicalMindGames => 'मनोवैज्ञानिक और माइंड गेम्स';

  @override
  String get discoverPsychologicalAnime => 'मनोवैज्ञानिक एनिमे';

  @override
  String get discoverSciFiCyberpunk => 'साइ-फ़ाई और साइबरपंक';

  @override
  String get discoverSciFiAnime => 'साइ-फ़ाई एनिमे';

  @override
  String get watchlistTitle => 'मेरी वॉचलिस्ट';

  @override
  String get watchlistCloseSearch => 'खोज बंद करें';

  @override
  String get watchlistFilterTooltip => 'वॉचलिस्ट में फ़िल्टर करें';

  @override
  String get watchlistSignIn => 'साइन इन करें';

  @override
  String get watchlistRefresh => 'रीफ़्रेश करें';

  @override
  String get watchlistStatTotal => 'कुल';

  @override
  String get watchlistStatEpisodes => 'एपिसोड';

  @override
  String get watchlistStatHours => 'घंटे';

  @override
  String get watchlistStatRating => 'रेटिंग';

  @override
  String get watchlistFilterHint => 'वर्तमान सूची को शीर्षक से फ़िल्टर करें...';

  @override
  String watchlistEmptyTitle(String statusLabel) {
    return '$statusLabel में कोई एनिमे नहीं है';
  }

  @override
  String get watchlistEmptyGuest =>
      'अपने सभी उपकरणों पर अपनी व्यक्तिगत वॉचलिस्ट सिंक और प्रबंधित करने के लिए साइन इन करें।';

  @override
  String get watchlistEmptyAuth =>
      'डिस्कवर, खोज या नीचे दी गई ट्रेंडिंग सूची से इस सूची में एनिमे जोड़ें।';

  @override
  String get watchlistSignInNow => 'अभी साइन इन करें';

  @override
  String get watchlistInspirationHeader => 'सुझाव चाहिए? ट्रेंडिंग एनिमे';

  @override
  String get watchlistExploreMore => 'और देखें';

  @override
  String get watchlistWatchAction => 'देखें';

  @override
  String get watchlistAddAction => 'जोड़ें';

  @override
  String watchlistAddedToast(String title, String statusLabel) {
    return '\"$title\" को $statusLabel में जोड़ा गया';
  }

  @override
  String watchlistAddFailedToast(String title, String statusLabel) {
    return '\"$title\" को $statusLabel में नहीं जोड़ा जा सका';
  }

  @override
  String get watchlistSignInToSaveToast =>
      'क्लाउड वॉचलिस्ट में एनिमे सहेजने के लिए साइन इन करें';

  @override
  String get searchInputHint => 'शीर्षक, टैग, शैली से एनिमे खोजें...';

  @override
  String get searchClearTooltip => 'खोज साफ़ करें';

  @override
  String get searchFilteredLabel => 'फ़िल्टर लागू';

  @override
  String get searchFiltersLabel => 'फ़िल्टर';

  @override
  String get searchFilterModalTitle => 'एनिमे फ़िल्टर और क्रमबद्ध करें';

  @override
  String get searchResetAll => 'सभी रीसेट करें';

  @override
  String get searchSortOrder => 'क्रम';

  @override
  String get searchSortPopularity => 'लोकप्रियता';

  @override
  String get searchSortScore => 'उच्चतम स्कोर';

  @override
  String get searchSortTrending => 'ट्रेंडिंग';

  @override
  String get searchSortYear => 'रिलीज़ वर्ष';

  @override
  String get searchSortTitle => 'शीर्षक (A-Z)';

  @override
  String get searchGenresLabel => 'शैलियां';

  @override
  String searchSelectedCount(int count) {
    return '$count चयनित';
  }

  @override
  String get searchTropesTagsLabel => 'ट्रोप्स और टैग्स';

  @override
  String get searchFormatLabel => 'प्रारूप';

  @override
  String get searchStatusLabel => 'स्थिति';

  @override
  String get searchSeasonLabel => 'सीज़न';

  @override
  String get searchMinScoreLabel => 'न्यूनतम स्कोर';

  @override
  String get searchScoreAny => 'कोई भी';

  @override
  String get searchApplyFilters => 'फ़िल्टर लागू करें';

  @override
  String get searchNoMatchesTitle => 'कोई मेल खाने वाला एनिमे नहीं मिला';

  @override
  String searchNoMatchesMessage(String query) {
    return '\"$query\" के लिए कोई परिणाम नहीं मिला। फ़िल्टर या शब्द बदलकर देखें।';
  }

  @override
  String searchFoundResults(int total, String query) {
    return '\"$query\" के लिए $total परिणाम मिले';
  }

  @override
  String searchShowingFiltered(int total) {
    return '$total फ़िल्टर किए गए एनिमे दिखाए जा रहे हैं';
  }

  @override
  String get searchClearFilters => 'फ़िल्टर साफ़ करें';

  @override
  String get searchClearAll => 'सभी साफ़ करें';

  @override
  String get searchLoadingMore => 'और एनिमे लोड हो रहे हैं...';

  @override
  String searchAllLoaded(int count) {
    return 'सभी परिणाम लोड हो गए ($count शीर्षक)';
  }

  @override
  String get searchChipAll => 'सभी';

  @override
  String get searchChipTvSeries => 'TV सीरीज़';

  @override
  String get searchChipMovies => 'फ़िल्में';

  @override
  String get searchChipTopAiring => 'शीर्ष प्रसारित';

  @override
  String get searchChipCompleted => 'पूर्ण';

  @override
  String get searchRecentSearches => 'हाल की खोजें';

  @override
  String get searchTrendingSearches => 'ट्रेंडिंग खोजें';

  @override
  String get searchExploreByGenre => 'शैली के अनुसार खोजें';

  @override
  String searchCategoriesCount(int count) {
    return '$count श्रेणियां';
  }

  @override
  String get searchExploreByTropeTag => 'ट्रोप और टैग से खोजें';

  @override
  String get searchPopularRightNow => 'अभी लोकप्रिय';

  @override
  String searchFilterPrefixGenre(String value) {
    return 'शैली: $value';
  }

  @override
  String searchFilterPrefixTag(String value) {
    return 'टैग: $value';
  }

  @override
  String searchFilterPrefixFormat(String value) {
    return 'प्रारूप: $value';
  }

  @override
  String searchFilterPrefixStatus(String value) {
    return 'स्थिति: $value';
  }

  @override
  String searchFilterPrefixSeason(String value) {
    return 'सीज़न: $value';
  }

  @override
  String searchFilterPrefixSort(String value) {
    return 'क्रम: $value';
  }

  @override
  String searchFilterPrefixMin(int percent) {
    return 'न्यूनतम: $percent%';
  }

  @override
  String get authSignIn => 'साइन इन करें';

  @override
  String get authSignedInSuccess => 'सफलतापूर्वक साइन इन हो गया';

  @override
  String authWelcomeBack(String appName) {
    return '$appName में फिर से स्वागत है';
  }

  @override
  String get authLoginSubtitle =>
      'एनिमे ट्रैक करें और अपने सभी उपकरणों पर प्रगति सिंक करें।';

  @override
  String get authEmailAddress => 'ईमेल पता';

  @override
  String get authEmailRequired => 'कृपया अपना ईमेल दर्ज करें';

  @override
  String get authEmailInvalid => 'मान्य ईमेल पता दर्ज करें';

  @override
  String get authPassword => 'पासवर्ड';

  @override
  String get authPasswordHint => 'अपना पासवर्ड दर्ज करें';

  @override
  String get authPasswordRequired => 'कृपया अपना पासवर्ड दर्ज करें';

  @override
  String get authForgotPassword => 'पासवर्ड भूल गए?';

  @override
  String get authNoAccount => 'क्या आपका खाता नहीं है?';

  @override
  String get authCreateAccount => 'खाता बनाएं';

  @override
  String authJoinApp(String appName) {
    return '$appName से जुड़ें';
  }

  @override
  String get authRegisterSubtitle =>
      'अपनी एनिमे यात्रा को ट्रैक, खोज और व्यवस्थित करें।';

  @override
  String get authUsername => 'उपयोगकर्ता नाम';

  @override
  String get authUsernameMinLength =>
      'उपयोगकर्ता नाम कम से कम 3 अक्षरों का होना चाहिए';

  @override
  String get authUsernameInvalidChars => 'बिना स्पेस के 3-50 अक्षर';

  @override
  String get authUsernameTaken =>
      'यह उपयोगकर्ता नाम पहले से लिया जा चुका है। कृपया दूसरा चुनें।';

  @override
  String get authEmailRegistered =>
      'यह ईमेल पहले से पंजीकृत है। कृपया साइन इन करें।';

  @override
  String get authAccountCreated =>
      'खाता बन गया! अपने ईमेल पर भेजा गया सत्यापन कोड दर्ज करें।';

  @override
  String get authPasswordMinHint => 'कम से कम 8 अक्षर';

  @override
  String get authPasswordMinLength =>
      'पासवर्ड कम से कम 8 अक्षरों का होना चाहिए';

  @override
  String get authTermsNotice =>
      'खाता बनाकर, आप AniTrack की सेवा की शर्तों और गोपनीयता नीति से सहमत होते हैं।';

  @override
  String get authHaveAccount => 'पहले से खाता है?';

  @override
  String get scheduleAiringCalendar => 'प्रसारण कैलेंडर';

  @override
  String get scheduleSubtitle => 'सिमलकास्ट समय-सारणी और लाइव एपिसोड काउंटडाउन';

  @override
  String get scheduleRefreshTooltip => 'समय-सारणी रीफ़्रेश करें';

  @override
  String scheduleAiredMinutesAgo(int minutes) {
    return '$minutes मिनट पहले प्रसारित';
  }

  @override
  String scheduleAiredHoursAgo(int hours, int minutes) {
    return '$hoursघं $minutesमि पहले प्रसारित';
  }

  @override
  String get scheduleAired => 'प्रसारित';

  @override
  String scheduleInDaysHours(int days, int hours) {
    return '$daysदि $hoursघं में';
  }

  @override
  String scheduleInHoursMinutes(int hours, int minutes) {
    return '$hoursघं $minutesमि में';
  }

  @override
  String scheduleInMinutes(int minutes) {
    return '$minutesमि में';
  }

  @override
  String get scheduleAiringNow => 'अभी प्रसारित हो रहा है!';

  @override
  String get upcomingTitle => 'आगामी एनिमे';

  @override
  String get upcomingLoading =>
      'आगामी एनिमे और रिलीज़ तिथियां खोजी जा रही हैं...';

  @override
  String get upcomingLoadError =>
      'आगामी एनिमे लोड करने में असमर्थ। कृपया अपना कनेक्शन जांचें।';

  @override
  String upcomingTitlesCount(int count) {
    return '$count शीर्षक';
  }

  @override
  String get upcomingRefreshTooltip => 'आगामी रिलीज़ रीफ़्रेश करें';

  @override
  String get upcomingSubtitle =>
      'निर्धारित रिलीज़ वर्ष, स्टूडियो निर्माण प्रगति और नई घोषित परियोजनाओं को ट्रैक करें।';

  @override
  String get upcomingFilterAll => 'सभी';

  @override
  String get upcomingFilterScheduled => 'निर्धारित';

  @override
  String get upcomingFilterInProduction => 'निर्माण में';

  @override
  String get upcomingFilterJustAnnounced => 'अभी घोषित';

  @override
  String get upcomingFilterMovies => 'फ़िल्में';

  @override
  String get goBack => 'वापस जाएं';

  @override
  String get scheduleToday => 'आज';

  @override
  String get scheduleYesterday => 'कल (बीता हुआ)';

  @override
  String get scheduleTomorrow => 'कल (आगामी)';

  @override
  String get scheduleNoBroadcastsTitle =>
      'इस दिन के लिए कोई प्रसारण निर्धारित नहीं है';

  @override
  String get scheduleNoBroadcastsMsg =>
      'आस-पास के दिन जांचें या सीज़नल प्रीमियर के दौरान वापस आएं।';

  @override
  String epShort(int episode) {
    return 'एप. $episode';
  }

  @override
  String upcomingNoTitlesForFilter(String filter) {
    return '\"$filter\" के लिए कोई शीर्षक नहीं मिला';
  }

  @override
  String get upcomingViewAll => 'सभी आगामी देखें';

  @override
  String get upcomingViewAllShort => 'सभी देखें';

  @override
  String get upcomingBackToHome => 'आगामी होम पर वापस जाएं';

  @override
  String get quickPeekCloseTooltip => 'त्वरित झलक बंद करें';

  @override
  String get quickPeekScore => 'स्कोर';

  @override
  String get quickPeekRating => 'रेटिंग';

  @override
  String get quickPeekMatch => 'मिलान';

  @override
  String get quickPeekTrailer => 'ट्रेलर';

  @override
  String get quickPeekFullDetails => 'पूरा विवरण';

  @override
  String get quickPeekStartWatching => 'देखना शुरू करें';

  @override
  String get quickPeekDecrementEp => 'एपिसोड घटाएं';

  @override
  String get quickPeekIncrementEp => 'एपिसोड बढ़ाएं';

  @override
  String quickPeekEpisodeRecorded(int episode) {
    return 'एपिसोड $episode दर्ज किया गया';
  }

  @override
  String get quickPeekSignInPrompt =>
      'अपनी वॉचलिस्ट में एनिमे जोड़ने के लिए साइन इन करें';

  @override
  String quickPeekAddedTo(String statusLabel) {
    return '$statusLabel में जोड़ा गया';
  }

  @override
  String get quickPeekUpdateFailed => 'वॉचलिस्ट अपडेट नहीं हो सकी';

  @override
  String get playbackPreferredProvider => 'पसंदीदा स्ट्रीमिंग सेवा';

  @override
  String playbackDefaultOn(String site) {
    return '$site पर डिफ़ॉल्ट प्लेबैक';
  }

  @override
  String get playbackAutoTrailersTitle => 'बाहरी प्लेयर में ट्रेलर स्वतः खोलें';

  @override
  String get playbackAutoTrailersSub =>
      'आधिकारिक ट्रेलर YouTube या डिफ़ॉल्ट ब्राउज़र में खोलें';

  @override
  String get contentFilter18PlusTitle => '18+ वयस्क सामग्री फ़िल्टर करें';

  @override
  String get contentFilter18PlusSub =>
      'खोज, कैटलॉग और डिस्कवर में 18+ वयस्क एनिमे छिपाएं (सुरक्षित मोड)';

  @override
  String get contentFilter18PlusEnabledToast =>
      '18+ सामग्री फ़िल्टर चालू (सुरक्षित मोड)';

  @override
  String get contentFilter18PlusDisabledToast =>
      '18+ सामग्री फ़िल्टर बंद (सभी शीर्षक दिखेंगे)';

  @override
  String get contentSafeModeNotice =>
      'सुरक्षित मोड चालू होने पर AniTrack स्पष्ट सामग्री को स्वतः छिपाता है। बिना फ़िल्टर के परिणाम देखने के लिए ही इसे बंद करें।';

  @override
  String get privacyLearningTitle => 'व्यक्तिगत व्यवहार सीखना';

  @override
  String get privacyLearningSub =>
      'सुझाव बेहतर बनाने के लिए आपकी खोज और देखने की आदतों से सीखता है';

  @override
  String get privacyLearningEnabledToast => 'व्यवहार सीखना चालू किया गया';

  @override
  String get privacyLearningPausedToast =>
      'व्यवहार सीखना रुका हुआ है — संकेत सहेजे नहीं जाएंगे';

  @override
  String get privacyTasteInsightsTitle => 'सीखा गया व्यवहार और पसंद विश्लेषण';

  @override
  String get privacyTasteInsightsEmpty =>
      'अपनी गतिविधि विश्लेषण और पसंद प्रकार देखने के लिए टैप करें';

  @override
  String privacyTasteInsightsSummary(int count, String archetype) {
    return '$count संकेत · प्रकार: $archetype';
  }

  @override
  String privacyTopLearned(String genres) {
    return 'शीर्ष पसंद: $genres';
  }

  @override
  String get privacyClearHistoryTitle => 'सीखा गया व्यवहार इतिहास साफ़ करें';

  @override
  String get privacyClearHistorySub =>
      'सहेजे गए व्यवहार ईवेंट मिटाता है और सुझाव रीसेट करता है';

  @override
  String get privacyClearHistoryDialogTitle => 'व्यवहार इतिहास साफ़ करें?';

  @override
  String get privacyClearHistoryDialogMsg =>
      'सभी रिकॉर्ड किए गए ईवेंट हटाएं और अपनी सुझाव प्रोफ़ाइल रीसेट करें?';

  @override
  String get privacyClearHistoryConfirm => 'इतिहास साफ़ करें';

  @override
  String get privacyClearHistorySuccess => 'व्यवहार इतिहास साफ़ किया गया';

  @override
  String get accountGuestMode => 'अतिथि मोड';

  @override
  String get accountGuestSubtitle =>
      'सभी उपकरणों पर अपनी वॉचलिस्ट, रेटिंग और प्राथमिकताएं सिंक करने के लिए साइन इन करें।';

  @override
  String get accountResetPassword => 'पासवर्ड रीसेट करें';

  @override
  String get accountResetPasswordSub =>
      'मौजूदा AniTrack खाते का एक्सेस पुनः प्राप्त करें';

  @override
  String get accountEmailVerified => 'ईमेल सत्यापित';

  @override
  String get accountEmailUnverified => 'ईमेल असत्यापित';

  @override
  String get accountEmailVerifiedSub =>
      'सुरक्षा अलर्ट और रिकवरी के लिए आपका ईमेल सत्यापित है।';

  @override
  String get accountEmailUnverifiedSub =>
      'पूर्ण खाता रिकवरी सक्षम करने के लिए अपना ईमेल सत्यापित करें।';

  @override
  String get accountVerifyNow => 'अभी सत्यापित करें';

  @override
  String get accountChangeResetPassword => 'पासवर्ड बदलें या रीसेट करें';

  @override
  String get accountChangeResetPasswordSub =>
      'अपने पंजीकृत ईमेल पर पासवर्ड रीसेट कोड भेजें';

  @override
  String get accountSignOut => 'साइन आउट करें';

  @override
  String get accountSignOutSub => 'इस डिवाइस पर वर्तमान सत्र समाप्त करें';

  @override
  String get accountSignedOutToast => 'सफलतापूर्वक साइन आउट हो गया';

  @override
  String get storageImportTitle => 'एनिमे वॉचलिस्ट आयात करें';

  @override
  String get storageImportSub =>
      'निर्यात किया गया JSON बैकअप या प्रारूपित सूची पेस्ट करें';

  @override
  String get storagePasteClipboard => 'क्लिपबोर्ड से पेस्ट करें';

  @override
  String get storageImportItems => 'आइटम आयात करें';

  @override
  String get storagePasteJsonFirst => 'कृपया पहले JSON डेटा पेस्ट करें';

  @override
  String get storageNoValidItems => 'JSON में कोई मान्य एनिमे आइटम नहीं मिला';

  @override
  String storageImportingCount(int count) {
    return 'आपकी स्थानीय वॉचलिस्ट में $count आइटम आयात किए जा रहे हैं...';
  }

  @override
  String storageImportedCount(int count) {
    return '$count एनिमे प्रविष्टियां सफलतापूर्वक आयात की गईं';
  }

  @override
  String storageInvalidJson(String error) {
    return 'अमान्य JSON प्रारूप: $error';
  }

  @override
  String get storageForceSyncTitle =>
      'कैटलॉग, सेटिंग्स और वॉचलिस्ट को ज़बरदस्ती सिंक करें';

  @override
  String get storageSyncGuestSub =>
      'स्थानीय रूप से सहेजा गया · क्लाउड सिंक के लिए साइन इन करें';

  @override
  String get storageSyncingSub => 'प्राथमिकताएं और खाता डेटा सिंक हो रहा है...';

  @override
  String get storagePendingSyncSub =>
      'स्थानीय परिवर्तन क्लाउड सिंक की प्रतीक्षा में हैं';

  @override
  String get storageSyncedSub => 'सेटिंग्स और वॉचलिस्ट क्लाउड खाते से सिंक हैं';

  @override
  String get storageRefreshedSuccess => 'सफलतापूर्वक रीफ़्रेश किया गया';

  @override
  String get storageClearCacheTitle => 'ऑफ़लाइन छवि और विवरण कैश साफ़ करें';

  @override
  String get storageClearCacheSub =>
      'आपकी सहेजी गई वॉचलिस्ट हटाए बिना स्थानीय स्टोरेज खाली करता है';

  @override
  String get storageClearButton => 'साफ़ करें';

  @override
  String get storageCacheCleared =>
      'ऑफ़लाइन एनिमे कैश सफलतापूर्वक साफ़ किया गया';

  @override
  String get storageExportWatchlistTitle =>
      'वॉचलिस्ट को JSON के रूप में निर्यात करें';

  @override
  String get storageExportWatchlistSub =>
      'अपने सभी एनिमे रिकॉर्ड क्लिपबोर्ड पर बैकअप करें';

  @override
  String storageExportedCount(int count) {
    return '$count वॉचलिस्ट आइटम क्लिपबोर्ड पर निर्यात किए गए';
  }

  @override
  String get storageImportWatchlistTitle => 'JSON से वॉचलिस्ट आयात करें';

  @override
  String get storageImportWatchlistSub =>
      'JSON बैकअप से एनिमे सूची पुनर्स्थापित या माइग्रेट करें';

  @override
  String get storageExportGdprTitle =>
      'व्यक्तिगत डेटा संग्रह निर्यात करें (GDPR)';

  @override
  String get storageExportGdprSub =>
      'अपनी पूरी प्रोफ़ाइल, रेटिंग, नोट्स और वॉचलिस्ट डेटा JSON के रूप में डाउनलोड करें';

  @override
  String get storageGdprCopied =>
      'GDPR व्यक्तिगत डेटा संग्रह क्लिपबोर्ड पर कॉपी किया गया';

  @override
  String get systemAdminDashboard => 'एडमिन डैशबोर्ड';

  @override
  String get systemAdminDashboardSub =>
      'कैटलॉग आइटम प्रबंधित करें, शेल्फ़ क्यूरेट करें और सिंक चलाएं';

  @override
  String get systemReportIssue => 'समस्या या प्रतिक्रिया रिपोर्ट करें';

  @override
  String get systemReportIssueSub =>
      'बग, UI त्रुटियां, डेटा अशुद्धियां या फ़ीचर सुझाव रिपोर्ट करें';

  @override
  String get systemPrivacyPolicy => 'गोपनीयता नीति';

  @override
  String get systemPrivacyPolicySub =>
      'AniTrack आपके डेटा की सुरक्षा और प्रसंस्करण कैसे करता है';

  @override
  String get systemTerms => 'सेवा की शर्तें';

  @override
  String get systemTermsSub =>
      'उपयोग की शर्तें, उचित उपयोग और प्लेटफ़ॉर्म नीतियां';

  @override
  String get systemLicenses => 'तृतीय-पक्ष ओपन सोर्स लाइसेंस';

  @override
  String get systemLicensesSub =>
      'Flutter, पैकेज और फ़्रेमवर्क के लाइसेंस देखें';

  @override
  String get systemAboutTitle => 'AniTrack के बारे में';

  @override
  String get authResetPasswordTitle => 'पासवर्ड रीसेट करें';

  @override
  String get authForgotPasswordHeading => 'पासवर्ड भूल गए';

  @override
  String get authForgotPasswordDesc =>
      'अपना पंजीकृत ईमेल पता दर्ज करें और हम आपको पासवर्ड रीसेट करने के लिए 6-अंकीय कोड भेजेंगे।';

  @override
  String get authSendResetCode => 'रीसेट कोड भेजें';

  @override
  String authWaitSeconds(int seconds) {
    return '$secondsसे प्रतीक्षा करें';
  }

  @override
  String get authBackToSignIn => 'साइन इन पर वापस जाएं';

  @override
  String get authCreateNewPassword => 'नया पासवर्ड बनाएं';

  @override
  String authCodeSentTo(String email) {
    return 'हमने $email पर एक सत्यापन कोड भेजा है।';
  }

  @override
  String get authSixDigitResetCode => '6-अंकीय रीसेट कोड';

  @override
  String get authNewPassword => 'नया पासवर्ड';

  @override
  String get authConfirmPassword => 'पासवर्ड की पुष्टि करें';

  @override
  String get authPasswordsMismatch => 'पासवर्ड मेल नहीं खाते';

  @override
  String authResendInSeconds(int seconds) {
    return '$secondsसे में पुनः भेजें';
  }

  @override
  String get authResendCode => 'कोड पुनः भेजें';

  @override
  String get authChangeEmail => 'ईमेल बदलें';

  @override
  String get authVerifyEmailTitle => 'ईमेल सत्यापित करें';

  @override
  String get authCheckInbox => 'अपना इनबॉक्स जांचें';

  @override
  String authEnterSixDigitEmail(String email) {
    return '$email पर भेजा गया 6-अंकीय सत्यापन कोड दर्ज करें।';
  }

  @override
  String get authEnterSixDigitGeneric =>
      'अपने ईमेल पर भेजा गया 6-अंकीय सत्यापन कोड दर्ज करें।';

  @override
  String get authSixDigitVerificationCode => '6-अंकीय सत्यापन कोड';

  @override
  String get authVerifyLater => 'बाद में सत्यापित करें';

  @override
  String get authEmailVerifiedSuccess => 'ईमेल सफलतापूर्वक सत्यापित हो गया';

  @override
  String get authCodeSentToast => 'सत्यापन कोड आपके ईमेल पर भेजा गया';

  @override
  String get feedTitle => 'एनिमे फ़ीड और समाचार';

  @override
  String get feedPublishNews => 'समाचार प्रकाशित करें';

  @override
  String get feedPublish => 'प्रकाशित करें';

  @override
  String get feedRefreshTooltip => 'फ़ीड रीफ़्रेश करें';

  @override
  String get feedSearchHint => 'सुर्खियां, घोषणाएं खोजें...';

  @override
  String get feedNoPostsTitle => 'कोई फ़ीड पोस्ट नहीं मिला';

  @override
  String get feedEmptySaved => 'लेख या पोस्ट यहाँ सहेजने के लिए बुकमार्क करें।';

  @override
  String get feedEmptyDefault =>
      'बाद में जांचें या एडमिन स्टूडियो से आधिकारिक समाचार प्रकाशित करें।';

  @override
  String get socialTitle => 'सोशल समुदाय';

  @override
  String get socialWritePost => 'पोस्ट लिखें';

  @override
  String get socialRefreshTooltip => 'सोशल फ़ीड रीफ़्रेश करें';

  @override
  String get socialSearchHint => 'समुदाय पोस्ट खोजें...';

  @override
  String get socialNoDrafts => 'अभी तक कोई ड्राफ़्ट सहेजा नहीं गया';

  @override
  String get socialStartConversation => 'चर्चा शुरू करें';

  @override
  String get socialFollowingEmpty =>
      'अपनी व्यक्तिगत स्ट्रीम बनाने के लिए क्रिएटर्स को फ़ॉलो करें।';

  @override
  String get socialDefaultEmpty =>
      'समीक्षाएं, YouTube ट्रेलर, छवि गैलरी या एपिसोड चर्चा साझा करें!';

  @override
  String get socialOpenStudio => 'रिच पोस्ट स्टूडियो खोलें';

  @override
  String get segmentLatest => 'नवीनतम';

  @override
  String get segmentTrending => 'ट्रेंडिंग';

  @override
  String get segmentFollowing => 'फ़ॉलोइंग';

  @override
  String get segmentSaved => 'सहेजे गए';

  @override
  String get segmentDrafts => 'ड्राफ़्ट';

  @override
  String get paginationPrevious => 'पिछला';

  @override
  String get paginationNext => 'अगला';

  @override
  String paginationPageOf(int page, int total) {
    return 'पृष्ठ $page / $total';
  }

  @override
  String get detailTitle => 'एनिमे विवरण';

  @override
  String get detailBackToDiscover => 'खोजें पर लौटें';

  @override
  String get detailRefreshTooltip => 'विवरण रीफ़्रेश करें';

  @override
  String get detailReportTooltip => 'गलत डेटा या समस्या रिपोर्ट करें';

  @override
  String get detailWatchlistStatus => 'वॉचलिस्ट स्थिति';

  @override
  String get detailAddToWatchlist => 'वॉचलिस्ट में जोड़ें';

  @override
  String get detailWatchTrailer => 'ट्रेलर देखें';

  @override
  String get detailUpdateProgressTitle => 'एपिसोड प्रगति अपडेट करें';

  @override
  String get detailSaveProgress => 'प्रगति सहेजें';

  @override
  String get detailSynopsis => 'सारांश';

  @override
  String get detailReadMore => 'और पढ़ें';

  @override
  String get detailShowLess => 'कम दिखाएं';

  @override
  String get detailPopularTags => 'लोकप्रिय टैग्स';

  @override
  String get detailScreenshots => 'स्क्रीनशॉट और दृश्य';

  @override
  String get detailCharactersCast => 'पात्र और वॉइस कास्ट';

  @override
  String detailFullCast(int count) {
    return 'पूरा कास्ट ($count)';
  }

  @override
  String get detailStudio => 'स्टूडियो';

  @override
  String get detailPremiered => 'प्रीमियर';

  @override
  String get detailEpisodes => 'एपिसोड';

  @override
  String get detailDuration => 'अवधि';

  @override
  String get detailSource => 'स्रोत';

  @override
  String get detailAiredPeriod => 'प्रसारण अवधि';

  @override
  String get privacyDeleteAccountTitle => 'खाता और व्यक्तिगत डेटा हटाएं';

  @override
  String get privacyDeleteAccountSub =>
      'खाता, वॉचलिस्ट, रेटिंग और क्लाउड रिकॉर्ड स्थायी रूप से मिटाएं (GDPR)';

  @override
  String get privacyDeleteConfirmTitle => 'खाता स्थायी रूप से हटाएं?';

  @override
  String get privacyDeleteConfirmMsg =>
      'यह कार्रवाई पूर्ववत नहीं की जा सकती। आपकी प्रोफ़ाइल, वॉचलिस्ट, रेटिंग, नोट्स और गतिविधि इतिहास हमेशा के लिए हट जाएगा।';

  @override
  String get privacyDeleteConfirmBtn => 'हमेशा के लिए हटाएं';

  @override
  String get privacyDeleteSuccess =>
      'खाता और व्यक्तिगत डेटा सफलतापूर्वक हटाया गया';

  @override
  String get compareMatrixTitle => 'एनीमे तुलना मैट्रिक्स';

  @override
  String get compareSwapSides => 'पक्ष बदलें';

  @override
  String get compareRefresh => 'तुलना ताज़ा करें';

  @override
  String get castNoMatchingCharacters => 'कोई मिलता-जुलता पात्र नहीं मिला';

  @override
  String get episodeNoteRatingLabel => 'एपिसोड रेटिंग:';

  @override
  String get episodeNoteUnrated => 'रेट नहीं किया गया';

  @override
  String get episodeNoteSpoilerLabel => 'कहानी के मुख्य स्पॉइलर शामिल हैं';

  @override
  String get episodeNoteSave => 'एपिसोड नोट सहेजें';

  @override
  String get episodeNoteUpdate => 'नोट अपडेट करें';

  @override
  String get reportCategoryLabel => 'समस्या की श्रेणी';

  @override
  String get reportTitleLabel => 'शीर्षक';

  @override
  String get reportDetailsLabel => 'विवरण';

  @override
  String get communityTournamentsTitle => 'एनीमे ब्रैकेट टूर्नामेंट';

  @override
  String get communityTierListTitle => 'टियर लिस्ट स्टूडियो';

  @override
  String get communityWatchPartyTitle => 'सिंक्ड वॉच पार्टी रूम';

  @override
  String get communityPostTitle => 'पोस्ट';

  @override
  String get communityEditPostTitle => 'पोस्ट संपादित करें';

  @override
  String get watchlistEditEntryTitle => 'वॉचलिस्ट प्रविष्टि संपादित करें';

  @override
  String get watchlistEpisodeProgress => 'एपिसोड प्रगति';

  @override
  String get watchlistMyScore => 'मेरा स्कोर';

  @override
  String get watchlistTotalRewatches => 'कुल पुनः देखे गए';

  @override
  String get watchlistPrivateEntry => 'निजी प्रविष्टि';

  @override
  String get watchlistPrivateEntrySub =>
      'सार्वजनिक प्रोफ़ाइल और गतिविधि फ़ीड से छिपाएं';

  @override
  String get watchlistRemove => 'हटाएं';

  @override
  String get watchlistSaving => 'सहेजा जा रहा है...';

  @override
  String get newEpisodesTitle => 'नए एपिसोड जारी';

  @override
  String get newEpisodesToday => 'आज';

  @override
  String get newEpisodesLast3Days => 'पिछले 3 दिन';

  @override
  String get newEpisodesThisWeek => 'इस सप्ताह';

  @override
  String get goblinListHeaderTag => 'गोबलिन सूची';

  @override
  String get goblinListSubtitle => 'साप्ताहिक चयनित अनुशंसाएं';

  @override
  String get goblinViewGrid => 'ग्रिड दृश्य';

  @override
  String get goblinViewList => 'सूची दृश्य';

  @override
  String get goblinConspiracyTitle => 'गोबलिन षड्यंत्र';

  @override
  String get goblinConspiracyBadge => 'गोबलिन सुराग जासूसी खेल';

  @override
  String get goblinMysteryOffline => 'मिस्ट्री बोर्ड ऑफ़लाइन';

  @override
  String get goblinMysteryOfflineSub => 'अभी गोबलिन सुराग लोड नहीं हो सके।';

  @override
  String goblinMysteryBoardTab(int count) {
    return 'मिस्ट्री बोर्ड ($count)';
  }

  @override
  String goblinGossipTab(int count) {
    return 'गोबलिन गपशप ($count)';
  }

  @override
  String get profilePublicProfilesTitle => 'सार्वजनिक प्रोफ़ाइल';

  @override
  String get profilePublicProfilesDisabled => 'सार्वजनिक प्रोफ़ाइल अक्षम हैं';

  @override
  String get profilePublicProfilesDisabledMsg =>
      'एक प्रशासक द्वारा सार्वजनिक उपयोगकर्ता प्रोफ़ाइल अस्थायी रूप से बंद कर दिए गए हैं।';

  @override
  String get profileTabPosts => 'पोस्ट';

  @override
  String get profileTabReplies => 'जवाब';

  @override
  String get profileTabMedia => 'मीडिया';

  @override
  String get profileTabLikes => 'पसंद';

  @override
  String get profileTabAnimeLists => 'एनीमे और सूचियां';

  @override
  String get voiceActorProfileTitle => 'वॉयस एक्टर प्रोफ़ाइल';

  @override
  String get voiceActorNoRolesTitle => 'कोई रिकॉर्ड की गई भूमिका नहीं';

  @override
  String get voiceActorNoRolesMsg =>
      'इस कलाकार के लिए अभी कोई वॉयस भूमिका सूचीबद्ध नहीं है।';

  @override
  String get onboardingPersonalizeTitle => 'अपना खाता निजीकृत करें';

  @override
  String get onboardingPersonalizeSubtitle =>
      'सेटअप पूरा करने के लिए प्रोफ़ाइल फ़ोटो अपलोड करें, अपना यूज़रनेम चुनें और क्षेत्र चुनें।';

  @override
  String get onboardingFinishContinue => 'समाप्त करें और जारी रखें';

  @override
  String get onboardingSavingSetup => 'सेटअप सहेजा जा रहा है...';

  @override
  String get anilistCompletingSignIn => 'AniList साइन-इन पूरा हो रहा है';

  @override
  String get anilistConnectionIssue => 'AniList कनेक्शन समस्या';

  @override
  String get anilistReturnToSignIn => 'साइन-इन पर वापस जाएं';
}
