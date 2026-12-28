# ELO online de A Chess Way

- Tres bolsas independientes: Bala cuando minutos × 60 + incremento × 40 < 180
  segundos; Blitz de 180 a 479; General a partir de 480 y sin reloj.
- Glicko-2, ELO inicial según la experiencia elegida en la bienvenida: 400 (nuevo),
  800 (principiante y valor por defecto), 1200 (intermedio), 1600 (avanzado).
  RD 350 y volatilidad 0,06. Para nuevas cuentas, provisional hasta 15 partidas
  por bolsa y suelo de RD 150 antes de cada una de esas partidas para acelerar la calibración.
  Un UID con cualquier fila previa conserva sus puntuaciones, partidas, historial,
  el umbral anterior de 10 y el punto de partida de 1500 para bolsas no iniciadas
  (sin migración destructiva). Los perfiles sin filas previas aún no tenían ELO guardado.
  El nivel declarado queda fijado una vez por UID al consultar el perfil o jugar, y no
  permite reiniciar los ratings. Las puntuaciones oficiales importadas siguen prevaleciendo.
  Con la cuenta vinculada, la bolsa Bala toma Bala, Blitz toma Blitz y General toma Rápidas de Lichess.
  Se importa solo el rating inicial (RD 350, volatilidad 0,06, cero partidas propias), no su histórico ni su clasificación.
  Se calcula en el Worker, tomando los dos ratings previos en una única transacción
  SQLite del Durable Object OnlineRatings. Una partida ID tiene un solo recibo y
  modifica los dos jugadores; volver a consultar el recibo no cambia ningún punto.
- Solo ajedrez clásico entre dos clientes compatibles del online propio. War Chess,
  bots, problemas, partidas sin jugadas y Lichess no se puntúan aquí. Lichess
  informa los ratings previos de ambos jugadores en gameFull. Al finalizar, se
  consulta el export JSON de esa partida (/game/export/{id}) para mostrar rating
  anterior, nuevo (rating + ratingDiff) y variación de cada jugador. Si faltan
  datos, se señala que están pendientes o no disponibles sin calcular puntos
  ficticios. El ELO propio no se modifica.
- Las jugadas se obtienen directamente de Firebase, no de la petición de la app;
  las nuevas reglas restringen autor y color, evitan borrar evidencia y obligan
  a que las dos apps sean compatibles al inicio. Una vez iniciada la partida
  clasificada, solo sus dos participantes pueden leer su documento. El Worker reconstruye el tablero
  con chess.js. Rendirse solo puede hacerlo el jugador que pierde. Las reclamaciones
  por tiempo o ausencia no cierran por sí solas la partida: el servidor verifica
  el reloj y la actividad y emite el recibo. Una reclamación prematura no suma puntos.
- La app conserva los IDs pendientes para reintentar tras una desconexión. La
  clasificación mundial publica solo el nombre de juego y el rating confirmado,
  nunca UID, token, fotos ni movimientos. El histórico personal muestra las
  últimas 50 partidas por bolsa. La app muestra ELO propio, rival, variación,
  puesto, gráfico y clasificación en «Jugar online».
- La importación se solicita al abrir el perfil, la sala o la búsqueda. El Worker
  autentica Firebase y verifica la cuenta externa mediante HTTPS a `/api/account`
  con el bearer OAuth de la cuenta vinculada, solamente en esa consulta. Nunca
  acepta un rating o nombre externo declarado por el cliente, ni guarda el bearer,
  ni lo envía al Durable Object. Una identidad Lichess solo puede inicializar un UID
  de A Chess Way; la vinculación utilizada no se puede cambiar para reiniciar ELO.
  Las bolsas sin rating válido conservan su valor inicial y pueden importarse más adelante
  si todavía no han empezado una partida propia. Una caída de Lichess conserva
  el valor y permite reintentar; si se empieza una partida clasificada antes del
  reintento, se fija el valor disponible. Cada bolsa queda fijada al importarse o al
  comenzar una partida clasificada, incluso con cero partidas liquidadas.
- El identificador actual es Firebase anónimo (persistente mientras se conserve
  la sesión). No se pueden recuperar ratings de otra instalación sin un futuro
  mecanismo de vinculación de cuenta. No se importan resultados históricos
  locales sin evidencia verificable. No se presenta esto como un sistema de
  detección automática de ayudas externas.
- Los registros de partida clasificada se mantienen en Firebase como evidencia
  hasta disponer de una limpieza administrativa posterior a la liquidación.
  No borrar pruebas manualmente antes de verificar el recibo. La tabla de
  resultados y ranking no depende del historial local de 300 partidas.

## Despliegue seguro

1. Ejecutar `cd worker && npm test`, los tests de Firebase contra el emulador
   y las pruebas Godot `test_online`, `test_online_ui`, `test_lichess` y `test_game_log`.
2. Validar CI de la rama. El Worker y la nueva clase SQLite se despliegan
   mediante el workflow del servidor después de integrar en main.
3. Publicar exactamente las reglas revisadas de `firebase/database.rules.json`
   en Firebase Realtime Database (la publicación de la app por sí sola no
   publica las reglas). Sin estas reglas y el Worker nuevo, el cliente conserva
   el juego online compatible pero **no** puede activar partidas clasificadas.
4. En dos instalaciones de prueba interna, probar una partida en cada bolsa,
   rendición, mate, tablas, tiempo y abandono. Reabrir la app y verificar
   que se ve el mismo recibo sin sumar dos veces. Probar también un rival
   antiguo y Lichess.
5. No promocionar a producción hasta terminar esas pruebas y confirmar
   disponibilidad del Worker y las reglas publicadas.
