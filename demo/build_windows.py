"""Build and test the Windows release in ../qa/<name>/, leaving the editor project intact.

    python -X utf8 -B demo/build_windows.py [build-name]

Requires the portable Godot 4.5.1 editor and its Windows x86_64 release template in
../Godot/ and ../Godot/templates/ respectively. Each invocation uses a fresh name.
"""

import argparse
import os
from pathlib import Path
import re
import shutil
import subprocess
from datetime import datetime


ROOT = Path(__file__).resolve().parents[1]
GODOT = ROOT.parent / "Godot" / "Godot_v4.5.1-stable_win64_console.exe"
TEMPLATE = ROOT.parent / "Godot" / "templates" / "windows_release_x86_64.exe"
ENTRY = "res://demo/demo.tscn"
PRESET = "Windows Desktop"

# Abandoned prototypes reference missing files or the removed ScreenTransition.
EXCLUDE = {
    ".git", ".godot", ".vscode", ".history", ".trash", "DOCUMENTS", "tests",
    # Keep unreferenced legacy music and the unused Rockbox theme out of the demo.
    "Assets/audio/Hear What They Say.mp3", "Assets/audio/Hear What They Say.mp3.import",
    "resources/theme/theme.tres", "resources/theme/Rockboxcond12.ttf",
    "resources/theme/Rockboxcond12.ttf.import",
    "ai_conversations", "export_presets.cfg", "Tilemap/Interiors.tres",
    "scenes/Levels/Contamination/ContaminationLevel.tscn",
    "scenes/ui/meta_menu.tscn", "scenes/ui/meta_menu.gd", "scenes/ui/meta_menu.gd.uid",
}


def ignore(directory, names):
    rel = Path(directory).relative_to(ROOT)
    return [
        name for name in names
        if name.startswith(".") or (rel / name).as_posix() in EXCLUDE
        or name.endswith((".py", ".pyc", ".ps1", ".zip", ".tsv"))
        or name == "__pycache__"
    ]


def prepare(stage):
    shutil.copytree(ROOT, stage, ignore=ignore)
    # Windows accepts incorrect casing on disk, but the exported PCK does not.
    files = [p.relative_to(stage).as_posix() for p in stage.rglob("*") if p.is_file()]
    paths = {p.casefold(): p for p in files}
    if len(paths) != len(files):
        raise RuntimeError("Case collision in resource paths")
    case_pattern = re.compile(r"""res://([^"'\r\n]+)(?=["'])""")
    for rel in files:
        file = stage / rel
        if file.suffix in {".tscn", ".tres", ".gd", ".gdshader"}:
            text = file.read_text(encoding="utf-8")
            updated = case_pattern.sub(lambda m: "res://" + paths.get(
                m[1].casefold(), m[1]), text)
            if updated != text:
                print("Corrected resource references:", rel, flush=True)
                file.write_text(updated, encoding="utf-8", newline="\n")

    # These textures are dynamically resolved by upgrade ID. Limit the import
    # size, leaving originals and their .import files in the checkout untouched.
    icons = stage / "Assets" / "Upgrades"
    for image in icons.glob("*.png"):
        meta = image.with_suffix(".png.import")
        data = meta.read_text(encoding="utf-8")
        data, count = re.subn(r"(?m)^process/size_limit=\d+$", "process/size_limit=256", data)
        if count != 1:
            raise RuntimeError(f"Unexpected import metadata: {meta}")
        meta.write_text(data, encoding="utf-8", newline="\n")

    project = stage / "project.godot"
    text = project.read_text(encoding="utf-8")
    text = re.sub(r"(?m)^run/main_scene=.*$", f'run/main_scene="{ENTRY}"', text)
    text = re.sub(r"(?m)^config/name=.*$", 'config/name="十分钟的水"\n'
                  'config/use_custom_user_dir=true\n'
                  'config/custom_user_dir_name="RingStudio/TenMinutesDemo"', text)
    text = text.replace("[internationalization]", '[internationalization]\nlocale/fallback="zh_CN"')
    # On a clean import the project's theme references fonts and textures
    # before they have been imported. Restore it for export and the actual game.
    project.write_text(re.sub(r"(?m)^theme/custom=.*$", "", text), encoding="utf-8", newline="\n")
    return text


def preset():
    return f'''[preset.0]
name="{PRESET}"
platform="Windows Desktop"
runnable=true
advanced_options=true
export_filter="all_resources"
include_filter="Data/*.json"
exclude_filter=""
export_path="../TenMinutes.exe"
script_export_mode=2

[preset.0.options]
custom_template/release="{TEMPLATE.as_posix()}"
debug/export_console_wrapper=0
binary_format/architecture="x86_64"
binary_format/embed_pck=true
texture_format/s3tc_bptc=true
texture_format/etc2_astc=false
codesign/enable=false
application/modify_resources=false
application/export_angle=2
application/export_d3d12=2
'''


def run(build, name, program, *args):
    log = build / (name + ".log")
    env = os.environ.copy()
    for key in ("APPDATA", "LOCALAPPDATA", "TEMP", "TMP"):
        directory = build / "profile" / key
        directory.mkdir(parents=True, exist_ok=True)
        env[key] = str(directory)
    print(f"{name} -> {log}", flush=True)
    # GUI-subsystem releases may not write to an inherited stdout handle.
    output = log if program == GODOT else build / (name + ".stdout")
    flags = [] if program == GODOT else ["--log-file", log.as_posix()]
    with output.open("wb") as stream:
        result = subprocess.run(
            [str(program), "--headless", *flags, *args], cwd=build, env=env,
            stdout=stream, stderr=subprocess.STDOUT, timeout=900 if program == GODOT else 90,
            creationflags=subprocess.CREATE_NO_WINDOW,
        )
    text = log.read_text(encoding="utf-8-sig", errors="replace") if log.exists() else ""
    if output != log:
        text += output.read_text(encoding="utf-8-sig", errors="replace")
    errors = [line for line in text.splitlines() if "ERROR:" in line]
    if result.returncode or errors:
        raise RuntimeError(f"{name} returned {result.returncode}, see {log}\n" +
                           ("\n".join(errors[:15]) or text[-1000:]))
    return text


def verify(build, exe):
    if not exe.is_file() or exe.stat().st_size <= TEMPLATE.stat().st_size or exe.with_suffix(".pck").exists():
        raise RuntimeError("Expected a standalone executable with embedded game data")
    # Launch the title screen from the release executable, outside the stage.
    run(build, "startup", exe, "--fixed-fps", "60", "--quit-after", "30")
    # A second invocation uses an external probe, never included in the game.
    # It checks the shipped FileAccess JSON plus runtime-resolved scenes, dialogue,
    # sound and every upgrade texture directly against the embedded pack.
    probe = build / "check_pack.gd"
    probe.write_text('''extends SceneTree

func _initialize() -> void:
    if ProjectSettings.get_setting("application/config/name") != "十分钟的水" or not OS.get_user_data_dir().replace("\\\\", "/").ends_with("/RingStudio/TenMinutesDemo"):
        push_error("Wrong demo project or user directory")
        quit(1)
        return
    if not JSON.parse_string(FileAccess.get_file_as_string("res://Data/GameData.json")) is Dictionary:
        push_error("GameData.json missing from PCK")
        quit(1)
        return
    for path in ["res://demo/demo.tscn", "res://demo/patrol.tscn", "res://demo/training.tscn",
            "res://demo/art/service_yard.png", "res://demo/art/dispatch_routes.png", "res://demo/research_ui.gd",
            "res://demo/art/ruins.png", "res://demo/minimap.gd", "res://demo/patrol_strike.gd",
            "res://demo/training/ironback.tscn",
            "res://scenes/game_object/needle_lancer/needle_lancer.tscn", "res://Assets/Character/needle_lancer.png",
            "res://scenes/game_object/creature_motion.gd", "res://DialogueData/WaterTest.dialogue",
            "res://scenes/ability/external_missile_ability/missile.tscn",
            "res://scenes/ability/external_missile_ability/wake.gd",
            "res://scenes/effects/ordnance_blast.gdshader", "res://scenes/effects/ordnance_fx.gd",
            "res://scenes/game_object/player/drift_trail.gd", "res://demo/mount.gd",
            "res://Dialogues/DialogueBalloon.tscn", "res://Assets/audio/impactGeneric_light_000.ogg"]:
        if load(path) == null:
            push_error("Missing resource " + path)
            quit(1)
            return
    for path in ["res://demo/art/chassis.png", "res://demo/art/turrets.png", "res://demo/art/ruins.png"]:
        var sheet = load(path)
        if sheet == null or not sheet.get_image().has_mipmaps():
            push_error("Vehicle atlas needs mipmaps " + path)
            quit(1)
            return
    var upgrades = root.get_node("AbilityUpgradeData")
    for entry in upgrades.entries:
        var icon = upgrades.get_icon(entry.id)
        if icon == null or icon.get_width() > 256 or icon.get_height() > 256:
            push_error("Upgrade icon failed " + entry.id)
            quit(1)
            return
    print("PACK_OK ", upgrades.entries.size(), " icons")
    quit(0)
''', encoding="utf-8", newline="\n")
    text = run(build, "verify", exe, "--script", probe.as_posix())
    if "PACK_OK" not in text:
        raise RuntimeError(f"Missing release self-test result in {build}")
    print(next(line for line in text.splitlines() if "PACK_OK" in line), flush=True)


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("name", nargs="?", default=datetime.now().strftime("demo-win-%Y%m%d-%H%M%S"))
    name = parser.parse_args().name
    if not re.fullmatch(r"[a-zA-Z0-9][a-zA-Z0-9_-]{0,63}", name):
        parser.error("Use a short build name containing letters, digits, - or _")
    for path in (GODOT, TEMPLATE, ROOT / "demo" / "demo.tscn"):
        if not path.is_file():
            parser.error(f"Required file missing: {path}")
    build = ROOT.parent / "qa" / name
    build.mkdir(parents=True, exist_ok=False)
    stage = build / "stage"
    exe = build / "TenMinutes.exe"
    print(f"Staging {stage}", flush=True)
    text = prepare(stage)
    run(build, "import", GODOT, "--path", stage.as_posix(), "--import")
    (stage / "project.godot").write_text(text, encoding="utf-8", newline="\n")
    (stage / "export_presets.cfg").write_text(preset(), encoding="utf-8", newline="\n")
    run(build, "export", GODOT, "--path", stage.as_posix(), "--export-release", PRESET, exe.as_posix())
    verify(build, exe)
    print(f"PASS  {exe}  {exe.stat().st_size / (1024**2):.1f} MiB")


if __name__ == "__main__":
    main()
