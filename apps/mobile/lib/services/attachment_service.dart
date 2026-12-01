import 'dart:convert';
import 'dart:io';
import 'package:flutter/foundation.dart';
import 'package:file_picker/file_picker.dart';
import 'package:image_picker/image_picker.dart';
import 'package:path_provider/path_provider.dart';
import 'package:open_filex/open_filex.dart';
import 'package:http/http.dart' as http;
import '../config/app_env.dart';
import '../models/attachment_item.dart';

typedef FileOpener = Future<bool> Function(String filePath);

/// Service for picking, uploading, caching, and opening attachments.
class AttachmentService {
  final ImagePicker _imagePicker;
  final FileOpener? _customFileOpener;

  AttachmentService({
    ImagePicker? imagePicker,
    FileOpener? customFileOpener,
  })  : _imagePicker = imagePicker ?? ImagePicker(),
        _customFileOpener = customFileOpener;

  /// Picks arbitrary files (PDFs, documents, archives, etc.)
  Future<List<AttachmentItem>> pickFiles({bool allowMultiple = true}) async {
    try {
      final result = await FilePicker.platform.pickFiles(
        allowMultiple: allowMultiple,
        type: FileType.any,
        withData: kIsWeb,
      );

      if (result == null || result.files.isEmpty) {
        return [];
      }

      return result.files.map((file) {
        return AttachmentItem(
          id: '${DateTime.now().millisecondsSinceEpoch}_${file.name}',
          name: file.name,
          sizeBytes: file.size,
          path: file.path,
          mimeType: file.extension != null ? 'application/${file.extension}' : null,
          uploadProgress: 1.0,
        );
      }).toList();
    } catch (e) {
      debugPrint('Error picking files: $e');
      return [];
    }
  }

  /// Picks a photo from camera or gallery
  Future<AttachmentItem?> pickImage({required ImageSource source}) async {
    try {
      final picked = await _imagePicker.pickImage(
        source: source,
        imageQuality: 85,
      );

      if (picked == null) return null;

      final bytes = await picked.readAsBytes();
      final name = picked.name.isNotEmpty ? picked.name : 'photo_${DateTime.now().millisecondsSinceEpoch}.jpg';

      return AttachmentItem(
        id: '${DateTime.now().millisecondsSinceEpoch}_$name',
        name: name,
        sizeBytes: bytes.length,
        path: picked.path,
        mimeType: 'image/jpeg',
        uploadProgress: 1.0,
      );
    } catch (e) {
      debugPrint('Error picking image: $e');
      return null;
    }
  }

  /// Simulates or executes an upload progress animation/callback
  Stream<double> uploadStream(AttachmentItem item) async* {
    const steps = 10;
    for (int i = 1; i <= steps; i++) {
      await Future.delayed(const Duration(milliseconds: 60));
      yield i / steps;
    }
  }

  /// Uploads an attachment to the backend multipart upload endpoint.
  /// Returns an updated [AttachmentItem] with remote `url` on 200/201, or null if offline/unreachable.
  Future<AttachmentItem?> uploadAttachmentMultipart(
    AttachmentItem item, {
    String? uploadUrl,
    String? token,
    Map<String, String>? headers,
    http.Client? client,
    void Function(double progress)? onProgress,
  }) async {
    final targetClient = client ?? http.Client();
    final shouldCloseClient = client == null;
    try {
      final endpoint = uploadUrl ?? '${AppEnv.apiBaseUrl}/api/attachments/upload';
      final request = http.MultipartRequest('POST', Uri.parse(endpoint));
      if (token != null && token.trim().isNotEmpty) {
        request.headers['Authorization'] = 'Bearer ${token.trim()}';
      }
      if (headers != null) {
        request.headers.addAll(headers);
      }
      request.fields['fileName'] = item.name;
      if (item.mimeType != null) {
        request.fields['mimeType'] = item.mimeType!;
      }

      onProgress?.call(0.2);
      if (item.path != null && File(item.path!).existsSync()) {
        request.files.add(
          await http.MultipartFile.fromPath('file', item.path!, filename: item.name),
        );
      } else {
        request.files.add(
          http.MultipartFile.fromBytes('file', const <int>[], filename: item.name),
        );
      }

      onProgress?.call(0.6);
      final streamed = await targetClient
          .send(request)
          .timeout(const Duration(seconds: 10));
      final responseBody = await streamed.stream.bytesToString();

      if (streamed.statusCode == 200 || streamed.statusCode == 201) {
        String? uploadedUrl;
        String? uploadedId;
        try {
          final decoded = jsonDecode(responseBody);
          if (decoded is Map<String, dynamic>) {
            final data = decoded['data'] is Map<String, dynamic>
                ? decoded['data'] as Map<String, dynamic>
                : decoded;
            uploadedUrl = data['url']?.toString();
            uploadedId = data['id']?.toString();
          }
        } catch (_) {}
        onProgress?.call(1.0);
        return item.copyWith(
          id: uploadedId ?? item.id,
          url: uploadedUrl ?? item.url,
          isUploading: false,
          uploadProgress: 1.0,
          hasError: false,
        );
      }
      return null;
    } catch (e) {
      debugPrint('Multipart upload unavailable: $e');
      return null;
    } finally {
      if (shouldCloseClient) {
        targetClient.close();
      }
    }
  }

  /// Downloads an attachment and saves it into local cache directory
  Future<String?> downloadAndCacheAttachment({
    required String url,
    required String fileName,
    Function(double progress)? onProgress,
  }) async {
    try {
      final tempDir = await getTemporaryDirectory();
      final cacheDir = Directory('${tempDir.path}/eazzio_attachments');
      if (!await cacheDir.exists()) {
        await cacheDir.create(recursive: true);
      }

      final safeFileName = fileName.replaceAll(RegExp(r'[^\w\.\-]'), '_');
      final localFile = File('${cacheDir.path}/$safeFileName');

      // If already cached, return immediately
      if (await localFile.exists()) {
        onProgress?.call(1.0);
        return localFile.path;
      }

      // If url is a local file path or bare showcase filename
      if (!url.startsWith('http://') && !url.startsWith('https://')) {
        final existing = File(url);
        if (await existing.exists()) {
          onProgress?.call(1.0);
          return existing.path;
        }
        // Showcase / placeholder attachment without remote URL: materialize a preview file cleanly
        if (!url.contains('://')) {
          await localFile.writeAsString(
            'Eazzio Mail Attachment Preview\nFile: $fileName\nStatus: Offline / Showcase Preview\n',
          );
          onProgress?.call(1.0);
          return localFile.path;
        }
        return null;
      }

      final client = http.Client();
      try {
        final request = http.Request('GET', Uri.parse(url));
        final response = await client.send(request);

        if (response.statusCode != 200) {
          return null;
        }

        final contentLength = response.contentLength ?? 0;
        int downloaded = 0;
        final sink = localFile.openWrite();

        try {
          await for (final chunk in response.stream) {
            sink.add(chunk);
            downloaded += chunk.length;
            if (contentLength > 0 && onProgress != null) {
              onProgress(downloaded / contentLength);
            }
          }
          await sink.flush();
        } finally {
          await sink.close();
        }
        onProgress?.call(1.0);

        return localFile.path;
      } finally {
        client.close();
      }
    } catch (e) {
      debugPrint('Error downloading attachment: $e');
      return null;
    }
  }

  /// Opens the attachment file using the system viewer (open_filex)
  Future<bool> openAttachment(String filePath) async {
    if (_customFileOpener != null) {
      return await _customFileOpener!(filePath);
    }

    try {
      final result = await OpenFilex.open(filePath);
      return result.type == ResultType.done;
    } catch (e) {
      debugPrint('Error opening file: $e');
      return false;
    }
  }
}
