import 'package:flutter/material.dart';

/// The 11 supported expense categories (FR-02d). categoryID values are the
/// stable strings stored on Transaction docs — fixed by the functional
/// requirement, not user-editable, so no Firestore round trip is needed to
/// resolve them.
enum ExpenseCategory {
  food('food', 'Food', Icons.restaurant_rounded, Color(0xFFE8845C)),
  pets('pets', 'Pets', Icons.pets_rounded, Color(0xFFA97C50)),
  transport(
    'transport',
    'Transport',
    Icons.directions_car_rounded,
    Color(0xFF5B9BD5),
  ),
  household('household', 'Household', Icons.home_rounded, Color(0xFF4CB8A6)),
  apparel('apparel', 'Apparel', Icons.checkroom_rounded, Color(0xFF9B7ED8)),
  beauty(
    'beauty',
    'Beauty',
    Icons.face_retouching_natural_rounded,
    Color(0xFFE07BA8),
  ),
  education('education', 'Education', Icons.school_rounded, Color(0xFF7E8CE0)),
  gift('gift', 'Gift', Icons.card_giftcard_rounded, Color(0xFFE05C5C)),
  sports(
    'sports',
    'Sports',
    Icons.sports_basketball_rounded,
    Color(0xFFE0A25C),
  ),
  entertainment(
    'entertainment',
    'Entertainment',
    Icons.attractions_rounded,
    Color(0xFFD15CE0),
  ),
  others('others', 'Others', Icons.category_rounded, Color(0xFF8FA396));

  final String id;
  final String label;
  final IconData icon;
  final Color color;
  const ExpenseCategory(this.id, this.label, this.icon, this.color);

  static ExpenseCategory fromId(String? id) {
    return ExpenseCategory.values.firstWhere(
      (c) => c.id == id,
      orElse: () => ExpenseCategory.others,
    );
  }
}

/// Income has no formal category in the CP1 data dictionary (Transaction
/// Table: categoryID "only applicable when transactionType is Expense") —
/// these are just quick-fill suggestions for the merchantName/source field,
/// not a persisted category reference.
const List<String> incomeSourceSuggestions = [
  'Salary',
  'Allowance',
  'Freelance',
  'Business',
  'Investment',
  'Bonus',
  'Angpow',
  'Refund',
];
