@tool
extends EditorPlugin
## Complemento de Android «EsperaOnline» (android_espera/*.java): al exportar con Gradle, añade al manifiesto los
## permisos, el servicio en primer plano y el registro del complemento. El código Java lo copia el CI dentro de la
## plantilla de Gradle (ver android_espera/LEEME.md). Solo se activa en el APK con avisos.

var _export: EditorExportPlugin


func _enter_tree() -> void:
	_export = AndroidExport.new()
	add_export_plugin(_export)


func _exit_tree() -> void:
	remove_export_plugin(_export)
	_export = null


class AndroidExport extends EditorExportPlugin:
	func _get_name() -> String:
		return "EsperaOnline"

	func _supports_platform(platform: EditorExportPlatform) -> bool:
		return platform is EditorExportPlatformAndroid

	func _get_android_dependencies(_platform: EditorExportPlatform, _debug: bool) -> PackedStringArray:
		return PackedStringArray(["com.google.firebase:firebase-messaging:24.1.2", "com.google.firebase:firebase-analytics:24.0.0"])

	# El permiso de avisos (POST_NOTIFICATIONS) ya lo declara el complemento de notificaciones del mismo APK.
	func _get_android_manifest_element_contents(_platform: EditorExportPlatform, _debug: bool) -> String:
		return "\n".join([
			'<uses-permission android:name="android.permission.FOREGROUND_SERVICE" />',
			'<uses-permission android:name="android.permission.FOREGROUND_SERVICE_DATA_SYNC" />',
			# La app va en vertical (screenOrientation="portrait"); eso hace que Android y Play den por obligatoria la
			# función android.hardware.screen.portrait y Play bloqueaba la versión 247 por restringir dispositivos
			# (20 nov). Se declara opcional: la app sigue en vertical en todos los móviles.
			'<uses-feature android:name="android.hardware.screen.portrait" android:required="false" />',
		])

	func _get_android_manifest_application_element_contents(_platform: EditorExportPlatform, _debug: bool) -> String:
		return "\n".join([
			'<meta-data android:name="firebase_messaging_auto_init_enabled" android:value="false" />',
			'<meta-data android:name="firebase_analytics_collection_enabled" android:value="false" />',
			'<meta-data android:name="google_analytics_adid_collection_enabled" android:value="false" />',
			'<service android:name="com.pabloprieto.espera.RivalService" android:exported="false"><intent-filter><action android:name="com.google.firebase.MESSAGING_EVENT" /></intent-filter></service>',
			'<activity android:name="com.pabloprieto.espera.RivalService$Open" android:exported="false" android:theme="@android:style/Theme.NoDisplay" />',
			# Vuelta OAuth de Lichess por el esquema propio de la app (android_espera/LichessCallback.java):
			# tras autorizar en el navegador, Android reabre A Chess Way con el código. El retorno a
			# http://localhost no completaba en un móvil real (21/12/2026).
			'<activity android:name="com.pabloprieto.espera.LichessCallback" android:exported="true" android:theme="@android:style/Theme.NoDisplay"><intent-filter><action android:name="android.intent.action.VIEW" /><category android:name="android.intent.category.DEFAULT" /><category android:name="android.intent.category.BROWSABLE" /><data android:scheme="com.achessway" android:host="lichess-callback" /></intent-filter><intent-filter><action android:name="android.intent.action.VIEW" /><category android:name="android.intent.category.DEFAULT" /><category android:name="android.intent.category.BROWSABLE" /><data android:scheme="achessway" android:host="lichess-callback" /></intent-filter><intent-filter><action android:name="android.intent.action.VIEW" /><category android:name="android.intent.category.DEFAULT" /><category android:name="android.intent.category.BROWSABLE" /><data android:scheme="com.pabloprieto.chessome" android:host="lichess-callback" /></intent-filter></activity>',
			'<meta-data android:name="org.godotengine.plugin.v2.EsperaOnline" android:value="com.pabloprieto.espera.EsperaOnline" />',
			'<service android:name="com.pabloprieto.espera.EsperaService" android:exported="false" android:foregroundServiceType="dataSync" />',
			# Copia de seguridad: entrega el archivo a la app que se elige en el menú de compartir (BackupProvider.java).
			'<provider android:name="com.pabloprieto.espera.BackupProvider" android:authorities="com.pabloprieto.chessome.respaldo" android:exported="false" android:grantUriPermissions="true" />',
			# Aviso diario con el diseño propio: la alarma y el reinicio del móvil (android_espera/AvisoReceiver.java). El
			# permiso RECEIVE_BOOT_COMPLETED no se declara aquí (si lo declara también otro complemento, el manifiesto
			# saldría con el elemento repetido): sin él, tras reiniciar se vuelve a armar al abrir la app.
			'<receiver android:name="com.pabloprieto.espera.AvisoReceiver" android:exported="false">',
			'<intent-filter><action android:name="android.intent.action.BOOT_COMPLETED" /><action android:name="android.intent.action.MY_PACKAGE_REPLACED" /></intent-filter>',
			'</receiver>',
		])
