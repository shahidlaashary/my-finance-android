import 'dart:convert';
import 'dart:io';

import 'package:sqflite/sqflite.dart';
import 'package:my_finance/core/database/database_manager.dart';
import 'package:my_finance/core/services/app_refresh_service.dart';

/// Shared finance.db connection par base currency aur exchange rates ke data operations manage karta hai.
/// Database connection ki ownership DatabaseManager ke paas hi rehti hai.
class CurrencyService {
  CurrencyService._();

  static Database get _db => DatabaseManager.instance.database;

  static DateTime? _onlineStatusCheckedAt;
  static bool? _cachedOnlineStatus;
  static Future<bool>? _onlineStatusCheck;

  static Future<double?> getExchangeRate(String currency) async {
    final normalized = currency.trim().toUpperCase();
    if (normalized == await getBaseCurrency()) return 1.0;
    final rows = await _db.query(
      'exchange_rates',
      columns: ['rate'],
      where: 'UPPER(currency) = ?',
      whereArgs: [normalized],
      limit: 1,
    );
    if (rows.isEmpty) return null;
    final rate = (rows.first['rate'] as num).toDouble();
    return rate.isFinite && rate > 0 ? rate : null;
  }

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
    final existingRates = await _db.query('exchange_rates');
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
      if (canRebaseAutomatic) {
        for (final entry in rateInCurrentBase.entries) {
          final rebasedRate = entry.value / newBaseRate;
          if (!rebasedRate.isFinite || rebasedRate <= 0) continue;
          await txn.insert(
            'exchange_rates',
            {
              'currency': entry.key,
              'rate': entry.key == normalized ? 1.0 : rebasedRate,
              'updated_at': DateTime.now().toIso8601String(),
            },
            conflictAlgorithm: ConflictAlgorithm.replace,
          );
        }
      }

      // Rebase only manual pairs linked to the old Base Currency.
      // reference_rate/reference_base_currency remain the original user input.
      final manualRows = await txn.query(
        'manual_currency_pairs',
        where: 'is_base_linked = 1',
      );
      for (final row in manualRows) {
        final id = row['id'] as int;
        final from = row['from_currency'].toString().toUpperCase();
        final referenceBase =
            row['reference_base_currency'].toString().toUpperCase();
        final referenceRate = (row['reference_rate'] as num).toDouble();
        final referenceBaseRate = rateInCurrentBase[referenceBase] ??
            (referenceBase == currentBase ? 1.0 : null);
        final canConvertManual = canRebaseAutomatic &&
            referenceBaseRate != null &&
            referenceBaseRate.isFinite &&
            referenceBaseRate > 0;
        final convertedRate = canConvertManual
            ? referenceRate * referenceBaseRate / newBaseRate
            : null;

        final collision = await txn.query(
          'manual_currency_pairs',
          columns: ['id'],
          where: 'from_currency = ? AND to_currency = ? AND id != ?',
          whereArgs: [from, normalized, id],
          limit: 1,
        );
        if (collision.isNotEmpty) {
          // Keep an explicitly-entered pair for the destination untouched.
          continue;
        }

        await txn.update(
          'manual_currency_pairs',
          {
            'to_currency': normalized,
            'rate': convertedRate != null &&
                    convertedRate.isFinite &&
                    convertedRate > 0
                ? convertedRate
                : (row['rate'] as num).toDouble(),
            'is_rate_pending': convertedRate != null &&
                    convertedRate.isFinite &&
                    convertedRate > 0
                ? 0
                : 1,
            'updated_at': DateTime.now().toIso8601String(),
          },
          where: 'id = ?',
          whereArgs: [id],
        );
      }

      await txn.insert(
        'exchange_rates',
        {
          'currency': normalized,
          'rate': 1.0,
          'updated_at': DateTime.now().toIso8601String(),
        },
        conflictAlgorithm: ConflictAlgorithm.replace,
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
      _db.query('exchange_rates', orderBy: 'currency COLLATE NOCASE ASC');

  /// Manual currency pairs Base Currency se independent save hote hain.
  static Future<List<Map<String, dynamic>>> getManualCurrencyPairs() =>
      _db.query('manual_currency_pairs',
          orderBy: 'from_currency COLLATE NOCASE ASC, to_currency COLLATE NOCASE ASC');

  static Future<void> saveManualCurrencyPair(
    String fromCurrency,
    String toCurrency,
    double rate,
  ) async {
    final from = fromCurrency.trim().toUpperCase();
    final to = toCurrency.trim().toUpperCase();
    final baseCurrency = await getBaseCurrency();
    if (from.isEmpty || to.isEmpty || from == to ||
        !rate.isFinite || rate <= 0) {
      throw Exception('Currency pair ya exchange rate durust nahi hai.');
    }
    final isBaseLinked = to == baseCurrency;
    await _db.insert(
      'manual_currency_pairs',
      {
        'from_currency': from,
        'to_currency': to,
        'rate': rate,
        'updated_at': DateTime.now().toIso8601String(),
        'reference_base_currency': to,
        'reference_rate': rate,
        'is_base_linked': isBaseLinked ? 1 : 0,
        'is_rate_pending': 0,
      },
      conflictAlgorithm: ConflictAlgorithm.replace,
    );
    AppRefreshController.notifyChanged();
  }

  static Future<void> deleteManualCurrencyPair(int id) async {
    await _db.delete('manual_currency_pairs', where: 'id = ?', whereArgs: [id]);
    AppRefreshController.notifyChanged();
  }

  /// Direct pair ko priority deta hai; reverse pair ho to reciprocal use karta hai.
  static Future<double?> getManualPairRate(String fromCurrency, String toCurrency) async {
    final from = fromCurrency.trim().toUpperCase();
    final to = toCurrency.trim().toUpperCase();
    if (from == to) return 1.0;
    final rows = await getManualCurrencyPairs();
    final direct = rows.where((row) =>
        row['from_currency'] == from && row['to_currency'] == to);
    if (direct.isNotEmpty) {
      if ((direct.first['is_rate_pending'] as num?)?.toInt() == 1) return null;
      final value = (direct.first['rate'] as num).toDouble();
      return value.isFinite && value > 0 ? value : null;
    }
    final graph = <String, List<MapEntry<String, double>>>{};
    for (final row in rows) {
      if ((row['is_rate_pending'] as num?)?.toInt() == 1) continue;
      final a = row['from_currency'].toString().toUpperCase();
      final b = row['to_currency'].toString().toUpperCase();
      final rate = (row['rate'] as num).toDouble();
      if (!rate.isFinite || rate <= 0) continue;
      graph.putIfAbsent(a, () => []).add(MapEntry(b, rate));
      graph.putIfAbsent(b, () => []).add(MapEntry(a, 1 / rate));
    }
    final queue = <(String, double)>[(from, 1.0)];
    final visited = <String>{from};
    while (queue.isNotEmpty) {
      final current = queue.removeAt(0);
      for (final edge in graph[current.$1] ?? const <MapEntry<String, double>>[]) {
        if (!visited.add(edge.key)) continue;
        final combined = current.$2 * edge.value;
        if (!combined.isFinite || combined <= 0) continue;
        if (edge.key == to) return combined;
        queue.add((edge.key, combined));
      }
    }
    return null;
  }


  static Future<void> saveExchangeRate(
    String currency,
    double rate, {
    String source = 'manual',
  }) async {
    final normalized = currency.trim().toUpperCase();
    if (normalized == await getBaseCurrency() ||
        normalized.isEmpty ||
        !rate.isFinite ||
        rate <= 0) {
      throw Exception('Exchange rate durust nahi hai.');
    }
    await _db.insert(
      'exchange_rates',
      {
        'currency': normalized,
        'rate': rate,
        'updated_at': DateTime.now().toIso8601String(),
      },
      conflictAlgorithm: ConflictAlgorithm.replace,
    );
    AppRefreshController.notifyChanged();
  }

  static Future<bool> refreshMissingExchangeRatesOnline({
    required List<String> currencies,
    bool forceRefresh = false,
  }) async {
    final baseCurrency = await getBaseCurrency();
    final required = currencies
        .map((code) => code.trim().toUpperCase())
        .where((code) => code.isNotEmpty && code != baseCurrency)
        .toSet();
    final missing = <String>[];
    for (final currency in required) {
      if (forceRefresh || await getExchangeRate(currency) == null) {
        missing.add(currency);
      }
    }
    if (missing.isEmpty) return true;

    final client = HttpClient()
      ..connectionTimeout = const Duration(seconds: 15);
    try {
      final request = await client
          .getUrl(Uri.parse('https://open.er-api.com/v6/latest/PKR'))
          .timeout(const Duration(seconds: 20));
      request.headers.set(HttpHeaders.acceptHeader, 'application/json');
      final response = await request.close().timeout(const Duration(seconds: 20));
      if (response.statusCode != HttpStatus.ok) return false;
      final body = await response.transform(utf8.decoder).join()
          .timeout(const Duration(seconds: 20));
      final payload = jsonDecode(body) as Map<String, dynamic>;
      if (payload['result'] != 'success') return false;
      final rates = payload['rates'] as Map<String, dynamic>?;
      if (rates == null) return false;

      final baseProviderRate = baseCurrency == 'PKR' ? 1.0 : rates[baseCurrency];
      if (baseProviderRate is! num || baseProviderRate <= 0) return false;
      for (final currency in missing) {
        final providerRate = rates[currency];
        if (providerRate is! num || providerRate <= 0) continue;
        // Provider PKR reference deta hai; isay app ki Base Currency mein badlein.
        final basePerUnit = baseProviderRate.toDouble() / providerRate.toDouble();
        if (basePerUnit.isFinite && basePerUnit > 0) {
          await saveExchangeRate(currency, basePerUnit, source: 'automatic');
        }
      }
      for (final currency in missing) {
        if (await getExchangeRate(currency) == null) return false;
      }
      return true;
    } catch (_) {
      return false;
    } finally {
      client.close(force: true);
    }
  }

  /// Network status ko short period ke liye cache karta hai, taa-ke har page
  /// open par repeated HTTP probe na ho.
  static Future<bool> isOnline({bool forceRefresh = false}) async {
    final now = DateTime.now();
    if (!forceRefresh &&
        _cachedOnlineStatus != null &&
        _onlineStatusCheckedAt != null &&
        now.difference(_onlineStatusCheckedAt!) <
            const Duration(seconds: 30)) {
      return _cachedOnlineStatus!;
    }

    final pending = _onlineStatusCheck;
    if (pending != null) {
      return pending.timeout(
        const Duration(seconds: 2),
        onTimeout: () {
          _cachedOnlineStatus = false;
          _onlineStatusCheckedAt = DateTime.now();
          return false;
        },
      );
    }

    final check = _probeOnlineStatus();
    _onlineStatusCheck = check;
    check.then((online) {
      _cachedOnlineStatus = online;
      _onlineStatusCheckedAt = DateTime.now();
    }).whenComplete(() {
      if (identical(_onlineStatusCheck, check)) {
        _onlineStatusCheck = null;
      }
    });

    return check.timeout(
      const Duration(seconds: 2),
      onTimeout: () {
        _cachedOnlineStatus = false;
        _onlineStatusCheckedAt = DateTime.now();
        return false;
      },
    );
  }

  static Future<bool> _probeOnlineStatus() async {
    final client = HttpClient()
      ..connectionTimeout = const Duration(seconds: 2);
    try {
      final request = await client
          .getUrl(Uri.parse('https://open.er-api.com/v6/latest/USD'))
          .timeout(const Duration(seconds: 2));
      final response =
          await request.close().timeout(const Duration(seconds: 2));
      await response.drain<void>().timeout(const Duration(seconds: 1));
      return response.statusCode == HttpStatus.ok;
    } catch (_) {
      return false;
    } finally {
      client.close(force: true);
    }
  }

  /// Income aur doosre forms ke liye central rate lookup.
  /// Online honay par pehle Exchange Rates provider se fresh rates save karta hai;
  /// phir automatic pair, aur aakhir mein saved manual pair return karta hai.
  static Future<double?> getEntryPairRate(
    String fromCurrency,
    String toCurrency,
  ) async {
    final from = fromCurrency.trim().toUpperCase();
    final to = toCurrency.trim().toUpperCase();
    if (from.isEmpty || to.isEmpty) return null;
    if (from == to) return 1.0;

    final online = await isOnline(forceRefresh: true);
    if (online) {
      await refreshMissingExchangeRatesOnline(
        currencies: [from, to],
        forceRefresh: true,
      );
    }

    final fromRate = await getExchangeRate(from);
    final toRate = await getExchangeRate(to);
    if (fromRate != null && toRate != null && toRate > 0) {
      final rate = fromRate / toRate;
      if (rate.isFinite && rate > 0) return rate;
    }
    return getManualPairRate(from, to);
  }

  /// Online Automatic rate; offline saved Manual currency-pair rate.
  static Future<double?> getEffectivePairRate(
    String fromCurrency,
    String toCurrency, {
    bool? online,
  }) async {
    final from = fromCurrency.trim().toUpperCase();
    final to = toCurrency.trim().toUpperCase();
    if (from.isEmpty || to.isEmpty) return null;
    if (from == to) return 1.0;
    final useAutomatic = online ?? await isOnline();
    if (!useAutomatic) return getManualPairRate(from, to);
    final fromRate = await getExchangeRate(from);
    final toRate = await getExchangeRate(to);
    if (fromRate == null || toRate == null || toRate <= 0) return null;
    final pairRate = fromRate / toRate;
    return pairRate.isFinite && pairRate > 0 ? pairRate : null;
  }

  static Future<double> getTotalBalanceInBaseCurrency({
    bool? online,
  }) async {
    final values = await Future.wait<dynamic>([
      getBaseCurrency(),
      _db.query('wallets', where: 'exclude_total = 0'),
    ]);
    final baseCurrency = values[0] as String;
    final wallets = values[1] as List<Map<String, Object?>>;
    final useAutomaticRates = online ?? await isOnline();
    final currencies = wallets
        .map((wallet) => (wallet['currency'] as String).toUpperCase())
        .toSet()
        .toList();
    final rateValues = await Future.wait<double?>(
      currencies.map((currency) => getEffectivePairRate(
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
