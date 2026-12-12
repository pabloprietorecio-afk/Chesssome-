import com.pabloprieto.motor.MotorStockfish;
import org.godotengine.godot.plugin.GodotPlugin;
import java.util.*;
import java.util.concurrent.TimeUnit;

/**
 * Ejecuta de verdad el complemento de Android (android_motor/MotorStockfish.java) en un PC, con un Stockfish de
 * escritorio en el sitio del que va en el móvil y unas clases de pega de Godot y Android (stubs/). Comprueba lo que
 * la CI no puede: que el rival cortado por nodos («Experto» 1 a 3) no se pasa de su límite aunque el análisis use
 * dos hilos, que juega lo mismo venga de donde venga el motor y que el análisis sigue a toda fuerza.
 * Uso: android_motor/pruebas/probar.sh /ruta/a/stockfish
 */
public class PruebaMotor {
	static int id = 0, bad = 0, checks = 0;
	static Map<String, String> get() throws Exception {
		Object[] a = GodotPlugin.SIGNALS.poll(30, TimeUnit.SECONDS);
		if (a == null) throw new IllegalStateException("sin respuesta");
		Map<String, String> m = new HashMap<>();
		for (String part : ((String) a[1]).split(";")) { int k = part.indexOf('='); if (k > 0) m.put(part.substring(0, k), part.substring(k + 1)); }
		m.put("_id", String.valueOf(a[0])); m.put("_raw", (String) a[1]);
		return m;
	}
	static void ok(boolean c, String what) { checks++; if (!c) bad++; System.out.println((c ? "ok    " : "FALLA ") + what); }
	static int n(Map<String, String> m) { return Integer.parseInt(m.getOrDefault("nodes", "-1")); }

	public static void main(String[] args) throws Exception {
		String[] fens = {
			"r3r1k1/p1p1qppp/1p1p4/2b4P/4P1b1/1PNP2P1/P1P4Q/R1B2K1R w - - 0 23",
			"r1bqkbnr/pppp1ppp/2n5/4p3/2B1P3/5N2/PPPP1PPP/RNBQK2R b KQkq - 3 3",
			"2r3k1/2R3pp/2p5/2P5/p3r1q1/P1Q5/4p1PP/4R1K1 w - - 2 31",
			"rnbqkbnr/pppppppp/8/8/8/8/PPPPPPPP/RNBQKBNR w KQkq - 0 1",
			"3r2k1/5ppp/8/8/3q4/8/5PPP/3RQ1K1 w - - 0 1",
		};
		int[] limits = {30, 200, 600, 2000};
		MotorStockfish m = new MotorStockfish(null);
		ok(m.available(), "el motor está (" + Runtime.getRuntime().availableProcessors() + " procesadores a la vista)");
		m.play_candidates(++id, fens[3] + " moves e2e4 e7e5", 1200, 3000, 5);
		String choices = get().get("_raw");
		ok(choices.split("[|]").length == 6, "cinco alternativas de Stockfish con historial");
		m.analyze(++id, fens[3], 100);
		ok(!get().get("_raw").contains("|"), "el análisis vuelve a una variante");
		// 1) Jugadas cortadas con el motor recién abierto: la referencia.
		Map<String, String> ref = new HashMap<>();
		int over = 0, total = 0, max = 0;
		for (String fen : fens) for (int lim : limits) {
			m.play_nodes(++id, fen, 1500, lim);
			Map<String, String> r = get();
			ref.put(fen + "|" + lim, r.get("move"));
			// Con límites muy bajos Stockfish acaba siempre la profundidad 1, que puede costar más: no cuentan.
			if (lim >= 100) { total++; if (n(r) > lim * 1.3 + 20) over++; max = Math.max(max, n(r) - lim); }
		}
		ok(over == 0, "recién abierto: ninguna jugada cortada se pasa del límite (" + over + " de " + total + "; el mayor exceso, " + max + " nodos)");
		// 2) Con un análisis largo antes de cada una (el tutor): mismas jugadas, mismo límite.
		int diff = 0, moves = 0; over = 0; total = 0; max = 0; int minDepth = 99, minNodes = Integer.MAX_VALUE;
		for (int round = 0; round < 2; round++) for (String fen : fens) for (int lim : limits) {
			m.analyze(++id, fen, 250);
			Map<String, String> a = get();
			minDepth = Math.min(minDepth, Integer.parseInt(a.getOrDefault("depth", "0"))); minNodes = Math.min(minNodes, n(a));
			m.play_nodes(++id, fen, 1500, lim);
			Map<String, String> r = get();
			moves++; if (!Objects.equals(r.get("move"), ref.get(fen + "|" + lim))) diff++;
			if (lim >= 100) { total++; if (n(r) > lim * 1.3 + 20) over++; max = Math.max(max, n(r) - lim); }
		}
		ok(diff == 0, "tras un análisis, la jugada cortada es la misma que con el motor recién abierto (" + diff + " distintas de " + moves + ")");
		ok(over == 0, "tras un análisis, ninguna se pasa del límite (" + over + " de " + total + "; el mayor exceso, " + max + " nodos)");
		ok(minDepth >= 10 && minNodes > 20000, "y el análisis sigue a toda fuerza (profundidad mínima " + minDepth + ", " + minNodes + " nodos como poco en 250 ms)");
		// 3) «Experto 4»: sin límite.
		m.play(++id, fens[4], 300, 0);
		Map<String, String> top = get();
		ok("d1d4".equals(top.get("move")) && n(top) > 20000, "sin límite: " + top.get("_raw").substring(0, Math.min(70, top.get("_raw").length())));
		// 4) El modo antiguo (UCI_Elo) sigue disponible y no deja el límite puesto para lo siguiente.
		m.play(++id, fens[1], 200, 1500);
		Map<String, String> weak = get();
		m.analyze(++id, fens[4], 250);
		Map<String, String> after = get();
		ok(weak.get("move") != null && "d1d4".equals(after.get("move")), "tras jugar con UCI_Elo, el análisis vuelve a toda fuerza (" + after.get("move") + ")");
		// 5) La app pasa a segundo plano (se cierra el motor) y vuelve: la jugada cortada sigue igual.
		m.onMainPause();
		Thread.sleep(300);
		m.play_nodes(++id, fens[0], 1500, 30);
		Map<String, String> back = get();
		ok(Objects.equals(back.get("move"), ref.get(fens[0] + "|30")) && n(back) <= 60, "tras cerrar y reabrir el motor: " + back.get("_raw"));
		m.analyze(++id, fens[0], 600);
		Map<String, String> deep = get();
		ok("c3d5".equals(deep.get("move")), "y el análisis da la buena (" + deep.get("move") + ", profundidad " + deep.get("depth") + ")");
		m.onMainDestroy();
		System.out.println(checks + " comprobaciones, " + bad + " fallos");
		System.exit(bad == 0 ? 0 : 1);
	}
}
