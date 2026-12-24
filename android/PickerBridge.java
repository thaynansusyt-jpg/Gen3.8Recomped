package dev.gen38recomped.teste;

import android.app.Activity;
import android.content.Intent;
import android.database.Cursor;
import android.net.Uri;
import android.provider.OpenableColumns;
import android.util.Log;
import android.widget.Toast;

import java.io.File;
import java.io.FileOutputStream;
import java.io.FileWriter;
import java.io.InputStream;
import java.util.ArrayList;
import java.util.List;

/**
 * Gen3.8Recomped (teste): ponte entre o jogo LÖVE e o Android.
 *
 * O jogo escreve arquivos de pedido na pasta de save dele
 * (gen38-pick-request.txt / gen38-share-log-request.txt); esta ponte
 * observa a pasta, abre o seletor de arquivos do sistema (SAF) para o
 * jogador escolher a própria cópia da Omega (.gba/.zip) de onde ela
 * estiver, copia para dentro do app e avisa o jogo por
 * gen38-pick-done.txt. Assim nada precisa ser copiado para
 * Android/data, que o Android moderno bloqueia.
 */
public final class PickerBridge {
    private static final String TAG = "Gen38Picker";
    private static final int REQUEST_PICK = 0x6e38;
    private static final String IDENTITY = "gen38recomped-teste";
    private static final String PICK_REQUEST = "gen38-pick-request.txt";
    private static final String PICK_DONE = "gen38-pick-done.txt";
    private static final String SHARE_REQUEST = "gen38-share-log-request.txt";

    private static Activity activity;
    private static File pendingDir;
    private static boolean started = false;

    private PickerBridge() {}

    public static synchronized void init(Activity act) {
        activity = act;
        if (started) return;
        started = true;
        Thread t = new Thread(new Runnable() {
            @Override public void run() { pollLoop(); }
        }, "gen38-picker-bridge");
        t.setDaemon(true);
        t.start();
        Log.d(TAG, "bridge started");
    }

    /** Pastas candidatas do save do LÖVE (interna e externa do app). */
    static List<File> candidateDirs(Activity act) {
        List<File> dirs = new ArrayList<>();
        try {
            File internal = act.getFilesDir();
            if (internal != null) {
                dirs.add(new File(internal, "save/" + IDENTITY));
                dirs.add(new File(internal, IDENTITY));
            }
        } catch (Exception ignored) {}
        try {
            File external = act.getExternalFilesDir(null);
            if (external != null) {
                dirs.add(new File(external, "save/" + IDENTITY));
                dirs.add(new File(external, IDENTITY));
            }
        } catch (Exception ignored) {}
        return dirs;
    }

    private static void pollLoop() {
        while (true) {
            try {
                Thread.sleep(400);
                Activity act = activity;
                if (act == null) continue;
                for (File dir : candidateDirs(act)) {
                    File pick = new File(dir, PICK_REQUEST);
                    if (pick.isFile()) {
                        //noinspection ResultOfMethodCallIgnored
                        pick.delete();
                        pendingDir = dir;
                        openSystemPicker(act);
                    }
                    File share = new File(dir, SHARE_REQUEST);
                    if (share.isFile()) {
                        //noinspection ResultOfMethodCallIgnored
                        share.delete();
                        shareLog(act, dir);
                    }
                }
            } catch (InterruptedException e) {
                return;
            } catch (Exception e) {
                Log.w(TAG, "poll error", e);
            }
        }
    }

    private static void openSystemPicker(final Activity act) {
        act.runOnUiThread(new Runnable() {
            @Override public void run() {
                try {
                    Intent intent = new Intent(Intent.ACTION_OPEN_DOCUMENT);
                    intent.addCategory(Intent.CATEGORY_OPENABLE);
                    intent.setType("*/*");
                    intent.putExtra(Intent.EXTRA_MIME_TYPES, new String[] {
                        "application/octet-stream",
                        "application/zip",
                        "application/x-zip-compressed",
                        "*/*"
                    });
                    act.startActivityForResult(intent, REQUEST_PICK);
                } catch (Exception e) {
                    Log.w(TAG, "picker failed", e);
                    writeDone("ERROR: " + e.getMessage());
                }
            }
        });
    }

    /** Chamado pelo GameActivity. Retorna true se o resultado era nosso. */
    public static boolean onActivityResult(Activity act, int requestCode,
                                           int resultCode, Intent data) {
        if (requestCode != REQUEST_PICK) return false;
        if (resultCode != Activity.RESULT_OK || data == null
                || data.getData() == null) {
            writeDone("CANCELLED");
            return true;
        }
        final Uri uri = data.getData();
        Thread t = new Thread(new Runnable() {
            @Override public void run() { copyPicked(act, uri); }
        }, "gen38-picker-copy");
        t.setDaemon(true);
        t.start();
        return true;
    }

    private static void copyPicked(Activity act, Uri uri) {
        try {
            String displayName = queryDisplayName(act, uri);
            String lower = displayName == null ? "" : displayName.toLowerCase();
            String ext = lower.endsWith(".zip") ? ".zip" : ".gba";
            File dir = pendingDir;
            if (dir == null) {
                List<File> dirs = candidateDirs(act);
                dir = dirs.isEmpty() ? act.getFilesDir() : dirs.get(0);
            }
            //noinspection ResultOfMethodCallIgnored
            dir.mkdirs();
            String outName = "gen38-import" + ext;
            File tmp = new File(dir, outName + ".tmp");
            File out = new File(dir, outName);
            InputStream in = act.getContentResolver().openInputStream(uri);
            if (in == null) throw new IllegalStateException("sem acesso ao arquivo");
            FileOutputStream fos = new FileOutputStream(tmp);
            byte[] buf = new byte[65536];
            int n;
            while ((n = in.read(buf)) > 0) fos.write(buf, 0, n);
            fos.close();
            in.close();
            if (out.exists()) {
                //noinspection ResultOfMethodCallIgnored
                out.delete();
            }
            if (!tmp.renameTo(out)) {
                throw new IllegalStateException("não consegui gravar a cópia");
            }
            Log.d(TAG, "picked " + displayName + " -> " + out.getAbsolutePath());
            writeDone(outName);
        } catch (Exception e) {
            Log.w(TAG, "copy failed", e);
            writeDone("ERROR: " + e.getMessage());
        }
    }

    private static String queryDisplayName(Activity act, Uri uri) {
        Cursor c = null;
        try {
            c = act.getContentResolver().query(uri, null, null, null, null);
            if (c != null && c.moveToFirst()) {
                int idx = c.getColumnIndex(OpenableColumns.DISPLAY_NAME);
                if (idx >= 0) return c.getString(idx);
            }
        } catch (Exception ignored) {
        } finally {
            if (c != null) c.close();
        }
        return null;
    }

    private static void writeDone(String content) {
        try {
            File dir = pendingDir;
            Activity act = activity;
            if (dir == null && act != null) {
                List<File> dirs = candidateDirs(act);
                if (!dirs.isEmpty()) dir = dirs.get(0);
            }
            if (dir == null) return;
            //noinspection ResultOfMethodCallIgnored
            dir.mkdirs();
            FileWriter w = new FileWriter(new File(dir, PICK_DONE));
            w.write(content + "\n");
            w.close();
        } catch (Exception e) {
            Log.w(TAG, "writeDone failed", e);
        }
    }

    private static void shareLog(final Activity act, File dir) {
        final File log = new File(dir, "gen38-log.txt");
        act.runOnUiThread(new Runnable() {
            @Override public void run() {
                try {
                    if (!log.isFile()) {
                        Toast.makeText(act, "Ainda não há log para compartilhar.",
                            Toast.LENGTH_SHORT).show();
                        return;
                    }
                    Uri uri = Uri.parse(
                        "content://dev.gen38recomped.teste.logprovider/gen38-log.txt");
                    Intent intent = new Intent(Intent.ACTION_SEND);
                    intent.setType("text/plain");
                    intent.putExtra(Intent.EXTRA_STREAM, uri);
                    intent.putExtra(Intent.EXTRA_SUBJECT,
                        "Gen38Recomped teste - gen38-log.txt");
                    intent.addFlags(Intent.FLAG_GRANT_READ_URI_PERMISSION);
                    act.startActivity(Intent.createChooser(
                        intent, "Compartilhar log do Gen38Recomped"));
                } catch (Exception e) {
                    Log.w(TAG, "share log failed", e);
                    Toast.makeText(act, "Não consegui compartilhar o log.",
                        Toast.LENGTH_SHORT).show();
                }
            }
        });
    }
}
