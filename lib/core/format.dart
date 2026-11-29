// Formatos en español: pesos colombianos, fechas y cantidades.

/// Valor en pesos colombianos con puntos de miles: 65000 → «$65.000».
String cop(num value) {
  final rounded = value.round();
  final digits = rounded.abs().toString();
  final buffer = StringBuffer();
  for (var i = 0; i < digits.length; i++) {
    if (i > 0 && (digits.length - i) % 3 == 0) buffer.write('.');
    buffer.write(digits[i]);
  }
  return '${rounded < 0 ? '-' : ''}\$$buffer';
}

const _weekdays = ['lun', 'mar', 'mié', 'jue', 'vie', 'sáb', 'dom'];
const _months = [
  'ene', 'feb', 'mar', 'abr', 'may', 'jun', //
  'jul', 'ago', 'sept', 'oct', 'nov', 'dic',
];
const _monthNames = [
  'enero', 'febrero', 'marzo', 'abril', 'mayo', 'junio', //
  'julio', 'agosto', 'septiembre', 'octubre', 'noviembre', 'diciembre',
];

/// Fecha corta: «jue 25 sept.».
String shortDate(DateTime d) =>
    '${_weekdays[d.weekday - 1]} ${d.day} ${_months[d.month - 1]}.';

/// Fecha con año: «25 sept. 2026».
String dateWithYear(DateTime d) =>
    '${d.day} ${_months[d.month - 1]}. ${d.year}';

/// Nombre del mes con año: «noviembre 2026».
String monthName(DateTime d) => '${_monthNames[d.month - 1]} ${d.year}';

/// Hora en formato de 12 horas: «3:05 p. m.».
String clock(DateTime d) {
  final h = d.hour % 12 == 0 ? 12 : d.hour % 12;
  final m = d.minute.toString().padLeft(2, '0');
  return '$h:$m ${d.hour < 12 ? 'a. m.' : 'p. m.'}';
}

/// Solo la fecha (sin hora) de [d].
DateTime dayOf(DateTime d) => DateTime(d.year, d.month, d.day);

/// `true` si [a] y [b] son el mismo día.
bool sameDay(DateTime a, DateTime b) =>
    a.year == b.year && a.month == b.month && a.day == b.day;

/// «Hoy», «Mañana», «Ayer» o la fecha corta.
String relativeDay(DateTime d, {DateTime? now}) {
  final today = dayOf(now ?? DateTime.now());
  final diff = dayOf(d).difference(today).inDays;
  if (diff == 0) return 'Hoy';
  if (diff == 1) return 'Mañana';
  if (diff == -1) return 'Ayer';
  return shortDate(d);
}

/// Número con hasta [decimals] decimales y coma decimal, sin ceros de más:
/// 1.5 → «1,5»; 2.0 → «2»; 1234.5 → «1.234,5».
String number(num value, {int decimals = 2}) {
  final negative = value < 0;
  var text = value.abs().toStringAsFixed(decimals);
  if (text.contains('.')) {
    text = text.replaceFirst(RegExp(r'0+$'), '').replaceFirst(RegExp(r'\.$'), '');
  }
  final parts = text.split('.');
  final whole = parts[0];
  final buffer = StringBuffer();
  for (var i = 0; i < whole.length; i++) {
    if (i > 0 && (whole.length - i) % 3 == 0) buffer.write('.');
    buffer.write(whole[i]);
  }
  if (parts.length > 1) buffer.write(',${parts[1]}');
  final out = buffer.toString();
  return negative && out != '0' ? '-$out' : out;
}

/// Convierte lo que escribe el usuario («1,5», «1.500», «2») en número.
/// Acepta coma o punto decimal; un punto seguido de tres cifras se toma como
/// separador de miles («1.500» → 1500).
double? parseNumber(String text) {
  var t = text.trim().replaceAll(' ', '').replaceAll('\$', '');
  if (t.isEmpty) return null;
  if (t.contains(',')) {
    t = t.replaceAll('.', '').replaceAll(',', '.');
  } else if (RegExp(r'^\d{1,3}(\.\d{3})+$').hasMatch(t)) {
    t = t.replaceAll('.', '');
  }
  return double.tryParse(t);
}
