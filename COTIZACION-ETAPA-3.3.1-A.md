# Cotización del carrito · etapa 3.3.1-A

La integración de cotización avanzada está aplazada y no forma parte del flujo
activo del carrito. El cliente usa nuevamente `POST /api/pedidos`; las funciones
de API candidatas se conservan para una etapa posterior. La revalidación del
servidor al aprobar una cotización todavía no está implementada.

La aprobación candidata sigue cerrada. Ante un resultado incierto del pedido,
se bloquean nuevos intentos en la pantalla y se solicita consultar Mis pedidos y
contactar a la tienda. El bloqueo solo dura mientras la pantalla está abierta;
la recuperación persistente es parte de una etapa posterior no implementada.

Pendientes: contrato definitivo de aprobación, pruebas de integración con el
backend habilitado y revisión en dispositivo. No se declara listo para producción.
