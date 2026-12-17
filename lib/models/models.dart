// Modelos del panel: ingredientes, recetas, productos, pedidos, gastos y
// movimientos de inventario. Cada uno se convierte a/desde un mapa JSON para
// guardarlo en la nube (Firestore) y para el respaldo.

import 'dart:math';

import '../core/units.dart';

final _random = Random();

/// Id único y corto: tiempo + azar («m3k9x2-a81f»).
String newId() =>
    '${DateTime.now().microsecondsSinceEpoch.toRadixString(36)}-'
    '${_random.nextInt(0xFFFF).toRadixString(16).padLeft(4, '0')}';

double _d(Object? v, [double fallback = 0]) =>
    v is num ? v.toDouble() : fallback;
int _i(Object? v, [int fallback = 0]) => v is num ? v.round() : fallback;
DateTime? _date(Object? v) => v is String ? DateTime.tryParse(v) : null;

// ---------------------------------------------------------------------------
// Inventario
// ---------------------------------------------------------------------------

/// Categorías sugeridas para los ingredientes (se puede escribir otra).
const List<String> kIngredientCategories = [
  'Harinas y almidones',
  'Azúcares y endulzantes',
  'Lácteos',
  'Huevos',
  'Grasas y aceites',
  'Chocolates y cocoa',
  'Frutas y frutos secos',
  'Esencias, licores y colorantes',
  'Leudantes y otros polvos',
  'Galletas y bases',
  'Decoración',
  'Empaques',
  'Papelería de cocina',
  'Otros',
];

/// Una marca y presentación en que se consigue un ingrediente: «Harina
/// Nariño, bolsa de 2.500 g a $8.800, en Insumos».
class Presentation {
  const Presentation({
    required this.id,
    this.brand = '',
    required this.qty,
    required this.unit,
    required this.price,
    this.store = '',
    this.preferred = false,
  });

  final String id;
  final String brand;

  /// Contenido del paquete, en [unit] (2500 g, 30 und, 5,4 l…).
  final double qty;
  final Unit unit;
  final int price;

  /// Dónde se compra (Jumbo, D1, Insumos…).
  final String store;

  /// La que se compra normalmente: su precio fija el costo del ingrediente.
  final bool preferred;

  Presentation copyWith({
    String? brand,
    double? qty,
    Unit? unit,
    int? price,
    String? store,
    bool? preferred,
  }) =>
      Presentation(
        id: id,
        brand: brand ?? this.brand,
        qty: qty ?? this.qty,
        unit: unit ?? this.unit,
        price: price ?? this.price,
        store: store ?? this.store,
        preferred: preferred ?? this.preferred,
      );

  Map<String, dynamic> toMap() => {
        'id': id,
        'marca': brand,
        'cantidad': qty,
        'unidad': unit.name,
        'precio': price,
        'dondeComprar': store,
        'preferida': preferred,
      };

  factory Presentation.fromMap(Map<String, dynamic> m) => Presentation(
        id: m['id'] as String? ?? newId(),
        brand: m['marca'] as String? ?? '',
        qty: _d(m['cantidad']),
        unit: Unit.fromName(m['unidad']),
        price: _i(m['precio']),
        store: m['dondeComprar'] as String? ?? '',
        preferred: m['preferida'] as bool? ?? false,
      );
}

/// Insumo de cocina (harina, huevos, cajas…). El stock y el costo se llevan
/// en [unit]: si la harina se lleva en kg, [stock] son kilos y [costPerUnit]
/// es el precio de un kilo.
class Ingredient {
  const Ingredient({
    required this.id,
    required this.name,
    required this.unit,
    this.stock = 0,
    this.minStock = 0,
    this.costPerUnit = 0,
    this.supplier = '',
    this.gramsPerCup = 0,
    this.category = '',
    this.presentations = const [],
  });

  final String id;
  final String name;
  final Unit unit;
  final double stock;

  /// Cuánto pesa una taza (0 = no se sabe). Permite usar tazas o
  /// cucharadas en la receta aunque el inventario se lleve en gramos o kilos.
  final double gramsPerCup;

  /// Convierte [value] de [from] a la unidad del inventario, usando
  /// [gramsPerCup] si hace falta. `null` si no se puede.
  double? toStockUnit(double value, Unit from) =>
      convertWithDensity(value, from, unit, gramsPerCup: gramsPerCup);

  /// Convierte [value] de [from] a [to] para este ingrediente.
  double? convertQty(double value, Unit from, Unit to) =>
      convertWithDensity(value, from, to, gramsPerCup: gramsPerCup);

  /// Con este stock o menos sale el aviso de «por comprar».
  final double minStock;

  /// Precio de una [unit], tomado de la última compra.
  final double costPerUnit;
  final String supplier;

  /// «Lácteos», «Empaques»… (ver [kIngredientCategories]).
  final String category;

  /// Marcas y presentaciones en que se consigue, con su precio.
  final List<Presentation> presentations;

  bool get low => stock <= minStock;

  /// Precio de una [unit] según la presentación [p], o `null` si sus
  /// unidades no se pueden convertir (falta gramos por taza).
  double? priceFrom(Presentation p) {
    final q = toStockUnit(p.qty, p.unit);
    return q == null || q <= 0 ? null : p.price / q;
  }

  /// Presentación que fija el costo: la preferida o, si no hay, la más
  /// barata por unidad. `null` si no tiene presentaciones con precio.
  Presentation? get costPresentation {
    final priced = [
      for (final p in presentations)
        if (p.price > 0 && priceFrom(p) != null) p,
    ];
    if (priced.isEmpty) return null;
    for (final p in priced) {
      if (p.preferred) return p;
    }
    priced.sort((a, b) => priceFrom(a)!.compareTo(priceFrom(b)!));
    return priced.first;
  }

  /// Costo de una [unit] que usan recetas y productos: el de
  /// [costPresentation] o, sin presentaciones, el de la última compra.
  double get unitCost {
    final p = costPresentation;
    return p == null ? costPerUnit : priceFrom(p)!;
  }

  /// Valor del stock actual.
  double get stockValue => stock < 0 ? 0 : stock * unitCost;

  Ingredient copyWith({
    String? name,
    Unit? unit,
    double? stock,
    double? minStock,
    double? costPerUnit,
    String? supplier,
    double? gramsPerCup,
    String? category,
    List<Presentation>? presentations,
  }) =>
      Ingredient(
        id: id,
        name: name ?? this.name,
        unit: unit ?? this.unit,
        stock: stock ?? this.stock,
        minStock: minStock ?? this.minStock,
        costPerUnit: costPerUnit ?? this.costPerUnit,
        supplier: supplier ?? this.supplier,
        gramsPerCup: gramsPerCup ?? this.gramsPerCup,
        category: category ?? this.category,
        presentations: presentations ?? this.presentations,
      );

  Map<String, dynamic> toMap() => {
        'id': id,
        'nombre': name,
        'unidad': unit.name,
        'stock': stock,
        'stockMinimo': minStock,
        'costoUnidad': costPerUnit,
        'proveedor': supplier,
        'gramosPorTaza': gramsPerCup,
        'categoria': category,
        'presentaciones': [for (final p in presentations) p.toMap()],
      };

  factory Ingredient.fromMap(Map<String, dynamic> m) => Ingredient(
        id: m['id'] as String,
        name: m['nombre'] as String? ?? '',
        unit: Unit.fromName(m['unidad']),
        stock: _d(m['stock']),
        minStock: _d(m['stockMinimo']),
        costPerUnit: _d(m['costoUnidad']),
        supplier: m['proveedor'] as String? ?? '',
        gramsPerCup: _d(m['gramosPorTaza']),
        category: m['categoria'] as String? ?? '',
        presentations: [
          for (final p in (m['presentaciones'] as List? ?? const []))
            Presentation.fromMap(Map<String, dynamic>.from(p as Map)),
        ],
      );
}

/// Cambio en el stock de un ingrediente, para llevar el historial.
class StockMovement {
  const StockMovement({
    required this.id,
    required this.date,
    required this.ingredientId,
    required this.delta,
    required this.reason,
  });

  final String id;
  final DateTime date;
  final String ingredientId;

  /// Cantidad en la unidad del ingrediente: positiva entra, negativa sale.
  final double delta;

  /// «Compra», «Pedido #12», «Ajuste manual»…
  final String reason;

  Map<String, dynamic> toMap() => {
        'id': id,
        'fecha': date.toIso8601String(),
        'ingredienteId': ingredientId,
        'cantidad': delta,
        'motivo': reason,
      };

  factory StockMovement.fromMap(Map<String, dynamic> m) => StockMovement(
        id: m['id'] as String,
        date: _date(m['fecha']) ?? DateTime.now(),
        ingredientId: m['ingredienteId'] as String? ?? '',
        delta: _d(m['cantidad']),
        reason: m['motivo'] as String? ?? '',
      );
}

// ---------------------------------------------------------------------------
// Recetas y productos
// ---------------------------------------------------------------------------

/// Línea de una receta: un ingrediente en la unidad en que se mide al
/// cocinar (puede ser distinta a la del inventario: tazas vs. kilos), u otra
/// receta usada dentro de esta (el chantilly dentro de una torta).
///
/// Para una receta, [unit] `unidad` significa «recetas completas» (1 pastel
/// esponja); en peso o volumen (250 g de chantilly) hace falta que esa
/// receta diga cuánto rinde ([Recipe.yieldQty]).
class RecipeItem {
  const RecipeItem({
    this.ingredientId = '',
    this.recipeId,
    required this.qty,
    required this.unit,
  });

  /// Ingrediente usado (vacío si la línea es una receta).
  final String ingredientId;

  /// Receta usada dentro de esta, o `null` si la línea es un ingrediente.
  final String? recipeId;
  final double qty;
  final Unit unit;

  bool get isRecipe => recipeId != null;

  Map<String, dynamic> toMap() => {
        'ingredienteId': ingredientId,
        if (recipeId != null) 'recetaId': recipeId,
        'cantidad': qty,
        'unidad': unit.name,
      };

  factory RecipeItem.fromMap(Map<String, dynamic> m) => RecipeItem(
        ingredientId: m['ingredienteId'] as String? ?? '',
        recipeId: m['recetaId'] as String?,
        qty: _d(m['cantidad']),
        unit: Unit.fromName(m['unidad']),
      );
}

/// Receta base: rinde [portions] porciones con las cantidades de [items].
class Recipe {
  const Recipe({
    required this.id,
    required this.name,
    required this.portions,
    this.yieldNote = '',
    this.yieldQty = 0,
    this.yieldUnit = Unit.g,
    this.items = const [],
    this.steps = '',
    this.notes = '',
  });

  final String id;
  final String name;

  /// Porciones que rinde la receta tal como está escrita.
  final int portions;

  /// Detalle del rendimiento: «molde redondo de 20 cm».
  final String yieldNote;

  /// Peso o volumen que rinde (250 g de chantilly), o 0 si no se sabe.
  /// Permite usarla dentro de otras recetas en gramos o mililitros.
  final double yieldQty;
  final Unit yieldUnit;
  final List<RecipeItem> items;
  final String steps;
  final String notes;

  Recipe copyWith({
    String? name,
    int? portions,
    String? yieldNote,
    double? yieldQty,
    Unit? yieldUnit,
    List<RecipeItem>? items,
    String? steps,
    String? notes,
  }) =>
      Recipe(
        id: id,
        name: name ?? this.name,
        portions: portions ?? this.portions,
        yieldNote: yieldNote ?? this.yieldNote,
        yieldQty: yieldQty ?? this.yieldQty,
        yieldUnit: yieldUnit ?? this.yieldUnit,
        items: items ?? this.items,
        steps: steps ?? this.steps,
        notes: notes ?? this.notes,
      );

  Map<String, dynamic> toMap() => {
        'id': id,
        'nombre': name,
        'porciones': portions,
        'rendimiento': yieldNote,
        'rindeCantidad': yieldQty,
        'rindeUnidad': yieldUnit.name,
        'ingredientes': [for (final i in items) i.toMap()],
        'preparacion': steps,
        'notas': notes,
      };

  factory Recipe.fromMap(Map<String, dynamic> m) => Recipe(
        id: m['id'] as String,
        name: m['nombre'] as String? ?? '',
        portions: _i(m['porciones'], 1).clamp(1, 100000),
        yieldNote: m['rendimiento'] as String? ?? '',
        yieldQty: _d(m['rindeCantidad']),
        yieldUnit: Unit.fromName(m['rindeUnidad']),
        items: [
          for (final i in (m['ingredientes'] as List? ?? const []))
            RecipeItem.fromMap(Map<String, dynamic>.from(i as Map)),
        ],
        steps: m['preparacion'] as String? ?? '',
        notes: m['notas'] as String? ?? '',
      );
}

/// Una opción de un grupo: «Arequipe» en Relleno, «Ganache» en Cubierta.
/// Puede salir de una receta o de un ingrediente (para el costo y el
/// inventario) y tener un valor adicional para el cliente.
class ProductOption {
  const ProductOption({
    required this.id,
    required this.name,
    this.recipeId,
    this.ingredientId,
    this.extraPrice = 0,
  });

  final String id;
  final String name;
  final String? recipeId;
  final String? ingredientId;

  /// Lo que se le suma al precio del producto (0 = sin costo adicional).
  final int extraPrice;

  Map<String, dynamic> toMap() => {
        'id': id,
        'nombre': name,
        'recetaId': recipeId,
        'ingredienteId': ingredientId,
        'adicional': extraPrice,
      };

  factory ProductOption.fromMap(Map<String, dynamic> m) => ProductOption(
        id: m['id'] as String? ?? newId(),
        name: m['nombre'] as String? ?? '',
        recipeId: m['recetaId'] as String?,
        ingredientId: m['ingredienteId'] as String?,
        extraPrice: _i(m['adicional']),
      );
}

/// Grupo de opciones de un producto: Relleno, Cubierta… Cada unidad del
/// producto lleva [qty] [unit] de la opción elegida (300 g de relleno; en
/// `unidad` y con receta, recetas completas).
class OptionGroup {
  const OptionGroup({
    required this.id,
    required this.name,
    this.required = false,
    this.qty = 0,
    this.unit = Unit.g,
    this.options = const [],
  });

  final String id;
  final String name;

  /// Si hay que escoger una opción; si no, se puede pedir «sin».
  final bool required;
  final double qty;
  final Unit unit;
  final List<ProductOption> options;

  Map<String, dynamic> toMap() => {
        'id': id,
        'nombre': name,
        'obligatorio': required,
        'cantidad': qty,
        'unidad': unit.name,
        'opciones': [for (final o in options) o.toMap()],
      };

  factory OptionGroup.fromMap(Map<String, dynamic> m) => OptionGroup(
        id: m['id'] as String? ?? newId(),
        name: m['nombre'] as String? ?? '',
        required: m['obligatorio'] as bool? ?? false,
        qty: _d(m['cantidad']),
        unit: Unit.fromName(m['unidad']),
        options: [
          for (final o in (m['opciones'] as List? ?? const []))
            ProductOption.fromMap(Map<String, dynamic>.from(o as Map)),
        ],
      );
}

/// Lo que se vende. Si tiene [recipeId], una unidad del producto usa
/// [portions] porciones de esa receta (una torta de 20 personas = 20
/// porciones), y eso permite calcular su costo y descontar el inventario.
class Product {
  const Product({
    required this.id,
    required this.name,
    required this.price,
    this.category = '',
    this.recipeId,
    this.portions = 1,
    this.extraCost = 0,
    this.laborMinutes = 0,
    this.active = true,
    this.optionGroups = const [],
    this.components = const [],
  });

  final String id;
  final String name;
  final int price;
  final String category;
  final String? recipeId;
  final double portions;

  /// Costos que no están en la receta: caja, base, topper…
  final int extraCost;

  /// Minutos de trabajo por unidad (hornear, rellenar, decorar, empacar).
  final double laborMinutes;
  final bool active;

  /// Opciones que se escogen en cada pedido (relleno, cubierta…).
  final List<OptionGroup> optionGroups;

  /// Lo que lleva cada unidad además de su receta, en cantidad fija (no
  /// depende de las porciones): la caja, la base, 250 g de chantilly…
  /// Ingredientes o recetas, como las líneas de una receta.
  final List<RecipeItem> components;

  Product copyWith({
    String? name,
    int? price,
    String? category,
    String? recipeId,
    bool clearRecipe = false,
    double? portions,
    int? extraCost,
    double? laborMinutes,
    bool? active,
    List<OptionGroup>? optionGroups,
    List<RecipeItem>? components,
  }) =>
      Product(
        id: id,
        name: name ?? this.name,
        price: price ?? this.price,
        category: category ?? this.category,
        recipeId: clearRecipe ? null : recipeId ?? this.recipeId,
        portions: portions ?? this.portions,
        extraCost: extraCost ?? this.extraCost,
        laborMinutes: laborMinutes ?? this.laborMinutes,
        active: active ?? this.active,
        optionGroups: optionGroups ?? this.optionGroups,
        components: components ?? this.components,
      );

  Map<String, dynamic> toMap() => {
        'id': id,
        'nombre': name,
        'precio': price,
        'categoria': category,
        'recetaId': recipeId,
        'porciones': portions,
        'costoExtra': extraCost,
        'minutosTrabajo': laborMinutes,
        'activo': active,
        'opciones': [for (final g in optionGroups) g.toMap()],
        'componentes': [for (final c in components) c.toMap()],
      };

  factory Product.fromMap(Map<String, dynamic> m) => Product(
        id: m['id'] as String,
        name: m['nombre'] as String? ?? '',
        price: _i(m['precio']),
        category: m['categoria'] as String? ?? '',
        recipeId: m['recetaId'] as String?,
        portions: _d(m['porciones'], 1),
        extraCost: _i(m['costoExtra']),
        laborMinutes: _d(m['minutosTrabajo']),
        active: m['activo'] as bool? ?? true,
        optionGroups: [
          for (final g in (m['opciones'] as List? ?? const []))
            OptionGroup.fromMap(Map<String, dynamic>.from(g as Map)),
        ],
        components: [
          for (final c in (m['componentes'] as List? ?? const []))
            RecipeItem.fromMap(Map<String, dynamic>.from(c as Map)),
        ],
      );
}

// ---------------------------------------------------------------------------
// Pedidos
// ---------------------------------------------------------------------------

/// Estados de un pedido, en orden.
enum OrderStatus {
  pendiente('Pendiente'),
  enPreparacion('En preparación'),
  listo('Listo'),
  entregado('Entregado'),
  cancelado('Cancelado');

  const OrderStatus(this.label);
  final String label;

  static OrderStatus fromName(Object? n) => OrderStatus.values
      .firstWhere((s) => s.name == n, orElse: () => OrderStatus.pendiente);

  static const flow = [pendiente, enPreparacion, listo, entregado];

  /// Siguiente paso del flujo, o `null` si ya terminó.
  OrderStatus? get next {
    final i = flow.indexOf(this);
    return i >= 0 && i < flow.length - 1 ? flow[i + 1] : null;
  }

  /// Un pedido abierto todavía se está trabajando.
  bool get isOpen => this != entregado && this != cancelado;

  /// Texto corto del botón que lleva un pedido a este estado.
  String get actionLabel => switch (this) {
        enPreparacion => 'Empezar',
        listo => 'Marcar listo',
        entregado => 'Entregar',
        pendiente => 'Reabrir',
        cancelado => 'Cancelar',
      };
}

/// Por dónde llegó el pedido.
enum OrderChannel {
  whatsapp('WhatsApp'),
  instagram('Instagram'),
  tienda('En la tienda'),
  telefono('Llamada'),
  otro('Otro');

  const OrderChannel(this.label);
  final String label;

  static OrderChannel fromName(Object? n) => OrderChannel.values
      .firstWhere((c) => c.name == n, orElse: () => OrderChannel.whatsapp);
}

/// Cómo pagó el cliente.
enum PaymentMethod {
  efectivo('Efectivo'),
  nequi('Nequi'),
  daviplata('Daviplata'),
  transferencia('Transferencia'),
  tarjeta('Tarjeta'),
  otro('Otro / sin dato');

  const PaymentMethod(this.label);
  final String label;

  static PaymentMethod fromName(Object? n) => PaymentMethod.values
      .firstWhere((m) => m.name == n, orElse: () => PaymentMethod.otro);
}

/// Un pago (abono o saldo) que hizo el cliente para un pedido.
class Payment {
  const Payment({
    required this.id,
    required this.date,
    required this.amount,
    this.method = PaymentMethod.efectivo,
  });

  final String id;
  final DateTime date;
  final int amount;
  final PaymentMethod method;

  Map<String, dynamic> toMap() => {
        'id': id,
        'fecha': date.toIso8601String(),
        'valor': amount,
        'medio': method.name,
      };

  factory Payment.fromMap(Map<String, dynamic> m) => Payment(
        id: m['id'] as String? ?? newId(),
        date: _date(m['fecha']) ?? DateTime.now(),
        amount: _i(m['valor']),
        method: PaymentMethod.fromName(m['medio']),
      );
}

/// Opción escogida en una línea de pedido. Copia lo necesario (receta,
/// cantidad, adicional) para que el pedido no cambie si después se edita el
/// producto.
class OrderChoice {
  const OrderChoice({
    required this.group,
    required this.option,
    this.groupId = '',
    this.optionId = '',
    this.recipeId,
    this.ingredientId,
    this.qty = 0,
    this.unit = Unit.g,
    this.extraPrice = 0,
  });

  /// Toma la opción [o] del grupo [g] tal como está hoy.
  factory OrderChoice.of(OptionGroup g, ProductOption o) => OrderChoice(
        groupId: g.id,
        group: g.name,
        optionId: o.id,
        option: o.name,
        recipeId: o.recipeId,
        ingredientId: o.ingredientId,
        qty: g.qty,
        unit: g.unit,
        extraPrice: o.extraPrice,
      );

  final String groupId;
  final String group;
  final String optionId;
  final String option;
  final String? recipeId;
  final String? ingredientId;

  /// Cantidad por unidad del producto.
  final double qty;
  final Unit unit;
  final int extraPrice;

  Map<String, dynamic> toMap() => {
        'grupoId': groupId,
        'grupo': group,
        'opcionId': optionId,
        'opcion': option,
        'recetaId': recipeId,
        'ingredienteId': ingredientId,
        'cantidad': qty,
        'unidad': unit.name,
        'adicional': extraPrice,
      };

  factory OrderChoice.fromMap(Map<String, dynamic> m) => OrderChoice(
        groupId: m['grupoId'] as String? ?? '',
        group: m['grupo'] as String? ?? '',
        optionId: m['opcionId'] as String? ?? '',
        option: m['opcion'] as String? ?? '',
        recipeId: m['recetaId'] as String?,
        ingredientId: m['ingredienteId'] as String?,
        qty: _d(m['cantidad']),
        unit: Unit.fromName(m['unidad']),
        extraPrice: _i(m['adicional']),
      );
}

/// Línea de un pedido. Copia nombre y precio del producto para que el pedido
/// no cambie si después se edita el catálogo.
class OrderItem {
  const OrderItem({
    this.productId,
    required this.name,
    required this.qty,
    required this.unitPrice,
    this.notes = '',
    this.choices = const [],
  });

  final String? productId;
  final String name;
  final int qty;
  final int unitPrice;

  /// Personalización: sabor, mensaje, decoración…
  final String notes;

  /// Opciones escogidas (relleno, cubierta…). El [unitPrice] ya incluye sus
  /// adicionales.
  final List<OrderChoice> choices;

  int get subtotal => qty * unitPrice;

  /// «Relleno: Arequipe · Cubierta: Chantilly» (vacío si no hay).
  String get choicesText => choices.map((c) => '${c.group}: ${c.option}').join(' · ');

  Map<String, dynamic> toMap() => {
        'productoId': productId,
        'nombre': name,
        'cantidad': qty,
        'precioUnitario': unitPrice,
        'notas': notes,
        if (choices.isNotEmpty) 'opciones': [for (final c in choices) c.toMap()],
      };

  factory OrderItem.fromMap(Map<String, dynamic> m) => OrderItem(
        productId: m['productoId'] as String?,
        name: m['nombre'] as String? ?? '',
        qty: _i(m['cantidad'], 1),
        unitPrice: _i(m['precioUnitario']),
        notes: m['notas'] as String? ?? '',
        choices: [
          for (final c in (m['opciones'] as List? ?? const []))
            OrderChoice.fromMap(Map<String, dynamic>.from(c as Map)),
        ],
      );
}

/// Pedido de un cliente.
class Order {
  const Order({
    required this.id,
    required this.number,
    required this.client,
    this.phone = '',
    this.channel = OrderChannel.whatsapp,
    required this.createdAt,
    required this.dueAt,
    this.delivery = false,
    this.address = '',
    this.deliveryFee = 0,
    this.items = const [],
    this.payments = const [],
    this.status = OrderStatus.pendiente,
    this.stockApplied = false,
    this.consumed,
    this.notes = '',
  });

  final String id;

  /// Número consecutivo para la comanda: #1, #2…
  final int number;
  final String client;
  final String phone;
  final OrderChannel channel;
  final DateTime createdAt;

  /// Fecha y hora de entrega.
  final DateTime dueAt;

  /// `true` a domicilio; `false` lo recogen.
  final bool delivery;
  final String address;
  final int deliveryFee;
  final List<OrderItem> items;

  /// Pagos del cliente, del más antiguo al más reciente.
  final List<Payment> payments;
  final OrderStatus status;

  /// `true` si ya se descontaron sus ingredientes del inventario.
  final bool stockApplied;

  /// Lo que se descontó del inventario (id del ingrediente → cantidad en su
  /// unidad), para devolver exactamente eso aunque después cambien las
  /// recetas. `null` en pedidos guardados antes de llevar este dato.
  final Map<String, double>? consumed;
  final String notes;

  int get subtotal => items.fold(0, (s, i) => s + i.subtotal);
  int get total => subtotal + deliveryFee;

  /// Lo que el cliente ya pagó (suma de los abonos).
  int get deposit => payments.fold(0, (s, p) => s + p.amount);

  /// Lo que falta por cobrar.
  int get balance => max(0, total - deposit);
  bool get paid => deposit >= total;

  Order copyWith({
    String? client,
    String? phone,
    OrderChannel? channel,
    DateTime? dueAt,
    bool? delivery,
    String? address,
    int? deliveryFee,
    List<OrderItem>? items,
    List<Payment>? payments,
    OrderStatus? status,
    bool? stockApplied,
    Map<String, double>? consumed,
    bool clearConsumed = false,
    String? notes,
  }) =>
      Order(
        id: id,
        number: number,
        client: client ?? this.client,
        phone: phone ?? this.phone,
        channel: channel ?? this.channel,
        createdAt: createdAt,
        dueAt: dueAt ?? this.dueAt,
        delivery: delivery ?? this.delivery,
        address: address ?? this.address,
        deliveryFee: deliveryFee ?? this.deliveryFee,
        items: items ?? this.items,
        payments: payments ?? this.payments,
        status: status ?? this.status,
        stockApplied: stockApplied ?? this.stockApplied,
        consumed: clearConsumed ? null : consumed ?? this.consumed,
        notes: notes ?? this.notes,
      );

  Map<String, dynamic> toMap() => {
        'id': id,
        'numero': number,
        'cliente': client,
        'telefono': phone,
        'canal': channel.name,
        'creado': createdAt.toIso8601String(),
        'entrega': dueAt.toIso8601String(),
        'domicilio': delivery,
        'direccion': address,
        'valorDomicilio': deliveryFee,
        'items': [for (final i in items) i.toMap()],
        // «abono» se sigue guardando para que lo lean respaldos y versiones
        // anteriores; el detalle está en «pagos».
        'abono': deposit,
        'pagos': [for (final p in payments) p.toMap()],
        'estado': status.name,
        'stockAplicado': stockApplied,
        if (consumed != null) 'stockDescontado': consumed,
        'notas': notes,
      };

  factory Order.fromMap(Map<String, dynamic> m) {
    final id = m['id'] as String;
    final created = _date(m['creado']) ?? DateTime.now();
    return Order(
        id: id,
        number: _i(m['numero']),
        client: m['cliente'] as String? ?? '',
        phone: m['telefono'] as String? ?? '',
        channel: OrderChannel.fromName(m['canal']),
        createdAt: created,
        dueAt: _date(m['entrega']) ?? DateTime.now(),
        delivery: m['domicilio'] as bool? ?? false,
        address: m['direccion'] as String? ?? '',
        deliveryFee: _i(m['valorDomicilio']),
        items: [
          for (final i in (m['items'] as List? ?? const []))
            OrderItem.fromMap(Map<String, dynamic>.from(i as Map)),
        ],
        payments: _payments(m, id, created),
        status: OrderStatus.fromName(m['estado']),
        stockApplied: m['stockAplicado'] as bool? ?? false,
        consumed: m['stockDescontado'] is Map
            ? {
                for (final e in (m['stockDescontado'] as Map).entries)
                  e.key as String: _d(e.value),
              }
            : null,
        notes: m['notas'] as String? ?? '',
      );
  }

  /// Lee los pagos. Los pedidos de la versión 1.0.0 solo tienen «abono»: se
  /// vuelve un pago con la fecha del pedido y el medio «sin dato».
  static List<Payment> _payments(
      Map<String, dynamic> m, String orderId, DateTime created) {
    final list = m['pagos'];
    if (list is List) {
      return [
        for (final p in list) Payment.fromMap(Map<String, dynamic>.from(p as Map)),
      ]..sort((a, b) => a.date.compareTo(b.date));
    }
    final old = _i(m['abono']);
    return old > 0
        ? [Payment(id: '$orderId-abono', date: created, amount: old, method: PaymentMethod.otro)]
        : const [];
  }
}

// ---------------------------------------------------------------------------
// Gastos
// ---------------------------------------------------------------------------

/// Categorías de gastos.
const List<String> kExpenseCategories = [
  'Ingredientes',
  'Empaques',
  'Servicios',
  'Arriendo',
  'Transporte',
  'Salarios',
  'Equipos',
  'Publicidad',
  'Otros',
];

/// Gasto del negocio. Si es una compra de un ingrediente ([ingredientId]),
/// al guardarlo suma [qty] [unit] al inventario y actualiza su costo.
class Expense {
  const Expense({
    required this.id,
    required this.date,
    required this.category,
    required this.description,
    required this.amount,
    this.supplier = '',
    this.ingredientId,
    this.qty = 0,
    this.unit = Unit.g,
  });

  final String id;
  final DateTime date;
  final String category;
  final String description;
  final int amount;
  final String supplier;
  final String? ingredientId;
  final double qty;
  final Unit unit;

  bool get isPurchase => ingredientId != null && qty > 0;

  Map<String, dynamic> toMap() => {
        'id': id,
        'fecha': date.toIso8601String(),
        'categoria': category,
        'descripcion': description,
        'valor': amount,
        'proveedor': supplier,
        'ingredienteId': ingredientId,
        'cantidad': qty,
        'unidad': unit.name,
      };

  factory Expense.fromMap(Map<String, dynamic> m) => Expense(
        id: m['id'] as String,
        date: _date(m['fecha']) ?? DateTime.now(),
        category: m['categoria'] as String? ?? 'Otros',
        description: m['descripcion'] as String? ?? '',
        amount: _i(m['valor']),
        supplier: m['proveedor'] as String? ?? '',
        ingredientId: m['ingredienteId'] as String?,
        qty: _d(m['cantidad']),
        unit: Unit.fromName(m['unidad']),
      );
}
