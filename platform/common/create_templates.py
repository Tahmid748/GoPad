"""Creates the projects that "New project" starts from.

Usage: create_templates.py <app folder> <output folder>

Mirrors create() in app/addons/gopad/project_manager/project_store.gd, which does the same on a
desktop. The addon itself is copied in when a project is first opened.
"""

import re
import shutil
import sys
from pathlib import Path

# (template name, project name, main scene, source scene)
TEMPLATES = [
    ("3D game", "3D game", "level", "templates/platformer_3d.tscn"),
    ("2D game", "2D game", "game", "templates/platformer_2d.tscn"),
    ("Island sample", "Island", "island", "templates/island.tscn"),
    ("Empty", "Empty", "", ""),
]

DISPLAY_SETTINGS = """
[display]

window/size/viewport_width=1180
window/size/viewport_height=820
window/stretch/mode="canvas_items"
window/stretch/aspect="expand"
window/handheld/orientation=4
"""

RENDERING_SETTINGS = """
[rendering]

renderer/rendering_method="mobile"
textures/vram_compression/import_etc2_astc=true
anti_aliasing/quality/msaa_3d=2
"""


def write(path: Path, text: str) -> None:
    path.parent.mkdir(parents=True, exist_ok=True)
    path.write_text(text, encoding="utf-8", newline="\n")


def input_section(project: str) -> str:
    start = project.index("\n[input]\n")
    following = re.search(r"(?m)^\[[a-z_0-9]+\]$", project[start + 9 :])
    end = start + 9 + following.start() if following else len(project)
    return project[start:end].rstrip() + "\n"


def references(text: str) -> list[str]:
    return re.findall(r"""res://([^"'\s]+)""", text)


def copy_with_dependencies(app: Path, target: Path, files: list[str]) -> None:
    seen = set()
    while files:
        name = files.pop()
        if name in seen or not (app / name).is_file():
            continue
        seen.add(name)
        (target / name).parent.mkdir(parents=True, exist_ok=True)
        for sidecar in (name, name + ".uid", name + ".import"):
            if (app / sidecar).is_file():
                shutil.copy(app / sidecar, target / sidecar)
        if name.endswith((".tscn", ".tres", ".gd")):
            files += references((app / name).read_text(encoding="utf-8"))


def main() -> None:
    app, output = Path(sys.argv[1]), Path(sys.argv[2])
    source = (app / "project.godot").read_text(encoding="utf-8")
    version = re.search(r'config/features=PackedStringArray\("([\d.]+)"', source).group(1)
    for template, title, main_scene, source_scene in TEMPLATES:
        target = output / template
        settings = f'config_version=5\n\n[application]\n\nconfig/name="{title}"\n'
        if main_scene:
            settings += f'run/main_scene="res://{main_scene}.tscn"\n'
        settings += f'config/features=PackedStringArray("{version}", "Mobile")\n'
        settings += DISPLAY_SETTINGS
        if main_scene:
            settings += input_section(source)
        settings += RENDERING_SETTINGS
        write(target / "project.godot", settings)
        write(target / ".gitignore", ".godot/\n")
        if not main_scene:
            continue
        scene = (app / source_scene).read_text(encoding="utf-8")
        write(target / f"{main_scene}.tscn", scene)
        is_2d = template == "2D game"
        objects = [
            f"objects/{f.name}"
            for f in (app / "objects").glob("*.tscn")
            if f.name.endswith("_2d.tscn") == is_2d
        ]
        copy_with_dependencies(app, target, references(scene) + objects)


if __name__ == "__main__":
    main()
