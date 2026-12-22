// lib/services/uye/gecmis_ders_arama.dart

import 'package:fitcall/models/2_uye/gecmis_ders_model.dart';

/// Geriye doğru bakılan pencereler (gün). İlki boş çıkarsa ders verilen ara
/// 30 günden uzundur; sonrakiler sunucunun en geniş penceresi (366 gün,
/// api/etkinlik/gecmis_dersler.py). Hepsi boşsa daha eski ders yok sayılır.
const List<int> _pencereler = [30, 366, 366, 366];

/// [bitis]ten geriye, ders bulunan ilk pencereye kadar bakar. Boş dönen ilk
/// pencerede durulunca bir aydan uzun ara veren üye aradan önceki derslerine
/// ulaşamıyordu.
Future<({List<GecmisDersModel> dersler, DateTime baslangic})> dahaEskiDersler(
  DateTime bitis, {
  required Future<List<GecmisDersModel>> Function(DateTime bas, DateTime bit)
      getir,
}) async {
  var son = bitis;
  for (final gun in _pencereler) {
    final bas = son.subtract(Duration(days: gun));
    final dersler = await getir(bas, son);
    son = bas;
    if (dersler.isNotEmpty) return (dersler: dersler, baslangic: bas);
  }
  return (dersler: const <GecmisDersModel>[], baslangic: son);
}
