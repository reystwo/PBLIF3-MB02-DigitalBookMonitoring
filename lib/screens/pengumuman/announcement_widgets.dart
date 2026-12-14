// =============================================================
// WIDGET BERSAMA FITUR PENGUMUMAN (Guru & Orang Tua)
// =============================================================
import 'package:flutter/material.dart';
import 'package:url_launcher/url_launcher.dart';

import 'package:digital_book_connect/main.dart';
import 'package:digital_book_connect/data/dummy_data.dart';
import 'package:digital_book_connect/models/announcement_model.dart';
import 'package:digital_book_connect/screens/admin/admin_widgets.dart';
import 'package:digital_book_connect/state/announcement_list_controller.dart';
import 'package:digital_book_connect/widgets/app_widgets.dart';

/// Pembuka URL lampiran; dapat diganti saat pengujian.
typedef BukaUrl = Future<bool> Function(Uri url);

Future<bool> bukaUrlEksternal(Uri url) => launchUrl(url, mode: LaunchMode.externalApplication);

/// Buka lampiran di aplikasi luar (browser / penampil PDF) + pesan bila gagal.
Future<void> bukaLampiran(BuildContext context, String url, {BukaUrl? buka}) async {
  final uri = Uri.tryParse(url);
  var berhasil = false;
  if (uri != null && uri.hasScheme) {
    try {
      berhasil = await (buka ?? bukaUrlEksternal)(uri);
    } catch (_) {
      berhasil = false;
    }
  }
  if (!berhasil && context.mounted) {
    tampilkanPesan(
      context,
      'Lampiran tidak dapat dibuka. Pastikan ada aplikasi browser/PDF, lalu muat ulang halaman ini.',
      gagal: true,
    );
  }
}

String _duaDigit(int n) => n.toString().padLeft(2, '0');

/// "Hari ini, 09:15" / "Kemarin, 09:15" / "14 Des 2026, 09:15".
String formatWaktuPengumuman(DateTime? waktu, {DateTime? sekarang}) {
  if (waktu == null) return '';
  final kini = sekarang ?? DateTime.now();
  final jam = '${_duaDigit(waktu.hour)}:${_duaDigit(waktu.minute)}';
  final hari = DateTime(waktu.year, waktu.month, waktu.day);
  final selisihHari = DateTime(kini.year, kini.month, kini.day).difference(hari).inDays;
  if (selisihHari == 0) return 'Hari ini, $jam';
  if (selisihHari == 1) return 'Kemarin, $jam';
  return '${formatTanggal(waktu)}, $jam';
}

// --- BADGE "PENTING" ---
class PriorityBadge extends StatelessWidget {
  const PriorityBadge({super.key});

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
      decoration: BoxDecoration(
        color: Colors.red.shade50,
        borderRadius: BorderRadius.circular(20),
        border: Border.all(color: Colors.red.shade200),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(Icons.push_pin_rounded, size: 12, color: Colors.red.shade700),
          const SizedBox(width: 3),
          Text(
            'PENTING',
            style: TextStyle(
              fontSize: 10.5,
              fontWeight: FontWeight.w800,
              letterSpacing: 0.4,
              color: Colors.red.shade700,
            ),
          ),
        ],
      ),
    );
  }
}

// --- CHIP TARGET KELAS ---
class TargetChip extends StatelessWidget {
  final AnnouncementModel announcement;

  const TargetChip({super.key, required this.announcement});

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
      decoration: BoxDecoration(
        color: AppColors.primaryLight,
        borderRadius: BorderRadius.circular(20),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(
            announcement.isGlobal ? Icons.public_rounded : Icons.class_rounded,
            size: 12,
            color: AppColors.primary,
          ),
          const SizedBox(width: 4),
          Text(
            announcement.targetLabel,
            style: const TextStyle(fontSize: 11, fontWeight: FontWeight.w600, color: AppColors.primary),
          ),
        ],
      ),
    );
  }
}

// --- BARIS IKON KECIL + TEKS (waktu, pembaca, lampiran) ---
class InfoKecil extends StatelessWidget {
  final IconData icon;
  final String teks;
  final Color warna;

  const InfoKecil(this.icon, this.teks, {super.key, this.warna = AppColors.textGrey});

  @override
  Widget build(BuildContext context) {
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Icon(icon, size: 14, color: warna),
        const SizedBox(width: 4),
        Flexible(
          child: Text(
            teks,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: TextStyle(fontSize: 12, color: warna),
          ),
        ),
      ],
    );
  }
}

/// Daftar pengumuman ber-pagination: tarik untuk memuat ulang, muat otomatis
/// saat digulir ke bawah, serta tampilan memuat / gagal / kosong.
class AnnouncementListView extends StatefulWidget {
  final AnnouncementListController controller;
  final Widget Function(BuildContext context, AnnouncementModel item) itemBuilder;
  final Widget kosong;
  final Widget? header;
  final double paddingBawah;

  const AnnouncementListView({
    super.key,
    required this.controller,
    required this.itemBuilder,
    required this.kosong,
    this.header,
    this.paddingBawah = 24,
  });

  @override
  State<AnnouncementListView> createState() => _AnnouncementListViewState();
}

class _AnnouncementListViewState extends State<AnnouncementListView> {
  final _scroll = ScrollController();

  @override
  void initState() {
    super.initState();
    _scroll.addListener(() {
      if (_scroll.position.pixels >= _scroll.position.maxScrollExtent - 200) {
        widget.controller.loadMore();
      }
    });
  }

  @override
  void dispose() {
    _scroll.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final c = widget.controller;
    final adaHeader = widget.header != null;

    // Satu baris status (memuat / gagal / kosong) bila belum ada item
    Widget? status;
    if (c.items.isEmpty) {
      if (c.isLoading || !c.sudahDimuat) {
        status = const Padding(
          padding: EdgeInsets.symmetric(vertical: 64),
          child: Center(child: CircularProgressIndicator(color: AppColors.primary)),
        );
      } else if (c.error != null) {
        status = PesanKosong(
          icon: Icons.cloud_off_rounded,
          judul: 'Gagal memuat pengumuman',
          pesan: c.error,
          labelAksi: 'Coba Lagi',
          onAksi: c.refresh,
        );
      } else {
        status = widget.kosong;
      }
    }

    final jumlahItem = status != null ? 1 : c.items.length + (c.hasMore || c.errorMuatLagi != null ? 1 : 0);

    return RefreshIndicator(
      color: AppColors.primary,
      onRefresh: c.refresh,
      child: ListView.builder(
        controller: _scroll,
        physics: const AlwaysScrollableScrollPhysics(),
        padding: EdgeInsets.fromLTRB(20, 4, 20, widget.paddingBawah),
        itemCount: jumlahItem + (adaHeader ? 1 : 0),
        itemBuilder: (context, index) {
          if (adaHeader && index == 0) return widget.header!;
          final i = adaHeader ? index - 1 : index;

          if (status != null) return status;
          if (i < c.items.length) {
            return Padding(
              padding: const EdgeInsets.only(bottom: 12),
              child: widget.itemBuilder(context, c.items[i]),
            );
          }
          // Baris terakhir: memuat halaman berikutnya / gagal memuat
          if (c.errorMuatLagi != null) {
            return Center(
              child: TextButton.icon(
                onPressed: c.loadMore,
                icon: const Icon(Icons.refresh_rounded),
                label: const Text('Gagal memuat. Ketuk untuk mencoba lagi'),
              ),
            );
          }
          return const Padding(
            padding: EdgeInsets.symmetric(vertical: 16),
            child: Center(
              child: SizedBox(
                width: 24,
                height: 24,
                child: CircularProgressIndicator(strokeWidth: 2.5, color: AppColors.primary),
              ),
            ),
          );
        },
      ),
    );
  }
}

/// Lampiran di halaman detail: pratinjau gambar, atau kartu PDF dengan tombol buka & unduh.
class AttachmentView extends StatelessWidget {
  final AnnouncementAttachment attachment;
  final BukaUrl? bukaUrl;

  const AttachmentView({super.key, required this.attachment, this.bukaUrl});

  @override
  Widget build(BuildContext context) {
    if (attachment.isImage) {
      return GestureDetector(
        onTap: () => Navigator.of(context).push(
          MaterialPageRoute(builder: (_) => _PratinjauGambarPage(attachment: attachment)),
        ),
        child: ClipRRect(
          borderRadius: BorderRadius.circular(12),
          child: Stack(
            children: [
              Container(
                constraints: const BoxConstraints(minHeight: 160, maxHeight: 320),
                width: double.infinity,
                color: AppColors.primaryLight,
                child: Image.network(
                  attachment.url,
                  fit: BoxFit.cover,
                  loadingBuilder: (context, child, progress) => progress == null
                      ? child
                      : const SizedBox(
                          height: 180,
                          child: Center(child: CircularProgressIndicator(color: AppColors.primary)),
                        ),
                  errorBuilder: (context, error, stack) => const SizedBox(
                    height: 160,
                    child: Center(
                      child: Column(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Icon(Icons.broken_image_rounded, size: 36, color: AppColors.textGrey),
                          SizedBox(height: 6),
                          Text(
                            'Gambar gagal dimuat. Tarik ke bawah untuk memuat ulang.',
                            textAlign: TextAlign.center,
                            style: TextStyle(fontSize: 12, color: AppColors.textGrey),
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
              ),
              Positioned(
                right: 8,
                bottom: 8,
                child: Container(
                  padding: const EdgeInsets.all(6),
                  decoration: BoxDecoration(color: Colors.black54, borderRadius: BorderRadius.circular(20)),
                  child: const Icon(Icons.zoom_out_map_rounded, size: 18, color: Colors.white),
                ),
              ),
            ],
          ),
        ),
      );
    }

    return Container(
      padding: const EdgeInsets.all(12),
      decoration: kartuDecoration(),
      child: Row(
        children: [
          CircleAvatar(
            radius: 22,
            backgroundColor: Colors.red.shade50,
            child: Icon(
              attachment.isPdf ? Icons.picture_as_pdf_rounded : Icons.insert_drive_file_rounded,
              color: Colors.red.shade700,
            ),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  attachment.name,
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(fontSize: 13.5, fontWeight: FontWeight.w600, color: AppColors.textDark),
                ),
                if (attachment.sizeLabel.isNotEmpty)
                  Text(attachment.sizeLabel, style: const TextStyle(fontSize: 12, color: AppColors.textGrey)),
              ],
            ),
          ),
          IconButton(
            tooltip: 'Buka',
            icon: const Icon(Icons.open_in_new_rounded, color: AppColors.primary),
            onPressed: () => bukaLampiran(context, attachment.url, buka: bukaUrl),
          ),
          IconButton(
            tooltip: 'Unduh',
            icon: const Icon(Icons.download_rounded, color: AppColors.primary),
            onPressed: () => bukaLampiran(context, attachment.downloadUrl, buka: bukaUrl),
          ),
        ],
      ),
    );
  }
}

class _PratinjauGambarPage extends StatelessWidget {
  final AnnouncementAttachment attachment;

  const _PratinjauGambarPage({required this.attachment});

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: Colors.black,
      appBar: AppBar(
        backgroundColor: Colors.black,
        foregroundColor: Colors.white,
        title: Text(attachment.name, style: const TextStyle(fontSize: 15)),
        actions: [
          IconButton(
            tooltip: 'Unduh',
            icon: const Icon(Icons.download_rounded),
            onPressed: () => bukaLampiran(context, attachment.downloadUrl),
          ),
        ],
      ),
      body: Center(
        child: InteractiveViewer(
          maxScale: 5,
          child: Image.network(
            attachment.url,
            errorBuilder: (context, error, stack) => const Text(
              'Gambar gagal dimuat.',
              style: TextStyle(color: Colors.white70),
            ),
          ),
        ),
      ),
    );
  }
}
