// ignore_for_file: use_build_context_synchronously

import 'package:fitcall/common/arama.dart';
import 'package:fitcall/screens/1_common/ogrenme/ogrenme_hedefi.dart';
import 'package:fitcall/screens/1_common/ogrenme/hedefler.dart';
import 'package:fitcall/models/3_antrenor/ders_devir_talebi_model.dart';
import 'package:fitcall/models/5_etkinlik/etkinlik_model.dart';
import 'package:fitcall/screens/1_common/widgets/show_message_widget.dart';
import 'package:fitcall/services/antrenor/antrenor_api_service.dart';
import 'package:fitcall/services/api_exception.dart';
import 'package:fitcall/screens/1_common/widgets/alt_sayfa.dart';
import 'package:fitcall/screens/1_common/widgets/iskelet.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter/services.dart';
import 'takvim_constants.dart';
import 'package:fitcall/common/tema.dart';
import 'package:fitcall/screens/1_common/widgets/buton_yukleniyor.dart';

class LessonDevirDialog extends StatefulWidget {
  final EtkinlikModel ders;
  final VoidCallback onSuccess;

  const LessonDevirDialog({
    super.key,
    required this.ders,
    required this.onSuccess,
  });

  static Future<void> show({
    required BuildContext context,
    required EtkinlikModel ders,
    required VoidCallback onSuccess,
  }) {
    return altSayfaGoster<void>(
      context,
      cocuk: LessonDevirDialog(ders: ders, onSuccess: onSuccess),
    );
  }

  @override
  State<LessonDevirDialog> createState() => _LessonDevirDialogState();
}

class _LessonDevirDialogState extends State<LessonDevirDialog> {
  bool _loading = true;
  bool _saving = false;
  String? _yuklemeHatasi;

  String? _rol; // 'ANA' | 'YARDIMCI'
  List<DevirAdayAntrenorModel> _adaylar = const [];
  DevirAdayAntrenorModel? _secilen;
  final _notCtrl = TextEditingController();

  AktifDevirTalebiModel? get _mevcutTalep => widget.ders.aktifDevirTalebi;

  bool get _benTalepEden =>
      _mevcutTalep != null && _mevcutTalep!.benTalepEdenim;

  @override
  void initState() {
    super.initState();
    if (_mevcutTalep == null) {
      _adaylariYukle();
    } else {
      _loading = false;
    }
  }

  @override
  void dispose() {
    _notCtrl.dispose();
    super.dispose();
  }

  Future<void> _adaylariYukle() async {
    try {
      final res = await DersDevirService.getAdayAntrenorListesi(
        dersId: widget.ders.id,
      );
      final data = res.data;
      if (!mounted) return;
      setState(() {
        _rol = data?.rol;
        _adaylar = data?.antrenorler ?? const [];
        _loading = false;
      });
    } on ApiException catch (e) {
      if (!mounted) return;
      setState(() {
        _yuklemeHatasi = e.message;
        _loading = false;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _yuklemeHatasi = 'Antrenör listesi alınamadı: $e';
        _loading = false;
      });
    }
  }

  Future<void> _talepGonder() async {
    if (_secilen == null) return;
    if (!_secilen!.devralabilirMi) {
      ShowMessage.error(
          context, _secilen!.engelNedeni ?? 'Bu antrenöre devir yapılamaz.');
      return;
    }

    setState(() => _saving = true);
    HapticFeedback.mediumImpact();

    try {
      await DersDevirService.talepOlustur(
        dersId: widget.ders.id,
        hedefAntrenorId: _secilen!.id,
        talepNotu: _notCtrl.text.trim(),
      );
      if (mounted) {
        Navigator.pop(context);
        ShowMessage.success(context, 'Devir talebi gönderildi.');
        widget.onSuccess();
      }
    } on ApiException catch (e) {
      setState(() => _saving = false);
      if (mounted) ShowMessage.error(context, e.message);
    } catch (e) {
      setState(() => _saving = false);
      if (mounted) ShowMessage.error(context, 'Hata: $e');
    }
  }

  Future<void> _talepGeriCek() async {
    final talep = _mevcutTalep;
    if (talep == null) return;

    setState(() => _saving = true);
    HapticFeedback.mediumImpact();

    try {
      await DersDevirService.talepGeriCek(talepId: talep.id);
      if (mounted) {
        Navigator.pop(context);
        ShowMessage.success(context, 'Devir talebi geri çekildi.');
        widget.onSuccess();
      }
    } on ApiException catch (e) {
      setState(() => _saving = false);
      if (mounted) ShowMessage.error(context, e.message);
    } catch (e) {
      setState(() => _saving = false);
      if (mounted) ShowMessage.error(context, 'Hata: $e');
    }
  }

  Future<void> _antrenorSecimAc() async {
    HapticFeedback.selectionClick();
    final secilen = await showModalBottomSheet<DevirAdayAntrenorModel>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      backgroundColor: Colors.transparent,
      builder: (_) => _AntrenorSecimSheet(
        adaylar: _adaylar,
        secilenId: _secilen?.id,
      ),
    );
    if (secilen != null) {
      setState(() => _secilen = secilen);
    }
  }

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      width: double.infinity,
      child: Builder(
        builder: (context) => Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            _buildHeader(),
            Flexible(child: _buildBody()),
            _buildActions(),
          ],
        ),
      ),
    );
  }

  Widget _buildHeader() {
    return Container(
      padding: const EdgeInsets.all(20),
      decoration: BoxDecoration(
        color: context.takvim.primary.withValues(alpha: 0.08),
        borderRadius: const BorderRadius.vertical(top: Radius.circular(20)),
      ),
      child: Row(
        children: [
          Container(
            padding: const EdgeInsets.all(10),
            decoration: BoxDecoration(
              color: context.takvim.primary.withValues(alpha: 0.15),
              borderRadius: BorderRadius.circular(12),
            ),
            child: Icon(Icons.swap_horiz_rounded,
                color: context.takvim.primary, size: 22),
          ),
          const SizedBox(width: 14),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  _mevcutTalep != null ? 'Devir Talebi' : 'Dersi Devret',
                  style: const TextStyle(
                      fontSize: 18, fontWeight: FontWeight.w700),
                ),
                const SizedBox(height: 2),
                Text(
                  '${TimeUtils.formatDateFull(widget.ders.baslangicTarihSaat)} • ${TimeUtils.formatTime(widget.ders.baslangicTarihSaat)}',
                  style: TextStyle(
                      fontSize: 13, color: context.takvim.textSecondary),
                ),
              ],
            ),
          ),
          IconButton(
            tooltip: 'Kapat',
            onPressed: () => Navigator.pop(context),
            icon: const Icon(Icons.close_rounded),
            style: IconButton.styleFrom(
              backgroundColor: Theme.of(context).colorScheme.surface,
              foregroundColor: context.takvim.textSecondary,
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildBody() {
    if (_loading) {
      return const SizedBox(
        height: 200,
        child: IskeletListe(satirSayisi: 3, kaydirilabilir: false),
      );
    }

    if (_yuklemeHatasi != null) {
      return Padding(
        padding: const EdgeInsets.all(24),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(Icons.error_outline_rounded,
                color: context.takvim.cancelled, size: 40),
            const SizedBox(height: 12),
            Text(_yuklemeHatasi!,
                textAlign: TextAlign.center,
                style: TextStyle(color: context.takvim.textSecondary)),
          ],
        ),
      );
    }

    if (_mevcutTalep != null) {
      return _buildMevcutTalepView(_mevcutTalep!);
    }

    return _buildYeniTalepForm();
  }

  Widget _buildMevcutTalepView(AktifDevirTalebiModel t) {
    return SingleChildScrollView(
      padding: const EdgeInsets.fromLTRB(20, 16, 20, 20),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Container(
            width: double.infinity,
            padding: const EdgeInsets.all(16),
            decoration: BoxDecoration(
              color: context.takvim.pending.withValues(alpha: 0.1),
              borderRadius: BorderRadius.circular(16),
              border: Border.all(
                  color: context.takvim.pending.withValues(alpha: 0.3)),
            ),
            child: Row(
              children: [
                Container(
                  padding: const EdgeInsets.all(8),
                  decoration: BoxDecoration(
                    color: context.takvim.pending.withValues(alpha: 0.15),
                    borderRadius: BorderRadius.circular(10),
                  ),
                  child: Icon(Icons.pending_rounded,
                      color: context.takvim.pending, size: 22),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Text(
                    _benTalepEden
                        ? 'Devir talebi cevap bekliyor'
                        : 'Size devir teklifi geldi',
                    style: TextStyle(
                      fontSize: 15,
                      fontWeight: FontWeight.w700,
                      color: context.takvim.pending,
                    ),
                  ),
                ),
              ],
            ),
          ),
          if (!_benTalepEden) ...[
            const SizedBox(height: 10),
            Text(
              'Teklifi kabul etmek ya da reddetmek için Bildirimler '
              'sayfasındaki devir bildirimini açın.',
              style: TextStyle(
                fontSize: 12,
                color: context.takvim.textSecondary,
              ),
            ),
          ],
          const SizedBox(height: 16),
          _kvRow('Rol', t.rolLabel),
          _kvRow('Talep eden', t.talepEdenAntrenorAdi),
          _kvRow('Hedef antrenör', t.hedefAntrenorAdi),
          if ((t.talepNotu ?? '').isNotEmpty) ...[
            const SizedBox(height: 8),
            Text(
              'Not',
              style: TextStyle(fontSize: 12, color: context.takvim.textMuted),
            ),
            const SizedBox(height: 4),
            Container(
              width: double.infinity,
              padding: const EdgeInsets.all(12),
              decoration: BoxDecoration(
                color: Colors.grey.withValues(alpha: 0.10),
                borderRadius: BorderRadius.circular(10),
              ),
              child: Text(t.talepNotu!, style: const TextStyle(fontSize: 13)),
            ),
          ],
        ],
      ),
    );
  }

  Widget _kvRow(String k, String v) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 4),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          SizedBox(
            width: 110,
            child: Text(
              k,
              style: TextStyle(
                fontSize: 12,
                color: context.takvim.textMuted,
                fontWeight: FontWeight.w500,
              ),
            ),
          ),
          Expanded(
            child: Text(v,
                style:
                    const TextStyle(fontSize: 13, fontWeight: FontWeight.w500)),
          ),
        ],
      ),
    );
  }

  Widget _buildYeniTalepForm() {
    final rolLabel =
        _rol == DevirRolu.ana ? 'ana antrenör' : 'yardımcı antrenör';

    return SingleChildScrollView(
      padding: const EdgeInsets.fromLTRB(20, 16, 20, 20),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Container(
            padding: const EdgeInsets.all(12),
            decoration: BoxDecoration(
              color: context.renkler.bilgiZemin,
              borderRadius: BorderRadius.circular(12),
              border: Border.all(
                  color: context.renkler.bilgi.withValues(alpha: 0.35)),
            ),
            child: Row(
              children: [
                Icon(Icons.info_outline_rounded,
                    color: context.renkler.bilgi, size: 20),
                const SizedBox(width: 10),
                Expanded(
                  child: Text(
                    'Bu derste $rolLabel olarak görev yapıyorsunuz. Seçtiğiniz antrenöre devir teklifi gönderilecek.',
                    style: TextStyle(
                        fontSize: 12,
                        color: Theme.of(context).colorScheme.onSurface),
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 16),
          const Text(
            'Antrenör',
            style: TextStyle(fontSize: 14, fontWeight: FontWeight.w600),
          ),
          const SizedBox(height: 8),
          _buildDropdownButton(),
          const SizedBox(height: 16),
          const Text(
            'Not (isteğe bağlı)',
            style: TextStyle(fontSize: 14, fontWeight: FontWeight.w600),
          ),
          const SizedBox(height: 8),
          TextField(
            controller: _notCtrl,
            maxLines: 3,
            maxLength: 500,
            decoration: InputDecoration(
              hintText: 'Devir nedeni / mesaj...',
              border:
                  OutlineInputBorder(borderRadius: BorderRadius.circular(12)),
              filled: true,
              fillColor: Colors.grey.withValues(alpha: 0.10),
              contentPadding: const EdgeInsets.all(12),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildDropdownButton() {
    if (_adaylar.isEmpty) {
      return Container(
        width: double.infinity,
        padding: const EdgeInsets.all(14),
        decoration: BoxDecoration(
          color: Colors.grey.withValues(alpha: 0.10),
          borderRadius: BorderRadius.circular(12),
          border:
              Border.all(color: Theme.of(context).colorScheme.outlineVariant),
        ),
        child: Text(
          'Devredilecek antrenör bulunamadı.',
          style: TextStyle(color: context.takvim.textSecondary, fontSize: 13),
        ),
      );
    }

    final secili = _secilen;
    Color? renk;
    if (secili != null) {
      try {
        final hex = (secili.renk ?? '').replaceAll('#', '');
        renk = hex.length == 6
            ? Color(int.parse('FF$hex', radix: 16))
            : context.takvim.primary;
      } catch (_) {
        renk = context.takvim.primary;
      }
    }

    return OgrenmeHedefi(
      id: Hedef.devirAntrenorKutusu,
      child: Material(
        color: Colors.transparent,
        child: InkWell(
          onTap: _antrenorSecimAc,
          borderRadius: BorderRadius.circular(12),
          child: Container(
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 12),
            decoration: BoxDecoration(
              color: Colors.grey.withValues(alpha: 0.10),
              borderRadius: BorderRadius.circular(12),
              border: Border.all(
                color: secili != null
                    ? context.takvim.primary
                    : Theme.of(context).colorScheme.outlineVariant,
                width: secili != null ? 1.5 : 1,
              ),
            ),
            child: Row(
              children: [
                if (secili != null) ...[
                  CircleAvatar(
                    backgroundColor: renk!.withValues(alpha: 0.2),
                    radius: 14,
                    child: Text(
                      secili.adi.isNotEmpty ? secili.adi[0].toUpperCase() : '?',
                      style: TextStyle(
                          color: renk,
                          fontWeight: FontWeight.w700,
                          fontSize: 12),
                    ),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Text(
                      secili.adSoyad,
                      style: const TextStyle(
                          fontSize: 14, fontWeight: FontWeight.w600),
                      overflow: TextOverflow.ellipsis,
                    ),
                  ),
                ] else ...[
                  Icon(Icons.person_search_rounded,
                      size: 20, color: context.takvim.textMuted),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Text(
                      'Antrenör seçin...',
                      style: TextStyle(
                        fontSize: 14,
                        color: context.takvim.textSecondary,
                      ),
                    ),
                  ),
                ],
                Icon(Icons.keyboard_arrow_down_rounded,
                    color: context.takvim.textSecondary),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildActions() {
    if (_mevcutTalep != null) {
      return Container(
        padding: const EdgeInsets.all(20),
        decoration: BoxDecoration(
          color: Colors.grey.withValues(alpha: 0.10),
          borderRadius:
              const BorderRadius.vertical(bottom: Radius.circular(20)),
        ),
        child: Row(
          children: [
            Expanded(
              child: OutlinedButton(
                onPressed: () => Navigator.pop(context),
                style: OutlinedButton.styleFrom(
                  padding: const EdgeInsets.symmetric(vertical: 14),
                  shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(12)),
                ),
                child: const Text('Kapat'),
              ),
            ),
            if (_benTalepEden) ...[
              const SizedBox(width: 12),
              Expanded(
                flex: 2,
                child: FilledButton.icon(
                  onPressed: _saving ? null : _talepGeriCek,
                  icon: _saving
                      ? const SizedBox(
                          width: 18,
                          height: 18,
                          child: ButonYukleniyorGostergesi(kalinlik: 2))
                      : const Icon(Icons.undo_rounded, size: 18),
                  label: const Text('Talebi Geri Çek',
                      style:
                          TextStyle(fontWeight: FontWeight.w600, fontSize: 13)),
                  style: FilledButton.styleFrom(
                    backgroundColor: context.takvim.pending,
                    padding: const EdgeInsets.symmetric(vertical: 14),
                    shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(12)),
                  ),
                ),
              ),
            ],
          ],
        ),
      );
    }

    final canSend = _secilen != null && _secilen!.devralabilirMi && !_saving;

    return Container(
      padding: const EdgeInsets.all(20),
      decoration: BoxDecoration(
        color: Colors.grey.withValues(alpha: 0.10),
        borderRadius: const BorderRadius.vertical(bottom: Radius.circular(20)),
      ),
      child: Row(
        children: [
          Expanded(
            child: OutlinedButton(
              onPressed: () => Navigator.pop(context),
              style: OutlinedButton.styleFrom(
                padding: const EdgeInsets.symmetric(vertical: 14),
                shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(12)),
              ),
              child: const Text('Vazgeç'),
            ),
          ),
          const SizedBox(width: 12),
          Expanded(
            flex: 2,
            child: FilledButton(
              onPressed: canSend ? _talepGonder : null,
              style: FilledButton.styleFrom(
                backgroundColor: context.takvim.primary,
                padding: const EdgeInsets.symmetric(vertical: 14),
                shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(12)),
              ),
              child: _saving
                  ? const SizedBox(
                      height: 20,
                      width: 20,
                      child: ButonYukleniyorGostergesi(kalinlik: 2))
                  : const Text('Devir Talebi Gönder',
                      style: TextStyle(fontWeight: FontWeight.w600)),
            ),
          ),
        ],
      ),
    );
  }
}

/* ============================================================================
 *                       ANTRENÖR SEÇİM BOTTOM SHEET
 * ============================================================================
 */

class _AntrenorSecimSheet extends StatefulWidget {
  final List<DevirAdayAntrenorModel> adaylar;
  final int? secilenId;

  const _AntrenorSecimSheet({
    required this.adaylar,
    this.secilenId,
  });

  @override
  State<_AntrenorSecimSheet> createState() => _AntrenorSecimSheetState();
}

class _AntrenorSecimSheetState extends State<_AntrenorSecimSheet> {
  final _aramaCtrl = TextEditingController();
  String _aramaText = '';

  @override
  void dispose() {
    _aramaCtrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final aranan = aramaAnahtari(_aramaText);
    final filtreli = aranan.isEmpty
        ? widget.adaylar
        : widget.adaylar
            .where((a) => aramaAnahtari(a.adSoyad).contains(aranan))
            .toList();
    // Rehber: devralabilen ilk hoca parlar.
    final ilkUygun = filtreli.where((x) => x.devralabilirMi).firstOrNull;

    return DraggableScrollableSheet(
      initialChildSize: 0.7,
      minChildSize: 0.4,
      maxChildSize: 0.9,
      expand: false,
      builder: (_, scrollController) {
        return Container(
          decoration: BoxDecoration(
            color: Theme.of(context).colorScheme.surface,
            borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
          ),
          child: Column(
            children: [
              Container(
                width: 40,
                height: 4,
                margin: const EdgeInsets.only(top: 12, bottom: 8),
                decoration: BoxDecoration(
                  color: Theme.of(context).colorScheme.outlineVariant,
                  borderRadius: BorderRadius.circular(2),
                ),
              ),
              Padding(
                padding: const EdgeInsets.fromLTRB(20, 8, 20, 12),
                child: Row(
                  children: [
                    const Expanded(
                      child: Text(
                        'Antrenör Seç',
                        style: TextStyle(
                            fontSize: 18, fontWeight: FontWeight.w700),
                      ),
                    ),
                    IconButton(
                      tooltip: 'Kapat',
                      onPressed: () => Navigator.pop(context),
                      icon: const Icon(Icons.close_rounded),
                      padding: EdgeInsets.zero,
                      constraints:
                          const BoxConstraints(minWidth: 32, minHeight: 32),
                    ),
                  ],
                ),
              ),
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 20),
                child: TextField(
                  controller: _aramaCtrl,
                  autofocus: false,
                  onChanged: (v) => setState(() => _aramaText = v),
                  decoration: InputDecoration(
                    hintText: 'Antrenör ara...',
                    prefixIcon: const Icon(Icons.search_rounded, size: 20),
                    suffixIcon: _aramaText.isNotEmpty
                        ? IconButton(
                            tooltip: 'Kapat',
                            icon: const Icon(Icons.close_rounded, size: 18),
                            onPressed: () {
                              _aramaCtrl.clear();
                              setState(() => _aramaText = '');
                            },
                          )
                        : null,
                    border: OutlineInputBorder(
                        borderRadius: BorderRadius.circular(12)),
                    filled: true,
                    fillColor: Colors.grey.withValues(alpha: 0.10),
                    contentPadding:
                        const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
                    isDense: true,
                  ),
                ),
              ),
              const SizedBox(height: 12),
              Expanded(
                child: filtreli.isEmpty
                    ? Center(
                        child: Padding(
                          padding: const EdgeInsets.all(32),
                          child: Text(
                            _aramaText.isEmpty
                                ? 'Antrenör yok'
                                : '"$_aramaText" için sonuç yok',
                            style:
                                TextStyle(color: context.takvim.textSecondary),
                          ),
                        ),
                      )
                    : ListView.separated(
                        controller: scrollController,
                        padding: const EdgeInsets.fromLTRB(12, 0, 12, 20),
                        itemCount: filtreli.length,
                        separatorBuilder: (_, __) => const SizedBox(height: 4),
                        itemBuilder: (_, i) {
                          final a = filtreli[i];
                          return ogrenmeHedefiSar(
                              identical(a, ilkUygun) ? Hedef.devirAday : null,
                              _buildTile(a));
                        },
                      ),
              ),
            ],
          ),
        );
      },
    );
  }

  Widget _buildTile(DevirAdayAntrenorModel a) {
    final disabled = !a.devralabilirMi;
    final selected = !disabled && widget.secilenId == a.id;

    Color renk;
    try {
      final hex = (a.renk ?? '').replaceAll('#', '');
      renk = hex.length == 6
          ? Color(int.parse('FF$hex', radix: 16))
          : context.takvim.primary;
    } catch (_) {
      renk = context.takvim.primary;
    }

    return Opacity(
      opacity: disabled ? 0.5 : 1.0,
      child: Material(
        color: Colors.transparent,
        child: InkWell(
          onTap: disabled
              ? null
              : () {
                  HapticFeedback.selectionClick();
                  Navigator.pop(context, a);
                },
          borderRadius: BorderRadius.circular(10),
          child: Container(
            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 10),
            decoration: BoxDecoration(
              color: selected
                  ? context.takvim.primary.withValues(alpha: 0.08)
                  : Colors.transparent,
              borderRadius: BorderRadius.circular(10),
              border: Border.all(
                color: selected ? context.takvim.primary : Colors.transparent,
                width: selected ? 1.5 : 0,
              ),
            ),
            child: Row(
              children: [
                CircleAvatar(
                  backgroundColor: renk.withValues(alpha: 0.2),
                  radius: 18,
                  child: Text(
                    a.adi.isNotEmpty ? a.adi[0].toUpperCase() : '?',
                    style: TextStyle(
                        color: renk, fontWeight: FontWeight.w700, fontSize: 14),
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Text(
                        a.adSoyad,
                        style: const TextStyle(
                            fontSize: 14, fontWeight: FontWeight.w600),
                        overflow: TextOverflow.ellipsis,
                      ),
                      if (disabled && (a.engelNedeni ?? '').isNotEmpty)
                        Padding(
                          padding: const EdgeInsets.only(top: 2),
                          child: Text(
                            a.engelNedeni!,
                            style: TextStyle(
                              fontSize: 11,
                              color: context.takvim.cancelled,
                              fontWeight: FontWeight.w500,
                            ),
                            overflow: TextOverflow.ellipsis,
                          ),
                        ),
                    ],
                  ),
                ),
                if (selected)
                  Icon(Icons.check_circle_rounded,
                      color: context.takvim.primary, size: 22),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
