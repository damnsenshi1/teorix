#!/usr/bin/env python3
"""Validate TeoriX content packs against docs/CONTENT_SPEC.md (v2).

Usage:
    python3 tools/validate_content.py                 # all packs, report
    python3 tools/validate_content.py tr de           # selected packs
    python3 tools/validate_content.py --strict tr     # exit 1 on any error

Checks only what can be measured automatically. Factual accuracy is
reviewed by humans (see spec section 6).
"""
from __future__ import annotations

import collections
import json
import re
import sys
from pathlib import Path

ROOT = Path(__file__).resolve().parent.parent
DATA = ROOT / "assets" / "data"
PACKS = ["tr", "nl", "de", "en_gb", "en_us_ca"]

# Filler question stems that the spec forbids (template questions).
BANNED_STEMS = [
    r"konusunda aşağıdakilerden hangisi doğrudur",
    r"konusunda aşağıdakilerden hangisi yanlıştır",
    r"which of the following is (correct|true) about",
    r"welke van de volgende .* is juist over",
    r"welche aussage .* ist richtig zu",
]
# Obviously absurd distractors the spec forbids.
# Question text that points at a picture must carry a valid visual_key.
IMAGE_REFERENCES = [
    r"görseldeki", r"şekildeki", r"resimdeki", r"levhadan sonra",
    r"\bthis sign\b", r"\bshown\b", r"dieses (verkehrs)?zeichen", r"\bdit bord\b", r"afgebeeld",
]
BANNED_DISTRACTORS = [
    r"kurallar göz ardı edilebilir",
    r"yalnız yeni sürücüler için bağlayıcı",
    r"rules can be ignored",
    r"regels mogen genegeerd",
    r"regeln (können|dürfen) ignoriert",
]


def load(name: str):
    path = DATA / name
    if not path.exists():
        return None
    return json.loads(path.read_text(encoding="utf-8"))


def check_pack(pack: str) -> tuple[list[str], list[str], dict]:
    errors: list[str] = []
    warnings: list[str] = []
    lessons = load(f"lessons_{pack}.json") or []
    questions = load(f"questions_{pack}.json") or []
    lesson_ids = {l.get("id") for l in lessons}
    signs = load(f"traffic_signs_{pack}.json") or []
    sign_ids = {s.get("id") for s in signs}

    # ---- lessons
    seen_sentences: dict[str, str] = {}
    for l in lessons:
        lid = l.get("id", "?")
        secs = l.get("sections") or []
        if len(secs) < 2:
            errors.append(f"lesson {lid}: needs >= 2 sections")
        for s in secs:
            body = (s.get("body") or "").strip()
            if len(body) < 120:
                errors.append(f"lesson {lid}: section '{s.get('heading','')}' body < 120 chars")
            for sent in re.split(r"(?<=[.!?])\s+", body):
                sent = sent.strip()
                if len(sent) < 60:
                    continue
                key = sent.lower()
                if key in seen_sentences and seen_sentences[key] != lid:
                    warnings.append(f"lesson {lid}: sentence repeated from {seen_sentences[key]}: '{sent[:70]}…'")
                seen_sentences.setdefault(key, lid)
        if not l.get("sources"):
            errors.append(f"lesson {lid}: 'sources' is empty")

    # ---- questions
    ids = collections.Counter(q.get("id") for q in questions)
    for qid, n in ids.items():
        if n > 1:
            errors.append(f"question id duplicated: {qid} x{n}")
    # Levha soruları aynı cümleyle başka levhayı sorar; resmiyle birlikte tek olmalıdır.
    texts = collections.Counter(((q.get("text") or "").strip().lower(), q.get("visual_key") if "levha" in (q.get("tags") or []) else None) for q in questions)
    for (t, _), n in texts.items():
        if n > 1 and t:
            errors.append(f"question text duplicated x{n}: '{t[:70]}…'")

    longest_is_correct = 0
    correct_pos = collections.Counter()
    for q in questions:
        qid = q.get("id", "?")
        opts = q.get("options") or []
        ci = q.get("correct_index")
        if not 3 <= len(opts) <= 4:
            errors.append(f"{qid}: needs 3-4 options (has {len(opts)})")
        if len(set(o.strip().lower() for o in opts)) != len(opts):
            errors.append(f"{qid}: duplicate options")
        if not isinstance(ci, int) or not 0 <= ci < len(opts):
            errors.append(f"{qid}: correct_index out of range")
            continue
        correct_pos[ci] += 1
        if q.get("lesson_id") not in lesson_ids:
            errors.append(f"{qid}: lesson_id '{q.get('lesson_id')}' not found")
        notes = q.get("option_notes") or []
        if len(notes) != len(opts):
            errors.append(f"{qid}: option_notes must match options ({len(notes)} vs {len(opts)})")
        elif any(len((n or "").strip()) < 25 for n in notes):
            errors.append(f"{qid}: every option note needs >= 25 chars")
        for field in ("rule", "tip", "source"):
            if not (q.get(field) or "").strip():
                errors.append(f"{qid}: '{field}' is empty")
        text = (q.get("text") or "").lower()
        if any(re.search(p, text) for p in BANNED_STEMS):
            errors.append(f"{qid}: template question stem is not allowed")
        for o in opts:
            if any(re.search(p, o.lower()) for p in BANNED_DISTRACTORS):
                errors.append(f"{qid}: absurd distractor '{o[:50]}'")
        vk = q.get("visual_key")
        if vk and vk not in sign_ids:
            errors.append(f"{qid}: visual_key '{vk}' is not a known sign")
        if not vk and any(re.search(p, text) for p in IMAGE_REFERENCES):
            errors.append(f"{qid}: text refers to a picture but visual_key is missing")
        expl = (q.get("explanation") or "").strip()
        if expl and opts[ci].strip() and opts[ci].strip() in expl and len(opts[ci]) > 30:
            warnings.append(f"{qid}: explanation repeats the correct option verbatim")
        lens = [len(o) for o in opts]
        if lens and lens[ci] == max(lens) and lens.count(max(lens)) == 1:
            longest_is_correct += 1
        if pack == "de":
            pp = q.get("penalty_points")
            if not isinstance(pp, int) or not 2 <= pp <= 5:
                errors.append(f"{qid}: penalty_points must be 2-5 for de")

    total = len(questions)
    if total:
        share = longest_is_correct / total
        if share > 0.40:
            errors.append(f"longest option is the correct one in {share:.0%} of questions (max 40%)")
        for pos, n in correct_pos.items():
            if n / total > 0.40:
                errors.append(f"correct answer position {pos} used in {n/total:.0%} of questions (max 40%)")

    per_lesson = collections.Counter(q.get("lesson_id") for q in questions if "levha" not in (q.get("tags") or []))
    for lid in lesson_ids:
        n = per_lesson.get(lid, 0)
        if n < 4:
            warnings.append(f"lesson {lid}: has {n} questions (target at least 4)")

    stats = {"lessons": len(lessons), "questions": total}
    return errors, warnings, stats


def main(argv: list[str]) -> int:
    strict = "--strict" in argv
    packs = [a for a in argv if not a.startswith("--")] or PACKS
    failed = False
    for pack in packs:
        errors, warnings, stats = check_pack(pack)
        status = "OK" if not errors else "FAIL"
        print(f"== {pack}: {status}  lessons={stats['lessons']} questions={stats['questions']} "
              f"errors={len(errors)} warnings={len(warnings)}")
        for e in errors[:40]:
            print(f"   ERROR   {e}")
        if len(errors) > 40:
            print(f"   … {len(errors) - 40} more errors")
        for w in warnings[:10]:
            print(f"   warn    {w}")
        if len(warnings) > 10:
            print(f"   … {len(warnings) - 10} more warnings")
        failed |= bool(errors)
    return 1 if (strict and failed) else 0


if __name__ == "__main__":
    sys.exit(main(sys.argv[1:]))
