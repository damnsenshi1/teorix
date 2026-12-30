"""content_src/ek/<pack>.txt dosyasındaki ek soruları okur.

Her soru boş satırla ayrılır:
    @ ders_id | zorluk
    ? soru
    + doğru şık = notu
    - yanlış şık = notu
    > açıklama
    ! kural
    * ipucu
    # kaynak
Doğru şıkkın yeri soru sırasına göre dağıtılır.
"""
from pathlib import Path

ROOT = Path(__file__).resolve().parent.parent


def questions(pack: str, lessons: list) -> list:
    path = ROOT / "content_src" / "ek" / f"{pack}.txt"
    if not path.exists():
        return []
    category = {l["id"]: l["category"] for l in lessons}
    count, out = {}, []
    blocks = [b for b in path.read_text(encoding="utf-8").split("\n\n") if b.strip()]
    for n, block in enumerate(blocks):
        f, right, wrong = {}, None, []
        for line in block.strip().split("\n"):
            key, text = line[0], line[1:].strip()
            if key in "+-":
                option, note = (p.strip() for p in text.split(" = ", 1))
                if key == "+":
                    assert right is None, line
                    right = (option, note)
                else:
                    wrong.append((option, note))
            else:
                assert key in "@?>!*#" and key not in f, f"{pack}: {line}"
                f[key] = text
        lesson, difficulty = (p.strip() for p in f["@"].split("|"))
        count[lesson] = count.get(lesson, 0) + 1
        at = n % (len(wrong) + 1)
        options = wrong[:at] + [right] + wrong[at:]
        q = {
            "id": f"{lesson}_e{count[lesson]:02d}", "lesson_id": lesson, "category": category[lesson],
            "text": f["?"], "options": [o for o, _ in options], "correct_index": at,
            "explanation": f[">"], "rule": f["!"], "option_notes": [t for _, t in options],
            "tip": f["*"], "source": f["#"], "difficulty": difficulty, "tags": ["ek"], "visual_key": None,
        }
        if pack == "de":
            q["penalty_points"] = {"easy": 3, "medium": 4, "hard": 5}[difficulty]
        out.append(q)
    return out
