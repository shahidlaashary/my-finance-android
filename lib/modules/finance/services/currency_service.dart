import 'package:sqflite/sqflite.dart';
import 'package:my_finance/core/database/database_manager.dart';
import 'package:my_finance/core/services/app_refresh_service.dart';
import 'package:my_finance/modules/finance/services/exchange_rate_engine.dart';

/// Shared finance.db connection par base currency aur exchange rates ke data operations manage karta hai.
/// Database connection ki ownership DatabaseManager ke paas hi rehti hai.
class CurrencyService {
  CurrencyService._();

  static Database get _db => DatabaseManager.instance.database;


  static Future<double?> getExchangeRate(String currency) =>
      ExchangeRateEngine.getExchangeRate(currency);

  static Future<String> getBaseCurrency() async {
    final rows = await _db.query(
      'app_settings',
      columns: ['setting_value'],
      where: 'setting_key = ?',
      whereArgs: ['main_currency'],
      limit: 1,
    );
    return (rows.isEmpty
            ? 'PKR'
            : rows.first['setting_value']?.toString() ?? 'PKR')
        .toUpperCase();
  }

  static Future<void> setBaseCurrency(String currency) async {
    final normalized = currency.trim().toUpperCase();
    if (normalized.isEmpty) throw Exception('Base currency select karein.');
    final currentBase = await getBaseCurrency();
    if (normalized == currentBase) return;

    // Destination Base Currency ke liye central Exchange Rates provider se fresh
    // rate lene ki koshish karein; offline hon to saved rate ko preserve karein.
    try {
      await refreshMissingExchangeRatesOnline(
        currencies: [normalized],
        forceRefresh: true,
      );
    } catch (_) {
      // Saved rate neeche validate hogi; network failure DB ko mutate nahi karega.
    }

    // Saved rates are currently expressed in currentBase per one currency unit.
    final existingRates = await ExchangeRateEngine.getExchangeRates();
    final rateInCurrentBase = <String, double>{currentBase: 1.0};
    for (final row in existingRates) {
      final code = row['currency'].toString().toUpperCase();
      final value = (row['rate'] as num).toDouble();
      if (value.isFinite && value > 0) rateInCurrentBase[code] = value;
    }
    final newBaseRate = rateInCurrentBase[normalized];
    final canRebaseAutomatic =
        newBaseRate != null && newBaseRate.isFinite && newBaseRate > 0;
    if (!canRebaseAutomatic) {
      throw Exception(
        'Selected Base Currency ka automatic rate available nahi. Online ya saved rate milne ke baad dobara try karein. Existing rates ko change nahi kiya gaya.',
      );
    }

    await _db.transaction((txn) async {
      await ExchangeRateEngine.rebaseRatesForBaseCurrencyChange(
        txn: txn,
        currentBase: currentBase,
        newBase: normalized,
        rateInCurrentBase: rateInCurrentBase,
        newBaseRate: newBaseRate!,
      );

      await txn.insert(
        'app_settings',
        {'setting_key': 'main_currency', 'setting_value': normalized},
        conflictAlgorithm: ConflictAlgorithm.replace,
      );
    });
    AppRefreshController.notifyChanged();
  }

  static Future<List<Map<String, dynamic>>> getExchangeRates() =>
      ExchangeRateEngine.getExchangeRates();

  static Future<List<Map<String, dynamic>>> getManualCurrencyPairs() =>
      ExchangeRateEngine.getManualCurrencyPairs();

  static Future<void> saveManualCurrencyPair(
    String fromCurrency, String toCurrency, double rate,
  ) => ExchangeRateEngine.saveManualCurrencyPair(fromCurrency, toCurrency, rate);

  static Future<void> deleteManualCurrencyPair(int id) =>
      ExchangeRateEngine.deleteManualCurrencyPair(id);

  static Future<double?> getManualPairRate(String fromCurrency, String toCurrency) =>
      ExchangeRateEngine.getManualPairRate(fromCurrency, toCurrency);

  static Future<void> saveExchangeRate(
    String currency, double rate, {String source = 'manual'}
  ) => ExchangeRateEngine.saveExchangeRate(currency, rate, source: source);

  static Future<bool> refreshMissingExchangeRatesOnline({
    required List<String> currencies,
    bool forceRefresh = false,
  }) => ExchangeRateEngine.refreshMissingExchangeRatesOnline(
    currencies: currencies, forceRefresh: forceRefresh,
  );

  static Future<bool> isOnline({bool forceRefresh = false}) =>
      ExchangeRateEngine.isOnline(forceRefresh: forceRefresh);

  static Future<double?> getEntryPairRate(String fromCurrency, String toCurrency) =>
      ExchangeRateEngine.getEntryPairRate(fromCurrency, toCurrency);

  static Future<double?> getEffectivePairRate(
    String fromCurrency, String toCurrency, {bool? online}
  ) => ExchangeRateEngine.getEffectivePairRate(fromCurrency, toCurrency, online: online);


  static Future<double> getTotalBalanceInBaseCurrency({
    bool? online,
  }) async {
    final values = await Future.wait<dynamic>([
      getBaseCurrency(),
      _db.query('wallets', where: 'exclude_total = 0'),
    ]);
    final baseCurrency = values[0] as String;
    final wallets = values[1] as List<Map<String, Object?>>;
    final useAutomaticRates = online ?? await ExchangeRateEngine.isOnline();
    final currencies = wallets
        .map((wallet) => (wallet['currency'] as String).toUpperCase())
        .toSet()
        .toList();
    final rateValues = await Future.wait<double?>(
      currencies.map((currency) => ExchangeRateEngine.getEffectivePairRate(
        currency,
        baseCurrency,
        online: useAutomaticRates,
      )),
    );
    final ratesByCurrency = <String, double?>{
      for (var index = 0; index < currencies.length; index++)
        currencies[index]: rateValues[index],
    };

    double total = 0;
    for (final wallet in wallets) {
      final currency = (wallet['currency'] as String).toUpperCase();
      final balance = (wallet['balance'] as num).toDouble();
      final rate = ratesByCurrency[currency];
      if (rate == null) {
        throw Exception(
          'Manual/automatic rate for $currency → $baseCurrency is missing.',
        );
      }
      total += balance * rate;
    }
    return total;
  }
}
