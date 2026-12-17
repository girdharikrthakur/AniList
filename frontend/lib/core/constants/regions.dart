/// ISO-3166 alpha-2 country/region catalog for account region selection
/// and regional dub/streaming personalization.
class AniRegionOption {
  final String code;
  final String name;

  const AniRegionOption(this.code, this.name);

  String get displayLabel => '$name ($code)';
}

class AniRegions {
  AniRegions._();

  static const List<AniRegionOption> supported = [
    AniRegionOption('IN', 'India'),
    AniRegionOption('US', 'United States'),
    AniRegionOption('JP', 'Japan'),
    AniRegionOption('GB', 'United Kingdom'),
    AniRegionOption('CA', 'Canada'),
    AniRegionOption('AU', 'Australia'),
    AniRegionOption('DE', 'Germany'),
    AniRegionOption('FR', 'France'),
    AniRegionOption('BR', 'Brazil'),
    AniRegionOption('MX', 'Mexico'),
    AniRegionOption('ES', 'Spain'),
    AniRegionOption('IT', 'Italy'),
    AniRegionOption('KR', 'South Korea'),
    AniRegionOption('ID', 'Indonesia'),
    AniRegionOption('PH', 'Philippines'),
    AniRegionOption('MY', 'Malaysia'),
    AniRegionOption('SG', 'Singapore'),
    AniRegionOption('TH', 'Thailand'),
    AniRegionOption('VN', 'Vietnam'),
    AniRegionOption('NL', 'Netherlands'),
    AniRegionOption('SE', 'Sweden'),
    AniRegionOption('NO', 'Norway'),
    AniRegionOption('PL', 'Poland'),
    AniRegionOption('AE', 'United Arab Emirates'),
    AniRegionOption('SA', 'Saudi Arabia'),
    AniRegionOption('NZ', 'New Zealand'),
    AniRegionOption('AR', 'Argentina'),
    AniRegionOption('CL', 'Chile'),
  ];

  static String? normalizeCode(String? raw) {
    final clean = raw?.trim().toUpperCase();
    if (clean == null || clean.length != 2) return null;
    return clean;
  }

  static String labelFor(String? rawCode) {
    final code = normalizeCode(rawCode);
    if (code == null) return 'Not set';
    for (final entry in supported) {
      if (entry.code == code) return entry.displayLabel;
    }
    return code;
  }
}
