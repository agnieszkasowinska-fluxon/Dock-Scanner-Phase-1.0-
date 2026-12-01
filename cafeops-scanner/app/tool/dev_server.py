"""Starts tool/dev.sh's dev server without bash (used by the preview pane's
launch config, which can't execute shell scripts in Documents)."""
import os
import sys

app = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
os.chdir(app)
os.environ["PATH"] = "/opt/homebrew/bin:" + os.environ.get("PATH", "")
port = os.environ.get("PORT", "5180")
print(f"Emulator: http://127.0.0.1:{port}/emulator.html", flush=True)
args = ["flutter", "run", "-d", "web-server", "--web-hostname", "127.0.0.1", "--web-port", port,
        "--dart-define=DOCK_SIM=true", "--dart-define=DOCK_BUILD=dev",
        "--pid-file", "/tmp/dock-scanner-dev.pid"]
os.execvp("flutter", args + sys.argv[1:])
