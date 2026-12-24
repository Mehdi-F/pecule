import 'package:intl/intl.dart';

final NumberFormat _eur = NumberFormat.currency(locale: 'fr_FR', symbol: '€', decimalDigits: 2);

/// L'espace fine insécable (séparateur de milliers en français) n'existe pas dans la police :
/// remplacée par une espace insécable classique.
String _fix(String s) => s.replaceAll('\u202f', '\u00a0');

String money(int cents) => _fix(_eur.format(cents / 100));

String signedMoney(int cents) {
  if (cents == 0) return money(0);
  return '${cents > 0 ? '+' : '-'} ${_fix(_eur.format(cents.abs() / 100))}';
}

String _cap(String s) => s.isEmpty ? s : s[0].toUpperCase() + s.substring(1);

String dayTitle(DateTime d) => _cap(DateFormat('EEEE d MMMM y', 'fr_FR').format(d));

/// « sam. 18 oct. »
String compactDay(DateTime d) => DateFormat('EEE d MMM', 'fr_FR').format(d);

String shortDate(DateTime d) => DateFormat('d MMM y', 'fr_FR').format(d);

String monthTitle(DateTime d) => _cap(DateFormat('MMMM y', 'fr_FR').format(d));

String centsToInput(int c) => (c / 100).toStringAsFixed(2).replaceAll('.', ',');

/// « Octobre » (avec l'année si ce n'est pas l'année en cours).
String monthName(DateTime d) {
  final name = _cap(DateFormat('MMMM', 'fr_FR').format(d));
  return d.year == DateTime.now().year ? name : '$name ${d.year}';
}

/// « Aujourd'hui », « Hier », « Lundi 22 décembre » (avec l'année si ce n'est pas l'année en cours).
String dayHeading(DateTime d) {
  final now = DateTime.now();
  final today = DateTime(now.year, now.month, now.day);
  final day = DateTime(d.year, d.month, d.day);
  final diff = today.difference(day).inDays;
  if (diff == 0) return 'Aujourd\'hui';
  if (diff == 1) return 'Hier';
  final f = d.year == now.year ? 'EEEE d MMMM' : 'EEEE d MMMM y';
  return _cap(DateFormat(f, 'fr_FR').format(d));
}
