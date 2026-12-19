"""Build the Windows playtest zip in build/.

    python tools/playtest/build.py [path to the Godot console exe]

Packs the game next to a renamed copy of the Godot program, which runs a .pck with the same
name. That needs no export templates, but makes a bigger zip than a real Windows export.
"""
import re
import shutil
import subprocess
import sys
import tempfile
import zipfile
from pathlib import Path

ROOT = Path(__file__).resolve().parents[2]
GODOT = Path(sys.argv[1]) if len(sys.argv) > 1 else Path(
    "C:/Users/antho/Documents/Godot_v4.7.2-stable_win64.exe/Godot_v4.7.2-stable_win64_console.exe")
LICENSE_SCRIPT = '''extends SceneTree
func _initialize() -> void:
	var f := FileAccess.open(OS.get_cmdline_user_args()[0], FileAccess.WRITE)
	f.store_string("This game uses Godot Engine (https://godotengine.org/license).\\n\\n" + Engine.get_license_text())
	f.close()
	quit()
'''


def godot(*args):
    r = subprocess.run([str(GODOT), "--headless", "--path", str(ROOT / "game"), *args],
                       capture_output=True, text=True, encoding="utf-8", errors="replace", timeout=300)
    if r.returncode != 0:
        sys.exit(r.stdout + r.stderr)


def main():
    version = re.search(r'config/version="(.+?)"', (ROOT / "game/project.godot").read_text(encoding="utf-8"))[1]
    name = f"BeeDefense-playtest-{version}"
    build = ROOT / "build"
    build.mkdir(exist_ok=True)
    zip_path = build / f"{name}.zip"
    with tempfile.TemporaryDirectory() as tmp:
        out = Path(tmp) / name
        out.mkdir()
        godot("--import")
        godot("--export-pack", "Windows Playtest", str(out / "BeeDefense.pck"))
        if not (out / "BeeDefense.pck").exists():
            sys.exit("Godot did not write the .pck")
        script = Path(tmp) / "license.gd"
        script.write_text(LICENSE_SCRIPT, encoding="utf-8")
        godot("--script", str(script), "--", (out / "GODOT_LICENSE.txt").as_posix())
        shutil.copy(GODOT.with_name(GODOT.name.replace("_console", "")), out / "BeeDefense.exe")
        shutil.copy(ROOT / "tools/playtest/README.txt", out / "README.txt")
        with zipfile.ZipFile(zip_path, "w", zipfile.ZIP_DEFLATED) as z:
            for f in sorted(out.iterdir()):
                z.write(f, f"{name}/{f.name}")
    print(f"{zip_path} ({zip_path.stat().st_size / 1e6:.0f} MB)")


if __name__ == "__main__":
    main()
