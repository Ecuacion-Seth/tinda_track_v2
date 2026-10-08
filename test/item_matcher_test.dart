import 'dart:ui';
import 'package:flutter_test/flutter_test.dart';
import 'package:tinda_track_v2/services/object_detection_service.dart';
import 'package:tinda_track_v2/utils/item_matcher.dart';

import 'test_support.dart';

void main() {
  final items = [
    makeItem(name: 'Milo Sachet 24g'),
    makeItem(id: 'i2', name: 'Kopiko Blanca', barcode: null),
    makeItem(
      id: 'i3',
      name: '555 Sardines in Tomato Sauce',
      categoryId: 'cat_canned',
      barcode: null,
    ),
    makeItem(id: 'i4', name: 'Datu Puti Vinegar 200ml', barcode: null),
  ];

  group('extractKeywords', () {
    test('normalizes case and punctuation, drops short words', () {
      final keywords = extractKeywords([
        'Cocoa Drink!',
        'a to of',
        "Brand-Name's extra",
      ]);
      expect(keywords.contains('cocoa'), isTrue);
      expect(keywords.contains('drink'), isTrue);
      expect(keywords.contains('brand'), isTrue);
      expect(keywords.contains('extra'), isTrue);
      expect(keywords.contains('to'), isFalse);
      expect(keywords.contains('of'), isFalse);
    });

    test('drops purely numeric tokens (price tags, barcodes)', () {
      final keywords = extractKeywords(['4800361397003', 'P25.00 each']);
      expect(keywords.contains('4800361397003'), isFalse);
      expect(keywords.contains('25'), isFalse);
      expect(keywords.contains('00'), isFalse);
    });
  });

  group('matchItemsToKeywords', () {
    test('matches by product name words', () {
      final matches = matchItemsToKeywords(items, ['milo', 'sachet']);
      expect(matches.map((m) => m.name), contains('Milo Sachet 24g'));
    });

    test('ranks items with more keyword hits first', () {
      final matches = matchItemsToKeywords(items, ['sardines', 'tomato']);
      expect(matches.first.name, '555 Sardines in Tomato Sauce');
    });

    test('a clean long-token OCR read works on its own', () {
      final matches = matchItemsToKeywords(items, ['kopiko']);
      expect(matches.map((m) => m.name), contains('Kopiko Blanca'));
    });

    test('a short word seen alone never adds an item', () {
      // Regression: Tagalog signage reading "puti" must NOT add Datu Puti.
      final matches = matchItemsToKeywords(items, ['puti']);
      expect(matches, isEmpty);
    });

    test('short-word spam needs a second confirming hit', () {
      final matches = matchItemsToKeywords(items, ['puti', 'vinegar']);
      expect(matches.map((m) => m.name), contains('Datu Puti Vinegar 200ml'));
    });

    test('coarse category labels add nothing', () {
      // Regression: "drink" used to match every cat_drinks item via the
      // category id baked into the haystack.
      expect(matchItemsToKeywords(items, ['drink']), isEmpty);
      expect(matchItemsToKeywords(items, ['snack']), isEmpty);
      expect(matchItemsToKeywords(items, ['canned']), isEmpty);
    });

    test('partial reads only count for long distinctive keywords', () {
      // "vinega" (6 chars) is a valid partial of Vinegar...
      expect(matchItemsToKeywords(items, ['vinega']), isEmpty);
      // ...but combined with another hit it confirms the item.
      final matches = matchItemsToKeywords(items, ['vinega', 'datu']);
      expect(matches.map((m) => m.name), contains('Datu Puti Vinegar 200ml'));
    });

    test('barcode digits read by OCR add nothing', () {
      expect(matchItemsToKeywords(items, ['4800361397003']), isEmpty);
    });

    test('ignores keywords shorter than the minimum length', () {
      expect(matchItemsToKeywords(items, ['mi', 'ko']), isEmpty);
    });

    test('returns nothing for unrelated keywords', () {
      expect(matchItemsToKeywords(items, ['umbrella', 'laptop']), isEmpty);
    });

    test('generic grocery words alone never match an item', () {
      // "sachet", "instant", "powder", "canned" are generic stop-words
      expect(matchItemsToKeywords(items, ['sachet']), isEmpty);
      expect(matchItemsToKeywords(items, ['instant']), isEmpty);
      expect(matchItemsToKeywords(items, ['powder']), isEmpty);
    });

    test('dominant match pruning drops lower-scoring sibling variants', () {
      final noodleInventory = [
        makeItem(id: 'n1', name: 'Lucky Me Pancit Canton Chilimansi'),
        makeItem(id: 'n2', name: 'Lucky Me Pancit Canton Kalamansi'),
        makeItem(id: 'n3', name: 'Lucky Me Pancit Canton Original'),
      ];

      // Scanning chilimansi matches 4 keywords; kalamansi & original match only 3
      final matches = matchItemsToKeywords(
        noodleInventory,
        ['lucky', 'pancit', 'canton', 'chilimansi'],
      );

      // Dominant match pruning must isolate Chilimansi and drop runner-ups
      expect(matches, hasLength(1));
      expect(matches.single.name, 'Lucky Me Pancit Canton Chilimansi');
    });

    test('tie ranking prefers higher name token coverage ratio', () {
      final coffeeInventory = [
        makeItem(id: 'c1', name: 'Kopiko Blanca'), // 2 tokens, matches 2 -> 100%
        makeItem(id: 'c2', name: 'Kopiko Blanca Creamy Instant Coffee Drink'), // 6 tokens, matches 2 -> 33%
      ];

      final matches = matchItemsToKeywords(coffeeInventory, ['kopiko', 'blanca']);
      expect(matches.first.id, 'c1');
    });

    test('handles empty inputs', () {
      expect(matchItemsToKeywords(const [], ['milo']), isEmpty);
      expect(matchItemsToKeywords(items, <String>[]), isEmpty);
    });
  });

  group('resolveAdditions', () {
    test('single product x detected object count', () {
      final additions = resolveAdditions(
        matchedItems: [makeItem(quantity: 45)],
        detectedObjectCount: 3,
      );
      expect(additions.single.quantity, 3);
    });

    test('quantity is clamped to available stock', () {
      final additions = resolveAdditions(
        matchedItems: [makeItem(quantity: 2)],
        detectedObjectCount: 5,
      );
      expect(additions.single.quantity, 2);
    });

    test('single object yields quantity 1', () {
      final additions = resolveAdditions(
        matchedItems: [makeItem()],
        detectedObjectCount: 1,
      );
      expect(additions.single.quantity, 1);
    });

    test('multiple matched products fall back to one of each', () {
      final additions = resolveAdditions(
        matchedItems: [
          makeItem(name: 'Milo Sachet 24g'),
          makeItem(id: 'i2', name: 'Kopiko Blanca', barcode: null),
        ],
        detectedObjectCount: 4,
      );
      expect(additions, hasLength(2));
      expect(additions.every((a) => a.quantity == 1), isTrue);
    });

    test('out-of-stock items are skipped entirely', () {
      expect(
        resolveAdditions(
          matchedItems: [makeItem(quantity: 0)],
          detectedObjectCount: 2,
        ),
        isEmpty,
      );
    });

    test('no matches yields nothing', () {
      expect(resolveAdditions(matchedItems: [], detectedObjectCount: 2), isEmpty);
    });
  });

  group('ObjectDetectionService.filterDistinctBoxes', () {
    test('suppresses nested sub-boxes (labels, caps) inside an item box', () {
      // Outer bottle: 300x600 at (100, 100)
      final outerBox = Rect.fromLTWH(100, 100, 300, 600);
      // Nested label: 200x200 inside outerBox at (150, 250)
      final labelBox = Rect.fromLTWH(150, 250, 200, 200);
      // Nested cap: 50x50 inside outerBox top at (225, 100)
      final capBox = Rect.fromLTWH(225, 100, 50, 50);

      final distinct = ObjectDetectionService.filterDistinctBoxes(
        [outerBox, labelBox, capBox],
      );

      // Only the outer bottle box should survive
      expect(distinct, hasLength(1));
      expect(distinct.single, outerBox);
    });

    test('preserves two distinct side-by-side items', () {
      // Item 1 on left: 250x400
      final item1 = Rect.fromLTWH(50, 100, 250, 400);
      // Item 2 on right: 250x400
      final item2 = Rect.fromLTWH(350, 100, 250, 400);

      final distinct = ObjectDetectionService.filterDistinctBoxes(
        [item1, item2],
      );

      // Both disjoint items survive
      expect(distinct, hasLength(2));
      expect(distinct, contains(item1));
      expect(distinct, contains(item2));
    });

    test('suppresses high-overlap duplicate bounding boxes (IoU > 0.35)', () {
      // Two boxes jittered slightly over the same physical can
      final boxA = Rect.fromLTWH(100, 100, 200, 300);
      final boxB = Rect.fromLTWH(110, 110, 200, 300);

      final distinct = ObjectDetectionService.filterDistinctBoxes([boxA, boxB]);
      expect(distinct, hasLength(1));
    });

    test('filters out tiny noise boxes', () {
      final mainItem = Rect.fromLTWH(50, 50, 400, 500);
      final tinyArtifact = Rect.fromLTWH(10, 10, 20, 20); // < 40px

      final distinct = ObjectDetectionService.filterDistinctBoxes([mainItem, tinyArtifact]);
      expect(distinct, hasLength(1));
      expect(distinct.single, mainItem);
    });
  });
}
