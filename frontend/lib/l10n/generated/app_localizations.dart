import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:intl/intl.dart' as intl;

import 'app_localizations_en.dart';
import 'app_localizations_es.dart';
import 'app_localizations_fr.dart';
import 'app_localizations_hi.dart';
import 'app_localizations_ja.dart';
import 'app_localizations_pt.dart';

// ignore_for_file: type=lint

/// Callers can lookup localized strings with an instance of AppLocalizations
/// returned by `AppLocalizations.of(context)`.
///
/// Applications need to include `AppLocalizations.delegate()` in their app's
/// `localizationDelegates` list, and the locales they support in the app's
/// `supportedLocales` list. For example:
///
/// ```dart
/// import 'generated/app_localizations.dart';
///
/// return MaterialApp(
///   localizationsDelegates: AppLocalizations.localizationsDelegates,
///   supportedLocales: AppLocalizations.supportedLocales,
///   home: MyApplicationHome(),
/// );
/// ```
///
/// ## Update pubspec.yaml
///
/// Please make sure to update your pubspec.yaml to include the following
/// packages:
///
/// ```yaml
/// dependencies:
///   # Internationalization support.
///   flutter_localizations:
///     sdk: flutter
///   intl: any # Use the pinned version from flutter_localizations
///
///   # Rest of dependencies
/// ```
///
/// ## iOS Applications
///
/// iOS applications define key application metadata, including supported
/// locales, in an Info.plist file that is built into the application bundle.
/// To configure the locales supported by your app, you’ll need to edit this
/// file.
///
/// First, open your project’s ios/Runner.xcworkspace Xcode workspace file.
/// Then, in the Project Navigator, open the Info.plist file under the Runner
/// project’s Runner folder.
///
/// Next, select the Information Property List item, select Add Item from the
/// Editor menu, then select Localizations from the pop-up menu.
///
/// Select and expand the newly-created Localizations item then, for each
/// locale your application supports, add a new item and select the locale
/// you wish to add from the pop-up menu in the Value field. This list should
/// be consistent with the languages listed in the AppLocalizations.supportedLocales
/// property.
abstract class AppLocalizations {
  AppLocalizations(String locale)
    : localeName = intl.Intl.canonicalizedLocale(locale.toString());

  final String localeName;

  static AppLocalizations? of(BuildContext context) {
    return Localizations.of<AppLocalizations>(context, AppLocalizations);
  }

  static const LocalizationsDelegate<AppLocalizations> delegate =
      _AppLocalizationsDelegate();

  /// A list of this localizations delegate along with the default localizations
  /// delegates.
  ///
  /// Returns a list of localizations delegates containing this delegate along with
  /// GlobalMaterialLocalizations.delegate, GlobalCupertinoLocalizations.delegate,
  /// and GlobalWidgetsLocalizations.delegate.
  ///
  /// Additional delegates can be added by appending to this list in
  /// MaterialApp. This list does not have to be used at all if a custom list
  /// of delegates is preferred or required.
  static const List<LocalizationsDelegate<dynamic>> localizationsDelegates =
      <LocalizationsDelegate<dynamic>>[
        delegate,
        GlobalMaterialLocalizations.delegate,
        GlobalCupertinoLocalizations.delegate,
        GlobalWidgetsLocalizations.delegate,
      ];

  /// A list of this localizations delegate's supported locales.
  static const List<Locale> supportedLocales = <Locale>[
    Locale('en'),
    Locale('es'),
    Locale('fr'),
    Locale('hi'),
    Locale('ja'),
    Locale('pt'),
    Locale('pt', 'BR'),
  ];

  /// No description provided for @appTitle.
  ///
  /// In en, this message translates to:
  /// **'AniTrack'**
  String get appTitle;

  /// No description provided for @navAppSubtitle.
  ///
  /// In en, this message translates to:
  /// **'ANIME TRACKER'**
  String get navAppSubtitle;

  /// No description provided for @navDiscover.
  ///
  /// In en, this message translates to:
  /// **'Discover'**
  String get navDiscover;

  /// No description provided for @navDiscoverTooltip.
  ///
  /// In en, this message translates to:
  /// **'Discover & Trending'**
  String get navDiscoverTooltip;

  /// No description provided for @navFeed.
  ///
  /// In en, this message translates to:
  /// **'Feed'**
  String get navFeed;

  /// No description provided for @navFeedTooltip.
  ///
  /// In en, this message translates to:
  /// **'Anime News & Official Feed'**
  String get navFeedTooltip;

  /// No description provided for @navSocial.
  ///
  /// In en, this message translates to:
  /// **'Social'**
  String get navSocial;

  /// No description provided for @navSocialTooltip.
  ///
  /// In en, this message translates to:
  /// **'Community Social Feed'**
  String get navSocialTooltip;

  /// No description provided for @navSearch.
  ///
  /// In en, this message translates to:
  /// **'Search'**
  String get navSearch;

  /// No description provided for @navSearchTooltip.
  ///
  /// In en, this message translates to:
  /// **'Search Anime Universe'**
  String get navSearchTooltip;

  /// No description provided for @navMyList.
  ///
  /// In en, this message translates to:
  /// **'My List'**
  String get navMyList;

  /// No description provided for @navMyListTooltip.
  ///
  /// In en, this message translates to:
  /// **'My Anime Watchlist'**
  String get navMyListTooltip;

  /// No description provided for @navSettings.
  ///
  /// In en, this message translates to:
  /// **'Settings'**
  String get navSettings;

  /// No description provided for @navSettingsTooltip.
  ///
  /// In en, this message translates to:
  /// **'Settings'**
  String get navSettingsTooltip;

  /// No description provided for @collapseSidebar.
  ///
  /// In en, this message translates to:
  /// **'Collapse sidebar'**
  String get collapseSidebar;

  /// No description provided for @expandSidebar.
  ///
  /// In en, this message translates to:
  /// **'Expand sidebar'**
  String get expandSidebar;

  /// No description provided for @switchAppearance.
  ///
  /// In en, this message translates to:
  /// **'Switch appearance'**
  String get switchAppearance;

  /// No description provided for @lightTheme.
  ///
  /// In en, this message translates to:
  /// **'Light Theme'**
  String get lightTheme;

  /// No description provided for @darkTheme.
  ///
  /// In en, this message translates to:
  /// **'Dark Theme'**
  String get darkTheme;

  /// No description provided for @backToTop.
  ///
  /// In en, this message translates to:
  /// **'Back to top'**
  String get backToTop;

  /// No description provided for @pressBackAgainToExit.
  ///
  /// In en, this message translates to:
  /// **'Press back again to exit'**
  String get pressBackAgainToExit;

  /// No description provided for @backgroundActivity.
  ///
  /// In en, this message translates to:
  /// **'Background Activity...'**
  String get backgroundActivity;

  /// No description provided for @back.
  ///
  /// In en, this message translates to:
  /// **'Back'**
  String get back;

  /// No description provided for @cancel.
  ///
  /// In en, this message translates to:
  /// **'Cancel'**
  String get cancel;

  /// No description provided for @confirm.
  ///
  /// In en, this message translates to:
  /// **'Confirm'**
  String get confirm;

  /// No description provided for @save.
  ///
  /// In en, this message translates to:
  /// **'Save'**
  String get save;

  /// No description provided for @close.
  ///
  /// In en, this message translates to:
  /// **'Close'**
  String get close;

  /// No description provided for @done.
  ///
  /// In en, this message translates to:
  /// **'Done'**
  String get done;

  /// No description provided for @retry.
  ///
  /// In en, this message translates to:
  /// **'Retry'**
  String get retry;

  /// No description provided for @returnHome.
  ///
  /// In en, this message translates to:
  /// **'Return Home'**
  String get returnHome;

  /// No description provided for @search.
  ///
  /// In en, this message translates to:
  /// **'Search'**
  String get search;

  /// No description provided for @loading.
  ///
  /// In en, this message translates to:
  /// **'Loading...'**
  String get loading;

  /// No description provided for @errorDisplayRenderingException.
  ///
  /// In en, this message translates to:
  /// **'Display Rendering Exception'**
  String get errorDisplayRenderingException;

  /// No description provided for @settingsTitle.
  ///
  /// In en, this message translates to:
  /// **'Settings'**
  String get settingsTitle;

  /// No description provided for @settingsAndPreferences.
  ///
  /// In en, this message translates to:
  /// **'Settings & Preferences'**
  String get settingsAndPreferences;

  /// No description provided for @settingsCatAccount.
  ///
  /// In en, this message translates to:
  /// **'Account & Security'**
  String get settingsCatAccount;

  /// No description provided for @settingsCatAppearance.
  ///
  /// In en, this message translates to:
  /// **'Personalization'**
  String get settingsCatAppearance;

  /// No description provided for @settingsCatPlayback.
  ///
  /// In en, this message translates to:
  /// **'Streaming & Playback'**
  String get settingsCatPlayback;

  /// No description provided for @settingsCatContent.
  ///
  /// In en, this message translates to:
  /// **'Content & Safety'**
  String get settingsCatContent;

  /// No description provided for @settingsCatPrivacy.
  ///
  /// In en, this message translates to:
  /// **'Viewing Insights & Privacy'**
  String get settingsCatPrivacy;

  /// No description provided for @settingsCatStorage.
  ///
  /// In en, this message translates to:
  /// **'Data, Storage & Backup'**
  String get settingsCatStorage;

  /// No description provided for @settingsCatActivity.
  ///
  /// In en, this message translates to:
  /// **'Background Activity'**
  String get settingsCatActivity;

  /// No description provided for @settingsCatSystem.
  ///
  /// In en, this message translates to:
  /// **'System & Information'**
  String get settingsCatSystem;

  /// No description provided for @settingsSummaryGuest.
  ///
  /// In en, this message translates to:
  /// **'Guest Mode · Sign in to sync'**
  String get settingsSummaryGuest;

  /// No description provided for @settingsSummaryVerified.
  ///
  /// In en, this message translates to:
  /// **'Verified'**
  String get settingsSummaryVerified;

  /// No description provided for @settingsSummaryUnverified.
  ///
  /// In en, this message translates to:
  /// **'Unverified'**
  String get settingsSummaryUnverified;

  /// No description provided for @settingsSummaryAccount.
  ///
  /// In en, this message translates to:
  /// **'{email} · {verificationStatus}'**
  String settingsSummaryAccount(String email, String verificationStatus);

  /// No description provided for @settingsSummaryModeDark.
  ///
  /// In en, this message translates to:
  /// **'Dark'**
  String get settingsSummaryModeDark;

  /// No description provided for @settingsSummaryModeLight.
  ///
  /// In en, this message translates to:
  /// **'Light'**
  String get settingsSummaryModeLight;

  /// No description provided for @settingsSummaryModeSystem.
  ///
  /// In en, this message translates to:
  /// **'System'**
  String get settingsSummaryModeSystem;

  /// No description provided for @settingsSummaryAppearance.
  ///
  /// In en, this message translates to:
  /// **'{presetName} · {modeLabel} Mode · {fontName}'**
  String settingsSummaryAppearance(
    String presetName,
    String modeLabel,
    String fontName,
  );

  /// No description provided for @settingsSummaryAuto.
  ///
  /// In en, this message translates to:
  /// **'Auto'**
  String get settingsSummaryAuto;

  /// No description provided for @settingsSummaryAutoTrailersOn.
  ///
  /// In en, this message translates to:
  /// **'Auto-trailers ON'**
  String get settingsSummaryAutoTrailersOn;

  /// No description provided for @settingsSummaryAutoTrailersOff.
  ///
  /// In en, this message translates to:
  /// **'Auto-trailers OFF'**
  String get settingsSummaryAutoTrailersOff;

  /// No description provided for @settingsSummaryPlayback.
  ///
  /// In en, this message translates to:
  /// **'{provider} · {trailerStatus}'**
  String settingsSummaryPlayback(String provider, String trailerStatus);

  /// No description provided for @settingsSummarySafeFiltered.
  ///
  /// In en, this message translates to:
  /// **'Safe Mode (18+ Filtered)'**
  String get settingsSummarySafeFiltered;

  /// No description provided for @settingsSummarySafeUnfiltered.
  ///
  /// In en, this message translates to:
  /// **'Safe Mode (Unfiltered)'**
  String get settingsSummarySafeUnfiltered;

  /// No description provided for @settingsSummaryPrivacyOn.
  ///
  /// In en, this message translates to:
  /// **'Personalized Learning ON · Taste Insights'**
  String get settingsSummaryPrivacyOn;

  /// No description provided for @settingsSummaryPrivacyOff.
  ///
  /// In en, this message translates to:
  /// **'Learning Paused · Private Mode'**
  String get settingsSummaryPrivacyOff;

  /// No description provided for @settingsSummaryStorage.
  ///
  /// In en, this message translates to:
  /// **'Cloud Sync · Cache & JSON Backup'**
  String get settingsSummaryStorage;

  /// No description provided for @settingsSummaryActivityRunning.
  ///
  /// In en, this message translates to:
  /// **'{count, plural, =1{1 background task running} other{{count} background tasks running}}'**
  String settingsSummaryActivityRunning(int count);

  /// No description provided for @settingsSummaryActivityIdle.
  ///
  /// In en, this message translates to:
  /// **'All services up to date'**
  String get settingsSummaryActivityIdle;

  /// No description provided for @settingsSummarySystem.
  ///
  /// In en, this message translates to:
  /// **'v{version} · Licenses & Legal'**
  String settingsSummarySystem(String version);

  /// No description provided for @appearanceThemeMode.
  ///
  /// In en, this message translates to:
  /// **'Theme Mode'**
  String get appearanceThemeMode;

  /// No description provided for @appearanceThemeModeDarkDesc.
  ///
  /// In en, this message translates to:
  /// **'Dark mode (Aesthetic anime slate)'**
  String get appearanceThemeModeDarkDesc;

  /// No description provided for @appearanceThemeModeLightDesc.
  ///
  /// In en, this message translates to:
  /// **'Light mode (Crisp clean)'**
  String get appearanceThemeModeLightDesc;

  /// No description provided for @appearanceThemeModeSystemDesc.
  ///
  /// In en, this message translates to:
  /// **'Follow system settings'**
  String get appearanceThemeModeSystemDesc;

  /// No description provided for @appearanceChooseThemeMode.
  ///
  /// In en, this message translates to:
  /// **'Choose Theme Mode'**
  String get appearanceChooseThemeMode;

  /// No description provided for @appearanceDarkMode.
  ///
  /// In en, this message translates to:
  /// **'Dark Mode'**
  String get appearanceDarkMode;

  /// No description provided for @appearanceDarkModeSub.
  ///
  /// In en, this message translates to:
  /// **'Deep slate anime aesthetic'**
  String get appearanceDarkModeSub;

  /// No description provided for @appearanceLightMode.
  ///
  /// In en, this message translates to:
  /// **'Light Mode'**
  String get appearanceLightMode;

  /// No description provided for @appearanceLightModeSub.
  ///
  /// In en, this message translates to:
  /// **'Crisp bright styling'**
  String get appearanceLightModeSub;

  /// No description provided for @appearanceSystemDefault.
  ///
  /// In en, this message translates to:
  /// **'System Default'**
  String get appearanceSystemDefault;

  /// No description provided for @appearanceSystemDefaultSub.
  ///
  /// In en, this message translates to:
  /// **'Follows OS appearance'**
  String get appearanceSystemDefaultSub;

  /// No description provided for @appearanceAccentPreset.
  ///
  /// In en, this message translates to:
  /// **'Accent Preset'**
  String get appearanceAccentPreset;

  /// No description provided for @appearanceOledTitle.
  ///
  /// In en, this message translates to:
  /// **'OLED Pure Black Mode'**
  String get appearanceOledTitle;

  /// No description provided for @appearanceOledSub.
  ///
  /// In en, this message translates to:
  /// **'Pitch-black (#000000) for OLED panels & infinite contrast'**
  String get appearanceOledSub;

  /// No description provided for @appearanceGlassmorphismTitle.
  ///
  /// In en, this message translates to:
  /// **'Frosted Glassmorphism'**
  String get appearanceGlassmorphismTitle;

  /// No description provided for @appearanceGlassmorphismSub.
  ///
  /// In en, this message translates to:
  /// **'Borderless translucent cards with soft ambient glow & backdrop blur'**
  String get appearanceGlassmorphismSub;

  /// No description provided for @appearanceTypographyTitle.
  ///
  /// In en, this message translates to:
  /// **'Typography & Font Family'**
  String get appearanceTypographyTitle;

  /// No description provided for @appearanceTypographyDialogTitle.
  ///
  /// In en, this message translates to:
  /// **'Choose Typography'**
  String get appearanceTypographyDialogTitle;

  /// No description provided for @appearanceTypographyDialogSub.
  ///
  /// In en, this message translates to:
  /// **'Select font family for titles, text, and labels'**
  String get appearanceTypographyDialogSub;

  /// No description provided for @appearanceFontSizeTitle.
  ///
  /// In en, this message translates to:
  /// **'Text & Font Size'**
  String get appearanceFontSizeTitle;

  /// No description provided for @appearanceFontSizeSub.
  ///
  /// In en, this message translates to:
  /// **'Adjust text scale across cards, menus, and details'**
  String get appearanceFontSizeSub;

  /// No description provided for @appearanceFontSizeReset.
  ///
  /// In en, this message translates to:
  /// **'Reset'**
  String get appearanceFontSizeReset;

  /// No description provided for @appearanceAppLanguageTitle.
  ///
  /// In en, this message translates to:
  /// **'App Language'**
  String get appearanceAppLanguageTitle;

  /// No description provided for @appearanceAppLanguageDialogTitle.
  ///
  /// In en, this message translates to:
  /// **'Choose App Language'**
  String get appearanceAppLanguageDialogTitle;

  /// No description provided for @appearanceAppLanguageDialogSub.
  ///
  /// In en, this message translates to:
  /// **'Sets the language for menus, labels, and navigation'**
  String get appearanceAppLanguageDialogSub;

  /// No description provided for @appearanceAppLanguageSystem.
  ///
  /// In en, this message translates to:
  /// **'System Default'**
  String get appearanceAppLanguageSystem;

  /// No description provided for @appearanceAppLanguageSystemSub.
  ///
  /// In en, this message translates to:
  /// **'Follow device language ({resolvedName})'**
  String appearanceAppLanguageSystemSub(String resolvedName);

  /// No description provided for @appearanceLanguageApplied.
  ///
  /// In en, this message translates to:
  /// **'App language changed to {languageName}'**
  String appearanceLanguageApplied(String languageName);

  /// No description provided for @appearanceTitleLanguageTitle.
  ///
  /// In en, this message translates to:
  /// **'Preferred Title Language'**
  String get appearanceTitleLanguageTitle;

  /// No description provided for @appearanceTitleLanguageDialogTitle.
  ///
  /// In en, this message translates to:
  /// **'Title Display Language'**
  String get appearanceTitleLanguageDialogTitle;

  /// No description provided for @appearanceTitleLanguageRomaji.
  ///
  /// In en, this message translates to:
  /// **'Romaji'**
  String get appearanceTitleLanguageRomaji;

  /// No description provided for @appearanceTitleLanguageRomajiDesc.
  ///
  /// In en, this message translates to:
  /// **'Romaji (e.g. Sousou no Frieren)'**
  String get appearanceTitleLanguageRomajiDesc;

  /// No description provided for @appearanceTitleLanguageEnglish.
  ///
  /// In en, this message translates to:
  /// **'English'**
  String get appearanceTitleLanguageEnglish;

  /// No description provided for @appearanceTitleLanguageEnglishDesc.
  ///
  /// In en, this message translates to:
  /// **'English (e.g. Frieren: Beyond Journey\'s End)'**
  String get appearanceTitleLanguageEnglishDesc;

  /// No description provided for @appearanceTitleLanguageNative.
  ///
  /// In en, this message translates to:
  /// **'Native Japanese'**
  String get appearanceTitleLanguageNative;

  /// No description provided for @appearanceTitleLanguageNativeDesc.
  ///
  /// In en, this message translates to:
  /// **'Native Japanese (e.g. 葬送のフリーレン)'**
  String get appearanceTitleLanguageNativeDesc;

  /// No description provided for @appearanceLivePreviewTitle.
  ///
  /// In en, this message translates to:
  /// **'Live Theme & Font Preview'**
  String get appearanceLivePreviewTitle;

  /// No description provided for @appearanceLivePreviewSampleMeta.
  ///
  /// In en, this message translates to:
  /// **'{genres} · {episodes}'**
  String appearanceLivePreviewSampleMeta(String genres, String episodes);

  /// No description provided for @episodeCount.
  ///
  /// In en, this message translates to:
  /// **'{count, plural, =1{1 Episode} other{{count} Episodes}}'**
  String episodeCount(int count);

  /// No description provided for @statusReleasing.
  ///
  /// In en, this message translates to:
  /// **'Airing'**
  String get statusReleasing;

  /// No description provided for @statusFinished.
  ///
  /// In en, this message translates to:
  /// **'Finished'**
  String get statusFinished;

  /// No description provided for @statusNotYetReleased.
  ///
  /// In en, this message translates to:
  /// **'Upcoming'**
  String get statusNotYetReleased;

  /// No description provided for @statusCancelled.
  ///
  /// In en, this message translates to:
  /// **'Cancelled'**
  String get statusCancelled;

  /// No description provided for @statusHiatus.
  ///
  /// In en, this message translates to:
  /// **'On Hiatus'**
  String get statusHiatus;

  /// No description provided for @formatTv.
  ///
  /// In en, this message translates to:
  /// **'TV'**
  String get formatTv;

  /// No description provided for @formatTvShort.
  ///
  /// In en, this message translates to:
  /// **'TV Short'**
  String get formatTvShort;

  /// No description provided for @formatMovie.
  ///
  /// In en, this message translates to:
  /// **'Movie'**
  String get formatMovie;

  /// No description provided for @formatSpecial.
  ///
  /// In en, this message translates to:
  /// **'Special'**
  String get formatSpecial;

  /// No description provided for @formatOva.
  ///
  /// In en, this message translates to:
  /// **'OVA'**
  String get formatOva;

  /// No description provided for @formatOna.
  ///
  /// In en, this message translates to:
  /// **'ONA'**
  String get formatOna;

  /// No description provided for @formatMusic.
  ///
  /// In en, this message translates to:
  /// **'Music'**
  String get formatMusic;

  /// No description provided for @seasonSpring.
  ///
  /// In en, this message translates to:
  /// **'Spring'**
  String get seasonSpring;

  /// No description provided for @seasonSummer.
  ///
  /// In en, this message translates to:
  /// **'Summer'**
  String get seasonSummer;

  /// No description provided for @seasonFall.
  ///
  /// In en, this message translates to:
  /// **'Fall'**
  String get seasonFall;

  /// No description provided for @seasonWinter.
  ///
  /// In en, this message translates to:
  /// **'Winter'**
  String get seasonWinter;

  /// No description provided for @watchlistWatching.
  ///
  /// In en, this message translates to:
  /// **'Watching'**
  String get watchlistWatching;

  /// No description provided for @watchlistCompleted.
  ///
  /// In en, this message translates to:
  /// **'Completed'**
  String get watchlistCompleted;

  /// No description provided for @watchlistPlanToWatch.
  ///
  /// In en, this message translates to:
  /// **'Plan to Watch'**
  String get watchlistPlanToWatch;

  /// No description provided for @watchlistPaused.
  ///
  /// In en, this message translates to:
  /// **'Paused'**
  String get watchlistPaused;

  /// No description provided for @watchlistDropped.
  ///
  /// In en, this message translates to:
  /// **'Dropped'**
  String get watchlistDropped;

  /// No description provided for @genreAction.
  ///
  /// In en, this message translates to:
  /// **'Action'**
  String get genreAction;

  /// No description provided for @genreAdventure.
  ///
  /// In en, this message translates to:
  /// **'Adventure'**
  String get genreAdventure;

  /// No description provided for @genreComedy.
  ///
  /// In en, this message translates to:
  /// **'Comedy'**
  String get genreComedy;

  /// No description provided for @genreDrama.
  ///
  /// In en, this message translates to:
  /// **'Drama'**
  String get genreDrama;

  /// No description provided for @genreEcchi.
  ///
  /// In en, this message translates to:
  /// **'Ecchi'**
  String get genreEcchi;

  /// No description provided for @genreFantasy.
  ///
  /// In en, this message translates to:
  /// **'Fantasy'**
  String get genreFantasy;

  /// No description provided for @genreHorror.
  ///
  /// In en, this message translates to:
  /// **'Horror'**
  String get genreHorror;

  /// No description provided for @genreMahouShoujo.
  ///
  /// In en, this message translates to:
  /// **'Mahou Shoujo'**
  String get genreMahouShoujo;

  /// No description provided for @genreMecha.
  ///
  /// In en, this message translates to:
  /// **'Mecha'**
  String get genreMecha;

  /// No description provided for @genreMusic.
  ///
  /// In en, this message translates to:
  /// **'Music'**
  String get genreMusic;

  /// No description provided for @genreMystery.
  ///
  /// In en, this message translates to:
  /// **'Mystery'**
  String get genreMystery;

  /// No description provided for @genrePsychological.
  ///
  /// In en, this message translates to:
  /// **'Psychological'**
  String get genrePsychological;

  /// No description provided for @genreRomance.
  ///
  /// In en, this message translates to:
  /// **'Romance'**
  String get genreRomance;

  /// No description provided for @genreSciFi.
  ///
  /// In en, this message translates to:
  /// **'Sci-Fi'**
  String get genreSciFi;

  /// No description provided for @genreSliceOfLife.
  ///
  /// In en, this message translates to:
  /// **'Slice of Life'**
  String get genreSliceOfLife;

  /// No description provided for @genreSports.
  ///
  /// In en, this message translates to:
  /// **'Sports'**
  String get genreSports;

  /// No description provided for @genreSupernatural.
  ///
  /// In en, this message translates to:
  /// **'Supernatural'**
  String get genreSupernatural;

  /// No description provided for @genreThriller.
  ///
  /// In en, this message translates to:
  /// **'Thriller'**
  String get genreThriller;

  /// No description provided for @epsShort.
  ///
  /// In en, this message translates to:
  /// **'{count} eps'**
  String epsShort(int count);

  /// No description provided for @quickPeek.
  ///
  /// In en, this message translates to:
  /// **'Quick Peek'**
  String get quickPeek;

  /// No description provided for @releaseTagInProduction.
  ///
  /// In en, this message translates to:
  /// **'In Production'**
  String get releaseTagInProduction;

  /// No description provided for @releaseTagJustAnnounced.
  ///
  /// In en, this message translates to:
  /// **'Just Announced'**
  String get releaseTagJustAnnounced;

  /// No description provided for @tryAgain.
  ///
  /// In en, this message translates to:
  /// **'Try Again'**
  String get tryAgain;

  /// No description provided for @reportIssue.
  ///
  /// In en, this message translates to:
  /// **'Report Issue'**
  String get reportIssue;

  /// No description provided for @hoursShort.
  ///
  /// In en, this message translates to:
  /// **'{hours} h'**
  String hoursShort(String hours);

  /// No description provided for @discoverLoadingCatalog.
  ///
  /// In en, this message translates to:
  /// **'Loading anime catalog...'**
  String get discoverLoadingCatalog;

  /// No description provided for @discoverSearchTooltip.
  ///
  /// In en, this message translates to:
  /// **'Search Anime'**
  String get discoverSearchTooltip;

  /// No description provided for @discoverWeeklySchedule.
  ///
  /// In en, this message translates to:
  /// **'Weekly Airing Schedule'**
  String get discoverWeeklySchedule;

  /// No description provided for @discoverWeeklyScheduleSub.
  ///
  /// In en, this message translates to:
  /// **'Track simulcasts, release countdowns, and upcoming episodes today'**
  String get discoverWeeklyScheduleSub;

  /// No description provided for @discoverOpenCalendar.
  ///
  /// In en, this message translates to:
  /// **'Open Calendar'**
  String get discoverOpenCalendar;

  /// No description provided for @discoverUpcomingAnime.
  ///
  /// In en, this message translates to:
  /// **'Upcoming Anime'**
  String get discoverUpcomingAnime;

  /// No description provided for @discoverTournaments.
  ///
  /// In en, this message translates to:
  /// **'Tournaments'**
  String get discoverTournaments;

  /// No description provided for @discoverTierListStudio.
  ///
  /// In en, this message translates to:
  /// **'Tier List Studio'**
  String get discoverTierListStudio;

  /// No description provided for @discoverVersusCompare.
  ///
  /// In en, this message translates to:
  /// **'Versus Compare'**
  String get discoverVersusCompare;

  /// No description provided for @discoverVibeSearch.
  ///
  /// In en, this message translates to:
  /// **'Vibe Search'**
  String get discoverVibeSearch;

  /// No description provided for @discoverWatchParty.
  ///
  /// In en, this message translates to:
  /// **'Watch Party'**
  String get discoverWatchParty;

  /// No description provided for @discoverSeeAll.
  ///
  /// In en, this message translates to:
  /// **'See All'**
  String get discoverSeeAll;

  /// No description provided for @discoverNoAnimeFound.
  ///
  /// In en, this message translates to:
  /// **'No anime found'**
  String get discoverNoAnimeFound;

  /// No description provided for @discoverPicksTonight.
  ///
  /// In en, this message translates to:
  /// **'Standout Picks For Tonight'**
  String get discoverPicksTonight;

  /// No description provided for @discoverPickedForYou.
  ///
  /// In en, this message translates to:
  /// **'Picked For You · Learned Taste'**
  String get discoverPickedForYou;

  /// No description provided for @discoverSignalsCount.
  ///
  /// In en, this message translates to:
  /// **'{count} signals'**
  String discoverSignalsCount(int count);

  /// No description provided for @discoverTrendingNow.
  ///
  /// In en, this message translates to:
  /// **'Trending Now'**
  String get discoverTrendingNow;

  /// No description provided for @discoverTrendingAnime.
  ///
  /// In en, this message translates to:
  /// **'Trending Anime'**
  String get discoverTrendingAnime;

  /// No description provided for @discoverFall2024Popular.
  ///
  /// In en, this message translates to:
  /// **'Fall 2024 Popular'**
  String get discoverFall2024Popular;

  /// No description provided for @discoverFall2024Anime.
  ///
  /// In en, this message translates to:
  /// **'Fall 2024 Anime'**
  String get discoverFall2024Anime;

  /// No description provided for @discoverTopActionAdventure.
  ///
  /// In en, this message translates to:
  /// **'Top Action & Adventure'**
  String get discoverTopActionAdventure;

  /// No description provided for @discoverActionAdventure.
  ///
  /// In en, this message translates to:
  /// **'Action & Adventure'**
  String get discoverActionAdventure;

  /// No description provided for @discoverRomanceDramaHits.
  ///
  /// In en, this message translates to:
  /// **'Romance & Drama Hits'**
  String get discoverRomanceDramaHits;

  /// No description provided for @discoverRomanceDrama.
  ///
  /// In en, this message translates to:
  /// **'Romance & Drama'**
  String get discoverRomanceDrama;

  /// No description provided for @discoverAllTimeMasterpieces.
  ///
  /// In en, this message translates to:
  /// **'All-Time Masterpieces'**
  String get discoverAllTimeMasterpieces;

  /// No description provided for @discoverSliceOfLifeRelaxing.
  ///
  /// In en, this message translates to:
  /// **'Slice of Life & Relaxing'**
  String get discoverSliceOfLifeRelaxing;

  /// No description provided for @discoverSliceOfLifeAnime.
  ///
  /// In en, this message translates to:
  /// **'Slice of Life Anime'**
  String get discoverSliceOfLifeAnime;

  /// No description provided for @discoverPsychologicalMindGames.
  ///
  /// In en, this message translates to:
  /// **'Psychological & Mind Games'**
  String get discoverPsychologicalMindGames;

  /// No description provided for @discoverPsychologicalAnime.
  ///
  /// In en, this message translates to:
  /// **'Psychological Anime'**
  String get discoverPsychologicalAnime;

  /// No description provided for @discoverSciFiCyberpunk.
  ///
  /// In en, this message translates to:
  /// **'Sci-Fi & Cyberpunk'**
  String get discoverSciFiCyberpunk;

  /// No description provided for @discoverSciFiAnime.
  ///
  /// In en, this message translates to:
  /// **'Sci-Fi Anime'**
  String get discoverSciFiAnime;

  /// No description provided for @watchlistTitle.
  ///
  /// In en, this message translates to:
  /// **'My Watchlist'**
  String get watchlistTitle;

  /// No description provided for @watchlistCloseSearch.
  ///
  /// In en, this message translates to:
  /// **'Close search'**
  String get watchlistCloseSearch;

  /// No description provided for @watchlistFilterTooltip.
  ///
  /// In en, this message translates to:
  /// **'Filter in watchlist'**
  String get watchlistFilterTooltip;

  /// No description provided for @watchlistSignIn.
  ///
  /// In en, this message translates to:
  /// **'Sign In'**
  String get watchlistSignIn;

  /// No description provided for @watchlistRefresh.
  ///
  /// In en, this message translates to:
  /// **'Refresh'**
  String get watchlistRefresh;

  /// No description provided for @watchlistStatTotal.
  ///
  /// In en, this message translates to:
  /// **'Total'**
  String get watchlistStatTotal;

  /// No description provided for @watchlistStatEpisodes.
  ///
  /// In en, this message translates to:
  /// **'Episodes'**
  String get watchlistStatEpisodes;

  /// No description provided for @watchlistStatHours.
  ///
  /// In en, this message translates to:
  /// **'Hours'**
  String get watchlistStatHours;

  /// No description provided for @watchlistStatRating.
  ///
  /// In en, this message translates to:
  /// **'Rating'**
  String get watchlistStatRating;

  /// No description provided for @watchlistFilterHint.
  ///
  /// In en, this message translates to:
  /// **'Filter current list by title...'**
  String get watchlistFilterHint;

  /// No description provided for @watchlistEmptyTitle.
  ///
  /// In en, this message translates to:
  /// **'No anime in {statusLabel}'**
  String watchlistEmptyTitle(String statusLabel);

  /// No description provided for @watchlistEmptyGuest.
  ///
  /// In en, this message translates to:
  /// **'Sign in to sync and manage your personal anime watchlist across all your devices.'**
  String get watchlistEmptyGuest;

  /// No description provided for @watchlistEmptyAuth.
  ///
  /// In en, this message translates to:
  /// **'Add titles to this list from Discover, Search, or the trending shelf below.'**
  String get watchlistEmptyAuth;

  /// No description provided for @watchlistSignInNow.
  ///
  /// In en, this message translates to:
  /// **'Sign In Now'**
  String get watchlistSignInNow;

  /// No description provided for @watchlistInspirationHeader.
  ///
  /// In en, this message translates to:
  /// **'Need Inspiration? Trending Anime'**
  String get watchlistInspirationHeader;

  /// No description provided for @watchlistExploreMore.
  ///
  /// In en, this message translates to:
  /// **'Explore More'**
  String get watchlistExploreMore;

  /// No description provided for @watchlistWatchAction.
  ///
  /// In en, this message translates to:
  /// **'Watch'**
  String get watchlistWatchAction;

  /// No description provided for @watchlistAddAction.
  ///
  /// In en, this message translates to:
  /// **'Add'**
  String get watchlistAddAction;

  /// No description provided for @watchlistAddedToast.
  ///
  /// In en, this message translates to:
  /// **'Added \"{title}\" to {statusLabel}'**
  String watchlistAddedToast(String title, String statusLabel);

  /// No description provided for @watchlistAddFailedToast.
  ///
  /// In en, this message translates to:
  /// **'Could not add \"{title}\" to {statusLabel}'**
  String watchlistAddFailedToast(String title, String statusLabel);

  /// No description provided for @watchlistSignInToSaveToast.
  ///
  /// In en, this message translates to:
  /// **'Sign in to save anime to your cloud watchlist'**
  String get watchlistSignInToSaveToast;

  /// No description provided for @searchInputHint.
  ///
  /// In en, this message translates to:
  /// **'Search anime by title, tag, genre...'**
  String get searchInputHint;

  /// No description provided for @searchClearTooltip.
  ///
  /// In en, this message translates to:
  /// **'Clear search'**
  String get searchClearTooltip;

  /// No description provided for @searchFilteredLabel.
  ///
  /// In en, this message translates to:
  /// **'Filtered'**
  String get searchFilteredLabel;

  /// No description provided for @searchFiltersLabel.
  ///
  /// In en, this message translates to:
  /// **'Filters'**
  String get searchFiltersLabel;

  /// No description provided for @searchFilterModalTitle.
  ///
  /// In en, this message translates to:
  /// **'Filter & Sort Anime'**
  String get searchFilterModalTitle;

  /// No description provided for @searchResetAll.
  ///
  /// In en, this message translates to:
  /// **'Reset All'**
  String get searchResetAll;

  /// No description provided for @searchSortOrder.
  ///
  /// In en, this message translates to:
  /// **'Sort Order'**
  String get searchSortOrder;

  /// No description provided for @searchSortPopularity.
  ///
  /// In en, this message translates to:
  /// **'Popularity'**
  String get searchSortPopularity;

  /// No description provided for @searchSortScore.
  ///
  /// In en, this message translates to:
  /// **'Highest Score'**
  String get searchSortScore;

  /// No description provided for @searchSortTrending.
  ///
  /// In en, this message translates to:
  /// **'Trending'**
  String get searchSortTrending;

  /// No description provided for @searchSortYear.
  ///
  /// In en, this message translates to:
  /// **'Release Year'**
  String get searchSortYear;

  /// No description provided for @searchSortTitle.
  ///
  /// In en, this message translates to:
  /// **'Title (A-Z)'**
  String get searchSortTitle;

  /// No description provided for @searchGenresLabel.
  ///
  /// In en, this message translates to:
  /// **'Genres'**
  String get searchGenresLabel;

  /// No description provided for @searchSelectedCount.
  ///
  /// In en, this message translates to:
  /// **'{count} selected'**
  String searchSelectedCount(int count);

  /// No description provided for @searchTropesTagsLabel.
  ///
  /// In en, this message translates to:
  /// **'Tropes & Tags'**
  String get searchTropesTagsLabel;

  /// No description provided for @searchFormatLabel.
  ///
  /// In en, this message translates to:
  /// **'Format'**
  String get searchFormatLabel;

  /// No description provided for @searchStatusLabel.
  ///
  /// In en, this message translates to:
  /// **'Status'**
  String get searchStatusLabel;

  /// No description provided for @searchSeasonLabel.
  ///
  /// In en, this message translates to:
  /// **'Season'**
  String get searchSeasonLabel;

  /// No description provided for @searchMinScoreLabel.
  ///
  /// In en, this message translates to:
  /// **'Minimum Score'**
  String get searchMinScoreLabel;

  /// No description provided for @searchScoreAny.
  ///
  /// In en, this message translates to:
  /// **'Any'**
  String get searchScoreAny;

  /// No description provided for @searchApplyFilters.
  ///
  /// In en, this message translates to:
  /// **'Apply Filters'**
  String get searchApplyFilters;

  /// No description provided for @searchNoMatchesTitle.
  ///
  /// In en, this message translates to:
  /// **'No anime matches found'**
  String get searchNoMatchesTitle;

  /// No description provided for @searchNoMatchesMessage.
  ///
  /// In en, this message translates to:
  /// **'No results for \"{query}\". Try adjusting filters or keywords.'**
  String searchNoMatchesMessage(String query);

  /// No description provided for @searchFoundResults.
  ///
  /// In en, this message translates to:
  /// **'Found {total} results for \"{query}\"'**
  String searchFoundResults(int total, String query);

  /// No description provided for @searchShowingFiltered.
  ///
  /// In en, this message translates to:
  /// **'Showing {total} filtered anime'**
  String searchShowingFiltered(int total);

  /// No description provided for @searchClearFilters.
  ///
  /// In en, this message translates to:
  /// **'Clear filters'**
  String get searchClearFilters;

  /// No description provided for @searchClearAll.
  ///
  /// In en, this message translates to:
  /// **'Clear All'**
  String get searchClearAll;

  /// No description provided for @searchLoadingMore.
  ///
  /// In en, this message translates to:
  /// **'Loading more anime...'**
  String get searchLoadingMore;

  /// No description provided for @searchAllLoaded.
  ///
  /// In en, this message translates to:
  /// **'All results loaded ({count} titles)'**
  String searchAllLoaded(int count);

  /// No description provided for @searchChipAll.
  ///
  /// In en, this message translates to:
  /// **'All'**
  String get searchChipAll;

  /// No description provided for @searchChipTvSeries.
  ///
  /// In en, this message translates to:
  /// **'TV Series'**
  String get searchChipTvSeries;

  /// No description provided for @searchChipMovies.
  ///
  /// In en, this message translates to:
  /// **'Movies'**
  String get searchChipMovies;

  /// No description provided for @searchChipTopAiring.
  ///
  /// In en, this message translates to:
  /// **'Top Airing'**
  String get searchChipTopAiring;

  /// No description provided for @searchChipCompleted.
  ///
  /// In en, this message translates to:
  /// **'Completed'**
  String get searchChipCompleted;

  /// No description provided for @searchRecentSearches.
  ///
  /// In en, this message translates to:
  /// **'Recent Searches'**
  String get searchRecentSearches;

  /// No description provided for @searchTrendingSearches.
  ///
  /// In en, this message translates to:
  /// **'Trending Searches'**
  String get searchTrendingSearches;

  /// No description provided for @searchExploreByGenre.
  ///
  /// In en, this message translates to:
  /// **'Explore by Genre'**
  String get searchExploreByGenre;

  /// No description provided for @searchCategoriesCount.
  ///
  /// In en, this message translates to:
  /// **'{count} Categories'**
  String searchCategoriesCount(int count);

  /// No description provided for @searchExploreByTropeTag.
  ///
  /// In en, this message translates to:
  /// **'Explore by Trope & Tag'**
  String get searchExploreByTropeTag;

  /// No description provided for @searchPopularRightNow.
  ///
  /// In en, this message translates to:
  /// **'Popular Right Now'**
  String get searchPopularRightNow;

  /// No description provided for @searchFilterPrefixGenre.
  ///
  /// In en, this message translates to:
  /// **'Genre: {value}'**
  String searchFilterPrefixGenre(String value);

  /// No description provided for @searchFilterPrefixTag.
  ///
  /// In en, this message translates to:
  /// **'Tag: {value}'**
  String searchFilterPrefixTag(String value);

  /// No description provided for @searchFilterPrefixFormat.
  ///
  /// In en, this message translates to:
  /// **'Format: {value}'**
  String searchFilterPrefixFormat(String value);

  /// No description provided for @searchFilterPrefixStatus.
  ///
  /// In en, this message translates to:
  /// **'Status: {value}'**
  String searchFilterPrefixStatus(String value);

  /// No description provided for @searchFilterPrefixSeason.
  ///
  /// In en, this message translates to:
  /// **'Season: {value}'**
  String searchFilterPrefixSeason(String value);

  /// No description provided for @searchFilterPrefixSort.
  ///
  /// In en, this message translates to:
  /// **'Sort: {value}'**
  String searchFilterPrefixSort(String value);

  /// No description provided for @searchFilterPrefixMin.
  ///
  /// In en, this message translates to:
  /// **'Min: {percent}%'**
  String searchFilterPrefixMin(int percent);

  /// No description provided for @authSignIn.
  ///
  /// In en, this message translates to:
  /// **'Sign In'**
  String get authSignIn;

  /// No description provided for @authSignedInSuccess.
  ///
  /// In en, this message translates to:
  /// **'Signed in successfully'**
  String get authSignedInSuccess;

  /// No description provided for @authWelcomeBack.
  ///
  /// In en, this message translates to:
  /// **'Welcome back to {appName}'**
  String authWelcomeBack(String appName);

  /// No description provided for @authLoginSubtitle.
  ///
  /// In en, this message translates to:
  /// **'Track anime, sync your watch progress across all devices.'**
  String get authLoginSubtitle;

  /// No description provided for @authEmailAddress.
  ///
  /// In en, this message translates to:
  /// **'Email Address'**
  String get authEmailAddress;

  /// No description provided for @authEmailRequired.
  ///
  /// In en, this message translates to:
  /// **'Please enter your email'**
  String get authEmailRequired;

  /// No description provided for @authEmailInvalid.
  ///
  /// In en, this message translates to:
  /// **'Enter a valid email address'**
  String get authEmailInvalid;

  /// No description provided for @authPassword.
  ///
  /// In en, this message translates to:
  /// **'Password'**
  String get authPassword;

  /// No description provided for @authPasswordHint.
  ///
  /// In en, this message translates to:
  /// **'Enter your password'**
  String get authPasswordHint;

  /// No description provided for @authPasswordRequired.
  ///
  /// In en, this message translates to:
  /// **'Please enter your password'**
  String get authPasswordRequired;

  /// No description provided for @authForgotPassword.
  ///
  /// In en, this message translates to:
  /// **'Forgot password?'**
  String get authForgotPassword;

  /// No description provided for @authNoAccount.
  ///
  /// In en, this message translates to:
  /// **'Don\'t have an account?'**
  String get authNoAccount;

  /// No description provided for @authCreateAccount.
  ///
  /// In en, this message translates to:
  /// **'Create Account'**
  String get authCreateAccount;

  /// No description provided for @authJoinApp.
  ///
  /// In en, this message translates to:
  /// **'Join {appName}'**
  String authJoinApp(String appName);

  /// No description provided for @authRegisterSubtitle.
  ///
  /// In en, this message translates to:
  /// **'Track, discover, and organize your anime journey.'**
  String get authRegisterSubtitle;

  /// No description provided for @authUsername.
  ///
  /// In en, this message translates to:
  /// **'Username'**
  String get authUsername;

  /// No description provided for @authUsernameMinLength.
  ///
  /// In en, this message translates to:
  /// **'Username must be at least 3 characters'**
  String get authUsernameMinLength;

  /// No description provided for @authUsernameInvalidChars.
  ///
  /// In en, this message translates to:
  /// **'3-50 characters with no spaces'**
  String get authUsernameInvalidChars;

  /// No description provided for @authUsernameTaken.
  ///
  /// In en, this message translates to:
  /// **'This username is already taken. Please choose another.'**
  String get authUsernameTaken;

  /// No description provided for @authEmailRegistered.
  ///
  /// In en, this message translates to:
  /// **'This email is already registered. Please sign in instead.'**
  String get authEmailRegistered;

  /// No description provided for @authAccountCreated.
  ///
  /// In en, this message translates to:
  /// **'Account created! Enter the verification code sent to your email.'**
  String get authAccountCreated;

  /// No description provided for @authPasswordMinHint.
  ///
  /// In en, this message translates to:
  /// **'Min 8 characters'**
  String get authPasswordMinHint;

  /// No description provided for @authPasswordMinLength.
  ///
  /// In en, this message translates to:
  /// **'Password must be at least 8 characters'**
  String get authPasswordMinLength;

  /// No description provided for @authTermsNotice.
  ///
  /// In en, this message translates to:
  /// **'By creating an account, you agree to AniTrack\'s Terms of Service and Privacy Policy.'**
  String get authTermsNotice;

  /// No description provided for @authHaveAccount.
  ///
  /// In en, this message translates to:
  /// **'Already have an account?'**
  String get authHaveAccount;

  /// No description provided for @scheduleAiringCalendar.
  ///
  /// In en, this message translates to:
  /// **'Airing Calendar'**
  String get scheduleAiringCalendar;

  /// No description provided for @scheduleSubtitle.
  ///
  /// In en, this message translates to:
  /// **'Simulcast schedule & live episode countdowns'**
  String get scheduleSubtitle;

  /// No description provided for @scheduleRefreshTooltip.
  ///
  /// In en, this message translates to:
  /// **'Refresh schedule'**
  String get scheduleRefreshTooltip;

  /// No description provided for @scheduleAiredMinutesAgo.
  ///
  /// In en, this message translates to:
  /// **'Aired {minutes}m ago'**
  String scheduleAiredMinutesAgo(int minutes);

  /// No description provided for @scheduleAiredHoursAgo.
  ///
  /// In en, this message translates to:
  /// **'Aired {hours}h {minutes}m ago'**
  String scheduleAiredHoursAgo(int hours, int minutes);

  /// No description provided for @scheduleAired.
  ///
  /// In en, this message translates to:
  /// **'Aired'**
  String get scheduleAired;

  /// No description provided for @scheduleInDaysHours.
  ///
  /// In en, this message translates to:
  /// **'In {days}d {hours}h'**
  String scheduleInDaysHours(int days, int hours);

  /// No description provided for @scheduleInHoursMinutes.
  ///
  /// In en, this message translates to:
  /// **'In {hours}h {minutes}m'**
  String scheduleInHoursMinutes(int hours, int minutes);

  /// No description provided for @scheduleInMinutes.
  ///
  /// In en, this message translates to:
  /// **'In {minutes}m'**
  String scheduleInMinutes(int minutes);

  /// No description provided for @scheduleAiringNow.
  ///
  /// In en, this message translates to:
  /// **'Airing now!'**
  String get scheduleAiringNow;

  /// No description provided for @upcomingTitle.
  ///
  /// In en, this message translates to:
  /// **'Upcoming Anime'**
  String get upcomingTitle;

  /// No description provided for @upcomingLoading.
  ///
  /// In en, this message translates to:
  /// **'Discovering upcoming anime & release dates...'**
  String get upcomingLoading;

  /// No description provided for @upcomingLoadError.
  ///
  /// In en, this message translates to:
  /// **'Unable to load upcoming anime. Please check your connection.'**
  String get upcomingLoadError;

  /// No description provided for @upcomingTitlesCount.
  ///
  /// In en, this message translates to:
  /// **'{count} Titles'**
  String upcomingTitlesCount(int count);

  /// No description provided for @upcomingRefreshTooltip.
  ///
  /// In en, this message translates to:
  /// **'Refresh Upcoming Releases'**
  String get upcomingRefreshTooltip;

  /// No description provided for @upcomingSubtitle.
  ///
  /// In en, this message translates to:
  /// **'Track scheduled release years, studio production progress, and newly announced projects.'**
  String get upcomingSubtitle;

  /// No description provided for @upcomingFilterAll.
  ///
  /// In en, this message translates to:
  /// **'All'**
  String get upcomingFilterAll;

  /// No description provided for @upcomingFilterScheduled.
  ///
  /// In en, this message translates to:
  /// **'Scheduled'**
  String get upcomingFilterScheduled;

  /// No description provided for @upcomingFilterInProduction.
  ///
  /// In en, this message translates to:
  /// **'In Production'**
  String get upcomingFilterInProduction;

  /// No description provided for @upcomingFilterJustAnnounced.
  ///
  /// In en, this message translates to:
  /// **'Just Announced'**
  String get upcomingFilterJustAnnounced;

  /// No description provided for @upcomingFilterMovies.
  ///
  /// In en, this message translates to:
  /// **'Movies'**
  String get upcomingFilterMovies;

  /// No description provided for @goBack.
  ///
  /// In en, this message translates to:
  /// **'Go Back'**
  String get goBack;

  /// No description provided for @scheduleToday.
  ///
  /// In en, this message translates to:
  /// **'Today'**
  String get scheduleToday;

  /// No description provided for @scheduleYesterday.
  ///
  /// In en, this message translates to:
  /// **'Yesterday'**
  String get scheduleYesterday;

  /// No description provided for @scheduleTomorrow.
  ///
  /// In en, this message translates to:
  /// **'Tomorrow'**
  String get scheduleTomorrow;

  /// No description provided for @scheduleNoBroadcastsTitle.
  ///
  /// In en, this message translates to:
  /// **'No broadcasts scheduled for this day'**
  String get scheduleNoBroadcastsTitle;

  /// No description provided for @scheduleNoBroadcastsMsg.
  ///
  /// In en, this message translates to:
  /// **'Check adjacent days or check back during seasonal premieres.'**
  String get scheduleNoBroadcastsMsg;

  /// No description provided for @epShort.
  ///
  /// In en, this message translates to:
  /// **'Ep {episode}'**
  String epShort(int episode);

  /// No description provided for @upcomingNoTitlesForFilter.
  ///
  /// In en, this message translates to:
  /// **'No titles found for \"{filter}\"'**
  String upcomingNoTitlesForFilter(String filter);

  /// No description provided for @upcomingViewAll.
  ///
  /// In en, this message translates to:
  /// **'View All Upcoming'**
  String get upcomingViewAll;

  /// No description provided for @upcomingViewAllShort.
  ///
  /// In en, this message translates to:
  /// **'View All'**
  String get upcomingViewAllShort;

  /// No description provided for @upcomingBackToHome.
  ///
  /// In en, this message translates to:
  /// **'Back to Upcoming Home'**
  String get upcomingBackToHome;

  /// No description provided for @quickPeekCloseTooltip.
  ///
  /// In en, this message translates to:
  /// **'Close quick peek'**
  String get quickPeekCloseTooltip;

  /// No description provided for @quickPeekScore.
  ///
  /// In en, this message translates to:
  /// **'Score'**
  String get quickPeekScore;

  /// No description provided for @quickPeekRating.
  ///
  /// In en, this message translates to:
  /// **'Rating'**
  String get quickPeekRating;

  /// No description provided for @quickPeekMatch.
  ///
  /// In en, this message translates to:
  /// **'Match'**
  String get quickPeekMatch;

  /// No description provided for @quickPeekTrailer.
  ///
  /// In en, this message translates to:
  /// **'Trailer'**
  String get quickPeekTrailer;

  /// No description provided for @quickPeekFullDetails.
  ///
  /// In en, this message translates to:
  /// **'Full Details'**
  String get quickPeekFullDetails;

  /// No description provided for @quickPeekStartWatching.
  ///
  /// In en, this message translates to:
  /// **'Start Watching'**
  String get quickPeekStartWatching;

  /// No description provided for @quickPeekDecrementEp.
  ///
  /// In en, this message translates to:
  /// **'Decrement episode'**
  String get quickPeekDecrementEp;

  /// No description provided for @quickPeekIncrementEp.
  ///
  /// In en, this message translates to:
  /// **'Increment episode'**
  String get quickPeekIncrementEp;

  /// No description provided for @quickPeekEpisodeRecorded.
  ///
  /// In en, this message translates to:
  /// **'Episode {episode} recorded'**
  String quickPeekEpisodeRecorded(int episode);

  /// No description provided for @quickPeekSignInPrompt.
  ///
  /// In en, this message translates to:
  /// **'Sign in to add anime to your watchlist'**
  String get quickPeekSignInPrompt;

  /// No description provided for @quickPeekAddedTo.
  ///
  /// In en, this message translates to:
  /// **'Added to {statusLabel}'**
  String quickPeekAddedTo(String statusLabel);

  /// No description provided for @quickPeekUpdateFailed.
  ///
  /// In en, this message translates to:
  /// **'Could not update watchlist'**
  String get quickPeekUpdateFailed;

  /// No description provided for @playbackPreferredProvider.
  ///
  /// In en, this message translates to:
  /// **'Preferred Streaming Provider'**
  String get playbackPreferredProvider;

  /// No description provided for @playbackDefaultOn.
  ///
  /// In en, this message translates to:
  /// **'Default playback on {site}'**
  String playbackDefaultOn(String site);

  /// No description provided for @playbackAutoTrailersTitle.
  ///
  /// In en, this message translates to:
  /// **'Auto-open Trailers in External Player'**
  String get playbackAutoTrailersTitle;

  /// No description provided for @playbackAutoTrailersSub.
  ///
  /// In en, this message translates to:
  /// **'Launch official trailers in YouTube or default external browser'**
  String get playbackAutoTrailersSub;

  /// No description provided for @contentFilter18PlusTitle.
  ///
  /// In en, this message translates to:
  /// **'Filter 18+ Adult Content'**
  String get contentFilter18PlusTitle;

  /// No description provided for @contentFilter18PlusSub.
  ///
  /// In en, this message translates to:
  /// **'Hide mature, adult, and 18+ NSFW anime titles across Discover, Search, and Catalog (Safe Mode)'**
  String get contentFilter18PlusSub;

  /// No description provided for @contentFilter18PlusEnabledToast.
  ///
  /// In en, this message translates to:
  /// **'18+ content filter enabled (Safe Mode)'**
  String get contentFilter18PlusEnabledToast;

  /// No description provided for @contentFilter18PlusDisabledToast.
  ///
  /// In en, this message translates to:
  /// **'18+ content filter disabled (All titles visible)'**
  String get contentFilter18PlusDisabledToast;

  /// No description provided for @contentSafeModeNotice.
  ///
  /// In en, this message translates to:
  /// **'AniTrack automatically hides graphic or explicit metadata when Safe Mode is engaged. Toggle off only if you wish to see uncensored series in catalog queries.'**
  String get contentSafeModeNotice;

  /// No description provided for @privacyLearningTitle.
  ///
  /// In en, this message translates to:
  /// **'Personalized Behavior Learning'**
  String get privacyLearningTitle;

  /// No description provided for @privacyLearningSub.
  ///
  /// In en, this message translates to:
  /// **'Learn from searches, dwell time & watchlist habits to improve recommendations'**
  String get privacyLearningSub;

  /// No description provided for @privacyLearningEnabledToast.
  ///
  /// In en, this message translates to:
  /// **'Behavior learning enabled'**
  String get privacyLearningEnabledToast;

  /// No description provided for @privacyLearningPausedToast.
  ///
  /// In en, this message translates to:
  /// **'Behavior learning paused — signals will not be recorded'**
  String get privacyLearningPausedToast;

  /// No description provided for @privacyTasteInsightsTitle.
  ///
  /// In en, this message translates to:
  /// **'Learned Behavior & Taste Insights'**
  String get privacyTasteInsightsTitle;

  /// No description provided for @privacyTasteInsightsEmpty.
  ///
  /// In en, this message translates to:
  /// **'Tap to view your adaptive activity insights & taste archetype'**
  String get privacyTasteInsightsEmpty;

  /// No description provided for @privacyTasteInsightsSummary.
  ///
  /// In en, this message translates to:
  /// **'{count} signals · Archetype: {archetype}'**
  String privacyTasteInsightsSummary(int count, String archetype);

  /// No description provided for @privacyTopLearned.
  ///
  /// In en, this message translates to:
  /// **'Top learned: {genres}'**
  String privacyTopLearned(String genres);

  /// No description provided for @privacyClearHistoryTitle.
  ///
  /// In en, this message translates to:
  /// **'Clear Learned Behavior History'**
  String get privacyClearHistoryTitle;

  /// No description provided for @privacyClearHistorySub.
  ///
  /// In en, this message translates to:
  /// **'Wipes stored behavior events & resets learned recommendation weights'**
  String get privacyClearHistorySub;

  /// No description provided for @privacyClearHistoryDialogTitle.
  ///
  /// In en, this message translates to:
  /// **'Clear Behavior History?'**
  String get privacyClearHistoryDialogTitle;

  /// No description provided for @privacyClearHistoryDialogMsg.
  ///
  /// In en, this message translates to:
  /// **'Delete all recorded behavioral events and reset your learned recommendations profile?'**
  String get privacyClearHistoryDialogMsg;

  /// No description provided for @privacyClearHistoryConfirm.
  ///
  /// In en, this message translates to:
  /// **'Clear History'**
  String get privacyClearHistoryConfirm;

  /// No description provided for @privacyClearHistorySuccess.
  ///
  /// In en, this message translates to:
  /// **'Behavior history cleared'**
  String get privacyClearHistorySuccess;

  /// No description provided for @accountGuestMode.
  ///
  /// In en, this message translates to:
  /// **'Guest Mode'**
  String get accountGuestMode;

  /// No description provided for @accountGuestSubtitle.
  ///
  /// In en, this message translates to:
  /// **'Sign in to sync your anime watchlist, ratings, and preferences across devices.'**
  String get accountGuestSubtitle;

  /// No description provided for @accountResetPassword.
  ///
  /// In en, this message translates to:
  /// **'Reset Password'**
  String get accountResetPassword;

  /// No description provided for @accountResetPasswordSub.
  ///
  /// In en, this message translates to:
  /// **'Recover access to an existing AniTrack account'**
  String get accountResetPasswordSub;

  /// No description provided for @accountEmailVerified.
  ///
  /// In en, this message translates to:
  /// **'Email Verified'**
  String get accountEmailVerified;

  /// No description provided for @accountEmailUnverified.
  ///
  /// In en, this message translates to:
  /// **'Email Unverified'**
  String get accountEmailUnverified;

  /// No description provided for @accountEmailVerifiedSub.
  ///
  /// In en, this message translates to:
  /// **'Your account email is verified for security alerts and recovery.'**
  String get accountEmailVerifiedSub;

  /// No description provided for @accountEmailUnverifiedSub.
  ///
  /// In en, this message translates to:
  /// **'Verify your email address to enable full account recovery.'**
  String get accountEmailUnverifiedSub;

  /// No description provided for @accountVerifyNow.
  ///
  /// In en, this message translates to:
  /// **'Verify Now'**
  String get accountVerifyNow;

  /// No description provided for @accountChangeResetPassword.
  ///
  /// In en, this message translates to:
  /// **'Change or Reset Password'**
  String get accountChangeResetPassword;

  /// No description provided for @accountChangeResetPasswordSub.
  ///
  /// In en, this message translates to:
  /// **'Send a password reset code to your registered email'**
  String get accountChangeResetPasswordSub;

  /// No description provided for @accountSignOut.
  ///
  /// In en, this message translates to:
  /// **'Sign Out'**
  String get accountSignOut;

  /// No description provided for @accountSignOutSub.
  ///
  /// In en, this message translates to:
  /// **'End current session on this device'**
  String get accountSignOutSub;

  /// No description provided for @accountSignedOutToast.
  ///
  /// In en, this message translates to:
  /// **'Signed out successfully'**
  String get accountSignedOutToast;

  /// No description provided for @storageImportTitle.
  ///
  /// In en, this message translates to:
  /// **'Import Anime Watchlist'**
  String get storageImportTitle;

  /// No description provided for @storageImportSub.
  ///
  /// In en, this message translates to:
  /// **'Paste exported JSON backup or formatted anime list'**
  String get storageImportSub;

  /// No description provided for @storagePasteClipboard.
  ///
  /// In en, this message translates to:
  /// **'Paste from Clipboard'**
  String get storagePasteClipboard;

  /// No description provided for @storageImportItems.
  ///
  /// In en, this message translates to:
  /// **'Import Items'**
  String get storageImportItems;

  /// No description provided for @storagePasteJsonFirst.
  ///
  /// In en, this message translates to:
  /// **'Please paste JSON data first'**
  String get storagePasteJsonFirst;

  /// No description provided for @storageNoValidItems.
  ///
  /// In en, this message translates to:
  /// **'No valid anime items found in JSON payload'**
  String get storageNoValidItems;

  /// No description provided for @storageImportingCount.
  ///
  /// In en, this message translates to:
  /// **'Importing {count} items to your local watchlist...'**
  String storageImportingCount(int count);

  /// No description provided for @storageImportedCount.
  ///
  /// In en, this message translates to:
  /// **'Successfully imported {count} anime entries'**
  String storageImportedCount(int count);

  /// No description provided for @storageInvalidJson.
  ///
  /// In en, this message translates to:
  /// **'Invalid JSON format: {error}'**
  String storageInvalidJson(String error);

  /// No description provided for @storageForceSyncTitle.
  ///
  /// In en, this message translates to:
  /// **'Force Sync Catalog, Settings & Watchlist'**
  String get storageForceSyncTitle;

  /// No description provided for @storageSyncGuestSub.
  ///
  /// In en, this message translates to:
  /// **'Saved locally · sign in for cloud sync'**
  String get storageSyncGuestSub;

  /// No description provided for @storageSyncingSub.
  ///
  /// In en, this message translates to:
  /// **'Synchronizing preferences and account data...'**
  String get storageSyncingSub;

  /// No description provided for @storagePendingSyncSub.
  ///
  /// In en, this message translates to:
  /// **'Local changes waiting for cloud sync'**
  String get storagePendingSyncSub;

  /// No description provided for @storageSyncedSub.
  ///
  /// In en, this message translates to:
  /// **'Settings & watchlist synchronized with cloud account'**
  String get storageSyncedSub;

  /// No description provided for @storageRefreshedSuccess.
  ///
  /// In en, this message translates to:
  /// **'Refreshed successfully'**
  String get storageRefreshedSuccess;

  /// No description provided for @storageClearCacheTitle.
  ///
  /// In en, this message translates to:
  /// **'Clear Offline Image & Detail Cache'**
  String get storageClearCacheTitle;

  /// No description provided for @storageClearCacheSub.
  ///
  /// In en, this message translates to:
  /// **'Frees up local disk storage without deleting your saved watchlist'**
  String get storageClearCacheSub;

  /// No description provided for @storageClearButton.
  ///
  /// In en, this message translates to:
  /// **'Clear'**
  String get storageClearButton;

  /// No description provided for @storageCacheCleared.
  ///
  /// In en, this message translates to:
  /// **'Offline anime cache cleared successfully'**
  String get storageCacheCleared;

  /// No description provided for @storageExportWatchlistTitle.
  ///
  /// In en, this message translates to:
  /// **'Export Watchlist as JSON'**
  String get storageExportWatchlistTitle;

  /// No description provided for @storageExportWatchlistSub.
  ///
  /// In en, this message translates to:
  /// **'Backup your complete anime tracking records to clipboard'**
  String get storageExportWatchlistSub;

  /// No description provided for @storageExportedCount.
  ///
  /// In en, this message translates to:
  /// **'Exported {count} watchlist items to clipboard'**
  String storageExportedCount(int count);

  /// No description provided for @storageImportWatchlistTitle.
  ///
  /// In en, this message translates to:
  /// **'Import Watchlist from JSON'**
  String get storageImportWatchlistTitle;

  /// No description provided for @storageImportWatchlistSub.
  ///
  /// In en, this message translates to:
  /// **'Restore or migrate anime list from JSON backup'**
  String get storageImportWatchlistSub;

  /// No description provided for @storageExportGdprTitle.
  ///
  /// In en, this message translates to:
  /// **'Export Personal Data Archive (GDPR)'**
  String get storageExportGdprTitle;

  /// No description provided for @storageExportGdprSub.
  ///
  /// In en, this message translates to:
  /// **'Download your complete profile, ratings, notes, and watchlist data as JSON'**
  String get storageExportGdprSub;

  /// No description provided for @storageGdprCopied.
  ///
  /// In en, this message translates to:
  /// **'GDPR Personal Data Archive copied to clipboard'**
  String get storageGdprCopied;

  /// No description provided for @systemAdminDashboard.
  ///
  /// In en, this message translates to:
  /// **'Admin Dashboard'**
  String get systemAdminDashboard;

  /// No description provided for @systemAdminDashboardSub.
  ///
  /// In en, this message translates to:
  /// **'Manage catalog items, curate shelves, and trigger catalog syncs'**
  String get systemAdminDashboardSub;

  /// No description provided for @systemReportIssue.
  ///
  /// In en, this message translates to:
  /// **'Report an Issue or Feedback'**
  String get systemReportIssue;

  /// No description provided for @systemReportIssueSub.
  ///
  /// In en, this message translates to:
  /// **'Report bugs, UI/UX glitches, data inaccuracies, or feature ideas'**
  String get systemReportIssueSub;

  /// No description provided for @systemPrivacyPolicy.
  ///
  /// In en, this message translates to:
  /// **'Privacy Policy'**
  String get systemPrivacyPolicy;

  /// No description provided for @systemPrivacyPolicySub.
  ///
  /// In en, this message translates to:
  /// **'How AniTrack protects and processes your data'**
  String get systemPrivacyPolicySub;

  /// No description provided for @systemTerms.
  ///
  /// In en, this message translates to:
  /// **'Terms of Service'**
  String get systemTerms;

  /// No description provided for @systemTermsSub.
  ///
  /// In en, this message translates to:
  /// **'Usage terms, fair use, and platform policies'**
  String get systemTermsSub;

  /// No description provided for @systemLicenses.
  ///
  /// In en, this message translates to:
  /// **'Third-Party Open Source Licenses'**
  String get systemLicenses;

  /// No description provided for @systemLicensesSub.
  ///
  /// In en, this message translates to:
  /// **'View licenses for Flutter, packages, and frameworks'**
  String get systemLicensesSub;

  /// No description provided for @systemAboutTitle.
  ///
  /// In en, this message translates to:
  /// **'About AniTrack'**
  String get systemAboutTitle;

  /// No description provided for @authResetPasswordTitle.
  ///
  /// In en, this message translates to:
  /// **'Reset Password'**
  String get authResetPasswordTitle;

  /// No description provided for @authForgotPasswordHeading.
  ///
  /// In en, this message translates to:
  /// **'Forgot Password'**
  String get authForgotPasswordHeading;

  /// No description provided for @authForgotPasswordDesc.
  ///
  /// In en, this message translates to:
  /// **'Enter your registered email address and we will send you a 6-digit code to reset your password.'**
  String get authForgotPasswordDesc;

  /// No description provided for @authSendResetCode.
  ///
  /// In en, this message translates to:
  /// **'Send Reset Code'**
  String get authSendResetCode;

  /// No description provided for @authWaitSeconds.
  ///
  /// In en, this message translates to:
  /// **'Wait {seconds}s'**
  String authWaitSeconds(int seconds);

  /// No description provided for @authBackToSignIn.
  ///
  /// In en, this message translates to:
  /// **'Back to Sign In'**
  String get authBackToSignIn;

  /// No description provided for @authCreateNewPassword.
  ///
  /// In en, this message translates to:
  /// **'Create New Password'**
  String get authCreateNewPassword;

  /// No description provided for @authCodeSentTo.
  ///
  /// In en, this message translates to:
  /// **'We sent a verification code to {email}.'**
  String authCodeSentTo(String email);

  /// No description provided for @authSixDigitResetCode.
  ///
  /// In en, this message translates to:
  /// **'6-Digit Reset Code'**
  String get authSixDigitResetCode;

  /// No description provided for @authNewPassword.
  ///
  /// In en, this message translates to:
  /// **'New Password'**
  String get authNewPassword;

  /// No description provided for @authConfirmPassword.
  ///
  /// In en, this message translates to:
  /// **'Confirm Password'**
  String get authConfirmPassword;

  /// No description provided for @authPasswordsMismatch.
  ///
  /// In en, this message translates to:
  /// **'Passwords do not match'**
  String get authPasswordsMismatch;

  /// No description provided for @authResendInSeconds.
  ///
  /// In en, this message translates to:
  /// **'Resend in {seconds}s'**
  String authResendInSeconds(int seconds);

  /// No description provided for @authResendCode.
  ///
  /// In en, this message translates to:
  /// **'Resend Code'**
  String get authResendCode;

  /// No description provided for @authChangeEmail.
  ///
  /// In en, this message translates to:
  /// **'Change Email'**
  String get authChangeEmail;

  /// No description provided for @authVerifyEmailTitle.
  ///
  /// In en, this message translates to:
  /// **'Verify Email'**
  String get authVerifyEmailTitle;

  /// No description provided for @authCheckInbox.
  ///
  /// In en, this message translates to:
  /// **'Check Your Inbox'**
  String get authCheckInbox;

  /// No description provided for @authEnterSixDigitEmail.
  ///
  /// In en, this message translates to:
  /// **'Enter the 6-digit verification code sent to {email}.'**
  String authEnterSixDigitEmail(String email);

  /// No description provided for @authEnterSixDigitGeneric.
  ///
  /// In en, this message translates to:
  /// **'Enter the 6-digit verification code sent to your email.'**
  String get authEnterSixDigitGeneric;

  /// No description provided for @authSixDigitVerificationCode.
  ///
  /// In en, this message translates to:
  /// **'6-Digit Verification Code'**
  String get authSixDigitVerificationCode;

  /// No description provided for @authVerifyLater.
  ///
  /// In en, this message translates to:
  /// **'Verify Later'**
  String get authVerifyLater;

  /// No description provided for @authEmailVerifiedSuccess.
  ///
  /// In en, this message translates to:
  /// **'Email verified successfully'**
  String get authEmailVerifiedSuccess;

  /// No description provided for @authCodeSentToast.
  ///
  /// In en, this message translates to:
  /// **'Verification code sent to your email'**
  String get authCodeSentToast;

  /// No description provided for @feedTitle.
  ///
  /// In en, this message translates to:
  /// **'Anime Feed & News'**
  String get feedTitle;

  /// No description provided for @feedPublishNews.
  ///
  /// In en, this message translates to:
  /// **'Publish News'**
  String get feedPublishNews;

  /// No description provided for @feedPublish.
  ///
  /// In en, this message translates to:
  /// **'Publish'**
  String get feedPublish;

  /// No description provided for @feedRefreshTooltip.
  ///
  /// In en, this message translates to:
  /// **'Refresh Feed'**
  String get feedRefreshTooltip;

  /// No description provided for @feedSearchHint.
  ///
  /// In en, this message translates to:
  /// **'Search headlines, announcements...'**
  String get feedSearchHint;

  /// No description provided for @feedNoPostsTitle.
  ///
  /// In en, this message translates to:
  /// **'No feed posts found'**
  String get feedNoPostsTitle;

  /// No description provided for @feedEmptySaved.
  ///
  /// In en, this message translates to:
  /// **'Bookmark articles or posts to keep them here.'**
  String get feedEmptySaved;

  /// No description provided for @feedEmptyDefault.
  ///
  /// In en, this message translates to:
  /// **'Check back later or publish official news from the Admin Studio.'**
  String get feedEmptyDefault;

  /// No description provided for @socialTitle.
  ///
  /// In en, this message translates to:
  /// **'Social Community'**
  String get socialTitle;

  /// No description provided for @socialWritePost.
  ///
  /// In en, this message translates to:
  /// **'Write Post'**
  String get socialWritePost;

  /// No description provided for @socialRefreshTooltip.
  ///
  /// In en, this message translates to:
  /// **'Refresh Social Feed'**
  String get socialRefreshTooltip;

  /// No description provided for @socialSearchHint.
  ///
  /// In en, this message translates to:
  /// **'Search community posts...'**
  String get socialSearchHint;

  /// No description provided for @socialNoDrafts.
  ///
  /// In en, this message translates to:
  /// **'No saved drafts yet'**
  String get socialNoDrafts;

  /// No description provided for @socialStartConversation.
  ///
  /// In en, this message translates to:
  /// **'Start the Conversation'**
  String get socialStartConversation;

  /// No description provided for @socialFollowingEmpty.
  ///
  /// In en, this message translates to:
  /// **'Follow creators on Social posts to build your personalized stream.'**
  String get socialFollowingEmpty;

  /// No description provided for @socialDefaultEmpty.
  ///
  /// In en, this message translates to:
  /// **'Share anime thoughts, hot takes, screenshots, or episode discussions!'**
  String get socialDefaultEmpty;

  /// No description provided for @socialOpenStudio.
  ///
  /// In en, this message translates to:
  /// **'Create Post'**
  String get socialOpenStudio;

  /// No description provided for @segmentLatest.
  ///
  /// In en, this message translates to:
  /// **'Latest'**
  String get segmentLatest;

  /// No description provided for @segmentTrending.
  ///
  /// In en, this message translates to:
  /// **'Trending'**
  String get segmentTrending;

  /// No description provided for @segmentFollowing.
  ///
  /// In en, this message translates to:
  /// **'Following'**
  String get segmentFollowing;

  /// No description provided for @segmentSaved.
  ///
  /// In en, this message translates to:
  /// **'Saved'**
  String get segmentSaved;

  /// No description provided for @segmentDrafts.
  ///
  /// In en, this message translates to:
  /// **'Drafts'**
  String get segmentDrafts;

  /// No description provided for @paginationPrevious.
  ///
  /// In en, this message translates to:
  /// **'Previous'**
  String get paginationPrevious;

  /// No description provided for @paginationNext.
  ///
  /// In en, this message translates to:
  /// **'Next'**
  String get paginationNext;

  /// No description provided for @paginationPageOf.
  ///
  /// In en, this message translates to:
  /// **'Page {page} of {total}'**
  String paginationPageOf(int page, int total);

  /// No description provided for @detailTitle.
  ///
  /// In en, this message translates to:
  /// **'Anime Details'**
  String get detailTitle;

  /// No description provided for @detailBackToDiscover.
  ///
  /// In en, this message translates to:
  /// **'Back to Discover'**
  String get detailBackToDiscover;

  /// No description provided for @detailRefreshTooltip.
  ///
  /// In en, this message translates to:
  /// **'Refresh Details'**
  String get detailRefreshTooltip;

  /// No description provided for @detailReportTooltip.
  ///
  /// In en, this message translates to:
  /// **'Report Inaccurate Data or Issue'**
  String get detailReportTooltip;

  /// No description provided for @detailWatchlistStatus.
  ///
  /// In en, this message translates to:
  /// **'Watchlist Status'**
  String get detailWatchlistStatus;

  /// No description provided for @detailAddToWatchlist.
  ///
  /// In en, this message translates to:
  /// **'Add to Watchlist'**
  String get detailAddToWatchlist;

  /// No description provided for @detailWatchTrailer.
  ///
  /// In en, this message translates to:
  /// **'Watch Trailer'**
  String get detailWatchTrailer;

  /// No description provided for @detailUpdateProgressTitle.
  ///
  /// In en, this message translates to:
  /// **'Update Episode Progress'**
  String get detailUpdateProgressTitle;

  /// No description provided for @detailSaveProgress.
  ///
  /// In en, this message translates to:
  /// **'Save Progress'**
  String get detailSaveProgress;

  /// No description provided for @detailSynopsis.
  ///
  /// In en, this message translates to:
  /// **'Synopsis'**
  String get detailSynopsis;

  /// No description provided for @detailReadMore.
  ///
  /// In en, this message translates to:
  /// **'Read More'**
  String get detailReadMore;

  /// No description provided for @detailShowLess.
  ///
  /// In en, this message translates to:
  /// **'Show Less'**
  String get detailShowLess;

  /// No description provided for @detailPopularTags.
  ///
  /// In en, this message translates to:
  /// **'Popular Tags'**
  String get detailPopularTags;

  /// No description provided for @detailScreenshots.
  ///
  /// In en, this message translates to:
  /// **'Screenshots & Stills'**
  String get detailScreenshots;

  /// No description provided for @detailCharactersCast.
  ///
  /// In en, this message translates to:
  /// **'Characters & Voice Cast'**
  String get detailCharactersCast;

  /// No description provided for @detailFullCast.
  ///
  /// In en, this message translates to:
  /// **'Full Cast ({count})'**
  String detailFullCast(int count);

  /// No description provided for @detailStudio.
  ///
  /// In en, this message translates to:
  /// **'Studio'**
  String get detailStudio;

  /// No description provided for @detailPremiered.
  ///
  /// In en, this message translates to:
  /// **'Premiered'**
  String get detailPremiered;

  /// No description provided for @detailEpisodes.
  ///
  /// In en, this message translates to:
  /// **'Episodes'**
  String get detailEpisodes;

  /// No description provided for @detailDuration.
  ///
  /// In en, this message translates to:
  /// **'Duration'**
  String get detailDuration;

  /// No description provided for @detailSource.
  ///
  /// In en, this message translates to:
  /// **'Source'**
  String get detailSource;

  /// No description provided for @detailAiredPeriod.
  ///
  /// In en, this message translates to:
  /// **'Aired Period'**
  String get detailAiredPeriod;

  /// No description provided for @privacyDeleteAccountTitle.
  ///
  /// In en, this message translates to:
  /// **'Delete Account & Personal Data'**
  String get privacyDeleteAccountTitle;

  /// No description provided for @privacyDeleteAccountSub.
  ///
  /// In en, this message translates to:
  /// **'Permanently erase account, watchlists, ratings, and cloud records (GDPR)'**
  String get privacyDeleteAccountSub;

  /// No description provided for @privacyDeleteConfirmTitle.
  ///
  /// In en, this message translates to:
  /// **'Permanently Delete Account?'**
  String get privacyDeleteConfirmTitle;

  /// No description provided for @privacyDeleteConfirmMsg.
  ///
  /// In en, this message translates to:
  /// **'This action is irreversible. All your profile records, watchlist entries, ratings, notes, and activity history will be permanently wiped.'**
  String get privacyDeleteConfirmMsg;

  /// No description provided for @privacyDeleteConfirmBtn.
  ///
  /// In en, this message translates to:
  /// **'Delete Forever'**
  String get privacyDeleteConfirmBtn;

  /// No description provided for @privacyDeleteSuccess.
  ///
  /// In en, this message translates to:
  /// **'Account and personal data successfully deleted'**
  String get privacyDeleteSuccess;

  /// No description provided for @compareMatrixTitle.
  ///
  /// In en, this message translates to:
  /// **'Anime Versus Matrix'**
  String get compareMatrixTitle;

  /// No description provided for @compareSwapSides.
  ///
  /// In en, this message translates to:
  /// **'Swap Sides'**
  String get compareSwapSides;

  /// No description provided for @compareRefresh.
  ///
  /// In en, this message translates to:
  /// **'Refresh Comparison'**
  String get compareRefresh;

  /// No description provided for @castNoMatchingCharacters.
  ///
  /// In en, this message translates to:
  /// **'No matching characters found'**
  String get castNoMatchingCharacters;

  /// No description provided for @episodeNoteRatingLabel.
  ///
  /// In en, this message translates to:
  /// **'Episode Rating:'**
  String get episodeNoteRatingLabel;

  /// No description provided for @episodeNoteUnrated.
  ///
  /// In en, this message translates to:
  /// **'Unrated'**
  String get episodeNoteUnrated;

  /// No description provided for @episodeNoteSpoilerLabel.
  ///
  /// In en, this message translates to:
  /// **'Contains major plot spoilers'**
  String get episodeNoteSpoilerLabel;

  /// No description provided for @episodeNoteSave.
  ///
  /// In en, this message translates to:
  /// **'Save Episode Note'**
  String get episodeNoteSave;

  /// No description provided for @episodeNoteUpdate.
  ///
  /// In en, this message translates to:
  /// **'Update Note'**
  String get episodeNoteUpdate;

  /// No description provided for @reportCategoryLabel.
  ///
  /// In en, this message translates to:
  /// **'Issue Category'**
  String get reportCategoryLabel;

  /// No description provided for @reportTitleLabel.
  ///
  /// In en, this message translates to:
  /// **'Title'**
  String get reportTitleLabel;

  /// No description provided for @reportDetailsLabel.
  ///
  /// In en, this message translates to:
  /// **'Details & Description'**
  String get reportDetailsLabel;

  /// No description provided for @communityTournamentsTitle.
  ///
  /// In en, this message translates to:
  /// **'Anime Bracket Tournaments'**
  String get communityTournamentsTitle;

  /// No description provided for @communityTierListTitle.
  ///
  /// In en, this message translates to:
  /// **'Tier List Studio'**
  String get communityTierListTitle;

  /// No description provided for @communityWatchPartyTitle.
  ///
  /// In en, this message translates to:
  /// **'Synced Watch Party Room'**
  String get communityWatchPartyTitle;

  /// No description provided for @communityPostTitle.
  ///
  /// In en, this message translates to:
  /// **'Post'**
  String get communityPostTitle;

  /// No description provided for @communityEditPostTitle.
  ///
  /// In en, this message translates to:
  /// **'Edit Post'**
  String get communityEditPostTitle;

  /// No description provided for @watchlistEditEntryTitle.
  ///
  /// In en, this message translates to:
  /// **'Edit Watchlist Entry'**
  String get watchlistEditEntryTitle;

  /// No description provided for @watchlistEpisodeProgress.
  ///
  /// In en, this message translates to:
  /// **'Episode Progress'**
  String get watchlistEpisodeProgress;

  /// No description provided for @watchlistMyScore.
  ///
  /// In en, this message translates to:
  /// **'My Score'**
  String get watchlistMyScore;

  /// No description provided for @watchlistTotalRewatches.
  ///
  /// In en, this message translates to:
  /// **'Total Rewatches'**
  String get watchlistTotalRewatches;

  /// No description provided for @watchlistPrivateEntry.
  ///
  /// In en, this message translates to:
  /// **'Private Entry'**
  String get watchlistPrivateEntry;

  /// No description provided for @watchlistPrivateEntrySub.
  ///
  /// In en, this message translates to:
  /// **'Hide from public profile & activity feeds'**
  String get watchlistPrivateEntrySub;

  /// No description provided for @watchlistRemove.
  ///
  /// In en, this message translates to:
  /// **'Remove'**
  String get watchlistRemove;

  /// No description provided for @watchlistSaving.
  ///
  /// In en, this message translates to:
  /// **'Saving...'**
  String get watchlistSaving;

  /// No description provided for @newEpisodesTitle.
  ///
  /// In en, this message translates to:
  /// **'New Episodes Dropped'**
  String get newEpisodesTitle;

  /// No description provided for @newEpisodesToday.
  ///
  /// In en, this message translates to:
  /// **'Today'**
  String get newEpisodesToday;

  /// No description provided for @newEpisodesLast3Days.
  ///
  /// In en, this message translates to:
  /// **'Last 3 Days'**
  String get newEpisodesLast3Days;

  /// No description provided for @newEpisodesThisWeek.
  ///
  /// In en, this message translates to:
  /// **'This Week'**
  String get newEpisodesThisWeek;

  /// No description provided for @goblinListHeaderTag.
  ///
  /// In en, this message translates to:
  /// **'GOBLIN LIST'**
  String get goblinListHeaderTag;

  /// No description provided for @goblinListSubtitle.
  ///
  /// In en, this message translates to:
  /// **'Weekly Curated Recommendations'**
  String get goblinListSubtitle;

  /// No description provided for @goblinViewGrid.
  ///
  /// In en, this message translates to:
  /// **'Grid View'**
  String get goblinViewGrid;

  /// No description provided for @goblinViewList.
  ///
  /// In en, this message translates to:
  /// **'List View'**
  String get goblinViewList;

  /// No description provided for @goblinConspiracyTitle.
  ///
  /// In en, this message translates to:
  /// **'Goblin Conspiracy'**
  String get goblinConspiracyTitle;

  /// No description provided for @goblinConspiracyBadge.
  ///
  /// In en, this message translates to:
  /// **'GOBLIN CLUES DETECTIVE GAME'**
  String get goblinConspiracyBadge;

  /// No description provided for @goblinMysteryOffline.
  ///
  /// In en, this message translates to:
  /// **'Mystery Board Offline'**
  String get goblinMysteryOffline;

  /// No description provided for @goblinMysteryOfflineSub.
  ///
  /// In en, this message translates to:
  /// **'Could not load Goblin Clues right now.'**
  String get goblinMysteryOfflineSub;

  /// No description provided for @goblinMysteryBoardTab.
  ///
  /// In en, this message translates to:
  /// **'Mystery Board ({count})'**
  String goblinMysteryBoardTab(int count);

  /// No description provided for @goblinGossipTab.
  ///
  /// In en, this message translates to:
  /// **'Goblin Gossip ({count})'**
  String goblinGossipTab(int count);

  /// No description provided for @profilePublicProfilesTitle.
  ///
  /// In en, this message translates to:
  /// **'Public Profiles'**
  String get profilePublicProfilesTitle;

  /// No description provided for @profilePublicProfilesDisabled.
  ///
  /// In en, this message translates to:
  /// **'Public Profiles Disabled'**
  String get profilePublicProfilesDisabled;

  /// No description provided for @profilePublicProfilesDisabledMsg.
  ///
  /// In en, this message translates to:
  /// **'Public user profiles have been temporarily turned off by an administrator.'**
  String get profilePublicProfilesDisabledMsg;

  /// No description provided for @profileTabPosts.
  ///
  /// In en, this message translates to:
  /// **'Posts'**
  String get profileTabPosts;

  /// No description provided for @profileTabReplies.
  ///
  /// In en, this message translates to:
  /// **'Replies'**
  String get profileTabReplies;

  /// No description provided for @profileTabMedia.
  ///
  /// In en, this message translates to:
  /// **'Media'**
  String get profileTabMedia;

  /// No description provided for @profileTabLikes.
  ///
  /// In en, this message translates to:
  /// **'Likes'**
  String get profileTabLikes;

  /// No description provided for @profileTabAnimeLists.
  ///
  /// In en, this message translates to:
  /// **'Anime & Lists'**
  String get profileTabAnimeLists;

  /// No description provided for @voiceActorProfileTitle.
  ///
  /// In en, this message translates to:
  /// **'Voice Actor Profile'**
  String get voiceActorProfileTitle;

  /// No description provided for @voiceActorNoRolesTitle.
  ///
  /// In en, this message translates to:
  /// **'No Recorded Roles'**
  String get voiceActorNoRolesTitle;

  /// No description provided for @voiceActorNoRolesMsg.
  ///
  /// In en, this message translates to:
  /// **'No voiced roles currently cataloged for this artist.'**
  String get voiceActorNoRolesMsg;

  /// No description provided for @onboardingPersonalizeTitle.
  ///
  /// In en, this message translates to:
  /// **'Personalize Your Account'**
  String get onboardingPersonalizeTitle;

  /// No description provided for @onboardingPersonalizeSubtitle.
  ///
  /// In en, this message translates to:
  /// **'Upload a profile photo, pick your handle, and choose your region to finish setting up AniTrack.'**
  String get onboardingPersonalizeSubtitle;

  /// No description provided for @onboardingFinishContinue.
  ///
  /// In en, this message translates to:
  /// **'Finish & Continue'**
  String get onboardingFinishContinue;

  /// No description provided for @onboardingSavingSetup.
  ///
  /// In en, this message translates to:
  /// **'Saving Setup...'**
  String get onboardingSavingSetup;

  /// No description provided for @anilistCompletingSignIn.
  ///
  /// In en, this message translates to:
  /// **'Completing AniList Sign-In'**
  String get anilistCompletingSignIn;

  /// No description provided for @anilistConnectionIssue.
  ///
  /// In en, this message translates to:
  /// **'AniList Connection Issue'**
  String get anilistConnectionIssue;

  /// No description provided for @anilistReturnToSignIn.
  ///
  /// In en, this message translates to:
  /// **'Return to Sign In'**
  String get anilistReturnToSignIn;
}

class _AppLocalizationsDelegate
    extends LocalizationsDelegate<AppLocalizations> {
  const _AppLocalizationsDelegate();

  @override
  Future<AppLocalizations> load(Locale locale) {
    return SynchronousFuture<AppLocalizations>(lookupAppLocalizations(locale));
  }

  @override
  bool isSupported(Locale locale) => <String>[
    'en',
    'es',
    'fr',
    'hi',
    'ja',
    'pt',
  ].contains(locale.languageCode);

  @override
  bool shouldReload(_AppLocalizationsDelegate old) => false;
}

AppLocalizations lookupAppLocalizations(Locale locale) {
  // Lookup logic when language+country codes are specified.
  switch (locale.languageCode) {
    case 'pt':
      {
        switch (locale.countryCode) {
          case 'BR':
            return AppLocalizationsPtBr();
        }
        break;
      }
  }

  // Lookup logic when only language code is specified.
  switch (locale.languageCode) {
    case 'en':
      return AppLocalizationsEn();
    case 'es':
      return AppLocalizationsEs();
    case 'fr':
      return AppLocalizationsFr();
    case 'hi':
      return AppLocalizationsHi();
    case 'ja':
      return AppLocalizationsJa();
    case 'pt':
      return AppLocalizationsPt();
  }

  throw FlutterError(
    'AppLocalizations.delegate failed to load unsupported locale "$locale". This is likely '
    'an issue with the localizations generation tool. Please file an issue '
    'on GitHub with a reproducible sample app and the gen-l10n configuration '
    'that was used.',
  );
}
