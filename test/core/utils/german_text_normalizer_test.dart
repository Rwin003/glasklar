import 'package:deutschflow/core/utils/german_text_normalizer.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('normalizes German umlauts, sharp-s, case, and whitespace', () {
    expect(GermanTextNormalizer.normalize('über'), 'uber');
    expect(GermanTextNormalizer.normalize('Straße'), 'strasse');
    expect(GermanTextNormalizer.normalize('Äpfel'), 'apfel');
    expect(GermanTextNormalizer.normalize('Öffnungszeiten'), 'offnungszeiten');
    expect(GermanTextNormalizer.normalize('  Große   Übung  '), 'grosse ubung');
    // Handles decomposed NFD diaeresis as well.
    expect(GermanTextNormalizer.normalize('u\u0308ber'), 'uber');
    expect(GermanTextNormalizer.normalize('Café'), 'cafe');
  });

  test('escapes SQLite LIKE wildcards safely', () {
    expect(GermanTextNormalizer.escapeLikePattern(r'100%_a\b'), r'100\%\_a\\b');
  });
}
