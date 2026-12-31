package com.fastingclown.lcd;

import android.annotation.SuppressLint;
import android.app.Activity;
import android.content.Intent;
import android.content.SharedPreferences;
import android.content.pm.ActivityInfo;
import android.graphics.Color;
import android.os.Build;
import android.os.Bundle;
import android.os.Handler;
import android.os.Looper;
import android.provider.Settings;
import android.view.View;
import android.view.ViewGroup;
import android.view.Window;
import android.view.WindowInsets;
import android.view.WindowInsetsController;
import android.view.WindowManager;
import android.webkit.JavascriptInterface;
import android.webkit.RenderProcessGoneDetail;
import android.webkit.WebResourceRequest;
import android.webkit.WebSettings;
import android.webkit.WebView;
import android.webkit.WebViewClient;

import java.io.File;

/**
 * 작품 화면만 띄우는 전시용 앱.
 * - 앱 안의 index.html(인터넷 필요 없음)을 전체 화면으로 띄움
 * - 화면이 꺼지지 않게 유지
 * - 홈 앱으로 지정하면 태블릿이 켜질 때 자동으로 시작
 * - 메뉴의 "새 화면 받기"로 인터넷에서 최신 화면을 받아 바꿈 (받은 화면이 뜨지 않으면 쓰던 화면으로 돌아감)
 * - 페이지가 window.LcdApp 으로 화면 예약(밝기), 화면 방향, 설정 열기를 요청함
 */
public class MainActivity extends Activity {
    private static final String PAGE = "file:///android_asset/index.html";
    private static final String VERSION = "1.8";
    private static final long TRIAL_MS = 40000;
    private WebView web;
    private SharedPreferences prefs;
    private final Handler main = new Handler(Looper.getMainLooper());
    private boolean shown, updating;

    @Override
    protected void onCreate(Bundle savedInstanceState) {
        super.onCreate(savedInstanceState);
        prefs = getSharedPreferences("page", MODE_PRIVATE);
        // 앱을 새로 설치하면 앱 안의 화면이 더 새것이므로 받아둔 화면은 쓰지 않음
        if (!VERSION.equals(prefs.getString("app", ""))) {
            prefs.edit().putString("app", VERSION).remove("now").remove("prev").remove("trial").apply();
            clean();
        }
        Window w = getWindow();
        w.addFlags(WindowManager.LayoutParams.FLAG_KEEP_SCREEN_ON);
        if (Build.VERSION.SDK_INT >= 27) {
            setShowWhenLocked(true);
            setTurnScreenOn(true);
        }
        if (Build.VERSION.SDK_INT >= 28) {
            WindowManager.LayoutParams lp = w.getAttributes();
            lp.layoutInDisplayCutoutMode = WindowManager.LayoutParams.LAYOUT_IN_DISPLAY_CUTOUT_MODE_SHORT_EDGES;
            w.setAttributes(lp);
        }
        w.getDecorView().setBackgroundColor(Color.BLACK);
        createWeb();
        hideBars();
    }

    @SuppressLint({"SetJavaScriptEnabled", "AddJavascriptInterface"})
    private void createWeb() {
        web = new WebView(this);
        web.setBackgroundColor(Color.BLACK);
        WebSettings s = web.getSettings();
        s.setJavaScriptEnabled(true);
        s.setDomStorageEnabled(true);      // 설정(시작·종료 시각 등) 저장
        s.setAllowFileAccess(true);
        s.setMediaPlaybackRequiresUserGesture(false);
        web.setOverScrollMode(View.OVER_SCROLL_NEVER);
        web.setVerticalScrollBarEnabled(false);
        web.setHorizontalScrollBarEnabled(false);
        web.addJavascriptInterface(new Bridge(), "LcdApp");
        web.setWebViewClient(new WebViewClient() {
            @Override
            public boolean shouldOverrideUrlLoading(WebView view, WebResourceRequest request) {
                return true; // 다른 페이지로는 이동하지 않음
            }

            @Override
            public boolean onRenderProcessGone(WebView view, RenderProcessGoneDetail detail) {
                // 웹 화면이 죽으면 새로 만들어 다시 띄움
                ViewGroup parent = (ViewGroup) view.getParent();
                if (parent != null) parent.removeView(view);
                view.destroy();
                createWeb();
                return true;
            }
        });
        setContentView(web);
        loadPage();
    }

    private File file(String key) {
        String n = prefs.getString(key, null);
        File f = n == null ? null : new File(getFilesDir(), n);
        return f != null && f.isFile() ? f : null;
    }

    private void loadPage() {
        File f = file("now");
        web.loadUrl(f != null ? "file://" + f.getAbsolutePath() : PAGE);
        main.removeCallbacks(trial);
        if (f != null && prefs.getBoolean("trial", false)) main.postDelayed(trial, TRIAL_MS);
    }

    /** 새로 받은 화면이 시간 안에 그려지지 않으면 쓰던 화면으로 되돌림. 화면이 꺼져 있던 동안은 세지 않음 */
    private final Runnable trial = new Runnable() {
        @Override
        public void run() {
            if (!prefs.getBoolean("trial", false) || web == null) return;
            if (!shown) {
                main.postDelayed(this, TRIAL_MS);
                return;
            }
            String prev = prefs.getString("prev", null);
            SharedPreferences.Editor e = prefs.edit().remove("trial").remove("prev");
            if (prev != null) e.putString("now", prev); else e.remove("now");
            e.apply();
            clean();
            loadPage();
        }
    };

    /** 쓰지 않는 받은 화면 지우기 */
    private void clean() {
        String now = prefs.getString("now", null), prev = prefs.getString("prev", null);
        File[] all = getFilesDir().listFiles((d, n) -> n.startsWith("page_"));
        if (all != null) for (File f : all) if (!f.getName().equals(now) && !f.getName().equals(prev)) f.delete();
    }

    private void tell(String state) {
        runOnUiThread(() -> {
            updating = false;
            if (web != null) web.evaluateJavascript("window.lcdUpdate&&lcdUpdate('" + state + "')", null);
        });
    }

    private void hideBars() {
        Window w = getWindow();
        if (Build.VERSION.SDK_INT >= 30) {
            w.setDecorFitsSystemWindows(false);
            WindowInsetsController c = w.getInsetsController();
            if (c != null) {
                c.hide(WindowInsets.Type.statusBars() | WindowInsets.Type.navigationBars());
                c.setSystemBarsBehavior(WindowInsetsController.BEHAVIOR_SHOW_TRANSIENT_BARS_BY_SWIPE);
            }
        } else {
            w.getDecorView().setSystemUiVisibility(
                    View.SYSTEM_UI_FLAG_IMMERSIVE_STICKY | View.SYSTEM_UI_FLAG_FULLSCREEN
                            | View.SYSTEM_UI_FLAG_HIDE_NAVIGATION | View.SYSTEM_UI_FLAG_LAYOUT_STABLE
                            | View.SYSTEM_UI_FLAG_LAYOUT_FULLSCREEN | View.SYSTEM_UI_FLAG_LAYOUT_HIDE_NAVIGATION);
        }
    }

    @Override
    public void onWindowFocusChanged(boolean hasFocus) {
        super.onWindowFocusChanged(hasFocus);
        if (hasFocus) hideBars();
    }

    @Override
    protected void onResume() {
        super.onResume();
        hideBars();
        shown = true;
        if (web != null) web.onResume();
    }

    @Override
    protected void onPause() {
        shown = false;
        super.onPause();
    }

    @Override
    @SuppressWarnings("deprecation")
    public void onBackPressed() {
        // 뒤로 가기 버튼으로 작품이 닫히지 않게 함
    }

    @Override
    protected void onDestroy() {
        main.removeCallbacks(trial);
        if (web != null) web.destroy();
        web = null;
        super.onDestroy();
    }

    /** 페이지(index.html)에서 window.LcdApp 으로 부르는 기능 */
    private class Bridge {
        @JavascriptInterface
        public void setSleep(final boolean sleep) {
            runOnUiThread(() -> {
                WindowManager.LayoutParams lp = getWindow().getAttributes();
                // 예약 시간 밖: 밝기를 가장 낮게. 시간 안: 기기 밝기 설정을 따름
                lp.screenBrightness = sleep ? 0f : WindowManager.LayoutParams.BRIGHTNESS_OVERRIDE_NONE;
                getWindow().setAttributes(lp);
            });
        }

        @JavascriptInterface
        public void setOrientation(final String o) {
            runOnUiThread(() -> setRequestedOrientation(
                    "portrait".equals(o) ? ActivityInfo.SCREEN_ORIENTATION_SENSOR_PORTRAIT
                            : "landscape".equals(o) ? ActivityInfo.SCREEN_ORIENTATION_SENSOR_LANDSCAPE
                            : ActivityInfo.SCREEN_ORIENTATION_UNSPECIFIED));
        }

        @JavascriptInterface
        public void openSettings() {
            open(new Intent(Settings.ACTION_SETTINGS));
        }

        @JavascriptInterface
        public void openHomeSettings() {
            open(new Intent(Settings.ACTION_HOME_SETTINGS));
        }

        @JavascriptInterface
        public String version() {
            return VERSION;
        }

        /** 최신 화면 받기. 결과는 lcdUpdate('same' | 'fail')로 알리고, 새것이면 바로 바꿔서 띄움 */
        @JavascriptInterface
        public void update() {
            runOnUiThread(() -> {
                if (updating) return;
                updating = true;
                new Thread(() -> {
                    try {
                        byte[] b = PageUpdater.fetch(PageUpdater.URL);
                        File cur = file("now");
                        if (PageUpdater.same(b, cur != null ? PageUpdater.open(cur) : getAssets().open("index.html"))) {
                            tell("same");
                            return;
                        }
                        String name = "page_" + System.currentTimeMillis() + ".html";
                        PageUpdater.store(b, new File(getFilesDir(), name));
                        runOnUiThread(() -> {
                            updating = false;
                            SharedPreferences.Editor e = prefs.edit().putString("now", name).putBoolean("trial", true);
                            if (cur != null) e.putString("prev", cur.getName()); else e.remove("prev");
                            e.apply();
                            if (web != null) loadPage();
                        });
                    } catch (Exception e) {
                        tell("fail");
                    }
                }).start();
            });
        }

        /** 화면이 실제로 그려졌음 */
        @JavascriptInterface
        public void ready() {
            runOnUiThread(() -> {
                if (!prefs.getBoolean("trial", false)) return;
                main.removeCallbacks(trial);
                prefs.edit().remove("trial").remove("prev").apply();
                clean();
            });
        }

        /** 설정(시작 날짜 등)을 앱에도 한 벌 저장해 둠 */
        @JavascriptInterface
        public void saveSettings(String json) {
            prefs.edit().putString("settings", json).apply();
        }

        @JavascriptInterface
        public String loadSettings() {
            return prefs.getString("settings", "");
        }

        private void open(Intent i) {
            runOnUiThread(() -> {
                try {
                    startActivity(i.addFlags(Intent.FLAG_ACTIVITY_NEW_TASK));
                } catch (Exception e) {
                    startActivity(new Intent(Settings.ACTION_SETTINGS).addFlags(Intent.FLAG_ACTIVITY_NEW_TASK));
                }
            });
        }
    }
}
