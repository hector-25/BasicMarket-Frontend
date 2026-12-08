# Carrito después de crear un pedido

El método visible es efectivo, seleccionado por defecto. Registrar un pedido no
confirma el cobro. Tras cerrar el resultado se vuelve al catálogo, que vuelve a
consultar productos y carrito mediante el Gateway; el contador refleja la
respuesta del servidor, también si la reserva quedó pendiente de reconciliación.

El servidor actualmente no elimina las líneas compradas. La aplicación no vacía
el carrito automáticamente: un borrado posterior no preservaría de forma segura
productos añadidos concurrentemente. Por ello el carrito y su contador pueden
seguir mostrando las líneas anteriores; el cliente debe revisarlo antes de una
nueva compra. Errores y resultados inciertos tampoco provocan borrado automático.
La limpieza segura y atómica requiere una solución y contrato del servidor.
