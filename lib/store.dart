import 'dart:convert';
import 'dart:io' show pid;
import 'dart:math';

import 'package:flutter/foundation.dart' show ChangeNotifier, compute;
import 'package:path/path.dart' as p;
import 'package:sqflite/sqflite.dart';

import 'bank/eb_client.dart';
import 'bank/eb_mapping.dart';
import 'categorizer.dart';
import 'importer.dart';
import 'models.dart';
import 'pdf_words.dart';
import 'secrets.dart';
import 'text_utils.dart';

class ImportSummary {
  final int added;
  final int duplicates;
  final String format;
  final bool balanceUpdated;
  const ImportSummary(this.added, this.duplicates, this.format, this.balanceUpdated);
}

class DaySummary {
  final DateTime day;
  final List<Tx> txs;
  final int deltaCents;
  final int? balanceCents;
  const DaySummary(this.day, this.txs, this.deltaCents, this.balanceCents);
}

class CategoryTotal {
  final Category category;
  final int cents;
  final int count;
  const CategoryTotal(this.category, this.cents, this.count);
}

/// Version du format d'export (fichier de sauvegarde JSON).
const int exportFormatVersion = 1;

/// Réglages qui ne doivent jamais sortir du téléphone (export) ni être restaurés.
const Set<String> _privateSettings = {
  'eb_key', 'eb_session_id', 'eb_pending_state', 'eb_pending_aspsp', 'eb_pending_valid_until', 'sync_lock',
};

class Store extends ChangeNotifier {
  Database? _db;

  /// Secrets bancaires : stockage chiffré d'Android (remplaçable dans les tests).
  SecretStore secrets = DeviceSecretStore();

  /// Identifie cette instance (app au premier plan ou tâche de fond) pour le verrou de synchro.
  final String _instanceId = '${DateTime.now().microsecondsSinceEpoch}-${Random().nextInt(1 << 30)}';

  /// true si les secrets n'ont pas pu être rangés dans le stockage chiffré (repli sur la base).
  bool secretsInDatabase = false;

  /// Nombre de prises du verrou de synchro par cette instance.
  int _lockDepth = 0;
  DateTime? lastExport;
  final List<Tx> txs = [];
  final Map<int, Tx> _byId = {};
  final Map<int, Category> categories = {};
  final List<Rule> rules = [];
  final List<Link> links = [];
  final Map<int, int> _reimbursed = {};
  final Map<int, int> _allocated = {};
  int? budgetCents;

  /// Thème : 'system' (comme le téléphone), 'light' ou 'dark'.
  String themeMode = 'system';

  // Salaire de fin de mois compté dans le mois suivant
  bool salaryShift = false;
  int salaryShiftDay = 25;

  // Notification du solde chaque matin
  bool dailyNotif = false;
  int dailyNotifHour = 8;
  int? lastNotifiedBalance;

  /// Opérations en attente (pas encore comptabilisées), remplacées à chaque synchro.
  final List<Tx> pending = [];

  /// Paires « pas un doublon » confirmées par l'utilisateur (« idA-idB », idA < idB).
  final Set<String> _dupIgnored = {};
  bool _anchorIncludesPending = false;

  /// Identifiants renvoyés par la dernière synchro, et début de la période couverte.
  /// Deux opérations que la banque liste séparément sont deux vrais achats : jamais fusionnées.
  Set<String> _lastSeen = {};
  DateTime? _lastCover;
  DateTime? lastNotifiedDay;
  DateTime? bgLastRun;
  String? bgLastResult;
  int? anchorBalanceCents;
  DateTime? anchorDate;
  int? _fallbackExpense;
  int? _fallbackIncome;

  // Synchro bancaire (Enable Banking)
  String? ebAppId;
  String? _ebKey;
  String? ebAspsp;
  String? _ebSessionId;
  String? _ebAccountUid;
  String? ebAccountName;
  DateTime? ebValidUntil;
  DateTime? ebLastSync;
  bool syncing = false;

  // Autorisation bancaire en cours : conservée en base pour survivre à un redémarrage
  // de l'app pendant la validation dans l'appli de la banque.
  String? _pendingState;
  String? _pendingAspsp;
  DateTime? _pendingValidUntil;
  bool bankCompleting = false;
  String? _lastAuthCode;

  static final Category unknownCategory =
      Category(id: -1, name: 'Sans catégorie', icon: 'other', color: 0xFFB0B7C9, kind: 'both');

  Database get db => _db!;

  /// [path] et [factory] servent aux tests (base en mémoire).
  Future<void> init({String? path, DatabaseFactory? factory}) async {
    if (_db != null) return;
    final dbPath = path ?? p.join(await getDatabasesPath(), 'pecule.db');
    final options = OpenDatabaseOptions(version: 3, onCreate: _create, onUpgrade: _upgrade);
    _db = factory != null
        ? await factory.openDatabase(dbPath, options: options)
        : await openDatabase(dbPath, version: 3, onCreate: _create, onUpgrade: _upgrade);
    await _loadAll();
  }

  Future<void> close() async {
    await _db?.close();
    _db = null;
  }

  Future<void> _create(Database db, int version) async {
    await db.execute('CREATE TABLE categories(id INTEGER PRIMARY KEY AUTOINCREMENT, name TEXT NOT NULL, '
        'icon TEXT NOT NULL, color INTEGER NOT NULL, kind TEXT NOT NULL, parent_id INTEGER, grp TEXT, '
        'sort INTEGER NOT NULL DEFAULT 0)');
    await db.execute('CREATE TABLE rules(id INTEGER PRIMARY KEY AUTOINCREMENT, keyword TEXT NOT NULL, '
        'category_id INTEGER NOT NULL, priority INTEGER NOT NULL DEFAULT 0)');
    await db.execute('CREATE TABLE transactions(id INTEGER PRIMARY KEY AUTOINCREMENT, hash TEXT NOT NULL UNIQUE, '
        'date TEXT NOT NULL, amount_cents INTEGER NOT NULL, label TEXT NOT NULL, raw_label TEXT NOT NULL, '
        'category_id INTEGER, cat_manual INTEGER NOT NULL DEFAULT 0, note TEXT NOT NULL DEFAULT \'\', '
        'excluded INTEGER NOT NULL DEFAULT 0, month_override TEXT)');
    await db.execute('CREATE TABLE links(id INTEGER PRIMARY KEY AUTOINCREMENT, expense_id INTEGER NOT NULL, '
        'income_id INTEGER NOT NULL, amount_cents INTEGER NOT NULL)');
    await db.execute('CREATE TABLE settings(key TEXT PRIMARY KEY, value TEXT NOT NULL)');
    await db.execute('CREATE TABLE deleted(hash TEXT PRIMARY KEY)');

    final ids = await _seedTaxonomy(db);
    await _seedRules(db, ids);
    await _saveFallbacks(db, ids);
    await db.insert('settings', {'key': 'labels_version', 'value': '5'});
  }

  /// Insère catégories et sous-catégories ; renvoie nom → id.
  static Future<Map<String, int>> _seedTaxonomy(DatabaseExecutor db) async {
    final ids = <String, int>{};
    for (var i = 0; i < taxonomy.length; i++) {
      final p = taxonomy[i];
      final pid = await db.insert('categories', {
        'name': p.name, 'icon': p.icon, 'color': p.color, 'kind': p.kind, 'parent_id': null, 'grp': p.grp, 'sort': i,
      });
      ids[p.name] = pid;
      for (var j = 0; j < p.subs.length; j++) {
        final sub = p.subs[j];
        ids[sub.name] = await db.insert('categories', {
          'name': sub.name, 'icon': sub.icon, 'color': p.color, 'kind': p.kind, 'parent_id': pid, 'grp': sub.grp, 'sort': j,
        });
      }
    }
    return ids;
  }

  static Future<void> _seedRules(DatabaseExecutor db, Map<String, int> ids) async {
    for (final r in defaultRuleSeeds) {
      final cid = ids[r.category];
      if (cid == null) continue;
      await db.insert('rules', {'keyword': r.keyword, 'category_id': cid, 'priority': r.priority});
    }
  }

  static Future<void> _saveFallbacks(DatabaseExecutor db, Map<String, int> ids) async {
    final values = {
      'fallback_expense': '${ids[expenseFallbackName]}',
      'fallback_income': '${ids[incomeFallbackName]}',
      'rules_version': '$defaultRulesVersion',
    };
    for (final e in values.entries) {
      await db.insert('settings', {'key': e.key, 'value': e.value}, conflictAlgorithm: ConflictAlgorithm.replace);
    }
  }

  /// v1 → v2 : catégories et sous-catégories façon Bankin, mois d'analyse.
  Future<void> _upgrade(Database db, int oldVersion, int newVersion) async {
    if (oldVersion < 2) {
      await db.execute('ALTER TABLE categories ADD COLUMN parent_id INTEGER');
      await db.execute('ALTER TABLE categories ADD COLUMN grp TEXT');
      await db.execute('ALTER TABLE categories ADD COLUMN sort INTEGER NOT NULL DEFAULT 0');
      await db.execute('ALTER TABLE transactions ADD COLUMN month_override TEXT');
      // onUpgrade s'exécute déjà dans une transaction : pas de transaction imbriquée.
      final txn = db;
      {
        final old = await txn.query('categories', columns: ['id', 'name']);
        final ids = await _seedTaxonomy(txn);
        for (final row in old) {
          final oldId = row['id'] as int;
          final target = ids[legacyCategoryMap[row['name']]];
          if (target == null) {
            // Catégorie créée par l'utilisateur : elle devient une catégorie principale.
            await txn.update('categories', {'parent_id': null, 'grp': grpImprevu, 'kind': 'both', 'sort': 100},
                where: 'id = ?', whereArgs: [oldId]);
            continue;
          }
          await txn.update('transactions', {'category_id': target}, where: 'category_id = ?', whereArgs: [oldId]);
          await txn.update('rules', {'category_id': target}, where: 'category_id = ? AND priority > 0', whereArgs: [oldId]);
          await txn.delete('categories', where: 'id = ?', whereArgs: [oldId]);
        }
        await txn.delete('rules', where: 'priority <= 0');
        await _seedRules(txn, ids);
        await _saveFallbacks(txn, ids);
        await txn.insert('settings', {'key': 'recat_all', 'value': '1'}, conflictAlgorithm: ConflictAlgorithm.replace);
      }
    }
    if (oldVersion < 3) {
      // Opérations supprimées à la main : elles ne doivent pas revenir à la synchro suivante.
      await db.execute('CREATE TABLE IF NOT EXISTS deleted(hash TEXT PRIMARY KEY)');
    }
  }

  /// Sens d'une catégorie (une sous-catégorie hérite de sa catégorie principale).
  String kindOf(int categoryId) {
    final c = categories[categoryId];
    if (c == null) return 'both';
    final parent = c.parentId == null ? null : categories[c.parentId];
    return parent?.kind ?? c.kind;
  }

  int? _autoCategory(String rawLabel, bool isExpense, List<Rule> sorted) =>
      categorize(rawLabel, sorted, isExpense: isExpense, kindOf: kindOf) ??
      (isExpense ? _fallbackExpense : _fallbackIncome);

  /// Recatégorise les opérations non rangées à la main avec les règles actuelles.
  Future<void> _recategorizeAll() async {
    final sorted = sortRules(rules);
    await db.transaction((txn) async {
      for (final t in txs) {
        if (t.categoryManual) continue;
        final cid = _autoCategory(t.rawLabel, t.isExpense, sorted);
        if (cid == null || cid == t.categoryId) continue;
        t.categoryId = cid;
        await txn.update('transactions', {'category_id': cid}, where: 'id = ?', whereArgs: [t.id]);
      }
      await txn.delete('settings', where: 'key = ?', whereArgs: ['recat_all']);
    });
  }

  /// Applique le nettoyage de libellés amélioré aux opérations déjà enregistrées.
  Future<void> _relabel() async {
    await db.transaction((txn) async {
      for (final t in txs) {
        final clean = cleanLabel(t.label);
        if (clean == t.label) continue;
        t.label = clean;
        await txn.update('transactions', {'label': clean}, where: 'id = ?', whereArgs: [t.id]);
      }
      await txn.insert('settings', {'key': 'labels_version', 'value': '5'}, conflictAlgorithm: ConflictAlgorithm.replace);
    });
  }

  /// Ajoute les nouvelles règles par défaut d'une mise à jour, puis recatégorise
  /// les opérations qui n'ont pas été rangées à la main.
  Future<void> _upgradeRules() async {
    final byName = {for (final c in categories.values) c.name: c.id};
    final known = rules.map((r) => r.keyword.toUpperCase()).toSet();
    await db.transaction((txn) async {
      for (final seed in defaultRuleSeeds) {
        final cid = byName[seed.category];
        if (cid == null || known.contains(seed.keyword.toUpperCase())) continue;
        final id = await txn.insert('rules', {'keyword': seed.keyword, 'category_id': cid, 'priority': seed.priority});
        rules.add(Rule(id: id, keyword: seed.keyword, categoryId: cid, priority: seed.priority));
      }
      final sorted = sortRules(rules);
      for (final t in txs) {
        if (t.categoryManual) continue;
        final cid = _autoCategory(t.rawLabel, t.isExpense, sorted);
        if (cid == null || cid == t.categoryId) continue;
        t.categoryId = cid;
        await txn.update('transactions', {'category_id': cid}, where: 'id = ?', whereArgs: [t.id]);
      }
      await txn.insert('settings', {'key': 'rules_version', 'value': '$defaultRulesVersion'},
          conflictAlgorithm: ConflictAlgorithm.replace);
    });
  }

  /// Recharge tout depuis la base : la synchro du matin tourne dans un autre isolate et
  /// écrit directement en base, l'app ouverte en arrière-plan doit donc se remettre à jour.
  Future<void> reload() async {
    if (_db == null || syncing) return;
    await _loadAll();
    notifyListeners();
  }

  /// Lit un secret : stockage chiffré, en migrant au passage une ancienne copie restée en base.
  Future<String?> _loadSecret(String key, String? fromDb) async {
    if (fromDb != null) {
      try {
        await secrets.write(key, fromDb);
        await db.delete('settings', where: 'key = ?', whereArgs: [key]);
      } catch (_) {
        secretsInDatabase = true; // stockage chiffré indisponible : on garde la copie en base
      }
      return fromDb;
    }
    try {
      return await secrets.read(key);
    } catch (_) {
      return null;
    }
  }

  /// Range un secret ; repli sur la base si le stockage chiffré refuse.
  Future<void> _saveSecret(String key, String? value) async {
    try {
      await secrets.write(key, value);
      await _setSetting(key, null);
    } catch (_) {
      secretsInDatabase = value != null;
      await _setSetting(key, value);
    }
  }

  Future<void> _loadAll({bool merge = true}) async {
    final catRows = await db.query('categories', orderBy: 'id');
    categories
      ..clear()
      ..addEntries(catRows.map((m) {
        final c = Category.fromMap(m);
        return MapEntry(c.id, c);
      }));
    final ruleRows = await db.query('rules');
    rules
      ..clear()
      ..addAll(ruleRows.map((m) => Rule.fromMap(m)));
    final linkRows = await db.query('links');
    links
      ..clear()
      ..addAll(linkRows.map((m) => Link.fromMap(m)));
    final txRows = await db.query('transactions');
    txs
      ..clear()
      ..addAll(txRows.map((m) => Tx.fromMap(m)));
    final settingRows = await db.query('settings');
    final s = <String, String>{for (final m in settingRows) m['key'] as String: m['value'] as String};
    budgetCents = int.tryParse(s['budget_cents'] ?? '');
    themeMode = s['theme_mode'] ?? 'system';
    salaryShift = s['salary_shift'] == '1';
    salaryShiftDay = int.tryParse(s['salary_shift_day'] ?? '') ?? 25;
    dailyNotif = s['daily_notif'] == '1';
    dailyNotifHour = int.tryParse(s['daily_notif_hour'] ?? '') ?? 8;
    lastNotifiedBalance = int.tryParse(s['notif_last_balance'] ?? '');
    _anchorIncludesPending = s['anchor_incl_pending'] == '1';
    _lastSeen = (s['last_seen'] ?? '').split('\n').where((e) => e.isNotEmpty).toSet();
    _lastCover = DateTime.tryParse(s['last_cover'] ?? '');
    _dupIgnored
      ..clear()
      ..addAll((s['dup_ignored'] ?? '').split(',').where((e) => e.isNotEmpty));
    pending
      ..clear()
      ..addAll(_decodePending(s['pending_json']));
    lastNotifiedDay = DateTime.tryParse(s['notif_last_day'] ?? '');
    bgLastRun = DateTime.tryParse(s['bg_last_run'] ?? '');
    bgLastResult = s['bg_last_result'];
    anchorBalanceCents = int.tryParse(s['anchor_balance_cents'] ?? '');
    anchorDate = DateTime.tryParse(s['anchor_date'] ?? '');
    _fallbackExpense = int.tryParse(s['fallback_expense'] ?? '');
    _fallbackIncome = int.tryParse(s['fallback_income'] ?? '');
    ebAppId = s['eb_app_id'];
    _ebKey = await _loadSecret('eb_key', s['eb_key']);
    ebAspsp = s['eb_aspsp'];
    _ebSessionId = await _loadSecret('eb_session_id', s['eb_session_id']);
    lastExport = DateTime.tryParse(s['last_export'] ?? '');
    _ebAccountUid = s['eb_account_uid'];
    ebAccountName = s['eb_account_name'];
    ebValidUntil = DateTime.tryParse(s['eb_valid_until'] ?? '');
    ebLastSync = DateTime.tryParse(s['eb_last_sync'] ?? '');
    _pendingState = s['eb_pending_state'];
    _pendingAspsp = s['eb_pending_aspsp'];
    _pendingValidUntil = DateTime.tryParse(s['eb_pending_valid_until'] ?? '');
    _reindex();
    if (s['recat_all'] == '1') await _recategorizeAll();
    if ((int.tryParse(s['rules_version'] ?? '') ?? 1) < defaultRulesVersion) await _upgradeRules();
    if ((int.tryParse(s['labels_version'] ?? '') ?? 1) < 5) await _relabel();
    if (merge && await acquireSyncLock()) {
      try {
        await autoMergeDuplicates(notify: false);
      } finally {
        await releaseSyncLock();
      }
    }
  }

  // ---------------------------------------------------------------- verrou de synchro

  /// Verrou partagé en base entre l'app et la tâche de fond (deux isolates, deux copies
  /// des données en mémoire) : une seule synchro ou fusion de doublons à la fois.
  /// Réentrant pour son propriétaire (chaque prise doit être libérée).
  /// Abandonné, donc repris : s'il date de plus de 3 minutes, ou s'il a été posé par un autre
  /// processus (l'app tuée en pleine synchro, par une mise à jour par exemple : l'app et la tâche
  /// de fond tournent toujours dans le même processus).
  Future<bool> acquireSyncLock() async {
    if (_lockDepth > 0) {
      _lockDepth++;
      return true;
    }
    final ok = await db.transaction((txn) async {
      final now = DateTime.now();
      final rows = await txn.query('settings', where: 'key = ?', whereArgs: ['sync_lock']);
      if (rows.isNotEmpty) {
        final parts = (rows.first['value'] as String).split('|');
        final at = parts.length > 1 ? DateTime.tryParse(parts[1]) : null;
        final ownerPid = parts.length > 2 ? int.tryParse(parts[2]) : null;
        final fresh = at != null && now.difference(at) < const Duration(minutes: 3);
        final deadOwner = ownerPid != null && ownerPid != pid;
        if (parts.first != _instanceId && fresh && !deadOwner) return false;
      }
      await txn.insert('settings', {'key': 'sync_lock', 'value': '$_instanceId|${now.toIso8601String()}|$pid'},
          conflictAlgorithm: ConflictAlgorithm.replace);
      return true;
    });
    if (ok) _lockDepth = 1;
    return ok;
  }

  Future<void> releaseSyncLock() async {
    if (_lockDepth == 0) return;
    if (--_lockDepth > 0) return;
    await db.delete('settings', where: 'key = ? AND value LIKE ?', whereArgs: ['sync_lock', '$_instanceId|%']);
  }

  /// Attend le verrou (l'autre isolate synchronise peut-être en ce moment).
  Future<bool> _waitSyncLock({int attempts = 10, Duration every = const Duration(seconds: 3)}) async {
    for (var i = 0; i < attempts; i++) {
      if (await acquireSyncLock()) return true;
      await Future<void>.delayed(every);
    }
    return false;
  }

  void _reindex() {
    txs.sort((a, b) {
      final c = b.date.compareTo(a.date);
      return c != 0 ? c : b.id.compareTo(a.id);
    });
    _byId
      ..clear()
      ..addEntries(txs.map((t) => MapEntry(t.id, t)));
    _reimbursed.clear();
    _allocated.clear();
    for (final l in links) {
      _reimbursed[l.expenseId] = (_reimbursed[l.expenseId] ?? 0) + l.amountCents;
      _allocated[l.incomeId] = (_allocated[l.incomeId] ?? 0) + l.amountCents;
    }
  }

  Future<void> _setSetting(String key, String? value) async {
    if (value == null) {
      await db.delete('settings', where: 'key = ?', whereArgs: [key]);
    } else {
      await db.insert('settings', {'key': key, 'value': value}, conflictAlgorithm: ConflictAlgorithm.replace);
    }
  }

  // ---------------------------------------------------------------- lecture

  Tx? txById(int id) => _byId[id];

  Category categoryOf(Tx t) => categories[t.categoryId] ?? unknownCategory;

  List<Category> get sortedCategories => categories.values.toList()..sort((a, b) => a.name.compareTo(b.name));

  List<Rule> get sortedRules => sortRules(rules);

  int reimbursed(Tx t) => _reimbursed[t.id] ?? 0;
  int allocated(Tx t) => _allocated[t.id] ?? 0;

  /// Montant après remboursements (dépense) ou après affectation (entrée).
  int netCents(Tx t) => t.isExpense ? t.amountCents + reimbursed(t) : t.amountCents - allocated(t);

  /// Ce qui reste à rembourser (dépense) ou à affecter (entrée), en positif.
  int remaining(Tx t) => t.isExpense ? -t.amountCents - reimbursed(t) : t.amountCents - allocated(t);

  List<Link> linksOf(Tx t) =>
      links.where((l) => t.isExpense ? l.expenseId == t.id : l.incomeId == t.id).toList();

  /// Solde estimé en fin de journée [day], à partir du solde de référence et des opérations.
  int? balanceAt(DateTime day) {
    final d = anchorDate;
    final raw = anchorBalanceCents;
    if (raw == null || d == null) return null;
    final a = _anchorIncludesPending ? raw - pendingTotal : raw;
    final target = dateOnly(day);
    var v = a;
    for (final t in txs) {
      if (!target.isBefore(d)) {
        if (t.date.isAfter(d) && !t.date.isAfter(target)) v += t.amountCents;
      } else {
        if (t.date.isAfter(target) && !t.date.isAfter(d)) v -= t.amountCents;
      }
    }
    return v;
  }

  int get pendingTotal => pending.fold(0, (s, t) => s + t.amountCents);

  /// Solde comptabilisé (sans les opérations en attente).
  int? get bookedBalance {
    final a = anchorBalanceCents, d = anchorDate;
    if (a == null || d == null) return null;
    var v = a;
    for (final t in txs) {
      if (t.date.isAfter(d)) v += t.amountCents;
    }
    return _anchorIncludesPending ? v - pendingTotal : v;
  }

  static List<Tx> _decodePending(String? json) {
    if (json == null || json.isEmpty) return [];
    try {
      final list = jsonDecode(json) as List;
      var i = 0;
      return [
        for (final m in list.whereType<Map>())
          Tx(
            id: -(++i),
            hash: 'pending',
            date: DateTime.parse('${m['d']}'),
            amountCents: (m['a'] as num).toInt(),
            label: '${m['l']}',
            rawLabel: '${m['r'] ?? m['l']}',
          ),
      ];
    } catch (_) {
      return [];
    }
  }

  Future<void> _savePending(List<ParsedTx> list) async {
    var i = 0;
    pending
      ..clear()
      ..addAll([
        for (final p in list)
          Tx(id: -(++i), hash: 'pending', date: dateOnly(p.date), amountCents: p.amountCents, label: p.label, rawLabel: p.rawLabel),
      ]);
    pending.sort((a, b) => b.date.compareTo(a.date));
    await _setSetting('pending_json',
        jsonEncode([for (final t in pending) {'d': ymd(t.date), 'a': t.amountCents, 'l': t.label, 'r': t.rawLabel}]));
  }

  /// Solde actuel, opérations en attente comprises (comme l'affichent les applis bancaires).
  int? get currentBalance {
    final b = bookedBalance;
    return b == null ? null : b + pendingTotal;
  }

  List<DaySummary> days() {
    final byDay = <DateTime, List<Tx>>{};
    for (final t in txs) {
      byDay.putIfAbsent(t.date, () => []).add(t);
    }
    final keys = byDay.keys.toList()..sort();
    final balances = <DateTime, int>{};
    final a = anchorBalanceCents, ad = anchorDate;
    if (a != null && ad != null) {
      var prefixAtAnchor = 0;
      for (final t in txs) {
        if (!t.date.isAfter(ad)) prefixAtAnchor += t.amountCents;
      }
      var run = 0;
      for (final d in keys) {
        for (final t in byDay[d]!) {
          run += t.amountCents;
        }
        balances[d] = a - (_anchorIncludesPending ? pendingTotal : 0) + run - prefixAtAnchor;
      }
    }
    return [
      for (final d in keys.reversed)
        DaySummary(
          d,
          byDay[d]!..sort((x, y) => x.amountCents.compareTo(y.amountCents)),
          byDay[d]!.fold(0, (s, t) => s + t.amountCents),
          balances[d],
        ),
    ];
  }

  List<Tx> monthTxs(DateTime month) => txs.where((t) {
        final m = analysisMonthOf(t);
        return m.year == month.year && m.month == month.month && !t.excluded;
      }).toList();

  Category topOf(Category c) => c.parentId == null ? c : (categories[c.parentId] ?? c);

  Category topCategoryOf(Tx t) => topOf(categoryOf(t));

  List<Category> childrenOf(int parentId) =>
      categories.values.where((c) => c.parentId == parentId).toList()..sort((a, b) => a.sortOrder.compareTo(b.sortOrder));

  List<Category> topCategories() => categories.values.where((c) => c.isTop).toList()
    ..sort((a, b) {
      final o = a.sortOrder.compareTo(b.sortOrder);
      return o != 0 ? o : a.name.compareTo(b.name);
    });

  String groupOf(Category c) => c.grp ?? topOf(c).grp ?? grpImprevu;

  /// Opérations du mois dans le sens demandé, avec leur montant net (positif).
  Iterable<(Tx, int)> _monthNet(DateTime month, bool expenses) sync* {
    for (final t in monthTxs(month)) {
      if (t.isExpense != expenses) continue;
      final net = netCents(t).abs();
      if (net != 0) yield (t, net);
    }
  }

  List<CategoryTotal> _totalsBy(DateTime month, bool expenses, Category Function(Tx) keyOf) {
    final cents = <int, int>{};
    final counts = <int, int>{};
    final cats = <int, Category>{};
    for (final (t, net) in _monthNet(month, expenses)) {
      final c = keyOf(t);
      cats[c.id] = c;
      cents[c.id] = (cents[c.id] ?? 0) + net;
      counts[c.id] = (counts[c.id] ?? 0) + 1;
    }
    final list = [for (final id in cents.keys) CategoryTotal(cats[id]!, cents[id]!, counts[id] ?? 0)];
    list.sort((a, b) => b.cents.compareTo(a.cents));
    return list;
  }

  /// Totaux par catégorie principale.
  List<CategoryTotal> totals(DateTime month, {required bool expenses}) =>
      _totalsBy(month, expenses, topCategoryOf);

  /// Totaux par sous-catégorie (pour les entrées, ou le détail d'une catégorie).
  List<CategoryTotal> leafTotals(DateTime month, {required bool expenses}) =>
      _totalsBy(month, expenses, categoryOf);

  /// Toutes les sous-catégories d'une catégorie principale, y compris celles à 0 €.
  List<CategoryTotal> subTotals(DateTime month, Category parent, {required bool expenses}) {
    final byId = {for (final c in leafTotals(month, expenses: expenses)) c.category.id: c};
    final subs = childrenOf(parent.id);
    final list = [
      for (final c in subs) byId[c.id] ?? CategoryTotal(c, 0, 0),
      if (byId[parent.id] != null) byId[parent.id]!,
    ];
    list.sort((a, b) {
      final d = b.cents.compareTo(a.cents);
      return d != 0 ? d : a.category.sortOrder.compareTo(b.category.sortOrder);
    });
    return list;
  }

  /// Totaux de la vue « Simplifié » (Essentiel, Plaisir, Épargne, Imprévu).
  Map<String, (int, int)> groupTotals(DateTime month) {
    final out = {for (final g in groupLabels.keys) g: (0, 0)};
    for (final (t, net) in _monthNet(month, true)) {
      final g = groupOf(categoryOf(t));
      final cur = out[g] ?? (0, 0);
      out[g] = (cur.$1 + net, cur.$2 + 1);
    }
    return out;
  }

  /// Opérations du mois filtrées (détail d'une catégorie, d'une sous-catégorie ou d'un groupe).
  List<Tx> monthFiltered(DateTime month, {required bool expenses, required bool Function(Tx) where}) =>
      [for (final (t, _) in _monthNet(month, expenses)) if (where(t)) t];

  bool _isSalary(Tx t) {
    if (t.isExpense) return false;
    final c = categories[t.categoryId];
    return c != null && c.name == 'Salaires';
  }

  /// Mois automatique : celui de l'opération, ou le suivant pour un salaire reçu en fin de mois.
  DateTime autoMonthOf(Tx t) {
    if (salaryShift && t.date.day >= salaryShiftDay && _isSalary(t)) {
      return DateTime(t.date.year, t.date.month + 1);
    }
    return DateTime(t.date.year, t.date.month);
  }

  /// Mois dans lequel l'opération compte pour l'analyse et le budget.
  DateTime analysisMonthOf(Tx t) => t.monthOverride ?? autoMonthOf(t);

  Future<void> setMonthOverride(Tx t, DateTime? month) async {
    final m = month == null ? null : DateTime(month.year, month.month);
    final auto = autoMonthOf(t);
    t.monthOverride = (m == null || m == auto) ? null : m;
    await db.update('transactions', {'month_override': t.monthOverride == null ? null : ymd(t.monthOverride!)},
        where: 'id = ?', whereArgs: [t.id]);
    notifyListeners();
  }

  int monthTotal(DateTime month, {required bool expenses}) =>
      totals(month, expenses: expenses).fold(0, (s, c) => s + c.cents);

  // ---------------------------------------------------------------- écriture

  /// Le PDF est lu hors du fil de l'interface ; repli en direct si l'isolate échoue.
  Future<ParseResult> _parsePdf(List<int> bytes) async {
    try {
      return await compute(parseLclPdfBytes, bytes);
    } on ImportException {
      rethrow;
    } catch (_) {
      return parseLclPdfBytes(bytes);
    }
  }

  Future<ImportSummary> importBytes(List<int> bytes) async {
    final res = isPdf(bytes) ? await _parsePdf(bytes) : parseStatement(bytes);
    final locked = await _waitSyncLock();
    try {
      if (locked) await _loadAll(merge: false);
      return await ingest(res);
    } finally {
      if (locked) await releaseSyncLock();
    }
  }

  static bool _fromBank(String hash) => hash.startsWith(bankHashPrefix);

  /// Ajoute des opérations en ignorant les doublons :
  /// - même empreinte (réimport du même fichier / même synchro) ou opération supprimée à la main ;
  /// - même montant à ±3 jours d'une opération venue de l'autre source
  ///   (relevé importé d'un côté, synchro bancaire de l'autre) ;
  /// - opération bancaire déjà connue dont la banque a changé l'identifiant.
  /// Les rapprochements se font par écart croissant (même jour d'abord, puis ±1 j…), pour
  /// qu'un achat récurrent du même montant ne soit pas apparié au mauvais jour.
  Future<ImportSummary> ingest(ParseResult res) async {
    final existing = txs.map((t) => t.hash).toSet()
      ..addAll((await db.query('deleted')).map((m) => m['hash'] as String));
    final byAmount = <int, List<Tx>>{};
    for (final t in txs) {
      byAmount.putIfAbsent(t.amountCents, () => []).add(t);
    }
    final sorted = sortedRules;
    var dup = 0;
    final added = <Tx>[];
    final batchHashes = res.txs.map((p) => p.hash).toSet();
    final cover = res.coverFrom;

    final incoming = <ParsedTx>[];
    for (final ptx in res.txs) {
      if (!existing.add(ptx.hash)) {
        dup++;
        continue;
      }
      incoming.add(ptx);
    }

    final twinOf = <int>{}; // index dans incoming : doublon d'une opération de l'autre source
    final renameOf = <int, Tx>{}; // index dans incoming → opération bancaire connue à renommer
    final used = <int>{}; // ids des opérations existantes déjà appariées
    for (var gap = 0; gap <= 3; gap++) {
      for (var i = 0; i < incoming.length; i++) {
        if (twinOf.contains(i) || renameOf.containsKey(i)) continue;
        final ptx = incoming[i];
        final incomingBank = _fromBank(ptx.hash);
        final day = dateOnly(ptx.date);
        for (final t in byAmount[ptx.amountCents] ?? const <Tx>[]) {
          if (used.contains(t.id) || t.date.difference(day).inDays.abs() != gap) continue;
          if (_fromBank(t.hash) != incomingBank) {
            twinOf.add(i);
            used.add(t.id);
            break;
          }
          final idChanged = incomingBank &&
              cover != null &&
              gap <= 2 &&
              !batchHashes.contains(t.hash) &&
              !t.date.isBefore(cover) &&
              sameLabelRoot(t.label, ptx.label);
          if (idChanged) {
            renameOf[i] = t;
            used.add(t.id);
            break;
          }
        }
      }
    }

    await db.transaction((txn) async {
      for (var i = 0; i < incoming.length; i++) {
        final ptx = incoming[i];
        if (twinOf.contains(i)) {
          dup++;
          continue;
        }
        final same = renameOf[i];
        if (same != null) {
          // Nouveau format de libellé adopté : un futur achat identique ne passera pas pour un doublon.
          same.hash = ptx.hash;
          same.rawLabel = ptx.rawLabel;
          await txn.update('transactions', {'hash': ptx.hash, 'raw_label': ptx.rawLabel},
              where: 'id = ?', whereArgs: [same.id]);
          dup++;
          continue;
        }
        final catId = _autoCategory(ptx.rawLabel, ptx.amountCents < 0, sorted);
        final id = await txn.insert('transactions', {
          'hash': ptx.hash,
          'date': ymd(ptx.date),
          'amount_cents': ptx.amountCents,
          'label': ptx.label,
          'raw_label': ptx.rawLabel,
          'category_id': catId,
        }, conflictAlgorithm: ConflictAlgorithm.ignore);
        if (id <= 0) {
          // Déjà en base (ajoutée par la synchro en arrière-plan pendant que l'app était ouverte).
          dup++;
          continue;
        }
        added.add(Tx(
          id: id,
          hash: ptx.hash,
          date: dateOnly(ptx.date),
          amountCents: ptx.amountCents,
          label: ptx.label,
          rawLabel: ptx.rawLabel,
          categoryId: catId,
        ));
      }
    });
    txs.addAll(added);
    _reindex();

    var balanceUpdated = false;
    var bal = res.balanceCents;
    final bd = res.balanceDate;
    if (bal != null && bd != null && !res.balanceSigned && bal > 0) {
      // Solde sans signe : on garde celui qui prolonge le mieux le solde connu + les opérations.
      final expected = balanceAt(bd);
      if (expected != null && (expected + bal).abs() < (expected - bal).abs()) bal = -bal;
    }
    if (bal != null && bd != null && (anchorDate == null || !bd.isBefore(anchorDate!))) {
      await setAnchor(bal, bd, notify: false);
      balanceUpdated = true;
    }
    notifyListeners();
    return ImportSummary(added.length, dup, res.format, balanceUpdated);
  }

  Future<void> setCategory(Tx t, int categoryId) async {
    await db.update('transactions', {'category_id': categoryId, 'cat_manual': 1},
        where: 'id = ?', whereArgs: [t.id]);
    t.categoryId = categoryId;
    t.categoryManual = true;
    notifyListeners();
  }

  /// Crée une règle (prioritaire sur celles par défaut) et l'applique aux opérations
  /// non modifiées à la main. Renvoie le nombre d'opérations recatégorisées.
  Future<int> addRuleAndApply(String keyword, int categoryId) async {
    final k = normalize(keyword);
    if (k.isEmpty) return 0;
    final id = await db.insert('rules', {'keyword': k, 'category_id': categoryId, 'priority': userRulePriority});
    final rule = Rule(id: id, keyword: k, categoryId: categoryId, priority: userRulePriority);
    rules.add(rule);
    final kind = kindOf(categoryId);
    final targets = txs
        .where((t) =>
            !t.categoryManual &&
            t.categoryId != categoryId &&
            !(t.isExpense && kind == 'income') &&
            !(!t.isExpense && kind == 'expense') &&
            rule.matches(normalize(t.rawLabel)))
        .toList();
    await db.transaction((txn) async {
      for (final t in targets) {
        await txn.update('transactions', {'category_id': categoryId}, where: 'id = ?', whereArgs: [t.id]);
      }
    });
    for (final t in targets) {
      t.categoryId = categoryId;
    }
    notifyListeners();
    return targets.length;
  }

  Future<void> deleteRule(Rule r) async {
    await db.delete('rules', where: 'id = ?', whereArgs: [r.id]);
    rules.removeWhere((x) => x.id == r.id);
    notifyListeners();
  }

  Future<void> setExcluded(Tx t, bool excluded) async {
    await db.update('transactions', {'excluded': excluded ? 1 : 0}, where: 'id = ?', whereArgs: [t.id]);
    t.excluded = excluded;
    notifyListeners();
  }

  /// Sans notification : appelé pendant la saisie.
  Future<void> setNote(Tx t, String note) async {
    t.note = note;
    await db.update('transactions', {'note': note}, where: 'id = ?', whereArgs: [t.id]);
  }

  Future<void> addLink(Tx expense, Tx income, int cents) async {
    final id = await db.insert('links', {'expense_id': expense.id, 'income_id': income.id, 'amount_cents': cents});
    links.add(Link(id: id, expenseId: expense.id, incomeId: income.id, amountCents: cents));
    _reindex();
    notifyListeners();
  }

  Future<void> removeLink(Link l) async {
    await db.delete('links', where: 'id = ?', whereArgs: [l.id]);
    links.removeWhere((x) => x.id == l.id);
    _reindex();
    notifyListeners();
  }

  static String _pairKey(Tx a, Tx b) => a.id < b.id ? '${a.id}-${b.id}' : '${b.id}-${a.id}';

  /// Doublons possibles : même montant à 2 jours d'écart au plus, et soit le même libellé,
  /// soit des sources différentes (relevé importé d'un côté, synchro bancaire de l'autre).
  /// (Deux achats identiques le même jour sont possibles : c'est à l'utilisateur de trancher.)
  List<(Tx, Tx)> suspectedDuplicates() {
    final byAmount = <int, List<Tx>>{};
    for (final t in txs) {
      byAmount.putIfAbsent(t.amountCents, () => []).add(t);
    }
    final out = <(Tx, Tx)>[];
    final used = <int>{};
    for (final group in byAmount.values) {
      if (group.length < 2) continue;
      group.sort((a, b) => a.date.compareTo(b.date));
      for (var i = 0; i < group.length; i++) {
        final a = group[i];
        if (used.contains(a.id)) continue;
        for (var j = i + 1; j < group.length; j++) {
          final b = group[j];
          if (b.date.difference(a.date).inDays > 2) break;
          if (used.contains(b.id) || _dupIgnored.contains(_pairKey(a, b))) continue;
          if (_bankListsBoth(a, b)) continue; // la banque les liste séparément : deux vrais achats
          final sameLabel = sameLabelRoot(a.label, b.label);
          final otherSource = _fromBank(a.hash) != _fromBank(b.hash);
          if (!sameLabel && !otherSource) continue;
          out.add((a, b));
          used
            ..add(a.id)
            ..add(b.id);
          break;
        }
      }
    }
    out.sort((x, y) => y.$1.date.compareTo(x.$1.date));
    return out;
  }

  /// Fusionne automatiquement les doublons sûrs : la même opération bancaire reçue deux fois sous
  /// deux écritures différentes (« Amazon Payments » / « Amazon Payments 19/10/26 Cblm… »).
  /// Conditions : deux opérations venues de la synchro bancaire, même montant, à 3 jours au plus,
  /// même libellé de base, libellé brut différent, et soit le même jour, soit l'une des deux n'est
  /// plus listée par la banque sur une période qu'elle couvre (ancienne écriture périmée).
  /// Jamais entre un relevé importé et la synchro (rapprochés à l'import), ni pour deux opérations
  /// que la banque liste séparément (deux vrais achats).
  Future<int> autoMergeDuplicates({bool notify = true}) async {
    final byAmount = <int, List<Tx>>{};
    for (final t in txs) {
      if (_fromBank(t.hash)) byAmount.putIfAbsent(t.amountCents, () => []).add(t);
    }
    final used = <int>{};

    // 1. La même opération envoyée deux fois par la banque (LCL) : une écriture détaillée avec sa
    //    référence, et un extrait sans référence (« CB DR ACHAT 2 12/11/26 » dans « CARTE ANNUL./REGUL.
    //    0918915 CB DR ACHAT 2 12/11/26 CREDIT … »). Même quand la banque liste les deux.
    final twins = <(Tx, Tx)>[];
    for (final group in byAmount.values) {
      if (group.length < 2) continue;
      final withRef = group.where((t) => hasBankRef(t.hash)).toList()..sort((a, b) => a.date.compareTo(b.date));
      final noRef = group.where((t) => !hasBankRef(t.hash)).toList();
      if (withRef.isEmpty || noRef.isEmpty) continue;
      for (final a in withRef) {
        Tx? best;
        var bestGap = 1 << 30;
        for (final b in noRef) {
          if (used.contains(b.id) || _dupIgnored.contains(_pairKey(a, b)) || !isBankTwin(a, b)) continue;
          final gap = a.date.difference(b.date).inDays.abs();
          if (gap < bestGap) {
            best = b;
            bestGap = gap;
          }
        }
        if (best != null) {
          twins.add((a, best));
          used
            ..add(a.id)
            ..add(best.id);
        }
      }
    }
    for (final (keep, drop) in twins) {
      await _mergeInto(keep, drop, twin: true);
    }

    // 2. Écritures périmées (même libellé de base, la banque n'en liste plus qu'une).
    final pairs = <(Tx, Tx)>[];
    for (final group in byAmount.values) {
      if (group.length < 2) continue;
      group.sort((a, b) => a.date.compareTo(b.date));
      for (var i = 0; i < group.length; i++) {
        final a = group[i];
        if (used.contains(a.id)) continue;
        for (var j = i + 1; j < group.length; j++) {
          final b = group[j];
          final gap = b.date.difference(a.date).inDays;
          if (gap > 3) break;
          if (used.contains(b.id) || _dupIgnored.contains(_pairKey(a, b))) continue;
          if (normalize(a.rawLabel) == normalize(b.rawLabel)) continue;
          if (_bankListsBoth(a, b)) continue;
          if (!sameLabelRoot(a.label, b.label) && !sameLabelRoot(a.rawLabel, b.rawLabel)) continue;
          if (gap != 0 && !_isStale(a) && !_isStale(b)) continue;
          pairs.add((a, b));
          used
            ..add(a.id)
            ..add(b.id);
          break;
        }
      }
    }
    for (final (a, b) in pairs) {
      final aStale = _isStale(a), bStale = _isStale(b);
      if (aStale != bStale) {
        await _mergeInto(aStale ? b : a, aStale ? a : b); // on garde l'écriture que la banque liste encore
      } else {
        await resolveDuplicate(a, b, notify: false);
      }
    }
    final merged = twins.length + pairs.length;
    _mergedSinceNotice += merged;
    if (merged > 0 && notify) notifyListeners();
    return merged;
  }

  int _mergedSinceNotice = 0;

  /// « 6 doublons fusionnés » s'il y en a eu depuis le dernier message, puis remis à zéro.
  String? takeMergeNotice() {
    final n = _mergedSinceNotice;
    _mergedSinceNotice = 0;
    if (n == 0) return null;
    return n == 1 ? '1 doublon fusionné' : '$n doublons fusionnés';
  }

  /// Opération bancaire que la dernière synchro aurait dû renvoyer (dans sa période) mais n'a pas renvoyée.
  bool _isStale(Tx t) {
    final cover = _lastCover;
    return cover != null && _fromBank(t.hash) && !t.date.isBefore(cover) && !_lastSeen.contains(t.hash);
  }

  bool _bankListsBoth(Tx a, Tx b) {
    final cover = _lastCover;
    if (cover == null || !_fromBank(a.hash) || !_fromBank(b.hash)) return false;
    if (a.date.isBefore(cover) || b.date.isBefore(cover)) return false;
    return _lastSeen.contains(a.hash) && _lastSeen.contains(b.hash);
  }

  Future<void> ignoreDuplicate(Tx a, Tx b) async {
    _dupIgnored.add(_pairKey(a, b));
    await _setSetting('dup_ignored', _dupIgnored.join(','));
    notifyListeners();
  }

  /// Supprime l'exemplaire en trop en gardant celui qui porte le plus d'informations
  /// (catégorie choisie à la main, note, remboursements liés) ; rien de ce que l'utilisateur
  /// a saisi n'est perdu : c'est reporté sur l'exemplaire gardé.
  Future<void> resolveDuplicate(Tx a, Tx b, {bool notify = true}) async {
    int score(Tx t) =>
        (t.categoryManual ? 4 : 0) + (t.note.isNotEmpty ? 2 : 0) + (linksOf(t).isNotEmpty ? 8 : 0) + (t.monthOverride != null ? 1 : 0);
    final keep = score(a) >= score(b) ? a : b;
    await _mergeInto(keep, identical(keep, a) ? b : a, notify: notify);
  }

  /// Reporte sur [keep] ce que l'utilisateur a saisi sur [drop], puis supprime [drop].
  Future<void> _mergeInto(Tx keep, Tx drop, {bool notify = false, bool twin = false}) async {
    final changes = <String, Object?>{};
    // Le libellé le plus court (sans date ni référence) est gardé pour l'affichage.
    final contained = twin && normalize(keep.label).contains(normalize(drop.label));
    if (drop.label.length < keep.label.length && (contained || sameLabelRoot(drop.label, keep.label))) {
      keep.label = drop.label;
      changes['label'] = keep.label;
    }
    if (drop.categoryManual && !keep.categoryManual) {
      keep.categoryId = drop.categoryId;
      keep.categoryManual = true;
      changes['category_id'] = keep.categoryId;
      changes['cat_manual'] = 1;
    }
    if (drop.note.isNotEmpty && keep.note.isEmpty) {
      keep.note = drop.note;
      changes['note'] = keep.note;
    }
    if (drop.monthOverride != null && keep.monthOverride == null) {
      keep.monthOverride = drop.monthOverride;
      changes['month_override'] = ymd(keep.monthOverride!);
    }
    if (drop.excluded && !keep.excluded) {
      keep.excluded = true;
      changes['excluded'] = 1;
    }
    if (changes.isNotEmpty) {
      await db.update('transactions', changes, where: 'id = ?', whereArgs: [keep.id]);
    }
    // Remboursements liés : rattachés à l'exemplaire gardé.
    final col = drop.isExpense ? 'expense_id' : 'income_id';
    await db.update('links', {col: keep.id}, where: '$col = ?', whereArgs: [drop.id]);
    for (var i = 0; i < links.length; i++) {
      final l = links[i];
      if (drop.isExpense && l.expenseId == drop.id) {
        links[i] = Link(id: l.id, expenseId: keep.id, incomeId: l.incomeId, amountCents: l.amountCents);
      } else if (!drop.isExpense && l.incomeId == drop.id) {
        links[i] = Link(id: l.id, expenseId: l.expenseId, incomeId: keep.id, amountCents: l.amountCents);
      }
    }
    await deleteTx(drop, notify: notify);
  }

  Future<void> deleteTx(Tx t, {bool notify = true}) async {
    await db.insert('deleted', {'hash': t.hash}, conflictAlgorithm: ConflictAlgorithm.ignore);
    await db.delete('links', where: 'expense_id = ? OR income_id = ?', whereArgs: [t.id, t.id]);
    await db.delete('transactions', where: 'id = ?', whereArgs: [t.id]);
    links.removeWhere((l) => l.expenseId == t.id || l.incomeId == t.id);
    txs.removeWhere((x) => x.id == t.id);
    _reindex();
    if (notify) notifyListeners();
  }

  Future<void> setSalaryShift(bool on, {int? day}) async {
    salaryShift = on;
    if (day != null) salaryShiftDay = day;
    await _setSetting('salary_shift', on ? '1' : '0');
    await _setSetting('salary_shift_day', '$salaryShiftDay');
    notifyListeners();
  }

  Future<void> setDailyNotif(bool on, {int? hour}) async {
    dailyNotif = on;
    if (hour != null) dailyNotifHour = hour;
    await _setSetting('daily_notif', on ? '1' : '0');
    await _setSetting('daily_notif_hour', '$dailyNotifHour');
    notifyListeners();
  }

  Future<void> setLastNotifiedBalance(int cents) async {
    lastNotifiedBalance = cents;
    await _setSetting('notif_last_balance', '$cents');
  }

  Future<void> markNotifiedToday() async {
    lastNotifiedDay = dateOnly(DateTime.now());
    await _setSetting('notif_last_day', ymd(lastNotifiedDay!));
  }

  /// Journal minimal des exécutions en arrière-plan (affiché dans Réglages pour le diagnostic).
  Future<void> logBackground(String result) async {
    bgLastRun = DateTime.now();
    bgLastResult = result;
    await _setSetting('bg_last_run', bgLastRun!.toIso8601String());
    await _setSetting('bg_last_result', result);
    notifyListeners();
  }

  /// Relit les réglages écrits par la tâche de fond (autre isolate) quand l'app revient au premier plan.
  Future<void> reloadBackgroundState() async {
    if (_db == null) return;
    final rows = await db.query('settings', where: 'key IN (?, ?, ?, ?)',
        whereArgs: ['bg_last_run', 'bg_last_result', 'notif_last_day', 'notif_last_balance']);
    final s = {for (final m in rows) m['key'] as String: m['value'] as String};
    bgLastRun = DateTime.tryParse(s['bg_last_run'] ?? '');
    bgLastResult = s['bg_last_result'];
    lastNotifiedDay = DateTime.tryParse(s['notif_last_day'] ?? '');
    lastNotifiedBalance = int.tryParse(s['notif_last_balance'] ?? '');
    notifyListeners();
  }

  Future<void> setThemeMode(String mode) async {
    themeMode = mode;
    await _setSetting('theme_mode', mode == 'system' ? null : mode);
    notifyListeners();
  }

  Future<void> setBudget(int? cents) async {
    budgetCents = cents;
    await _setSetting('budget_cents', cents?.toString());
    notifyListeners();
  }

  Future<void> setAnchor(int cents, DateTime date, {bool notify = true}) async {
    anchorBalanceCents = cents;
    _anchorIncludesPending = false;
    await _setSetting('anchor_incl_pending', '0');
    anchorDate = dateOnly(date);
    await _setSetting('anchor_balance_cents', '$cents');
    await _setSetting('anchor_date', ymd(anchorDate!));
    if (notify) notifyListeners();
  }

  /// Crée une catégorie principale ([parentId] null) ou une sous-catégorie.
  Future<int> addCategory(String name, String icon, int color, {int? parentId}) async {
    final parent = parentId == null ? null : categories[parentId];
    final kind = parent?.kind ?? 'both';
    final sort = parent == null ? 100 : childrenOf(parent.id).length;
    final id = await db.insert('categories', {
      'name': name, 'icon': icon, 'color': parent?.color ?? color, 'kind': kind, 'parent_id': parentId,
      'grp': parent == null ? grpImprevu : null, 'sort': sort,
    });
    categories[id] = Category(
      id: id, name: name, icon: icon, color: parent?.color ?? color, kind: kind, parentId: parentId,
      grp: parent == null ? grpImprevu : null, sortOrder: sort,
    );
    notifyListeners();
    return id;
  }

  Future<void> clearTransactions() async {
    await db.delete('deleted');
    await db.delete('links');
    await db.delete('transactions');
    await _setSetting('anchor_balance_cents', null);
    await _setSetting('anchor_date', null);
    links.clear();
    txs.clear();
    anchorBalanceCents = null;
    anchorDate = null;
    _reindex();
    notifyListeners();
  }

  // ---------------------------------------------------------------- synchro bancaire

  bool get hasBankApp => ebAppId != null && _ebKey != null;
  bool get bankConnected => hasBankApp && _ebSessionId != null && _ebAccountUid != null;
  bool get bankExpired => bankConnected && ebValidUntil != null && ebValidUntil!.isBefore(DateTime.now());

  EbClient get bankClient {
    if (!hasBankApp) throw const EbException('Configure d\'abord ton application Enable Banking.');
    return EbClient(ebAppId!, _ebKey!);
  }

  Future<void> setBankApp(String appId, String pem) async {
    EbClient.validateKey(pem);
    ebAppId = appId.trim();
    _ebKey = pem;
    await _setSetting('eb_app_id', ebAppId);
    await _saveSecret('eb_key', pem);
    notifyListeners();
  }

  bool get bankAuthPending => _pendingState != null;

  /// Démarre l'autorisation et renvoie l'URL à ouvrir.
  Future<String> beginBankAuth({
    required String aspsp,
    required String country,
    required DateTime validUntil,
    required String redirectUrl,
  }) async {
    final state = '${DateTime.now().microsecondsSinceEpoch}';
    final url = await bankClient.startAuth(
      aspspName: aspsp,
      country: country,
      validUntil: validUntil,
      redirectUrl: redirectUrl,
      state: state,
    );
    _pendingState = state;
    _pendingAspsp = aspsp;
    _pendingValidUntil = validUntil;
    await _setSetting('eb_pending_state', state);
    await _setSetting('eb_pending_aspsp', aspsp);
    await _setSetting('eb_pending_valid_until', validUntil.toIso8601String());
    notifyListeners();
    return url;
  }

  Future<void> cancelBankAuth() async {
    _pendingState = null;
    _pendingAspsp = null;
    _pendingValidUntil = null;
    for (final k in ['eb_pending_state', 'eb_pending_aspsp', 'eb_pending_valid_until']) {
      await _setSetting(k, null);
    }
    notifyListeners();
  }

  static String accountLabel(Map<String, dynamic> a) {
    final name = (a['name'] ?? a['product'] ?? 'Compte').toString();
    final id = a['account_id'];
    final iban = id is Map ? id['iban']?.toString() : null;
    return iban != null && iban.length > 4 ? '$name ·•${iban.substring(iban.length - 4)}' : name;
  }

  /// Termine la connexion à partir du lien de retour de la banque (…?code=…&state=…),
  /// puis lance la première synchro. Renvoie null si ce lien a déjà été traité.
  Future<ImportSummary?> completeBankAuth(Uri link) async {
    final code = link.queryParameters['code'];
    if (code == null) {
      final err = link.queryParameters['error_description'] ?? link.queryParameters['error'] ?? 'connexion annulée';
      await cancelBankAuth();
      throw EbException('La banque n\'a pas autorisé l\'accès ($err).');
    }
    if (code == _lastAuthCode || bankCompleting) return null;
    if (_pendingState == null) {
      throw const EbException('Aucune connexion bancaire n\'est en cours. Lance « Connecter ma banque » depuis Pécule.');
    }
    final st = link.queryParameters['state'];
    if (st != null && st != _pendingState) {
      throw const EbException('Ce lien de retour ne correspond pas à la dernière connexion. Relance « Connecter ma banque ».');
    }
    _lastAuthCode = code;
    bankCompleting = true;
    notifyListeners();
    try {
      final s = await bankClient.createSession(code);
      final accounts = s['accounts'] is List
          ? (s['accounts'] as List).whereType<Map<String, dynamic>>().toList()
          : <Map<String, dynamic>>[];
      if (accounts.isEmpty) throw const EbException('La banque n\'a partagé aucun compte.');
      final account = accounts.first;
      final access = s['access'];
      final until = access is Map ? DateTime.tryParse('${access['valid_until']}') : null;
      await saveBankSession(
        sessionId: '${s['session_id']}',
        accountUid: '${account['uid']}',
        accountName: accountLabel(account),
        aspsp: _pendingAspsp ?? ebAspsp ?? 'Banque',
        validUntil: until ?? _pendingValidUntil,
      );
      await cancelBankAuth();
      ebLastSync = null; // nouvelle session : on reprend l'historique complet
      await _setSetting('eb_last_sync', null);
    } finally {
      bankCompleting = false;
      notifyListeners();
    }
    return syncBank();
  }

  /// Enregistre la session créée après l'autorisation à la banque.
  Future<void> saveBankSession({
    required String sessionId,
    required String accountUid,
    required String accountName,
    required String aspsp,
    DateTime? validUntil,
  }) async {
    _ebSessionId = sessionId;
    _ebAccountUid = accountUid;
    ebAccountName = accountName;
    ebAspsp = aspsp;
    ebValidUntil = validUntil;
    await _saveSecret('eb_session_id', sessionId);
    await _setSetting('eb_account_uid', accountUid);
    await _setSetting('eb_account_name', accountName);
    await _setSetting('eb_aspsp', aspsp);
    await _setSetting('eb_valid_until', validUntil?.toIso8601String());
    notifyListeners();
  }

  Future<void> disconnectBank({bool forgetApp = false}) async {
    final id = _ebSessionId;
    if (id != null && hasBankApp) {
      try {
        await bankClient.deleteSession(id);
      } catch (_) {
        // déjà expirée côté banque : rien à faire
      }
    }
    _ebSessionId = null;
    _ebAccountUid = null;
    ebAccountName = null;
    ebValidUntil = null;
    await _saveSecret('eb_session_id', null);
    for (final k in ['eb_account_uid', 'eb_account_name', 'eb_valid_until']) {
      await _setSetting(k, null);
    }
    if (forgetApp) {
      ebAppId = null;
      _ebKey = null;
      ebLastSync = null;
      await _saveSecret('eb_key', null);
      for (final k in ['eb_app_id', 'eb_last_sync']) {
        await _setSetting(k, null);
      }
    }
    notifyListeners();
  }

  /// Récupère les opérations comptabilisées depuis la dernière synchro (1 an la première fois).
  /// Protégée par le verrou partagé : l'app et la tâche du matin ne synchronisent jamais en même temps,
  /// et les données sont relues depuis la base juste avant (l'autre isolate a pu écrire entre-temps).
  Future<ImportSummary> syncBank() async {
    if (!bankConnected) throw const EbException('Aucune banque connectée.');
    if (syncing) return const ImportSummary(0, 0, 'Banque', false);
    syncing = true;
    notifyListeners();
    var locked = false;
    try {
      locked = await _waitSyncLock();
      if (!locked) {
        throw const EbException('Une synchronisation est déjà en cours. Réessaie dans un instant.', status: 409);
      }
      await _loadAll(merge: false);
      if (!bankConnected) throw const EbException('Aucune banque connectée.');
      final client = bankClient;
      final uid = _ebAccountUid!;
      final now = DateTime.now();
      final last = ebLastSync;
      List<Map<String, dynamic>> raw;
      DateTime from;
      if (last == null) {
        try {
          from = now.subtract(const Duration(days: 365));
          raw = await client.transactions(uid, from);
        } on EbException catch (e) {
          // Seulement si la banque refuse un an d'historique (pas sur une coupure réseau).
          if (e.needsReconnect || e.isNetwork) rethrow;
          from = now.subtract(const Duration(days: 89));
          raw = await client.transactions(uid, from);
        }
      } else {
        from = last.subtract(const Duration(days: 10));
        raw = await client.transactions(uid, from);
      }
      final occ = <String, int>{};
      final parsed = [for (final j in raw) mapEbTransaction(j, occ)].whereType<ParsedTx>().toList();
      final pendingOcc = <String, int>{};
      final pendingTx = dropBookedPending(
        parsed,
        [
          for (final j in raw)
            if (isEbPending(j)) mapEbTransaction(j, pendingOcc, includePending: true),
        ].whereType<ParsedTx>().toList(),
      );
      (int, DateTime, bool, bool)? balance;
      try {
        balance = pickBalance(await client.balances(uid));
      } on EbException {
        balance = null;
      }
      final res = ParseResult(parsed, 'Banque',
          balanceCents: balance?.$1, balanceDate: balance?.$2, balanceSigned: balance?.$3 ?? true, coverFrom: dateOnly(from));
      return await applyBankSync(res, pendingTx, balanceBooked: balance?.$4, syncedAt: now);
    } finally {
      if (locked) await releaseSyncLock();
      syncing = false;
      notifyListeners();
    }
  }

  /// Enregistre le résultat d'une synchro (séparé des appels réseau pour pouvoir le tester).
  Future<ImportSummary> applyBankSync(ParseResult res, List<ParsedTx> pendingTx,
      {bool? balanceBooked, DateTime? syncedAt}) async {
    await _savePending(pendingTx);
    _lastSeen = res.txs.map((p) => p.hash).toSet();
    _lastCover = res.coverFrom;
    await _setSetting('last_seen', _lastSeen.join('\n'));
    await _setSetting('last_cover', _lastCover == null ? null : ymd(_lastCover!));
    final summary = await ingest(res);
    await autoMergeDuplicates(notify: false);
    if (balanceBooked != null && summary.balanceUpdated) {
      _anchorIncludesPending = !balanceBooked;
      await _setSetting('anchor_incl_pending', _anchorIncludesPending ? '1' : '0');
    }
    final at = syncedAt ?? DateTime.now();
    ebLastSync = at;
    await _setSetting('eb_last_sync', at.toIso8601String());
    return summary;
  }

  // ---------------------------------------------------------------- sauvegarde

  static const List<String> _exportTables = ['categories', 'rules', 'transactions', 'links', 'deleted'];

  /// Toutes les données de l'app en JSON, sans aucun secret bancaire.
  Future<String> exportJson() async {
    final out = <String, dynamic>{
      'app': 'pecule',
      'format': exportFormatVersion,
      'exported_at': DateTime.now().toIso8601String(),
    };
    for (final t in _exportTables) {
      out[t] = await db.query(t);
    }
    final settings = await db.query('settings');
    out['settings'] = [
      for (final m in settings)
        if (!_privateSettings.contains(m['key'])) m,
    ];
    return const JsonEncoder.withIndent(' ').convert(out);
  }

  Future<void> markExported() async {
    lastExport = DateTime.now();
    await _setSetting('last_export', lastExport!.toIso8601String());
    notifyListeners();
  }

  /// Remplace toutes les données par celles d'une sauvegarde. Les secrets bancaires
  /// (clé et session) ne font pas partie de la sauvegarde : ceux du téléphone sont gardés.
  /// Renvoie le nombre d'opérations restaurées.
  Future<int> importJson(String json) async {
    final Map<String, dynamic> data;
    try {
      data = jsonDecode(json) as Map<String, dynamic>;
    } catch (_) {
      throw const ImportException('Ce fichier n\'est pas une sauvegarde Pécule.');
    }
    if (data['app'] != 'pecule' || data['transactions'] is! List) {
      throw const ImportException('Ce fichier n\'est pas une sauvegarde Pécule.');
    }
    final format = data['format'];
    if (format is! int || format > exportFormatVersion) {
      throw const ImportException('Cette sauvegarde vient d\'une version plus récente de Pécule : mets l\'app à jour.');
    }
    List<Map<String, Object?>> rows(String key) => [
          for (final r in (data[key] as List? ?? const []))
            if (r is Map) {for (final e in r.entries) '${e.key}': e.value as Object?},
        ];
    await db.transaction((txn) async {
      for (final t in _exportTables) {
        await txn.delete(t);
      }
      await txn.delete('settings', where: 'key NOT IN (${_privateSettings.map((_) => '?').join(',')})',
          whereArgs: _privateSettings.toList());
      for (final t in _exportTables) {
        for (final r in rows(t)) {
          await txn.insert(t, r, conflictAlgorithm: ConflictAlgorithm.replace);
        }
      }
      for (final r in rows('settings')) {
        if (_privateSettings.contains(r['key'])) continue;
        await txn.insert('settings', r, conflictAlgorithm: ConflictAlgorithm.replace);
      }
    });
    await _loadAll(merge: false);
    notifyListeners();
    return txs.length;
  }
}

final RegExp _contentHash = RegExp(r'^eb\|\d{4}-\d{2}-\d{2}\|');

/// Opération de la synchro qui porte une référence de la banque (et pas une empreinte calculée
/// faute de référence : « eb|2026-11-13|490|… »).
bool hasBankRef(String hash) => hash.startsWith(bankHashPrefix) && !_contentHash.hasMatch(hash);

String _squash(String s) => normalize(s);

/// [noRef] est le doublon sans référence de [withRef] : même montant, 3 jours d'écart au plus, et son
/// libellé brut figure tel quel dans celui de [withRef] (qui contient la date de la carte, le marchand…).
bool isBankTwin(Tx withRef, Tx noRef) {
  if (!hasBankRef(withRef.hash) || !noRef.hash.startsWith(bankHashPrefix) || hasBankRef(noRef.hash)) return false;
  if (withRef.amountCents != noRef.amountCents) return false;
  if (withRef.date.difference(noRef.date).inDays.abs() > 3) return false;
  final part = _squash(noRef.rawLabel);
  return part.length >= 6 && _squash(withRef.rawLabel).contains(part);
}

/// Fichier de sauvegarde Pécule (export JSON), à distinguer d'un relevé bancaire.
bool isPeculeBackup(List<int> bytes) {
  final head = utf8.decode(bytes.take(600).toList(), allowMalformed: true).trimLeft();
  return head.startsWith('{') && RegExp(r'"app"\s*:\s*"pecule"').hasMatch(head);
}

/// Retire des opérations en attente celles que la même réponse liste déjà comme comptabilisées.
List<ParsedTx> dropBookedPending(List<ParsedTx> booked, List<ParsedTx> pending) {
  final pool = [...booked];
  final out = <ParsedTx>[];
  for (final p in pending) {
    final i = pool.indexWhere((b) => b.amountCents == p.amountCents && b.date.difference(p.date).inDays.abs() <= 3);
    if (i < 0) {
      out.add(p);
    } else {
      pool.removeAt(i);
    }
  }
  return out;
}

final Store store = Store();
