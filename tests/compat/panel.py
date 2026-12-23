#!/usr/bin/python3
"""Run the real panel on a headless desktop with the installed Omarchy shell."""
import os
import re
import shutil
import subprocess
import sys
import tempfile
import time
from pathlib import Path

HERE = Path(__file__).resolve().parent
ROOT = HERE.parents[1]
OMARCHY = Path(os.environ.get("OMARCHY_PATH", "/usr/share/omarchy"))
SCREENS = 7
# Any script error counts, as does any warning that points at our own files.
ERRORS = re.compile(r"COMPAT_FAIL|TypeError|ReferenceError|SyntaxError|/plugin/[\w/]+\.qml")
NOISE = re.compile(r"outside of the config folder")


def failures(log: str) -> list[str]:
    lines = [re.sub(r"\x1b\[[0-9;]*m", "", line).strip() for line in log.splitlines()]
    found = [line for line in lines if ERRORS.search(line) and not NOISE.search(line)]
    if not any("COMPAT_DONE" in line for line in lines):
        found.append("The panel did not finish its tour.")
    return list(dict.fromkeys(found))


def theme(home: Path, env: dict) -> None:
    current = home / ".local/state/omarchy/current"
    (current / "next-theme").mkdir(parents=True)
    shutil.copy(OMARCHY / "themes/tokyo-night/colors.toml", current / "next-theme")
    subprocess.run([OMARCHY / "bin/omarchy-theme-set-templates"], env=env, check=True)
    (current / "next-theme").rename(current / "theme")


def main() -> int:
    shots = Path(sys.argv[1] if len(sys.argv) > 1 else "compat-screens").resolve()
    shutil.rmtree(shots, ignore_errors=True)
    shots.mkdir(parents=True)
    with tempfile.TemporaryDirectory() as tmp:
        base = Path(tmp)
        runtime, home, config, plugin = (base / name for name in ("run", "home", "config", "plugin"))
        for path in (runtime, home, config, plugin):
            path.mkdir(mode=0o700)
        env = {
            **os.environ, "HOME": str(home), "XDG_RUNTIME_DIR": str(runtime), "OMARCHY_PATH": str(OMARCHY),
            "PATH": f"{OMARCHY / 'bin'}:{os.environ['PATH']}", "LC_ALL": "C.UTF-8",
            "WLR_BACKENDS": "headless", "WLR_RENDERER": "pixman", "WLR_LIBINPUT_NO_DEVICES": "1",
        }
        theme(home, env)
        for item in (OMARCHY / "shell").iterdir():
            if item.name != "shell.qml":
                (config / item.name).symlink_to(item)
        shutil.copy(HERE / "shell.qml", config)
        for item in [*ROOT.glob("*.qml"), ROOT / "Model.js", ROOT / "setup.sh", HERE / "connect.py"]:
            shutil.copy(item, plugin)
        shutil.copytree(ROOT / "i18n", plugin / "i18n")

        (base / "sway").write_text("xwayland disable\noutput HEADLESS-1 resolution 1280x720\n")
        with (shots / "sway.log").open("w") as log:
            sway = subprocess.Popen(["dbus-run-session", "sway", "-c", base / "sway"], env=env, stdout=log, stderr=log)
        try:
            deadline = time.monotonic() + 15
            while not (sockets := [p for p in runtime.glob("wayland-*") if p.suffix != ".lock"]):
                if time.monotonic() > deadline or sway.poll() is not None:
                    print("FAIL headless desktop did not start\n" + (shots / "sway.log").read_text()[-3000:])
                    return 1
                time.sleep(0.1)
            env |= {"WAYLAND_DISPLAY": sockets[0].name, "QT_QPA_PLATFORM": "wayland",
                    "QT_QUICK_BACKEND": "software", "PLUGIN_URL": plugin.as_uri(), "SHOTS": str(shots)}
            try:
                result = subprocess.run(
                    ["dbus-run-session", "quickshell", "-p", config], env=env, timeout=60,
                    stdout=subprocess.PIPE, stderr=subprocess.STDOUT, text=True)
                log_text = result.stdout
            except subprocess.TimeoutExpired as error:
                log_text = (error.stdout or b"").decode(errors="replace")
        finally:
            sway.terminate()
            sway.wait(10)
    (shots / "panel.log").write_text(log_text)
    problems = failures(log_text)
    pictures = sorted(shots.glob("*.png"))
    if len(pictures) != SCREENS or len({p.read_bytes() for p in pictures}) != SCREENS:
        problems.append(f"Expected {SCREENS} screens that all differ. Some are missing or identical.")
    for problem in problems[:40]:
        print("FAIL", problem)
    if not problems:
        print(f"ok panel: {SCREENS} screens, no errors")
    return 1 if problems else 0


if __name__ == "__main__":
    sys.exit(main())
