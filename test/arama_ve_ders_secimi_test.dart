// Türkçe harfli arama, geçmiş derslerde boş pencere ve ana sayfanın sıradaki
// dersi: ekransız kurallar.

import 'package:fitcall/common/arama.dart';
import 'package:fitcall/models/2_uye/basit_uye_model.dart';
import 'package:fitcall/models/2_uye/gecmis_ders_model.dart';
import 'package:fitcall/models/2_uye/uye_model.dart';
import 'package:fitcall/models/5_etkinlik/etkinlik_model.dart';
import 'package:fitcall/models/9_yonetici/etkinlik_yonetim_models.dart';
import 'package:fitcall/screens/2_uye/home/uye_home_page.dart';
import 'package:fitcall/services/uye/gecmis_ders_arama.dart';
import 'package:flutter_test/flutter_test.dart';

import '../tool/magaza_gorselleri/demo_veri.dart' as demo;

GecmisDersModel _gecmis(int id, DateTime an) => GecmisDersModel.fromJson({
      'id': id,
      'baslangic_tarih_saat': an.toIso8601String(),
      'bitis_tarih_saat': an.add(const Duration(hours: 1)).toIso8601String(),
    });

void main() {
  group('Arama', () {
    test('I, İ, ı, i aynı harf sayılır', () {
      for (final yazi in ['Irmak', 'IRMAK', 'ırmak', 'irmak']) {
        expect(aramaAnahtari(yazi), 'irmak', reason: yazi);
      }
      expect(aramaAnahtari(' İSMAİL '), 'ismail');
      expect(aramaAnahtari('ISMAIL'), 'ismail');
    });

    test('üye listeleri iki yazımla da bulur', () {
      const uye = BasitUyeModel(
          id: 1, adSoyad: 'AYŞE YILDIZ', uyeNo: 42, telefon: '5551234567');
      for (final sorgu in [
        'yıldız',
        'yildiz',
        'ayşe yıldız',
        '555 123',
        '42'
      ]) {
        expect(uye.matches(sorgu), isTrue, reason: sorgu);
      }
      expect(uye.matches('irmak'), isFalse);

      final secenek = SecenekUye.fromJson({'id': 2, 'ad_soyad': 'Irmak Şahin'});
      expect(secenek.eslesiyorMu('ırmak'), isTrue);
      expect(secenek.eslesiyorMu('Irmak'), isTrue);
      expect(secenek.eslesiyorMu('mehmet'), isFalse);
    });
  });

  group('Geçmiş dersler: daha eski', () {
    final bitis = DateTime(2026, 9, 1);

    test('bir aylık boşluk listeyi bitirmez', () async {
      final haziran = _gecmis(7, DateTime(2026, 6, 10, 18));
      final sonuc = await dahaEskiDersler(bitis, getir: (bas, bit) async {
        final an = haziran.baslangicTarihSaat;
        return !an.isBefore(bas) && an.isBefore(bit) ? [haziran] : [];
      });
      expect(sonuc.dersler.single.id, 7);
      expect(sonuc.baslangic.isBefore(haziran.baslangicTarihSaat), isTrue);
    });

    test('dolu ilk pencerede tek istek atılır', () async {
      var istek = 0;
      final sonuc = await dahaEskiDersler(bitis, getir: (bas, bit) async {
        istek++;
        expect(bit.difference(bas).inDays, 30);
        return [_gecmis(1, bas)];
      });
      expect(istek, 1);
      expect(sonuc.dersler, hasLength(1));
    });

    test('hiç ders yoksa pencereler bitişik ve sonlu', () async {
      final sinirlar = <(DateTime, DateTime)>[];
      final sonuc = await dahaEskiDersler(bitis, getir: (bas, bit) async {
        sinirlar.add((bas, bit));
        return [];
      });
      expect(sonuc.dersler, isEmpty);
      for (var i = 1; i < sinirlar.length; i++) {
        expect(sinirlar[i].$2, sinirlar[i - 1].$1);
      }
      // Sunucu 366 günden geniş pencereyi sessizce daraltıyor.
      expect(
          sinirlar.every((s) => s.$2.difference(s.$1).inDays <= 366), isTrue);
    });
  });

  group('Ana sayfa: sıradaki ders', () {
    EtkinlikModel ders(int id, DateTime an, {bool iptal = false}) =>
        EtkinlikModel.fromMap(Map<String, dynamic>.from(
            demo.ders(id: id, baslangic: an, iptal: iptal)));

    test('gelecek haftanın dersi bulunur; geçmiş ve iptal sayılmaz', () {
      final an = DateTime(2026, 12, 24, 12); // perşembe
      final sonuc = siradakiDers([
        ders(1, DateTime(2026, 12, 23, 18)),
        ders(4, DateTime(2026, 12, 30, 18)),
        ders(2, DateTime(2026, 12, 25, 18), iptal: true),
        ders(3, DateTime(2026, 12, 28, 18)),
      ], an);
      expect(sonuc?.id, 3);
    });

    test('ileri ders yoksa null', () {
      final an = DateTime(2026, 12, 24, 12);
      expect(siradakiDers([ders(1, DateTime(2026, 12, 23, 18))], an), isNull);
    });
  });

  test('sorumlu hocanın adı cihaz kaydında korunur', () {
    final uye = UyeModel.fromJson(
        {'id': 1, 'sorumlu_hoca': 12, 'sorumlu_hoca_adi': 'Ali Kaya'});
    expect(UyeModel.fromJson(uye.toJson()).sorumluHocaAdi, 'Ali Kaya');
  });
}
