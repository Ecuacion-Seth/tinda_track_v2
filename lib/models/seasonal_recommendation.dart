class SeasonalRecommendation {
  final String id;
  final int month;
  final String eventName;
  final String productName;
  final String category;
  final String reason;
  final int urgency;
  final int weeksBefore;

  const SeasonalRecommendation({
    required this.id,
    required this.month,
    required this.eventName,
    required this.productName,
    required this.category,
    required this.reason,
    required this.urgency,
    required this.weeksBefore,
  });

  factory SeasonalRecommendation.fromMap(Map<String, dynamic> map) {
    return SeasonalRecommendation(
      id: map['id'] as String,
      month: (map['month'] as num?)?.toInt() ?? 1,
      eventName: map['event_name'] as String? ?? '',
      productName: map['product_name'] as String? ?? '',
      category: map['category'] as String? ?? '',
      reason: map['reason'] as String? ?? '',
      urgency: (map['urgency'] as num?)?.toInt() ?? 1,
      weeksBefore: (map['weeks_before'] as num?)?.toInt() ?? 0,
    );
  }
}
