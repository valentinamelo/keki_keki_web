// Datos de ejemplo para probar el panel: ingredientes con precios de
// referencia, recetas, productos, pedidos y gastos. Se cargan desde Ajustes
// y reemplazan lo que haya. Los precios son aproximados: cámbialos por los
// tuyos.

/// Respaldo con datos de ejemplo, en el mismo formato de exportar/importar.
Map<String, dynamic> buildSampleData({DateTime? now}) {
  final today = now ?? DateTime.now();
  DateTime day(int offset, [int hour = 10]) =>
      DateTime(today.year, today.month, today.day + offset, hour);

  Map<String, dynamic> ing(String id, String name, String unit, double stock,
          double min, double cost,
          {double cup = 0,
          String supplier = '',
          String cat = '',
          List<Map<String, dynamic>> pres = const []}) =>
      {
        'id': id,
        'nombre': name,
        'unidad': unit,
        'stock': stock,
        'stockMinimo': min,
        'costoUnidad': cost,
        'proveedor': supplier,
        'gramosPorTaza': cup,
        'categoria': cat,
        'presentaciones': pres,
      };

  Map<String, dynamic> pres(String id, String brand, double qty, String unit, int price,
          {String store = '', bool preferred = false}) =>
      {
        'id': id,
        'marca': brand,
        'cantidad': qty,
        'unidad': unit,
        'precio': price,
        'dondeComprar': store,
        'preferida': preferred,
      };

  Map<String, dynamic> item(String id, double qty, String unit) =>
      {'ingredienteId': id, 'cantidad': qty, 'unidad': unit};

  Map<String, dynamic> line(String productId, String name, int qty, int price,
          [String notes = '', List<Map<String, dynamic>> choices = const []]) =>
      {
        'productoId': productId,
        'nombre': name,
        'cantidad': qty,
        'precioUnitario': price,
        'notas': notes,
        'opciones': choices,
      };

  // Opciones de los productos: relleno y cubierta.
  Map<String, dynamic> option(String id, String name,
          {String? recipe, String? ingredient, int extra = 0}) =>
      {'id': id, 'nombre': name, 'recetaId': recipe, 'ingredienteId': ingredient, 'adicional': extra};
  Map<String, dynamic> group(String id, String name, bool required, double qty, String unit,
          List<Map<String, dynamic>> options) =>
      {
        'id': id,
        'nombre': name,
        'obligatorio': required,
        'cantidad': qty,
        'unidad': unit,
        'opciones': options,
      };
  Map<String, dynamic> choice(String groupId, String group, String optionId, String option,
          {String? recipe, String? ingredient, double qty = 0, String unit = 'g', int extra = 0}) =>
      {
        'grupoId': groupId,
        'grupo': group,
        'opcionId': optionId,
        'opcion': option,
        'recetaId': recipe,
        'ingredienteId': ingredient,
        'cantidad': qty,
        'unidad': unit,
        'adicional': extra,
      };

  var n = 0;
  Map<String, dynamic> order(String client, int dayOffset, int hour,
      List<Map<String, dynamic>> items,
      {String status = 'pendiente',
      int deposit = 0,
      bool delivery = false,
      String address = '',
      String phone = '',
      String channel = 'whatsapp',
      String method = 'nequi',
      int? paidDay,
      String notes = ''}) {
    n++;
    final created = day(dayOffset < 0 ? dayOffset - 3 : -2, 9);
    final due = day(dayOffset, hour);
    // Los entregados pagaron al entregar; los demás, al hacer el pedido.
    final paidAt = paidDay != null
        ? day(paidDay, 11)
        : status == 'entregado'
            ? due
            : created;
    return {
      'id': 'pedido-$n',
      'numero': n,
      'cliente': client,
      'telefono': phone,
      'canal': channel,
      'creado': created.toIso8601String(),
      'entrega': due.toIso8601String(),
      'domicilio': delivery,
      'direccion': address,
      'valorDomicilio': delivery ? 6000 : 0,
      'items': items,
      'abono': deposit,
      'pagos': [
        if (deposit > 0)
          {'id': 'pago-$n', 'fecha': paidAt.toIso8601String(), 'valor': deposit, 'medio': method},
      ],
      'estado': status,
      // Los pedidos de ejemplo ya preparados no vuelven a descontar stock.
      'stockAplicado': status != 'pendiente' && status != 'cancelado',
      'notas': notes,
    };
  }

  Map<String, dynamic> expense(String id, int dayOffset, String category,
          String description, int amount,
          {String supplier = ''}) =>
      {
        'id': id,
        'fecha': day(dayOffset).toIso8601String(),
        'categoria': category,
        'descripcion': description,
        'valor': amount,
        'proveedor': supplier,
        'ingredienteId': null,
        'cantidad': 0,
        'unidad': 'g',
      };

  final orders = [
    order('Laura Gómez', -9, 15, [line('p-choc-20', 'Torta de chocolate 18-20 pers.', 1, 58000)],
        status: 'entregado', deposit: 58000, phone: '300 123 4567'),
    order('Andrés Ruiz', -6, 11, [line('p-cup-6', 'Cupcakes de vainilla x6', 2, 21000)],
        status: 'entregado', deposit: 42000, channel: 'instagram', method: 'efectivo'),
    order('Café La Esquina', -3, 8, [line('p-gall-12', 'Galletas con chips x12', 3, 20000)],
        status: 'entregado', deposit: 60000, delivery: true, address: 'Cra 15 # 82-30', channel: 'telefono', method: 'transferencia'),
    order('María Fernanda', 0, 16, [
      line('p-choc-12', 'Torta de chocolate 10-12 pers.', 1, 37000, 'Mensaje: «Feliz cumpleaños, mamá»', [
        choice('g-relleno', 'Relleno', 'o-arequipe', 'Arequipe', ingredient: 'i-arequipe', qty: 200),
        choice('g-cubierta', 'Cubierta', 'o-chantilly', 'Chantilly', recipe: 'r-chantilly', qty: 250),
      ]),
      line('p-cup-6', 'Cupcakes de vainilla x6', 1, 21000),
    ], status: 'enPreparacion', deposit: 29000, phone: '311 555 0101', paidDay: 0, method: 'efectivo', notes: 'Recoge a las 4 p. m.'),
    order('Juan Pablo', 1, 10, [line('p-tres-12', 'Torta tres leches 10-12 pers.', 1, 37000)],
        deposit: 18500, delivery: true, address: 'Calle 45 # 12-08 apto 302', phone: '315 222 3344', paidDay: 0),
    order('Sofía Martínez', 1, 15, [line('p-vain-12', 'Torta de vainilla 10-12 pers.', 1, 35000, 'Decoración en azul pastel, baby shower')],
        deposit: 17500, channel: 'instagram'),
    order('Oficina Andina', 3, 9, [
      line('p-gall-12', 'Galletas con chips x12', 2, 20000),
      line('p-cup-6', 'Cupcakes de vainilla x6', 2, 21000),
    ], delivery: true, address: 'Av. El Dorado # 68-51 piso 4', channel: 'telefono'),
  ];

  // Lo que lleva cada torta además de su receta: una caja y una base.
  final cajaYBase = [
    {'ingredienteId': 'i-caja', 'cantidad': 1, 'unidad': 'unidad'},
    {'ingredienteId': 'i-base', 'cantidad': 1, 'unidad': 'unidad'},
  ];

  return {
    'app': 'keki_admin_web',
    'version': 1,
    'exportado': today.toIso8601String(),
    'ajustes': {
      'negocio': 'Keki Keki',
      'siguientePedido': orders.length + 1,
      'valorHora': 8000,
      'indirectos': 0.1,
    },
    'ingredientes': [
      ing('i-harina', 'Harina de trigo', 'kg', 8, 3, 4000,
          cup: 125, supplier: 'Mayorista', cat: 'Harinas y almidones', pres: [
        pres('pr-harina-1', 'Nariño', 2500, 'g', 8800, store: 'Insumos', preferred: true),
        pres('pr-harina-2', 'Haz de Oros', 1000, 'g', 4200, store: 'D1'),
      ]),
      ing('i-azucar', 'Azúcar', 'kg', 6, 3, 4500,
          cup: 200, supplier: 'Mayorista', cat: 'Azúcares y endulzantes'),
      ing('i-cacao', 'Cacao en polvo', 'g', 600, 250, 40, cup: 85, cat: 'Chocolates y cocoa'),
      ing('i-polvo', 'Polvo de hornear', 'g', 400, 100, 30,
          cup: 230, cat: 'Leudantes y otros polvos'),
      ing('i-huevos', 'Huevos', 'unidad', 45, 30, 600, supplier: 'Granja', cat: 'Huevos', pres: [
        pres('pr-huevos-1', 'Santa Anita', 30, 'unidad', 18000, store: 'Barrio'),
      ]),
      ing('i-leche', 'Leche', 'l', 6, 4, 4500, cat: 'Lácteos'),
      ing('i-aceite', 'Aceite vegetal', 'l', 3, 1, 9000, cat: 'Grasas y aceites'),
      ing('i-mantequilla', 'Mantequilla', 'g', 1500, 500, 32, cup: 227, cat: 'Grasas y aceites'),
      ing('i-vainilla', 'Esencia de vainilla', 'ml', 250, 100, 60,
          cat: 'Esencias, licores y colorantes'),
      ing('i-condensada', 'Leche condensada', 'g', 1200, 800, 18, cup: 300, cat: 'Lácteos'),
      ing('i-crema', 'Crema de leche', 'ml', 900, 500, 16, cat: 'Lácteos'),
      ing('i-chips', 'Chips de chocolate', 'g', 300, 400, 45, cup: 170, cat: 'Chocolates y cocoa'),
      ing('i-arequipe', 'Arequipe', 'g', 1000, 500, 0, cat: 'Lácteos', pres: [
        pres('pr-arequipe-1', 'Alpina', 500, 'g', 9500, store: 'Éxito'),
      ]),
      ing('i-caja', 'Caja para torta', 'unidad', 12, 10, 2500, cat: 'Empaques'),
      ing('i-base', 'Base de cartón', 'unidad', 15, 10, 1200, cat: 'Empaques'),
    ],
    'movimientos': [],
    'recetas': [
      {
        'id': 'r-choc',
        'nombre': 'Bizcocho de chocolate',
        'porciones': 12,
        'rendimiento': 'Molde redondo de 22 cm',
        'ingredientes': [
          item('i-harina', 2, 'taza'),
          item('i-azucar', 1.5, 'taza'),
          item('i-cacao', 0.75, 'taza'),
          item('i-polvo', 2, 'cdta'),
          item('i-huevos', 3, 'unidad'),
          item('i-leche', 1, 'taza'),
          item('i-aceite', 0.5, 'taza'),
          item('i-vainilla', 1, 'cdta'),
        ],
        'preparacion': '1. Precalentar el horno a 180 °C.\n'
            '2. Mezclar los secos: harina, azúcar, cacao y polvo de hornear.\n'
            '3. Agregar huevos, leche, aceite y vainilla; batir 2 minutos.\n'
            '4. Hornear 35–40 minutos, hasta que el palillo salga limpio.',
        'notas': 'Dejar enfriar antes de cubrir.',
      },
      {
        'id': 'r-ganache',
        'nombre': 'Ganache de chocolate',
        'porciones': 1,
        'rendimiento': 'Para rellenar o cubrir',
        'rindeCantidad': 200,
        'rindeUnidad': 'g',
        'ingredientes': [
          item('i-chips', 100, 'g'),
          item('i-crema', 100, 'ml'),
        ],
        'preparacion': 'Calentar la crema sin hervir, verter sobre el chocolate y '
            'mezclar hasta que brille. Dejar enfriar.',
        'notas': '',
      },
      {
        'id': 'r-chantilly',
        'nombre': 'Chantilly con crema de leche',
        'porciones': 1,
        'rendimiento': 'Para cubrir una torta de 22 cm',
        'rindeCantidad': 250,
        'rindeUnidad': 'g',
        'ingredientes': [
          item('i-crema', 200, 'ml'),
          item('i-azucar', 40, 'g'),
          item('i-vainilla', 1, 'cdta'),
        ],
        'preparacion': 'Batir la crema bien fría con el azúcar y la vainilla '
            'hasta que forme picos firmes.',
        'notas': '',
      },
      {
        'id': 'r-vain',
        'nombre': 'Bizcocho de vainilla',
        'porciones': 12,
        'rendimiento': 'Molde redondo de 22 cm',
        'ingredientes': [
          item('i-harina', 2.5, 'taza'),
          item('i-azucar', 1.5, 'taza'),
          item('i-mantequilla', 200, 'g'),
          item('i-huevos', 4, 'unidad'),
          item('i-leche', 1, 'taza'),
          item('i-polvo', 2.5, 'cdta'),
          item('i-vainilla', 2, 'cdta'),
          // El chantilly es otra receta: su costo y sus ingredientes se suman.
          {'ingredienteId': '', 'recetaId': 'r-chantilly', 'cantidad': 250, 'unidad': 'g'},
        ],
        'preparacion': '1. Cremar mantequilla y azúcar.\n'
            '2. Agregar los huevos uno a uno.\n'
            '3. Alternar harina con polvo de hornear y leche.\n'
            '4. Hornear a 175 °C por 40 minutos.',
        'notas': '',
      },
      {
        'id': 'r-tres',
        'nombre': 'Torta tres leches',
        'porciones': 12,
        'rendimiento': 'Refractaria de 20 × 30 cm',
        'ingredientes': [
          item('i-harina', 1, 'taza'),
          item('i-azucar', 1, 'taza'),
          item('i-huevos', 5, 'unidad'),
          item('i-polvo', 1, 'cdta'),
          item('i-leche', 400, 'ml'),
          item('i-condensada', 395, 'g'),
          item('i-crema', 300, 'ml'),
        ],
        'preparacion': '1. Batir claras a punto de nieve, agregar azúcar y yemas.\n'
            '2. Incorporar la harina con el polvo de hornear.\n'
            '3. Hornear a 180 °C por 25 minutos.\n'
            '4. Mezclar las tres leches y bañar el bizcocho tibio.',
        'notas': 'Refrigerar mínimo 4 horas.',
      },
      {
        'id': 'r-cup',
        'nombre': 'Cupcakes de vainilla',
        'porciones': 12,
        'rendimiento': '12 cupcakes',
        'ingredientes': [
          item('i-harina', 1.5, 'taza'),
          item('i-azucar', 0.75, 'taza'),
          item('i-mantequilla', 115, 'g'),
          item('i-huevos', 2, 'unidad'),
          item('i-leche', 0.5, 'taza'),
          item('i-polvo', 1.5, 'cdta'),
          item('i-vainilla', 1, 'cdta'),
        ],
        'preparacion': 'Igual que el bizcocho de vainilla; hornear 18–20 minutos en capacillos.',
        'notas': '',
      },
      {
        'id': 'r-gall',
        'nombre': 'Galletas con chips de chocolate',
        'porciones': 24,
        'rendimiento': '24 galletas medianas',
        'ingredientes': [
          item('i-harina', 2.25, 'taza'),
          item('i-mantequilla', 230, 'g'),
          item('i-azucar', 1, 'taza'),
          item('i-huevos', 2, 'unidad'),
          item('i-polvo', 1, 'cdta'),
          item('i-vainilla', 1, 'cdta'),
          item('i-chips', 1.5, 'taza'),
        ],
        'preparacion': '1. Cremar mantequilla y azúcar; agregar huevos y vainilla.\n'
            '2. Incorporar harina y polvo de hornear; luego los chips.\n'
            '3. Bolitas de 40 g; hornear a 180 °C por 10–12 minutos.',
        'notas': '',
      },
    ],
    'productos': [
      {'id': 'p-choc-12', 'nombre': 'Torta de chocolate 10-12 pers.', 'precio': 37000, 'categoria': 'Tortas', 'recetaId': 'r-choc', 'porciones': 12, 'costoExtra': 0, 'componentes': cajaYBase, 'minutosTrabajo': 45, 'activo': true,
        'opciones': [
          group('g-relleno', 'Relleno', false, 200, 'g', [
            option('o-arequipe', 'Arequipe', ingredient: 'i-arequipe'),
            option('o-ganache-r', 'Ganache', recipe: 'r-ganache', extra: 3000),
          ]),
          group('g-cubierta', 'Cubierta', true, 250, 'g', [
            option('o-chantilly', 'Chantilly', recipe: 'r-chantilly'),
            option('o-ganache-c', 'Ganache', recipe: 'r-ganache', extra: 4000),
          ]),
        ]},
      {'id': 'p-choc-20', 'nombre': 'Torta de chocolate 18-20 pers.', 'precio': 58000, 'categoria': 'Tortas', 'recetaId': 'r-choc', 'porciones': 20, 'costoExtra': 0, 'componentes': cajaYBase, 'minutosTrabajo': 60, 'activo': true},
      {'id': 'p-vain-12', 'nombre': 'Torta de vainilla 10-12 pers.', 'precio': 35000, 'categoria': 'Tortas', 'recetaId': 'r-vain', 'porciones': 12, 'costoExtra': 0, 'componentes': cajaYBase, 'minutosTrabajo': 45, 'activo': true},
      {'id': 'p-tres-12', 'nombre': 'Torta tres leches 10-12 pers.', 'precio': 37000, 'categoria': 'Tortas', 'recetaId': 'r-tres', 'porciones': 12, 'costoExtra': 2500, 'minutosTrabajo': 40, 'activo': true},
      {'id': 'p-cup-6', 'nombre': 'Cupcakes de vainilla x6', 'precio': 21000, 'categoria': 'Cupcakes', 'recetaId': 'r-cup', 'porciones': 6, 'costoExtra': 2000, 'minutosTrabajo': 30, 'activo': true,
        'opciones': [
          group('g-cup-cubierta', 'Cubierta', true, 90, 'g', [
            option('o-cup-chantilly', 'Chantilly', recipe: 'r-chantilly'),
            option('o-cup-ganache', 'Ganache', recipe: 'r-ganache', extra: 2000),
          ]),
        ]},
      {'id': 'p-gall-12', 'nombre': 'Galletas con chips x12', 'precio': 20000, 'categoria': 'Galletas', 'recetaId': 'r-gall', 'porciones': 12, 'costoExtra': 1500, 'minutosTrabajo': 25, 'activo': true},
    ],
    'pedidos': orders,
    'gastos': [
      expense('g-arriendo', -20, 'Arriendo', 'Arriendo del local', 800000),
      expense('g-servicios', -12, 'Servicios', 'Luz, agua y gas', 185000),
      expense('g-mercado', -8, 'Ingredientes', 'Mercado mayorista (harina, azúcar, huevos)', 142000, supplier: 'Mayorista'),
      expense('g-cajas', -5, 'Empaques', 'Cajas y bases de cartón', 64000),
      expense('g-domis', -2, 'Transporte', 'Domicilios de la semana', 36000),
    ],
  };
}
