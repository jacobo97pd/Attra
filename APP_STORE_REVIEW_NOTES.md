# Attra — Reenvío a App Review

Respuesta a la **Submission ID 91170659-678e-46d8-8241-beabd7ae4c5b** (revisión
del 4 de agosto de 2026, versión 1.0 (61), iPad Air 11-inch).

Estado a 31 de diciembre de 2026, versión **1.0.98 (109)**: Attra se lanza
**gratis**, sin suscripciones ni compras, y las llamadas de voz y vídeo
sustituyen al chat. La versión anterior de este documento está en el historial
de Git.

| Guideline | Qué se ha hecho | Qué falta |
| --- | --- | --- |
| 3.1.2(c) | No se ofrece ninguna suscripción ni compra en la app. EULA y privacidad enlazados en el acceso y en Ajustes | No incluir las compras ni suscripciones en el envío |
| 2.1(a) | Dos cuentas de teléfono de prueba con código fijo | Meter los accesos en App Review Information y comprobar que siguen teniendo match entre ellas |
| 1.2 | Aceptación previa obligatoria con tolerancia cero; denunciar y bloquear desde perfil, historia y llamada | Grabar el vídeo en un iPhone o iPad físico |

Las credenciales **no** se escriben aquí ni en Git: están en Firebase →
Authentication → Método de acceso → Teléfono → Números de prueba.

## Vídeo que pide Apple (iPhone o iPad físico, build que se envía)

Antes: Ajustes → Seguridad → «Proteger capturas de pantalla» desactivado, y
sesión cerrada. Usar solo perfiles de prueba y **no bloquear la cuenta
compañera**.

1. Pantalla de acceso con la casilla sin marcar. Tocar «Continuar con teléfono»
   para que se vea que exige aceptar.
2. Abrir Condiciones de uso (sección 1, tolerancia cero), EULA y Privacidad.
3. Marcar la casilla y entrar con la cuenta principal.
4. Descubrir → ⋯ → Reportar → motivo → enviar.
5. Descubrir, otro perfil → ⋯ → Bloquear → confirmar → ya no aparece.
6. Llamadas → abrir el match → escudo → se ven Bloquear y Denunciar.

## App Review Information → Notes

```text
Attra is a free dating app. This version offers no subscriptions and no in-app
purchases.

HOW TO SIGN IN
The User name field contains a Firebase test phone number and the Password field
contains its fixed six-digit code. No SMS is sent.
1. On the first screen, tick the box to accept the Terms of Use and EULA.
2. Tap "Continuar con teléfono" and enter the phone number.
3. Enter the six-digit code.
If the app asks you to accept the updated terms, tick the box and continue.

WHAT TO TRY
- "Descubrir" (first tab): profile cards. Some are sample profiles that we
  created for testing. They do not reply.
- "Likes" (second tab): received and sent likes, and matches.
- "Llamadas" (third tab): voice and video calls with a match. Calls replaced the
  text chat of earlier versions. Both people must accept and join. A call lasts
  three minutes and is extended only if both agree. Calls are not recorded.
- "Perfil" (fourth tab): profile, settings, legal documents, account deletion.

SAFETY (GUIDELINE 1.2)
- Terms with a zero-tolerance policy must be accepted before registering or
  signing in.
- Report or block: Descubrir > "..." on a profile > "Reportar" or "Bloquear".
  Also available in calls and stories. No match is needed.
- Reports are reviewed within 24 hours.

SUBSCRIPTIONS (GUIDELINE 3.1.2)
The previously reviewed build offered subscriptions. They have been removed from
the app, so there is no purchase screen. The Terms of Use (EULA) and Privacy
Policy are linked on the sign-in screen and in Perfil > Ajustes.
```

## Respuesta a Apple (enviar con el vídeo, no antes)

```text
Hello,

Thank you for your review. We have submitted version 1.0.98 (109).

Guideline 3.1.2(c): Attra is now free. We removed all subscriptions and in-app
purchases from the app. The Terms of Use (EULA) and the Privacy Policy are linked
on the sign-in screen, in Settings and in the App Description.

Guideline 2.1(a): App Review Information now contains a demo account with
pre-populated content. It uses a test phone number with a fixed code, so no SMS
is needed. A second account is available for testing calls.

Guideline 1.2: Users must accept the Terms of Use and EULA, which state that
there is no tolerance for objectionable content or abusive users, before they
register or sign in. Users can report content and block other users from
profiles, stories and calls. The attached screen recording, captured on a
physical device, shows the agreement, the report flow and the block flow.

Best regards,
Attra
```
