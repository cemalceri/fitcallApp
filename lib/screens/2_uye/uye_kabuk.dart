// lib/screens/2_uye/uye_kabuk.dart

import 'package:fitcall/common/routes.dart';
import 'package:fitcall/models/1_common/event/event_model.dart';
import 'package:fitcall/screens/1_common/acilis_popup/acilis_popuplari.dart';
import 'package:fitcall/screens/1_common/ogrenme/hedefler.dart';
import 'package:fitcall/screens/1_common/ogrenme/ogrenme_hedefi.dart';
import 'package:fitcall/screens/1_common/widgets/erisim_kisitli.dart';
import 'package:fitcall/screens/1_common/widgets/iskelet.dart';
import 'package:fitcall/screens/1_common/widgets/kabuk_alt_bar.dart';
import 'package:fitcall/screens/1_common/widgets/kabuk_menusu.dart';
import 'package:fitcall/screens/1_common/widgets/sekme_gecmisi.dart';
import 'package:fitcall/screens/1_common/widgets/show_message_widget.dart';
import 'package:fitcall/screens/2_uye/home/uye_home_page.dart';
import 'package:fitcall/screens/2_uye/home/widgets/uye_drawer.dart';
import 'package:fitcall/screens/2_uye/profil/profil_page.dart';
import 'package:fitcall/screens/2_uye/takvim/uye_takvim_page.dart';
import 'package:fitcall/screens/6_muhasebe/muhasebe_page.dart';
import 'package:fitcall/services/core/qr_code_api_service.dart';
import 'package:fitcall/services/core/storage_service.dart';
import 'package:material_ui/material_ui.dart';
import 'package:fitcall/screens/1_common/ogrenme/ogrenme_modu.dart';

/// Üyenin kalıcı sekme kabuğu.
///
/// Sekmeler `IndexedStack` içinde yaşar: sekme değiştirince sayfa yeniden
/// kurulmaz, kaydırma konumu ve yüklenmiş veri korunur. Ana sayfa ilk sekme —
/// eski barda ana sayfaya dönüş yolu yoktu, geri okuyla çıkılıyordu.
///
/// Ana hesap zorunluluğu: rota guard'ı (`myRouteGenerator`) yalnız
/// `Navigator` üzerinden geçen açılışlarda çalışır; sekme geçişi Navigator
/// kullanmadığı için Hareketler/Hesabım sekmelerinin kontrolü burada yapılır.
///
/// Sol menü de kabukta: her sekmenin başlığından ([KabukMenuButonu]) ve
/// kenardan kaydırarak açılır; yalnız ana sayfaya bağlı değil.
class UyeKabuk extends StatefulWidget {
  /// Açılışta seçili sekme (bildirim yönlendirmeleri için).
  final int baslangicSekmesi;

  const UyeKabuk({super.key, this.baslangicSekmesi = 0});

  @override
  State<UyeKabuk> createState() => _UyeKabukState();
}

class _UyeKabukState extends State<UyeKabuk> with WidgetsBindingObserver {
  final GlobalKey<ScaffoldState> _scaffoldKey = GlobalKey<ScaffoldState>();

  late int _aktif = widget.baslangicSekmesi;

  /// Geri tuşu bir önceki sekmeye döner; geçmiş yoksa uygulama kapanır.
  final _gecmis = SekmeGecmisi();

  // Sol menünün bilgileri.
  String _uyeAdi = '';
  int? _userId;
  EventModel? _aktifEvent;

  /// Doluysa uygulama QR'ı kapalı (bilet gerektiren etkinlik sürüyor): alt
  /// bardaki QR butonu pasif görünür, dokununca bu mesaj gösterilir. Asıl
  /// kapatma sunucuda; bu yalnız görünüm, eski sürümler de turnikede reddedilir.
  String? _qrKapaliMesaji;

  /// Ana hesap mı — cihazdaki profilden asenkron okunuyor, bilinene kadar
  /// null. Varsayılan `true` olduğunda alt profil ilk karelerde Hareketler /
  /// Hesabım sayfasını kurup `initState`'teki API çağrılarını atıyordu;
  /// varsayılan kapalı tarafta olmalı.
  bool? _anaHesap;

  /// Ağır sekmeler ilk açılışta kurulur; hiç girilmemiş sekme API çağırmasın
  /// diye `IndexedStack` çocukları tembel oluşturulur.
  final Set<int> _acilanlar = {};

  @override
  void initState() {
    super.initState();
    _acilanlar.add(_aktif);
    WidgetsBinding.instance.addObserver(this);
    _anaHesapKontrol();
    _menuBilgileriniYukle();
    _qrDurumuKontrol();
    // Doğum günü / popup duyurusu — açılış başına en fazla bir tane.
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) AcilisPopuplari.calistir(context);
    });
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  /// Etkinlik başlarken uygulama arka planda açık kalmış olabilir.
  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) _qrDurumuKontrol();
  }

  Future<void> _qrDurumuKontrol() async {
    try {
      final sonuc = await QrCodeApiService.getirUyeQrDurumuApi();
      final durum = sonuc.data;
      if (!mounted || durum == null) return;
      setState(() => _qrKapaliMesaji =
          durum.acik ? null : (durum.mesaj ?? _varsayilanQrKapaliMesaji));
    } catch (_) {
      // Okunamazsa buton açık kalır; QR sayfası sunucunun mesajını gösterir.
    }
  }

  static const _varsayilanQrKapaliMesaji =
      'Etkinlik süresince turnike geçişleri mobil uygulamaya kapalıdır.';

  void _qrAc() {
    final mesaj = _qrKapaliMesaji;
    if (mesaj != null) {
      ShowMessage.warning(context, mesaj, duration: const Duration(seconds: 5));
      _qrDurumuKontrol(); // etkinlik bitmişse buton açılsın
      return;
    }
    Navigator.pushNamed(context, routeEnums[SayfaAdi.qrKodKayit]!);
  }

  Future<void> _menuBilgileriniYukle() async {
    final uye = await StorageService.uyeBilgileriniGetir();
    if (uye != null && mounted) setState(() => _uyeAdi = uye.adi);
    await _aktifEventKontrol();
  }

  /// Menüdeki "Event / Davet" satırı. Menü her açıldığında tazelenir; event
  /// sayfasından dönünce de.
  Future<void> _aktifEventKontrol() async {
    try {
      final userId = _userId ?? await StorageService.getUserId();
      if (userId == null || userId <= 0) return;
      _userId = userId;
      final result = await QrCodeApiService.getirEventAktifApi(userId: userId);
      if (mounted) setState(() => _aktifEvent = result.data);
    } catch (_) {
      // Sessizce başarısız ol; satır görünmez.
    }
  }

  Future<void> _anaHesapKontrol() async {
    bool anaHesap;
    try {
      final profil = await StorageService.uyeProfilBilgileriniGetir();
      anaHesap = profil?.anaHesap ?? false;
    } catch (_) {
      // Güvenli depo okunamazsa (Android'de BAD_DECRYPT) ya da kayıt bozuksa
      // kapalı tarafta kal: aksi halde `_anaHesap` sonsuza kadar null kalır
      // ve sekme kalıcı iskelette donardı. Rota guard'ı da böyle davranıyor.
      anaHesap = false;
    }
    if (!mounted) return;
    setState(() => _anaHesap = anaHesap);
  }

  static const _anaHesapGerektiren = {2, 3}; // Hareketler, Hesabım

  Widget _sayfa(int indeks) {
    if (!_acilanlar.contains(indeks)) return const SizedBox.shrink();
    if (_anaHesapGerektiren.contains(indeks)) {
      // Bilinene kadar sayfa KURULMAZ: alt profilin görmemesi gereken
      // ekranın API çağrıları bir kare için de olsa gitmesin.
      if (_anaHesap == null) return const IskeletListe();
      if (!_anaHesap!) return const ErisimKisitli(geriButonu: false);
    }
    return switch (indeks) {
      0 => const UyeHomePage(),
      1 => const DersListesiPage(),
      2 => const MuhasebePage(),
      _ => const ProfilePage(),
    };
  }

  void _sekmeyeGec(int i, {bool geri = false}) {
    if (!geri) _gecmis.kaydet(_aktif, i);
    setState(() {
      _aktif = i;
      _acilanlar.add(i);
    });
  }

  @override
  Widget build(BuildContext context) {
    // Geri tuşu bir önceki sekmeye döner; önceki yoksa uygulama kapanır
    // (tüm kabuklarda aynı, SekmeGecmisi).
    return PopScope(
      canPop: _gecmis.kapatabilir(_aktif),
      onPopInvokedWithResult: (didPop, _) {
        // Rehber açıkken geri tuşu yalnız rehberi kapatır.
        if (!didPop && !OgrenmeModu.ornek.acik) {
          _sekmeyeGec(_gecmis.geriHedefi(), geri: true);
        }
      },
      child: Scaffold(
        key: _scaffoldKey,
        drawer: UyeDrawer(
          uyeAdi: _uyeAdi,
          aktifEvent: _aktifEvent,
          userId: _userId,
          onEventReturn: _aktifEventKontrol,
        ),
        onDrawerChanged: (acik) {
          if (acik) _aktifEventKontrol();
        },
        body: KabukMenusu(
          menuyuAc: () => _scaffoldKey.currentState?.openDrawer(),
          aktifSekme: () => _aktif,
          sekmeyeGec: _sekmeyeGec,
          child: IndexedStack(
            index: _aktif,
            children: List.generate(4, _sayfa),
          ),
        ),
        bottomNavigationBar: OgrenmeHedefi(
          id: Hedef.uyeAltBar,
          child: KabukAltBar(
            aktifIndeks: _aktif,
            onSekme: _sekmeyeGec,
            onMerkez: _qrAc,
            merkezPasif: _qrKapaliMesaji != null,
            sekmeler: const [
              KabukSekmesi(
                ikon: Icons.home_outlined,
                seciliIkon: Icons.home_rounded,
                etiket: 'Ana Sayfa',
              ),
              KabukSekmesi(
                ikon: Icons.calendar_month_outlined,
                seciliIkon: Icons.calendar_month_rounded,
                etiket: 'Takvim',
              ),
              KabukSekmesi(
                ikon: Icons.account_balance_wallet_outlined,
                seciliIkon: Icons.account_balance_wallet_rounded,
                etiket: 'Hareketler',
              ),
              KabukSekmesi(
                ikon: Icons.person_outline_rounded,
                seciliIkon: Icons.person_rounded,
                etiket: 'Hesabım',
              ),
            ],
          ),
        ),
      ),
    );
  }
}
