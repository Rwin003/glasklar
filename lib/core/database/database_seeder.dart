import 'dart:convert';

import 'package:sqflite/sqflite.dart';

import 'database_schema.dart';

/// Metadata for a seeded curriculum Lektion.
class _SeedLektion {
  const _SeedLektion({
    required this.number,
    required this.title,
    required this.grammarTopics,
    required this.roleplayScenario,
  });

  final int number;
  final String title;
  final List<String> grammarTopics;
  final String roleplayScenario;
}

/// Idempotent initial curriculum seeder for **Menschen A2.1** (Lektions 1–12).
abstract final class DatabaseSeeder {
  static const List<_SeedLektion> _menschenA21Lektions = <_SeedLektion>[
    _SeedLektion(
      number: 1,
      title: 'Was für ein Mensch ist er?',
      grammarTopics: <String>[
        'Possessivartikel im Dativ',
        'Nebensätze mit weil',
        'Adjektive zur Personenbeschreibung',
      ],
      roleplayScenario: 'Du beschreibst einem neuen Freund deine beste Freundin oder deinen Kollegen und erklärst, warum du sie oder ihn sympathisch findest.',
    ),
    _SeedLektion(
      number: 2,
      title: 'Meine Wohnung',
      grammarTopics: <String>[
        'Wechselpräpositionen (Dativ vs. Akkusativ)',
        'Positionsverben: stehen/stellen, liegen/legen, sitzen/setzen',
      ],
      roleplayScenario: 'Du bist gerade in eine neue Wohnung umgezogen und besprichst mit deinem Mitbewohner, wohin die Möbel gestellt werden sollen.',
    ),
    _SeedLektion(
      number: 3,
      title: 'Freizeit & Unterhaltung',
      grammarTopics: <String>[
        'Reflexive Verben (sich freuen, sich interessieren)',
        'Zeitangaben und Häufigkeit',
      ],
      roleplayScenario: 'Du planst mit einer Bekannten das Wochenende und schlägst verschiedene Freizeitaktivitäten vor.',
    ),
    _SeedLektion(
      number: 4,
      title: 'Essen & Einkaufen',
      grammarTopics: <String>[
        'Adjektivdeklination nach unbestimmtem Artikel',
        'Mengenangaben und Vergleiche',
      ],
      roleplayScenario: 'Du kaufst auf dem Wochenmarkt Zutaten für ein Abendessen ein und fragst nach frischen Produkten und Preisen.',
    ),
    _SeedLektion(
      number: 5,
      title: 'Unterwegs & Reisen',
      grammarTopics: <String>[
        'Nebensätze mit wenn',
        'Modalverben im Präteritum (konnte, musste, wollte)',
      ],
      roleplayScenario: 'Du stehst am Bahnhof und buchst eine Reise. Frage nach Abfahrtszeiten, Umsteigen und günstigen Tickets.',
    ),
    _SeedLektion(
      number: 6,
      title: 'Medien & Kommunikation',
      grammarTopics: <String>[
        'Indirekte Fragen mit ob und W-Wörtern',
        'Höfliche Rückfragen im Alltag',
      ],
      roleplayScenario: 'Du rufst in einem Elektronikgeschäft an und fragst höflich nach, ob ein bestelltes Gerät schon angekommen ist.',
    ),
    _SeedLektion(
      number: 7,
      title: 'Im Restaurant & Feste',
      grammarTopics: <String>[
        'Verben mit Dativ (helfen, danken, schmecken, gefallen)',
        'Komparativ und Superlativ',
      ],
      roleplayScenario: 'Du bestellst in einem deutschen Restaurant ein Menü, vergleichst zwei Gerichte und gibst dem Kellner Feedback.',
    ),
    _SeedLektion(
      number: 8,
      title: 'Beruf & Arbeitsalltag',
      grammarTopics: <String>[
        'Konjunktiv II für höfliche Bitten (könnten, würden)',
        'Wünsche und Ratschläge mit sollte',
      ],
      roleplayScenario: 'Du bittest deine Teamleiterin höflich um einen anderen Urlaubstermin oder um Hilfe bei einer Aufgabe.',
    ),
    _SeedLektion(
      number: 9,
      title: 'Gesundheit & Fitness',
      grammarTopics: <String>[
        'Nebensätze mit dass',
        'Imperativ (du / ihr / Sie) für Tipps und Anweisungen',
      ],
      roleplayScenario: 'Du bist beim Arzt, beschreibst deine Symptome und bittest um konkrete Tipps für eine schnelle Besserung.',
    ),
    _SeedLektion(
      number: 10,
      title: 'Schule, Ausbildung & Lernen',
      grammarTopics: <String>[
        'Präteritum von haben, sein und Modalverben',
        'Über die Vergangenheit berichten',
      ],
      roleplayScenario: 'Du erzählst im Sprachkurs von deiner Schulzeit und deinen Erfahrungen beim Deutschlernen.',
    ),
    _SeedLektion(
      number: 11,
      title: 'Freundschaft & Beziehungen',
      grammarTopics: <String>[
        'Verben mit festen Präpositionen (warten auf, denken an)',
        'Fragewörter mit wo(r)+Präposition',
      ],
      roleplayScenario: 'Du sprichst mit einem Freund über einen wichtigen Termin und fragst, worauf er sich am meisten freut.',
    ),
    _SeedLektion(
      number: 12,
      title: 'Stadtleben & Natur',
      grammarTopics: <String>[
        'Relativsätze im Nominativ und Akkusativ',
        'Gründe und Beschreibungen verbinden',
      ],
      roleplayScenario: 'Du führst einen Gast durch deine Stadt und zeigst ihm Orte, die du besonders gern besuchst.',
    ),
  ];

  /// Seeds **Menschen A2.1** and its 12 Lektions if the `books` table is empty.
  static Future<void> seedInitialCurriculum(DatabaseExecutor db) async {
    final existingCount =
        Sqflite.firstIntValue(
          await db.rawQuery(
            'SELECT COUNT(*) FROM ${DatabaseSchema.booksTable}',
          ),
        ) ??
        0;
    if (existingCount > 0) {
      return;
    }

    final bookId = await db.insert(DatabaseSchema.booksTable, <String, Object?>{
      'title': 'Menschen A2.1',
      'level': 'A2.1',
      'is_active': 1,
    });

    final batch = db.batch();
    for (final lektion in _menschenA21Lektions) {
      batch.insert(DatabaseSchema.lektionsTable, <String, Object?>{
        'book_id': bookId,
        'number': lektion.number,
        'title': lektion.title,
        'grammar_topics_json': jsonEncode(lektion.grammarTopics),
        'roleplay_scenario': lektion.roleplayScenario,
        'is_completed': 0,
      });
    }
    await batch.commit(noResult: true);
  }
}
