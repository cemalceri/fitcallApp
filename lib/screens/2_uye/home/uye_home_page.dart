// lib/screens/2_uye/home/uye_home_page.dart
// ignore_for_file: use_build_context_synchronously

import 'package:fitcall/screens/1_common/ogrenme/hedefler.dart';
import 'package:fitcall/screens/1_common/ogrenme/ilk_giris_karti.dart';
import 'package:fitcall/screens/1_common/ogrenme/ogrenme_hedefi.dart';
import 'dart:convert';
import 'package:fitcall/models/1_common/duyuru_model.dart';
import 'package:fitcall/models/2_uye/uye_home_ozet_model.dart';
import 'package:fitcall/models/2_uye/uye_odul_model.dart';
import 'package:fitcall/models/3_antrenor/home_card_model.dart';
import 'package:fitcall/models/5_etkinlik/etkinlik_model.dart';
import 'package:fitcall/models/4_auth/uye_kullanici_model.dart';
import 'package:fitcall/screens/1_common/widgets/kabuk_menusu.dart';
import 'package:fitcall/screens/1_common/widgets/show_message_widget.dart';
import 'package:fitcall/screens/2_uye/home/widgets/duyuru_carousel.dart';
import 'package:fitcall/screens/2_uye/home/widgets/flutter_uye_header.dart';
import 'package:fitcall/screens/2_uye/home/widgets/flutter_uye_next_lesson_card.dart';
import 'package:fitcall/screens/2_uye/home/widgets/uye_odul_sayaci.dart';
import 'package:fitcall/screens/2_uye/home/widgets/uye_ozet_serit.dart';
import 'package:fitcall/screens/3_antrenor/home/widgets/info_cards_carousel.dart';
import 'package:fitcall/services/api_exception.dart';
import 'package:fitcall/services/core/duyuru_api_service.dart';
import 'package:fitcall/services/core/storage_service.dart';
import 'package:fitcall/services/etkinlik/takvim_service.dart';
import 'package:fitcall/services/notification/notification_service.dart';
import 'package:fitcall/services/uye/uye_api_service.dart';
import 'package:fitcall/services/uye/uye_odul_service.dart';
import 'package:fitcall/screens/1_common/widgets/iskelet.dart';
import 'package:fitcall/screens/1_common/widgets/baslik_bandi.dart';
import 'package:material_ui/material_ui.dart';
import 'package:fitcall/common/tarih_util.dart';

/// [an]dan sonra başlayan ilk ders; iptal edilenler sayılmaz (takvim ucu
/// onları da döndürür).
@visibleForTesting
EtkinlikModel? siradakiDers(List<EtkinlikModel> dersler, DateTime an) {
  EtkinlikModel? ilk;
  for (final d in dersler) {
    if (d.iptalMi || !d.baslangicTarihSaat.isAfter(an)) continue;
    if (ilk == null || d.baslangicTarihSaat.isBefore(ilk.baslangicTarihSaat)) {
      ilk = d;
    }
  }
  return ilk;
}

class UyeHomePage extends StatefulWidget {
  const UyeHomePage({super.key});

  @override
  State<UyeHomePage> createState() => _UyeHomePageState();
}

class _UyeHomePageState extends State<UyeHomePage> {
  // Haftalık ders verileri
  bool _loadingWeek = true;
  EtkinlikModel? _nextLesson;

  // Profil ve kullanıcı
  bool _hasMultipleProfiles = false;
  // Profil okunana dek kapalı: alt profile ana hesap rehberleri sunulmasın.
  bool _anaHesap = false;
  String _uyeAdi = "";

  // Duyurular
  List<DuyuruModel> _duyurular = [];
  bool _loadingDuyurular = true;

  // Özet şeridi + yapılacaklar kartları
  UyeHomeOzetModel? _homeOzet;
  bool _loadingOzet = true;

  // Turnike geçiş sayacı (kahve ödülü)
  OdulDurumModel? _odulDurum;
  bool _loadingOdul = true;

  @override
  void initState() {
    super.initState();
    NotificationService.refreshUnreadCount();
    _initData();
  }

  Future<void> _initData() async {
    await Future.wait([
      _loadUyeAdi(),
      _checkProfiles(),
      _fetchWeek(),
      _fetchDuyurular(),
      _fetchHomeOzet(),
      _fetchOdulDurumu(),
    ]);
  }

  Future<void> _fetchOdulDurumu() async {
    try {
      final result = await UyeOdulService.getOdulDurumu();
      if (!mounted) return;
      setState(() {
        _odulDurum = result.data;
        _loadingOdul = false;
      });
    } catch (_) {
      // Sayaç alınamazsa kart gizlenir; ana sayfa çalışmaya devam eder
      if (!mounted) return;
      setState(() => _loadingOdul = false);
    }
  }

  /// "Ödülü al": kod üretilir, kart bekleyen kod durumuna geçer.
  Future<void> _odulAl() async {
    try {
      final result = await UyeOdulService.odulTalepEt();
      if (!mounted) return;
      setState(() => _odulDurum = result.data);
      ShowMessage.success(context, result.mesaj);
    } on ApiException catch (e) {
      if (!mounted) return;
      ShowMessage.error(context, e.message);
      await _fetchOdulDurumu();
    } catch (e) {
      if (!mounted) return;
      ShowMessage.error(context, 'Ödül alınamadı: $e');
    }
  }

  Future<void> _fetchHomeOzet() async {
    try {
      final result = await UyeApiService.getUyeHomeOzet();
      if (!mounted) return;
      setState(() {
        _homeOzet = result.data;
        _loadingOzet = false;
      });
    } catch (_) {
      // Özet alınamazsa şerit/kartlar gizlenir; ana sayfa çalışmaya devam eder
      if (!mounted) return;
      setState(() => _loadingOzet = false);
    }
  }

  void _onYapilacakKartTap(HomeCardModel card) {
    if (card.actionRoute == null || card.actionRoute!.isEmpty) return;
    Navigator.pushNamed(context, card.actionRoute!,
            arguments: card.actionParams)
        .then((_) => _fetchHomeOzet());
  }

  Future<void> _loadUyeAdi() async {
    final uyeModel = await StorageService.uyeBilgileriniGetir();
    if (uyeModel != null && mounted) {
      setState(() => _uyeAdi = uyeModel.adi);
    }
  }

  Future<void> _checkProfiles() async {
    final jsonStr =
        await SecureStorageService.getValue<String>('kullanici_profiller');
    if (jsonStr != null) {
      final profiles = (jsonDecode(jsonStr) as List)
          .map((e) => KullaniciProfilModel.fromJson(e))
          .toList();
      if (profiles.length > 1 && mounted) {
        setState(() => _hasMultipleProfiles = true);
      }
    }
    // Alt profilde bakiye, paket ve bildirim sayfaları kapalı: rehber listesi buna göre süzülür.
    try {
      final profil = await StorageService.uyeProfilBilgileriniGetir();
      if (mounted) setState(() => _anaHesap = profil?.anaHesap ?? false);
    } catch (_) {
      if (mounted) setState(() => _anaHesap = false);
    }
  }

  /// Sıradaki ders bugünden ileriye aranır: içinde bulunulan haftaya bakınca
  /// haftanın son dersinden sonra "yaklaşan ders yok" yazıyordu.
  Future<void> _fetchWeek() async {
    try {
      final bugun = bugunKulup();
      final result = await TakvimService.getUyeDersProramiApi(
        start: bugun,
        end: bugun.add(const Duration(days: 30)),
      );
      final next = siradakiDers(result.data?.dersler ?? [], simdiKulup());

      if (!mounted) return;
      setState(() {
        _nextLesson = next;
        _loadingWeek = false;
      });
    } on ApiException catch (e) {
      if (!mounted) return;
      ShowMessage.error(context, e.message);
      setState(() => _loadingWeek = false);
    } catch (e) {
      if (!mounted) return;
      ShowMessage.error(context, 'Hata: $e');
      setState(() => _loadingWeek = false);
    }
  }

  Future<void> _fetchDuyurular() async {
    try {
      final result = await DuyuruService.getAktifDuyurular(
        hedefKitle: 'uyeler',
      );
      if (!mounted) return;
      setState(() {
        _duyurular = result.data ?? [];
        _loadingDuyurular = false;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() => _loadingDuyurular = false);
    }
  }

  Future<void> _onRefresh() async {
    await Future.wait([
      _fetchWeek(),
      _fetchDuyurular(),
      _fetchHomeOzet(),
      _fetchOdulDurumu(),
    ]);
  }

  @override
  Widget build(BuildContext context) {
    final colorScheme = Theme.of(context).colorScheme;

    // Sol menü kabukta (UyeKabuk); her sekmeden açılır.
    return Scaffold(
      // Başlık bandı içerikle kayar; durum çubuğunun arkası başlık renginde
      // sabit kalır (RenkliDurumCubugu).
      body: RenkliDurumCubugu(
        child: RefreshIndicator(
          onRefresh: _onRefresh,
          child: CustomScrollView(
            // iOS'ta yukarı esneme renkli başlığın üstünde zemin rengi
            // bir boşluk açıyordu; başlık içerikle kaydığı için kenetli.
            physics: const ClampingScrollPhysics(
                parent: AlwaysScrollableScrollPhysics()),
            slivers: [
              // ========== HEADER ==========
              SliverToBoxAdapter(
                child: BaslikBandi(
                  ustGuvenliAlan: false,
                  padding: const EdgeInsets.only(bottom: 8),
                  child: UyeHeader(
                    uyeAdi: _uyeAdi,
                    hasMultipleProfiles: _hasMultipleProfiles,
                    anaHesap: _anaHesap,
                    onMenuTap: KabukMenusu.of(context),
                  ),
                ),
              ),

              SliverToBoxAdapter(
                child: IlkGirisKarti(
                  gorevId: 'uye.anaSayfa',
                  // Tur yükleme iskeleti ekrandayken canlı başlamaz.
                  hazir: !_loadingOzet &&
                      !_loadingWeek &&
                      !_loadingDuyurular &&
                      !_loadingOdul,
                ),
              ),

              // ========== ÖZET ŞERİDİ ==========
              SliverPadding(
                padding: const EdgeInsets.fromLTRB(16, 16, 16, 0),
                sliver: SliverToBoxAdapter(
                  child: OgrenmeHedefi(
                    id: Hedef.uyeOzet,
                    child: UyeOzetSerit(
                      ozet: _homeOzet?.ozet,
                      isLoading: _loadingOzet,
                    ),
                  ),
                ),
              ),

              // ========== TURNİKE SAYACI (KAHVE ÖDÜLÜ) ==========
              SliverPadding(
                padding: const EdgeInsets.fromLTRB(16, 12, 16, 0),
                sliver: SliverToBoxAdapter(
                  child: OgrenmeHedefi(
                    // Kart çizilmiyorsa (ödül tanımsız) kimlik verilmez.
                    id: (_odulDurum?.aktif ?? false) && !_loadingOdul
                        ? Hedef.uyeOdul
                        : null,
                    child: UyeOdulSayaci(
                      durum: _odulDurum,
                      isLoading: _loadingOdul,
                      onOdulAl: _odulAl,
                    ),
                  ),
                ),
              ),

              // ========== BEKLEYEN İŞLEMLER ==========
              SliverPadding(
                padding: const EdgeInsets.fromLTRB(16, 20, 0, 0),
                sliver: SliverToBoxAdapter(
                  child: OgrenmeHedefi(
                    id: (_homeOzet?.kartlar.isNotEmpty ?? false)
                        ? Hedef.uyeBekleyen
                        : null,
                    child: InfoCardsCarousel(
                      cards: _homeOzet?.kartlar ?? const [],
                      isLoading: _loadingOzet,
                      title: 'Bekleyen İşlemler',
                      hideWhenEmpty: true,
                      onCardTap: _onYapilacakKartTap,
                    ),
                  ),
                ),
              ),

              // ========== SONRAKİ DERS ==========
              SliverPadding(
                padding: const EdgeInsets.fromLTRB(16, 24, 16, 0),
                sliver: SliverToBoxAdapter(
                  child: OgrenmeHedefi(
                    id: Hedef.uyeSonrakiDers,
                    child: UyeNextLessonCard(
                      nextLesson: _nextLesson,
                      isLoading: _loadingWeek,
                    ),
                  ),
                ),
              ),

              // ========== DUYURULAR (Haftalık Program yerine) ==========
              SliverPadding(
                padding: const EdgeInsets.fromLTRB(16, 24, 16, 0),
                sliver: SliverToBoxAdapter(
                  child: OgrenmeHedefi(
                    id: Hedef.uyeDuyuru,
                    child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      // Başlık
                      Padding(
                        padding: const EdgeInsets.only(left: 4, bottom: 12),
                        child: Text(
                          'Duyurular',
                          style: TextStyle(
                            fontSize: 18,
                            fontWeight: FontWeight.bold,
                            color: colorScheme.onSurface,
                          ),
                        ),
                      ),
                      // İçerik
                      if (_loadingDuyurular)
                        _buildDuyuruLoading(colorScheme)
                      else if (_duyurular.isEmpty)
                        _buildDuyuruEmpty(colorScheme)
                      else
                        Padding(
                          padding: const EdgeInsets.symmetric(horizontal: 0),
                          child: OgrenmeHedefi(
                            id: Hedef.uyeDuyuruKarti,
                            child: DuyuruCarousel(
                              duyurular: _duyurular,
                              height: 210,
                            ),
                          ),
                        ),
                    ],
                  ),
                  ),
                ),
              ),

              // Alt boşluk
              const SliverPadding(
                padding: EdgeInsets.only(bottom: 24),
                sliver: SliverToBoxAdapter(child: SizedBox.shrink()),
              ),
            ],
          ),
        ),
      ),
    );
  }

  /// Duyuru yüklenirken gösterilecek widget
  Widget _buildDuyuruLoading(ColorScheme colorScheme) {
    return Container(
      height: 210,
      decoration: BoxDecoration(
        color: colorScheme.surface,
        borderRadius: BorderRadius.circular(20),
        border: Border.all(
          color: colorScheme.outlineVariant.withValues(alpha: 0.3),
        ),
      ),
      clipBehavior: Clip.antiAlias,
      child: const Parilti(
        child: IskeletKutu(
          genislik: double.infinity,
          yukseklik: 180,
          yaricap: 20,
        ),
      ),
    );
  }

  /// Duyuru yokken gösterilecek bilgilendirme kartı
  Widget _buildDuyuruEmpty(ColorScheme colorScheme) {
    return Container(
      padding: const EdgeInsets.all(24),
      decoration: BoxDecoration(
        color: colorScheme.surface,
        borderRadius: BorderRadius.circular(20),
        border: Border.all(color: colorScheme.outlineVariant),
      ),
      child: Row(
        children: [
          // İkon
          Container(
            padding: const EdgeInsets.all(14),
            decoration: BoxDecoration(
              color: colorScheme.primaryContainer,
              borderRadius: BorderRadius.circular(16),
            ),
            child: Icon(
              Icons.campaign_outlined,
              size: 32,
              color: colorScheme.onPrimaryContainer,
            ),
          ),
          const SizedBox(width: 16),
          // Metin
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'Hoş Geldiniz! 🎾',
                  style: TextStyle(
                    fontSize: 16,
                    fontWeight: FontWeight.bold,
                    color: colorScheme.onSurface,
                  ),
                ),
                const SizedBox(height: 4),
                Text(
                  'Güncel duyurular burada görünecek. Haberdar olmak için takipte kalın!',
                  style: TextStyle(
                    fontSize: 13,
                    color: colorScheme.onSurfaceVariant,
                    height: 1.4,
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}
