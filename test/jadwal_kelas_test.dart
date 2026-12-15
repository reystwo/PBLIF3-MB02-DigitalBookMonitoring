import 'dart:convert';
import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:digital_book_connect/models/kelas_model.dart';
import 'package:digital_book_connect/models/orang_tua_models.dart';
import 'package:digital_book_connect/screens/guru/guru_main_page.dart';
import 'package:digital_book_connect/screens/kelas/class_detail_screen.dart';
import 'package:digital_book_connect/screens/orang_tua/profil_anak_page.dart';
import 'package:digital_book_connect/services/api_service.dart';
import 'package:digital_book_connect/services/kelas_service.dart';
import 'package:digital_book_connect/widgets/jadwal_pelajaran_card.dart';
import 'package:digital_book_connect/widgets/pratinjau_gambar_page.dart';

const _urlJadwal = 'http://127.0.0.1:8000/api/classes/1/schedule-image/abc123.png';

// PNG 1x1 yang valid
final _png = Uint8List.fromList(base64Decode(
    'iVBORw0KGgoAAAANSUhEUgAAAAEAAAABCAYAAAAfFcSJAAAADUlEQVR42mNk+M9QDwADhgGAWjR9awAAAABJRU5ErkJggg=='));

Map<String, dynamic> _kelasJson({String? jadwal, bool bisaUbah = true, bool denganSiswa = true}) => {
      'id_kelas': 1,
      'nama_kelas': '7A',
      'tingkat': '7',
      'tahun_ajaran': '2026/2027',
      'wali_kelas': 'Bapak Ahmad',
      'total_siswa': 2,
      'schedule_image_url': jadwal,
      'can_update_schedule': bisaUbah,
      if (denganSiswa)
        'siswa': [
          {'id_siswa': 1, 'nis': '1001', 'nama': 'Ahmad Rizki', 'perempuan': false, 'jumlah_catatan': 2},
          {'id_siswa': 2, 'nis': '1002', 'nama': 'Aisyah Putri', 'perempuan': true, 'jumlah_catatan': 0},
        ],
    };

ApiResponse<KelasDetail> _ok(Map<String, dynamic> json, {String message = 'ok'}) =>
    ApiResponse(success: true, message: message, statusCode: 200, data: KelasDetail.fromJson(json));

class _FakeKelasService extends KelasService {
  ApiResponse<KelasDetail> detail;
  final ApiResponse<KelasDetail> Function(GambarJadwal gambar)? hasilUnggah;
  int jumlahUnggah = 0;
  GambarJadwal? terakhirDiunggah;

  _FakeKelasService({required this.detail, this.hasilUnggah});

  @override
  Future<ApiResponse<KelasDetail>> getDetail(int idKelas) async => detail;

  @override
  Future<ApiResponse<KelasDetail>> unggahJadwal(int idKelas, GambarJadwal gambar) async {
    jumlahUnggah++;
    terakhirDiunggah = gambar;
    return hasilUnggah!(gambar);
  }
}

Future<void> _layarTinggi(WidgetTester tester) async {
  await tester.binding.setSurfaceSize(const Size(800, 2000));
  addTearDown(() => tester.binding.setSurfaceSize(null));
}

void main() {
  setUp(() => SharedPreferences.setMockInitialValues({'auth_token': 'token-guru'}));

  group('Model jadwal kelas', () {
    test('KelasDetail.fromJson membaca jadwal, hak ubah, dan siswa', () {
      final k = KelasDetail.fromJson(_kelasJson(jadwal: _urlJadwal));
      expect(k.labelKelas, 'Kelas 7A');
      expect(k.punyaJadwal, isTrue);
      expect(k.scheduleImageUrl, _urlJadwal);
      expect(k.canUpdateSchedule, isTrue);
      expect(k.siswa.map((s) => s.nama), ['Ahmad Rizki', 'Aisyah Putri']);

      final tanpa = KelasDetail.fromJson(_kelasJson(jadwal: '', bisaUbah: false, denganSiswa: false));
      expect(tanpa.punyaJadwal, isFalse);
      expect(tanpa.canUpdateSchedule, isFalse);
      expect(tanpa.siswa, isEmpty);
    });

    test('GambarJadwal mendeteksi format dari isi file dan membatasi 5 MB', () {
      expect(GambarJadwal.deteksiFormat(_png), 'png');
      expect(GambarJadwal.deteksiFormat([0xFF, 0xD8, 0xFF, 0xE0]), 'jpg');
      expect(GambarJadwal.deteksiFormat(utf8.encode('GIF89a')), isNull);
      expect(GambarJadwal.validasi(_png).namaFile, 'jadwal-pelajaran.png');

      expect(
        () => GambarJadwal.validasi(Uint8List.fromList(utf8.encode('%PDF-1.4'))),
        throwsA(isA<GambarDitolak>().having((e) => e.pesan, 'pesan', 'Gambar jadwal harus berformat JPG atau PNG.')),
      );
      final besar = Uint8List(GambarJadwal.maksByte + 1)..setAll(0, [0xFF, 0xD8, 0xFF]);
      expect(
        () => GambarJadwal.validasi(besar),
        throwsA(isA<GambarDitolak>().having((e) => e.pesan, 'pesan', 'Ukuran gambar jadwal maksimal 5 MB.')),
      );
    });

    test('AnakOrangTua membaca schedule_image_url', () {
      final anak = AnakOrangTua.fromJson({'id_siswa': 1, 'nama': 'Ahmad Rizki', 'kelas': '7A', 'schedule_image_url': _urlJadwal});
      expect(anak.scheduleImageUrl, _urlJadwal);
      expect(AnakOrangTua.fromJson({'id_siswa': 1, 'nama': 'A'}).scheduleImageUrl, isNull);
    });
  });

  group('KelasService (HTTP)', () {
    http.Response jsonResponse(Object body, int status) =>
        http.Response(jsonEncode(body), status, headers: {'content-type': 'application/json'});

    test('unggahJadwal mengirim multipart schedule_image + Bearer Token', () async {
      late http.Request diterima;
      final client = MockClient((req) async {
        diterima = req;
        return jsonResponse({
          'success': true,
          'message': 'Jadwal pelajaran kelas 7A berhasil diperbarui',
          'data': _kelasJson(jadwal: _urlJadwal),
        }, 200);
      });

      final res = await http.runWithClient(
        () => const KelasService().unggahJadwal(1, GambarJadwal.validasi(_png)),
        () => client,
      );

      expect(res.isSuccess, isTrue);
      expect(res.message, 'Jadwal pelajaran kelas 7A berhasil diperbarui');
      expect(res.data!.scheduleImageUrl, _urlJadwal);
      expect(diterima.method, 'POST');
      expect(diterima.url.path, endsWith('/classes/1/schedule-image'));
      expect(diterima.headers['Authorization'], 'Bearer token-guru');
      expect(diterima.headers['content-type'], startsWith('multipart/form-data'));
      expect(latin1.decode(diterima.bodyBytes), contains('name="schedule_image"; filename="jadwal-pelajaran.png"'));
    });

    test('pesan server dipakai untuk 403/422, 413 diberi pesan yang jelas', () async {
      Future<ApiResponse<KelasDetail>> dengan(int status, Map<String, dynamic> body) => http.runWithClient(
            () => const KelasService().unggahJadwal(1, GambarJadwal.validasi(_png)),
            () => MockClient((_) async => jsonResponse(body, status)),
          );

      final ditolak = await dengan(403, {
        'success': false,
        'message': 'Akses ditolak. Hanya wali kelas 7A yang dapat mengubah jadwal pelajaran.',
      });
      expect(ditolak.isSuccess, isFalse);
      expect(ditolak.message, 'Akses ditolak. Hanya wali kelas 7A yang dapat mengubah jadwal pelajaran.');

      final invalid = await dengan(422, {
        'success': false,
        'message': 'Gambar jadwal harus berformat JPG atau PNG.',
        'errors': {
          'schedule_image': ['Gambar jadwal harus berformat JPG atau PNG.'],
        },
      });
      expect(invalid.errorFor('schedule_image'), 'Gambar jadwal harus berformat JPG atau PNG.');

      final besar = await http.runWithClient(
        () => const KelasService().unggahJadwal(1, GambarJadwal.validasi(_png)),
        () => MockClient((_) async => http.Response('', 413)),
      );
      expect(besar.message, 'Ukuran gambar jadwal terlalu besar untuk server.');
    });
  });

  group('ClassDetailScreen (Guru)', () {
    Future<void> buka(WidgetTester tester, _FakeKelasService service, {PilihGambarJadwal? pilih}) async {
      await _layarTinggi(tester);
      await tester.pumpWidget(MaterialApp(
        // Key unik: setiap buka() memulai state baru walau dipanggil dua kali dalam satu test
        home: ClassDetailScreen(key: UniqueKey(), idKelas: 1, namaKelas: '7A', service: service, pilihGambar: pilih),
      ));
      await tester.pumpAndSettle();
    }

    testWidgets('tanpa jadwal: placeholder + tombol unggah di paling atas; unggah berhasil menampilkan gambar',
        (tester) async {
      final service = _FakeKelasService(
        detail: _ok(_kelasJson()),
        hasilUnggah: (_) => _ok(_kelasJson(jadwal: _urlJadwal), message: 'Jadwal pelajaran kelas 7A berhasil diperbarui'),
      );
      var dipilih = 0;
      await buka(tester, service, pilih: (_) async {
        dipilih++;
        return GambarJadwal.validasi(_png);
      });

      expect(find.text('Jadwal Pelajaran Kelas 7A'), findsOneWidget);
      expect(find.text('Jadwal pelajaran belum diunggah'), findsOneWidget);
      expect(find.byKey(const Key('unggah-jadwal')), findsOneWidget);
      expect(find.text('Unggah Gambar Jadwal Pelajaran'), findsOneWidget);
      // Jadwal berada di atas daftar siswa
      expect(
        tester.getTopLeft(find.byType(JadwalPelajaranCard)).dy,
        lessThan(tester.getTopLeft(find.text('Daftar Siswa')).dy),
      );
      expect(find.text('Ahmad Rizki'), findsOneWidget);

      await tester.tap(find.byKey(const Key('unggah-jadwal')));
      await tester.pumpAndSettle();

      expect(dipilih, 1);
      expect(service.jumlahUnggah, 1);
      expect(service.terakhirDiunggah!.format, 'png');
      expect(find.text('Jadwal pelajaran kelas 7A berhasil diperbarui'), findsOneWidget);
      expect(find.byKey(const Key('gambar-jadwal')), findsOneWidget);
      expect(find.byKey(const Key('ganti-jadwal')), findsOneWidget);
      expect(find.text('Jadwal pelajaran belum diunggah'), findsNothing);
    });

    testWidgets('mengganti jadwal meminta konfirmasi; Batal tidak mengunggah', (tester) async {
      final service = _FakeKelasService(
        detail: _ok(_kelasJson(jadwal: _urlJadwal)),
        hasilUnggah: (_) => _ok(_kelasJson(jadwal: '$_urlJadwal?v=2'), message: 'Jadwal pelajaran kelas 7A berhasil diperbarui'),
      );
      await buka(tester, service, pilih: (_) async => GambarJadwal.validasi(_png));

      await tester.tap(find.byKey(const Key('ganti-jadwal')));
      await tester.pumpAndSettle();
      expect(find.text('Ganti jadwal pelajaran?'), findsOneWidget);
      await tester.tap(find.text('Batal'));
      await tester.pumpAndSettle();
      expect(service.jumlahUnggah, 0);

      await tester.tap(find.byKey(const Key('ganti-jadwal')));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('konfirmasi-ganti-jadwal')));
      await tester.pumpAndSettle();
      expect(service.jumlahUnggah, 1);
      expect(find.text('Jadwal pelajaran kelas 7A berhasil diperbarui'), findsOneWidget);
    });

    testWidgets('gambar ditolak di aplikasi tidak diunggah dan menampilkan pesan', (tester) async {
      final service = _FakeKelasService(detail: _ok(_kelasJson()), hasilUnggah: (_) => _ok(_kelasJson()));
      await buka(tester, service, pilih: (_) async => throw const GambarDitolak('Ukuran gambar jadwal maksimal 5 MB.'));

      await tester.tap(find.byKey(const Key('unggah-jadwal')));
      await tester.pumpAndSettle();

      expect(service.jumlahUnggah, 0);
      expect(find.text('Ukuran gambar jadwal maksimal 5 MB.'), findsOneWidget);
    });

    testWidgets('pemilihan dibatalkan tidak melakukan apa pun', (tester) async {
      final service = _FakeKelasService(detail: _ok(_kelasJson()), hasilUnggah: (_) => _ok(_kelasJson()));
      await buka(tester, service, pilih: (_) async => null);

      await tester.tap(find.byKey(const Key('unggah-jadwal')));
      await tester.pumpAndSettle();

      expect(service.jumlahUnggah, 0);
      expect(find.byType(SnackBar), findsNothing);
    });

    testWidgets('unggah gagal: snackbar error dan placeholder tetap', (tester) async {
      final service = _FakeKelasService(
        detail: _ok(_kelasJson()),
        hasilUnggah: (_) => const ApiResponse(
          success: false,
          message: 'Gambar jadwal harus berformat JPG atau PNG.',
          statusCode: 422,
        ),
      );
      await buka(tester, service, pilih: (_) async => GambarJadwal.validasi(_png));

      await tester.tap(find.byKey(const Key('unggah-jadwal')));
      await tester.pumpAndSettle();

      expect(find.text('Jadwal gagal diunggah. Gambar jadwal harus berformat JPG atau PNG.'), findsOneWidget);
      expect(find.text('Jadwal pelajaran belum diunggah'), findsOneWidget);
    });

    testWidgets('bukan wali kelas tidak melihat tombol unggah / ganti', (tester) async {
      await buka(tester, _FakeKelasService(detail: _ok(_kelasJson(bisaUbah: false))));
      expect(find.byKey(const Key('unggah-jadwal')), findsNothing);
      expect(find.text('Jadwal akan tampil di sini setelah wali kelas mengunggahnya.'), findsOneWidget);

      await buka(tester, _FakeKelasService(detail: _ok(_kelasJson(jadwal: _urlJadwal, bisaUbah: false))));
      expect(find.byKey(const Key('gambar-jadwal')), findsOneWidget);
      expect(find.byKey(const Key('ganti-jadwal')), findsNothing);
    });

    testWidgets('ketuk gambar membuka layar penuh yang dapat di-zoom', (tester) async {
      await buka(tester, _FakeKelasService(detail: _ok(_kelasJson(jadwal: _urlJadwal))));

      // Ketuk sudut kiri atas (bebas dari tombol "Ganti Jadwal" & label petunjuk)
      await tester.tapAt(tester.getTopLeft(find.byKey(const Key('gambar-jadwal'))) + const Offset(24, 24));
      await tester.pumpAndSettle();

      expect(find.byType(PratinjauGambarPage), findsOneWidget);
      expect(find.byType(InteractiveViewer), findsOneWidget);
      expect(find.text('Jadwal Pelajaran Kelas 7A'), findsOneWidget);
    });

    testWidgets('gagal memuat detail kelas menampilkan pesan & Coba Lagi', (tester) async {
      final service = _FakeKelasService(
        detail: const ApiResponse(success: false, message: 'Akses ditolak. Anda bukan wali kelas ini.', statusCode: 403),
      );
      await buka(tester, service);

      expect(find.text('Gagal memuat data kelas'), findsOneWidget);
      expect(find.text('Akses ditolak. Anda bukan wali kelas ini.'), findsOneWidget);

      service.detail = _ok(_kelasJson());
      await tester.tap(find.text('Coba Lagi'));
      await tester.pumpAndSettle();
      expect(find.text('Jadwal Pelajaran Kelas 7A'), findsOneWidget);
    });
  });

  testWidgets('kartu kelas di dashboard guru membuka detail kelas', (tester) async {
    final client = MockClient((req) async {
      final path = req.url.path;
      final body = path.endsWith('/dashboard')
          ? {
              'success': true,
              'message': 'ok',
              'data': {
                'role': 'guru',
                'kelas_wali': {'id_kelas': 1, 'nama_kelas': '7A', 'tingkat': '7', 'tahun_ajaran': '2026/2027'},
                'catatan_terbaru': [],
              },
            }
          : path.endsWith('/classes/1')
              ? {'success': true, 'message': 'ok', 'data': _kelasJson(jadwal: _urlJadwal)}
              : {'success': true, 'message': 'ok', 'data': []};
      return http.Response(jsonEncode(body), 200, headers: {'content-type': 'application/json'});
    });

    await http.runWithClient(() async {
      await _layarTinggi(tester);
      await tester.pumpWidget(const MaterialApp(home: GuruMainPage()));
      await tester.pumpAndSettle();

      expect(find.text('Kelas 7A'), findsOneWidget);
      await tester.tap(find.byKey(const Key('kartu-kelas-wali')));
      await tester.pumpAndSettle();

      expect(find.byType(ClassDetailScreen), findsOneWidget);
      expect(find.text('Jadwal Pelajaran Kelas 7A'), findsOneWidget);
      expect(find.byKey(const Key('ganti-jadwal')), findsOneWidget);
    }, () => client);
  });

  group('Profil Anak (Orang Tua)', () {
    testWidgets('menampilkan jadwal kelas anak tanpa tombol unggah / ganti', (tester) async {
      await _layarTinggi(tester);
      await tester.pumpWidget(MaterialApp(
        home: ProfilAnakPage(
          muat: () async => const ApiResponse(
            success: true,
            message: 'ok',
            statusCode: 200,
            data: [
              AnakOrangTua(
                idSiswa: 1,
                nis: '1001',
                nama: 'Ahmad Rizki',
                jenisKelamin: 'L',
                perempuan: false,
                kelas: '7A',
                scheduleImageUrl: _urlJadwal,
              ),
              AnakOrangTua(idSiswa: 4, nis: '1004', nama: 'Citra Lestari', jenisKelamin: 'P', perempuan: true, kelas: '7B'),
            ],
          ),
        ),
      ));
      await tester.pumpAndSettle();

      expect(find.byKey(const Key('jadwal-anak-1')), findsOneWidget);
      expect(find.byKey(const Key('jadwal-anak-4')), findsOneWidget);
      expect(find.byKey(const Key('gambar-jadwal')), findsOneWidget);
      expect(find.text('Jadwal akan tampil di sini setelah wali kelas mengunggahnya.'), findsOneWidget);
      expect(find.byKey(const Key('ganti-jadwal')), findsNothing);
      expect(find.byKey(const Key('unggah-jadwal')), findsNothing);
    });
  });
}
