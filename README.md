# BasicMarket móvil

## Demo Android por Wi-Fi local (solo debug)

En PowerShell, desde `Frontend/`, con el teléfono conectado por Wi-Fi al
equipo de desarrollo de Flutter (p. ej. depuración inalámbrica emparejada), o
para generar un APK e instalarlo por un medio confiable:

```powershell
flutter run --debug --dart-define=API_BASE_URL=http://192.168.115.143:4000
flutter build apk --debug --dart-define=API_BASE_URL=http://192.168.115.143:4000
```

El APK queda en `build/app/outputs/flutter-apk/app-debug.apk`. La IP debe ser
la del equipo que expone el Gateway y puede cambiar; teléfono y servidor deben
poder comunicarse por la red, sin aislamiento de clientes, y el puerto 4000
debe ser accesible en el firewall. El Gateway debe escuchar en una interfaz LAN;
si solo escucha en `127.0.0.1`, otro dispositivo no puede alcanzarlo. Sin
`--dart-define`, se conserva `http://127.0.0.1:4000`, útil en dispositivo físico
con `adb reverse tcp:4000 tcp:4000`.

HTTP está permitido por el manifiesto **solo en debug**, para pruebas locales;
profile y release lo deshabilitan. No usar esta excepción en producción: HTTP
expone credenciales, cookies y datos a la red y no satisface RNF-01 (HTTPS).
Usar únicamente una red de prueba confiable y cuentas de prueba autorizadas.
El cliente envía `Origin: basicmarket://movil` en mutaciones y gestiona cookies
en memoria; el servidor debe admitir ese origen y emitir cookies compatibles
con el entorno de pruebas. El cliente actual procesa manualmente cookies sin
aplicar atributos como `Secure`, `Domain` o `Path`: no confiar en que estos
atributos impidan su envío por HTTP. No se garantiza autenticación LAN sin
verificar la configuración real del Gateway y Auth. No guardar credenciales en
el comando ni en los registros. La sesión en memoria se pierde al cerrar la app.
