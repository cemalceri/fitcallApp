// lib/services/core/fcm_service.dart

import 'dart:async';
import 'dart:io';
import 'package:fitcall/services/core/api_log_service.dart';
import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:device_info_plus/device_info_plus.dart';
import 'package:firebase_messaging/firebase_messaging.dart';
import 'package:fitcall/common/api_urls.dart';
import 'package:fitcall/services/api_client.dart';
import 'package:fitcall/services/core/izin_durumu.dart';
import 'package:fitcall/services/core/storage_service.dart';
import 'package:package_info_plus/package_info_plus.dart';
import 'package:permission_handler/permission_handler.dart';

StreamSubscription<String>? _tokenRefreshSubscription;

// APNs retry ayarları
const int _apnsMaxRetry = 10;
const Duration _apnsRetryDelay = Duration(seconds: 2);

/// Uygulama başlangıcında bir kez çağrılır (main.dart); çıkışta kapanmaz
void initFCMTokenListener() {
  if (kIsWeb) return;

  _tokenRefreshSubscription?.cancel();
  _tokenRefreshSubscription = FirebaseMessaging.instance.onTokenRefresh.listen(
    (fcmToken) async {
      final log = LogFlowBuilder('FCMService', 'onTokenRefresh', 24);
      try {
        // Oturum yokken (giriş öncesi/çıkış sonrası) istek 401 alıp hata
        // logu basıyordu; token girişte sendFCMDevice ile zaten gönderilir.
        final oturumTokeni = await StorageService.getToken();
        if (oturumTokeni == null || oturumTokeni.isEmpty) return;

        log.adimEkle('Token yenileme tetiklendi');
        log.bilgiEkle('token_preview', fcmToken.substring(0, 20));

        await _sendTokenToServer(fcmToken);

        await log.basariliGonder('Token sunucuya başarıyla gönderildi');
      } catch (e) {
        await log.hataliGonder('Token yenileme başarısız', e);
      }
    },
    onError: (err) async {
      await mobileLogError(
        'FCMService',
        'onTokenRefresh',
        39,
        'Token refresh listener hatası',
        hata: err,
      );
    },
  );
}

/// Süren token silme (çıkış). Yeni girişin cihaz kaydı bunu bekler; yoksa
/// sunucuya yazılan token arkadan silinebilirdi.
Future<void>? _tokenSilme;

/// Çıkışta çağrılır: cihazın push token'ını geçersiz kılar. Sunucu geçersiz
/// token'a gönderemeyince kaydı kendisi kapatır. Ağ yoksa ya da iOS'ta APNs
/// token'ı henüz gelmediyse silinemez; çıkış yine de sürer.
Future<void> fcmTokeniniSil() => _tokenSilme = _fcmTokeniniSil();

Future<void> _fcmTokeniniSil() async {
  if (kIsWeb) return;
  try {
    await FirebaseMessaging.instance
        .deleteToken()
        .timeout(const Duration(seconds: 10));
  } catch (_) {
    // Sessiz geç: oturum kapandı, log ucu da artık token'sız.
  }
}

/// Login sonrası çağrılır - Ana FCM kayıt metodu
Future<void> sendFCMDevice() async {
  if (kIsWeb) return;

  final log = LogFlowBuilder('FCMService', 'sendFCMDevice', 57);
  final stopwatch = Stopwatch()..start();

  try {
    log.adimEkle('FCM cihaz kaydı başlatıldı');
    // Kayıt girişten sonra arkada sürüyor (iOS'ta APNs beklemesi 18 sn'yi
    // bulabilir). Bu arada çıkış ya da başka hesapla giriş olduysa istek
    // gitmemeli: tokensız giden istek 401 alıp yeni oturumu düşürüyordu.
    final oturumTokeni = await StorageService.getToken();
    final messaging = FirebaseMessaging.instance;
    await _tokenSilme;

    // ═══════════════════════════════════════════════════════════
    // iOS PLATFORM KONTROLÜ
    // ═══════════════════════════════════════════════════════════
    if (Platform.isIOS) {
      log.adimEkle('iOS platformu tespit edildi');

      // 1. Bildirim izni iste
      log.adimEkle('Bildirim izni isteniyor');
      final perm = await messaging.requestPermission(
        alert: true,
        badge: true,
        sound: true,
        provisional: false,
      );

      log.bilgiEkle('ios_permission', perm.authorizationStatus.toString());
      await IzinSorgusu.isaretle(IzinAnahtari.bildirim);

      if (perm.authorizationStatus == AuthorizationStatus.denied) {
        log.adimEkle('Bildirim izni reddedildi');
        // İzin yokken FCM token alınamıyor, yani cihaz kaydı yapılamıyor. Yine
        // de izin durumu bildiriliyor: aksi halde izin vermeyen iOS cihazı
        // panelde ya hiç görünmüyor ya da bir kere izin verip sonra kapatmışsa
        // sonsuza kadar 'izinli' kalıyordu.
        await _izinDurumunuBildir(log);
        await log.basariliGonder('İşlem durduruldu: Kullanıcı izin vermedi');
        return;
      }

      // 2. Simülatör kontrolü
      log.adimEkle('Cihaz tipi kontrol ediliyor');
      final iosInfo = await DeviceInfoPlugin().iosInfo;
      log.bilgiEkle('is_physical_device', iosInfo.isPhysicalDevice);

      if (!iosInfo.isPhysicalDevice) {
        log.adimEkle('Simülatör tespit edildi (APNs desteklenmiyor)');
        await log
            .basariliGonder('İşlem durduruldu: Simülatör APNs desteklemiyor');
        return;
      }

      // 3. APNs token al
      log.adimEkle('APNs token bekleniyor (max $_apnsMaxRetry deneme)');
      final apnsToken = await _waitForApnsToken(messaging);

      if (apnsToken == null) {
        log.adimEkle('APNs token $_apnsMaxRetry denemede alınamadı');
        await _izinDurumunuBildir(log);
        await log.hataliGonder(
          'APNs token alınamadı, onTokenRefresh ile tekrar denenecek',
          'APNs timeout after $_apnsMaxRetry attempts',
        );
        return;
      }

      log.adimEkle('APNs token başarıyla alındı');
      log.bilgiEkle('apns_token_preview', apnsToken.substring(0, 20));
    } else {
      log.adimEkle('Android platformu tespit edildi');
    }

    // ═══════════════════════════════════════════════════════════
    // FCM TOKEN AL (iOS ve Android ortak)
    // ═══════════════════════════════════════════════════════════
    log.adimEkle('FCM token alınıyor');
    final fcmToken = await messaging.getToken();

    if (fcmToken == null || fcmToken.isEmpty) {
      log.adimEkle('FCM token boş döndü');
      await log.hataliGonder('FCM token alınamadı', 'Token is null or empty');
      return;
    }

    log.adimEkle('FCM token başarıyla alındı');
    log.bilgiEkle('fcm_token_preview', fcmToken.substring(0, 20));

    // ═══════════════════════════════════════════════════════════
    // SUNUCUYA GÖNDER
    // ═══════════════════════════════════════════════════════════
    log.adimEkle('Cihaz bilgileri toplanıyor');
    final deviceInfo = await _collectDeviceInfo();
    log.bilgiEkle('device_type', deviceInfo['device_type']);
    log.bilgiEkle('device_model', deviceInfo['device_model']);
    log.bilgiEkle('os_version', deviceInfo['os_version']);
    log.bilgiEkle('app_version', deviceInfo['app_version']);
    log.bilgiEkle('bildirim_izni', deviceInfo['bildirim_izni']);

    final simdikiToken = await StorageService.getToken();
    if (simdikiToken == null || simdikiToken != oturumTokeni) {
      await log.basariliGonder('İşlem durduruldu: oturum bu arada değişti');
      return;
    }

    log.adimEkle('Backend API çağrısı yapılıyor');
    final bodyData = {
      ...deviceInfo,
      "fcm_token": fcmToken,
    };

    await ApiClient.postParsed<Map<String, dynamic>>(
      cihazKaydetGuncelle,
      bodyData,
      (json) => (json as Map).cast<String, dynamic>(),
      auth: true,
    );

    stopwatch.stop();
    log.adimEkle('Backend API başarılı (${stopwatch.elapsedMilliseconds}ms)');
    log.bilgiEkle('toplam_sure_ms', stopwatch.elapsedMilliseconds);

    await log.basariliGonder('Cihaz başarıyla kaydedildi');
  } catch (e, stackTrace) {
    stopwatch.stop();
    log.bilgiEkle('toplam_sure_ms', stopwatch.elapsedMilliseconds);
    await log.hataliGonder('FCM cihaz kaydı başarısız', '$e\n$stackTrace');
  }
}

/// iOS için APNs token'ı bekle - retry mekanizması ile
Future<String?> _waitForApnsToken(FirebaseMessaging messaging) async {
  for (int attempt = 1; attempt <= _apnsMaxRetry; attempt++) {
    try {
      final apnsToken = await messaging.getAPNSToken();

      if (apnsToken != null && apnsToken.isNotEmpty) {
        return apnsToken;
      }

      // Son deneme değilse bekle
      if (attempt < _apnsMaxRetry) {
        await Future.delayed(_apnsRetryDelay);
      }
    } catch (e) {
      if (attempt < _apnsMaxRetry) {
        await Future.delayed(_apnsRetryDelay);
      }
    }
  }

  return null;
}

/// Cihaz bilgilerini topla
Future<Map<String, String>> _collectDeviceInfo() async {
  String deviceId = "unknown";
  String deviceModel = "unknown";
  String osVersion = "unknown";
  String deviceType = "android";
  String marka = "";

  try {
    final deviceInfo = DeviceInfoPlugin();

    if (Platform.isAndroid) {
      final info = await deviceInfo.androidInfo;
      deviceId = info.id;
      deviceModel = info.model;
      osVersion = info.version.release;
      marka = info.manufacturer;
      deviceType = "android";
    } else if (Platform.isIOS) {
      final info = await deviceInfo.iosInfo;
      deviceId = info.identifierForVendor ?? "unknown_ios";
      deviceModel = info.utsname.machine;
      osVersion = info.systemVersion;
      marka = "Apple";
      deviceType = "ios";
    }
  } catch (e) {
    // Hata durumunda varsayılan değerler kullanılır
  }

  return {
    "device_id": deviceId,
    "device_type": deviceType,
    "device_model": deviceModel,
    "os_version": osVersion,
    "marka": marka,
    "app_version": await _uygulamaSurumu(),
    ...await izinDurumlari(),
  };
}

/// Uygulama sürümü — "3.7.0+40"
Future<String> _uygulamaSurumu() async {
  try {
    final info = await PackageInfo.fromPlatform();
    return "${info.version}+${info.buildNumber}";
  } catch (e) {
    return "";
  }
}

/// Kullanılan izinlerin anlık durumu. Yalnızca sorgular, izin istemez —
/// bu yüzden token yenilemede de güvenle çağrılabilir.
Future<Map<String, String>> izinDurumlari() async {
  return {
    "bildirim_izni": await _bildirimIzni(),
    "kamera_izni": await _izinOku(Permission.camera, IzinAnahtari.kamera),
    "takvim_izni": await _takvimIzni(),
  };
}

/// Bildirim izni. iOS'ta Firebase kullanılır: "hiç sorulmadı" ile "reddedildi"yi
/// yalnız o ayırt ediyor (permission_handler ikisine de denied diyor). Android'de
/// ise tersi geçerli, "kalıcı red"i yalnız permission_handler görüyor.
Future<String> _bildirimIzni() async {
  try {
    if (Platform.isIOS) {
      final ayar = await FirebaseMessaging.instance.getNotificationSettings();
      return bildirimIzniMetni(ayar.authorizationStatus);
    }
    // await şart: try içinde await'siz dönülen future'ın hatasını buradaki
    // catch yakalamaz.
    return await _izinOku(Permission.notification, IzinAnahtari.bildirim);
  } catch (e) {
    return IzinDurumu.bilinmiyor;
  }
}

/// Takvim izni yalnız iOS'ta anlamlı: Android'de add_2_calendar takvim
/// uygulamasını intent ile açtığı için uygulamanın izne ihtiyacı yok.
Future<String> _takvimIzni() async {
  if (!Platform.isIOS) return IzinDurumu.uygulanamaz;
  return _izinOku(Permission.calendarWriteOnly, IzinAnahtari.takvim);
}

/// permission_handler durumunu backend'in IzinDurumu değerlerine eşler.
/// [damga] izni daha önce sorup sormadığımızı söyler; sorulmamışsa `denied`
/// "reddedildi" değil "sorulmadi" demektir (bkz. izin_durumu.dart).
Future<String> _izinOku(Permission izin, String damga) async {
  try {
    final durum = await izin.status;
    final soruldu = await IzinSorgusu.soruldumu(damga);
    return izinMetni(durum, soruldu: soruldu);
  } catch (e) {
    return IzinDurumu.bilinmiyor;
  }
}

/// Push token'ı olmadan yalnız izin durumunu bildirir. Bu uç cihazın
/// active/fcm_token alanlarına dokunmaz; amacı bildirim gönderimini değil
/// görünürlüğü sağlamak.
Future<void> _izinDurumunuBildir(LogFlowBuilder log) async {
  try {
    final bilgi = await _collectDeviceInfo();
    log.bilgiEkle('bildirim_izni', bilgi['bildirim_izni']);
    await ApiClient.postParsed<Map<String, dynamic>>(
      cihazIzinGuncelle,
      bilgi,
      (json) => (json as Map).cast<String, dynamic>(),
      auth: true,
    );
    log.adimEkle('İzin durumu sunucuya bildirildi');
  } catch (e) {
    // Cihaz kaydı zaten yapılamıyor; izin bildirimi de düşerse akışı bozmaz.
    log.adimEkle('İzin durumu bildirilemedi: $e');
  }
}

/// Token'ı backend sunucusuna gönder
Future<void> _sendTokenToServer(String fcmToken) async {
  final log = LogFlowBuilder('FCMService', '_sendTokenToServer', 238);
  final stopwatch = Stopwatch()..start();

  try {
    log.adimEkle('Token sunucuya gönderilmeye başlandı');
    log.bilgiEkle('token_preview', fcmToken.substring(0, 20));

    // Cihaz bilgilerini topla
    log.adimEkle('Cihaz bilgileri toplanıyor');
    final deviceInfo = await _collectDeviceInfo();
    log.bilgiEkle('device_type', deviceInfo['device_type']);
    log.bilgiEkle('device_model', deviceInfo['device_model']);

    final bodyData = {
      ...deviceInfo,
      "fcm_token": fcmToken,
    };

    // Backend'e gönder
    log.adimEkle('Backend API çağrısı yapılıyor');
    await ApiClient.postParsed<Map<String, dynamic>>(
      cihazKaydetGuncelle,
      bodyData,
      (json) => (json as Map).cast<String, dynamic>(),
      auth: true,
    );

    stopwatch.stop();
    log.adimEkle('Backend API başarılı (${stopwatch.elapsedMilliseconds}ms)');
    log.bilgiEkle('toplam_sure_ms', stopwatch.elapsedMilliseconds);

    await log.basariliGonder('Token sunucuya başarıyla güncellendi');
  } catch (e, stackTrace) {
    stopwatch.stop();
    log.bilgiEkle('toplam_sure_ms', stopwatch.elapsedMilliseconds);
    await log.hataliGonder('Token sunucuya gönderilemedi', '$e\n$stackTrace');
  }
}
