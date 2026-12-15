# Arranque y gama baja

Motivo: reseña de 1 estrella (14/12/2026, Vivo 1904, Android 11, 0.1.487): «el inicio fue muy, muy
lento; esperé un minuto». Todo el arranque ocurría antes del primer fotograma y la pantalla de
arranque de Godot no llevaba imagen.

## Qué cambia para todos

- Imagen de marca en el boot splash (`iconos_app/arranque_432.png`).
- El tablero 3D se construye tras los dos primeros fotogramas (inicio/sello ya visibles), o al
  instante si el jugador entra antes en un problema o partida (`Board3D.ensure_built`).
- Tiempos de arranque por fase en `user://arranque.log` (una línea JSON por arranque, con el perfil
  del dispositivo), para medir en móvil real en vez de adivinar.

## Detección de gama baja (`godot/core/device_profile.gd`)

Solo Android; PC y web se asumen gama alta. Puntos, gama baja desde 2: RAM ≤ 3,5 GB suma 2,
≤ 4,5 GB suma 1; ≤ 4 núcleos suma 1; GPU débil conocida suma 2 (PowerVR GE8xxx, Mali-T,
Adreno 5xx/610/612, Mali-G52/G57). Límites: Godot no expone el SoC ni la frecuencia y el nombre de
GPU puede venir vacío; ningún dato de 1 punto clasifica solo.

## En gama baja (salvo que el jugador fuerce el 3D)

- Tablero simple siempre, aunque el ajuste guardado pida figuras o un mundo Kids.
- Sin vídeo de intro (solo el sello de OsoStudio): Theora se decodifica por software.
- Animaciones mínimas si el jugador no eligió otras; sin sombras direccionales; MSAA apagado y
  render 3D al 75 % de los píxeles reales, para que la partida también vaya fluida.
- Si el jugador elige piezas con volumen en Opciones, se le avisa de que puede ir lento y se le
  deja elegir; su elección se guarda (`graficos/3d_en_gama_baja`) y no se vuelve a avisar.

## Pendiente de verificar en dispositivo

- Que el Vivo (o un gama baja parecido) clasifique como gama baja y el arranque se note.
- Tiempos reales por fase en `arranque.log` y fluidez de partida en gama baja.
- En el Xiaomi 14T Pro: que nada cambie salvo el arranque diferido.
