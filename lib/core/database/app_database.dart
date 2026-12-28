import 'dart:developer' as developer;

import 'package:path/path.dart' as p;
import 'package:sqflite/sqflite.dart';

import '../../features/book/data/curriculum_seeder.dart';
import '../../features/vocab/data/dictionary_seeder.dart';
import '../constants/app_constants.dart';
import 'database_schema.dart';

/// Injectable SQLite database manager with optional FTS5 support and versioned migrations.
///
/// On Android OEM builds whose system SQLite lacks the `fts5` module, core
/// tables and seeding complete normally while offline dictionary search falls
/// back automatically to the indexed `word_normalized` column.
class AppDatabase {
  AppDatabase({
    DatabaseFactory? databaseFactory,
    this._pathOverride,
    CurriculumPackLoader? curriculumPackLoader,
    StarterDictionaryLoader? starterDictionaryLoader,
    this.enableFts5 = true,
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

  /// Controls whether FTS5 virtual table setup is attempted (set `false` in tests
  /// to simulate Android devices whose SQLite lacks the `fts5` module).
  final bool enableFts5;

  Database? _database;
  Future<Database>? _openingFuture;
  bool _seededBundledData = false;
  bool _isFts5Available = false;

  /// Whether SQLite FTS5 (`dictionary_fts`) is available and healthy on this device.
  bool get isFts5Available => _isFts5Available;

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
      _isFts5Available = await _probeFts5Availability(opened);

      if (!_seededBundledData) {
        await _seedBundledDataSafely(opened);
        _seededBundledData = true;
      }

      return opened;
    } finally {
      _openingFuture = null;
    }
  }

  Future<bool> _probeFts5Availability(Database db) async {
    if (!enableFts5) {
      await DatabaseSchema.dropFts5Artifacts(db);
      return false;
    }
    try {
      final rows = await db.rawQuery(
        "SELECT name FROM sqlite_master WHERE type IN ('table', 'virtual table') AND name = ?",
        <Object?>[DatabaseSchema.dictionaryFtsTable],
      );
      if (rows.isEmpty) {
        return false;
      }
      await db.rawQuery(
        'SELECT rowid FROM ${DatabaseSchema.dictionaryFtsTable} LIMIT 1',
      );
      return true;
    } catch (e) {
      developer.log(
        'FTS5 probe failed; disabling FTS5 and using indexed fallback ($e).',
        name: 'Glasklar.Database',
      );
      await DatabaseSchema.dropFts5Artifacts(db);
      return false;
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
    // 1. Always create core tables & indexes first (completely independent of FTS5).
    for (final statement in DatabaseSchema.coreCreateStatements) {
      await db.execute(statement);
    }
    // 2. Try optional FTS5 setup without failing DB creation if unavailable.
    if (enableFts5) {
      _isFts5Available = await DatabaseSchema.trySetupFts5(db);
    } else {
      _isFts5Available = false;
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
          await DatabaseSchema.ensureDictionaryEntriesSchema(db);
          await DatabaseSchema.copyLegacyFtsToEntriesIfPresent(db);
          await DatabaseSchema.dropFts5Artifacts(db);
          if (enableFts5) {
            _isFts5Available = await DatabaseSchema.trySetupFts5(
              db,
              rebuild: true,
            );
          } else {
            _isFts5Available = false;
          }
        case 4:
          await DatabaseSchema.ensureBooksTableSchema(db);
        case 5:
          await DatabaseSchema.ensureBooksTableSchema(db);
          await DatabaseSchema.ensureDictionaryEntriesSchema(db);
          if (enableFts5) {
            _isFts5Available = await DatabaseSchema.trySetupFts5(
              db,
              rebuild: true,
            );
          } else {
            await DatabaseSchema.dropFts5Artifacts(db);
            _isFts5Available = false;
          }
        case 6:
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
    } catch (e) {
      developer.log(
        'Curriculum seeding skipped/failed ($e).',
        name: 'Glasklar.Database',
      );
    }

    try {
      final starterJson = await _starterDictionaryLoader();
      if (starterJson.trim().isNotEmpty) {
        await DictionarySeeder.seedStarterData(db, starterJson: starterJson);
      }
    } catch (e) {
      developer.log(
        'Starter dictionary seeding skipped/failed ($e).',
        name: 'Glasklar.Database',
      );
    }
  }

  /// Closes the underlying database connection, if open.
  Future<void> close() async {
    final current = _database;
    _database = null;
    _openingFuture = null;
    _seededBundledData = false;
    _isFts5Available = false;
    if (current != null && current.isOpen) {
      await current.close();
    }
  }
}

/// Default `sqflite` factory exposed separately for clean dependency injection.
DatabaseFactory get sqfliteDatabaseFactoryDefault => databaseFactory;
