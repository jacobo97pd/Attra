# Attra 1.0.98+106 · Piloto gratuito de llamadas

«Aquí no coleccionas matches. Conoces personas».

## Dos iPhone sin crear cuentas

El piloto compilado se incluye en la carpeta [Piloto](../Piloto/). Consulta [su guía de arranque](../Piloto/LEEME.txt). El asistente local solicita el acceso del administrador a Firebase y las credenciales de un proyecto de LiveKit Cloud de pruebas. Los dos participantes solo necesitan Safari y su QR individual. El visor del ordenador requiere Node.js 24 LTS desde 24.15 y comparte un enlace diferente con cada iPhone. La prueba empieza en la pantalla de emparejamiento, fuera del flujo de citas de producción.

La entrada lib/main_pilot.dart utiliza el mismo panel de llamada y el mismo cliente LiveKit de Attra. Las funciones attraPilot y attraPilotClose se despliegan por separado mediante tool/pilot. El asistente no despliega las reglas de la aplicación ni la versión de producción. Las invitaciones duran como máximo dos horas y cada clave de sesión se asocia a una pestaña del navegador. La página temporal de Hosting puede abrirse por URL. Las invitaciones y la autorización del servidor restringen el acceso a la llamada. En toda la prueba usa credenciales exclusivas y verifica las reglas del proyecto. Revisa la limpieza de funciones y secretos al terminar.

## Qué probar en la sesión de diseño

En **Perfil de prueba**, da un like a Inés y pulsa **Proponer llamada**. Elige voz o vídeo y propón hablar ahora o a otra hora. En los cuadros «Simular respuesta» decides qué hace la otra persona. Acepta, entra por tu parte y simula que entra la otra. El contador empieza cuando están los dos. Prueba a solicitar tres minutos más, aceptar la prórroga, colgar y responder si quieres repetir. Prueba también una negativa. Solo dos síes permiten proponer otra llamada.

En **Llamadas** hay una invitación de Marta y una videollamada acordada con Lara. Puedes acordar otro momento o avanzar el reloj de prueba. En **9 perfiles** empiezas con las nueve fichas disponibles en Descubrir. Toca los lados de la foto para recorrer la galería. Abre una ficha para ver sus respuestas e intereses.

La aplicación usa el mismo HomeShell de Flutter. En la prueba local, lib/main_iphone.dart proporciona los datos ficticios. El modo local no accede al micrófono ni a la cámara para las llamadas, no envía denuncias reales y pierde los cambios al reiniciar. Los 21 retratos de la galería y la portada se generaron con IA. Las biografías y los distintivos son ficticios. Consulta tool/iphone17/fuentes.txt.

**Iniciar sesión** abre lib/main.dart con la configuración de Firebase del proyecto. Las acciones de una cuenta autenticada pueden afectar a datos reales. Utiliza cuentas de prueba y revisa los dominios admitidos. Los proveedores de acceso, la verificación de identidad, la búsqueda por referencia visual y las comunicaciones de red requieren sus respectivos servicios. Nunca copies las claves privadas de LiveKit al cliente.

## Criterios de producto

- El acceso, Descubrir, Likes, el match, Llamadas y Mi perfil comparten fotografía, fondos oscuros y controles violeta. Se conservan las preferencias detalladas de personalidad, aspecto, estilo e intereses.
- El piloto trata a todas las cuentas por igual al ordenar por afinidad. Se mantiene el límite de 25 likes diarios y se permite un Super Like por semana UTC. El plan Premium se comunica como una posibilidad futura. Esta versión no implementa su venta.
- Se sustituye el chat individual por propuestas de llamada. El código histórico de chat y sus pruebas se conservan para la migración. No se eliminan historiales. El cierre de las operaciones antiguas para clientes anteriores exige desplegar también el servidor y las reglas.
- La invitación no activa dispositivos. En una cuenta real se solicitan permisos al entrar y se utiliza LiveKit. En voz no se concede el permiso de publicación de vídeo. No se programa grabación. La prueba web local valida la interfaz y las decisiones de ambas partes, sin tráfico multimedia entre dispositivos.
- Para usar cuentas reales y matches de Attra configura Firebase, LiveKit, la cola de cierre y el control de acceso siguiendo functions/CALLS.md. Este paquete no despliega servicios, no entrega secretos y no incluye binarios firmados de iOS o Android. Queda pendiente la validación en dos dispositivos con medios reales, incluyendo la prueba en un iPhone físico.

## Reproducir el cliente

La carpeta Prueba del ZIP ya incluye la compilación web. El marco simula 402 × 874 píxeles lógicos y adapta su tamaño a la ventana. Usa Chrome o Safari. No emula iOS, sensores ni permisos nativos.

Para reconstruir la prueba desde la raíz de Attra usa Bash y Flutter 3.41.7 en el PATH.

```sh
bash tool/iphone17/build.sh
python3 -m http.server 8170 --bind 127.0.0.1 --directory build/iphone17
```

Abre http://127.0.0.1:8170/ en el mismo equipo. Para compilar la aplicación habitual sin las fichas locales usa `flutter build web --release`. Ejecuta `flutter analyze` y `flutter test` para comprobar el cliente. Las instrucciones de compilación y pruebas de Node están en functions/CALLS.md.

## Reconstrucción del piloto de Safari

Desde la raíz de Attra, en una carpeta nueva, ejecuta estos comandos. package.mjs genera las carpetas www y server y exige que estén vacías para no sobrescribir archivos.

```sh
flutter pub get
flutter build web --release --no-pub --no-web-resources-cdn --base-href / --no-wasm-dry-run --target lib/main_pilot.dart -O2 --output build/pilot-web --dart-define=BROWSER_IMAGE_DECODING_ENABLED=false
npm --prefix functions ci
npm --prefix functions run build
node tool/pilot/package.mjs
sh tool/pilot/probar.sh --check
```

En Windows puedes usar Probar-Attra.cmd --check desde tool/pilot para la última comprobación. Sin --check el asistente pide confirmación del despliegue. Consulta tool/pilot/LEEME.txt para la activación, los permisos, posibles costes y los pasos de retirada.

## Pruebas y alcance

- Análisis de Flutter sin incidencias. 1.309 pruebas del cliente superadas, más dos casos de emparejamiento en ventanas de 375 × 640 y 402 × 772. Las nueve pruebas centradas en llamadas y emparejamiento se volvieron a ejecutar tras el ajuste para iPhone. Se corrigieron detalles de presentación, legibilidad y accesibilidad y la identificación del remitente de un like.
- 287 pruebas de servidor superadas con el emulador de Firestore 1.19.8. Las funciones declaran Node 22. El entorno de validación local usó Node 24.24.0.
- Prueba local de transporte con dos clientes Python LiveKit RTC 1.4.0, audio sintético y fotogramas de prueba enviados en ambos sentidos. Se probaron voz y vídeo con el flujo de cuenta y el de invitación, la prórroga de tres minutos, el cierre de sala y la decisión privada. Autenticación de cuenta, envío de eventos y entrega de tareas controlados por el test. No se conectó a servicios reales de Google.
- Para reproducir el test tras compilar las funciones utiliza Bash, Java, OpenSSL, el módulo Python livekit y las variables FIRESTORE_JAR y LIVEKIT_BIN con las rutas del emulador y del ejecutable livekit-server. Ejecuta bash functions/test/media/run.sh. La validación en este entorno aislado usó LiveKit Server 1.14.1 compilado con la enumeración de interfaces limitada a loopback. El paquete no incluye este binario.
- Faltan la autorización y comprobación en la nube y la prueba con los dos iPhone físicos. El asistente de Windows se incluye como script y la instalación se comprobó en Linux.
