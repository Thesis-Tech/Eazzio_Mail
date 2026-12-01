import 'dart:convert';
import 'package:flutter/foundation.dart';
import 'package:http/http.dart' as http;
import '../config/app_env.dart';
import '../models/thread_model.dart';
import '../models/message_model.dart';

class MailboxService {
  final String baseUrl;
  final String? token;
  final String? userEmail;

  MailboxService({
    String? baseUrl,
    this.token,
    this.userEmail,
  }) : baseUrl = baseUrl ?? AppEnv.apiBaseUrl;

  Map<String, String> get _headers {
    final hasToken = token != null && token!.trim().isNotEmpty;
    final effectiveToken = hasToken
        ? token!.trim()
        : (kReleaseMode ? '' : 'dev-token-personal');
    final effectiveEmail = (userEmail != null && userEmail!.isNotEmpty)
        ? userEmail!
        : 'rahulkumar@eazzio.com';
    return {
      'Content-Type': 'application/json',
      if (effectiveToken.isNotEmpty) 'Authorization': 'Bearer $effectiveToken',
      'x-user-email': effectiveEmail,
    };
  }

  Future<List<ThreadModel>> fetchThreads({
    required String mailboxId,
    String folderKind = 'inbox',
    int limit = 50,
  }) async {
    try {
      final res = await http.get(
        Uri.parse('$baseUrl/api/v1/mailboxes/$mailboxId/threads?folder=$folderKind&limit=$limit'),
        headers: _headers,
      );

      if (res.statusCode == 200) {
        final data = jsonDecode(res.body) as Map<String, dynamic>;
        final list = (data['threads'] as List<dynamic>?) ?? (data['data'] as List<dynamic>?) ?? [];
        return list.map((e) => ThreadModel.fromJson(e as Map<String, dynamic>)).toList();
      }
    } catch (_) {
      // Return empty list on network or parse error
    }
    return [];
  }

  Future<List<MessageModel>> fetchThreadMessages({
    required String mailboxId,
    required String threadId,
  }) async {
    try {
      final res = await http.get(
        Uri.parse('$baseUrl/api/v1/mailboxes/$mailboxId/threads/$threadId/messages'),
        headers: _headers,
      );

      if (res.statusCode == 200) {
        final data = jsonDecode(res.body) as Map<String, dynamic>;
        final list = (data['messages'] as List<dynamic>?) ?? (data['data'] as List<dynamic>?) ?? [];
        return list.map((e) => MessageModel.fromJson(e as Map<String, dynamic>)).toList();
      }
    } catch (_) {
      // Fallback
    }
    return [];
  }

  Future<bool> sendMessage({
    required List<String> to,
    List<String> cc = const [],
    List<String> bcc = const [],
    required String subject,
    required String bodyText,
    String? bodyHtml,
    List<String> attachments = const [],
  }) async {
    try {
      final res = await http.post(
        Uri.parse('$baseUrl/api/messages/compose'),
        headers: _headers,
        body: jsonEncode({
          'to': to,
          'cc': cc,
          'bcc': bcc,
          'subject': subject,
          'bodyText': bodyText,
          'bodyHtml': bodyHtml ?? '<p>$bodyText</p>',
          'attachments': attachments,
        }),
      );
      return res.statusCode == 200 || res.statusCode == 202;
    } catch (_) {
      return false;
    }
  }

  Future<bool> updateThreadFlags({
    required String mailboxId,
    required String threadId,
    bool? isRead,
    bool? isStarred,
  }) async {
    try {
      final res = await http.patch(
        Uri.parse('$baseUrl/api/v1/mailboxes/$mailboxId/threads/$threadId'),
        headers: _headers,
        body: jsonEncode({
          if (isRead != null) 'isRead': isRead,
          if (isStarred != null) 'isStarred': isStarred,
        }),
      );
      return res.statusCode == 200;
    } catch (_) {
      return false;
    }
  }

  Future<bool> moveThread({
    required String mailboxId,
    required String threadId,
    required String targetFolder,
  }) async {
    try {
      final res = await http.post(
        Uri.parse('$baseUrl/api/v1/mailboxes/$mailboxId/threads/$threadId/move'),
        headers: _headers,
        body: jsonEncode({'targetFolder': targetFolder}),
      );
      return res.statusCode == 200;
    } catch (_) {
      return false;
    }
  }

  Future<bool> snoozeThread({
    required String messageId,
    required String snoozeUntil,
  }) async {
    try {
      final res = await http.post(
        Uri.parse('$baseUrl/api/messages/$messageId/snooze'),
        headers: _headers,
        body: jsonEncode({'snoozeUntil': snoozeUntil}),
      );
      return res.statusCode == 200;
    } catch (_) {
      return false;
    }
  }

  Future<Map<String, dynamic>?> fetchStorageQuota() async {
    try {
      final res = await http.get(
        Uri.parse('$baseUrl/api/storage/quota'),
        headers: _headers,
      );
      if (res.statusCode == 200) {
        return jsonDecode(res.body) as Map<String, dynamic>;
      }
    } catch (_) {}
    return null;
  }

  Future<List<ThreadModel>> searchThreads({
    required String query,
    String? mailboxId,
    int limit = 50,
  }) async {
    try {
      final encodedQuery = Uri.encodeComponent(query);
      final mbId = mailboxId ?? '';

      var res = await http.get(
        Uri.parse('$baseUrl/api/v1/search?q=$encodedQuery&mailboxId=$mbId&limit=$limit'),
        headers: _headers,
      );

      if (res.statusCode == 404) {
        res = await http.get(
          Uri.parse('$baseUrl/v1/search?q=$encodedQuery&mailboxId=$mbId&limit=$limit'),
          headers: _headers,
        );
      }

      if (res.statusCode == 200) {
        final data = jsonDecode(res.body);
        final list = (data is Map && data['data'] is List)
            ? (data['data'] as List<dynamic>)
            : (data is List ? data : []);
        return list.map((e) {
          final map = e as Map<String, dynamic>;
          return ThreadModel(
            id: map['threadId']?.toString() ?? map['thread_id']?.toString() ?? map['id']?.toString() ?? '',
            mailboxId: mbId,
            subject: map['subject']?.toString() ?? '(No Subject)',
            snippet: map['snippet']?.toString() ?? '',
            sender: map['fromAddress']?.toString() ?? map['from_address']?.toString() ?? map['sender']?.toString() ?? 'Unknown',
            lastMessageAt: map['receivedAt'] != null
                ? DateTime.tryParse(map['receivedAt'].toString()) ?? DateTime.now()
                : DateTime.now(),
            isRead: map['isRead'] as bool? ?? map['is_read'] as bool? ?? false,
            isStarred: map['isStarred'] as bool? ?? map['is_starred'] as bool? ?? false,
            folderKind: 'inbox',
            hasAttachments: map['hasAttachments'] as bool? ?? map['has_attachments'] as bool? ?? false,
          );
        }).toList();
      }
    } catch (_) {}
    return [];
  }
}
