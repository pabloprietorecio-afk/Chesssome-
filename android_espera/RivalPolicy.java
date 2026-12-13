package com.pabloprieto.espera;

import java.util.HashSet;
import java.util.Set;

/** State shared by FCM and lobby polling. Caller serializes access and persists the result. */
final class RivalPolicy {
    static final int SMART = -1;
    static final long MINUTE = 60000L;
    static final long WINDOW = 5 * MINUTE;
    static final long QUIET = 15 * MINUTE;
    static final int BUSY = 5;
    static final int SKIP = 0, ALERT = 1, UPDATE = 2;

    final Set<String> history;
    long sent, quietUntil;
    int count;

    RivalPolicy(Set<String> saved, long sent, long quietUntil) {
        this.history = new HashSet<>(saved);
        this.sent = sent;
        this.quietUntil = quietUntil;
    }

    int accept(long now, String id, String player, int gap) {
        count = 0;
        boolean duplicate = false, repeat = false;
        String oldest = null;
        long first = Long.MAX_VALUE;
        for (java.util.Iterator<String> it = history.iterator(); it.hasNext();) {
            String entry = it.next();
            String[] fields = entry.split(":", 4);
            long time = Long.parseLong(fields[0]);
            if (time > now || now - time >= 60 * MINUTE) {
                it.remove();
                continue;
            }
            if (time < first) { first = time; oldest = entry; }
            if (fields[1].equals(id)) duplicate = true;
            if (now - time < WINDOW && fields[3].equals("1")) {
                count++;
                if (!player.isEmpty() && player.equals(fields[2])) repeat = true;
            }
        }
        if (duplicate) return SKIP;
        if (history.size() >= 512) history.remove(oldest);
        boolean smart = gap == SMART;
        boolean include = !smart || !repeat;
        history.add(now + ":" + id + ":" + player + ":" + (include ? "1" : "0"));
        if (!include) return SKIP;
        count++;
        if (sent > now) { sent = 0; quietUntil = 0; }
        if (smart) {
            if (now < quietUntil) return SKIP;
            if (count >= BUSY) quietUntil = now + QUIET;
            if (sent > 0 && now - sent < WINDOW) return UPDATE;
        } else if (sent > 0 && now - sent < gap * MINUTE) {
            return SKIP;
        }
        sent = now;
        return ALERT;
    }
}
