# Etapa 3.5 · POS Flutter y pendientes para 3.7

El cajero dispone de navegación Inicio, Ventas, Historial y Caja. La venta y
la caja reutilizan las operaciones RF-09 existentes: cotización del servidor,
confirmaciones, clave persistente y consulta o reconciliación del mismo intento.
La existencia consultada es informativa; el servidor valida stock y precios.
El historial consulta únicamente la caja actual y muestra fechas con zona en
hora de Ecuador continental; fechas sin zona se conservan como recibidas.

Las rutas siguen sujetas a los flags y disponibilidad del servidor. No se
activaron flags ni se ejecutó SQL. Una respuesta incierta mantiene el bloqueo;
si no se puede recuperar la operación se requiere soporte. No se infiere una
venta ni un cobro a partir de un resultado parcial.

## Pendientes para revisión en etapa 3.7

- Revisar en Android real accesibilidad, teclado, navegación y tamaños de texto;
  y realizar pruebas integradas autorizadas de caja, stock y recuperación sin
  transacciones reales.
- Historial limitado a la caja abierta actual; no se ofrece historial de cajas
  anteriores ni filtros sin una fuente autorizada. El detalle utiliza los datos
  recibidos en la lista. No se implementa entrega de pedidos de retiro aquí.
- No se dispone de resumen previo de ingresos y efectivo esperado para el cierre
  en esta interfaz; se muestran los importes confirmados por la respuesta del
  cierre. No se inventan cifras ni se anuncia conciliación completa.
- Confirmar con el propietario el alcance de 3.7 antes de hacer cambios en esa
  etapa; esta nota no autoriza iniciarla ni declara preparación para producción.

Pruebas ejecutadas: `flutter analyze` sin incidencias y `flutter test` con 95
pruebas aprobadas. Las pruebas automatizadas no sustituyen la verificación real.
