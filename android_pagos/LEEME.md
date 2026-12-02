# Compras en Google Play (juego completo, Tutor IA y recargas)

Qué hay (2 dic; antes, una sola suscripción Premium):

- **Gratis para todos**: las chapas de cada jugada (Stockfish) y el asistente. Las explicaciones («Explícamelo») y las
  preguntas al tutor, en las 5 primeras partidas con tutor (y un cupo de 40 en el servidor, como red).
- **Juego completo** (`juego_completo`, producto de compra única **no consumible**): campeonatos desde la tercera
  ronda, el torneo del gran hotel y el rival «Experto» (Stockfish). Funciona en el móvil sin servidor: lo da Google
  Play, la app lo **reconoce** y lo guarda sin fecha. Si Google deja de devolverlo (reembolso), se quita.
- **Tutor IA** (`tutor_mensual`, suscripción mensual): un cupo de explicaciones o preguntas al mes (`CUPO_TUTOR` en
  `worker/wrangler.toml`, 200 de serie).
- **Recarga** (`explicaciones_100`, producto de compra única consumible): 100 explicaciones más, que no caducan.
- **Premium antiguo** (`premium_mensual`, 4,99 €): ya no se vende. Quien lo tenga conserva 300 al mes y el juego
  completo mientras siga suscrito.

Cómo funciona:

1. La app (complemento `PagosGoogle.java`, Play Billing Library 8.3.0) abre la compra de Google Play.
2. La suscripción o la recarga pagada va al servidor (`/premium/alta` o `/premium/recarga`), que la **verifica con Google** (Android
   Publisher API) y apunta el cupo en la cuenta anónima del móvil (`worker/src/cuentas.js`, un Durable Object por
   cuenta). La app nunca se da a sí misma el tutor. El juego completo no pasa por el servidor (no gasta nada en él).
3. Después la app reconoce la suscripción y el juego completo, o consume la recarga (si no, Google la devuelve a los 3 días).
4. Cada explicación o pregunta gasta una del cupo; si falla, se devuelve. Sin cupo, el servidor contesta 402 y la app
   ofrece Premium o una recarga.

## Lo que tiene que hacer Pablo (una vez)

### 1. Productos en Play Console

Play Console → A Chess Way → **Monetizar con Play** → Productos:

- **Productos de compra única** → Crear producto: ID `juego_completo`, nombre «Juego completo», precio de compra
  única de 3,99 € en España (en bloque, 3,29 € sin IVA: Play convierte al resto de países), y **activarlo**.
- **Suscripciones** → Crear suscripción: ID `tutor_mensual`, nombre «Tutor IA». Añadir un **plan base** de renovación
  automática **mensual** (`mensual`) de 3,99 €/mes en España (en bloque, 3,29 € sin IVA) y **activarlo**.
- `explicaciones_100` (1,99 €) ya existe. `premium_mensual`: desactivar su plan base para que no se venda más (los
  suscriptores actuales siguen).

Los ID tienen que ser exactamente esos.

### 2. Cuenta de servicio para que el servidor verifique las compras

1. En Google Cloud Console (el mismo proyecto que Play Console usa, o uno nuevo): **APIs y servicios → Biblioteca**,
   activar **Google Play Android Developer API**.
2. **IAM → Cuentas de servicio** → Crear cuenta de servicio (p. ej. `pagos-achessway`). Sin roles de Cloud.
3. En esa cuenta → **Claves → Añadir clave → JSON**. Se descarga un archivo `.json`. **No lo pegues en ningún chat.**
4. Play Console → **Usuarios y permisos → Invitar usuario**: el correo de la cuenta de servicio
   (`…@….iam.gserviceaccount.com`), con permiso de la app A Chess Way: **Ver información financiera** y
   **Gestionar pedidos y suscripciones**.
5. GitHub → repositorio → Settings → Secrets and variables → Actions → **New repository secret**: nombre
   `GOOGLE_PLAY_SA`, valor: el contenido completo del `.json`.
6. Volver a desplegar el servidor (Actions → «Servidor del profesor IA» → Run workflow). El paso «Cuenta de servicio
   de Google Play» la sube como secreto de Cloudflare.

Google puede tardar **hasta 24–36 h** en dar acceso a una cuenta de servicio recién invitada: mientras, la
verificación devuelve error y la app dice que lo volverá a intentar (no se cobra dos veces).

### 3. Probar sin pagar

Play Console → **Configuración → Pruebas de licencias**: añadir tu cuenta de Google. Con ella, las compras de la app
instalada desde Play (prueba interna) usan tarjetas de prueba y no cobran. Las suscripciones de prueba se renuevan
cada pocos minutos.

### 4. Cuando todas las versiones de la app manden la cuenta

`worker/wrangler.toml` → `REQUIRE_ACCOUNT = "1"`: el servidor dejará de dar explicaciones a versiones antiguas de la
app sin cupo (hoy las deja pasar para no romperlas).

## Valoraciones (27 nov)

`valorar()`: la ventanita de valoración de Google Play (In-App Review API, `com.google.android.play:review:2.0.2`).
La app la pide solo al cerrar la enhorabuena de subir de nivel, con las reglas de `godot/core/review_ask.gd` (días de
uso, problemas resueltos, como mucho 3 veces, 90 días entre una y otra). Nunca desde un botón ni con preguntas antes:
lo prohíben las normas de Google. Google decide si la enseña y no devuelve nada. Solo funciona con la app instalada
desde Play (en un APK suelto no sale nada).
