# Cambios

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
