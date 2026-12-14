// =============================================================
// MODEL PENGUMUMAN - hasil parse respons /api/pengumuman
// =============================================================
import 'dart:typed_data';

import 'package:digital_book_connect/models/admin_models.dart';

int _int(dynamic v, [int bawaan = 0]) => v is int ? v : int.tryParse(v?.toString() ?? '') ?? bawaan;
int? _intAtauNull(dynamic v) => v == null ? null : int.tryParse(v.toString());
String _str(dynamic v) => v?.toString() ?? '';
bool _bool(dynamic v) => v == true || v == 1 || v == '1' || v == 'true';

// Server mengirim ISO-8601 (UTC); ditampilkan dalam waktu lokal perangkat
DateTime? _tanggal(dynamic v) => v == null ? null : DateTime.tryParse(v.toString())?.toLocal();

/// Prioritas pengumuman (nilai sama dengan backend).
class AnnouncementPriority {
  static const normal = 'normal';
  static const important = 'important';
}

/// Lampiran pengumuman. [url] & [downloadUrl] adalah URL bertanda tangan berjangka
/// dari server, sehingga bisa dibuka tanpa Bearer Token (Image.network / browser).
class AnnouncementAttachment {
  final String name;
  final int? size;
  final String type; // 'image' | 'pdf' | 'file'
  final String url;
  final String downloadUrl;

  const AnnouncementAttachment({
    required this.name,
    this.size,
    required this.type,
    required this.url,
    required this.downloadUrl,
  });

  bool get isImage => type == 'image';
  bool get isPdf => type == 'pdf';
  String get sizeLabel => size == null ? '' : formatUkuranBerkas(size!);

  factory AnnouncementAttachment.fromJson(Map<String, dynamic> json) => AnnouncementAttachment(
        name: _str(json['name']),
        size: _intAtauNull(json['size']),
        type: _str(json['type']).isEmpty ? 'file' : _str(json['type']),
        url: _str(json['url']),
        downloadUrl: _str(json['download_url']).isEmpty ? _str(json['url']) : _str(json['download_url']),
      );

  Map<String, dynamic> toJson() => {
        'name': name,
        'size': size,
        'type': type,
        'url': url,
        'download_url': downloadUrl,
      };
}

/// Orang tua yang sudah membaca (hanya dikirim ke Guru pembuat).
class AnnouncementReader {
  final int parentId;
  final String name;
  final DateTime? readAt;

  const AnnouncementReader({required this.parentId, required this.name, this.readAt});

  factory AnnouncementReader.fromJson(Map<String, dynamic> json) => AnnouncementReader(
        parentId: _int(json['parent_id']),
        name: _str(json['name']),
        readAt: _tanggal(json['read_at']),
      );

  Map<String, dynamic> toJson() => {
        'parent_id': parentId,
        'name': name,
        'read_at': readAt?.toUtc().toIso8601String(),
      };
}

class AnnouncementModel {
  final int id;
  final String title;
  final String content;
  final String priority;
  final int? classId; // null = semua kelas
  final String? className;
  final String targetLabel;
  final int teacherId;
  final String teacherName;
  final AnnouncementAttachment? attachment;
  final DateTime? publishedAt;
  final DateTime? createdAt;
  final DateTime? updatedAt;
  // Khusus Orang Tua
  final bool isRead;
  final DateTime? readAt;
  // Khusus Guru pembuat
  final int? readCount;
  final int? recipientCount;
  final List<AnnouncementReader> readers;

  const AnnouncementModel({
    required this.id,
    required this.title,
    required this.content,
    this.priority = AnnouncementPriority.normal,
    this.classId,
    this.className,
    this.targetLabel = 'Semua Kelas',
    this.teacherId = 0,
    this.teacherName = '',
    this.attachment,
    this.publishedAt,
    this.createdAt,
    this.updatedAt,
    this.isRead = false,
    this.readAt,
    this.readCount,
    this.recipientCount,
    this.readers = const [],
  });

  bool get isImportant => priority == AnnouncementPriority.important;
  bool get isGlobal => classId == null;
  bool get hasAttachment => attachment != null;

  /// Dianggap diedit bila diubah lebih dari 1 menit setelah dibuat.
  bool get isEdited =>
      createdAt != null && updatedAt != null && updatedAt!.difference(createdAt!).inSeconds > 60;

  /// "Dibaca oleh X orang tua" / "Dibaca oleh X dari Y orang tua".
  String get readStatsLabel {
    final dibaca = readCount ?? 0;
    final sasaran = recipientCount;
    return sasaran == null || sasaran <= 0
        ? 'Dibaca oleh $dibaca orang tua'
        : 'Dibaca oleh $dibaca dari $sasaran orang tua';
  }

  factory AnnouncementModel.fromJson(Map<String, dynamic> json) {
    final teacher = json['teacher'] is Map<String, dynamic> ? json['teacher'] as Map<String, dynamic> : const {};
    final lampiran = json['attachment'];
    final readers = json['readers'];
    return AnnouncementModel(
      id: _int(json['id']),
      title: _str(json['title']),
      content: _str(json['content']),
      priority: _str(json['priority']).isEmpty ? AnnouncementPriority.normal : _str(json['priority']),
      classId: _intAtauNull(json['class_id']),
      className: json['class_name']?.toString(),
      targetLabel: _str(json['target_label']).isEmpty ? 'Semua Kelas' : _str(json['target_label']),
      teacherId: _int(teacher['id']),
      teacherName: _str(teacher['name']),
      attachment: lampiran is Map<String, dynamic> ? AnnouncementAttachment.fromJson(lampiran) : null,
      publishedAt: _tanggal(json['published_at']),
      createdAt: _tanggal(json['created_at']),
      updatedAt: _tanggal(json['updated_at']),
      isRead: _bool(json['is_read']),
      readAt: _tanggal(json['read_at']),
      readCount: _intAtauNull(json['read_count']),
      recipientCount: _intAtauNull(json['recipient_count']),
      readers: readers is List
          ? readers.whereType<Map<String, dynamic>>().map(AnnouncementReader.fromJson).toList()
          : const [],
    );
  }

  Map<String, dynamic> toJson() => {
        'id': id,
        'title': title,
        'content': content,
        'priority': priority,
        'is_important': isImportant,
        'class_id': classId,
        'class_name': className,
        'target_label': targetLabel,
        'teacher': {'id': teacherId, 'name': teacherName},
        'attachment': attachment?.toJson(),
        'published_at': publishedAt?.toUtc().toIso8601String(),
        'created_at': createdAt?.toUtc().toIso8601String(),
        'updated_at': updatedAt?.toUtc().toIso8601String(),
        'is_read': isRead,
        'read_at': readAt?.toUtc().toIso8601String(),
        'read_count': readCount,
        'recipient_count': recipientCount,
        'readers': readers.map((r) => r.toJson()).toList(),
      };

  AnnouncementModel copyWith({bool? isRead, DateTime? readAt}) => AnnouncementModel(
        id: id,
        title: title,
        content: content,
        priority: priority,
        classId: classId,
        className: className,
        targetLabel: targetLabel,
        teacherId: teacherId,
        teacherName: teacherName,
        attachment: attachment,
        publishedAt: publishedAt,
        createdAt: createdAt,
        updatedAt: updatedAt,
        isRead: isRead ?? this.isRead,
        readAt: readAt ?? this.readAt,
        readCount: readCount,
        recipientCount: recipientCount,
        readers: readers,
      );
}

/// Satu halaman daftar pengumuman (+ jumlah belum dibaca untuk Orang Tua).
class AnnouncementPage {
  final List<AnnouncementModel> items;
  final PageMeta meta;
  final int unreadCount;

  const AnnouncementPage({required this.items, required this.meta, this.unreadCount = 0});
}

/// File lampiran yang dipilih dari perangkat (belum diunggah).
class LampiranDipilih {
  // Sama dengan batas backend (Announcement::MAKS_LAMPIRAN_KB = 5 MB)
  static const maksByte = 5 * 1024 * 1024;
  static const ekstensiDiizinkan = ['jpg', 'jpeg', 'png', 'pdf'];

  final String nama;
  final Uint8List bytes;

  const LampiranDipilih({required this.nama, required this.bytes});

  int get ukuran => bytes.length;
  String get ekstensi => nama.contains('.') ? nama.split('.').last.toLowerCase() : '';
  bool get isImage => const ['jpg', 'jpeg', 'png'].contains(ekstensi);
  String get ukuranLabel => formatUkuranBerkas(ukuran);
}

/// Data form tambah/ubah pengumuman yang dikirim ke server.
class AnnouncementInput {
  final String title;
  final String content;
  final int? classId; // null = semua kelas
  final bool important;
  final LampiranDipilih? attachment;
  final bool removeAttachment;
  // false = class_id tidak dikirim (saat mengubah tanpa mengganti kelas tujuan)
  final bool sertakanKelas;

  const AnnouncementInput({
    required this.title,
    required this.content,
    this.classId,
    this.important = false,
    this.attachment,
    this.removeAttachment = false,
    this.sertakanKelas = true,
  });

  /// Field multipart. String kosong pada class_id = semua kelas.
  Map<String, String> toFields() => {
        'title': title,
        'content': content,
        if (sertakanKelas) 'class_id': classId?.toString() ?? '',
        'priority': important ? AnnouncementPriority.important : AnnouncementPriority.normal,
        if (removeAttachment && attachment == null) 'remove_attachment': '1',
      };
}

String formatUkuranBerkas(int byte) {
  if (byte >= 1024 * 1024) return '${(byte / (1024 * 1024)).toStringAsFixed(1)} MB';
  if (byte >= 1024) return '${(byte / 1024).toStringAsFixed(0)} KB';
  return '$byte B';
}
