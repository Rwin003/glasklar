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
  Future<Database>? _openingFuture;
  bool _seededBundledData = false;

  /// Lazily opens, migrates, and idempotently seeds the SQLite [Database].
  ///
  /// Guards concurrent callers behind a single in-flight [_openingFuture] so
  /// startup providers never race `openDatabase` or initial asset seeding.
  Future<Database> get database {
    final existing = _database;
    if (existing != null && existing.isOpen) {
      return Future<Database>.value(existing);
    }

    final inFlight = _openingFuture;
    if (inFlight != null) {
      return inFlight;
    }

    final opening = _openAndSeed();
    _openingFuture = opening;
    return opening;
  }

  Future<Database> _openAndSeed() async {
    try {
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
    } finally {
      _openingFuture = null;
    }
  }

  Future<String> _resolveDatabasePath() async {
    final databasesPath = await _databaseFactory.getDatabasesPath();
    return p.join(databasesPath, AppConstants.databaseName);
  }

  Future<void> _onConfigure(Database db) async {
    await db.execute('PRAGMA foreign_keys = ON');
  }

  Future<void> _onCreate(Database db, int version) async {
    // sqflite already runs onCreate inside an exclusive transaction.
    for (final statement in DatabaseSchema.createStatements) {
      await db.execute(statement);
    }
  }

  /// Applies incremental schema migrations between [oldVersion] and [newVersion].
  ///
  /// sqflite already executes `onUpgrade` inside an exclusive transaction, so
  /// statements run directly on [db] without nested transaction wrappers.
  Future<void> _onUpgrade(Database db, int oldVersion, int newVersion) async {
    for (var version = oldVersion + 1; version <= newVersion; version++) {
      switch (version) {
        case 2:
          await DatabaseSchema.ensureBooksTableSchema(db);
        case 3:
          for (final statement in DatabaseSchema.migrateV2ToV3Statements) {
            await db.execute(statement);
          }
        case 4:
          // Self-healing pass for any upgraded device missing books columns/index.
          await DatabaseSchema.ensureBooksTableSchema(db);
        default:
          break;
      }
    }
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
    _openingFuture = null;
    _seededBundledData = false;
    if (current != null && current.isOpen) {
      await current.close();
    }
  }
}

/// Default `sqflite` factory exposed separately for clean dependency injection.
DatabaseFactory get sqfliteDatabaseFactoryDefault => databaseFactory;
