// lib/screens/3_antrenor/eksik_yoklama/antrenor_eksik_yoklama_page.dart
// ignore_for_file: use_build_context_synchronously

import 'package:fitcall/common/routes.dart';
import 'package:fitcall/screens/1_common/ogrenme/ogrenme_gorevi.dart';
import 'package:fitcall/screens/1_common/ogrenme/ogrenme_butonu.dart';
import 'package:fitcall/models/5_etkinlik/etkinlik_model.dart';
import 'package:fitcall/screens/1_common/widgets/show_message_widget.dart';
import 'package:fitcall/screens/1_common/widgets/spinner_widgets.dart';
import 'package:fitcall/screens/1_common/widgets/yukleme_hatasi.dart';
import 'package:fitcall/screens/3_antrenor/eksik_yoklama/widgets/eksik_yoklama_listesi.dart';
import 'package:fitcall/screens/3_antrenor/takvim/widgets/lesson_approval_dialog.dart';
import 'package:fitcall/services/antrenor/antrenor_api_service.dart';
import 'package:fitcall/services/core/storage_service.dart';
import 'package:material_ui/material_ui.dart';

class AntrenorEksikYoklamaPage extends StatefulWidget {
  const AntrenorEksikYoklamaPage({super.key});

  @override
  State<AntrenorEksikYoklamaPage> createState() =>
      _AntrenorEksikYoklamaPageState();
}

class _AntrenorEksikYoklamaPageState extends State<AntrenorEksikYoklamaPage> {
  List<EtkinlikModel> _dersler = [];
  bool _isLoading = true;

  /// Son yükleme başarısızsa mesajı; liste boşken "eksik yok" yerine çizilir.
  String? _hata;
  int _userId = 0;

  @override
  void initState() {
    super.initState();
    _init();
  }

  Future<void> _init() async {
    _userId = await SecureStorageService.getValue('user_id') ?? 0;
    await _yukle();
  }

  Future<void> _yukle() async {
    if (mounted) {
      setState(() {
        _isLoading = true;
        _hata = null;
      });
    }
    try {
      final res = await AntrenorApiService.getAntrenorEksikYoklamalar();
      if (!mounted) return;
      setState(() {
        // İptal edilen dersin yoklaması olmaz. Backend zaten iptallileri
        // dışarıda bırakıyor; buradaki eleme, liste çekildikten sonra iptal
        // edilen ders için ekranın yanlış bilgi göstermemesi için.
        _dersler = (res.data ?? []).where((d) => !d.iptalMi).toList();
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

  void _dersTap(EtkinlikModel ders) {
    LessonApprovalDialog.show(
      context: context,
      ders: ders,
      userId: _userId,
      onSuccess: _yukle, // yoklama tamamlanınca liste yenilenir (ders düşer)
    );
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);

    return Scaffold(
      appBar: AppBar(
        elevation: 0,
        surfaceTintColor: Colors.transparent,
        title: const Text(
          'Eksik Yoklamalar',
          style: TextStyle(fontWeight: FontWeight.w700),
        ),
        actions: [
          OgrenmeButonu(
            sayfa: OgrenmeSayfasi.antrenorEksikYoklama,
            sssRotasi: routeEnums[SayfaAdi.antrenorYardim]!,
          ),
          const SizedBox(width: 4),
        ],
      ),
      body: _isLoading
          ? const LoadingSpinnerWidget(message: 'Yükleniyor...')
          : RefreshIndicator(
              onRefresh: _yukle,
              child: _dersler.isNotEmpty
                  ? EksikYoklamaListesi(
                      dersler: _dersler,
                      onDersTap: _dersTap,
                    )
                  : _hata != null
                      ? YuklemeHatasi(
                          baslik: 'Eksik yoklamalar alınamadı',
                          aciklama: _hata!,
                          onTekrar: _yukle,
                        )
                      : _bosDurum(theme),
            ),
    );
  }

  Widget _bosDurum(ThemeData theme) {
    return ListView(
      physics: const AlwaysScrollableScrollPhysics(),
      children: [
        const SizedBox(height: 100),
        Icon(Icons.task_alt_rounded,
            size: 64, color: const Color(0xFF10B981).withValues(alpha: 0.7)),
        const SizedBox(height: 16),
        Center(
          child: Text(
            'Eksik yoklama yok 🎉',
            style: TextStyle(
              fontSize: 16,
              fontWeight: FontWeight.w600,
              color: theme.colorScheme.onSurface,
            ),
          ),
        ),
        const SizedBox(height: 4),
        Center(
          child: Text(
            'Tüm derslerin yoklaması tamamlanmış.',
            style: TextStyle(
              fontSize: 13,
              color: theme.colorScheme.onSurfaceVariant,
            ),
          ),
        ),
      ],
    );
  }
}
