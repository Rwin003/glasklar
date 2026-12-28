/// German-aware text normalization utilities for diacritic-tolerant offline search.
abstract final class GermanTextNormalizer {
  /// Folds case, whitespace, German umlauts (`ä/ö/ü`), `ß`, and common accents.
  ///
  /// Examples:
  /// - `'über'` → `'uber'`
  /// - `'Straße'` → `'strasse'`
  /// - `'Äpfel'` → `'apfel'`
  /// - `'Öffnungszeiten'` → `'offnungszeiten'`
  static String normalize(String raw) {
    final collapsed = raw
        .trim()
        .toLowerCase()
        .replaceAll(RegExp(r'\s+'), ' ')
        // Decomposed combining diaeresis / accents (NFD)
        .replaceAll(RegExp(r'[\u0300-\u036f]'), '')
        // German sharp-s and umlauts
        .replaceAll('ß', 'ss')
        .replaceAll('ä', 'a')
        .replaceAll('ö', 'o')
        .replaceAll('ü', 'u')
        // Common Latin loanword diacritics
        .replaceAll(RegExp(r'[áàâ]'), 'a')
        .replaceAll(RegExp(r'[éèê]'), 'e')
        .replaceAll(RegExp(r'[íìî]'), 'i')
        .replaceAll(RegExp(r'[óòô]'), 'o')
        .replaceAll(RegExp(r'[úùû]'), 'u');
    return collapsed;
  }

  /// Escapes SQLite `LIKE` wildcard characters (`\`, `%`, `_`) using `\`.
  static String escapeLikePattern(String raw) {
    return raw
        .replaceAll(r'\', r'\\')
        .replaceAll('%', r'\%')
        .replaceAll('_', r'\_');
  }
}
