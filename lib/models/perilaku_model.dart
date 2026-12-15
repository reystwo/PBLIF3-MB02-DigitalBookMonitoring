// =============================================================
// MODEL PERILAKU - sub-kategori "Baik" / "Skors" pada catatan Perilaku,
// master jenis pelanggaran (/api/violation-types), dan state pilihan form.
// =============================================================
import 'package:flutter/foundation.dart';

/// Kategori catatan yang memiliki sub-kategori perilaku (sama dengan backend).
const String kategoriPerilaku = 'Perilaku';

int _int(dynamic v) => v is int ? v : int.tryParse(v?.toString() ?? '') ?? 0;

/// Sub-kategori perilaku; [value] adalah nilai `behavior_type` di API.
enum JenisPerilaku {
  baik('baik', 'Baik'),
  skors('skors', 'Skors');

  const JenisPerilaku(this.value, this.label);

  final String value;
  final String label;

  static JenisPerilaku? fromValue(String? value) {
    for (final jenis in values) {
      if (jenis.value == value) return jenis;
    }
    return null;
  }
}

/// Label badge riwayat: "Perilaku: Baik" atau "Perilaku: Skors - Total X Poin".
String labelPerilaku(JenisPerilaku jenis, int totalPoin) =>
    jenis == JenisPerilaku.baik ? 'Perilaku: Baik' : 'Perilaku: Skors - Total $totalPoin Poin';

/// Satu jenis pelanggaran dari master (GET /api/violation-types).
class ViolationTypeModel {
  final int id;
  final String name;
  final int scorePoints;
  final String? description;

  const ViolationTypeModel({
    required this.id,
    required this.name,
    required this.scorePoints,
    this.description,
  });

  factory ViolationTypeModel.fromJson(Map<String, dynamic> json) {
    final deskripsi = json['description']?.toString();
    return ViolationTypeModel(
      id: _int(json['id']),
      name: json['name']?.toString() ?? '',
      scorePoints: _int(json['score_points']),
      description: (deskripsi == null || deskripsi.isEmpty) ? null : deskripsi,
    );
  }
}

/// Pelanggaran yang tercatat pada sebuah catatan skors, beserta poin saat dicatat.
class PelanggaranCatatan {
  final int id;
  final String nama;
  final int poin;

  const PelanggaranCatatan({required this.id, required this.nama, required this.poin});

  factory PelanggaranCatatan.fromJson(Map<String, dynamic> json) => PelanggaranCatatan(
        id: _int(json['id']),
        nama: json['name']?.toString() ?? '',
        poin: _int(json['points']),
      );

  Map<String, dynamic> toJson() => {'id': id, 'name': nama, 'points': poin};
}

/// State pilihan bertingkat di form catatan (immutable):
/// Level 1 kategori -> Level 2 Baik/Skors (hanya Perilaku) -> Level 3 pelanggaran (hanya Skors).
///
/// Setiap transisi mengembalikan objek baru dan membuang pilihan level di bawahnya
/// yang tidak lagi berlaku, sehingga tidak ada state tertinggal yang ikut terkirim.
@immutable
class PilihanPerilaku {
  final String kategori;
  final JenisPerilaku? jenis;
  // Urutan centang dipertahankan (dikirim ke server sesuai urutan dipilih)
  final List<int> idPelanggaran;

  const PilihanPerilaku._(this.kategori, this.jenis, this.idPelanggaran);

  const PilihanPerilaku.awal(String kategori) : this._(kategori, null, const []);

  bool get isPerilaku => kategori == kategoriPerilaku;
  bool get isSkors => isPerilaku && jenis == JenisPerilaku.skors;

  /// Ganti kategori: kategori lain mereset sub-kategori & daftar pelanggaran.
  PilihanPerilaku gantiKategori(String kategoriBaru) {
    if (kategoriBaru == kategori) return this;
    return PilihanPerilaku.awal(kategoriBaru);
  }

  /// Pilih Baik / Skors; berpindah sub-kategori mengosongkan daftar pelanggaran.
  PilihanPerilaku pilihJenis(JenisPerilaku jenisBaru) {
    if (!isPerilaku || jenisBaru == jenis) return this;
    return PilihanPerilaku._(kategori, jenisBaru, const []);
  }

  /// Centang / hapus centang pelanggaran (hanya berlaku saat Skors).
  PilihanPerilaku togglePelanggaran(int id) {
    if (!isSkors) return this;
    final daftar = idPelanggaran.contains(id)
        ? idPelanggaran.where((e) => e != id).toList()
        : [...idPelanggaran, id];
    return PilihanPerilaku._(kategori, jenis, List.unmodifiable(daftar));
  }

  /// Buang centang yang tidak ada lagi di master (mis. setelah daftar dimuat ulang).
  PilihanPerilaku sesuaikanDengan(Iterable<ViolationTypeModel> master) {
    final idValid = master.map((v) => v.id).toSet();
    final tersisa = idPelanggaran.where(idValid.contains).toList();
    if (tersisa.length == idPelanggaran.length) return this;
    return PilihanPerilaku._(kategori, jenis, List.unmodifiable(tersisa));
  }

  bool dipilih(int id) => idPelanggaran.contains(id);

  /// Total poin real-time dari pelanggaran yang dicentang.
  int totalPoin(Iterable<ViolationTypeModel> master) => master
      .where((v) => idPelanggaran.contains(v.id))
      .fold(0, (total, v) => total + v.scorePoints);

  /// Alasan form belum boleh dikirim, atau null bila lengkap.
  String? get pesanBelumLengkap {
    if (!isPerilaku) return null;
    if (jenis == null) return 'Pilih sub-kategori perilaku: Baik atau Skors.';
    if (isSkors && idPelanggaran.isEmpty) return 'Centang minimal satu pelanggaran untuk catatan Skors.';
    return null;
  }

  bool get lengkap => pesanBelumLengkap == null;

  /// Nilai yang dikirim ke API: null / kosong bila tidak berlaku.
  String? get behaviorType => isPerilaku ? jenis?.value : null;
  List<int> get violationIds => isSkors ? idPelanggaran : const [];
}
