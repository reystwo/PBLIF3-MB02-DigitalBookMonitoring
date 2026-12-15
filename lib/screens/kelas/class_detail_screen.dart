// =============================================================
// DETAIL KELAS (GURU) - jadwal pelajaran (gambar) di paling atas,
// lalu info kelas dan daftar siswa. Wali kelas dapat mengunggah /
// mengganti gambar jadwal; hak akses ditegakkan ulang oleh backend.
// =============================================================
import 'package:flutter/material.dart';

import 'package:digital_book_connect/main.dart';
import 'package:digital_book_connect/models/kelas_model.dart';
import 'package:digital_book_connect/screens/admin/admin_widgets.dart';
import 'package:digital_book_connect/screens/siswa/detail_siswa_page.dart';
import 'package:digital_book_connect/services/kelas_service.dart';
import 'package:digital_book_connect/widgets/app_widgets.dart';
import 'package:digital_book_connect/widgets/jadwal_pelajaran_card.dart';

class ClassDetailScreen extends StatefulWidget {
  final int idKelas;
  // Ditampilkan di app bar selama detail dimuat (opsional)
  final String? namaKelas;
  // Dapat diganti saat pengujian
  final KelasService service;
  final PilihGambarJadwal? pilihGambar;

  const ClassDetailScreen({
    super.key,
    required this.idKelas,
    this.namaKelas,
    this.service = const KelasService(),
    this.pilihGambar,
  });

  @override
  State<ClassDetailScreen> createState() => _ClassDetailScreenState();
}

class _ClassDetailScreenState extends State<ClassDetailScreen> {
  KelasDetail? _kelas;
  bool _loading = true;
  String? _error;
  bool _mengunggah = false;

  PilihGambarJadwal get _pilihGambar => widget.pilihGambar ?? pilihGambarJadwalDariPerangkat;

  @override
  void initState() {
    super.initState();
    _muat();
  }

  Future<void> _muat() async {
    setState(() {
      _loading = true;
      _error = null;
    });

    final res = await widget.service.getDetail(widget.idKelas);
    if (!mounted) return;

    setState(() {
      _loading = false;
      if (res.isSuccess && res.data != null) {
        _kelas = res.data;
      } else {
        _error = res.message;
      }
    });

    // Muat ulang gagal tetapi data lama masih tampil: beri tahu pengguna
    if (!res.isSuccess && _kelas != null) {
      tampilkanPesan(context, 'Gagal memperbarui data kelas. ${res.message}', gagal: true);
    }
  }

  Future<void> _unggahJadwal() async {
    final kelas = _kelas;
    if (kelas == null || _mengunggah) return;

    GambarJadwal? gambar;
    try {
      gambar = await _pilihGambar(context);
    } on GambarDitolak catch (e) {
      if (mounted) tampilkanPesan(context, e.pesan, gagal: true);
      return;
    } catch (_) {
      if (mounted) tampilkanPesan(context, 'Gambar tidak dapat dibuka. Coba pilih gambar lain.', gagal: true);
      return;
    }
    if (gambar == null || !mounted) return;

    // Mengganti jadwal menghapus gambar lama di server -> minta konfirmasi dulu
    if (kelas.punyaJadwal && !await _konfirmasiGanti(gambar)) return;
    if (!mounted) return;

    setState(() => _mengunggah = true);
    final res = await widget.service.unggahJadwal(kelas.idKelas, gambar);
    if (!mounted) return;

    setState(() {
      _mengunggah = false;
      if (res.isSuccess && res.data != null) _kelas = res.data;
    });

    if (res.isSuccess) {
      tampilkanPesan(context, res.message.isNotEmpty ? res.message : 'Jadwal pelajaran berhasil diperbarui');
    } else {
      tampilkanPesan(context, 'Jadwal gagal diunggah. ${res.message}', gagal: true);
    }
  }

  Future<bool> _konfirmasiGanti(GambarJadwal gambar) async {
    final hasil = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: const Text('Ganti jadwal pelajaran?'),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            ClipRRect(
              borderRadius: BorderRadius.circular(10),
              child: Container(
                color: AppColors.background,
                height: 160,
                child: Image.memory(
                  gambar.bytes,
                  fit: BoxFit.contain,
                  errorBuilder: (context, error, stack) => const Center(
                    child: Icon(Icons.image_outlined, size: 40, color: AppColors.textGrey),
                  ),
                ),
              ),
            ),
            const SizedBox(height: 12),
            const Text('Jadwal lama akan diganti dengan gambar ini dan langsung terlihat oleh orang tua siswa.'),
          ],
        ),
        actions: [
          TextButton(onPressed: () => Navigator.of(dialogContext).pop(false), child: const Text('Batal')),
          TextButton(
            key: const Key('konfirmasi-ganti-jadwal'),
            onPressed: () => Navigator.of(dialogContext).pop(true),
            child: const Text('Ganti Jadwal'),
          ),
        ],
      ),
    );
    return hasil == true;
  }

  @override
  Widget build(BuildContext context) {
    final kelas = _kelas;
    final judul = kelas?.labelKelas ?? (widget.namaKelas != null ? 'Kelas ${widget.namaKelas}' : 'Detail Kelas');

    Widget body;
    if (_loading && kelas == null) {
      body = const Center(child: CircularProgressIndicator(color: AppColors.primary));
    } else if (kelas == null) {
      body = ListView(
        children: [
          PesanKosong(
            icon: Icons.cloud_off_rounded,
            judul: 'Gagal memuat data kelas',
            pesan: _error,
            labelAksi: 'Coba Lagi',
            onAksi: _muat,
          ),
        ],
      );
    } else {
      body = RefreshIndicator(
        onRefresh: _muat,
        child: ListView(
          physics: const AlwaysScrollableScrollPhysics(),
          padding: const EdgeInsets.fromLTRB(20, 8, 20, 24),
          children: [
            // Jadwal pelajaran selalu di paling atas
            JadwalPelajaranCard(
              namaKelas: kelas.namaKelas,
              imageUrl: kelas.scheduleImageUrl,
              bisaUbah: kelas.canUpdateSchedule,
              sedangMengunggah: _mengunggah,
              onUnggah: _unggahJadwal,
            ),
            const SizedBox(height: 16),
            InfoCard(
              baris: [
                InfoBaris('Tahun Ajaran', kelas.tahunAjaran),
                InfoBaris('Wali Kelas', kelas.waliKelas),
                InfoBaris('Jumlah Siswa', '${kelas.totalSiswa} siswa'),
              ],
            ),
            const SizedBox(height: 20),
            const SectionHeader(judul: 'Daftar Siswa'),
            const SizedBox(height: 10),
            if (kelas.siswa.isEmpty)
              const PesanKosong(
                icon: Icons.groups_outlined,
                judul: 'Belum ada siswa di kelas ini',
                pesan: 'Siswa akan tampil setelah Administrator menambahkannya ke kelas.',
              )
            else
              ListCard(
                children: [
                  for (final s in kelas.siswa)
                    ListItemTile(
                      key: Key('siswa-kelas-${s.idSiswa}'),
                      judul: Text(s.nama),
                      subjudul: 'NIS ${s.nis}',
                      keterangan: s.jumlahCatatan == 0 ? 'Belum ada catatan' : '${s.jumlahCatatan} catatan',
                      perempuan: s.perempuan,
                      onTap: () async {
                        await Navigator.of(context).push(
                          MaterialPageRoute(builder: (_) => DetailSiswaGuruPage(idSiswa: s.idSiswa)),
                        );
                        if (mounted) _muat();
                      },
                    ),
                ],
              ),
          ],
        ),
      );
    }

    return PopScope(
      // Jangan tinggalkan halaman saat unggahan berjalan
      canPop: !_mengunggah,
      child: Scaffold(appBar: JudulAppBar(judul: judul), body: body),
    );
  }
}
