package com.pabloprieto.espera;

import java.util.Collections;
import static com.pabloprieto.espera.RivalPolicy.*;

public final class RivalPolicyTest {
    private static void expect(int actual, int expected) {
        if (actual != expected) throw new AssertionError(actual + " != " + expected);
    }
    public static void main(String[] args) {
        long t = 100 * MINUTE;
        RivalPolicy p = new RivalPolicy(Collections.emptySet(), 0, 0);
        expect(p.accept(t, "a", "alice", SMART), ALERT);
        expect(p.accept(t+1, "a", "alice", SMART), SKIP);
        expect(p.accept(t+2, "b", "alice", SMART), SKIP);
        expect(p.accept(t+3, "c", "bob", SMART), UPDATE);
        expect(p.count, 2);
        expect(p.accept(t+4, "d", "carol", SMART), UPDATE);
        expect(p.accept(t+5, "e", "dan", SMART), UPDATE);
        expect(p.accept(t+6, "f", "eva", SMART), UPDATE);
        expect(p.count, 5);
        // Restart the app before the next FCM message.
        p = new RivalPolicy(p.history, p.sent, p.quietUntil);
        expect(p.accept(t+WINDOW, "g", "frank", SMART), SKIP);
        expect(p.accept(t+QUIET+5, "h", "grace", SMART), SKIP);
        expect(p.accept(t+QUIET+6, "i", "helen", SMART), ALERT);
        expect(p.accept(t+QUIET+7, "a", "alice", SMART), SKIP);
        p = new RivalPolicy(Collections.emptySet(), 0, 0);
        expect(p.accept(t, "a", "", SMART), ALERT);
        expect(p.accept(t+WINDOW, "b", "", SMART), ALERT);
        expect(p.count, 1);
        for (int gap : new int[]{5,15,60}) {
            p = new RivalPolicy(Collections.emptySet(), 0, 0);
            expect(p.accept(t, "a", "alice", gap), ALERT);
            expect(p.accept(t+gap*MINUTE-1, "b", "bob", gap), SKIP);
            expect(p.accept(t+gap*MINUTE, "c", "alice", gap), ALERT);
            expect(p.accept(t+gap*MINUTE+1, "d", "alice", 0), ALERT);
        }
        System.out.println("RivalPolicy OK");
    }
}
