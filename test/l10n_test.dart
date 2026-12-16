import 'package:draw_app/l10n.dart';
import 'package:draw_app/translations.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('every supported language has every UI string', () {
    final english = kStrings['en']!;
    expect(english, isNotEmpty);
    expect(kStrings.keys, unorderedEquals(appLanguages.map((lang) => lang.code)));

    for (final language in appLanguages) {
      final table = kStrings[language.code];
      expect(table, isNotNull, reason: language.code);
      expect(
        table!.keys.toSet(),
        english.keys.toSet(),
        reason: language.code,
      );
      for (final entry in table.entries) {
        expect(entry.value.trim(), isNotEmpty, reason: '${language.code}.${entry.key}');
      }
    }
  });
}
