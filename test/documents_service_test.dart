import 'package:flutter_test/flutter_test.dart';
import 'package:my_finance/modules/space/documents/services/documents_service.dart';
import 'package:sqflite/sqflite.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

void main() {
  late Database database;
  late DocumentsService service;

  setUpAll(sqfliteFfiInit);

  setUp(() async {
    database = await databaseFactoryFfi.openDatabase(inMemoryDatabasePath);
    await database.execute('''
      CREATE TABLE documents (
        id INTEGER PRIMARY KEY,
        title TEXT NOT NULL,
        category TEXT NOT NULL DEFAULT 'Other',
        document_number TEXT NOT NULL DEFAULT '',
        issue_date TEXT,
        expiry_date TEXT,
        reminder_days INTEGER NOT NULL DEFAULT 30,
        notes TEXT NOT NULL DEFAULT '',
        is_favorite INTEGER NOT NULL DEFAULT 0,
        created_at TEXT NOT NULL,
        updated_at TEXT NOT NULL
      )
    ''');
    await database.execute('''
      CREATE TABLE document_details (
        document_id INTEGER PRIMARY KEY,
        details_json TEXT NOT NULL
      )
    ''');
    service = DocumentsService.forTesting(databaseProvider: () async => database);
  });

  tearDown(() async => database.close());

  SpaceDocumentModel document({
    String title = 'Rights Agreement',
    String category = 'Legal',
    DateTime? expiryDate,
  }) {
    final now = DateTime(2026, 1, 1);
    return SpaceDocumentModel(
      title: title,
      category: category,
      documentNumber: 'AGR-001',
      issueDate: now,
      expiryDate: expiryDate,
      reminderDays: 30,
      notes: 'Test record',
      createdAt: now,
      updatedAt: now,
    );
  }

  test('creates and reads a document from the injected Workspace database', () async {
    final id = await service.addDocument(document());
    final records = await service.getDocuments();

    expect(records, hasLength(1));
    expect(records.single.id, id);
    expect(records.single.title, 'Rights Agreement');
    expect(records.single.documentNumber, 'AGR-001');
    expect(records.single.category, 'Legal');
  });

  test('updates a document and toggles its favorite state', () async {
    final id = await service.addDocument(document());
    var saved = (await service.getDocuments()).single;
    await service.updateDocument(saved.copyWith(id: id, isFavorite: true));

    saved = (await service.getDocuments()).single;
    expect(saved.isFavorite, isTrue);

    await service.toggleFavorite(saved);
    saved = (await service.getDocuments()).single;
    expect(saved.isFavorite, isFalse);
  });

  test('filters documents by category and favorites', () async {
    await service.addDocument(document(title: 'Legal Doc'));
    final favoriteId = await service.addDocument(document(title: 'Favorite Doc', category: 'Finance'));
    final favorite = (await service.getDocuments()).firstWhere((item) => item.id == favoriteId);
    await service.toggleFavorite(favorite);

    expect(await service.getDocuments(category: 'Legal'), hasLength(1));
    final favorites = await service.getDocuments(filter: 'Favorites');
    expect(favorites, hasLength(1));
    expect(favorites.single.title, 'Favorite Doc');
  });

  test('filters expiring and expired Book documents in the database query', () async {
    final today = DateTime.now();
    final startOfToday = DateTime(today.year, today.month, today.day);

    await service.addDocument(document(
      title: 'Book expiring soon',
      category: 'Book',
      expiryDate: startOfToday.add(const Duration(days: 10)),
    ));
    await service.addDocument(document(
      title: 'Expired document',
      expiryDate: startOfToday.subtract(const Duration(days: 1)),
    ));
    await service.addDocument(document(
      title: 'Far future document',
      expiryDate: startOfToday.add(const Duration(days: 45)),
    ));
    await service.addDocument(document(title: 'No expiry document'));

    final expiring = await service.getDocuments(filter: 'Expiring Soon');
    expect(expiring.map((item) => item.title).toSet(), {'Book expiring soon'});

    final expired = await service.getDocuments(filter: 'Expired');
    expect(expired.map((item) => item.title).toSet(), {'Expired document'});

    final books = await service.getDocuments(category: 'Book');
    expect(books.map((item) => item.title).toSet(), {'Book expiring soon'});
  });

  test('rejects updates without an ID and reports missing records', () async {
    await expectLater(service.updateDocument(document()), throwsArgumentError);
    await expectLater(
      service.updateDocument(document().copyWith(id: 999)),
      throwsStateError,
    );
  });
}
