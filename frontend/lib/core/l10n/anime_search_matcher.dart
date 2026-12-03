import 'dart:math' as math;
import 'package:anitrack/shared/models/anime_model.dart';

/// Client-side multilingual and typo-tolerant matcher for instant anime search.
class AnimeSearchMatcher {
  AnimeSearchMatcher._();

  /// Maps Tier 1 localized genre names and common aliases back to canonical AniList genres.
  static const Map<String, String> localizedGenreAliases = {
    // Japanese
    'アクション': 'Action',
    'アドベンチャー': 'Adventure',
    '冒険': 'Adventure',
    'コメディ': 'Comedy',
    'ドラマ': 'Drama',
    'エッチ': 'Ecchi',
    'ファンタジー': 'Fantasy',
    'ホラー': 'Horror',
    '魔法少女': 'Mahou Shoujo',
    'メカ': 'Mecha',
    'ロボット': 'Mecha',
    '音楽': 'Music',
    'ミステリー': 'Mystery',
    '心理': 'Psychological',
    '恋愛': 'Romance',
    'ロマンス': 'Romance',
    'sf': 'Sci-Fi',
    'サイエンスフィクション': 'Sci-Fi',
    '日常': 'Slice of Life',
    'スポーツ': 'Sports',
    '超常現象': 'Supernatural',
    'スリラー': 'Thriller',

    // Spanish
    'acción': 'Action',
    'accion': 'Action',
    'aventura': 'Adventure',
    'comedia': 'Comedy',
    'fantasía': 'Fantasy',
    'fantasia': 'Fantasy',
    'terror': 'Horror',
    'chicas mágicas': 'Mahou Shoujo',
    'chicas magicas': 'Mahou Shoujo',
    'música': 'Music',
    'musica': 'Music',
    'misterio': 'Mystery',
    'psicológico': 'Psychological',
    'psicologico': 'Psychological',
    'ciencia ficción': 'Sci-Fi',
    'ciencia ficcion': 'Sci-Fi',
    'recuentos de la vida': 'Slice of Life',
    'deportes': 'Sports',
    'sobrenatural': 'Supernatural',
    'suspense': 'Thriller',

    // Portuguese
    'ação': 'Action',
    'acao': 'Action',
    'comédia': 'Comedy',
    'garota mágica': 'Mahou Shoujo',
    'garota magica': 'Mahou Shoujo',
    'mistério': 'Mystery',
    'ficção científica': 'Sci-Fi',
    'ficcao cientifica': 'Sci-Fi',
    'cotidiano': 'Slice of Life',
    'esportes': 'Sports',

    // French
    'aventure': 'Adventure',
    'comédie': 'Comedy',
    'comedie': 'Comedy',
    'drame': 'Drama',
    'fantaisie': 'Fantasy',
    'horreur': 'Horror',
    'magical girl': 'Mahou Shoujo',
    'musique': 'Music',
    'mystère': 'Mystery',
    'mystere': 'Mystery',
    'psychologique': 'Psychological',
    'science-fiction': 'Sci-Fi',
    'science fiction': 'Sci-Fi',
    'tranche de vie': 'Slice of Life',
    'sport': 'Sports',
    'surnaturel': 'Supernatural',

    // Hindi
    'एक्शन': 'Action',
    'रोमांच': 'Adventure',
    'कॉमेडी': 'Comedy',
    'ड्रामा': 'Drama',
    'एच्ची': 'Ecchi',
    'फ़ैंटेसी': 'Fantasy',
    'फैंटेसी': 'Fantasy',
    'हॉरर': 'Horror',
    'जादुई लड़की': 'Mahou Shoujo',
    'मेका': 'Mecha',
    'संगीत': 'Music',
    'रहस्य': 'Mystery',
    'मनोवैज्ञानिक': 'Psychological',
    'रोमांस': 'Romance',
    'साइ-फ़ाई': 'Sci-Fi',
    'साइ-फाई': 'Sci-Fi',
    'स्लाइस ऑफ़ लाइफ़': 'Slice of Life',
    'खेल': 'Sports',
    'अलौकिक': 'Supernatural',
    'थ्रिलर': 'Thriller',
  };

  static const List<String> canonicalGenres = [
    'Action',
    'Adventure',
    'Comedy',
    'Drama',
    'Ecchi',
    'Fantasy',
    'Horror',
    'Mahou Shoujo',
    'Mecha',
    'Music',
    'Mystery',
    'Psychological',
    'Romance',
    'Sci-Fi',
    'Slice of Life',
    'Sports',
    'Supernatural',
    'Thriller',
  ];

  /// Computes Levenshtein edit distance bounded by [maxDist] for fast early exit.
  static int editDistance(String a, String b, {int maxDist = 2}) {
    if ((a.length - b.length).abs() > maxDist) return maxDist + 1;
    if (a == b) return 0;
    if (a.isEmpty) return b.length;
    if (b.isEmpty) return a.length;

    var prev = List<int>.generate(b.length + 1, (j) => j);
    var curr = List<int>.filled(b.length + 1, 0);

    for (var i = 1; i <= a.length; i++) {
      curr[0] = i;
      var rowMin = curr[0];
      for (var j = 1; j <= b.length; j++) {
        final cost = a.codeUnitAt(i - 1) == b.codeUnitAt(j - 1) ? 0 : 1;
        final val = math.min(
          math.min(curr[j - 1] + 1, prev[j] + 1),
          prev[j - 1] + cost,
        );
        curr[j] = val;
        if (val < rowMin) rowMin = val;
      }
      if (rowMin > maxDist) return maxDist + 1;
      final tmp = prev;
      prev = curr;
      curr = tmp;
    }
    return prev[b.length];
  }

  /// Resolves a user query (including localized genre names or 1-2 char typos) to a canonical genre.
  static String? resolveGenreQuery(String rawQuery, {Iterable<String>? extraGenres}) {
    final q = rawQuery.trim().toLowerCase();
    if (q.isEmpty) return null;

    final aliasHit = localizedGenreAliases[q];
    if (aliasHit != null) return aliasHit;

    final candidates = <String>{
      ...canonicalGenres,
      ...?extraGenres,
    };

    for (final g in candidates) {
      if (g.toLowerCase() == q) return g;
    }

    if (q.length < 4) return null;
    final maxDist = q.length >= 7 ? 2 : 1;
    String? best;
    var bestDist = maxDist + 1;

    for (final g in candidates) {
      final lower = g.toLowerCase();
      final d = editDistance(q, lower, maxDist: maxDist);
      if (d < bestDist) {
        bestDist = d;
        best = g;
      }
    }

    if (best != null) return best;

    // Also allow 1-char typo against localized genre aliases (length >= 5)
    if (q.length >= 5) {
      for (final entry in localizedGenreAliases.entries) {
        if (entry.key.length < 5) continue;
        final d = editDistance(q, entry.key, maxDist: 1);
        if (d <= 1) return entry.value;
      }
    }
    return null;
  }

  /// Checks whether [anime] matches [rawQuery] by title, native title, genre, or fuzzy match.
  static bool matchesQuickIndex(
    AnimeModel anime,
    String rawQuery, {
    String? resolvedGenre,
    bool allowFuzzyTitle = false,
  }) {
    final q = rawQuery.trim().toLowerCase();
    if (q.isEmpty) return true;

    final romaji = anime.titleRomaji.toLowerCase();
    final english = anime.titleEnglish?.toLowerCase() ?? '';
    final native = anime.titleNative?.toLowerCase() ?? '';

    if (romaji.contains(q) || english.contains(q) || native.contains(q)) {
      return true;
    }

    for (final g in anime.genres) {
      final lowerG = g.toLowerCase();
      if (q.length >= 3 && lowerG.contains(q)) return true;
      if (resolvedGenre != null && lowerG == resolvedGenre.toLowerCase()) {
        return true;
      }
    }

    if (allowFuzzyTitle && q.length >= 5) {
      final maxDist = q.length >= 8 ? 2 : 1;
      for (final title in [romaji, english]) {
        if (title.isEmpty) continue;
        final tokens = title.split(RegExp(r'[\s:\-–—/]+'));
        for (final tok in tokens) {
          if (tok.length < 4) continue;
          if (editDistance(q, tok, maxDist: maxDist) <= maxDist) {
            return true;
          }
        }
      }
    }
    return false;
  }
}
