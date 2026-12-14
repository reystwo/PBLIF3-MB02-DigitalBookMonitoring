import 'package:digital_book_connect/models/admin_models.dart';
import 'package:digital_book_connect/models/announcement_model.dart';
import 'package:digital_book_connect/services/api_service.dart';

/// Filter daftar pengumuman (tab di halaman Orang Tua).
enum AnnouncementFilter { semua, penting, belumDibaca }

/// Service layer endpoint /api/pengumuman. Bearer Token ditambahkan oleh
/// [ApiService]; cakupan data (milik guru / kelas anak) ditentukan backend
/// dari akun login, sehingga aplikasi tidak pernah mengirim id guru/orang tua.
///
/// Dibuat sebagai kelas (bukan static) agar mudah diganti saat pengujian.
class AnnouncementService {
  const AnnouncementService();

  static const _endpoint = '/pengumuman';

  /// Daftar pengumuman. Guru: miliknya; Orang Tua: global + kelas anaknya.
  Future<ApiResponse<AnnouncementPage>> getList({
    int page = 1,
    int perPage = 10,
    AnnouncementFilter filter = AnnouncementFilter.semua,
  }) async {
    final res = await ApiService.get(_endpoint, queryParams: {
      'page': '$page',
      'per_page': '$perPage',
      if (filter == AnnouncementFilter.penting) 'priority': AnnouncementPriority.important,
      if (filter == AnnouncementFilter.belumDibaca) 'status': 'unread',
    });

    if (res.success && res.data is List) {
      final meta = res.meta ?? const {};
      return ApiResponse(
        success: true,
        message: res.message,
        statusCode: res.statusCode,
        data: AnnouncementPage(
          items: (res.data as List).whereType<Map<String, dynamic>>().map(AnnouncementModel.fromJson).toList(),
          meta: PageMeta.fromJson(meta),
          unreadCount: int.tryParse(meta['unread_count']?.toString() ?? '') ?? 0,
        ),
      );
    }
    return _gagal(res);
  }

  /// Detail pengumuman. Bila dibuka Orang Tua, server mencatatnya sebagai sudah dibaca.
  Future<ApiResponse<AnnouncementModel>> getDetail(int id) async => _satu(await ApiService.get('$_endpoint/$id'));

  /// Kelas yang boleh dituju Guru (kelas yang ia ampu).
  Future<ApiResponse<List<KelasRingkas>>> getKelasTujuan() async {
    final res = await ApiService.get('$_endpoint/kelas');
    if (res.success && res.data is List) {
      return ApiResponse(
        success: true,
        message: res.message,
        statusCode: res.statusCode,
        data: (res.data as List).whereType<Map<String, dynamic>>().map(KelasRingkas.fromJson).toList(),
      );
    }
    return _gagal(res);
  }

  Future<ApiResponse<AnnouncementModel>> create(AnnouncementInput input) async => _satu(
        await ApiService.multipart(_endpoint, fields: input.toFields(), files: _berkas(input)),
      );

  /// Dikirim sebagai POST + _method=PUT karena body multipart tidak dibaca PHP pada PUT.
  Future<ApiResponse<AnnouncementModel>> update(int id, AnnouncementInput input) async => _satu(
        await ApiService.multipart(
          '$_endpoint/$id',
          fields: {'_method': 'PUT', ...input.toFields()},
          files: _berkas(input),
        ),
      );

  Future<ApiResponse<void>> delete(int id) async {
    final res = await ApiService.delete('$_endpoint/$id');
    return ApiResponse(success: res.success, message: res.message, statusCode: res.statusCode);
  }

  List<BerkasUnggah> _berkas(AnnouncementInput input) => [
        if (input.attachment != null)
          BerkasUnggah(field: 'attachment', namaFile: input.attachment!.nama, bytes: input.attachment!.bytes),
      ];

  ApiResponse<AnnouncementModel> _satu(ApiResponse<dynamic> res) {
    if (res.success && res.data is Map<String, dynamic>) {
      return ApiResponse(
        success: true,
        message: res.message,
        statusCode: res.statusCode,
        data: AnnouncementModel.fromJson(res.data as Map<String, dynamic>),
      );
    }
    return _gagal(res);
  }

  ApiResponse<T> _gagal<T>(ApiResponse<dynamic> res) => ApiResponse<T>(
        success: false,
        message: res.success ? 'Format respons server tidak sesuai.' : _pesanGagal(res),
        statusCode: res.statusCode,
        errors: res.errors,
      );

  /// Pesan yang ramah untuk status umum; pesan server dipakai bila ada.
  String _pesanGagal(ApiResponse<dynamic> res) {
    final adaPesanServer = res.message.isNotEmpty && res.message != 'Terjadi kesalahan';
    switch (res.statusCode) {
      case 401:
        return 'Sesi Anda berakhir. Silakan masuk kembali.';
      case 413:
        return 'Ukuran lampiran terlalu besar untuk server.';
      case 403:
      case 404:
      case 422:
        return adaPesanServer ? res.message : 'Permintaan tidak dapat diproses.';
      default:
        if (res.statusCode >= 500) return 'Terjadi kesalahan di server. Silakan coba lagi.';
        return adaPesanServer ? res.message : 'Terjadi kesalahan. Silakan coba lagi.';
    }
  }
}
