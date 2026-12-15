import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:digital_book_connect/data/dummy_data.dart';
import 'package:digital_book_connect/models/catatan_model.dart';
import 'package:digital_book_connect/models/perilaku_model.dart';
import 'package:digital_book_connect/screens/catatan/detail_catatan_page.dart';
import 'package:digital_book_connect/screens/catatan/tambah_catatan_page.dart';
import 'package:digital_book_connect/screens/siswa/detail_siswa_page.dart';
import 'package:digital_book_connect/services/api_service.dart';
import 'package:digital_book_connect/widgets/app_widgets.dart';

const _master = [
  ViolationTypeModel(id: 1, name: 'Terlambat masuk kelas', scorePoints: 5),
  ViolationTypeModel(id: 7, name: 'Berkelahi / mengganggu teman', scorePoints: 25, description: 'Terlibat perkelahian.'),
  ViolationTypeModel(id: 8, name: 'Merusak fasilitas sekolah', scorePoints: 30),
];

Map<String, dynamic> _catatanJson({String kategori = 'Perilaku', String? behaviorType, int totalScore = 0, List<Map<String, dynamic>> violations = const []}) => {
      'id_catatan': 21,
      'id_siswa': 3,
      'id_pengirim': 2,
      'id_penerima': 6,
      'penulis': 'Bapak Ahmad',
      'peran_penulis': 'Guru Kelas 7A',
      'kategori': kategori,
      'behavior_type': behaviorType,
      'total_score': totalScore,
      'violations': violations,
      'isi_catatan': 'Catatan perilaku Budi.',
      'tanggal': '2026-12-14 09:00:00',
      'created_at': '2026-12-14 09:00:00',
      'siswa': {'id_siswa': 3, 'nama': 'Budi Santoso', 'kelas': '7A'},
    };

final _jsonSkors = _catatanJson(behaviorType: 'skors', totalScore: 30, violations: [
  {'id': 7, 'name': 'Berkelahi / mengganggu teman', 'points': 25},
  {'id': 1, 'name': 'Terlambat masuk kelas', 'points': 5},
]);

Future<void> _layarTinggi(WidgetTester tester) async {
  await tester.binding.setSurfaceSize(const Size(800, 2400));
  addTearDown(() => tester.binding.setSurfaceSize(null));
}

void main() {
  setUp(() => SharedPreferences.setMockInitialValues({}));

  group('PilihanPerilaku (state form bertingkat)', () {
    test('kategori selain Perilaku tidak memiliki sub-kategori dan selalu lengkap', () {
      final p = const PilihanPerilaku.awal('Akademik');
      expect(p.isPerilaku, isFalse);
      expect(p.lengkap, isTrue);
      expect(p.behaviorType, isNull);
      expect(p.violationIds, isEmpty);
      // Pilihan perilaku diabaikan di luar kategori Perilaku
      expect(p.pilihJenis(JenisPerilaku.skors).jenis, isNull);
    });

    test('Perilaku wajib memilih Baik atau Skors', () {
      final p = const PilihanPerilaku.awal('Akademik').gantiKategori(kategoriPerilaku);
      expect(p.lengkap, isFalse);
      expect(p.pesanBelumLengkap, 'Pilih sub-kategori perilaku: Baik atau Skors.');

      final baik = p.pilihJenis(JenisPerilaku.baik);
      expect(baik.lengkap, isTrue);
      expect(baik.behaviorType, 'baik');
      expect(baik.violationIds, isEmpty);
    });

    test('Skors wajib minimal satu pelanggaran; total poin real-time dan urutan centang dipertahankan', () {
      var p = const PilihanPerilaku.awal(kategoriPerilaku).pilihJenis(JenisPerilaku.skors);
      expect(p.pesanBelumLengkap, 'Centang minimal satu pelanggaran untuk catatan Skors.');
      expect(p.totalPoin(_master), 0);

      p = p.togglePelanggaran(8).togglePelanggaran(1);
      expect(p.lengkap, isTrue);
      expect(p.totalPoin(_master), 35);
      expect(p.violationIds, [8, 1]);

      p = p.togglePelanggaran(8);
      expect(p.totalPoin(_master), 5);
      expect(p.violationIds, [1]);
    });

    test('berpindah kategori mereset sub-kategori & pelanggaran; kembali ke Perilaku mulai dari awal', () {
      final skors = const PilihanPerilaku.awal(kategoriPerilaku)
          .pilihJenis(JenisPerilaku.skors)
          .togglePelanggaran(7);

      final akademik = skors.gantiKategori('Akademik');
      expect(akademik.jenis, isNull);
      expect(akademik.idPelanggaran, isEmpty);
      expect(akademik.behaviorType, isNull);

      final kembali = akademik.gantiKategori(kategoriPerilaku);
      expect(kembali.jenis, isNull);
      expect(kembali.idPelanggaran, isEmpty);

      // Memilih kategori yang sama tidak mereset
      expect(identical(skors.gantiKategori(kategoriPerilaku), skors), isTrue);
    });

    test('Skors -> Baik mengosongkan pelanggaran; centang diabaikan saat Baik', () {
      final baik = const PilihanPerilaku.awal(kategoriPerilaku)
          .pilihJenis(JenisPerilaku.skors)
          .togglePelanggaran(7)
          .pilihJenis(JenisPerilaku.baik);
      expect(baik.idPelanggaran, isEmpty);
      expect(baik.togglePelanggaran(1).idPelanggaran, isEmpty);
      expect(baik.pilihJenis(JenisPerilaku.skors).idPelanggaran, isEmpty);
    });

    test('sesuaikanDengan membuang centang yang tidak ada di master', () {
      final p = const PilihanPerilaku.awal(kategoriPerilaku)
          .pilihJenis(JenisPerilaku.skors)
          .togglePelanggaran(1)
          .togglePelanggaran(99);
      expect(p.sesuaikanDengan(_master).violationIds, [1]);
    });
  });

  group('Model perilaku', () {
    test('CatatanModel membaca behavior_type, total_score, dan rincian pelanggaran', () {
      final c = CatatanModel.fromJson(_jsonSkors);
      expect(c.jenisPerilaku, JenisPerilaku.skors);
      expect(c.totalPoin, 30);
      expect(c.pelanggaran.map((p) => p.nama), ['Berkelahi / mengganggu teman', 'Terlambat masuk kelas']);
      expect(c.pelanggaran.first.poin, 25);

      final catatan = Catatan.fromModel(c);
      expect(catatan.jenisPerilaku, JenisPerilaku.skors);
      expect(catatan.copyWith(jumlahBalasan: 2).pelanggaran, hasLength(2));

      final akademik = CatatanModel.fromJson(_catatanJson(kategori: 'Akademik'));
      expect(akademik.jenisPerilaku, isNull);
      expect(akademik.pelanggaran, isEmpty);
    });

    test('label badge sesuai format', () {
      expect(labelPerilaku(JenisPerilaku.baik, 0), 'Perilaku: Baik');
      expect(labelPerilaku(JenisPerilaku.skors, 30), 'Perilaku: Skors - Total 30 Poin');
    });

    test('ViolationTypeModel.fromJson', () {
      final v = ViolationTypeModel.fromJson(
          {'id': '3', 'name': 'Tidak mengerjakan tugas', 'score_points': '5', 'description': ''});
      expect(v.id, 3);
      expect(v.scorePoints, 5);
      expect(v.description, isNull);
    });
  });

  group('Form tambah catatan: Perilaku -> Baik/Skors -> pelanggaran', () {
    const siswa = Siswa(idSiswa: 3, nama: 'Budi Santoso', kelas: '7A');

    late List<Map<String, Object?>> terkirim;
    late int jumlahMuat;

    Future<ApiResponse<CatatanModel>> kirimBerhasil({
      required int idSiswa,
      required String isi,
      String? kategori,
      DateTime? tanggal,
      String? lampiranNama,
      String? lampiranUkuran,
      String? behaviorType,
      List<int>? violationIds,
    }) async {
      terkirim.add({'kategori': kategori, 'behaviorType': behaviorType, 'violationIds': violationIds});
      return ApiResponse(
        success: true,
        message: 'Catatan untuk Budi Santoso berhasil disimpan',
        statusCode: 201,
        data: CatatanModel.fromJson(_jsonSkors),
      );
    }

    Future<ApiResponse<List<ViolationTypeModel>>> muatBerhasil() async {
      jumlahMuat++;
      return const ApiResponse(success: true, message: 'ok', statusCode: 200, data: _master);
    }

    setUp(() {
      terkirim = [];
      jumlahMuat = 0;
    });

    Future<void> buka(WidgetTester tester, {KirimCatatan? kirim, MuatJenisPelanggaran? muat}) async {
      await _layarTinggi(tester);
      await tester.pumpWidget(MaterialApp(
        home: Scaffold(
          body: Builder(
            builder: (context) => TextButton(
              onPressed: () => Navigator.of(context).push(MaterialPageRoute<bool>(
                builder: (_) => TambahCatatanPage(
                  siswa: siswa,
                  kirim: kirim ?? kirimBerhasil,
                  muatPelanggaran: muat ?? muatBerhasil,
                ),
              )),
              child: const Text('buka'),
            ),
          ),
        ),
      ));
      await tester.tap(find.text('buka'));
      await tester.pumpAndSettle();
    }

    Future<void> ketuk(WidgetTester tester, String key) async {
      await tester.tap(find.byKey(Key(key)));
      await tester.pumpAndSettle();
    }

    VoidCallback? tombolSimpan(WidgetTester tester) => tester
        .widget<ElevatedButton>(find.descendant(of: find.byType(TombolUtama), matching: find.byType(ElevatedButton)))
        .onPressed;

    String totalPoin(WidgetTester tester) => tester.widget<Text>(find.byKey(const Key('total-poin'))).data!;

    bool dicentang(WidgetTester tester, int id) =>
        tester.widget<CheckboxListTile>(find.byKey(Key('pelanggaran-$id'))).value!;

    testWidgets('Level 2 hanya untuk Perilaku, Level 3 hanya untuk Skors; total poin real-time', (tester) async {
      await buka(tester);

      expect(find.byKey(const Key('perilaku-baik')), findsNothing);
      expect(tombolSimpan(tester), isNotNull);

      await ketuk(tester, 'kategori-Perilaku');
      expect(find.byKey(const Key('perilaku-baik')), findsOneWidget);
      expect(find.byKey(const Key('perilaku-skors')), findsOneWidget);
      expect(find.byKey(const Key('seksi-pelanggaran')), findsNothing);
      expect(jumlahMuat, 0, reason: 'master pelanggaran baru dimuat saat Skors dipilih');
      expect(tombolSimpan(tester), isNull, reason: 'sub-kategori belum dipilih');

      await ketuk(tester, 'perilaku-skors');
      expect(jumlahMuat, 1);
      expect(find.byKey(const Key('seksi-pelanggaran')), findsOneWidget);
      expect(find.text('+5 Poin'), findsOneWidget);
      expect(find.text('+25 Poin'), findsOneWidget);
      expect(find.text('Terlibat perkelahian.'), findsOneWidget);
      expect(totalPoin(tester), '0 Poin');
      expect(find.text('Centang minimal satu pelanggaran untuk menyimpan catatan Skors.'), findsOneWidget);
      expect(tombolSimpan(tester), isNull, reason: 'Skors tanpa pelanggaran tidak bisa disimpan');

      await ketuk(tester, 'pelanggaran-1');
      await ketuk(tester, 'pelanggaran-7');
      expect(totalPoin(tester), '30 Poin');
      expect(find.text('2 dipilih'), findsOneWidget);
      expect(tombolSimpan(tester), isNotNull);

      await ketuk(tester, 'pelanggaran-1');
      expect(totalPoin(tester), '25 Poin');
      expect(dicentang(tester, 1), isFalse);
      expect(dicentang(tester, 7), isTrue);
    });

    testWidgets('Skors tanpa pelanggaran: tombol nonaktif dan tidak ada request', (tester) async {
      await buka(tester);
      await ketuk(tester, 'kategori-Perilaku');
      await ketuk(tester, 'perilaku-skors');
      await tester.enterText(find.byKey(const Key('isi-catatan')), 'Budi terlambat.');
      await tester.pump();

      await tester.tap(find.text('Simpan Catatan'));
      await tester.pumpAndSettle();

      expect(terkirim, isEmpty);
      expect(find.byType(TambahCatatanPage), findsOneWidget);
    });

    testWidgets('menyimpan Skors mengirim behavior_type & violation_ids sesuai urutan centang', (tester) async {
      await buka(tester);
      await ketuk(tester, 'kategori-Perilaku');
      await ketuk(tester, 'perilaku-skors');
      await ketuk(tester, 'pelanggaran-8');
      await ketuk(tester, 'pelanggaran-1');
      await tester.enterText(find.byKey(const Key('isi-catatan')), 'Budi mencoret meja dan terlambat.');
      await ketuk(tester, 'kategori-Perilaku'); // memilih kategori yang sama tidak mereset

      await tester.tap(find.text('Simpan Catatan'));
      await tester.pumpAndSettle();

      expect(terkirim.single, {'kategori': 'Perilaku', 'behaviorType': 'skors', 'violationIds': [8, 1]});
      expect(find.byType(TambahCatatanPage), findsNothing);
    });

    testWidgets('berpindah kategori mereset pilihan sehingga tidak ada state tertinggal yang terkirim', (tester) async {
      await buka(tester);
      await ketuk(tester, 'kategori-Perilaku');
      await ketuk(tester, 'perilaku-skors');
      await ketuk(tester, 'pelanggaran-7');
      expect(totalPoin(tester), '25 Poin');

      await ketuk(tester, 'kategori-Akademik');
      expect(find.byKey(const Key('perilaku-skors')), findsNothing);
      expect(find.byKey(const Key('seksi-pelanggaran')), findsNothing);

      // Kembali ke Perilaku: sub-kategori & centang mulai dari kosong
      await ketuk(tester, 'kategori-Perilaku');
      expect(find.byKey(const Key('seksi-pelanggaran')), findsNothing);
      expect(find.text('Pilih sub-kategori perilaku: Baik atau Skors.'), findsOneWidget);
      await ketuk(tester, 'perilaku-skors');
      expect(totalPoin(tester), '0 Poin');
      expect(dicentang(tester, 7), isFalse);
      expect(jumlahMuat, 1, reason: 'master pelanggaran tidak dimuat ulang');

      // Skors -> Baik juga membuang centang
      await ketuk(tester, 'pelanggaran-1');
      await ketuk(tester, 'perilaku-baik');
      expect(find.byKey(const Key('seksi-pelanggaran')), findsNothing);

      await tester.enterText(find.byKey(const Key('isi-catatan')), 'Budi membantu merapikan kelas.');
      await tester.tap(find.text('Simpan Catatan'));
      await tester.pumpAndSettle();
      expect(terkirim.single, {'kategori': 'Perilaku', 'behaviorType': 'baik', 'violationIds': <int>[]});

      // Kategori lain: tanpa behavior_type sama sekali
      terkirim.clear();
      await buka(tester);
      await ketuk(tester, 'kategori-Perilaku');
      await ketuk(tester, 'perilaku-skors');
      await ketuk(tester, 'pelanggaran-1');
      await ketuk(tester, 'kategori-Kesehatan');
      await tester.enterText(find.byKey(const Key('isi-catatan')), 'Budi demam.');
      await tester.tap(find.text('Simpan Catatan'));
      await tester.pumpAndSettle();
      expect(terkirim.single, {'kategori': 'Kesehatan', 'behaviorType': null, 'violationIds': <int>[]});
    });

    testWidgets('gagal memuat master pelanggaran menampilkan Coba Lagi', (tester) async {
      var panggilan = 0;
      await buka(tester, muat: () async {
        panggilan++;
        if (panggilan == 1) {
          return const ApiResponse(success: false, message: 'Tidak dapat terhubung ke server.', statusCode: 0);
        }
        return const ApiResponse(success: true, message: 'ok', statusCode: 200, data: _master);
      });
      await ketuk(tester, 'kategori-Perilaku');
      await ketuk(tester, 'perilaku-skors');

      expect(find.text('Daftar pelanggaran gagal dimuat. Tidak dapat terhubung ke server.'), findsOneWidget);
      expect(tombolSimpan(tester), isNull);

      await ketuk(tester, 'muat-ulang-pelanggaran');
      expect(find.byKey(const Key('pelanggaran-1')), findsOneWidget);
      expect(panggilan, 2);
    });

    testWidgets('error validasi server untuk pelanggaran tampil di seksi pelanggaran', (tester) async {
      await buka(tester, kirim: ({
        required idSiswa,
        required isi,
        kategori,
        tanggal,
        lampiranNama,
        lampiranUkuran,
        behaviorType,
        violationIds,
      }) async =>
          const ApiResponse(
            success: false,
            message: 'Jenis pelanggaran yang dipilih tidak valid.',
            statusCode: 422,
            errors: {
              'violation_ids.0': ['Jenis pelanggaran yang dipilih tidak valid.'],
            },
          ));
      await ketuk(tester, 'kategori-Perilaku');
      await ketuk(tester, 'perilaku-skors');
      await ketuk(tester, 'pelanggaran-1');
      await tester.enterText(find.byKey(const Key('isi-catatan')), 'Budi terlambat.');
      await tester.tap(find.text('Simpan Catatan'));
      await tester.pumpAndSettle();

      expect(find.byType(TambahCatatanPage), findsOneWidget);
      expect(find.text('Jenis pelanggaran yang dipilih tidak valid.'), findsOneWidget);
      expect(find.text('Catatan gagal disimpan. Jenis pelanggaran yang dipilih tidak valid.'), findsOneWidget);

      // Mengubah centang menghapus pesan error lama
      await ketuk(tester, 'pelanggaran-7');
      expect(find.text('Jenis pelanggaran yang dipilih tidak valid.'), findsNothing);
    });
  });

  group('Tampilan status perilaku pada riwayat & detail', () {
    testWidgets('kartu riwayat Skors menampilkan badge total poin dan rincian pelanggaran', (tester) async {
      await tester.pumpWidget(MaterialApp(
        home: Scaffold(body: KartuRiwayatCatatan(catatan: CatatanModel.fromJson(_jsonSkors))),
      ));

      expect(find.text('Perilaku: Skors - Total 30 Poin'), findsOneWidget);
      expect(find.text('Berkelahi / mengganggu teman'), findsOneWidget);
      expect(find.text('+25 Poin'), findsOneWidget);
      expect(find.text('+5 Poin'), findsOneWidget);
    });

    testWidgets('kartu riwayat Baik dan kategori lain', (tester) async {
      await tester.pumpWidget(MaterialApp(
        home: Scaffold(
          body: Column(
            children: [
              KartuRiwayatCatatan(catatan: CatatanModel.fromJson(_catatanJson(behaviorType: 'baik'))),
              KartuRiwayatCatatan(catatan: CatatanModel.fromJson(_catatanJson(kategori: 'Akademik'))),
            ],
          ),
        ),
      ));

      expect(find.text('Perilaku: Baik'), findsOneWidget);
      expect(find.textContaining('Skors'), findsNothing);
      expect(find.textContaining('Poin'), findsNothing);
    });

    testWidgets('detail catatan menampilkan badge dan rincian pelanggaran', (tester) async {
      final model = CatatanModel.fromJson(_jsonSkors);
      await _layarTinggi(tester);
      await tester.pumpWidget(MaterialApp(
        home: DetailCatatanPage(
          catatan: Catatan.fromModel(model),
          muatDetail: (id) async => ApiResponse(success: true, message: 'ok', statusCode: 200, data: model),
        ),
      ));
      await tester.pumpAndSettle();

      expect(find.text('Perilaku: Skors - Total 30 Poin'), findsOneWidget);
      expect(find.text('Rincian Pelanggaran'), findsOneWidget);
      expect(find.text('Terlambat masuk kelas'), findsOneWidget);
      expect(find.text('+25 Poin'), findsOneWidget);
    });
  });
}
