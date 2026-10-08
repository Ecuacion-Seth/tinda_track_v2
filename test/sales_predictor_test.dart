import 'package:flutter_test/flutter_test.dart';
import 'package:tinda_track_v2/models/summary_models.dart';
import 'package:tinda_track_v2/services/sales_predictor.dart';

void main() {
  const predictor = SalesPredictor(numTrees: 8, learningRate: 0.2);

  group('SalesPredictor', () {
    test('handles empty history without crashing', () {
      final result = predictor.forecast(
        history: const [],
        velocityItems: const [],
        horizonDays: 3,
      );

      expect(result.projections, [0.0, 0.0, 0.0]);
      expect(result.projectedTotal, 0.0);
      expect(result.trend, 'Steady');
      expect(result.restockRecommendations, isEmpty);
    });

    test('fallback heuristic for sparse history (< 4 days)', () {
      final history = [
        DailySalePoint(day: DateTime(2026, 10, 1), total: 500.0),
        DailySalePoint(day: DateTime(2026, 10, 2), total: 600.0),
      ];

      final result = predictor.forecast(
        history: history,
        velocityItems: const [],
        horizonDays: 3,
      );

      expect(result.projections, hasLength(3));
      expect(result.projections.every((p) => p > 0.0), isTrue);
      expect(result.projectedTotal, greaterThan(0.0));
    });

    test('fits GBDT ensemble on multi-day history and produces realistic forecasts', () {
      final history = [
        DailySalePoint(day: DateTime(2026, 10, 1), total: 800.0),
        DailySalePoint(day: DateTime(2026, 10, 2), total: 950.0),
        DailySalePoint(day: DateTime(2026, 10, 3), total: 1100.0),
        DailySalePoint(day: DateTime(2026, 10, 4), total: 1050.0),
        DailySalePoint(day: DateTime(2026, 10, 5), total: 1200.0),
        DailySalePoint(day: DateTime(2026, 10, 6), total: 1350.0),
        DailySalePoint(day: DateTime(2026, 10, 7), total: 1500.0),
      ];

      final result = predictor.forecast(
        history: history,
        horizonDays: 3,
      );

      expect(result.projections, hasLength(3));
      expect(result.projections.every((p) => p >= 0.0), isTrue);
      expect(result.projectedTotal, greaterThan(0.0));
    });

    test('generates prioritized restock recommendations based on stockout risk', () {
      final history = [
        DailySalePoint(day: DateTime(2026, 10, 1), total: 1000.0),
        DailySalePoint(day: DateTime(2026, 10, 2), total: 1000.0),
        DailySalePoint(day: DateTime(2026, 10, 3), total: 1000.0),
        DailySalePoint(day: DateTime(2026, 10, 4), total: 1000.0),
      ];

      final velocityItems = [
        const ItemVelocity(name: 'Out of Stock Item', stock: 0, weeklySales: 14), // burn 2/day
        const ItemVelocity(name: 'Low Stock Item', stock: 2, weeklySales: 14),     // burn 2/day -> 1 day left
        const ItemVelocity(name: 'Abundant Item', stock: 100, weeklySales: 7),     // burn 1/day -> 100 days left
      ];

      final result = predictor.forecast(
        history: history,
        velocityItems: velocityItems,
        horizonDays: 3,
      );

      expect(result.restockRecommendations, hasLength(2));

      final first = result.restockRecommendations.first;
      expect(first.itemName, 'Out of Stock Item');
      expect(first.urgency, 'Critical');
      expect(first.recommendedReorderQty, greaterThan(0));

      final second = result.restockRecommendations[1];
      expect(second.itemName, 'Low Stock Item');
      expect(second.urgency, 'High');
      expect(second.recommendedReorderQty, greaterThan(0));
    });
  });
}
