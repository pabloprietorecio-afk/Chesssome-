# Chat: moderación sin IA

- Opt-in de ambos jugadores por partida; los gestos rápidos son independientes.
- Reglas de conducta visibles al activar: sin insultos, acoso ni contactos personales.
- Texto: filtro limitado ES/EN en el cliente y Firebase, sin llamadas a IA. No detecta todos los insultos ni contexto; la voz no se analiza.
- Cada mensaje del rival se puede denunciar; se guarda una copia verificable únicamente del mensaje elegido. La denuncia es privada, no permite editar evidencia, y no provoca castigos automáticos. Silenciar revoca el consentimiento. Bloquear impide volver a emparejarse.
- En Firebase, `chatExpiry` registra el inicio de la partida. El Worker elimina `chatPartidas/<id>` y su índice en una actualización atómica al cumplirse 24 horas desde el inicio (cron cada 5 minutos). Si el sistema deja de confirmar su ejecución durante 15 minutos, Firebase rechaza nuevos mensajes. No depende de que alguien tenga abierta la app.
- `chatReports` conserva la evidencia seleccionada 30 días desde la denuncia, después se elimina por el mismo cron. Solo administradores autorizados de Firebase tienen acceso. Las denuncias generales siguen su política previa.
- Para revisar solo casos denunciados: Firebase Console → Realtime Database → chatReports. Si corresponde, añadir un nodo con el UID del infractor bajo chatSuspended (valor true); eliminarlo al levantar la suspensión. La sanción afecta al chat, no al Elo ni al juego. No imponer sanciones por número de denuncias sin examinar evidencia.
- Worker: la cuenta de servicio debe tener permiso de lectura/escritura RTDB, usando CHAT_FIREBASE_SA si existe o, en su defecto, GOOGLE_PLAY_SA. El flujo de despliegue verifica un latido nuevo del cron y la eliminación real de registros sintéticos caducados (sala, índice y denuncia), conserva los vigentes y retira después los registros de prueba. No publicar el chat si falta esta verificación o las reglas definitivas.
- El cron normalmente elimina en la siguiente ejecución (hasta cinco minutos después de las 24h). Nunca se promete borrado instantáneo frente a caídas del servidor; monitorizar fallos del cron. No registra contenido.
