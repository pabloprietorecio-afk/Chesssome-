package org.godotengine.godot.plugin;
import java.util.Set;
import java.util.concurrent.LinkedBlockingQueue;
public abstract class GodotPlugin {
	public static final LinkedBlockingQueue<Object[]> SIGNALS = new LinkedBlockingQueue<>();
	public GodotPlugin(org.godotengine.godot.Godot godot) {}
	public abstract String getPluginName();
	public Set<SignalInfo> getPluginSignals() { return null; }
	protected android.app.Activity getActivity() { return new android.app.Activity(); }
	protected void runOnRenderThread(Runnable r) { r.run(); }
	protected void emitSignal(String name, Object... args) { SIGNALS.add(args); }
	public void onMainPause() {}
	public void onMainDestroy() {}
}
