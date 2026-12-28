import 'package:flutter/material.dart';

/// Resolves persisted Finance icon code points while keeping the selected
/// Material glyphs visible to Flutter's release icon tree-shaker.
class FinanceIconResolver {
  FinanceIconResolver._();

  static const Map<int, IconData> _icons = {
    Icons.account_balance_wallet_outlined.codePoint: Icons.account_balance_wallet_outlined,
    Icons.account_balance_outlined.codePoint: Icons.account_balance_outlined,
    Icons.savings_outlined.codePoint: Icons.savings_outlined,
    Icons.credit_card_outlined.codePoint: Icons.credit_card_outlined,
    Icons.money_outlined.codePoint: Icons.money_outlined,
    Icons.phone_android_outlined.codePoint: Icons.phone_android_outlined,
    Icons.trending_up_outlined.codePoint: Icons.trending_up_outlined,
    Icons.attach_money.codePoint: Icons.attach_money,
    Icons.payments_outlined.codePoint: Icons.payments_outlined,
    Icons.wallet_outlined.codePoint: Icons.wallet_outlined,
    Icons.business_center_outlined.codePoint: Icons.business_center_outlined,
    Icons.shopping_bag_outlined.codePoint: Icons.shopping_bag_outlined,
    Icons.currency_exchange_outlined.codePoint: Icons.currency_exchange_outlined,
    Icons.home_work_outlined.codePoint: Icons.home_work_outlined,
    Icons.storefront_outlined.codePoint: Icons.storefront_outlined,
    Icons.local_atm_outlined.codePoint: Icons.local_atm_outlined,
    Icons.card_giftcard_outlined.codePoint: Icons.card_giftcard_outlined,
    Icons.laptop_mac_outlined.codePoint: Icons.laptop_mac_outlined,
    Icons.restaurant_outlined.codePoint: Icons.restaurant_outlined,
    Icons.directions_car_outlined.codePoint: Icons.directions_car_outlined,
    Icons.receipt_long_outlined.codePoint: Icons.receipt_long_outlined,
    Icons.health_and_safety_outlined.codePoint: Icons.health_and_safety_outlined,
    Icons.school_outlined.codePoint: Icons.school_outlined,
    Icons.checkroom_outlined.codePoint: Icons.checkroom_outlined,
    Icons.people_outline.codePoint: Icons.people_outline,
    Icons.flight_outlined.codePoint: Icons.flight_outlined,
    Icons.movie_outlined.codePoint: Icons.movie_outlined,
    Icons.volunteer_activism_outlined.codePoint: Icons.volunteer_activism_outlined,
    Icons.more_horiz_rounded.codePoint: Icons.more_horiz_rounded,
    Icons.home_outlined.codePoint: Icons.home_outlined,
  };

  static IconData fromCodePoint(int codePoint) =>
      _icons[codePoint] ?? Icons.category_outlined;
}
