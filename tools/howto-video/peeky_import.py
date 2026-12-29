#!/usr/bin/env python3
"""Puts a how-to video into Peeky Code Doc, so it plays there and the Edit chat can change it.

usage: python3 peeky_import.py STORYBOARD.json [--projects-dir DIR] [--pipeline-dir DIR]

It builds the video from the storyboard with howto_video.py (the same video the tool always makes) and creates a
Peeky project folder next to the other documentaries:

  documentary.mp4   the narrated video, the file Peeky plays
  script.json       the title and one scene per storyboard part (so Peeky's Ask has chapters)
  timeline.json     where each scene plays, written by howto_video.py
  storyboard.json   the storyboard, with the screenshots folder as an absolute path
  howto.json        the marker that tells the Edit chat this film is built from a storyboard

howto_video.py is also copied into the pipeline folder (~/code-documentary), because the Edit chat re-runs it from
there after every change.
"""
import argparse
import json
import os
import shutil
import subprocess
import sys
from datetime import datetime
from pathlib import Path


def main(argv):
    ap = argparse.ArgumentParser()
    ap.add_argument("storyboard")
    ap.add_argument("--projects-dir", default="~/code-documentary/projects")
    ap.add_argument("--pipeline-dir", default="~/code-documentary")
    args = ap.parse_args(argv)

    here = Path(__file__).resolve().parent
    pipeline = Path(args.pipeline_dir).expanduser()
    projects = Path(args.projects_dir).expanduser()
    python = pipeline / ".venv" / "bin" / "python"
    if not python.exists():
        sys.exit(f"The Code Doc pipeline is not set up at {pipeline} (no .venv). Run tools/code-documentary/setup.sh first.")

    sb = json.loads(Path(args.storyboard).read_text())
    name = sb["name"]
    sb["assets_dir"] = str(Path(sb["assets_dir"]).expanduser())
    if not Path(sb["assets_dir"]).is_dir():
        sys.exit(f"The screenshots folder {sb['assets_dir']} does not exist.")

    shutil.copy2(here / "howto_video.py", pipeline / "howto_video.py")

    stamp = datetime.now().strftime("%Y%m%d-%H%M%S")
    project = projects / f"howto-{name}-{stamp}"
    project.mkdir(parents=True)
    (project / "storyboard.json").write_text(json.dumps(sb, indent=2))

    env = dict(os.environ, PYTHONUNBUFFERED="1", PATH="/opt/homebrew/bin:/usr/local/bin:" + os.environ.get("PATH", "/usr/bin:/bin"))
    work = project / "work"
    subprocess.run([str(python), str(pipeline / "howto_video.py"), str(project / "storyboard.json"),
                    "--out-dir", str(project), "--work-dir", str(work)], cwd=pipeline, env=env, check=True)

    shutil.move(str(project / f"{name}-narrated.mp4"), str(project / "documentary.mp4"))
    (project / f"{name}.mp4").unlink(missing_ok=True)
    shutil.rmtree(work, ignore_errors=True)

    scenes = [{"id": "title", "kind": "title", "heading": sb["title"]["caption"], "narration": sb["title"]["spoken"]}]
    for i, step in enumerate(sb["steps"], 1):
        scenes.append({"id": f"step{i}", "kind": "step", "heading": step["caption"], "narration": step["spoken"]})
    scenes.append({"id": "end", "kind": "end", "heading": sb["end"]["headline"], "narration": sb["end"]["spoken"]})
    (project / "script.json").write_text(json.dumps({"title": sb["title"]["caption"], "subtitle": sb["title"].get("subtitle", ""), "scenes": scenes}, indent=2))
    (project / "howto.json").write_text(json.dumps({"kind": "howto", "storyboard": "storyboard.json", "name": name}, indent=2))

    print(f"OUTPUT {project / 'documentary.mp4'}")
    print(f"Project: {project}")


if __name__ == "__main__":
    main(sys.argv[1:])
