# ELO online de A Chess Way

- Tres bolsas independientes: Bala cuando minutos × 60 + incremento × 40 < 180
  segundos; Blitz de 180 a 479; General a partir de 480 y sin reloj.
- Glicko-2, 1500/350/0,06 al empezar; provisional hasta 10 partidas en cada bolsa.
  Se calcula en el Worker, tomando los dos ratings previos en una única transacción
  SQLite del Durable Object OnlineRatings. Una partida ID tiene un solo recibo y
  modifica los dos jugadores; volver a consultar el recibo no cambia ningún punto.
- Solo ajedrez clásico entre dos clientes compatibles del online propio. War Chess,
  bots, problemas, partidas sin jugadas y Lichess no se puntúan aquí. Lichess
  informa los ratings reales de ambos jugadores en gameFull, que se muestran aparte.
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
