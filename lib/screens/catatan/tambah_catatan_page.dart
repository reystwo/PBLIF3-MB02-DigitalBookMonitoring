// =============================================================
// TAMBAH CATATAN - guru menulis catatan untuk siswa tanggung jawabnya
// Pengirim ditentukan backend dari akun login; input dipertahankan
// bila penyimpanan gagal agar dapat diperbaiki lalu disimpan ulang.
//
// Alur kondisional kategori Perilaku:
//   Level 1 kategori -> Level 2 "Baik" / "Skors" -> Level 3 daftar pelanggaran
//   (checkbox + total poin real-time). State dipegang PilihanPerilaku yang
//   membuang pilihan level bawah setiap kali level di atasnya berubah.
// =============================================================
import 'package:flutter/material.dart';
import 'package:digital_book_connect/main.dart';
import 'package:digital_book_connect/data/dummy_data.dart';
import 'package:digital_book_connect/models/catatan_model.dart';
import 'package:digital_book_connect/models/perilaku_model.dart';
import 'package:digital_book_connect/services/api_service.dart';
import 'package:digital_book_connect/services/guru_repository.dart';
import 'package:digital_book_connect/services/violation_type_service.dart';
import 'package:digital_book_connect/widgets/app_widgets.dart';
import 'package:digital_book_connect/widgets/perilaku_widgets.dart';
import 'package:digital_book_connect/screens/admin/admin_widgets.dart';

typedef KirimCatatan = Future<ApiResponse<CatatanModel>> Function({
  required int idSiswa,
  required String isi,
  String? kategori,
  DateTime? tanggal,
  String? lampiranNama,
  String? lampiranUkuran,
  String? behaviorType,
  List<int>? violationIds,
});

typedef MuatJenisPelanggaran = Future<ApiResponse<List<ViolationTypeModel>>> Function();

class TambahCatatanPage extends StatefulWidget {
  final Siswa siswa;
  // Dapat diganti saat pengujian
  final KirimCatatan? kirim;
  final MuatJenisPelanggaran? muatPelanggaran;

  const TambahCatatanPage({super.key, required this.siswa, this.kirim, this.muatPelanggaran});

  @override
  State<TambahCatatanPage> createState() => _TambahCatatanPageState();
}

class _TambahCatatanPageState extends State<TambahCatatanPage> {
  // Sama dengan batas backend (CatatanPenghubung::MAKS_ISI)
  static const _maksKarakter = 500;

  final _formKey = GlobalKey<FormState>();
  final _isiController = TextEditingController();
  PilihanPerilaku _pilihan = PilihanPerilaku.awal(kategoriCatatan.first);
  DateTime _tanggal = DateTime.now();
  Lampiran? _lampiran;
  bool _isSaving = false;
  Map<String, String> _errorServer = {};

  // Master pelanggaran: dimuat sekali saat "Skors" pertama kali dipilih
  List<ViolationTypeModel>? _jenisPelanggaran;
  bool _memuatPelanggaran = false;
  String? _errorPelanggaran;

  @override
  void dispose() {
    _isiController.dispose();
    super.dispose();
  }

  Future<void> _pilihTanggal() async {
    final hasil = await showDatePicker(
      context: context,
      initialDate: _tanggal,
      firstDate: DateTime(2020),
      lastDate: DateTime(2100),
    );
    if (hasil != null) {
      setState(() {
        _tanggal = hasil;
        _errorServer.remove('tanggal');
      });
    }
  }

  // Sementara: simulasi memilih file (belum memakai package file_picker)
  void _pilihLampiran() {
    setState(() {
      _lampiran = _lampiran == null
          ? const Lampiran(namaFile: 'Lampiran_Catatan.jpg', ukuran: '0.8 MB')
          : null;
    });
  }

  // ---------- Transisi state kategori / perilaku ----------

  void _hapusErrorPerilaku() =>
      _errorServer.removeWhere((field, _) => field == 'behavior_type' || field.startsWith('violation_ids'));

  void _gantiKategori(String kategori) {
    setState(() {
      _pilihan = _pilihan.gantiKategori(kategori);
      _errorServer.remove('kategori');
      _hapusErrorPerilaku();
    });
  }

  void _pilihJenis(JenisPerilaku jenis) {
    setState(() {
      _pilihan = _pilihan.pilihJenis(jenis);
      _hapusErrorPerilaku();
    });
    if (jenis == JenisPerilaku.skors && _jenisPelanggaran == null && !_memuatPelanggaran) {
      _muatPelanggaran();
    }
  }

  void _togglePelanggaran(int id) {
    setState(() {
      _pilihan = _pilihan.togglePelanggaran(id);
      _hapusErrorPerilaku();
    });
  }

  Future<void> _muatPelanggaran() async {
    setState(() {
      _memuatPelanggaran = true;
      _errorPelanggaran = null;
    });

    ApiResponse<List<ViolationTypeModel>> res;
    try {
      res = await (widget.muatPelanggaran ?? const ViolationTypeService().getAll)();
    } catch (_) {
      res = const ApiResponse(success: false, message: 'Daftar pelanggaran gagal dimuat.', statusCode: 0);
    }
    if (!mounted) return;

    final data = res.data;
    setState(() {
      _memuatPelanggaran = false;
      if (res.isSuccess && data != null) {
        _jenisPelanggaran = data;
        _pilihan = _pilihan.sesuaikanDengan(data);
      } else {
        _errorPelanggaran = res.message.isNotEmpty ? res.message : 'Daftar pelanggaran gagal dimuat.';
      }
    });
  }

  // ---------- Simpan ----------

  String? _validasiIsi(String? nilai) {
    final isi = nilai?.trim() ?? '';
    if (isi.isEmpty) return 'Isi catatan wajib diisi dan tidak boleh hanya berisi spasi.';
    if (isi.length > _maksKarakter) return 'Isi catatan maksimal $_maksKarakter karakter.';
    return null;
  }

  Future<void> _simpan() async {
    setState(() => _errorServer = {});
    if (!(_formKey.currentState?.validate() ?? false)) return;

    final belumLengkap = _pilihan.pesanBelumLengkap;
    if (belumLengkap != null) {
      tampilkanPesan(context, belumLengkap, gagal: true);
      return;
    }

    final idSiswa = widget.siswa.idSiswa;
    if (idSiswa == null || idSiswa <= 0) {
      tampilkanPesan(context, 'Data siswa tidak valid. Muat ulang daftar siswa lalu coba lagi.', gagal: true);
      return;
    }

    setState(() => _isSaving = true);
    final kirim = widget.kirim ?? GuruRepository.tambahCatatan;
    final res = await kirim(
      idSiswa: idSiswa,
      isi: _isiController.text.trim(),
      kategori: _pilihan.kategori,
      tanggal: _tanggal,
      lampiranNama: _lampiran?.namaFile,
      lampiranUkuran: _lampiran?.ukuran,
      behaviorType: _pilihan.behaviorType,
      violationIds: _pilihan.violationIds,
    );

    if (!mounted) return;
    setState(() {
      _isSaving = false;
      _errorServer = errorPerField(res);
    });

    if (res.isSuccess) {
      tampilkanPesan(context, res.message.isNotEmpty ? res.message : 'Catatan untuk ${widget.siswa.nama} berhasil disimpan');
      Navigator.of(context).pop(true);
    } else {
      tampilkanPesan(context, 'Catatan gagal disimpan. ${res.message}', gagal: true);
    }
  }

  String? get _errorPelanggaranServer {
    for (final entry in _errorServer.entries) {
      if (entry.key.startsWith('violation_ids')) return entry.value;
    }
    return null;
  }

  @override
  Widget build(BuildContext context) {
    final belumLengkap = _pilihan.pesanBelumLengkap;

    return Scaffold(
      appBar: const JudulAppBar(judul: 'Tambah Catatan'),
      body: Form(
        key: _formKey,
        child: ListView(
          padding: const EdgeInsets.fromLTRB(20, 8, 20, 24),
          children: [
            // Info siswa
            DetailHeader(
              leading: AppAvatar(radius: 26, perempuan: widget.siswa.perempuan),
              judul: widget.siswa.nama,
              subjudul: 'Kelas ${widget.siswa.kelas}',
            ),
            const SizedBox(height: 20),

            // Level 1: kategori
            const FormLabel('Kategori', wajib: true),
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: [
                for (final k in kategoriCatatan)
                  ChoiceChip(
                    key: Key('kategori-$k'),
                    label: Text(k),
                    selected: _pilihan.kategori == k,
                    onSelected: _isSaving ? null : (_) => _gantiKategori(k),
                    showCheckmark: false,
                    selectedColor: AppColors.primaryLight,
                    side: BorderSide(color: _pilihan.kategori == k ? AppColors.primary : AppColors.divider),
                    labelStyle: TextStyle(
                      fontSize: 13,
                      fontWeight: _pilihan.kategori == k ? FontWeight.w700 : FontWeight.w500,
                      color: _pilihan.kategori == k ? AppColors.primary : AppColors.textDark,
                    ),
                  ),
              ],
            ),
            if (_errorServer['kategori'] != null) _TeksError(_errorServer['kategori']!),

            // Level 2 & 3: hanya untuk kategori Perilaku
            AnimatedSize(
              duration: const Duration(milliseconds: 200),
              alignment: Alignment.topCenter,
              child: _pilihan.isPerilaku ? _seksiPerilaku() : const SizedBox(width: double.infinity),
            ),
            const SizedBox(height: 16),

            // Tanggal
            const FormLabel('Tanggal'),
            InkWell(
              onTap: _pilihTanggal,
              borderRadius: BorderRadius.circular(10),
              child: InputDecorator(
                decoration: adminInputDecoration(
                  errorText: _errorServer['tanggal'],
                  suffixIcon: const Icon(Icons.calendar_month_outlined, color: AppColors.textGrey),
                ),
                child: Text(
                  formatTanggal(_tanggal),
                  style: const TextStyle(fontSize: 14, color: AppColors.textDark),
                ),
              ),
            ),
            const SizedBox(height: 16),

            // Isi catatan
            const FormLabel('Isi Catatan', wajib: true),
            TextFormField(
              key: const Key('isi-catatan'),
              controller: _isiController,
              maxLines: 5,
              maxLength: _maksKarakter,
              textCapitalization: TextCapitalization.sentences,
              style: const TextStyle(fontSize: 14),
              decoration: adminInputDecoration(
                hint: 'Tulis catatan di sini...',
                errorText: _errorServer['isi_catatan'],
              ),
              onChanged: (_) {
                if (_errorServer.containsKey('isi_catatan')) setState(() => _errorServer.remove('isi_catatan'));
              },
              validator: _validasiIsi,
            ),
            const SizedBox(height: 8),

            // Lampiran
            const FormLabel('Lampiran (opsional)'),
            _KotakLampiran(lampiran: _lampiran, onTap: _pilihLampiran),
            const SizedBox(height: 28),

            if (belumLengkap != null)
              Padding(
                padding: const EdgeInsets.only(bottom: 10),
                child: Row(
                  key: const Key('pesan-belum-lengkap'),
                  children: [
                    Icon(Icons.info_outline_rounded, size: 16, color: Colors.orange.shade800),
                    const SizedBox(width: 6),
                    Expanded(
                      child: Text(belumLengkap, style: TextStyle(fontSize: 12.5, color: Colors.orange.shade900)),
                    ),
                  ],
                ),
              ),
            // Tidak bisa disimpan selama pilihan perilaku belum lengkap
            TombolUtama(
              label: _isSaving ? 'Menyimpan...' : 'Simpan Catatan',
              onPressed: (_isSaving || belumLengkap != null) ? null : _simpan,
            ),
          ],
        ),
      ),
    );
  }

  /// Level 2: Baik (hijau) / Skors (merah), lalu Level 3 bila Skors.
  Widget _seksiPerilaku() {
    return Padding(
      padding: const EdgeInsets.only(top: 16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          const FormLabel('Sub-kategori Perilaku', wajib: true),
          Row(
            children: [
              for (final jenis in JenisPerilaku.values) ...[
                if (jenis != JenisPerilaku.values.first) const SizedBox(width: 10),
                Expanded(
                  child: _PilihanJenisPerilaku(
                    jenis: jenis,
                    dipilih: _pilihan.jenis == jenis,
                    onTap: _isSaving ? null : () => _pilihJenis(jenis),
                  ),
                ),
              ],
            ],
          ),
          if (_pilihan.jenis == null)
            const Padding(
              padding: EdgeInsets.only(top: 6),
              child: Text(
                'Pilih "Baik" untuk apresiasi perilaku positif, atau "Skors" untuk mencatat pelanggaran.',
                style: TextStyle(fontSize: 12, color: AppColors.textGrey),
              ),
            ),
          if (_errorServer['behavior_type'] != null) _TeksError(_errorServer['behavior_type']!),
          AnimatedSize(
            duration: const Duration(milliseconds: 200),
            alignment: Alignment.topCenter,
            child: _pilihan.isSkors ? _seksiPelanggaran() : const SizedBox(width: double.infinity),
          ),
        ],
      ),
    );
  }

  /// Level 3: daftar pelanggaran (checkbox + badge poin) dan total poin real-time.
  Widget _seksiPelanggaran() {
    final daftar = _jenisPelanggaran;
    final merah = Colors.red.shade700;

    Widget isi;
    if (_memuatPelanggaran) {
      isi = const Padding(
        padding: EdgeInsets.all(20),
        child: Center(child: CircularProgressIndicator(color: AppColors.primary)),
      );
    } else if (_errorPelanggaran != null) {
      isi = Padding(
        padding: const EdgeInsets.fromLTRB(14, 4, 14, 10),
        child: Column(
          children: [
            Text(
              'Daftar pelanggaran gagal dimuat. $_errorPelanggaran',
              textAlign: TextAlign.center,
              style: TextStyle(fontSize: 12.5, color: merah),
            ),
            TextButton.icon(
              key: const Key('muat-ulang-pelanggaran'),
              onPressed: _muatPelanggaran,
              icon: const Icon(Icons.refresh_rounded),
              label: const Text('Coba Lagi'),
            ),
          ],
        ),
      );
    } else if (daftar == null || daftar.isEmpty) {
      isi = const Padding(
        padding: EdgeInsets.fromLTRB(14, 4, 14, 14),
        child: Text(
          'Belum ada data jenis pelanggaran. Hubungi Administrator sekolah.',
          style: TextStyle(fontSize: 12.5, color: AppColors.textGrey),
        ),
      );
    } else {
      isi = Column(
        children: [
          for (final v in daftar)
            CheckboxListTile(
              key: Key('pelanggaran-${v.id}'),
              value: _pilihan.dipilih(v.id),
              onChanged: _isSaving ? null : (_) => _togglePelanggaran(v.id),
              controlAffinity: ListTileControlAffinity.leading,
              activeColor: merah,
              dense: true,
              contentPadding: const EdgeInsets.only(left: 4, right: 12),
              title: Text(v.name, style: const TextStyle(fontSize: 13.5, color: AppColors.textDark)),
              subtitle: v.description == null
                  ? null
                  : Text(v.description!, style: const TextStyle(fontSize: 11.5, color: AppColors.textGrey)),
              secondary: BadgePoin(v.scorePoints),
            ),
        ],
      );
    }

    final total = daftar == null ? 0 : _pilihan.totalPoin(daftar);
    final errorServer = _errorPelanggaranServer;

    return Padding(
      padding: const EdgeInsets.only(top: 14),
      child: Material(
        key: const Key('seksi-pelanggaran'),
        color: Colors.white,
        clipBehavior: Clip.antiAlias,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(12),
          side: BorderSide(color: Colors.red.shade200),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(14, 12, 14, 4),
              child: Row(
                children: [
                  Icon(Icons.gavel_rounded, size: 18, color: merah),
                  const SizedBox(width: 8),
                  const Expanded(
                    child: Text(
                      'Daftar Pelanggaran',
                      style: TextStyle(fontSize: 14, fontWeight: FontWeight.w700, color: AppColors.textDark),
                    ),
                  ),
                  if (_pilihan.idPelanggaran.isNotEmpty)
                    Text(
                      '${_pilihan.idPelanggaran.length} dipilih',
                      style: const TextStyle(fontSize: 12, color: AppColors.textGrey),
                    ),
                ],
              ),
            ),
            const Padding(
              padding: EdgeInsets.fromLTRB(14, 0, 14, 4),
              child: Text(
                'Centang semua pelanggaran yang dilakukan siswa.',
                style: TextStyle(fontSize: 12, color: AppColors.textGrey),
              ),
            ),
            isi,
            Container(
              color: Colors.red.shade50,
              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Row(
                    children: [
                      const Expanded(
                        child: Text(
                          'Total Poin Skors',
                          style: TextStyle(fontSize: 13.5, fontWeight: FontWeight.w600, color: AppColors.textDark),
                        ),
                      ),
                      Text(
                        '$total Poin',
                        key: const Key('total-poin'),
                        style: TextStyle(fontSize: 16, fontWeight: FontWeight.w800, color: merah),
                      ),
                    ],
                  ),
                  if (daftar != null && daftar.isNotEmpty && _pilihan.idPelanggaran.isEmpty)
                    Padding(
                      padding: const EdgeInsets.only(top: 4),
                      child: Text(
                        'Centang minimal satu pelanggaran untuk menyimpan catatan Skors.',
                        style: TextStyle(fontSize: 12, color: merah),
                      ),
                    ),
                  if (errorServer != null)
                    Padding(
                      padding: const EdgeInsets.only(top: 4),
                      child: Text(errorServer, style: TextStyle(fontSize: 12, color: merah)),
                    ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// Tombol pilihan Baik (hijau) / Skors (merah).
class _PilihanJenisPerilaku extends StatelessWidget {
  final JenisPerilaku jenis;
  final bool dipilih;
  final VoidCallback? onTap;

  const _PilihanJenisPerilaku({required this.jenis, required this.dipilih, required this.onTap});

  @override
  Widget build(BuildContext context) {
    final warna = WarnaPerilaku.dari(jenis);
    return Semantics(
      selected: dipilih,
      button: true,
      child: Material(
        key: Key('perilaku-${jenis.value}'),
        color: dipilih ? warna.latar : Colors.white,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(10),
          side: BorderSide(color: dipilih ? warna.teks : AppColors.divider, width: dipilih ? 1.6 : 1),
        ),
        child: InkWell(
          onTap: onTap,
          borderRadius: BorderRadius.circular(10),
          child: Padding(
            padding: const EdgeInsets.symmetric(vertical: 12),
            child: Row(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                Icon(
                  dipilih ? Icons.radio_button_checked_rounded : Icons.radio_button_unchecked_rounded,
                  size: 18,
                  color: dipilih ? warna.teks : AppColors.textGrey,
                ),
                const SizedBox(width: 6),
                Icon(warna.icon, size: 18, color: warna.teks),
                const SizedBox(width: 6),
                Text(
                  jenis.label,
                  style: TextStyle(fontSize: 14, fontWeight: FontWeight.w700, color: warna.teks),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _TeksError extends StatelessWidget {
  final String pesan;

  const _TeksError(this.pesan);

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(top: 6),
      child: Text(pesan, style: TextStyle(fontSize: 12, color: Colors.red.shade700)),
    );
  }
}

class _KotakLampiran extends StatelessWidget {
  final Lampiran? lampiran;
  final VoidCallback onTap;

  const _KotakLampiran({required this.lampiran, required this.onTap});

  @override
  Widget build(BuildContext context) {
    if (lampiran != null) {
      return Container(
        decoration: kartuDecoration(),
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
        child: Row(
          children: [
            const Icon(Icons.insert_drive_file_rounded, color: AppColors.primary, size: 30),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(lampiran!.namaFile, style: const TextStyle(fontSize: 13)),
                  Text(
                    lampiran!.ukuran,
                    style: const TextStyle(fontSize: 12, color: AppColors.textGrey),
                  ),
                ],
              ),
            ),
            IconButton(
              onPressed: onTap,
              icon: const Icon(Icons.close_rounded, color: AppColors.textGrey),
            ),
          ],
        ),
      );
    }
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(10),
      child: const CustomPaint(
        painter: GarisPutusPainter(),
        child: Padding(
          padding: EdgeInsets.symmetric(vertical: 22),
          child: Center(
            child: Column(
              children: [
                Icon(Icons.upload_file_rounded, color: AppColors.primary, size: 28),
                SizedBox(height: 6),
                Text(
                  'Pilih file atau foto',
                  style: TextStyle(fontSize: 13, color: AppColors.textDark),
                ),
                SizedBox(height: 2),
                Text(
                  'Format: jpg, png, pdf (maks. 5 MB)',
                  style: TextStyle(fontSize: 11.5, color: AppColors.textGrey),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
