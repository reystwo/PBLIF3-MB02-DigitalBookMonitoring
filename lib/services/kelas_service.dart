import 'package:digital_book_connect/models/kelas_model.dart';
import 'package:digital_book_connect/services/api_service.dart';

/// Service layer endpoint /api/classes. Hak akses (wali kelas / orang tua
/// siswa di kelas tersebut) ditegakkan backend dari akun login.
///
/// Dibuat sebagai kelas (bukan static) agar mudah diganti saat pengujian.
class KelasService {
  const KelasService();

  static const _endpoint = '/classes';

  /// Detail kelas + URL jadwal pelajaran (+ daftar siswa khusus wali kelas).
  Future<ApiResponse<KelasDetail>> getDetail(int idKelas) async =>
      _satu(await ApiService.get('$_endpoint/$idKelas'));

  /// Unggah / ganti gambar jadwal pelajaran (khusus wali kelas).
  Future<ApiResponse<KelasDetail>> unggahJadwal(int idKelas, GambarJadwal gambar) async => _satu(
        await ApiService.multipart(
          '$_endpoint/$idKelas/schedule-image',
          files: [BerkasUnggah(field: 'schedule_image', namaFile: gambar.namaFile, bytes: gambar.bytes)],
        ),
      );

  ApiResponse<KelasDetail> _satu(ApiResponse<dynamic> res) {
    if (res.success && res.data is Map<String, dynamic>) {
      return ApiResponse(
        success: true,
        message: res.message,
        statusCode: res.statusCode,
        data: KelasDetail.fromJson(res.data as Map<String, dynamic>),
      );
    }
    return ApiResponse(
      success: false,
      message: res.success
          ? 'Format respons server tidak sesuai.'
          : pesanGagalRamah(res, terlaluBesar: 'Ukuran gambar jadwal terlalu besar untuk server.'),
      statusCode: res.statusCode,
      errors: res.errors,
    );
  }
}
