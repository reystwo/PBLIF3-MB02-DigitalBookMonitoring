import 'package:digital_book_connect/models/perilaku_model.dart';
import 'package:digital_book_connect/services/api_service.dart';

/// Master jenis pelanggaran (GET /api/violation-types) untuk form catatan Skors.
class ViolationTypeService {
  const ViolationTypeService();

  Future<ApiResponse<List<ViolationTypeModel>>> getAll() async {
    final res = await ApiService.get('/violation-types');
    if (res.success && res.data is List) {
      return ApiResponse(
        success: true,
        message: res.message,
        statusCode: res.statusCode,
        data: (res.data as List).whereType<Map<String, dynamic>>().map(ViolationTypeModel.fromJson).toList(),
      );
    }
    return ApiResponse(
      success: false,
      message: res.success ? 'Format respons server tidak sesuai.' : pesanGagalRamah(res),
      statusCode: res.statusCode,
    );
  }
}
