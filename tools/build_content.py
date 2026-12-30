#!/usr/bin/env python3
"""Merge per-module content sources into the app's content packs.

Source layout (one file per module, written and reviewed independently):
    content_src/<pack>/<NN>_<module>.json
    { "lessons": [ ... ], "questions": [ ... ] }

Output:
    assets/data/lessons_<pack>.json
    assets/data/questions_<pack>.json

Usage: python3 tools/build_content.py tr [de ...]
Files are merged in filename order. Lesson "order" is renumbered globally.
"""
import json
import sys
from pathlib import Path

import build_extra
import build_signs

ROOT = Path(__file__).resolve().parent.parent


def build(pack: str) -> None:
    src = ROOT / "content_src" / pack
    files = sorted(src.glob("*.json"))
    if not files:
        raise SystemExit(f"no source files in {src}")
    lessons, questions = [], []
    for f in files:
        data = json.loads(f.read_text(encoding="utf-8"))
        lessons.extend(data.get("lessons", []))
        questions.extend(data.get("questions", []))
    for i, lesson in enumerate(lessons, start=1):
        lesson["order"] = i
    questions.extend(build_extra.questions(pack, lessons))
    signs = build_signs.build(pack)
    questions.extend(build_signs.questions(pack, lessons))
    out = ROOT / "assets" / "data"
    (out / f"lessons_{pack}.json").write_text(json.dumps(lessons, ensure_ascii=False, indent=1) + "\n", encoding="utf-8")
    (out / f"questions_{pack}.json").write_text(json.dumps(questions, ensure_ascii=False, indent=1) + "\n", encoding="utf-8")
    print(f"{pack}: {len(files)} modules, {len(lessons)} lessons, {len(questions)} questions, {signs} signs")


if __name__ == "__main__":
    for p in sys.argv[1:] or []:
        build(p)
