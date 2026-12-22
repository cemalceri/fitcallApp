// lib/screens/3_antrenor/takvim/antrenor_takvim_page.dart

import 'package:fitcall/screens/1_common/ogrenme/ogrenme_hedefi.dart';
import 'package:fitcall/screens/1_common/ogrenme/ogrenme_gorevi.dart';
import 'package:fitcall/screens/1_common/ogrenme/ogrenme_butonu.dart';
import 'package:fitcall/screens/1_common/ogrenme/hedefler.dart';
import 'package:fitcall/common/routes.dart';
import 'package:fitcall/common/tarih_util.dart';
import 'package:fitcall/models/dtos/takvim_dtos/week_takvim_data_dto.dart';
import 'package:fitcall/models/5_etkinlik/etkinlik_model.dart';
import 'package:fitcall/screens/1_common/widgets/kabuk_menusu.dart';
import 'package:fitcall/screens/1_common/widgets/show_message_widget.dart';
import 'package:fitcall/screens/1_common/widgets/spinner_widgets.dart';
import 'package:fitcall/screens/3_antrenor/takvim/widgets/cancelled_lesson_info_dialog.dart';
import 'package:fitcall/screens/3_antrenor/takvim/widgets/future_lesson_detail_dialog.dart';
import 'package:fitcall/services/antrenor/antrenor_api_service.dart';
import 'package:fitcall/services/core/storage_service.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter/services.dart';
import 'package:fitcall/screens/1_common/takvim/hafta_gun_secici.dart';
import 'package:fitcall/screens/1_common/takvim/takvim_ajanda.dart';
import 'package:fitcall/screens/1_common/takvim/takvim_zaman_cizelgesi.dart';
import 'package:fitcall/screens/1_common/widgets/alt_sayfa.dart';
import 'widgets/takvim_constants.dart';
import 'package:fitcall/screens/1_common/widgets/yukleme_hatasi.dart';
import 'widgets/lesson_approval_dialog.dart';
import 'widgets/lesson_block.dart';
import 'widgets/lesson_devir_dialog.dart';

class AntrenorTakvimPage extends StatefulWidget {
  const AntrenorTakvimPage({super.key});

  @override
  State<AntrenorTakvimPage> createState() => _AntrenorTakvimPageState();
}

class _AntrenorTakvimPageState extends State<AntrenorTakvimPage> {
  bool _isLoading = false;
  DateTime _focusedDay = simdiKulup();
  DateTime _selectedDay = simdiKulup();

  final Set<DateTime> _yuklenenGunler = {};

  /// Süren gün istekleri: aynı gün ikinci kez istenirse yenisi açılmaz,
  /// süren beklenir (bildirimden bugünün dersine gelince de liste hazır olur).
  final Map<DateTime, Future<void>> _surenGunler = {};

  /// Yüklenemeyen gün -> mesaj. Gün yüklenmiş sayılmaz; yeniden açılınca
  /// tekrar istenir.
  final Map<DateTime, String> _hataliGunler = {};
  final Map<DateTime, List<EtkinlikModel>> _gunlukDersler = {};
  final Map<DateTime, int> _gunlukDersSayilari = {};

  bool _routeArgsIslendiMi = false;

  /// Antrenör gününü ızgarada görmek ister; ajanda isteğe bağlı.
  bool _ajandaGorunumu = false;

  @override
  void initState() {
    super.initState();
    _prepare();
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_routeArgsIslendiMi) return;
    _routeArgsIslendiMi = true;

    // Bildirim yönlendirmesi: {tarih: 'YYYY-MM-DD', ders_id: int} argümanıyla
    // gelinirse ilgili günü açıp dersin dialogunu gösterir
    final args = ModalRoute.of(context)?.settings.arguments;
    if (args is Map) {
      final tarih = parseApiTarih(args['tarih']?.toString() ?? '');
      final dersId = int.tryParse(args['ders_id']?.toString() ?? '');
      if (tarih != null) {
        WidgetsBinding.instance.addPostFrameCallback((_) {
          _gunAcVeDersGoster(tarih, dersId);
        });
      }
    }
  }

  Future<void> _gunAcVeDersGoster(DateTime tarih, int? dersId) async {
    await _onDaySelected(tarih);
    if (dersId == null || !mounted) return;

    final dersler = _gunlukDersler[TimeUtils.normalizeDate(tarih)] ?? const [];
    for (final ders in dersler) {
      if (ders.id == dersId) {
        await _onLessonTap(ders);
        break;
      }
    }
  }

  Future<void> _prepare() async {
    setState(() => _isLoading = true);
    final today = TimeUtils.normalizeDate(simdiKulup());
    await _loadDay(today);
    setState(() => _isLoading = false);
  }

  /* ------------------------------- API ------------------------------------ */
  Future<void> _loadDay(DateTime day00) {
    if (_yuklenenGunler.contains(day00)) return Future.value();
    return _surenGunler[day00] ??= _gunuIste(day00).whenComplete(() {
      _surenGunler.remove(day00);
    });
  }

  Future<void> _gunuIste(DateTime day00) async {
    final start = day00;

    try {
      final antrenorBilgi = await StorageService.antrenorBilgileriniGetir();

      final r = await AntrenorApiService.antrenorLoadDay(
        start: start,
        antrenorId: antrenorBilgi?.id,
      );

      final AntrenorTakvimDataDto data =
          r.data ?? AntrenorTakvimDataDto(dersler: []);

      // Dersleri kaydet
      final dersler = data.dersler;

      _gunlukDersler[day00] = dersler;
      _gunlukDersSayilari[day00] = dersler.where((d) => !d.iptalMi).length;
      _yuklenenGunler.add(day00);
      _hataliGunler.remove(day00);
    } catch (e) {
      _hataliGunler[day00] = YuklemeHatasi.mesaj(e);
    }
  }

  /// Odaktaki haftanın yedi günü (saat 00:00).
  List<DateTime> _haftaGunleri() {
    final basla = TimeUtils.getWeekStart(_focusedDay);
    return [
      for (var i = 0; i < 7; i++)
        TimeUtils.normalizeDate(basla.add(Duration(days: i))),
    ];
  }

  /// Ekrandaki gün (ajandada hafta) yüklenemediyse mesajı. Ajandada bazı
  /// günler geldiyse liste gösterilir, eksik için [_haftayiYukle] uyarır.
  String? _gorunenHata() {
    if (!_ajandaGorunumu) {
      return _hataliGunler[TimeUtils.normalizeDate(_selectedDay)];
    }
    if (_haftaDersleri().isNotEmpty) return null;
    return _haftaGunleri().map((g) => _hataliGunler[g]).nonNulls.firstOrNull;
  }

  Future<void> _forceRefresh() async {
    HapticFeedback.lightImpact();
    // Ajanda haftanın tamamını gösterir; yalnız seçili günü tazelemek
    // yüklenemeyen öteki günleri boş bırakıyordu.
    final gunler = _ajandaGorunumu
        ? _haftaGunleri()
        : [TimeUtils.normalizeDate(_selectedDay)];
    for (final day in gunler) {
      _yuklenenGunler.remove(day);
      _gunlukDersler.remove(day);
      _gunlukDersSayilari.remove(day);
    }
    if (_ajandaGorunumu) return _haftayiYukle();
    setState(() => _isLoading = true);
    await _loadDay(gunler.single);
    if (mounted) setState(() => _isLoading = false);
  }

  /* ------------------------------- Handlers ------------------------------- */
  Future<void> _onDaySelected(DateTime selectedDay) async {
    final normalized = TimeUtils.normalizeDate(selectedDay);

    if (!_yuklenenGunler.contains(normalized)) {
      setState(() => _isLoading = true);
      await _loadDay(normalized);
      setState(() => _isLoading = false);
    }

    setState(() {
      _selectedDay = selectedDay;
      _focusedDay = selectedDay;
    });
  }

  void _onPageChanged(DateTime focusedDay) {
    setState(() => _focusedDay = focusedDay);
    if (_ajandaGorunumu) _haftayiYukle();
  }

  /// Ajanda haftanın tamamını gösterir; ızgara gün gün yüklerken bu yedi günü
  /// birden ister.
  Future<void> _haftayiYukle() async {
    final gunler = _haftaGunleri();
    setState(() => _isLoading = true);
    for (final gun in gunler) {
      await _loadDay(gun);
    }
    if (!mounted) return;
    setState(() => _isLoading = false);
    // Gün başına ayrı mesaj çıkmasın; liste doluysa eksik gün bir kez söylenir.
    if (_haftaDersleri().isNotEmpty && gunler.any(_hataliGunler.containsKey)) {
      ShowMessage.error(
          context, 'Bazı günler yüklenemedi. Yenile düğmesine dokun.');
    }
  }

  List<EtkinlikModel> _haftaDersleri() {
    return [
      for (final gun in _haftaGunleri()) ...?_gunlukDersler[gun],
    ];
  }

  void _gorunumDegistir() {
    setState(() => _ajandaGorunumu = !_ajandaGorunumu);
    if (_ajandaGorunumu) _haftayiYukle();
  }

  /// Ajanda satırının alt bilgisi: antrenör kendi adını değil, o derse kimlerin
  /// yazılı olduğunu görmek ister.
  String _katilimcilar(EtkinlikModel ders) =>
      ders.uyeList.map((u) => u.adSoyad).where((a) => a.isNotEmpty).join(', ');

  /// Ders bloğuna uzun basınca açılan bağlam menüsü: onay-iptal-devir tek
  /// dokunuşa iner (iOS/WhatsApp kalıbı).
  Future<void> _dersMenusu(EtkinlikModel ders) async {
    HapticFeedback.mediumImpact();
    if (ders.iptalMi) {
      await CancelledLessonInfoDialog.show(context: context, ders: ders);
      return;
    }

    final int userId = await SecureStorageService.getValue('user_id');
    if (!mounted) return;

    final gecmis = ders.bitisTarihSaat.isBefore(simdiKulup());

    await altSayfaGoster<void>(
      context,
      cocuk: SafeArea(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            AltSayfaBasligi(
              ikon: Icons.sports_tennis_rounded,
              baslik: ders.kortAdi,
              altBaslik: '${TimeUtils.formatTime(ders.baslangicTarihSaat)} - '
                  '${TimeUtils.formatTime(ders.bitisTarihSaat)}',
            ),
            if (gecmis)
              ListTile(
                leading: const Icon(Icons.fact_check_rounded),
                title: const Text('Yoklama ve onay'),
                onTap: () {
                  Navigator.pop(context);
                  LessonApprovalDialog.show(
                    context: context,
                    ders: ders,
                    userId: userId,
                    onSuccess: _forceRefresh,
                  );
                },
              )
            else ...[
              ListTile(
                leading: const Icon(Icons.info_outline_rounded),
                title: const Text('Ders detayı'),
                onTap: () {
                  Navigator.pop(context);
                  FutureLessonDetailDialog.show(
                    context: context,
                    ders: ders,
                    userId: userId,
                    onSuccess: _forceRefresh,
                  );
                },
              ),
              ListTile(
                leading: const Icon(Icons.swap_horiz_rounded),
                title: const Text('Dersi devret'),
                onTap: () {
                  Navigator.pop(context);
                  LessonDevirDialog.show(
                    context: context,
                    ders: ders,
                    onSuccess: _forceRefresh,
                  );
                },
              ),
            ],
            const SizedBox(height: 8),
          ],
        ),
      ),
    );
  }

  Future<void> _onLessonTap(EtkinlikModel ders) async {
    HapticFeedback.selectionClick();

    // İptal edilmiş ders
    if (ders.iptalMi) {
      CancelledLessonInfoDialog.show(
        context: context,
        ders: ders,
      );
      return;
    }

    // User ID al
    final int userId = await SecureStorageService.getValue('user_id');

    // Geçmiş mi gelecek mi?
    final bitisSaati = DateTime(
      ders.bitisTarihSaat.year,
      ders.bitisTarihSaat.month,
      ders.bitisTarihSaat.day,
      ders.bitisTarihSaat.hour,
      ders.bitisTarihSaat.minute,
    );
    final isPast = bitisSaati.isBefore(simdiKulup());

    if (!mounted) return;

    if (isPast) {
      // Geçmiş ders — onay dialog'u
      LessonApprovalDialog.show(
        context: context,
        ders: ders,
        userId: userId,
        onSuccess: _forceRefresh,
      );
      return;
    }

    // Gelecek ders — detay + aksiyon dialog'u
    FutureLessonDetailDialog.show(
      context: context,
      ders: ders,
      userId: userId,
      onSuccess: _forceRefresh,
    );
  }

  /// "?" rehberinin parlattığı ders: bitmiş ders yoklama (plan dışı
  /// ekleme), başlamamış ve devir talebi olmayan ders devir rehberinde.
  /// Yönetici kilitlediyse yoklama değişmez: yoklama rehberleri onu seçmez.
  /// "Ders yapılmadı" girilmiş derste pencere katılımcısız açılır («Üye» /
  /// «Misafir» yok); plan dışı rehberi orada takılırdı, o da seçilmez.
  String? _rehberHedefi(EtkinlikModel ders) {
    if (ders.iptalMi) return null;
    final simdi = simdiKulup();
    if (ders.bitisTarihSaat.isBefore(simdi)) {
      return ders.yoneticiOnayi == null &&
              ders.antrenorOnayi?.tamamlandi != false
          ? Hedef.antrenorBitmisDers
          : null;
    }
    if (ders.baslangicTarihSaat.isAfter(simdi) &&
        ders.aktifDevirTalebi == null) {
      return Hedef.antrenorGelecekDers;
    }
    return null;
  }

  /// Aynı ders bloğu birden çok rehbere hedef olabilir: yoklaması girilmiş,
  /// yönetici kilitlemiş ya da devir talebi gönderdiğim ders ayrıca işaretlenir.
  Widget _rehberSar(EtkinlikModel ders, Widget blok) {
    var sarili = ogrenmeHedefiSar(_rehberHedefi(ders), blok);
    if (ders.iptalMi) return sarili;
    final simdi = simdiKulup();
    if (ders.bitisTarihSaat.isBefore(simdi)) {
      if (ders.yoneticiOnayi != null) {
        // «Onaylanmış bir derse dokun» derken "Yapılmadı" yazan blok
        // parlıyordu; kilit rehberi yapılmış dersi gösterir.
        if (ders.antrenorOnayi?.tamamlandi != false) {
          sarili = ogrenmeHedefiSar(Hedef.antrenorKilitliDers, sarili);
        }
      } else if (ders.antrenorOnayi != null) {
        // Düzeltme rehberi katılımcı satırını parlatır; "yapılmadı" girilmiş
        // derste satır yok.
        if (ders.antrenorOnayi!.tamamlandi) {
          sarili = ogrenmeHedefiSar(Hedef.antrenorYoklamaGirilmisDers, sarili);
        }
      } else {
        sarili = ogrenmeHedefiSar(Hedef.antrenorYoklamasizDers, sarili);
      }
    } else if (ders.aktifDevirTalebi?.benTalepEdenim == true) {
      sarili = ogrenmeHedefiSar(Hedef.antrenorDevirliDers, sarili);
    }
    // Katılımcı cevapları detayda yalnız üyesi olan derste listelenir.
    if (ders.baslangicTarihSaat.isAfter(simdi) && ders.uyeList.isNotEmpty) {
      sarili = ogrenmeHedefiSar(Hedef.antrenorKatilimciliDers, sarili);
    }
    return sarili;
  }

  /* --------------------------------- UI ----------------------------------- */
  @override
  Widget build(BuildContext context) {
    final normalizedDay = TimeUtils.normalizeDate(_selectedDay);
    final selectedDersler = _gunlukDersler[normalizedDay] ?? [];
    final hata = _gorunenHata();

    return Scaffold(
      appBar: AppBar(
        // Sekmeyken kabuğun menüsü; itilmiş sayfada AppBar geri okunu koyar.
        leading: kabukMenuLeading(context),
        title: const Text('Takvim'),
        actions: [
          // Tüm antrenörlerin salt-okunur programı; seçili gün taşınır.
          OgrenmeHedefi(
            id: Hedef.antrenorTumProgramDugmesi,
            child: IconButton(
              tooltip: 'Tüm program',
              onPressed: () => Navigator.pushNamed(
                context,
                routeEnums[SayfaAdi.antrenorTumProgram]!,
                arguments: {'tarih': formatApiGun(_selectedDay)},
              ),
              icon: const Icon(Icons.view_week_rounded),
            ),
          ),
          OgrenmeHedefi(
            id: Hedef.antrenorGorunumDugmesi,
            child: IconButton(
              tooltip: _ajandaGorunumu ? 'Izgara görünümü' : 'Ajanda görünümü',
              onPressed: _gorunumDegistir,
              icon: Icon(_ajandaGorunumu
                  ? Icons.calendar_view_day_rounded
                  : Icons.view_agenda_rounded),
            ),
          ),
          IconButton(
            onPressed: _forceRefresh,
            icon: const Icon(Icons.refresh_rounded),
            tooltip: 'Yenile',
          ),
          OgrenmeButonu(
            sayfa: OgrenmeSayfasi.antrenorTakvim,
            sssRotasi: routeEnums[SayfaAdi.antrenorYardim]!,
          ),
          const SizedBox(width: 4),
        ],
      ),
      body: Column(
        children: [
          // Hafta seçici
          OgrenmeHedefi(
            id: Hedef.antrenorGunSeridi,
            child: HaftaGunSecici(
              selectedDay: _selectedDay,
              focusedDay: _focusedDay,
              lessonCounts: _gunlukDersSayilari,
              onDaySelected: _onDaySelected,
              onPageChanged: _onPageChanged,
            ),
          ),

          // Timeline
          Expanded(
            child: _isLoading
                ? const LoadingSpinnerWidget(message: 'Yükleniyor...')
                : hata != null
                    ? YuklemeHatasi(
                        baslik: 'Dersler yüklenemedi',
                        aciklama: hata,
                        onTekrar: _forceRefresh,
                      )
                    : _ajandaGorunumu
                        ? TakvimAjanda(
                            dersler: _haftaDersleri(),
                            secilenGun: _selectedDay,
                            onLessonTap: _onLessonTap,
                            onLessonLongPress: _dersMenusu,
                            altSatir: _katilimcilar,
                            rehberSarici: _rehberSar,
                          )
                        : TakvimZamanCizelgesi(
                            dersler: selectedDersler,
                            selectedDay: _selectedDay,
                            onLessonTap: _onLessonTap,
                            onLessonLongPress: _dersMenusu,
                            blokYapici: (ders, onTap) => _rehberSar(
                                ders, LessonBlock(ders: ders, onTap: onTap)),
                          ),
          ),
        ],
      ),
    );
  }
}
