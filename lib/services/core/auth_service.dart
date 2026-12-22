// ignore_for_file: use_build_context_synchronously
import 'dart:async';
import 'dart:convert';
import 'package:fitcall/models/4_auth/user_model.dart';
import 'package:fitcall/models/dtos/kullanici_profilleri_result_dto.dart';
import 'package:fitcall/services/core/aktif_isletme.dart';
import 'package:fitcall/services/core/fcm_service.dart';
import 'package:fitcall/services/core/storage_service.dart';
import 'package:fitcall/services/core/uygulama_ikonu.dart';
import 'package:fitcall/services/notification/app_badge_service.dart';
import 'package:fitcall/services/notification/notification_service.dart';
import 'package:material_ui/material_ui.dart';
import 'package:fitcall/common/routes.dart';
import 'package:fitcall/common/api_urls.dart';
import 'package:fitcall/common/constants.dart';
import 'package:fitcall/models/4_auth/token_model.dart';
import 'package:fitcall/models/4_auth/uye_kullanici_model.dart';
import 'package:fitcall/services/api_client.dart';
import 'package:fitcall/services/api_result.dart';
import 'package:fitcall/services/api_exception.dart';

class AuthService {
  /// Profil değiştirme ekranını besleyen yerel önbellek anahtarı.
  static const _kKullaniciProfiller = 'kullanici_profiller';

  /// Parola doğrulanınca sunucunun verdiği kısa ömürlü (10 dk) bilet.
  /// `createToken` bunu ya da geçerli token'ı ister; yalnız bellekte durur.
  static String? _girisBileti;

  static DateTime? _sonOturumDusmesi;

  /// Sunucu token'ı reddetti (401): token silinir, giriş ekranına dönülür.
  /// "Beni hatırla" açıksa giriş ekranı sessizce yeniden giriş yapar. Ana
  /// sayfa aynı anda birkaç istek attığı için art arda tetiklenmeler tek
  /// yönlendirmeye indirgenir; 10 sn içinde ikinci kez tetiklenirse yok sayılır.
  /// Reddedilen token artık kayıtlı token değilse (yeniden girişten sonra geç
  /// dönen eski istek) hiçbir şey yapılmaz — yeni token silinmesin.
  static Future<void> oturumDustu(
    GlobalKey<NavigatorState> navigatorKey, {
    String? reddedilenToken,
  }) async {
    if (reddedilenToken != null) {
      final mevcut = await StorageService.getToken();
      if (mevcut != null && mevcut != reddedilenToken) return;
    }
    final simdi = DateTime.now();
    final son = _sonOturumDusmesi;
    if (son != null && simdi.difference(son) < const Duration(seconds: 10)) {
      return;
    }
    _sonOturumDusmesi = simdi;
    _girisBileti = null;
    await StorageService.tokenuSil();
    navigatorKey.currentState?.pushNamedAndRemoveUntil(
      routeEnums[SayfaAdi.login]!,
      (_) => false,
    );
  }

  /// Oturum açıkken gelen güncel profil listesini önbelleğe yazar (ör. başka
  /// işletme başvurusu onaylanınca yeni profil "Profil değiştir"de görünsün).
  static Future<void> profilleriTazele(List<KullaniciProfilModel> profiller) =>
      _profilleriOnbellekleAt(profiller);

  /// Profilleri güvenli depoya yazar. Uygulama içi "profil değiştir" akışı
  /// (header butonları) API'yi tekrar çağıramadığı için buradan okur; bu yüzden
  /// her profil çekiminde tazelenmesi gerekir. Aksi halde önbellek, alanların
  /// (örn. isletme_adi) eklenmesinden önceki hâliyle kalır.
  static Future<void> _profilleriOnbellekleAt(
      List<KullaniciProfilModel> profiller) async {
    try {
      await SecureStorageService.setValue<String>(
        _kKullaniciProfiller,
        jsonEncode(profiller.map((e) => e.toJson()).toList()),
      );
    } catch (_) {
      // Önbellek yazılamazsa giriş akışı bozulmasın
    }
    // Liste logo ve doğum tarihlerini taşır: menü başlığı ve özel gün ikonu
    // (hesaba bağlı herhangi bir üyenin doğum günü) tazelenir.
    await AktifIsletme.yukle();
    unawaited(UygulamaIkonuServisi.guncelle());
  }

  /* ============== API: Üyelik İlişkileri ============== */
  static Future<KullaniciProfilleriResult> fetchMyMembers(
    String username,
    String password,
  ) async {
    final body = {'username': username, 'password': password};

    final ApiResult<dynamic> res = await ApiClient.postParsed<dynamic>(
      getMyMembers,
      body,
      (j) => j,
      auth: false,
    );

    final data = res.data;

    // 1) Eski: direkt liste
    if (data is List) {
      final profiller = data
          .map((e) => KullaniciProfilModel.fromJson(
                Map<String, dynamic>.from(e as Map),
              ))
          .toList();
      // Eski formatta user yok; profillerden çıkarabildiğimiz kadar
      final user = profiller.isNotEmpty ? profiller.first.user : null;
      if (user != null) {
        try {
          await SecureStorageService.setValue<int>('user_id', user.id);
        } catch (_) {}
      }
      await _profilleriOnbellekleAt(profiller);
      return KullaniciProfilleriResult(user: user, profiller: profiller);
    }

    if (data is Map<String, dynamic>) {
      _girisBileti = data['giris_bileti'] as String?;
      UserModel? user;
      final userMap = data['user'];
      if (userMap is Map<String, dynamic>) {
        user = UserModel.fromJson(Map<String, dynamic>.from(userMap));
        try {
          await SecureStorageService.setValue<int>('user_id', user.id);
        } catch (_) {}
      }

      final listJson = (data['profiller'] as List?) ?? const [];
      final profiller = listJson
          .map((e) => KullaniciProfilModel.fromJson(
                Map<String, dynamic>.from(e as Map),
              ))
          .toList();

      await _profilleriOnbellekleAt(profiller);
      return KullaniciProfilleriResult(user: user, profiller: profiller);
    }

    return KullaniciProfilleriResult(user: null, profiller: const []);
  }

  /* ============== API: Login (Token üret) ============== */
  static Future<Roller> loginUser(KullaniciProfilModel kp) async {
    // Token alınamazsa cihaz önceki profilde kalmalı (menü başlığı, rol,
    // açılıştaki yönlendirme); bu yüzden önceki kayıt saklanır. Okunamazsa
    // (ör. yedekten dönen ve çözülemeyen kayıt) giriş engellenmez, yalnız
    // geri yükleme atlanır.
    Map<String, String?>? oncekiProfil;
    try {
      oncekiProfil = await StorageService.profilKaydiniOku();
    } catch (_) {
      oncekiProfil = null;
    }

    // 1) Profil & user sakla (gruplar alanı geriye uyum için tek öğeli liste: rol)
    await StorageService.saveProfileData(
      uye: kp.uye != null ? jsonEncode(kp.uye!.toJson()) : null,
      antrenor: kp.antrenor != null ? jsonEncode(kp.antrenor!.toJson()) : null,
      user: jsonEncode(kp.user.toJson()),
      anaHesapMi: kp.anaHesap,
      gruplar: jsonEncode([kp.rol]),
      uyeProfil: jsonEncode(kp.toJson()),
    );

    // 2) Token isteği. Kimlik kanıtı: girişteki bilet; uygulama içi profil
    // değiştirmede (bilet süresi dolmuş olabilir) mevcut token — `auth: true`
    // onu Bearer olarak ekler. İkisi de yoksa sunucu 401 döner.
    final payload = <String, dynamic>{
      'user_id': kp.user.id,
      'rol': kp.rol,
      'profil_id': kp.id, // SistemKullaniciModel.id
      if (_girisBileti != null) 'giris_bileti': _girisBileti,
    };
    if (kp.rol == Roller.uye.name) {
      payload['uye_id'] = kp.uye?.id;
    } else if (kp.rol == Roller.antrenor.name) {
      payload['antrenor_id'] = kp.antrenor?.id;
    }

    final TokenModel token;
    try {
      final ApiResult<TokenModel> res = await ApiClient.postParsed<TokenModel>(
        createToken,
        payload,
        (j) => TokenModel.fromMap(j),
        auth: true,
      );
      final gelen = res.data;
      if (gelen == null) {
        throw ApiException('TOKEN_PARSE', 'Token parse edilemedi.');
      }
      token = gelen;
    } catch (_) {
      try {
        if (oncekiProfil != null) {
          await StorageService.profilKaydiniGeriYaz(oncekiProfil);
        }
      } catch (_) {
        // Geri yazılamazsa asıl hata yine kullanıcıya gösterilir.
      }
      rethrow;
    }

    // 3) Token sakla
    await StorageService.saveTokenData(
      token: token.accessToken,
      expireDate: token.expireDate,
    );

    // Menü başlığı ve özel gün ikonu giriş başarılınca yeni profile geçer;
    // token alınamazsa profil kaydı yukarıda eskisine döndü, başlık da eskisi.
    await AktifIsletme.yukle();
    unawaited(UygulamaIkonuServisi.guncelle());

    // Cihaz kaydı (iOS izni, APNs/FCM token, cihazKaydetGuncelle) ana ekranı
    // bekletmez: canlıda ~0,5 sn, iOS'ta APNs gecikirse 18 sn'ye kadar
    // sürüyordu. Hatalarını kendi yakalayıp logluyor; token yukarıda
    // saklandığı için arkadaki istek doğru kullanıcıyla gider.
    unawaited(sendFCMDevice());

    // 4) Rol belirle (tekil rol)
    final r = kp.rol;
    if (r == Roller.antrenor.name) return Roller.antrenor;
    if (r == Roller.uye.name) return Roller.uye;
    if (r == Roller.yonetici.name) return Roller.yonetici;
    if (r == Roller.ofis.name) return Roller.ofis;
    if (r == Roller.cafe.name) return Roller.cafe;

    throw ApiException(
      'ROLE_ERROR',
      'Henüz uygulamaya giriş yetkisi verilmemiş. Lütfen yönetici ile iletişime geçin.',
    );
  }

  /* ============== Logout ============== */
  static Future<void> logout(BuildContext context) async {
    // Rozet önce temizlenir: clearAll saklanan sayacı da sildiği için sıra
    // tersine dönerse simgede eski sayı asılı kalır.
    NotificationService.unreadCount.value = 0;
    await AppBadgeService.temizle();
    _girisBileti = null;
    await StorageService.clearAll();
    AktifIsletme.temizle();
    // Doğum günü ikonu hesabın üyelerine bağlı; çıkışta tarihe göre kalır.
    unawaited(UygulamaIkonuServisi.guncelle());
    // Token silinince sunucudaki cihaz kaydı geçersiz kalır ve bu telefona
    // eski hesabın bildirimi düşmez. Ekranı bekletmez; hemen yeniden giriş
    // yapılırsa cihaz kaydı silmenin bitmesini bekler. Token dinleyicisi
    // açık kalır: oturum yokken kendisi bir şey göndermiyor, kapatılırsa
    // yeniden girişte onu açan kimse yok.
    unawaited(fcmTokeniniSil());
    if (context.mounted) {
      // Yığının tamamı boşaltılır: yalnız üstteki sayfa değişirse geri tuşu
      // önceki kullanıcının açık ekranlarına dönüyor.
      Navigator.of(context, rootNavigator: true).pushNamedAndRemoveUntil(
        routeEnums[SayfaAdi.login]!,
        (_) => false,
      );
    }
  }
}
