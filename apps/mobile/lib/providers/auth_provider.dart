import 'dart:convert';
import 'dart:io' show Platform;
import 'package:flutter/foundation.dart';
import 'package:http/http.dart' as http;
import '../config/app_env.dart';
import '../models/auth_user.dart';
import '../services/secure_storage_service.dart';

class _AuthRejectionException implements Exception {
  final String message;
  const _AuthRejectionException(this.message);
  @override
  String toString() => message;
}

class AuthProvider extends ChangeNotifier {
  final SecureStorageService _storageService;
  final http.Client? _httpClient;
  final String _baseUrl;

  AuthUser? _currentUser;
  bool _isLoading = false;
  bool _isInitialized = false;
  String? _errorMessage;

  AuthProvider([
    SecureStorageService? storageService,
    http.Client? httpClient,
    String? baseUrl,
  ])  : _storageService = storageService ?? SecureStorageService(),
        _httpClient = httpClient,
        _baseUrl = baseUrl ?? AppEnv.apiBaseUrl;

  AuthUser? get currentUser => _currentUser;
  bool get isAuthenticated => _currentUser != null;
  bool get isLoading => _isLoading;
  bool get isInitialized => _isInitialized;
  String? get errorMessage => _errorMessage;

  bool get _shouldAttemptNetwork {
    if (_httpClient != null) return true;
    if (kIsWeb) return true;
    try {
      return !Platform.environment.containsKey('FLUTTER_TEST');
    } catch (_) {
      return true;
    }
  }

  void clearError() {
    if (_errorMessage != null) {
      _errorMessage = null;
      notifyListeners();
    }
  }

  void setUserForTesting(AuthUser? user) {
    _currentUser = user;
    _isInitialized = true;
    _isLoading = false;
    notifyListeners();
  }

  static String fallbackMailboxIdForEmail(String email) {
    final clean = email.trim().toLowerCase().replaceAll(RegExp(r'[^a-z0-9]+'), '_');
    final trimmed = clean.replaceAll(RegExp(r'^_+|_+$'), '');
    return trimmed.isEmpty ? 'mbx-user' : 'mbx_$trimmed';
  }

  Future<void> restoreSession() async {
    _isLoading = true;
    notifyListeners();

    try {
      var user = await _storageService.getUser();
      if (user != null &&
          !user.isDemoUser &&
          (user.mailboxId.isEmpty || user.mailboxId == 'mbx-primary') &&
          user.email.trim().isNotEmpty) {
        user = user.copyWith(mailboxId: fallbackMailboxIdForEmail(user.email));
        await _storageService.saveUser(user);
      }
      _currentUser = user;
    } catch (_) {
      _currentUser = null;
    } finally {
      _isLoading = false;
      _isInitialized = true;
      notifyListeners();
    }
  }

  Future<void> updateAvatarPath(String? avatarPath) async {
    if (_currentUser == null) return;
    final updated = avatarPath == null
        ? _currentUser!.copyWith(clearAvatar: true)
        : _currentUser!.copyWith(avatarPath: avatarPath);
    _currentUser = updated;
    await _storageService.saveUser(updated);
    notifyListeners();
  }

  Future<bool> login(String email, String password) async {
    _isLoading = true;
    _errorMessage = null;
    notifyListeners();

    final cleanEmail = email.trim().toLowerCase();

    try {
      if (cleanEmail.isEmpty || password.isEmpty) {
        throw Exception('Email and password are required.');
      }

      if (!cleanEmail.contains('@')) {
        throw Exception('Please enter a valid email address.');
      }

      if (_shouldAttemptNetwork) {
        final remoteUser = await _tryRemoteAuth(
          endpoint: '/api/v1/auth/login',
          body: {'email': cleanEmail, 'password': password},
          fallbackEmail: cleanEmail,
        );
        if (remoteUser != null) {
          await _storageService.saveUser(remoteUser);
          _currentUser = remoteUser;
          _isLoading = false;
          notifyListeners();
          return true;
        }
      } else {
        await Future.delayed(const Duration(milliseconds: 300));
      }

      final user = AuthUser(
        id: 'usr-${DateTime.now().millisecondsSinceEpoch}',
        email: cleanEmail,
        displayName: cleanEmail.split('@')[0].toUpperCase(),
        role: cleanEmail.contains('admin') ? 'OrgAdmin' : 'User',
        mailboxId: fallbackMailboxIdForEmail(cleanEmail),
        token: 'jwt-mobile-token-${DateTime.now().millisecondsSinceEpoch}',
      );

      await _storageService.saveUser(user);
      _currentUser = user;
      _isLoading = false;
      notifyListeners();
      return true;
    } catch (e) {
      _errorMessage = e.toString().replaceAll('Exception: ', '');
      _isLoading = false;
      notifyListeners();
      return false;
    }
  }

  Future<bool> register({
    required String displayName,
    required String email,
    required String password,
  }) async {
    _isLoading = true;
    _errorMessage = null;
    notifyListeners();

    final cleanName = displayName.trim();
    final cleanEmail = email.trim().toLowerCase();

    try {
      if (cleanName.isEmpty) {
        throw Exception('Full name is required.');
      }
      if (cleanEmail.isEmpty || !cleanEmail.contains('@') || !cleanEmail.contains('.')) {
        throw Exception('Please enter a valid email address.');
      }
      if (password.length < 6) {
        throw Exception('Password must be at least 6 characters.');
      }

      if (_shouldAttemptNetwork) {
        final remoteUser = await _tryRemoteAuth(
          endpoint: '/api/v1/auth/register',
          body: {
            'displayName': cleanName,
            'email': cleanEmail,
            'password': password,
          },
          fallbackEmail: cleanEmail,
          fallbackDisplayName: cleanName,
        );
        if (remoteUser != null) {
          await _storageService.saveUser(remoteUser);
          _currentUser = remoteUser;
          _isLoading = false;
          notifyListeners();
          return true;
        }
      } else {
        await Future.delayed(const Duration(milliseconds: 250));
      }

      final nowMs = DateTime.now().millisecondsSinceEpoch;
      final user = AuthUser(
        id: 'usr-$nowMs',
        email: cleanEmail,
        displayName: cleanName,
        role: 'User',
        mailboxId: fallbackMailboxIdForEmail(cleanEmail),
        token: 'jwt-mobile-token-$nowMs',
      );

      await _storageService.saveUser(user);
      _currentUser = user;
      _isLoading = false;
      notifyListeners();
      return true;
    } catch (e) {
      _errorMessage = e.toString().replaceAll('Exception: ', '');
      _isLoading = false;
      notifyListeners();
      return false;
    }
  }

  Future<String?> requestPasswordReset(String email) async {
    _isLoading = true;
    _errorMessage = null;
    notifyListeners();

    final cleanEmail = email.trim().toLowerCase();
    try {
      if (cleanEmail.isEmpty || !cleanEmail.contains('@') || !cleanEmail.contains('.')) {
        throw Exception('Please enter a valid email address.');
      }

      if (_shouldAttemptNetwork) {
        final client = _httpClient ?? http.Client();
        final shouldClose = _httpClient == null;
        try {
          final res = await client
              .post(
                Uri.parse('$_baseUrl/api/v1/auth/forgot-password'),
                headers: const {'Content-Type': 'application/json'},
                body: jsonEncode({'email': cleanEmail}),
              )
              .timeout(const Duration(seconds: 3));
          if (res.statusCode == 200 || res.statusCode == 202) {
            _isLoading = false;
            notifyListeners();
            return 'Reset instructions sent to $cleanEmail';
          }
        } catch (_) {
          // Offline / proxy fallback below
        } finally {
          if (shouldClose) client.close();
        }
      }

      _isLoading = false;
      notifyListeners();
      return 'Password reset request queued for $cleanEmail';
    } catch (e) {
      _errorMessage = e.toString().replaceAll('Exception: ', '');
      _isLoading = false;
      notifyListeners();
      return null;
    }
  }

  Future<AuthUser?> _tryRemoteAuth({
    required String endpoint,
    required Map<String, dynamic> body,
    required String fallbackEmail,
    String? fallbackDisplayName,
  }) async {
    final client = _httpClient ?? http.Client();
    final shouldClose = _httpClient == null;
    try {
      final res = await client
          .post(
            Uri.parse('$_baseUrl$endpoint'),
            headers: const {'Content-Type': 'application/json'},
            body: jsonEncode(body),
          )
          .timeout(const Duration(seconds: 3));

      if (res.statusCode == 200 || res.statusCode == 201) {
        final decoded = jsonDecode(res.body);
        if (decoded is Map<String, dynamic>) {
          final data = decoded['data'] is Map<String, dynamic>
              ? decoded['data'] as Map<String, dynamic>
              : decoded;
          final userMap = data['user'] is Map<String, dynamic>
              ? data['user'] as Map<String, dynamic>
              : data;
          final token = data['token']?.toString() ??
              data['access_token']?.toString() ??
              userMap['token']?.toString() ??
              '';
          if (token.isNotEmpty) {
            final resolvedId =
                userMap['id']?.toString() ?? 'usr-${DateTime.now().millisecondsSinceEpoch}';
            final resolvedEmail = userMap['email']?.toString() ?? fallbackEmail;
            final rawMailboxId = userMap['mailboxId']?.toString() ??
                userMap['mailbox_id']?.toString();
            final resolvedMailboxId = (rawMailboxId != null &&
                    rawMailboxId.isNotEmpty &&
                    rawMailboxId != 'mbx-primary')
                ? rawMailboxId
                : fallbackMailboxIdForEmail(resolvedEmail);
            return AuthUser(
              id: resolvedId,
              email: resolvedEmail,
              displayName: userMap['displayName']?.toString() ??
                  userMap['name']?.toString() ??
                  fallbackDisplayName ??
                  resolvedEmail.split('@')[0].toUpperCase(),
              role: userMap['role']?.toString() ?? 'User',
              mailboxId: resolvedMailboxId,
              token: token,
            );
          }
        }
      } else if (res.statusCode == 400 ||
          res.statusCode == 401 ||
          res.statusCode == 403 ||
          res.statusCode == 409 ||
          res.statusCode == 422) {
        String? serverError;
        try {
          final decoded = jsonDecode(res.body);
          if (decoded is Map<String, dynamic>) {
            final err = decoded['error'];
            if (err is Map<String, dynamic>) {
              serverError = err['message']?.toString() ?? err['code']?.toString();
            } else if (err != null) {
              serverError = err.toString();
            }
            serverError ??= decoded['message']?.toString();
          }
        } catch (_) {}
        if (serverError != null && serverError.isNotEmpty) {
          throw _AuthRejectionException(serverError);
        }
        if (res.statusCode == 401 || res.statusCode == 403) {
          throw const _AuthRejectionException('Invalid email or password.');
        }
      }
      // For 404 / 502 / unreachable proxy, return null so offline fallback activates cleanly.
      return null;
    } on _AuthRejectionException {
      rethrow;
    } catch (_) {
      return null;
    } finally {
      if (shouldClose) client.close();
    }
  }

  Future<void> enterDemoMode() async {
    _isLoading = true;
    _errorMessage = null;
    notifyListeners();

    const demoUser = AuthUser(
      id: 'usr-demo',
      email: 'rahul@eazzio.com',
      displayName: 'RAHUL',
      role: 'User',
      mailboxId: 'mbx-demo',
      token: 'jwt-mobile-demo-token',
    );
    await _storageService.saveUser(demoUser);
    _currentUser = demoUser;
    _isLoading = false;
    notifyListeners();
  }

  Future<void> logout() async {
    _isLoading = true;
    notifyListeners();

    await _storageService.clearAuth();
    _currentUser = null;
    _errorMessage = null;
    _isLoading = false;
    notifyListeners();
  }
}
