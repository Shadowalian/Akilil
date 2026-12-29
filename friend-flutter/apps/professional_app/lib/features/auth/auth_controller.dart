import 'package:friend_professional/l10n/tr.dart';
import 'package:dio/dio.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'package:core/core.dart';

/// Authenticated user shape for the pro app. Same wire format as the
/// user app, since both share the same /api/auth/* and /api/me routes.
@immutable
class AuthUser {
  const AuthUser({
    required this.id,
    required this.name,
    required this.email,
    required this.role,
    required this.totpEnabled,
    this.professionalStatus,
  });

  final int id;
  final String name;
  final String email;
  final String role;
  final bool totpEnabled;

  /// pending, in_review, approved, rejected or revoked.
  final String? professionalStatus;

  factory AuthUser.fromJson(Map<String, dynamic> json) {
    final map = json['data'] is Map
        ? Map<String, dynamic>.from(json['data'] as Map)
        : json;
    return AuthUser(
      id: (map['id'] as num).toInt(),
      name: (map['name'] ?? '') as String,
      email: (map['email'] ?? '') as String,
      role: (map['role'] ?? 'user') as String,
      totpEnabled:
          (map['totp_enabled'] ?? map['two_factor_enabled'] ?? false) == true,
      professionalStatus: map['professional_status'] as String?,
    );
  }

  bool get isProfessional => role == 'professional';

  /// Not let in yet: they still have to apply, wait, or correct it.
  bool get mustApply => const {'pending', 'in_review', 'rejected'}.contains(professionalStatus);
}

class AuthController extends ChangeNotifier {
  AuthController(this._ref) {
    _bootstrap();
  }

  final Ref _ref;
  AuthUser? _user;
  bool _bootstrapping = true;

  AuthUser? get user => _user;
  bool get isBootstrapping => _bootstrapping;
  bool? get isAuthenticated => _user != null ? true : (_bootstrapping ? null : false);
  bool get mustApply => _user?.mustApply == true;
  bool get isProfessional => _user?.isProfessional == true;

  TokenStorage get _storage => _ref.read(tokenStorageProvider);
  Dio get _dio => _ref.read(dioProvider);

  Future<void> _bootstrap() async {
    try {
      final token = await _storage.read();
      if (token == null || token.isEmpty) return;
      // Only the server may end a sign-in. While it cannot be reached, keep
      // the token and ask again, so nobody has to sign in after an outage.
      while (!_closed && _user == null) {
        try {
          final res = await _dio.get<Map<String, dynamic>>('/me');
          if (_user == null) _user = AuthUser.fromJson(res.data!);
        } on DioException catch (e) {
          final status = e.response?.statusCode;
          if (status == 401 || status == 403) {
            if (_user == null) await _storage.clear();
            return;
          }
          await Future<void>.delayed(const Duration(seconds: 3));
        }
      }
    } on Object {
      // Unreadable storage or profile: start from the sign-in page.
      await _storage.clear();
    } finally {
      _bootstrapping = false;
      if (!_closed) notifyListeners();
    }
  }

  var _closed = false;

  @override
  void dispose() {
    _closed = true;
    super.dispose();
  }

  Future<void> login({
    required String email,
    required String password,
    Future<String?> Function()? askTwoFactorCode,
  }) async {
    final res = await _dio.post<Map<String, dynamic>>(
      '/auth/login',
      data: {'email': email, 'password': password},
    );
    var data = res.data ?? const <String, dynamic>{};
    if (data['requires_2fa'] == true) {
      final code = await askTwoFactorCode?.call();
      if (code == null || code.isEmpty) {
        throw StateError(tr('Sign-in cancelled.'));
      }
      data = await completeTwoFactor(_dio, data['challenge_token'] as String, code);
    }
    final token = data['token'] as String?;
    if (token == null || token.isEmpty) {
      throw StateError('Login response missing token');
    }
    try {
      await _storage.write(token);
    } catch (_) {/* memory token still set inside TokenStorage */}
    AuthUser user;
    final embedded = data['user'];
    if (embedded is Map) {
      user = AuthUser.fromJson(Map<String, dynamic>.from(embedded));
    } else {
      final me = await _dio.get<Map<String, dynamic>>(
        '/me',
        options: Options(headers: {'Authorization': 'Bearer $token'}),
      );
      user = AuthUser.fromJson(me.data!);
    }
    if (!user.isProfessional) {
      await _storage.clear();
      throw StateError(tr('This account is not a professional. Use the client app.'));
    }
    _user = user;
    notifyListeners();
  }

  Future<void> registerProfessional({
    required String name,
    required String email,
    required String password,
    required String passwordConfirmation,
    String? pillar,
  }) async {
    final res = await _dio.post<Map<String, dynamic>>(
      '/auth/register-professional',
      data: {
        'name': name,
        'email': email,
        'password': password,
        'password_confirmation': passwordConfirmation,
        if (pillar != null) 'category': pillar,
      },
    );
    final data = res.data ?? const {};
    final token = data['token'] as String?;
    if (token == null || token.isEmpty) {
      throw StateError('Register response missing token');
    }
    try {
      await _storage.write(token);
    } catch (_) {/* memory token still set */}
    final embedded = data['user'];
    if (embedded is Map) {
      _user = AuthUser.fromJson(Map<String, dynamic>.from(embedded));
      notifyListeners();
      return;
    }
    final me = await _dio.get<Map<String, dynamic>>(
      '/me',
      options: Options(headers: {'Authorization': 'Bearer $token'}),
    );
    _user = AuthUser.fromJson(me.data!);
    notifyListeners();
  }

  Future<void> logout() async {
    try {
      await _dio.post('/auth/logout', data: {'push_token': ?PushNotices.instance.token});
    } catch (_) {}
    await _storage.clear();
    _user = null;
    notifyListeners();
  }

  /// `DELETE /api/me` — deletes the account, then signs out locally.
  Future<void> deleteAccount({required String password, String? code}) async {
    await _dio.delete('/me', data: {
      'password': password,
      if (code != null && code.isNotEmpty) 'code': code,
    });
    await _storage.clear();
    _user = null;
    notifyListeners();
  }

  Future<void> refreshUser() async {
    final me = await _dio.get<Map<String, dynamic>>('/me');
    _user = AuthUser.fromJson(me.data!);
    notifyListeners();
  }
}

final authControllerProvider = ChangeNotifierProvider<AuthController>((ref) {
  return AuthController(ref);
});

final currentUserProvider = Provider<AuthUser?>((ref) {
  return ref.watch(authControllerProvider).user;
});