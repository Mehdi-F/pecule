import 'dart:math' as math;
import 'dart:ui';

/// Rosace guillochée (motif d'impression de sécurité des billets) : quatre hypotrochoïdes
/// en coordonnées « unité » (rayon ~1), calculées une seule fois.
final List<Path> rosetteCurves = [
  _hypo(96, 26, 34, 1.00, 0.00, 70),
  _hypo(96, 26, 44, 0.88, 0.21, 70),
  _hypo(80, 19, 50, 0.64, 0.40, 60),
  _hypo(80, 19, 58, 0.45, 0.90, 60),
];

Path _hypo(int bigR, int r, double d, double scale, double rot, int steps) {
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

/// Dessine la rosace centrée en [center], de rayon [radius], tournée de [turn] tours.
void paintRosette(Canvas canvas, Offset center, double radius,
    {double turn = 0, bool dark = false, double strokeWidth = 0.7}) {
  const blue = Color(0xFF3A6EA8), orange = Color(0xFFD9822B), green = Color(0xFF3E8C5C);
  final colors = [
    blue.withValues(alpha: dark ? 0.55 : 0.75),
    blue.withValues(alpha: dark ? 0.40 : 0.55),
    orange.withValues(alpha: dark ? 0.55 : 0.70),
    green.withValues(alpha: dark ? 0.60 : 0.70),
  ];
  canvas.save();
  canvas.translate(center.dx, center.dy);
  canvas.rotate(turn * 2 * math.pi);
  canvas.scale(radius);
  for (var i = 0; i < rosetteCurves.length; i++) {
    canvas.drawPath(
      rosetteCurves[i],
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = strokeWidth / radius
        ..isAntiAlias = true
        ..color = colors[i],
    );
  }
  canvas.restore();
}

/// Frise guillochée : deux ondulations fines entrelacées, comme sur la bordure d'un billet.
/// Dessinée sur toute la largeur [width], centrée sur la hauteur [y].
void paintWaveBand(Canvas canvas, double width, double y,
    {double amplitude = 3, double wavelength = 16, double strokeWidth = 0.9, bool dark = false}) {
  const blue = Color(0xFF3A6EA8), orange = Color(0xFFD9822B);
  final waves = [
    (blue.withValues(alpha: dark ? 0.45 : 0.55), 0.0),
    (orange.withValues(alpha: dark ? 0.45 : 0.55), math.pi),
  ];
  for (final (color, phase) in waves) {
    final path = Path();
    for (double x = 0; x <= width; x += 1) {
      final py = y + amplitude * math.sin(2 * math.pi * x / wavelength + phase);
      if (x == 0) {
        path.moveTo(x, py);
      } else {
        path.lineTo(x, py);
      }
    }
    canvas.drawPath(
      path,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = strokeWidth
        ..isAntiAlias = true
        ..color = color,
    );
  }
}
