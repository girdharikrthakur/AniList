import 'dart:math' as math;
import 'package:anitrack/shared/models/anime_model.dart';

/// Client-side multilingual, missing-word, and typo-tolerant matcher for instant anime search.
class AnimeSearchMatcher {
  AnimeSearchMatcher._();

  static const Set<String> _stopwords = {
    'the',
    'of',
    'a',
    'an',
    'and',
    'or',
    'in',
    'on',
    'to',
    'for',
    'at',
    'by',
    'with',
    'no',
    'na',
    'ni',
    'wa',
    'ga',
    'wo',
    'de',
    'kara',
  };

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

  static String _foldAccents(String input) {
    const map = {
      'á': 'a', 'à': 'a', 'â': 'a', 'ä': 'a', 'ã': 'a', 'å': 'a', 'ā': 'a',
      'é': 'e', 'è': 'e', 'ê': 'e', 'ë': 'e', 'ē': 'e',
      'í': 'i', 'ì': 'i', 'î': 'i', 'ï': 'i', 'ī': 'i',
      'ó': 'o', 'ò': 'o', 'ô': 'o', 'ö': 'o', 'õ': 'o', 'ō': 'o',
      'ú': 'u', 'ù': 'u', 'û': 'u', 'ü': 'u', 'ū': 'u',
      'ñ': 'n', 'ç': 'c',
    };
    final sb = StringBuffer();
    for (var i = 0; i < input.length; i++) {
      final ch = input[i];
      sb.write(map[ch] ?? ch);
    }
    return sb.toString();
  }

  /// Normalizes punctuation, apostrophes, accents, and casing for consistent matching.
  static String normalizeText(String? raw) {
    if (raw == null || raw.isEmpty) return '';
    final folded = _foldAccents(raw.toLowerCase())
        .replaceAll("'", '')
        .replaceAll('\u2019', '')
        .replaceAll('`', '');
    return folded
        .replaceAll(RegExp(r'[:\-–—_.,!?;:/\\()\[\]{}"+~]+'), ' ')
        .replaceAll(RegExp(r'\s+'), ' ')
        .trim();
  }

  static String _singularStem(String tok) {
    if (tok.length <= 3) return tok;
    if (tok.endsWith('ies') && tok.length >= 5) {
      return '${tok.substring(0, tok.length - 3)}y';
    }
    if (tok.endsWith('es') && tok.length >= 5) {
      final c = tok[tok.length - 3];
      if (c == 'o' || c == 's' || c == 'x' || c == 'z' || c == 'h') {
        return tok.substring(0, tok.length - 2);
      }
    }
    if (tok.endsWith('s') && !tok.endsWith('ss') && tok.length >= 4) {
      return tok.substring(0, tok.length - 1);
    }
    return tok;
  }

  /// Computes bounded OSA/Damerau-Levenshtein edit distance (transpositions cost 1 edit).
  static int editDistance(String a, String b, {int maxDist = 2}) {
    if ((a.length - b.length).abs() > maxDist) return maxDist + 1;
    if (a == b) return 0;
    if (a.isEmpty) return b.length;
    if (b.isEmpty) return a.length;

    var prev2 = List<int>.generate(b.length + 1, (j) => j);
    var prev1 = List<int>.generate(b.length + 1, (j) => j);
    var curr = List<int>.filled(b.length + 1, 0);

    for (var i = 1; i <= a.length; i++) {
      curr[0] = i;
      var rowMin = curr[0];
      final ca = a.codeUnitAt(i - 1);
      for (var j = 1; j <= b.length; j++) {
        final cb = b.codeUnitAt(j - 1);
        final cost = ca == cb ? 0 : 1;
        var val = math.min(
          math.min(curr[j - 1] + 1, prev1[j] + 1),
          prev1[j - 1] + cost,
        );
        if (i > 1 &&
            j > 1 &&
            ca == b.codeUnitAt(j - 2) &&
            a.codeUnitAt(i - 2) == cb) {
          val = math.min(val, prev2[j - 2] + 1);
        }
        curr[j] = val;
        if (val < rowMin) rowMin = val;
      }
      if (rowMin > maxDist) return maxDist + 1;
      final tmp = prev2;
      prev2 = prev1;
      prev1 = curr;
      curr = tmp;
    }
    return prev1[b.length];
  }

  static int _allowedEditDistance(int lenA, int lenB) {
    final m = math.max(lenA, lenB);
    if (m <= 3) return 0;
    if (m <= 6) return 1;
    if (m <= 10) return 2;
    return 3;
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

    if (q.length >= 5) {
      for (final entry in localizedGenreAliases.entries) {
        if (entry.key.length < 5) continue;
        final d = editDistance(q, entry.key, maxDist: 1);
        if (d <= 1) return entry.value;
      }
    }
    return null;
  }

  static double _scoreSingleToken(
    String qTok,
    List<String> titleTokens,
    List<String> titlePairs, {
    required bool allowFuzzy,
  }) {
    final qStem = _singularStem(qTok);
    var best = 0.0;

    for (final tTok in titleTokens) {
      if (qTok == tTok) return 1.0;
      final tStem = _singularStem(tTok);
      if (qStem == tStem) {
        best = math.max(best, 0.96);
        continue;
      }
      if (qTok.length >= 2 && tTok.startsWith(qTok)) {
        final coverage = qTok.length / math.max(tTok.length, 1);
        best = math.max(best, 0.84 + 0.12 * coverage);
        continue;
      }
      if (!allowFuzzy) continue;

      if (qTok.length >= 4 && tTok.length >= 4 && tTok.contains(qTok)) {
        best = math.max(best, 0.78);
        continue;
      }

      var maxD = _allowedEditDistance(qTok.length, tTok.length);
      if (maxD == 0 && qStem.length >= 4 && tStem.length >= 4) {
        maxD = 1;
      }
      if (maxD > 0 && qTok.length >= 4 && tTok.length >= 3) {
        var dist = editDistance(qTok, tTok, maxDist: maxD);
        if (dist > maxD && (qStem != qTok || tStem != tTok)) {
          dist = editDistance(qStem, tStem, maxDist: maxD);
        }
        if (dist <= maxD) {
          final denom = math.max(qTok.length, math.max(tTok.length, 1));
          final sim = 0.94 - (dist / denom) * 0.55;
          best = math.max(best, math.max(0.68, sim));
        }
      }
    }

    if (allowFuzzy && best < 0.85 && qTok.length >= 5) {
      for (final pair in titlePairs) {
        if (qTok == pair) return 0.93;
        if (pair.startsWith(qTok)) {
          best = math.max(best, 0.84);
          continue;
        }
        final maxD = _allowedEditDistance(qTok.length, pair.length);
        if (maxD > 0 && (qTok.length - pair.length).abs() <= maxD) {
          final dist = editDistance(qTok, pair, maxDist: maxD);
          if (dist <= maxD) {
            best = math.max(
              best,
              math.max(0.70, 0.90 - (dist / math.max(pair.length, 1)) * 0.50),
            );
          }
        }
      }
    }
    return best;
  }

  static double _scoreTitle(
    String qRawLower,
    String qNorm,
    List<String> qTokens,
    String? titleRaw, {
    required bool allowFuzzy,
  }) {
    if (titleRaw == null || titleRaw.isEmpty) return 0.0;
    final lowerRaw = titleRaw.toLowerCase();
    if (qRawLower.length >= 2 && lowerRaw.contains(qRawLower)) {
      final posBonus = lowerRaw.startsWith(qRawLower) ? 3.0 : 0.0;
      return 92.0 + posBonus + 6.0 * (qRawLower.length / math.max(lowerRaw.length, 1));
    }

    final titleNorm = normalizeText(titleRaw);
    if (titleNorm.isEmpty) return 0.0;
    if (titleNorm == qNorm) return 100.0;
    if (qNorm.length >= 2 && titleNorm.contains(qNorm)) {
      final posBonus = titleNorm.startsWith(qNorm) ? 3.0 : 0.0;
      return 88.0 + posBonus + 7.0 * (qNorm.length / math.max(titleNorm.length, 1));
    }

    final tTokens = titleNorm.split(' ').where((t) => t.isNotEmpty).toList();
    if (tTokens.isEmpty) return 0.0;

    if (qNorm.length == 1) {
      for (final tok in tTokens) {
        if (tok.startsWith(qNorm)) return 86.0;
      }
      return 0.0;
    }

    final qCompact = qTokens.join();
    final tCompact = tTokens.join();
    if (qCompact.length >= 5 && tCompact.contains(qCompact)) {
      final posBonus = tCompact.startsWith(qCompact) ? 2.0 : 0.0;
      return 84.0 + posBonus + 6.0 * (qCompact.length / math.max(tCompact.length, 1));
    }

    final titlePairs = <String>[
      for (var i = 0; i < tTokens.length - 1; i++) '${tTokens[i]}${tTokens[i + 1]}',
    ];

    final contentQ = qTokens.where((t) => !_stopwords.contains(t)).toList();
    final evalTokens = contentQ.isNotEmpty ? contentQ : qTokens;
    final uniqueEval = <String>[];
    final seen = <String>{};
    for (final tok in evalTokens) {
      if (seen.add(tok)) uniqueEval.add(tok);
    }

    final matchedScores = <double>[];
    for (final qTok in uniqueEval) {
      final s = _scoreSingleToken(qTok, tTokens, titlePairs, allowFuzzy: allowFuzzy);
      if (s >= 0.68) matchedScores.add(s);
    }

    final n = uniqueEval.length;
    if (n == 0 || matchedScores.isEmpty) {
      if (allowFuzzy && qCompact.length >= 6 && (qCompact.length - tCompact.length).abs() <= 4) {
        final maxD = math.min(3, math.max(1, tCompact.length ~/ 6));
        final dist = editDistance(qCompact, tCompact, maxDist: maxD);
        if (dist <= maxD) return 76.0 - dist * 4.0;
      }
      return 0.0;
    }

    final matchedCnt = matchedScores.length;
    if (n <= 2 && matchedCnt < n) return 0.0;
    if (n >= 3) {
      final minRequired = math.max(2, (n * 0.66).ceil());
      if (matchedCnt < minRequired) return 0.0;
    }

    final avgTokenScore = matchedScores.reduce((a, b) => a + b) / matchedCnt;
    final requiredAvg = n >= 3 ? 0.74 : 0.72;
    if (avgTokenScore < requiredAvg) return 0.0;

    final queryCoverage = matchedCnt / n;
    final tContent = tTokens.where((t) => !_stopwords.contains(t)).toSet();
    final titleDenom = tContent.isNotEmpty ? tContent.length : tTokens.toSet().length;
    final titleCoverage = math.min(1.0, matchedCnt / math.max(titleDenom, 1));

    var fillerBonus = 0.0;
    if (qTokens.length > contentQ.length && contentQ.isNotEmpty) {
      final tSet = tTokens.toSet();
      var stopHits = 0;
      for (final tok in qTokens) {
        if (_stopwords.contains(tok) && tSet.contains(tok)) stopHits++;
      }
      fillerBonus = math.min(3.0, stopHits * 1.0);
    }

    return math.min(
      97.5,
      50.0 * queryCoverage * avgTokenScore +
          26.0 * avgTokenScore +
          14.0 * titleCoverage +
          fillerBonus,
    );
  }

  /// Scores [anime] relevance in `[0.0, 100.0]` against [rawQuery] across titles and genres.
  static double scoreQuickIndexMatch(
    AnimeModel anime,
    String rawQuery, {
    String? resolvedGenre,
    bool allowFuzzyTitle = false,
  }) {
    final qRawLower = rawQuery.trim().toLowerCase();
    if (qRawLower.isEmpty) return 100.0;

    final qNorm = normalizeText(rawQuery);
    final qTokens = qNorm.split(' ').where((t) => t.isNotEmpty).toList();
    if (qTokens.isEmpty && qRawLower.isEmpty) return 100.0;

    var best = 0.0;
    for (final title in [anime.titleRomaji, anime.titleEnglish, anime.titleNative]) {
      final s = _scoreTitle(
        qRawLower,
        qNorm,
        qTokens,
        title,
        allowFuzzy: allowFuzzyTitle,
      );
      if (s > best) best = s;
    }

    if (best < 80.0) {
      for (final g in anime.genres) {
        final lowerG = g.toLowerCase();
        if (qRawLower.length >= 3 && lowerG.contains(qRawLower)) {
          best = math.max(best, 78.0);
        } else if (resolvedGenre != null && lowerG == resolvedGenre.toLowerCase()) {
          best = math.max(best, 76.0);
        }
      }
    }
    return best;
  }

  /// Checks whether [anime] matches [rawQuery] by title, native title, genre, missing words, or typos.
  static bool matchesQuickIndex(
    AnimeModel anime,
    String rawQuery, {
    String? resolvedGenre,
    bool allowFuzzyTitle = false,
  }) {
    if (rawQuery.trim().isEmpty) return true;
    return scoreQuickIndexMatch(
          anime,
          rawQuery,
          resolvedGenre: resolvedGenre,
          allowFuzzyTitle: allowFuzzyTitle,
        ) >
        0.0;
  }
}
