package com.pabloprieto.motor;

import android.app.Activity;

import org.godotengine.godot.Godot;
import org.godotengine.godot.plugin.GodotPlugin;
import org.godotengine.godot.plugin.SignalInfo;
import org.godotengine.godot.plugin.UsedByGodot;

import java.io.BufferedReader;
import java.io.File;
import java.io.InputStreamReader;
import java.io.OutputStreamWriter;
import java.io.Writer;
import java.util.HashSet;
import java.util.Set;
import java.util.concurrent.ExecutorService;
import java.util.concurrent.Executors;

/**
 * Stockfish 19 dentro del móvil (GPL v3; ver android_motor/LEEME.md y la pantalla de licencias de la app).
 * El programa va en el APK como lib/arm64-v8a/libstockfish.so (Android solo deja ejecutar programas que vienen como
 * librerías nativas) y se habla con él por UCI, como cualquier interfaz de ajedrez: posición, «go movetime» y se lee
 * la última línea «info» antes de «bestmove».
 * Desde GDScript: Engine.get_singleton("MotorStockfish") (lo usa core/local_engine.gd). Señal: analisis(id, datos),
 * datos en texto «clave=valor» separados por «;» (move, depth, cp o mate desde el bando que mueve, nodes, pv).
 */
public class MotorStockfish extends GodotPlugin {
	private static final String BINARY = "libstockfish.so";
	private final ExecutorService worker = Executors.newSingleThreadExecutor();
	private Process process;
	private BufferedReader out;
	private Writer in;
	/** Hilos del análisis (tutor, pistas, «Experto 4») y hilos con los que está configurado el motor ahora. */
	private int cores = 1;
	private int threads = 0;

	public MotorStockfish(Godot godot) {
		super(godot);
	}

	@Override
	public String getPluginName() {
		return "MotorStockfish";
	}

	@Override
	public Set<SignalInfo> getPluginSignals() {
		Set<SignalInfo> s = new HashSet<>();
		s.add(new SignalInfo("analisis", Integer.class, String.class));
		return s;
	}

	private File binary() {
		Activity a = getActivity();
		if (a == null) return null;
		return new File(a.getApplicationInfo().nativeLibraryDir, BINARY);
	}

	/** Está el programa en el móvil (solo en el APK compilado con Gradle). */
	@UsedByGodot
	public boolean available() {
		File f = binary();
		return f != null && f.exists();
	}

	/** Analiza una posición durante `millis` ms; el resultado llega por la señal «analisis» con el mismo `id`. */
	@UsedByGodot
	public void analyze(final int id, final String fen, final int millis) {
		worker.execute(() -> {
			String result;
			try {
				result = run(fen, millis, 0, 0);
			} catch (Exception e) {
				shutdown();
				result = "error=" + e.getClass().getSimpleName();
			}
			final String r = result;
			runOnRenderThread(() -> emitSignal("analisis", id, r));
		});
	}

	/**
	 * Juega como rival: la jugada elegida en `millis` ms con la fuerza limitada a `elo` (UCI_LimitStrength y UCI_Elo,
	 * de 1320 a 3190 en Stockfish) o sin límite con `elo` 0. Llega por la misma señal «analisis» (move=…).
	 * Desde el 3 dic 2026 la app solo lo usa con `elo` 0 («Experto 4»): el modo de fuerza limitada de Stockfish elige
	 * adrede jugadas peores, también las evidentes (docs/errores-rival.md). Los demás escalones van por play_nodes.
	 */
	@UsedByGodot
	public void play(final int id, final String fen, final int millis, final int elo) {
		worker.execute(() -> {
			String result;
			try {
				result = run(fen, millis, elo, 0);
			} catch (Exception e) {
				shutdown();
				result = "error=" + e.getClass().getSimpleName();
			}
			final String r = result;
			runOnRenderThread(() -> emitSignal("analisis", id, r));
		});
	}

	/**
	 * Juega como rival a toda fuerza, pero con el cálculo cortado en `nodes` posiciones (y, como mucho, `millis` ms):
	 * no regala nada adrede y solo se equivoca por no calcular más lejos. Antes se vacía la memoria del motor, para
	 * que no aproveche lo que dejaron calculado el tutor o la jugada anterior (jugaría mucho más fuerte de lo medido).
	 * Llega por la misma señal «analisis» (move=…).
	 */
	@UsedByGodot
	public void play_nodes(final int id, final String fen, final int millis, final int nodes) {
		play_candidates(id, fen, millis, nodes, 1);
	}

	@UsedByGodot
	public void play_candidates(final int id, final String fen, final int millis, final int nodes, final int width) {
		worker.execute(() -> {
			String result;
			try {
				result = run(fen, millis, 0, Math.max(1, nodes), Math.max(1, Math.min(32, width)));
			} catch (Exception e) {
				shutdown();
				result = "error=" + e.getClass().getSimpleName();
			}
			final String r = result;
			runOnRenderThread(() -> emitSignal("analisis", id, r));
		});
	}

	private void send(String cmd) throws Exception {
		in.write(cmd + "\n");
		in.flush();
	}

	private String waitFor(String prefix) throws Exception {
		String line;
		while ((line = out.readLine()) != null) {
			if (line.startsWith(prefix)) return line;
		}
		throw new IllegalStateException("motor cerrado");
	}

	private void start() throws Exception {
		File f = binary();
		if (f == null || !f.exists()) throw new IllegalStateException("sin motor");
		ProcessBuilder pb = new ProcessBuilder(f.getAbsolutePath());
		pb.redirectErrorStream(true);
		process = pb.start();
		out = new BufferedReader(new InputStreamReader(process.getInputStream()));
		in = new OutputStreamWriter(process.getOutputStream());
		send("uci");
		waitFor("uciok");
		// Poco: es un móvil, y la app juega a la vez.
		cores = Math.max(1, Math.min(2, Runtime.getRuntime().availableProcessors() - 1));
		send("setoption name Threads value " + cores);
		threads = cores;
		send("setoption name Hash value 32");
		send("isready");
		waitFor("readyok");
	}

	private String run(String fen, int millis, int elo, int nodes) throws Exception {
		return run(fen, millis, elo, nodes, 1);
	}

	private String run(String fen, int millis, int elo, int nodes, int width) throws Exception {
		if (process == null || !process.isAlive()) start();
		// El análisis (tutor, pistas) siempre a toda fuerza; el rival, con su Elo o con su límite de nodos.
		if (elo > 0) {
			send("setoption name UCI_LimitStrength value true");
			send("setoption name UCI_Elo value " + Math.max(1320, Math.min(3190, elo)));
		} else {
			send("setoption name UCI_LimitStrength value false");
		}
		// El rival cortado por nodos piensa con un solo hilo. Con más, Stockfish solo vigila la cuenta en el hilo
		// principal y los demás se pasan del límite (medido el 3 dic 2026 con Stockfish 18: límite 200 y 4 hilos, 2.000
		// nodos de mediana y hasta 12.000): jugaría más fuerte de lo medido, y distinto en cada móvil.
		int want = nodes > 0 ? 1 : cores;
		if (want != threads) {
			send("setoption name Threads value " + want);
			threads = want;
			send("isready");
			waitFor("readyok");
		}
		if (nodes > 0) {
			send("ucinewgame");
			send("isready");
			waitFor("readyok");
		}
		send("setoption name MultiPV value " + width);
		send("position fen " + fen);
		int ms = Math.max(50, Math.min(millis, 5000));
		send(nodes > 0 ? "go nodes " + nodes + " movetime " + ms : "go movetime " + ms);
		String last = "";
		StringBuilder candidates = new StringBuilder();
		String complete = "";
		int count = 0;
		String line;
		while ((line = out.readLine()) != null) {
			if (line.startsWith("info ") && line.contains(" pv ") && line.contains(" score ") && !line.contains(" upperbound") && !line.contains(" lowerbound")) {
				if (width > 1) {
					if (line.contains(" multipv 1 ")) { candidates.setLength(0); count = 0; }
					if (!line.contains(" multipv " + (count + 1) + " ")) continue;
					String move = line.substring(line.indexOf(" pv ") + 4).split(" ")[0];
					candidates.append("|").append(parse(line, "bestmove " + move));
					if (++count == width) complete = candidates.toString();
				}
				if (width == 1 || line.contains(" multipv 1 ")) last = line;
			} else if (line.startsWith("bestmove")) {
				return parse(last, line) + (complete.isEmpty() ? candidates.toString() : complete);
			}
		}
		throw new IllegalStateException("motor cerrado");
	}

	private static String parse(String info, String best) {
		StringBuilder r = new StringBuilder();
		String[] b = best.split(" ");
		r.append("move=").append(b.length > 1 ? b[1] : "");
		String[] t = info.split(" ");
		for (int i = 0; i < t.length; i++) {
			if (t[i].equals("depth") && i + 1 < t.length) r.append(";depth=").append(t[i + 1]);
			if (t[i].equals("nodes") && i + 1 < t.length) r.append(";nodes=").append(t[i + 1]);
			if (t[i].equals("score") && i + 2 < t.length) r.append(";").append(t[i + 1]).append("=").append(t[i + 2]);
			if (t[i].equals("pv")) {
				r.append(";pv=");
				for (int j = i + 1; j < t.length; j++) {
					if (j > i + 1) r.append(",");
					r.append(t[j]);
				}
				break;
			}
		}
		return r.toString();
	}

	/**
	 * La app pasa a segundo plano: se cierra Stockfish (unos 100 MB con su red) para que Android no cierre la app
	 * entera por falta de memoria mientras el jugador está fuera (22 nov). Se vuelve a abrir solo con el siguiente
	 * análisis. Va por la misma cola: si había un análisis en marcha, termina antes.
	 */
	@Override
	public void onMainPause() {
		super.onMainPause();
		worker.execute(this::shutdown);
	}

	private void shutdown() {
		try {
			if (in != null) send("quit");
		} catch (Exception ignored) {
		}
		if (process != null) process.destroy();
		process = null;
		in = null;
		out = null;
	}

	@Override
	public void onMainDestroy() {
		worker.execute(this::shutdown);
		worker.shutdown();
		super.onMainDestroy();
	}
}
