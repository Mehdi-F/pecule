import 'package:fl_chart/fl_chart.dart';
import 'package:flutter/material.dart';

import '../../categorizer.dart';
import '../../format.dart';
import '../../models.dart';
import '../../store.dart';
import '../import_flow.dart';
import '../theme.dart';
import '../widgets.dart';
import 'tx_sheet.dart';

/// Nuances de vert pour les entrées (une couleur par sous-catégorie).
const List<int> _incomeShades = [
  0xFF00C48C, 0xFF18C5F5, 0xFF3DDC84, 0xFF00A6A6, 0xFF7BE495, 0xFF3D7BFF, 0xFF2BB673, 0xFF5CE1E6,
];

DateTime _monthOf(DateTime d) => DateTime(d.year, d.month);

class AnalysisScreen extends StatefulWidget {
  const AnalysisScreen({super.key});

  @override
  State<AnalysisScreen> createState() => _AnalysisScreenState();
}

class _AnalysisScreenState extends State<AnalysisScreen> {
  late DateTime _month;
  int _mode = 0; // 0 sorties, 1 entrées
  int _view = 0; // 0 catégories, 1 simplifié

  @override
  void initState() {
    super.initState();
    _month = _monthOf(DateTime.now());
    if (store.txs.isNotEmpty && store.monthTxs(_month).isEmpty) {
      _month = store.analysisMonthOf(store.txs.first);
    }
  }

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: store,
      builder: (context, _) {
        final expenses = _mode == 0;
        final income = store.monthTotal(_month, expenses: false);
        final spent = store.monthTotal(_month, expenses: true);
        final total = expenses ? spent : income;

        final List<_Slice> slices;
        final List<Widget> rows;
        if (expenses && _view == 1) {
          final groups = store.groupTotals(_month);
          slices = [
            for (final g in groupLabels.keys)
              if (groups[g]!.$1 > 0) _Slice(groups[g]!.$1, Color(groupColors[g]!), groupIcons[g]!),
          ];
          rows = [
            for (final g in groupLabels.keys)
              _AmountRow(
                icon: groupIcons[g]!,
                color: Color(groupColors[g]!),
                title: groupLabels[g]!,
                cents: groups[g]!.$1,
                count: groups[g]!.$2,
                total: total,
                onTap: () => _open(TxListScreen(
                  title: groupLabels[g]!,
                  month: _month,
                  expenses: true,
                  where: (t) => store.groupOf(store.categoryOf(t)) == g,
                )),
              ),
          ];
        } else if (expenses) {
          final tops = store.totals(_month, expenses: true);
          slices = [for (final c in tops) _Slice(c.cents, vivid(c.category.color), c.category.icon)];
          rows = [
            for (final c in tops)
              _AmountRow(
                icon: c.category.icon,
                color: vivid(c.category.color),
                title: c.category.name,
                cents: c.cents,
                count: c.count,
                total: total,
                onTap: () => _open(ParentCategoryScreen(parent: c.category, month: _month, expenses: true)),
              ),
          ];
        } else {
          final leaves = store.leafTotals(_month, expenses: false);
          final shown = {for (final c in leaves) c.category.id};
          final incomeParent = store.topCategories().where((c) => c.name == incomeParentName).firstOrNull;
          final zeros = incomeParent == null
              ? const <Category>[]
              : store.childrenOf(incomeParent.id).where((c) => !shown.contains(c.id)).toList();
          slices = [
            for (var i = 0; i < leaves.length; i++)
              _Slice(leaves[i].cents, Color(_incomeShades[i % _incomeShades.length]), leaves[i].category.icon),
          ];
          rows = [
            for (var i = 0; i < leaves.length; i++)
              _AmountRow(
                icon: leaves[i].category.icon,
                color: Color(_incomeShades[i % _incomeShades.length]),
                title: leaves[i].category.name,
                cents: leaves[i].cents,
                count: leaves[i].count,
                total: total,
                onTap: () => _openLeaf(leaves[i].category, false),
              ),
            for (final c in zeros)
              _AmountRow(
                icon: c.icon,
                color: AppColors.green,
                title: c.name,
                cents: 0,
                count: 0,
                total: total,
                onTap: () => _openLeaf(c, false),
              ),
          ];
        }

        final viewKey = '${_month.year}-${_month.month}-$_mode-$_view';
        return Scaffold(
          appBar: AppBar(title: const Text('Analyse')),
          body: ListView(
            physics: const BouncingScrollPhysics(parent: AlwaysScrollableScrollPhysics()),
            padding: EdgeInsets.fromLTRB(16, 6, 16, 24 + MediaQuery.paddingOf(context).bottom),
            children: [
              AppCard(
                padding: const EdgeInsets.fromLTRB(10, 10, 10, 14),
                child: Column(
                  children: [
                    MonthBar(month: _month, onChanged: (m) => setState(() => _month = m)),
                    const SizedBox(height: 8),
                    PillToggle(labels: const ['Sorties', 'Entrées'], index: _mode, onChanged: (i) => setState(() => _mode = i)),
                  ],
                ),
              ),
              AppCard(
                child: Column(
                  children: [
                    if (slices.isEmpty)
                      const Padding(
                        padding: EdgeInsets.symmetric(vertical: 40),
                        child: Text('Aucune opération ce mois-ci', textAlign: TextAlign.center,
                            style: TextStyle(color: AppColors.muted)),
                      )
                    else
                      _Donut(key: ValueKey(viewKey), slices: slices, total: total, expenses: expenses),
                    if (expenses) ...[
                      const SizedBox(height: 16),
                      SizedBox(
                        width: 260,
                        child: PillToggle(
                          labels: const ['Catégories', 'Simplifié'],
                          index: _view,
                          onChanged: (i) => setState(() => _view = i),
                        ),
                      ),
                    ],
                  ],
                ),
              ),
              if (expenses) _BudgetCard(spent: spent),
              _MonthSummary(income: income, spent: spent),
              if (rows.isNotEmpty)
                AppCard(
                  padding: const EdgeInsets.symmetric(vertical: 6, horizontal: 6),
                  child: Column(children: [
                    for (var i = 0; i < rows.length; i++)
                      FadeSlideIn(
                        key: ValueKey('$viewKey-$i'),
                        delay: FadeSlideIn.stagger(i, stepMs: 50),
                        duration: const Duration(milliseconds: 420),
                        offset: 14,
                        child: rows[i],
                      ),
                  ]),
                ),
            ],
          ),
        );
      },
    );
  }

  void _open(Widget screen) => Navigator.of(context).push(MaterialPageRoute<void>(builder: (_) => screen));

  void _openLeaf(Category c, bool expenses) => _open(TxListScreen(
        title: c.name,
        month: _month,
        expenses: expenses,
        where: (t) => t.categoryId == c.id,
      ));
}

List<Widget> _divided(List<Widget> rows) => [
      for (var i = 0; i < rows.length; i++)
        FadeSlideIn(delay: FadeSlideIn.stagger(i, stepMs: 50), duration: const Duration(milliseconds: 420), offset: 14, child: rows[i]),
    ];

/// Barre de mois ← Octobre 2026 →
class MonthBar extends StatelessWidget {
  final DateTime month;
  final ValueChanged<DateTime> onChanged;
  const MonthBar({super.key, required this.month, required this.onChanged});

  @override
  Widget build(BuildContext context) {
    Widget arrow(IconData icon, int delta) => Pressable(
          scale: 0.88,
          child: Material(
            color: AppColors.bg,
            shape: const CircleBorder(),
            clipBehavior: Clip.antiAlias,
            child: InkWell(
              onTap: () => onChanged(DateTime(month.year, month.month + delta)),
              child: SizedBox(width: 42, height: 42, child: Icon(icon, color: AppColors.ink, size: 22)),
            ),
          ),
        );
    return Row(
      children: [
        arrow(Icons.chevron_left_rounded, -1),
        Expanded(
          child: AnimatedSwitcher(
            duration: const Duration(milliseconds: 280),
            transitionBuilder: (child, a) => FadeTransition(
              opacity: a,
              child: ScaleTransition(scale: Tween(begin: 0.85, end: 1.0).animate(a), child: child),
            ),
            child: Text(monthTitle(month),
                key: ValueKey(month),
                textAlign: TextAlign.center,
                style: const TextStyle(fontSize: 19, fontWeight: FontWeight.w800, color: AppColors.ink)),
          ),
        ),
        arrow(Icons.chevron_right_rounded, 1),
      ],
    );
  }
}

class _Slice {
  final int cents;
  final Color color;
  final String icon;
  const _Slice(this.cents, this.color, this.icon);
}

class _Donut extends StatelessWidget {
  final List<_Slice> slices;
  final int total;
  final bool expenses;
  const _Donut({super.key, required this.slices, required this.total, required this.expenses});

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      height: 250,
      child: Stack(
        alignment: Alignment.center,
        children: [
          // Entrée en rotation + zoom à chaque changement de mois ou de vue.
          TweenAnimationBuilder<double>(
            tween: Tween(begin: 0, end: 1),
            duration: const Duration(milliseconds: 900),
            curve: Curves.easeOutCubic,
            builder: (context, t, _) => Opacity(
              opacity: t.clamp(0.0, 1.0),
              child: Transform.scale(
                scale: 0.82 + 0.18 * t,
                child: PieChart(
                  PieChartData(
                    startDegreeOffset: -90 - 140 * (1 - t),
                    sectionsSpace: 3,
                    centerSpaceRadius: 82,
                    pieTouchData: PieTouchData(enabled: false),
                    sections: [
                      for (final s in slices)
                        PieChartSectionData(
                          value: s.cents.toDouble(),
                          color: s.color,
                          radius: 26 + 8 * t,
                          showTitle: false,
                          badgeWidget: total > 0 && s.cents / total >= 0.07
                              ? Icon(iconFor(s.icon), size: 16, color: Colors.white)
                              : null,
                          badgePositionPercentageOffset: 0.5,
                        ),
                    ],
                  ),
                ),
              ),
            ),
          ),
          Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              AnimatedMoney(total,
                  style: const TextStyle(fontSize: 26, fontWeight: FontWeight.w800, color: AppColors.ink, letterSpacing: -0.6)),
              const SizedBox(height: 2),
              Text(expenses ? 'Sorties d\'argent' : 'Entrées d\'argent',
                  style: const TextStyle(color: AppColors.muted, fontWeight: FontWeight.w600)),
            ],
          ),
        ],
      ),
    );
  }
}

class _BudgetCard extends StatelessWidget {
  final int spent;
  const _BudgetCard({required this.spent});

  @override
  Widget build(BuildContext context) {
    final budget = store.budgetCents;
    if (budget == null || budget <= 0) {
      return AppCard(
        onTap: () => editBudget(context),
        child: const Row(
          children: [
            IconBubble(Icons.flag_rounded, color: AppColors.primary, size: 40, filled: true),
            SizedBox(width: 12),
            Expanded(
                child: Text('Définir un budget mensuel',
                    style: TextStyle(fontWeight: FontWeight.w700, fontSize: 15, color: AppColors.ink))),
            Icon(Icons.chevron_right_rounded, color: AppColors.muted),
          ],
        ),
      );
    }
    final ratio = spent / budget;
    final over = ratio > 1;
    return AppCard(
      onTap: () => editBudget(context),
      child: Column(
        children: [
          Row(
            children: [
              IconBubble(Icons.flag_rounded, color: over ? AppColors.red : AppColors.primary, size: 36, filled: true),
              const SizedBox(width: 10),
              const Text('Budget', style: TextStyle(color: AppColors.ink, fontSize: 16, fontWeight: FontWeight.w700)),
              const Spacer(),
              Text.rich(
                TextSpan(children: [
                  TextSpan(text: money(spent), style: const TextStyle(fontWeight: FontWeight.w800, color: AppColors.ink)),
                  TextSpan(text: ' / ${money(budget)}', style: const TextStyle(color: AppColors.muted)),
                ]),
                style: const TextStyle(fontSize: 15, fontFeatures: tabular),
              ),
            ],
          ),
          const SizedBox(height: 16),
          TweenAnimationBuilder<double>(
            tween: Tween(begin: 0, end: ratio.clamp(0.0, 1.0)),
            duration: const Duration(milliseconds: 1200),
            curve: Curves.easeOutCubic,
            builder: (context, v, _) => Row(
              children: [
                Expanded(
                  child: Container(
                    height: 12,
                    decoration: BoxDecoration(color: AppColors.bg, borderRadius: BorderRadius.circular(8)),
                    alignment: Alignment.centerLeft,
                    child: FractionallySizedBox(
                      widthFactor: v,
                      child: Container(
                        decoration: BoxDecoration(
                          gradient: over ? AppGradients.over : AppGradients.budget,
                          borderRadius: BorderRadius.circular(8),
                          boxShadow: [
                            BoxShadow(
                                color: (over ? AppColors.red : AppColors.primary).withValues(alpha: 0.35),
                                blurRadius: 8,
                                offset: const Offset(0, 3)),
                          ],
                        ),
                      ),
                    ),
                  ),
                ),
                const SizedBox(width: 12),
                SizedBox(
                  width: 52,
                  child: Text('${(v * 100 * (ratio > 1 ? ratio : 1)).round()} %',
                      textAlign: TextAlign.right,
                      style: TextStyle(
                          fontWeight: FontWeight.w800, fontFeatures: tabular, color: over ? AppColors.red : AppColors.ink)),
                ),
              ],
            ),
          ),
          const SizedBox(height: 10),
          Align(
            alignment: Alignment.centerLeft,
            child: Text(
              over ? 'Dépassé de ${money(spent - budget)}' : 'Reste ${money(budget - spent)}',
              style: TextStyle(color: over ? AppColors.red : AppColors.muted, fontSize: 13, fontWeight: FontWeight.w600),
            ),
          ),
        ],
      ),
    );
  }
}

class _MonthSummary extends StatelessWidget {
  final int income;
  final int spent;
  const _MonthSummary({required this.income, required this.spent});

  @override
  Widget build(BuildContext context) {
    Widget cell(String label, int cents, Color color, {bool signed = false}) => Expanded(
          child: Column(
            children: [
              Row(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  Container(width: 8, height: 8, decoration: BoxDecoration(color: color, shape: BoxShape.circle)),
                  const SizedBox(width: 6),
                  Text(label, style: const TextStyle(color: AppColors.muted, fontSize: 13, fontWeight: FontWeight.w600)),
                ],
              ),
              const SizedBox(height: 6),
              FittedBox(
                fit: BoxFit.scaleDown,
                child: AnimatedMoney(cents,
                    signed: signed, style: TextStyle(fontWeight: FontWeight.w800, fontSize: 16, color: color)),
              ),
            ],
          ),
        );
    final diff = income - spent;
    return AppCard(
      padding: const EdgeInsets.symmetric(vertical: 18, horizontal: 12),
      child: Row(
        children: [
          cell('Entrées', income, AppColors.green),
          cell('Sorties', spent, AppColors.pink),
          cell('Bilan', diff, diff < 0 ? AppColors.red : AppColors.primary, signed: true),
        ],
      ),
    );
  }
}

/// Ligne « icône · nom · barre de part · montant › », grisée à 0 €.
class _AmountRow extends StatelessWidget {
  final String icon;
  final Color color;
  final String title;
  final int cents;
  final int count;
  final int total;
  final VoidCallback onTap;
  const _AmountRow({
    required this.icon,
    required this.color,
    required this.title,
    required this.cents,
    required this.count,
    required this.total,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final empty = cents == 0;
    final share = total == 0 ? 0.0 : (cents / total).clamp(0.0, 1.0);
    final pct = share == 0 ? '0' : (share < 0.01 ? '<1' : (share * 100).round().toString());
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(16),
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 11, horizontal: 10),
        child: Row(
          children: [
            empty
                ? IconBubble(iconFor(icon), color: AppColors.muted.withValues(alpha: 0.6), size: 44)
                : IconBubble(iconFor(icon), color: color, size: 44, filled: true),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      Expanded(
                        child: Text(title,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(
                                fontWeight: FontWeight.w700,
                                fontSize: 15,
                                color: empty ? AppColors.muted : AppColors.ink)),
                      ),
                      const SizedBox(width: 8),
                      Text(
                        money(cents),
                        style: TextStyle(
                          fontWeight: FontWeight.w800,
                          fontSize: 15,
                          fontFeatures: tabular,
                          color: empty ? AppColors.muted.withValues(alpha: 0.5) : AppColors.ink,
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 7),
                  Row(
                    children: [
                      Expanded(
                        child: Container(
                          height: 6,
                          decoration: BoxDecoration(color: AppColors.bg, borderRadius: BorderRadius.circular(4)),
                          alignment: Alignment.centerLeft,
                          child: TweenAnimationBuilder<double>(
                            tween: Tween(begin: 0, end: share),
                            duration: const Duration(milliseconds: 900),
                            curve: Curves.easeOutCubic,
                            builder: (context, v, _) => FractionallySizedBox(
                              widthFactor: v,
                              child: Container(
                                decoration: BoxDecoration(
                                    gradient: tintGradient(color), borderRadius: BorderRadius.circular(4)),
                              ),
                            ),
                          ),
                        ),
                      ),
                      const SizedBox(width: 10),
                      Text('$pct % · $count',
                          style: const TextStyle(color: AppColors.muted, fontSize: 12, fontWeight: FontWeight.w600)),
                    ],
                  ),
                ],
              ),
            ),
            const SizedBox(width: 2),
            const Icon(Icons.chevron_right_rounded, color: AppColors.muted),
          ],
        ),
      ),
    );
  }
}

/// Détail d'une catégorie principale : toutes ses sous-catégories, même à 0 €.
class ParentCategoryScreen extends StatefulWidget {
  final Category parent;
  final DateTime month;
  final bool expenses;
  const ParentCategoryScreen({super.key, required this.parent, required this.month, required this.expenses});

  @override
  State<ParentCategoryScreen> createState() => _ParentCategoryScreenState();
}

class _ParentCategoryScreenState extends State<ParentCategoryScreen> {
  late DateTime _month = widget.month;

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: store,
      builder: (context, _) {
        final subs = store.subTotals(_month, widget.parent, expenses: widget.expenses);
        final total = subs.fold<int>(0, (s, c) => s + c.cents);
        final color = vivid(widget.parent.color);
        return Scaffold(
          appBar: AppBar(
            title: Text(widget.parent.name,
                style: const TextStyle(fontSize: 22, fontWeight: FontWeight.w700, color: AppColors.ink)),
          ),
          body: ListView(
            padding: EdgeInsets.fromLTRB(16, 4, 16, 24 + MediaQuery.paddingOf(context).bottom),
            children: [
              AppCard(
                padding: const EdgeInsets.fromLTRB(12, 8, 12, 8),
                child: Column(
                  children: [
                    MonthBar(month: _month, onChanged: (m) => setState(() => _month = m)),
                    const SizedBox(height: 6),
                    AnimatedMoney(total,
                        style: const TextStyle(fontSize: 28, fontWeight: FontWeight.w800, color: AppColors.ink, letterSpacing: -0.6)),
                    const SizedBox(height: 10),
                  ],
                ),
              ),
              AppCard(
                padding: const EdgeInsets.symmetric(vertical: 6, horizontal: 6),
                child: Column(
                  children: _divided([
                    for (final c in subs)
                      _AmountRow(
                        icon: c.category.icon,
                        color: color,
                        title: c.category.id == widget.parent.id ? '${c.category.name} (sans détail)' : c.category.name,
                        cents: c.cents,
                        count: c.count,
                        total: total,
                        onTap: () => Navigator.of(context).push(MaterialPageRoute<void>(
                          builder: (_) => TxListScreen(
                            title: c.category.name,
                            month: _month,
                            expenses: widget.expenses,
                            where: (t) => t.categoryId == c.category.id,
                          ),
                        )),
                      ),
                  ]),
                ),
              ),
            ],
          ),
        );
      },
    );
  }
}

/// Opérations d'un mois (filtrées), regroupées par jour avec le total du jour.
class TxListScreen extends StatelessWidget {
  final String title;
  final DateTime month;
  final bool expenses;
  final bool Function(Tx) where;
  const TxListScreen({super.key, required this.title, required this.month, required this.expenses, required this.where});

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: store,
      builder: (context, _) {
        final list = store.monthFiltered(month, expenses: expenses, where: where);
        final days = <DateTime, List<Tx>>{};
        for (final t in list) {
          days.putIfAbsent(t.date, () => []).add(t);
        }
        final keys = days.keys.toList()..sort((a, b) => b.compareTo(a));
        return Scaffold(
          appBar: AppBar(
            title: Text(title, style: const TextStyle(fontSize: 22, fontWeight: FontWeight.w700, color: AppColors.ink)),
          ),
          body: list.isEmpty
              ? EmptyState(
                  icon: Icons.inbox_rounded,
                  title: 'Rien en ${monthTitle(month).toLowerCase()}',
                  message: 'Aucune opération dans cette catégorie ce mois-ci.',
                )
              : ListView(
                  padding: EdgeInsets.fromLTRB(16, 4, 16, 24 + MediaQuery.paddingOf(context).bottom),
                  children: [
                    for (final d in keys) ...[
                      Padding(
                        padding: const EdgeInsets.fromLTRB(4, 12, 4, 8),
                        child: Row(
                          children: [
                            Expanded(
                                child: Text(dayHeading(d),
                                    style: const TextStyle(color: AppColors.ink, fontSize: 15, fontWeight: FontWeight.w800))),
                            Text(
                              signedMoney(days[d]!.fold<int>(0, (s, t) => s + store.netCents(t))),
                              style: const TextStyle(
                                  color: AppColors.muted, fontSize: 14, fontWeight: FontWeight.w700, fontFeatures: tabular),
                            ),
                          ],
                        ),
                      ),
                      AppCard(
                        padding: const EdgeInsets.symmetric(vertical: 6, horizontal: 10),
                        margin: const EdgeInsets.only(bottom: 4),
                        child: Column(
                          children: [for (final t in days[d]!) TxTile(t, onTap: () => showTxSheet(context, t.id))],
                        ),
                      ),
                    ],
                  ],
                ),
        );
      },
    );
  }
}
