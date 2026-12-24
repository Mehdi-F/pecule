import 'dart:convert';
import 'dart:io';

import 'package:budget_app/bank/eb_client.dart';
import 'package:budget_app/importer.dart';
import 'package:budget_app/models.dart';
import 'package:budget_app/secrets.dart';
import 'package:budget_app/store.dart';
import 'package:budget_app/text_utils.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

/// Base SQLite neuve dans un fichier temporaire (sqflite en FFI, sans téléphone).
String newDbPath() => '${Directory.systemTemp.createTempSync('pecule_test').path}/pecule.db';

Future<Store> openStore([String? path]) async {
  final s = Store()..secrets = MemorySecretStore();
  await s.init(path: path ?? newDbPath(), factory: databaseFactoryFfi);
  return s;
}

DateTime d(String day) => DateTime.parse(day);

/// Opération reçue par la synchro bancaire (identifiant fourni par la banque).
ParsedTx bank(String ref, String day, int cents, String raw) => ParsedTx(d(day), cents, cleanLabel(raw), raw, 'eb|$ref');

/// Opération de la synchro sans référence de la banque (empreinte calculée, comme chez LCL).
ParsedTx noRef(String day, int cents, String raw, [int n = 0]) =>
    ParsedTx(d(day), cents, cleanLabel(raw), raw, 'eb|$day|$cents|${normalize(raw)}|$n');

/// Opération lue dans un relevé importé (empreinte date|montant|libellé|n°).
ParsedTx file(String day, int cents, String raw, [int n = 0]) =>
    ParsedTx(d(day), cents, cleanLabel(raw), raw, '$day|$cents|${normalize(raw)}|$n');

ParseResult synced(List<ParsedTx> txs, String coverFrom,
        {int? balance, String? balanceDay, bool signed = true}) =>
    ParseResult(txs, 'Banque',
        coverFrom: d(coverFrom),
        balanceCents: balance,
        balanceDate: balanceDay == null ? null : d(balanceDay),
        balanceSigned: signed);

List<Tx> withAmount(Store s, int cents) => s.txs.where((t) => t.amountCents == cents).toList();

void main() {
  setUpAll(sqfliteFfiInit);

  late Store s;
  setUp(() async => s = await openStore());
  tearDown(() async => s.close());

  group('synchro bancaire', () {
    test('une nouvelle synchro ne crée pas de doublon', () async {
      final list = [
        bank('A', '2026-10-01', -500, 'CB CAFE 01/10/26'),
        bank('B', '2026-10-02', -1200, 'CB SUSHI 8 02/10/26'),
      ];
      await s.applyBankSync(synced(list, '2026-09-25'), []);
      expect(s.txs.length, 2);
      final again = await s.applyBankSync(synced(list, '2026-09-25'), []);
      expect(again.added, 0);
      expect(again.duplicates, 2);
      expect(s.txs.length, 2);
    });

    test('identifiant et libellé changés par la banque : même opération, renommée', () async {
      await s.applyBankSync(synced([bank('OLD1', '2026-10-10', -1999, 'AMAZON PAYMENTS')], '2026-10-01'), []);
      await s.applyBankSync(
          synced([bank('NEW1', '2026-10-11', -1999, 'CB AMAZON PAYMENTS 10/10/26 CBLM MEHDI')], '2026-10-01'), []);
      expect(s.txs.length, 1);
      expect(s.txs.single.hash, 'eb|NEW1');
    });

    test('deux achats identiques le même jour sont gardés', () async {
      const raw = 'CB CAFE DU COIN 05/10/26';
      // Le second achat n'est comptabilisé qu'à la synchro suivante.
      await s.applyBankSync(synced([bank('C1', '2026-10-05', -250, raw)], '2026-10-01'), []);
      await s.applyBankSync(
          synced([bank('C1', '2026-10-05', -250, raw), bank('C2', '2026-10-05', -250, raw)], '2026-10-01'), []);
      expect(withAmount(s, -250).length, 2);
      await s.applyBankSync(
          synced([bank('C1', '2026-10-05', -250, raw), bank('C2', '2026-10-05', -250, raw)], '2026-10-01'), []);
      expect(withAmount(s, -250).length, 2);
    });

    test('ancien format + deux achats au nouveau format : deux opérations', () async {
      await s.applyBankSync(synced([bank('P1', '2026-10-05', -250, 'CAFE DU COIN')], '2026-10-01'), []);
      const raw = 'CB CAFE DU COIN 05/10/26';
      await s.applyBankSync(
          synced([bank('P1b', '2026-10-05', -250, raw), bank('P2', '2026-10-05', -250, raw)], '2026-10-01'), []);
      final cafes = withAmount(s, -250);
      expect(cafes.length, 2);
      expect(cafes.map((t) => t.hash).toSet(), {'eb|P1b', 'eb|P2'});
    });

    test('deux vrais achats listés par la banque ne sont jamais fusionnés', () async {
      await s.applyBankSync(
          synced([
            bank('G1', '2026-09-28', -99, 'CB GOOGLE PLAY 28/09/26'),
            bank('G2', '2026-09-30', -99, 'CB GOOGLE PLAY 30/09/26'),
          ], '2026-09-01'),
          []);
      expect(withAmount(s, -99).length, 2);
    });

    test('doublon déjà en base : fusionné en gardant ce que l\'utilisateur a saisi', () async {
      await s.applyBankSync(synced([bank('D1', '2026-10-19', -3499, 'AMAZON PAYMENTS')], '2026-10-01'), []);
      final old = s.txs.single;
      await s.ingest(ParseResult([file('2026-10-25', 3499, 'VIR AMAZON REMBOURSEMENT')], 'CSV'));
      final refund = withAmount(s, 3499).single;
      await s.addLink(old, refund, 3499);
      await s.setNote(old, 'colis');
      final cat = s.categories.keys.first;
      await s.setCategory(old, cat);
      // Exemplaire au nouveau format arrivé à part (anciennes versions de l'app).
      await s.ingest(ParseResult([bank('D2', '2026-10-20', -3499, 'CB AMAZON PAYMENTS 19/10/26 CBLM')], 'Banque'));
      expect(withAmount(s, -3499).length, 2);

      // La banque ne liste plus que D2 : D1 est l'écriture périmée.
      await s.applyBankSync(
          synced([bank('D2', '2026-10-20', -3499, 'CB AMAZON PAYMENTS 19/10/26 CBLM')], '2026-10-01'), []);
      final kept = withAmount(s, -3499);
      expect(kept.length, 1);
      expect(kept.single.hash, 'eb|D2');
      expect(kept.single.note, 'colis');
      expect(kept.single.categoryManual, isTrue);
      expect(kept.single.categoryId, cat);
      expect(s.linksOf(kept.single).length, 1);

      // Rien n'est perdu après relecture de la base.
      await s.reload();
      final again = withAmount(s, -3499).single;
      expect(again.note, 'colis');
      expect(s.linksOf(again).length, 1);
    });

    test('une opération supprimée ne revient pas', () async {
      final e = bank('E1', '2026-10-03', -800, 'CB BOULANGERIE 03/10/26');
      await s.applyBankSync(synced([e], '2026-10-01'), []);
      await s.deleteTx(s.txs.single);
      await s.applyBankSync(synced([e], '2026-10-01'), []);
      expect(s.txs, isEmpty);
    });
  });

  group('doublons envoyés par LCL (cas réels)', () {
    const annul = 'CARTE ANNUL./REGUL.\n0918915\nCB  DR ACHAT 2       12/11/26\nCREDIT\nCBLM MEHDI FERCHICHI';
    const lyovel = 'CARTE\n0918915\nCB  LYOVEL           15/12/26\nCBLM MEHDI FERCHICHI';
    List<ParsedTx> batch() => [
          bank('ed3af139', '2026-11-13', 490, annul),
          noRef('2026-11-13', 490, 'CB  DR ACHAT 2       12/11/26'),
          bank('2cd092d0', '2026-11-13', 961, annul),
          noRef('2026-11-13', 961, 'CB  DR ACHAT 2       12/11/26'),
          bank('b28dc78d', '2026-12-21', -300, 'DEBIT DIVERS\n\nASSURANCE MOYEN DE PAIEMENT'),
          noRef('2026-12-21', -300, 'ASSURANCE MOYEN DE PAIEMENT'),
          bank('3584399c', '2026-11-25', -600, 'COTISATION MENSUELLE CARTE\n\nCOTISATION MENSUELLE CARTE 1891'),
          noRef('2026-11-25', -600, 'COTISATION MENSUELLE CARTE 1891'),
          // Vrais paiements distincts (dates de carte différentes, ou deux références) : jamais fusionnés.
          noRef('2026-12-09', -1200, 'CB  agaponia         07/12/26'),
          noRef('2026-12-09', -1200, 'CB  Obypay 10d7b0a5- 08/12/26'),
          bank('3cf765cd', '2026-12-17', -150, lyovel),
          bank('f3c3cc81', '2026-12-17', -150, lyovel),
        ];

    test('la banque liste les deux écritures : une seule opération gardée', () async {
      await s.applyBankSync(synced(batch(), '2026-11-01'), []);
      expect(s.txs.length, 8);
      expect(withAmount(s, 490).single.hash, 'eb|ed3af139');
      expect(withAmount(s, 961).single.hash, 'eb|2cd092d0');
      expect(withAmount(s, -300).single.label, 'Assurance Moyen De Paiement');
      expect(withAmount(s, -600).single.label, 'Cotisation Mensuelle Carte 1891');
      expect(withAmount(s, -1200).length, 2);
      expect(withAmount(s, -150).length, 2);
      // À la synchro suivante, l'extrait sans référence ne revient pas.
      await s.applyBankSync(synced(batch(), '2026-11-01'), []);
      expect(s.txs.length, 8);
    });

    test('doublon déjà en base (synchros précédentes) : fusionné au chargement', () async {
      await s.ingest(ParseResult([noRef('2026-11-19', -300, 'ASSURANCE MOYEN DE PAIEMENT')], 'Banque'));
      final old = s.txs.single;
      await s.setNote(old, 'note');
      await s.ingest(ParseResult([bank('b1f699db', '2026-11-19', -300, 'DEBIT DIVERS\n\nASSURANCE MOYEN DE PAIEMENT')], 'Banque'));
      expect(s.txs.length, 2);
      await s.reload();
      final kept = s.txs.single;
      expect(kept.hash, 'eb|b1f699db');
      expect(kept.note, 'note');
    });

    /// Base telle que sur le téléphone : les doublons sont déjà là (anciennes versions),
    /// la dernière synchro couvre les 10 derniers jours (doublons plus anciens hors période).
    /// [lock] : verrou de synchro laissé en base.
    Future<String> phoneLikeDb({String? lock}) async {
      final path = newDbPath();
      final a = await openStore(path);
      await a.ingest(ParseResult(batch(), 'Banque'));
      final settings = {
        'last_cover': '2026-12-14',
        'last_seen': 'eb|b28dc78d\neb|3cf765cd\neb|f3c3cc81',
        'dup_ignored': '148-156',
        if (lock != null) 'sync_lock': lock,
      };
      for (final e in settings.entries) {
        await a.db.insert('settings', {'key': e.key, 'value': e.value}, conflictAlgorithm: ConflictAlgorithm.replace);
      }
      expect(a.txs.length, 12);
      await a.close();
      return path;
    }

    test('au démarrage de l\'app, les doublons déjà en base sont fusionnés', () async {
      final b = await openStore(await phoneLikeDb());
      try {
        expect(b.txs.length, 8);
        expect(b.takeMergeNotice(), '4 doublons fusionnés');
        expect(b.takeMergeNotice(), isNull);
      } finally {
        await b.close();
      }
    });

    test('verrou laissé par l\'ancienne version tuée en pleine synchro : repris', () async {
      final now = DateTime.now().toIso8601String();
      final b = await openStore(await phoneLikeDb(lock: 'ancienne|$now|999999'));
      try {
        expect(b.txs.length, 8);
      } finally {
        await b.close();
      }
    });

    test('verrou au format ancien (sans processus) : repris au bout de 3 minutes', () async {
      final old = DateTime.now().subtract(const Duration(minutes: 4)).toIso8601String();
      final b = await openStore(await phoneLikeDb(lock: 'ancienne|$old'));
      try {
        expect(b.txs.length, 8);
      } finally {
        await b.close();
      }
    });

    test('verrou d\'une synchro en cours dans ce processus : respecté', () async {
      final now = DateTime.now().toIso8601String();
      final b = await openStore(await phoneLikeDb(lock: 'autre|$now|$pid'));
      try {
        expect(b.txs.length, 12); // pas de fusion pendant la synchro de l'autre
      } finally {
        await b.close();
      }
    });

    test('après restauration d\'une sauvegarde puis redémarrage : fusionnés', () async {
      final a = await openStore();
      await a.ingest(ParseResult(batch(), 'Banque'));
      final json = await a.exportJson();
      await a.close();
      final path = newDbPath();
      final b = await openStore(path);
      expect(await b.importJson(json), 12);
      await b.close();
      final c = await openStore(path);
      try {
        expect(c.txs.length, 8);
      } finally {
        await c.close();
      }
    });

    test('libellés LCL lisibles', () {
      expect(cleanLabel(annul), 'Dr Achat 2');
      expect(cleanLabel('Annul./regul. 0918915 Cb Dr Achat 2'), 'Dr Achat 2');
      expect(cleanLabel('DEBIT DIVERS\n\nASSURANCE MOYEN DE PAIEMENT'), 'Assurance Moyen De Paiement');
      expect(cleanLabel('Debit Divers Assurance Moyen De Paiement'), 'Assurance Moyen De Paiement');
      expect(cleanLabel('Cotisation Mensuelle Carte Cotisation Mensuelle Carte 1891'), 'Cotisation Mensuelle Carte 1891');
      expect(cleanLabel('CARTE\n0918915\nCB  ILEVIA BR METRO  21/10/25\nCBLM'), 'Ilevia Br Metro');
      expect(cleanLabel('Bora Bora'), 'Bora Bora');
    });
  });

  group('relevé importé + synchro', () {
    test('rapprochement par écart croissant (achat récurrent)', () async {
      await s.applyBankSync(synced([bank('B1', '2026-10-01', -99, 'CB GOOGLE PLAY 01/10/26')], '2026-09-01'), []);
      final r = await s.ingest(ParseResult([
        file('2026-09-28', -99, 'CB GOOGLE PLAY 28/09/26'),
        file('2026-10-01', -99, 'CB GOOGLE PLAY 01/10/26'),
      ], 'PDF'));
      expect(r.added, 1);
      expect(r.duplicates, 1);
      final plays = withAmount(s, -99);
      expect(plays.length, 2);
      expect(plays.map((t) => ymd(t.date)).toSet(), {'2026-09-28', '2026-10-01'});
      expect(plays.firstWhere((t) => ymd(t.date) == '2026-10-01').hash, 'eb|B1');
    });

    test('même opération dans le relevé et la synchro à 2 jours près', () async {
      await s.ingest(ParseResult([file('2026-10-08', -4520, 'CB CARREFOUR 08/10/26')], 'PDF'));
      await s.applyBankSync(synced([bank('K1', '2026-10-10', -4520, 'CB CARREFOUR MARKET 08/10/26')], '2026-10-01'), []);
      expect(withAmount(s, -4520).length, 1);
    });
  });

  group('solde', () {
    test('signe déduit, opérations en attente', () async {
      await s.applyBankSync(
          synced([bank('S1', '2026-10-10', -1000, 'CB A 10/10/26')], '2026-10-01', balance: 5000, balanceDay: '2026-10-10'),
          [],
          balanceBooked: true);
      expect(s.bookedBalance, 5000);
      expect(s.currentBalance, 5000);

      // Découvert renvoyé sans signe : -2 000 € attendus d'après les opérations.
      await s.applyBankSync(
          synced([
            bank('S1', '2026-10-10', -1000, 'CB A 10/10/26'),
            bank('S2', '2026-10-12', -7000, 'CB B 12/10/26'),
          ], '2026-10-01', balance: 2000, balanceDay: '2026-10-12', signed: false),
          [],
          balanceBooked: true);
      expect(s.bookedBalance, -2000);

      // Solde qui inclut une opération en attente de -3 €.
      await s.applyBankSync(
          synced([
            bank('S1', '2026-10-10', -1000, 'CB A 10/10/26'),
            bank('S2', '2026-10-12', -7000, 'CB B 12/10/26'),
          ], '2026-10-01', balance: -2300, balanceDay: '2026-10-13'),
          [ParsedTx(d('2026-10-13'), -300, 'Cafe', 'CB CAFE', 'pending')],
          balanceBooked: false);
      expect(s.pendingTotal, -300);
      expect(s.bookedBalance, -2000);
      expect(s.currentBalance, -2300);
    });

    test('les opérations en attente déjà comptabilisées sont écartées', () {
      final booked = [ParsedTx(d('2026-10-10'), -500, 'X', 'X', 'eb|1')];
      final pending = [
        ParsedTx(d('2026-10-09'), -500, 'X', 'X', 'p1'),
        ParsedTx(d('2026-10-09'), -500, 'X', 'X', 'p2'),
        ParsedTx(d('2026-10-11'), -700, 'Y', 'Y', 'p3'),
      ];
      final left = dropBookedPending(booked, pending);
      expect(left.map((p) => p.hash).toList(), ['p2', 'p3']);
    });
  });

  group('verrou de synchro', () {
    test('une seule instance à la fois, réentrant, libéré', () async {
      final path = newDbPath();
      final a = await openStore(path);
      final b = await openStore(path);
      try {
        expect(await a.acquireSyncLock(), isTrue);
        expect(await a.acquireSyncLock(), isTrue); // réentrant
        expect(await b.acquireSyncLock(), isFalse);
        await a.releaseSyncLock();
        expect(await b.acquireSyncLock(), isFalse); // encore une prise en cours
        await a.releaseSyncLock();
        expect(await b.acquireSyncLock(), isTrue);
        expect(await a.acquireSyncLock(), isFalse);
        await b.releaseSyncLock();
      } finally {
        await a.close();
        try {
          await b.close();
        } catch (_) {}
      }
    });

    test('un verrou abandonné depuis plus de 10 minutes est repris', () async {
      final old = DateTime.now().subtract(const Duration(minutes: 30)).toIso8601String();
      await s.db.insert('settings', {'key': 'sync_lock', 'value': 'autre|$old'},
          conflictAlgorithm: ConflictAlgorithm.replace);
      expect(await s.acquireSyncLock(), isTrue);
    });
  });

  group('secrets et sauvegarde', () {
    test('une clé restée en base est déplacée dans le stockage chiffré', () async {
      await s.db.insert('settings', {'key': 'eb_key', 'value': 'PEM-LEGACY'});
      await s.reload();
      final mem = s.secrets as MemorySecretStore;
      expect(mem.values['eb_key'], 'PEM-LEGACY');
      expect(await s.db.query('settings', where: 'key = ?', whereArgs: ['eb_key']), isEmpty);
      expect(s.secretsInDatabase, isFalse);
    });

    test('export puis restauration : tout revient, sans secret', () async {
      await s.applyBankSync(
          synced([
            bank('X1', '2026-10-01', -500, 'CB CAFE 01/10/26'),
            bank('X2', '2026-10-02', -1200, 'CB SUSHI 8 02/10/26'),
          ], '2026-09-25', balance: 10000, balanceDay: '2026-10-02'),
          []);
      await s.ingest(ParseResult([file('2026-10-05', 1200, 'VIR SEPA LEA REMBOURSEMENT')], 'CSV'));
      final sushi = withAmount(s, -1200).single;
      await s.addLink(sushi, withAmount(s, 1200).single, 600);
      await s.setNote(sushi, 'resto avec Léa');
      await s.setBudget(150000);
      await s.db.insert('settings', {'key': 'eb_session_id', 'value': 'SESSION-SECRETE'});
      await s.reload();

      final json = await s.exportJson();
      expect(json.contains('SESSION-SECRETE'), isFalse);
      expect((jsonDecode(json) as Map)['app'], 'pecule');

      final other = await openStore();
      try {
        final n = await other.importJson(json);
        expect(n, 3);
        expect(other.txs.length, 3);
        expect(other.links.length, 1);
        expect(other.budgetCents, 150000);
        expect(other.bookedBalance, s.bookedBalance);
        final restored = other.txs.firstWhere((t) => t.amountCents == -1200);
        expect(restored.note, 'resto avec Léa');
        expect(other.linksOf(restored).single.amountCents, 600);
        expect((other.secrets as MemorySecretStore).values, isEmpty);
      } finally {
        await other.close();
      }
    });

    test('une sauvegarde est reconnue, un relevé non', () async {
      expect(isPeculeBackup(utf8.encode(await s.exportJson())), isTrue);
      expect(isPeculeBackup(utf8.encode('Date;Libellé;Montant\n01/10/2026;CB CAFE;-2,50\n')), isFalse);
    });

    test('un fichier qui n\'est pas une sauvegarde est refusé', () async {
      await expectLater(s.importJson('{"hello": 1}'), throwsA(isA<ImportException>()));
      await expectLater(s.importJson('pas du json'), throwsA(isA<ImportException>()));
      await expectLater(
          s.importJson('{"app":"pecule","format":99,"transactions":[]}'), throwsA(isA<ImportException>()));
    });
  });

  test('le thème choisi est gardé', () async {
    expect(s.themeMode, 'system');
    await s.setThemeMode('dark');
    await s.reload();
    expect(s.themeMode, 'dark');
    await s.setThemeMode('system');
    await s.reload();
    expect(s.themeMode, 'system');
  });

  test('lien pecule://auth refusé sans connexion en cours', () async {
    await expectLater(
        s.completeBankAuth(Uri.parse('pecule://auth?code=abc&state=xyz')), throwsA(isA<EbException>()));
  });
}
