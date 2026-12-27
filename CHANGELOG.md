# Cambios

## Sin publicar

**Nuevo**

- **Se ve bien en el celular:** menú abajo con las secciones más usadas y «Más»
  para las demás; pedidos, productos, ingredientes, gastos, producción, caja,
  reportes y lista de compras en tarjetas (las acciones en «⋮»); formularios con
  los campos uno debajo del otro; cada receta en su propia página y cifras de
  Inicio de a dos. En el computador todo sigue igual.
- **Ingredientes con el mismo nombre:** al escogerlos en una receta, un producto,
  una compra o una factura, salen con lo que los distingue (marca y tamaño,
  categoría, unidad y stock), por ejemplo «Margarina (Astra 500 g · Grasas y
  aceites · en g · hay 2 kg)». En la lista de Ingredientes llevan la etiqueta
  «Nombre repetido».
- **Comanda completa:** en «Para preparar» salen también lo que lleva además
  cada producto (caja, blonda, chantilly…) y las opciones escogidas (relleno,
  cubierta) con su cantidad para todo el pedido, y las recetas usadas dentro de
  otra (el chantilly) se abren con sus ingredientes.

## v1.3.0 — 2026-12-17

**Nuevo**

- **En la nube y en tiempo real:** el panel se publica en internet (Firebase
  Hosting) y guarda los datos en Cloud Firestore. Se abre desde el celular o el
  computador y lo que se guarda en uno aparece al instante en el otro. Sin
  internet se sigue trabajando y los cambios se suben al volver la conexión.
- **Inicio de sesión** con correo y clave, y «Olvidé mi clave». Solo entra la
  cuenta de la dueña (reglas de `firestore.rules`). **Ajustes › Cuenta** muestra
  la cuenta y permite cerrar sesión.
- **`publicar_panel.command`:** revisa, compila y publica con un doble clic.
- **Lo que lleva además** cada producto en cantidad fija (caja, base, chantilly),
  con su costo y su descuento del inventario.
- **Importar facturas:** XML de la DIAN o foto leída sin internet, con revisión
  antes de guardar.

**Datos**

- Los datos ya no viven en el navegador: se pasan a la nube descargando un
  respaldo en la versión anterior y restaurándolo en esta (ver README). El
  formato del respaldo no cambia.

## v1.2.0 — 2026-11-29

**Nuevo**

- **Sección «Ingredientes»** (antes «Inventario»): funciona como la hoja de
  ingredientes de un Excel, porque las recetas apuntan al ingrediente y toman su
  precio.
- **Categorías de ingredientes**, con sugerencias o escritas a mano, para agrupar
  y filtrar la lista. La búsqueda también encuentra por marca o lugar de compra.
- **Marcas y presentaciones** de cada ingrediente: marca, contenido, precio y
  dónde comprar. La marcada con ★ fija el costo en todas las recetas; si no hay
  ninguna marcada, se usa la más barata.
- **Compras por presentación:** se elige la presentación y cuántos paquetes, y se
  llenan solos la cantidad y el valor. Si se pagó otro precio, la presentación se
  actualiza.
- **Recetas dentro de recetas:** el chantilly dentro de una torta o el pastel
  esponja en una tres leches, en recetas completas o en gramos (con el nuevo campo
  «Rinde en peso/volumen»). Su costo se suma, se escalan junto con la receta, salen
  al imprimir y sus ingredientes se descuentan al preparar un pedido. Al tocar una
  receta usada, se abre.
- **Metros y centímetros** como unidades, para el papel film y el parafinado.

**Datos**

- El respaldo pasa a la versión 3 del formato. Los respaldos anteriores se
  restauran sin problema: los ingredientes quedan sin categoría ni presentaciones
  y siguen con el precio de su última compra.
- Un respaldo de la v1.2.0 no debe restaurarse en una versión anterior del panel:
  las recetas usadas dentro de otras aparecerían como ingredientes borrados.

## v1.1.0 — 2026-11-29

**Nuevo**

- **Caja:** sección nueva con lo que se cobró cada día, separado por medio de pago
  (efectivo, Nequi, Daviplata, transferencia, tarjeta), el efectivo que debería
  haber, los gastos del día y lo cobrado en el mes.
- **Pagos con fecha y medio:** cada abono queda registrado por separado. En el
  detalle del pedido se ven todos y se puede borrar uno anotado por error.
- **WhatsApp desde el pedido:** abre el chat del cliente con el mensaje ya escrito
  para confirmar el pedido, avisar que está listo o recordar el saldo.
- **Costos reales:** valor de la hora de trabajo e indirectos (gas, luz, agua) en
  Ajustes, y minutos de trabajo en cada producto. El costo, el margen y el precio
  sugerido los incluyen, con el desglose a la vista.
- **Aviso de respaldo:** Inicio avisa si pasan 7 días sin descargar un respaldo;
  Ajustes muestra la fecha del último.

**Arreglado**

- Al cancelar, borrar o editar un pedido en preparación, el inventario recibe de
  vuelta exactamente lo que se descontó, aunque la receta haya cambiado entretanto.

**Datos**

- El respaldo pasa a la versión 2 del formato. Los respaldos de la v1.0.0 se
  restauran sin problema: el abono de cada pedido queda como un pago con el medio
  «Otro / sin dato», y los productos quedan con 0 minutos de trabajo.

## v1.0.0

Primera versión: Inicio, Pedidos con comandas, Producción del día, Productos con
costo y margen, Recetas con escalado y costos, Inventario, Gastos y Ajustes con
respaldo en JSON.
