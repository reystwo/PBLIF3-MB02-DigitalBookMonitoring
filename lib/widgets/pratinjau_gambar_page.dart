// =============================================================
// PRATINJAU GAMBAR LAYAR PENUH - dapat dicubit/zoom (InteractiveViewer)
// Dipakai untuk jadwal pelajaran kelas dan lampiran gambar pengumuman.
// =============================================================
import 'package:flutter/material.dart';

class PratinjauGambarPage extends StatelessWidget {
  final String url;
  final String judul;
  final List<Widget> actions;

  const PratinjauGambarPage({super.key, required this.url, required this.judul, this.actions = const []});

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: Colors.black,
      appBar: AppBar(
        backgroundColor: Colors.black,
        foregroundColor: Colors.white,
        title: Text(judul, style: const TextStyle(fontSize: 15)),
        actions: actions,
      ),
      body: SafeArea(
        child: Column(
          children: [
            Expanded(
              child: InteractiveViewer(
                key: const Key('zoom-gambar'),
                minScale: 1,
                maxScale: 6,
                child: Center(
                  child: Image.network(
                    url,
                    fit: BoxFit.contain,
                    loadingBuilder: (context, child, progress) {
                      if (progress == null) return child;
                      final total = progress.expectedTotalBytes;
                      return CircularProgressIndicator(
                        color: Colors.white,
                        value: total == null ? null : progress.cumulativeBytesLoaded / total,
                      );
                    },
                    errorBuilder: (context, error, stack) => const Padding(
                      padding: EdgeInsets.all(24),
                      child: Text(
                        'Gambar gagal dimuat. Periksa koneksi lalu buka kembali.',
                        textAlign: TextAlign.center,
                        style: TextStyle(color: Colors.white70),
                      ),
                    ),
                  ),
                ),
              ),
            ),
            const Padding(
              padding: EdgeInsets.only(bottom: 12, top: 8),
              child: Text(
                'Cubit untuk memperbesar, geser untuk melihat bagian lain',
                style: TextStyle(fontSize: 12, color: Colors.white54),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
