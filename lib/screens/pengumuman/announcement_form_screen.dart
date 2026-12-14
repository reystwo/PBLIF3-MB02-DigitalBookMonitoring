// =============================================================
// FORM PENGUMUMAN - tambah / ubah oleh Guru
// Kelas tujuan hanya kelas yang diampu (divalidasi ulang di server).
// Input dipertahankan bila penyimpanan gagal agar dapat diperbaiki.
// =============================================================
import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';

import 'package:digital_book_connect/main.dart';
import 'package:digital_book_connect/models/admin_models.dart';
import 'package:digital_book_connect/models/announcement_model.dart';
import 'package:digital_book_connect/screens/admin/admin_widgets.dart';
import 'package:digital_book_connect/services/announcement_service.dart';
import 'package:digital_book_connect/widgets/app_widgets.dart';

/// Memilih file lampiran dari perangkat; dapat diganti saat pengujian.
typedef PilihLampiran = Future<LampiranDipilih?> Function();

/// Lampiran ditolak sebelum diunggah (format/ukuran tidak sesuai).
class LampiranDitolak implements Exception {
  final String pesan;
  const LampiranDitolak(this.pesan);
}

/// Validasi sisi aplikasi (backend tetap memvalidasi ulang).
String? validasiLampiran(LampiranDipilih lampiran) {
  if (!LampiranDipilih.ekstensiDiizinkan.contains(lampiran.ekstensi)) {
    return 'Lampiran harus berupa gambar JPG/PNG atau dokumen PDF.';
  }
  if (lampiran.ukuran > LampiranDipilih.maksByte) return 'Ukuran lampiran maksimal 5 MB.';
  return null;
}

Future<LampiranDipilih?> pilihLampiranDariPerangkat() async {
  final file = await FilePicker.pickFile(
    type: FileType.custom,
    allowedExtensions: LampiranDipilih.ekstensiDiizinkan,
  );
  if (file == null) return null;

  // Tolak file besar sebelum dibaca ke memori
  final ukuran = await file.length();
  if (ukuran != null && ukuran > LampiranDipilih.maksByte) {
    throw const LampiranDitolak('Ukuran lampiran maksimal 5 MB.');
  }
  return LampiranDipilih(nama: file.name, bytes: await file.readAsBytes());
}

class AnnouncementFormScreen extends StatefulWidget {
  // null = tambah pengumuman baru
  final AnnouncementModel? announcement;
  // Dapat diganti saat pengujian
  final AnnouncementService? service;
  final PilihLampiran? pilihLampiran;

  const AnnouncementFormScreen({super.key, this.announcement, this.service, this.pilihLampiran});

  @override
  State<AnnouncementFormScreen> createState() => _AnnouncementFormScreenState();
}

class _AnnouncementFormScreenState extends State<AnnouncementFormScreen> {
  // Sama dengan batas backend (Announcement::MAKS_JUDUL / MAKS_ISI)
  static const _maksJudul = 150;
  static const _maksIsi = 5000;
  // id_kelas tidak pernah 0 -> dipakai sebagai nilai "Semua Kelas" di dropdown
  static const _semuaKelas = 0;

  final _formKey = GlobalKey<FormState>();
  late final TextEditingController _judul;
  late final TextEditingController _isi;

  List<KelasRingkas> _daftarKelas = const [];
  bool _memuatKelas = true;
  String? _errorKelas;
  late int _idKelas;
  late bool _penting;
  LampiranDipilih? _lampiranBaru;
  bool _hapusLampiranLama = false;
  bool _menyimpan = false;
  Map<String, String> _errorServer = {};

  AnnouncementService get _service => widget.service ?? const AnnouncementService();
  bool get _modeUbah => widget.announcement != null;
  AnnouncementAttachment? get _lampiranLama => _hapusLampiranLama ? null : widget.announcement?.attachment;

  @override
  void initState() {
    super.initState();
    final a = widget.announcement;
    _judul = TextEditingController(text: a?.title ?? '');
    _isi = TextEditingController(text: a?.content ?? '');
    _idKelas = a?.classId ?? _semuaKelas;
    _penting = a?.isImportant ?? false;
    _muatKelas();
  }

  @override
  void dispose() {
    _judul.dispose();
    _isi.dispose();
    super.dispose();
  }

  Future<void> _muatKelas() async {
    setState(() {
      _memuatKelas = true;
      _errorKelas = null;
    });
    final res = await _service.getKelasTujuan();
    if (!mounted) return;
    setState(() {
      _memuatKelas = false;
      if (res.isSuccess) {
        _daftarKelas = res.data ?? const [];
      } else {
        _errorKelas = res.message;
      }
    });
  }

  Future<void> _pilihLampiran() async {
    try {
      final lampiran = await (widget.pilihLampiran ?? pilihLampiranDariPerangkat)();
      if (lampiran == null || !mounted) return;

      final error = validasiLampiran(lampiran);
      if (error != null) {
        tampilkanPesan(context, error, gagal: true);
        return;
      }
      setState(() {
        _lampiranBaru = lampiran;
        _errorServer.remove('attachment');
      });
    } on LampiranDitolak catch (e) {
      if (mounted) tampilkanPesan(context, e.pesan, gagal: true);
    } catch (_) {
      if (mounted) tampilkanPesan(context, 'File tidak dapat dibaca. Coba pilih file lain.', gagal: true);
    }
  }

  String? _validasiJudul(String? nilai) {
    final teks = nilai?.trim() ?? '';
    if (teks.isEmpty) return 'Judul pengumuman wajib diisi.';
    if (teks.length > _maksJudul) return 'Judul pengumuman maksimal $_maksJudul karakter.';
    return null;
  }

  String? _validasiIsi(String? nilai) {
    final teks = nilai?.trim() ?? '';
    if (teks.isEmpty) return 'Isi pengumuman wajib diisi.';
    if (teks.length > _maksIsi) return 'Isi pengumuman maksimal $_maksIsi karakter.';
    return null;
  }

  Future<void> _simpan() async {
    FocusScope.of(context).unfocus();
    setState(() => _errorServer = {});
    if (!(_formKey.currentState?.validate() ?? false)) return;

    final asli = widget.announcement;
    final input = AnnouncementInput(
      title: _judul.text.trim(),
      content: _isi.text.trim(),
      classId: _idKelas == _semuaKelas ? null : _idKelas,
      important: _penting,
      attachment: _lampiranBaru,
      removeAttachment: _modeUbah && _hapusLampiranLama,
      // Saat mengubah, kelas yang tidak diganti tidak dikirim ulang agar tetap
      // tersimpan walau guru sudah tidak menjadi wali kelas tersebut
      sertakanKelas: asli == null || (asli.classId ?? _semuaKelas) != _idKelas,
    );

    setState(() => _menyimpan = true);
    try {
      final res = asli == null ? await _service.create(input) : await _service.update(asli.id, input);
      if (!mounted) return;

      setState(() {
        _menyimpan = false;
        _errorServer = errorPerField(res);
      });

      final data = res.data;
      if (res.isSuccess && data != null) {
        tampilkanPesan(context, res.message.isNotEmpty ? res.message : 'Pengumuman berhasil disimpan');
        Navigator.of(context).pop(data);
      } else {
        tampilkanPesan(context, 'Pengumuman gagal disimpan. ${res.message}', gagal: true);
      }
    } catch (_) {
      if (!mounted) return;
      setState(() => _menyimpan = false);
      tampilkanPesan(context, 'Pengumuman gagal disimpan. Periksa koneksi lalu coba lagi.', gagal: true);
    }
  }

  @override
  Widget build(BuildContext context) {
    return PopScope(
      // Cegah keluar saat sedang mengunggah
      canPop: !_menyimpan,
      child: Scaffold(
        appBar: JudulAppBar(judul: _modeUbah ? 'Ubah Pengumuman' : 'Buat Pengumuman'),
        body: Form(
          key: _formKey,
          child: ListView(
            padding: const EdgeInsets.fromLTRB(20, 8, 20, 32),
            children: [
              const FormLabel('Judul', wajib: true),
              TextFormField(
                key: const Key('input-judul'),
                controller: _judul,
                enabled: !_menyimpan,
                maxLength: _maksJudul,
                textInputAction: TextInputAction.next,
                textCapitalization: TextCapitalization.sentences,
                validator: _validasiJudul,
                decoration: adminInputDecoration(hint: 'Contoh: Libur Akhir Semester', errorText: _errorServer['title']),
              ),
              const SizedBox(height: 8),

              const FormLabel('Isi Pengumuman', wajib: true),
              TextFormField(
                key: const Key('input-isi'),
                controller: _isi,
                enabled: !_menyimpan,
                minLines: 5,
                maxLines: 12,
                maxLength: _maksIsi,
                keyboardType: TextInputType.multiline,
                textCapitalization: TextCapitalization.sentences,
                validator: _validasiIsi,
                decoration: adminInputDecoration(
                  hint: 'Tulis informasi yang ingin disampaikan kepada orang tua...',
                  errorText: _errorServer['content'],
                ),
              ),
              const SizedBox(height: 8),

              const FormLabel('Target Kelas', wajib: true),
              _dropdownKelas(),
              const SizedBox(height: 16),

              // Material (bukan Container berwarna) agar efek sentuh ListTile tetap terlihat
              Material(
                color: _penting ? Colors.red.shade50 : Colors.white,
                clipBehavior: Clip.antiAlias,
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(10),
                  side: BorderSide(color: _penting ? Colors.red.shade200 : AppColors.divider),
                ),
                child: SwitchListTile(
                  key: const Key('switch-penting'),
                  value: _penting,
                  onChanged: _menyimpan ? null : (v) => setState(() => _penting = v),
                  activeThumbColor: Colors.red.shade700,
                  secondary: Icon(Icons.push_pin_rounded, color: _penting ? Colors.red.shade700 : AppColors.textGrey),
                  title: const Text('Tandai Penting', style: TextStyle(fontSize: 14, fontWeight: FontWeight.w600)),
                  subtitle: const Text(
                    'Ditampilkan paling atas dengan label PENTING',
                    style: TextStyle(fontSize: 12),
                  ),
                ),
              ),
              const SizedBox(height: 16),

              const FormLabel('Lampiran (opsional)'),
              _kotakLampiran(),
              if (_errorServer['attachment'] != null)
                Padding(
                  padding: const EdgeInsets.only(top: 6, left: 4),
                  child: Text(
                    _errorServer['attachment']!,
                    style: TextStyle(fontSize: 12, color: Colors.red.shade700),
                  ),
                ),
              const SizedBox(height: 28),

              SizedBox(
                width: double.infinity,
                height: 50,
                child: ElevatedButton(
                  key: const Key('simpan-pengumuman'),
                  onPressed: _menyimpan ? null : _simpan,
                  style: ElevatedButton.styleFrom(
                    backgroundColor: AppColors.primary,
                    foregroundColor: Colors.white,
                    disabledBackgroundColor: AppColors.primary.withValues(alpha: 0.6),
                    elevation: 0,
                    shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
                  ),
                  child: _menyimpan
                      ? const Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            SizedBox(
                              width: 20,
                              height: 20,
                              child: CircularProgressIndicator(strokeWidth: 2.5, color: Colors.white),
                            ),
                            SizedBox(width: 12),
                            Text('Menyimpan...', style: TextStyle(fontSize: 15, fontWeight: FontWeight.w600)),
                          ],
                        )
                      : Text(
                          _modeUbah ? 'Simpan Perubahan' : 'Publikasikan',
                          style: const TextStyle(fontSize: 15, fontWeight: FontWeight.w600),
                        ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _dropdownKelas() {
    if (_memuatKelas) {
      return const LinearProgressIndicator(color: AppColors.primary, backgroundColor: AppColors.primaryLight);
    }

    // Kelas lama tetap ditampilkan saat mengubah walau guru sudah bukan walinya
    final asli = widget.announcement;
    final opsi = <DropdownMenuItem<int>>[
      const DropdownMenuItem(value: _semuaKelas, child: Text('Semua Kelas')),
      for (final k in _daftarKelas)
        DropdownMenuItem(
          value: k.idKelas,
          child: Text(k.tahunAjaran.isEmpty ? 'Kelas ${k.namaKelas}' : 'Kelas ${k.namaKelas} (${k.tahunAjaran})'),
        ),
      if (asli?.classId != null && !_daftarKelas.any((k) => k.idKelas == asli!.classId))
        DropdownMenuItem(value: asli!.classId!, child: Text(asli.targetLabel)),
    ];

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        DropdownButtonFormField<int>(
          key: const Key('dropdown-kelas'),
          initialValue: _idKelas,
          items: opsi,
          onChanged: _menyimpan ? null : (v) => setState(() => _idKelas = v ?? _semuaKelas),
          decoration: adminInputDecoration(
            errorText: _errorServer['class_id'],
            helperText: _daftarKelas.isEmpty && _errorKelas == null
                ? 'Anda belum menjadi wali kelas, pengumuman hanya bisa untuk semua kelas.'
                : null,
          ),
        ),
        if (_errorKelas != null)
          TextButton.icon(
            onPressed: _muatKelas,
            icon: const Icon(Icons.refresh_rounded, size: 18),
            label: const Text('Gagal memuat daftar kelas. Coba lagi'),
          ),
      ],
    );
  }

  Widget _kotakLampiran() {
    final baru = _lampiranBaru;
    final lama = _lampiranLama;

    if (baru != null) {
      return _BarisLampiran(
        leading: baru.isImage
            ? ClipRRect(
                borderRadius: BorderRadius.circular(8),
                child: Image.memory(baru.bytes, width: 44, height: 44, fit: BoxFit.cover),
              )
            : _ikonBerkas(baru.ekstensi == 'pdf'),
        nama: baru.nama,
        keterangan: baru.ukuranLabel,
        aksi: [
          IconButton(
            key: const Key('batal-lampiran'),
            tooltip: 'Batalkan',
            onPressed: _menyimpan ? null : () => setState(() => _lampiranBaru = null),
            icon: const Icon(Icons.close_rounded, color: AppColors.textGrey),
          ),
        ],
      );
    }

    if (lama != null) {
      return _BarisLampiran(
        leading: _ikonBerkas(lama.isPdf, gambar: lama.isImage),
        nama: lama.name,
        keterangan: [lama.sizeLabel, 'Lampiran saat ini'].where((s) => s.isNotEmpty).join(' · '),
        aksi: [
          IconButton(
            tooltip: 'Ganti',
            onPressed: _menyimpan ? null : _pilihLampiran,
            icon: const Icon(Icons.swap_horiz_rounded, color: AppColors.primary),
          ),
          IconButton(
            key: const Key('hapus-lampiran-lama'),
            tooltip: 'Hapus lampiran',
            onPressed: _menyimpan ? null : () => setState(() => _hapusLampiranLama = true),
            icon: Icon(Icons.delete_outline_rounded, color: Colors.red.shade700),
          ),
        ],
      );
    }

    return Material(
      color: Colors.white,
      borderRadius: BorderRadius.circular(10),
      child: InkWell(
        key: const Key('pilih-lampiran'),
        borderRadius: BorderRadius.circular(10),
        onTap: _menyimpan ? null : _pilihLampiran,
        child: Container(
          width: double.infinity,
          padding: const EdgeInsets.symmetric(vertical: 18),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(10),
            border: Border.all(color: AppColors.divider),
          ),
          child: const Column(
            children: [
              Icon(Icons.upload_file_rounded, color: AppColors.primary, size: 28),
              SizedBox(height: 6),
              Text('Pilih file', style: TextStyle(fontSize: 13.5, fontWeight: FontWeight.w600, color: AppColors.primary)),
              SizedBox(height: 2),
              Text('JPG, PNG, atau PDF · maks. 5 MB', style: TextStyle(fontSize: 12, color: AppColors.textGrey)),
            ],
          ),
        ),
      ),
    );
  }

  Widget _ikonBerkas(bool pdf, {bool gambar = false}) => CircleAvatar(
        radius: 22,
        backgroundColor: pdf ? Colors.red.shade50 : AppColors.primaryLight,
        child: Icon(
          gambar ? Icons.image_rounded : (pdf ? Icons.picture_as_pdf_rounded : Icons.insert_drive_file_rounded),
          color: pdf ? Colors.red.shade700 : AppColors.primary,
        ),
      );
}

class _BarisLampiran extends StatelessWidget {
  final Widget leading;
  final String nama;
  final String keterangan;
  final List<Widget> aksi;

  const _BarisLampiran({required this.leading, required this.nama, required this.keterangan, required this.aksi});

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.fromLTRB(10, 8, 4, 8),
      decoration: kartuDecoration(),
      child: Row(
        children: [
          leading,
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  nama,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(fontSize: 13.5, fontWeight: FontWeight.w600, color: AppColors.textDark),
                ),
                if (keterangan.isNotEmpty)
                  Text(keterangan, style: const TextStyle(fontSize: 12, color: AppColors.textGrey)),
              ],
            ),
          ),
          ...aksi,
        ],
      ),
    );
  }
}
