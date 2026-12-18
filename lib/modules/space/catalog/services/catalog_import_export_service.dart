import 'dart:convert';
import 'package:sqflite/sqflite.dart';
import 'package:my_finance/modules/space/services/my_space_service.dart';

/// Data transfer for selected Catalog categories and their linked records.
class CatalogImportExportService {
  CatalogImportExportService({Future<Database> Function()? databaseProvider})
      : _databaseProvider =
            databaseProvider ?? (() async => MySpaceService.instance.database);

  final Future<Database> Function() _databaseProvider;
  Future<Database> get _db => _databaseProvider();

  static const format = 'my_finance_catalog';
  static const version = 1;

  static const categories = <String, List<String>>{
    'Artists': ['artists'],
    'Labels': ['labels'],
    'Companies': ['companies'],
    'Publishers': ['publishers', 'composition_publishers'],
    'Distributors': ['distributors'],
    'Releases': [
      'releases', 'release_platforms', 'release_platform_distribution',
      'release_platform_distribution_territories',
      'release_distribution_routes', 'distribution_delivery_attempts',
    ],
    'Tracks': ['release_tracks'],
    'Compositions': ['compositions', 'composition_credits'],
    'Contributors': ['catalog_contributors', 'contributor_roles'],
    'Territories': ['catalog_territories'],
    'Royalties': [
      'royalty_records', 'royalty_received', 'royalty_payable', 'royalty_payments',
    ],
    'Rights Holders': ['rights_holders'],
    'Ownerships': ['ownership_records'],
    'Licenses': ['licenses'],
    'Claims': ['rights_claims', 'claim_evidence', 'claim_events'],
    'Stores / Platforms': [
      'catalog_platforms', 'catalog_platform_territories',
    ],
    'Distribution Setup': [
      'distribution_connections', 'distribution_connection_platforms',
    ],
  };

  // Parent categories are included when a selected category needs their rows
  // to preserve foreign-key relationships in the exported backup.
  static const _dependencies = <String, List<String>>{
    'Labels': ['Companies'],
    'Releases': ['Artists', 'Labels', 'Companies', 'Distributors', 'Stores / Platforms', 'Territories', 'Distribution Setup'],
    'Tracks': ['Releases', 'Artists'],
    'Compositions': ['Artists', 'Publishers'],
    'Stores / Platforms': ['Territories'],
    'Ownerships': ['Rights Holders'],
    'Royalties': ['Rights Holders'],
    'Distribution Setup': ['Stores / Platforms'],
  };

  // Import order follows the Catalog schema's parent-to-child relationships.
  static const _tableOrder = <String>[
    'id_sequences', 'catalog_seed_state',
    'artists', 'catalog_contributors', 'catalog_territories',
    'companies', 'distributors', 'publishers', 'labels',
    'catalog_platforms', 'distribution_connections',
    'releases', 'release_tracks', 'compositions',
    'contributor_roles', 'catalog_platform_territories',
    'release_platforms', 'release_platform_distribution',
    'release_platform_distribution_territories',
    'composition_publishers', 'composition_credits',
    'distribution_connection_platforms',
    'release_distribution_routes', 'distribution_delivery_attempts',
    'royalty_records', 'royalty_received', 'rights_holders',
    'ownership_records', 'licenses', 'rights_claims',
    'claim_evidence', 'claim_events', 'royalty_payable', 'royalty_payments',
  ];

  Future<String> exportJson({required Set<String> selectedCategories}) async {
    if (selectedCategories.isEmpty) {
      throw ArgumentError('Select at least one Catalog category to export.');
    }
    final unknown = selectedCategories.difference(categories.keys.toSet());
    if (unknown.isNotEmpty) {
      throw ArgumentError('Unknown Catalog categories: ${unknown.join(', ')}');
    }

    final included = <String>{...selectedCategories};
    final pending = <String>[...selectedCategories];
    while (pending.isNotEmpty) {
      final category = pending.removeLast();
      for (final dependency in _dependencies[category] ?? const <String>[]) {
        if (included.add(dependency)) pending.add(dependency);
      }
    }

    final selectedTables = <String>{};
    for (final category in included) {
      selectedTables.addAll(categories[category]!);
    }
    // Internal sequence/seed metadata is always retained for valid IDs and
    // catalog initialization; it is not a user-facing export category.
    selectedTables.addAll(['id_sequences', 'catalog_seed_state']);

    final db = await _db;
    final data = <String, List<Map<String, Object?>>>{};
    for (final table in _tableOrder) {
      if (selectedTables.contains(table)) {
        data[table] = await db.query(table);
      }
    }
    return const JsonEncoder.withIndent('  ').convert({
      'format': format,
      'version': version,
      'exported_at': DateTime.now().toUtc().toIso8601String(),
      'selected_categories': selectedCategories.toList()..sort(),
      'dependency_categories_included': included.difference(selectedCategories.toSet()).toList()..sort(),
      'tables': data,
    });
  }

  Future<int> importJson(String source) async {
    final decoded = jsonDecode(source);
    if (decoded is! Map<String, dynamic> ||
        decoded['format'] != format ||
        decoded['version'] != version ||
        decoded['tables'] is! Map<String, dynamic>) {
      throw const FormatException('This is not a supported Catalog export file.');
    }

    final sourceTables = decoded['tables'] as Map<String, dynamic>;
    final unknownTables = sourceTables.keys.toSet().difference(_tableOrder.toSet());
    if (unknownTables.isNotEmpty) {
      throw FormatException('The file contains unsupported Catalog tables: ${unknownTables.join(', ')}');
    }

    final db = await _db;
    var inserted = 0;
    await db.transaction((txn) async {
      for (final table in _tableOrder) {
        final rawRows = sourceTables[table];
        if (rawRows == null) continue;
        if (rawRows is! List) {
          throw FormatException('Invalid data for Catalog table: $table');
        }
        final columns = await txn.rawQuery('PRAGMA table_info("$table")');
        final allowedColumns = columns.map((column) => column['name'].toString()).toSet();
        for (final rawRow in rawRows) {
          if (rawRow is! Map) {
            throw FormatException('Invalid record in Catalog table: $table');
          }
          final row = <String, Object?>{};
          for (final entry in rawRow.entries) {
            final key = entry.key.toString();
            if (!allowedColumns.contains(key)) {
              throw FormatException('Unknown field "$key" in Catalog table "$table".');
            }
            row[key] = entry.value;
          }
          if (row.isEmpty) continue;
          final result = await txn.insert(
            table, row, conflictAlgorithm: ConflictAlgorithm.ignore,
          );
          if (result > 0) inserted++;
        }
      }
    });
    return inserted;
  }
}
