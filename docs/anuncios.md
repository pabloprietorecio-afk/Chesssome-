# Anuncios y paquete para Play (AAB)

## Reglas de producto (Pablo, 16 nov)
- **Nunca en Kids**, ni en el cine (YouTube), ni en el reloj, ni en mitad de una partida, problema o lección.
- Solo **entre actividades**: se intenta al abrir el inicio. El primero tras 10 min de uso real; luego uno cada 8 min como mínimo; 6 por sesión como máximo (`godot/data/ads.json`).
- Intersticial entre actividades y dos bloques bonificados opcionales para retos y tutor. La precarga del intersticial empieza un minuto antes de que pueda mostrarse.
- **Sin marca infantil** (Pablo, 28 nov; `core/ads_admob.gdtxt`): Kids está oculto y en Play la edad objetivo es 13-15, 16-17 y 18+. Antes todo el tráfico iba como «dirigido a niños» y contenido G (de cuando la app era de público mixto con Kids), lo que recortaba mucho los anuncios. Ahora: `tag_for_child_directed_treatment = FALSE` y contenido máximo **T** (adolescentes), por los jugadores de 13 a 15. Los anuncios personalizados en la UE dependen del consentimiento (UMP). **Si la app vuelve a dirigirse a menores de 13 (Kids visible en Play), hay que volver a marcarla.**

## Cómo está montado
- `core/ads.gd`: reglas (cuándo toca) y arranque. Sin plugin no hace nada (tests, escritorio, web).
- `core/ads_admob.gdtxt`: puente con el plugin. **Se llama `.gdtxt` a propósito**: usa las clases del plugin y no compilaría sin él. La CI lo copia a `core/ads_admob.gd` tras instalar el plugin.
- Plugin: [poingstudios/godot-admob-plugin](https://github.com/poingstudios/godot-admob-plugin) v5.1.0 (MIT), fijado por commit; las librerías de Android (`android-template-v4.7.2.zip`), por suma SHA-256. Usa el SDK «Next-Gen» de Google Mobile Ads 1.4.0.
- Consentimiento (UMP): se pide el formulario solo si Google lo marca como necesario (UE/Reino Unido). Sin consentimiento resuelto, no se piden anuncios.

## Para publicar
1. Los tres bloques de producción están en `godot/data/ads.json`. En depuración se usan los bloques de prueba de Google.
2. Secretos del repositorio (Settings → Secrets and variables → Actions): `UPLOAD_KEYSTORE_B64`, `UPLOAD_KEYSTORE_PASSWORD`, `UPLOAD_KEY_ALIAS` (clave de subida; **nunca** en el repositorio).
3. La CI deja el AAB en el artefacto `AChessWay-play-aab` de la ejecución (30 días, hace falta iniciar sesión en GitHub).
4. En Play Console: Play App Signing (la clave de subida se puede restablecer si se pierde), público objetivo, declaración de anuncios, **ID de publicidad** (el plugin añade el permiso `AD_ID`; con tráfico siempre infantil el SDK no lo usa — decidir la declaración con la política vigente), seguridad de los datos, política de privacidad.

## Validación de mediación

El exportador de Poing activa Liftoff Monetize (Vungle), Pangle, Mintegral, AppLovin, Unity Ads y Meta Audience Network. La CI verifica los adaptadores en ambos paquetes con `tools/check_mediation.py`. En AdMob hay que vincular cada bloque con sus ubicaciones de puja y revisar los proveedores del consentimiento. En un dispositivo de prueba registrado, verificar cada red con el inspector de anuncios y comprobar que el tutor solo obtiene crédito con la respuesta firmada. Los bloques de demostración del APK de depuración no ejercitan las pujas de producción.

## Liftoff y Pangle en Android

Los ajustes de exportación son `mediation/vungle` y `mediation/pangle`. Antes de inicializar AdMob, el puente Android aplica las restricciones de privacidad de las dos redes. Se conserva el flujo UMP. Kids permanece sin anuncios.

Para cada red, usar ubicaciones independientes para `intersticial_actividades` (intersticial), `campeonato_y_retos` y `tutor_pregunta_extra` (bonificados). Verificar los vendedores de app-ads.txt, los territorios admitidos por cada cuenta y las declaraciones de datos antes del despliegue. Comprobar con el inspector de anuncios en un dispositivo de prueba que cada adaptador se inicializa y que se concede una única recompensa por vídeo completado.
