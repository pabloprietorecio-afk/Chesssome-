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
import java.util.Map;
import java.util.TreeMap;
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
				result = run(fen, millis, 0, 0, 1);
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
				result = run(fen, millis, elo, 0, 1);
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
		worker.execute(() -> {
			String result;
			try {
				result = run(fen, millis, 0, Math.max(1, nodes), 1);
			} catch (Exception e) {
				shutdown();
				result = "error=" + e.getClass().getSimpleName();
			}
			final String r = result;
			runOnRenderThread(() -> emitSignal("analisis", id, r));
		});
	}

	/**
	 * Rival híbrido (core/hybrid_rival.gd): a toda fuerza, cortado en `nodes` posiciones y con `multipv`
	 * jugadas candidatas. Llega por la misma señal, con un campo más: cand=e2e4:35,d2d4:28,g1f3:m2
	 * (valoraciones desde el bando que mueve; mN = mate en N, m-N = le dan mate en N).
	 */
	@UsedByGodot
	public void play_multi(final int id, final String fen, final int millis, final int nodes, final int multipv) {
		worker.execute(() -> {
			String result;
			try {
				result = run(fen, millis, 0, Math.max(1, nodes), Math.max(1, Math.min(32, multipv)));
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

	private String run(String fen, int millis, int elo, int nodes, int multipv) throws Exception {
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
		// MultiPV solo para el híbrido; el resto (análisis, Experto) siempre a 1 para no contaminarlo.
		send("setoption name MultiPV value " + Math.max(1, Math.min(32, multipv)));
		send("position fen " + fen);
		int ms = Math.max(50, Math.min(millis, 5000));
		send(nodes > 0 ? "go nodes " + nodes + " movetime " + ms : "go movetime " + ms);
		String last = "";
		Map<Integer, String> lines = new TreeMap<>();
		String line;
		while ((line = out.readLine()) != null) {
			if (line.startsWith("info ") && line.contains(" pv ") && line.contains(" score ") && !line.contains(" upperbound") && !line.contains(" lowerbound")) {
				last = line;
				lines.put(depthOf(line) * 100 + multipvIndex(line), line);
			} else if (line.startsWith("bestmove")) {
				String raw = parse(last, line);
				if (multipv > 1) raw += ";cand=" + candidatesOf(lines, multipv);
				return raw;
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

	/** Profundidad de una línea info (0 si no la trae). */
	private static int depthOf(String line) {
		String[] t = line.split(" ");
		for (int i = 0; i + 1 < t.length; i++) {
			if (t[i].equals("depth")) {
				try {
					return Integer.parseInt(t[i + 1]);
				} catch (NumberFormatException e) {
					return 0;
				}
			}
		}
		return 0;
	}

	/** Índice MultiPV de una línea info (1 si no lo trae). */
	private static int multipvIndex(String line) {
		String[] t = line.split(" ");
		for (int i = 0; i + 1 < t.length; i++) {
			if (t[i].equals("multipv")) {
				try {
					return Integer.parseInt(t[i + 1]);
				} catch (NumberFormatException e) {
					return 1;
				}
			}
		}
		return 1;
	}

	/**
	 * «e2e4:35,d2d4:28,g1f3:m2» desde las líneas info de cada variante, en orden MultiPV. Solo valen las de
	 * una misma profundidad (la mayor completa; si el corte por nodos dejó la última a medias, la anterior):
	 * mezclando profundidades salen jugadas duplicadas con valores distintos.
	 */
	private static String candidatesOf(Map<Integer, String> lines, int multipv) {
		Map<Integer, Map<Integer, String>> byDepth = new TreeMap<>();
		for (Map.Entry<Integer, String> e : lines.entrySet()) {
			byDepth.computeIfAbsent(depthOf(e.getValue()), d -> new TreeMap<>()).put(e.getKey(), e.getValue());
		}
		Map<Integer, String> chosen = null;
		for (Map<Integer, String> group : byDepth.values()) {
			if (multipv <= 0 || group.size() >= multipv) chosen = group;
		}
		if (chosen == null && !byDepth.isEmpty()) {
			chosen = byDepth.get(byDepth.keySet().stream().max(Integer::compareTo).orElse(0));
		}
		StringBuilder out = new StringBuilder();
		if (chosen == null) return "";
		Set<String> seenMoves = new HashSet<>();
		for (String info : chosen.values()) {
			String[] t = info.split(" ");
			String score = "";
			String move = "";
			for (int i = 0; i < t.length; i++) {
				if (t[i].equals("score") && i + 2 < t.length) {
					score = t[i + 1].equals("mate") ? "m" + t[i + 2] : t[i + 2];
				}
				if (t[i].equals("pv") && i + 1 < t.length) {
					move = t[i + 1];
					break;
				}
			}
			if (move.length() >= 4 && !score.isEmpty() && seenMoves.add(move)) {
				if (out.length() > 0) out.append(",");
				out.append(move).append(":").append(score);
			}
		}
		return out.toString();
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
