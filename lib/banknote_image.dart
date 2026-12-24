import 'dart:io';
import 'dart:ui' as ui;

import 'package:flutter/painting.dart';

import 'format.dart';
import 'ui/guilloche.dart';

const Color _paper = Color(0xFFD8E2DA);
const Color _frame = Color(0xFFB9C4BB);
const Color _ink = Color(0xFF1B2A33);
const Color _muted = Color(0xFF4C5C55);

/// Image PNG d'un billet portant le solde, pour la notification du matin.
/// [parts] : dépenses du mois par catégorie (couleur, montant) pour le fil de sécurité.
/// Renvoie le chemin du fichier, ou null si le rendu échoue (la notification part alors sans image).
Future<String?> renderBalanceNote({
  required int balanceCents,
  required String caption,
  String? account,
  List<(Color, int)> parts = const [],
}) async {
  try {
    const w = 1080.0, h = 540.0;
    final recorder = ui.PictureRecorder();
    final c = Canvas(recorder, const Rect.fromLTWH(0, 0, w, h));
    final note = RRect.fromRectAndRadius(const Rect.fromLTWH(0, 0, w, h), const Radius.circular(28));
    c.drawRRect(note, Paint()..color = _paper);

    c.save();
    c.clipRRect(note);
    paintRosette(c, const Offset(w - 250, h / 2), 330, strokeWidth: 2.4);
    // Fil de sécurité aux couleurs des dépenses du mois.
    final shown = parts.where((p) => p.$2 > 0).toList();
    final total = shown.fold<int>(0, (s, p) => s + p.$2);
    var y = 0.0;
    if (total == 0) {
      c.drawRect(const Rect.fromLTWH(w - 130, 0, 24, h), Paint()..color = _frame);
    } else {
      for (final (color, cents) in shown) {
        final hh = h * cents / total;
        c.drawRect(Rect.fromLTWH(w - 130, y, 24, hh + 0.5), Paint()..color = color);
        y += hh;
      }
    }
    c.restore();
    c.drawRRect(
      note.deflate(14),
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 3
        ..color = _frame,
    );

    c.save();
    c.clipRect(const Rect.fromLTWH(40, 0, w - 80, h));
    paintWaveBand(c, w, 36, amplitude: 7, wavelength: 38, strokeWidth: 2.2);
    c.restore();
    _text(c, account ?? 'Mon compte', const Offset(52, 62), 32, FontWeight.w500, _muted, maxWidth: w - 300);
    _fitText(c, money(balanceCents), const Offset(46, 140), 190, FontWeight.w800, balanceCents < 0 ? const Color(0xFFC2473D) : _ink,
        family: 'BigShoulders', maxWidth: w - 230);
    _text(c, caption, const Offset(52, h - 96), 34, FontWeight.w500, _muted, maxWidth: w - 230);

    final image = await recorder.endRecording().toImage(w.toInt(), h.toInt());
    final bytes = await image.toByteData(format: ui.ImageByteFormat.png);
    image.dispose();
    if (bytes == null) return null;
    final file = File('${Directory.systemTemp.path}/pecule_solde.png');
    await file.writeAsBytes(bytes.buffer.asUint8List(), flush: true);
    return file.path;
  } catch (_) {
    return null;
  }
}

ui.Paragraph _paragraph(String s, double size, FontWeight weight, Color color, String family, double maxWidth) {
  final b = ui.ParagraphBuilder(ui.ParagraphStyle(
    fontFamily: family,
    fontSize: size,
    fontWeight: weight,
    maxLines: 1,
    ellipsis: '…',
  ))
    ..pushStyle(ui.TextStyle(color: color, fontFamily: family, fontSize: size, fontWeight: weight))
    ..addText(s);
  return b.build()..layout(ui.ParagraphConstraints(width: maxWidth));
}

void _text(Canvas c, String s, Offset at, double size, FontWeight weight, Color color,
    {String family = 'Hanken', double maxWidth = 900}) {
  c.drawParagraph(_paragraph(s, size, weight, color, family, maxWidth), at);
}

/// Comme [_text], en réduisant la taille si le texte dépasse la largeur.
void _fitText(Canvas c, String s, Offset at, double size, FontWeight weight, Color color,
    {String family = 'Hanken', double maxWidth = 900}) {
  var p = _paragraph(s, size, weight, color, family, 10000);
  if (p.longestLine > maxWidth) {
    final scaled = size * maxWidth / p.longestLine;
    p = _paragraph(s, scaled, weight, color, family, maxWidth);
    c.drawParagraph(p, at.translate(0, (size - scaled) * 0.6));
    return;
  }
  c.drawParagraph(p, at);
}
