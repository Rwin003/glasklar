import 'package:path/path.dart' as p;
import 'package:sqflite/sqflite.dart';

import '../constants/app_constants.dart';
import 'database_schema.dart';
import 'database_seeder.dart';

/// Injectable SQLite database manager with FTS5 support and versioned migrations.
class AppDatabase {
  AppDatabase({DatabaseFactory? databaseFactory, this._pathOverride})
    : _databaseFactory = databaseFactory ?? sqfliteDatabaseFactoryDefault;

  final DatabaseFactory _databaseFactory;
  final String? _pathOverride;

  Database? _database;

  /// Lazily opens and returns the initialized SQLite [Database] instance.
  Future<Database> get database async {
    final existing = _database;
    if (existing != null && existing.isOpen) {
      return existing;
    }

    final path = _pathOverride ?? await _resolveDatabasePath();
    final opened = await _databaseFactory.openDatabase(
      path,
      options: OpenDatabaseOptions(
        version: AppConstants.databaseVersion,
        onConfigure: _onConfigure,
        onCreate: _onCreate,
        onUpgrade: _onUpgrade,
      ),
    );
    _database = opened;
    return opened;
  }

  Future<String> _resolveDatabasePath() async {
    final databasesPath = await _databaseFactory.getDatabasesPath();
    return p.join(databasesPath, AppConstants.databaseName);
  }

  Future<void> _onConfigure(Database db) async {
    await db.execute('PRAGMA foreign_keys = ON');
  }

  Future<void> _onCreate(Database db, int version) async {
    await db.transaction((txn) async {
      for (final statement in DatabaseSchema.createStatements) {
        await txn.execute(statement);
      }
      await DatabaseSeeder.seedInitialCurriculum(txn);
    });
  }

  /// Applies incremental schema migrations between [oldVersion] and [newVersion].
  Future<void> _onUpgrade(Database db, int oldVersion, int newVersion) async {
    // Future schema migrations (v2, v3, ...) will be handled sequentially here.
    for (var version = oldVersion + 1; version <= newVersion; version++) {
      switch (version) {
        default:
          break;
      }
    }
  }

  /// Closes the underlying database connection, if open.
  Future<void> close() async {
    final current = _database;
    _database = null;
    if (current != null && current.isOpen) {
      await current.close();
    }
  }
}

/// Default `sqflite` factory exposed separately for clean dependency injection.
DatabaseFactory get sqfliteDatabaseFactoryDefault => databaseFactory;
