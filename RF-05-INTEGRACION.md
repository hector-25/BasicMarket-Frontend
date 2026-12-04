# Integración RF-05 pendiente

La transferencia no está habilitada en la interfaz. La consulta de pago reconoce
los estados previstos en el contrato y exige que pedido, método e importe coincidan;
un estado desconocido o una respuesta incompleta se trata como no verificable.
El método `checkout` admite el valor contractual `transferencia` para una futura
integración, pero la pantalla sigue enviando únicamente efectivo.

El comprobante se enviará como `multipart/form-data`, campo `comprobante`, con
un máximo de 10 MiB. El selector existente verifica firma y tamaño en memoria;
el servidor conserva la validación definitiva de contenido y autorización.
El transporte multipart y su pantalla todavía no están implementados.

Antes de habilitar el flujo, coordinar con backend los ejemplos completos de
respuestas de inicio, carga y consulta de pago, configuración bancaria y
reserva; confirmar cómo se recuperan la clave y un resultado incierto después
de cerrar la app, y probar la integración con las rutas y flags reales. No
afirmar que un comprobante recibido equivale a pago aprobado.
