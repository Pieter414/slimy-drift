"""Stage real offline room timelines for tools/capture_crew.gd, without modifying server sources."""
from pathlib import Path
import json
import subprocess


def main():
    repo = Path(__file__).resolve().parent.parent
    overlay = repo / "build" / "crew8" / "overlay.json"
    overlay.parent.mkdir(parents=True, exist_ok=True)
    target = repo / "server" / "capture_crew_test.go"
    helper = Path(__file__).with_name(target.name).resolve()
    overlay.write_text(json.dumps({"Replace": {str(target): str(helper)}}), encoding="utf-8")
    subprocess.run(
        ["go", "test", "-overlay", str(overlay), "-count=1", "-run", "^TestCaptureCrew$", "."],
        cwd=target.parent,
        check=True,
    )


if __name__ == "__main__":
    main()
