// ignore: unused_import
import 'package:intl/intl.dart' as intl;
import 'app_localizations.dart';

// ignore_for_file: type=lint

/// The translations for Spanish Castilian (`es`).
class AppLocalizationsEs extends AppLocalizations {
  AppLocalizationsEs([String locale = 'es']) : super(locale);

  @override
  String get appTitle => 'AniTrack';

  @override
  String get navAppSubtitle => 'RASTREADOR DE ANIME';

  @override
  String get navDiscover => 'Descubrir';

  @override
  String get navDiscoverTooltip => 'Descubrir y tendencias';

  @override
  String get navFeed => 'Noticias';

  @override
  String get navFeedTooltip => 'Noticias de anime y feed oficial';

  @override
  String get navSocial => 'Comunidad';

  @override
  String get navSocialTooltip => 'Foro de la comunidad y publicaciones';

  @override
  String get navSearch => 'Buscar';

  @override
  String get navSearchTooltip => 'Buscar en el universo anime';

  @override
  String get navMyList => 'Mi lista';

  @override
  String get navMyListTooltip => 'Mi lista de seguimiento';

  @override
  String get navSettings => 'Ajustes';

  @override
  String get navSettingsTooltip => 'Ajustes';

  @override
  String get collapseSidebar => 'Contraer barra lateral';

  @override
  String get expandSidebar => 'Expandir barra lateral';

  @override
  String get switchAppearance => 'Cambiar apariencia';

  @override
  String get lightTheme => 'Tema claro';

  @override
  String get darkTheme => 'Tema oscuro';

  @override
  String get backToTop => 'Volver arriba';

  @override
  String get pressBackAgainToExit => 'Pulsa atrás de nuevo para salir';

  @override
  String get backgroundActivity => 'Actividad en segundo plano...';

  @override
  String get back => 'Atrás';

  @override
  String get cancel => 'Cancelar';

  @override
  String get confirm => 'Confirmar';

  @override
  String get save => 'Guardar';

  @override
  String get close => 'Cerrar';

  @override
  String get done => 'Listo';

  @override
  String get retry => 'Reintentar';

  @override
  String get returnHome => 'Volver al inicio';

  @override
  String get search => 'Buscar';

  @override
  String get loading => 'Cargando...';

  @override
  String get errorDisplayRenderingException =>
      'Error de renderizado de pantalla';

  @override
  String get settingsTitle => 'Ajustes';

  @override
  String get settingsAndPreferences => 'Ajustes y preferencias';

  @override
  String get settingsCatAccount => 'Cuenta y seguridad';

  @override
  String get settingsCatAppearance => 'Apariencia y tema';

  @override
  String get settingsCatPlayback => 'Streaming y reproducción';

  @override
  String get settingsCatContent => 'Contenido y seguridad';

  @override
  String get settingsCatPrivacy => 'Estadísticas y privacidad';

  @override
  String get settingsCatStorage => 'Datos, almacenamiento y respaldo';

  @override
  String get settingsCatActivity => 'Actividad en segundo plano';

  @override
  String get settingsCatSystem => 'Sistema e información';

  @override
  String get settingsSummaryGuest =>
      'Modo invitado · Inicia sesión para sincronizar';

  @override
  String get settingsSummaryVerified => 'Verificada';

  @override
  String get settingsSummaryUnverified => 'Sin verificar';

  @override
  String settingsSummaryAccount(String email, String verificationStatus) {
    return '$email · $verificationStatus';
  }

  @override
  String get settingsSummaryModeDark => 'Oscuro';

  @override
  String get settingsSummaryModeLight => 'Claro';

  @override
  String get settingsSummaryModeSystem => 'Sistema';

  @override
  String settingsSummaryAppearance(
    String presetName,
    String modeLabel,
    String fontName,
  ) {
    return '$presetName · Modo $modeLabel · $fontName';
  }

  @override
  String get settingsSummaryAuto => 'Auto';

  @override
  String get settingsSummaryAutoTrailersOn => 'Tráileres automáticos ACTIVADOS';

  @override
  String get settingsSummaryAutoTrailersOff =>
      'Tráileres automáticos DESACTIVADOS';

  @override
  String settingsSummaryPlayback(String provider, String trailerStatus) {
    return '$provider · $trailerStatus';
  }

  @override
  String get settingsSummarySafeFiltered => 'Modo seguro (+18 filtrado)';

  @override
  String get settingsSummarySafeUnfiltered => 'Modo seguro (sin filtros)';

  @override
  String get settingsSummaryPrivacyOn =>
      'Aprendizaje personalizado ACTIVO · Perfil de gustos';

  @override
  String get settingsSummaryPrivacyOff => 'Aprendizaje en pausa · Modo privado';

  @override
  String get settingsSummaryStorage =>
      'Sincronización en la nube · Caché y copia JSON';

  @override
  String settingsSummaryActivityRunning(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count tareas en segundo plano ejecutándose',
      one: '1 tarea en segundo plano ejecutándose',
    );
    return '$_temp0';
  }

  @override
  String get settingsSummaryActivityIdle => 'Todos los servicios al día';

  @override
  String settingsSummarySystem(String version) {
    return 'v$version · Licencias y aviso legal';
  }

  @override
  String get appearanceThemeMode => 'Modo de tema';

  @override
  String get appearanceThemeModeDarkDesc =>
      'Modo oscuro (pizarra anime estética)';

  @override
  String get appearanceThemeModeLightDesc => 'Modo claro (limpio y nítido)';

  @override
  String get appearanceThemeModeSystemDesc =>
      'Seguir configuración del sistema';

  @override
  String get appearanceChooseThemeMode => 'Elegir modo de tema';

  @override
  String get appearanceDarkMode => 'Modo oscuro';

  @override
  String get appearanceDarkModeSub => 'Estética pizarra profunda para anime';

  @override
  String get appearanceLightMode => 'Modo claro';

  @override
  String get appearanceLightModeSub => 'Estilo brillante y limpio';

  @override
  String get appearanceSystemDefault => 'Predeterminado del sistema';

  @override
  String get appearanceSystemDefaultSub =>
      'Sigue la apariencia del sistema operativo';

  @override
  String get appearanceAccentPreset => 'Color de acento';

  @override
  String get appearanceOledTitle => 'Modo negro puro OLED';

  @override
  String get appearanceOledSub =>
      'Negro absoluto (#000000) para pantallas OLED y contraste infinito';

  @override
  String get appearanceGlassmorphismTitle => 'Glassmorfismo esmerilado';

  @override
  String get appearanceGlassmorphismSub =>
      'Tarjetas translúcidas sin bordes con brillo ambiental suave y desenfoque';

  @override
  String get appearanceTypographyTitle => 'Tipografía y fuente';

  @override
  String get appearanceTypographyDialogTitle => 'Elegir tipografía';

  @override
  String get appearanceTypographyDialogSub =>
      'Selecciona la familia tipográfica para títulos, textos y etiquetas';

  @override
  String get appearanceFontSizeTitle => 'Tamaño de texto y fuente';

  @override
  String get appearanceFontSizeSub =>
      'Ajusta la escala de texto en tarjetas, menús y detalles';

  @override
  String get appearanceFontSizeReset => 'Restablecer';

  @override
  String get appearanceAppLanguageTitle => 'Idioma de la aplicación';

  @override
  String get appearanceAppLanguageDialogTitle =>
      'Elegir idioma de la aplicación';

  @override
  String get appearanceAppLanguageDialogSub =>
      'Define el idioma de menús, etiquetas y navegación';

  @override
  String get appearanceAppLanguageSystem => 'Predeterminado del sistema';

  @override
  String appearanceAppLanguageSystemSub(String resolvedName) {
    return 'Seguir el idioma del dispositivo ($resolvedName)';
  }

  @override
  String appearanceLanguageApplied(String languageName) {
    return 'Idioma cambiado a $languageName';
  }

  @override
  String get appearanceTitleLanguageTitle => 'Idioma preferido de títulos';

  @override
  String get appearanceTitleLanguageDialogTitle =>
      'Idioma de visualización de títulos';

  @override
  String get appearanceTitleLanguageRomaji => 'Romaji';

  @override
  String get appearanceTitleLanguageRomajiDesc =>
      'Romaji (ej. Sousou no Frieren)';

  @override
  String get appearanceTitleLanguageEnglish => 'Inglés';

  @override
  String get appearanceTitleLanguageEnglishDesc =>
      'Inglés (ej. Frieren: Beyond Journey\'s End)';

  @override
  String get appearanceTitleLanguageNative => 'Japonés nativo';

  @override
  String get appearanceTitleLanguageNativeDesc =>
      'Japonés nativo (ej. 葬送のフリーレン)';

  @override
  String get appearanceLivePreviewTitle => 'Vista previa de tema y fuente';

  @override
  String appearanceLivePreviewSampleMeta(String genres, String episodes) {
    return '$genres · $episodes';
  }

  @override
  String episodeCount(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count episodios',
      one: '1 episodio',
    );
    return '$_temp0';
  }

  @override
  String get statusReleasing => 'En emisión';

  @override
  String get statusFinished => 'Finalizado';

  @override
  String get statusNotYetReleased => 'Próximamente';

  @override
  String get statusCancelled => 'Cancelado';

  @override
  String get statusHiatus => 'En pausa';

  @override
  String get formatTv => 'TV';

  @override
  String get formatTvShort => 'Corto TV';

  @override
  String get formatMovie => 'Película';

  @override
  String get formatSpecial => 'Especial';

  @override
  String get formatOva => 'OVA';

  @override
  String get formatOna => 'ONA';

  @override
  String get formatMusic => 'Música';

  @override
  String get seasonSpring => 'Primavera';

  @override
  String get seasonSummer => 'Verano';

  @override
  String get seasonFall => 'Otoño';

  @override
  String get seasonWinter => 'Invierno';

  @override
  String get watchlistWatching => 'Viendo';

  @override
  String get watchlistCompleted => 'Completado';

  @override
  String get watchlistPlanToWatch => 'Por ver';

  @override
  String get watchlistPaused => 'En pausa';

  @override
  String get watchlistDropped => 'Abandonado';

  @override
  String get genreAction => 'Acción';

  @override
  String get genreAdventure => 'Aventura';

  @override
  String get genreComedy => 'Comedia';

  @override
  String get genreDrama => 'Drama';

  @override
  String get genreEcchi => 'Ecchi';

  @override
  String get genreFantasy => 'Fantasía';

  @override
  String get genreHorror => 'Terror';

  @override
  String get genreMahouShoujo => 'Chicas mágicas';

  @override
  String get genreMecha => 'Mecha';

  @override
  String get genreMusic => 'Música';

  @override
  String get genreMystery => 'Misterio';

  @override
  String get genrePsychological => 'Psicológico';

  @override
  String get genreRomance => 'Romance';

  @override
  String get genreSciFi => 'Ciencia ficción';

  @override
  String get genreSliceOfLife => 'Recuentos de la vida';

  @override
  String get genreSports => 'Deportes';

  @override
  String get genreSupernatural => 'Sobrenatural';

  @override
  String get genreThriller => 'Suspense';

  @override
  String epsShort(int count) {
    return '$count eps';
  }

  @override
  String get quickPeek => 'Vista rápida';

  @override
  String get releaseTagInProduction => 'En producción';

  @override
  String get releaseTagJustAnnounced => 'Recién anunciado';

  @override
  String get tryAgain => 'Intentar de nuevo';

  @override
  String get reportIssue => 'Reportar problema';

  @override
  String hoursShort(String hours) {
    return '$hours h';
  }

  @override
  String get discoverLoadingCatalog => 'Cargando catálogo de anime...';

  @override
  String get discoverSearchTooltip => 'Buscar anime';

  @override
  String get discoverWeeklySchedule => 'Horario semanal de emisión';

  @override
  String get discoverWeeklyScheduleSub =>
      'Sigue simulcasts, cuentas regresivas y episodios de hoy';

  @override
  String get discoverOpenCalendar => 'Abrir calendario';

  @override
  String get discoverUpcomingAnime => 'Próximos estrenos';

  @override
  String get discoverTournaments => 'Torneos';

  @override
  String get discoverTierListStudio => 'Estudio de Tier List';

  @override
  String get discoverVersusCompare => 'Comparar Versus';

  @override
  String get discoverVibeSearch => 'Búsqueda por vibra';

  @override
  String get discoverWatchParty => 'Sala de visualización';

  @override
  String get discoverSeeAll => 'Ver todo';

  @override
  String get discoverNoAnimeFound => 'No se encontraron animes';

  @override
  String get discoverPicksTonight => 'Destacados para esta noche';

  @override
  String get discoverPickedForYou => 'Elegido para ti · Gusto aprendido';

  @override
  String discoverSignalsCount(int count) {
    return '$count señales';
  }

  @override
  String get discoverTrendingNow => 'Tendencias ahora';

  @override
  String get discoverTrendingAnime => 'Animes en tendencia';

  @override
  String get discoverFall2024Popular => 'Populares de otoño 2024';

  @override
  String get discoverFall2024Anime => 'Animes de otoño 2024';

  @override
  String get discoverTopActionAdventure => 'Mejor acción y aventura';

  @override
  String get discoverActionAdventure => 'Acción y aventura';

  @override
  String get discoverRomanceDramaHits => 'Éxitos de romance y drama';

  @override
  String get discoverRomanceDrama => 'Romance y drama';

  @override
  String get discoverAllTimeMasterpieces =>
      'Obras maestras de todos los tiempos';

  @override
  String get discoverSliceOfLifeRelaxing => 'Recuentos de la vida y relax';

  @override
  String get discoverSliceOfLifeAnime => 'Animes de recuentos de la vida';

  @override
  String get discoverPsychologicalMindGames => 'Psicológico y juegos mentales';

  @override
  String get discoverPsychologicalAnime => 'Animes psicológicos';

  @override
  String get discoverSciFiCyberpunk => 'Ciencia ficción y cyberpunk';

  @override
  String get discoverSciFiAnime => 'Animes de ciencia ficción';

  @override
  String get watchlistTitle => 'Mi lista de seguimiento';

  @override
  String get watchlistCloseSearch => 'Cerrar búsqueda';

  @override
  String get watchlistFilterTooltip => 'Filtrar en la lista';

  @override
  String get watchlistSignIn => 'Iniciar sesión';

  @override
  String get watchlistRefresh => 'Actualizar';

  @override
  String get watchlistStatTotal => 'Total';

  @override
  String get watchlistStatEpisodes => 'Episodios';

  @override
  String get watchlistStatHours => 'Horas';

  @override
  String get watchlistStatRating => 'Nota';

  @override
  String get watchlistFilterHint => 'Filtrar lista actual por título...';

  @override
  String watchlistEmptyTitle(String statusLabel) {
    return 'No hay animes en $statusLabel';
  }

  @override
  String get watchlistEmptyGuest =>
      'Inicia sesión para sincronizar y gestionar tu lista en todos tus dispositivos.';

  @override
  String get watchlistEmptyAuth =>
      'Agrega títulos desde Descubrir, Buscar o la lista de tendencias de abajo.';

  @override
  String get watchlistSignInNow => 'Iniciar sesión ahora';

  @override
  String get watchlistInspirationHeader =>
      '¿Buscas inspiración? Animes en tendencia';

  @override
  String get watchlistExploreMore => 'Explorar más';

  @override
  String get watchlistWatchAction => 'Ver';

  @override
  String get watchlistAddAction => 'Agregar';

  @override
  String watchlistAddedToast(String title, String statusLabel) {
    return 'Se agregó \"$title\" a $statusLabel';
  }

  @override
  String watchlistAddFailedToast(String title, String statusLabel) {
    return 'No se pudo agregar \"$title\" a $statusLabel';
  }

  @override
  String get watchlistSignInToSaveToast =>
      'Inicia sesión para guardar animes en tu lista en la nube';

  @override
  String get searchInputHint => 'Buscar anime por título, etiqueta, género...';

  @override
  String get searchClearTooltip => 'Limpiar búsqueda';

  @override
  String get searchFilteredLabel => 'Filtrado';

  @override
  String get searchFiltersLabel => 'Filtros';

  @override
  String get searchFilterModalTitle => 'Filtrar y ordenar anime';

  @override
  String get searchResetAll => 'Restablecer';

  @override
  String get searchSortOrder => 'Ordenar por';

  @override
  String get searchSortPopularity => 'Popularidad';

  @override
  String get searchSortScore => 'Mayor puntuación';

  @override
  String get searchSortTrending => 'Tendencia';

  @override
  String get searchSortYear => 'Año de estreno';

  @override
  String get searchSortTitle => 'Título (A-Z)';

  @override
  String get searchGenresLabel => 'Géneros';

  @override
  String searchSelectedCount(int count) {
    return '$count seleccionados';
  }

  @override
  String get searchTropesTagsLabel => 'Temas y etiquetas';

  @override
  String get searchFormatLabel => 'Formato';

  @override
  String get searchStatusLabel => 'Estado';

  @override
  String get searchSeasonLabel => 'Temporada';

  @override
  String get searchMinScoreLabel => 'Puntuación mínima';

  @override
  String get searchScoreAny => 'Cualquiera';

  @override
  String get searchApplyFilters => 'Aplicar filtros';

  @override
  String get searchNoMatchesTitle => 'No se encontraron coincidencias';

  @override
  String searchNoMatchesMessage(String query) {
    return 'Sin resultados para \"$query\". Prueba ajustando filtros o palabras clave.';
  }

  @override
  String searchFoundResults(int total, String query) {
    return 'Se encontraron $total resultados para \"$query\"';
  }

  @override
  String searchShowingFiltered(int total) {
    return 'Mostrando $total animes filtrados';
  }

  @override
  String get searchClearFilters => 'Limpiar filtros';

  @override
  String get searchClearAll => 'Borrar todo';

  @override
  String get searchLoadingMore => 'Cargando más animes...';

  @override
  String searchAllLoaded(int count) {
    return 'Todos los resultados cargados ($count títulos)';
  }

  @override
  String get searchChipAll => 'Todo';

  @override
  String get searchChipTvSeries => 'Series TV';

  @override
  String get searchChipMovies => 'Películas';

  @override
  String get searchChipTopAiring => 'En emisión top';

  @override
  String get searchChipCompleted => 'Finalizados';

  @override
  String get searchRecentSearches => 'Búsquedas recientes';

  @override
  String get searchTrendingSearches => 'Búsquedas populares';

  @override
  String get searchExploreByGenre => 'Explorar por género';

  @override
  String searchCategoriesCount(int count) {
    return '$count categorías';
  }

  @override
  String get searchExploreByTropeTag => 'Explorar por tema y etiqueta';

  @override
  String get searchPopularRightNow => 'Populares ahora mismo';

  @override
  String searchFilterPrefixGenre(String value) {
    return 'Género: $value';
  }

  @override
  String searchFilterPrefixTag(String value) {
    return 'Etiqueta: $value';
  }

  @override
  String searchFilterPrefixFormat(String value) {
    return 'Formato: $value';
  }

  @override
  String searchFilterPrefixStatus(String value) {
    return 'Estado: $value';
  }

  @override
  String searchFilterPrefixSeason(String value) {
    return 'Temporada: $value';
  }

  @override
  String searchFilterPrefixSort(String value) {
    return 'Orden: $value';
  }

  @override
  String searchFilterPrefixMin(int percent) {
    return 'Mín: $percent%';
  }

  @override
  String get authSignIn => 'Iniciar sesión';

  @override
  String get authSignedInSuccess => 'Sesión iniciada correctamente';

  @override
  String authWelcomeBack(String appName) {
    return 'Bienvenido de nuevo a $appName';
  }

  @override
  String get authLoginSubtitle =>
      'Registra animes y sincroniza tu progreso en todos tus dispositivos.';

  @override
  String get authEmailAddress => 'Correo electrónico';

  @override
  String get authEmailRequired => 'Por favor ingresa tu correo';

  @override
  String get authEmailInvalid => 'Ingresa un correo electrónico válido';

  @override
  String get authPassword => 'Contraseña';

  @override
  String get authPasswordHint => 'Ingresa tu contraseña';

  @override
  String get authPasswordRequired => 'Por favor ingresa tu contraseña';

  @override
  String get authForgotPassword => '¿Olvidaste tu contraseña?';

  @override
  String get authNoAccount => '¿No tienes una cuenta?';

  @override
  String get authCreateAccount => 'Crear cuenta';

  @override
  String authJoinApp(String appName) {
    return 'Únete a $appName';
  }

  @override
  String get authRegisterSubtitle =>
      'Descubre, registra y organiza tu viaje por el anime.';

  @override
  String get authUsername => 'Nombre de usuario';

  @override
  String get authUsernameMinLength =>
      'El usuario debe tener al menos 3 caracteres';

  @override
  String get authUsernameInvalidChars => 'De 3 a 50 caracteres sin espacios';

  @override
  String get authUsernameTaken =>
      'Este nombre de usuario ya está en uso. Elige otro.';

  @override
  String get authEmailRegistered =>
      'Este correo ya está registrado. Inicia sesión.';

  @override
  String get authAccountCreated =>
      '¡Cuenta creada! Ingresa el código de verificación enviado a tu correo.';

  @override
  String get authPasswordMinHint => 'Mínimo 8 caracteres';

  @override
  String get authPasswordMinLength =>
      'La contraseña debe tener al menos 8 caracteres';

  @override
  String get authTermsNotice =>
      'Al crear una cuenta, aceptas los Términos de servicio y la Política de privacidad de AniTrack.';

  @override
  String get authHaveAccount => '¿Ya tienes una cuenta?';

  @override
  String get scheduleAiringCalendar => 'Calendario de emisión';

  @override
  String get scheduleSubtitle =>
      'Horario simulcast y cuentas regresivas en vivo';

  @override
  String get scheduleRefreshTooltip => 'Actualizar horario';

  @override
  String scheduleAiredMinutesAgo(int minutes) {
    return 'Emitido hace ${minutes}m';
  }

  @override
  String scheduleAiredHoursAgo(int hours, int minutes) {
    return 'Emitido hace ${hours}h ${minutes}m';
  }

  @override
  String get scheduleAired => 'Emitido';

  @override
  String scheduleInDaysHours(int days, int hours) {
    return 'En ${days}d ${hours}h';
  }

  @override
  String scheduleInHoursMinutes(int hours, int minutes) {
    return 'En ${hours}h ${minutes}m';
  }

  @override
  String scheduleInMinutes(int minutes) {
    return 'En ${minutes}m';
  }

  @override
  String get scheduleAiringNow => '¡En emisión ahora!';

  @override
  String get upcomingTitle => 'Próximos estrenos';

  @override
  String get upcomingLoading =>
      'Buscando próximos animes y fechas de estreno...';

  @override
  String get upcomingLoadError =>
      'No se pudieron cargar los próximos estrenos. Revisa tu conexión.';

  @override
  String upcomingTitlesCount(int count) {
    return '$count títulos';
  }

  @override
  String get upcomingRefreshTooltip => 'Actualizar próximos estrenos';

  @override
  String get upcomingSubtitle =>
      'Sigue años de estreno programados, progreso de estudio y nuevos anuncios.';

  @override
  String get upcomingFilterAll => 'Todos';

  @override
  String get upcomingFilterScheduled => 'Programados';

  @override
  String get upcomingFilterInProduction => 'En producción';

  @override
  String get upcomingFilterJustAnnounced => 'Recién anunciados';

  @override
  String get upcomingFilterMovies => 'Películas';

  @override
  String get goBack => 'Volver';

  @override
  String get scheduleToday => 'Hoy';

  @override
  String get scheduleYesterday => 'Ayer';

  @override
  String get scheduleTomorrow => 'Mañana';

  @override
  String get scheduleNoBroadcastsTitle =>
      'No hay emisiones programadas para este día';

  @override
  String get scheduleNoBroadcastsMsg =>
      'Revisa los días cercanos o vuelve durante los estrenos de temporada.';

  @override
  String epShort(int episode) {
    return 'Ep. $episode';
  }

  @override
  String upcomingNoTitlesForFilter(String filter) {
    return 'No se encontraron títulos para \"$filter\"';
  }

  @override
  String get upcomingViewAll => 'Ver todos los próximos';

  @override
  String get upcomingViewAllShort => 'Ver todo';

  @override
  String get upcomingBackToHome => 'Volver a Próximos estrenos';

  @override
  String get quickPeekCloseTooltip => 'Cerrar vista rápida';

  @override
  String get quickPeekScore => 'Puntuación';

  @override
  String get quickPeekRating => 'Calificación';

  @override
  String get quickPeekMatch => 'Afinidad';

  @override
  String get quickPeekTrailer => 'Tráiler';

  @override
  String get quickPeekFullDetails => 'Ver detalles';

  @override
  String get quickPeekStartWatching => 'Empezar a ver';

  @override
  String get quickPeekDecrementEp => 'Disminuir episodio';

  @override
  String get quickPeekIncrementEp => 'Aumentar episodio';

  @override
  String quickPeekEpisodeRecorded(int episode) {
    return 'Episodio $episode registrado';
  }

  @override
  String get quickPeekSignInPrompt =>
      'Inicia sesión para agregar animes a tu lista';

  @override
  String quickPeekAddedTo(String statusLabel) {
    return 'Agregado a $statusLabel';
  }

  @override
  String get quickPeekUpdateFailed => 'No se pudo actualizar la lista';

  @override
  String get playbackPreferredProvider => 'Proveedor de streaming preferido';

  @override
  String playbackDefaultOn(String site) {
    return 'Reproducción predeterminada en $site';
  }

  @override
  String get playbackAutoTrailersTitle =>
      'Abrir tráileres en reproductor externo';

  @override
  String get playbackAutoTrailersSub =>
      'Abre los tráileres oficiales en YouTube o navegador externo';

  @override
  String get contentFilter18PlusTitle => 'Filtrar contenido adulto +18';

  @override
  String get contentFilter18PlusSub =>
      'Oculta títulos +18 en Descubrir, Buscar y Catálogo (Modo seguro)';

  @override
  String get contentFilter18PlusEnabledToast =>
      'Filtro +18 activado (Modo seguro)';

  @override
  String get contentFilter18PlusDisabledToast =>
      'Filtro +18 desactivado (Todos los títulos visibles)';

  @override
  String get contentSafeModeNotice =>
      'AniTrack oculta automáticamente metadatos explícitos en Modo seguro. Desactívalo solo si deseas ver series sin filtro.';

  @override
  String get privacyLearningTitle => 'Aprendizaje personalizado';

  @override
  String get privacyLearningSub =>
      'Aprende de búsquedas y hábitos para mejorar tus recomendaciones';

  @override
  String get privacyLearningEnabledToast => 'Aprendizaje activado';

  @override
  String get privacyLearningPausedToast =>
      'Aprendizaje en pausa — no se registrarán señales';

  @override
  String get privacyTasteInsightsTitle =>
      'Comportamiento aprendido y perfil de gustos';

  @override
  String get privacyTasteInsightsEmpty =>
      'Toca para ver tus estadísticas de actividad y arquetipo';

  @override
  String privacyTasteInsightsSummary(int count, String archetype) {
    return '$count señales · Arquetipo: $archetype';
  }

  @override
  String privacyTopLearned(String genres) {
    return 'Géneros principales: $genres';
  }

  @override
  String get privacyClearHistoryTitle => 'Borrar historial de comportamiento';

  @override
  String get privacyClearHistorySub =>
      'Elimina eventos almacenados y reinicia las recomendaciones';

  @override
  String get privacyClearHistoryDialogTitle =>
      '¿Borrar historial de comportamiento?';

  @override
  String get privacyClearHistoryDialogMsg =>
      '¿Eliminar todos los eventos registrados y reiniciar tu perfil de recomendaciones?';

  @override
  String get privacyClearHistoryConfirm => 'Borrar historial';

  @override
  String get privacyClearHistorySuccess => 'Historial borrado';

  @override
  String get accountGuestMode => 'Modo invitado';

  @override
  String get accountGuestSubtitle =>
      'Inicia sesión para sincronizar tu lista, puntuaciones y preferencias.';

  @override
  String get accountResetPassword => 'Restablecer contraseña';

  @override
  String get accountResetPasswordSub =>
      'Recupera el acceso a una cuenta existente de AniTrack';

  @override
  String get accountEmailVerified => 'Correo verificado';

  @override
  String get accountEmailUnverified => 'Correo sin verificar';

  @override
  String get accountEmailVerifiedSub =>
      'Tu correo está verificado para alertas de seguridad y recuperación.';

  @override
  String get accountEmailUnverifiedSub =>
      'Verifica tu correo para habilitar la recuperación completa de la cuenta.';

  @override
  String get accountVerifyNow => 'Verificar ahora';

  @override
  String get accountChangeResetPassword => 'Cambiar o restablecer contraseña';

  @override
  String get accountChangeResetPasswordSub =>
      'Envía un código de restablecimiento a tu correo registrado';

  @override
  String get accountSignOut => 'Cerrar sesión';

  @override
  String get accountSignOutSub => 'Finalizar sesión actual en este dispositivo';

  @override
  String get accountSignedOutToast => 'Sesión cerrada correctamente';

  @override
  String get storageImportTitle => 'Importar lista de seguimiento';

  @override
  String get storageImportSub =>
      'Pega una copia JSON exportada o una lista formateada';

  @override
  String get storagePasteClipboard => 'Pegar del portapapeles';

  @override
  String get storageImportItems => 'Importar elementos';

  @override
  String get storagePasteJsonFirst => 'Por favor pega datos JSON primero';

  @override
  String get storageNoValidItems =>
      'No se encontraron elementos válidos en el JSON';

  @override
  String storageImportingCount(int count) {
    return 'Importando $count elementos a tu lista local...';
  }

  @override
  String storageImportedCount(int count) {
    return 'Se importaron $count entradas correctamente';
  }

  @override
  String storageInvalidJson(String error) {
    return 'Formato JSON no válido: $error';
  }

  @override
  String get storageForceSyncTitle =>
      'Forzar sincronización de catálogo, ajustes y lista';

  @override
  String get storageSyncGuestSub =>
      'Guardado localmente · inicia sesión para sincronizar';

  @override
  String get storageSyncingSub =>
      'Sincronizando preferencias y datos de la cuenta...';

  @override
  String get storagePendingSyncSub =>
      'Cambios locales esperando sincronización en la nube';

  @override
  String get storageSyncedSub =>
      'Ajustes y lista sincronizados con tu cuenta en la nube';

  @override
  String get storageRefreshedSuccess => 'Actualizado correctamente';

  @override
  String get storageClearCacheTitle =>
      'Borrar caché sin conexión de imágenes y detalles';

  @override
  String get storageClearCacheSub =>
      'Libera espacio local sin borrar tu lista guardada';

  @override
  String get storageClearButton => 'Borrar';

  @override
  String get storageCacheCleared => 'Caché sin conexión borrada correctamente';

  @override
  String get storageExportWatchlistTitle => 'Exportar lista como JSON';

  @override
  String get storageExportWatchlistSub =>
      'Respalda todos tus registros en el portapapeles';

  @override
  String storageExportedCount(int count) {
    return '$count elementos exportados al portapapeles';
  }

  @override
  String get storageImportWatchlistTitle => 'Importar lista desde JSON';

  @override
  String get storageImportWatchlistSub =>
      'Restaura o migra tu lista desde una copia JSON';

  @override
  String get storageExportGdprTitle =>
      'Exportar archivo de datos personales (RGPD)';

  @override
  String get storageExportGdprSub =>
      'Descarga todo tu perfil, notas, reseñas y lista en JSON';

  @override
  String get storageGdprCopied =>
      'Archivo de datos personales copiado al portapapeles';

  @override
  String get systemAdminDashboard => 'Panel de administración';

  @override
  String get systemAdminDashboardSub =>
      'Gestiona el catálogo, organiza secciones y sincroniza datos';

  @override
  String get systemReportIssue => 'Reportar un problema o comentario';

  @override
  String get systemReportIssueSub =>
      'Reporta errores, fallos visuales, datos incorrectos o ideas';

  @override
  String get systemPrivacyPolicy => 'Política de privacidad';

  @override
  String get systemPrivacyPolicySub =>
      'Cómo protege y procesa AniTrack tus datos';

  @override
  String get systemTerms => 'Términos de servicio';

  @override
  String get systemTermsSub =>
      'Condiciones de uso, uso justo y políticas de la plataforma';

  @override
  String get systemLicenses => 'Licencias de código abierto de terceros';

  @override
  String get systemLicensesSub =>
      'Ver licencias de Flutter, paquetes y frameworks';

  @override
  String get systemAboutTitle => 'Acerca de AniTrack';

  @override
  String get authResetPasswordTitle => 'Restablecer contraseña';

  @override
  String get authForgotPasswordHeading => 'Contraseña olvidada';

  @override
  String get authForgotPasswordDesc =>
      'Ingresa tu correo registrado y te enviaremos un código de 6 dígitos.';

  @override
  String get authSendResetCode => 'Enviar código';

  @override
  String authWaitSeconds(int seconds) {
    return 'Espera ${seconds}s';
  }

  @override
  String get authBackToSignIn => 'Volver a iniciar sesión';

  @override
  String get authCreateNewPassword => 'Crear nueva contraseña';

  @override
  String authCodeSentTo(String email) {
    return 'Enviamos un código de verificación a $email.';
  }

  @override
  String get authSixDigitResetCode => 'Código de 6 dígitos';

  @override
  String get authNewPassword => 'Nueva contraseña';

  @override
  String get authConfirmPassword => 'Confirmar contraseña';

  @override
  String get authPasswordsMismatch => 'Las contraseñas no coinciden';

  @override
  String authResendInSeconds(int seconds) {
    return 'Reenviar en ${seconds}s';
  }

  @override
  String get authResendCode => 'Reenviar código';

  @override
  String get authChangeEmail => 'Cambiar correo';

  @override
  String get authVerifyEmailTitle => 'Verificar correo';

  @override
  String get authCheckInbox => 'Revisa tu bandeja';

  @override
  String authEnterSixDigitEmail(String email) {
    return 'Ingresa el código de 6 dígitos enviado a $email.';
  }

  @override
  String get authEnterSixDigitGeneric =>
      'Ingresa el código de 6 dígitos enviado a tu correo.';

  @override
  String get authSixDigitVerificationCode =>
      'Código de verificación de 6 dígitos';

  @override
  String get authVerifyLater => 'Verificar más tarde';

  @override
  String get authEmailVerifiedSuccess => 'Correo verificado correctamente';

  @override
  String get authCodeSentToast => 'Código de verificación enviado a tu correo';

  @override
  String get feedTitle => 'Noticias y feed de anime';

  @override
  String get feedPublishNews => 'Publicar noticia';

  @override
  String get feedPublish => 'Publicar';

  @override
  String get feedRefreshTooltip => 'Actualizar feed';

  @override
  String get feedSearchHint => 'Buscar titulares, anuncios...';

  @override
  String get feedNoPostsTitle => 'No se encontraron publicaciones';

  @override
  String get feedEmptySaved =>
      'Guarda artículos o publicaciones para verlos aquí.';

  @override
  String get feedEmptyDefault =>
      'Vuelve más tarde o publica noticias desde el estudio.';

  @override
  String get socialTitle => 'Comunidad social';

  @override
  String get socialWritePost => 'Escribir publicación';

  @override
  String get socialRefreshTooltip => 'Actualizar comunidad';

  @override
  String get socialSearchHint => 'Buscar publicaciones de la comunidad...';

  @override
  String get socialNoDrafts => 'Aún no hay borradores guardados';

  @override
  String get socialStartConversation => 'Inicia la conversación';

  @override
  String get socialFollowingEmpty =>
      'Sigue a creadores para crear tu feed personalizado.';

  @override
  String get socialDefaultEmpty =>
      'Comparte reseñas, AMVs/tráileres, galerías o debates de episodios.';

  @override
  String get socialOpenStudio => 'Abrir estudio de publicaciones';

  @override
  String get segmentLatest => 'Recientes';

  @override
  String get segmentTrending => 'Tendencias';

  @override
  String get segmentFollowing => 'Siguiendo';

  @override
  String get segmentSaved => 'Guardados';

  @override
  String get segmentDrafts => 'Borradores';

  @override
  String get paginationPrevious => 'Anterior';

  @override
  String get paginationNext => 'Siguiente';

  @override
  String paginationPageOf(int page, int total) {
    return 'Página $page de $total';
  }

  @override
  String get detailTitle => 'Detalles del anime';

  @override
  String get detailBackToDiscover => 'Volver a Descubrir';

  @override
  String get detailRefreshTooltip => 'Actualizar detalles';

  @override
  String get detailReportTooltip => 'Reportar datos incorrectos o problema';

  @override
  String get detailWatchlistStatus => 'Estado en mi lista';

  @override
  String get detailAddToWatchlist => 'Agregar a mi lista';

  @override
  String get detailWatchTrailer => 'Ver tráiler';

  @override
  String get detailUpdateProgressTitle => 'Actualizar progreso de episodios';

  @override
  String get detailSaveProgress => 'Guardar progreso';

  @override
  String get detailSynopsis => 'Sinopsis';

  @override
  String get detailReadMore => 'Leer más';

  @override
  String get detailShowLess => 'Mostrar menos';

  @override
  String get detailPopularTags => 'Etiquetas populares';

  @override
  String get detailScreenshots => 'Capturas e imágenes';

  @override
  String get detailCharactersCast => 'Personajes y reparto de voz';

  @override
  String detailFullCast(int count) {
    return 'Reparto completo ($count)';
  }

  @override
  String get detailStudio => 'Estudio';

  @override
  String get detailPremiered => 'Estreno';

  @override
  String get detailEpisodes => 'Episodios';

  @override
  String get detailDuration => 'Duración';

  @override
  String get detailSource => 'Fuente';

  @override
  String get detailAiredPeriod => 'Período de emisión';

  @override
  String get privacyDeleteAccountTitle => 'Eliminar cuenta y datos personales';

  @override
  String get privacyDeleteAccountSub =>
      'Borra permanentemente tu cuenta, listas, puntuaciones y registros en la nube (GDPR)';

  @override
  String get privacyDeleteConfirmTitle => '¿Eliminar cuenta permanentemente?';

  @override
  String get privacyDeleteConfirmMsg =>
      'Esta acción es irreversible. Todos tus datos de perfil, listas, puntuaciones, notas e historial se eliminarán para siempre.';

  @override
  String get privacyDeleteConfirmBtn => 'Eliminar para siempre';

  @override
  String get privacyDeleteSuccess =>
      'Cuenta y datos personales eliminados correctamente';

  @override
  String get compareMatrixTitle => 'Matriz comparativa';

  @override
  String get compareSwapSides => 'Intercambiar lados';

  @override
  String get compareRefresh => 'Actualizar comparación';

  @override
  String get castNoMatchingCharacters =>
      'No se encontraron personajes coincidentes';

  @override
  String get episodeNoteRatingLabel => 'Puntuación del episodio:';

  @override
  String get episodeNoteUnrated => 'Sin puntuar';

  @override
  String get episodeNoteSpoilerLabel =>
      'Contiene spoilers importantes de la trama';

  @override
  String get episodeNoteSave => 'Guardar nota del episodio';

  @override
  String get episodeNoteUpdate => 'Actualizar nota';

  @override
  String get reportCategoryLabel => 'Categoría del problema';

  @override
  String get reportTitleLabel => 'Título';

  @override
  String get reportDetailsLabel => 'Detalles y descripción';

  @override
  String get communityTournamentsTitle => 'Torneos de anime';

  @override
  String get communityTierListTitle => 'Estudio de Tier List';

  @override
  String get communityWatchPartyTitle => 'Sala de reproducción sincronizada';

  @override
  String get communityPostTitle => 'Publicación';

  @override
  String get communityEditPostTitle => 'Editar publicación';

  @override
  String get watchlistEditEntryTitle => 'Editar entrada de lista';

  @override
  String get watchlistEpisodeProgress => 'Progreso de episodios';

  @override
  String get watchlistMyScore => 'Mi puntuación';

  @override
  String get watchlistTotalRewatches => 'Total de revisionados';

  @override
  String get watchlistPrivateEntry => 'Entrada privada';

  @override
  String get watchlistPrivateEntrySub =>
      'Ocultar del perfil público y feeds de actividad';

  @override
  String get watchlistRemove => 'Eliminar';

  @override
  String get watchlistSaving => 'Guardando...';

  @override
  String get newEpisodesTitle => 'Nuevos episodios estrenados';

  @override
  String get newEpisodesToday => 'Hoy';

  @override
  String get newEpisodesLast3Days => 'Últimos 3 días';

  @override
  String get newEpisodesThisWeek => 'Esta semana';

  @override
  String get goblinListHeaderTag => 'LISTA GOBLIN';

  @override
  String get goblinListSubtitle => 'Recomendaciones semanales seleccionadas';

  @override
  String get goblinViewGrid => 'Vista de cuadrícula';

  @override
  String get goblinViewList => 'Vista de lista';

  @override
  String get goblinConspiracyTitle => 'Conspiración Goblin';

  @override
  String get goblinConspiracyBadge => 'JUEGO DETECTIVE DE PISTAS GOBLIN';

  @override
  String get goblinMysteryOffline => 'Tablero de misterio sin conexión';

  @override
  String get goblinMysteryOfflineSub =>
      'No se pudieron cargar las pistas Goblin ahora.';

  @override
  String goblinMysteryBoardTab(int count) {
    return 'Tablero ($count)';
  }

  @override
  String goblinGossipTab(int count) {
    return 'Rumores ($count)';
  }

  @override
  String get profilePublicProfilesTitle => 'Perfiles públicos';

  @override
  String get profilePublicProfilesDisabled => 'Perfiles públicos desactivados';

  @override
  String get profilePublicProfilesDisabledMsg =>
      'Un administrador desactivó temporalmente los perfiles públicos.';

  @override
  String get profileTabPosts => 'Publicaciones';

  @override
  String get profileTabReplies => 'Respuestas';

  @override
  String get profileTabMedia => 'Multimedia';

  @override
  String get profileTabLikes => 'Me gusta';

  @override
  String get profileTabAnimeLists => 'Anime y listas';

  @override
  String get voiceActorProfileTitle => 'Perfil de actor de voz';

  @override
  String get voiceActorNoRolesTitle => 'Sin papeles registrados';

  @override
  String get voiceActorNoRolesMsg =>
      'Actualmente no hay papeles de voz catalogados para este artista.';

  @override
  String get onboardingPersonalizeTitle => 'Personaliza tu cuenta';

  @override
  String get onboardingPersonalizeSubtitle =>
      'Sube una foto de perfil, elige tu usuario y selecciona tu región para finalizar la configuración.';

  @override
  String get onboardingFinishContinue => 'Finalizar y continuar';

  @override
  String get onboardingSavingSetup => 'Guardando configuración...';

  @override
  String get anilistCompletingSignIn =>
      'Completando inicio de sesión con AniList';

  @override
  String get anilistConnectionIssue => 'Problema de conexión con AniList';

  @override
  String get anilistReturnToSignIn => 'Volver a iniciar sesión';
}
