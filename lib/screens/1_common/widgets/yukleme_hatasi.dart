// lib/screens/1_common/widgets/yukleme_hatasi.dart

import 'package:fitcall/common/tema.dart';
import 'package:fitcall/screens/1_common/widgets/bos_durum.dart';
import 'package:fitcall/services/api_exception.dart';
import 'package:material_ui/material_ui.dart';

/// Veri alınamadığında ekranda kalan görünüm. Geçici mesaj kaybolunca boş
/// liste ya da sıfır bakiye gerçekmiş gibi duruyordu ("Borcunuz yok").
class YuklemeHatasi extends StatelessWidget {
  final String baslik;
  final String aciklama;
  final VoidCallback onTekrar;

  const YuklemeHatasi({
    super.key,
    required this.baslik,
    this.aciklama = varsayilanAciklama,
    required this.onTekrar,
  });

  static const varsayilanAciklama = 'Bağlantını kontrol edip tekrar dene.';

  /// Sunucunun mesajı varsa o, yoksa genel açıklama.
  static String mesaj(Object? hata) =>
      hata is ApiException && hata.message.trim().isNotEmpty
          ? hata.message
          : varsayilanAciklama;

  @override
  Widget build(BuildContext context) => BosDurum(
        ikon: Icons.cloud_off_rounded,
        baslik: baslik,
        aciklama: aciklama,
        ikonRengi: context.cs.error,
        eylemEtiketi: 'Tekrar dene',
        eylemIkonu: Icons.refresh_rounded,
        onEylem: onTekrar,
      );
}
