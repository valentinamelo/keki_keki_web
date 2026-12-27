# Keki Keki · Panel web de administración

Panel web para administrar la pastelería Keki Keki: pedidos y comandas,
producción del día, recetas (escalado y costos), inventario, gastos y productos.
Lo usa una sola persona (la dueña del repositorio) desde el celular y el
computador, con los datos en Firebase sincronizados en tiempo real.

## Reglas de trabajo (importantes)

- **Idioma:** responder y explicar en español. Comentarios del código, textos de la
  interfaz y mensajes de commit en español.
- **Commits y push los hace la usuaria.** No hacer `git commit`, `git push` ni
  reescribir el historial a menos que lo pida explícitamente. Al terminar un cambio,
  darle los comandos para que ella los ejecute.
- **Nunca agregar `Co-Authored-By`** ni ninguna mención a Claude en commits, pull
  requests, tags o archivos. Solo su cuenta de GitHub debe aparecer como
  colaboradora. Esto aplica también si ella pide que Claude haga el commit.
- **Gitflow:** `main` = versión estable (con tags `vX.Y.Z`), `develop` = integración
  y rama por defecto. Cada cambio nuevo va en `feature/nombre-corto` desde `develop`;
  versiones en `release/X.Y.Z`; arreglos urgentes en `hotfix/X.Y.Z` desde `main`.
  Usar `git merge --no-ff`.
- Al darle comandos para zsh, no poner comentarios con paréntesis en la misma línea
  de un comando.

## Cómo está hecho

- Flutter web (Dart) con Firebase propio (separado del proyecto «keki-keki» de
  la app móvil): Cloud Firestore, Authentication (correo y clave, una sola
  cuenta) y Hosting. `lib/data/storage.dart` define `Storage` (colecciones
  `kCollections` con documentos JSON por id; `replaceAll`, `changes`, `errors`);
  `FirestoreStorage` (`firestore_storage.dart`) escucha cada colección con
  `snapshots()` y no espera las escrituras (funcionan sin internet; los
  rechazos salen por `errors`). `AppStore.load` se suscribe a `changes` y
  reemplaza solo la colección que cambió (`_apply`). `MemoryStorage` se usa en
  las pruebas (`remote` simula otro dispositivo) y `fake_cloud_firestore` en
  `test/cloud_test.dart`.
- `main.dart`: `CloudGate` (sesión con `authStateChanges`, `LoginScreen`) →
  `_CloudSession` → `KekiAdminApp` (muestra `store.errors` en rojo).
  `lib/firebase_options.dart` lo genera `flutterfire configure`.
  `firestore.rules` solo deja entrar al UID de la dueña; si se agrega una
  colección, sumarla también ahí.
- `lib/data/store.dart` (`AppStore`, un `ChangeNotifier`) tiene todo el estado y las
  operaciones; las pantallas lo leen con `StoreScope.of(context)` y actúan con
  `StoreScope.read(context)`.
- Modelos en `lib/models/models.dart` (Ingredient con sus Presentation,
  StockMovement, Recipe con sus RecipeItem, Product con sus OptionGroup y
  ProductOption, Order con sus OrderItem, OrderChoice y Payment, Expense) con
  `toMap`/`fromMap` y campos de JSON en español.
- Cálculos puros en `lib/logic/costing.dart` (escalar recetas, costos, margen,
  ingredientes necesarios) y unidades en `lib/core/units.dart`
  (`convertWithDensity` usa los «gramos por taza» del ingrediente; lb = 500 g).
- Reglas de negocio: al pasar un pedido a «En preparación» se descuentan del
  inventario los ingredientes de sus recetas (`stockApplied`) y el pedido guarda
  lo descontado (`consumed`, JSON `stockDescontado`); al cancelarlo se devuelve
  eso mismo (los pedidos viejos sin ese dato lo recalculan); editar un pedido ya
  descontado ajusta la diferencia. Una compra de ingrediente (gasto) suma stock y
  fija `costPerUnit` (y, si se hizo con una presentación y cambió el precio,
  actualiza el precio de esa presentación); borrarla o editarla devuelve el stock,
  pero no restaura el precio anterior.
- Impresión (comandas, producción, recetas): HTML generado en
  `lib/print/print_html.dart` (la comanda trae en «Para preparar» la receta,
  «lleva además» y las opciones, con las recetas usadas dentro abiertas:
  `_scaledRows`/`_fixedRow`) y abierto en pestaña nueva (`lib/web/`, con versión
  vacía `browser_stub.dart` para las pruebas).
- Ingredientes (sección «Ingredientes», `inventory_screen.dart`, enum
  `Section.inventario`): `category` y `presentations` (`Presentation`: marca,
  cantidad, unidad, precio, dónde comprar, `preferred`). `Ingredient.unitCost` es
  el costo que usan recetas y productos: la presentación preferida, si no la más
  barata por unidad, y sin presentaciones `costPerUnit` (última compra). Usar
  siempre `unitCost` para calcular, no `costPerUnit`. Para listar ingredientes
  en un desplegable usar `store.ingredientLabels()` (id → nombre; si se repite
  el nombre, con `ingredientDistinction`), no `i.name`.
- Recetas dentro de recetas: `RecipeItem.recipeId` (JSON `recetaId`; entonces
  `ingredientId` va vacío). En `unidad` son recetas completas; en peso o volumen
  se dividen por `Recipe.yieldQty`/`yieldUnit` (JSON `rindeCantidad`/`rindeUnidad`)
  con `recipeBatches`. `scaleRecipe`/`recipeCost` reciben el mapa de recetas
  (en el store: `store.scaled` y `store.costOf`) e `ingredientNeeds` expande las
  recetas usadas. `recipeContains` evita ciclos en el editor y los cálculos
  cortan si encuentran uno.
- Costos: `productCostDetail` suma ingredientes (receta escalada por porciones) +
  `fixed` (`Product.components`, JSON `componentes`: `RecipeItem` en cantidad fija
  por unidad, no escalan; `componentCost`/`fixedItemCost`) + indirectos
  (`CostSettings.overheadRate` sobre la receta y los componentes que son recetas,
  no sobre ingredientes como la caja) + `extraCost` + mano de obra
  (`Product.laborMinutes` × `CostSettings.hourlyRate`). `ingredientNeeds` también
  descuenta los componentes. Un producto sin receta pero con componentes tiene costo. Los ajustes viven en `ajustes.valorHora` e
  `ajustes.indirectos`; en 0 dan el mismo costo que la v1.0.0.
- Opciones de producto: `Product.optionGroups` (`OptionGroup` con `qty`/`unit` por
  unidad del producto y `ProductOption` con receta o ingrediente y `extraPrice`).
  En el pedido, `OrderItem.choices` (`OrderChoice`) es una copia de la opción al
  momento de pedir (no se recalcula si cambia el producto); `unitPrice` ya incluye
  los adicionales. `choiceCost`, `lineUnitCost` (`store.costOfLine`) e
  `ingredientNeeds` las cuentan. `productCost` es sin opciones.
- Importar facturas: `lib/logic/invoice.dart` (puro: `parseDianXml` lee el XML de
  la DIAN, también dentro de un AttachedDocument; `parseReceiptText` interpreta el
  texto de una foto; `suggestMatch`/`suggestPresentation`) y
  `screens/invoice_import.dart` (revisión obligatoria). `store.importInvoice`
  registra cada línea como compra (gasto + stock) y guarda la equivalencia en
  `store.invoiceMatches` (`ajustes.equivalencias`). Las fotos se leen con
  Tesseract.js desde `web/ocr` (sin internet; ver `web/ocr/LEEME.md`) vía
  `recognizeText` en `lib/web/browser_web.dart`; en las pruebas el stub devuelve
  `ocrTextForTests`/`pickedTextForTests`/`pickedImageForTests`.
- Lista de compras: `lib/logic/shopping.dart` (`shoppingList`, puro) y
  `screens/shopping_screen.dart` (diálogo, se abre desde Ingredientes, Producción e
  Inicio). Cuenta pedidos abiertos sin `stockApplied` con entrega antes del límite
  (incluidos atrasados); paquetes de `costPresentation`; lugar = tienda de la
  presentación, si no `supplier`.
- Reportes: `lib/logic/reports.dart` (`salesReport`, puro) y
  `screens/reports_screen.dart`. Cuenta pedidos entregados por `dueAt` en el
  periodo; el costo de cada línea es `store.costOfLine` (producto más las opciones
  escogidas) con precios de hoy. Un producto con alguna venta sin costo queda
  entero sin costo (no se mezcla).
- Pagos: `Order.payments` (JSON `pagos`, con fecha, valor y `medio`); `deposit`
  es la suma y se sigue guardando como `abono` para respaldos viejos. Un pedido
  sin `pagos` convierte su `abono` en un pago con medio `otro`. `paymentsBetween`
  alimenta la sección Caja (`screens/cash_screen.dart`).
- WhatsApp: `lib/logic/whatsapp.dart` arma el texto y el enlace `wa.me` (celular
  colombiano de 10 cifras → indicativo 57); `screens/whatsapp_dialog.dart` lo
  muestra para editar y lo abre con `openUrl`. No envía nada solo: abre el chat.
- Respaldo: exportar/importar JSON desde Ajustes (`exportData` / `importData`).
  `downloadBackup` (en `settings_screen.dart`) anota `lastBackup`
  (`ajustes.ultimoRespaldo`); Inicio avisa si pasan `kBackupReminderDays` (7) días.
  Cambiar el formato de datos exige mantener compatibilidad con respaldos viejos.

## Comandos

- Publicar: doble clic en `publicar_panel.command` (analyze, test,
  `flutter build web --release --no-web-resources-cdn` y
  `firebase deploy --only hosting,firestore:rules`).
- Probar en el computador: `abrir_panel.command` (sirve `build/web` en
  `http://localhost:8787`). Ojo: tanto esto como `flutter run -d chrome` usan los
  datos reales de la nube.
- Antes de dar algo por terminado: `flutter analyze` sin avisos y `flutter test` en
  verde. Si se agregan pantallas o formularios, sumarlos al recorrido de
  `test/app_test.dart` y al de celular `test/phone_test.dart`.

## Celular (responsive)

- `isCompact(context)` (ancho < `kCompactWidth` = 700) en `widgets/common.dart`.
  En el celular `Shell` usa `NavigationBar` abajo (`kPhoneSections` + «Más»,
  una hoja con las demás) en vez de `NavigationRail`.
- Tablas: `TableHeader` desaparece y cada fila devuelve un `MobileRow` (título,
  líneas, `trailing`, `bottom` y acciones `RowAction` en el menú «⋮»).
- Formularios: `FieldRow([FieldCell(..., flex/width/half/fit)])` en vez de `Row`
  con campos: en el computador es una fila; en el celular cada campo va a lo
  ancho, salvo los de `width`, `half` o `fit`, que se juntan si caben.
- Recetas en el celular: lista, y cada receta en su página (`showRecipePage`).
- Los diálogos usan casi toda la pantalla (tema en `KekiAdminApp.builder`).
