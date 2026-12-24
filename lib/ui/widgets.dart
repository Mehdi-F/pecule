import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../format.dart';
import '../importer.dart' show parseAmountCents;
import '../models.dart';
import '../store.dart';
import 'theme.dart';

/// Messages globaux (ex. retour de la banque reçu hors de l'écran de synchro).
final GlobalKey<ScaffoldMessengerState> messengerKey = GlobalKey<ScaffoldMessengerState>();

// ---------------------------------------------------------------- mouvement

/// Léger enfoncement au toucher (sans interférer avec les gestes de l'enfant).
class Pressable extends StatefulWidget {
  final Widget child;
  final double scale;
  final bool enabled;
  const Pressable({super.key, required this.child, this.scale = 0.98, this.enabled = true});

  @override
  State<Pressable> createState() => _PressableState();
}

class _PressableState extends State<Pressable> {
  bool _down = false;
  Offset? _start;

  void _set(bool v) {
    if (_down != v && mounted) setState(() => _down = v);
  }

  @override
  Widget build(BuildContext context) {
    if (!widget.enabled) return widget.child;
    return Listener(
      onPointerDown: (e) {
        _start = e.position;
        _set(true);
      },
      onPointerMove: (e) {
        if (_start != null && (e.position - _start!).distance > 10) _set(false);
      },
      onPointerUp: (_) => _set(false),
      onPointerCancel: (_) => _set(false),
      child: AnimatedScale(
        scale: _down ? widget.scale : 1,
        duration: Duration(milliseconds: _down ? 80 : 180),
        curve: Curves.easeOut,
        child: widget.child,
      ),
    );
  }
}

/// Apparition en fondu + léger glissement (pour ce qui s'ouvre à la demande).
class FadeSlideIn extends StatefulWidget {
  final Widget child;
  final Duration delay;
  final Duration duration;
  final double offset;
  const FadeSlideIn({
    super.key,
    required this.child,
    this.delay = Duration.zero,
    this.duration = const Duration(milliseconds: 320),
    this.offset = 10,
  });

  /// Délai en cascade pour le i-ème élément d'une liste qui s'ouvre.
  static Duration stagger(int i, {int max = 8, int stepMs = 40}) =>
      Duration(milliseconds: i < max ? i * stepMs : 0);

  @override
  State<FadeSlideIn> createState() => _FadeSlideInState();
}

class _FadeSlideInState extends State<FadeSlideIn> with SingleTickerProviderStateMixin {
  late final AnimationController _c = AnimationController(vsync: this, duration: widget.duration);
  late final Animation<double> _a = CurvedAnimation(parent: _c, curve: Curves.easeOutCubic);
  Timer? _timer;

  @override
  void initState() {
    super.initState();
    if (widget.delay == Duration.zero) {
      _c.forward();
    } else {
      _timer = Timer(widget.delay, () {
        if (mounted) _c.forward();
      });
    }
  }

  @override
  void dispose() {
    _timer?.cancel();
    _c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    if (MediaQuery.disableAnimationsOf(context)) return widget.child;
    return FadeTransition(
      opacity: _a,
      child: AnimatedBuilder(
        animation: _a,
        child: widget.child,
        builder: (context, child) =>
            Transform.translate(offset: Offset(0, widget.offset * (1 - _a.value)), child: child),
      ),
    );
  }
}

/// Montant qui roule jusqu'à sa nouvelle valeur quand il change (après une synchro, par exemple).
class AnimatedMoney extends StatelessWidget {
  final int cents;
  final TextStyle style;
  final bool signed;
  final bool fromZero;
  final Duration duration;
  final TextAlign? textAlign;
  const AnimatedMoney(
    this.cents, {
    super.key,
    required this.style,
    this.signed = false,
    this.fromZero = false,
    this.duration = const Duration(milliseconds: 700),
    this.textAlign,
  });

  @override
  Widget build(BuildContext context) {
    final end = cents.toDouble();
    return TweenAnimationBuilder<double>(
      tween: Tween(begin: fromZero ? 0 : end, end: end),
      duration: MediaQuery.disableAnimationsOf(context) ? Duration.zero : duration,
      curve: Curves.easeOutCubic,
      builder: (context, v, _) => Text(
        signed ? signedMoney(v.round()) : money(v.round()),
        textAlign: textAlign,
        maxLines: 1,
        style: style.copyWith(fontFeatures: tabular),
      ),
    );
  }
}

/// Icône qui tourne tant que [spinning] est vrai (synchro en cours).
class SpinningIcon extends StatefulWidget {
  final IconData icon;
  final bool spinning;
  final Color? color;
  final double size;
  const SpinningIcon(this.icon, {super.key, required this.spinning, this.color, this.size = 20});

  @override
  State<SpinningIcon> createState() => _SpinningIconState();
}

class _SpinningIconState extends State<SpinningIcon> with SingleTickerProviderStateMixin {
  late final AnimationController _c = AnimationController(vsync: this, duration: const Duration(milliseconds: 900));

  @override
  void initState() {
    super.initState();
    if (widget.spinning) _c.repeat();
  }

  @override
  void didUpdateWidget(SpinningIcon old) {
    super.didUpdateWidget(old);
    if (widget.spinning && !_c.isAnimating) {
      _c.repeat();
    } else if (!widget.spinning && _c.isAnimating) {
      _c.forward(from: _c.value).then((_) => _c.reset());
    }
  }

  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => RotationTransition(
        turns: _c,
        child: Icon(widget.icon, color: widget.color ?? AppColors.ink, size: widget.size),
      );
}

/// Flottement doux de haut en bas (logo).
class Floating extends StatefulWidget {
  final Widget child;
  final double amplitude;
  const Floating({super.key, required this.child, this.amplitude = 6});

  @override
  State<Floating> createState() => _FloatingState();
}

class _FloatingState extends State<Floating> with SingleTickerProviderStateMixin {
  late final AnimationController _c =
      AnimationController(vsync: this, duration: const Duration(milliseconds: 2800))..repeat();

  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    if (MediaQuery.disableAnimationsOf(context)) return widget.child;
    return AnimatedBuilder(
      animation: _c,
      child: widget.child,
      builder: (context, child) => Transform.translate(
        offset: Offset(0, math.sin(_c.value * 2 * math.pi) * widget.amplitude),
        child: child,
      ),
    );
  }
}

// ---------------------------------------------------------------- billet

/// Rosace guillochée (motif d'impression de sécurité des billets), qui tourne très lentement.
class Rosette extends StatefulWidget {
  final double size;
  final bool animate;
  const Rosette({super.key, this.size = 230, this.animate = true});

  @override
  State<Rosette> createState() => _RosetteState();
}

class _RosetteState extends State<Rosette> with SingleTickerProviderStateMixin {
  late final AnimationController _c = AnimationController(vsync: this, duration: const Duration(seconds: 120));

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final still = !widget.animate || MediaQuery.disableAnimationsOf(context);
    if (still) {
      _c.stop();
    } else if (!_c.isAnimating) {
      _c.repeat();
    }
  }

  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return RepaintBoundary(
      child: SizedBox.square(
        dimension: widget.size,
        child: CustomPaint(painter: _RosettePainter(_c, AppColors.dark)),
      ),
    );
  }
}

class _RosettePainter extends CustomPainter {
  final Animation<double> turn;
  final bool dark;
  _RosettePainter(this.turn, this.dark) : super(repaint: turn);

  // Hypotrochoïdes en coordonnées « unité » (rayon ~1), calculées une fois.
  static final List<Path> _curves = [
    _hypo(96, 26, 34, 1.00, 0.00, 70),
    _hypo(96, 26, 44, 0.88, 0.21, 70),
    _hypo(80, 19, 50, 0.64, 0.40, 60),
    _hypo(80, 19, 58, 0.45, 0.90, 60),
  ];

  static Path _hypo(int bigR, int r, double d, double scale, double rot, int steps) {
    int gcd(int a, int b) => b == 0 ? a : gcd(b, a % b);
    final turns = r ~/ gcd(bigR, r);
    final n = steps * turns;
    final k = (bigR - r) + d; // rayon maximal, pour normaliser
    final path = Path();
    for (var i = 0; i <= n; i++) {
      final t = 2 * math.pi * turns * i / n;
      final x = (bigR - r) * math.cos(t) + d * math.cos((bigR - r) / r * t);
      final y = (bigR - r) * math.sin(t) - d * math.sin((bigR - r) / r * t);
      final xr = x * math.cos(rot) - y * math.sin(rot);
      final yr = x * math.sin(rot) + y * math.cos(rot);
      final px = xr / k * scale, py = yr / k * scale;
      if (i == 0) {
        path.moveTo(px, py);
      } else {
        path.lineTo(px, py);
      }
    }
    return path;
  }

  @override
  void paint(Canvas canvas, Size size) {
    final radius = size.shortestSide / 2;
    canvas.save();
    canvas.translate(size.width / 2, size.height / 2);
    canvas.rotate(turn.value * 2 * math.pi);
    canvas.scale(radius);
    final colors = [
      AppColors.blue.withValues(alpha: dark ? 0.55 : 0.75),
      AppColors.blue.withValues(alpha: dark ? 0.40 : 0.55),
      AppColors.orange.withValues(alpha: dark ? 0.55 : 0.70),
      AppColors.green.withValues(alpha: dark ? 0.60 : 0.70),
    ];
    for (var i = 0; i < _curves.length; i++) {
      final p = Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 0.7 / radius
        ..isAntiAlias = true
        ..color = colors[i];
      canvas.drawPath(_curves[i], p);
    }
    canvas.restore();
  }

  @override
  bool shouldRepaint(_RosettePainter old) => old.dark != dark;
}

/// Ligne de micro-texte « pécule pécule … » (micro-impression des billets).
class Microprint extends StatelessWidget {
  const Microprint({super.key});

  @override
  Widget build(BuildContext context) {
    return ExcludeSemantics(
      child: Text(
        List.filled(40, 'pécule').join(' '),
        maxLines: 1,
        softWrap: false,
        overflow: TextOverflow.clip,
        style: TextStyle(fontSize: 6, letterSpacing: 1.1, color: AppColors.muted.withValues(alpha: 0.75)),
      ),
    );
  }
}

/// Fil de sécurité vertical : une bande par part (couleur, poids).
class SecurityThread extends StatelessWidget {
  final List<(Color, int)> parts;
  final double width;
  const SecurityThread({super.key, required this.parts, this.width = 8});

  @override
  Widget build(BuildContext context) {
    final shown = parts.where((p) => p.$2 > 0).toList();
    return SizedBox(
      width: width,
      child: shown.isEmpty
          ? ColoredBox(color: AppColors.lineStrong)
          : Column(
              children: [
                for (final (c, w) in shown) Expanded(flex: math.max(1, w ~/ 100), child: ColoredBox(color: c)),
              ],
            ),
    );
  }
}

/// Talon de ticket : une souche à gauche (la date), une ligne de perforation, le contenu à droite.
class Stub extends StatelessWidget {
  final Widget leading;
  final Widget child;
  final VoidCallback? onTap;
  final double leadingWidth;
  const Stub({super.key, required this.leading, required this.child, this.onTap, this.leadingWidth = 64});

  @override
  Widget build(BuildContext context) {
    final r = BorderRadius.circular(5);
    final body = Material(
      color: AppColors.card,
      borderRadius: r,
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: onTap,
        child: IntrinsicHeight(
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              SizedBox(width: leadingWidth, child: Center(child: leading)),
              CustomPaint(size: const Size(2, 0), painter: _Perforation(AppColors.lineStrong)),
              Expanded(child: child),
            ],
          ),
        ),
      ),
    );
    // Encoches rondes en haut et en bas de la perforation.
    return Stack(
      clipBehavior: Clip.none,
      children: [
        body,
        Positioned(left: leadingWidth - 5, top: -6, child: const _Notch()),
        Positioned(left: leadingWidth - 5, bottom: -6, child: const _Notch()),
      ],
    );
  }
}

class _Notch extends StatelessWidget {
  const _Notch();

  @override
  Widget build(BuildContext context) => IgnorePointer(
        child: Container(
          width: 12,
          height: 12,
          decoration: BoxDecoration(color: AppColors.bg, shape: BoxShape.circle),
        ),
      );
}

class _Perforation extends CustomPainter {
  final Color color;
  _Perforation(this.color);

  @override
  void paint(Canvas canvas, Size size) {
    final p = Paint()
      ..color = color
      ..strokeWidth = 2
      ..strokeCap = StrokeCap.round;
    for (double y = 8; y < size.height - 6; y += 7) {
      canvas.drawLine(Offset(1, y), Offset(1, math.min(y + 3, size.height - 6)), p);
    }
  }

  @override
  bool shouldRepaint(_Perforation old) => old.color != color;
}

// ---------------------------------------------------------------- briques

/// Bloc posé sur le papier : fond clair, filet fin, coins à peine arrondis.
class AppCard extends StatelessWidget {
  final Widget child;
  final EdgeInsetsGeometry padding;
  final VoidCallback? onTap;
  final EdgeInsetsGeometry margin;
  final Color? color;
  final Gradient? gradient;
  final double radius;
  final bool shadow; // conservé pour les anciens appels : un filet remplace l'ombre

  const AppCard({
    super.key,
    required this.child,
    this.padding = const EdgeInsets.all(18),
    this.margin = const EdgeInsets.only(bottom: 12),
    this.onTap,
    this.color,
    this.gradient,
    this.radius = 6,
    this.shadow = true,
  });

  @override
  Widget build(BuildContext context) {
    final r = BorderRadius.circular(radius);
    Widget card = DecoratedBox(
      decoration: BoxDecoration(
        color: gradient == null ? (color ?? AppColors.card) : null,
        gradient: gradient,
        borderRadius: r,
        border: Border.all(color: AppColors.line),
      ),
      child: ClipRRect(
        borderRadius: r,
        child: Material(
          type: MaterialType.transparency,
          child: InkWell(onTap: onTap, child: Padding(padding: padding, child: child)),
        ),
      ),
    );
    if (onTap != null) card = Pressable(child: card);
    return Padding(padding: margin, child: card);
  }
}

/// Petit billet : rectangle aux proportions d'un billet, cadre intérieur, icône au centre.
class IconBubble extends StatelessWidget {
  final IconData icon;
  final Color color;
  final double size;
  final bool filled;
  const IconBubble(this.icon, {super.key, required this.color, this.size = 40, this.filled = false});

  @override
  Widget build(BuildContext context) {
    final w = size * 1.2, h = size * 0.8;
    final frame = math.max(2.0, size * 0.07);
    return SizedBox(
      width: w,
      height: h,
      child: DecoratedBox(
        decoration: BoxDecoration(
          color: filled ? color : wash(color, AppColors.dark ? 0.28 : 0.18),
          borderRadius: BorderRadius.circular(size * 0.08),
        ),
        child: Padding(
          padding: EdgeInsets.all(frame),
          child: DecoratedBox(
            decoration: BoxDecoration(
              border: Border.all(
                color: filled ? Colors.white.withValues(alpha: 0.45) : color.withValues(alpha: 0.55),
                width: 1,
              ),
              borderRadius: BorderRadius.circular(size * 0.05),
            ),
            child: Center(child: Icon(icon, color: filled ? Colors.white : color, size: size * 0.42)),
          ),
        ),
      ),
    );
  }
}

/// Petit billet aux couleurs de la catégorie.
class CategoryAvatar extends StatelessWidget {
  final Category category;
  final double size;
  final bool filled;
  const CategoryAvatar(this.category, {super.key, this.size = 40, this.filled = false});

  @override
  Widget build(BuildContext context) =>
      IconBubble(iconFor(category.icon), color: noteColor(category.color), size: size, filled: filled);
}

/// Montant signé dans un cartouche discret.
class AmountChip extends StatelessWidget {
  final int cents;
  const AmountChip(this.cents, {super.key});

  @override
  Widget build(BuildContext context) {
    final pos = cents > 0;
    final neutral = cents == 0;
    final fg = neutral ? AppColors.muted : (pos ? AppColors.green : AppColors.ink);
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 3),
      decoration: BoxDecoration(
        color: pos ? AppColors.greenBg : AppColors.bg,
        borderRadius: BorderRadius.circular(3),
        border: Border.all(color: pos ? AppColors.green.withValues(alpha: 0.35) : AppColors.line),
      ),
      child: Text(
        signedMoney(cents),
        style: TextStyle(fontWeight: FontWeight.w700, fontSize: 13, color: fg, fontFeatures: tabular),
      ),
    );
  }
}

/// Titre de section en Big Shoulders, en minuscules (« Données », pas « DONNÉES »).
class SectionTitle extends StatelessWidget {
  final String text;
  final Widget? trailing;
  const SectionTitle(this.text, {super.key, this.trailing});

  static String _sentence(String s) {
    if (s.isEmpty || s != s.toUpperCase()) return s;
    final lower = s.toLowerCase();
    return lower[0].toUpperCase() + lower.substring(1);
  }

  @override
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsets.fromLTRB(2, 18, 2, 10),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.baseline,
          textBaseline: TextBaseline.alphabetic,
          children: [
            Expanded(child: Text(_sentence(text), style: display(24, weight: FontWeight.w700))),
            if (trailing != null) trailing!,
          ],
        ),
      );
}

/// Bouton rond cerclé des barres de titre.
class RoundIconButton extends StatelessWidget {
  final IconData icon;
  final VoidCallback? onPressed;
  final String? tooltip;
  final Widget? child;
  const RoundIconButton({super.key, required this.icon, this.onPressed, this.tooltip, this.child});

  @override
  Widget build(BuildContext context) {
    Widget b = Material(
      color: Colors.transparent,
      shape: CircleBorder(side: BorderSide(color: AppColors.lineStrong)),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: onPressed,
        child: SizedBox(
          width: 44,
          height: 44,
          child: Center(child: child ?? Icon(icon, color: AppColors.ink, size: 20)),
        ),
      ),
    );
    b = Semantics(button: true, label: tooltip, child: b);
    if (tooltip != null) b = Tooltip(message: tooltip!, child: b);
    return Padding(padding: const EdgeInsets.only(right: 8), child: b);
  }
}

/// Bouton principal : encre pleine.
class PrimaryButton extends StatelessWidget {
  final String label;
  final IconData? icon;
  final VoidCallback? onPressed;
  const PrimaryButton({super.key, required this.label, this.icon, this.onPressed});

  @override
  Widget build(BuildContext context) {
    return FilledButton(
      onPressed: onPressed,
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          if (icon != null) ...[Icon(icon, size: 20), const SizedBox(width: 8)],
          Text(label),
        ],
      ),
    );
  }
}

/// Ligne d'opération réutilisée partout.
class TxTile extends StatelessWidget {
  final Tx tx;
  final VoidCallback? onTap;
  final bool showDate;
  final Widget? trailing;

  const TxTile(this.tx, {super.key, this.onTap, this.showDate = false, this.trailing});

  @override
  Widget build(BuildContext context) {
    final cat = store.categoryOf(tx);
    final reimb = tx.isExpense ? store.reimbursed(tx) : store.allocated(tx);
    final subtitle = <String>[
      if (showDate) shortDate(tx.date),
      cat.name,
      if (tx.excluded) 'exclue',
    ].join(', ');
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(5),
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 9, horizontal: 4),
        child: Row(
          children: [
            CategoryAvatar(cat, filled: true, size: 38),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(tx.label,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(fontWeight: FontWeight.w600, color: AppColors.ink, fontSize: 15)),
                  const SizedBox(height: 2),
                  Text(subtitle,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(color: AppColors.muted, fontSize: 13)),
                ],
              ),
            ),
            const SizedBox(width: 8),
            trailing ??
                Column(
                  crossAxisAlignment: CrossAxisAlignment.end,
                  children: [
                    Text(
                      signedMoney(tx.amountCents),
                      style: TextStyle(
                        fontWeight: FontWeight.w700,
                        fontSize: 15,
                        fontFeatures: tabular,
                        color: tx.isExpense ? AppColors.ink : AppColors.green,
                      ),
                    ),
                    if (reimb > 0)
                      Padding(
                        padding: const EdgeInsets.only(top: 2),
                        child: Text(
                          tx.isExpense ? 'net ${signedMoney(store.netCents(tx))}' : 'affecté ${money(reimb)}',
                          style: TextStyle(fontSize: 12, color: AppColors.primary, fontWeight: FontWeight.w600),
                        ),
                      ),
                  ],
                ),
          ],
        ),
      ),
    );
  }
}

/// Sélecteur segmenté : une pastille d'encre glisse sous l'option choisie.
class PillToggle extends StatelessWidget {
  final List<String> labels;
  final int index;
  final ValueChanged<int> onChanged;
  const PillToggle({super.key, required this.labels, required this.index, required this.onChanged});

  @override
  Widget build(BuildContext context) {
    final n = labels.length;
    return Container(
      height: 44,
      padding: const EdgeInsets.all(3),
      decoration: BoxDecoration(
        color: AppColors.panel,
        borderRadius: BorderRadius.circular(6),
        border: Border.all(color: AppColors.lineStrong),
      ),
      child: Stack(
        children: [
          AnimatedAlign(
            alignment: Alignment(n <= 1 ? 0 : -1 + 2 * index / (n - 1), 0),
            duration: const Duration(milliseconds: 260),
            curve: Curves.easeOutCubic,
            child: FractionallySizedBox(
              widthFactor: 1 / n,
              heightFactor: 1,
              child: DecoratedBox(
                decoration: BoxDecoration(color: AppColors.ink, borderRadius: BorderRadius.circular(4)),
              ),
            ),
          ),
          Row(
            children: [
              for (var i = 0; i < n; i++)
                Expanded(
                  child: Semantics(
                    button: true,
                    selected: i == index,
                    child: GestureDetector(
                      behavior: HitTestBehavior.opaque,
                      onTap: () => onChanged(i),
                      child: Center(
                        child: AnimatedDefaultTextStyle(
                          duration: const Duration(milliseconds: 180),
                          style: TextStyle(
                            fontFamily: appFont,
                            fontWeight: FontWeight.w700,
                            fontSize: 14,
                            color: i == index ? AppColors.bg : AppColors.muted,
                          ),
                          child: Text(labels[i]),
                        ),
                      ),
                    ),
                  ),
                ),
            ],
          ),
        ],
      ),
    );
  }
}

// ---------------------------------------------------------------- dialogues

/// Saisie d'un montant en euros. Renvoie des centimes, ou null si annulé.
Future<int?> showAmountDialog(
  BuildContext context, {
  required String title,
  int? initialCents,
  String? helper,
  bool allowNegativeOrZero = false,
  int? maxCents,
}) {
  final ctrl = TextEditingController(text: initialCents == null ? '' : centsToInput(initialCents));
  String? error;
  return showDialog<int>(
    context: context,
    builder: (ctx) => StatefulBuilder(
      builder: (ctx, setSt) => AlertDialog(
        title: Text(title),
        content: TextField(
          controller: ctrl,
          autofocus: true,
          style: display(30, color: AppColors.ink),
          keyboardType: const TextInputType.numberWithOptions(decimal: true, signed: true),
          decoration: InputDecoration(suffixText: '€', helperText: helper, errorText: error, helperMaxLines: 3),
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('Annuler')),
          FilledButton(
            onPressed: () {
              final v = parseAmountCents(ctrl.text);
              final invalid = v == null ||
                  (!allowNegativeOrZero && v <= 0) ||
                  (maxCents != null && v > maxCents);
              if (invalid) {
                setSt(() => error = maxCents != null ? 'Montant invalide (max ${money(maxCents)})' : 'Montant invalide');
                return;
              }
              Navigator.pop(ctx, v);
            },
            child: const Text('Valider'),
          ),
        ],
      ),
    ),
  );
}

Future<bool> confirmDialog(BuildContext context, String title, String message, {String ok = 'Confirmer'}) async {
  final r = await showDialog<bool>(
    context: context,
    builder: (ctx) => AlertDialog(
      title: Text(title),
      content: Text(message),
      actions: [
        TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('Annuler')),
        FilledButton(onPressed: () => Navigator.pop(ctx, true), child: Text(ok)),
      ],
    ),
  );
  return r ?? false;
}

void toast(BuildContext context, String message) {
  ScaffoldMessenger.of(context)
    ..hideCurrentSnackBar()
    ..showSnackBar(SnackBar(content: Text(message)));
}

/// Logo de l'app (même image que l'icône du lanceur).
class AppLogo extends StatelessWidget {
  final double size;
  const AppLogo({super.key, this.size = 72});

  @override
  Widget build(BuildContext context) => Image.asset(
        'assets/icon/icon.png',
        width: size,
        height: size,
        filterQuality: FilterQuality.medium,
      );
}

class EmptyState extends StatelessWidget {
  final IconData icon;
  final String title;
  final String message;
  final Widget? action;
  final Widget? leading;
  const EmptyState({
    super.key,
    required this.icon,
    required this.title,
    required this.message,
    this.action,
    this.leading,
  });

  @override
  Widget build(BuildContext context) {
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(32),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            leading ?? IconBubble(icon, color: AppColors.blue, size: 72, filled: true),
            const SizedBox(height: 22),
            Text(title, textAlign: TextAlign.center, style: display(30)),
            const SizedBox(height: 8),
            Text(message, textAlign: TextAlign.center, style: TextStyle(color: AppColors.muted, height: 1.4)),
            if (action != null) ...[const SizedBox(height: 24), action!],
          ],
        ),
      ),
    );
  }
}
