// =============================================================
// DETAIL PENGUMUMAN - dipakai Orang Tua & Guru
// Saat Orang Tua membuka halaman ini, server otomatis mencatat
// pengumuman sebagai sudah dibaca (read receipt).
// =============================================================
import 'package:flutter/material.dart';

import 'package:digital_book_connect/main.dart';
import 'package:digital_book_connect/models/announcement_model.dart';
import 'package:digital_book_connect/screens/admin/admin_widgets.dart';
import 'package:digital_book_connect/screens/pengumuman/announcement_widgets.dart';
import 'package:digital_book_connect/services/announcement_service.dart';
import 'package:digital_book_connect/widgets/app_widgets.dart';

class AnnouncementDetailScreen extends StatefulWidget {
  final int announcementId;
  // Data dari daftar agar isi langsung tampil sambil memuat versi terbaru
  final AnnouncementModel? initial;
  // Guru pembuat melihat statistik & daftar orang tua yang sudah membaca
  final bool untukGuru;
  // Dipanggil setelah detail berhasil dimuat oleh Orang Tua (sudah tercatat dibaca)
  final ValueChanged<int>? onDibaca;
  // Dapat diganti saat pengujian
  final AnnouncementService? service;
  final BukaUrl? bukaUrl;

  const AnnouncementDetailScreen({
    super.key,
    required this.announcementId,
    this.initial,
    this.untukGuru = false,
    this.onDibaca,
    this.service,
    this.bukaUrl,
  });

  @override
  State<AnnouncementDetailScreen> createState() => _AnnouncementDetailScreenState();
}

class _AnnouncementDetailScreenState extends State<AnnouncementDetailScreen> {
  AnnouncementModel? _data;
  bool _memuat = true;
  String? _error;

  AnnouncementService get _service => widget.service ?? const AnnouncementService();

  @override
  void initState() {
    super.initState();
    _data = widget.initial;
    _muat();
  }

  Future<void> _muat() async {
    setState(() {
      _memuat = true;
      _error = null;
    });

    try {
      final res = await _service.getDetail(widget.announcementId);
      if (!mounted) return;

      final data = res.data;
      setState(() {
        _memuat = false;
        if (res.isSuccess && data != null) {
          _data = data;
        } else {
          _error = res.message;
        }
      });
      if (res.isSuccess && !widget.untukGuru) widget.onDibaca?.call(widget.announcementId);
    } catch (_) {
      if (!mounted) return;
      setState(() {
        _memuat = false;
        _error = 'Terjadi kesalahan saat memuat pengumuman.';
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final data = _data;

    Widget isi;
    if (data == null) {
      isi = _memuat
          ? const Center(child: CircularProgressIndicator(color: AppColors.primary))
          : ListView(
              children: [
                PesanKosong(
                  icon: Icons.campaign_rounded,
                  judul: 'Pengumuman tidak dapat dibuka',
                  pesan: _error,
                  labelAksi: 'Coba Lagi',
                  onAksi: _muat,
                ),
              ],
            );
    } else {
      isi = RefreshIndicator(
        color: AppColors.primary,
        onRefresh: _muat,
        child: ListView(
          physics: const AlwaysScrollableScrollPhysics(),
          padding: const EdgeInsets.fromLTRB(20, 8, 20, 32),
          children: [
            if (_error != null) _BannerGagal(pesan: _error!, onUlangi: _muat),
            _KartuJudul(data: data),
            const SizedBox(height: 16),
            Container(
              width: double.infinity,
              padding: const EdgeInsets.all(16),
              decoration: kartuDecoration(),
              child: SelectableText(
                data.content,
                style: const TextStyle(fontSize: 14.5, height: 1.55, color: AppColors.textDark),
              ),
            ),
            if (data.attachment != null) ...[
              const SizedBox(height: 20),
              const SectionHeader(judul: 'Lampiran'),
              const SizedBox(height: 10),
              AttachmentView(attachment: data.attachment!, bukaUrl: widget.bukaUrl),
            ],
            if (widget.untukGuru) ...[
              const SizedBox(height: 20),
              _StatistikPembaca(data: data),
            ],
          ],
        ),
      );
    }

    return Scaffold(
      appBar: const JudulAppBar(judul: 'Detail Pengumuman'),
      body: isi,
    );
  }
}

class _KartuJudul extends StatelessWidget {
  final AnnouncementModel data;

  const _KartuJudul({required this.data});

  @override
  Widget build(BuildContext context) {
    return Container(
      clipBehavior: Clip.antiAlias,
      decoration: kartuDecoration(),
      child: Stack(
        children: [
          // Garis aksen merah untuk pengumuman penting
          if (data.isImportant)
            Positioned(left: 0, top: 0, bottom: 0, child: Container(width: 4, color: Colors.red.shade400)),
          Padding(
            padding: const EdgeInsets.fromLTRB(18, 16, 16, 16),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Wrap(
                  spacing: 6,
                  runSpacing: 6,
                  children: [
                    if (data.isImportant) const PriorityBadge(),
                    TargetChip(announcement: data),
                  ],
                ),
                const SizedBox(height: 10),
                Text(
                  data.title,
                  style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w700, color: AppColors.textDark),
                ),
                const SizedBox(height: 14),
                Row(
                  children: [
                    const CircleAvatar(
                      radius: 18,
                      backgroundColor: AppColors.primaryLight,
                      child: Icon(Icons.person_rounded, size: 20, color: AppColors.primary),
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            data.teacherName.isEmpty ? 'Guru' : data.teacherName,
                            style: const TextStyle(
                              fontSize: 13.5,
                              fontWeight: FontWeight.w600,
                              color: AppColors.textDark,
                            ),
                          ),
                          Text(
                            [
                              formatWaktuPengumuman(data.publishedAt),
                              if (data.isEdited) 'diedit',
                            ].where((s) => s.isNotEmpty).join(' · '),
                            style: const TextStyle(fontSize: 12, color: AppColors.textGrey),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _StatistikPembaca extends StatelessWidget {
  final AnnouncementModel data;

  const _StatistikPembaca({required this.data});

  @override
  Widget build(BuildContext context) {
    final dibaca = data.readCount ?? data.readers.length;
    final sasaran = data.recipientCount ?? 0;
    final rasio = sasaran > 0 ? (dibaca / sasaran).clamp(0.0, 1.0) : 0.0;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const SectionHeader(judul: 'Statistik Pembaca'),
        const SizedBox(height: 10),
        Container(
          padding: const EdgeInsets.all(14),
          decoration: kartuDecoration(),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              InfoKecil(Icons.done_all_rounded, data.readStatsLabel, warna: AppColors.primary),
              if (sasaran > 0) ...[
                const SizedBox(height: 10),
                ClipRRect(
                  borderRadius: BorderRadius.circular(8),
                  child: LinearProgressIndicator(
                    value: rasio,
                    minHeight: 8,
                    color: AppColors.primary,
                    backgroundColor: AppColors.primaryLight,
                  ),
                ),
              ],
            ],
          ),
        ),
        const SizedBox(height: 12),
        if (data.readers.isEmpty)
          const Text(
            'Belum ada orang tua yang membaca pengumuman ini.',
            style: TextStyle(fontSize: 13, color: AppColors.textGrey),
          )
        else
          ListCard(
            children: [
              for (final r in data.readers)
                ListTile(
                  dense: true,
                  leading: const Icon(Icons.check_circle_rounded, color: AppColors.primary),
                  title: Text(r.name, style: const TextStyle(fontSize: 13.5, fontWeight: FontWeight.w600)),
                  trailing: Text(
                    formatWaktuPengumuman(r.readAt),
                    style: const TextStyle(fontSize: 11.5, color: AppColors.textGrey),
                  ),
                ),
            ],
          ),
      ],
    );
  }
}

class _BannerGagal extends StatelessWidget {
  final String pesan;
  final VoidCallback onUlangi;

  const _BannerGagal({required this.pesan, required this.onUlangi});

  @override
  Widget build(BuildContext context) {
    return Container(
      margin: const EdgeInsets.only(bottom: 12),
      padding: const EdgeInsets.fromLTRB(12, 6, 4, 6),
      decoration: BoxDecoration(
        color: Colors.red.shade50,
        borderRadius: BorderRadius.circular(10),
        border: Border.all(color: Colors.red.shade200),
      ),
      child: Row(
        children: [
          Icon(Icons.error_outline_rounded, size: 18, color: Colors.red.shade700),
          const SizedBox(width: 8),
          Expanded(child: Text(pesan, style: TextStyle(fontSize: 12.5, color: Colors.red.shade700))),
          TextButton(onPressed: onUlangi, child: const Text('Ulangi')),
        ],
      ),
    );
  }
}
