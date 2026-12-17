// ignore: unused_import
import 'package:intl/intl.dart' as intl;
import 'app_localizations.dart';

// ignore_for_file: type=lint

/// The translations for French (`fr`).
class AppLocalizationsFr extends AppLocalizations {
  AppLocalizationsFr([String locale = 'fr']) : super(locale);

  @override
  String get appTitle => 'AniTrack';

  @override
  String get navAppSubtitle => 'SUIVI D\'ANIMÉS';

  @override
  String get navDiscover => 'Découvrir';

  @override
  String get navDiscoverTooltip => 'Découvrir et tendances';

  @override
  String get navFeed => 'Actus';

  @override
  String get navFeedTooltip => 'Actualités animé et flux officiel';

  @override
  String get navSocial => 'Social';

  @override
  String get navSocialTooltip => 'Espace communauté et publications';

  @override
  String get navSearch => 'Rechercher';

  @override
  String get navSearchTooltip => 'Explorer l\'univers animé';

  @override
  String get navMyList => 'Ma liste';

  @override
  String get navMyListTooltip => 'Ma liste de suivi';

  @override
  String get navSettings => 'Paramètres';

  @override
  String get navSettingsTooltip => 'Paramètres';

  @override
  String get collapseSidebar => 'Réduire le panneau latéral';

  @override
  String get expandSidebar => 'Développer le panneau latéral';

  @override
  String get switchAppearance => 'Changer l\'apparence';

  @override
  String get lightTheme => 'Thème clair';

  @override
  String get darkTheme => 'Thème sombre';

  @override
  String get backToTop => 'Haut de page';

  @override
  String get pressBackAgainToExit => 'Appuyez à nouveau pour quitter';

  @override
  String get backgroundActivity => 'Activité en arrière-plan...';

  @override
  String get back => 'Retour';

  @override
  String get cancel => 'Annuler';

  @override
  String get confirm => 'Confirmer';

  @override
  String get save => 'Enregistrer';

  @override
  String get close => 'Fermer';

  @override
  String get done => 'Terminé';

  @override
  String get retry => 'Réessayer';

  @override
  String get returnHome => 'Retour à l\'accueil';

  @override
  String get search => 'Rechercher';

  @override
  String get loading => 'Chargement...';

  @override
  String get errorDisplayRenderingException => 'Erreur d\'affichage';

  @override
  String get settingsTitle => 'Paramètres';

  @override
  String get settingsAndPreferences => 'Paramètres et préférences';

  @override
  String get settingsCatAccount => 'Compte et sécurité';

  @override
  String get settingsCatAppearance => 'Apparence et thème';

  @override
  String get settingsCatPlayback => 'Streaming et lecture';

  @override
  String get settingsCatContent => 'Contenu et sécurité';

  @override
  String get settingsCatPrivacy => 'Statistiques et confidentialité';

  @override
  String get settingsCatStorage => 'Données, stockage et sauvegarde';

  @override
  String get settingsCatActivity => 'Activité en arrière-plan';

  @override
  String get settingsCatSystem => 'Système et informations';

  @override
  String get settingsSummaryGuest =>
      'Mode invité · Connectez-vous pour synchroniser';

  @override
  String get settingsSummaryVerified => 'Vérifié';

  @override
  String get settingsSummaryUnverified => 'Non vérifié';

  @override
  String settingsSummaryAccount(String email, String verificationStatus) {
    return '$email · $verificationStatus';
  }

  @override
  String get settingsSummaryModeDark => 'Sombre';

  @override
  String get settingsSummaryModeLight => 'Clair';

  @override
  String get settingsSummaryModeSystem => 'Système';

  @override
  String settingsSummaryAppearance(
    String presetName,
    String modeLabel,
    String fontName,
  ) {
    return '$presetName · Mode $modeLabel · $fontName';
  }

  @override
  String get settingsSummaryAuto => 'Auto';

  @override
  String get settingsSummaryAutoTrailersOn => 'Bandes-annonces auto ACTIVÉES';

  @override
  String get settingsSummaryAutoTrailersOff =>
      'Bandes-annonces auto DÉSACTIVÉES';

  @override
  String settingsSummaryPlayback(String provider, String trailerStatus) {
    return '$provider · $trailerStatus';
  }

  @override
  String get settingsSummarySafeFiltered => 'Mode sécurisé (+18 filtré)';

  @override
  String get settingsSummarySafeUnfiltered => 'Mode sécurisé (non filtré)';

  @override
  String get settingsSummaryPrivacyOn =>
      'Apprentissage personnalisé ACTIF · Profil de goûts';

  @override
  String get settingsSummaryPrivacyOff => 'Apprentissage en pause · Mode privé';

  @override
  String get settingsSummaryStorage => 'Sync cloud · Cache et sauvegarde JSON';

  @override
  String settingsSummaryActivityRunning(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count tâches en arrière-plan en cours',
      one: '1 tâche en arrière-plan en cours',
    );
    return '$_temp0';
  }

  @override
  String get settingsSummaryActivityIdle => 'Tous les services sont à jour';

  @override
  String settingsSummarySystem(String version) {
    return 'v$version · Licences et mentions légales';
  }

  @override
  String get appearanceThemeMode => 'Mode du thème';

  @override
  String get appearanceThemeModeDarkDesc =>
      'Mode sombre (ardoise animé esthétique)';

  @override
  String get appearanceThemeModeLightDesc => 'Mode clair (épuré et net)';

  @override
  String get appearanceThemeModeSystemDesc => 'Suivre les paramètres système';

  @override
  String get appearanceChooseThemeMode => 'Choisir le mode du thème';

  @override
  String get appearanceDarkMode => 'Mode sombre';

  @override
  String get appearanceDarkModeSub => 'Esthétique ardoise profonde';

  @override
  String get appearanceLightMode => 'Mode clair';

  @override
  String get appearanceLightModeSub => 'Style lumineux et net';

  @override
  String get appearanceSystemDefault => 'Par défaut du système';

  @override
  String get appearanceSystemDefaultSub => 'Suit l\'apparence du système';

  @override
  String get appearanceAccentPreset => 'Couleur d\'accentuation';

  @override
  String get appearanceOledTitle => 'Mode noir pur OLED';

  @override
  String get appearanceOledSub =>
      'Noir absolu (#000000) pour écrans OLED et contraste infini';

  @override
  String get appearanceGlassmorphismTitle => 'Glassmorphisme givré';

  @override
  String get appearanceGlassmorphismSub =>
      'Cartes translucides sans bordures avec lueur ambiante douce et flou';

  @override
  String get appearanceTypographyTitle => 'Typographie et police';

  @override
  String get appearanceTypographyDialogTitle => 'Choisir la typographie';

  @override
  String get appearanceTypographyDialogSub =>
      'Sélectionnez la police pour les titres, textes et libellés';

  @override
  String get appearanceFontSizeTitle => 'Taille du texte et de la police';

  @override
  String get appearanceFontSizeSub =>
      'Ajustez l\'échelle du texte dans les cartes, menus et détails';

  @override
  String get appearanceFontSizeReset => 'Réinitialiser';

  @override
  String get appearanceAppLanguageTitle => 'Langue de l\'application';

  @override
  String get appearanceAppLanguageDialogTitle =>
      'Choisir la langue de l\'application';

  @override
  String get appearanceAppLanguageDialogSub =>
      'Définit la langue des menus, libellés et de la navigation';

  @override
  String get appearanceAppLanguageSystem => 'Par défaut du système';

  @override
  String appearanceAppLanguageSystemSub(String resolvedName) {
    return 'Suivre la langue de l\'appareil ($resolvedName)';
  }

  @override
  String appearanceLanguageApplied(String languageName) {
    return 'Langue changée en $languageName';
  }

  @override
  String get appearanceTitleLanguageTitle => 'Langue préférée des titres';

  @override
  String get appearanceTitleLanguageDialogTitle =>
      'Langue d\'affichage des titres';

  @override
  String get appearanceTitleLanguageRomaji => 'Romaji';

  @override
  String get appearanceTitleLanguageRomajiDesc =>
      'Romaji (ex. Sousou no Frieren)';

  @override
  String get appearanceTitleLanguageEnglish => 'Anglais';

  @override
  String get appearanceTitleLanguageEnglishDesc =>
      'Anglais (ex. Frieren: Beyond Journey\'s End)';

  @override
  String get appearanceTitleLanguageNative => 'Japonais natif';

  @override
  String get appearanceTitleLanguageNativeDesc =>
      'Japonais natif (ex. 葬送のフリーレン)';

  @override
  String get appearanceLivePreviewTitle => 'Aperçu du thème et de la police';

  @override
  String appearanceLivePreviewSampleMeta(String genres, String episodes) {
    return '$genres · $episodes';
  }

  @override
  String episodeCount(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count épisodes',
      one: '1 épisode',
    );
    return '$_temp0';
  }

  @override
  String get statusReleasing => 'En cours';

  @override
  String get statusFinished => 'Terminé';

  @override
  String get statusNotYetReleased => 'À venir';

  @override
  String get statusCancelled => 'Annulé';

  @override
  String get statusHiatus => 'En pause';

  @override
  String get formatTv => 'TV';

  @override
  String get formatTvShort => 'Format court TV';

  @override
  String get formatMovie => 'Film';

  @override
  String get formatSpecial => 'Spécial';

  @override
  String get formatOva => 'OAV';

  @override
  String get formatOna => 'ONA';

  @override
  String get formatMusic => 'Musique';

  @override
  String get seasonSpring => 'Printemps';

  @override
  String get seasonSummer => 'Été';

  @override
  String get seasonFall => 'Automne';

  @override
  String get seasonWinter => 'Hiver';

  @override
  String get watchlistWatching => 'En cours';

  @override
  String get watchlistCompleted => 'Terminé';

  @override
  String get watchlistPlanToWatch => 'À voir';

  @override
  String get watchlistPaused => 'En pause';

  @override
  String get watchlistDropped => 'Abandonné';

  @override
  String get genreAction => 'Action';

  @override
  String get genreAdventure => 'Aventure';

  @override
  String get genreComedy => 'Comédie';

  @override
  String get genreDrama => 'Drame';

  @override
  String get genreEcchi => 'Ecchi';

  @override
  String get genreFantasy => 'Fantaisie';

  @override
  String get genreHorror => 'Horreur';

  @override
  String get genreMahouShoujo => 'Magical Girl';

  @override
  String get genreMecha => 'Mecha';

  @override
  String get genreMusic => 'Musique';

  @override
  String get genreMystery => 'Mystère';

  @override
  String get genrePsychological => 'Psychologique';

  @override
  String get genreRomance => 'Romance';

  @override
  String get genreSciFi => 'Science-fiction';

  @override
  String get genreSliceOfLife => 'Tranche de vie';

  @override
  String get genreSports => 'Sport';

  @override
  String get genreSupernatural => 'Surnaturel';

  @override
  String get genreThriller => 'Thriller';

  @override
  String epsShort(int count) {
    return '$count ép.';
  }

  @override
  String get quickPeek => 'Aperçu rapide';

  @override
  String get releaseTagInProduction => 'En production';

  @override
  String get releaseTagJustAnnounced => 'Tout juste annoncé';

  @override
  String get tryAgain => 'Réessayer';

  @override
  String get reportIssue => 'Signaler un problème';

  @override
  String hoursShort(String hours) {
    return '$hours h';
  }

  @override
  String get discoverLoadingCatalog => 'Chargement du catalogue d\'animés...';

  @override
  String get discoverSearchTooltip => 'Rechercher un animé';

  @override
  String get discoverWeeklySchedule => 'Programme hebdomadaire';

  @override
  String get discoverWeeklyScheduleSub =>
      'Suivez les simulcasts, comptes à rebours et épisodes du jour';

  @override
  String get discoverOpenCalendar => 'Ouvrir le calendrier';

  @override
  String get discoverUpcomingAnime => 'Animés à venir';

  @override
  String get discoverTournaments => 'Tournois';

  @override
  String get discoverTierListStudio => 'Studio Tier List';

  @override
  String get discoverVersusCompare => 'Comparateur Versus';

  @override
  String get discoverVibeSearch => 'Recherche par ambiance';

  @override
  String get discoverWatchParty => 'Watch Party';

  @override
  String get discoverSeeAll => 'Tout voir';

  @override
  String get discoverNoAnimeFound => 'Aucun animé trouvé';

  @override
  String get discoverPicksTonight => 'Sélection de ce soir';

  @override
  String get discoverPickedForYou => 'Sélectionné pour vous · Goûts appris';

  @override
  String discoverSignalsCount(int count) {
    return '$count signaux';
  }

  @override
  String get discoverTrendingNow => 'Tendances du moment';

  @override
  String get discoverTrendingAnime => 'Animés tendance';

  @override
  String get discoverFall2024Popular => 'Populaires automne 2024';

  @override
  String get discoverFall2024Anime => 'Animés automne 2024';

  @override
  String get discoverTopActionAdventure => 'Meilleurs action & aventure';

  @override
  String get discoverActionAdventure => 'Action & aventure';

  @override
  String get discoverRomanceDramaHits => 'Succès romance & drame';

  @override
  String get discoverRomanceDrama => 'Romance & drame';

  @override
  String get discoverAllTimeMasterpieces => 'Chefs-d\'œuvre de tous les temps';

  @override
  String get discoverSliceOfLifeRelaxing => 'Tranche de vie & détente';

  @override
  String get discoverSliceOfLifeAnime => 'Animés tranche de vie';

  @override
  String get discoverPsychologicalMindGames => 'Psychologique & jeux d\'esprit';

  @override
  String get discoverPsychologicalAnime => 'Animés psychologiques';

  @override
  String get discoverSciFiCyberpunk => 'Science-fiction & cyberpunk';

  @override
  String get discoverSciFiAnime => 'Animés de science-fiction';

  @override
  String get watchlistTitle => 'Ma liste de suivi';

  @override
  String get watchlistCloseSearch => 'Fermer la recherche';

  @override
  String get watchlistFilterTooltip => 'Filtrer dans la liste';

  @override
  String get watchlistSignIn => 'Se connecter';

  @override
  String get watchlistRefresh => 'Actualiser';

  @override
  String get watchlistStatTotal => 'Total';

  @override
  String get watchlistStatEpisodes => 'Épisodes';

  @override
  String get watchlistStatHours => 'Heures';

  @override
  String get watchlistStatRating => 'Note';

  @override
  String get watchlistFilterHint => 'Filtrer la liste par titre...';

  @override
  String watchlistEmptyTitle(String statusLabel) {
    return 'Aucun animé dans $statusLabel';
  }

  @override
  String get watchlistEmptyGuest =>
      'Connectez-vous pour synchroniser et gérer votre liste sur tous vos appareils.';

  @override
  String get watchlistEmptyAuth =>
      'Ajoutez des titres depuis Découvrir, Rechercher ou la sélection ci-dessous.';

  @override
  String get watchlistSignInNow => 'Se connecter';

  @override
  String get watchlistInspirationHeader =>
      'Besoin d\'inspiration ? Animés tendance';

  @override
  String get watchlistExploreMore => 'Explorer plus';

  @override
  String get watchlistWatchAction => 'Regarder';

  @override
  String get watchlistAddAction => 'Ajouter';

  @override
  String watchlistAddedToast(String title, String statusLabel) {
    return '\"$title\" ajouté à $statusLabel';
  }

  @override
  String watchlistAddFailedToast(String title, String statusLabel) {
    return 'Impossible d\'ajouter \"$title\" à $statusLabel';
  }

  @override
  String get watchlistSignInToSaveToast =>
      'Connectez-vous pour enregistrer des animés dans votre liste cloud';

  @override
  String get searchInputHint => 'Rechercher par titre, tag, genre...';

  @override
  String get searchClearTooltip => 'Effacer la recherche';

  @override
  String get searchFilteredLabel => 'Filtré';

  @override
  String get searchFiltersLabel => 'Filtres';

  @override
  String get searchFilterModalTitle => 'Filtrer et trier les animés';

  @override
  String get searchResetAll => 'Tout réinitialiser';

  @override
  String get searchSortOrder => 'Ordre de tri';

  @override
  String get searchSortPopularity => 'Popularité';

  @override
  String get searchSortScore => 'Meilleure note';

  @override
  String get searchSortTrending => 'Tendances';

  @override
  String get searchSortYear => 'Année de sortie';

  @override
  String get searchSortTitle => 'Titre (A-Z)';

  @override
  String get searchGenresLabel => 'Genres';

  @override
  String searchSelectedCount(int count) {
    return '$count sélectionné(s)';
  }

  @override
  String get searchTropesTagsLabel => 'Thèmes & tags';

  @override
  String get searchFormatLabel => 'Format';

  @override
  String get searchStatusLabel => 'Statut';

  @override
  String get searchSeasonLabel => 'Saison';

  @override
  String get searchMinScoreLabel => 'Note minimale';

  @override
  String get searchScoreAny => 'Tous';

  @override
  String get searchApplyFilters => 'Appliquer les filtres';

  @override
  String get searchNoMatchesTitle => 'Aucun animé correspondant';

  @override
  String searchNoMatchesMessage(String query) {
    return 'Aucun résultat pour \"$query\". Essayez d\'autres filtres ou mots-clés.';
  }

  @override
  String searchFoundResults(int total, String query) {
    return '$total résultats trouvés pour \"$query\"';
  }

  @override
  String searchShowingFiltered(int total) {
    return 'Affichage de $total animés filtrés';
  }

  @override
  String get searchClearFilters => 'Effacer les filtres';

  @override
  String get searchClearAll => 'Tout effacer';

  @override
  String get searchLoadingMore => 'Chargement de plus d\'animés...';

  @override
  String searchAllLoaded(int count) {
    return 'Tous les résultats chargés ($count titres)';
  }

  @override
  String get searchChipAll => 'Tous';

  @override
  String get searchChipTvSeries => 'Séries TV';

  @override
  String get searchChipMovies => 'Films';

  @override
  String get searchChipTopAiring => 'En cours';

  @override
  String get searchChipCompleted => 'Terminés';

  @override
  String get searchRecentSearches => 'Recherches récentes';

  @override
  String get searchTrendingSearches => 'Recherches tendance';

  @override
  String get searchExploreByGenre => 'Explorer par genre';

  @override
  String searchCategoriesCount(int count) {
    return '$count catégories';
  }

  @override
  String get searchExploreByTropeTag => 'Explorer par thème & tag';

  @override
  String get searchPopularRightNow => 'Populaires en ce moment';

  @override
  String searchFilterPrefixGenre(String value) {
    return 'Genre : $value';
  }

  @override
  String searchFilterPrefixTag(String value) {
    return 'Tag : $value';
  }

  @override
  String searchFilterPrefixFormat(String value) {
    return 'Format : $value';
  }

  @override
  String searchFilterPrefixStatus(String value) {
    return 'Statut : $value';
  }

  @override
  String searchFilterPrefixSeason(String value) {
    return 'Saison : $value';
  }

  @override
  String searchFilterPrefixSort(String value) {
    return 'Tri : $value';
  }

  @override
  String searchFilterPrefixMin(int percent) {
    return 'Min : $percent%';
  }

  @override
  String get authSignIn => 'Se connecter';

  @override
  String get authSignedInSuccess => 'Connexion réussie';

  @override
  String authWelcomeBack(String appName) {
    return 'Bon retour sur $appName';
  }

  @override
  String get authLoginSubtitle =>
      'Suivez vos animés et synchronisez votre progression sur tous vos appareils.';

  @override
  String get authEmailAddress => 'Adresse e-mail';

  @override
  String get authEmailRequired => 'Veuillez saisir votre e-mail';

  @override
  String get authEmailInvalid => 'Saisissez une adresse e-mail valide';

  @override
  String get authPassword => 'Mot de passe';

  @override
  String get authPasswordHint => 'Saisissez votre mot de passe';

  @override
  String get authPasswordRequired => 'Veuillez saisir votre mot de passe';

  @override
  String get authForgotPassword => 'Mot de passe oublié ?';

  @override
  String get authNoAccount => 'Pas encore de compte ?';

  @override
  String get authCreateAccount => 'Créer un compte';

  @override
  String authJoinApp(String appName) {
    return 'Rejoindre $appName';
  }

  @override
  String get authRegisterSubtitle =>
      'Suivez, découvrez et organisez votre parcours animé.';

  @override
  String get authUsername => 'Nom d\'utilisateur';

  @override
  String get authUsernameMinLength =>
      'Le nom d\'utilisateur doit contenir au moins 3 caractères';

  @override
  String get authUsernameInvalidChars => '3 à 50 caractères sans espaces';

  @override
  String get authUsernameTaken =>
      'Ce nom d\'utilisateur est déjà pris. Veuillez en choisir un autre.';

  @override
  String get authEmailRegistered =>
      'Cet e-mail est déjà enregistré. Veuillez vous connecter.';

  @override
  String get authAccountCreated =>
      'Compte créé ! Saisissez le code de vérification envoyé par e-mail.';

  @override
  String get authPasswordMinHint => 'Min. 8 caractères';

  @override
  String get authPasswordMinLength =>
      'Le mot de passe doit contenir au moins 8 caractères';

  @override
  String get authTermsNotice =>
      'En créant un compte, vous acceptez les Conditions d\'utilisation et la Politique de confidentialité d\'AniTrack.';

  @override
  String get authHaveAccount => 'Vous avez déjà un compte ?';

  @override
  String get scheduleAiringCalendar => 'Calendrier de diffusion';

  @override
  String get scheduleSubtitle =>
      'Programme simulcast et comptes à rebours en direct';

  @override
  String get scheduleRefreshTooltip => 'Actualiser le calendrier';

  @override
  String scheduleAiredMinutesAgo(int minutes) {
    return 'Diffusé il y a ${minutes}m';
  }

  @override
  String scheduleAiredHoursAgo(int hours, int minutes) {
    return 'Diffusé il y a ${hours}h ${minutes}m';
  }

  @override
  String get scheduleAired => 'Diffusé';

  @override
  String scheduleInDaysHours(int days, int hours) {
    return 'Dans ${days}j ${hours}h';
  }

  @override
  String scheduleInHoursMinutes(int hours, int minutes) {
    return 'Dans ${hours}h ${minutes}m';
  }

  @override
  String scheduleInMinutes(int minutes) {
    return 'Dans ${minutes}m';
  }

  @override
  String get scheduleAiringNow => 'En cours de diffusion !';

  @override
  String get upcomingTitle => 'Animés à venir';

  @override
  String get upcomingLoading =>
      'Recherche des animés à venir et dates de sortie...';

  @override
  String get upcomingLoadError =>
      'Impossible de charger les animés à venir. Vérifiez votre connexion.';

  @override
  String upcomingTitlesCount(int count) {
    return '$count titres';
  }

  @override
  String get upcomingRefreshTooltip => 'Actualiser les sorties à venir';

  @override
  String get upcomingSubtitle =>
      'Suivez les années de sortie prévues, l\'avancement des studios et les nouvelles annonces.';

  @override
  String get upcomingFilterAll => 'Tous';

  @override
  String get upcomingFilterScheduled => 'Programmés';

  @override
  String get upcomingFilterInProduction => 'En production';

  @override
  String get upcomingFilterJustAnnounced => 'Tout juste annoncés';

  @override
  String get upcomingFilterMovies => 'Films';

  @override
  String get goBack => 'Retour';

  @override
  String get scheduleToday => 'Aujourd\'hui';

  @override
  String get scheduleYesterday => 'Hier';

  @override
  String get scheduleTomorrow => 'Demain';

  @override
  String get scheduleNoBroadcastsTitle =>
      'Aucune diffusion prévue pour ce jour';

  @override
  String get scheduleNoBroadcastsMsg =>
      'Consultez les jours voisins ou revenez lors des lancements saisonniers.';

  @override
  String epShort(int episode) {
    return 'Ép. $episode';
  }

  @override
  String upcomingNoTitlesForFilter(String filter) {
    return 'Aucun titre trouvé pour « $filter »';
  }

  @override
  String get upcomingViewAll => 'Voir tous les animés à venir';

  @override
  String get upcomingViewAllShort => 'Tout voir';

  @override
  String get upcomingBackToHome => 'Retour à l\'accueil À venir';

  @override
  String get quickPeekCloseTooltip => 'Fermer l\'aperçu';

  @override
  String get quickPeekScore => 'Note';

  @override
  String get quickPeekRating => 'Classement';

  @override
  String get quickPeekMatch => 'Affinité';

  @override
  String get quickPeekTrailer => 'Bande-annonce';

  @override
  String get quickPeekFullDetails => 'Tous les détails';

  @override
  String get quickPeekStartWatching => 'Commencer';

  @override
  String get quickPeekDecrementEp => 'Diminuer l\'épisode';

  @override
  String get quickPeekIncrementEp => 'Incrémenter l\'épisode';

  @override
  String quickPeekEpisodeRecorded(int episode) {
    return 'Épisode $episode enregistré';
  }

  @override
  String get quickPeekSignInPrompt =>
      'Connectez-vous pour ajouter des animés à votre liste';

  @override
  String quickPeekAddedTo(String statusLabel) {
    return 'Ajouté à $statusLabel';
  }

  @override
  String get quickPeekUpdateFailed => 'Impossible de mettre à jour la liste';

  @override
  String get playbackPreferredProvider => 'Plateforme de streaming préférée';

  @override
  String playbackDefaultOn(String site) {
    return 'Lecture par défaut sur $site';
  }

  @override
  String get playbackAutoTrailersTitle =>
      'Ouvrir les bandes-annonces dans un lecteur externe';

  @override
  String get playbackAutoTrailersSub =>
      'Lance les bandes-annonces officielles sur YouTube ou votre navigateur';

  @override
  String get contentFilter18PlusTitle => 'Filtrer le contenu adulte 18+';

  @override
  String get contentFilter18PlusSub =>
      'Masque les titres matures et 18+ dans Découvrir, Rechercher et Catalogue (Mode sécurisé)';

  @override
  String get contentFilter18PlusEnabledToast =>
      'Filtre 18+ activé (Mode sécurisé)';

  @override
  String get contentFilter18PlusDisabledToast =>
      'Filtre 18+ désactivé (Tous les titres visibles)';

  @override
  String get contentSafeModeNotice =>
      'AniTrack masque automatiquement les métadonnées explicites en Mode sécurisé. Désactivez uniquement pour voir tout le catalogue.';

  @override
  String get privacyLearningTitle => 'Apprentissage personnalisé';

  @override
  String get privacyLearningSub =>
      'Apprend de vos recherches et habitudes pour améliorer les recommandations';

  @override
  String get privacyLearningEnabledToast => 'Apprentissage activé';

  @override
  String get privacyLearningPausedToast =>
      'Apprentissage en pause — aucun signal enregistré';

  @override
  String get privacyTasteInsightsTitle =>
      'Comportement appris et profil de goûts';

  @override
  String get privacyTasteInsightsEmpty =>
      'Appuyez pour voir votre analyse d\'activité et archétype';

  @override
  String privacyTasteInsightsSummary(int count, String archetype) {
    return '$count signaux · Archétype : $archetype';
  }

  @override
  String privacyTopLearned(String genres) {
    return 'Genres principaux : $genres';
  }

  @override
  String get privacyClearHistoryTitle =>
      'Effacer l\'historique d\'apprentissage';

  @override
  String get privacyClearHistorySub =>
      'Supprime les événements enregistrés et réinitialise les recommandations';

  @override
  String get privacyClearHistoryDialogTitle =>
      'Effacer l\'historique d\'apprentissage ?';

  @override
  String get privacyClearHistoryDialogMsg =>
      'Supprimer tous les événements enregistrés et réinitialiser votre profil ?';

  @override
  String get privacyClearHistoryConfirm => 'Effacer';

  @override
  String get privacyClearHistorySuccess => 'Historique effacé';

  @override
  String get accountGuestMode => 'Mode invité';

  @override
  String get accountGuestSubtitle =>
      'Connectez-vous pour synchroniser votre liste, vos notes et vos préférences.';

  @override
  String get accountResetPassword => 'Réinitialiser le mot de passe';

  @override
  String get accountResetPasswordSub =>
      'Récupérer l\'accès à un compte AniTrack existant';

  @override
  String get accountEmailVerified => 'E-mail vérifié';

  @override
  String get accountEmailUnverified => 'E-mail non vérifié';

  @override
  String get accountEmailVerifiedSub =>
      'Votre e-mail est vérifié pour les alertes de sécurité et la récupération.';

  @override
  String get accountEmailUnverifiedSub =>
      'Vérifiez votre e-mail pour activer la récupération complète du compte.';

  @override
  String get accountVerifyNow => 'Vérifier';

  @override
  String get accountChangeResetPassword =>
      'Modifier ou réinitialiser le mot de passe';

  @override
  String get accountChangeResetPasswordSub =>
      'Envoyer un code de réinitialisation à votre e-mail';

  @override
  String get accountSignOut => 'Se déconnecter';

  @override
  String get accountSignOutSub => 'Terminer la session sur cet appareil';

  @override
  String get accountSignedOutToast => 'Déconnexion réussie';

  @override
  String get storageImportTitle => 'Importer la liste d\'animés';

  @override
  String get storageImportSub =>
      'Collez une sauvegarde JSON exportée ou une liste formatée';

  @override
  String get storagePasteClipboard => 'Coller depuis le presse-papiers';

  @override
  String get storageImportItems => 'Importer';

  @override
  String get storagePasteJsonFirst =>
      'Veuillez d\'abord coller les données JSON';

  @override
  String get storageNoValidItems => 'Aucun élément valide trouvé dans le JSON';

  @override
  String storageImportingCount(int count) {
    return 'Importation de $count éléments dans votre liste...';
  }

  @override
  String storageImportedCount(int count) {
    return '$count entrées importées avec succès';
  }

  @override
  String storageInvalidJson(String error) {
    return 'Format JSON invalide : $error';
  }

  @override
  String get storageForceSyncTitle =>
      'Forcer la synchronisation (catalogue, paramètres, liste)';

  @override
  String get storageSyncGuestSub =>
      'Enregistré localement · connectez-vous pour synchroniser';

  @override
  String get storageSyncingSub =>
      'Synchronisation des préférences et des données...';

  @override
  String get storagePendingSyncSub =>
      'Modifications locales en attente de synchronisation';

  @override
  String get storageSyncedSub =>
      'Paramètres et liste synchronisés avec le cloud';

  @override
  String get storageRefreshedSuccess => 'Actualisé avec succès';

  @override
  String get storageClearCacheTitle =>
      'Vider le cache hors ligne d\'images et de détails';

  @override
  String get storageClearCacheSub =>
      'Libère de l\'espace disque sans supprimer votre liste';

  @override
  String get storageClearButton => 'Vider';

  @override
  String get storageCacheCleared => 'Cache hors ligne vidé avec succès';

  @override
  String get storageExportWatchlistTitle => 'Exporter la liste en JSON';

  @override
  String get storageExportWatchlistSub =>
      'Sauvegardez vos données dans le presse-papiers';

  @override
  String storageExportedCount(int count) {
    return '$count éléments exportés dans le presse-papiers';
  }

  @override
  String get storageImportWatchlistTitle => 'Importer une liste depuis JSON';

  @override
  String get storageImportWatchlistSub =>
      'Restaurez ou migrez votre liste depuis une sauvegarde JSON';

  @override
  String get storageExportGdprTitle =>
      'Exporter l\'archive de données personnelles (RGPD)';

  @override
  String get storageExportGdprSub =>
      'Téléchargez votre profil, vos notes et votre liste en JSON';

  @override
  String get storageGdprCopied => 'Archive de données personnelles copiée';

  @override
  String get systemAdminDashboard => 'Tableau de bord admin';

  @override
  String get systemAdminDashboardSub =>
      'Gérer le catalogue, organiser les rayons et synchroniser';

  @override
  String get systemReportIssue => 'Signaler un problème ou envoyer un avis';

  @override
  String get systemReportIssueSub =>
      'Signalez des bugs, problèmes d\'interface, erreurs ou idées';

  @override
  String get systemPrivacyPolicy => 'Politique de confidentialité';

  @override
  String get systemPrivacyPolicySub =>
      'Comment AniTrack protège et traite vos données';

  @override
  String get systemTerms => 'Conditions d\'utilisation';

  @override
  String get systemTermsSub =>
      'Conditions d\'utilisation, usage loyal et règles de la plateforme';

  @override
  String get systemLicenses => 'Licences open source tierces';

  @override
  String get systemLicensesSub =>
      'Voir les licences pour Flutter, les paquets et frameworks';

  @override
  String get systemAboutTitle => 'À propos d\'AniTrack';

  @override
  String get authResetPasswordTitle => 'Réinitialiser le mot de passe';

  @override
  String get authForgotPasswordHeading => 'Mot de passe oublié';

  @override
  String get authForgotPasswordDesc =>
      'Saisissez votre e-mail enregistré pour recevoir un code à 6 chiffres.';

  @override
  String get authSendResetCode => 'Envoyer le code';

  @override
  String authWaitSeconds(int seconds) {
    return 'Attendre ${seconds}s';
  }

  @override
  String get authBackToSignIn => 'Retour à la connexion';

  @override
  String get authCreateNewPassword => 'Créer un nouveau mot de passe';

  @override
  String authCodeSentTo(String email) {
    return 'Nous avons envoyé un code de vérification à $email.';
  }

  @override
  String get authSixDigitResetCode => 'Code à 6 chiffres';

  @override
  String get authNewPassword => 'Nouveau mot de passe';

  @override
  String get authConfirmPassword => 'Confirmer le mot de passe';

  @override
  String get authPasswordsMismatch => 'Les mots de passe ne correspondent pas';

  @override
  String authResendInSeconds(int seconds) {
    return 'Renvoyer dans ${seconds}s';
  }

  @override
  String get authResendCode => 'Renvoyer le code';

  @override
  String get authChangeEmail => 'Changer d\'e-mail';

  @override
  String get authVerifyEmailTitle => 'Vérifier l\'e-mail';

  @override
  String get authCheckInbox => 'Vérifiez votre boîte de réception';

  @override
  String authEnterSixDigitEmail(String email) {
    return 'Saisissez le code à 6 chiffres envoyé à $email.';
  }

  @override
  String get authEnterSixDigitGeneric =>
      'Saisissez le code à 6 chiffres envoyé par e-mail.';

  @override
  String get authSixDigitVerificationCode =>
      'Code de vérification à 6 chiffres';

  @override
  String get authVerifyLater => 'Vérifier plus tard';

  @override
  String get authEmailVerifiedSuccess => 'E-mail vérifié avec succès';

  @override
  String get authCodeSentToast => 'Code de vérification envoyé à votre e-mail';

  @override
  String get feedTitle => 'Actualités et fil animé';

  @override
  String get feedPublishNews => 'Publier une actu';

  @override
  String get feedPublish => 'Publier';

  @override
  String get feedRefreshTooltip => 'Actualiser le fil';

  @override
  String get feedSearchHint => 'Rechercher des titres, annonces...';

  @override
  String get feedNoPostsTitle => 'Aucune publication trouvée';

  @override
  String get feedEmptySaved =>
      'Enregistrez des articles ou publications pour les retrouver ici.';

  @override
  String get feedEmptyDefault =>
      'Revenez plus tard ou publiez des actualités depuis l\'Admin Studio.';

  @override
  String get socialTitle => 'Communauté sociale';

  @override
  String get socialWritePost => 'Écrire un post';

  @override
  String get socialRefreshTooltip => 'Actualiser la communauté';

  @override
  String get socialSearchHint => 'Rechercher dans la communauté...';

  @override
  String get socialNoDrafts => 'Aucun brouillon enregistré';

  @override
  String get socialStartConversation => 'Lancez la discussion';

  @override
  String get socialFollowingEmpty =>
      'Suivez des créateurs pour personnaliser votre fil.';

  @override
  String get socialDefaultEmpty =>
      'Partagez des critiques, AMVs, galeries ou discussions d\'épisodes !';

  @override
  String get socialOpenStudio => 'Ouvrir le studio de création';

  @override
  String get segmentLatest => 'Récents';

  @override
  String get segmentTrending => 'Tendances';

  @override
  String get segmentFollowing => 'Abonnements';

  @override
  String get segmentSaved => 'Enregistrés';

  @override
  String get segmentDrafts => 'Brouillons';

  @override
  String get paginationPrevious => 'Précédent';

  @override
  String get paginationNext => 'Suivant';

  @override
  String paginationPageOf(int page, int total) {
    return 'Page $page sur $total';
  }

  @override
  String get detailTitle => 'Détails de l\'animé';

  @override
  String get detailBackToDiscover => 'Retour à Découvrir';

  @override
  String get detailRefreshTooltip => 'Actualiser les détails';

  @override
  String get detailReportTooltip => 'Signaler une erreur ou un problème';

  @override
  String get detailWatchlistStatus => 'Statut dans la liste';

  @override
  String get detailAddToWatchlist => 'Ajouter à ma liste';

  @override
  String get detailWatchTrailer => 'Voir la bande-annonce';

  @override
  String get detailUpdateProgressTitle => 'Mettre à jour la progression';

  @override
  String get detailSaveProgress => 'Enregistrer';

  @override
  String get detailSynopsis => 'Synopsis';

  @override
  String get detailReadMore => 'Lire la suite';

  @override
  String get detailShowLess => 'Réduire';

  @override
  String get detailPopularTags => 'Tags populaires';

  @override
  String get detailScreenshots => 'Captures et images';

  @override
  String get detailCharactersCast => 'Personnages et doublage';

  @override
  String detailFullCast(int count) {
    return 'Tout le casting ($count)';
  }

  @override
  String get detailStudio => 'Studio';

  @override
  String get detailPremiered => 'Première';

  @override
  String get detailEpisodes => 'Épisodes';

  @override
  String get detailDuration => 'Durée';

  @override
  String get detailSource => 'Source';

  @override
  String get detailAiredPeriod => 'Diffusion';

  @override
  String get privacyDeleteAccountTitle =>
      'Supprimer le compte et les données personnelles';

  @override
  String get privacyDeleteAccountSub =>
      'Efface définitivement compte, listes, notes et données cloud (RGPD)';

  @override
  String get privacyDeleteConfirmTitle =>
      'Supprimer définitivement le compte ?';

  @override
  String get privacyDeleteConfirmMsg =>
      'Cette action est irréversible. Toutes vos données de profil, listes, notes, commentaires et historique seront effacés définitivement.';

  @override
  String get privacyDeleteConfirmBtn => 'Supprimer définitivement';

  @override
  String get privacyDeleteSuccess =>
      'Compte et données personnelles supprimés avec succès';

  @override
  String get compareMatrixTitle => 'Matrice de comparaison';

  @override
  String get compareSwapSides => 'Inverser les côtés';

  @override
  String get compareRefresh => 'Actualiser la comparaison';

  @override
  String get castNoMatchingCharacters =>
      'Aucun personnage correspondant trouvé';

  @override
  String get episodeNoteRatingLabel => 'Note de l\'épisode :';

  @override
  String get episodeNoteUnrated => 'Non noté';

  @override
  String get episodeNoteSpoilerLabel =>
      'Contient des spoilers majeurs de l\'intrigue';

  @override
  String get episodeNoteSave => 'Enregistrer la note';

  @override
  String get episodeNoteUpdate => 'Mettre à jour la note';

  @override
  String get reportCategoryLabel => 'Catégorie du problème';

  @override
  String get reportTitleLabel => 'Titre';

  @override
  String get reportDetailsLabel => 'Détails et description';

  @override
  String get communityTournamentsTitle => 'Tournois d\'anime';

  @override
  String get communityTierListTitle => 'Studio Tier List';

  @override
  String get communityWatchPartyTitle => 'Salle Watch Party synchronisée';

  @override
  String get communityPostTitle => 'Publication';

  @override
  String get communityEditPostTitle => 'Modifier la publication';

  @override
  String get watchlistEditEntryTitle => 'Modifier l’entrée de liste';

  @override
  String get watchlistEpisodeProgress => 'Progression des épisodes';

  @override
  String get watchlistMyScore => 'Ma note';

  @override
  String get watchlistTotalRewatches => 'Nombre de visionnages';

  @override
  String get watchlistPrivateEntry => 'Entrée privée';

  @override
  String get watchlistPrivateEntrySub =>
      'Masquer du profil public et des fils d’activité';

  @override
  String get watchlistRemove => 'Supprimer';

  @override
  String get watchlistSaving => 'Enregistrement...';

  @override
  String get newEpisodesTitle => 'Nouveaux épisodes sortis';

  @override
  String get newEpisodesToday => 'Aujourd\'hui';

  @override
  String get newEpisodesLast3Days => '3 derniers jours';

  @override
  String get newEpisodesThisWeek => 'Cette semaine';

  @override
  String get goblinListHeaderTag => 'LISTE GOBLIN';

  @override
  String get goblinListSubtitle => 'Recommandations hebdomadaires choisies';

  @override
  String get goblinViewGrid => 'Vue grille';

  @override
  String get goblinViewList => 'Vue liste';

  @override
  String get goblinConspiracyTitle => 'Conspiration Goblin';

  @override
  String get goblinConspiracyBadge => 'JEU D’ENQUÊTE INDICES GOBLIN';

  @override
  String get goblinMysteryOffline => 'Tableau des mystères hors ligne';

  @override
  String get goblinMysteryOfflineSub =>
      'Impossible de charger les indices Goblin maintenant.';

  @override
  String goblinMysteryBoardTab(int count) {
    return 'Enquêtes ($count)';
  }

  @override
  String goblinGossipTab(int count) {
    return 'Potins ($count)';
  }

  @override
  String get profilePublicProfilesTitle => 'Profils publics';

  @override
  String get profilePublicProfilesDisabled => 'Profils publics désactivés';

  @override
  String get profilePublicProfilesDisabledMsg =>
      'Les profils publics ont été temporairement désactivés par un administrateur.';

  @override
  String get profileTabPosts => 'Publications';

  @override
  String get profileTabReplies => 'Réponses';

  @override
  String get profileTabMedia => 'Médias';

  @override
  String get profileTabLikes => 'J’aime';

  @override
  String get profileTabAnimeLists => 'Animes et listes';

  @override
  String get voiceActorProfileTitle => 'Profil du comédien de doublage';

  @override
  String get voiceActorNoRolesTitle => 'Aucun rôle enregistré';

  @override
  String get voiceActorNoRolesMsg =>
      'Aucun rôle doublé n’est encore répertorié pour cet artiste.';

  @override
  String get onboardingPersonalizeTitle => 'Personnalisez votre compte';

  @override
  String get onboardingPersonalizeSubtitle =>
      'Ajoutez une photo de profil, choisissez votre identifiant et sélectionnez votre région pour terminer.';

  @override
  String get onboardingFinishContinue => 'Terminer et continuer';

  @override
  String get onboardingSavingSetup => 'Enregistrement...';

  @override
  String get anilistCompletingSignIn => 'Finalisation de la connexion AniList';

  @override
  String get anilistConnectionIssue => 'Problème de connexion AniList';

  @override
  String get anilistReturnToSignIn => 'Retour à la connexion';
}
