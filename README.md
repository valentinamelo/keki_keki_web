# Keki Keki — Panel de administración web (local)

Panel en el navegador para manejar la pastelería: pedidos y comandas, producción
del día, inventario, gastos, recetas con escalado y costos, y productos con margen.
Es independiente de la app móvil: no usa Firebase ni internet, y los datos viven en
el navegador del computador donde se usa.

Hecho con Flutter web. Base de datos local: IndexedDB del navegador (paquete `hive_ce`).

## Cómo abrirlo

**Doble clic en `abrir_panel.command`** (en Finder). Compila la versión web si hace
falta, la sirve en <http://localhost:8787> y la abre en Chrome. Deja abierta la
ventana de Terminal mientras usas el panel.

> La primera vez macOS puede bloquearlo: clic derecho › Abrir › Abrir.

Para desarrollar (recarga en caliente, pero **con datos temporales** que se borran
al cerrar): `flutter run -d chrome`.

### Dónde quedan los datos (importante)

- Se guardan en el navegador **para esa dirección** (`http://localhost:8787`). Si
  abres el panel en otro puerto, otro navegador u otro computador, empieza vacío.
- Si borras los datos de navegación de Chrome («Cookies y otros datos de sitios»),
  se pierden.
- Por eso: **Ajustes › Descargar respaldo** cada semana, y guarda el archivo `.json`
  en Drive o en una memoria. **Restaurar respaldo** lo vuelve a cargar.
- Si pasan 7 días o más sin descargar un respaldo, **Inicio muestra un aviso** con
  el botón para hacerlo. En Ajustes se ve la fecha del último.
- Para probar sin miedo: **Ajustes › Cargar ejemplos** (reemplaza lo que haya).

## Qué hace cada sección

| Sección | Para qué |
|---|---|
| **Inicio** | Aviso si toca descargar un respaldo; ventas, gastos y utilidad del mes; lo que falta por cobrar; próximos pedidos (y atrasados); ingredientes por comprar; gastos por categoría. |
| **Pedidos** | Crear, editar y seguir pedidos (cliente, canal, fecha y hora, domicilio, productos con personalización, abono). Filtros por estado y fecha, búsqueda, registrar pagos (valor, medio y fecha; se pueden borrar si fueron un error), imprimir comanda y escribirle al cliente por **WhatsApp** (confirmar el pedido, avisar que está listo o recordar el saldo, con el mensaje ya escrito). Estados: Pendiente → En preparación → Listo → Entregado (o Cancelado). Al escoger un producto con opciones aparecen sus listas (relleno, cubierta…); el precio suma los adicionales y la comanda, la producción y el mensaje de WhatsApp las muestran. |
| **Caja** | Lo que se cobró en un día (hoy, ayer u otro), separado por medio de pago (efectivo, Nequi, Daviplata, transferencia, tarjeta), el efectivo que debería haber, los gastos de ese día y lo cobrado en el mes. |
| **Producción** | Comandas del día elegido (hoy, mañana…) y los ingredientes que necesitan, comparados con el stock: qué falta comprar. Imprime todas las comandas o la lista de producción. |
| **Productos** | Lo que se vende, con su receta y cuántas porciones usa. Calcula costo (con minutos de trabajo por unidad), margen y un precio sugerido (margen del 60 %). Cada producto puede tener **opciones que se escogen en el pedido**: grupos como Relleno (opcional) o Cubierta (obligatoria), con cuánto lleva una unidad (300 g) y opciones que salen de una receta o un ingrediente, con valor adicional si aplica. También **lo que lleva además en cantidad fija** (la caja y la base de su tamaño, el chantilly que lleva siempre): no crece con las porciones, se suma al costo y se descuenta del inventario. |
| **Recetas** | Ingredientes, preparación y rendimiento. Escala por porciones (×½, ×2, ×3 o cualquier número) o por tamaño de molde redondo; muestra las cantidades como en la receta, en gramos o en la unidad del inventario; calcula costo total y por porción. Se puede imprimir. Una receta puede **llevar otras recetas** (el chantilly dentro de una torta, el pastel esponja en una tres leches): en recetas completas o en gramos si la receta usada dice cuánto rinde. Su costo se suma y sus ingredientes se descuentan al preparar. Al tocar una receta usada se abre. |
| **Ingredientes** | El catálogo de insumos, como la hoja de ingredientes de un Excel: cada uno con su **categoría** y sus **marcas y presentaciones**. Al crearlo se escribe nombre, marca, cantidad y unidad del paquete (1000 g), precio y dónde comprar, y el panel **calcula el valor unitario** ($3,7 por g); la unidad del inventario se elige sola (g, ml, und o m). La presentación marcada con ★ fija el costo en todas las recetas; si no hay ★, se usa la más barata. También el inventario: stock, mínimo para avisar, valor en bodega, compras (eligiendo la presentación y cuántos paquetes), ajustes por conteo e historial. Filtro por categoría y búsqueda por nombre, marca o lugar de compra. **Lista de compras** (también en Producción e Inicio): lo que falta para los pedidos de hoy, 3 o 7 días (y para no bajar del mínimo), en paquetes de la presentación ★, agrupado por lugar de compra con valor estimado; se imprime o se manda por WhatsApp. **Importar factura** (también en Gastos): la factura electrónica (.xml de la DIAN) o una foto leída en el computador sin internet; cada línea se revisa (ingrediente, presentación o cantidad, valor) antes de sumarla al inventario como compra, y lo corregido se recuerda para la próxima. |
| **Gastos** | Gastos por mes y categoría; exportar a Excel (CSV). Una compra de ingrediente suma la cantidad al inventario y actualiza su precio. |
| **Reportes** | Por mes o por año: ventas, costo de lo vendido, ganancia y margen, pedido promedio; **cada producto ordenado por la ganancia que deja** (unidades, ventas, costo, ganancia y margen, exportable a Excel); ventas por canal y por día de entrega. Cuenta los pedidos entregados y usa los costos de hoy. |
| **Ajustes** | Nombre del negocio (sale en las comandas), costos (valor de tu hora de trabajo e indirectos), respaldo, datos de ejemplo y borrar todo. |

## Cómo se conectan las piezas

```
Ingrediente (categoría, marcas y presentaciones con precio, stock, gramos por taza)
   ↑ lo usa
Receta (rinde N porciones y, si se quiere, un peso: 250 g; cada ingrediente
        en su unidad: tazas, g, cdta… y también otras recetas: 250 g de chantilly)
   ↑ la usa
Producto (precio; usa P porciones de la receta + lo que lleva además en cantidad
          fija: caja, base, chantilly; otros costos sin inventario;
          opciones como relleno o cubierta, que salen de otra receta o ingrediente)
   ↑ se vende en
Pedido (líneas con producto, cantidad, opciones escogidas y personalización;
        pagos con fecha y medio)
```

- **Costo de un producto** = ingredientes (costo de la receta ÷ porciones de la
  receta × porciones que usa) + lo que lleva además en cantidad fija (caja, base,
  chantilly…, con su precio real) + indirectos (un % de lo que se cocina: la receta
  y las recetas que lleva además, no la caja ni la base) + otros costos (topper,
  cinta…) + mano de obra (minutos de trabajo × valor de la hora). El % y el valor de la hora se ponen en **Ajustes › Costos**; vacíos no
  suman. En Productos, al pasar el cursor sobre el costo se ve el detalle.
- **Opciones del pedido:** el relleno, la cubierta… que se escogen en cada pedido
  suman su costo (con indirectos) y se descuentan del inventario. Por eso el costo
  que muestra Productos es sin opciones, y Reportes sí las cuenta.
- **Inventario automático:** cuando un pedido pasa a **En preparación**, se descuentan
  los ingredientes de sus recetas (escaladas, con las recetas usadas dentro y las
  opciones escogidas) y el pedido guarda lo que se descontó.
  Si se cancela, se devuelve exactamente eso, aunque la receta haya cambiado. Si se
  edita un pedido ya descontado, se ajusta la diferencia. Todo queda en el historial.
- **Pagos:** cada abono queda con su fecha y su medio. Lo abonado y el saldo del
  pedido salen de la suma de sus pagos, y la Caja los agrupa por día. Los pedidos
  de respaldos anteriores, que solo tenían un abono, quedan con un pago en la fecha
  del pedido y el medio «Otro / sin dato».
- **Compras:** un gasto marcado como compra de ingrediente suma stock. Si el
  ingrediente tiene presentaciones y la compra se hizo con una, actualiza el precio
  de esa presentación cuando cambió; si no tiene, fija el precio por unidad (valor
  pagado ÷ cantidad). Borrar o editar la compra devuelve el stock, pero no el
  precio anterior (ese se corrige en el ingrediente).

### Unidades y conversión

- Peso: g, kg, lb (500 g, la libra colombiana), oz. Volumen: ml, l, taza (240 ml),
  cda (15 ml), cdta (5 ml). Conteo: unidad. Largo: m y cm (papel film o parafinado).
- Dentro del mismo tipo se convierte siempre (1,5 kg = 1500 g; 3 cdta = 1 cda).
- Entre volumen y peso hace falta saber cuánto pesa una taza del ingrediente:
  **gramos por taza** en el inventario (harina ≈ 125, azúcar ≈ 200, cacao ≈ 85,
  mantequilla ≈ 227). Con eso una receta puede decir «2 tazas de harina» aunque la
  harina se lleve en kilos. Si falta ese dato, la receta lo avisa.
- Escalar por molde redondo usa el área: de 20 cm a 25 cm multiplica por (25 ÷ 20)².

## Estructura del código

```
lib/
  main.dart                 Arranque: abre la base local y monta la app
  core/
    format.dart             Pesos ($58.000), fechas en español, números con coma
    units.dart              Unidades y conversiones (con gramos por taza)
    theme.dart              Colores y tema de Keki Keki
  models/models.dart        Ingrediente, Movimiento, Receta, Producto, Pedido, Gasto
  logic/costing.dart        Escalar recetas, costos, márgenes e ingredientes necesarios
  logic/whatsapp.dart       Mensajes para clientes y enlace wa.me
  logic/reports.dart        Reporte de ventas: productos, canales y días
  logic/shopping.dart       Lista de compras por lugar, en paquetes
  logic/invoice.dart        Facturas: XML de la DIAN, texto de fotos y sugerencias
  data/
    storage.dart            Guardado en IndexedDB (Hive) o en memoria (pruebas)
    store.dart              Estado de la app y todas las operaciones (inventario, pedidos…)
    sample_data.dart        Datos de ejemplo
  print/print_html.dart     Páginas para imprimir: comandas, producción, recetas
  web/                      Descargar archivo, abrir archivo o foto, imprimir, leer
                            fotos (navegador)
  widgets/common.dart       Componentes compartidos
  screens/                  Una pantalla por sección + formularios
test/
  logic_test.dart           Unidades, escalado, costos, ingredientes necesarios
  store_test.dart           Inventario con pedidos y compras, consecutivos, respaldo
  whatsapp_test.dart        Celulares y textos de los mensajes de WhatsApp
  reports_test.dart         Reporte de ventas por producto, canal y día
  shopping_test.dart        Lista de compras: faltantes, paquetes y lugares
  options_test.dart         Opciones de producto: costo, inventario y guardado
  invoice_test.dart         Facturas: XML, fotos, tamaños, sugerencias y registro
  app_test.dart             Recorrido por todas las secciones y formularios
```

Pruebas: `flutter test` (62 pruebas). Análisis: `flutter analyze`.

## Versiones

Lo que cambia en cada versión está en [CHANGELOG.md](CHANGELOG.md).

## Limitaciones

- Un solo computador y un solo navegador (es local por diseño). Para usarlo desde
  varios equipos habría que pasar los datos a un servidor o a Firebase.
- No convierte entre unidades y peso (por ejemplo «1 huevo = 50 g»): los ingredientes
  por unidad se llevan siempre en unidades.
- El costo de un ingrediente es el de su presentación preferida (o la más barata),
  no un promedio. Sin presentaciones, es el de la última compra.
- Borrar o editar una compra devuelve el stock, pero no el precio que tenía el
  ingrediente o la presentación antes de esa compra (se corrige en Editar).
- Leer una foto de factura es aproximado (papel térmico, fotos torcidas,
  abreviaturas): por eso siempre se revisa antes de guardar. La factura
  electrónica (.xml) es exacta. El lector de fotos (Tesseract, en `web/ocr`)
  ocupa unos 10 MB y funciona sin internet.
- Imprimir abre una pestaña nueva: si Chrome bloquea ventanas emergentes, hay que
  permitirlas para `localhost`.
