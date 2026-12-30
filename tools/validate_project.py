#!/usr/bin/env python3
"""Static validator for APEX 24.  Exit code 0 means every check passed.

Usage: python tools/validate_project.py [--godot PATH_TO_GODOT]
With --godot (or GODOT_BIN set) the engine also imports the project and reports script errors.
"""
import argparse
import os
import re
import subprocess
import sys

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
SKIP_DIRS = {".git", ".godot", "build", "__pycache__"}
errors = []


def rel(path):
    return os.path.relpath(path, ROOT).replace(os.sep, "/")


def files(*extensions):
    for base, dirs, names in os.walk(ROOT):
        dirs[:] = [d for d in dirs if d not in SKIP_DIRS]
        for name in names:
            if name.endswith(extensions):
                yield os.path.join(base, name)


def read(path):
    with open(path, encoding="utf-8") as handle:
        return handle.read()


def strip_code(text, comment):
    """Removes string literals and comments so brackets can be counted."""
    pattern = r'"""[\s\S]*?"""|"(?:\\.|[^"\\\n])*"|\'(?:\\.|[^\'\\\n])*\'|' + comment
    return re.sub(pattern, lambda m: '""' if m.group(0)[0] in "\"'" else "", text)


def check_balance(path, code):
    stack = []
    pairs = {")": "(", "]": "[", "}": "{"}
    line = 1
    for char in code:
        if char == "\n":
            line += 1
        elif char in "([{":
            stack.append((char, line))
        elif char in pairs:
            if not stack or stack[-1][0] != pairs[char]:
                errors.append(f"{rel(path)}:{line}: unmatched '{char}'")
                return
            stack.pop()
    if stack:
        errors.append(f"{rel(path)}:{stack[-1][1]}: unclosed '{stack[-1][0]}'")


def check_res_paths():
    count = 0
    for path in files(".tscn", ".gd", ".godot", ".cfg", ".gdshader", ".tres"):
        for match in re.finditer(r'res://([A-Za-z0-9_\-./]*)', read(path)):
            target = match.group(1)
            if not target or target.endswith("/"):
                continue
            count += 1
            if not os.path.exists(os.path.join(ROOT, target)):
                errors.append(f"{rel(path)}: missing resource res://{target}")
    return count


def check_gdscript():
    count = 0
    for path in files(".gd"):
        count += 1
        text = read(path)
        if re.search(r"\b(TODO|FIXME|XXX)\b", text):
            errors.append(f"{rel(path)}: placeholder comment found")
        code = strip_code(text, r"#[^\n]*")
        check_balance(path, code)
        lines = code.split("\n")
        for number, line in enumerate(lines, 1):
            indent = line[: len(line) - len(line.lstrip())]
            if " " in indent and "\t" in indent:
                errors.append(f"{rel(path)}:{number}: mixed tabs and spaces")
            if line.strip() == "pass":
                errors.append(f"{rel(path)}:{number}: 'pass' stub")
    return count


def check_shaders():
    count = 0
    for path in files(".gdshader"):
        count += 1
        code = strip_code(read(path), r"//[^\n]*|/\*[\s\S]*?\*/")
        check_balance(path, code)
        kind = re.match(r"\s*shader_type\s+(spatial|canvas_item|particles|sky|fog)\s*;", code)
        if not kind:
            errors.append(f"{rel(path)}: missing or invalid shader_type")
            continue
        entry = {"spatial": "fragment", "canvas_item": "fragment", "sky": "sky"}.get(kind.group(1))
        if entry and not re.search(r"\bvoid\s+%s\s*\(" % entry, code):
            errors.append(f"{rel(path)}: missing {entry}() function")
    return count


def check_content():
    roster = read(os.path.join(ROOT, "data", "roster_data.gd"))
    teams = re.findall(r'\{"id": "(\w+)", "name"', roster)
    drivers = re.findall(r'\{"number": (\d+), "name": "([^"]+)", "team": "(\w+)"', roster)
    if len(set(teams)) != 12:
        errors.append(f"expected 12 teams, found {len(set(teams))}")
    if len(drivers) != 24:
        errors.append(f"expected 24 drivers, found {len(drivers)}")
    for field, label in ((0, "number"), (1, "name")):
        if len({d[field] for d in drivers}) != len(drivers):
            errors.append(f"duplicate driver {label}")
    for team in teams:
        seats = sum(1 for d in drivers if d[2] == team)
        if seats != 2:
            errors.append(f"team {team} has {seats} drivers")
    for _, name, team in drivers:
        if team not in teams:
            errors.append(f"driver {name} references unknown team {team}")
    tracks = read(os.path.join(ROOT, "data", "tracks_data.gd"))
    ids = re.findall(r'\{"id": "(\w+)", "name": "[^"]+", "biome"', tracks)
    if len(set(ids)) != 10:
        errors.append(f"expected 10 tracks, found {len(set(ids))}")
    circuits = read(os.path.join(ROOT, "data", "circuits.gd"))
    for track_id in ids:
        if f'"{track_id}": [' not in circuits:
            errors.append(f"data/circuits.gd has no centreline for {track_id}")
    for field in ("laps_real", "lap_time"):
        if tracks.count(f'"{field}"') < len(ids):
            errors.append(f"every track needs {field}")
    keys = set(re.findall(r'^\t"(\w+)": \[', read(os.path.join(ROOT, "data", "localization.gd")), re.M))
    for path in files(".gd"):
        for key in re.findall(r'Loc\.t\("(\w+)"\)', read(path)):
            if key not in keys:
                errors.append(f"{rel(path)}: missing localization key '{key}'")
    return len(set(teams)), len(drivers), len(ids)


def check_yaml():
    path = os.path.join(ROOT, ".github", "workflows", "release.yml")
    if not os.path.exists(path):
        errors.append("release.yml is missing")
        return "missing"
    text = read(path)
    if "\t" in text:
        errors.append("release.yml contains tabs")
    try:
        import yaml
    except ImportError:
        for needle in ("on:", "jobs:", "runs-on:", "steps:", '"v*"'):
            if needle not in text:
                errors.append(f"release.yml lacks {needle}")
        return "basic check only (pip install pyyaml for a full parse)"
    try:
        data = yaml.safe_load(text)
    except yaml.YAMLError as exc:
        errors.append(f"release.yml does not parse: {exc}")
        return "failed"
    # PyYAML reads the key "on" as boolean True.
    trigger = data.get("on", data.get(True))
    if not trigger or "v*" not in trigger["push"]["tags"] or not data.get("jobs"):
        errors.append("release.yml must run jobs on v* tags")
    return "parsed"


def check_engine(godot):
    result = subprocess.run([godot, "--headless", "--path", ROOT, "--import"],
                            capture_output=True, text=True, errors="replace", timeout=600)
    # Script errors only; the headless dummy renderer prints unrelated shader noise.
    bad = [line for line in result.stdout.splitlines() + result.stderr.splitlines() if "SCRIPT ERROR" in line]
    errors.extend(bad)
    return "clean" if not bad else f"{len(bad)} script error(s)"


def main():
    parser = argparse.ArgumentParser()
    parser.add_argument("--godot", default=os.environ.get("GODOT_BIN", ""))
    args = parser.parse_args()
    print(f"res:// references : {check_res_paths()}")
    print(f"GDScript files    : {check_gdscript()}")
    print(f"shader files      : {check_shaders()}")
    print("teams/drivers/tracks: %d/%d/%d" % check_content())
    print(f"release.yml       : {check_yaml()}")
    if args.godot:
        print(f"engine import     : {check_engine(args.godot)}")
    for error in errors:
        print("ERROR:", error)
    print(f"{len(errors)} error(s)")
    return 1 if errors else 0


if __name__ == "__main__":
    sys.exit(main())
