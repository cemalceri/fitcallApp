import 'dart:convert';
import 'package:fitcall/models/2_uye/uye_model.dart';
import 'package:fitcall/models/3_antrenor/antrenor_model.dart';
import 'package:fitcall/models/4_auth/group_model.dart';
import 'package:fitcall/models/4_auth/uye_kullanici_model.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:fitcall/services/core/acilis_popup_service.dart';
import 'package:fitcall/services/core/izin_durumu.dart';
import 'package:fitcall/common/tarih_util.dart';

class StorageService {
  /* ================== TOKEN & STORAGE ================== */
  static Future<bool> tokenGecerliMi() async {
    final exp = await SecureStorageService.getValue<String>('token_exp');
    final dt = exp != null ? DateTime.tryParse(exp) : null;
    return dt != null && dt.isAfter(simdiKulup());
  }

  static Future<String?> getToken() =>
      SecureStorageService.getValue<String>('token');

  /// Yalnız token'ı siler (sunucu oturumu düşürdüğünde). "Beni hatırla"
  /// bilgileri kalır; giriş ekranı onlarla sessizce yeniden giriş yapar.
  static Future<void> tokenuSil() async {
    await SecureStorageService.remove('token');
    await SecureStorageService.remove('token_exp');
  }

  /// Oturum verilerini siler. Tema tercihi, izin sorma damgaları ve açılış
  /// popup'larının "gösterildi" kayıtları oturuma bağlı değil — çıkışta
  /// sıfırlanmamaları için okunup geri yazılır. (Damga silinirse daha önce
  /// sorulmuş bir izin panelde 'sorulmadi' görünür; popup kaydı silinirse
  /// aynı gün tekrar giriş yapan kullanıcı kutlamayı yeniden görür.)
  static Future<void> clearAll() async {
    final korunacak = <String, String>{};
    for (final anahtar in [
      'tema_modu',
      'tema_takim',
      ...IzinAnahtari.tumu,
      ...AcilisPopupKayitlari.tumu,
    ]) {
      final deger = await SecureStorageService.getValue<String>(anahtar);
      if (deger != null) korunacak[anahtar] = deger;
    }
    await SecureStorageService.clearAll();
    for (final girdi in korunacak.entries) {
      await SecureStorageService.setValue<String>(girdi.key, girdi.value);
    }
  }

  static Future<UyeModel?> uyeBilgileriniGetir() async {
    final s = await SecureStorageService.getValue<String>('uye');
    return s == null ? null : UyeModel.fromJson(json.decode(s));
  }

  /// Profil fotoğrafı değişince cihazdaki kopyaları günceller: profil
  /// sayfası `uye`'den, profil seç ekranı `kullanici_profiller`'den okuyor.
  /// Yeni giriş yapılana kadar eski fotoğraf görünmesin diye üçü birlikte.
  static Future<void> profilFotografiniGuncelle(String? url) async {
    final uyeHam = await SecureStorageService.getValue<String>('uye');
    int? uyeId;
    if (uyeHam != null && uyeHam.isNotEmpty) {
      final m = Map<String, dynamic>.from(json.decode(uyeHam) as Map);
      uyeId = m['id'] as int?;
      m['profil_fotografi'] = url;
      await SecureStorageService.setValue<String>('uye', json.encode(m));
    }

    final profilHam = await SecureStorageService.getValue<String>('uye_profil');
    if (profilHam != null && profilHam.isNotEmpty) {
      final m = Map<String, dynamic>.from(json.decode(profilHam) as Map);
      if (m['uye'] is Map) {
        final u = Map<String, dynamic>.from(m['uye'] as Map);
        u['profil_fotografi'] = url;
        m['uye'] = u;
        await SecureStorageService.setValue<String>('uye_profil', json.encode(m));
      }
    }

    final listeHam =
        await SecureStorageService.getValue<String>('kullanici_profiller');
    if (uyeId != null && listeHam != null && listeHam.isNotEmpty) {
      final liste = (json.decode(listeHam) as List).map((e) {
        final m = Map<String, dynamic>.from(e as Map);
        if (m['uye'] is Map && (m['uye'] as Map)['id'] == uyeId) {
          final u = Map<String, dynamic>.from(m['uye'] as Map);
          u['profil_fotografi'] = url;
          m['uye'] = u;
        }
        return m;
      }).toList();
      await SecureStorageService.setValue<String>(
          'kullanici_profiller', json.encode(liste));
    }
  }

  /// Kullanıcı adı değişince cihazdaki kopyaları günceller. "Beni hatırla"
  /// eski adı tutuyorsa yenisi yazılır; yoksa sessiz giriş eski adla
  /// düşerdi. E-postayla hatırlanan girişe dokunulmaz.
  static Future<void> kullaniciAdiniGuncelle(String eski, String yeni) async {
    final hatirlanan =
        await SecureStorageService.getValue<String>('remember_username');
    if (hatirlanan != null &&
        hatirlanan.trim().toLowerCase() == eski.trim().toLowerCase()) {
      await SecureStorageService.setValue<String>('remember_username', yeni);
    }

    Map<String, dynamic> yenile(Map<String, dynamic> m) {
      if (m['user'] is Map) {
        final u = Map<String, dynamic>.from(m['user'] as Map);
        u['username'] = yeni;
        m['user'] = u;
      }
      return m;
    }

    final profilHam = await SecureStorageService.getValue<String>('uye_profil');
    if (profilHam != null && profilHam.isNotEmpty) {
      final m = yenile(Map<String, dynamic>.from(json.decode(profilHam) as Map));
      await SecureStorageService.setValue<String>('uye_profil', json.encode(m));
    }
    final listeHam =
        await SecureStorageService.getValue<String>('kullanici_profiller');
    if (listeHam != null && listeHam.isNotEmpty) {
      final liste = (json.decode(listeHam) as List)
          .map((e) => yenile(Map<String, dynamic>.from(e as Map)))
          .toList();
      await SecureStorageService.setValue<String>(
          'kullanici_profiller', json.encode(liste));
    }
  }

  static Future<KullaniciProfilModel?> uyeProfilBilgileriniGetir() async {
    final s = await SecureStorageService.getValue<String>('uye_profil');
    return s == null ? null : KullaniciProfilModel.fromJson(json.decode(s));
  }

  /// Hesabın bütün profilleri (girişte ve başvuru ekranında tazelenir).
  /// Kayıt yoksa ya da bozuksa boş liste.
  static Future<List<KullaniciProfilModel>> kullaniciProfilleriniGetir() async {
    final s = await SecureStorageService.getValue<String>('kullanici_profiller');
    if (s == null || s.isEmpty) return const [];
    try {
      return (json.decode(s) as List)
          .map((e) =>
              KullaniciProfilModel.fromJson(Map<String, dynamic>.from(e as Map)))
          .toList();
    } catch (_) {
      return const [];
    }
  }

  static Future<AntrenorModel?> antrenorBilgileriniGetir() async {
    final s = await SecureStorageService.getValue<String>('antrenor');
    return s == null ? null : AntrenorModel.fromJson(json.decode(s));
  }

  static Future<GroupModel?> groupBilgileriniGetir() async {
    final s = await SecureStorageService.getValue<String>('gruplar');
    if (s == null) return null;

    final parsed = json.decode(s);
    if (parsed is List && parsed.isNotEmpty) {
      return GroupModel.fromJson(parsed.first);
    }
    return null;
  }

  static Future<bool> beniHatirlaIsaretlenmisMi() async {
    final v = await SecureStorageService.getValue<bool>('beni_hatirla');
    return v == true;
  }

  static Future<void> saveProfileData({
    required String? uye,
    required String? antrenor,
    required String user,
    required bool anaHesapMi,
    required String gruplar,
    required String uyeProfil,
  }) async {
    await SecureStorageService.setValue<String>('uye', uye ?? "");
    await SecureStorageService.setValue<String>('antrenor', antrenor ?? "");
    await SecureStorageService.setValue<String>('user', user);
    await SecureStorageService.setValue<bool>('ana_hesap_mi', anaHesapMi);
    await SecureStorageService.setValue<String>('gruplar', gruplar);
    await SecureStorageService.setValue<String>('uye_profil', uyeProfil);
  }

  /// [saveProfileData]'nın yazdığı anahtarlar.
  static const _profilAnahtarlari = [
    'uye',
    'antrenor',
    'user',
    'ana_hesap_mi',
    'gruplar',
    'uye_profil',
  ];

  /// Açık profil kaydının ham hâli; profil değiştirme başarısız olursa
  /// [profilKaydiniGeriYaz] ile eskisine dönülür.
  static Future<Map<String, String?>> profilKaydiniOku() async => {
        for (final anahtar in _profilAnahtarlari)
          anahtar: await SecureStorageService.getValue<String>(anahtar),
      };

  static Future<void> profilKaydiniGeriYaz(Map<String, String?> kayit) async {
    for (final anahtar in _profilAnahtarlari) {
      final deger = kayit[anahtar];
      if (deger == null) {
        await SecureStorageService.remove(anahtar);
      } else {
        await SecureStorageService.setValue<String>(anahtar, deger);
      }
    }
  }

  static Future<void> saveTokenData({
    required String token,
    required DateTime expireDate,
  }) async {
    await SecureStorageService.setValue<String>('token', token);
    await SecureStorageService.setValue<String>(
        'token_exp', expireDate.toIso8601String());
  }

  static void setBeniHatirla(bool beniHatirla) {
    SecureStorageService.setValue<bool>('beni_hatirla', beniHatirla);
  }

  static Future<int?> getUserId() async {
    final value = await SecureStorageService.getValue<int>('user_id');
    return value is int ? value : null;
  }
}

class SecureStorageService {
  static const _storage = FlutterSecureStorage();

  /// Generic yazma.
  /// Eğer [value] bir String ise direkt saklar,
  /// aksi halde JSON encode edip saklar.
  static Future<void> setValue<T>(String key, T value) async {
    if (value is String) {
      // String ise doğrudan sakla
      await _storage.write(key: key, value: value);
    } else {
      // Başka tip (örn. Map, List) -> JSON'a çevir
      final jsonStr = jsonEncode(value);
      await _storage.write(key: key, value: jsonStr);
    }
  }

  /// Generic okuma.
  /// T == String ise doğrudan döndürür,
  /// aksi halde JSON decode edip T'ye cast etmeye çalışır.
  static Future<T?> getValue<T>(String key) async {
    final raw = await _storage.read(key: key);
    if (raw == null) return null;

    if (T == String) {
      return raw as T;
    } else {
      // decode
      try {
        final decoded = jsonDecode(raw);
        return decoded as T;
      } catch (e) {
        return null;
      }
    }
  }

  /// Silme
  static Future<void> remove(String key) async {
    await _storage.delete(key: key);
  }

  /// Tümünü silme
  static Future<void> clearAll() async {
    await _storage.deleteAll();
  }
}
