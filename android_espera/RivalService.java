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
    static volatile boolean playing, foreground;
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
            p.edit().remove("config").remove("tap").remove("status").remove("history").remove("sent").remove("quiet").remove("last")
                .remove("background").remove("source").remove("posted").apply();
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
    static String diagnostics(Context c) {
        SharedPreferences p = prefs(c);
        return p.getString("source","")+"|"+p.getLong("posted",0)+"|"+p.getLong("background",0);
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
            // Only record timestamps, never the message or the sender's identity.
            SharedPreferences p = prefs(this);
            if (!foreground && p.contains("config"))
                p.edit().putLong("background", System.currentTimeMillis()/1000).apply();
            try { show(this,message.getData()); } catch (Exception ignored) { /* mensaje caducado o incompleto */ }
        }
    }
    static synchronized boolean here(Context c,String id,String rhythm,String player) {
        Map<String,String> d = new HashMap<>();
        d.put("id",id);
        d.put("player",player);
        d.put("rhythm",rhythm);
        d.put("at",Long.toString(System.currentTimeMillis()));
        d.put("owner","");
        d.put("excluded","");
        try {
            return show(c,d);
        } catch (Exception ignored) { return false; }
    }
    private static boolean show(Context c, Map<String,String> d) throws Exception {
        SharedPreferences p = prefs(c);
        if (playing || !p.contains("config") || !permitted(c) || "waiting".equals(EsperaService.state)) return false;
        JSONObject cfg = new JSONObject(p.getString("config",""));
        long now = System.currentTimeMillis(), age = now-Long.parseLong(d.get("at"));
        String id = d.get("id"), r = d.get("rhythm"), owner = d.get("owner");
        if (age < -30000 || age >= 30000 || id.equals(p.getString("last",""))) return false;
        long until = cfg.getLong("until");
        if (until>0 && now/1000>=until) { configure(c,""); return false; }
        int hour = Calendar.getInstance().get(Calendar.HOUR_OF_DAY);
        int start = cfg.getInt("start"), end = cfg.getInt("end");
        if (start!=end && (start<end ? hour<start || hour>=end : hour<start && hour>=end)) return false;
        boolean war = r.startsWith("w");
        int mode = cfg.getInt("mode");
        if (mode!=0 && mode!=(war ? 2 : 1)) return false;
        String rhythm = war ? r.substring(1) : r;
        if (!cfg.getString("rhythm").isEmpty() && !rhythm.equals(cfg.getString("rhythm"))) return false;
        String mine = hash(id,cfg.getString("uid"));
        if (!owner.isEmpty() && (owner.equals(mine) || Arrays.asList(d.get("excluded").split(",")).contains(mine))) return false;
        if (!owner.isEmpty()) for (String uid : cfg.getString("blocked").split(",")) if (owner.equals(hash(id,uid))) return false;
        String player = d.get("player");
        if (player == null || !player.matches("[a-f0-9]{24}")) player = "";
        if (!id.matches("[a-zA-Z0-9_-]+")) return false;
        RivalPolicy policy = new RivalPolicy(p.getStringSet("history",Collections.emptySet()),
            p.getLong("sent",0),p.getLong("quiet",0));
        int gap = cfg.getInt("gap");
        int decision = policy.accept(now,id,player,gap);
        if (decision == RivalPolicy.SKIP) {
            if (!policy.history.equals(p.getStringSet("history",Collections.emptySet())))
                p.edit().putStringSet("history",policy.history).apply();
            return false;
        }
        boolean grouped = gap == RivalPolicy.SMART && policy.count > 1;
        String title = cfg.getString("title");
        if (Build.VERSION.SDK_INT>=26) manager(c).createNotificationChannel(new NotificationChannel(TOPIC,title,NotificationManager.IMPORTANCE_HIGH));
        Notification.Builder n = Build.VERSION.SDK_INT>=26 ? new Notification.Builder(c,TOPIC).setTimeoutAfter(30000-Math.max(0,age)) : new Notification.Builder(c);
        Intent open = new Intent(c,Open.class).putExtra("space",grouped ? "lobby|"+r : r+"|"+id);
        PendingIntent tap = PendingIntent.getActivity(c,NOTICE,open,PendingIntent.FLAG_IMMUTABLE|PendingIntent.FLAG_UPDATE_CURRENT);
        int icon = c.getResources().getIdentifier("ic_stat_achessway","drawable",c.getPackageName());
        String label = (war ? "War Chess" : cfg.getString("classic"))+" · "+("0+0".equals(rhythm) ? cfg.getString("untimed") : rhythm);
        if (grouped) {
            title = cfg.getString("summary").replace("%d",Integer.toString(policy.count));
            label = cfg.getString("latest") + " " + label;
        }
        if (decision == RivalPolicy.UPDATE) {
            n.setOnlyAlertOnce(true);
            // Also silence a new notification if the previous one timed out.
            if (Build.VERSION.SDK_INT >= 26)
                n.setGroup(TOPIC).setGroupAlertBehavior(Notification.GROUP_ALERT_SUMMARY);
        }
        n.setContentTitle(title).setContentText(label).setSmallIcon(icon!=0 ? icon : c.getApplicationInfo().icon)
            .setColor(0xff087954).setAutoCancel(true).setContentIntent(tap)
            .addAction(new Notification.Action.Builder(null,cfg.getString(grouped ? "view" : "play"),tap).build());
        manager(c).notify(NOTICE,n.build());
        p.edit().putString("source",owner.isEmpty() ? "lobby" : "FCM").putLong("posted",now/1000)
            .putString("last",id).putLong("sent",policy.sent)
            .putLong("quiet",policy.quietUntil).putStringSet("history",policy.history).apply();
        return true;
    }
}
