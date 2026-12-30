# Attra · Piloto gratuito de llamadas

El cliente Flutter de cuenta usa la función callable `attraCall` en `europe-west1`. La sesión local de diseño no necesita red ni permisos multimedia. No hay despliegue de Firebase ni de LiveKit en esta entrega.

## Piloto independiente con dos iPhone

Para probar en Safari sin cuentas usa el paquete Piloto y su asistente descrito en ../tool/pilot/LEEME.txt. La base de código attra-mobile-pilot despliega únicamente attraPilot y attraPilotClose. Se usa una credencial propia ATTRA_PILOT_CONFIG. Revisa permisos, costes, caducidad y retirada en esa guía. Los pasos de la sección siguiente corresponden a usuarios con cuentas reales.

## Activación en un proyecto de pruebas

1. Crea un proyecto de LiveKit o usa un servidor propio con TLS. Deja desactivados la grabación automática, el egress y los agentes de sala. Limita la creación de tokens a este backend.
2. En Firebase usa la base de Firestore denominada `attra-database` y Node 22. Configura `LIVEKIT_URL` con el origen `wss://` del proyecto en el entorno de Functions. Crea los secretos `LIVEKIT_API_KEY` y `LIVEKIT_API_SECRET` con `firebase functions:secrets:set`. Nunca los incluyas en Flutter, Git, archivos públicos o los registros de llamadas.
3. Activa Cloud Tasks y Eventarc. La cuenta de servicio de Functions debe poder encolar tareas en `attraCloseRoom` y usar la identidad de invocación. Esta identidad necesita permiso de invocación sobre la función privada. Comprueba en Cloud Tasks que la petición autenticada llega al destino y que los reintentos están activos. No hagas público el manejador. Si la cola no admite programar el cierre, el servidor no habilita la sala.
4. En `functions`, ejecuta `npm ci`, `npm run build` y `node --test test/*.test.js`. Para incluir las reglas ejecuta desde la raíz de Attra `firebase emulators:exec --only firestore --project demo-attra "node --test --test-concurrency=1 functions/test/*.test.js"` en una copia de pruebas. Los tests vacían la base del emulador antes de cada caso, por eso se ejecutan en serie. Para el piloto actualiza conjuntamente las reglas de Firestore y Storage y las funciones de `src/index.ts`, incluidos los manejadores que sustituyen al chat anterior. La nueva versión del cliente por sí sola no desactiva los clientes antiguos.
5. Configura TTL sobre `attraCalls.expiresAt` para limpiar metadatos tras 40 días de inactividad. Comprueba que las bajas y bloqueos eliminan los datos de la llamada vía `attraMatchChanged`. No se guarda audio, vídeo, teléfono ni JWT en estos documentos. Se conservan el tipo, las fechas, los participantes, sus confirmaciones y la primera decisión privada hasta que se resuelve o expira. La segunda respuesta elimina los votos.
6. Antes de abrirlo a usuarios reales, prueba con dos cuentas de adultos consentidores y dos dispositivos, incluyendo permisos denegados, cierre de la pestaña, pérdida de red, cancelación, prórroga, bloqueo y denuncia. Verifica desde LiveKit que se elimina la sala aunque los dos clientes queden suspendidos. El vencimiento de un token por sí solo no desconecta a una persona que ya está en la sala. El tiempo de ejecución de una tarea en la nube puede retrasarse. El cliente debe cortar sus pistas al salir o vencer el contador.

## Contrato de la llamada

- `{action:"inbox"}` devuelve `calls` por identificador de match activo y `now`. No contiene votos de la otra persona. `read` necesita `matchId`. Ambas lecturas evitan escrituras. Limita el sondeo a la vista activa. El coste incluye lecturas y ejecuciones de Firebase aunque la cuenta sea gratuita.
- Las escrituras incluyen `matchId`, `action` y `version` entera. `propose` exige `video` booleano y `at` en milisegundos UTC, con cero para empezar ahora. Una contrapropuesta incrementa la versión. Solo la otra persona puede aceptar o rechazar. Se permiten hasta doce propuestas por pareja y hora.
- `accept`, `decline` y `cancel` gestionan la invitación. Cada participante debe pulsar `join` en los diez minutos siguientes a la hora pactada. La primera confirmación espera como máximo 90 segundos a la segunda. El contador de 180 segundos empieza al confirmar ambos, antes de establecer el medio.
- `token` entrega `url` y un JWT de hasta 25 segundos ligado a la sala y a una identidad efímera. En voz solo se permite publicar el micrófono. En vídeo se permite además la cámara. No se autoriza grabar ni publicar datos. Tras salir se ordena eliminar la sala y se programa una segunda limpieza tras vencer los permisos breves. Valida en el proveedor la revocación de tokens ya emitidos, especialmente en instalaciones propias.
- `extend` añade tres minutos únicamente con dos votos. `leave` termina para ambos. La decisión privada usa `voteYes` o `voteNo`. Solo dos respuestas afirmativas habilitan otra propuesta. A los siete días la decisión sin resolver caduca. No se envían notificaciones de llamada en segundo plano desde este módulo.
- El piloto aplica 25 likes diarios y un Super Like por semana, de lunes a domingo UTC, sin gastar saldos ni conceder prioridad por suscripción. Los comentarios de clientes antiguos se descartan. Las compras y el despliegue comercial quedan fuera de la validación de llamadas.

## Referencias

[Permisos de LiveKit](https://docs.livekit.io/frontends/reference/tokens-grants/) · [Colas de Firebase](https://firebase.google.com/docs/functions/task-functions)
