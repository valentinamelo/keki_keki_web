// Unidades de medida de la cocina y sus conversiones.

import 'format.dart';

/// Tipo de magnitud: solo se convierte entre unidades del mismo tipo.
enum Dimension { masa, volumen, unidades, longitud }

/// Unidades que se usan en recetas, inventario y compras. [factor] es cuántas
/// unidades base (g, ml o unidad) hay en una de esta unidad.
enum Unit {
  g('g', 'gramos', Dimension.masa, 1),
  kg('kg', 'kilos', Dimension.masa, 1000),
  lb('lb', 'libras', Dimension.masa, 500),
  oz('oz', 'onzas', Dimension.masa, 28.35),
  ml('ml', 'mililitros', Dimension.volumen, 1),
  l('l', 'litros', Dimension.volumen, 1000),
  taza('taza', 'tazas', Dimension.volumen, 240),
  cda('cda', 'cucharadas', Dimension.volumen, 15),
  cdta('cdta', 'cucharaditas', Dimension.volumen, 5),
  unidad('und', 'unidades', Dimension.unidades, 1),
  // Para rollos de papel film o parafinado.
  m('m', 'metros', Dimension.longitud, 1),
  cm('cm', 'centímetros', Dimension.longitud, 0.01);

  const Unit(this.symbol, this.plural, this.dimension, this.factor);

  /// Abreviatura que se muestra: «g», «kg», «taza».
  final String symbol;
  final String plural;
  final Dimension dimension;
  final double factor;

  /// Busca la unidad por su nombre guardado; si no existe, gramos.
  static Unit fromName(Object? name) =>
      Unit.values.firstWhere((u) => u.name == name, orElse: () => Unit.g);

  /// Unidades a las que se puede convertir esta (mismo tipo).
  List<Unit> get compatible =>
      Unit.values.where((u) => u.dimension == dimension).toList();
}

// En Colombia la libra de mercado es de 500 g, por eso lb = 500.

/// `true` si se puede convertir de [from] a [to].
bool canConvert(Unit from, Unit to) => from.dimension == to.dimension;

/// Convierte [value] de [from] a [to]. Lanza [ArgumentError] si son de tipos
/// distintos (por ejemplo gramos a tazas: depende de la densidad).
double convert(double value, Unit from, Unit to) {
  if (!canConvert(from, to)) {
    throw ArgumentError('No se puede convertir ${from.plural} a ${to.plural}');
  }
  return value * from.factor / to.factor;
}

/// Convierte también entre peso y volumen cuando se conoce cuánto pesa una
/// taza del ingrediente ([gramsPerCup]; harina ≈ 125, azúcar ≈ 200).
/// Devuelve `null` si no hay forma de convertir.
double? convertWithDensity(double value, Unit from, Unit to,
    {double gramsPerCup = 0}) {
  if (canConvert(from, to)) return convert(value, from, to);
  if (gramsPerCup <= 0) return null;
  final gramsPerMl = gramsPerCup / Unit.taza.factor;
  if (from.dimension == Dimension.volumen && to.dimension == Dimension.masa) {
    final grams = value * from.factor * gramsPerMl;
    return grams / to.factor;
  }
  if (from.dimension == Dimension.masa && to.dimension == Dimension.volumen) {
    final ml = value * from.factor / gramsPerMl;
    return ml / to.factor;
  }
  return null;
}

/// Cantidad legible: pasa a la unidad más cómoda del mismo sistema
/// (1500 g → «1,5 kg»; 0,75 l → «750 ml»). Las tazas y cucharadas se dejan
/// como están porque así se leen en la receta.
String friendlyQty(double value, Unit unit) {
  var v = value;
  var u = unit;
  if (u == Unit.g && v >= 1000) {
    v = v / 1000;
    u = Unit.kg;
  } else if (u == Unit.kg && v < 1) {
    v = v * 1000;
    u = Unit.g;
  } else if (u == Unit.ml && v >= 1000) {
    v = v / 1000;
    u = Unit.l;
  } else if (u == Unit.l && v < 1) {
    v = v * 1000;
    u = Unit.ml;
  }
  final decimals = (u == Unit.g || u == Unit.ml) ? 0 : 2;
  return '${number(v, decimals: v < 10 && decimals == 0 ? 1 : decimals)} ${u.symbol}';
}
