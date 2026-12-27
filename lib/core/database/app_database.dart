import 'package:path/path.dart' as p;
import 'package:sqflite/sqflite.dart';

import '../../features/book/data/curriculum_seeder.dart';
import '../../features/vocab/data/dictionary_seeder.dart';
import '../constants/app_constants.dart';
import 'database_schema.dart';

/// Injectable SQLite database manager with FTS5 support and versioned migrations.
class AppDatabase {
  AppDatabase({
    DatabaseFactory? databaseFactory,
    this._pathOverride,
    CurriculumPackLoader? curriculumPackLoader,
    StarterDictionaryLoader? starterDictionaryLoader,
  }) : _databaseFactory = databaseFactory ?? sqfliteDatabaseFactoryDefault,
       _curriculumPackLoader =
           curriculumPackLoader ?? CurriculumSeeder.loadBundledAssetPacks,
       _starterDictionaryLoader =
           starterDictionaryLoader ??
           DictionarySeeder.loadBundledStarterDictionary;

  final DatabaseFactory _databaseFactory;
  final String? _pathOverride;
  final CurriculumPackLoader _curriculumPackLoader;
  final StarterDictionaryLoader _starterDictionaryLoader;

  Database? _database;
  bool _seededBundledData = false;

  /// Lazily opens, migrates, and idempotently seeds the SQLite [Database].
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

    if (!_seededBundledData) {
      await _seedBundledDataSafely(opened);
      _seededBundledData = true;
    }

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
    });
  }

  /// Applies incremental schema migrations between [oldVersion] and [newVersion].
  Future<void> _onUpgrade(Database db, int oldVersion, int newVersion) async {
    await db.transaction((txn) async {
      for (var version = oldVersion + 1; version <= newVersion; version++) {
        switch (version) {
          case 2:
            for (final statement in DatabaseSchema.migrateV1ToV2Statements) {
              await txn.execute(statement);
            }
          case 3:
            for (final statement in DatabaseSchema.migrateV2ToV3Statements) {
              await txn.execute(statement);
            }
          default:
            break;
        }
      }
    });
  }

  Future<void> _seedBundledDataSafely(Database db) async {
    try {
      final packs = await _curriculumPackLoader();
      if (packs.isNotEmpty) {
        await CurriculumSeeder.seedRawJsonPacks(db, packs);
      }
    } catch (_) {
      // Allow opening DB even in headless environments where assets are not bound.
    }

    try {
      final starterJson = await _starterDictionaryLoader();
      if (starterJson.trim().isNotEmpty) {
        await DictionarySeeder.seedStarterData(db, starterJson: starterJson);
      }
    } catch (_) {
      // Allow opening DB safely when assets are unavailable in unit tests.
    }
  }

  /// Closes the underlying database connection, if open.
  Future<void> close() async {
    final current = _database;
    _database = null;
    _seededBundledData = false;
    if (current != null && current.isOpen) {
      await current.close();
    }
  }
}

/// Default `sqflite` factory exposed separately for clean dependency injection.
DatabaseFactory get sqfliteDatabaseFactoryDefault => databaseFactory;
