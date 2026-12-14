import 'package:flutter/foundation.dart';

import 'package:digital_book_connect/models/admin_models.dart';
import 'package:digital_book_connect/models/announcement_model.dart';
import 'package:digital_book_connect/services/announcement_service.dart';
import 'package:digital_book_connect/services/api_service.dart';

/// State daftar pengumuman (dipakai halaman Guru & Orang Tua):
/// memuat halaman pertama, infinite scroll, filter, dan pembaruan lokal
/// setelah tambah/ubah/hapus/baca tanpa perlu memuat ulang seluruh daftar.
class AnnouncementListController extends ChangeNotifier {
  final AnnouncementService _service;
  final int perPage;

  AnnouncementListController({AnnouncementService? service, this.perPage = 10})
      : _service = service ?? const AnnouncementService();

  List<AnnouncementModel> _items = const [];
  PageMeta _meta = const PageMeta();
  AnnouncementFilter _filter = AnnouncementFilter.semua;
  int _unreadCount = 0;
  bool _isLoading = false;
  bool _isLoadingMore = false;
  bool _sudahDimuat = false;
  String? _error;
  String? _errorMuatLagi;
  // Menandai request terbaru agar respons lama (mis. setelah ganti filter) diabaikan
  int _versiRequest = 0;
  bool _disposed = false;

  List<AnnouncementModel> get items => _items;
  AnnouncementFilter get filter => _filter;
  int get unreadCount => _unreadCount;
  int get total => _meta.total;
  bool get isLoading => _isLoading;
  bool get isLoadingMore => _isLoadingMore;
  bool get sudahDimuat => _sudahDimuat;
  String? get error => _error;
  String? get errorMuatLagi => _errorMuatLagi;
  bool get hasMore => _meta.currentPage < _meta.lastPage;

  /// Muat ulang dari halaman pertama.
  Future<void> refresh() async {
    final versi = ++_versiRequest;
    _isLoading = true;
    _isLoadingMore = false;
    _error = null;
    _errorMuatLagi = null;
    _notify();

    final res = await _service.getList(page: 1, perPage: perPage, filter: _filter);
    if (versi != _versiRequest) return;

    _isLoading = false;
    _sudahDimuat = true;
    final data = res.data;
    if (res.isSuccess && data != null) {
      _items = data.items;
      _meta = data.meta;
      _unreadCount = data.unreadCount;
    } else {
      _error = res.message;
    }
    _notify();
  }

  /// Halaman berikutnya (dipanggil saat daftar digulir mendekati bawah).
  Future<void> loadMore() async {
    if (_isLoading || _isLoadingMore || !hasMore) return;
    final versi = _versiRequest;
    _isLoadingMore = true;
    _errorMuatLagi = null;
    _notify();

    final res = await _service.getList(page: _meta.currentPage + 1, perPage: perPage, filter: _filter);
    if (versi != _versiRequest) return;

    _isLoadingMore = false;
    final data = res.data;
    if (res.isSuccess && data != null) {
      // Hindari duplikat bila ada data baru yang menggeser urutan halaman
      final idAda = _items.map((a) => a.id).toSet();
      _items = [..._items, ...data.items.where((a) => !idAda.contains(a.id))];
      _meta = data.meta;
      _unreadCount = data.unreadCount;
    } else {
      _errorMuatLagi = res.message;
    }
    _notify();
  }

  Future<void> setFilter(AnnouncementFilter filter) async {
    if (filter == _filter && _sudahDimuat) return;
    _filter = filter;
    _items = const [];
    _meta = const PageMeta();
    await refresh();
  }

  /// Tandai sudah dibaca setelah detail berhasil dibuka (server sudah mencatatnya).
  void markAsRead(int id) {
    final index = _items.indexWhere((a) => a.id == id);
    if (index == -1) return;
    if (_items[index].isRead) return;

    if (_unreadCount > 0) _unreadCount--;
    if (_filter == AnnouncementFilter.belumDibaca) {
      _items = [..._items]..removeAt(index);
      _meta = _kurangiTotal(_meta);
    } else {
      _items = [..._items]..[index] = _items[index].copyWith(isRead: true, readAt: DateTime.now());
    }
    _notify();
  }

  /// Sisipkan pengumuman baru di atas, atau ganti versi lamanya setelah diedit.
  void upsert(AnnouncementModel announcement) {
    final index = _items.indexWhere((a) => a.id == announcement.id);
    if (index == -1) {
      _items = [announcement, ..._items];
      _meta = PageMeta(
        currentPage: _meta.currentPage,
        lastPage: _meta.lastPage,
        perPage: _meta.perPage,
        total: _meta.total + 1,
      );
    } else {
      _items = [..._items]..[index] = announcement;
    }
    _notify();
  }

  /// Hapus di server lalu buang dari daftar bila berhasil.
  Future<ApiResponse<void>> delete(int id) async {
    final res = await _service.delete(id);
    if (res.isSuccess) {
      _items = _items.where((a) => a.id != id).toList();
      _meta = _kurangiTotal(_meta);
      _notify();
    }
    return res;
  }

  PageMeta _kurangiTotal(PageMeta m) => PageMeta(
        currentPage: m.currentPage,
        lastPage: m.lastPage,
        perPage: m.perPage,
        total: m.total > 0 ? m.total - 1 : 0,
      );

  void _notify() {
    if (!_disposed) notifyListeners();
  }

  @override
  void dispose() {
    _disposed = true;
    super.dispose();
  }
}
