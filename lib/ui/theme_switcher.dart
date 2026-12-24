import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';

import '../store.dart';
import 'theme.dart';

final GlobalKey<ThemeSwitcherState> themeSwitcherKey = GlobalKey<ThemeSwitcherState>();

/// Sombre ou clair pour un mode 'system' / 'light' / 'dark'.
bool resolveDark(String mode) =>
    mode == 'dark' ||
    (mode == 'system' && WidgetsBinding.instance.platformDispatcher.platformBrightness == Brightness.dark);

/// Applique le thème clair / sombre à toute l'app, avec un dévoilement circulaire :
/// une capture de l'ancien écran s'efface par un cercle qui grandit depuis le doigt.
class ThemeSwitcher extends StatefulWidget {
  final WidgetBuilder builder;
  const ThemeSwitcher({super.key, required this.builder});

  @override
  State<ThemeSwitcher> createState() => ThemeSwitcherState();
}

class ThemeSwitcherState extends State<ThemeSwitcher> with WidgetsBindingObserver, SingleTickerProviderStateMixin {
  final GlobalKey _boundary = GlobalKey();
  late final AnimationController _reveal =
      AnimationController(vsync: this, duration: const Duration(milliseconds: 750));
  ui.Image? _snapshot;
  Offset? _origin;
  bool _busy = false;

  @override
  void initState() {
    super.initState();
    AppColors.dark = resolveDark(store.themeMode);
    WidgetsBinding.instance.addObserver(this);
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _reveal.dispose();
    _snapshot?.dispose();
    super.dispose();
  }

  @override
  void didChangePlatformBrightness() {
    if (store.themeMode == 'system') _apply(resolveDark('system'));
  }

  /// Change de mode depuis les réglages ; [origin] : position du doigt (coordonnées écran).
  Future<void> setMode(String mode, {Offset? origin}) async {
    await store.setThemeMode(mode);
    await _apply(resolveDark(mode), origin: origin);
  }

  Future<void> _apply(bool dark, {Offset? origin}) async {
    if (dark == AppColors.dark || _busy || !mounted) return;
    _busy = true;
    ui.Image? shot;
    try {
      final ro = _boundary.currentContext?.findRenderObject();
      if (ro is RenderRepaintBoundary) {
        shot = await ro.toImage(pixelRatio: View.of(context).devicePixelRatio);
      }
    } catch (_) {
      shot = null; // pas de capture : changement direct, sans animation
    }
    if (!mounted) {
      shot?.dispose();
      _busy = false;
      return;
    }
    setState(() {
      AppColors.dark = dark;
      _snapshot = shot;
      _origin = origin;
    });
    _rebuildAll();
    if (shot != null) {
      await _reveal.forward(from: 0);
      if (mounted) setState(() => _snapshot = null);
      shot.dispose();
    }
    _busy = false;
    // Choix changé pendant l'animation : on rattrape.
    final want = resolveDark(store.themeMode);
    if (mounted && want != AppColors.dark) await _apply(want);
  }

  /// Les couleurs neutres sont lues directement dans [AppColors] : tout l'arbre est reconstruit
  /// (l'état des écrans est conservé).
  void _rebuildAll() {
    void visit(Element e) {
      e.markNeedsBuild();
      e.visitChildren(visit);
    }

    (context as Element).visitChildren(visit);
  }

  @override
  Widget build(BuildContext context) {
    final snap = _snapshot;
    return Directionality(
      textDirection: TextDirection.ltr,
      child: Stack(
        fit: StackFit.expand,
        children: [
          RepaintBoundary(key: _boundary, child: widget.builder(context)),
          if (snap != null)
            Positioned.fill(
              child: IgnorePointer(
                child: AnimatedBuilder(
                  animation: _reveal,
                  builder: (context, _) => ClipPath(
                    clipper: _HoleClipper(_origin, Curves.easeInOutCubic.transform(_reveal.value)),
                    child: RawImage(image: snap, fit: BoxFit.fill),
                  ),
                ),
              ),
            ),
        ],
      ),
    );
  }
}

/// Tout l'écran sauf un disque centré sur [origin], de rayon croissant avec [t].
class _HoleClipper extends CustomClipper<Path> {
  final Offset? origin;
  final double t;
  _HoleClipper(this.origin, this.t);

  @override
  Path getClip(Size size) {
    final c = origin ?? Offset(size.width / 2, size.height / 2);
    final corners = [Offset.zero, Offset(size.width, 0), Offset(0, size.height), Offset(size.width, size.height)];
    final maxR = corners.map((p) => (p - c).distance).reduce(math.max);
    return Path()
      ..fillType = PathFillType.evenOdd
      ..addRect(Offset.zero & size)
      ..addOval(Rect.fromCircle(center: c, radius: maxR * t + 0.01));
  }

  @override
  bool shouldReclip(_HoleClipper old) => old.t != t || old.origin != origin;
}
