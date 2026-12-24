import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';

import '../importer.dart';
import '../text_utils.dart';
import '../store.dart';
import 'widgets.dart';

String _plural(int n, String word) => '$n $word${n > 1 ? 's' : ''}';

/// Import d'un ou plusieurs fichiers (relevés PDF LCL, CSV ou OFX).
Future<void> runImport(BuildContext context) async {
  final res = await FilePicker.platform.pickFiles(type: FileType.any, withData: true, allowMultiple: true);
  if (res == null || res.files.isEmpty || !context.mounted) return;

  // Une sauvegarde Pécule choisie ici par erreur : on propose de la restaurer.
  for (final f in res.files) {
    final bytes = await _bytesOf(f);
    if (bytes != null && isPeculeBackup(bytes)) {
      if (context.mounted) await _restoreBytes(context, bytes);
      return;
    }
  }
  if (!context.mounted) return;

  var added = 0, duplicates = 0;
  var balanceUpdated = false;
  final errors = <String>[];

  // Petit indicateur pendant la lecture (un relevé PDF peut prendre une seconde).
  showDialog<void>(
    context: context,
    barrierDismissible: false,
    builder: (_) => const Center(child: CircularProgressIndicator()),
  );
  for (final f in res.files) {
    try {
      final bytes = await _bytesOf(f);
      if (bytes == null) throw const ImportException('fichier illisible');
      final r = await store.importBytes(bytes);
      added += r.added;
      duplicates += r.duplicates;
      balanceUpdated |= r.balanceUpdated;
    } on ImportException catch (e) {
      errors.add('${f.name} : ${e.message}');
    } catch (e) {
      errors.add('${f.name} : erreur inattendue ($e)');
    }
  }
  if (!context.mounted) return;
  Navigator.of(context, rootNavigator: true).pop();

  final ok = res.files.length - errors.length;
  final lines = <String>[
    if (ok > 0) '${_plural(added, 'nouvelle opération')} importée${added > 1 ? 's' : ''}.',
    if (duplicates > 0) '${_plural(duplicates, 'opération')} déjà présente${duplicates > 1 ? 's' : ''}, ignorée${duplicates > 1 ? 's' : ''}.',
    if (balanceUpdated) 'Solde du compte mis à jour depuis le relevé.',
    if (errors.isNotEmpty) ...['', ...errors],
  ];
  await showDialog<void>(
    context: context,
    builder: (ctx) => AlertDialog(
      title: Text(errors.isEmpty ? 'Import terminé' : (ok > 0 ? 'Import partiel' : 'Import impossible')),
      content: SingleChildScrollView(child: Text(lines.join('\n'))),
      actions: [FilledButton(onPressed: () => Navigator.pop(ctx), child: const Text('OK'))],
    ),
  );
  if (!context.mounted) return;
  if (store.anchorBalanceCents == null && store.txs.isNotEmpty) {
    await editBalance(context);
  }
}

Future<void> editBalance(BuildContext context) async {
  final v = await showAmountDialog(
    context,
    title: 'Solde actuel du compte',
    initialCents: store.currentBalance,
    helper: 'Le solde affiché par ta banque aujourd\'hui. Il sert à calculer l\'évolution jour par jour.',
    allowNegativeOrZero: true,
  );
  if (v == null) return;
  await store.setAnchor(v, DateTime.now());
}

Future<void> editBudget(BuildContext context) async {
  final v = await showAmountDialog(
    context,
    title: 'Budget mensuel',
    initialCents: store.budgetCents,
    helper: 'Plafond de sorties par mois (après remboursements).',
  );
  if (v == null) return;
  await store.setBudget(v);
}

/// Exporte toutes les données dans un fichier JSON choisi par l'utilisateur (sans les secrets bancaires).
Future<void> runExport(BuildContext context) async {
  try {
    final json = await store.exportJson();
    final path = await FilePicker.platform.saveFile(
      dialogTitle: 'Enregistrer la sauvegarde',
      fileName: 'pecule-sauvegarde-${ymd(DateTime.now())}.json',
      bytes: Uint8List.fromList(utf8.encode(json)),
    );
    if (path == null) return; // annulé
    await store.markExported();
    if (context.mounted) {
      toast(context, 'Sauvegarde enregistrée (${store.txs.length} opérations).');
    }
  } catch (e) {
    if (context.mounted) toast(context, 'Export impossible : $e');
  }
}

Future<List<int>?> _bytesOf(PlatformFile f) async {
  if (f.bytes != null) return f.bytes;
  if (f.path != null) return File(f.path!).readAsBytes();
  return null;
}

/// Restaure une sauvegarde JSON : remplace toutes les données (après confirmation s'il y en a).
Future<void> runRestore(BuildContext context) async {
  final res = await FilePicker.platform.pickFiles(type: FileType.any, withData: true);
  if (res == null || res.files.isEmpty || !context.mounted) return;
  final bytes = await _bytesOf(res.files.first);
  if (bytes == null || !context.mounted) return;
  await _restoreBytes(context, bytes);
}

Future<void> _restoreBytes(BuildContext context, List<int> bytes) async {
  if (store.txs.isNotEmpty) {
    final ok = await confirmDialog(
      context,
      'Restaurer cette sauvegarde ?',
      'Toutes les données actuelles de Pécule (opérations, catégories, règles, remboursements liés) '
          'seront remplacées par celles du fichier. Ta clé et ta connexion bancaires ne changent pas.',
      ok: 'Restaurer',
    );
    if (!ok || !context.mounted) return;
  }
  try {
    final n = await store.importJson(utf8.decode(bytes, allowMalformed: true));
    if (context.mounted) toast(context, 'Sauvegarde restaurée : $n opérations.');
  } on ImportException catch (e) {
    if (context.mounted) toast(context, e.message);
  } catch (e) {
    if (context.mounted) toast(context, 'Restauration impossible : $e');
  }
}
