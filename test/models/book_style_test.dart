import 'package:anx_reader/models/book_style.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('preserves every paragraph spacing slider value when reloading', () {
    for (var step = 0; step <= 10; step++) {
      final spacing = step / 2;
      final style = BookStyle(paragraphSpacing: spacing);

      expect(BookStyle.fromJson(style.toJson()).paragraphSpacing, spacing);
    }
  });

  test('falls back for paragraph spacing outside the slider range', () {
    for (final spacing in [-0.5, 5.5]) {
      final style = BookStyle(paragraphSpacing: spacing);

      expect(BookStyle.fromJson(style.toJson()).paragraphSpacing, 1.5);
    }
  });
}
