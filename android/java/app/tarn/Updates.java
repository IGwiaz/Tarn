package app.tarn;

import android.content.Context;
import java.io.ByteArrayOutputStream;
import java.io.File;
import java.io.FileInputStream;
import java.io.FileOutputStream;
import java.io.IOException;
import java.io.InputStream;

/** Keeps a newer copy of the page. An update that never finishes starting is thrown away and the last good page returns. */
class Updates {
    final String home;
    final int shell;
    private final Context app;
    private final int own;
    private final File dir, page, build, state;
    private boolean using;

    Updates(Context c) {
        app = c.getApplicationContext();
        dir = new File(app.getFilesDir(), "update"); dir.mkdirs();
        page = new File(dir, "page.html"); build = new File(dir, "build"); state = new File(dir, "state");
        home = asset("home.txt"); own = number(asset("build.txt")); shell = number(asset("shell.txt"));
    }

    /** Picks the page to show. True when it is an update on its first try. */
    synchronized boolean choose() {
        String s = read(state);
        using = page.exists() && number(read(build)) > own && (s.equals("new") || s.equals("good"));
        if (!using) { page.delete(); build.delete(); state.delete(); return false; }
        if (s.equals("new")) { write(state, "trying"); return true; }
        return false;
    }

    /** The update did not start in time. */
    synchronized boolean failed() { if (!using || !read(state).equals("trying")) return false; choose(); return true; }

    synchronized InputStream page() throws IOException { return using ? new FileInputStream(page) : app.getAssets().open("index.html"); }

    synchronized void works(int b) {
        if (using && read(state).equals("trying") && number(read(build)) == b) write(state, "good");
        write(new File(dir, "alive"), String.valueOf(b));
    }

    synchronized boolean store(int b, String html) {
        if (b <= own || html.length() < 1000) return false;
        state.delete();
        return write(page, html) && write(build, String.valueOf(b)) && write(state, "new");
    }

    private String asset(String n) { try (InputStream in = app.getAssets().open(n)) { return all(in); } catch (IOException e) { return ""; } }
    private static String read(File f) { try (InputStream in = new FileInputStream(f)) { return all(in); } catch (IOException e) { return ""; } }
    private static String all(InputStream in) throws IOException { ByteArrayOutputStream o = new ByteArrayOutputStream(); byte[] b = new byte[8192]; for (int n; (n = in.read(b)) > 0; ) o.write(b, 0, n); return o.toString("UTF-8").trim(); }
    private static int number(String s) { try { return Integer.parseInt(s); } catch (NumberFormatException e) { return 0; } }
    private static boolean write(File f, String s) {
        File t = new File(f.getPath() + ".part");
        try (FileOutputStream o = new FileOutputStream(t)) { o.write(s.getBytes("UTF-8")); o.getFD().sync(); } catch (IOException e) { return false; }
        return t.renameTo(f);
    }
}
