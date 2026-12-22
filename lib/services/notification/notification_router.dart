import 'package:fitcall/common/constants.dart';
import 'package:fitcall/common/routes.dart';
import 'package:fitcall/models/notification/notification_model.dart';
import 'package:fitcall/screens/7_yonetici/uyeler/uye_detay_page.dart';
import 'package:fitcall/screens/1_common/1_notification/pages/bildirim_detay_sheet.dart';
import 'package:fitcall/screens/1_common/1_notification/pages/ders_teyit_bildirim_page.dart';
import 'package:fitcall/screens/1_common/1_notification/pages/ders_devir_bildirim_page.dart';
import 'package:fitcall/screens/8_ofis/uyeler/ofis_uye_detay_page.dart';
import 'package:fitcall/services/core/storage_service.dart';
import 'package:fitcall/services/notification/notification_fcm_service.dart';
import 'package:material_ui/material_ui.dart';

/// Ofise gelen dekont bildiriminin üye id'si; başka bildirimde null.
/// `notification_type` uygulama kapalıyken eksik gelebildiği için
/// `action_screen` de kontrol edilir.
int? ofisDekontUyeId(NotificationModel n) {
  final dekontMu = n.notificationType == NotificationType.ofisDekontYuklendi ||
      n.actionScreen == 'ofis_uye_detay';
  if (!dekontMu) return null;
  final v = n.actionParams?['uye_id'] ?? n.displayData?['uye_id'];
  if (v == null) return null;
  if (v is int) return v;
  return int.tryParse(v.toString());
}

/// Dekont bildiriminde aktif profilin rolüne göre açılacak üye detayı:
/// ofis → ofis detayı, yönetici → yönetici detayı; diğer roller null
/// (bildirim detayı gösterilir).
Widget? dekontUyeDetaySayfasi(String? rol, int uyeId) {
  if (rol == Roller.ofis.name) return OfisUyeDetayPage(uyeId: uyeId);
  if (rol == Roller.yonetici.name) return UyeDetayPage(uyeId: uyeId);
  return null;
}

class NotificationRouter {
  final GlobalKey<NavigatorState> navigatorKey;

  NotificationRouter({required this.navigatorKey});

  /// Oturum yokken dokunulan ve sayfası giriş isteyen bildirim; giriş
  /// tamamlanınca [giristenSonraAc] açar.
  static NotificationModel? _girisiBekleyen;

  /// Girişten sonra ana sayfa açılırken çağrılır. Bekleyen bildirim yoksa ya
  /// da girilen profilin rolü o sayfaya uymuyorsa bir şey yapmaz (bildirim
  /// Bildirimler listesinde duruyor).
  static Future<void> giristenSonraAc(NavigatorState nav, Roller rol) async {
    final notification = _girisiBekleyen;
    _girisiBekleyen = null;
    if (notification == null) return;
    final hedefRol = _hedefRolu(notification);
    if (hedefRol != null && hedefRol != rol) return;
    await (await _sayfaHedefi(nav, notification))?.call();
  }

  Future<void> routeFromFCMData(
      BuildContext? context, Map<String, dynamic> data) async {
    final notification = NotificationModel.fromFCMData(data);
    await _open(notification);
  }

  Future<void> route(
      BuildContext? context, NotificationModel notification) async {
    await _open(notification);
  }

  Future<void> _open(NotificationModel notification) async {
    final nav = navigatorKey.currentState;
    if (nav == null) {
      NotificationFCMService.instance.notifyDismissed();
      return;
    }

    final ctx = nav.context;

    // 1) Ders devir teklifi
    final talepId = _talepIdOf(notification);
    if (_isDevirTeklifi(notification) && talepId != null) {
      final token = notification.actionToken;
      await _openFullscreen(
        ctx,
        DersDevirBildirimPage(
          actionToken: (token != null && token.isNotEmpty) ? token : null,
          talepId: (token == null || token.isEmpty) ? talepId : null,
        ),
      );
      NotificationFCMService.instance.notifyDismissed();
      return;
    }

    // 2) Ders teyidi
    if (_isDersTeyit(notification)) {
      await _openFullscreen(
        ctx,
        DersTeyitBildirimPage(notification: notification),
      );
      NotificationFCMService.instance.notifyDismissed();
      return;
    }

    // 3) Kendi sayfası olan bildirimler. Sayfa kapanana dek beklenir: giriş
    // ekranı altta duruyorsa notifyDismissed otomatik girişi başlatıyor ve
    // üstteki sayfanın yerine profil seçimi geliyordu.
    final sayfayiAc = await _sayfaHedefi(nav, notification);
    if (sayfayiAc != null) {
      if (await StorageService.tokenGecerliMi()) {
        await sayfayiAc();
      } else {
        // Sayfalar giriş ister: hedef saklanır, girişten sonra açılır.
        _girisiBekleyen = notification;
        _girisEkraninaDon(nav);
      }
      NotificationFCMService.instance.notifyDismissed();
      return;
    }

    // 4) Default: bildirim detay sheet
    if (ctx.mounted) {
      await BildirimDetaySheetWidget.goster(
          context: ctx, notification: notification);
    }
    NotificationFCMService.instance.notifyDismissed();
  }

  /* -------------------------------- HELPERS ------------------------------- */

  /// Bildirimin kendi sayfasını açan işlev; sayfası yoksa null (bildirim
  /// detayı gösterilir). Dönen Future sayfa kapanınca tamamlanır.
  static Future<Future<void> Function()?> _sayfaHedefi(
      NavigatorState nav, NotificationModel notification) async {
    final params = notification.actionParams;

    // Yoklama hatırlatma (antrenöre): takvimde ilgili günü aç, dialogu göster
    if (_isYoklamaHatirlatma(notification)) {
      return () => nav.pushNamed(
            routeEnums[SayfaAdi.antrenorDersler]!,
            arguments: {
              if (params?['tarih'] != null) 'tarih': params!['tarih'],
              if (params?['ders_id'] != null) 'ders_id': params!['ders_id'],
            },
          );
    }

    // Ofise ders kayıt talebi: talep listesini aç (kayıt / ret oradan)
    if (_isOfisDersKayitTalebi(notification)) {
      return () => nav.pushNamed(routeEnums[SayfaAdi.ofisDersKayitTalepleri]!);
    }

    // Üye ders / kort kiralama talebi: üyeye Taleplerim, hocaya soruları
    if (notification.actionScreen == 'uye_taleplerim') {
      return () => nav.pushNamed(routeEnums[SayfaAdi.uyeTaleplerim]!);
    }
    // Başka işletme başvurusu onaylandı: başvurular sayfası (profile geçiş)
    if (notification.actionScreen == 'isletme_basvurulari') {
      return () => nav.pushNamed(routeEnums[SayfaAdi.isletmeBasvurulari]!);
    }
    if (notification.actionScreen == 'antrenor_talep_sorulari') {
      // "Yeni ders" (talep derse dönüştü): soruları değil takvimde o günü aç.
      if (notification.displayData?['olay'] == 'ders_eklendi' &&
          params?['tarih'] != null) {
        return () => nav.pushNamed(
              routeEnums[SayfaAdi.antrenorDersler]!,
              arguments: {
                'tarih': params!['tarih'],
                if (params['ders_id'] != null) 'ders_id': params['ders_id'],
              },
            );
      }
      return () => nav.pushNamed(routeEnums[SayfaAdi.antrenorTalepSorulari]!);
    }

    // Ofise dekont bildirimi: üye detayını aç (ofis para görmez; dekont
    // web'deki Dekontlar sayfasında işlenir, mobilde ekranı yok). Push ofis
    // rolündeki tüm kullanıcılara gider; aktif profil ofis değilse ofis ucu
    // "yetkiniz yok" döner. Yönetici kendi üye detayını, diğerleri bildirimin
    // detayını görür.
    final dekontUyeId = ofisDekontUyeId(notification);
    if (dekontUyeId == null) return null;
    final dekontSayfasi = dekontUyeDetaySayfasi(
      (await StorageService.uyeProfilBilgileriniGetir())?.rol,
      dekontUyeId,
    );
    if (dekontSayfasi == null) return null;
    return () => nav.push(MaterialPageRoute(builder: (_) => dekontSayfasi));
  }

  /// Bildirimin sayfası yalnız bir role aitse o rol (dekontta sayfa zaten
  /// role göre seçiliyor).
  static Roller? _hedefRolu(NotificationModel n) {
    if (_isYoklamaHatirlatma(n) ||
        n.actionScreen == 'antrenor_talep_sorulari') {
      return Roller.antrenor;
    }
    if (_isOfisDersKayitTalebi(n)) return Roller.ofis;
    if (n.actionScreen == 'uye_taleplerim' ||
        n.actionScreen == 'isletme_basvurulari') {
      return Roller.uye;
    }
    return null;
  }

  /// Giriş ekranı zaten açıksa yazılanlar silinmesin diye dokunulmaz.
  void _girisEkraninaDon(NavigatorState nav) {
    final giris = routeEnums[SayfaAdi.login]!;
    String? ustteki;
    nav.popUntil((route) {
      ustteki = route.settings.name;
      return true;
    });
    if (ustteki != giris) nav.pushNamedAndRemoveUntil(giris, (_) => false);
  }

  Future<void> _openFullscreen(BuildContext context, Widget child) {
    return showDialog(
      context: context,
      barrierDismissible: false,
      useRootNavigator: true,
      builder: (_) => Dialog.fullscreen(child: child),
    );
  }

  /// Devir teklifi mi?
  /// `notification_type` terminated state'te eksik gelebildiği için
  /// `actionScreen` da fallback olarak kontrol ediliyor.
  bool _isDevirTeklifi(NotificationModel n) {
    return n.notificationType == NotificationType.antrenorDevirTeklifi ||
        n.actionScreen == 'ders_devir_teklifi';
  }

  /// Ders teyidi mi?
  bool _isDersTeyit(NotificationModel n) {
    return n.notificationType == NotificationType.dersTeyidi ||
        n.actionScreen == 'ders_teyit';
  }

  /// Antrenöre yoklama hatırlatması mı?
  static bool _isYoklamaHatirlatma(NotificationModel n) {
    return n.notificationType == NotificationType.yoklamaHatirlatma ||
        n.actionScreen == 'antrenor_yoklama';
  }

  /// Ofise gelen ders kayıt talebi mi?
  static bool _isOfisDersKayitTalebi(NotificationModel n) {
    return n.notificationType == NotificationType.ofisDersKayitTalebi ||
        n.actionScreen == 'ders_kayit_talepleri';
  }

  int? _talepIdOf(NotificationModel n) {
    final v = n.displayData?['devir_talebi_id'];
    if (v == null) return null;
    if (v is int) return v;
    return int.tryParse(v.toString());
  }
}
