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

// ---------------------------------------------------------------- animations

/// Léger enfoncement au toucher (sans interférer avec les gestes de l'enfant).
class Pressable extends StatefulWidget {
  final Widget child;
  final double scale;
  final bool enabled;
  const Pressable({super.key, required this.child, this.scale = 0.97, this.enabled = true});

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
        duration: Duration(milliseconds: _down ? 90 : 220),
        curve: _down ? Curves.easeOut : Curves.easeOutBack,
        child: widget.child,
      ),
    );
  }
}

/// Apparition en fondu + glissement vers le haut (une seule fois, après [delay]).
class FadeSlideIn extends StatefulWidget {
  final Widget child;
  final Duration delay;
  final Duration duration;
  final double offset;
  const FadeSlideIn({
    super.key,
    required this.child,
    this.delay = Duration.zero,
    this.duration = const Duration(milliseconds: 520),
    this.offset = 22,
  });

  /// Délai en cascade pour le i-ème élément d'une liste (les suivants arrivent sans attendre).
  static Duration stagger(int i, {int max = 8, int stepMs = 55}) =>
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

/// Montant qui défile jusqu'à sa valeur (depuis 0 au premier affichage si [fromZero]).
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
    this.fromZero = true,
    this.duration = const Duration(milliseconds: 1100),
    this.textAlign,
  });

  @override
  Widget build(BuildContext context) {
    final end = cents.toDouble();
    return TweenAnimationBuilder<double>(
      tween: Tween(begin: fromZero ? 0 : end, end: end),
      duration: duration,
      curve: Curves.easeOutExpo,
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
  final Color color;
  final double size;
  const SpinningIcon(this.icon, {super.key, required this.spinning, this.color = AppColors.ink, this.size = 22});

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
        child: Icon(widget.icon, color: widget.color, size: widget.size),
      );
}

/// Flottement doux de haut en bas (logo, illustrations).
class Floating extends StatefulWidget {
  final Widget child;
  final double amplitude;
  const Floating({super.key, required this.child, this.amplitude = 8});

  @override
  State<Floating> createState() => _FloatingState();
}

class _FloatingState extends State<Floating> with SingleTickerProviderStateMixin {
  late final AnimationController _c =
      AnimationController(vsync: this, duration: const Duration(milliseconds: 2600))..repeat();

  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => AnimatedBuilder(
        animation: _c,
        child: widget.child,
        builder: (context, child) => Transform.translate(
          offset: Offset(0, math.sin(_c.value * 2 * math.pi) * widget.amplitude),
          child: child,
        ),
      );
}

// ---------------------------------------------------------------- briques

class AppCard extends StatelessWidget {
  final Widget child;
  final EdgeInsetsGeometry padding;
  final VoidCallback? onTap;
  final EdgeInsetsGeometry margin;
  final Color color;
  final Gradient? gradient;
  final double radius;
  final bool shadow;

  const AppCard({
    super.key,
    required this.child,
    this.padding = const EdgeInsets.all(20),
    this.margin = const EdgeInsets.only(bottom: 14),
    this.onTap,
    this.color = AppColors.card,
    this.gradient,
    this.radius = 24,
    this.shadow = true,
  });

  @override
  Widget build(BuildContext context) {
    final r = BorderRadius.circular(radius);
    Widget card = DecoratedBox(
      decoration: BoxDecoration(
        color: gradient == null ? color : null,
        gradient: gradient,
        borderRadius: r,
        boxShadow: shadow ? softShadow() : null,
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

/// Pastille carrée arrondie avec l'icône de la catégorie.
class CategoryAvatar extends StatelessWidget {
  final Category category;
  final double size;
  final bool filled; // dégradé plein + icône blanche
  const CategoryAvatar(this.category, {super.key, this.size = 40, this.filled = false});

  @override
  Widget build(BuildContext context) =>
      IconBubble(iconFor(category.icon), color: vivid(category.color), size: size, filled: filled);
}

class IconBubble extends StatelessWidget {
  final IconData icon;
  final Color color;
  final double size;
  final bool filled;
  const IconBubble(this.icon, {super.key, required this.color, this.size = 40, this.filled = false});

  @override
  Widget build(BuildContext context) {
    return Container(
      width: size,
      height: size,
      decoration: BoxDecoration(
        gradient: filled ? tintGradient(color) : null,
        color: filled ? null : color.withValues(alpha: 0.13),
        borderRadius: BorderRadius.circular(size * 0.34),
        boxShadow: filled
            ? [BoxShadow(color: color.withValues(alpha: 0.28), blurRadius: 10, offset: const Offset(0, 4))]
            : null,
      ),
      child: Icon(icon, color: filled ? Colors.white : color, size: size * 0.5),
    );
  }
}

class AmountChip extends StatelessWidget {
  final int cents;
  const AmountChip(this.cents, {super.key});

  @override
  Widget build(BuildContext context) {
    final pos = cents > 0;
    final neutral = cents == 0;
    final fg = neutral ? AppColors.muted : (pos ? AppColors.green : AppColors.red);
    return Container(
      padding: const EdgeInsets.fromLTRB(8, 5, 10, 5),
      decoration: BoxDecoration(
        color: neutral ? AppColors.line : (pos ? AppColors.greenBg : AppColors.redBg),
        borderRadius: BorderRadius.circular(20),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          if (!neutral) Icon(pos ? Icons.north_east_rounded : Icons.south_east_rounded, size: 14, color: fg),
          if (!neutral) const SizedBox(width: 3),
          Text(
            signedMoney(cents),
            style: TextStyle(fontWeight: FontWeight.w700, fontSize: 13, color: fg, fontFeatures: tabular),
          ),
        ],
      ),
    );
  }
}

class SectionTitle extends StatelessWidget {
  final String text;
  const SectionTitle(this.text, {super.key});

  @override
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsets.fromLTRB(4, 10, 4, 10),
        child: Text(
          text.toUpperCase(),
          style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w800, color: AppColors.muted, letterSpacing: 1.1),
        ),
      );
}

/// Bouton rond blanc des barres de titre.
class RoundIconButton extends StatelessWidget {
  final IconData icon;
  final VoidCallback? onPressed;
  final String? tooltip;
  final Widget? child;
  const RoundIconButton({super.key, required this.icon, this.onPressed, this.tooltip, this.child});

  @override
  Widget build(BuildContext context) {
    Widget b = Pressable(
      scale: 0.9,
      child: DecoratedBox(
        decoration: BoxDecoration(shape: BoxShape.circle, color: Colors.white, boxShadow: softShadow()),
        child: Material(
          type: MaterialType.transparency,
          shape: const CircleBorder(),
          clipBehavior: Clip.antiAlias,
          child: InkWell(
            onTap: onPressed,
            child: SizedBox(
              width: 44,
              height: 44,
              child: Center(child: child ?? Icon(icon, color: AppColors.ink, size: 22)),
            ),
          ),
        ),
      ),
    );
    if (tooltip != null) b = Tooltip(message: tooltip!, child: b);
    return Padding(padding: const EdgeInsets.only(right: 10), child: b);
  }
}

/// Bouton principal en dégradé.
class GradientButton extends StatelessWidget {
  final String label;
  final IconData? icon;
  final VoidCallback? onPressed;
  final Gradient gradient;
  const GradientButton({
    super.key,
    required this.label,
    this.icon,
    this.onPressed,
    this.gradient = AppGradients.primary,
  });

  @override
  Widget build(BuildContext context) {
    final r = BorderRadius.circular(18);
    return Pressable(
      child: DecoratedBox(
        decoration: BoxDecoration(
          gradient: gradient,
          borderRadius: r,
          boxShadow: [
            BoxShadow(color: AppColors.primary.withValues(alpha: 0.35), blurRadius: 20, offset: const Offset(0, 8)),
          ],
        ),
        child: Material(
          type: MaterialType.transparency,
          borderRadius: r,
          clipBehavior: Clip.antiAlias,
          child: InkWell(
            onTap: onPressed,
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 22, vertical: 15),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  if (icon != null) ...[Icon(icon, color: Colors.white, size: 20), const SizedBox(width: 8)],
                  Text(label, style: const TextStyle(color: Colors.white, fontWeight: FontWeight.w700, fontSize: 15)),
                ],
              ),
            ),
          ),
        ),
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
    ].join(' · ');
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(16),
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 9, horizontal: 6),
        child: Row(
          children: [
            CategoryAvatar(cat, filled: true, size: 44),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(tx.label,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(fontWeight: FontWeight.w700, color: AppColors.ink, fontSize: 15)),
                  const SizedBox(height: 2),
                  Text(subtitle,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(color: AppColors.muted, fontSize: 13)),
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
                        fontWeight: FontWeight.w800,
                        fontSize: 15,
                        fontFeatures: tabular,
                        color: tx.isExpense ? AppColors.ink : AppColors.green,
                      ),
                    ),
                    if (reimb > 0)
                      Container(
                        margin: const EdgeInsets.only(top: 3),
                        padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                        decoration: BoxDecoration(
                            color: AppColors.primarySoft, borderRadius: BorderRadius.circular(8)),
                        child: Text(
                          tx.isExpense ? 'net ${signedMoney(store.netCents(tx))}' : 'affecté ${money(reimb)}',
                          style: const TextStyle(fontSize: 11, color: AppColors.primary, fontWeight: FontWeight.w700),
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

/// Sélecteur à pastille glissante en dégradé.
class PillToggle extends StatelessWidget {
  final List<String> labels;
  final int index;
  final ValueChanged<int> onChanged;
  const PillToggle({super.key, required this.labels, required this.index, required this.onChanged});

  @override
  Widget build(BuildContext context) {
    final n = labels.length;
    return Container(
      height: 46,
      padding: const EdgeInsets.all(4),
      decoration: BoxDecoration(color: AppColors.bg, borderRadius: BorderRadius.circular(30)),
      child: Stack(
        children: [
          AnimatedAlign(
            alignment: Alignment(n <= 1 ? 0 : -1 + 2 * index / (n - 1), 0),
            duration: const Duration(milliseconds: 380),
            curve: Curves.easeOutBack,
            child: FractionallySizedBox(
              widthFactor: 1 / n,
              heightFactor: 1,
              child: DecoratedBox(
                decoration: BoxDecoration(
                  gradient: AppGradients.primary,
                  borderRadius: BorderRadius.circular(26),
                  boxShadow: [
                    BoxShadow(color: AppColors.primary.withValues(alpha: 0.35), blurRadius: 12, offset: const Offset(0, 4)),
                  ],
                ),
              ),
            ),
          ),
          Row(
            children: [
              for (var i = 0; i < n; i++)
                Expanded(
                  child: GestureDetector(
                    behavior: HitTestBehavior.opaque,
                    onTap: () => onChanged(i),
                    child: Center(
                      child: AnimatedDefaultTextStyle(
                        duration: const Duration(milliseconds: 220),
                        style: TextStyle(
                          fontFamily: appFont,
                          fontWeight: FontWeight.w700,
                          fontSize: 14,
                          color: i == index ? Colors.white : AppColors.muted,
                        ),
                        child: Text(labels[i]),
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
          style: const TextStyle(fontSize: 22, fontWeight: FontWeight.w800, fontFeatures: tabular),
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
        child: FadeSlideIn(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Floating(
                child: leading ??
                    Container(
                      width: 88,
                      height: 88,
                      decoration: BoxDecoration(
                        gradient: AppGradients.hero,
                        borderRadius: BorderRadius.circular(30),
                        boxShadow: [
                          BoxShadow(
                              color: AppColors.primary.withValues(alpha: 0.35), blurRadius: 24, offset: const Offset(0, 10)),
                        ],
                      ),
                      child: Icon(icon, size: 42, color: Colors.white),
                    ),
              ),
              const SizedBox(height: 22),
              Text(title,
                  textAlign: TextAlign.center,
                  style: const TextStyle(fontSize: 20, fontWeight: FontWeight.w800, color: AppColors.ink)),
              const SizedBox(height: 8),
              Text(message, textAlign: TextAlign.center, style: const TextStyle(color: AppColors.muted, height: 1.4)),
              if (action != null) ...[const SizedBox(height: 24), action!],
            ],
          ),
        ),
      ),
    );
  }
}
