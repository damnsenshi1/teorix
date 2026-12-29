import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:url_launcher/url_launcher.dart';
import '../core/app_localizations.dart';
import '../core/theme.dart';
import '../services/app_settings_service.dart';
import '../services/app_update_service.dart';
import '../services/billing/play_billing_service.dart';
import '../services/billing/store_catalog.dart';
import '../services/entitlement_service.dart';
import '../widgets/tx_widgets.dart';
import 'legal_screen.dart';

class StoreScreen extends StatefulWidget {
  const StoreScreen({super.key});
  @override
  State<StoreScreen> createState() => _StoreScreenState();
}

class _StoreScreenState extends State<StoreScreen> with WidgetsBindingObserver {
  final billing = PlayBillingService.instance;
  final ent = EntitlementService.instance;
  StreamSubscription<PurchaseOutcome>? _outcomes;

  String _t(String tr, String nl, String de, String en) => switch (AppSettingsService.instance.locale) {
        'nl' => nl,
        'de' => de,
        'en' => en,
        _ => tr,
      };

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    billing.addListener(_refresh);
    ent.addListener(_refresh);
    _outcomes = billing.outcomes.listen(_onOutcome);
    billing.loadCatalog(force: true);
    ent.refresh(force: true);
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    billing.removeListener(_refresh);
    ent.removeListener(_refresh);
    _outcomes?.cancel();
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    // Prices and campaigns may change in Play Console at any time.
    if (state == AppLifecycleState.resumed) {
      billing.loadCatalog(force: true);
      ent.refresh(force: true);
    }
  }

  void _refresh() {
    if (mounted) setState(() {});
  }

  void _onOutcome(PurchaseOutcome o) {
    if (!mounted) return;
    final msg = switch (o) {
      PurchaseOutcome.success => _t('Satın alma doğrulandı, keyifli çalışmalar!', 'Aankoop bevestigd, veel succes!', 'Kauf bestätigt, viel Erfolg!', 'Purchase confirmed, happy studying!'),
      PurchaseOutcome.pending => _t('Ödeme bekleniyor. Ödeme tamamlanınca üyeliğin otomatik açılacak.', 'Betaling in behandeling. Je abonnement wordt geactiveerd zodra de betaling rond is.', 'Zahlung ausstehend. Dein Zugang wird nach Zahlungseingang aktiviert.', 'Payment pending. Access unlocks automatically once the payment completes.'),
      PurchaseOutcome.cancelled => _t('Satın alma iptal edildi.', 'Aankoop geannuleerd.', 'Kauf abgebrochen.', 'Purchase cancelled.'),
      PurchaseOutcome.alreadyOwnedElsewhere => _t('Bu satın alma başka bir TeoriX hesabına bağlı. O hesapla giriş yapabilirsin.', 'Deze aankoop is gekoppeld aan een ander TeoriX-account. Log in met dat account.', 'Dieser Kauf ist mit einem anderen TeoriX-Konto verknüpft. Melde dich mit diesem Konto an.', 'This purchase is linked to another TeoriX account. Sign in with that account.'),
      PurchaseOutcome.failed => _t('Satın alma doğrulanamadı. Ücret alındıysa endişelenme, üyeliğin kısa süre içinde otomatik açılır; olmazsa "Satın alımları geri yükle"ye dokun.', 'Aankoop kon niet worden bevestigd. Als er betaald is, wordt toegang automatisch geactiveerd; anders tik op "Aankopen herstellen".', 'Kauf konnte nicht bestätigt werden. Falls bezahlt, wird der Zugang automatisch aktiviert; sonst tippe auf „Käufe wiederherstellen".', 'Purchase could not be verified. If you were charged, access unlocks automatically shortly; otherwise tap "Restore purchases".'),
    };
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(msg)));
  }

  String _period(String iso, {bool per = true}) {
    final m = periodToMonths(iso);
    if (iso.contains('W') || iso.contains('D')) {
      final days = (m * 30.4375).round();
      return days == 7
          ? _t('1 hafta', '1 week', '1 Woche', '1 week')
          : _t('$days gün', '$days dagen', '$days Tage', '$days days');
    }
    if (m == 1) return per ? _t('ay', 'maand', 'Monat', 'month') : _t('1 ay', '1 maand', '1 Monat', '1 month');
    if (m == 12) return per ? _t('yıl', 'jaar', 'Jahr', 'year') : _t('1 yıl', '1 jaar', '1 Jahr', '1 year');
    final n = m.round();
    return _t('$n ay', '$n maanden', '$n Monate', '$n months');
  }

  String _planTitle(StorePlan p) => switch (p.basePlanId) {
        StoreIds.monthly => 'TeoriX Pro • ${TxText.t('monthly')}',
        StoreIds.quarterly => 'TeoriX Pro • ${_t('3 Aylık', '3 maanden', '3 Monate', '3 months')}',
        StoreIds.yearly => 'TeoriX Pro • ${TxText.t('yearly')}',
        _ => 'TeoriX Pro',
      };

  /// "7 gün ücretsiz, sonra ₺99,99/ay" or "İlk 3 ay ₺49,99/ay, sonra ₺99,99/ay".
  String? _promoText(StorePlan p) {
    if (!p.hasPromotion) return null;
    final reg = '${p.regular.formattedPrice}/${_period(p.regular.billingPeriod)}';
    final trial = p.freeTrial;
    final intro = p.introPrice;
    final parts = <String>[];
    if (trial != null) {
      final len = _period(trial.billingPeriod, per: false);
      parts.add(_t('$len ücretsiz', '$len gratis', '$len kostenlos', '$len free'));
    }
    if (intro != null) {
      final cycles = intro.cycles <= 1 ? 1 : intro.cycles;
      final per = _period(intro.billingPeriod);
      final span = cycles == 1
          ? _period(intro.billingPeriod, per: false)
          : _t('$cycles $per', '$cycles × $per', '$cycles × $per', '$cycles × $per');
      parts.add(_t('ilk $span ${intro.formattedPrice}/$per', 'eerste $span ${intro.formattedPrice}/$per',
          'erste $span ${intro.formattedPrice}/$per', 'first $span ${intro.formattedPrice}/$per'));
    }
    final head = parts.join(', ');
    return _t('$head, sonra $reg. İstediğin zaman iptal edebilirsin.', '$head, daarna $reg. Altijd opzegbaar.',
        '$head, danach $reg. Jederzeit kündbar.', '$head, then $reg. Cancel anytime.');
  }

  Future<void> _buy(StorePlan plan) async {
    final started = await billing.buy(plan);
    if (!started && mounted && billing.lastError == 'product_not_available') {
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(
          content: Text(_t('Bu paket şu an mağazada görünmüyor. Lütfen tekrar dene.', 'Dit pakket is nu niet beschikbaar. Probeer het opnieuw.',
              'Dieses Paket ist gerade nicht verfügbar. Bitte erneut versuchen.', 'This package is not available right now. Please try again.'))));
    }
  }

  Future<void> _manageSubscription() async {
    final uri = Uri.parse('https://play.google.com/store/account/subscriptions?sku=${StoreIds.pro}&package=com.senshilabs.teorix');
    await launchUrl(uri, mode: LaunchMode.externalApplication);
  }

  @override
  Widget build(BuildContext context) {
    final c = billing.catalog;
    final best = c.bestValue;
    return Scaffold(
      appBar: AppBar(title: const TxLogo(size: 24)),
      body: SafeArea(
        child: RefreshIndicator(
          onRefresh: () => billing.loadCatalog(force: true),
          child: ListView(
            padding: const EdgeInsets.fromLTRB(16, 8, 16, 28),
            children: [
              Container(
                padding: const EdgeInsets.all(22),
                decoration: BoxDecoration(
                  gradient: const LinearGradient(colors: [Color(0xFF221339), Color(0xFF11192A)]),
                  borderRadius: BorderRadius.circular(26),
                  border: Border.all(color: TxColors.gold.withValues(alpha: .35)),
                ),
                child: Column(children: [
                  const Icon(Icons.workspace_premium_rounded, color: TxColors.gold, size: 58),
                  const SizedBox(height: 8),
                  const Text('TeoriX Pro', style: TextStyle(fontSize: 29, fontWeight: FontWeight.w900)),
                  const SizedBox(height: 5),
                  Text(TxText.t('pricing_note'), textAlign: TextAlign.center, style: const TextStyle(color: TxColors.muted, fontSize: 12.5)),
                  if (ent.plus) ...[
                    const SizedBox(height: 12),
                    Container(
                      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
                      decoration: BoxDecoration(color: TxColors.green.withValues(alpha: .16), borderRadius: BorderRadius.circular(99)),
                      child: Text(
                        ent.pro ? _t('Pro üyeliğin aktif', 'Pro is actief', 'Pro ist aktiv', 'Pro is active') : _t('Plus aktif', 'Plus actief', 'Plus aktiv', 'Plus active'),
                        style: const TextStyle(color: TxColors.green, fontWeight: FontWeight.w900),
                      ),
                    ),
                  ],
                ]),
              ),
              const SizedBox(height: 14),
              if (billing.pendingPayment) ...[
                _notice(Icons.hourglass_top_rounded, TxColors.gold,
                    _t('Bekleyen bir ödemen var. Ödeme tamamlanınca üyeliğin otomatik açılacak.', 'Je hebt een betaling in behandeling. Toegang wordt automatisch geactiveerd.',
                        'Du hast eine ausstehende Zahlung. Der Zugang wird automatisch aktiviert.', 'You have a pending payment. Access unlocks automatically once it completes.')),
                const SizedBox(height: 10),
              ],
              _planCard(
                title: 'TeoriX Free',
                badge: 'FREE',
                price: Text('0', style: _priceStyle(TxColors.green)),
                description: TxText.t('free_features'),
                accent: TxColors.green,
              ),
              const SizedBox(height: 10),
              if ((billing.status == CatalogStatus.loading || billing.status == CatalogStatus.idle) && c.isEmpty)
                _loadingCard()
              else if (billing.status == CatalogStatus.error || billing.status == CatalogStatus.unavailable) ...[
                // Fiyat alınamasa da paketlerin ne verdiği görünür.
                _planCard(title: 'TeoriX Plus', badge: TxText.t('one_time').toUpperCase(), price: const SizedBox.shrink(), description: TxText.t('plus_features'), accent: TxColors.blue, ownedLabel: ent.plus ? _t('Sahipsin', 'In bezit', 'Gekauft', 'Owned') : null),
                const SizedBox(height: 10),
                _planCard(title: 'TeoriX Pro', badge: 'PRO', price: const SizedBox.shrink(), description: TxText.t('pro_features'), accent: TxColors.gold, ownedLabel: ent.pro ? _t('Pro aktif', 'Pro actief', 'Pro aktiv', 'Pro active') : null),
                const SizedBox(height: 10),
                if (AppUpdateService.directChannel)
                  _notice(Icons.shop_outlined, TxColors.gold,
                      _t('Satın alma Google Play sürümünde açılır. Bu telefonda deneme APK’sı kurulu olduğu için fiyat görünmüyor.', 'Kopen kan in de Google Play-versie. Op deze telefoon staat de test-APK, daarom zie je geen prijs.',
                          'Kaufen geht in der Google-Play-Version. Auf diesem Handy ist die Test-APK installiert, daher fehlt der Preis.', 'Purchases open in the Google Play version. This phone has the test APK, so no price is shown.'))
                else if (billing.status == CatalogStatus.error)
                  _errorCard()
                else
                  _notice(Icons.public_off_rounded, TxColors.muted,
                      _t('Plus ve Pro paketleri bulunduğun Google Play ülkesinde henüz satışta değil.', 'Plus en Pro zijn nog niet beschikbaar in jouw Google Play-land.',
                          'Plus und Pro sind in deinem Google-Play-Land noch nicht verfügbar.', 'Plus and Pro are not yet available in your Google Play country.')),
              ]
              else ...[
                if (c.plus != null) ...[
                  _planCard(
                    title: 'TeoriX Plus',
                    badge: TxText.t('one_time').toUpperCase(),
                    price: Text(c.plus!.regular.formattedPrice, style: _priceStyle(TxColors.blue)),
                    description: TxText.t('plus_features'),
                    accent: TxColors.blue,
                    plan: ent.plus ? null : c.plus,
                    ownedLabel: ent.plus ? _t('Sahipsin', 'In bezit', 'Gekauft', 'Owned') : null,
                  ),
                  const SizedBox(height: 10),
                ],
                for (final p in c.pro) ...[
                  _planCard(
                    title: _planTitle(p),
                    badge: identical(p, best)
                        ? _t('EN AVANTAJLI', 'BESTE KEUZE', 'BESTER WERT', 'BEST VALUE')
                        : (c.savingPercent(p) != null
                            ? _t('%${c.savingPercent(p)} TASARRUF', '${c.savingPercent(p)}% VOORDEEL', '${c.savingPercent(p)} % SPAREN', 'SAVE ${c.savingPercent(p)}%')
                            : 'PRO'),
                    price: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                      Text('${p.regular.formattedPrice} / ${_period(p.regular.billingPeriod)}', style: _priceStyle(identical(p, best) ? TxColors.gold : TxColors.purple)),
                      if (identical(p, best) && c.savingPercent(p) != null)
                        Text(_t('Aylığa göre %${c.savingPercent(p)} tasarruf', '${c.savingPercent(p)}% voordeliger dan maandelijks', '${c.savingPercent(p)} % günstiger als monatlich', '${c.savingPercent(p)}% cheaper than monthly'),
                            style: const TextStyle(color: TxColors.gold, fontSize: 13, fontWeight: FontWeight.w800)),
                      if (_promoText(p) != null)
                        Padding(
                          padding: const EdgeInsets.only(top: 6),
                          child: Text(_promoText(p)!, style: const TextStyle(color: TxColors.green, fontSize: 13, fontWeight: FontWeight.w800, height: 1.35)),
                        ),
                    ]),
                    description: TxText.t('pro_features'),
                    accent: identical(p, best) ? TxColors.gold : TxColors.purple,
                    plan: ent.pro ? null : p,
                    ownedLabel: ent.pro ? _t('Pro aktif', 'Pro actief', 'Pro aktiv', 'Pro active') : null,
                  ),
                  const SizedBox(height: 10),
                ],
              ],
              const SizedBox(height: 4),
              TxCard(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                const Text('Free / Plus / Pro', style: TextStyle(fontWeight: FontWeight.w900, fontSize: 17)),
                const SizedBox(height: 12),
                _row(_t('Temel dersler ve normal açıklamalar', 'Basislessen en normale uitleg', 'Grundlektionen und normale Erklärungen', 'Core lessons & normal explanations'), 'Free', TxColors.green),
                _row(_t('Günde 3 tam deneme + 3 akıllı açıklama', '3 volledige examens + 3 slimme uitleg per dag', '3 vollständige Prüfungen + 3 smarte Erklärungen pro Tag', '3 full tests + 3 smart explanations per day'), 'Free', TxColors.green),
                _row(_t('Banner ve geçiş reklamı yok + tam tabela oyunu', 'Geen banners of tussenadvertenties + volledig bordenspel', 'Keine Banner- oder Zwischenwerbung + komplettes Zeichen-Spiel', 'No banner or interstitial ads + full sign game'), 'Plus', TxColors.blue),
                _row(_t('Günde 6 tam deneme + 8 akıllı açıklama (istersen ödüllü reklamla ek hak)', '6 volledige examens + 8 slimme uitleg per dag (optioneel extra via beloningsadvertentie)', '6 vollständige Prüfungen + 8 smarte Erklärungen pro Tag (optional mehr per Belohnungswerbung)', '6 full tests + 8 smart explanations per day (optional extras via rewarded ads)'), 'Plus', TxColors.blue),
                _row(_t('Sınırsız tam deneme', 'Onbeperkte volledige examens', 'Unbegrenzte vollständige Prüfungen', 'Unlimited full tests'), 'Pro', TxColors.purple),
                _row(_t('Kişiye özel yanlış denemeleri', 'Persoonlijke foutentests', 'Persönliche Fehlertests', 'Personal mistake tests'), 'Pro', TxColors.purple),
                _row(_t('Gelişmiş hazırlık analizi', 'Uitgebreide voorbereidingsanalyse', 'Erweiterte Bereitschaftsanalyse', 'Advanced readiness analysis'), 'Pro', TxColors.purple),
                _row(_t('Akıllı Öğretmen • tüm şıklar, kaynak ve konu tekrarı', 'Slimme Leraar • alle opties, bron en onderwerptraining', 'Smarter Lehrer • alle Optionen, Quelle und Thementraining', 'Smart Teacher • all options, source and topic drill'), 'Pro', TxColors.purple),
                _row(_t('Son 48 Saat modu', 'Laatste 48 Uur-modus', 'Letzte 48 Stunden', 'Final 48 Hours mode'), 'Pro', TxColors.purple),
              ])),
              const SizedBox(height: 16),
              Text(
                _t(
                  'Ödeme Google Play hesabın üzerinden alınır. Pro aboneliği, dönem bitmeden en az 24 saat önce iptal edilmezse seçtiğin dönemle aynı ücretle otomatik yenilenir. Aboneliğini Google Play > Ödemeler ve abonelikler bölümünden yönetebilir veya iptal edebilirsin. Fiyatlar Google Play ülkene göre gösterilir.',
                  'Betaling via je Google Play-account. Pro wordt automatisch verlengd tegen dezelfde prijs, tenzij je minstens 24 uur voor het einde van de periode opzegt. Beheer of annuleer via Google Play > Betalingen en abonnementen. Prijzen volgens je Google Play-land.',
                  'Die Zahlung erfolgt über dein Google-Play-Konto. Pro verlängert sich automatisch zum gleichen Preis, sofern du nicht mindestens 24 Stunden vor Ablauf kündigst. Verwalten oder kündigen unter Google Play > Zahlungen und Abos. Preise gemäß deinem Google-Play-Land.',
                  'Payment is charged to your Google Play account. Pro renews automatically at the same price unless cancelled at least 24 hours before the period ends. Manage or cancel in Google Play > Payments & subscriptions. Prices follow your Google Play country.',
                ),
                key: const ValueKey('privacy_legal_paywall_note_v121'),
                textAlign: TextAlign.center,
                style: const TextStyle(color: TxColors.muted, fontSize: 12, height: 1.45),
              ),
              Center(
                child: Wrap(alignment: WrapAlignment.center, children: [
                  TextButton.icon(
                    onPressed: () => Navigator.push(context, MaterialPageRoute(builder: (_) => const LegalScreen())),
                    icon: const Icon(Icons.privacy_tip_outlined, size: 18),
                    label: Text(_t('Gizlilik ve Koşullar', 'Privacy en voorwaarden', 'Datenschutz und AGB', 'Privacy & Terms')),
                  ),
                  if (ent.pro)
                    TextButton.icon(
                      onPressed: _manageSubscription,
                      icon: const Icon(Icons.manage_accounts_rounded, size: 18),
                      label: Text(_t('Aboneliği yönet', 'Abonnement beheren', 'Abo verwalten', 'Manage subscription')),
                    ),
                ]),
              ),
              TextButton.icon(
                onPressed: () async {
                  final messenger = ScaffoldMessenger.of(context);
                  final ok = await ent.restore();
                  if (!mounted) return;
                  messenger.showSnackBar(SnackBar(
                      content: Text(ok
                          ? _t('Satın alımların geri yüklendi.', 'Aankopen hersteld.', 'Käufe wiederhergestellt.', 'Purchases restored.')
                          : _t('Bu Google hesabında geri yüklenecek satın alma bulunamadı.', 'Geen aankopen gevonden op dit Google-account.',
                              'Keine Käufe auf diesem Google-Konto gefunden.', 'No purchases found on this Google account.'))));
                },
                icon: const Icon(Icons.restore_rounded),
                label: Text(TxText.t('restore_purchases')),
              ),
              if (kDebugMode) ...[
                const Divider(height: 28),
                const Text('DEBUG ONLY', textAlign: TextAlign.center, style: TextStyle(color: TxColors.muted, fontSize: 12)),
                Wrap(alignment: WrapAlignment.center, spacing: 8, children: [
                  TextButton(onPressed: () => ent.setDebugEntitlements(pro: false, plus: false), child: const Text('Free')),
                  TextButton(onPressed: () => ent.setDebugEntitlements(pro: false, plus: true), child: const Text('Plus')),
                  TextButton(onPressed: () => ent.setDebugEntitlements(pro: true, plus: true), child: const Text('Pro')),
                ]),
              ],
            ],
          ),
        ),
      ),
    );
  }

  TextStyle _priceStyle(Color c) => TextStyle(color: c, fontSize: 24, fontWeight: FontWeight.w900);

  Widget _loadingCard() => TxCard(
        child: Column(children: [
          const SizedBox(height: 6),
          const CircularProgressIndicator(),
          const SizedBox(height: 12),
          Text(_t('Güncel fiyatlar Google Play\'den alınıyor…', 'Actuele prijzen worden opgehaald bij Google Play…', 'Aktuelle Preise werden von Google Play geladen…', 'Loading current prices from Google Play…'),
              textAlign: TextAlign.center, style: const TextStyle(color: TxColors.muted)),
          const SizedBox(height: 6),
        ]),
      );

  Widget _errorCard() => TxCard(
        child: Column(children: [
          const Icon(Icons.cloud_off_rounded, color: TxColors.muted, size: 34),
          const SizedBox(height: 8),
          Text(_t('Google Play\'e bağlanılamadı. Fiyatları göstermek için internet bağlantını ve Google Play\'i kontrol edip tekrar dene.', 'Kan geen verbinding maken met Google Play. Controleer je verbinding en probeer opnieuw.',
              'Keine Verbindung zu Google Play. Prüfe deine Verbindung und versuche es erneut.', 'Could not connect to Google Play. Check your connection and try again.'),
              textAlign: TextAlign.center, style: const TextStyle(color: TxColors.muted, height: 1.4)),
          const SizedBox(height: 10),
          FilledButton.icon(onPressed: () => billing.loadCatalog(force: true), icon: const Icon(Icons.refresh_rounded), label: Text(_t('Yeniden dene', 'Opnieuw proberen', 'Erneut versuchen', 'Try again'))),
        ]),
      );

  Widget _notice(IconData icon, Color color, String text) => TxCard(
        child: Row(children: [
          Icon(icon, color: color),
          const SizedBox(width: 10),
          Expanded(child: Text(text, style: const TextStyle(color: TxColors.muted, height: 1.4))),
        ]),
      );

  Widget _planCard({
    required String title,
    required String badge,
    required Widget price,
    required String description,
    required Color accent,
    StorePlan? plan,
    String? ownedLabel,
  }) {
    final key = plan == null ? null : '${plan.productId}:${plan.basePlanId ?? ''}';
    final busy = billing.busyKey != null;
    return TxCard(
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Row(children: [
          Expanded(child: Text(title, style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w900))),
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 5),
            decoration: BoxDecoration(color: accent.withValues(alpha: .14), borderRadius: BorderRadius.circular(99)),
            child: Text(badge, style: TextStyle(color: accent, fontSize: 11, fontWeight: FontWeight.w900)),
          ),
        ]),
        const SizedBox(height: 7),
        price,
        const SizedBox(height: 7),
        Text(description, style: const TextStyle(color: TxColors.muted, height: 1.4)),
        if (plan != null) ...[
          const SizedBox(height: 12),
          SizedBox(
            width: double.infinity,
            child: FilledButton(
              onPressed: busy ? null : () => _buy(plan),
              child: billing.busyKey == key
                  ? const SizedBox(width: 20, height: 20, child: CircularProgressIndicator(strokeWidth: 2))
                  : Text(title),
            ),
          ),
        ] else if (ownedLabel != null) ...[
          const SizedBox(height: 12),
          Row(children: [
            const Icon(Icons.verified_rounded, color: TxColors.green, size: 18),
            const SizedBox(width: 6),
            Text(ownedLabel, style: const TextStyle(color: TxColors.green, fontWeight: FontWeight.w900)),
          ]),
        ],
      ]),
    );
  }

  Widget _row(String title, String plan, Color color) => Padding(
        padding: const EdgeInsets.symmetric(vertical: 5),
        child: Row(children: [
          Icon(Icons.check_circle_rounded, color: color, size: 18),
          const SizedBox(width: 8),
          Expanded(child: Text(title, style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w700))),
          Text(plan, style: TextStyle(color: color, fontSize: 12.5, fontWeight: FontWeight.w900)),
        ]),
      );
}
