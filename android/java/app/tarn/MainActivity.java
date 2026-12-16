package app.tarn;

import android.app.Activity;
import android.content.ContentValues;
import android.content.Intent;
import android.graphics.Color;
import android.graphics.Insets;
import android.net.Uri;
import android.os.Build;
import android.os.Bundle;
import android.os.Environment;
import android.os.Handler;
import android.os.Looper;
import android.provider.MediaStore;
import android.util.Base64;
import android.view.View;
import android.view.WindowInsets;
import android.view.WindowInsetsController;
import android.view.WindowManager;
import android.webkit.ConsoleMessage;
import android.webkit.JavascriptInterface;
import android.webkit.RenderProcessGoneDetail;
import android.webkit.WebChromeClient;
import android.webkit.WebResourceRequest;
import android.webkit.WebResourceResponse;
import android.webkit.WebSettings;
import android.webkit.WebView;
import android.webkit.WebViewClient;
import android.widget.FrameLayout;
import java.io.ByteArrayInputStream;
import java.io.InputStream;
import java.io.OutputStream;

/** Shows the Tarn page from the app's own files. The internet is used only for the Update button, and only Tarn's own address is let through. */
public class MainActivity extends Activity {
    static final String HOME = "https://tarn.local/";
    static MainActivity live;
    private final Handler main = new Handler(Looper.getMainLooper());
    private FrameLayout root;
    private WebView web;
    private boolean full;
    private WindowInsets lastInsets;
    private Updates updates;
    private final Runnable giveUp = () -> { if (updates.failed()) web.reload(); };

    @Override protected void onCreate(Bundle state) {
        super.onCreate(state);
        live = this;
        updates = new Updates(this);
        root = new FrameLayout(this);
        root.setBackgroundColor(Color.parseColor("#07353E"));
        root.setOnApplyWindowInsetsListener((v, in) -> { lastInsets = in; pad(); return in; });
        setContentView(root);
        if (Build.VERSION.SDK_INT >= 30) getWindow().setDecorFitsSystemWindows(false);
        if (Build.VERSION.SDK_INT >= 33)
            getOnBackInvokedDispatcher().registerOnBackInvokedCallback(0, this::back);
        open();
    }

    private void open() {
        // The window reports itself as visible even when the screen is off, so timers and journeys keep time.
        web = new WebView(this) {
            @Override protected void onWindowVisibilityChanged(int v) { super.onWindowVisibilityChanged(View.VISIBLE); }
        };
        WebSettings s = web.getSettings();
        s.setJavaScriptEnabled(true);
        s.setDomStorageEnabled(true);
        s.setMediaPlaybackRequiresUserGesture(false);
        s.setAllowFileAccess(false);
        s.setAllowContentAccess(false);
        s.setTextZoom(Math.min(115, s.getTextZoom()));
        web.setBackgroundColor(Color.TRANSPARENT);
        web.setOverScrollMode(View.OVER_SCROLL_NEVER);
        web.addJavascriptInterface(new Bridge(), "TarnNative");
        web.addJavascriptInterface(new Shell(), "TarnShell");
        web.setWebChromeClient(new WebChromeClient() {
            @Override public boolean onConsoleMessage(ConsoleMessage m) {
                android.util.Log.i("TarnPage", m.message() + " @" + m.lineNumber());
                return true;
            }
        });
        web.setWebViewClient(new WebViewClient() {
            @Override public WebResourceResponse shouldInterceptRequest(WebView v, WebResourceRequest r) { return serve(r.getUrl()); }
            @Override public boolean shouldOverrideUrlLoading(WebView v, WebResourceRequest r) { return !r.getUrl().toString().startsWith(HOME); }
            @Override public boolean onRenderProcessGone(WebView v, RenderProcessGoneDetail d) {
                root.removeView(v); v.destroy(); tellService(false, "Tarn", ""); open(); return true;
            }
        });
        root.addView(web, new FrameLayout.LayoutParams(-1, -1));
        start();
    }

    /** Opens the newest good page. A fresh update gets 25 seconds to show that it works. */
    private void start() {
        main.removeCallbacks(giveUp);
        if (updates.choose()) main.postDelayed(giveUp, 25000);
        web.loadUrl(HOME + "index.html");
    }

    private WebResourceResponse serve(Uri u) {
        if (!updates.home.isEmpty() && u.toString().startsWith(updates.home)) return null; // the one address that may be reached
        String path = u.getPath() == null ? "" : u.getPath().replaceFirst("^/", "");
        if ("tarn.local".equals(u.getHost()) && !path.contains("..")) {
            try {
                InputStream in = path.isEmpty() || path.equals("index.html") ? updates.page() : getAssets().open(path);
                String type = path.endsWith(".css") ? "text/css" : path.endsWith(".woff2") ? "font/woff2" : "text/html";
                return new WebResourceResponse(type, type.startsWith("text") ? "utf-8" : null, in);
            } catch (Exception e) { /* falls through to not found */ }
        }
        return new WebResourceResponse("text/plain", "utf-8", 404, "Not found", null, new ByteArrayInputStream(new byte[0]));
    }

    private void pad() {
        if (lastInsets == null) return;
        if (Build.VERSION.SDK_INT >= 30) {
            Insets i = full ? Insets.NONE : lastInsets.getInsets(WindowInsets.Type.systemBars() | WindowInsets.Type.displayCutout() | WindowInsets.Type.ime());
            root.setPadding(i.left, i.top, i.right, i.bottom);
        } else if (full) root.setPadding(0, 0, 0, 0);
        else root.setPadding(lastInsets.getSystemWindowInsetLeft(), lastInsets.getSystemWindowInsetTop(), lastInsets.getSystemWindowInsetRight(), lastInsets.getSystemWindowInsetBottom());
    }

    private void setFull(boolean on) {
        full = on;
        if (on) getWindow().addFlags(WindowManager.LayoutParams.FLAG_KEEP_SCREEN_ON);
        else getWindow().clearFlags(WindowManager.LayoutParams.FLAG_KEEP_SCREEN_ON);
        if (Build.VERSION.SDK_INT >= 30) {
            WindowInsetsController c = getWindow().getInsetsController();
            if (c != null) {
                c.setSystemBarsBehavior(WindowInsetsController.BEHAVIOR_SHOW_TRANSIENT_BARS_BY_SWIPE);
                if (on) c.hide(WindowInsets.Type.systemBars()); else c.show(WindowInsets.Type.systemBars());
            }
        } else getWindow().getDecorView().setSystemUiVisibility(on ? View.SYSTEM_UI_FLAG_FULLSCREEN | View.SYSTEM_UI_FLAG_HIDE_NAVIGATION | View.SYSTEM_UI_FLAG_IMMERSIVE_STICKY : 0);
        pad();
    }

    /** Back closes a dialog or the full-screen view first. Otherwise it tucks the app away and the sound carries on. */
    private void back() {
        web.evaluateJavascript("!!(window.tarn&&window.tarn.back())", r -> { if (!"true".equals(r)) moveTaskToBack(true); });
    }

    @Override public void onBackPressed() { back(); }
    @Override protected void onStop() { super.onStop(); js("sleep(true)"); }
    @Override protected void onStart() { super.onStart(); js("sleep(false)"); }

    @Override protected void onDestroy() {
        if (live == this) live = null;
        stopService(new Intent(this, PlayService.class));
        if (web != null) web.destroy();
        super.onDestroy();
    }

    private void js(String call) { if (web != null) web.evaluateJavascript("window.tarn&&window.tarn." + call, null); }

    /** Called by the lock screen, the notification and headphone buttons. */
    static void command(String call) {
        MainActivity a = live;
        if (a != null) a.main.post(() -> a.js(call));
    }

    private void tellService(boolean on, String title, String sub) {
        if (!on && !PlayService.running) return;
        Intent i = new Intent(this, PlayService.class).setAction("state").putExtra("on", on).putExtra("title", title).putExtra("sub", sub);
        try { if (PlayService.running) startService(i); else startForegroundService(i); } catch (Exception e) { PlayService.direct(on, title, sub); }
    }

    /** What the page may ask of the app around it, for updates. */
    class Shell {
        @JavascriptInterface public int shell() { return updates.shell; }
        @JavascriptInterface public void ready(int build) { updates.works(build); main.removeCallbacks(giveUp); }
        @JavascriptInterface public void install(int build, String page) { if (updates.store(build, page)) main.post(MainActivity.this::start); }
        @JavascriptInterface public void open(String url) { if (url.startsWith("https://github.com/")) main.post(() -> startActivity(new Intent(Intent.ACTION_VIEW, Uri.parse(url)))); }
    }

    /** What the page may ask the phone to do. */
    class Bridge {
        @JavascriptInterface public void state(boolean on, String title, String sub) { main.post(() -> tellService(on, title, sub)); }
        @JavascriptInterface public void full(boolean on) { main.post(() -> setFull(on)); }
        @JavascriptInterface public void tint(String c) { main.post(() -> root.setBackgroundColor(Color.parseColor(c))); }
        @JavascriptInterface public boolean save(String name, String base64) {
            try {
                ContentValues v = new ContentValues();
                v.put(MediaStore.MediaColumns.DISPLAY_NAME, name.replaceAll("[^A-Za-z0-9._-]", "_"));
                v.put(MediaStore.MediaColumns.MIME_TYPE, name.endsWith(".png") ? "image/png" : "application/octet-stream");
                v.put(MediaStore.MediaColumns.RELATIVE_PATH, Environment.DIRECTORY_DOWNLOADS + "/Tarn");
                Uri u = getContentResolver().insert(MediaStore.Downloads.EXTERNAL_CONTENT_URI, v);
                try (OutputStream o = getContentResolver().openOutputStream(u)) { o.write(Base64.decode(base64, Base64.DEFAULT)); }
                return true;
            } catch (Exception e) { android.util.Log.w("Tarn", "save failed", e); return false; }
        }
    }
}
