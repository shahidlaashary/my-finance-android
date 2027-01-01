import 'package:sqflite/sqflite.dart';

import 'package:my_finance/core/database/database_manager.dart';
import 'package:my_finance/modules/finance/services/wallet_service.dart';
import 'package:my_finance/modules/finance/services/category_service.dart';
import 'package:my_finance/modules/finance/services/currency_service.dart';

/// My Finance app ka central SQLite schema aur compatibility facade.
///
/// Fresh install par version 1 ka mukammal finance database schema banata hai.
class FinanceDB {
  FinanceDB._();

  static final FinanceDB instance = FinanceDB._();

  /// Shared finance connection initialize karta hai. Fresh-install schema
  /// FinanceDB ke paas rehta hai aur DatabaseManager aik connection manage karta hai.
  Future<void> init() async {
    await DatabaseManager.instance.initialize(onCreate: _createDatabase);
  }

  /// Existing/restored Finance database mein tamam central tables aur indexes
  /// safely ensure karta hai. IF NOT EXISTS aur idempotent seed inserts ki wajah
  /// se pehle se mojood records/settings overwrite nahi hotin.
  Future<void> ensureSchema() async {
    final db = DatabaseManager.instance.database;
    await db.transaction((txn) => _createDatabase(txn, 1));
  }

  // Database band karke restore ke baad dobara kholne ke liye.
  Future<void> close() => DatabaseManager.instance.close();

  // Restore ke baad naya database connection shuru karta hai.
  Future<void> reopen() => init();

  Future<void> _createDatabase(DatabaseExecutor db, int version) async {
    // Wallets ka table.
    await db.execute('''
      CREATE TABLE IF NOT EXISTS wallets (
        id INTEGER PRIMARY KEY AUTOINCREMENT,
        name TEXT NOT NULL,
        type TEXT NOT NULL,
        custom_type TEXT,
        currency TEXT NOT NULL DEFAULT 'PKR',
        balance REAL NOT NULL DEFAULT 0,
        opening_balance REAL NOT NULL DEFAULT 0,
        notes TEXT NOT NULL DEFAULT '',
        account_holder TEXT,
        account_no_iban TEXT,
        swift_bic_code TEXT,
        local_bank_code TEXT,
        icon_code INTEGER NOT NULL,
        exclude_total INTEGER NOT NULL DEFAULT 0,
        is_archived INTEGER NOT NULL DEFAULT 0,
        created_at TEXT NOT NULL
      )
    ''');

    // Transactions ka table.
    // to_amount aur exchange_rate cross-currency transfers ke liye hain.
    // balance_delta manual balance adjustment ke liye hai.
    await db.execute('''
      CREATE TABLE IF NOT EXISTS transactions (
        id INTEGER PRIMARY KEY AUTOINCREMENT,
        type TEXT NOT NULL,
        amount REAL NOT NULL,
        wallet_id INTEGER NOT NULL,
        to_wallet_id INTEGER,
        to_amount REAL,
        exchange_rate REAL,
        wallet_currency TEXT NOT NULL DEFAULT 'PKR',
        to_wallet_currency TEXT,
        from_currency TEXT NOT NULL DEFAULT 'PKR',
        to_currency TEXT,
        rate_source TEXT NOT NULL DEFAULT 'Unknown',
        base_currency_at_time TEXT,
        base_exchange_rate REAL,
        base_converted_amount REAL,
        base_rate_source TEXT,
        foreign_currency TEXT,
        foreign_amount REAL,
        foreign_exchange_rate REAL,
        foreign_rate_source TEXT,
        balance_delta REAL,
        category TEXT NOT NULL DEFAULT '',
        description TEXT NOT NULL DEFAULT '',
        note TEXT NOT NULL DEFAULT '',
        date TEXT NOT NULL,
        created_at TEXT NOT NULL
      )
    ''');

    // Har currency ke aik unit ki selected app Base Currency mein qeemat.
    await db.execute('''
      CREATE TABLE IF NOT EXISTS exchange_rates (
        id INTEGER PRIMARY KEY AUTOINCREMENT,
        currency TEXT NOT NULL UNIQUE,
        rate REAL NOT NULL,
        updated_at TEXT NOT NULL
      )
    ''');

    // Manual rates independent currency pairs hain; automatic refresh inhein touch nahi karta.
    await db.execute('''
      CREATE TABLE IF NOT EXISTS manual_currency_pairs (
        id INTEGER PRIMARY KEY AUTOINCREMENT,
        from_currency TEXT NOT NULL,
        to_currency TEXT NOT NULL,
        rate REAL NOT NULL,
        updated_at TEXT NOT NULL,
        reference_base_currency TEXT NOT NULL DEFAULT 'PKR',
        reference_rate REAL NOT NULL DEFAULT 0,
        is_base_linked INTEGER NOT NULL DEFAULT 0,
        is_rate_pending INTEGER NOT NULL DEFAULT 0,
        UNIQUE(from_currency, to_currency)
      )
    ''');

    await db.execute('''
      CREATE TABLE IF NOT EXISTS app_settings (
        setting_key TEXT PRIMARY KEY,
        setting_value TEXT
      )
    ''');

    // PKR app ki bunyadi currency hai.
    await db.insert('exchange_rates', {
      'currency': 'PKR',
      'rate': 1.0,
      'updated_at': DateTime.now().toIso8601String(),
    }, conflictAlgorithm: ConflictAlgorithm.ignore);

    // App ki bunyadi currency ki setting.
    await db.insert('app_settings', {
      'setting_key': 'main_currency',
      'setting_value': 'PKR',
    }, conflictAlgorithm: ConflictAlgorithm.ignore);

    // Property Manager module ka schema bhi isi shared database mein rehta hai.
    await db.execute('''
      CREATE TABLE IF NOT EXISTS properties (
        id INTEGER PRIMARY KEY AUTOINCREMENT,
        name TEXT NOT NULL,
        type TEXT NOT NULL DEFAULT 'House',
        address TEXT NOT NULL DEFAULT '',
        ownership TEXT NOT NULL DEFAULT 'Owned',
        area TEXT NOT NULL DEFAULT '',
        purchase_price REAL NOT NULL DEFAULT 0,
        purchase_date TEXT NOT NULL DEFAULT '',
        current_value REAL NOT NULL DEFAULT 0,
        status TEXT NOT NULL DEFAULT 'Active',
        notes TEXT NOT NULL DEFAULT '',
        created_at TEXT NOT NULL
      )
    ''');
    await db.execute('''
      CREATE TABLE IF NOT EXISTS properties_tenants (
        id INTEGER PRIMARY KEY AUTOINCREMENT,
        name TEXT NOT NULL,
        phone TEXT NOT NULL DEFAULT '',
        email TEXT NOT NULL DEFAULT '',
        identity_number TEXT NOT NULL DEFAULT '',
        notes TEXT NOT NULL DEFAULT '',
        created_at TEXT NOT NULL
      )
    ''');
    await db.execute('''
      CREATE TABLE IF NOT EXISTS properties_contracts (
        id INTEGER PRIMARY KEY AUTOINCREMENT,
        property_id INTEGER NOT NULL,
        tenant_id INTEGER NOT NULL,
        contract_type TEXT NOT NULL DEFAULT 'Rental',
        start_date TEXT NOT NULL,
        end_date TEXT NOT NULL DEFAULT '',
        rent REAL NOT NULL DEFAULT 0,
        frequency TEXT NOT NULL DEFAULT 'Monthly',
        deposit REAL NOT NULL DEFAULT 0,
        status TEXT NOT NULL DEFAULT 'Draft',
        notes TEXT NOT NULL DEFAULT '',
        created_at TEXT NOT NULL
      )
    ''');
    await db.execute('''
      CREATE TABLE IF NOT EXISTS properties_documents (
        id INTEGER PRIMARY KEY AUTOINCREMENT,
        property_id INTEGER NOT NULL,
        title TEXT NOT NULL,
        file_name TEXT NOT NULL,
        file_path TEXT NOT NULL,
        mime_type TEXT NOT NULL DEFAULT '',
        created_at TEXT NOT NULL
      )
    ''');
    await db.execute('CREATE INDEX IF NOT EXISTS idx_properties_contracts_property ON properties_contracts(property_id)');
    await db.execute('CREATE INDEX IF NOT EXISTS idx_properties_contracts_tenant ON properties_contracts(tenant_id)');
    await db.execute('CREATE INDEX IF NOT EXISTS idx_properties_documents_property ON properties_documents(property_id)');

    await db.execute('''
      CREATE TABLE IF NOT EXISTS properties_owners (
        id INTEGER PRIMARY KEY AUTOINCREMENT,
        name TEXT NOT NULL,
        phone TEXT NOT NULL DEFAULT '',
        email TEXT NOT NULL DEFAULT '',
        identity_number TEXT NOT NULL DEFAULT '',
        address TEXT NOT NULL DEFAULT '',
        notes TEXT NOT NULL DEFAULT '',
        created_at TEXT NOT NULL
      )
    ''');
    await db.execute('''
      CREATE TABLE IF NOT EXISTS properties_owner_links (
        id INTEGER PRIMARY KEY AUTOINCREMENT,
        property_id INTEGER NOT NULL,
        owner_id INTEGER NOT NULL,
        ownership_share REAL NOT NULL DEFAULT 100,
        created_at TEXT NOT NULL,
        UNIQUE(property_id, owner_id)
      )
    ''');
    await db.execute('''
      CREATE TABLE IF NOT EXISTS properties_rent_schedules (
        id INTEGER PRIMARY KEY AUTOINCREMENT,
        contract_id INTEGER NOT NULL,
        amount REAL NOT NULL,
        frequency TEXT NOT NULL DEFAULT 'Monthly',
        start_date TEXT NOT NULL,
        end_date TEXT NOT NULL DEFAULT '',
        next_due_date TEXT NOT NULL,
        status TEXT NOT NULL DEFAULT 'Active',
        notes TEXT NOT NULL DEFAULT '',
        created_at TEXT NOT NULL
      )
    ''');
    await db.execute('''
      CREATE TABLE IF NOT EXISTS properties_rent_payments (
        id INTEGER PRIMARY KEY AUTOINCREMENT,
        contract_id INTEGER NOT NULL,
        schedule_id INTEGER,
        due_date TEXT NOT NULL,
        amount_due REAL NOT NULL,
        amount_paid REAL NOT NULL DEFAULT 0,
        paid_date TEXT NOT NULL DEFAULT '',
        status TEXT NOT NULL DEFAULT 'Pending',
        payment_method TEXT NOT NULL DEFAULT '',
        reference TEXT NOT NULL DEFAULT '',
        notes TEXT NOT NULL DEFAULT '',
        created_at TEXT NOT NULL
      )
    ''');
    await db.execute('CREATE INDEX IF NOT EXISTS idx_properties_owner_links_property ON properties_owner_links(property_id)');
    await db.execute('CREATE INDEX IF NOT EXISTS idx_properties_owner_links_owner ON properties_owner_links(owner_id)');
    await db.execute('CREATE INDEX IF NOT EXISTS idx_properties_rent_schedules_contract ON properties_rent_schedules(contract_id)');
    await db.execute('CREATE INDEX IF NOT EXISTS idx_properties_rent_payments_contract ON properties_rent_payments(contract_id)');
    await db.execute('CREATE INDEX IF NOT EXISTS idx_properties_rent_payments_due ON properties_rent_payments(due_date, status)');
    await db.execute('CREATE UNIQUE INDEX IF NOT EXISTS idx_properties_rent_schedule_due_unique ON properties_rent_payments(schedule_id, due_date)');

    await db.execute('''
      CREATE TABLE IF NOT EXISTS properties_maintenance (
        id INTEGER PRIMARY KEY AUTOINCREMENT,
        property_id INTEGER NOT NULL,
        title TEXT NOT NULL,
        description TEXT NOT NULL DEFAULT '',
        category TEXT NOT NULL DEFAULT 'General',
        priority TEXT NOT NULL DEFAULT 'Medium',
        assigned_to TEXT NOT NULL DEFAULT '',
        estimated_cost REAL NOT NULL DEFAULT 0,
        actual_cost REAL NOT NULL DEFAULT 0,
        status TEXT NOT NULL DEFAULT 'Open',
        due_date TEXT NOT NULL DEFAULT '',
        completed_date TEXT NOT NULL DEFAULT '',
        photo_path TEXT NOT NULL DEFAULT '',
        created_at TEXT NOT NULL
      )
    ''');
    await db.execute('CREATE INDEX IF NOT EXISTS idx_properties_maintenance_property ON properties_maintenance(property_id)');
    await db.execute('CREATE INDEX IF NOT EXISTS idx_properties_maintenance_status_due ON properties_maintenance(status, due_date)');


    // Optional Finance modules and shared Finance infrastructure.
    // All Finance tables are created here once, before any module uses them.
    await db.execute('''
CREATE TABLE IF NOT EXISTS finance_attachments (
        id INTEGER PRIMARY KEY AUTOINCREMENT,
        owner_type TEXT NOT NULL,
        owner_id INTEGER NOT NULL,
        file_path TEXT NOT NULL,
        file_name TEXT NOT NULL,
        file_type TEXT NOT NULL,
        file_size INTEGER NOT NULL DEFAULT 0,
        created_at TEXT NOT NULL
      )
    ''');

    await db.execute('''
CREATE TABLE IF NOT EXISTS recycle_bin (
        id INTEGER PRIMARY KEY AUTOINCREMENT,
        entity_type TEXT NOT NULL,
        entity_title TEXT NOT NULL,
        source_table TEXT NOT NULL,
        source_id TEXT NOT NULL,
        payload TEXT NOT NULL,
        related_payload TEXT,
        deleted_at TEXT NOT NULL,
        expires_at TEXT
      )
    ''');

    await db.execute('''
CREATE TABLE IF NOT EXISTS goals (
        id INTEGER PRIMARY KEY AUTOINCREMENT,
        name TEXT NOT NULL,
        target_amount REAL NOT NULL,
        saved_amount REAL NOT NULL DEFAULT 0,
        start_date TEXT,
        target_date TEXT,
        wallet_id INTEGER,
        notes TEXT NOT NULL DEFAULT '',
        is_completed INTEGER NOT NULL DEFAULT 0,
        created_at TEXT NOT NULL
      )
    ''');

    await db.execute('''
CREATE TABLE IF NOT EXISTS goal_contributions (
        id INTEGER PRIMARY KEY AUTOINCREMENT,
        goal_id INTEGER NOT NULL,
        wallet_id INTEGER NOT NULL,
        amount REAL NOT NULL,
        type TEXT NOT NULL DEFAULT 'contribution',
        date TEXT NOT NULL,
        note TEXT NOT NULL DEFAULT '',
        created_at TEXT NOT NULL
      )
    ''');

    await db.execute('''
CREATE TABLE IF NOT EXISTS budgets (
        id INTEGER PRIMARY KEY AUTOINCREMENT,
        name TEXT NOT NULL,
        category TEXT,
        limit_amount REAL NOT NULL,
        spent_amount REAL NOT NULL DEFAULT 0,
        period TEXT NOT NULL DEFAULT 'Monthly',
        start_date TEXT NOT NULL,
        end_date TEXT NOT NULL,
        currency TEXT NOT NULL DEFAULT 'PKR',
        is_active INTEGER NOT NULL DEFAULT 1,
        created_at TEXT NOT NULL
      )
    ''');

    await db.execute('''
CREATE TABLE IF NOT EXISTS budget_notes (
        budget_id INTEGER PRIMARY KEY,
        notes TEXT NOT NULL DEFAULT ''
      )
    ''');

    await db.execute('''
CREATE TABLE IF NOT EXISTS recurring_transactions (
        id INTEGER PRIMARY KEY AUTOINCREMENT,
        title TEXT NOT NULL,
        type TEXT NOT NULL,
        amount REAL NOT NULL,
        transfer_fee REAL NOT NULL DEFAULT 0,
        wallet_id INTEGER NOT NULL,
        to_wallet_id INTEGER,
        category TEXT,
        note TEXT,
        frequency TEXT NOT NULL,
        start_date TEXT NOT NULL,
        end_date TEXT,
        next_run_date TEXT NOT NULL,
        is_active INTEGER NOT NULL DEFAULT 1,
        created_at TEXT NOT NULL
      )
    ''');

    await db.execute('''
CREATE TABLE IF NOT EXISTS assets (
        id INTEGER PRIMARY KEY AUTOINCREMENT,
        name TEXT NOT NULL,
        asset_type TEXT NOT NULL DEFAULT 'Other',
        purchase_price REAL NOT NULL,
        current_value REAL NOT NULL,
        purchase_date TEXT NOT NULL,
        wallet_id INTEGER NOT NULL,
        payment_type TEXT NOT NULL DEFAULT 'Wallet',
        party_id INTEGER,
        currency TEXT NOT NULL DEFAULT 'PKR',
        linked_loan_id INTEGER,
        description TEXT NOT NULL DEFAULT '',
        notes TEXT NOT NULL DEFAULT '',
        is_sold INTEGER NOT NULL DEFAULT 0,
        include_in_consolidated_balance INTEGER NOT NULL DEFAULT 0,
        sale_date TEXT,
        sale_price REAL,
        sale_wallet_id INTEGER,
        sale_wallet_amount REAL,
        sale_wallet_currency TEXT NOT NULL DEFAULT 'PKR',
        sale_exchange_rate REAL NOT NULL DEFAULT 1,
        sale_is_manual_rate INTEGER NOT NULL DEFAULT 0,
        sale_rate_source TEXT NOT NULL DEFAULT 'Unknown',
        sale_base_currency_at_time TEXT,
        sale_base_exchange_rate REAL,
        sale_base_converted_amount REAL,
        sale_base_rate_source TEXT,
        purchase_base_currency_at_time TEXT,
        purchase_base_exchange_rate REAL,
        purchase_base_converted_amount REAL,
        purchase_base_rate_source TEXT,
        sale_payment_type TEXT NOT NULL DEFAULT 'Wallet',
        sale_party_id INTEGER,
        sale_linked_loan_id INTEGER,
        created_at TEXT NOT NULL
      )
    ''');

    await db.execute('''
CREATE TABLE IF NOT EXISTS loans (
        id INTEGER PRIMARY KEY AUTOINCREMENT,
        party_id INTEGER,
        loan_type TEXT NOT NULL DEFAULT 'given',
        amount REAL NOT NULL,
        remaining_amount REAL NOT NULL,
        wallet_id INTEGER NOT NULL,
        currency TEXT NOT NULL DEFAULT 'PKR',
        source_type TEXT,
        source_id INTEGER,
        lending_date TEXT NOT NULL,
        due_date TEXT,
        description TEXT NOT NULL DEFAULT '',
        notes TEXT NOT NULL DEFAULT '',
        status TEXT NOT NULL DEFAULT 'active',
        created_at TEXT NOT NULL
      )
    ''');

    await db.execute('''
CREATE TABLE IF NOT EXISTS loan_adjustments (
        id INTEGER PRIMARY KEY AUTOINCREMENT,
        loan_id INTEGER NOT NULL,
        action_type TEXT NOT NULL,
        amount REAL NOT NULL,
        wallet_id INTEGER NOT NULL DEFAULT 0,
        action_date TEXT NOT NULL,
        notes TEXT NOT NULL DEFAULT '',
        created_at TEXT NOT NULL,
        FOREIGN KEY (loan_id) REFERENCES loans(id) ON DELETE CASCADE
      )
    ''');

    await db.execute('''
CREATE TABLE IF NOT EXISTS loan_repayments (
        id INTEGER PRIMARY KEY AUTOINCREMENT,
        loan_id INTEGER NOT NULL,
        amount REAL NOT NULL,
        wallet_id INTEGER NOT NULL,
        repayment_date TEXT NOT NULL,
        payment_method TEXT NOT NULL DEFAULT 'cash',
        notes TEXT NOT NULL DEFAULT '',
        created_at TEXT NOT NULL,
        wallet_currency TEXT NOT NULL DEFAULT 'PKR',
        wallet_amount REAL NOT NULL DEFAULT 0,
        exchange_rate REAL NOT NULL DEFAULT 1,
        is_manual_rate INTEGER NOT NULL DEFAULT 0,
        rate_source TEXT NOT NULL DEFAULT 'Unknown',
        base_currency_at_time TEXT NOT NULL DEFAULT 'PKR',
        base_exchange_rate REAL,
        base_converted_amount REAL,
        base_rate_source TEXT NOT NULL DEFAULT 'Unknown',
        FOREIGN KEY (loan_id) REFERENCES loans(id)
          ON DELETE CASCADE
      )
    ''');

    await db.execute('''
CREATE TABLE IF NOT EXISTS loan_parties (
        id INTEGER PRIMARY KEY AUTOINCREMENT,
        name TEXT NOT NULL,
        phone TEXT,
        currency TEXT NOT NULL DEFAULT 'PKR',
        notes TEXT NOT NULL DEFAULT '',
        email TEXT NOT NULL DEFAULT '',
        party_type TEXT NOT NULL DEFAULT 'Individual',
        country TEXT NOT NULL DEFAULT '',
        city TEXT NOT NULL DEFAULT '',
        postal_code TEXT NOT NULL DEFAULT '',
        opening_balance REAL NOT NULL DEFAULT 0,
        cnic TEXT NOT NULL DEFAULT '',
        business_name TEXT NOT NULL DEFAULT '',
        tax_number TEXT NOT NULL DEFAULT '',
        profile_image_path TEXT NOT NULL DEFAULT '',
        is_archived INTEGER NOT NULL DEFAULT 0,
        created_at TEXT NOT NULL
      )
    ''');

    await db.execute('''
CREATE TABLE IF NOT EXISTS committees (
      id INTEGER PRIMARY KEY AUTOINCREMENT, name TEXT NOT NULL,
      frequency TEXT NOT NULL, installment_amount REAL NOT NULL,
      member_count INTEGER NOT NULL, currency TEXT NOT NULL DEFAULT 'PKR', start_date TEXT NOT NULL,
      first_due_date TEXT NOT NULL, status TEXT NOT NULL DEFAULT 'Upcoming',
      created_at TEXT NOT NULL)
    ''');

    await db.execute('''
CREATE TABLE IF NOT EXISTS committee_members (
      id INTEGER PRIMARY KEY AUTOINCREMENT, committee_id INTEGER NOT NULL,
      name TEXT NOT NULL, phone TEXT, turn_no INTEGER NOT NULL,
      created_at TEXT NOT NULL)
    ''');

    await db.execute('''
CREATE TABLE IF NOT EXISTS committee_entries (
      id INTEGER PRIMARY KEY AUTOINCREMENT, committee_id INTEGER NOT NULL,
      member_id INTEGER NOT NULL, entry_type TEXT NOT NULL,
      amount REAL NOT NULL, wallet_amount REAL NOT NULL DEFAULT 0,
      committee_currency TEXT NOT NULL DEFAULT 'PKR', wallet_currency TEXT NOT NULL DEFAULT '',
      payment_method TEXT NOT NULL DEFAULT 'None', wallet_id INTEGER NOT NULL DEFAULT -1,
      transaction_id INTEGER, entry_date TEXT NOT NULL,
      note TEXT NOT NULL DEFAULT '', created_at TEXT NOT NULL)
    ''');

    await db.execute('''
CREATE TABLE IF NOT EXISTS partners (
        id INTEGER PRIMARY KEY AUTOINCREMENT,
        name TEXT NOT NULL,
        type TEXT NOT NULL CHECK(type IN ('Business', 'Personal')),
        phone TEXT,
        notes TEXT NOT NULL DEFAULT '',
        profit_share REAL NOT NULL DEFAULT 50,
        opening_balance REAL NOT NULL DEFAULT 0,
        is_active INTEGER NOT NULL DEFAULT 1,
        created_at TEXT NOT NULL
      )
    ''');

    await db.execute('''
CREATE TABLE IF NOT EXISTS partners_wallet_links (
        id INTEGER PRIMARY KEY AUTOINCREMENT,
        partner_id INTEGER NOT NULL,
        wallet_id INTEGER NOT NULL,
        created_at TEXT NOT NULL,
        UNIQUE(partner_id, wallet_id),
        FOREIGN KEY(partner_id) REFERENCES partners(id) ON DELETE CASCADE,
        FOREIGN KEY(wallet_id) REFERENCES wallets(id) ON DELETE CASCADE
      )
    ''');

    await db.execute('''
CREATE TABLE IF NOT EXISTS partners_transactions (
        id INTEGER PRIMARY KEY AUTOINCREMENT,
        partner_id INTEGER NOT NULL,
        wallet_id INTEGER,
        type TEXT NOT NULL,
        amount REAL NOT NULL,
        balance_delta REAL NOT NULL DEFAULT 0,
        category TEXT NOT NULL DEFAULT '',
        note TEXT NOT NULL DEFAULT '',
        date TEXT NOT NULL,
        created_at TEXT NOT NULL,
        FOREIGN KEY(partner_id) REFERENCES partners(id),
        FOREIGN KEY(wallet_id) REFERENCES wallets(id)
      )
    ''');

    await db.execute('''
CREATE TABLE IF NOT EXISTS installment_contracts (
        id INTEGER PRIMARY KEY AUTOINCREMENT, direction TEXT NOT NULL,
        item_name TEXT NOT NULL, party_name TEXT NOT NULL, phone TEXT,
        total_amount REAL NOT NULL, paid_amount REAL NOT NULL DEFAULT 0,
        wallet_id INTEGER NOT NULL, installment_amount REAL NOT NULL,
        frequency TEXT NOT NULL DEFAULT 'Monthly', start_date TEXT NOT NULL,
        notes TEXT NOT NULL DEFAULT '', status TEXT NOT NULL DEFAULT 'active',
        created_at TEXT NOT NULL
      )
    ''');

    await db.execute('''
CREATE TABLE IF NOT EXISTS installment_payments (
        id INTEGER PRIMARY KEY AUTOINCREMENT, contract_id INTEGER NOT NULL,
        amount REAL NOT NULL, payment_date TEXT NOT NULL,
        note TEXT NOT NULL DEFAULT '', created_at TEXT NOT NULL
      )
    ''');

    await db.execute('''
CREATE TABLE IF NOT EXISTS staff (
      id INTEGER PRIMARY KEY AUTOINCREMENT, name TEXT NOT NULL,
      phone TEXT NOT NULL DEFAULT '', role TEXT NOT NULL DEFAULT '',
      salary REAL NOT NULL DEFAULT 0, joined_at TEXT NOT NULL,
      notes TEXT NOT NULL DEFAULT '')
    ''');

    await db.execute('''
CREATE TABLE IF NOT EXISTS staff_salaries (
      id INTEGER PRIMARY KEY AUTOINCREMENT, staff_id INTEGER NOT NULL,
      amount REAL NOT NULL, wallet_id INTEGER NOT NULL, paid_at TEXT NOT NULL,
      note TEXT NOT NULL DEFAULT '', transaction_id INTEGER)
    ''');

    await db.execute('''
CREATE TABLE IF NOT EXISTS staff_attendance (
      id INTEGER PRIMARY KEY AUTOINCREMENT, staff_id INTEGER NOT NULL,
      attendance_date TEXT NOT NULL, status TEXT NOT NULL,
      note TEXT NOT NULL DEFAULT '', UNIQUE(staff_id, attendance_date))
    ''');

    await db.execute('''
CREATE TABLE IF NOT EXISTS stock_items(
      id INTEGER PRIMARY KEY AUTOINCREMENT, name TEXT NOT NULL, sku TEXT NOT NULL DEFAULT '',
      category TEXT NOT NULL DEFAULT 'General', unit TEXT NOT NULL DEFAULT 'pcs',
      quantity REAL NOT NULL DEFAULT 0, low_stock_at REAL NOT NULL DEFAULT 0,
      purchase_price REAL NOT NULL DEFAULT 0, sale_price REAL NOT NULL DEFAULT 0,
      notes TEXT NOT NULL DEFAULT '', created_at TEXT NOT NULL)
    ''');

    await db.execute('''
CREATE TABLE IF NOT EXISTS stock_movements(
      id INTEGER PRIMARY KEY AUTOINCREMENT, item_id INTEGER NOT NULL, type TEXT NOT NULL,
      quantity REAL NOT NULL, unit_price REAL NOT NULL DEFAULT 0, movement_date TEXT NOT NULL,
      note TEXT NOT NULL DEFAULT '', FOREIGN KEY(item_id) REFERENCES stock_items(id))
    ''');

    await db.execute('''
CREATE INDEX IF NOT EXISTS idx_attachments_owner
      ON finance_attachments (owner_type, owner_id)
    ''');

    await db.execute('''
CREATE INDEX IF NOT EXISTS idx_goal_contributions_goal
      ON goal_contributions(goal_id)
    ''');

    await db.execute('''
CREATE INDEX IF NOT EXISTS idx_budgets_active
      ON budgets(is_active)
    ''');

    await db.execute('''
CREATE INDEX IF NOT EXISTS idx_budgets_dates
      ON budgets(start_date, end_date)
    ''');

    await db.execute('''
CREATE INDEX IF NOT EXISTS idx_assets_account
      ON assets(wallet_id)
    ''');

    await db.execute('''
CREATE INDEX IF NOT EXISTS idx_assets_sold
      ON assets(is_sold)
    ''');

    await db.execute('''
CREATE INDEX IF NOT EXISTS idx_assets_linked_loan ON assets(linked_loan_id, sale_linked_loan_id)
    ''');

    await db.execute('''
CREATE INDEX IF NOT EXISTS idx_loans_source ON loans(source_type, source_id)
    ''');

    await db.execute('''
CREATE INDEX IF NOT EXISTS idx_loan_adjustments_loan ON loan_adjustments(loan_id)
    ''');

    await db.execute('''
CREATE INDEX IF NOT EXISTS idx_loan_adjustments_loan_date
      ON loan_adjustments(loan_id, action_date DESC, id DESC)
    ''');

    await db.execute('''
CREATE INDEX IF NOT EXISTS idx_loans_status
      ON loans(status)
    ''');

    await db.execute('''
CREATE INDEX IF NOT EXISTS idx_repayments_loan
      ON loan_repayments(loan_id)
    ''');

    await db.execute('''
CREATE INDEX IF NOT EXISTS idx_repayments_loan_date
      ON loan_repayments(loan_id, repayment_date DESC, id DESC)
    ''');

    await db.execute('''
CREATE INDEX IF NOT EXISTS idx_committee_members_committee ON committee_members(committee_id, turn_no)
    ''');

    await db.execute('''
CREATE INDEX IF NOT EXISTS idx_committee_entries_committee ON committee_entries(committee_id, entry_date DESC)
    ''');

    await db.execute('''
CREATE INDEX IF NOT EXISTS idx_partners_tx_partner_date ON partners_transactions(partner_id, date DESC)
    ''');

    await db.execute('''
CREATE INDEX IF NOT EXISTS idx_stock_movements_item ON stock_movements(item_id, movement_date DESC)
    ''');


  }

  // ----------------------------------------------------------
  // Wallet database ke functions
  // ----------------------------------------------------------

  Future<List<Map<String, dynamic>>> getWallets() {
    return WalletService.getWallets();
  }

  // ----------------------------------------------------------
  // Categories ke functions
  // ----------------------------------------------------------

  /// Compatibility facade: category persistence belongs to CategoryService.
  Future<List<Map<String, dynamic>>> getCategories(String type) {
    return CategoryService.getCategoryMaps(type);
  }

  Future<void> saveCategories(
    String type,
    List<Map<String, dynamic>> categories,
  ) {
    return CategoryService.saveCategoryMaps(type, categories);
  }

  Future<Map<String, dynamic>?> getWallet(int id) {
    return WalletService.getWallet(id);
  }

  Future<int> addWallet({
    required String name,
    required String type,
    String? customType,
    required String currency,
    required double openingBalance,
    String? accountHolder,
    String? accountNoIban,
    String? swiftBicCode,
    String? localBankCode,
    required int iconCode,
    required bool excludeTotal,
  }) {
    return WalletService.addWallet(
      name: name,
      type: type,
      customType: customType,
      currency: currency,
      openingBalance: openingBalance,
      accountHolder: accountHolder,
      accountNoIban: accountNoIban,
      swiftBicCode: swiftBicCode,
      localBankCode: localBankCode,
      iconCode: iconCode,
      excludeTotal: excludeTotal,
    );
  }

  // Currency operations CurrencyService own karta hai. Ye forwarding methods
  // purane callers ke liye compatibility facade ke taur par mojood hain.
  Future<double?> getExchangeRate(String currency) =>
      CurrencyService.getExchangeRate(currency);

  Future<String> getBaseCurrency() => CurrencyService.getBaseCurrency();

  Future<void> setBaseCurrency(String currency) =>
      CurrencyService.setBaseCurrency(currency);

  Future<double> getTotalBalanceInBaseCurrency() =>
      CurrencyService.getTotalBalanceInBaseCurrency();

  Future<bool> refreshMissingExchangeRatesOnline({
    required List<String> currencies,
  }) =>
      CurrencyService.refreshMissingExchangeRatesOnline(
        currencies: currencies,
      );

  Future<List<Map<String, dynamic>>> getExchangeRates() =>
      CurrencyService.getExchangeRates();

  Future<void> saveExchangeRate(
    String currency,
    double rate, {
    String source = 'manual',
  }) =>
      CurrencyService.saveExchangeRate(currency, rate, source: source);

  // ----------------------------------------------------------
  // Wallet update karna
  // ----------------------------------------------------------

  Future<void> updateWallet({
    required int id,
    required String name,
    required String type,
    String? customType,
    required String currency,
    required double requestedCurrentBalance,
    String? accountHolder,
    String? accountNoIban,
    String? swiftBicCode,
    String? localBankCode,
    required int iconCode,
    required bool excludeTotal,
  }) {
    return WalletService.updateWallet(
      id: id,
      name: name,
      type: type,
      customType: customType,
      currency: currency,
      requestedCurrentBalance: requestedCurrentBalance,
      accountHolder: accountHolder,
      accountNoIban: accountNoIban,
      swiftBicCode: swiftBicCode,
      localBankCode: localBankCode,
      iconCode: iconCode,
      excludeTotal: excludeTotal,
    );
  }

  Future<void> deleteWallet(int id) => WalletService.deleteWallet(id);

  // ----------------------------------------------------------
  // Tamam wallets ka majmoi balance
  // ----------------------------------------------------------

}
