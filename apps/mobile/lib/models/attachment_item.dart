import 'package:flutter/material.dart';

/// Represents an email attachment in Composer or Message Viewer
class AttachmentItem {
  final String id;
  final String name;
  final int sizeBytes;
  final String? path;
  final String? url;
  final String? mimeType;
  double uploadProgress; // 0.0 to 1.0
  bool isUploading;
  bool hasError;

  AttachmentItem({
    required this.id,
    required this.name,
    required this.sizeBytes,
    this.path,
    this.url,
    this.mimeType,
    this.uploadProgress = 1.0,
    this.isUploading = false,
    this.hasError = false,
  });

  AttachmentItem copyWith({
    String? id,
    String? name,
    int? sizeBytes,
    String? path,
    String? url,
    String? mimeType,
    double? uploadProgress,
    bool? isUploading,
    bool? hasError,
  }) {
    return AttachmentItem(
      id: id ?? this.id,
      name: name ?? this.name,
      sizeBytes: sizeBytes ?? this.sizeBytes,
      path: path ?? this.path,
      url: url ?? this.url,
      mimeType: mimeType ?? this.mimeType,
      uploadProgress: uploadProgress ?? this.uploadProgress,
      isUploading: isUploading ?? this.isUploading,
      hasError: hasError ?? this.hasError,
    );
  }

  String get formattedSize {
    if (sizeBytes < 1024) return '$sizeBytes B';
    if (sizeBytes < 1024 * 1024) return '${(sizeBytes / 1024).toStringAsFixed(1)} KB';
    return '${(sizeBytes / (1024 * 1024)).toStringAsFixed(1)} MB';
  }

  IconData get icon {
    final ext = name.split('.').last.toLowerCase();
    switch (ext) {
      case 'pdf':
        return Icons.picture_as_pdf;
      case 'png':
      case 'jpg':
      case 'jpeg':
      case 'gif':
      case 'webp':
      case 'svg':
        return Icons.image;
      case 'doc':
      case 'docx':
      case 'txt':
      case 'rtf':
      case 'md':
        return Icons.description;
      case 'xls':
      case 'xlsx':
      case 'csv':
        return Icons.table_chart;
      case 'zip':
      case 'rar':
      case '7z':
      case 'tar':
      case 'gz':
        return Icons.folder_zip;
      case 'mp3':
      case 'wav':
      case 'ogg':
      case 'm4a':
        return Icons.audio_file;
      case 'mp4':
      case 'mov':
      case 'avi':
      case 'mkv':
        return Icons.video_file;
      default:
        return Icons.insert_drive_file;
    }
  }

  Color get iconColor {
    final ext = name.split('.').last.toLowerCase();
    switch (ext) {
      case 'pdf':
        return const Color(0xFFEF4444);
      case 'png':
      case 'jpg':
      case 'jpeg':
      case 'gif':
      case 'webp':
        return const Color(0xFF0F766E);
      case 'doc':
      case 'docx':
      case 'txt':
      case 'md':
        return const Color(0xFF2563EB);
      case 'xls':
      case 'xlsx':
      case 'csv':
        return const Color(0xFF16A34A);
      case 'zip':
      case 'rar':
        return const Color(0xFFD97706);
      case 'mp4':
      case 'mov':
        return const Color(0xFF7C3AED);
      default:
        return const Color(0xFF64748B);
    }
  }

  Map<String, dynamic> toJson() {
    return {
      'id': id,
      'name': name,
      'sizeBytes': sizeBytes,
      'path': path,
      'url': url,
      'mimeType': mimeType,
    };
  }

  factory AttachmentItem.fromJson(Map<String, dynamic> json) {
    return AttachmentItem(
      id: json['id'] as String? ?? UniqueKey().toString(),
      name: json['name'] as String? ?? 'attachment',
      sizeBytes: (json['sizeBytes'] as num?)?.toInt() ?? 0,
      path: json['path'] as String?,
      url: json['url'] as String?,
      mimeType: json['mimeType'] as String?,
    );
  }
}
