import 'package:flutter_test/flutter_test.dart';
import 'package:tinda_track_v2/utils/csv.dart';

void main() {
  group('csvEscape', () {
    test('leaves plain values untouched', () {
      expect(csvEscape('Milo Sachet'), 'Milo Sachet');
      expect(csvEscape(15.5), '15.5');
      expect(csvEscape(42), '42');
    });

    test('returns empty string for null', () {
      expect(csvEscape(null), '');
    });

    test('quotes values containing commas', () {
      expect(csvEscape('Chips, large'), '"Chips, large"');
    });

    test('doubles embedded quotes', () {
      expect(csvEscape('3" pack'), '"3"" pack"');
    });

    test('quotes newlines', () {
      expect(csvEscape('line1\nline2'), '"line1\nline2"');
    });
  });

  group('csvRow', () {
    test('joins with commas and escapes as needed', () {
      final row = csvRow(['Datu Puti', 15.0, 10, 'YES']);
      expect(row, 'Datu Puti,15.0,10,YES');
    });

    test('mixed dangerous values', () {
      final row = csvRow(['a,b', 'c"d']);
      expect(row, '"a,b","c""d"');
    });
  });
}
