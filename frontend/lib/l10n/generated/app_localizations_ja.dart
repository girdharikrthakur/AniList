// ignore: unused_import
import 'package:intl/intl.dart' as intl;
import 'app_localizations.dart';

// ignore_for_file: type=lint

/// The translations for Japanese (`ja`).
class AppLocalizationsJa extends AppLocalizations {
  AppLocalizationsJa([String locale = 'ja']) : super(locale);

  @override
  String get appTitle => 'AniTrack';

  @override
  String get navAppSubtitle => 'アニメトラッカー';

  @override
  String get navDiscover => '発見';

  @override
  String get navDiscoverTooltip => '発見・トレンド';

  @override
  String get navFeed => 'フィード';

  @override
  String get navFeedTooltip => 'アニメニュース・公式フィード';

  @override
  String get navSocial => 'ソーシャル';

  @override
  String get navSocialTooltip => 'コミュニティラウンジ・投稿';

  @override
  String get navSearch => '検索';

  @override
  String get navSearchTooltip => 'アニメ作品を検索';

  @override
  String get navMyList => 'マイリスト';

  @override
  String get navMyListTooltip => '視聴リスト';

  @override
  String get navSettings => '設定';

  @override
  String get navSettingsTooltip => '設定';

  @override
  String get collapseSidebar => 'サイドバーを折りたたむ';

  @override
  String get expandSidebar => 'サイドバーを展開';

  @override
  String get switchAppearance => '外観を切り替え';

  @override
  String get lightTheme => 'ライトテーマ';

  @override
  String get darkTheme => 'ダークテーマ';

  @override
  String get backToTop => 'トップへ戻る';

  @override
  String get pressBackAgainToExit => 'もう一度押すと終了します';

  @override
  String get backgroundActivity => 'バックグラウンド処理...';

  @override
  String get back => '戻る';

  @override
  String get cancel => 'キャンセル';

  @override
  String get confirm => '確定';

  @override
  String get save => '保存';

  @override
  String get close => '閉じる';

  @override
  String get done => '完了';

  @override
  String get retry => '再試行';

  @override
  String get returnHome => 'ホームに戻る';

  @override
  String get search => '検索';

  @override
  String get loading => '読み込み中...';

  @override
  String get errorDisplayRenderingException => '表示レンダリングエラー';

  @override
  String get settingsTitle => '設定';

  @override
  String get settingsAndPreferences => '設定と環境設定';

  @override
  String get settingsCatAccount => 'アカウントとセキュリティ';

  @override
  String get settingsCatAppearance => '外観とテーマ';

  @override
  String get settingsCatPlayback => '配信と再生';

  @override
  String get settingsCatContent => 'コンテンツとセーフティ';

  @override
  String get settingsCatPrivacy => '視聴分析とプライバシー';

  @override
  String get settingsCatStorage => 'データ・ストレージ・バックアップ';

  @override
  String get settingsCatActivity => 'バックグラウンドアクティビティ';

  @override
  String get settingsCatSystem => 'システムと情報';

  @override
  String get settingsSummaryGuest => 'ゲストモード · 同期するにはサインイン';

  @override
  String get settingsSummaryVerified => '認証済み';

  @override
  String get settingsSummaryUnverified => '未認証';

  @override
  String settingsSummaryAccount(String email, String verificationStatus) {
    return '$email · $verificationStatus';
  }

  @override
  String get settingsSummaryModeDark => 'ダーク';

  @override
  String get settingsSummaryModeLight => 'ライト';

  @override
  String get settingsSummaryModeSystem => 'システム';

  @override
  String settingsSummaryAppearance(
    String presetName,
    String modeLabel,
    String fontName,
  ) {
    return '$presetName · $modeLabelモード · $fontName';
  }

  @override
  String get settingsSummaryAuto => '自動';

  @override
  String get settingsSummaryAutoTrailersOn => '予告編自動再生 オン';

  @override
  String get settingsSummaryAutoTrailersOff => '予告編自動再生 オフ';

  @override
  String settingsSummaryPlayback(String provider, String trailerStatus) {
    return '$provider · $trailerStatus';
  }

  @override
  String get settingsSummarySafeFiltered => 'セーフモード（18+ フィルター有効）';

  @override
  String get settingsSummarySafeUnfiltered => 'セーフモード（フィルター無効）';

  @override
  String get settingsSummaryPrivacyOn => 'パーソナライズ学習 オン · 好み分析';

  @override
  String get settingsSummaryPrivacyOff => '学習一時停止 · プライベートモード';

  @override
  String get settingsSummaryStorage => 'クラウド同期 · キャッシュとJSONバックアップ';

  @override
  String settingsSummaryActivityRunning(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count件のバックグラウンドタスクを実行中',
    );
    return '$_temp0';
  }

  @override
  String get settingsSummaryActivityIdle => 'すべてのサービスが最新です';

  @override
  String settingsSummarySystem(String version) {
    return 'v$version · ライセンスと法的情報';
  }

  @override
  String get appearanceThemeMode => 'テーマモード';

  @override
  String get appearanceThemeModeDarkDesc => 'ダークモード（アニメ向けスレート配色）';

  @override
  String get appearanceThemeModeLightDesc => 'ライトモード（明るくすっきり）';

  @override
  String get appearanceThemeModeSystemDesc => 'システム設定に従う';

  @override
  String get appearanceChooseThemeMode => 'テーマモードを選択';

  @override
  String get appearanceDarkMode => 'ダークモード';

  @override
  String get appearanceDarkModeSub => '深みのあるスレート配色';

  @override
  String get appearanceLightMode => 'ライトモード';

  @override
  String get appearanceLightModeSub => '明るく清潔感のあるスタイル';

  @override
  String get appearanceSystemDefault => 'システムデフォルト';

  @override
  String get appearanceSystemDefaultSub => 'OSの外観設定に従う';

  @override
  String get appearanceAccentPreset => 'アクセントプリセット';

  @override
  String get appearanceOledTitle => 'OLED ピュアブラックモード';

  @override
  String get appearanceOledSub => '有機ELディスプレイ向けの完全な黒（#000000）表示';

  @override
  String get appearanceGlassmorphismTitle => 'フロスト・グラスモーフィズム';

  @override
  String get appearanceGlassmorphismSub => '柔らかい影と背景ぼかしを備えたボーダーレスな半透明カード';

  @override
  String get appearanceTypographyTitle => 'タイポグラフィとフォント';

  @override
  String get appearanceTypographyDialogTitle => 'フォントを選択';

  @override
  String get appearanceTypographyDialogSub => 'タイトル・本文・ラベルのフォントファミリーを選択';

  @override
  String get appearanceFontSizeTitle => '文字・フォントサイズ';

  @override
  String get appearanceFontSizeSub => 'カード、メニュー、詳細画面の文字サイズを調整します';

  @override
  String get appearanceFontSizeReset => 'リセット';

  @override
  String get appearanceAppLanguageTitle => 'アプリの表示言語';

  @override
  String get appearanceAppLanguageDialogTitle => 'アプリの言語を選択';

  @override
  String get appearanceAppLanguageDialogSub => 'メニュー・ラベル・ナビゲーションの言語を設定します';

  @override
  String get appearanceAppLanguageSystem => 'システムデフォルト';

  @override
  String appearanceAppLanguageSystemSub(String resolvedName) {
    return '端末の言語に従う（$resolvedName）';
  }

  @override
  String appearanceLanguageApplied(String languageName) {
    return 'アプリの言語を「$languageName」に変更しました';
  }

  @override
  String get appearanceTitleLanguageTitle => 'アニメタイトルの表示言語';

  @override
  String get appearanceTitleLanguageDialogTitle => 'タイトル表示言語';

  @override
  String get appearanceTitleLanguageRomaji => 'ローマ字';

  @override
  String get appearanceTitleLanguageRomajiDesc => 'ローマ字（例: Sousou no Frieren）';

  @override
  String get appearanceTitleLanguageEnglish => '英語';

  @override
  String get appearanceTitleLanguageEnglishDesc =>
      '英語（例: Frieren: Beyond Journey\'s End）';

  @override
  String get appearanceTitleLanguageNative => '日本語（原題）';

  @override
  String get appearanceTitleLanguageNativeDesc => '日本語（例: 葬送のフリーレン）';

  @override
  String get appearanceLivePreviewTitle => 'テーマとフォントのライブプレビュー';

  @override
  String appearanceLivePreviewSampleMeta(String genres, String episodes) {
    return '$genres · $episodes';
  }

  @override
  String episodeCount(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '全$count話',
    );
    return '$_temp0';
  }

  @override
  String get statusReleasing => '放送中';

  @override
  String get statusFinished => '放送終了';

  @override
  String get statusNotYetReleased => '放送予定';

  @override
  String get statusCancelled => '中止';

  @override
  String get statusHiatus => '休止中';

  @override
  String get formatTv => 'TVアニメ';

  @override
  String get formatTvShort => 'ショートTV';

  @override
  String get formatMovie => '劇場版';

  @override
  String get formatSpecial => '特別編';

  @override
  String get formatOva => 'OVA';

  @override
  String get formatOna => 'ONA';

  @override
  String get formatMusic => 'ミュージック';

  @override
  String get seasonSpring => '春';

  @override
  String get seasonSummer => '夏';

  @override
  String get seasonFall => '秋';

  @override
  String get seasonWinter => '冬';

  @override
  String get watchlistWatching => '視聴中';

  @override
  String get watchlistCompleted => '視聴完了';

  @override
  String get watchlistPlanToWatch => '視聴予定';

  @override
  String get watchlistPaused => '一時中断';

  @override
  String get watchlistDropped => '視聴中止';

  @override
  String get genreAction => 'アクション';

  @override
  String get genreAdventure => 'アドベンチャー';

  @override
  String get genreComedy => 'コメディ';

  @override
  String get genreDrama => 'ドラマ';

  @override
  String get genreEcchi => 'エッチ';

  @override
  String get genreFantasy => 'ファンタジー';

  @override
  String get genreHorror => 'ホラー';

  @override
  String get genreMahouShoujo => '魔法少女';

  @override
  String get genreMecha => 'メカ';

  @override
  String get genreMusic => '音楽';

  @override
  String get genreMystery => 'ミステリー';

  @override
  String get genrePsychological => '心理';

  @override
  String get genreRomance => '恋愛';

  @override
  String get genreSciFi => 'SF';

  @override
  String get genreSliceOfLife => '日常';

  @override
  String get genreSports => 'スポーツ';

  @override
  String get genreSupernatural => '超常現象';

  @override
  String get genreThriller => 'スリラー';

  @override
  String epsShort(int count) {
    return '$count話';
  }

  @override
  String get quickPeek => 'クイックプレビュー';

  @override
  String get releaseTagInProduction => '制作中';

  @override
  String get releaseTagJustAnnounced => '制作発表';

  @override
  String get tryAgain => '再試行';

  @override
  String get reportIssue => '問題を報告';

  @override
  String hoursShort(String hours) {
    return '$hours時間';
  }

  @override
  String get discoverLoadingCatalog => 'アニメカタログを読み込み中...';

  @override
  String get discoverSearchTooltip => 'アニメを検索';

  @override
  String get discoverWeeklySchedule => '週間放送スケジュール';

  @override
  String get discoverWeeklyScheduleSub => 'サイマル放送・配信カウントダウン・今日の最新話をチェック';

  @override
  String get discoverOpenCalendar => 'カレンダーを開く';

  @override
  String get discoverUpcomingAnime => '新作アニメ予定';

  @override
  String get discoverTournaments => 'トーナメント';

  @override
  String get discoverTierListStudio => 'ティアリスト作成';

  @override
  String get discoverVersusCompare => '作品比較';

  @override
  String get discoverVibeSearch => '雰囲気検索';

  @override
  String get discoverWatchParty => 'ウォッチパーティ';

  @override
  String get discoverSeeAll => 'すべて見る';

  @override
  String get discoverNoAnimeFound => 'アニメが見つかりません';

  @override
  String get discoverPicksTonight => '今夜のおすすめピックアップ';

  @override
  String get discoverPickedForYou => 'あなたへのおすすめ · 好み学習';

  @override
  String discoverSignalsCount(int count) {
    return '$count件のシグナル';
  }

  @override
  String get discoverTrendingNow => '今トレンド';

  @override
  String get discoverTrendingAnime => 'トレンドアニメ';

  @override
  String get discoverFall2024Popular => '2024年秋の人気作';

  @override
  String get discoverFall2024Anime => '2024年秋アニメ';

  @override
  String get discoverTopActionAdventure => '人気アクション＆アドベンチャー';

  @override
  String get discoverActionAdventure => 'アクション＆アドベンチャー';

  @override
  String get discoverRomanceDramaHits => '恋愛・ドラマ名作選';

  @override
  String get discoverRomanceDrama => '恋愛・ドラマ';

  @override
  String get discoverAllTimeMasterpieces => '歴代名作コレクション';

  @override
  String get discoverSliceOfLifeRelaxing => '日常・癒やし系';

  @override
  String get discoverSliceOfLifeAnime => '日常系アニメ';

  @override
  String get discoverPsychologicalMindGames => '心理戦・サスペンス';

  @override
  String get discoverPsychologicalAnime => '心理アニメ';

  @override
  String get discoverSciFiCyberpunk => 'SF・サイバーパンク';

  @override
  String get discoverSciFiAnime => 'SFアニメ';

  @override
  String get watchlistTitle => 'マイ視聴リスト';

  @override
  String get watchlistCloseSearch => '検索を閉じる';

  @override
  String get watchlistFilterTooltip => 'リスト内を検索';

  @override
  String get watchlistSignIn => 'サインイン';

  @override
  String get watchlistRefresh => '更新';

  @override
  String get watchlistStatTotal => '合計';

  @override
  String get watchlistStatEpisodes => '話数';

  @override
  String get watchlistStatHours => '時間';

  @override
  String get watchlistStatRating => '平均評価';

  @override
  String get watchlistFilterHint => '現在のリストをタイトルで絞り込む...';

  @override
  String watchlistEmptyTitle(String statusLabel) {
    return '「$statusLabel」に作品がありません';
  }

  @override
  String get watchlistEmptyGuest => 'サインインすると、すべての端末間で視聴リストを同期・管理できます。';

  @override
  String get watchlistEmptyAuth => '発見・検索、または下のトレンド作品からこのリストに追加できます。';

  @override
  String get watchlistSignInNow => '今すぐサインイン';

  @override
  String get watchlistInspirationHeader => '作品をお探しですか？トレンドアニメ';

  @override
  String get watchlistExploreMore => 'もっと探す';

  @override
  String get watchlistWatchAction => '視聴する';

  @override
  String get watchlistAddAction => '追加';

  @override
  String watchlistAddedToast(String title, String statusLabel) {
    return '「$title」を$statusLabelに追加しました';
  }

  @override
  String watchlistAddFailedToast(String title, String statusLabel) {
    return '「$title」を$statusLabelに追加できませんでした';
  }

  @override
  String get watchlistSignInToSaveToast => 'クラウド視聴リストに保存するにはサインインしてください';

  @override
  String get searchInputHint => 'タイトル・タグ・ジャンルで検索...';

  @override
  String get searchClearTooltip => '検索をクリア';

  @override
  String get searchFilteredLabel => '絞り込み中';

  @override
  String get searchFiltersLabel => 'フィルター';

  @override
  String get searchFilterModalTitle => '絞り込みと並び替え';

  @override
  String get searchResetAll => 'すべてリセット';

  @override
  String get searchSortOrder => '並び順';

  @override
  String get searchSortPopularity => '人気順';

  @override
  String get searchSortScore => '高評価順';

  @override
  String get searchSortTrending => 'トレンド順';

  @override
  String get searchSortYear => '公開年';

  @override
  String get searchSortTitle => 'タイトル順';

  @override
  String get searchGenresLabel => 'ジャンル';

  @override
  String searchSelectedCount(int count) {
    return '$count件選択';
  }

  @override
  String get searchTropesTagsLabel => '要素・タグ';

  @override
  String get searchFormatLabel => '形式';

  @override
  String get searchStatusLabel => '放送状況';

  @override
  String get searchSeasonLabel => 'シーズン';

  @override
  String get searchMinScoreLabel => '最低スコア';

  @override
  String get searchScoreAny => '指定なし';

  @override
  String get searchApplyFilters => 'フィルターを適用';

  @override
  String get searchNoMatchesTitle => '一致するアニメが見つかりません';

  @override
  String searchNoMatchesMessage(String query) {
    return '「$query」の結果はありません。条件やキーワードを変更してください。';
  }

  @override
  String searchFoundResults(int total, String query) {
    return '「$query」で$total件ヒット';
  }

  @override
  String searchShowingFiltered(int total) {
    return '絞り込み結果 $total件を表示中';
  }

  @override
  String get searchClearFilters => 'フィルター解除';

  @override
  String get searchClearAll => 'すべてクリア';

  @override
  String get searchLoadingMore => 'さらに読み込み中...';

  @override
  String searchAllLoaded(int count) {
    return 'すべての結果を表示済み（$count作品）';
  }

  @override
  String get searchChipAll => 'すべて';

  @override
  String get searchChipTvSeries => 'TVシリーズ';

  @override
  String get searchChipMovies => '映画';

  @override
  String get searchChipTopAiring => '放送中の人気作';

  @override
  String get searchChipCompleted => '完結済み';

  @override
  String get searchRecentSearches => '最近の検索';

  @override
  String get searchTrendingSearches => '人気の検索ワード';

  @override
  String get searchExploreByGenre => 'ジャンルから探す';

  @override
  String searchCategoriesCount(int count) {
    return '$countカテゴリー';
  }

  @override
  String get searchExploreByTropeTag => 'テーマ・タグから探す';

  @override
  String get searchPopularRightNow => '今人気の作品';

  @override
  String searchFilterPrefixGenre(String value) {
    return 'ジャンル: $value';
  }

  @override
  String searchFilterPrefixTag(String value) {
    return 'タグ: $value';
  }

  @override
  String searchFilterPrefixFormat(String value) {
    return '形式: $value';
  }

  @override
  String searchFilterPrefixStatus(String value) {
    return '状況: $value';
  }

  @override
  String searchFilterPrefixSeason(String value) {
    return 'シーズン: $value';
  }

  @override
  String searchFilterPrefixSort(String value) {
    return '並び: $value';
  }

  @override
  String searchFilterPrefixMin(int percent) {
    return '最低: $percent%';
  }

  @override
  String get authSignIn => 'サインイン';

  @override
  String get authSignedInSuccess => 'サインインしました';

  @override
  String authWelcomeBack(String appName) {
    return '$appNameへおかえりなさい';
  }

  @override
  String get authLoginSubtitle => 'アニメを記録し、すべての端末で視聴状況を同期しましょう。';

  @override
  String get authEmailAddress => 'メールアドレス';

  @override
  String get authEmailRequired => 'メールアドレスを入力してください';

  @override
  String get authEmailInvalid => '有効なメールアドレスを入力してください';

  @override
  String get authPassword => 'パスワード';

  @override
  String get authPasswordHint => 'パスワードを入力';

  @override
  String get authPasswordRequired => 'パスワードを入力してください';

  @override
  String get authForgotPassword => 'パスワードをお忘れですか？';

  @override
  String get authNoAccount => 'アカウントをお持ちでないですか？';

  @override
  String get authCreateAccount => 'アカウント作成';

  @override
  String authJoinApp(String appName) {
    return '$appNameに参加';
  }

  @override
  String get authRegisterSubtitle => 'アニメの発見・記録・整理をもっと楽しく。';

  @override
  String get authUsername => 'ユーザー名';

  @override
  String get authUsernameMinLength => 'ユーザー名は3文字以上で入力してください';

  @override
  String get authUsernameInvalidChars => 'スペースなしの3〜50文字';

  @override
  String get authUsernameTaken => 'このユーザー名はすでに使用されています。別の名前を選択してください。';

  @override
  String get authEmailRegistered => 'このメールアドレスはすでに登録されています。サインインしてください。';

  @override
  String get authAccountCreated => 'アカウントを作成しました！メールに送信された認証コードを入力してください。';

  @override
  String get authPasswordMinHint => '8文字以上';

  @override
  String get authPasswordMinLength => 'パスワードは8文字以上である必要があります';

  @override
  String get authTermsNotice =>
      'アカウントを作成すると、AniTrackの利用規約およびプライバシーポリシーに同意したことになります。';

  @override
  String get authHaveAccount => 'すでにアカウントをお持ちですか？';

  @override
  String get scheduleAiringCalendar => '放送カレンダー';

  @override
  String get scheduleSubtitle => 'サイマル放送予定とリアルタイムカウントダウン';

  @override
  String get scheduleRefreshTooltip => 'スケジュールを更新';

  @override
  String scheduleAiredMinutesAgo(int minutes) {
    return '$minutes分前に放送';
  }

  @override
  String scheduleAiredHoursAgo(int hours, int minutes) {
    return '$hours時間$minutes分前に放送';
  }

  @override
  String get scheduleAired => '放送済み';

  @override
  String scheduleInDaysHours(int days, int hours) {
    return 'あと$days日$hours時間';
  }

  @override
  String scheduleInHoursMinutes(int hours, int minutes) {
    return 'あと$hours時間$minutes分';
  }

  @override
  String scheduleInMinutes(int minutes) {
    return 'あと$minutes分';
  }

  @override
  String get scheduleAiringNow => 'ただいま放送中！';

  @override
  String get upcomingTitle => '新作アニメ予定';

  @override
  String get upcomingLoading => '新作アニメと公開日を取得中...';

  @override
  String get upcomingLoadError => '新作アニメを読み込めませんでした。接続を確認してください。';

  @override
  String upcomingTitlesCount(int count) {
    return '$count作品';
  }

  @override
  String get upcomingRefreshTooltip => '新作リリースを更新';

  @override
  String get upcomingSubtitle => '公開予定年、制作状況、最新発表プロジェクトをチェックできます。';

  @override
  String get upcomingFilterAll => 'すべて';

  @override
  String get upcomingFilterScheduled => '放送予定';

  @override
  String get upcomingFilterInProduction => '制作中';

  @override
  String get upcomingFilterJustAnnounced => '新規発表';

  @override
  String get upcomingFilterMovies => '映画';

  @override
  String get goBack => '戻る';

  @override
  String get scheduleToday => '今日';

  @override
  String get scheduleYesterday => '昨日';

  @override
  String get scheduleTomorrow => '明日';

  @override
  String get scheduleNoBroadcastsTitle => 'この日の放送予定はありません';

  @override
  String get scheduleNoBroadcastsMsg => '前後の曜日や新シーズンの開始時期に再度ご確認ください。';

  @override
  String epShort(int episode) {
    return '第$episode話';
  }

  @override
  String upcomingNoTitlesForFilter(String filter) {
    return '「$filter」に該当する作品がありません';
  }

  @override
  String get upcomingViewAll => 'すべての新作予定を表示';

  @override
  String get upcomingViewAllShort => 'すべて表示';

  @override
  String get upcomingBackToHome => '公開予定ホームに戻る';

  @override
  String get quickPeekCloseTooltip => 'クイックプレビューを閉じる';

  @override
  String get quickPeekScore => 'スコア';

  @override
  String get quickPeekRating => '評価';

  @override
  String get quickPeekMatch => '相性度';

  @override
  String get quickPeekTrailer => '予告編';

  @override
  String get quickPeekFullDetails => '詳細を見る';

  @override
  String get quickPeekStartWatching => '視聴を開始';

  @override
  String get quickPeekDecrementEp => '話数を1減らす';

  @override
  String get quickPeekIncrementEp => '話数を1増やす';

  @override
  String quickPeekEpisodeRecorded(int episode) {
    return '第$episode話を記録しました';
  }

  @override
  String get quickPeekSignInPrompt => '視聴リストに追加するにはサインインしてください';

  @override
  String quickPeekAddedTo(String statusLabel) {
    return '「$statusLabel」に追加しました';
  }

  @override
  String get quickPeekUpdateFailed => '視聴リストを更新できませんでした';

  @override
  String get playbackPreferredProvider => '優先配信サービス';

  @override
  String playbackDefaultOn(String site) {
    return '$siteで優先再生';
  }

  @override
  String get playbackAutoTrailersTitle => '予告編を外部プレーヤーで自動再生';

  @override
  String get playbackAutoTrailersSub => '公式予告編をYouTubeまたは標準ブラウザーで開きます';

  @override
  String get contentFilter18PlusTitle => '18+ 成人向けコンテンツをフィルター';

  @override
  String get contentFilter18PlusSub =>
      '発見・検索・カタログ全体で18禁・成人向け作品を非表示にします（セーフモード）';

  @override
  String get contentFilter18PlusEnabledToast => '18+ フィルターを有効にしました（セーフモード）';

  @override
  String get contentFilter18PlusDisabledToast => '18+ フィルターを無効にしました（すべての作品を表示）';

  @override
  String get contentSafeModeNotice =>
      'セーフモード有効時は露骨な表現を含むメタデータを自動で非表示にします。無修正の検索結果を表示したい場合のみオフにしてください。';

  @override
  String get privacyLearningTitle => 'パーソナライズ行動学習';

  @override
  String get privacyLearningSub => '検索履歴・閲覧時間・視聴傾向からおすすめ精度を向上させます';

  @override
  String get privacyLearningEnabledToast => '行動学習を有効にしました';

  @override
  String get privacyLearningPausedToast => '行動学習を一時停止しました — シグナルは記録されません';

  @override
  String get privacyTasteInsightsTitle => '学習済み傾向とテイスト分析';

  @override
  String get privacyTasteInsightsEmpty => 'タップしてアクティビティ分析と好みタイプを表示';

  @override
  String privacyTasteInsightsSummary(int count, String archetype) {
    return '$count件のシグナル · タイプ: $archetype';
  }

  @override
  String privacyTopLearned(String genres) {
    return 'よく見るジャンル: $genres';
  }

  @override
  String get privacyClearHistoryTitle => '学習済み行動履歴を消去';

  @override
  String get privacyClearHistorySub => '保存された行動イベントを削除し、おすすめの学習重みをリセットします';

  @override
  String get privacyClearHistoryDialogTitle => '行動履歴を消去しますか？';

  @override
  String get privacyClearHistoryDialogMsg =>
      '記録されたすべての行動イベントを削除し、学習プロフィールをリセットしますか？';

  @override
  String get privacyClearHistoryConfirm => '履歴を消去';

  @override
  String get privacyClearHistorySuccess => '行動履歴を消去しました';

  @override
  String get accountGuestMode => 'ゲストモード';

  @override
  String get accountGuestSubtitle => 'サインインして視聴リスト・評価・設定をすべての端末で同期します。';

  @override
  String get accountResetPassword => 'パスワードをリセット';

  @override
  String get accountResetPasswordSub => '既存のAniTrackアカウントへのアクセスを回復します';

  @override
  String get accountEmailVerified => 'メール認証済み';

  @override
  String get accountEmailUnverified => 'メール未認証';

  @override
  String get accountEmailVerifiedSub => 'セキュリティ通知とアカウント復旧のためにメールアドレスが認証されています。';

  @override
  String get accountEmailUnverifiedSub => '完全なアカウント復旧を有効にするにはメールアドレスを認証してください。';

  @override
  String get accountVerifyNow => '今すぐ認証';

  @override
  String get accountChangeResetPassword => 'パスワードの変更・リセット';

  @override
  String get accountChangeResetPasswordSub => '登録済みメールアドレスにリセットコードを送信します';

  @override
  String get accountSignOut => 'サインアウト';

  @override
  String get accountSignOutSub => 'この端末の現在のセッションを終了します';

  @override
  String get accountSignedOutToast => 'サインアウトしました';

  @override
  String get storageImportTitle => '視聴リストをインポート';

  @override
  String get storageImportSub => 'エクスポートしたJSONバックアップまたはリストを貼り付けてください';

  @override
  String get storagePasteClipboard => 'クリップボードから貼り付け';

  @override
  String get storageImportItems => 'インポート実行';

  @override
  String get storagePasteJsonFirst => '先にJSONデータを貼り付けてください';

  @override
  String get storageNoValidItems => 'JSON内に有効なアニメ項目が見つかりません';

  @override
  String storageImportingCount(int count) {
    return '$count件をローカル視聴リストにインポート中...';
  }

  @override
  String storageImportedCount(int count) {
    return '$count件のアニメをインポートしました';
  }

  @override
  String storageInvalidJson(String error) {
    return '無効なJSON形式です: $error';
  }

  @override
  String get storageForceSyncTitle => 'カタログ・設定・視聴リストを強制同期';

  @override
  String get storageSyncGuestSub => 'ローカル保存中 · クラウド同期にはサインインが必要です';

  @override
  String get storageSyncingSub => '設定とアカウントデータを同期中...';

  @override
  String get storagePendingSyncSub => 'クラウド同期待ちのローカル変更があります';

  @override
  String get storageSyncedSub => '設定と視聴リストはクラウドと同期済みです';

  @override
  String get storageRefreshedSuccess => '正常に同期・更新されました';

  @override
  String get storageClearCacheTitle => 'オフライン画像・詳細キャッシュを消去';

  @override
  String get storageClearCacheSub => '保存済み視聴リストを削除せずに端末の空き容量を確保します';

  @override
  String get storageClearButton => '消去';

  @override
  String get storageCacheCleared => 'オフラインアニメキャッシュを消去しました';

  @override
  String get storageExportWatchlistTitle => '視聴リストをJSONでエクスポート';

  @override
  String get storageExportWatchlistSub => 'すべての視聴記録をクリップボードにバックアップします';

  @override
  String storageExportedCount(int count) {
    return '$count件の視聴リストをクリップボードにコピーしました';
  }

  @override
  String get storageImportWatchlistTitle => 'JSONから視聴リストをインポート';

  @override
  String get storageImportWatchlistSub => 'JSONバックアップから視聴リストを復元・移行します';

  @override
  String get storageExportGdprTitle => '個人データアーカイブをエクスポート (GDPR)';

  @override
  String get storageExportGdprSub => 'プロフィール・評価・メモ・視聴リストの全データをJSONで取得します';

  @override
  String get storageGdprCopied => 'GDPR個人データアーカイブをクリップボードにコピーしました';

  @override
  String get systemAdminDashboard => '管理ダッシュボード';

  @override
  String get systemAdminDashboardSub => '作品データの管理・特集枠の編集・カタログ同期を実行します';

  @override
  String get systemReportIssue => '不具合の報告・フィードバック';

  @override
  String get systemReportIssueSub => 'バグ・表示崩れ・データ誤り・機能アイデアを報告できます';

  @override
  String get systemPrivacyPolicy => 'プライバシーポリシー';

  @override
  String get systemPrivacyPolicySub => 'AniTrackによるデータの保護・取り扱いについて';

  @override
  String get systemTerms => '利用規約';

  @override
  String get systemTermsSub => '利用条件・フェアユース・プラットフォーム規約';

  @override
  String get systemLicenses => 'サードパーティ製オープンソースライセンス';

  @override
  String get systemLicensesSub => 'Flutterおよび各パッケージ・フレームワークのライセンスを表示';

  @override
  String get systemAboutTitle => 'AniTrackについて';

  @override
  String get authResetPasswordTitle => 'パスワード再設定';

  @override
  String get authForgotPasswordHeading => 'パスワードをお忘れですか';

  @override
  String get authForgotPasswordDesc => '登録済みのメールアドレスを入力すると、再設定用の6桁のコードを送信します。';

  @override
  String get authSendResetCode => '再設定コードを送信';

  @override
  String authWaitSeconds(int seconds) {
    return 'あと$seconds秒';
  }

  @override
  String get authBackToSignIn => 'サインインに戻る';

  @override
  String get authCreateNewPassword => '新しいパスワードを作成';

  @override
  String authCodeSentTo(String email) {
    return '$email宛に認証コードを送信しました。';
  }

  @override
  String get authSixDigitResetCode => '6桁の再設定コード';

  @override
  String get authNewPassword => '新しいパスワード';

  @override
  String get authConfirmPassword => 'パスワード確認';

  @override
  String get authPasswordsMismatch => 'パスワードが一致しません';

  @override
  String authResendInSeconds(int seconds) {
    return '$seconds秒後に再送信';
  }

  @override
  String get authResendCode => 'コードを再送信';

  @override
  String get authChangeEmail => 'メールを変更';

  @override
  String get authVerifyEmailTitle => 'メール認証';

  @override
  String get authCheckInbox => '受信トレイを確認';

  @override
  String authEnterSixDigitEmail(String email) {
    return '$emailに送信された6桁の認証コードを入力してください。';
  }

  @override
  String get authEnterSixDigitGeneric => 'メールに送信された6桁の認証コードを入力してください。';

  @override
  String get authSixDigitVerificationCode => '6桁の認証コード';

  @override
  String get authVerifyLater => '後で認証する';

  @override
  String get authEmailVerifiedSuccess => 'メールを認証しました';

  @override
  String get authCodeSentToast => '認証コードをメールに送信しました';

  @override
  String get feedTitle => 'アニメニュース・フィード';

  @override
  String get feedPublishNews => 'ニュース投稿';

  @override
  String get feedPublish => '投稿';

  @override
  String get feedRefreshTooltip => 'フィードを更新';

  @override
  String get feedSearchHint => '見出し・お知らせを検索...';

  @override
  String get feedNoPostsTitle => '投稿が見つかりません';

  @override
  String get feedEmptySaved => '記事や投稿をブックマークするとここに表示されます。';

  @override
  String get feedEmptyDefault => '後ほど再度確認するか、管理スタジオから公式ニュースを公開してください。';

  @override
  String get socialTitle => 'コミュニティ';

  @override
  String get socialWritePost => '投稿を作成';

  @override
  String get socialRefreshTooltip => 'コミュニティを更新';

  @override
  String get socialSearchHint => 'コミュニティ投稿を検索...';

  @override
  String get socialNoDrafts => '保存された下書きはありません';

  @override
  String get socialStartConversation => '会話を始めよう';

  @override
  String get socialFollowingEmpty => '投稿者をフォローして自分だけのタイムラインを作りましょう。';

  @override
  String get socialDefaultEmpty => 'レビュー、AMV・予告編、画像ギャラリー、各話の感想を共有しましょう！';

  @override
  String get socialOpenStudio => '投稿スタジオを開く';

  @override
  String get segmentLatest => '新着';

  @override
  String get segmentTrending => 'トレンド';

  @override
  String get segmentFollowing => 'フォロー中';

  @override
  String get segmentSaved => '保存済み';

  @override
  String get segmentDrafts => '下書き';

  @override
  String get paginationPrevious => '前へ';

  @override
  String get paginationNext => '次へ';

  @override
  String paginationPageOf(int page, int total) {
    return '$page / $total ページ';
  }

  @override
  String get detailTitle => '作品詳細';

  @override
  String get detailBackToDiscover => '発見に戻る';

  @override
  String get detailRefreshTooltip => '詳細を更新';

  @override
  String get detailReportTooltip => '情報の誤りや不具合を報告';

  @override
  String get detailWatchlistStatus => '視聴ステータス';

  @override
  String get detailAddToWatchlist => '視聴リストに追加';

  @override
  String get detailWatchTrailer => '予告編を見る';

  @override
  String get detailUpdateProgressTitle => '視聴話数を更新';

  @override
  String get detailSaveProgress => '進捗を保存';

  @override
  String get detailSynopsis => 'あらすじ';

  @override
  String get detailReadMore => '続きを読む';

  @override
  String get detailShowLess => '閉じる';

  @override
  String get detailPopularTags => '関連タグ';

  @override
  String get detailScreenshots => '場面カット・ギャラリー';

  @override
  String get detailCharactersCast => 'キャラクター・声優';

  @override
  String detailFullCast(int count) {
    return '全キャスト ($count)';
  }

  @override
  String get detailStudio => '制作スタジオ';

  @override
  String get detailPremiered => '放送開始';

  @override
  String get detailEpisodes => '話数';

  @override
  String get detailDuration => '時間';

  @override
  String get detailSource => '原作';

  @override
  String get detailAiredPeriod => '放送期間';

  @override
  String get privacyDeleteAccountTitle => 'アカウントと個人データを削除';

  @override
  String get privacyDeleteAccountSub => 'アカウント、リスト、評価、クラウド記録を完全に消去します (GDPR)';

  @override
  String get privacyDeleteConfirmTitle => 'アカウントを完全に削除しますか？';

  @override
  String get privacyDeleteConfirmMsg =>
      'この操作は取り消せません。プロフィール、ウォッチリスト、評価、メモ、履歴がすべて完全に削除されます。';

  @override
  String get privacyDeleteConfirmBtn => '完全に削除';

  @override
  String get privacyDeleteSuccess => 'アカウントと個人データを削除しました';

  @override
  String get compareMatrixTitle => 'アニメ比較マトリックス';

  @override
  String get compareSwapSides => '左右を入れ替え';

  @override
  String get compareRefresh => '比較を更新';

  @override
  String get castNoMatchingCharacters => '一致するキャラクターが見つかりません';

  @override
  String get episodeNoteRatingLabel => 'エピソード評価:';

  @override
  String get episodeNoteUnrated => '未評価';

  @override
  String get episodeNoteSpoilerLabel => '重要なネタバレを含む';

  @override
  String get episodeNoteSave => 'エピソードメモを保存';

  @override
  String get episodeNoteUpdate => 'メモを更新';

  @override
  String get reportCategoryLabel => '問題のカテゴリ';

  @override
  String get reportTitleLabel => 'タイトル';

  @override
  String get reportDetailsLabel => '詳細と説明';

  @override
  String get communityTournamentsTitle => 'アニメトーナメント';

  @override
  String get communityTierListTitle => 'ティアリストスタジオ';

  @override
  String get communityWatchPartyTitle => '同時視聴ルーム';

  @override
  String get communityPostTitle => '投稿';

  @override
  String get communityEditPostTitle => '投稿を編集';

  @override
  String get watchlistEditEntryTitle => '視聴リスト項目を編集';

  @override
  String get watchlistEpisodeProgress => '視聴エピソード進捗';

  @override
  String get watchlistMyScore => '自分のスコア';

  @override
  String get watchlistTotalRewatches => '再視聴回数';

  @override
  String get watchlistPrivateEntry => '非公開エントリ';

  @override
  String get watchlistPrivateEntrySub => '公開プロフィールとアクティビティから非表示にする';

  @override
  String get watchlistRemove => '削除';

  @override
  String get watchlistSaving => '保存中...';

  @override
  String get newEpisodesTitle => '新着エピソード配信';

  @override
  String get newEpisodesToday => '今日';

  @override
  String get newEpisodesLast3Days => '直近3日間';

  @override
  String get newEpisodesThisWeek => '今週';

  @override
  String get goblinListHeaderTag => 'ゴブリンリスト';

  @override
  String get goblinListSubtitle => '週間厳選おすすめ作品';

  @override
  String get goblinViewGrid => 'グリッド表示';

  @override
  String get goblinViewList => 'リスト表示';

  @override
  String get goblinConspiracyTitle => 'ゴブリン陰謀ボード';

  @override
  String get goblinConspiracyBadge => 'ゴブリン手がかり推理ゲーム';

  @override
  String get goblinMysteryOffline => 'ミステリーボード接続エラー';

  @override
  String get goblinMysteryOfflineSub => '現在ゴブリンの手がかりを読み込めません。';

  @override
  String goblinMysteryBoardTab(int count) {
    return '推理ボード ($count)';
  }

  @override
  String goblinGossipTab(int count) {
    return 'ゴブリン噂話 ($count)';
  }

  @override
  String get profilePublicProfilesTitle => '公開プロフィール';

  @override
  String get profilePublicProfilesDisabled => '公開プロフィールは無効です';

  @override
  String get profilePublicProfilesDisabledMsg =>
      '公開ユーザープロフィールは管理者により一時的に無効化されています。';

  @override
  String get profileTabPosts => '投稿';

  @override
  String get profileTabReplies => '返信';

  @override
  String get profileTabMedia => 'メディア';

  @override
  String get profileTabLikes => 'いいね';

  @override
  String get profileTabAnimeLists => 'アニメとリスト';

  @override
  String get voiceActorProfileTitle => '声優プロフィール';

  @override
  String get voiceActorNoRolesTitle => '登録された出演作品なし';

  @override
  String get voiceActorNoRolesMsg => 'この声優の出演キャラクターはまだ登録されていません。';

  @override
  String get onboardingPersonalizeTitle => 'アカウントをカスタマイズ';

  @override
  String get onboardingPersonalizeSubtitle =>
      'プロフィール画像を設定し、ユーザー名と地域を選んでAniTrackの初期設定を完了してください。';

  @override
  String get onboardingFinishContinue => '完了して続行';

  @override
  String get onboardingSavingSetup => '設定を保存中...';

  @override
  String get anilistCompletingSignIn => 'AniListログインを完了中';

  @override
  String get anilistConnectionIssue => 'AniList接続エラー';

  @override
  String get anilistReturnToSignIn => 'ログイン画面に戻る';
}
