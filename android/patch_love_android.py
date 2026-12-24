#!/usr/bin/env python3
"""Aplica o Gen3.8Recomped (teste) sobre um clone do love-android 11.x.

Uso: patch_love_android.py <dir-love-android> <dir-android-do-repo>

- gradle.properties: nome/pacote/versão do nosso app de teste.
- Copia a ponte SAF (PickerBridge/LogProvider) para o app.
- GameActivity: inicia a ponte e repassa onActivityResult.
- AndroidManifest: registra o provider do log.
- proguard: mantém as classes da ponte.
Sem ROM nem assets do jogo: o jogador importa a própria cópia.
"""
import pathlib
import shutil
import sys

love = pathlib.Path(sys.argv[1])
ours = pathlib.Path(sys.argv[2])


def patch(path, old, new, required=True):
    text = path.read_text()
    if old not in text:
        if required:
            raise SystemExit(f"PATCH FALHOU em {path}: não achei {old!r}")
        print(f"aviso: {old!r} não encontrado em {path} (opcional)")
        return
    path.write_text(text.replace(old, new, 1))
    print(f"patch ok: {path.name}")


# --- gradle.properties: identidade do app ---
props = love / "gradle.properties"
text = props.read_text()
lines = []
for line in text.splitlines():
    if line.startswith("app.name_byte_array=") or line.startswith("#app.name="):
        continue
    if line.startswith("app.application_id="):
        line = "app.application_id=dev.gen38recomped.teste"
    elif line.startswith("app.version_code="):
        line = "app.version_code=1"
    elif line.startswith("app.version_name="):
        line = "app.version_name=0.1"
    lines.append(line)
lines.insert(0, "app.name=Gen38Recomped Teste")
props.write_text("\n".join(lines) + "\n")
print("gradle.properties ok")

# --- ponte Java ---
# GameActivity fica no modulo :love; a ponte precisa ficar no mesmo
# modulo, senao o javac do :love nao enxerga a classe (app depende de love).
dest = love / "love/src/main/java/dev/gen38recomped/teste"
dest.mkdir(parents=True, exist_ok=True)
for name in ("PickerBridge.java", "LogProvider.java"):
    shutil.copyfile(ours / name, dest / name)
    print(f"copiado {name}")

# --- GameActivity: init + onActivityResult ---
ga = love / "love/src/main/java/org/love2d/android/GameActivity.java"
patch(
    ga,
    "        super.onCreate(savedInstanceState);",
    "        super.onCreate(savedInstanceState);\n"
    "        dev.gen38recomped.teste.PickerBridge.init(this);",
)
text = ga.read_text()
method = """
    @Override
    protected void onActivityResult(int requestCode, int resultCode,
                                    Intent data) {
        if (dev.gen38recomped.teste.PickerBridge.onActivityResult(
                this, requestCode, resultCode, data)) {
            return;
        }
        super.onActivityResult(requestCode, resultCode, data);
    }
}
"""
assert text.rstrip().endswith("}")
ga.write_text(text.rstrip()[: -len("}")] + method)
print("GameActivity onActivityResult ok")

# --- Manifest: provider do log ---
manifest = love / "app/src/main/AndroidManifest.xml"
patch(
    manifest,
    "  </application>",
    """    <provider
        android:name="dev.gen38recomped.teste.LogProvider"
        android:authorities="dev.gen38recomped.teste.logprovider"
        android:exported="false"
        android:grantUriPermissions="true" />
  </application>""",
)

# --- ProGuard: manter a ponte ---
proguard = love / "app/proguard-rules.pro"
with proguard.open("a") as f:
    f.write("\n-keep class dev.gen38recomped.teste.** { *; }\n")
print("proguard ok")
print("patch_love_android: tudo aplicado")
