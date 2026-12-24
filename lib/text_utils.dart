const String _from = 'ÀÁÂÃÄÅàáâãäåÈÉÊËèéêëÌÍÎÏìíîïÒÓÔÕÖòóôõöÙÚÛÜùúûüÇçÑñÿŸ';
const String _to = 'AAAAAAaaaaaaEEEEeeeeIIIIiiiiOOOOOoooooUUUUuuuuCcNnyY';

/// Majuscules, sans accents, espaces normalisés. Sert au matching et aux hash.
String normalize(String s) {
  final b = StringBuffer();
  for (final r in s.runes) {
    final ch = String.fromCharCode(r);
    final i = _from.indexOf(ch);
    b.write(i >= 0 ? _to[i] : ch);
  }
  return b
      .toString()
      .replaceAll('œ', 'oe')
      .replaceAll('Œ', 'OE')
      .toUpperCase()
      .replaceAll(RegExp(r'\s+'), ' ')
      .trim();
}

String two(int v) => v.toString().padLeft(2, '0');

String ymd(DateTime d) => '${d.year.toString().padLeft(4, '0')}-${two(d.month)}-${two(d.day)}';

DateTime dateOnly(DateTime d) => DateTime(d.year, d.month, d.day);

final List<RegExp> _prefixes = [
  // En-têtes LCL : « CARTE ANNUL./REGUL. 0918915 CB … », « DEBIT DIVERS ASSURANCE … ».
  RegExp(r'^(CARTE\s+)?ANNUL\.?\s*/\s*R[EÉ]GUL\.?\s+', caseSensitive: false),
  RegExp(r'^D[EÉ]BIT\s+DIVERS\s+', caseSensitive: false),
  RegExp(r'^\d{4,}\s+'), // référence d'opération en tête (« 0918915 CB … »)
  RegExp(r'^(PAIEMENT\s+)?(PAR\s+)?(CB|CARTE)(\s+X?\d{4})?\s+', caseSensitive: false),
  RegExp(r'^PRELVT\s+SEPA(\s+RECU)?(\s+D/O\s+CONFRERE)?\s+', caseSensitive: false),
  RegExp(r'^PAIEMENT\s+(A|À)\s+', caseSensitive: false),
  RegExp(r'^(PRLV|PRELEVEMENT|PRÉLÈVEMENT)(\s+SEPA)?\s+', caseSensitive: false),
  RegExp(
      r'^(VIREMENT\s+PERMANENT|VIR\.?\s?PERMANENT|VIREMENT|VIR)(\s+SEPA)?(\s+INST(ANTANE)?)?(\s+(RECU|REÇU|EMIS|ÉMIS))?(\s+(DE|A|À|VERS))?\s+',
      caseSensitive: false),
];

final RegExp _innerPrlv = RegExp(r'\b(PRLV|PRELEVEMENT)\s+SEPA\s+', caseSensitive: false);
final RegExp _junkToken = RegExp(r'^(\.?(ICS|RUM|SDR|REF|NUM)[.:]?\S*\d\S*|\S*\d{8,}\S*)$', caseSensitive: false);
final RegExp _hasDigit = RegExp(r'\d');
final RegExp _hasLetter = RegExp(r'[A-Za-z]');

/// Références techniques (ICS, RUM, numéros de mandat…) sans intérêt pour la lecture.
bool _isJunk(String w) =>
    _junkToken.hasMatch(w) || (w.length >= 14 && _hasDigit.hasMatch(w) && _hasLetter.hasMatch(w));

/// Libellé lisible : retire les préfixes bancaires (CB, PRLV SEPA…), les références techniques
/// et la date finale.
String cleanLabel(String raw) {
  // Libellé LCL sur plusieurs lignes « EN-TÊTE\n\nDÉTAIL » : l'en-tête (catégorie de la banque) est retiré.
  var src = raw;
  final header = _lclHeader.firstMatch(raw);
  if (header != null && raw.substring(header.end).trim().isNotEmpty) src = raw.substring(header.end);
  var s = src.replaceAll(RegExp(r'\s+'), ' ').trim();
  for (var round = 0; round < 4; round++) {
    var changed = false;
    for (final p in _prefixes) {
      final n = s.replaceFirst(p, '');
      if (n != s && n.trim().isNotEmpty) {
        s = n;
        changed = true;
      }
    }
    if (!changed) break;
  }
  final inner = _innerPrlv.allMatches(s).toList();
  if (inner.isNotEmpty) {
    final rest = s.substring(inner.last.end).trim();
    if (rest.isNotEmpty) s = rest;
  }
  final kept = s.split(' ').where((w) => w.isNotEmpty && !_isJunk(w)).join(' ').trim();
  if (kept.isNotEmpty) s = kept;
  // Tout ce qui suit la date de l'opération (« 19/10/26 CBLM MEHDI… ») est du détail technique.
  final d = _dateToken.firstMatch(s);
  if (d != null && s.substring(0, d.start).trim().isNotEmpty) s = s.substring(0, d.start).trim();
  s = _dropRepeatedHead(s);
  if (s.isEmpty) s = raw.trim();
  return _titleCase(s);
}

final RegExp _lclHeader = RegExp(r'^[^\n]*\S[^\n]*\n[ \t]*\n');

/// « COTISATION MENSUELLE CARTE COTISATION MENSUELLE CARTE 1891 » → « COTISATION MENSUELLE CARTE 1891 »
/// (au moins deux mots répétés, pour ne pas toucher « Bora Bora »).
String _dropRepeatedHead(String s) {
  final w = s.split(' ');
  for (var k = w.length ~/ 2; k >= 2; k--) {
    var same = true;
    for (var i = 0; i < k; i++) {
      if (w[i].toLowerCase() != w[k + i].toLowerCase()) {
        same = false;
        break;
      }
    }
    if (same) return w.sublist(k).join(' ');
  }
  return s;
}

final RegExp _dateToken = RegExp(r'(^|\s)\d{1,2}[/.]\d{1,2}([/.]\d{2,4})?(?=\s|$)');

/// Racine comparable d'un libellé : sert à reconnaître la même opération écrite de deux façons
/// (« Amazon Payments » et « Amazon Payments 19/10/26 Cblm Mehdi »).
String labelRoot(String label) => normalize(cleanLabel(label));

bool sameLabelRoot(String a, String b) {
  final ra = labelRoot(a), rb = labelRoot(b);
  if (ra.isEmpty || rb.isEmpty) return false;
  return ra == rb || ra.startsWith('$rb ') || rb.startsWith('$ra ');
}

String _titleCase(String s) => s.split(' ').map((w) {
      if (w.isEmpty) return w;
      final lower = w.toLowerCase();
      return lower[0].toUpperCase() + lower.substring(1);
    }).join(' ');

/// Mot-clé « marchand » proposé pour créer une règle (ex. CARREFOUR MARKET).
String merchantKey(String label) {
  final words = normalize(cleanLabel(label))
      .split(' ')
      .where((w) => w.length > 1 && !RegExp(r'\d').hasMatch(w))
      .toList();
  if (words.isEmpty) return normalize(label);
  return words.take(2).join(' ');
}

RegExp keywordRegExp(String keyword) {
  final k = normalize(keyword);
  return RegExp('(^|[^A-Z0-9])${RegExp.escape(k)}(\$|[^A-Z0-9])');
}

/// Date réelle du paiement, quand la banque l'écrit dans le libellé (« CB KFC 18/10/26 »).
/// Le débit sur le compte arrive souvent un ou deux jours plus tard : c'est [booked].
DateTime? operationDateIn(String rawLabel, DateTime booked) {
  final m = RegExp(r'(?:^|\s)(\d{1,2})[/.](\d{1,2})(?:[/.](\d{2,4}))?(?=\s|$)').firstMatch(rawLabel);
  if (m == null) return null;
  final day = int.parse(m.group(1)!), month = int.parse(m.group(2)!);
  if (month < 1 || month > 12 || day < 1 || day > 31) return null;
  var year = booked.year;
  final y = m.group(3);
  if (y != null) {
    year = int.parse(y);
    if (year < 100) year += 2000;
  } else if (month > booked.month) {
    year -= 1;
  }
  final d = DateTime(year, month, day);
  if (d.month != month) return null;
  final gap = dateOnly(booked).difference(d).inDays;
  if (gap < 0 || gap > 45) return null; // pas une date de paiement plausible
  return d;
}
