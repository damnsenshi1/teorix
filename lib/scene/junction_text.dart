import '../models/country_profile.dart';
import '../models/question.dart';
import 'junction.dart';

/// Kavşak sahnelerinin dört dilde anlatımı ve bunlardan üretilen sorular.
class JunctionText {
  const JunctionText(this.lang);
  final String lang;

  String _t(String tr, String nl, String de, String en) => switch (lang) { 'tr' => tr, 'nl' => nl, 'de' => de, _ => en };
  static String _cap(String s) => s.isEmpty ? s : (s[0] == 'i' ? 'İ' : s[0].toUpperCase()) + s.substring(1);

  String name(Mover m) => switch (m.kind) {
        Kind.bike => _t('bisikletli', 'de fietser', 'der Radfahrer', 'the cyclist'),
        Kind.pedestrian => _t('yaya', 'de voetganger', 'der Fußgänger', 'the pedestrian'),
        Kind.ambulance => _t('ambulans', 'de ambulance', 'der Rettungswagen', 'the ambulance'),
        Kind.tram => _t('tramvay', 'de tram', 'die Straßenbahn', 'the tram'),
        Kind.car => switch (m.paint) {
            Paint3.blue => _t('mavi araç', 'de blauwe auto', 'das blaue Auto', 'the blue car'),
            Paint3.yellow => _t('sarı araç', 'de gele auto', 'das gelbe Auto', 'the yellow car'),
            _ => _t('kırmızı araç', 'de rode auto', 'das rote Auto', 'the red car'),
          },
      };
  String title(Mover m) => _cap(name(m));

  String get ask => _t('Önce hangisi geçer?', 'Wie gaat eerst?', 'Wer fährt zuerst?', 'Who goes first?');
  String get together => _t('Birlikte geçerler', 'Ze gaan tegelijk', 'Beide fahren gleichzeitig', 'Both go at the same time');

  String control(Junction j) {
    final stop = j.control == Control.stop;
    final sign = stop ? _t('DUR levhası', 'een stopbord', 'ein Stoppschild', 'a stop sign') : _t('yol ver levhası', 'een bord Verleen voorrang', 'das Zeichen „Vorfahrt gewähren“', j.rules.leftHand ? 'a give way sign' : 'a yield sign');
    return switch (j.control) {
      Control.none => _t('Kavşakta ışık ve levha yok.', 'Op het kruispunt staan geen borden of lichten.', 'An der Kreuzung gibt es weder Ampel noch Schilder.', 'The intersection has no signs or lights, and the vehicles arrive together.'),
      Control.allStop => _t('Her yönde DUR levhası var, araçlar aynı anda durdu.', 'In elke richting staat een stopbord.', 'In jeder Richtung steht ein Stoppschild.', 'Every direction has a stop sign and the vehicles stopped at the same time.'),
      _ => j.minor(0)
          ? _t('Kırmızı aracın önünde $sign var, kesişen yol ana yol.', 'De rode auto heeft $sign, de kruisende weg heeft voorrang.', 'Das rote Auto hat $sign vor sich, die Querstraße hat Vorfahrt.', 'The red car faces $sign; the crossing road has priority.')
          : _t('Kırmızı araç ana yolda, kesişen yolda $sign var.', 'De rode auto rijdt op de voorrangsweg, op de zijweg staat $sign.', 'Das rote Auto fährt auf der Vorfahrtstraße, an der Querstraße steht $sign.', 'The red car is on the priority road; the side road has $sign.'),
    };
  }

  String _move(Move m) => switch (m) {
        Move.straight => _t('düz gidiyor', 'gaat rechtdoor', 'fährt geradeaus', 'goes straight on'),
        Move.right => _t('sağa dönüyor', 'slaat rechtsaf', 'biegt rechts ab', 'turns right'),
        Move.left => _t('sola dönüyor', 'slaat linksaf', 'biegt links ab', 'turns left'),
      };

  /// Sahneyi sözle anlatır; resmi göremeyen de soruyu çözebilir.
  String describe(Junction j) {
    final out = [control(j)];
    for (final m in j.movers) {
      out.add(switch (m.kind) {
        Kind.pedestrian => _t('Dönülen yolu bir yaya geçiyor.', 'Een voetganger steekt de zijweg over waar de rode auto in rijdt.', 'Ein Fußgänger überquert die Straße, in die das rote Auto abbiegt.', 'A pedestrian is crossing the road the red car turns into.'),
        Kind.bike => _t('Yanında düz giden bir bisikletli var.', 'Naast de rode auto rijdt een fietser rechtdoor.', 'Neben dem roten Auto fährt ein Radfahrer geradeaus.', 'A cyclist beside the red car goes straight on.'),
        _ => m.from == 0
            ? '${title(m)} ${_move(m.move)}.'
            : switch (m.from) {
                  1 => _t('${title(m)} sağdan geliyor', '${title(m)} komt van rechts', '${title(m)} kommt von rechts', '${title(m)} comes from the right'),
                  2 => _t('${title(m)} karşıdan geliyor', '${title(m)} komt van de overkant', '${title(m)} kommt entgegen', '${title(m)} comes from the opposite side'),
                  _ => _t('${title(m)} soldan geliyor', '${title(m)} komt van links', '${title(m)} kommt von links', '${title(m)} comes from the left'),
                } +
                _t(', ', ' en ', ' und ', ' and ') +
                _move(m.move) +
                (m.kind == Kind.ambulance ? _t('; sireni ve ışığı açık.', ', met zwaailicht en sirene.', ', mit Blaulicht und Martinshorn.', ', with lights and siren on.') : '.'),
      });
    }
    return out.join(' ');
  }

  /// [a] neden [b] için bekler?
  String why(Junction j, Mover a, Mover b, Why w) {
    final x = title(a), y = name(b), z = title(b), far = j.rules.leftHand;
    return switch (w) {
      Why.emergency => _t('Sireni ve ışığı açık araca herkes yol verir.', 'Een voertuig met zwaailicht en sirene laat je altijd voorgaan.', 'Einem Fahrzeug mit Blaulicht und Martinshorn machen alle Platz.', 'Everyone makes way for a vehicle with lights and siren.'),
      Why.sign => _t('$z ana yolda. Levhası olan $x bekler.'.replaceFirst(x, name(a)), '$z rijdt op de voorrangsweg. $x heeft het bord en wacht.', '$z fährt auf der Vorfahrtstraße. $x hat das Schild und wartet.', '$z is on the priority road. $x has the sign and waits.'),
      Why.tram => _t('Levhasız kavşakta düz geçen tramvay araçlardan önce geçer.', 'Op een gelijkwaardig kruispunt gaat de tram voor.', 'Die Straßenbahn hat hier Vorrang.', 'The tram goes first here.'),
      Why.right => j.control == Control.allStop
          ? _t('Aynı anda durdular; sağdaki önce geçer: $y.', 'Rechts gaat voor: $y.', 'Rechts vor links: $y.', 'They stopped together, so the vehicle on the right goes first: $y.')
          : _t('Eşit kavşakta sağdan gelen önce geçer. ${_cap(name(a))} için sağda $y var.', 'Rechts gaat voor. Voor ${name(a)} komt $y van rechts.', 'Rechts vor links. Für ${name(a)} kommt $y von rechts.', 'The vehicle on the right goes first. For ${name(a)}, $y is on the right.'),
      Why.oncoming => far
          ? '$x turns right across the path of oncoming traffic, so it waits for $y.'
          : _t('$x sola dönüyor. Sola dönen, karşıdan geleni bekler: $y.', '$x slaat linksaf. Wie linksaf slaat, laat tegemoetkomend verkeer voorgaan: $y.', '$x biegt links ab. Wer links abbiegt, lässt den Gegenverkehr durch: $y.', '$x turns left. A left turn yields to oncoming traffic: $y.'),
      Why.bike => _t('Dönen araç, yanında düz giden bisikletliye yol verir.', 'Wie afslaat, laat de fietser die rechtdoor gaat voorgaan.', 'Wer abbiegt, lässt den geradeaus fahrenden Radfahrer durch.', 'A turning driver gives way to the cyclist going straight on.'),
      Why.pedestrian => _t('Dönen araç, girdiği yolu geçen yayaya yol verir.', far ? '' : 'Wie afslaat, laat de voetganger die de zijweg oversteekt voorgaan.', 'Wer abbiegt, lässt den Fußgänger durch, der die Straße überquert.', 'A turning driver gives way to the pedestrian crossing the road.'),
    };
  }

  String get free => _t('Yolları kesişmiyor; birbirlerini beklemeden geçerler.', 'Hun wegen kruisen elkaar niet; niemand hoeft te wachten.', 'Ihre Wege kreuzen sich nicht; niemand muss warten.', 'Their paths do not cross, so nobody has to wait.');

  /// [m] şu an geçemiyorsa nedeni.
  String? blocked(Junction j, Mover m, Set<Mover> gone) {
    for (final b in j.movers) {
      if (b == m || gone.contains(b)) continue;
      final w = j.waits(m, b);
      if (w != null) return why(j, m, b, w);
    }
    return null;
  }
}

/// Kavşak sahnelerinden çoktan seçmeli sorular. Her zaman aynı kimlikle
/// üretilir; yanlışlar ve favoriler sürümler arasında kaybolmaz.
class JunctionQuestions {
  JunctionQuestions._();
  static const prefix = 'kavsak:', perCountry = 60;

  static const _lessons = <String, Map<Why?, String>>{
    'tr': {Why.right: 'tr_kavsak_02', Why.pedestrian: 'tr_kavsak_02', Why.bike: 'tr_kavsak_02', Why.emergency: 'tr_kavsak_04', null: 'tr_kavsak_01'},
    'de': {Why.sign: 'de_vor_02', Why.oncoming: 'de_ver_01', Why.pedestrian: 'de_gef_03', Why.bike: 'de_gef_03', Why.emergency: 'de_bes_02', null: 'de_vor_01'},
    'nl': {Why.sign: 'nl_vr_02', Why.oncoming: 'nl_vr_03', Why.bike: 'nl_vr_03', Why.pedestrian: 'nl_vr_04', Why.emergency: 'nl_vr_04', null: 'nl_vr_01'},
    'gb': {Why.pedestrian: 'gb_vru_01', Why.bike: 'gb_vru_01', Why.emergency: 'gb_att_03', null: 'gb_rotr_02'},
    'us_ca': {Why.oncoming: 'ca_rr_02', Why.pedestrian: 'ca_sh_01', Why.bike: 'ca_sh_02', Why.emergency: 'ca_sh_04', null: 'ca_rr_01'},
  };

  static const _sources = <String, Map<Why?, String>>{
    'tr': {Why.emergency: '2918 sayılı KTK md. 57 ve 71', null: '2918 sayılı KTK md. 57; Karayolları Trafik Yönetmeliği md. 109'},
    'de': {Why.right: '§ 8 Abs. 1 StVO', Why.sign: '§ 8 Abs. 1 und 2 StVO', Why.oncoming: '§ 9 Abs. 3 und 4 StVO', Why.bike: '§ 9 Abs. 3 StVO', Why.pedestrian: '§ 9 Abs. 3 StVO', Why.emergency: '§ 38 Abs. 1 StVO', null: '§§ 8 und 9 StVO'},
    'nl': {Why.right: 'RVV 1990 art. 15', Why.tram: 'RVV 1990 art. 15', Why.oncoming: 'RVV 1990 art. 18', Why.bike: 'RVV 1990 art. 18', Why.pedestrian: 'RVV 1990 art. 18', Why.emergency: 'RVV 1990 art. 50', null: 'RVV 1990 art. 15 en 18, bijlage 1'},
    'gb': {Why.pedestrian: 'Highway Code rules H2 and 170', Why.bike: 'Highway Code rule H3', Why.emergency: 'Highway Code rule 219', null: 'Highway Code rules 170 to 183'},
    'us_ca': {Why.right: 'CVC §21800', Why.sign: 'CVC §21802 and §21803', Why.oncoming: 'CVC §21801', Why.pedestrian: 'CVC §21950', Why.bike: 'CVC §21717 and §21200', Why.emergency: 'CVC §21806', null: 'CVC §21800 to §21803'},
  };

  static Junction? find(String countryId, String? visualKey) {
    if (visualKey == null || !visualKey.startsWith(prefix)) return null;
    final id = visualKey.substring(prefix.length);
    for (final j in JunctionCatalog.all(countryId)) {
      if (j.id == id) return j;
    }
    return null;
  }

  static List<Question> build(CountryProfile profile, String Function(String lessonId) categoryOf, {String? locale}) {
    final text = JunctionText(locale ?? profile.primaryLocale), lessons = _lessons[profile.id], sources = _sources[profile.id];
    if (lessons == null || sources == null) return const [];
    final out = <Question>[];
    // Tek cevabı olan sahneler ve yolları hiç kesişmeyen ikili sahneler.
    final picked = JunctionCatalog.pick(profile.id, perCountry, where: (j) => j.ready().length == 1 || (j.movers.length == 2 && j.ready().length == 2));
    for (final j in picked) {
      final ready = j.ready(), together = ready.length == 2, first = ready.first, w = JunctionCatalog.lesson(j);
      final lesson = lessons[w] ?? lessons[null]!;
      final waiter = together ? null : j.movers.firstWhere((m) => m != first && j.waits(m, first) == w, orElse: () => j.movers.firstWhere((m) => m != first && j.waits(m, first) != null));
      final because = together ? text.free : text.why(j, waiter!, first, j.waits(waiter, first)!);
      final options = [for (final m in j.movers) text.title(m), text.together];
      final correct = together ? options.length - 1 : j.movers.indexOf(first);
      out.add(Question(
        id: '${profile.id}_$prefix${j.id}',
        lessonId: lesson,
        category: categoryOf(lesson),
        text: '${text.describe(j)} ${text.ask}',
        options: options,
        correctIndex: correct,
        explanation: because,
        rule: because,
        optionNotes: [
          for (final m in j.movers)
            if (!together && m == first) because else if (together) text.free else text.blocked(j, m, const {}) ?? because,
          because,
        ],
        tip: _tip(text, w),
        source: sources[w] ?? sources[null]!,
        difficulty: j.movers.length == 2 ? 'easy' : 'hard',
        tags: const ['kavsak'],
        visualKey: '$prefix${j.id}',
        penaltyPoints: 5,
      ));
    }
    return out;
  }

  static String _tip(JunctionText t, Why? w) => switch (w) {
        Why.emergency => t._t('Siren duyunca önce yer aç.', 'Sirene? Eerst ruimte maken.', 'Blaulicht heißt: sofort Platz machen.', 'Siren on: make room first.'),
        Why.sign => t._t('Önce levhaya bak, sonra sağa.', 'Eerst het bord, dan pas rechts.', 'Erst das Schild, dann rechts vor links.', 'Check the signs before anything else.'),
        Why.tram => t._t('Tramvay direksiyon kıramaz; önce o.', 'Een tram kan niet uitwijken.', 'Die Bahn kann nicht ausweichen.', 'A tram cannot steer around you.'),
        Why.right => t._t('Sağım boşsa geçerim.', 'Rechts vrij? Dan mag ik.', 'Ist rechts frei, darf ich fahren.', 'If my right is clear, I may go.'),
        Why.oncoming => t._t('Karşı şeridi kesiyorsan beklersin.', 'Kruis je de andere rijstrook, dan wacht je.', 'Wer die Gegenspur kreuzt, wartet.', 'If you cut across their lane, you wait.'),
        Why.bike => t._t('Dönmeden önce omzunun üstünden bak.', 'Kijk over je schouder voor je afslaat.', 'Schulterblick vor dem Abbiegen.', 'Check over your shoulder before turning.'),
        Why.pedestrian => t._t('Girdiğin yolda yaya varsa dur.', 'Loopt er iemand over de zijweg? Stop.', 'Geht jemand über die Straße, hältst du an.', 'Someone crossing where you turn? Stop.'),
        null => t._t('Yol çizgilerini zihninde çiz: kesişmiyorsa bekleme yok.', 'Teken de lijnen in gedachten: geen kruising, niet wachten.', 'Zeichne die Wege in Gedanken: kein Kreuzen, kein Warten.', 'Draw both paths in your mind: no crossing, no waiting.'),
      };
}
