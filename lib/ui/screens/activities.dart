import 'dart:math' as math;

import 'package:fl_chart/fl_chart.dart';
import 'package:flutter/material.dart';

import '../../format.dart';
import '../../store.dart';
import '../import_flow.dart';
import '../theme.dart';
import '../widgets.dart';
import 'analysis.dart' show TxListScreen;
import 'bank_sync.dart';
import 'duplicates.dart';
import 'tx_sheet.dart';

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
        final header = <Widget>[
          const _BalanceCard(),
          const _MonthStats(),
          if (dupCount > 0) _DuplicatesBanner(count: dupCount),
          if (store.pending.isNotEmpty) const _PendingCard(),
          if (days.isNotEmpty) const SectionTitle('Historique'),
        ];
        return Scaffold(
          appBar: AppBar(
            title: const Text('Activités'),
            actions: [
              if (canSync)
                RoundIconButton(
                  icon: Icons.sync_rounded,
                  tooltip: 'Synchroniser',
                  onPressed: store.syncing ? null : () => runBankSync(context),
                  child: SpinningIcon(Icons.sync_rounded, spinning: store.syncing),
                ),
              RoundIconButton(
                icon: Icons.add_rounded,
                tooltip: 'Importer un relevé',
                onPressed: () => runImport(context),
              ),
              const SizedBox(width: 6),
            ],
          ),
          body: days.isEmpty
              ? EmptyState(
                  icon: Icons.account_balance_wallet_rounded,
                  leading: const AppLogo(size: 104),
                  title: 'Bienvenue dans Pécule',
                  message: 'Importe tes relevés de compte PDF LCL (ou un CSV / OFX) pour commencer.',
                  action: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      GradientButton(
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
                  color: AppColors.primary,
                  backgroundColor: AppColors.card,
                  onRefresh: () async {
                    if (canSync) await runBankSync(context);
                  },
                  child: ListView.builder(
                    physics: const AlwaysScrollableScrollPhysics(parent: BouncingScrollPhysics()),
                    padding: EdgeInsets.fromLTRB(16, 6, 16, 24 + MediaQuery.paddingOf(context).bottom),
                    itemCount: header.length + days.length,
                    itemBuilder: (context, i) {
                      if (i < header.length) {
                        return FadeSlideIn(delay: FadeSlideIn.stagger(i, stepMs: 70), child: header[i]);
                      }
                      final d = days[i - header.length];
                      return FadeSlideIn(
                        key: ValueKey(d.day),
                        delay: FadeSlideIn.stagger(i, stepMs: 70),
                        child: _DayCard(day: d),
                      );
                    },
                  ),
                ),
        );
      },
    );
  }
}

// ---------------------------------------------------------------- solde

class _BalanceCard extends StatefulWidget {
  const _BalanceCard();

  @override
  State<_BalanceCard> createState() => _BalanceCardState();
}

class _BalanceCardState extends State<_BalanceCard> with SingleTickerProviderStateMixin {
  late final AnimationController _blobs =
      AnimationController(vsync: this, duration: const Duration(seconds: 16))..repeat();

  @override
  void dispose() {
    _blobs.dispose();
    super.dispose();
  }

  /// Solde de fin de journée sur les 30 derniers jours (null sans solde connu).
  List<int>? _last30() {
    if (store.anchorDate == null || store.txs.isEmpty) return null;
    final now = DateTime.now();
    final today = DateTime(now.year, now.month, now.day);
    final out = <int>[];
    for (var i = 29; i >= 0; i--) {
      final v = store.balanceAt(today.subtract(Duration(days: i)));
      if (v == null) return null;
      out.add(v);
    }
    return out;
  }

  // Écoute le store elle-même : la carte est créée en const dans la liste.
  @override
  Widget build(BuildContext context) => ListenableBuilder(listenable: store, builder: (context, _) => _build(context));

  Widget _build(BuildContext context) {
    final bal = store.currentBalance;
    final series = _last30();
    final r = BorderRadius.circular(30);
    final info = <String>[
      if (store.pending.isNotEmpty && store.bookedBalance != null)
        '${signedMoney(store.pendingTotal)} en attente',
      if (store.ebLastSync != null)
        store.bankExpired ? 'Accès bancaire expiré' : 'Synchro ${syncAgo(store.ebLastSync!)}',
    ];
    return Padding(
      padding: const EdgeInsets.only(bottom: 14),
      child: Pressable(
        scale: 0.98,
        child: DecoratedBox(
          decoration: BoxDecoration(
            gradient: AppGradients.hero,
            borderRadius: r,
            boxShadow: [
              BoxShadow(color: const Color(0xFF7B3DFF).withValues(alpha: 0.38), blurRadius: 32, offset: const Offset(0, 16)),
            ],
          ),
          child: ClipRRect(
            borderRadius: r,
            child: Material(
              type: MaterialType.transparency,
              child: InkWell(
                onTap: () => editBalance(context),
                splashColor: Colors.white24,
                highlightColor: Colors.white10,
                child: Stack(
                  children: [
                    Positioned.fill(
                      child: RepaintBoundary(
                        child: AnimatedBuilder(
                          animation: _blobs,
                          builder: (context, _) => CustomPaint(painter: _BlobPainter(_blobs.value)),
                        ),
                      ),
                    ),
                    Padding(
                      padding: const EdgeInsets.fromLTRB(22, 20, 22, 18),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Row(
                            children: [
                              const Expanded(
                                child: Text('Solde du compte',
                                    style: TextStyle(color: Colors.white70, fontWeight: FontWeight.w600, fontSize: 14)),
                              ),
                              Container(
                                width: 34,
                                height: 34,
                                decoration: BoxDecoration(color: Colors.white.withValues(alpha: 0.18), shape: BoxShape.circle),
                                child: const Icon(Icons.edit_rounded, color: Colors.white, size: 17),
                              ),
                            ],
                          ),
                          const SizedBox(height: 6),
                          if (bal == null)
                            const Text('Touche pour saisir ton solde',
                                style: TextStyle(color: Colors.white, fontSize: 22, fontWeight: FontWeight.w800))
                          else
                            FittedBox(
                              fit: BoxFit.scaleDown,
                              alignment: Alignment.centerLeft,
                              child: AnimatedMoney(
                                bal,
                                style: const TextStyle(
                                    color: Colors.white, fontSize: 40, fontWeight: FontWeight.w800, letterSpacing: -1.2),
                              ),
                            ),
                          if (info.isNotEmpty) ...[
                            const SizedBox(height: 10),
                            Wrap(
                              spacing: 6,
                              runSpacing: 6,
                              children: [for (final t in info) _GlassPill(t)],
                            ),
                          ],
                          if (series != null) ...[
                            const SizedBox(height: 14),
                            _Sparkline(values: series),
                            const SizedBox(height: 6),
                            Row(
                              children: [
                                const Text('30 derniers jours',
                                    style: TextStyle(color: Colors.white70, fontSize: 12, fontWeight: FontWeight.w600)),
                                const Spacer(),
                                _GlassPill(signedMoney(series.last - series.first), strong: true),
                              ],
                            ),
                          ],
                        ],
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

class _GlassPill extends StatelessWidget {
  final String text;
  final bool strong;
  const _GlassPill(this.text, {this.strong = false});

  @override
  Widget build(BuildContext context) => Container(
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
        decoration: BoxDecoration(
          color: Colors.white.withValues(alpha: strong ? 0.24 : 0.16),
          borderRadius: BorderRadius.circular(20),
        ),
        child: Text(text,
            style: TextStyle(
                color: Colors.white, fontSize: 12, fontWeight: strong ? FontWeight.w800 : FontWeight.w600, fontFeatures: tabular)),
      );
}

/// Bulles lumineuses qui dérivent lentement derrière le solde.
class _BlobPainter extends CustomPainter {
  final double t;
  _BlobPainter(this.t);

  @override
  void paint(Canvas canvas, Size size) {
    void blob(double cx, double cy, double radius, Color color) {
      final c = Offset(cx * size.width, cy * size.height);
      final paint = Paint()
        ..shader = RadialGradient(colors: [color, color.withValues(alpha: 0)])
            .createShader(Rect.fromCircle(center: c, radius: radius));
      canvas.drawCircle(c, radius, paint);
    }

    final a = t * 2 * math.pi;
    blob(0.85 + 0.08 * math.cos(a), 0.15 + 0.10 * math.sin(a), size.width * 0.45, Colors.white.withValues(alpha: 0.22));
    blob(0.10 + 0.10 * math.sin(a * 2), 0.95 + 0.06 * math.cos(a), size.width * 0.50, const Color(0xFFFFB86B).withValues(alpha: 0.30));
    blob(0.55 + 0.15 * math.cos(a + 2), 0.55 + 0.12 * math.sin(a * 2 + 1), size.width * 0.30, const Color(0xFF3DE0FF).withValues(alpha: 0.18));
  }

  @override
  bool shouldRepaint(_BlobPainter old) => old.t != t;
}

/// Courbe du solde, dessinée de gauche à droite à l'apparition.
class _Sparkline extends StatelessWidget {
  final List<int> values;
  const _Sparkline({required this.values});

  @override
  Widget build(BuildContext context) {
    final minV = values.reduce(math.min).toDouble();
    final maxV = values.reduce(math.max).toDouble();
    final pad = math.max((maxV - minV) * 0.15, 100.0);
    return SizedBox(
      height: 64,
      child: LayoutBuilder(
        builder: (context, c) => TweenAnimationBuilder<double>(
          tween: Tween(begin: 0, end: 1),
          duration: const Duration(milliseconds: 1500),
          curve: Curves.easeInOutCubic,
          child: SizedBox(
            width: c.maxWidth,
            height: 64,
            child: LineChart(
              LineChartData(
                minX: 0,
                maxX: (values.length - 1).toDouble(),
                minY: minV - pad,
                maxY: maxV + pad,
                gridData: const FlGridData(show: false),
                titlesData: const FlTitlesData(show: false),
                borderData: FlBorderData(show: false),
                lineTouchData: const LineTouchData(enabled: false),
                lineBarsData: [
                  LineChartBarData(
                    spots: [for (var i = 0; i < values.length; i++) FlSpot(i.toDouble(), values[i].toDouble())],
                    isCurved: true,
                    curveSmoothness: 0.3,
                    preventCurveOverShooting: true,
                    color: Colors.white,
                    barWidth: 3,
                    isStrokeCapRound: true,
                    dotData: const FlDotData(show: false),
                    belowBarData: BarAreaData(
                      show: true,
                      gradient: LinearGradient(
                        begin: Alignment.topCenter,
                        end: Alignment.bottomCenter,
                        colors: [Colors.white.withValues(alpha: 0.35), Colors.white.withValues(alpha: 0)],
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
          builder: (context, t, child) => ClipRect(
            child: Align(alignment: Alignment.centerLeft, widthFactor: math.max(t, 0.001), child: child),
          ),
        ),
      ),
    );
  }
}

// ---------------------------------------------------------------- mois en cours

class _MonthStats extends StatelessWidget {
  const _MonthStats();

  @override
  Widget build(BuildContext context) => ListenableBuilder(listenable: store, builder: (context, _) => _build(context));

  Widget _build(BuildContext context) {
    final now = DateTime.now();
    final month = DateTime(now.year, now.month);
    final income = store.monthTotal(month, expenses: false);
    final spent = store.monthTotal(month, expenses: true);
    final name = monthName(month).toLowerCase();
    void open(bool expenses) => Navigator.of(context).push(MaterialPageRoute<void>(
          builder: (_) => TxListScreen(
            title: expenses ? 'Sorties de $name' : 'Entrées de $name',
            month: month,
            expenses: expenses,
            where: (_) => true,
          ),
        ));
    return Row(
      children: [
        Expanded(
          child: _StatTile(
            label: 'Entrées',
            cents: income,
            icon: Icons.south_west_rounded,
            gradient: AppGradients.income,
            onTap: () => open(false),
          ),
        ),
        const SizedBox(width: 12),
        Expanded(
          child: _StatTile(
            label: 'Sorties',
            cents: spent,
            icon: Icons.north_east_rounded,
            gradient: AppGradients.expense,
            onTap: () => open(true),
          ),
        ),
      ],
    );
  }
}

class _StatTile extends StatelessWidget {
  final String label;
  final int cents;
  final IconData icon;
  final LinearGradient gradient;
  final VoidCallback onTap;
  const _StatTile({required this.label, required this.cents, required this.icon, required this.gradient, required this.onTap});

  @override
  Widget build(BuildContext context) {
    return AppCard(
      padding: const EdgeInsets.all(16),
      onTap: onTap,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Container(
                width: 34,
                height: 34,
                decoration: BoxDecoration(
                  gradient: gradient,
                  borderRadius: BorderRadius.circular(12),
                  boxShadow: [
                    BoxShadow(color: gradient.colors.first.withValues(alpha: 0.35), blurRadius: 10, offset: const Offset(0, 4)),
                  ],
                ),
                child: Icon(icon, color: Colors.white, size: 18),
              ),
              const SizedBox(width: 10),
              Text(label, style: TextStyle(color: AppColors.muted, fontWeight: FontWeight.w600)),
            ],
          ),
          const SizedBox(height: 12),
          FittedBox(
            fit: BoxFit.scaleDown,
            alignment: Alignment.centerLeft,
            child: AnimatedMoney(
              cents,
              style: TextStyle(fontSize: 20, fontWeight: FontWeight.w800, color: AppColors.ink, letterSpacing: -0.4),
            ),
          ),
          const SizedBox(height: 2),
          Text(monthName(DateTime.now()), style: TextStyle(color: AppColors.muted, fontSize: 12)),
        ],
      ),
    );
  }
}

// ---------------------------------------------------------------- bandeaux

class _DuplicatesBanner extends StatelessWidget {
  final int count;
  const _DuplicatesBanner({required this.count});

  @override
  Widget build(BuildContext context) {
    final s = count > 1 ? 's' : '';
    return AppCard(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
      onTap: () => Navigator.of(context).push(MaterialPageRoute<void>(builder: (_) => const DuplicatesScreen())),
      child: Row(
        children: [
          const IconBubble(Icons.copy_all_rounded, color: AppColors.orange, size: 40, filled: true),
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
      padding: const EdgeInsets.fromLTRB(16, 16, 16, 12),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              const IconBubble(Icons.schedule_rounded, color: AppColors.yellow, size: 40, filled: true),
              const SizedBox(width: 12),
              Expanded(
                child: Text('En attente', style: TextStyle(fontWeight: FontWeight.w700, color: AppColors.ink, fontSize: 15)),
              ),
              AmountChip(store.pendingTotal),
            ],
          ),
          const SizedBox(height: 8),
          for (final t in list)
            Padding(
              padding: const EdgeInsets.symmetric(vertical: 7),
              child: Row(
                children: [
                  const SizedBox(width: 4),
                  Container(
                    width: 8,
                    height: 8,
                    decoration: const BoxDecoration(color: AppColors.yellow, shape: BoxShape.circle),
                  ),
                  const SizedBox(width: 14),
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
                          fontWeight: FontWeight.w800,
                          fontFeatures: tabular,
                          color: t.isExpense ? AppColors.ink : AppColors.green)),
                ],
              ),
            ),
          Padding(
            padding: EdgeInsets.only(top: 6),
            child: Text('Elles passeront dans tes opérations (et tes analyses) une fois comptabilisées par la banque.',
                style: TextStyle(color: AppColors.muted, fontSize: 12, height: 1.35)),
          ),
        ],
      ),
    );
  }
}

// ---------------------------------------------------------------- jours

class _DayCard extends StatefulWidget {
  final DaySummary day;
  const _DayCard({required this.day});

  @override
  State<_DayCard> createState() => _DayCardState();
}

class _DayCardState extends State<_DayCard> {
  bool _open = false;

  @override
  Widget build(BuildContext context) {
    final d = widget.day;
    final n = d.txs.length;
    final preview = d.txs.take(4).toList();
    return AppCard(
      padding: EdgeInsets.zero,
      onTap: () => setState(() => _open = !_open),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(18, 16, 18, 16),
            child: Row(
              children: [
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(dayHeading(d.day),
                          style: TextStyle(fontSize: 16, fontWeight: FontWeight.w800, color: AppColors.ink)),
                      const SizedBox(height: 8),
                      Row(
                        children: [
                          SizedBox(
                            width: 18.0 * preview.length + 12,
                            height: 30,
                            child: Stack(
                              children: [
                                for (var i = 0; i < preview.length; i++)
                                  Positioned(
                                    left: 18.0 * i,
                                    child: Container(
                                      padding: const EdgeInsets.all(2),
                                      decoration: BoxDecoration(
                                          color: AppColors.card, borderRadius: BorderRadius.circular(12)),
                                      child: CategoryAvatar(store.categoryOf(preview[i]), size: 26, filled: true),
                                    ),
                                  ),
                              ],
                            ),
                          ),
                          const SizedBox(width: 6),
                          Text('$n opération${n > 1 ? 's' : ''}',
                              style: TextStyle(color: AppColors.muted, fontSize: 13, fontWeight: FontWeight.w600)),
                          AnimatedRotation(
                            turns: _open ? 0.5 : 0,
                            duration: const Duration(milliseconds: 300),
                            curve: Curves.easeOutBack,
                            child: Icon(Icons.expand_more_rounded, size: 20, color: AppColors.muted),
                          ),
                        ],
                      ),
                    ],
                  ),
                ),
                Column(
                  crossAxisAlignment: CrossAxisAlignment.end,
                  children: [
                    if (d.balanceCents != null)
                      Padding(
                        padding: const EdgeInsets.only(bottom: 6),
                        child: Text(money(d.balanceCents!),
                            style: TextStyle(
                                fontSize: 17,
                                fontWeight: FontWeight.w800,
                                fontFeatures: tabular,
                                color: d.balanceCents! < 0 ? AppColors.red : AppColors.ink)),
                      ),
                    AmountChip(d.deltaCents),
                  ],
                ),
              ],
            ),
          ),
          AnimatedSize(
            duration: const Duration(milliseconds: 340),
            curve: Curves.easeOutCubic,
            alignment: Alignment.topCenter,
            child: !_open
                ? const SizedBox(width: double.infinity)
                : Padding(
                    padding: const EdgeInsets.fromLTRB(10, 0, 10, 10),
                    child: Column(
                      children: [
                        const Divider(indent: 8, endIndent: 8),
                        const SizedBox(height: 4),
                        for (var i = 0; i < d.txs.length; i++)
                          FadeSlideIn(
                            delay: FadeSlideIn.stagger(i, stepMs: 45),
                            duration: const Duration(milliseconds: 360),
                            offset: 12,
                            child: TxTile(d.txs[i], onTap: () => showTxSheet(context, d.txs[i].id)),
                          ),
                      ],
                    ),
                  ),
          ),
        ],
      ),
    );
  }
}
