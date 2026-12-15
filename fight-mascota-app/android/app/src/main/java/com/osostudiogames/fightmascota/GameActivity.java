package com.osostudiogames.fightmascota;
import android.app.Activity;
import android.app.AlertDialog;
import android.os.Bundle;
import android.view.View;
import android.view.WindowInsets;
import android.webkit.*;
import android.widget.FrameLayout;
import androidx.webkit.WebViewAssetLoader;

public final class GameActivity extends Activity {
    private WebView game;
    private static final String HOME="https://appassets.androidplatform.net/assets/index.html";
    @Override public void onCreate(Bundle saved) {
        super.onCreate(saved);
        FrameLayout root=new FrameLayout(this);
        root.setBackgroundColor(0xff101725);
        root.setOnApplyWindowInsetsListener((v,insets)->{
            v.setPadding(insets.getSystemWindowInsetLeft(),insets.getSystemWindowInsetTop(),
                         insets.getSystemWindowInsetRight(),insets.getSystemWindowInsetBottom());
            return insets;
        });
        game=new WebView(this);
        root.addView(game);
        setContentView(root);
        WebSettings settings=game.getSettings();
        settings.setJavaScriptEnabled(true);
        settings.setDomStorageEnabled(true);
        settings.setAllowFileAccess(false);
        settings.setAllowContentAccess(false);
        settings.setMixedContentMode(WebSettings.MIXED_CONTENT_NEVER_ALLOW);
        WebView.setWebContentsDebuggingEnabled(BuildConfig.DEBUG);
        WebViewAssetLoader assets=new WebViewAssetLoader.Builder()
            .addPathHandler("/assets/",new WebViewAssetLoader.AssetsPathHandler(this)).build();
        game.setWebViewClient(new WebViewClient(){
            @Override public WebResourceResponse shouldInterceptRequest(WebView view,WebResourceRequest req){
                return assets.shouldInterceptRequest(req.getUrl());
            }
            @Override public boolean shouldOverrideUrlLoading(WebView view,WebResourceRequest req){
                String url=req.getUrl().toString();
                if (req.isForMainFrame() && url.equals("https://fight-mascota-ilustrador.pablo-prieto-recio.workers.dev/privacidad")) {
                    android.content.Intent open=new android.content.Intent(android.content.Intent.ACTION_VIEW,req.getUrl());
                    try { startActivity(open); }
                    catch (android.content.ActivityNotFoundException unavailable) {new AlertDialog.Builder(GameActivity.this).setTitle("Privacidad").setMessage("Contacto de Oso Studio Games: pablo.prieto.recio@gmail.com").setPositiveButton("Cerrar",null).show();}
                    return true;
                }
                return !HOME.equals(url);
            }
        });
        game.setWebChromeClient(new WebChromeClient());
        game.loadUrl(HOME);
    }
    @Override protected void onPause(){game.onPause();super.onPause();}
    @Override protected void onResume(){super.onResume();game.onResume();}
    @Override public void onBackPressed(){
        new AlertDialog.Builder(this).setTitle("¿Salir del valle?").setMessage("Tu mascota estará aquí cuando vuelvas.")
          .setNegativeButton("Seguir jugando",null).setPositiveButton("Salir",(dialog,which)->finish()).show();
    }
    @Override protected void onDestroy(){game.destroy();super.onDestroy();}
}
