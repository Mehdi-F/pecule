import 'dart:async';

import 'package:app_links/app_links.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:intl/date_symbol_data_local.dart';
import 'package:intl/intl.dart';

import 'background.dart';
import 'bank/eb_client.dart';
import 'store.dart';
import 'ui/screens/activities.dart';
import 'ui/screens/analysis.dart';
import 'ui/screens/settings.dart';
import 'ui/theme.dart';
import 'ui/theme_switcher.dart';
import 'ui/widgets.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  await initializeDateFormatting('fr_FR');
  try {
    await initBackground();
  } catch (_) {
    // pas de tâches de fond disponibles : l'app fonctionne quand même
  }
  Intl.defaultLocale = 'fr_FR';
  // La base est ouverte avant le premier écran : le thème choisi (clair / sombre) s'applique d'emblée.
  storeReady = store.init();
  try {
    await storeReady;
  } catch (_) {
    // l'écran d'accueil affiche l'erreur
  }
  runApp(const PeculeApp());
}

late final Future<void> storeReady;

class PeculeApp extends StatelessWidget {
  const PeculeApp({super.key});

  @override
  Widget build(BuildContext context) {
    return ThemeSwitcher(
      key: themeSwitcherKey,
      builder: (context) => MaterialApp(
        title: 'Pécule',
        debugShowCheckedModeBanner: false,
        theme: buildTheme(),
        scaffoldMessengerKey: messengerKey,
        home: const HomeShell(),
      ),
    );
  }
}

class HomeShell extends StatefulWidget {
  const HomeShell({super.key});

  @override
  State<HomeShell> createState() => _HomeShellState();
}

class _HomeShellState extends State<HomeShell> with WidgetsBindingObserver {
  late final Future<void> _init = storeReady.then((_) {
    _mergeNotice();
    _autoSync();
  });

  /// Synchro discrète à l'ouverture si la dernière date de plus de 6 h.
  void _autoSync() {
    if (store.dailyNotif) ensureMorningScheduled().catchError((_) {});
    final last = store.ebLastSync;
    if (!store.bankConnected || store.bankExpired) return;
    if (last != null && DateTime.now().difference(last) < const Duration(hours: 6)) return;
    store
        .syncBank()
        .catchError((_) => const ImportSummary(0, 0, 'Banque', false))
        .then((_) => _mergeNotice());
  }

  /// Signale les doublons fusionnés automatiquement (au démarrage, au retour dans l'app, après une synchro).
  void _mergeNotice() {
    final msg = store.takeMergeNotice();
    if (msg == null) return;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      messengerKey.currentState?.showSnackBar(SnackBar(content: Text(msg)));
    });
  }
  int _index = 0;
  final AppLinks _appLinks = AppLinks();
  StreamSubscription<Uri>? _linkSub;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    // Retour pecule://auth?code=… après validation dans l'appli de la banque.
    _linkSub = _appLinks.uriLinkStream.listen(_onLink, onError: (_) {});
    _appLinks.getInitialLink().then((uri) {
      if (uri != null) _onLink(uri);
    }).catchError((_) {});
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state != AppLifecycleState.resumed) return;
    _init.then((_) async {
      await store.reload();
      _mergeNotice();
      _autoSync();
    });
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _linkSub?.cancel();
    super.dispose();
  }

  Future<void> _onLink(Uri uri) async {
    if (uri.scheme != 'pecule') return;
    await _init;
    final messenger = messengerKey.currentState;
    try {
      final r = await store.completeBankAuth(uri);
      if (r != null) {
        messenger?.showSnackBar(SnackBar(
          content: Text('Banque connectée · ${r.added} opération${r.added > 1 ? 's' : ''} récupérée${r.added > 1 ? 's' : ''}.'),
        ));
      }
    } on EbException catch (e) {
      messenger?.showSnackBar(SnackBar(
        duration: const Duration(seconds: 8),
        content: Text(e.message),
      ));
    }
  }

  @override
  Widget build(BuildContext context) {
    return FutureBuilder<void>(
      future: _init,
      builder: (context, snap) {
        if (snap.hasError) {
          return Scaffold(
            body: Center(
              child: Padding(
                padding: const EdgeInsets.all(24),
                child: Text('Erreur au démarrage : ${snap.error}', textAlign: TextAlign.center),
              ),
            ),
          );
        }
        if (snap.connectionState != ConnectionState.done) {
          return const Scaffold(body: Center(child: Rosette(size: 160)));
        }
        const screens = [ActivitiesScreen(), AnalysisScreen(), SettingsScreen()];
        return Scaffold(
          body: Stack(
            fit: StackFit.expand,
            children: [
              for (var i = 0; i < screens.length; i++)
                // Le fondu tourne toujours ; seules les animations internes de l'onglet caché sont en pause
                // (sinon l'onglet quitté restait figé, visible par-dessus les autres).
                IgnorePointer(
                  ignoring: i != _index,
                  child: AnimatedOpacity(
                    opacity: i == _index ? 1 : 0,
                    duration: const Duration(milliseconds: 260),
                    curve: Curves.easeOut,
                    child: AnimatedSlide(
                      offset: i == _index ? Offset.zero : const Offset(0, 0.025),
                      duration: const Duration(milliseconds: 320),
                      curve: Curves.easeOutCubic,
                      child: TickerMode(enabled: i == _index, child: screens[i]),
                    ),
                  ),
                ),
            ],
          ),
          bottomNavigationBar: _NavBar(
            index: _index,
            onChanged: (i) {
              if (i == _index) return;
              HapticFeedback.selectionClick();
              setState(() => _index = i);
            },
          ),
        );
      },
    );
  }
}

/// Barre de navigation : trois onglets texte, l'onglet actif posé sur une pastille de papier teinté.
class _NavBar extends StatelessWidget {
  final int index;
  final ValueChanged<int> onChanged;
  const _NavBar({required this.index, required this.onChanged});

  static const _items = ['Compte', 'Analyse', 'Réglages'];

  @override
  Widget build(BuildContext context) {
    return DecoratedBox(
      decoration: BoxDecoration(
        color: AppColors.bg,
        border: Border(top: BorderSide(color: AppColors.line)),
      ),
      child: SafeArea(
        top: false,
        child: SizedBox(
          height: 62,
          child: Row(
            mainAxisAlignment: MainAxisAlignment.spaceEvenly,
            children: [
              for (var i = 0; i < _items.length; i++)
                _NavItem(label: _items[i], selected: i == index, onTap: () => onChanged(i)),
            ],
          ),
        ),
      ),
    );
  }
}

class _NavItem extends StatelessWidget {
  final String label;
  final bool selected;
  final VoidCallback onTap;
  const _NavItem({required this.label, required this.selected, required this.onTap});

  @override
  Widget build(BuildContext context) {
    return Semantics(
      button: true,
      selected: selected,
      child: Material(
        color: selected ? AppColors.panel : Colors.transparent,
        borderRadius: BorderRadius.circular(5),
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          onTap: onTap,
          child: AnimatedContainer(
            duration: const Duration(milliseconds: 220),
            constraints: const BoxConstraints(minWidth: 92, minHeight: 44),
            padding: const EdgeInsets.symmetric(horizontal: 16),
            alignment: Alignment.center,
            child: Text(
              label,
              style: TextStyle(
                fontSize: 15,
                fontWeight: selected ? FontWeight.w700 : FontWeight.w500,
                color: selected ? AppColors.ink : AppColors.muted,
              ),
            ),
          ),
        ),
      ),
    );
  }
}
