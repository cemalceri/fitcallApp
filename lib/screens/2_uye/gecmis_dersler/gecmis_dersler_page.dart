import 'package:fitcall/common/routes.dart';
import 'package:fitcall/screens/1_common/ogrenme/ogrenme_butonu.dart';
import 'package:fitcall/screens/1_common/ogrenme/ogrenme_gorevi.dart';
// lib/screens/2_uye/gecmis_dersler/gecmis_dersler_page.dart
// ignore_for_file: use_build_context_synchronously

import 'package:fitcall/models/2_uye/gecmis_ders_model.dart';
import 'package:fitcall/models/5_etkinlik/etkinlik_model.dart';
import 'package:fitcall/screens/1_common/widgets/show_message_widget.dart';
import 'package:fitcall/screens/2_uye/gecmis_dersler/widgets/gecmis_dersler_listesi.dart';
import 'package:fitcall/screens/2_uye/takvim/widgets/ders_degerlendirme_popup.dart';
import 'package:fitcall/services/uye/gecmis_ders_arama.dart';
import 'package:fitcall/services/core/storage_service.dart';
import 'package:fitcall/services/uye/uye_api_service.dart';
import 'package:fitcall/screens/1_common/widgets/bos_durum.dart';
import 'package:fitcall/screens/1_common/widgets/iskelet.dart';
import 'package:fitcall/screens/1_common/widgets/yukleme_hatasi.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter/services.dart';
import 'package:fitcall/common/tarih_util.dart';

class GecmisDerslerPage extends StatefulWidget {
  const GecmisDerslerPage({super.key});

  @override
  State<GecmisDerslerPage> createState() => _GecmisDerslerPageState();
}

class _GecmisDerslerPageState extends State<GecmisDerslerPage> {
  final List<GecmisDersModel> _dersler = [];
  DateTime? _enEskiBaslangic; // yüklenen pencerenin başlangıcı
  bool _isLoading = true;
  bool _isLoadingMore = false;
  bool _dahaEskiVarMi = true;

  /// Son yükleme başarısızsa mesajı; liste boşken "ders yok" yerine çizilir.
  String? _hata;
  int _userId = 0;

  @override
  void initState() {
    super.initState();
    _ilkYukleme();
  }

  Future<void> _ilkYukleme() async {
    _userId = await SecureStorageService.getValue('user_id') ?? 0;
    await _yukle();
  }

  Future<void> _yukle() async {
    setState(() {
      _isLoading = true;
      _hata = null;
    });
    try {
      final res = await UyeApiService.getGecmisDersler();
      if (!mounted) return;
      setState(() {
        _dersler
          ..clear()
          ..addAll(res.data?.dersler ?? const []);
        _enEskiBaslangic = res.data?.baslangic;
        _dahaEskiVarMi = true;
        _isLoading = false;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _isLoading = false;
        _hata = YuklemeHatasi.mesaj(e);
      });
      // Eldeki liste duruyorsa yenilemenin başarısız olduğu söylenir.
      if (_dersler.isNotEmpty) ShowMessage.error(context, _hata!);
    }
  }

  Future<void> _dahaEskiYukle() async {
    final mevcutBaslangic = _enEskiBaslangic;
    if (mevcutBaslangic == null || _isLoadingMore) return;

    setState(() => _isLoadingMore = true);
    try {
      final sonuc = await dahaEskiDersler(
        mevcutBaslangic,
        getir: (bas, bit) async =>
            (await UyeApiService.getGecmisDersler(baslangic: bas, bitis: bit))
                .data
                ?.dersler ??
            const [],
      );
      if (!mounted) return;
      final mevcutIds = _dersler.map((d) => d.id).toSet();
      setState(() {
        _dersler.addAll(sonuc.dersler.where((d) => !mevcutIds.contains(d.id)));
        _enEskiBaslangic = sonuc.baslangic;
        _dahaEskiVarMi = sonuc.dersler.isNotEmpty;
        _isLoadingMore = false;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() => _isLoadingMore = false);
      ShowMessage.error(context, 'Daha eski dersler yüklenemedi');
    }
  }

  void _degerlendirmeAc(GecmisDersModel ders) {
    HapticFeedback.lightImpact();
    final now = simdiKulup();
    // Popup EtkinlikModel bekliyor; geçmiş ders kaydından asgari model kurulur
    final etkinlik = EtkinlikModel(
      id: ders.id,
      uyeList: const [],
      kortId: 0,
      kortAdi: ders.kortAdi,
      baslangicTarihSaat: ders.baslangicTarihSaat,
      bitisTarihSaat: ders.bitisTarihSaat,
      seviye: ders.seviye,
      iptalMi: ders.iptalMi,
      isActive: true,
      isDeleted: false,
      createdAt: now,
      updatedAt: now,
      antrenorAdi: ders.antrenorAdi,
      urunAdi: ders.urunAdi,
      iptalEdenAdi: ders.iptalEdenAdi.isEmpty ? null : ders.iptalEdenAdi,
    );
    DersDegerlendirmePopup.show(
      context: context,
      ders: etkinlik,
      userId: _userId,
      onSuccess: _yukle,
    );
  }

  @override
  Widget build(BuildContext context) {
    final colorScheme = Theme.of(context).colorScheme;

    return Scaffold(
      appBar: AppBar(
        title: const Text('Geçmiş Derslerim'),
        actions: [
          OgrenmeButonu(
            sayfa: OgrenmeSayfasi.uyeGecmisDersler,
            sssRotasi: routeEnums[SayfaAdi.yardim]!,
          ),
          const SizedBox(width: 4),
        ],
        centerTitle: true,
      ),
      body: _isLoading
          ? const IskeletListe()
          : RefreshIndicator(
              onRefresh: _yukle,
              child: _dersler.isNotEmpty
                  ? GecmisDerslerListesi(
                      dersler: _dersler,
                      onDegerlendir: _degerlendirmeAc,
                      footer: _dahaEskiButonu(colorScheme),
                    )
                  : _hata != null
                      ? YuklemeHatasi(
                          baslik: 'Geçmiş dersler alınamadı',
                          aciklama: _hata!,
                          onTekrar: _yukle,
                        )
                      : _bosDurum(colorScheme),
            ),
    );
  }

  Widget _bosDurum(ColorScheme colorScheme) {
    return ListView(
      physics: const AlwaysScrollableScrollPhysics(),
      children: [
        const SizedBox(height: 120),
        const BosDurum(
          ikon: Icons.history_rounded,
          baslik: 'Son 30 günde ders yok',
          aciklama: 'Katıldığın dersler burada listelenir. '
              'Daha eski kayıtlar için aşağıdaki butonu kullanabilirsin.',
        ),
        const SizedBox(height: 8),
        Center(child: _dahaEskiButonu(colorScheme)),
      ],
    );
  }

  Widget _dahaEskiButonu(ColorScheme colorScheme) {
    if (!_dahaEskiVarMi) {
      return Padding(
        padding: const EdgeInsets.symmetric(vertical: 16),
        child: Center(
          child: Text(
            'Daha eski kayıt bulunamadı',
            style: TextStyle(fontSize: 13, color: colorScheme.onSurfaceVariant),
          ),
        ),
      );
    }
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 12),
      child: Center(
        child: _isLoadingMore
            // Sonraki sayfa: iskelet satırı (bölüm yüklemesinde halka yok).
            ? const IskeletListe(satirSayisi: 1, kaydirilabilir: false)
            : OutlinedButton.icon(
                onPressed: _dahaEskiYukle,
                icon: const Icon(Icons.expand_more_rounded),
                label: const Text('Daha eski dersleri göster'),
              ),
      ),
    );
  }
}
