// =============================================================
// PENGUMUMAN - GURU
// Daftar pengumuman milik guru login + statistik pembaca,
// tombol ubah/hapus, dan FAB untuk membuat pengumuman baru.
// =============================================================
import 'package:flutter/material.dart';

import 'package:digital_book_connect/main.dart';
import 'package:digital_book_connect/models/announcement_model.dart';
import 'package:digital_book_connect/screens/admin/admin_widgets.dart';
import 'package:digital_book_connect/screens/pengumuman/announcement_detail_screen.dart';
import 'package:digital_book_connect/screens/pengumuman/announcement_form_screen.dart';
import 'package:digital_book_connect/screens/pengumuman/announcement_widgets.dart';
import 'package:digital_book_connect/services/announcement_service.dart';
import 'package:digital_book_connect/state/announcement_list_controller.dart';
import 'package:digital_book_connect/widgets/app_widgets.dart';

class TeacherAnnouncementListScreen extends StatefulWidget {
  // Dapat diganti saat pengujian
  final AnnouncementService? service;
  final PilihLampiran? pilihLampiran;

  const TeacherAnnouncementListScreen({super.key, this.service, this.pilihLampiran});

  @override
  State<TeacherAnnouncementListScreen> createState() => _TeacherAnnouncementListScreenState();
}

class _TeacherAnnouncementListScreenState extends State<TeacherAnnouncementListScreen> {
  late final AnnouncementListController _controller;

  @override
  void initState() {
    super.initState();
    _controller = AnnouncementListController(service: widget.service)..refresh();
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  Future<void> _bukaForm([AnnouncementModel? edit]) async {
    final hasil = await Navigator.of(context).push<AnnouncementModel>(
      MaterialPageRoute(
        builder: (_) => AnnouncementFormScreen(
          announcement: edit,
          service: widget.service,
          pilihLampiran: widget.pilihLampiran,
        ),
      ),
    );
    if (hasil != null) _controller.upsert(hasil);
  }

  Future<void> _hapus(AnnouncementModel item) async {
    final yakin = await konfirmasiHapus(
      context,
      judul: 'Hapus Pengumuman',
      pesan: 'Hapus pengumuman "${item.title}"? Orang tua tidak akan bisa melihatnya lagi.',
      peringatan: item.hasAttachment ? 'Lampiran "${item.attachment!.name}" juga akan dihapus permanen.' : null,
    );
    if (!yakin || !mounted) return;

    final res = await _controller.delete(item.id);
    if (!mounted) return;
    tampilkanPesan(
      context,
      res.isSuccess ? res.message : 'Pengumuman gagal dihapus. ${res.message}',
      gagal: !res.isSuccess,
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: const JudulAppBar(judul: 'Pengumuman Saya'),
      floatingActionButton: FloatingActionButton.extended(
        key: const Key('tambah-pengumuman'),
        backgroundColor: AppColors.primary,
        foregroundColor: Colors.white,
        onPressed: () => _bukaForm(),
        icon: const Icon(Icons.add_rounded),
        label: const Text('Tambah'),
      ),
      body: ListenableBuilder(
        listenable: _controller,
        builder: (context, _) => AnnouncementListView(
          controller: _controller,
          paddingBawah: 96, // ruang untuk FAB
          kosong: PesanKosong(
            icon: Icons.campaign_rounded,
            judul: 'Belum ada pengumuman',
            pesan: 'Buat pengumuman untuk semua kelas atau kelas yang Anda ampu.',
            labelAksi: 'Buat Pengumuman',
            onAksi: () => _bukaForm(),
          ),
          itemBuilder: (context, item) => TeacherAnnouncementCard(
            key: Key('pengumuman-${item.id}'),
            announcement: item,
            onTap: () => bukaHalaman(
              context,
              AnnouncementDetailScreen(
                announcementId: item.id,
                initial: item,
                untukGuru: true,
                service: widget.service,
              ),
            ),
            onEdit: () => _bukaForm(item),
            onHapus: () => _hapus(item),
          ),
        ),
      ),
    );
  }
}

class TeacherAnnouncementCard extends StatelessWidget {
  final AnnouncementModel announcement;
  final VoidCallback onTap;
  final VoidCallback onEdit;
  final VoidCallback onHapus;

  const TeacherAnnouncementCard({
    super.key,
    required this.announcement,
    required this.onTap,
    required this.onEdit,
    required this.onHapus,
  });

  @override
  Widget build(BuildContext context) {
    final a = announcement;

    return Material(
      color: Colors.white,
      borderRadius: BorderRadius.circular(14),
      child: InkWell(
        borderRadius: BorderRadius.circular(14),
        onTap: onTap,
        child: Container(
          padding: const EdgeInsets.fromLTRB(14, 12, 4, 10),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(14),
            border: Border.all(color: a.isImportant ? Colors.red.shade200 : AppColors.divider),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Wrap(
                          spacing: 6,
                          runSpacing: 6,
                          children: [
                            if (a.isImportant) const PriorityBadge(),
                            TargetChip(announcement: a),
                          ],
                        ),
                        const SizedBox(height: 8),
                        Text(
                          a.title,
                          maxLines: 2,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(
                            fontSize: 15,
                            fontWeight: FontWeight.w700,
                            color: AppColors.textDark,
                          ),
                        ),
                      ],
                    ),
                  ),
                  IconButton(
                    key: Key('edit-${a.id}'),
                    tooltip: 'Ubah',
                    visualDensity: VisualDensity.compact,
                    icon: const Icon(Icons.edit_rounded, size: 20, color: AppColors.primary),
                    onPressed: onEdit,
                  ),
                  IconButton(
                    key: Key('hapus-${a.id}'),
                    tooltip: 'Hapus',
                    visualDensity: VisualDensity.compact,
                    icon: Icon(Icons.delete_outline_rounded, size: 20, color: Colors.red.shade700),
                    onPressed: onHapus,
                  ),
                ],
              ),
              Padding(
                padding: const EdgeInsets.only(right: 10, top: 4),
                child: Text(
                  a.content,
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(fontSize: 13, height: 1.4, color: AppColors.textGrey),
                ),
              ),
              const SizedBox(height: 10),
              Padding(
                padding: const EdgeInsets.only(right: 10),
                child: Row(
                  children: [
                    Expanded(
                      child: InfoKecil(Icons.done_all_rounded, a.readStatsLabel, warna: AppColors.primary),
                    ),
                    if (a.hasAttachment) ...[
                      const Icon(Icons.attach_file_rounded, size: 16, color: AppColors.textGrey),
                      const SizedBox(width: 6),
                    ],
                    Text(
                      formatWaktuPengumuman(a.publishedAt),
                      style: const TextStyle(fontSize: 11.5, color: AppColors.textGrey),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
