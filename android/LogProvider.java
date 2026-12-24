package dev.gen38recomped.teste;

import android.content.ContentProvider;
import android.content.ContentValues;
import android.database.Cursor;
import android.net.Uri;
import android.os.ParcelFileDescriptor;

import java.io.File;
import java.io.FileNotFoundException;

/**
 * Serve apenas o gen38-log.txt do save do jogo para a folha de
 * compartilhamento do Android (botão "Compartilhar log" no app).
 */
public final class LogProvider extends ContentProvider {
    @Override public boolean onCreate() { return true; }

    @Override
    public ParcelFileDescriptor openFile(Uri uri, String mode)
            throws FileNotFoundException {
        if (getContext() == null) throw new FileNotFoundException("sem contexto");
        // candidateDirs só usa getFilesDir/getExternalFilesDir; um
        // Activity "de mentira" não serve, então buscamos pelos
        // caminhos a partir do contexto do provider.
        File internal = getContext().getFilesDir();
        File external = getContext().getExternalFilesDir(null);
        String identity = "gen38recomped-teste";
        File[] bases = new File[] {
            internal == null ? null : new File(internal, "save/" + identity),
            internal == null ? null : new File(internal, identity),
            external == null ? null : new File(external, "save/" + identity),
            external == null ? null : new File(external, identity),
        };
        for (File base : bases) {
            if (base == null) continue;
            File log = new File(base, "gen38-log.txt");
            if (log.isFile()) {
                return ParcelFileDescriptor.open(
                    log, ParcelFileDescriptor.MODE_READ_ONLY);
            }
        }
        throw new FileNotFoundException("gen38-log.txt não encontrado");
    }

    @Override public String getType(Uri uri) { return "text/plain"; }
    @Override public Cursor query(Uri uri, String[] p, String s,
                                  String[] a, String o) { return null; }
    @Override public Uri insert(Uri uri, ContentValues v) { return null; }
    @Override public int delete(Uri uri, String s, String[] a) { return 0; }
    @Override public int update(Uri uri, ContentValues v, String s,
                                String[] a) { return 0; }
}
