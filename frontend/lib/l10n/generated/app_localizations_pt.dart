// ignore: unused_import
import 'package:intl/intl.dart' as intl;
import 'app_localizations.dart';

// ignore_for_file: type=lint

/// The translations for Portuguese (`pt`).
class AppLocalizationsPt extends AppLocalizations {
  AppLocalizationsPt([String locale = 'pt']) : super(locale);

  @override
  String get appTitle => 'AniTrack';

  @override
  String get navAppSubtitle => 'RASTREADOR DE ANIME';

  @override
  String get navDiscover => 'Descobrir';

  @override
  String get navDiscoverTooltip => 'Descobrir e em alta';

  @override
  String get navFeed => 'Feed';

  @override
  String get navFeedTooltip => 'Notícias de anime e feed oficial';

  @override
  String get navSocial => 'Social';

  @override
  String get navSocialTooltip => 'Comunidade e publicações';

  @override
  String get navSearch => 'Buscar';

  @override
  String get navSearchTooltip => 'Buscar no universo anime';

  @override
  String get navMyList => 'Minha lista';

  @override
  String get navMyListTooltip => 'Minha lista de animes';

  @override
  String get navSettings => 'Configurações';

  @override
  String get navSettingsTooltip => 'Configurações';

  @override
  String get collapseSidebar => 'Recolher barra lateral';

  @override
  String get expandSidebar => 'Expandir barra lateral';

  @override
  String get switchAppearance => 'Alternar aparência';

  @override
  String get lightTheme => 'Tema claro';

  @override
  String get darkTheme => 'Tema escuro';

  @override
  String get backToTop => 'Voltar ao topo';

  @override
  String get pressBackAgainToExit => 'Pressione voltar novamente para sair';

  @override
  String get backgroundActivity => 'Atividade em segundo plano...';

  @override
  String get back => 'Voltar';

  @override
  String get cancel => 'Cancelar';

  @override
  String get confirm => 'Confirmar';

  @override
  String get save => 'Salvar';

  @override
  String get close => 'Fechar';

  @override
  String get done => 'Concluído';

  @override
  String get retry => 'Tentar novamente';

  @override
  String get returnHome => 'Voltar ao início';

  @override
  String get search => 'Buscar';

  @override
  String get loading => 'Carregando...';

  @override
  String get errorDisplayRenderingException => 'Erro de renderização da tela';

  @override
  String get settingsTitle => 'Configurações';

  @override
  String get settingsAndPreferences => 'Configurações e preferências';

  @override
  String get settingsCatAccount => 'Conta e segurança';

  @override
  String get settingsCatAppearance => 'Aparência e tema';

  @override
  String get settingsCatPlayback => 'Streaming e reprodução';

  @override
  String get settingsCatContent => 'Conteúdo e segurança';

  @override
  String get settingsCatPrivacy => 'Insights e privacidade';

  @override
  String get settingsCatStorage => 'Dados, armazenamento e backup';

  @override
  String get settingsCatActivity => 'Atividade em segundo plano';

  @override
  String get settingsCatSystem => 'Sistema e informações';

  @override
  String get settingsSummaryGuest => 'Modo convidado · Entre para sincronizar';

  @override
  String get settingsSummaryVerified => 'Verificada';

  @override
  String get settingsSummaryUnverified => 'Não verificada';

  @override
  String settingsSummaryAccount(String email, String verificationStatus) {
    return '$email · $verificationStatus';
  }

  @override
  String get settingsSummaryModeDark => 'Escuro';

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
  String get settingsSummaryAutoTrailersOn => 'Trailers automáticos LIGADOS';

  @override
  String get settingsSummaryAutoTrailersOff =>
      'Trailers automáticos DESLIGADOS';

  @override
  String settingsSummaryPlayback(String provider, String trailerStatus) {
    return '$provider · $trailerStatus';
  }

  @override
  String get settingsSummarySafeFiltered => 'Modo seguro (+18 filtrado)';

  @override
  String get settingsSummarySafeUnfiltered => 'Modo seguro (sem filtros)';

  @override
  String get settingsSummaryPrivacyOn =>
      'Aprendizado personalizado ATIVO · Perfil de gosto';

  @override
  String get settingsSummaryPrivacyOff => 'Aprendizado pausado · Modo privado';

  @override
  String get settingsSummaryStorage =>
      'Sincronização na nuvem · Cache e backup JSON';

  @override
  String settingsSummaryActivityRunning(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count tarefas em segundo plano em execução',
      one: '1 tarefa em segundo plano em execução',
    );
    return '$_temp0';
  }

  @override
  String get settingsSummaryActivityIdle => 'Todos os serviços atualizados';

  @override
  String settingsSummarySystem(String version) {
    return 'v$version · Licenças e termos legais';
  }

  @override
  String get appearanceThemeMode => 'Modo do tema';

  @override
  String get appearanceThemeModeDarkDesc =>
      'Modo escuro (ardósia anime estética)';

  @override
  String get appearanceThemeModeLightDesc => 'Modo claro (limpo e nítido)';

  @override
  String get appearanceThemeModeSystemDesc => 'Seguir configurações do sistema';

  @override
  String get appearanceChooseThemeMode => 'Escolher modo do tema';

  @override
  String get appearanceDarkMode => 'Modo escuro';

  @override
  String get appearanceDarkModeSub => 'Estética escura profunda para anime';

  @override
  String get appearanceLightMode => 'Modo claro';

  @override
  String get appearanceLightModeSub => 'Visual claro e nítido';

  @override
  String get appearanceSystemDefault => 'Padrão do sistema';

  @override
  String get appearanceSystemDefaultSub =>
      'Segue a aparência do sistema operacional';

  @override
  String get appearanceAccentPreset => 'Cor de destaque';

  @override
  String get appearanceOledTitle => 'Modo preto puro OLED';

  @override
  String get appearanceOledSub =>
      'Preto absoluto (#000000) para telas OLED e contraste infinito';

  @override
  String get appearanceGlassmorphismTitle => 'Glassmorfismo fosco';

  @override
  String get appearanceGlassmorphismSub =>
      'Cartões translúcidos sem bordas com brilho suave e desfoque de fundo';

  @override
  String get appearanceTypographyTitle => 'Tipografia e família da fonte';

  @override
  String get appearanceTypographyDialogTitle => 'Escolher tipografia';

  @override
  String get appearanceTypographyDialogSub =>
      'Selecione a fonte para títulos, textos e rótulos';

  @override
  String get appearanceFontSizeTitle => 'Tamanho do texto e fonte';

  @override
  String get appearanceFontSizeSub =>
      'Ajuste a escala do texto em cartões, menus e detalhes';

  @override
  String get appearanceFontSizeReset => 'Repor';

  @override
  String get appearanceAppLanguageTitle => 'Idioma do aplicativo';

  @override
  String get appearanceAppLanguageDialogTitle =>
      'Escolher idioma do aplicativo';

  @override
  String get appearanceAppLanguageDialogSub =>
      'Define o idioma de menus, rótulos e navegação';

  @override
  String get appearanceAppLanguageSystem => 'Padrão do sistema';

  @override
  String appearanceAppLanguageSystemSub(String resolvedName) {
    return 'Seguir idioma do dispositivo ($resolvedName)';
  }

  @override
  String appearanceLanguageApplied(String languageName) {
    return 'Idioma alterado para $languageName';
  }

  @override
  String get appearanceTitleLanguageTitle => 'Idioma preferido dos títulos';

  @override
  String get appearanceTitleLanguageDialogTitle =>
      'Idioma de exibição dos títulos';

  @override
  String get appearanceTitleLanguageRomaji => 'Romaji';

  @override
  String get appearanceTitleLanguageRomajiDesc =>
      'Romaji (ex.: Sousou no Frieren)';

  @override
  String get appearanceTitleLanguageEnglish => 'Inglês';

  @override
  String get appearanceTitleLanguageEnglishDesc =>
      'Inglês (ex.: Frieren: Beyond Journey\'s End)';

  @override
  String get appearanceTitleLanguageNative => 'Japonês nativo';

  @override
  String get appearanceTitleLanguageNativeDesc =>
      'Japonês nativo (ex.: 葬送のフリーレン)';

  @override
  String get appearanceLivePreviewTitle => 'Prévia ao vivo de tema e fonte';

  @override
  String appearanceLivePreviewSampleMeta(String genres, String episodes) {
    return '$genres · $episodes';
  }

  @override
  String episodeCount(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count episódios',
      one: '1 episódio',
    );
    return '$_temp0';
  }

  @override
  String get statusReleasing => 'Em lançamento';

  @override
  String get statusFinished => 'Finalizado';

  @override
  String get statusNotYetReleased => 'Em breve';

  @override
  String get statusCancelled => 'Cancelado';

  @override
  String get statusHiatus => 'Em hiato';

  @override
  String get formatTv => 'TV';

  @override
  String get formatTvShort => 'Curta de TV';

  @override
  String get formatMovie => 'Filme';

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
  String get seasonSummer => 'Verão';

  @override
  String get seasonFall => 'Outono';

  @override
  String get seasonWinter => 'Inverno';

  @override
  String get watchlistWatching => 'Assistindo';

  @override
  String get watchlistCompleted => 'Completo';

  @override
  String get watchlistPlanToWatch => 'Planejo assistir';

  @override
  String get watchlistPaused => 'Pausado';

  @override
  String get watchlistDropped => 'Dropado';

  @override
  String get genreAction => 'Ação';

  @override
  String get genreAdventure => 'Aventura';

  @override
  String get genreComedy => 'Comédia';

  @override
  String get genreDrama => 'Drama';

  @override
  String get genreEcchi => 'Ecchi';

  @override
  String get genreFantasy => 'Fantasia';

  @override
  String get genreHorror => 'Terror';

  @override
  String get genreMahouShoujo => 'Garota mágica';

  @override
  String get genreMecha => 'Mecha';

  @override
  String get genreMusic => 'Música';

  @override
  String get genreMystery => 'Mistério';

  @override
  String get genrePsychological => 'Psicológico';

  @override
  String get genreRomance => 'Romance';

  @override
  String get genreSciFi => 'Ficção científica';

  @override
  String get genreSliceOfLife => 'Cotidiano';

  @override
  String get genreSports => 'Esportes';

  @override
  String get genreSupernatural => 'Sobrenatural';

  @override
  String get genreThriller => 'Suspense';

  @override
  String epsShort(int count) {
    return '$count eps';
  }

  @override
  String get quickPeek => 'Visualização rápida';

  @override
  String get releaseTagInProduction => 'Em produção';

  @override
  String get releaseTagJustAnnounced => 'Recém-anunciado';

  @override
  String get tryAgain => 'Tentar novamente';

  @override
  String get reportIssue => 'Reportar problema';

  @override
  String hoursShort(String hours) {
    return '$hours h';
  }

  @override
  String get discoverLoadingCatalog => 'Carregando catálogo de anime...';

  @override
  String get discoverSearchTooltip => 'Buscar anime';

  @override
  String get discoverWeeklySchedule => 'Calendário semanal de exibição';

  @override
  String get discoverWeeklyScheduleSub =>
      'Acompanhe simulcasts, contagens regressivas e episódios de hoje';

  @override
  String get discoverOpenCalendar => 'Abrir calendário';

  @override
  String get discoverUpcomingAnime => 'Próximos animes';

  @override
  String get discoverTournaments => 'Torneios';

  @override
  String get discoverTierListStudio => 'Estúdio de Tier List';

  @override
  String get discoverVersusCompare => 'Comparação Versus';

  @override
  String get discoverVibeSearch => 'Busca por vibe';

  @override
  String get discoverWatchParty => 'Watch Party';

  @override
  String get discoverSeeAll => 'Ver tudo';

  @override
  String get discoverNoAnimeFound => 'Nenhum anime encontrado';

  @override
  String get discoverPicksTonight => 'Destaques para esta noite';

  @override
  String get discoverPickedForYou => 'Escolhido para você · Gosto aprendido';

  @override
  String discoverSignalsCount(int count) {
    return '$count sinais';
  }

  @override
  String get discoverTrendingNow => 'Em alta agora';

  @override
  String get discoverTrendingAnime => 'Animes em alta';

  @override
  String get discoverFall2024Popular => 'Populares do outono 2024';

  @override
  String get discoverFall2024Anime => 'Animes do outono 2024';

  @override
  String get discoverTopActionAdventure => 'Top ação e aventura';

  @override
  String get discoverActionAdventure => 'Ação e aventura';

  @override
  String get discoverRomanceDramaHits => 'Sucessos de romance e drama';

  @override
  String get discoverRomanceDrama => 'Romance e drama';

  @override
  String get discoverAllTimeMasterpieces => 'Obras-primas de todos os tempos';

  @override
  String get discoverSliceOfLifeRelaxing => 'Cotidiano e relaxante';

  @override
  String get discoverSliceOfLifeAnime => 'Animes de cotidiano';

  @override
  String get discoverPsychologicalMindGames => 'Psicológico e jogos mentais';

  @override
  String get discoverPsychologicalAnime => 'Animes psicológicos';

  @override
  String get discoverSciFiCyberpunk => 'Ficção científica e cyberpunk';

  @override
  String get discoverSciFiAnime => 'Animes de ficção científica';

  @override
  String get watchlistTitle => 'Minha lista';

  @override
  String get watchlistCloseSearch => 'Fechar busca';

  @override
  String get watchlistFilterTooltip => 'Filtrar na lista';

  @override
  String get watchlistSignIn => 'Entrar';

  @override
  String get watchlistRefresh => 'Atualizar';

  @override
  String get watchlistStatTotal => 'Total';

  @override
  String get watchlistStatEpisodes => 'Episódios';

  @override
  String get watchlistStatHours => 'Horas';

  @override
  String get watchlistStatRating => 'Nota';

  @override
  String get watchlistFilterHint => 'Filtrar lista atual por título...';

  @override
  String watchlistEmptyTitle(String statusLabel) {
    return 'Nenhum anime em $statusLabel';
  }

  @override
  String get watchlistEmptyGuest =>
      'Entre para sincronizar e gerenciar sua lista pessoal em todos os dispositivos.';

  @override
  String get watchlistEmptyAuth =>
      'Adicione títulos a esta lista pelo Descobrir, Buscar ou pelos destaques abaixo.';

  @override
  String get watchlistSignInNow => 'Entrar agora';

  @override
  String get watchlistInspirationHeader =>
      'Precisa de inspiração? Animes em alta';

  @override
  String get watchlistExploreMore => 'Explorar mais';

  @override
  String get watchlistWatchAction => 'Assistir';

  @override
  String get watchlistAddAction => 'Adicionar';

  @override
  String watchlistAddedToast(String title, String statusLabel) {
    return '\"$title\" adicionado a $statusLabel';
  }

  @override
  String watchlistAddFailedToast(String title, String statusLabel) {
    return 'Não foi possível adicionar \"$title\" a $statusLabel';
  }

  @override
  String get watchlistSignInToSaveToast =>
      'Entre para salvar animes na sua lista na nuvem';

  @override
  String get searchInputHint => 'Buscar anime por título, tag, gênero...';

  @override
  String get searchClearTooltip => 'Limpar busca';

  @override
  String get searchFilteredLabel => 'Filtrado';

  @override
  String get searchFiltersLabel => 'Filtros';

  @override
  String get searchFilterModalTitle => 'Filtrar e ordenar anime';

  @override
  String get searchResetAll => 'Redefinir';

  @override
  String get searchSortOrder => 'Ordenação';

  @override
  String get searchSortPopularity => 'Popularidade';

  @override
  String get searchSortScore => 'Maior nota';

  @override
  String get searchSortTrending => 'Em alta';

  @override
  String get searchSortYear => 'Ano de lançamento';

  @override
  String get searchSortTitle => 'Título (A-Z)';

  @override
  String get searchGenresLabel => 'Gêneros';

  @override
  String searchSelectedCount(int count) {
    return '$count selecionados';
  }

  @override
  String get searchTropesTagsLabel => 'Temas e tags';

  @override
  String get searchFormatLabel => 'Formato';

  @override
  String get searchStatusLabel => 'Status';

  @override
  String get searchSeasonLabel => 'Temporada';

  @override
  String get searchMinScoreLabel => 'Nota mínima';

  @override
  String get searchScoreAny => 'Qualquer';

  @override
  String get searchApplyFilters => 'Aplicar filtros';

  @override
  String get searchNoMatchesTitle => 'Nenhum anime correspondente';

  @override
  String searchNoMatchesMessage(String query) {
    return 'Sem resultados para \"$query\". Tente ajustar os filtros ou termos.';
  }

  @override
  String searchFoundResults(int total, String query) {
    return '$total resultados encontrados para \"$query\"';
  }

  @override
  String searchShowingFiltered(int total) {
    return 'Exibindo $total animes filtrados';
  }

  @override
  String get searchClearFilters => 'Limpar filtros';

  @override
  String get searchClearAll => 'Limpar tudo';

  @override
  String get searchLoadingMore => 'Carregando mais animes...';

  @override
  String searchAllLoaded(int count) {
    return 'Todos os resultados carregados ($count títulos)';
  }

  @override
  String get searchChipAll => 'Todos';

  @override
  String get searchChipTvSeries => 'Séries de TV';

  @override
  String get searchChipMovies => 'Filmes';

  @override
  String get searchChipTopAiring => 'Em exibição';

  @override
  String get searchChipCompleted => 'Finalizados';

  @override
  String get searchRecentSearches => 'Buscas recentes';

  @override
  String get searchTrendingSearches => 'Buscas em alta';

  @override
  String get searchExploreByGenre => 'Explorar por gênero';

  @override
  String searchCategoriesCount(int count) {
    return '$count categorias';
  }

  @override
  String get searchExploreByTropeTag => 'Explorar por tema e tag';

  @override
  String get searchPopularRightNow => 'Populares agora';

  @override
  String searchFilterPrefixGenre(String value) {
    return 'Gênero: $value';
  }

  @override
  String searchFilterPrefixTag(String value) {
    return 'Tag: $value';
  }

  @override
  String searchFilterPrefixFormat(String value) {
    return 'Formato: $value';
  }

  @override
  String searchFilterPrefixStatus(String value) {
    return 'Status: $value';
  }

  @override
  String searchFilterPrefixSeason(String value) {
    return 'Temporada: $value';
  }

  @override
  String searchFilterPrefixSort(String value) {
    return 'Ordem: $value';
  }

  @override
  String searchFilterPrefixMin(int percent) {
    return 'Mín: $percent%';
  }

  @override
  String get authSignIn => 'Entrar';

  @override
  String get authSignedInSuccess => 'Sessão iniciada com sucesso';

  @override
  String authWelcomeBack(String appName) {
    return 'Bem-vindo de volta ao $appName';
  }

  @override
  String get authLoginSubtitle =>
      'Acompanhe animes e sincronize seu progresso em todos os dispositivos.';

  @override
  String get authEmailAddress => 'Endereço de e-mail';

  @override
  String get authEmailRequired => 'Por favor, insira seu e-mail';

  @override
  String get authEmailInvalid => 'Insira um endereço de e-mail válido';

  @override
  String get authPassword => 'Palavra-passe';

  @override
  String get authPasswordHint => 'Insira sua palavra-passe';

  @override
  String get authPasswordRequired => 'Por favor, insira sua palavra-passe';

  @override
  String get authForgotPassword => 'Esqueceu a palavra-passe?';

  @override
  String get authNoAccount => 'Não tem uma conta?';

  @override
  String get authCreateAccount => 'Criar conta';

  @override
  String authJoinApp(String appName) {
    return 'Junte-se ao $appName';
  }

  @override
  String get authRegisterSubtitle =>
      'Acompanhe, descubra e organize sua jornada nos animes.';

  @override
  String get authUsername => 'Nome de utilizador';

  @override
  String get authUsernameMinLength =>
      'O nome de utilizador deve ter pelo menos 3 caracteres';

  @override
  String get authUsernameInvalidChars => '3-50 caracteres sem espaços';

  @override
  String get authUsernameTaken =>
      'Este nome de utilizador já está em uso. Escolha outro.';

  @override
  String get authEmailRegistered =>
      'Este e-mail já está registado. Inicie sessão.';

  @override
  String get authAccountCreated =>
      'Conta criada! Insira o código de verificação enviado para o seu e-mail.';

  @override
  String get authPasswordMinHint => 'Mín. 8 caracteres';

  @override
  String get authPasswordMinLength =>
      'A palavra-passe deve ter pelo menos 8 caracteres';

  @override
  String get authTermsNotice =>
      'Ao criar uma conta, concorda com os Termos de Serviço e a Política de Privacidade do AniTrack.';

  @override
  String get authHaveAccount => 'Já tem uma conta?';

  @override
  String get scheduleAiringCalendar => 'Calendário de exibição';

  @override
  String get scheduleSubtitle =>
      'Calendário simulcast e contagens regressivas ao vivo';

  @override
  String get scheduleRefreshTooltip => 'Atualizar calendário';

  @override
  String scheduleAiredMinutesAgo(int minutes) {
    return 'Exibido há ${minutes}m';
  }

  @override
  String scheduleAiredHoursAgo(int hours, int minutes) {
    return 'Exibido há ${hours}h ${minutes}m';
  }

  @override
  String get scheduleAired => 'Exibido';

  @override
  String scheduleInDaysHours(int days, int hours) {
    return 'Em ${days}d ${hours}h';
  }

  @override
  String scheduleInHoursMinutes(int hours, int minutes) {
    return 'Em ${hours}h ${minutes}m';
  }

  @override
  String scheduleInMinutes(int minutes) {
    return 'Em ${minutes}m';
  }

  @override
  String get scheduleAiringNow => 'No ar agora!';

  @override
  String get upcomingTitle => 'Próximos animes';

  @override
  String get upcomingLoading =>
      'Descobrindo próximos animes e datas de estreia...';

  @override
  String get upcomingLoadError =>
      'Não foi possível carregar os próximos animes. Verifique sua conexão.';

  @override
  String upcomingTitlesCount(int count) {
    return '$count títulos';
  }

  @override
  String get upcomingRefreshTooltip => 'Atualizar próximos lançamentos';

  @override
  String get upcomingSubtitle =>
      'Acompanhe anos de estreia previstos, progresso de produção e novos projetos.';

  @override
  String get upcomingFilterAll => 'Todos';

  @override
  String get upcomingFilterScheduled => 'Agendados';

  @override
  String get upcomingFilterInProduction => 'Em produção';

  @override
  String get upcomingFilterJustAnnounced => 'Recém-anunciados';

  @override
  String get upcomingFilterMovies => 'Filmes';

  @override
  String get goBack => 'Voltar';

  @override
  String get scheduleToday => 'Hoje';

  @override
  String get scheduleYesterday => 'Ontem';

  @override
  String get scheduleTomorrow => 'Amanhã';

  @override
  String get scheduleNoBroadcastsTitle =>
      'Sem transmissões agendadas para este dia';

  @override
  String get scheduleNoBroadcastsMsg =>
      'Verifique os dias próximos ou volte durante as estreias da temporada.';

  @override
  String epShort(int episode) {
    return 'Ep. $episode';
  }

  @override
  String upcomingNoTitlesForFilter(String filter) {
    return 'Nenhum título encontrado para \"$filter\"';
  }

  @override
  String get upcomingViewAll => 'Ver todos os próximos';

  @override
  String get upcomingViewAllShort => 'Ver tudo';

  @override
  String get upcomingBackToHome => 'Voltar ao Início de Próximos';

  @override
  String get quickPeekCloseTooltip => 'Fechar visualização rápida';

  @override
  String get quickPeekScore => 'Nota';

  @override
  String get quickPeekRating => 'Avaliação';

  @override
  String get quickPeekMatch => 'Compatibilidade';

  @override
  String get quickPeekTrailer => 'Trailer';

  @override
  String get quickPeekFullDetails => 'Detalhes completos';

  @override
  String get quickPeekStartWatching => 'Começar a assistir';

  @override
  String get quickPeekDecrementEp => 'Diminuir episódio';

  @override
  String get quickPeekIncrementEp => 'Aumentar episódio';

  @override
  String quickPeekEpisodeRecorded(int episode) {
    return 'Episódio $episode registado';
  }

  @override
  String get quickPeekSignInPrompt => 'Entre para adicionar animes à sua lista';

  @override
  String quickPeekAddedTo(String statusLabel) {
    return 'Adicionado a $statusLabel';
  }

  @override
  String get quickPeekUpdateFailed => 'Não foi possível atualizar a lista';

  @override
  String get playbackPreferredProvider => 'Provedor de streaming preferido';

  @override
  String playbackDefaultOn(String site) {
    return 'Reprodução padrão em $site';
  }

  @override
  String get playbackAutoTrailersTitle =>
      'Abrir trailers automaticamente em reprodutor externo';

  @override
  String get playbackAutoTrailersSub =>
      'Abre trailers oficiais no YouTube ou navegador padrão';

  @override
  String get contentFilter18PlusTitle => 'Filtrar conteúdo adulto +18';

  @override
  String get contentFilter18PlusSub =>
      'Oculta títulos +18 em Descobrir, Buscar e Catálogo (Modo seguro)';

  @override
  String get contentFilter18PlusEnabledToast =>
      'Filtro +18 ativado (Modo seguro)';

  @override
  String get contentFilter18PlusDisabledToast =>
      'Filtro +18 desativado (Todos os títulos visíveis)';

  @override
  String get contentSafeModeNotice =>
      'O AniTrack oculta automaticamente metadados explícitos no Modo seguro. Desative apenas se quiser ver séries sem filtro.';

  @override
  String get privacyLearningTitle => 'Aprendizado personalizado';

  @override
  String get privacyLearningSub =>
      'Aprende com buscas e hábitos para melhorar recomendações';

  @override
  String get privacyLearningEnabledToast => 'Aprendizado ativado';

  @override
  String get privacyLearningPausedToast =>
      'Aprendizado pausado — sinais não serão registados';

  @override
  String get privacyTasteInsightsTitle =>
      'Comportamento aprendido e insights de gosto';

  @override
  String get privacyTasteInsightsEmpty =>
      'Toque para ver seus insights de atividade e arquétipo';

  @override
  String privacyTasteInsightsSummary(int count, String archetype) {
    return '$count sinais · Arquétipo: $archetype';
  }

  @override
  String privacyTopLearned(String genres) {
    return 'Principais aprendidos: $genres';
  }

  @override
  String get privacyClearHistoryTitle => 'Limpar histórico de comportamento';

  @override
  String get privacyClearHistorySub =>
      'Apaga eventos armazenados e redefine pesos de recomendação';

  @override
  String get privacyClearHistoryDialogTitle =>
      'Limpar histórico de comportamento?';

  @override
  String get privacyClearHistoryDialogMsg =>
      'Excluir todos os eventos registados e redefinir o perfil de recomendações?';

  @override
  String get privacyClearHistoryConfirm => 'Limpar histórico';

  @override
  String get privacyClearHistorySuccess => 'Histórico limpo';

  @override
  String get accountGuestMode => 'Modo convidado';

  @override
  String get accountGuestSubtitle =>
      'Entre para sincronizar sua lista, notas e preferências entre dispositivos.';

  @override
  String get accountResetPassword => 'Redefinir palavra-passe';

  @override
  String get accountResetPasswordSub =>
      'Recuperar acesso a uma conta AniTrack existente';

  @override
  String get accountEmailVerified => 'E-mail verificado';

  @override
  String get accountEmailUnverified => 'E-mail não verificado';

  @override
  String get accountEmailVerifiedSub =>
      'O seu e-mail está verificado para alertas de segurança e recuperação.';

  @override
  String get accountEmailUnverifiedSub =>
      'Verifique seu e-mail para ativar a recuperação completa da conta.';

  @override
  String get accountVerifyNow => 'Verificar agora';

  @override
  String get accountChangeResetPassword => 'Alterar ou redefinir palavra-passe';

  @override
  String get accountChangeResetPasswordSub =>
      'Enviar código de redefinição para o seu e-mail registado';

  @override
  String get accountSignOut => 'Terminar sessão';

  @override
  String get accountSignOutSub => 'Encerrar sessão atual neste dispositivo';

  @override
  String get accountSignedOutToast => 'Sessão terminada com sucesso';

  @override
  String get storageImportTitle => 'Importar lista de animes';

  @override
  String get storageImportSub =>
      'Cole um backup JSON exportado ou uma lista formatada';

  @override
  String get storagePasteClipboard => 'Colar da área de transferência';

  @override
  String get storageImportItems => 'Importar itens';

  @override
  String get storagePasteJsonFirst => 'Cole os dados JSON primeiro';

  @override
  String get storageNoValidItems => 'Nenhum item válido encontrado no JSON';

  @override
  String storageImportingCount(int count) {
    return 'Importando $count itens para sua lista local...';
  }

  @override
  String storageImportedCount(int count) {
    return '$count entradas importadas com sucesso';
  }

  @override
  String storageInvalidJson(String error) {
    return 'Formato JSON inválido: $error';
  }

  @override
  String get storageForceSyncTitle =>
      'Forçar sincronização de catálogo, definições e lista';

  @override
  String get storageSyncGuestSub =>
      'Salvo localmente · entre para sincronizar na nuvem';

  @override
  String get storageSyncingSub =>
      'Sincronizando preferências e dados da conta...';

  @override
  String get storagePendingSyncSub =>
      'Alterações locais aguardando sincronização na nuvem';

  @override
  String get storageSyncedSub => 'Definições e lista sincronizadas com a nuvem';

  @override
  String get storageRefreshedSuccess => 'Atualizado com sucesso';

  @override
  String get storageClearCacheTitle =>
      'Limpar cache offline de imagens e detalhes';

  @override
  String get storageClearCacheSub =>
      'Liberta espaço em disco sem apagar a sua lista';

  @override
  String get storageClearButton => 'Limpar';

  @override
  String get storageCacheCleared => 'Cache offline limpo com sucesso';

  @override
  String get storageExportWatchlistTitle => 'Exportar lista como JSON';

  @override
  String get storageExportWatchlistSub =>
      'Faça backup completo dos registos na área de transferência';

  @override
  String storageExportedCount(int count) {
    return '$count itens exportados para a área de transferência';
  }

  @override
  String get storageImportWatchlistTitle => 'Importar lista de JSON';

  @override
  String get storageImportWatchlistSub =>
      'Restaure ou migre sua lista a partir de um backup JSON';

  @override
  String get storageExportGdprTitle =>
      'Exportar arquivo de dados pessoais (RGPD)';

  @override
  String get storageExportGdprSub =>
      'Transfira todo o seu perfil, notas e lista em JSON';

  @override
  String get storageGdprCopied =>
      'Arquivo de dados pessoais copiado para a área de transferência';

  @override
  String get systemAdminDashboard => 'Painel de administração';

  @override
  String get systemAdminDashboardSub =>
      'Gerir itens do catálogo, curadoria e sincronizações';

  @override
  String get systemReportIssue => 'Reportar um problema ou feedback';

  @override
  String get systemReportIssueSub =>
      'Reporte erros, falhas de interface, dados incorretos ou ideias';

  @override
  String get systemPrivacyPolicy => 'Política de privacidade';

  @override
  String get systemPrivacyPolicySub =>
      'Como o AniTrack protege e processa os seus dados';

  @override
  String get systemTerms => 'Termos de serviço';

  @override
  String get systemTermsSub =>
      'Termos de utilização, uso justo e políticas da plataforma';

  @override
  String get systemLicenses => 'Licenças de código aberto de terceiros';

  @override
  String get systemLicensesSub =>
      'Ver licenças do Flutter, pacotes e frameworks';

  @override
  String get systemAboutTitle => 'Sobre o AniTrack';

  @override
  String get authResetPasswordTitle => 'Redefinir palavra-passe';

  @override
  String get authForgotPasswordHeading => 'Palavra-passe esquecida';

  @override
  String get authForgotPasswordDesc =>
      'Insira seu e-mail registado e enviaremos um código de 6 dígitos.';

  @override
  String get authSendResetCode => 'Enviar código';

  @override
  String authWaitSeconds(int seconds) {
    return 'Aguarde ${seconds}s';
  }

  @override
  String get authBackToSignIn => 'Voltar ao início de sessão';

  @override
  String get authCreateNewPassword => 'Criar nova palavra-passe';

  @override
  String authCodeSentTo(String email) {
    return 'Enviámos um código de verificação para $email.';
  }

  @override
  String get authSixDigitResetCode => 'Código de 6 dígitos';

  @override
  String get authNewPassword => 'Nova palavra-passe';

  @override
  String get authConfirmPassword => 'Confirmar palavra-passe';

  @override
  String get authPasswordsMismatch => 'As palavras-passe não coincidem';

  @override
  String authResendInSeconds(int seconds) {
    return 'Reenviar em ${seconds}s';
  }

  @override
  String get authResendCode => 'Reenviar código';

  @override
  String get authChangeEmail => 'Alterar e-mail';

  @override
  String get authVerifyEmailTitle => 'Verificar e-mail';

  @override
  String get authCheckInbox => 'Verifique a sua caixa de entrada';

  @override
  String authEnterSixDigitEmail(String email) {
    return 'Insira o código de 6 dígitos enviado para $email.';
  }

  @override
  String get authEnterSixDigitGeneric =>
      'Insira o código de 6 dígitos enviado para o seu e-mail.';

  @override
  String get authSixDigitVerificationCode =>
      'Código de verificação de 6 dígitos';

  @override
  String get authVerifyLater => 'Verificar mais tarde';

  @override
  String get authEmailVerifiedSuccess => 'E-mail verificado com sucesso';

  @override
  String get authCodeSentToast =>
      'Código de verificação enviado para o seu e-mail';

  @override
  String get feedTitle => 'Notícias e feed de anime';

  @override
  String get feedPublishNews => 'Publicar notícia';

  @override
  String get feedPublish => 'Publicar';

  @override
  String get feedRefreshTooltip => 'Atualizar feed';

  @override
  String get feedSearchHint => 'Buscar manchetes, anúncios...';

  @override
  String get feedNoPostsTitle => 'Nenhuma publicação encontrada';

  @override
  String get feedEmptySaved =>
      'Guarde artigos ou publicações para os manter aqui.';

  @override
  String get feedEmptyDefault =>
      'Volte mais tarde ou publique notícias oficiais no Admin Studio.';

  @override
  String get socialTitle => 'Comunidade social';

  @override
  String get socialWritePost => 'Escrever publicação';

  @override
  String get socialRefreshTooltip => 'Atualizar comunidade';

  @override
  String get socialSearchHint => 'Buscar publicações da comunidade...';

  @override
  String get socialNoDrafts => 'Ainda não há rascunhos salvos';

  @override
  String get socialStartConversation => 'Inicie a conversa';

  @override
  String get socialFollowingEmpty =>
      'Siga criadores para montar seu feed personalizado.';

  @override
  String get socialDefaultEmpty =>
      'Partilhe análises, AMVs/trailers, galerias ou discussões de episódios!';

  @override
  String get socialOpenStudio => 'Abrir estúdio de publicações';

  @override
  String get segmentLatest => 'Recentes';

  @override
  String get segmentTrending => 'Em alta';

  @override
  String get segmentFollowing => 'A seguir';

  @override
  String get segmentSaved => 'Guardados';

  @override
  String get segmentDrafts => 'Rascunhos';

  @override
  String get paginationPrevious => 'Anterior';

  @override
  String get paginationNext => 'Seguinte';

  @override
  String paginationPageOf(int page, int total) {
    return 'Página $page de $total';
  }

  @override
  String get detailTitle => 'Detalhes do anime';

  @override
  String get detailBackToDiscover => 'Voltar ao Descobrir';

  @override
  String get detailRefreshTooltip => 'Atualizar detalhes';

  @override
  String get detailReportTooltip => 'Reportar dados incorretos ou problema';

  @override
  String get detailWatchlistStatus => 'Estado na lista';

  @override
  String get detailAddToWatchlist => 'Adicionar à lista';

  @override
  String get detailWatchTrailer => 'Ver trailer';

  @override
  String get detailUpdateProgressTitle => 'Atualizar progresso de episódios';

  @override
  String get detailSaveProgress => 'Guardar progresso';

  @override
  String get detailSynopsis => 'Sinopse';

  @override
  String get detailReadMore => 'Ler mais';

  @override
  String get detailShowLess => 'Mostrar menos';

  @override
  String get detailPopularTags => 'Tags populares';

  @override
  String get detailScreenshots => 'Capturas e imagens';

  @override
  String get detailCharactersCast => 'Personagens e elenco de voz';

  @override
  String detailFullCast(int count) {
    return 'Elenco completo ($count)';
  }

  @override
  String get detailStudio => 'Estúdio';

  @override
  String get detailPremiered => 'Estreia';

  @override
  String get detailEpisodes => 'Episódios';

  @override
  String get detailDuration => 'Duração';

  @override
  String get detailSource => 'Fonte';

  @override
  String get detailAiredPeriod => 'Período de exibição';

  @override
  String get privacyDeleteAccountTitle => 'Eliminar conta e dados pessoais';

  @override
  String get privacyDeleteAccountSub =>
      'Apague permanentemente a conta, listas, avaliações e registos na nuvem (RGPD)';

  @override
  String get privacyDeleteConfirmTitle => 'Eliminar conta permanentemente?';

  @override
  String get privacyDeleteConfirmMsg =>
      'Esta ação é irreversível. Todos os registos de perfil, listas, avaliações, notas e histórico serão apagados para sempre.';

  @override
  String get privacyDeleteConfirmBtn => 'Eliminar para sempre';

  @override
  String get privacyDeleteSuccess =>
      'Conta e dados pessoais eliminados com sucesso';

  @override
  String get compareMatrixTitle => 'Matriz comparativa';

  @override
  String get compareSwapSides => 'Trocar lados';

  @override
  String get compareRefresh => 'Atualizar comparação';

  @override
  String get castNoMatchingCharacters =>
      'Nenhuma personagem correspondente encontrada';

  @override
  String get episodeNoteRatingLabel => 'Avaliação do episódio:';

  @override
  String get episodeNoteUnrated => 'Sem avaliação';

  @override
  String get episodeNoteSpoilerLabel => 'Contém spoilers importantes do enredo';

  @override
  String get episodeNoteSave => 'Guardar nota do episódio';

  @override
  String get episodeNoteUpdate => 'Atualizar nota';

  @override
  String get reportCategoryLabel => 'Categoria do problema';

  @override
  String get reportTitleLabel => 'Título';

  @override
  String get reportDetailsLabel => 'Detalhes e descrição';

  @override
  String get communityTournamentsTitle => 'Torneios de anime';

  @override
  String get communityTierListTitle => 'Estúdio de Tier List';

  @override
  String get communityWatchPartyTitle => 'Sala de visualização sincronizada';

  @override
  String get communityPostTitle => 'Publicação';

  @override
  String get communityEditPostTitle => 'Editar publicação';

  @override
  String get watchlistEditEntryTitle => 'Editar entrada da lista';

  @override
  String get watchlistEpisodeProgress => 'Progresso de episódios';

  @override
  String get watchlistMyScore => 'Minha nota';

  @override
  String get watchlistTotalRewatches => 'Total de reexibições';

  @override
  String get watchlistPrivateEntry => 'Entrada privada';

  @override
  String get watchlistPrivateEntrySub =>
      'Ocultar do perfil público e feeds de atividade';

  @override
  String get watchlistRemove => 'Remover';

  @override
  String get watchlistSaving => 'A guardar...';

  @override
  String get newEpisodesTitle => 'Novos episódios lançados';

  @override
  String get newEpisodesToday => 'Hoje';

  @override
  String get newEpisodesLast3Days => 'Últimos 3 dias';

  @override
  String get newEpisodesThisWeek => 'Esta semana';

  @override
  String get goblinListHeaderTag => 'LISTA GOBLIN';

  @override
  String get goblinListSubtitle => 'Recomendações semanais selecionadas';

  @override
  String get goblinViewGrid => 'Vista em grelha';

  @override
  String get goblinViewList => 'Vista de lista';

  @override
  String get goblinConspiracyTitle => 'Conspiração Goblin';

  @override
  String get goblinConspiracyBadge => 'JOGO DE DETETIVE PISTAS GOBLIN';

  @override
  String get goblinMysteryOffline => 'Quadro de mistérios offline';

  @override
  String get goblinMysteryOfflineSub =>
      'Não foi possível carregar as pistas Goblin agora.';

  @override
  String goblinMysteryBoardTab(int count) {
    return 'Mistérios ($count)';
  }

  @override
  String goblinGossipTab(int count) {
    return 'Rumores ($count)';
  }

  @override
  String get profilePublicProfilesTitle => 'Perfis públicos';

  @override
  String get profilePublicProfilesDisabled => 'Perfis públicos desativados';

  @override
  String get profilePublicProfilesDisabledMsg =>
      'Os perfis públicos foram temporariamente desativados por um administrador.';

  @override
  String get profileTabPosts => 'Publicações';

  @override
  String get profileTabReplies => 'Respostas';

  @override
  String get profileTabMedia => 'Média';

  @override
  String get profileTabLikes => 'Gostos';

  @override
  String get profileTabAnimeLists => 'Animes e listas';

  @override
  String get voiceActorProfileTitle => 'Perfil do ator de voz';

  @override
  String get voiceActorNoRolesTitle => 'Sem papéis registados';

  @override
  String get voiceActorNoRolesMsg =>
      'Nenhum papel de voz catalogado para este artista de momento.';

  @override
  String get onboardingPersonalizeTitle => 'Personaliza a tua conta';

  @override
  String get onboardingPersonalizeSubtitle =>
      'Carrega uma foto de perfil, escolhe o teu nome de utilizador e seleciona a região para concluir.';

  @override
  String get onboardingFinishContinue => 'Concluir e continuar';

  @override
  String get onboardingSavingSetup => 'A guardar configuração...';

  @override
  String get anilistCompletingSignIn => 'A concluir sessão com AniList';

  @override
  String get anilistConnectionIssue => 'Problema de ligação ao AniList';

  @override
  String get anilistReturnToSignIn => 'Voltar ao início de sessão';
}

/// The translations for Portuguese, as used in Brazil (`pt_BR`).
class AppLocalizationsPtBr extends AppLocalizationsPt {
  AppLocalizationsPtBr() : super('pt_BR');

  @override
  String get appTitle => 'AniTrack';

  @override
  String get navAppSubtitle => 'RASTREADOR DE ANIME';

  @override
  String get navDiscover => 'Descobrir';

  @override
  String get navDiscoverTooltip => 'Descobrir e em alta';

  @override
  String get navFeed => 'Feed';

  @override
  String get navFeedTooltip => 'Notícias de anime e feed oficial';

  @override
  String get navSocial => 'Social';

  @override
  String get navSocialTooltip => 'Comunidade e publicações';

  @override
  String get navSearch => 'Buscar';

  @override
  String get navSearchTooltip => 'Buscar no universo anime';

  @override
  String get navMyList => 'Minha lista';

  @override
  String get navMyListTooltip => 'Minha lista de animes';

  @override
  String get navSettings => 'Configurações';

  @override
  String get navSettingsTooltip => 'Configurações';

  @override
  String get collapseSidebar => 'Recolher barra lateral';

  @override
  String get expandSidebar => 'Expandir barra lateral';

  @override
  String get switchAppearance => 'Alternar aparência';

  @override
  String get lightTheme => 'Tema claro';

  @override
  String get darkTheme => 'Tema escuro';

  @override
  String get backToTop => 'Voltar ao topo';

  @override
  String get pressBackAgainToExit => 'Pressione voltar novamente para sair';

  @override
  String get backgroundActivity => 'Atividade em segundo plano...';

  @override
  String get back => 'Voltar';

  @override
  String get cancel => 'Cancelar';

  @override
  String get confirm => 'Confirmar';

  @override
  String get save => 'Salvar';

  @override
  String get close => 'Fechar';

  @override
  String get done => 'Concluído';

  @override
  String get retry => 'Tentar novamente';

  @override
  String get returnHome => 'Voltar ao início';

  @override
  String get search => 'Buscar';

  @override
  String get loading => 'Carregando...';

  @override
  String get errorDisplayRenderingException => 'Erro de renderização da tela';

  @override
  String get settingsTitle => 'Configurações';

  @override
  String get settingsAndPreferences => 'Configurações e preferências';

  @override
  String get settingsCatAccount => 'Conta e segurança';

  @override
  String get settingsCatAppearance => 'Aparência e tema';

  @override
  String get settingsCatPlayback => 'Streaming e reprodução';

  @override
  String get settingsCatContent => 'Conteúdo e segurança';

  @override
  String get settingsCatPrivacy => 'Insights e privacidade';

  @override
  String get settingsCatStorage => 'Dados, armazenamento e backup';

  @override
  String get settingsCatActivity => 'Atividade em segundo plano';

  @override
  String get settingsCatSystem => 'Sistema e informações';

  @override
  String get settingsSummaryGuest => 'Modo convidado · Entre para sincronizar';

  @override
  String get settingsSummaryVerified => 'Verificada';

  @override
  String get settingsSummaryUnverified => 'Não verificada';

  @override
  String settingsSummaryAccount(String email, String verificationStatus) {
    return '$email · $verificationStatus';
  }

  @override
  String get settingsSummaryModeDark => 'Escuro';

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
  String get settingsSummaryAutoTrailersOn => 'Trailers automáticos LIGADOS';

  @override
  String get settingsSummaryAutoTrailersOff =>
      'Trailers automáticos DESLIGADOS';

  @override
  String settingsSummaryPlayback(String provider, String trailerStatus) {
    return '$provider · $trailerStatus';
  }

  @override
  String get settingsSummarySafeFiltered => 'Modo seguro (+18 filtrado)';

  @override
  String get settingsSummarySafeUnfiltered => 'Modo seguro (sem filtros)';

  @override
  String get settingsSummaryPrivacyOn =>
      'Aprendizado personalizado ATIVO · Perfil de gosto';

  @override
  String get settingsSummaryPrivacyOff => 'Aprendizado pausado · Modo privado';

  @override
  String get settingsSummaryStorage =>
      'Sincronização na nuvem · Cache e backup JSON';

  @override
  String settingsSummaryActivityRunning(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count tarefas em segundo plano em execução',
      one: '1 tarefa em segundo plano em execução',
    );
    return '$_temp0';
  }

  @override
  String get settingsSummaryActivityIdle => 'Todos os serviços atualizados';

  @override
  String settingsSummarySystem(String version) {
    return 'v$version · Licenças e termos legais';
  }

  @override
  String get appearanceThemeMode => 'Modo do tema';

  @override
  String get appearanceThemeModeDarkDesc =>
      'Modo escuro (ardósia anime estética)';

  @override
  String get appearanceThemeModeLightDesc => 'Modo claro (limpo e nítido)';

  @override
  String get appearanceThemeModeSystemDesc => 'Seguir configurações do sistema';

  @override
  String get appearanceChooseThemeMode => 'Escolher modo do tema';

  @override
  String get appearanceDarkMode => 'Modo escuro';

  @override
  String get appearanceDarkModeSub => 'Estética escura profunda para anime';

  @override
  String get appearanceLightMode => 'Modo claro';

  @override
  String get appearanceLightModeSub => 'Visual claro e nítido';

  @override
  String get appearanceSystemDefault => 'Padrão do sistema';

  @override
  String get appearanceSystemDefaultSub =>
      'Segue a aparência do sistema operacional';

  @override
  String get appearanceAccentPreset => 'Cor de destaque';

  @override
  String get appearanceOledTitle => 'Modo preto puro OLED';

  @override
  String get appearanceOledSub =>
      'Preto absoluto (#000000) para telas OLED e contraste infinito';

  @override
  String get appearanceGlassmorphismTitle => 'Glassmorfismo fosco';

  @override
  String get appearanceGlassmorphismSub =>
      'Cartões translúcidos sem bordas com brilho suave e desfoque de fundo';

  @override
  String get appearanceTypographyTitle => 'Tipografia e família da fonte';

  @override
  String get appearanceTypographyDialogTitle => 'Escolher tipografia';

  @override
  String get appearanceTypographyDialogSub =>
      'Selecione a fonte para títulos, textos e rótulos';

  @override
  String get appearanceFontSizeTitle => 'Tamanho do texto e fonte';

  @override
  String get appearanceFontSizeSub =>
      'Ajuste a escala do texto em cards, menus e detalhes';

  @override
  String get appearanceFontSizeReset => 'Redefinir';

  @override
  String get appearanceAppLanguageTitle => 'Idioma do aplicativo';

  @override
  String get appearanceAppLanguageDialogTitle =>
      'Escolher idioma do aplicativo';

  @override
  String get appearanceAppLanguageDialogSub =>
      'Define o idioma de menus, rótulos e navegação';

  @override
  String get appearanceAppLanguageSystem => 'Padrão do sistema';

  @override
  String appearanceAppLanguageSystemSub(String resolvedName) {
    return 'Seguir idioma do dispositivo ($resolvedName)';
  }

  @override
  String appearanceLanguageApplied(String languageName) {
    return 'Idioma alterado para $languageName';
  }

  @override
  String get appearanceTitleLanguageTitle => 'Idioma preferido dos títulos';

  @override
  String get appearanceTitleLanguageDialogTitle =>
      'Idioma de exibição dos títulos';

  @override
  String get appearanceTitleLanguageRomaji => 'Romaji';

  @override
  String get appearanceTitleLanguageRomajiDesc =>
      'Romaji (ex.: Sousou no Frieren)';

  @override
  String get appearanceTitleLanguageEnglish => 'Inglês';

  @override
  String get appearanceTitleLanguageEnglishDesc =>
      'Inglês (ex.: Frieren: Beyond Journey\'s End)';

  @override
  String get appearanceTitleLanguageNative => 'Japonês nativo';

  @override
  String get appearanceTitleLanguageNativeDesc =>
      'Japonês nativo (ex.: 葬送のフリーレン)';

  @override
  String get appearanceLivePreviewTitle => 'Prévia ao vivo de tema e fonte';

  @override
  String appearanceLivePreviewSampleMeta(String genres, String episodes) {
    return '$genres · $episodes';
  }

  @override
  String episodeCount(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count episódios',
      one: '1 episódio',
    );
    return '$_temp0';
  }

  @override
  String get statusReleasing => 'Em lançamento';

  @override
  String get statusFinished => 'Finalizado';

  @override
  String get statusNotYetReleased => 'Em breve';

  @override
  String get statusCancelled => 'Cancelado';

  @override
  String get statusHiatus => 'Em hiato';

  @override
  String get formatTv => 'TV';

  @override
  String get formatTvShort => 'Curta de TV';

  @override
  String get formatMovie => 'Filme';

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
  String get seasonSummer => 'Verão';

  @override
  String get seasonFall => 'Outono';

  @override
  String get seasonWinter => 'Inverno';

  @override
  String get watchlistWatching => 'Assistindo';

  @override
  String get watchlistCompleted => 'Completo';

  @override
  String get watchlistPlanToWatch => 'Planejo assistir';

  @override
  String get watchlistPaused => 'Pausado';

  @override
  String get watchlistDropped => 'Dropado';

  @override
  String get genreAction => 'Ação';

  @override
  String get genreAdventure => 'Aventura';

  @override
  String get genreComedy => 'Comédia';

  @override
  String get genreDrama => 'Drama';

  @override
  String get genreEcchi => 'Ecchi';

  @override
  String get genreFantasy => 'Fantasia';

  @override
  String get genreHorror => 'Terror';

  @override
  String get genreMahouShoujo => 'Garota mágica';

  @override
  String get genreMecha => 'Mecha';

  @override
  String get genreMusic => 'Música';

  @override
  String get genreMystery => 'Mistério';

  @override
  String get genrePsychological => 'Psicológico';

  @override
  String get genreRomance => 'Romance';

  @override
  String get genreSciFi => 'Ficção científica';

  @override
  String get genreSliceOfLife => 'Cotidiano';

  @override
  String get genreSports => 'Esportes';

  @override
  String get genreSupernatural => 'Sobrenatural';

  @override
  String get genreThriller => 'Suspense';

  @override
  String epsShort(int count) {
    return '$count eps';
  }

  @override
  String get quickPeek => 'Espiada rápida';

  @override
  String get releaseTagInProduction => 'Em produção';

  @override
  String get releaseTagJustAnnounced => 'Recém-anunciado';

  @override
  String get tryAgain => 'Tentar novamente';

  @override
  String get reportIssue => 'Reportar problema';

  @override
  String hoursShort(String hours) {
    return '$hours h';
  }

  @override
  String get discoverLoadingCatalog => 'Carregando catálogo de animes...';

  @override
  String get discoverSearchTooltip => 'Buscar anime';

  @override
  String get discoverWeeklySchedule => 'Agenda semanal de lançamentos';

  @override
  String get discoverWeeklyScheduleSub =>
      'Acompanhe simulcasts, contagens regressivas e episódios de hoje';

  @override
  String get discoverOpenCalendar => 'Abrir calendário';

  @override
  String get discoverUpcomingAnime => 'Próximos animes';

  @override
  String get discoverTournaments => 'Torneios';

  @override
  String get discoverTierListStudio => 'Estúdio de Tier List';

  @override
  String get discoverVersusCompare => 'Comparação Versus';

  @override
  String get discoverVibeSearch => 'Busca por vibe';

  @override
  String get discoverWatchParty => 'Watch Party';

  @override
  String get discoverSeeAll => 'Ver tudo';

  @override
  String get discoverNoAnimeFound => 'Nenhum anime encontrado';

  @override
  String get discoverPicksTonight => 'Destaques para esta noite';

  @override
  String get discoverPickedForYou => 'Escolhido para você · Gosto aprendido';

  @override
  String discoverSignalsCount(int count) {
    return '$count sinais';
  }

  @override
  String get discoverTrendingNow => 'Em alta agora';

  @override
  String get discoverTrendingAnime => 'Animes em alta';

  @override
  String get discoverFall2024Popular => 'Populares do outono 2024';

  @override
  String get discoverFall2024Anime => 'Animes do outono 2024';

  @override
  String get discoverTopActionAdventure => 'Top ação e aventura';

  @override
  String get discoverActionAdventure => 'Ação e aventura';

  @override
  String get discoverRomanceDramaHits => 'Sucessos de romance e drama';

  @override
  String get discoverRomanceDrama => 'Romance e drama';

  @override
  String get discoverAllTimeMasterpieces => 'Obras-primas de todos os tempos';

  @override
  String get discoverSliceOfLifeRelaxing => 'Cotidiano e relaxante';

  @override
  String get discoverSliceOfLifeAnime => 'Animes de cotidiano';

  @override
  String get discoverPsychologicalMindGames => 'Psicológico e jogos mentais';

  @override
  String get discoverPsychologicalAnime => 'Animes psicológicos';

  @override
  String get discoverSciFiCyberpunk => 'Ficção científica e cyberpunk';

  @override
  String get discoverSciFiAnime => 'Animes de ficção científica';

  @override
  String get watchlistTitle => 'Minha lista';

  @override
  String get watchlistCloseSearch => 'Fechar busca';

  @override
  String get watchlistFilterTooltip => 'Filtrar na lista';

  @override
  String get watchlistSignIn => 'Entrar';

  @override
  String get watchlistRefresh => 'Atualizar';

  @override
  String get watchlistStatTotal => 'Total';

  @override
  String get watchlistStatEpisodes => 'Episódios';

  @override
  String get watchlistStatHours => 'Horas';

  @override
  String get watchlistStatRating => 'Nota';

  @override
  String get watchlistFilterHint => 'Filtrar lista atual por título...';

  @override
  String watchlistEmptyTitle(String statusLabel) {
    return 'Nenhum anime em $statusLabel';
  }

  @override
  String get watchlistEmptyGuest =>
      'Entre para sincronizar e gerenciar sua lista pessoal em todos os dispositivos.';

  @override
  String get watchlistEmptyAuth =>
      'Adicione títulos a esta lista pelo Descobrir, Buscar ou pelos destaques abaixo.';

  @override
  String get watchlistSignInNow => 'Entrar agora';

  @override
  String get watchlistInspirationHeader =>
      'Precisa de inspiração? Animes em alta';

  @override
  String get watchlistExploreMore => 'Explorar mais';

  @override
  String get watchlistWatchAction => 'Assistir';

  @override
  String get watchlistAddAction => 'Adicionar';

  @override
  String watchlistAddedToast(String title, String statusLabel) {
    return '\"$title\" adicionado a $statusLabel';
  }

  @override
  String watchlistAddFailedToast(String title, String statusLabel) {
    return 'Não foi possível adicionar \"$title\" a $statusLabel';
  }

  @override
  String get watchlistSignInToSaveToast =>
      'Entre para salvar animes na sua lista na nuvem';

  @override
  String get searchInputHint => 'Buscar anime por título, tag, gênero...';

  @override
  String get searchClearTooltip => 'Limpar busca';

  @override
  String get searchFilteredLabel => 'Filtrado';

  @override
  String get searchFiltersLabel => 'Filtros';

  @override
  String get searchFilterModalTitle => 'Filtrar e ordenar animes';

  @override
  String get searchResetAll => 'Redefinir tudo';

  @override
  String get searchSortOrder => 'Ordenação';

  @override
  String get searchSortPopularity => 'Popularidade';

  @override
  String get searchSortScore => 'Maior nota';

  @override
  String get searchSortTrending => 'Em alta';

  @override
  String get searchSortYear => 'Ano de lançamento';

  @override
  String get searchSortTitle => 'Título (A-Z)';

  @override
  String get searchGenresLabel => 'Gêneros';

  @override
  String searchSelectedCount(int count) {
    return '$count selecionados';
  }

  @override
  String get searchTropesTagsLabel => 'Temas e tags';

  @override
  String get searchFormatLabel => 'Formato';

  @override
  String get searchStatusLabel => 'Status';

  @override
  String get searchSeasonLabel => 'Temporada';

  @override
  String get searchMinScoreLabel => 'Nota mínima';

  @override
  String get searchScoreAny => 'Qualquer';

  @override
  String get searchApplyFilters => 'Aplicar filtros';

  @override
  String get searchNoMatchesTitle => 'Nenhum anime correspondente';

  @override
  String searchNoMatchesMessage(String query) {
    return 'Sem resultados para \"$query\". Tente ajustar os filtros ou termos.';
  }

  @override
  String searchFoundResults(int total, String query) {
    return '$total resultados encontrados para \"$query\"';
  }

  @override
  String searchShowingFiltered(int total) {
    return 'Exibindo $total animes filtrados';
  }

  @override
  String get searchClearFilters => 'Limpar filtros';

  @override
  String get searchClearAll => 'Limpar tudo';

  @override
  String get searchLoadingMore => 'Carregando mais animes...';

  @override
  String searchAllLoaded(int count) {
    return 'Todos os resultados carregados ($count títulos)';
  }

  @override
  String get searchChipAll => 'Todos';

  @override
  String get searchChipTvSeries => 'Séries de TV';

  @override
  String get searchChipMovies => 'Filmes';

  @override
  String get searchChipTopAiring => 'Em exibição';

  @override
  String get searchChipCompleted => 'Finalizados';

  @override
  String get searchRecentSearches => 'Buscas recentes';

  @override
  String get searchTrendingSearches => 'Buscas em alta';

  @override
  String get searchExploreByGenre => 'Explorar por gênero';

  @override
  String searchCategoriesCount(int count) {
    return '$count categorias';
  }

  @override
  String get searchExploreByTropeTag => 'Explorar por tema e tag';

  @override
  String get searchPopularRightNow => 'Populares agora';

  @override
  String searchFilterPrefixGenre(String value) {
    return 'Gênero: $value';
  }

  @override
  String searchFilterPrefixTag(String value) {
    return 'Tag: $value';
  }

  @override
  String searchFilterPrefixFormat(String value) {
    return 'Formato: $value';
  }

  @override
  String searchFilterPrefixStatus(String value) {
    return 'Status: $value';
  }

  @override
  String searchFilterPrefixSeason(String value) {
    return 'Temporada: $value';
  }

  @override
  String searchFilterPrefixSort(String value) {
    return 'Ordem: $value';
  }

  @override
  String searchFilterPrefixMin(int percent) {
    return 'Mín: $percent%';
  }

  @override
  String get authSignIn => 'Entrar';

  @override
  String get authSignedInSuccess => 'Login realizado com sucesso';

  @override
  String authWelcomeBack(String appName) {
    return 'Bem-vindo de volta ao $appName';
  }

  @override
  String get authLoginSubtitle =>
      'Acompanhe animes e sincronize seu progresso em todos os dispositivos.';

  @override
  String get authEmailAddress => 'E-mail';

  @override
  String get authEmailRequired => 'Por favor, insira seu e-mail';

  @override
  String get authEmailInvalid => 'Insira um e-mail válido';

  @override
  String get authPassword => 'Senha';

  @override
  String get authPasswordHint => 'Digite sua senha';

  @override
  String get authPasswordRequired => 'Por favor, digite sua senha';

  @override
  String get authForgotPassword => 'Esqueceu a senha?';

  @override
  String get authNoAccount => 'Não tem uma conta?';

  @override
  String get authCreateAccount => 'Criar conta';

  @override
  String authJoinApp(String appName) {
    return 'Junte-se ao $appName';
  }

  @override
  String get authRegisterSubtitle =>
      'Acompanhe, descubra e organize sua jornada nos animes.';

  @override
  String get authUsername => 'Nome de usuário';

  @override
  String get authUsernameMinLength =>
      'O nome de usuário deve ter pelo menos 3 caracteres';

  @override
  String get authUsernameInvalidChars => '3 a 50 caracteres sem espaços';

  @override
  String get authUsernameTaken =>
      'Este nome de usuário já está em uso. Escolha outro.';

  @override
  String get authEmailRegistered =>
      'Este e-mail já está cadastrado. Faça login.';

  @override
  String get authAccountCreated =>
      'Conta criada! Digite o código de verificação enviado para seu e-mail.';

  @override
  String get authPasswordMinHint => 'Mín. 8 caracteres';

  @override
  String get authPasswordMinLength =>
      'A senha deve ter pelo menos 8 caracteres';

  @override
  String get authTermsNotice =>
      'Ao criar uma conta, você concorda com os Termos de Serviço e a Política de Privacidade do AniTrack.';

  @override
  String get authHaveAccount => 'Já tem uma conta?';

  @override
  String get scheduleAiringCalendar => 'Calendário de lançamentos';

  @override
  String get scheduleSubtitle =>
      'Agenda de simulcast e contagens regressivas ao vivo';

  @override
  String get scheduleRefreshTooltip => 'Atualizar agenda';

  @override
  String scheduleAiredMinutesAgo(int minutes) {
    return 'Exibido há ${minutes}m';
  }

  @override
  String scheduleAiredHoursAgo(int hours, int minutes) {
    return 'Exibido há ${hours}h ${minutes}m';
  }

  @override
  String get scheduleAired => 'Exibido';

  @override
  String scheduleInDaysHours(int days, int hours) {
    return 'Em ${days}d ${hours}h';
  }

  @override
  String scheduleInHoursMinutes(int hours, int minutes) {
    return 'Em ${hours}h ${minutes}m';
  }

  @override
  String scheduleInMinutes(int minutes) {
    return 'Em ${minutes}m';
  }

  @override
  String get scheduleAiringNow => 'No ar agora!';

  @override
  String get upcomingTitle => 'Próximos animes';

  @override
  String get upcomingLoading =>
      'Descobrindo próximos animes e datas de estreia...';

  @override
  String get upcomingLoadError =>
      'Não foi possível carregar os próximos animes. Verifique sua conexão.';

  @override
  String upcomingTitlesCount(int count) {
    return '$count títulos';
  }

  @override
  String get upcomingRefreshTooltip => 'Atualizar próximos lançamentos';

  @override
  String get upcomingSubtitle =>
      'Acompanhe anos de estreia previstos, progresso de produção e novos projetos.';

  @override
  String get upcomingFilterAll => 'Todos';

  @override
  String get upcomingFilterScheduled => 'Agendados';

  @override
  String get upcomingFilterInProduction => 'Em produção';

  @override
  String get upcomingFilterJustAnnounced => 'Recém-anunciados';

  @override
  String get upcomingFilterMovies => 'Filmes';

  @override
  String get goBack => 'Voltar';

  @override
  String get scheduleToday => 'Hoje';

  @override
  String get scheduleYesterday => 'Ontem';

  @override
  String get scheduleTomorrow => 'Amanhã';

  @override
  String get scheduleNoBroadcastsTitle =>
      'Sem exibições agendadas para este dia';

  @override
  String get scheduleNoBroadcastsMsg =>
      'Verifique os dias próximos ou volte durante as estreias da temporada.';

  @override
  String epShort(int episode) {
    return 'Ep. $episode';
  }

  @override
  String upcomingNoTitlesForFilter(String filter) {
    return 'Nenhum título encontrado para \"$filter\"';
  }

  @override
  String get upcomingViewAll => 'Ver todos os próximos';

  @override
  String get upcomingViewAllShort => 'Ver tudo';

  @override
  String get upcomingBackToHome => 'Voltar ao Início de Próximos';

  @override
  String get quickPeekCloseTooltip => 'Fechar espiada rápida';

  @override
  String get quickPeekScore => 'Nota';

  @override
  String get quickPeekRating => 'Avaliação';

  @override
  String get quickPeekMatch => 'Afinidade';

  @override
  String get quickPeekTrailer => 'Trailer';

  @override
  String get quickPeekFullDetails => 'Ver detalhes';

  @override
  String get quickPeekStartWatching => 'Começar a assistir';

  @override
  String get quickPeekDecrementEp => 'Diminuir episódio';

  @override
  String get quickPeekIncrementEp => 'Aumentar episódio';

  @override
  String quickPeekEpisodeRecorded(int episode) {
    return 'Episódio $episode registrado';
  }

  @override
  String get quickPeekSignInPrompt => 'Entre para adicionar animes à sua lista';

  @override
  String quickPeekAddedTo(String statusLabel) {
    return 'Adicionado a $statusLabel';
  }

  @override
  String get quickPeekUpdateFailed => 'Não foi possível atualizar a lista';

  @override
  String get playbackPreferredProvider => 'Serviço de streaming preferido';

  @override
  String playbackDefaultOn(String site) {
    return 'Reprodução padrão no $site';
  }

  @override
  String get playbackAutoTrailersTitle =>
      'Abrir trailers automaticamente em player externo';

  @override
  String get playbackAutoTrailersSub =>
      'Abre trailers oficiais no YouTube ou navegador padrão';

  @override
  String get contentFilter18PlusTitle => 'Filtrar conteúdo adulto +18';

  @override
  String get contentFilter18PlusSub =>
      'Oculta títulos +18 em Descobrir, Buscar e Catálogo (Modo seguro)';

  @override
  String get contentFilter18PlusEnabledToast =>
      'Filtro +18 ativado (Modo seguro)';

  @override
  String get contentFilter18PlusDisabledToast =>
      'Filtro +18 desativado (Todos os títulos visíveis)';

  @override
  String get contentSafeModeNotice =>
      'O AniTrack oculta automaticamente metadados explícitos no Modo seguro. Desative apenas se quiser ver séries sem filtro.';

  @override
  String get privacyLearningTitle => 'Aprendizado personalizado';

  @override
  String get privacyLearningSub =>
      'Aprende com suas buscas e hábitos para melhorar recomendações';

  @override
  String get privacyLearningEnabledToast => 'Aprendizado ativado';

  @override
  String get privacyLearningPausedToast =>
      'Aprendizado pausado — sinais não serão registrados';

  @override
  String get privacyTasteInsightsTitle =>
      'Comportamento aprendido e insights de gosto';

  @override
  String get privacyTasteInsightsEmpty =>
      'Toque para ver seus insights de atividade e arquétipo';

  @override
  String privacyTasteInsightsSummary(int count, String archetype) {
    return '$count sinais · Arquétipo: $archetype';
  }

  @override
  String privacyTopLearned(String genres) {
    return 'Principais aprendidos: $genres';
  }

  @override
  String get privacyClearHistoryTitle => 'Limpar histórico de comportamento';

  @override
  String get privacyClearHistorySub =>
      'Apaga eventos armazenados e redefine pesos de recomendação';

  @override
  String get privacyClearHistoryDialogTitle =>
      'Limpar histórico de comportamento?';

  @override
  String get privacyClearHistoryDialogMsg =>
      'Excluir todos os eventos registrados e redefinir seu perfil de recomendações?';

  @override
  String get privacyClearHistoryConfirm => 'Limpar histórico';

  @override
  String get privacyClearHistorySuccess => 'Histórico limpo';

  @override
  String get accountGuestMode => 'Modo convidado';

  @override
  String get accountGuestSubtitle =>
      'Entre para sincronizar sua lista, notas e preferências entre dispositivos.';

  @override
  String get accountResetPassword => 'Redefinir senha';

  @override
  String get accountResetPasswordSub =>
      'Recuperar acesso a uma conta AniTrack existente';

  @override
  String get accountEmailVerified => 'E-mail verificado';

  @override
  String get accountEmailUnverified => 'E-mail não verificado';

  @override
  String get accountEmailVerifiedSub =>
      'Seu e-mail está verificado para alertas de segurança e recuperação.';

  @override
  String get accountEmailUnverifiedSub =>
      'Verifique seu e-mail para ativar a recuperação completa da conta.';

  @override
  String get accountVerifyNow => 'Verificar agora';

  @override
  String get accountChangeResetPassword => 'Alterar ou redefinir senha';

  @override
  String get accountChangeResetPasswordSub =>
      'Enviar código de redefinição para seu e-mail cadastrado';

  @override
  String get accountSignOut => 'Sair';

  @override
  String get accountSignOutSub => 'Encerrar sessão atual neste dispositivo';

  @override
  String get accountSignedOutToast => 'Você saiu da conta';

  @override
  String get storageImportTitle => 'Importar lista de animes';

  @override
  String get storageImportSub =>
      'Cole um backup JSON exportado ou lista formatada';

  @override
  String get storagePasteClipboard => 'Colar da área de transferência';

  @override
  String get storageImportItems => 'Importar itens';

  @override
  String get storagePasteJsonFirst => 'Cole os dados JSON primeiro';

  @override
  String get storageNoValidItems => 'Nenhum item válido encontrado no JSON';

  @override
  String storageImportingCount(int count) {
    return 'Importando $count itens para sua lista local...';
  }

  @override
  String storageImportedCount(int count) {
    return '$count entradas importadas com sucesso';
  }

  @override
  String storageInvalidJson(String error) {
    return 'Formato JSON inválido: $error';
  }

  @override
  String get storageForceSyncTitle =>
      'Forçar sincronização de catálogo, configurações e lista';

  @override
  String get storageSyncGuestSub =>
      'Salvo localmente · entre para sincronizar na nuvem';

  @override
  String get storageSyncingSub =>
      'Sincronizando preferências e dados da conta...';

  @override
  String get storagePendingSyncSub =>
      'Alterações locais aguardando sincronização na nuvem';

  @override
  String get storageSyncedSub =>
      'Configurações e lista sincronizadas com a conta na nuvem';

  @override
  String get storageRefreshedSuccess => 'Atualizado com sucesso';

  @override
  String get storageClearCacheTitle =>
      'Limpar cache offline de imagens e detalhes';

  @override
  String get storageClearCacheSub =>
      'Libera espaço local sem apagar sua lista salva';

  @override
  String get storageClearButton => 'Limpar';

  @override
  String get storageCacheCleared => 'Cache offline limpo com sucesso';

  @override
  String get storageExportWatchlistTitle => 'Exportar lista como JSON';

  @override
  String get storageExportWatchlistSub =>
      'Faça backup completo dos registros na área de transferência';

  @override
  String storageExportedCount(int count) {
    return '$count itens exportados para a área de transferência';
  }

  @override
  String get storageImportWatchlistTitle => 'Importar lista de JSON';

  @override
  String get storageImportWatchlistSub =>
      'Restaure ou migre sua lista a partir de um backup JSON';

  @override
  String get storageExportGdprTitle =>
      'Exportar arquivo de dados pessoais (LGPD/GDPR)';

  @override
  String get storageExportGdprSub =>
      'Baixe todo o seu perfil, notas e lista em JSON';

  @override
  String get storageGdprCopied =>
      'Arquivo de dados pessoais copiado para a área de transferência';

  @override
  String get systemAdminDashboard => 'Painel administrativo';

  @override
  String get systemAdminDashboardSub =>
      'Gerencie itens do catálogo, curadoria e sincronizações';

  @override
  String get systemReportIssue => 'Reportar um problema ou feedback';

  @override
  String get systemReportIssueSub =>
      'Reporte bugs, falhas visuais, dados incorretos ou ideias';

  @override
  String get systemPrivacyPolicy => 'Política de privacidade';

  @override
  String get systemPrivacyPolicySub =>
      'Como o AniTrack protege e processa seus dados';

  @override
  String get systemTerms => 'Termos de serviço';

  @override
  String get systemTermsSub =>
      'Termos de uso, uso justo e políticas da plataforma';

  @override
  String get systemLicenses => 'Licenças de código aberto de terceiros';

  @override
  String get systemLicensesSub =>
      'Ver licenças do Flutter, pacotes e frameworks';

  @override
  String get systemAboutTitle => 'Sobre o AniTrack';

  @override
  String get authResetPasswordTitle => 'Redefinir senha';

  @override
  String get authForgotPasswordHeading => 'Esqueceu a senha';

  @override
  String get authForgotPasswordDesc =>
      'Digite seu e-mail cadastrado e enviaremos um código de 6 dígitos.';

  @override
  String get authSendResetCode => 'Enviar código';

  @override
  String authWaitSeconds(int seconds) {
    return 'Aguarde ${seconds}s';
  }

  @override
  String get authBackToSignIn => 'Voltar ao login';

  @override
  String get authCreateNewPassword => 'Criar nova senha';

  @override
  String authCodeSentTo(String email) {
    return 'Enviamos um código de verificação para $email.';
  }

  @override
  String get authSixDigitResetCode => 'Código de 6 dígitos';

  @override
  String get authNewPassword => 'Nova senha';

  @override
  String get authConfirmPassword => 'Confirmar senha';

  @override
  String get authPasswordsMismatch => 'As senhas não coincidem';

  @override
  String authResendInSeconds(int seconds) {
    return 'Reenviar em ${seconds}s';
  }

  @override
  String get authResendCode => 'Reenviar código';

  @override
  String get authChangeEmail => 'Alterar e-mail';

  @override
  String get authVerifyEmailTitle => 'Verificar e-mail';

  @override
  String get authCheckInbox => 'Verifique sua caixa de entrada';

  @override
  String authEnterSixDigitEmail(String email) {
    return 'Digite o código de 6 dígitos enviado para $email.';
  }

  @override
  String get authEnterSixDigitGeneric =>
      'Digite o código de 6 dígitos enviado para seu e-mail.';

  @override
  String get authSixDigitVerificationCode =>
      'Código de verificação de 6 dígitos';

  @override
  String get authVerifyLater => 'Verificar depois';

  @override
  String get authEmailVerifiedSuccess => 'E-mail verificado com sucesso';

  @override
  String get authCodeSentToast =>
      'Código de verificação enviado para seu e-mail';

  @override
  String get feedTitle => 'Notícias e feed de animes';

  @override
  String get feedPublishNews => 'Publicar notícia';

  @override
  String get feedPublish => 'Publicar';

  @override
  String get feedRefreshTooltip => 'Atualizar feed';

  @override
  String get feedSearchHint => 'Buscar manchetes, anúncios...';

  @override
  String get feedNoPostsTitle => 'Nenhuma publicação encontrada';

  @override
  String get feedEmptySaved =>
      'Salve artigos ou publicações para mantê-los aqui.';

  @override
  String get feedEmptyDefault =>
      'Volte mais tarde ou publique notícias oficiais no Admin Studio.';

  @override
  String get socialTitle => 'Comunidade social';

  @override
  String get socialWritePost => 'Escrever post';

  @override
  String get socialRefreshTooltip => 'Atualizar comunidade';

  @override
  String get socialSearchHint => 'Buscar posts da comunidade...';

  @override
  String get socialNoDrafts => 'Ainda não há rascunhos salvos';

  @override
  String get socialStartConversation => 'Comece a conversa';

  @override
  String get socialFollowingEmpty =>
      'Siga criadores para montar seu feed personalizado.';

  @override
  String get socialDefaultEmpty =>
      'Compartilhe reviews, AMVs/trailers, galerias ou discussões de episódios!';

  @override
  String get socialOpenStudio => 'Abrir estúdio de posts';

  @override
  String get segmentLatest => 'Recentes';

  @override
  String get segmentTrending => 'Em alta';

  @override
  String get segmentFollowing => 'Seguindo';

  @override
  String get segmentSaved => 'Salvos';

  @override
  String get segmentDrafts => 'Rascunhos';

  @override
  String get paginationPrevious => 'Anterior';

  @override
  String get paginationNext => 'Próximo';

  @override
  String paginationPageOf(int page, int total) {
    return 'Página $page de $total';
  }

  @override
  String get detailTitle => 'Detalhes do anime';

  @override
  String get detailBackToDiscover => 'Voltar ao Descobrir';

  @override
  String get detailRefreshTooltip => 'Atualizar detalhes';

  @override
  String get detailReportTooltip => 'Reportar dados incorretos ou problema';

  @override
  String get detailWatchlistStatus => 'Status na lista';

  @override
  String get detailAddToWatchlist => 'Adicionar à lista';

  @override
  String get detailWatchTrailer => 'Ver trailer';

  @override
  String get detailUpdateProgressTitle => 'Atualizar progresso de episódios';

  @override
  String get detailSaveProgress => 'Salvar progresso';

  @override
  String get detailSynopsis => 'Sinopse';

  @override
  String get detailReadMore => 'Ler mais';

  @override
  String get detailShowLess => 'Mostrar menos';

  @override
  String get detailPopularTags => 'Tags populares';

  @override
  String get detailScreenshots => 'Capturas e imagens';

  @override
  String get detailCharactersCast => 'Personagens e elenco de voz';

  @override
  String detailFullCast(int count) {
    return 'Elenco completo ($count)';
  }

  @override
  String get detailStudio => 'Estúdio';

  @override
  String get detailPremiered => 'Estreia';

  @override
  String get detailEpisodes => 'Episódios';

  @override
  String get detailDuration => 'Duração';

  @override
  String get detailSource => 'Fonte';

  @override
  String get detailAiredPeriod => 'Período de exibição';

  @override
  String get privacyDeleteAccountTitle => 'Excluir conta e dados pessoais';

  @override
  String get privacyDeleteAccountSub =>
      'Apague permanentemente sua conta, listas, avaliações e registros na nuvem (LGPD)';

  @override
  String get privacyDeleteConfirmTitle => 'Excluir conta permanentemente?';

  @override
  String get privacyDeleteConfirmMsg =>
      'Esta ação é irreversível. Todos os seus dados de perfil, listas, avaliações, notas e histórico serão apagados para sempre.';

  @override
  String get privacyDeleteConfirmBtn => 'Excluir para sempre';

  @override
  String get privacyDeleteSuccess =>
      'Conta e dados pessoais excluídos com sucesso';

  @override
  String get compareMatrixTitle => 'Matriz comparativa';

  @override
  String get compareSwapSides => 'Trocar lados';

  @override
  String get compareRefresh => 'Atualizar comparação';

  @override
  String get castNoMatchingCharacters =>
      'Nenhum personagem correspondente encontrado';

  @override
  String get episodeNoteRatingLabel => 'Nota do episódio:';

  @override
  String get episodeNoteUnrated => 'Sem nota';

  @override
  String get episodeNoteSpoilerLabel =>
      'Contém spoilers importantes da história';

  @override
  String get episodeNoteSave => 'Salvar nota do episódio';

  @override
  String get episodeNoteUpdate => 'Atualizar nota';

  @override
  String get reportCategoryLabel => 'Categoria do problema';

  @override
  String get reportTitleLabel => 'Título';

  @override
  String get reportDetailsLabel => 'Detalhes e descrição';

  @override
  String get communityTournamentsTitle => 'Torneios de anime';

  @override
  String get communityTierListTitle => 'Estúdio de Tier List';

  @override
  String get communityWatchPartyTitle => 'Sala Watch Party sincronizada';

  @override
  String get communityPostTitle => 'Postagem';

  @override
  String get communityEditPostTitle => 'Editar postagem';

  @override
  String get watchlistEditEntryTitle => 'Editar entrada da lista';

  @override
  String get watchlistEpisodeProgress => 'Progresso de episódios';

  @override
  String get watchlistMyScore => 'Minha nota';

  @override
  String get watchlistTotalRewatches => 'Total de reexibições';

  @override
  String get watchlistPrivateEntry => 'Entrada privada';

  @override
  String get watchlistPrivateEntrySub =>
      'Ocultar do perfil público e feeds de atividade';

  @override
  String get watchlistRemove => 'Remover';

  @override
  String get watchlistSaving => 'Salvando...';

  @override
  String get newEpisodesTitle => 'Novos episódios lançados';

  @override
  String get newEpisodesToday => 'Hoje';

  @override
  String get newEpisodesLast3Days => 'Últimos 3 dias';

  @override
  String get newEpisodesThisWeek => 'Esta semana';

  @override
  String get goblinListHeaderTag => 'LISTA GOBLIN';

  @override
  String get goblinListSubtitle => 'Recomendações semanais selecionadas';

  @override
  String get goblinViewGrid => 'Visualização em grade';

  @override
  String get goblinViewList => 'Visualização em lista';

  @override
  String get goblinConspiracyTitle => 'Conspiração Goblin';

  @override
  String get goblinConspiracyBadge => 'JOGO DE DETETIVE PISTAS GOBLIN';

  @override
  String get goblinMysteryOffline => 'Quadro de mistérios offline';

  @override
  String get goblinMysteryOfflineSub =>
      'Não foi possível carregar as pistas Goblin agora.';

  @override
  String goblinMysteryBoardTab(int count) {
    return 'Mistérios ($count)';
  }

  @override
  String goblinGossipTab(int count) {
    return 'Fofocas ($count)';
  }

  @override
  String get profilePublicProfilesTitle => 'Perfis públicos';

  @override
  String get profilePublicProfilesDisabled => 'Perfis públicos desativados';

  @override
  String get profilePublicProfilesDisabledMsg =>
      'Os perfis públicos foram temporariamente desativados por um administrador.';

  @override
  String get profileTabPosts => 'Publicações';

  @override
  String get profileTabReplies => 'Respostas';

  @override
  String get profileTabMedia => 'Mídia';

  @override
  String get profileTabLikes => 'Curtidas';

  @override
  String get profileTabAnimeLists => 'Animes e listas';

  @override
  String get voiceActorProfileTitle => 'Perfil do dublador';

  @override
  String get voiceActorNoRolesTitle => 'Sem papéis registrados';

  @override
  String get voiceActorNoRolesMsg =>
      'Nenhum papel de voz catalogado para este artista no momento.';

  @override
  String get onboardingPersonalizeTitle => 'Personalize sua conta';

  @override
  String get onboardingPersonalizeSubtitle =>
      'Envie uma foto de perfil, escolha seu nome de usuário e selecione sua região para concluir.';

  @override
  String get onboardingFinishContinue => 'Concluir e continuar';

  @override
  String get onboardingSavingSetup => 'Salvando configuração...';

  @override
  String get anilistCompletingSignIn => 'Concluindo login com AniList';

  @override
  String get anilistConnectionIssue => 'Problema de conexão com AniList';

  @override
  String get anilistReturnToSignIn => 'Voltar para o login';
}
