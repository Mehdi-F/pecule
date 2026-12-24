import 'package:flutter/material.dart';

import '../../background.dart';
import '../../format.dart';
import '../../store.dart';
import '../import_flow.dart';
import '../theme.dart';
import '../theme_switcher.dart';
import '../widgets.dart';
import 'bank_sync.dart';
import 'duplicates.dart';
import 'tx_sheet.dart';

class SettingsScreen extends StatelessWidget {
  const SettingsScreen({super.key});

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: store,
      builder: (context, _) {
        final bal = store.currentBalance;
        final userRules = store.rules.where((r) => r.priority > 0).length;
        return Scaffold(
          appBar: AppBar(title: const Text('Réglages')),
          body: ListView(
            physics: const BouncingScrollPhysics(parent: AlwaysScrollableScrollPhysics()),
            padding: EdgeInsets.fromLTRB(16, 0, 16, 24 + MediaQuery.paddingOf(context).bottom),
            children: [
              const SectionTitle('APPARENCE'),
              const _ThemeChooser(),
              const SectionTitle('DONNÉES'),
              _Group(children: [
                _Item(
                  icon: Icons.file_upload_outlined,
                  color: AppColors.blue,
                  title: 'Importer un relevé',
                  subtitle: 'Relevé PDF LCL, CSV ou OFX · ${store.txs.length} opérations',
                  onTap: () => runImport(context),
                ),
                _Item(
                  icon: Icons.account_balance_wallet_outlined,
                  color: AppColors.cyan,
                  title: 'Solde actuel',
                  subtitle: bal == null ? 'Non renseigné' : money(bal),
                  onTap: () => editBalance(context),
                ),
              ]),
              const SectionTitle('SAUVEGARDE'),
              _Group(children: [
                _Item(
                  icon: Icons.save_alt_rounded,
                  color: AppColors.green,
                  title: 'Exporter mes données',
                  subtitle: store.lastExport == null
                      ? 'Jamais exporté · catégories, notes, remboursements, règles'
                      : 'Dernier export : ${shortDate(store.lastExport!)}',
                  onTap: () => runExport(context),
                ),
                _Item(
                  icon: Icons.restore_rounded,
                  color: AppColors.green,
                  title: 'Restaurer une sauvegarde',
                  subtitle: 'Remplace les données par celles d\'un fichier exporté',
                  onTap: () => runRestore(context),
                ),
              ]),
              const SectionTitle('SYNCHRO BANCAIRE'),
              _Group(children: [
                _Item(
                  icon: Icons.sync_rounded,
                  color: AppColors.primary,
                  title: 'Synchro avec ma banque',
                  subtitle: !store.hasBankApp
                      ? 'Non configurée · via Enable Banking'
                      : !store.bankConnected
                          ? 'Clé importée · banque à connecter'
                          : store.bankExpired
                              ? 'Accès expiré · à reconnecter'
                              : '${store.ebAspsp ?? 'Banque'} connectée',
                  onTap: () => Navigator.of(context).push(MaterialPageRoute<void>(builder: (_) => const BankSyncScreen())),
                ),
              ]),
              const SectionTitle('AUTOMATIQUE'),
              _Group(children: [
                SwitchListTile(
                  secondary: const IconBubble(Icons.notifications_active_rounded, color: AppColors.orange, size: 40),
                  title: Text('Solde chaque matin', style: TextStyle(fontWeight: FontWeight.w700, color: AppColors.ink)),
                  subtitle: Text(store.dailyNotif
                      ? 'Synchro + notification vers ${store.dailyNotifHour} h'
                      : 'Synchro automatique et notification de ton solde'),
                  value: store.dailyNotif,
                  onChanged: (on) => _toggleDaily(context, on),
                ),
                if (store.dailyNotif) ...[
                  _Item(
                    icon: Icons.schedule_rounded,
                  color: AppColors.orange,
                    title: 'Heure de la notification',
                    subtitle: '${store.dailyNotifHour} h (Android peut la décaler de quelques minutes)',
                    onTap: () => _pickHour(context),
                  ),
                  _Item(
                    icon: Icons.play_circle_outline_rounded,
                  color: AppColors.orange,
                    title: 'Tester maintenant',
                    subtitle: 'Synchronise et envoie la notification tout de suite',
                    onTap: () async {
                      final r = await runMorningSync(force: true);
                      if (context.mounted) toast(context, _cap(r));
                    },
                  ),
                  const _BatteryItem(),
                  ListTile(
                    leading: IconBubble(Icons.history_rounded, color: AppColors.muted, size: 40),
                    title: const Text('Dernier passage en arrière-plan', style: TextStyle(fontSize: 14)),
                    subtitle: Text(store.bgLastRun == null
                        ? 'Pas encore (le premier passage a lieu dans l\'heure qui suit)'
                        : '${_when(store.bgLastRun!)} · ${store.bgLastResult ?? ''}'),
                  ),
                ],
                SwitchListTile(
                  secondary: const IconBubble(Icons.work_rounded, color: AppColors.orange, size: 40),
                  title: Text('Salaire de fin de mois', style: TextStyle(fontWeight: FontWeight.w700, color: AppColors.ink)),
                  subtitle: Text(store.salaryShift
                      ? 'Reçu à partir du ${store.salaryShiftDay} : compté dans le mois suivant'
                      : 'Compter le salaire reçu en fin de mois dans le mois suivant'),
                  value: store.salaryShift,
                  onChanged: (on) => store.setSalaryShift(on),
                ),
                if (store.salaryShift)
                  _Item(
                    icon: Icons.event_rounded,
                  color: AppColors.orange,
                    title: 'À partir du…',
                    subtitle: 'Le ${store.salaryShiftDay} du mois',
                    onTap: () => _pickShiftDay(context),
                  ),
              ]),
              const SectionTitle('BUDGET & CATÉGORIES'),
              _Group(children: [
                _Item(
                  icon: Icons.pie_chart_outline_rounded,
                  color: AppColors.pink,
                  title: 'Budget mensuel',
                  subtitle: store.budgetCents == null ? 'Non défini' : money(store.budgetCents!),
                  onTap: () => editBudget(context),
                ),
                _Item(
                  icon: Icons.category_outlined,
                  color: AppColors.pink,
                  title: 'Nouvelle catégorie',
                  subtitle: '${store.categories.length} catégories',
                  onTap: () => createCategoryDialog(context),
                ),
                _Item(
                  icon: Icons.copy_all_rounded,
                  color: AppColors.yellow,
                  title: 'Doublons possibles',
                  subtitle: '${store.suspectedDuplicates().length} à vérifier',
                  onTap: () => Navigator.of(context).push(MaterialPageRoute<void>(builder: (_) => const DuplicatesScreen())),
                ),
                _Item(
                  icon: Icons.rule_rounded,
                  color: AppColors.pink,
                  title: 'Règles de catégorisation',
                  subtitle: '$userRules perso · ${store.rules.length - userRules} par défaut',
                  onTap: () => Navigator.of(context).push(MaterialPageRoute<void>(builder: (_) => const RulesScreen())),
                ),
              ]),
              const SectionTitle('AIDE'),
              AppCard(
                gradient: LinearGradient(
                    colors: AppColors.dark
                        ? const [Color(0xFF241D45), Color(0xFF33182B)]
                        : const [Color(0xFFF1ECFF), Color(0xFFFFEEF6)]),
                shadow: false,
                child: Text(
                  'Le plus simple : télécharge tes relevés de compte PDF depuis l\'appli ou le site LCL '
                  '(Documents → Relevés de compte de dépôt) et importe-les ici, plusieurs à la fois si tu veux. '
                  'Le solde de fin de relevé est repris automatiquement. Les fichiers CSV et OFX sont aussi acceptés. '
                  'Réimporter une période déjà importée ne crée pas de doublons (garde le même format d\'un import à l\'autre).\n\n'
                  'Pour lier un remboursement : ouvre une dépense (ou l\'entrée d\'argent), puis « Lier un remboursement ». '
                  'Les analyses et le budget comptent alors le montant net.',
                  style: TextStyle(color: AppColors.dark ? const Color(0xFFC9C3E0) : const Color(0xFF5A5470), height: 1.45),
                ),
              ),
              const SectionTitle('ZONE SENSIBLE'),
              _Group(children: [
                _Item(
                  icon: Icons.delete_forever_outlined,
                  title: 'Effacer toutes les opérations',
                  subtitle: 'Garde tes catégories, règles et budget',
                  danger: true,
                  onTap: () async {
                    final ok = await confirmDialog(context, 'Tout effacer ?',
                        'Les opérations et les remboursements liés seront supprimés de l\'app.',
                        ok: 'Effacer');
                    if (ok) await store.clearTransactions();
                  },
                ),
              ]),
              const SizedBox(height: 12),
              Column(
                children: [
                  Floating(amplitude: 5, child: AppLogo(size: 56)),
                  SizedBox(height: 10),
                  Text('Pécule', style: TextStyle(fontWeight: FontWeight.w800, fontSize: 16, color: AppColors.ink)),
                  Text('Tes données restent sur ce téléphone.', style: TextStyle(color: AppColors.muted, fontSize: 12)),
                ],
              ),
            ],
          ),
        );
      },
    );
  }
}

String _cap(String s) => s.isEmpty ? s : s[0].toUpperCase() + s.substring(1);

String _when(DateTime d) {
  final now = DateTime.now();
  final hm = '${d.hour.toString().padLeft(2, '0')}:${d.minute.toString().padLeft(2, '0')}';
  if (d.year == now.year && d.month == now.month && d.day == now.day) return 'Aujourd\'hui $hm';
  final y = now.subtract(const Duration(days: 1));
  if (d.year == y.year && d.month == y.month && d.day == y.day) return 'Hier $hm';
  return '${shortDate(d)} $hm';
}

/// Exemption d'optimisation de batterie : indispensable sur certains téléphones (Samsung…)
/// pour que la synchro du matin tourne vraiment en arrière-plan.
class _BatteryItem extends StatefulWidget {
  const _BatteryItem();

  @override
  State<_BatteryItem> createState() => _BatteryItemState();
}

class _BatteryItemState extends State<_BatteryItem> {
  bool? _ok;

  @override
  void initState() {
    super.initState();
    isBatteryUnrestricted().then((v) {
      if (mounted) setState(() => _ok = v);
    });
  }

  @override
  Widget build(BuildContext context) {
    final ok = _ok ?? false;
    return ListTile(
      leading: IconBubble(ok ? Icons.battery_full_rounded : Icons.battery_alert_rounded,
          color: ok ? AppColors.green : AppColors.red, size: 40),
      title: Text(ok ? 'Arrière-plan autorisé' : 'Autoriser en arrière-plan',
          style: TextStyle(fontWeight: FontWeight.w600, color: AppColors.ink)),
      subtitle: Text(ok
          ? 'Pécule n\'est pas limité par l\'économie de batterie'
          : 'Sinon Android peut bloquer la synchro du matin'),
      trailing: ok ? null : const Icon(Icons.chevron_right_rounded),
      onTap: ok
          ? null
          : () async {
              final v = await requestBatteryUnrestricted();
              if (mounted) setState(() => _ok = v);
            },
    );
  }
}

Future<void> _toggleDaily(BuildContext context, bool on) async {
  if (!on) {
    await store.setDailyNotif(false);
    await cancelMorning();
    return;
  }
  final granted = await requestNotificationPermission();
  if (!granted) {
    if (context.mounted) toast(context, 'Autorise les notifications de Pécule dans les réglages Android.');
    return;
  }
  await store.setDailyNotif(true);
  await scheduleMorning(store.dailyNotifHour);
  if (!await isBatteryUnrestricted()) await requestBatteryUnrestricted();
  if (context.mounted && !store.bankConnected) {
    toast(context, 'Connecte ta banque (Synchro bancaire) pour un solde à jour chaque matin.');
  }
}

Future<void> _pickHour(BuildContext context) async {
  final h = await showDialog<int>(
    context: context,
    builder: (ctx) => SimpleDialog(
      title: const Text('Heure de la notification'),
      children: [
        for (final h in [6, 7, 8, 9, 10, 12, 18, 20])
          SimpleDialogOption(onPressed: () => Navigator.pop(ctx, h), child: Text('$h h')),
      ],
    ),
  );
  if (h == null) return;
  await store.setDailyNotif(true, hour: h);
  await scheduleMorning(h);
}

Future<void> _pickShiftDay(BuildContext context) async {
  final d = await showDialog<int>(
    context: context,
    builder: (ctx) => SimpleDialog(
      title: const Text('Salaire compté le mois suivant à partir du…'),
      children: [
        for (final d in [20, 22, 24, 25, 26, 27, 28])
          SimpleDialogOption(onPressed: () => Navigator.pop(ctx, d), child: Text('$d du mois')),
      ],
    ),
  );
  if (d != null) await store.setSalaryShift(true, day: d);
}

class _Group extends StatelessWidget {
  final List<Widget> children;
  const _Group({required this.children});

  @override
  Widget build(BuildContext context) => AppCard(
        padding: const EdgeInsets.symmetric(vertical: 8),
        child: Column(children: children),
      );
}

class _Item extends StatelessWidget {
  final IconData icon;
  final String title;
  final String subtitle;
  final VoidCallback onTap;
  final bool danger;
  final Color? color;
  const _Item({
    required this.icon,
    required this.title,
    required this.subtitle,
    required this.onTap,
    this.danger = false,
    this.color,
  });

  @override
  Widget build(BuildContext context) => ListTile(
        contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 2),
        leading: IconBubble(icon, color: danger ? AppColors.red : (color ?? AppColors.primary), size: 40),
        title: Text(title, style: TextStyle(fontWeight: FontWeight.w700, color: danger ? AppColors.red : AppColors.ink)),
        subtitle: Text(subtitle),
        trailing: Icon(Icons.chevron_right_rounded, color: AppColors.muted),
        onTap: onTap,
      );
}

class RulesScreen extends StatelessWidget {
  const RulesScreen({super.key});

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: store,
      builder: (context, _) {
        final rules = store.sortedRules;
        return Scaffold(
          appBar: AppBar(
            title: Text('Règles', style: TextStyle(fontSize: 22, fontWeight: FontWeight.w800, color: AppColors.ink)),
          ),
          body: ListView.builder(
            padding: EdgeInsets.fromLTRB(16, 4, 16, 24 + MediaQuery.paddingOf(context).bottom),
            itemCount: rules.length + 1,
            itemBuilder: (context, i) {
              if (i == 0) {
                return Padding(
                  padding: EdgeInsets.only(bottom: 12),
                  child: Text(
                    'Une règle range automatiquement les opérations dont le libellé contient le mot-clé. '
                    'Tes règles perso passent avant celles par défaut. Supprimer une règle ne change pas les opérations déjà rangées.',
                    style: TextStyle(color: AppColors.muted),
                  ),
                );
              }
              final r = rules[i - 1];
              final cat = store.categories[r.categoryId] ?? Store.unknownCategory;
              return AppCard(
                padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 4),
                margin: const EdgeInsets.only(bottom: 8),
                child: ListTile(
                  contentPadding: EdgeInsets.zero,
                  leading: CategoryAvatar(cat, size: 36),
                  title: Text(r.keyword, style: const TextStyle(fontWeight: FontWeight.w600)),
                  subtitle: Text('${cat.parentId == null ? cat.name : '${store.topOf(cat).name} › ${cat.name}'}${r.priority > 0 ? ' · perso' : ''}'),
                  trailing: IconButton(
                    icon: const Icon(Icons.delete_outline_rounded),
                    onPressed: () => store.deleteRule(r),
                  ),
                ),
              );
            },
          ),
        );
      },
    );
  }
}

/// Choix du thème : Auto (comme le téléphone), Clair, Sombre.
class _ThemeChooser extends StatelessWidget {
  const _ThemeChooser();

  static const _modes = [
    ('system', Icons.brightness_auto_rounded, 'Auto'),
    ('light', Icons.light_mode_rounded, 'Clair'),
    ('dark', Icons.dark_mode_rounded, 'Sombre'),
  ];

  @override
  Widget build(BuildContext context) => ListenableBuilder(listenable: store, builder: (context, _) => _build(context));

  Widget _build(BuildContext context) {
    return AppCard(
      padding: const EdgeInsets.all(8),
      child: Row(
        children: [
          for (final (mode, icon, label) in _modes)
            Expanded(
              child: Pressable(
                scale: 0.94,
                child: GestureDetector(
                  behavior: HitTestBehavior.opaque,
                  onTapUp: (d) => themeSwitcherKey.currentState?.setMode(mode, origin: d.globalPosition),
                  child: AnimatedContainer(
                    duration: const Duration(milliseconds: 300),
                    curve: Curves.easeOutCubic,
                    margin: const EdgeInsets.all(4),
                    padding: const EdgeInsets.symmetric(vertical: 14),
                    decoration: BoxDecoration(
                      gradient: store.themeMode == mode ? AppGradients.primary : null,
                      color: store.themeMode == mode ? null : AppColors.bg,
                      borderRadius: BorderRadius.circular(18),
                      boxShadow: store.themeMode == mode
                          ? [BoxShadow(color: AppColors.primary.withValues(alpha: 0.35), blurRadius: 12, offset: const Offset(0, 4))]
                          : null,
                    ),
                    child: Column(
                      children: [
                        Icon(icon, color: store.themeMode == mode ? Colors.white : AppColors.muted),
                        const SizedBox(height: 6),
                        Text(label,
                            style: TextStyle(
                                fontWeight: FontWeight.w700,
                                color: store.themeMode == mode ? Colors.white : AppColors.ink)),
                      ],
                    ),
                  ),
                ),
              ),
            ),
        ],
      ),
    );
  }
}
