import '../models/item.dart';

/// Minimum length for any keyword to be considered.
const int _minKeywordLength = 4;

/// Substring matching only kicks in for distinctive, long keywords; shorter
/// keywords must equal a whole word in the product name.
const int _minSubstringLength = 6;

/// A single whole-word hit is trusted only when the word is at least this
/// long (so a sign reading "puti" can never add "Datu Puti" by itself).
const int _minSoloTokenLength = 5;

/// Extracts searchable words from raw OCR lines / ML Kit label strings.
///
/// Purely numeric tokens are dropped: they almost always come from price
/// tags or barcodes and never identify a product by name.
Set<String> extractKeywords(Iterable<String> sources) {
  final words = <String>{};
  for (final source in sources) {
    final normalized = source.toLowerCase().replaceAll(
      RegExp(r'[^a-z0-9 ]'),
      ' ',
    );
    words.addAll(normalized.split(' ').where(_isUsableKeyword));
  }
  return words;
}

bool _isUsableKeyword(String word) =>
    word.length >= _minKeywordLength && !RegExp(r'^\d+$').hasMatch(word);

/// Words ubiquitous on Philippine grocery packaging that describe format,
/// quantity, or broad category. These CANNOT trigger a solo match on their
/// own and cannot match via generic substring hits.
const Set<String> _genericGroceryStopWords = {
  'sachet',
  'bottle',
  'instant',
  'powder',
  'sauce',
  'flavor',
  'flavour',
  'brand',
  'drink',
  'juice',
  'water',
  'snack',
  'crisps',
  'chips',
  'pieces',
  'weight',
  'grams',
  'regular',
  'original',
  'classic',
  'premium',
  'super',
  'extra',
  'pouch',
  'canned',
  'small',
  'large',
  'medium',
  'total',
  'price',
  'worth',
  'halal',
  'pack',
  'package',
  'serving',
  'servings',
  'nutrition',
  'facts',
  'ingredients',
  'sugar',
  'sodium',
  'calories',
  'contents',
  'manufactured',
  'product',
  'noodles',
  'coffee',
  'white',
  'black',
  'sweet',
  'style',
};

/// Scores inventory items against detected AI labels / OCR words.
///
/// Anti-false-positive rules:
/// - matches against the product NAME only (never the category id/name), so
///   coarse labels like "drink" cannot add an entire category
/// - short keywords must match a whole name word ("puti" only matches an
///   item literally containing the word "puti", not as a fragment)
/// - substring hits require distinctive non-generic keywords of [_minSubstringLength]+ characters
/// - generic grocery descriptor words (sachet, bottle, instant, etc.) cannot qualify an item alone
/// - dominant match pruning: when items match with score >= 2, strictly lower-scoring candidates
///   are dropped so runner-ups are not falsely added to the receipt.
List<Item> matchItemsToKeywords(List<Item> items, Iterable<String> keywords) {
  final cleaned = extractKeywords(keywords);
  if (cleaned.isEmpty || items.isEmpty) return const [];

  final scored = <({Item item, int score, double coverage})>[];
  for (final item in items) {
    final score = _matchScore(item.name, cleaned);
    if (_qualifies(score)) {
      final nameTokens = item.name
          .toLowerCase()
          .split(RegExp(r'[^a-z0-9]+'))
          .where((t) => t.isNotEmpty)
          .length;
      final coverage = nameTokens > 0 ? score.total / nameTokens : 0.0;
      scored.add((item: item, score: score.total, coverage: coverage));
    }
  }

  if (scored.isEmpty) return const [];

  // Sort primarily by total keyword score descending, secondarily by name coverage descending
  scored.sort((a, b) {
    final cmp = b.score.compareTo(a.score);
    if (cmp != 0) return cmp;
    return b.coverage.compareTo(a.coverage);
  });

  final topScore = scored.first.score;

  // Dominant Match Pruning:
  // If top candidates match 2+ keywords, discard strictly lower-scoring runner-ups.
  // This prevents e.g. "Chilimansi" (score 4) from falsely including "Kalamansi" (score 3).
  final filtered = scored.where((s) {
    if (topScore >= 2) {
      return s.score == topScore;
    }
    return true;
  }).toList();

  return filtered.take(3).map((s) => s.item).toList();
}

({int total, int soloTokenLength}) _matchScore(
  String name,
  Set<String> keywords,
) {
  final lowerName = name.toLowerCase();
  final tokens = lowerName.split(RegExp(r'[^a-z0-9]+'))..removeWhere((t) => t.isEmpty);

  int total = 0;
  int? soloTokenLength;
  for (final keyword in keywords) {
    if (tokens.contains(keyword)) {
      // Whole-word hit on the product name.
      total++;
      if (keyword.length >= _minSoloTokenLength &&
          !_genericGroceryStopWords.contains(keyword)) {
        soloTokenLength = soloTokenLength ?? keyword.length;
      }
    } else if (keyword.length >= _minSubstringLength &&
        !_genericGroceryStopWords.contains(keyword) &&
        lowerName.contains(keyword)) {
      // Distinctive partial read, e.g. "vinega" for "Vinegar".
      total++;
    }
  }
  return (total: total, soloTokenLength: soloTokenLength ?? 0);
}

bool _qualifies(({int total, int soloTokenLength}) score) =>
    score.total >= 2 || score.soloTokenLength > 0;

class ResolvedAddition {
  final Item item;
  final int quantity;

  const ResolvedAddition({required this.item, required this.quantity});
}

/// Turns frame detections into cart additions.
///
/// - Exactly one matched product with N detected objects -> add that product
///   xN, clamped to available stock. Callers should ask for confirmation
///   when quantity > 1.
/// - Multiple different products matched -> fall back to one of each, since
///   we cannot tell which object is which without per-object crops.
List<ResolvedAddition> resolveAdditions({
  required List<Item> matchedItems,
  required int detectedObjectCount,
  bool allowOutOfStock = false,
}) {
  if (matchedItems.isEmpty) return const [];

  if (matchedItems.length == 1) {
    final item = matchedItems.first;
    if (!allowOutOfStock && item.isOutOfStock) return const [];
    final maxAllowed = allowOutOfStock ? 9999 : item.quantity;
    return [
      ResolvedAddition(
        item: item,
        quantity: detectedObjectCount.clamp(1, maxAllowed),
      ),
    ];
  }

  return [
    for (final item in matchedItems)
      if (allowOutOfStock || !item.isOutOfStock)
        ResolvedAddition(item: item, quantity: 1),
  ];
}
