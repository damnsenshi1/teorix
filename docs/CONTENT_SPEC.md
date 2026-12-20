# TeoriX İçerik Standardı (v2)

Bu belge TeoriX'in ders ve soru içeriğinin nasıl yazılacağını tanımlar. `tools/validate_content.py` bu kuralların ölçülebilir olanlarını CI'da otomatik kontrol eder. Kurala uymayan içerik birleştirilmez.

## 1. Temel ilkeler

1. **Doğruluk her şeyden önce gelir.** Her kural resmî bir kaynağa dayanır. Kaynağı bulunamayan bilgi yazılmaz.
2. **Özgün içerik.** Resmî soru bankaları (ör. TÜV|DEKRA arge tp 21, DVSA, CBR) telifli ya da lisanslıdır. Sorular kopyalanmaz ve birebir yeniden ifade edilmez. Resmî **kurallar** (yasa, yönetmelik, el kitabı) kaynak alınır, sorular sıfırdan yazılır.
3. **Somut bilgi.** Sınavda sayı, mesafe, öncelik sırası ve işaret anlamı sorulur. "X konusunda hangisi doğrudur?" türü içi boş kalıp sorular yasaktır.
4. **Gerçekçi çeldiriciler.** Yanlış şıklar, gerçekten karıştırılan bilgilerden yazılır (yakın sayılar, başka araç sınıfının kuralı, yaygın yanlış inanış). "Kurallar göz ardı edilebilir" gibi bariz saçma şıklar yasaktır.
5. **Doğru cevabın yeri rastgele dağılır.** En uzun şık doğru cevap olmamalıdır.
6. **Resmî kurum değiliz.** İçerik resmî soru gibi sunulmaz.

## 2. Ülke paketleri ve kaynaklar

| Paket | Dil | Sınav formatı | Birincil kaynaklar |
|---|---|---|---|
| `tr` (Türkiye B) | tr | 50 soru, 45 dk, 70 puan; İlk Yardım 12, Trafik ve Çevre 23, Araç Tekniği 9, Trafik Adabı 6 | 2918 sayılı Karayolları Trafik Kanunu, Karayolları Trafik Yönetmeliği, MEB MTSK müfredatı, Sağlık Bakanlığı İlk Yardım Yönetmeliği |
| `nl` (Nederland B) | nl | CBR theorie-examen: gevaarherkenning, kennis, inzicht | RVV 1990, Wegenverkeerswet 1994, CBR-examenstof B |
| `de` (Deutschland B) | de | 30 Fragen, Fehlerpunkte-System (max. 10, keine zwei 5-Punkte-Fehler) | StVO, StVZO, FeV, Bußgeldkatalog |
| `en_gb` (UK car) | en | 50 multiple-choice, pass 43; hazard perception separate | The Highway Code, DVSA "Know your traffic signs", Road Traffic Act 1988 |
| `en_us_ca` (California) | en | DMV knowledge test | California Driver's Handbook (DMV), California Vehicle Code |

Sayısal kurallar (hız, alkol, mesafe, ceza) **yazım tarihinde** güncel resmî metinden doğrulanır ve `source` alanında madde ya da bölüm numarasıyla belirtilir.

## 3. Ders şeması (`lessons_<paket>.json`)

```json
{
  "id": "tr_hiz_01",
  "category": "Trafik ve Çevre",
  "module": "Hız ve Mesafe",
  "order": 12,
  "title": "Yasal hız sınırları",
  "minutes": 8,
  "summary": "1–2 cümle, dersin ne öğrettiği.",
  "sections": [
    {"heading": "…", "body": "Somut kural ve açıklama.", "bullets": ["…"]}
  ],
  "key_points": ["Ezberlenecek somut bilgi (sayı/kural)."],
  "exam_tips": ["Sınavda bu konu nasıl sorulur, hangi tuzak var."],
  "tags": ["hız"],
  "sources": ["Karayolları Trafik Yönetmeliği md. 100"]
}
```

Kurallar:
- `sections` en az 2 bölüm içerir, her `body` en az 120 karakterdir.
- Aynı cümle iki farklı derste kalıp olarak tekrar etmez.
- `sources` boş olamaz.

## 4. Soru şeması (`questions_<paket>.json`)

```json
{
  "id": "tr_hiz_01_q03",
  "lesson_id": "tr_hiz_01",
  "category": "Trafik ve Çevre",
  "text": "Yerleşim yeri dışındaki bölünmüş yolda otomobil için azami hız kaç km/sa'tir?",
  "options": ["90", "100", "110", "120"],
  "correct_index": 2,
  "explanation": "Kısa doğru cevap açıklaması.",
  "rule": "Kuralın kendisi, 1–2 cümle.",
  "option_notes": [
    "90: Yerleşim dışı iki yönlü yolun sınırıdır, bölünmüş yolun değil.",
    "100: Otomobil için böyle bir genel sınır yoktur; otobüs/minibüsün otoyol sınırıdır.",
    "110: Doğru. Bölünmüş yolda otomobil sınırı 110 km/sa'tir.",
    "120: Otoyol sınırıdır."
  ],
  "tip": "Soruya özel, akılda kalıcı ipucu.",
  "source": "Karayolları Trafik Yönetmeliği md. 100",
  "difficulty": "easy|medium|hard",
  "tags": ["hız"],
  "visual_key": null,
  "penalty_points": 2
}
```

Kurallar:
- `options`: 3–4 şık (ülkenin sınav formatına göre), hepsi farklı.
- `option_notes`: şık sayısıyla aynı uzunlukta, her biri en az 25 karakter. Doğru şıkkın notu neden doğru olduğunu, yanlışların notu neden yanlış olduğunu açıklar.
- `rule`, `tip`, `source` boş olamaz.
- `lesson_id` mevcut bir derse işaret eder.
- `explanation`, doğru şıkkın metnini kelimesi kelimesine tekrarlamaz.
- Almanya paketinde `penalty_points` 2–5 arasıdır (resmî hata puanı mantığı).

## 5. Kapsam ve dağılım

- Her paket, sınavdaki kategori dağılımıyla orantılı soru içerir. Tam deneme, gerçek sınav dağılımıyla üretilebilecek kadar soru olmalıdır (kategori başına en az sınavdaki soru sayısının 6 katı).
- Her ders için 4–10 soru.
- Zorluk dağılımı yaklaşık: %35 kolay, %45 orta, %20 zor.

## 6. Kabul

`python3 tools/validate_content.py` hatasız geçmeli. Ayrıca her paketten rastgele 30 soru insan gözüyle kontrol edilir: kural doğru mu, kaynak gerçek mi, çeldiriciler makul mü.
