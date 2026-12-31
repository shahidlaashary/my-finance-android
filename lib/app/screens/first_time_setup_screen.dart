import 'dart:convert';
import 'dart:io';

import 'package:flutter/material.dart' hide BottomSheet;
import 'package:my_finance/core/widgets/bottom_sheet.dart';
import 'package:my_finance/core/localization/app_text.dart';
import 'package:flutter/services.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:my_finance/modules/finance/services/currency_service.dart';
import 'package:my_finance/core/widgets/app_page_padding.dart';
import 'package:my_finance/modules/finance/services/wallet_service.dart';
import 'package:my_finance/core/preferences/general_preferences.dart';
import 'package:my_finance/core/currency/currency_catalog.dart';
import 'package:my_finance/app/screens/main_screen.dart';

/// Pehli dafa app setup aur initial preferences configure karne ka flow.
/// First-install setup for the user's name and preferred base currency.
class FirstTimeSetupScreen extends StatefulWidget {
  const FirstTimeSetupScreen({super.key});

  @override
  State<FirstTimeSetupScreen> createState() => _FirstTimeSetupScreenState();
}

class _FirstTimeSetupScreenState extends State<FirstTimeSetupScreen> {
  final _nameController = TextEditingController();
  // Country-to-currency suggestion is evaluated only when first-time setup
  // is created. The selected value is then saved as the user's Base Currency.
  String _currency = 'USD';
  bool _saving = false;
  bool _currencyManuallySelected = false;
  late Future<void> _currencyDetection;

  static const Map<String, String> _countryCurrency = {
    'PK': 'PKR',
    'US': 'USD', 'PR': 'USD', 'EC': 'USD', 'SV': 'USD', 'PA': 'USD',
    'GB': 'GBP',
    'SA': 'SAR',
    'AE': 'AED',
    'IN': 'INR',
    'CA': 'CAD',
    'AU': 'AUD',
    'JP': 'JPY',
    'CN': 'CNY',
    'CH': 'CHF', 'LI': 'CHF',
    'SG': 'SGD',
    'NZ': 'NZD',
    'KW': 'KWD',
    'QA': 'QAR',
    'BH': 'BHD',
    'OM': 'OMR',
    'MY': 'MYR',
    'TR': 'TRY',
    'ZA': 'ZAR',
    'HK': 'HKD',
    'ID': 'IDR',
    'KR': 'KRW',
    'TH': 'THB',
    // Euro-area countries (including Croatia) share EUR.
    'AT': 'EUR', 'BE': 'EUR', 'CY': 'EUR', 'DE': 'EUR',
    'EE': 'EUR', 'ES': 'EUR', 'FI': 'EUR', 'FR': 'EUR',
    'GR': 'EUR', 'HR': 'EUR', 'IE': 'EUR', 'IT': 'EUR',
    'LT': 'EUR', 'LU': 'EUR', 'LV': 'EUR', 'MT': 'EUR',
    'NL': 'EUR', 'PT': 'EUR', 'SI': 'EUR', 'SK': 'EUR',
  };

  static const MethodChannel _deviceInfoChannel = MethodChannel('my_finance/device_info');

  static const Map<String, String> _timeZoneCountry = {
    'Asia/Karachi': 'PK', 'Asia/Riyadh': 'SA', 'Asia/Dubai': 'AE',
    'Asia/Kuwait': 'KW', 'Asia/Qatar': 'QA', 'Asia/Bahrain': 'BH',
    'Asia/Muscat': 'OM', 'Asia/Kolkata': 'IN', 'Asia/Calcutta': 'IN',
    'Asia/Singapore': 'SG', 'Asia/Tokyo': 'JP', 'Asia/Shanghai': 'CN',
    'Asia/Hong_Kong': 'HK', 'Asia/Seoul': 'KR', 'Asia/Bangkok': 'TH',
    'Asia/Kuala_Lumpur': 'MY', 'Asia/Jakarta': 'ID', 'Europe/London': 'GB',
    'Europe/Zurich': 'CH', 'Europe/Berlin': 'DE', 'Europe/Paris': 'FR',
    'Europe/Rome': 'IT', 'Europe/Madrid': 'ES', 'Europe/Amsterdam': 'NL',
    'Europe/Brussels': 'BE', 'Europe/Vienna': 'AT', 'Europe/Dublin': 'IE',
    'Europe/Lisbon': 'PT', 'Europe/Athens': 'GR', 'Europe/Helsinki': 'FI',
    'Europe/Oslo': 'NO', 'Europe/Stockholm': 'SE', 'Europe/Copenhagen': 'DK',
    'America/Toronto': 'CA', 'America/Vancouver': 'CA',
    'America/New_York': 'US', 'America/Chicago': 'US',
    'America/Denver': 'US', 'America/Los_Angeles': 'US',
    'America/Phoenix': 'US', 'Australia/Sydney': 'AU',
    'Australia/Melbourne': 'AU', 'Pacific/Auckland': 'NZ',
    'Africa/Johannesburg': 'ZA',
  };

  Future<void> _loadInitialCurrency() async {
    final candidates = <String?>[];
    try {
      final signals = await _deviceInfoChannel.invokeMapMethod<String, String>(
        'getCountrySignals',
      );

      // Fixed first-install priority: registered network, SIM, timezone,
      // then the device's configured region. These signals do not require
      // mobile data or an internet connection.
      candidates.add(signals?['networkCountry']);
      candidates.add(signals?['simCountry']);

      final zone = signals?['timeZone'];
      candidates.add(zone == null ? null : _timeZoneCountry[zone]);

      candidates.add(signals?['localeCountry']);
    } catch (_) {
      // Native signals may be unavailable on some devices; use Flutter's
      // configured locale as the final country signal.
    }

    candidates.addAll(
      WidgetsBinding.instance.platformDispatcher.locales
          .map((locale) => locale.countryCode),
    );

    // USD is the universal fallback when no detected country has a
    // supported currency mapping.
    var detected = 'USD';
    for (final candidate in candidates) {
      if (candidate == null || candidate.isEmpty) continue;
      final mapped = _countryCurrency[candidate.toUpperCase()];
      if (mapped != null && CurrencyCatalog.supported.contains(mapped)) {
        detected = mapped;
        break;
      }
    }

    if (!mounted || _currencyManuallySelected) return;
    setState(() => _currency = detected);
  }

  static const _completedKey = 'first_time_setup_completed';
  List<String> get currencies => CurrencyCatalog.supported.toList()..sort();
  static const _currencyNames = <String, String>{
    'PKR': 'Pakistani Rupee', 'USD': 'US Dollar', 'GBP': 'British Pound',
    'EUR': 'Euro', 'AED': 'UAE Dirham', 'SAR': 'Saudi Riyal',
    'INR': 'Indian Rupee', 'CAD': 'Canadian Dollar', 'AUD': 'Australian Dollar',
    'JPY': 'Japanese Yen', 'CNY': 'Chinese Yuan', 'CHF': 'Swiss Franc',
    'SGD': 'Singapore Dollar', 'NZD': 'New Zealand Dollar',
    'KWD': 'Kuwaiti Dinar', 'QAR': 'Qatari Riyal', 'BHD': 'Bahraini Dinar',
    'OMR': 'Omani Rial', 'MYR': 'Malaysian Ringgit', 'TRY': 'Turkish Lira',
    'ZAR': 'South African Rand', 'HKD': 'Hong Kong Dollar',
    'IDR': 'Indonesian Rupiah', 'KRW': 'South Korean Won', 'THB': 'Thai Baht',
  };

  @override
  void initState() {
    super.initState();
    // Keep the username empty so its floating label acts as the in-field prompt.
    _currencyDetection = _loadInitialCurrency();
  }

  @override
  void dispose() {
    _nameController.dispose();
    super.dispose();
  }

  Future<void> _refreshSelectedRate() async {
    if (_currency == 'PKR') return;
    final client = HttpClient()..connectionTimeout = const Duration(seconds: 15);
    try {
      final request = await client.getUrl(
        Uri.parse('https://open.er-api.com/v6/latest/PKR'),
      ).timeout(const Duration(seconds: 20));
      request.headers.set(HttpHeaders.acceptHeader, 'application/json');
      final response = await request.close().timeout(const Duration(seconds: 20));
      if (response.statusCode != HttpStatus.ok) {
        throw HttpException('Exchange-rate service returned HTTP ${response.statusCode}.');
      }
      final body = await response.transform(utf8.decoder).join()
          .timeout(const Duration(seconds: 20));
      final payload = jsonDecode(body) as Map<String, dynamic>;
      final rates = payload['rates'] as Map<String, dynamic>?;
      final rate = rates?[_currency];
      if (payload['result'] != 'success' || rate is! num || rate <= 0) {
        throw const FormatException('Selected currency rate is unavailable.');
      }
      await CurrencyService.saveExchangeRate(
        _currency, 1 / rate.toDouble(), source: 'automatic',
      );
    } finally {
      client.close(force: true);
    }
  }

  Future<void> _finish() async {
    final name = _nameController.text.trim();
    if (name.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(appText(context, 'Please enter your name to continue.', 'جاری رکھنے کے لیے اپنا نام درج کریں۔'))),
      );
      return;
    }
    setState(() => _saving = true);
    try {
      // Do not save the temporary USD fallback before device detection ends.
      await _currencyDetection;

      // Exchange rates are refreshed when internet is available, but an
      // offline first launch must still be allowed to complete setup.
      try {
        await _refreshSelectedRate();
      } catch (_) {
        // Keep the existing/default rate; the app can refresh it later.
      }

      await GeneralPreferences.instance.setProfileName(name);
      await CurrencyService.setBaseCurrency(_currency);

      // Fresh-install defaults: create only missing standard wallets, all
      // using the base currency selected during first-time setup.
      await WalletService.ensureDefaultWallets(
        currency: _currency,
        defaults: [
          // Bank wallets
          {'name': 'Allied Bank', 'type': 'Bank', 'currency': 'PKR', 'icon_code': Icons.account_balance_outlined.codePoint},
          {'name': 'Askari Bank', 'type': 'Bank', 'currency': 'PKR', 'icon_code': Icons.account_balance_outlined.codePoint},
          {'name': 'Bank Alfalah', 'type': 'Bank', 'currency': 'PKR', 'icon_code': Icons.account_balance_outlined.codePoint},
          {'name': 'Bank Al Habib', 'type': 'Bank', 'currency': 'PKR', 'icon_code': Icons.account_balance_outlined.codePoint},
          {'name': 'Bank of Punjab', 'type': 'Bank', 'currency': 'PKR', 'icon_code': Icons.account_balance_outlined.codePoint},
          {'name': 'MCB Bank', 'type': 'Bank', 'currency': 'PKR', 'icon_code': Icons.account_balance_outlined.codePoint},
          {'name': 'MCB Islamic Bank', 'type': 'Bank', 'currency': 'PKR', 'icon_code': Icons.account_balance_outlined.codePoint},
          {'name': 'Meezan Bank', 'type': 'Bank', 'currency': 'PKR', 'icon_code': Icons.account_balance_outlined.codePoint},
          {'name': 'Standard Chartered Bank', 'type': 'Bank', 'currency': 'PKR', 'icon_code': Icons.account_balance_outlined.codePoint},
          {'name': 'United Bank Limited', 'type': 'Bank', 'currency': 'PKR', 'icon_code': Icons.account_balance_outlined.codePoint},
          {'name': 'Mobilink Microfinance Bank', 'type': 'Bank', 'currency': 'PKR', 'icon_code': Icons.account_balance_outlined.codePoint},
          {'name': 'Fasset', 'type': 'Bank', 'currency': 'USD', 'icon_code': Icons.account_balance_outlined.codePoint},
          {'name': 'iVestor', 'type': 'Bank', 'currency': 'AED', 'icon_code': Icons.account_balance_outlined.codePoint},
          {'name': 'Mashreq Bank', 'type': 'Bank', 'currency': 'AED', 'icon_code': Icons.account_balance_outlined.codePoint},
          {'name': 'Raqami Islamic Bank', 'type': 'Bank', 'currency': 'PKR', 'icon_code': Icons.account_balance_outlined.codePoint},

          // Cash wallets
          {'name': 'Cash (PKR)', 'type': 'Cash', 'currency': 'PKR', 'icon_code': Icons.payments_outlined.codePoint},
          {'name': 'Cash (AED)', 'type': 'Cash', 'currency': 'AED', 'icon_code': Icons.payments_outlined.codePoint},
          {'name': 'Cash (SAR)', 'type': 'Cash', 'currency': 'SAR', 'icon_code': Icons.payments_outlined.codePoint},
          {'name': 'Khuda Bakhsh', 'type': 'Cash', 'currency': 'PKR', 'icon_code': Icons.payments_outlined.codePoint},
          {'name': 'Kashif Lashari', 'type': 'Cash', 'currency': 'PKR', 'icon_code': Icons.payments_outlined.codePoint},
          {'name': 'Saima Laashary', 'type': 'Cash', 'currency': 'PKR', 'icon_code': Icons.payments_outlined.codePoint},

          // Digital wallets (the existing Wallet Type dropdown option)
          {'name': 'Easypaisa', 'type': 'Digital Wallet', 'currency': 'PKR', 'icon_code': Icons.account_balance_wallet_outlined.codePoint},
          {'name': 'JazzCash', 'type': 'Digital Wallet', 'currency': 'PKR', 'icon_code': Icons.account_balance_wallet_outlined.codePoint},
          {'name': 'NayaPay', 'type': 'Digital Wallet', 'currency': 'PKR', 'icon_code': Icons.account_balance_wallet_outlined.codePoint},
          {'name': 'SadaPay', 'type': 'Digital Wallet', 'currency': 'PKR', 'icon_code': Icons.account_balance_wallet_outlined.codePoint},
          {'name': 'Payoneer', 'type': 'Digital Wallet', 'currency': 'USD', 'icon_code': Icons.account_balance_wallet_outlined.codePoint},
          {'name': 'WorldFirst', 'type': 'Digital Wallet', 'currency': 'USD', 'icon_code': Icons.account_balance_wallet_outlined.codePoint},
          {'name': 'Trading', 'type': 'Investment', 'currency': 'USD', 'icon_code': Icons.trending_up_outlined.codePoint},
          {'name': 'RedotPay', 'type': 'Digital Wallet', 'currency': 'USD', 'icon_code': Icons.account_balance_wallet_outlined.codePoint},
          {'name': 'OPay', 'type': 'Digital Wallet', 'currency': 'USD', 'icon_code': Icons.account_balance_wallet_outlined.codePoint},
          {'name': 'nSave', 'type': 'Digital Wallet', 'currency': 'USD', 'icon_code': Icons.account_balance_wallet_outlined.codePoint},
        ],
      );

      final prefs = await SharedPreferences.getInstance();
      await prefs.setBool(_completedKey, true);
      if (!mounted) return;
      Navigator.of(context).pushReplacement(
        MaterialPageRoute(builder: (_) => const MainScreen()),
      );
    } catch (error) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('${appText(context, 'Setup could not be saved', 'سیٹ اپ محفوظ نہیں ہو سکا')}: $error')),
      );
      setState(() => _saving = false);
    }
  }

  static const Map<String, String> _currencyFlags = {
    'PKR':'🇵🇰','USD':'🇺🇸','GBP':'🇬🇧','EUR':'🇪🇺','AED':'🇦🇪',
    'SAR':'🇸🇦','INR':'🇮🇳','CAD':'🇨🇦','AUD':'🇦🇺','JPY':'🇯🇵',
    'CNY':'🇨🇳','CHF':'🇨🇭','SGD':'🇸🇬','NZD':'🇳🇿','KWD':'🇰🇼',
    'QAR':'🇶🇦','BHD':'🇧🇭','OMR':'🇴🇲','MYR':'🇲🇾','TRY':'🇹🇷',
    'ZAR':'🇿🇦','HKD':'🇭🇰','IDR':'🇮🇩','KRW':'🇰🇷','THB':'🇹🇭',
  };

  Future<void> _showCurrencyPicker() async {
    final theme = Theme.of(context);
    final picked = await BottomSheet.show<String>(
      title: appText(context, 'Choose base currency', 'بنیادی کرنسی منتخب کریں'),
      context: context, isScrollControlled: true, useSafeArea: true,
      builder: (sheetContext) {
        var query = '';
        return StatefulBuilder(builder: (context, setSheetState) {
          final filtered = currencies.where((code) {
            final name = _currencyNames[code] ?? code;
            final q = query.trim().toLowerCase();
            return q.isEmpty || code.toLowerCase().contains(q) || name.toLowerCase().contains(q);
          }).toList();
          return Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              
              Padding(
                padding: const EdgeInsets.fromLTRB(AppPagePadding.defaultHorizontal, 8, AppPagePadding.defaultHorizontal, 16),
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                const SizedBox(height: 4),
                Text(appText(context, 'Search by currency name or code', 'کرنسی کے نام یا کوڈ سے تلاش کریں'), style: theme.textTheme.bodySmall?.copyWith(color: theme.colorScheme.onSurfaceVariant)),
                const SizedBox(height: 14),
                TextField(autofocus: true, onChanged: (v) => setSheetState(() => query = v),
                  decoration: BottomSheet.fieldDecoration(context, InputDecoration(hintText: appText(context, 'Search currencies...', 'کرنسیاں تلاش کریں...'),
                    prefixIcon: const Icon(Icons.search_rounded),)),
                ),
                const SizedBox(height: BottomSheet.fieldVerticalGap),
                Flexible(child: ListView.separated(shrinkWrap: true, itemCount: filtered.length,
                  separatorBuilder: (_, __) => const SizedBox(height: 4),
                  itemBuilder: (context, index) {
                    final code = filtered[index]; final selected = code == _currency;
                    return Material(
                      color: selected ? theme.colorScheme.primaryContainer.withOpacity(.65) : theme.colorScheme.surfaceContainerLow,
                      borderRadius: BorderRadius.circular(15),
                      child: InkWell(borderRadius: BorderRadius.circular(15),
                        onTap: () => Navigator.pop(sheetContext, code),
                        child: Padding(padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
                          child: Row(children: [
                            Text(_currencyFlags[code] ?? '🌐', style: const TextStyle(fontSize: 24)),
                            const SizedBox(width: 13),
                            Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                              Text(code, style: theme.textTheme.titleSmall?.copyWith(fontWeight: FontWeight.w800)),
                              Text(_currencyNames[code] ?? code, style: theme.textTheme.bodySmall?.copyWith(color: theme.colorScheme.onSurfaceVariant)),
                            ])),
                            if (selected) Icon(Icons.check_circle_rounded, color: theme.colorScheme.primary),
                          ]),
                        ),
                      ),
                    );
                  })),
                ]),
              ),
            ],
          );
        });
      });
    if (picked != null && mounted) {
      setState(() {
        _currency = picked;
        _currencyManuallySelected = true;
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Scaffold(
      body: SafeArea(
        child: Center(
          child: SingleChildScrollView(
            padding: EdgeInsets.fromLTRB(AppPagePadding.defaultHorizontal, 24, AppPagePadding.defaultHorizontal, 24),
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 460),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Container(
                    padding: const EdgeInsets.all(16),
                    decoration: BoxDecoration(
                      color: theme.colorScheme.primaryContainer,
                      borderRadius: BorderRadius.circular(26),
                    ),
                    child: Row(
                      children: [
                        Container(
                          height: 64,
                          width: 64,
                          alignment: Alignment.center,
                          decoration: BoxDecoration(
                            color: theme.colorScheme.surface.withOpacity(0.55),
                            borderRadius: BorderRadius.circular(20),
                          ),
                          child: Icon(
                            Icons.account_balance_wallet_rounded,
                            size: 36,
                            color: theme.colorScheme.primary,
                          ),
                        ),
                        const SizedBox(width: 14),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              Text(
                                'Welcome to My Finance',
                                style: theme.textTheme.titleLarge?.copyWith(
                                  fontWeight: FontWeight.w800,
                                ),
                              ),
                              const SizedBox(height: 5),
                              Text(
                                "Let's personalize your experience",
                                style: theme.textTheme.bodySmall?.copyWith(
                                  color: theme.colorScheme.onPrimaryContainer,
                                ),
                              ),
                            ],
                          ),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(height: 32),
                  TextField(
                    controller: _nameController,
                    autofocus: true,
                    textCapitalization: TextCapitalization.words,
                    textInputAction: TextInputAction.done,
                    onSubmitted: (_) => _finish(),
                    decoration: BottomSheet.fieldDecoration(context, InputDecoration(
                      labelText: appText(context, 'Username', 'صارف نام'),
                      hintText: appText(context, 'Enter username', 'صارف نام درج کریں'),
                      floatingLabelBehavior: FloatingLabelBehavior.always,
                      prefixIcon: const Icon(Icons.person_outline_rounded),
                    )),
                  ),
                  const SizedBox(height: 16),
                  Material(
                    color: Colors.transparent,
                    child: InkWell(
                      borderRadius: BorderRadius.circular(4),
                      onTap: _saving ? null : _showCurrencyPicker,
                      child: InputDecorator(
                        isEmpty: false,
                        decoration: BottomSheet.fieldDecoration(
                          context,
                          InputDecoration(
                            labelText: appText(context, 'Base Currency', 'بنیادی کرنسی'),
                            floatingLabelBehavior: FloatingLabelBehavior.always,
                          ),
                        ),
                        child: Row(
                          children: [
                            Text(
                              _currencyFlags[_currency] ?? '🌐',
                              style: const TextStyle(fontSize: 22),
                            ),
                            const SizedBox(width: 10),
                            Expanded(
                              child: Text(
                                _currency + '  ·  ' + (_currencyNames[_currency] ?? _currency),
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: theme.textTheme.bodyMedium?.copyWith(
                                  fontWeight: FontWeight.w600,
                                ),
                              ),
                            ),
                            const Icon(Icons.unfold_more_rounded, size: 20),
                          ],
                        ),
                      ),
                    ),
                  ),
                  const SizedBox(height: 28),
                  SizedBox(
                    height: 52,
                    child: FilledButton(
                      onPressed: _saving ? null : _finish,
                      child: _saving
                        ? const SizedBox(width: 22, height: 22,
                            child: CircularProgressIndicator(strokeWidth: 2))
                        : Text(appText(context, 'Get Started', 'شروع کریں'), style: const TextStyle(fontWeight: FontWeight.w700)),
                    ),
                  ),
                  const SizedBox(height: 13),
                  Text(appText(context, 'You can change your name and currency anytime in Settings.', 'آپ کسی بھی وقت ترتیبات میں اپنا نام اور کرنسی تبدیل کر سکتے ہیں۔'),
                    textAlign: TextAlign.center,
                    style: theme.textTheme.bodySmall?.copyWith(
                      color: theme.colorScheme.onSurfaceVariant)),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}
