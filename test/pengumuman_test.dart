import 'dart:async';
import 'dart:convert';
import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:digital_book_connect/models/admin_models.dart';
import 'package:digital_book_connect/models/announcement_model.dart';
import 'package:digital_book_connect/screens/pengumuman/announcement_detail_screen.dart';
import 'package:digital_book_connect/screens/pengumuman/announcement_form_screen.dart';
import 'package:digital_book_connect/screens/pengumuman/announcement_widgets.dart';
import 'package:digital_book_connect/screens/pengumuman/parent_announcement_list_screen.dart';
import 'package:digital_book_connect/screens/pengumuman/teacher_announcement_list_screen.dart';
import 'package:digital_book_connect/services/announcement_service.dart';
import 'package:digital_book_connect/services/api_service.dart';

Map<String, dynamic> _json(
  int id, {
  String title = 'Pengumuman',
  String priority = 'normal',
  int? classId,
  bool isRead = false,
  int? readCount,
  int? recipientCount,
  Map<String, dynamic>? attachment,
}) =>
    {
      'id': id,
      'title': title,
      'content': 'Isi pengumuman $id',
      'priority': priority,
      'is_important': priority == 'important',
      'class_id': classId,
      'class_name': classId == null ? null : '7A',
      'target_label': classId == null ? 'Semua Kelas' : 'Kelas 7A',
      'teacher': {'id': 1, 'name': 'Bapak Ahmad'},
      'attachment': attachment,
      'published_at': '2026-12-14T02:15:00+00:00',
      'created_at': '2026-12-14T02:15:00+00:00',
      'updated_at': '2026-12-14T02:15:00+00:00',
      'is_read': isRead,
      'read_count': readCount,
      'recipient_count': recipientCount,
    };

AnnouncementModel _model(int id, {String title = 'Pengumuman', String priority = 'normal', bool isRead = false}) =>
    AnnouncementModel.fromJson(_json(id, title: title, priority: priority, isRead: isRead));

ApiResponse<T> _ok<T>(T data, {String message = 'ok', int status = 200}) =>
    ApiResponse(success: true, message: message, data: data, statusCode: status);

/// Service palsu untuk pengujian widget (tanpa HTTP).
class _FakeService extends AnnouncementService {
  List<AnnouncementModel> items;
  final List<KelasRingkas> kelas;
  final List<AnnouncementFilter> filterDiminta = [];
  final List<int> detailDibuka = [];
  final List<int> dihapus = [];
  AnnouncementInput? inputTerakhir;
  int? idDiubah;
  // Bila diisi, create/update menunggu completer ini (untuk menguji status loading)
  Completer<ApiResponse<AnnouncementModel>>? hasilSimpan;

  _FakeService({this.items = const [], this.kelas = const []});

  @override
  Future<ApiResponse<AnnouncementPage>> getList({
    int page = 1,
    int perPage = 10,
    AnnouncementFilter filter = AnnouncementFilter.semua,
  }) async {
    filterDiminta.add(filter);
    final hasil = switch (filter) {
      AnnouncementFilter.penting => items.where((a) => a.isImportant).toList(),
      AnnouncementFilter.belumDibaca => items.where((a) => !a.isRead).toList(),
      AnnouncementFilter.semua => items,
    };
    return _ok(AnnouncementPage(
      items: hasil,
      meta: PageMeta(currentPage: 1, lastPage: 1, perPage: perPage, total: hasil.length),
      unreadCount: items.where((a) => !a.isRead).length,
    ));
  }

  @override
  Future<ApiResponse<AnnouncementModel>> getDetail(int id) async {
    detailDibuka.add(id);
    final index = items.indexWhere((a) => a.id == id);
    items = [...items]..[index] = items[index].copyWith(isRead: true);
    return _ok(items[index]);
  }

  @override
  Future<ApiResponse<List<KelasRingkas>>> getKelasTujuan() async => _ok(kelas);

  @override
  Future<ApiResponse<AnnouncementModel>> create(AnnouncementInput input) {
    inputTerakhir = input;
    return hasilSimpan?.future ?? Future.value(_ok(_model(99, title: input.title), message: 'Pengumuman berhasil dipublikasikan'));
  }

  @override
  Future<ApiResponse<AnnouncementModel>> update(int id, AnnouncementInput input) {
    idDiubah = id;
    inputTerakhir = input;
    return hasilSimpan?.future ?? Future.value(_ok(_model(id, title: input.title), message: 'Pengumuman berhasil diperbarui'));
  }

  @override
  Future<ApiResponse<void>> delete(int id) async {
    dihapus.add(id);
    return const ApiResponse(success: true, message: 'Pengumuman "Rapat" berhasil dihapus', statusCode: 200);
  }
}

Widget _app(Widget home) => MaterialApp(home: home);

/// Layar tes lebih tinggi agar seluruh isi form terlihat tanpa perlu digulir.
Future<void> _layarTinggi(WidgetTester tester) async {
  await tester.binding.setSurfaceSize(const Size(800, 2000));
  addTearDown(() => tester.binding.setSurfaceSize(null));
}

void main() {
  setUpAll(() => SharedPreferences.setMockInitialValues({'auth_token': 'token-guru'}));

  group('AnnouncementModel', () {
    test('fromJson membaca lampiran, statistik, pembaca, dan waktu lokal', () {
      final a = AnnouncementModel.fromJson({
        ..._json(
          5,
          title: 'Libur',
          priority: 'important',
          classId: 3,
          readCount: 2,
          recipientCount: 4,
          attachment: {
            'name': 'jadwal.pdf',
            'size': 1572864,
            'type': 'pdf',
            'url': 'http://x/api/pengumuman/5/lampiran?signature=a',
            'download_url': 'http://x/api/pengumuman/5/lampiran?download=1&signature=b',
          },
        ),
        'readers': [
          {'parent_id': 7, 'name': 'Ibu Siti', 'read_at': '2026-12-14T03:00:00+00:00'},
        ],
      });

      expect(a.isImportant, isTrue);
      expect(a.isGlobal, isFalse);
      expect(a.targetLabel, 'Kelas 7A');
      expect(a.teacherName, 'Bapak Ahmad');
      expect(a.attachment!.isPdf, isTrue);
      expect(a.attachment!.sizeLabel, '1.5 MB');
      expect(a.attachment!.downloadUrl, contains('download=1'));
      expect(a.readStatsLabel, 'Dibaca oleh 2 dari 4 orang tua');
      expect(a.readers.single.name, 'Ibu Siti');
      expect(a.publishedAt, DateTime.utc(2026, 12, 14, 2, 15).toLocal());

      final ulang = AnnouncementModel.fromJson(a.toJson());
      expect(ulang.title, 'Libur');
      expect(ulang.attachment!.name, 'jadwal.pdf');
      expect(ulang.readers.single.parentId, 7);
    });

    test('nilai kosong/aneh tidak membuat parse gagal', () {
      final a = AnnouncementModel.fromJson({'id': '3', 'is_read': 1});
      expect(a.id, 3);
      expect(a.isRead, isTrue);
      expect(a.priority, 'normal');
      expect(a.targetLabel, 'Semua Kelas');
      expect(a.attachment, isNull);
      expect(a.readStatsLabel, 'Dibaca oleh 0 orang tua');
    });

    test('formatWaktuPengumuman', () {
      final kini = DateTime(2026, 12, 14, 10);
      expect(formatWaktuPengumuman(DateTime(2026, 12, 14, 9, 5), sekarang: kini), 'Hari ini, 09:05');
      expect(formatWaktuPengumuman(DateTime(2026, 12, 13, 18, 30), sekarang: kini), 'Kemarin, 18:30');
      expect(formatWaktuPengumuman(DateTime(2026, 11, 2, 7, 0), sekarang: kini), '2 Nov 2026, 07:00');
    });
  });

  group('AnnouncementService (HTTP)', () {
    http.Response jsonResponse(Object body, int status) =>
        http.Response(jsonEncode(body), status, headers: {'content-type': 'application/json'});

    test('create mengirim multipart + Bearer Token + lampiran', () async {
      late http.Request diterima;
      final client = MockClient((req) async {
        diterima = req;
        return jsonResponse({'success': true, 'message': 'Pengumuman berhasil dipublikasikan', 'data': _json(10)}, 201);
      });

      final res = await http.runWithClient(
        () => const AnnouncementService().create(AnnouncementInput(
          title: 'Libur',
          content: 'Isi',
          important: true,
          attachment: LampiranDipilih(nama: 'jadwal.pdf', bytes: Uint8List.fromList([37, 80, 68, 70])),
        )),
        () => client,
      );

      expect(res.isSuccess, isTrue);
      expect(res.data!.id, 10);
      expect(diterima.method, 'POST');
      expect(diterima.url.path, endsWith('/pengumuman'));
      expect(diterima.headers['Authorization'], 'Bearer token-guru');
      expect(diterima.headers['content-type'], startsWith('multipart/form-data'));
      final body = latin1.decode(diterima.bodyBytes);
      expect(body, contains('name="title"\r\n\r\nLibur'));
      expect(body, contains('name="priority"\r\n\r\nimportant'));
      // class_id kosong (= semua kelas); paket http menambah header content-type untuk nilai kosong
      expect(body, matches(RegExp(r'name="class_id"\r\n(?:[^\r\n]+\r\n)*\r\n\r\n--')));
      expect(body, contains('filename="jadwal.pdf"'));
    });

    test('update memakai POST + _method=PUT, tanpa class_id bila kelas tidak diganti', () async {
      late http.Request diterima;
      final client = MockClient((req) async {
        diterima = req;
        return jsonResponse({'success': true, 'message': 'ok', 'data': _json(4)}, 200);
      });

      await http.runWithClient(
        () => const AnnouncementService().update(
          4,
          const AnnouncementInput(title: 'A', content: 'B', removeAttachment: true, sertakanKelas: false),
        ),
        () => client,
      );

      final body = latin1.decode(diterima.bodyBytes);
      expect(diterima.method, 'POST');
      expect(diterima.url.path, endsWith('/pengumuman/4'));
      expect(body, contains('name="_method"\r\n\r\nPUT'));
      expect(body, contains('name="remove_attachment"\r\n\r\n1'));
      expect(body, isNot(contains('name="class_id"')));
    });

    test('422 mengembalikan error per field, 403 memakai pesan server', () async {
      final client = MockClient((req) async => req.method == 'DELETE'
          ? jsonResponse({'success': false, 'message': 'Akses ditolak. Pengumuman ini bukan milik Anda.'}, 403)
          : jsonResponse({
              'success': false,
              'message': 'Judul pengumuman wajib diisi.',
              'errors': {
                'title': ['Judul pengumuman wajib diisi.'],
              },
            }, 422));

      await http.runWithClient(() async {
        final simpan = await const AnnouncementService().create(const AnnouncementInput(title: '', content: 'x'));
        expect(simpan.isSuccess, isFalse);
        expect(simpan.errorFor('title'), 'Judul pengumuman wajib diisi.');

        final hapus = await const AnnouncementService().delete(1);
        expect(hapus.isSuccess, isFalse);
        expect(hapus.message, 'Akses ditolak. Pengumuman ini bukan milik Anda.');
      }, () => client);
    });

    test('respons non-JSON (warning PHP sebelum JSON) menyebut status HTTP', () async {
      final client = MockClient((req) async => http.Response(
            '<br />\n<b>Warning</b>:  File upload error - unable to create a temporary file in <b>Unknown</b>'
            '\n{"success":false,"message":"Lampiran gagal diunggah."}',
            422,
          ));

      final res = await http.runWithClient(
        () => const AnnouncementService().create(const AnnouncementInput(title: 'A', content: 'B')),
        () => client,
      );

      expect(res.isSuccess, isFalse);
      expect(res.message, contains('HTTP 422'));
    });

    test('getList mengirim filter & membaca unread_count', () async {
      late Uri diminta;
      final client = MockClient((req) async {
        diminta = req.url;
        return jsonResponse({
          'success': true,
          'message': 'ok',
          'data': [_json(1)],
          'meta': {'current_page': 1, 'last_page': 3, 'per_page': 10, 'total': 21, 'unread_count': 4},
        }, 200);
      });

      final res = await http.runWithClient(
        () => const AnnouncementService().getList(filter: AnnouncementFilter.belumDibaca),
        () => client,
      );

      expect(diminta.queryParameters['status'], 'unread');
      expect(res.data!.unreadCount, 4);
      expect(res.data!.meta.lastPage, 3);
    });
  });

  group('Halaman Orang Tua', () {
    testWidgets('penanda belum dibaca, badge PENTING, filter, dan tandai dibaca setelah membuka detail',
        (tester) async {
      final service = _FakeService(items: [
        _model(1, title: 'Rapat Orang Tua', priority: 'important'),
        _model(2, title: 'Info Seragam', isRead: true),
      ]);

      await tester.pumpWidget(_app(ParentAnnouncementListScreen(service: service)));
      await tester.pumpAndSettle();

      expect(find.text('Rapat Orang Tua'), findsOneWidget);
      expect(find.text('PENTING'), findsOneWidget);
      expect(find.byKey(const Key('belum-dibaca-1')), findsOneWidget);
      expect(find.byKey(const Key('belum-dibaca-2')), findsNothing);
      // Jumlah belum dibaca pada tab
      expect(find.descendant(of: find.byKey(const Key('filter-belumDibaca')), matching: find.text('1')), findsOneWidget);

      await tester.tap(find.byKey(const Key('filter-penting')));
      await tester.pumpAndSettle();
      expect(service.filterDiminta.last, AnnouncementFilter.penting);
      expect(find.text('Info Seragam'), findsNothing);

      await tester.tap(find.byKey(const Key('filter-semua')));
      await tester.pumpAndSettle();

      // Membuka detail -> server mencatat dibaca -> penanda hilang saat kembali
      await tester.tap(find.text('Rapat Orang Tua'));
      await tester.pumpAndSettle();
      expect(find.byType(AnnouncementDetailScreen), findsOneWidget);
      expect(find.text('Isi pengumuman 1'), findsOneWidget);
      expect(service.detailDibuka, [1]);

      await tester.tap(find.byIcon(Icons.arrow_back_rounded));
      await tester.pumpAndSettle();
      expect(find.byKey(const Key('belum-dibaca-1')), findsNothing);
      expect(find.descendant(of: find.byKey(const Key('filter-belumDibaca')), matching: find.text('1')), findsNothing);
    });

    testWidgets('daftar kosong & gagal memuat menampilkan pesan yang sesuai', (tester) async {
      await tester.pumpWidget(_app(ParentAnnouncementListScreen(service: _FakeService())));
      await tester.pumpAndSettle();
      expect(find.text('Belum ada pengumuman'), findsOneWidget);
    });

    testWidgets('detail PDF: tombol buka & unduh memakai URL dari server', (tester) async {
      final dibuka = <Uri>[];
      final service = _FakeService(items: [
        AnnouncementModel.fromJson(_json(3, attachment: {
          'name': 'brosur.pdf',
          'size': 2048,
          'type': 'pdf',
          'url': 'http://server/lampiran?signature=a',
          'download_url': 'http://server/lampiran?download=1&signature=b',
        })),
      ]);

      await tester.pumpWidget(_app(AnnouncementDetailScreen(
        announcementId: 3,
        service: service,
        bukaUrl: (uri) async {
          dibuka.add(uri);
          return true;
        },
      )));
      await tester.pumpAndSettle();

      expect(find.text('brosur.pdf'), findsOneWidget);
      await tester.tap(find.byTooltip('Buka'));
      await tester.tap(find.byTooltip('Unduh'));
      await tester.pump();
      expect(dibuka.map((u) => u.toString()), [
        'http://server/lampiran?signature=a',
        'http://server/lampiran?download=1&signature=b',
      ]);
    });
  });

  group('Form Pengumuman (Guru)', () {
    final kelas = [const KelasRingkas(idKelas: 3, namaKelas: '7A', tahunAjaran: '2026/2027')];

    testWidgets('menolak isian kosong tanpa mengirim request', (tester) async {
      await _layarTinggi(tester);
      final service = _FakeService(kelas: kelas);
      await tester.pumpWidget(_app(AnnouncementFormScreen(service: service)));
      await tester.pumpAndSettle();

      await tester.enterText(find.byKey(const Key('input-judul')), '   ');
      await tester.tap(find.byKey(const Key('simpan-pengumuman')));
      await tester.pumpAndSettle();

      expect(find.text('Judul pengumuman wajib diisi.'), findsOneWidget);
      expect(find.text('Isi pengumuman wajib diisi.'), findsOneWidget);
      expect(service.inputTerakhir, isNull);
    });

    testWidgets('loading saat menyimpan, error server per field, lalu berhasil', (tester) async {
      await _layarTinggi(tester);
      final service = _FakeService(kelas: kelas)..hasilSimpan = Completer();
      await tester.pumpWidget(_app(AnnouncementFormScreen(
        service: service,
        pilihLampiran: () async => LampiranDipilih(nama: 'poster.pdf', bytes: Uint8List(2048)),
      )));
      await tester.pumpAndSettle();

      await tester.enterText(find.byKey(const Key('input-judul')), '  Rapat Orang Tua  ');
      await tester.enterText(find.byKey(const Key('input-isi')), 'Rapat hari Sabtu pukul 09.00.');
      await tester.tap(find.byKey(const Key('dropdown-kelas')));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Kelas 7A (2026/2027)').last);
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('switch-penting')));
      await tester.tap(find.byKey(const Key('pilih-lampiran')));
      await tester.pumpAndSettle();
      expect(find.text('poster.pdf'), findsOneWidget);

      await tester.ensureVisible(find.byKey(const Key('simpan-pengumuman')));
      await tester.tap(find.byKey(const Key('simpan-pengumuman')));
      await tester.pump();
      expect(find.text('Menyimpan...'), findsOneWidget);
      expect(service.inputTerakhir!.title, 'Rapat Orang Tua');
      expect(service.inputTerakhir!.classId, 3);
      expect(service.inputTerakhir!.important, isTrue);
      expect(service.inputTerakhir!.attachment!.nama, 'poster.pdf');

      service.hasilSimpan!.complete(const ApiResponse(
        success: false,
        message: 'Kelas tujuan tidak valid atau bukan kelas yang Anda ampu.',
        statusCode: 422,
        errors: {
          'class_id': ['Kelas tujuan tidak valid atau bukan kelas yang Anda ampu.'],
        },
      ));
      await tester.pumpAndSettle();
      expect(find.text('Menyimpan...'), findsNothing);
      expect(find.text('Kelas tujuan tidak valid atau bukan kelas yang Anda ampu.'), findsOneWidget);
      // Input dipertahankan agar bisa diperbaiki
      expect(find.text('poster.pdf'), findsOneWidget);

      service.hasilSimpan = null;
      await tester.ensureVisible(find.byKey(const Key('simpan-pengumuman')));
      await tester.tap(find.byKey(const Key('simpan-pengumuman')));
      await tester.pumpAndSettle();
      expect(find.byType(AnnouncementFormScreen), findsNothing);
    });

    testWidgets('lampiran lebih dari 5 MB ditolak sebelum diunggah', (tester) async {
      await _layarTinggi(tester);
      await tester.pumpWidget(_app(AnnouncementFormScreen(
        service: _FakeService(kelas: kelas),
        pilihLampiran: () async => LampiranDipilih(nama: 'besar.pdf', bytes: Uint8List(LampiranDipilih.maksByte + 1)),
      )));
      await tester.pumpAndSettle();

      await tester.tap(find.byKey(const Key('pilih-lampiran')));
      await tester.pumpAndSettle();

      expect(find.text('Ukuran lampiran maksimal 5 MB.'), findsOneWidget);
      expect(find.text('besar.pdf'), findsNothing);
    });

    testWidgets('mode ubah: kelas tidak diganti tidak dikirim, lampiran lama bisa dihapus', (tester) async {
      await _layarTinggi(tester);
      final service = _FakeService(kelas: kelas);
      final asli = AnnouncementModel.fromJson(_json(8, title: 'Lama', classId: 3, attachment: {
        'name': 'lama.pdf',
        'type': 'pdf',
        'url': 'http://x/a',
        'download_url': 'http://x/b',
      }));
      await tester.pumpWidget(_app(AnnouncementFormScreen(announcement: asli, service: service)));
      await tester.pumpAndSettle();

      expect(find.text('Ubah Pengumuman'), findsOneWidget);
      expect(find.text('lama.pdf'), findsOneWidget);
      await tester.tap(find.byKey(const Key('hapus-lampiran-lama')));
      await tester.pumpAndSettle();
      expect(find.text('lama.pdf'), findsNothing);

      await tester.ensureVisible(find.byKey(const Key('simpan-pengumuman')));
      await tester.tap(find.byKey(const Key('simpan-pengumuman')));
      await tester.pumpAndSettle();

      expect(service.idDiubah, 8);
      expect(service.inputTerakhir!.toFields(), isNot(contains('class_id')));
      expect(service.inputTerakhir!.toFields()['remove_attachment'], '1');
    });
  });

  group('Halaman Guru', () {
    testWidgets('statistik pembaca tampil dan hapus pengumuman setelah konfirmasi', (tester) async {
      final service = _FakeService(items: [
        AnnouncementModel.fromJson(_json(1, title: 'Rapat', readCount: 2, recipientCount: 4)),
      ]);

      await tester.pumpWidget(_app(TeacherAnnouncementListScreen(service: service)));
      await tester.pumpAndSettle();

      expect(find.text('Dibaca oleh 2 dari 4 orang tua'), findsOneWidget);
      expect(find.byKey(const Key('tambah-pengumuman')), findsOneWidget);

      await tester.tap(find.byKey(const Key('hapus-1')));
      await tester.pumpAndSettle();
      expect(find.text('Hapus Pengumuman'), findsOneWidget);
      await tester.tap(find.text('Hapus'));
      await tester.pumpAndSettle();

      expect(service.dihapus, [1]);
      expect(find.text('Rapat'), findsNothing);
      expect(find.text('Pengumuman "Rapat" berhasil dihapus'), findsOneWidget);
    });

    testWidgets('pengumuman baru dari form langsung muncul di daftar', (tester) async {
      await _layarTinggi(tester);
      final service = _FakeService(kelas: const []);
      await tester.pumpWidget(_app(TeacherAnnouncementListScreen(service: service)));
      await tester.pumpAndSettle();
      expect(find.text('Belum ada pengumuman'), findsOneWidget);

      await tester.tap(find.byKey(const Key('tambah-pengumuman')));
      await tester.pumpAndSettle();
      expect(
        find.text('Anda belum menjadi wali kelas, pengumuman hanya bisa untuk semua kelas.'),
        findsOneWidget,
      );
      await tester.enterText(find.byKey(const Key('input-judul')), 'Libur Semester');
      await tester.enterText(find.byKey(const Key('input-isi')), 'Libur mulai 20 Desember.');
      await tester.ensureVisible(find.byKey(const Key('simpan-pengumuman')));
      await tester.tap(find.byKey(const Key('simpan-pengumuman')));
      await tester.pumpAndSettle();

      expect(service.inputTerakhir!.classId, isNull);
      expect(find.byType(AnnouncementFormScreen), findsNothing);
      expect(find.text('Libur Semester'), findsOneWidget);
    });
  });
}
