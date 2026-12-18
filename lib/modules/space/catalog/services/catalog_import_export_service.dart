import 'dart:convert';
import 'package:sqflite/sqflite.dart';
import 'package:my_finance/modules/space/services/my_space_service.dart';

/// Complete data transfer for Catalog-owned records and their relationships.
class CatalogImportExportService {
  CatalogImportExportService({Future<Database> Function()? databaseProvider})
      : _databaseProvider =
            databaseProvider ?? (() async => MySpaceService.instance.database);

  final Future<Database> Function() _databaseProvider;
  Future<Database> get _db => _databaseProvider();

  static const format = 'my_finance_catalog';
  static const version = 1;

  // Parent tables precede dependent tables during import.
  static const _tables = <String>[
    'id_sequences',
    'catalog_seed_state',
    'artists',
    'catalog_contributors',
    'catalog_territories',
    'companies',
    'labels',
    'distributors',
    'publishers',
    'catalog_platforms',
    'releases',
    'release_tracks',
    'compositions',
    'contributor_roles',
    'catalog_platform_territories',
    'release_platforms',
    'release_platform_distribution',
    'release_platform_distribution_territories',
    'composition_publishers',
    'composition_credits',
    'distribution_connections',
    'release_distribution_routes',
    'distribution_connection_platforms',
    'distribution_delivery_attempts',
    'royalty_records',
  ];

  Future<String> exportJson() async {
    final db = await _db;
    final data = <String, List<Map<String, Object?>>>{};
    for (final table in _tables) {
      data[table] = await db.query(table);
    }
    return const JsonEncoder.withIndent('  ').convert({
      'format': format,
      'version': version,
      'exported_at': DateTime.now().toUtc().toIso8601String(),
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
    final unknownTables = sourceTables.keys.toSet().difference(_tables.toSet());
    if (unknownTables.isNotEmpty) {
      throw FormatException('The file contains unsupported Catalog tables: ${unknownTables.join(', ')}');
    }

    final db = await _db;
    var inserted = 0;
    await db.transaction((txn) async {
      for (final table in _tables) {
        final rawRows = sourceTables[table];
        if (rawRows == null) continue;
        if (rawRows is! List) {
          throw FormatException('Invalid data for Catalog table: $table');
        }
        final columns = await txn.rawQuery('PRAGMA table_info("$table")');
        final allowedColumns = columns
            .map((column) => column['name'].toString())
            .toSet();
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
            table,
            row,
            conflictAlgorithm: ConflictAlgorithm.ignore,
          );
          if (result != 0) inserted++;
        }
      }
    });
    return inserted;
  }
}
