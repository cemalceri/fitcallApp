import 'package:fitcall/common/routes.dart';
import 'package:fitcall/screens/1_common/ogrenme/ogrenme_butonu.dart';
import 'package:fitcall/screens/1_common/ogrenme/ogrenme_gorevi.dart';
import 'package:fitcall/models/8_urun/uye_urun_model.dart';
import 'package:fitcall/screens/2_uye/widgets/uye_urun_list_view.dart';
import 'package:fitcall/services/urun/urun_api_service.dart';
import 'package:fitcall/screens/1_common/widgets/iskelet.dart';
import 'package:fitcall/screens/1_common/widgets/yukleme_hatasi.dart';
import 'package:material_ui/material_ui.dart';

class UyeUrunListPage extends StatefulWidget {
  const UyeUrunListPage({super.key});

  @override
  State<UyeUrunListPage> createState() => _UyeUrunListPageState();
}

class _UyeUrunListPageState extends State<UyeUrunListPage> {
  late Future<List<UyeUrunModel>> _future;

  @override
  void initState() {
    super.initState();
    _future = _fetchUrunler();
  }

  /// Hata yutulmaz: boş liste "paketin yok" demek, FutureBuilder ayrı çizer.
  Future<List<UyeUrunModel>> _fetchUrunler() async =>
      (await UyeUrunApiService.fetchUrunList()).data ?? [];

  Future<void> _refresh() async {
    final f = _fetchUrunler();
    setState(() {
      _future = f;
    });
    try {
      await f;
    } catch (_) {
      // Hata görünümünü FutureBuilder çizer.
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        elevation: 0,
        surfaceTintColor: Colors.transparent,
        title: const Text(
          'Üyelik & Paket Bilgilerim',
          style: TextStyle(fontWeight: FontWeight.w700),
        ),
        actions: [
          OgrenmeButonu(
            sayfa: OgrenmeSayfasi.uyeUrunler,
            sssRotasi: routeEnums[SayfaAdi.yardim]!,
          ),
          const SizedBox(width: 4),
        ],
      ),
      body: RefreshIndicator(
        onRefresh: _refresh,
        child: FutureBuilder<List<UyeUrunModel>>(
          future: _future,
          builder: (context, snap) {
            if (snap.connectionState == ConnectionState.waiting) {
              return const IskeletListe();
            } else if (snap.hasError) {
              return YuklemeHatasi(
                baslik: 'Bilgiler alınamadı',
                aciklama: YuklemeHatasi.mesaj(snap.error),
                onTekrar: _refresh,
              );
            }

            final list = snap.data ?? const <UyeUrunModel>[];
            // ListView içeriği boş olsa da RefreshIndicator çalışsın diye
            // her durumda kaydırılabilir bir gövde döndürüyoruz.
            return UyeUrunListView(urunler: list);
          },
        ),
      ),
    );
  }
}
