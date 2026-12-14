import 'package:firebase_auth/firebase_auth.dart';

import '../../core/api_client.dart';

enum RiskLevel { safe, caution, overBudget }

RiskLevel _riskLevelFromString(String? value) {
  switch (value) {
    case 'Safe':
      return RiskLevel.safe;
    case 'Over Budget':
      return RiskLevel.overBudget;
    default:
      return RiskLevel.caution;
  }
}

/// Result of a Spending Forecast Agent query (FR-05a-f). [intent] is
/// "stats" for a factual question about past spending (only
/// [averageAmount]/[transactionCount]/[windowDays]/[categoryLabel] are
/// populated then), or "forecast" for an affordability question.
/// [purchaseAmount] is null when the question didn't state a specific
/// purchase (e.g. "how much can I still spend?") — in that case
/// [safeToSpend] is populated instead of [remainingAfterPurchase].
class ForecastResult {
  final String intent;
  final double? purchaseAmount;
  final String? purchaseDescription;
  final String currency;
  final double? budgetLimit;
  final double? remainingAfterPurchase;
  final double? projectedRemainingAtMonthEnd;
  final double? safeToSpend;
  final double? dailyAllowance;
  final int? daysRemaining;
  final double? estimatedPriceLow;
  final double? estimatedPriceHigh;
  final RiskLevel? riskLevel;
  final bool? purchaseIsDecidingFactor;
  final String explanation;
  final bool? insufficientHistory;
  final int? daysOfHistoryAvailable;
  final double? averageAmount;
  final int? transactionCount;
  final int? windowDays;
  final String? categoryLabel;

  ForecastResult({
    required this.intent,
    required this.purchaseAmount,
    required this.purchaseDescription,
    required this.currency,
    required this.budgetLimit,
    required this.remainingAfterPurchase,
    required this.projectedRemainingAtMonthEnd,
    required this.safeToSpend,
    required this.dailyAllowance,
    required this.daysRemaining,
    required this.estimatedPriceLow,
    required this.estimatedPriceHigh,
    required this.riskLevel,
    required this.purchaseIsDecidingFactor,
    required this.explanation,
    required this.insufficientHistory,
    required this.daysOfHistoryAvailable,
    required this.averageAmount,
    required this.transactionCount,
    required this.windowDays,
    required this.categoryLabel,
  });

  factory ForecastResult.fromJson(Map<String, dynamic> json) {
    return ForecastResult(
      intent: json['intent'] as String? ?? 'forecast',
      purchaseAmount: (json['purchase_amount'] as num?)?.toDouble(),
      purchaseDescription: json['purchase_description'] as String?,
      currency: json['currency'] as String? ?? 'MYR',
      budgetLimit: (json['budget_limit'] as num?)?.toDouble(),
      remainingAfterPurchase: (json['remaining_after_purchase'] as num?)
          ?.toDouble(),
      projectedRemainingAtMonthEnd:
          (json['projected_remaining_at_month_end'] as num?)?.toDouble(),
      safeToSpend: (json['safe_to_spend'] as num?)?.toDouble(),
      dailyAllowance: (json['daily_allowance'] as num?)?.toDouble(),
      daysRemaining: json['days_remaining'] as int?,
      estimatedPriceLow: (json['estimated_price_low'] as num?)?.toDouble(),
      estimatedPriceHigh: (json['estimated_price_high'] as num?)?.toDouble(),
      riskLevel: json['risk_level'] == null
          ? null
          : _riskLevelFromString(json['risk_level'] as String?),
      purchaseIsDecidingFactor: json['purchase_is_deciding_factor'] as bool?,
      explanation: json['explanation'] as String? ?? '',
      insufficientHistory: json['insufficient_history'] as bool?,
      daysOfHistoryAvailable: json['days_of_history_available'] as int?,
      averageAmount: (json['average_amount'] as num?)?.toDouble(),
      transactionCount: json['transaction_count'] as int?,
      windowDays: json['window_days'] as int?,
      categoryLabel: json['category_label'] as String?,
    );
  }
}

class ForecastUnavailableException implements Exception {
  final String message;
  ForecastUnavailableException(this.message);
}

class ForecastQueryException implements Exception {
  final String message;
  ForecastQueryException(this.message);
}

class SubscriptionRequiredException implements Exception {}

class ForecastRepository {
  final ApiClient _apiClient;
  ForecastRepository({ApiClient? apiClient})
    : _apiClient = apiClient ?? ApiClient();

  /// [history] is the recent turns of this chat session (FR-05g), each
  /// `{'role': 'user'|'assistant', 'content': ...}` — used only to resolve
  /// follow-up references ("what about for 2?"); never persisted.
  Future<ForecastResult> query(
    String question, {
    List<Map<String, String>>? history,
  }) async {
    final idToken = await FirebaseAuth.instance.currentUser!.getIdToken();
    try {
      final response = await _apiClient.post(
        '/forecast/query',
        idToken: idToken!,
        body: {
          'question': question,
          if (history != null && history.isNotEmpty) 'history': history,
        },
      );
      return ForecastResult.fromJson(response);
    } on ApiException catch (e) {
      if (e.statusCode == 402) {
        throw SubscriptionRequiredException();
      }
      if (e.statusCode == 503) {
        throw ForecastUnavailableException(
          e.detail ??
              'AI forecasting is currently unavailable. Please try again later.',
        );
      }
      throw ForecastQueryException(
        e.detail ??
            'Could not process that question. Please try rephrasing it.',
      );
    }
  }
}
