package com.pabloprieto.espera;

import android.app.*;
import android.content.*;
import android.os.Build;
import android.os.Bundle;
import com.google.firebase.messaging.FirebaseMessaging;
import com.google.firebase.messaging.FirebaseMessagingService;
import com.google.firebase.messaging.RemoteMessage;
import org.json.JSONObject;
import java.nio.charset.StandardCharsets;
import java.security.MessageDigest;
import java.util.*;

public final class RivalService extends FirebaseMessagingService {
    private static final String TOPIC = "rivales_v1";
    private static final int NOTICE = 7303;
    private static SharedPreferences prefs(Context c) {
        return c.getSharedPreferences(TOPIC, MODE_PRIVATE);
    }
    private static NotificationManager manager(Context c) {
        return (NotificationManager)c.getSystemService(NOTIFICATION_SERVICE);
    }
    static boolean permitted(Context c) {
        if (Build.VERSION.SDK_INT >= 24 && !manager(c).areNotificationsEnabled()) return false;
        if (Build.VERSION.SDK_INT < 26) return true;
        NotificationChannel ch = manager(c).getNotificationChannel(TOPIC);
        return ch == null || ch.getImportance() != NotificationManager.IMPORTANCE_NONE;
    }
    static synchronized void configure(Context c, String config) {
        SharedPreferences p = prefs(c);
        boolean enabled = !config.isEmpty();
        if (!enabled) {
            manager(c).cancel(NOTICE);
            if (!p.contains("config")) return;
            p.edit().remove("config").remove("tap").remove("status").apply();
        } else {
            p.edit().putString("config",config).putString("status","pending").apply();
        }
        try {
            FirebaseMessaging f = FirebaseMessaging.getInstance();
            f.setAutoInitEnabled(enabled);
            if (enabled) f.subscribeToTopic(TOPIC).addOnCompleteListener(t -> {
                if (config.equals(p.getString("config","")))
                    p.edit().putString("status",t.isSuccessful() ? "ok" : "error").apply();
            });
            else f.unsubscribeFromTopic(TOPIC);
        } catch (RuntimeException e) {
            p.edit().putString("status","error").apply();
        }
    }
    static String status(Context c) {
        return permitted(c) ? prefs(c).getString("status","") : "denied";
    }
    static String consume(Context c) {
        SharedPreferences p = prefs(c);
        String tap = p.getString("tap","");
        if (!tap.isEmpty()) p.edit().remove("tap").apply();
        return tap;
    }
    public static final class Open extends Activity {
        @Override public void onCreate(Bundle b) {
            super.onCreate(b);
            String tap = getIntent().getStringExtra("space");
            if (tap != null && prefs(this).contains("config")) prefs(this).edit().putString("tap",tap).apply();
            Intent launch = getPackageManager().getLaunchIntentForPackage(getPackageName());
            if (launch != null) startActivity(launch.addFlags(Intent.FLAG_ACTIVITY_NEW_TASK | Intent.FLAG_ACTIVITY_REORDER_TO_FRONT | Intent.FLAG_ACTIVITY_SINGLE_TOP));
            finish();
        }
    }
    private static String hash(String id,String uid) throws Exception {
        byte[] digest = MessageDigest.getInstance("SHA-256").digest((id+":"+uid).getBytes(StandardCharsets.UTF_8));
        StringBuilder out = new StringBuilder();
        for (int i=0;i<12;i++) out.append(String.format(Locale.ROOT,"%02x",digest[i]));
        return out.toString();
    }
    @Override public void onMessageReceived(RemoteMessage message) {
        synchronized (RivalService.class) {
            try { show(this,message.getData()); } catch (Exception ignored) { /* mensaje caducado o incompleto */ }
        }
    }
    static synchronized boolean here(Context c,String id,String rhythm) {
        Map<String,String> d = new HashMap<>();
        d.put("id",id);
        d.put("rhythm",rhythm);
        d.put("at",Long.toString(System.currentTimeMillis()));
        d.put("owner","");
        d.put("excluded","");
        try {
            show(c,d);
            return id.equals(prefs(c).getString("last",""));
        } catch (Exception ignored) { return false; }
    }
    private static void show(Context c, Map<String,String> d) throws Exception {
        SharedPreferences p = prefs(c);
        if (!p.contains("config") || !permitted(c) || "waiting".equals(EsperaService.state)) return;
        JSONObject cfg = new JSONObject(p.getString("config",""));
        long now = System.currentTimeMillis(), age = now-Long.parseLong(d.get("at"));
        String id = d.get("id"), r = d.get("rhythm"), owner = d.get("owner");
        if (age < -30000 || age >= 30000 || id.equals(p.getString("last",""))) return;
        long until = cfg.getLong("until");
        if (until>0 && now/1000>=until) { configure(c,""); return; }
        if (now-p.getLong("sent",0)<cfg.getLong("gap")*60000L) return;
        int hour = Calendar.getInstance().get(Calendar.HOUR_OF_DAY);
        int start = cfg.getInt("start"), end = cfg.getInt("end");
        if (start!=end && (start<end ? hour<start || hour>=end : hour<start && hour>=end)) return;
        boolean war = r.startsWith("w");
        int mode = cfg.getInt("mode");
        if (mode!=0 && mode!=(war ? 2 : 1)) return;
        String rhythm = war ? r.substring(1) : r;
        if (!cfg.getString("rhythm").isEmpty() && !rhythm.equals(cfg.getString("rhythm"))) return;
        String mine = hash(id,cfg.getString("uid"));
        if (!owner.isEmpty() && (owner.equals(mine) || Arrays.asList(d.get("excluded").split(",")).contains(mine))) return;
        if (!owner.isEmpty()) for (String uid : cfg.getString("blocked").split(",")) if (owner.equals(hash(id,uid))) return;
        String title = cfg.getString("title");
        if (Build.VERSION.SDK_INT>=26) manager(c).createNotificationChannel(new NotificationChannel(TOPIC,title,NotificationManager.IMPORTANCE_HIGH));
        Notification.Builder n = Build.VERSION.SDK_INT>=26 ? new Notification.Builder(c,TOPIC).setTimeoutAfter(30000-Math.max(0,age)) : new Notification.Builder(c);
        Intent open = new Intent(c,Open.class).putExtra("space",r+"|"+id);
        PendingIntent tap = PendingIntent.getActivity(c,NOTICE,open,PendingIntent.FLAG_IMMUTABLE|PendingIntent.FLAG_UPDATE_CURRENT);
        int icon = c.getResources().getIdentifier("ic_stat_achessway","drawable",c.getPackageName());
        String label = (war ? "War Chess" : cfg.getString("classic"))+" · "+("0+0".equals(rhythm) ? cfg.getString("untimed") : rhythm);
        n.setContentTitle(title).setContentText(label).setSmallIcon(icon!=0 ? icon : c.getApplicationInfo().icon)
            .setColor(0xff087954).setAutoCancel(true).setContentIntent(tap)
            .addAction(new Notification.Action.Builder(null,cfg.getString("play"),tap).build());
        manager(c).notify(NOTICE,n.build());
        p.edit().putString("last",id).putLong("sent",now).apply();
    }
}
