package com.pabloprieto.espera;

import android.app.Activity;
import android.content.Context;
import android.content.Intent;
import android.net.Uri;
import android.os.Bundle;

/**
 * Vuelta OAuth de Lichess por el esquema propio de la app
 * (com.achessway://lichess-callback?code=…&state=…).
 *
 * El retorno a http://localhost falló en un móvil real: el navegador no alcanzó el servidor
 * dentro de la app en segundo plano y el código quedó invisible en la dirección. Con el
 * esquema propio, Android reabre A Chess Way directamente; esta actividad guarda la URI
 * entera en preferencias privadas y la app la consume una sola vez (EsperaOnline.lichessCallback).
 * El código no se registra en ningún log.
 */
public final class LichessCallback extends Activity {
    static final String PREFS = "lichess_oauth";
    static final String KEY_URI = "callback_uri";

    @Override
    public void onCreate(Bundle savedInstanceState) {
        super.onCreate(savedInstanceState);
        Uri data = getIntent() == null ? null : getIntent().getData();
        // Esquema actual com.achessway:// (dominio invertido; Lichess rotula la
        // autorización con el origen de la vuelta: «Allow com.achessway://», y
        // rechaza achessway:// a secas por exótico). Los antiguos se aceptan por
        // compatibilidad.
        if (data != null && ("com.achessway".equals(data.getScheme())
                || "achessway".equals(data.getScheme())
                || "com.pabloprieto.chessome".equals(data.getScheme()))
                && "lichess-callback".equals(data.getHost())) {
            getSharedPreferences(PREFS, Context.MODE_PRIVATE)
                    .edit().putString(KEY_URI, data.toString()).apply();
        }
        Intent launch = getPackageManager().getLaunchIntentForPackage(getPackageName());
        if (launch != null) {
            startActivity(launch.addFlags(Intent.FLAG_ACTIVITY_NEW_TASK
                    | Intent.FLAG_ACTIVITY_REORDER_TO_FRONT
                    | Intent.FLAG_ACTIVITY_SINGLE_TOP));
        }
        finish();
    }

    /** URI de vuelta pendiente, consumida una sola vez ("" si no hay). */
    static String consume(Context context) {
        android.content.SharedPreferences prefs =
                context.getSharedPreferences(PREFS, Context.MODE_PRIVATE);
        String uri = prefs.getString(KEY_URI, "");
        if (uri != null && !uri.isEmpty()) {
            prefs.edit().remove(KEY_URI).apply();
            return uri;
        }
        return "";
    }

    static void clear(Context context) {
        context.getSharedPreferences(PREFS, Context.MODE_PRIVATE)
                .edit().remove(KEY_URI).apply();
    }
}
