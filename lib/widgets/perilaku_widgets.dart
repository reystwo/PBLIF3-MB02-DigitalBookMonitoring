// =============================================================
// WIDGET PERILAKU - badge "Perilaku: Baik" / "Perilaku: Skors - Total X Poin",
// badge poin pelanggaran, dan rincian pelanggaran pada catatan skors.
// =============================================================
import 'package:flutter/material.dart';

import 'package:digital_book_connect/main.dart';
import 'package:digital_book_connect/models/perilaku_model.dart';

/// Warna sub-kategori: Baik = hijau, Skors = merah.
class WarnaPerilaku {
  final Color latar;
  final Color teks;
  final Color garis;
  final IconData icon;

  const WarnaPerilaku._(this.latar, this.teks, this.garis, this.icon);

  static WarnaPerilaku dari(JenisPerilaku jenis) => switch (jenis) {
        JenisPerilaku.baik => WarnaPerilaku._(
            Colors.green.shade50, Colors.green.shade800, Colors.green.shade300, Icons.thumb_up_alt_rounded),
        JenisPerilaku.skors => WarnaPerilaku._(
            Colors.red.shade50, Colors.red.shade700, Colors.red.shade300, Icons.report_rounded),
      };
}

class BadgePerilaku extends StatelessWidget {
  final JenisPerilaku jenis;
  final int totalPoin;

  const BadgePerilaku({super.key, required this.jenis, this.totalPoin = 0});

  @override
  Widget build(BuildContext context) {
    final warna = WarnaPerilaku.dari(jenis);
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
      decoration: BoxDecoration(
        color: warna.latar,
        borderRadius: BorderRadius.circular(20),
        border: Border.all(color: warna.garis),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(warna.icon, size: 14, color: warna.teks),
          const SizedBox(width: 5),
          Flexible(
            child: Text(
              labelPerilaku(jenis, totalPoin),
              style: TextStyle(fontSize: 11.5, fontWeight: FontWeight.w700, color: warna.teks),
            ),
          ),
        ],
      ),
    );
  }
}

/// Badge kecil "+10 Poin".
class BadgePoin extends StatelessWidget {
  final int poin;

  const BadgePoin(this.poin, {super.key});

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
      decoration: BoxDecoration(color: Colors.red.shade50, borderRadius: BorderRadius.circular(12)),
      child: Text(
        '+$poin Poin',
        style: TextStyle(fontSize: 11.5, fontWeight: FontWeight.w700, color: Colors.red.shade700),
      ),
    );
  }
}

/// Rincian pelanggaran pada catatan skors (nama + poin yang tercatat).
class RincianPelanggaran extends StatelessWidget {
  final List<PelanggaranCatatan> pelanggaran;

  const RincianPelanggaran({super.key, required this.pelanggaran});

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        for (final p in pelanggaran)
          Padding(
            padding: const EdgeInsets.symmetric(vertical: 3),
            child: Row(
              children: [
                Icon(Icons.circle, size: 6, color: Colors.red.shade400),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(p.nama, style: const TextStyle(fontSize: 13, color: AppColors.textDark)),
                ),
                const SizedBox(width: 8),
                BadgePoin(p.poin),
              ],
            ),
          ),
      ],
    );
  }
}

/// Badge + rincian (bila skors) untuk satu catatan; kosong bila bukan Perilaku.
class InfoPerilakuCatatan extends StatelessWidget {
  final JenisPerilaku? jenis;
  final int totalPoin;
  final List<PelanggaranCatatan> pelanggaran;

  const InfoPerilakuCatatan({super.key, required this.jenis, required this.totalPoin, required this.pelanggaran});

  @override
  Widget build(BuildContext context) {
    final jenis = this.jenis;
    if (jenis == null) return const SizedBox.shrink();

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        BadgePerilaku(jenis: jenis, totalPoin: totalPoin),
        if (jenis == JenisPerilaku.skors && pelanggaran.isNotEmpty) ...[
          const SizedBox(height: 8),
          RincianPelanggaran(pelanggaran: pelanggaran),
        ],
      ],
    );
  }
}
