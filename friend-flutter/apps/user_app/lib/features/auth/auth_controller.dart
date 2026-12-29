import 'package:dio/dio.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'package:core/core.dart';

import 'onboarding_prefs.dart';

/// Authenticated user shape — what `/api/me` returns.
/// Minimal fields used by the app; full profile is fetched on demand.
@immutable
class AuthUser {
  const AuthUser({
    required this.id,
    required this.name,
    required this.email,
    required this.role,
    required this.totpEnabled,
    this.phone,
    this.gender,
    this.dateOfBirth,
  });

  final int id;
  final String name;
  final String email;
  final String role;            // 'user' | 'professional'
  final bool totpEnabled;
  final String? phone;
  final String? gender;
  final DateTime? dateOfBirth;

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
      phone: map['phone'] as String?,
      gender: map['gender'] as String?,
      dateOfBirth: DateTime.tryParse('${map['date_of_birth']}'),
    );
  }
}

/// AuthController owns the auth lifecycle. It's a Listenable (via
/// ChangeNotifier) so the go_router's `refreshListenable` can react
/// to login/logout events.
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

  TokenStorage get _storage => _ref.read(tokenStorageProvider);
  Dio get _dio => _ref.read(dioProvider);

  /// On app start: if we have a token, try `/api/me`. If the call
  /// fails (401, network), we drop the token. If no token, we stay logged out.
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

  /// `POST /api/auth/login` — server returns token + user; use that so we
  /// don't depend on a slow/wrapping `/me` round-trip to finish sign-in.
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
        throw StateError('Sign-in cancelled.');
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
    if (me.data == null) {
      throw StateError('Could not load your profile after login.');
    }
    _user = AuthUser.fromJson(me.data!);
    notifyListeners();
  }

  /// `POST /api/auth/register` — same token+user envelope as login.
  Future<void> register({
    required String name,
    required String email,
    required String password,
    required String passwordConfirmation,
    required DateTime dateOfBirth,
    String seekingCareFor = 'self',
  }) async {
    final res = await _dio.post<Map<String, dynamic>>(
      '/auth/register',
      data: {
        'name': name,
        'email': email,
        'password': password,
        'password_confirmation': passwordConfirmation,
        'date_of_birth': dateOfBirth.toIso8601String().substring(0, 10),
        'seeking_care_for': seekingCareFor,
        'accept_terms': true,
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
    await _sendPendingIntake(token, seekingCareFor);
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
    if (me.data == null) {
      throw StateError('Could not load your profile after registration.');
    }
    _user = AuthUser.fromJson(me.data!);
    notifyListeners();
  }

  /// Hands the pre-sign-up questionnaire to the matching API so
  /// "Recommended" reflects it. Best effort: sign-up never fails over this.
  Future<void> _sendPendingIntake(String token, String seekingCareFor) async {
    final intake = await takePendingIntake();
    if (intake == null) return;
    try {
      await _dio.post(
        '/intake',
        data: {
          if (intake['pillar'] != null) 'pillar': intake['pillar'],
          'care_format': switch (seekingCareFor) {
            'couple' => 'couples',
            'family' => 'family',
            _ => 'individual',
          },
          'answers': intake['answers'] ?? const {},
        },
        options: Options(headers: {'Authorization': 'Bearer $token'}),
      );
    } catch (_) {}
  }

  /// `POST /api/auth/logout` — revokes the current token server-side.
  Future<void> logout() async {
    try {
      await _dio.post('/auth/logout', data: {'push_token': ?PushNotices.instance.token});
    } catch (_) {/* swallow — we always clear local state */}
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

  /// Re-fetch `/me` after a profile or security change.
  Future<void> refreshUser() async {
    final me = await _dio.get<Map<String, dynamic>>('/me');
    _user = AuthUser.fromJson(me.data!);
    notifyListeners();
  }
}

final authControllerProvider = ChangeNotifierProvider<AuthController>((ref) {
  return AuthController(ref);
});

/// Convenience read of the current user; throws while bootstrapping.
final currentUserProvider = Provider<AuthUser?>((ref) {
  return ref.watch(authControllerProvider).user;
});