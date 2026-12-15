// =============================================================
// KARTU JADWAL PELAJARAN - gambar jadwal kelas (JPG/PNG)
// - Sudah ada: pratinjau + ketuk untuk zoom layar penuh (+ "Ganti Jadwal" bagi wali kelas)
// - Belum ada: kotak garis putus-putus (+ tombol unggah bagi wali kelas)
// =============================================================
import 'package:flutter/material.dart';
import 'package:image_picker/image_picker.dart';

import 'package:digital_book_connect/main.dart';
import 'package:digital_book_connect/models/kelas_model.dart';
import 'package:digital_book_connect/widgets/app_widgets.dart';
import 'package:digital_book_connect/widgets/pratinjau_gambar_page.dart';

/// Memilih gambar jadwal dari perangkat; dapat diganti saat pengujian.
/// Mengembalikan null bila dibatalkan, melempar [GambarDitolak] bila tidak valid.
typedef PilihGambarJadwal = Future<GambarJadwal?> Function(BuildContext context);

/// Pilih sumber (kamera / galeri) lalu ambil gambar memakai image_picker.
Future<GambarJadwal?> pilihGambarJadwalDariPerangkat(BuildContext context) async {
  final sumber = await showModalBottomSheet<ImageSource>(
    context: context,
    backgroundColor: Colors.white,
    shape: const RoundedRectangleBorder(borderRadius: BorderRadius.vertical(top: Radius.circular(20))),
    builder: (sheetContext) => SafeArea(
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 12),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const Padding(
              padding: EdgeInsets.fromLTRB(20, 4, 20, 8),
              child: Text(
                'Ambil gambar jadwal pelajaran',
                style: TextStyle(fontSize: 15, fontWeight: FontWeight.w700, color: AppColors.textDark),
              ),
            ),
            ListTile(
              leading: const Icon(Icons.photo_library_outlined, color: AppColors.primary),
              title: const Text('Pilih dari Galeri'),
              subtitle: const Text('Gambar JPG/PNG, maksimal 5 MB'),
              onTap: () => Navigator.of(sheetContext).pop(ImageSource.gallery),
            ),
            ListTile(
              leading: const Icon(Icons.photo_camera_outlined, color: AppColors.primary),
              title: const Text('Foto dengan Kamera'),
              subtitle: const Text('Pastikan seluruh tabel jadwal terlihat jelas'),
              onTap: () => Navigator.of(sheetContext).pop(ImageSource.camera),
            ),
          ],
        ),
      ),
    ),
  );
  if (sumber == null) return null;

  // Diperkecil secukupnya agar tetap terbaca jelas namun hemat kuota & di bawah 5 MB
  final file = await ImagePicker().pickImage(
    source: sumber,
    maxWidth: 2560,
    maxHeight: 2560,
    imageQuality: 90,
  );
  if (file == null) return null;

  final ukuran = await file.length();
  if (ukuran > GambarJadwal.maksByte) throw const GambarDitolak('Ukuran gambar jadwal maksimal 5 MB.');
  return GambarJadwal.validasi(await file.readAsBytes());
}

class JadwalPelajaranCard extends StatefulWidget {
  final String namaKelas;
  final String? imageUrl;
  // true hanya untuk wali kelas: tampilkan tombol unggah / ganti
  final bool bisaUbah;
  final bool sedangMengunggah;
  final VoidCallback? onUnggah;

  const JadwalPelajaranCard({
    super.key,
    required this.namaKelas,
    required this.imageUrl,
    this.bisaUbah = false,
    this.sedangMengunggah = false,
    this.onUnggah,
  });

  @override
  State<JadwalPelajaranCard> createState() => _JadwalPelajaranCardState();
}

class _JadwalPelajaranCardState extends State<JadwalPelajaranCard> {
  // Dinaikkan untuk memuat ulang gambar setelah gagal
  int _percobaan = 0;

  String get _judulKelas => widget.namaKelas.isEmpty ? 'Jadwal Pelajaran' : 'Jadwal Pelajaran Kelas ${widget.namaKelas}';

  void _bukaLayarPenuh() {
    final url = widget.imageUrl;
    if (url == null) return;
    Navigator.of(context).push(
      MaterialPageRoute(builder: (_) => PratinjauGambarPage(url: url, judul: _judulKelas)),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Container(
      decoration: kartuDecoration(),
      padding: const EdgeInsets.all(14),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              const Icon(Icons.calendar_month_rounded, color: AppColors.primary, size: 22),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  _judulKelas,
                  style: const TextStyle(fontSize: 14.5, fontWeight: FontWeight.w700, color: AppColors.textDark),
                ),
              ),
            ],
          ),
          const SizedBox(height: 12),
          if (widget.imageUrl != null) _pratinjau(widget.imageUrl!) else _kosong(),
        ],
      ),
    );
  }

  Widget _pratinjau(String url) {
    return ClipRRect(
      borderRadius: BorderRadius.circular(12),
      child: Stack(
        children: [
          Material(
            color: AppColors.background,
            child: InkWell(
              key: const Key('gambar-jadwal'),
              onTap: widget.sedangMengunggah ? null : _bukaLayarPenuh,
              child: SizedBox(
                height: 220,
                width: double.infinity,
                child: Image.network(
                  url,
                  key: ValueKey('$url#$_percobaan'),
                  fit: BoxFit.contain,
                  semanticLabel: _judulKelas,
                  loadingBuilder: (context, child, progress) {
                    if (progress == null) return child;
                    final total = progress.expectedTotalBytes;
                    return Center(
                      child: CircularProgressIndicator(
                        color: AppColors.primary,
                        value: total == null ? null : progress.cumulativeBytesLoaded / total,
                      ),
                    );
                  },
                  errorBuilder: (context, error, stack) => Center(
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        const Icon(Icons.broken_image_outlined, size: 36, color: AppColors.textGrey),
                        const SizedBox(height: 6),
                        const Text(
                          'Gambar jadwal gagal dimuat.',
                          style: TextStyle(fontSize: 13, color: AppColors.textGrey),
                        ),
                        TextButton(
                          onPressed: () => setState(() => _percobaan++),
                          child: const Text('Muat Ulang'),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
            ),
          ),
          if (!widget.sedangMengunggah)
            const Positioned(
              left: 8,
              bottom: 8,
              child: IgnorePointer(child: _Petunjuk(icon: Icons.zoom_in_rounded, teks: 'Ketuk untuk memperbesar')),
            ),
          if (widget.bisaUbah && !widget.sedangMengunggah)
            Positioned(
              top: 8,
              right: 8,
              child: FilledButton.icon(
                key: const Key('ganti-jadwal'),
                onPressed: widget.onUnggah,
                icon: const Icon(Icons.edit_calendar_rounded, size: 18),
                label: const Text('Ganti Jadwal'),
                style: FilledButton.styleFrom(
                  backgroundColor: Colors.white.withValues(alpha: 0.94),
                  foregroundColor: AppColors.primary,
                  visualDensity: VisualDensity.compact,
                  side: const BorderSide(color: AppColors.divider),
                ),
              ),
            ),
          if (widget.sedangMengunggah) const Positioned.fill(child: _OverlayMengunggah()),
        ],
      ),
    );
  }

  Widget _kosong() {
    return CustomPaint(
      painter: const GarisPutusPainter(radius: 12),
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 24, horizontal: 16),
        child: Column(
          children: [
            const CircleAvatar(
              radius: 26,
              backgroundColor: AppColors.primaryLight,
              child: Icon(Icons.image_outlined, color: AppColors.primary, size: 28),
            ),
            const SizedBox(height: 10),
            const Text(
              'Jadwal pelajaran belum diunggah',
              textAlign: TextAlign.center,
              style: TextStyle(fontSize: 13.5, fontWeight: FontWeight.w600, color: AppColors.textDark),
            ),
            const SizedBox(height: 4),
            Text(
              widget.bisaUbah
                  ? 'Unggah foto atau tangkapan layar jadwal (JPG/PNG, maks. 5 MB).'
                  : 'Jadwal akan tampil di sini setelah wali kelas mengunggahnya.',
              textAlign: TextAlign.center,
              style: const TextStyle(fontSize: 12, color: AppColors.textGrey),
            ),
            if (widget.bisaUbah) ...[
              const SizedBox(height: 14),
              ElevatedButton.icon(
                key: const Key('unggah-jadwal'),
                onPressed: widget.sedangMengunggah ? null : widget.onUnggah,
                icon: widget.sedangMengunggah
                    ? const SizedBox(
                        width: 18,
                        height: 18,
                        child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white),
                      )
                    : const Icon(Icons.upload_rounded, size: 20),
                label: Text(widget.sedangMengunggah ? 'Mengunggah...' : 'Unggah Gambar Jadwal Pelajaran'),
                style: ElevatedButton.styleFrom(
                  backgroundColor: AppColors.primary,
                  foregroundColor: Colors.white,
                  elevation: 0,
                  shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }
}

class _Petunjuk extends StatelessWidget {
  final IconData icon;
  final String teks;

  const _Petunjuk({required this.icon, required this.teks});

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
      decoration: BoxDecoration(color: Colors.black54, borderRadius: BorderRadius.circular(20)),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(icon, size: 14, color: Colors.white),
          const SizedBox(width: 4),
          Text(teks, style: const TextStyle(fontSize: 11, color: Colors.white)),
        ],
      ),
    );
  }
}

class _OverlayMengunggah extends StatelessWidget {
  const _OverlayMengunggah();

  @override
  Widget build(BuildContext context) {
    return const ColoredBox(
      color: Colors.black45,
      child: Center(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            CircularProgressIndicator(color: Colors.white),
            SizedBox(height: 10),
            Text('Mengunggah jadwal...', style: TextStyle(color: Colors.white, fontSize: 13)),
          ],
        ),
      ),
    );
  }
}
