import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:path/path.dart' as path;
import 'package:sqflite/sqflite.dart';

import '../../domain/models/book.dart';

typedef OfflineReading = ({Book book, String html, double progress});
typedef PendingProgress = ({String bookId, double progress, int revision});

class OfflineReadingStore {
  static final instance = OfflineReadingStore();
  static bool get supported =>
      !kIsWeb &&
      (defaultTargetPlatform == TargetPlatform.android ||
          defaultTargetPlatform == TargetPlatform.iOS);

  Future<Database>? _database;

  Future<Database> _open() => _database ??= _openDatabase();

  Future<Database> _openDatabase() async {
    try {
      return await openDatabase(
        path.join(await getDatabasesPath(), 'smartbook_offline.db'),
        version: 1,
        onCreate: (db, _) => db.execute('''
          CREATE TABLE offline_books (
            account TEXT NOT NULL,
            book_id TEXT NOT NULL,
            title TEXT NOT NULL,
            author TEXT NOT NULL,
            html TEXT NOT NULL,
            progress REAL NOT NULL,
            revision INTEGER NOT NULL DEFAULT 0,
            pending INTEGER NOT NULL DEFAULT 0,
            updated_at INTEGER NOT NULL,
            PRIMARY KEY (account, book_id)
          )
        '''),
      );
    } catch (_) {
      _database = null;
      rethrow;
    }
  }

  Future<String?> account() async {
    if (!supported) return null;
    final token = await const FlutterSecureStorage().read(key: 'access_token');
    final parts = token?.split('.');
    if (parts == null || parts.length != 3) return null;
    try {
      // The signed-in subject only namespaces the local cache.
      final claims = jsonDecode(
        utf8.decode(base64Url.decode(base64Url.normalize(parts[1]))),
      );
      final subject = claims is Map ? claims['sub'] : null;
      return subject is String && subject.isNotEmpty ? subject : null;
    } on FormatException {
      return null;
    }
  }

  Book _book(Map<String, Object?> row) => Book(
    id: row['book_id'] as String,
    title: row['title'] as String,
    author: row['author'] as String,
    price: 0,
    isFree: true,
  );

  Future<OfflineReading?> read(String account, String bookId) async {
    final rows = await (await _open()).query(
      'offline_books',
      where: "account = ? AND book_id = ? AND html <> ''",
      whereArgs: [account, bookId],
    );
    if (rows.isEmpty) return null;
    final row = rows.single;
    return (
      book: _book(row),
      html: row['html'] as String,
      progress: row['progress'] as double,
    );
  }

  Future<List<({Book book, double progress})>> list() async {
    final owner = await account();
    if (owner == null) return [];
    final rows = await (await _open()).query(
      'offline_books',
      columns: ['book_id', 'title', 'author', 'progress'],
      where: "account = ? AND html <> ''",
      whereArgs: [owner],
      orderBy: 'updated_at DESC',
    );
    return rows
        .map((row) => (book: _book(row), progress: row['progress'] as double))
        .toList();
  }

  Future<void> saveBook(
    String account,
    Book book,
    String html,
    double progress,
  ) async {
    final now = DateTime.now().millisecondsSinceEpoch;
    await (await _open()).transaction((db) async {
      final updated = await db.rawUpdate(
        'UPDATE offline_books SET title = ?, author = ?, html = ?, '
        'progress = CASE WHEN pending = 1 THEN progress ELSE ? END, '
        'updated_at = ? WHERE account = ? AND book_id = ?',
        [book.title, book.author, html, progress, now, account, book.id],
      );
      if (updated == 0) {
        await db.insert('offline_books', {
          'account': account,
          'book_id': book.id,
          'title': book.title,
          'author': book.author,
          'html': html,
          'progress': progress,
          'updated_at': now,
        });
      }
    });
  }

  Future<bool> isSaved(String bookId) async {
    final owner = await account();
    if (owner == null) return false;
    return (await (await _open()).query(
      'offline_books',
      columns: ['book_id'],
      where: "account = ? AND book_id = ? AND html <> ''",
      whereArgs: [owner, bookId],
    )).isNotEmpty;
  }

  Future<void> removeDownload(String bookId) async {
    final owner = await account();
    if (owner == null) throw StateError('No active account');
    // Keep the progress row so an unsynced position can still reach the server.
    await (await _open()).update(
      'offline_books',
      {'html': ''},
      where: 'account = ? AND book_id = ?',
      whereArgs: [owner, bookId],
    );
  }

  Future<bool> recordProgress(
    String account,
    String bookId,
    double progress,
  ) async {
    final changed = await (await _open()).rawUpdate(
      'UPDATE offline_books SET progress = ?, pending = 1, revision = revision + 1, '
      'updated_at = ? WHERE account = ? AND book_id = ?',
      [progress, DateTime.now().millisecondsSinceEpoch, account, bookId],
    );
    return changed > 0;
  }

  Future<List<PendingProgress>> pending(String account) async {
    final rows = await (await _open()).query(
      'offline_books',
      columns: ['book_id', 'progress', 'revision'],
      where: 'account = ? AND pending = 1',
      whereArgs: [account],
    );
    return rows
        .map(
          (row) => (
            bookId: row['book_id'] as String,
            progress: row['progress'] as double,
            revision: row['revision'] as int,
          ),
        )
        .toList();
  }

  Future<void> markSynced(String account, PendingProgress item) async {
    await (await _open()).update(
      'offline_books',
      {'pending': 0},
      where: 'account = ? AND book_id = ? AND revision = ?',
      whereArgs: [account, item.bookId, item.revision],
    );
  }
}
