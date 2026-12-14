// =============================================================
// PENGUMUMAN - ORANG TUA
// Pengumuman global + kelas anak (ditentukan server dari akun login),
// filter Semua / Penting / Belum Dibaca, penanda belum dibaca.
// =============================================================
import 'package:flutter/material.dart';

import 'package:digital_book_connect/main.dart';
import 'package:digital_book_connect/models/announcement_model.dart';
import 'package:digital_book_connect/screens/admin/admin_widgets.dart';
import 'package:digital_book_connect/screens/pengumuman/announcement_detail_screen.dart';
import 'package:digital_book_connect/screens/pengumuman/announcement_widgets.dart';
import 'package:digital_book_connect/services/announcement_service.dart';
import 'package:digital_book_connect/state/announcement_list_controller.dart';
import 'package:digital_book_connect/widgets/app_widgets.dart';

class ParentAnnouncementListScreen extends StatefulWidget {
  // Dapat diganti saat pengujian
  final AnnouncementService? service;

  const ParentAnnouncementListScreen({super.key, this.service});

  @override
  State<ParentAnnouncementListScreen> createState() => _ParentAnnouncementListScreenState();
}

class _ParentAnnouncementListScreenState extends State<ParentAnnouncementListScreen> {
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

  void _bukaDetail(AnnouncementModel item) {
    bukaHalaman(
      context,
      AnnouncementDetailScreen(
        announcementId: item.id,
        initial: item,
        service: widget.service,
        onDibaca: _controller.markAsRead,
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: const JudulAppBar(judul: 'Pengumuman'),
      body: ListenableBuilder(
        listenable: _controller,
        builder: (context, _) => AnnouncementListView(
          controller: _controller,
          header: _FilterTab(
            aktif: _controller.filter,
            belumDibaca: _controller.unreadCount,
            onPilih: _controller.setFilter,
          ),
          kosong: PesanKosong(
            icon: Icons.campaign_rounded,
            judul: switch (_controller.filter) {
              AnnouncementFilter.penting => 'Tidak ada pengumuman penting',
              AnnouncementFilter.belumDibaca => 'Semua pengumuman sudah dibaca',
              AnnouncementFilter.semua => 'Belum ada pengumuman',
            },
            pesan: 'Pengumuman dari guru untuk kelas anak Anda akan tampil di sini.',
          ),
          itemBuilder: (context, item) => ParentAnnouncementCard(
            key: Key('pengumuman-${item.id}'),
            announcement: item,
            onTap: () => _bukaDetail(item),
          ),
        ),
      ),
    );
  }
}

class _FilterTab extends StatelessWidget {
  final AnnouncementFilter aktif;
  final int belumDibaca;
  final ValueChanged<AnnouncementFilter> onPilih;

  const _FilterTab({required this.aktif, required this.belumDibaca, required this.onPilih});

  @override
  Widget build(BuildContext context) {
    Widget tab(AnnouncementFilter filter, String label, {int? jumlah}) {
      final dipilih = filter == aktif;
      return Padding(
        padding: const EdgeInsets.only(right: 8),
        child: ChoiceChip(
          key: Key('filter-${filter.name}'),
          selected: dipilih,
          showCheckmark: false,
          onSelected: (_) => onPilih(filter),
          selectedColor: AppColors.primary,
          backgroundColor: Colors.white,
          side: BorderSide(color: dipilih ? AppColors.primary : AppColors.divider),
          label: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(
                label,
                style: TextStyle(
                  fontSize: 13,
                  fontWeight: FontWeight.w600,
                  color: dipilih ? Colors.white : AppColors.textDark,
                ),
              ),
              if (jumlah != null && jumlah > 0) ...[
                const SizedBox(width: 6),
                Container(
                  padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 1),
                  decoration: BoxDecoration(
                    color: dipilih ? Colors.white : Colors.red.shade600,
                    borderRadius: BorderRadius.circular(10),
                  ),
                  child: Text(
                    '$jumlah',
                    style: TextStyle(
                      fontSize: 11,
                      fontWeight: FontWeight.w700,
                      color: dipilih ? AppColors.primary : Colors.white,
                    ),
                  ),
                ),
              ],
            ],
          ),
        ),
      );
    }

    return Padding(
      padding: const EdgeInsets.only(bottom: 12),
      child: SingleChildScrollView(
        scrollDirection: Axis.horizontal,
        child: Row(
          children: [
            tab(AnnouncementFilter.semua, 'Semua'),
            tab(AnnouncementFilter.penting, 'Penting'),
            tab(AnnouncementFilter.belumDibaca, 'Belum Dibaca', jumlah: belumDibaca),
          ],
        ),
      ),
    );
  }
}

/// Kartu pengumuman untuk Orang Tua: titik merah + judul tebal bila belum dibaca.
class ParentAnnouncementCard extends StatelessWidget {
  final AnnouncementModel announcement;
  final VoidCallback onTap;

  const ParentAnnouncementCard({super.key, required this.announcement, required this.onTap});

  @override
  Widget build(BuildContext context) {
    final a = announcement;
    final belumDibaca = !a.isRead;

    return Material(
      color: belumDibaca ? AppColors.primaryLight.withValues(alpha: 0.45) : Colors.white,
      borderRadius: BorderRadius.circular(14),
      child: InkWell(
        borderRadius: BorderRadius.circular(14),
        onTap: onTap,
        child: Container(
          padding: const EdgeInsets.all(14),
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
                  if (belumDibaca)
                    Container(
                      key: Key('belum-dibaca-${a.id}'),
                      margin: const EdgeInsets.only(top: 6, right: 8),
                      width: 9,
                      height: 9,
                      decoration: BoxDecoration(color: Colors.red.shade600, shape: BoxShape.circle),
                    ),
                  Expanded(
                    child: Text(
                      a.title,
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        fontSize: 15,
                        fontWeight: belumDibaca ? FontWeight.w800 : FontWeight.w600,
                        color: AppColors.textDark,
                      ),
                    ),
                  ),
                  if (a.isImportant) ...[const SizedBox(width: 8), const PriorityBadge()],
                ],
              ),
              const SizedBox(height: 6),
              Text(
                a.content,
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(
                  fontSize: 13,
                  height: 1.4,
                  color: belumDibaca ? AppColors.textDark : AppColors.textGrey,
                ),
              ),
              const SizedBox(height: 10),
              Row(
                children: [
                  TargetChip(announcement: a),
                  const SizedBox(width: 8),
                  Expanded(
                    child: InfoKecil(
                      Icons.person_outline_rounded,
                      a.teacherName.isEmpty ? 'Guru' : a.teacherName,
                    ),
                  ),
                  if (a.hasAttachment) ...[
                    Icon(
                      a.attachment!.isImage ? Icons.image_outlined : Icons.attach_file_rounded,
                      size: 16,
                      color: AppColors.textGrey,
                    ),
                    const SizedBox(width: 6),
                  ],
                  Text(
                    formatWaktuPengumuman(a.publishedAt),
                    style: const TextStyle(fontSize: 11.5, color: AppColors.textGrey),
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }
}
