import 'package:flutter/material.dart';
import 'package:intl/intl.dart';

import '../../format.dart';
import '../../store.dart';
import '../import_flow.dart';
import '../theme.dart';
import '../widgets.dart';
import 'analysis.dart' show ParentCategoryScreen;
import 'bank_sync.dart';
import 'duplicates.dart';
import 'tx_sheet.dart';

/// Écran principal : le solde imprimé sur un billet, le mois par catégories, puis les jours en talons.
class ActivitiesScreen extends StatelessWidget {
  const ActivitiesScreen({super.key});

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: store,
      builder: (context, _) {
        final days = store.days();
        final dupCount = store.suspectedDuplicates().length;
        final canSync = store.bankConnected && !store.bankExpired;

        // En-tête puis jours, avec un titre à chaque changement de mois.
        final items = <Object>[
          const _Banknote(),
          if (dupCount > 0) _DuplicatesBanner(count: dupCount),
          if (store.pending.isNotEmpty) const _PendingCard(),
          const _MonthSection(),
        ];
        final now = DateTime.now();
        int? lastMonth;
        for (final d in days) {
          final key = d.day.year * 12 + d.day.month;
          if (key != lastMonth) {
            final current = d.day.year == now.year && d.day.month == now.month;
            items.add(SectionTitle(current ? 'Derniers jours' : monthTitle(d.day)));
            lastMonth = key;
          }
          items.add(d);
        }

        return Scaffold(
          appBar: AppBar(
            title: const Text('Pécule'),
            actions: [
              if (canSync)
                RoundIconButton(
                  icon: Icons.sync_rounded,
                  tooltip: 'Synchroniser avec la banque',
                  onPressed: store.syncing ? null : () => runBankSync(context),
                  child: SpinningIcon(Icons.sync_rounded, spinning: store.syncing),
                ),
              RoundIconButton(
                icon: Icons.add_rounded,
                tooltip: 'Importer un relevé',
                onPressed: () => runImport(context),
              ),
              const SizedBox(width: 8),
            ],
          ),
          body: days.isEmpty
              ? EmptyState(
                  icon: Icons.account_balance_wallet_rounded,
                  leading: const Rosette(size: 150),
                  title: 'Bienvenue dans Pécule',
                  message: 'Importe tes relevés de compte PDF LCL (ou un CSV / OFX) pour commencer, '
                      'ou restaure une sauvegarde.',
                  action: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      PrimaryButton(
                        onPressed: () => runImport(context),
                        icon: Icons.file_upload_rounded,
                        label: 'Importer un relevé',
                      ),
                      const SizedBox(height: 10),
                      TextButton.icon(
                        onPressed: () => runRestore(context),
                        icon: const Icon(Icons.restore_rounded),
                        label: const Text('Restaurer une sauvegarde'),
                      ),
                    ],
                  ),
                )
              : RefreshIndicator(
                  color: AppColors.ink,
                  backgroundColor: AppColors.card,
                  onRefresh: () async {
                    if (canSync) await runBankSync(context);
                  },
                  child: ListView.builder(
                    physics: const AlwaysScrollableScrollPhysics(),
                    padding: EdgeInsets.fromLTRB(16, 4, 16, 24 + MediaQuery.paddingOf(context).bottom),
                    itemCount: items.length,
                    itemBuilder: (context, i) {
                      final it = items[i];
                      if (it is DaySummary) {
                        return Padding(
                          key: ValueKey(it.day),
                          padding: const EdgeInsets.only(bottom: 10),
                          child: _DayStub(day: it),
                        );
                      }
                      return it as Widget;
                    },
                  ),
                ),
        );
      },
    );
  }
}

// ---------------------------------------------------------------- billet du solde

class _Banknote extends StatelessWidget {
  const _Banknote();

  @override
  Widget build(BuildContext context) => ListenableBuilder(listenable: store, builder: (context, _) => _build(context));

  Widget _build(BuildContext context) {
    final bal = store.currentBalance;
    final now = DateTime.now();
    final month = DateTime(now.year, now.month);
    final parts = [
      for (final t in store.totals(month, expenses: true)) (noteColor(t.category.color), t.cents),
    ];
    final info = <String>[
      if (store.ebLastSync != null)
        store.bankExpired ? 'Accès bancaire expiré' : 'Synchro ${syncAgo(store.ebLastSync!)}',
      if (store.pending.isNotEmpty && store.bookedBalance != null)
        store.pending.length == 1
            ? '${store.pending.first.label} en attente (${signedMoney(store.pendingTotal)})'
            : '${store.pending.length} opérations en attente (${signedMoney(store.pendingTotal)})',
    ].join('. ');
    final r = BorderRadius.circular(6);
    return Padding(
      padding: const EdgeInsets.only(bottom: 14),
      child: Semantics(
        button: true,
        label: bal == null ? 'Saisir le solde du compte' : 'Solde du compte : ${money(bal)}. Toucher pour le corriger.',
        child: Pressable(
          scale: 0.99,
          child: Material(
            color: AppColors.panel,
            shape: RoundedRectangleBorder(borderRadius: r, side: BorderSide(color: AppColors.lineStrong)),
            clipBehavior: Clip.antiAlias,
            child: InkWell(
              onTap: () => editBalance(context),
              child: SizedBox(
                height: 212,
                child: Stack(
                  children: [
                    const Positioned(left: 12, right: 12, top: 7, child: Microprint()),
                    const Positioned(right: -44, top: -16, child: Rosette(size: 244)),
                    Positioned(right: 30, top: 0, bottom: 0, child: SecurityThread(parts: parts)),
                    Positioned(
                      left: 18,
                      top: 26,
                      right: 120,
                      child: Text(
                        store.ebAccountName ?? 'Mon compte',
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(fontSize: 13, color: AppColors.muted, fontWeight: FontWeight.w500),
                      ),
                    ),
                    Positioned(
                      left: 18,
                      right: 52,
                      bottom: info.isEmpty ? 26 : 54,
                      child: FittedBox(
                        fit: BoxFit.scaleDown,
                        alignment: Alignment.centerLeft,
                        child: bal == null
                            ? Text('Touche pour saisir ton solde', style: display(30))
                            : AnimatedMoney(
                                bal,
                                style: display(62, color: bal < 0 ? AppColors.red : AppColors.ink, height: 0.95),
                              ),
                      ),
                    ),
                    if (info.isNotEmpty)
                      Positioned(
                        left: 18,
                        right: 52,
                        bottom: 14,
                        child: Text(
                          info,
                          maxLines: 2,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(fontSize: 13, color: AppColors.muted, height: 1.3),
                        ),
                      ),
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

// ---------------------------------------------------------------- mois

class _MonthSection extends StatelessWidget {
  const _MonthSection();

  @override
  Widget build(BuildContext context) => ListenableBuilder(listenable: store, builder: (context, _) => _build(context));

  Widget _build(BuildContext context) {
    final now = DateTime.now();
    final month = DateTime(now.year, now.month);
    final spent = store.monthTotal(month, expenses: true);
    final income = store.monthTotal(month, expenses: false);
    final cats = store.totals(month, expenses: true).where((c) => c.cents > 0).take(5).toList();
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        SectionTitle(
          monthName(month),
          trailing: Text(
            '${money(spent)} sortis, ${money(income)} entrés',
            style: TextStyle(fontSize: 13, color: AppColors.muted),
          ),
        ),
        if (cats.isEmpty)
          Padding(
            padding: const EdgeInsets.only(bottom: 8),
            child: Text('Aucune dépense ce mois-ci pour l\'instant.', style: TextStyle(color: AppColors.muted)),
          ),
        for (final c in cats)
          InkWell(
            onTap: () => Navigator.of(context).push(MaterialPageRoute<void>(
              builder: (_) => ParentCategoryScreen(parent: c.category, month: month, expenses: true),
            )),
            child: Container(
              constraints: const BoxConstraints(minHeight: 44),
              padding: const EdgeInsets.symmetric(vertical: 8),
              decoration: BoxDecoration(border: Border(bottom: BorderSide(color: AppColors.line))),
              child: Row(
                children: [
                  _NoteSwatch(color: noteColor(c.category.color)),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Text(c.category.name,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(fontSize: 15, fontWeight: FontWeight.w500, color: AppColors.ink)),
                  ),
                  Text(money(c.cents),
                      style: TextStyle(
                          fontSize: 15, fontWeight: FontWeight.w700, color: AppColors.ink, fontFeatures: tabular)),
                ],
              ),
            ),
          ),
      ],
    );
  }
}

/// Petit rectangle à la couleur d'un billet, avec son cadre intérieur.
class _NoteSwatch extends StatelessWidget {
  final Color color;
  const _NoteSwatch({required this.color});

  @override
  Widget build(BuildContext context) => Container(
        width: 30,
        height: 18,
        padding: const EdgeInsets.all(2),
        decoration: BoxDecoration(color: color, borderRadius: BorderRadius.circular(2)),
        child: DecoratedBox(
          decoration: BoxDecoration(border: Border.all(color: Colors.white.withValues(alpha: 0.5))),
        ),
      );
}

// ---------------------------------------------------------------- bandeaux

class _DuplicatesBanner extends StatelessWidget {
  final int count;
  const _DuplicatesBanner({required this.count});

  @override
  Widget build(BuildContext context) {
    final s = count > 1 ? 's' : '';
    return AppCard(
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
      onTap: () => Navigator.of(context).push(MaterialPageRoute<void>(builder: (_) => const DuplicatesScreen())),
      child: Row(
        children: [
          const IconBubble(Icons.copy_all_rounded, color: AppColors.orange, size: 36, filled: true),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text('$count doublon$s possible$s',
                    style: TextStyle(fontWeight: FontWeight.w700, color: AppColors.ink, fontSize: 15)),
                Text('Touche pour vérifier', style: TextStyle(color: AppColors.muted, fontSize: 13)),
              ],
            ),
          ),
          Icon(Icons.chevron_right_rounded, color: AppColors.muted),
        ],
      ),
    );
  }
}

/// Opérations pas encore comptabilisées par la banque (paiements carte récents, etc.).
class _PendingCard extends StatelessWidget {
  const _PendingCard();

  @override
  Widget build(BuildContext context) => ListenableBuilder(listenable: store, builder: (context, _) => _build(context));

  Widget _build(BuildContext context) {
    final list = store.pending;
    return AppCard(
      padding: const EdgeInsets.fromLTRB(14, 12, 14, 10),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Expanded(child: Text('En attente', style: display(22, weight: FontWeight.w700))),
              AmountChip(store.pendingTotal),
            ],
          ),
          const SizedBox(height: 4),
          for (final t in list)
            Padding(
              padding: const EdgeInsets.symmetric(vertical: 6),
              child: Row(
                children: [
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(t.label,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(fontWeight: FontWeight.w600, color: AppColors.ink)),
                        Text(shortDate(t.date), style: TextStyle(color: AppColors.muted, fontSize: 12)),
                      ],
                    ),
                  ),
                  Text(signedMoney(t.amountCents),
                      style: TextStyle(
                          fontWeight: FontWeight.w700,
                          fontFeatures: tabular,
                          color: t.isExpense ? AppColors.ink : AppColors.green)),
                ],
              ),
            ),
          Padding(
            padding: const EdgeInsets.only(top: 4),
            child: Text('Elles passeront dans tes opérations une fois comptabilisées par la banque.',
                style: TextStyle(color: AppColors.muted, fontSize: 12, height: 1.35)),
          ),
        ],
      ),
    );
  }
}

// ---------------------------------------------------------------- jours en talons

class _DayStub extends StatefulWidget {
  final DaySummary day;
  const _DayStub({required this.day});

  @override
  State<_DayStub> createState() => _DayStubState();
}

class _DayStubState extends State<_DayStub> {
  bool _open = false;

  @override
  Widget build(BuildContext context) {
    final d = widget.day;
    final n = d.txs.length;
    final main = d.txs.isEmpty
        ? null
        : d.txs.reduce((a, b) => a.amountCents.abs() >= b.amountCents.abs() ? a : b);
    final sub = <String>[
      if (n > 1) 'et ${n - 1} autre${n > 2 ? 's' : ''}',
      if (d.balanceCents != null) 'solde ${money(d.balanceCents!)}',
    ].join(', ');
    final weekday = DateFormat('EEE', 'fr_FR').format(d.day);
    return Stub(
      onTap: () => setState(() => _open = !_open),
      leading: Padding(
        padding: const EdgeInsets.symmetric(vertical: 10),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Text('${d.day.day}', style: display(30)),
            Text(weekday, style: TextStyle(fontSize: 11, color: AppColors.muted)),
          ],
        ),
      ),
      child: Padding(
        padding: const EdgeInsets.fromLTRB(14, 10, 12, 10),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Row(
              children: [
                Expanded(
                  child: Text(
                    main?.label ?? 'Aucune opération',
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(fontSize: 15, fontWeight: FontWeight.w600, color: AppColors.ink),
                  ),
                ),
                const SizedBox(width: 8),
                Text(
                  signedMoney(d.deltaCents),
                  style: TextStyle(
                    fontSize: 15,
                    fontWeight: FontWeight.w700,
                    fontFeatures: tabular,
                    color: d.deltaCents > 0 ? AppColors.green : AppColors.ink,
                  ),
                ),
              ],
            ),
            if (sub.isNotEmpty)
              Padding(
                padding: const EdgeInsets.only(top: 2),
                child: Row(
                  children: [
                    Expanded(
                      child: Text(sub,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(fontSize: 12, color: AppColors.muted)),
                    ),
                    AnimatedRotation(
                      turns: _open ? 0.5 : 0,
                      duration: const Duration(milliseconds: 220),
                      child: Icon(Icons.expand_more_rounded, size: 18, color: AppColors.muted),
                    ),
                  ],
                ),
              ),
            AnimatedSize(
              duration: const Duration(milliseconds: 260),
              curve: Curves.easeOutCubic,
              alignment: Alignment.topCenter,
              child: !_open
                  ? const SizedBox(width: double.infinity)
                  : Column(
                      children: [
                        const SizedBox(height: 8),
                        Divider(color: AppColors.line),
                        for (var i = 0; i < d.txs.length; i++)
                          FadeSlideIn(
                            delay: FadeSlideIn.stagger(i),
                            child: TxTile(d.txs[i], onTap: () => showTxSheet(context, d.txs[i].id)),
                          ),
                      ],
                    ),
            ),
          ],
        ),
      ),
    );
  }
}
