/// Asset ki purchase, valuation, sale aur linked payment details represent karta hai.
class AssetsModel {
  final int? id;
  final String name;
  final String AssetType;
  final double purchasePrice;
  final double currentValue;
  final DateTime purchaseDate;
  final int walletId;
  final String paymentType;
  final int? partyId;
  final String currency;
  final int? linkedLoanId;
  final String description;
  final String notes;
  final bool isSold;
  final bool includeInConsolidatedBalance;
  final DateTime? saleDate;
  final double? salePrice;
  final int? saleWalletId;
  final double? saleWalletAmount;
  final String saleWalletCurrency;
  final double saleExchangeRate;
  final bool saleIsManualRate;
  final String saleRateSource;
  final String? saleBaseCurrencyAtTime;
  final double? saleBaseExchangeRate;
  final double? saleBaseConvertedAmount;
  final String? saleBaseRateSource;
  final String? purchaseBaseCurrencyAtTime;
  final double? purchaseBaseExchangeRate;
  final double? purchaseBaseConvertedAmount;
  final String? purchaseBaseRateSource;
  final String salePaymentType;
  final int? salePartyId;
  final int? saleLinkedLoanId;
  final DateTime? createdAt;

  const AssetsModel({
    this.id, required this.name, this.AssetType = 'Other',
    required this.purchasePrice, required this.currentValue,
    required this.purchaseDate, required this.walletId,
    this.paymentType = 'Wallet', this.partyId, this.currency = 'PKR',
    this.linkedLoanId, this.description = '', this.notes = '', this.isSold = false,
    this.saleDate, this.salePrice, this.saleWalletId,
    this.saleWalletAmount, this.saleWalletCurrency = 'PKR', this.saleExchangeRate = 1.0, this.saleIsManualRate = false,
    this.saleRateSource = 'Unknown', this.saleBaseCurrencyAtTime, this.saleBaseExchangeRate,
    this.saleBaseConvertedAmount, this.saleBaseRateSource, this.purchaseBaseCurrencyAtTime,
    this.purchaseBaseExchangeRate, this.purchaseBaseConvertedAmount, this.purchaseBaseRateSource,
    this.salePaymentType = 'Wallet', this.salePartyId,
    this.saleLinkedLoanId, this.createdAt,
    this.includeInConsolidatedBalance = false,
  });

  /// Sold asset ka purchase price ke muqablay mein profit ya loss deta hai.
  double get profitOrLoss => !isSold || salePrice == null ? 0 : salePrice! - purchasePrice;

  /// Database row ko typed asset model mein convert karta hai.
  factory AssetsModel.fromMap(Map<String, dynamic> map) => AssetsModel(
    id: (map['id'] as num?)?.toInt(),
    name: (map['name'] ?? '').toString(),
    AssetType: (map['asset_type'] ?? 'Other').toString(),
    purchasePrice: (map['purchase_price'] as num?)?.toDouble() ?? 0,
    currentValue: (map['current_value'] as num?)?.toDouble() ?? 0,
    purchaseDate: DateTime.tryParse((map['purchase_date'] ?? '').toString()) ?? DateTime.now(),
    walletId: (map['wallet_id'] as num?)?.toInt() ?? 0,
    paymentType: (map['payment_type'] ?? 'Wallet').toString(),
    partyId: (map['party_id'] as num?)?.toInt(),
    currency: (map['currency'] ?? 'PKR').toString().toUpperCase(),
    linkedLoanId: (map['linked_loan_id'] as num?)?.toInt(),
    description: (map['description'] ?? '').toString(),
    notes: (map['notes'] ?? '').toString(),
    isSold: (map['is_sold'] as num?)?.toInt() == 1,
    includeInConsolidatedBalance: (map['include_in_consolidated_balance'] as num?)?.toInt() == 1,
    saleDate: map['sale_date'] == null ? null : DateTime.tryParse(map['sale_date'].toString()),
    salePrice: (map['sale_price'] as num?)?.toDouble(),
    saleWalletId: (map['sale_wallet_id'] as num?)?.toInt(),
    saleWalletAmount: (map['sale_wallet_amount'] as num?)?.toDouble(),
    saleWalletCurrency: (map['sale_wallet_currency'] ?? map['currency'] ?? 'PKR').toString().toUpperCase(),
    saleExchangeRate: (map['sale_exchange_rate'] as num?)?.toDouble() ?? 1.0,
    saleIsManualRate: (map['sale_is_manual_rate'] as num?)?.toInt() == 1,
    saleRateSource: (map['sale_rate_source'] ?? 'Unknown').toString(),
    saleBaseCurrencyAtTime: map['sale_base_currency_at_time']?.toString(),
    saleBaseExchangeRate: (map['sale_base_exchange_rate'] as num?)?.toDouble(),
    saleBaseConvertedAmount: (map['sale_base_converted_amount'] as num?)?.toDouble(),
    saleBaseRateSource: map['sale_base_rate_source']?.toString(),
    purchaseBaseCurrencyAtTime: map['purchase_base_currency_at_time']?.toString(),
    purchaseBaseExchangeRate: (map['purchase_base_exchange_rate'] as num?)?.toDouble(),
    purchaseBaseConvertedAmount: (map['purchase_base_converted_amount'] as num?)?.toDouble(),
    purchaseBaseRateSource: map['purchase_base_rate_source']?.toString(),
    salePaymentType: (map['sale_payment_type'] ?? 'Wallet').toString(),
    salePartyId: (map['sale_party_id'] as num?)?.toInt(),
    saleLinkedLoanId: (map['sale_linked_loan_id'] as num?)?.toInt(),
    createdAt: map['created_at'] == null ? null : DateTime.tryParse(map['created_at'].toString()),
  );

  Map<String, dynamic> toMap() => {
    if (id != null) 'id': id, 'name': name, 'asset_type': AssetType,
    'purchase_price': purchasePrice, 'current_value': currentValue,
    'purchase_date': purchaseDate.toIso8601String(), 'wallet_id': walletId,
    'payment_type': paymentType, 'party_id': partyId, 'currency': currency.toUpperCase(),
    'linked_loan_id': linkedLoanId, 'description': description, 'notes': notes,
    'is_sold': isSold ? 1 : 0, 'include_in_consolidated_balance': includeInConsolidatedBalance ? 1 : 0, 'sale_date': saleDate?.toIso8601String(),
    'sale_price': salePrice, 'sale_wallet_id': saleWalletId,
    'sale_wallet_amount': saleWalletAmount, 'sale_wallet_currency': saleWalletCurrency.toUpperCase(),
    'sale_exchange_rate': saleExchangeRate, 'sale_is_manual_rate': saleIsManualRate ? 1 : 0,
    'sale_rate_source': saleRateSource, 'sale_base_currency_at_time': saleBaseCurrencyAtTime,
    'sale_base_exchange_rate': saleBaseExchangeRate, 'sale_base_converted_amount': saleBaseConvertedAmount,
    'sale_base_rate_source': saleBaseRateSource,
    'purchase_base_currency_at_time': purchaseBaseCurrencyAtTime,
    'purchase_base_exchange_rate': purchaseBaseExchangeRate,
    'purchase_base_converted_amount': purchaseBaseConvertedAmount,
    'purchase_base_rate_source': purchaseBaseRateSource,
    'sale_payment_type': salePaymentType, 'sale_party_id': salePartyId,
    'sale_linked_loan_id': saleLinkedLoanId, 'created_at': createdAt?.toIso8601String(),
  };

  AssetsModel copyWith({
    int? id, String? name, String? AssetType, double? purchasePrice,
    double? currentValue, DateTime? purchaseDate, int? walletId,
    String? paymentType, int? partyId, String? currency, int? linkedLoanId,
    String? description, String? notes, bool? isSold, bool? includeInConsolidatedBalance, Object? saleDate = _unset,
    Object? salePrice = _unset, Object? saleWalletId = _unset,
    Object? saleWalletAmount = _unset, String? saleWalletCurrency, double? saleExchangeRate, bool? saleIsManualRate,
    String? salePaymentType, String? saleRateSource, Object? saleBaseCurrencyAtTime = _unset,
    Object? saleBaseExchangeRate = _unset, Object? saleBaseConvertedAmount = _unset,
    Object? saleBaseRateSource = _unset, Object? purchaseBaseCurrencyAtTime = _unset,
    Object? purchaseBaseExchangeRate = _unset, Object? purchaseBaseConvertedAmount = _unset,
    Object? purchaseBaseRateSource = _unset, Object? salePartyId = _unset,
    Object? saleLinkedLoanId = _unset, Object? createdAt = _unset,
  }) => AssetsModel(
    id: id ?? this.id, name: name ?? this.name, AssetType: AssetType ?? this.AssetType,
    purchasePrice: purchasePrice ?? this.purchasePrice,
    currentValue: currentValue ?? this.currentValue,
    purchaseDate: purchaseDate ?? this.purchaseDate, walletId: walletId ?? this.walletId,
    paymentType: paymentType ?? this.paymentType,
    partyId: partyId ?? this.partyId, currency: currency ?? this.currency,
    linkedLoanId: linkedLoanId ?? this.linkedLoanId,
    description: description ?? this.description, notes: notes ?? this.notes,
    isSold: isSold ?? this.isSold,
    includeInConsolidatedBalance: includeInConsolidatedBalance ?? this.includeInConsolidatedBalance,
    saleDate: identical(saleDate, _unset) ? this.saleDate : saleDate as DateTime?,
    salePrice: identical(salePrice, _unset) ? this.salePrice : salePrice as double?,
    saleWalletId: identical(saleWalletId, _unset) ? this.saleWalletId : saleWalletId as int?,
    saleWalletAmount: identical(saleWalletAmount, _unset) ? this.saleWalletAmount : saleWalletAmount as double?,
    saleWalletCurrency: saleWalletCurrency ?? this.saleWalletCurrency,
    saleExchangeRate: saleExchangeRate ?? this.saleExchangeRate,
    saleIsManualRate: saleIsManualRate ?? this.saleIsManualRate,
    saleRateSource: saleRateSource ?? this.saleRateSource,
    saleBaseCurrencyAtTime: identical(saleBaseCurrencyAtTime, _unset) ? this.saleBaseCurrencyAtTime : saleBaseCurrencyAtTime as String?,
    saleBaseExchangeRate: identical(saleBaseExchangeRate, _unset) ? this.saleBaseExchangeRate : saleBaseExchangeRate as double?,
    saleBaseConvertedAmount: identical(saleBaseConvertedAmount, _unset) ? this.saleBaseConvertedAmount : saleBaseConvertedAmount as double?,
    saleBaseRateSource: identical(saleBaseRateSource, _unset) ? this.saleBaseRateSource : saleBaseRateSource as String?,
    purchaseBaseCurrencyAtTime: identical(purchaseBaseCurrencyAtTime, _unset) ? this.purchaseBaseCurrencyAtTime : purchaseBaseCurrencyAtTime as String?,
    purchaseBaseExchangeRate: identical(purchaseBaseExchangeRate, _unset) ? this.purchaseBaseExchangeRate : purchaseBaseExchangeRate as double?,
    purchaseBaseConvertedAmount: identical(purchaseBaseConvertedAmount, _unset) ? this.purchaseBaseConvertedAmount : purchaseBaseConvertedAmount as double?,
    purchaseBaseRateSource: identical(purchaseBaseRateSource, _unset) ? this.purchaseBaseRateSource : purchaseBaseRateSource as String?,
    salePaymentType: salePaymentType ?? this.salePaymentType,
    salePartyId: identical(salePartyId, _unset) ? this.salePartyId : salePartyId as int?,
    saleLinkedLoanId: identical(saleLinkedLoanId, _unset) ? this.saleLinkedLoanId : saleLinkedLoanId as int?,
    createdAt: identical(createdAt, _unset) ? this.createdAt : createdAt as DateTime?,
  );
}
const Object _unset = Object();
