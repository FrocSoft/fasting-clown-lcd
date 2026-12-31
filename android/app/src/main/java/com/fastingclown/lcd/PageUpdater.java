package com.fastingclown.lcd;

import java.io.ByteArrayOutputStream;
import java.io.File;
import java.io.FileInputStream;
import java.io.FileOutputStream;
import java.io.IOException;
import java.io.InputStream;
import java.net.HttpURLConnection;
import java.net.URL;
import java.nio.charset.StandardCharsets;
import java.util.Arrays;

/** 새 화면(standalone.html)을 받아 확인하고 저장함. 확인을 통과하지 못하면 아무것도 바꾸지 않음 */
final class PageUpdater {
    static final String URL = "https://frocsoft.github.io/fasting-clown-lcd/standalone.html";
    private static final int MIN = 100_000, MAX = 30_000_000;

    private PageUpdater() {}

    static byte[] fetch(String url) throws IOException {
        HttpURLConnection c = (HttpURLConnection) new URL(url + "?t=" + System.currentTimeMillis()).openConnection();
        c.setConnectTimeout(15000);
        c.setReadTimeout(20000);
        c.setUseCaches(false);
        c.setRequestProperty("Cache-Control", "no-cache");
        try {
            if (c.getResponseCode() != 200) throw new IOException("HTTP " + c.getResponseCode());
            byte[] b = readAll(c.getInputStream());
            if (!valid(b)) throw new IOException("bad page");
            return b;
        } finally {
            c.disconnect();
        }
    }

    /** 끝까지 받아졌고 이 작품의 화면이 맞는지 */
    static boolean valid(byte[] b) {
        if (b.length < MIN) return false;
        String head = new String(b, 0, 400, StandardCharsets.UTF_8).toLowerCase();
        String tail = new String(b, b.length - 200, 200, StandardCharsets.UTF_8).trim().toLowerCase();
        return head.contains("<!doctype html") && tail.endsWith("</html>")
                && new String(b, StandardCharsets.UTF_8).contains("LcdApp.ready");
    }

    static byte[] readAll(InputStream in) throws IOException {
        try (InputStream i = in) {
            ByteArrayOutputStream o = new ByteArrayOutputStream();
            byte[] buf = new byte[65536];
            for (int n; (n = i.read(buf)) > 0; ) {
                o.write(buf, 0, n);
                if (o.size() > MAX) throw new IOException("too big");
            }
            return o.toByteArray();
        }
    }

    static boolean same(byte[] b, InputStream current) throws IOException {
        return Arrays.equals(b, readAll(current));
    }

    static InputStream open(File f) throws IOException {
        return new FileInputStream(f);
    }

    /** 다 쓴 뒤에 이름을 바꿔서, 쓰다 만 파일이 화면으로 쓰이지 않게 함 */
    static void store(byte[] b, File to) throws IOException {
        File tmp = new File(to.getPath() + ".tmp");
        try (FileOutputStream o = new FileOutputStream(tmp)) {
            o.write(b);
            o.getFD().sync();
        }
        if (!tmp.renameTo(to)) throw new IOException("rename");
    }
}
