#!/usr/bin/env python3
"""Levha kütüphanesini ve levha sorularını üretir.

Kaynak : content_src/signs/<paket>.txt  (satır başına bir levha)
Çıktı  : assets/data/traffic_signs_<paket>.json
Sorular: her levha için iki soru (adı ve anlamı); build_content.py bunları
         soru bankasına ekler. Yanlış şıklar aynı gruptaki başka levhalardır.
"""
import hashlib
import json
from pathlib import Path

ROOT = Path(__file__).resolve().parent.parent
SRC = ROOT / "content_src" / "signs"

# Dil kalıpları: ad sorusu, anlam sorusu, doğru/yanlış şık notu, kaynak
WORDS = {
    "tr": dict(name="Bu trafik işaretinin adı nedir?", meaning="Bu trafik işareti ne bildirir?",
               ok="Doğru. {m}", bad_name="Yanlış. “{n}” başka bir levhadır: {m}", bad_meaning="Yanlış. Bunu “{n}” levhası bildirir, bu levha değil.",
               rule="{n}: {m}", source=lambda c: "KGM Trafik İşaretleri El Kitabı; Trafik İşaretleri Hakkında Yönetmelik"),
    "de": dict(name="Wie heißt dieses Verkehrszeichen?", meaning="Was bedeutet dieses Verkehrszeichen für dich?",
               ok="Richtig. {m}", bad_name="Falsch. „{n}“ ist ein anderes Zeichen: {m}", bad_meaning="Falsch. Das gilt bei dem Zeichen „{n}“, nicht hier.",
               rule="{n}: {m}", source=lambda c: f"StVO, Anlagen 1 bis 3, Zeichen {c}"),
    "nl": dict(name="Hoe heet dit bord?", meaning="Wat betekent dit bord voor jou?",
               ok="Goed. {m}", bad_name="Fout. “{n}” is een ander bord: {m}", bad_meaning="Fout. Dat hoort bij het bord “{n}”, niet bij dit bord.",
               rule="{n}: {m}", source=lambda c: f"RVV 1990, bijlage 1, bord {c}"),
    "en_gb": dict(name="What is this sign called?", meaning="What does this sign tell you?",
                  ok="Correct. {m}", bad_name="Wrong. “{n}” is a different sign: {m}", bad_meaning="Wrong. That is what the sign “{n}” tells you, not this one.",
                  rule="{n}: {m}", source=lambda c: "Know Your Traffic Signs (DfT); Highway Code – Traffic signs"),
    "en_us_ca": dict(name="What is this sign called?", meaning="What does this sign tell you?",
                     ok="Correct. {m}", bad_name="Wrong. “{n}” is a different sign: {m}", bad_meaning="Wrong. That is what the sign “{n}” tells you, not this one.",
                     rule="{n}: {m}", source=lambda c: "California Driver's Handbook – Traffic Signs" + (f"; California MUTCD {c}" if c else "")),
}

# Levhanın sorusu hangi derste durur: önce levha, sonra grup.
LESSON = {
    "tr": ({"stop": "tr_isaret_01", "yield": "tr_isaret_01", "priority_road": "tr_kavsak_01", "end_priority": "tr_kavsak_01", "main_side_road": "tr_kavsak_01", "crossroads": "tr_kavsak_01",
            "oncoming_priority": "tr_gecme_03", "own_priority": "tr_gecme_03", "motorway": "tr_otoyol_01", "end_motorway": "tr_otoyol_01", "expressway": "tr_otoyol_01",
            "speed30": "tr_hiz_01", "speed50": "tr_hiz_01", "speed70": "tr_hiz_01", "min_speed": "tr_hiz_01", "end_speed": "tr_hiz_01", "min_gap": "tr_hiz_03",
            "no_overtaking": "tr_gecme_02", "end_no_overtaking": "tr_gecme_02", "no_truck_overtaking": "tr_gecme_02", "no_parking": "tr_park_02", "no_stop": "tr_park_01", "parking": "tr_park_02",
            "straight": "tr_isaret_04", "right": "tr_isaret_04", "left": "tr_isaret_04", "roundabout": "tr_kavsak_03", "roundabout_ahead": "tr_kavsak_03", "keep_right": "tr_isaret_04", "keep_left": "tr_isaret_04",
            "straight_or_right": "tr_isaret_04", "pass_both": "tr_isaret_04", "footpath": "tr_isaret_04"},
           {"Trafik Tanzim": "tr_isaret_03", "Tehlike Uyarı": "tr_isaret_02", "Bilgi": "tr_isaret_04", "Mecburi Yön": "tr_isaret_04"}),
    "de": ({**dict.fromkeys(["curve_right", "double_curve", "steep_down", "steep_up", "uneven", "slippery", "crosswind"], "de_ges_02"),
            **dict.fromkeys(["children", "pedestrians", "cyclists", "crosswalk"], "de_gef_03"), "deer": "de_gef_01", "warning": "de_gef_01", "two_way": "de_gef_01",
            **dict.fromkeys(["road_works", "narrow", "narrow_right", "tunnel"], "de_bes_04"), "queue": "de_bes_02", "traffic_lights": "de_vor_03", "level_crossing": "de_vor_04", "crossroads": "de_vor_01",
            **dict.fromkeys(["no_overtaking", "no_overtaking_trucks", "end_no_overtaking"], "de_ver_02"), "min_distance": "de_ges_03", "end_all": "de_ges_01",
            **dict.fromkeys(["max_mass", "max_width", "max_height"], "de_zus_04"), "town_start": "de_ges_01"},
           {"Vorfahrt": "de_vor_02", "Gefahr": "de_gef_01", "Verbot": "de_ver_01", "Geschwindigkeit": "de_ges_01", "Halten/Parken": "de_ver_03", "Gebot": "de_vor_04", "Richtzeichen": "de_bes_01"}),
    "nl": ({"no_overtaking": "nl_weg_03", "end_no_overtaking": "nl_weg_03", "no_overtaking_trucks": "nl_weg_03", "motorway": "nl_bw_01", "expressway": "nl_bw_01", "home_zone": "nl_bw_02", "town_start": "nl_weg_02",
            "roundabout": "nl_bw_03", "roundabout_ahead": "nl_bw_03", "level_crossing": "nl_bw_03", "level_crossing_open": "nl_bw_03", "single_track": "nl_bw_03", "bridge": "nl_bw_03", "traffic_lights": "nl_vt_04"},
           {"Voorrang": "nl_vr_02", "Gevaar": "nl_vt_03", "Verbod": "nl_vt_01", "Snelheid": "nl_weg_02", "Parkeren": "nl_vt_02", "Gebod": "nl_vt_02", "Informatie": "nl_vt_03"}),
    "en_gb": ({"motorway": "gb_mwy_01", "end_motorway": "gb_mwy_01", "crossing_gate": "gb_haz_03", "crossing_open": "gb_haz_03", "crossing_tram": "gb_otv_02", "trams_only": "gb_otv_02", "roadworks": "gb_haz_03", "humps": "gb_haz_03",
               "school": "gb_vru_02", "zebra": "gb_rotr_04", "pedestrians": "gb_vru_02", "cycle_route": "gb_vru_03", "cattle": "gb_vru_03", "wild_animals": "gb_vru_03", "mini_roundabout": "gb_rotr_03", "roundabout": "gb_rotr_03",
               "crosswind": "gb_marg_02", "slippery": "gb_marg_03", "steep_down": "gb_hand_02", "steep_up": "gb_hand_02", "no_overtaking": "gb_rotr_06"},
              {"Priority": "gb_sign_01", "Prohibition": "gb_sign_01", "Speed": "gb_rotr_01", "Parking": "gb_rotr_05", "Mandatory": "gb_sign_01", "Warning": "gb_haz_01", "Information": "gb_sign_02"}),
    "en_us_ca": ({"crossbuck": "ca_ss_04", "rail_ahead": "ca_ss_04", "center_turn": "ca_rr_04", "hov": "ca_rr_04", "bike_lane": "ca_sh_02", "bicycle": "ca_sh_02", "slow_right": "ca_rr_04", "do_not_pass": "ca_rr_05", "merge": "ca_rr_05", "lane_ends": "ca_rr_05",
                  "no_u_turn": "ca_rr_03", "no_turn_red": "ca_ss_01", "left_on_green": "ca_ss_01", "signal_ahead": "ca_ss_01", "pedestrian": "ca_sh_01", "truck": "ca_sh_03", "slippery": "ca_sd_04", "hill": "ca_sd_04", "all_way": "ca_rr_01"},
                 {"Regulatory": "ca_ss_02", "Speed": "ca_rr_06", "Parking": "ca_pk_02", "Warning": "ca_ss_02", "School": "ca_sh_01", "Work zone": "ca_sh_04", "Guide": "ca_ss_02"}),
}
# Birbirine çok yakın levhalar aynı soruda şık olmaz.
CLOSE = [
    {"bump", "rough_road"}, {"dangerous_curve", "left_curve", "curves"}, {"narrow_both", "narrow_right", "narrow_left"}, {"speed30", "speed50", "speed70"}, {"no_motor_vehicle", "closed_vehicles"},
    {"railway_barrier", "railway_no_barrier"}, {"warning", "danger"}, {"curve_right", "double_curve", "bends"}, {"curve_right", "turn_right", "winding"}, {"no_parking", "no_stop"}, {"speed25", "speed55", "speed65"},
    {"stop", "stop_ahead", "all_way"}, {"yield", "yield_ahead"}, {"divided_highway", "divided_begins"}, {"no_vehicles", "no_motor"}, {"closed", "no_cars", "no_motor"}, {"humps", "uneven"}, {"bad_road", "bump"},
    {"mandatory_left", "turn_left_ahead"}, {"no_entry", "wrong_way"}, {"pedestrians", "crossing_ahead", "crossing"}, {"pedestrian_crossing_warn", "pedestrian_crossing_info"}, {"zebra", "pedestrians", "school"},
    {"end_speed", "end_all"}, {"crossing_gate", "crossing_open"}, {"level_crossing", "level_crossing_open", "single_track", "crossbuck"}, {"rail_ahead", "crossbuck"}, {"priority_road", "priority_once"},
    {"wild_animals", "animals", "cattle"}, {"deer", "cattle"}, {"narrow", "narrow_right"}, {"road_narrows", "road_narrows_both"}, {"speed30", "zone30"}, {"speed20zone", "speed30", "speed50"}, {"straight", "straight_or_right"}, {"no_motorcycles", "no_motor"},
    {"cycle_path", "shared_path"}, {"footpath", "shared_path"}, {"cycles_only", "shared_route"}, {"slippery", "icing"}, {"slippery", "ice"}, {"no_stop", "no_parking"},
]


def rows(name):
    for line in (SRC / name).read_text(encoding="utf-8").splitlines():
        if line and not line.startswith("#"):
            yield line.split("|")


def load(pack):
    signs = []
    if pack == "tr":
        old = json.loads((SRC / "tr_metin.json").read_text(encoding="utf-8"))
        for i, shape, art, symbol in rows("tr.txt"):
            signs.append(dict(id=i, **old[i], shape=shape, art=art, symbol=symbol, code=""))
        files = "tr_yeni.txt"
    else:
        files = f"{pack}.txt"
    for f in rows(files):
        i, code, shape, art, symbol, group, name, meaning, tip = f
        signs.append(dict(id=i, group=group, name=name, meaning=meaning, memory_tip=tip, shape=shape, art=art, symbol=symbol, code=code))
    ids = [s["id"] for s in signs]
    assert len(set(ids)) == len(ids), pack
    return signs


def rank(*parts):
    return hashlib.sha256("/".join(parts).encode()).hexdigest()


def others(sign, signs, key, kind):
    def close(o):
        return any(sign["id"] in c and o["id"] in c for c in CLOSE)
    def score(o):
        near = (o["shape"] != sign["shape"]) + 2 * (o["group"] != sign["group"])
        return near, rank(sign["id"], o["id"], kind)
    out, seen = [], {sign[key]}
    for o in sorted(signs, key=score):
        if o["id"] != sign["id"] and o[key] not in seen and not close(o):
            seen.add(o[key])
            out.append(o)
        if len(out) == 3:
            return out
    raise SystemExit(f"{sign['id']}: yeterli şık yok")


def questions(pack, lessons):
    signs, w = load(pack), WORDS[pack]
    by_id, by_group = LESSON[pack]
    category = {l["id"]: l["category"] for l in lessons}
    out = []
    for s in signs:
        lesson = by_id.get(s["id"]) or by_group[s["group"]]
        for kind, key in (("ad", "name"), ("anlam", "meaning")):
            opts = others(s, signs, key, kind) + [s]
            opts.sort(key=lambda o: rank(pack, s["id"], kind, o["id"], "yer"))
            bad = w["bad_name"] if key == "name" else w["bad_meaning"]
            q = dict(
                id=f"{pack}_levha_{s['id']}_{kind}", lesson_id=lesson, category=category[lesson], text=w["name" if key == "name" else "meaning"],
                options=[o[key] for o in opts], correct_index=opts.index(s), explanation=w["rule"].format(n=s["name"], m=s["meaning"]) if key == "name" else f"{s['name']}. {s['memory_tip']}", rule=w["rule"].format(n=s["name"], m=s["meaning"]),
                option_notes=[(w["ok"] if o is s else bad).format(n=o["name"], m=o["meaning"]) for o in opts], tip=s["memory_tip"], source=w["source"](s["code"]),
                difficulty="easy" if key == "name" else "medium", tags=["levha"], visual_key=s["id"])
            if pack == "de":
                q["penalty_points"] = 3
            out.append(q)
    return out


def build(pack):
    signs = load(pack)
    (ROOT / "assets" / "data" / f"traffic_signs_{pack}.json").write_text(json.dumps(signs, ensure_ascii=False, indent=1) + "\n", encoding="utf-8")
    return len(signs)


if __name__ == "__main__":
    for p in WORDS:
        print(p, build(p), "levha")
