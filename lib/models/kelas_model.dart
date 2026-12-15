// =============================================================
// MODEL KELAS - detail kelas & jadwal pelajaran berbasis gambar
// Mengikuti format JSON endpoint /api/classes/{id}
// =============================================================
import 'dart:typed_data';

int _int(dynamic v) => v is int ? v : int.tryParse(v?.toString() ?? '') ?? 0;

String _str(dynamic v) => v?.toString() ?? '';

/// Siswa pada detail kelas (hanya dikirim untuk wali kelas).
class SiswaKelas {
  final int idSiswa;
  final String nis;
  final String nama;
  final bool perempuan;
  final int jumlahCatatan;

  const SiswaKelas({
    required this.idSiswa,
    required this.nis,
    required this.nama,
    this.perempuan = false,
    this.jumlahCatatan = 0,
  });

  factory SiswaKelas.fromJson(Map<String, dynamic> json) => SiswaKelas(
        idSiswa: _int(json['id_siswa']),
        nis: _str(json['nis']),
        nama: _str(json['nama']),
        perempuan: json['perempuan'] == true,
        jumlahCatatan: _int(json['jumlah_catatan']),
      );
}

class KelasDetail {
  final int idKelas;
  final String namaKelas;
  final String tingkat;
  final String tahunAjaran;
  final String waliKelas;
  final int totalSiswa;
  // URL publik gambar jadwal; null bila belum diunggah
  final String? scheduleImageUrl;
  // true hanya untuk wali kelas tersebut
  final bool canUpdateSchedule;
  final List<SiswaKelas> siswa;

  const KelasDetail({
    required this.idKelas,
    required this.namaKelas,
    this.tingkat = '',
    this.tahunAjaran = '',
    this.waliKelas = '',
    this.totalSiswa = 0,
    this.scheduleImageUrl,
    this.canUpdateSchedule = false,
    this.siswa = const [],
  });

  factory KelasDetail.fromJson(Map<String, dynamic> json) {
    final url = json['schedule_image_url']?.toString();
    return KelasDetail(
      idKelas: _int(json['id_kelas']),
      namaKelas: _str(json['nama_kelas']),
      tingkat: _str(json['tingkat']),
      tahunAjaran: _str(json['tahun_ajaran']),
      waliKelas: _str(json['wali_kelas']),
      totalSiswa: _int(json['total_siswa']),
      scheduleImageUrl: (url == null || url.isEmpty) ? null : url,
      canUpdateSchedule: json['can_update_schedule'] == true,
      siswa: json['siswa'] is List
          ? (json['siswa'] as List).whereType<Map<String, dynamic>>().map(SiswaKelas.fromJson).toList()
          : const [],
    );
  }

  bool get punyaJadwal => scheduleImageUrl != null;

  String get labelKelas => 'Kelas $namaKelas';
}

/// Gambar jadwal yang dipilih dari perangkat dan siap diunggah.
class GambarJadwal {
  // Sama dengan backend (Kelas::MAKS_JADWAL_KB = 5120)
  static const int maksByte = 5 * 1024 * 1024;

  final Uint8List bytes;
  // 'jpg' atau 'png', dideteksi dari isi file
  final String format;

  const GambarJadwal._(this.bytes, this.format);

  /// Validasi sisi aplikasi (backend tetap memvalidasi ulang).
  /// Format dibaca dari isi file, bukan nama file: galeri dapat memberi nama
  /// tanpa ekstensi atau berekstensi .jpg padahal isinya HEIC/WebP.
  static GambarJadwal validasi(Uint8List bytes) {
    final format = deteksiFormat(bytes);
    if (format == null) throw const GambarDitolak('Gambar jadwal harus berformat JPG atau PNG.');
    if (bytes.length > maksByte) throw const GambarDitolak('Ukuran gambar jadwal maksimal 5 MB.');
    return GambarJadwal._(bytes, format);
  }

  /// 'jpg' / 'png' berdasarkan signature file, atau null bila format lain.
  static String? deteksiFormat(List<int> bytes) {
    if (bytes.length >= 3 && bytes[0] == 0xFF && bytes[1] == 0xD8 && bytes[2] == 0xFF) return 'jpg';
    const png = [0x89, 0x50, 0x4E, 0x47, 0x0D, 0x0A, 0x1A, 0x0A];
    if (bytes.length >= png.length) {
      for (var i = 0; i < png.length; i++) {
        if (bytes[i] != png[i]) return null;
      }
      return 'png';
    }
    return null;
  }

  String get namaFile => 'jadwal-pelajaran.$format';
}

/// Gambar ditolak sebelum diunggah (format/ukuran tidak sesuai).
class GambarDitolak implements Exception {
  final String pesan;
  const GambarDitolak(this.pesan);

  @override
  String toString() => pesan;
}
