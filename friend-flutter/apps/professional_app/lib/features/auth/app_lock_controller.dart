import 'package:friend_professional/l10n/tr.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:local_auth/local_auth.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// Tracks whether the app is currently locked (requires re-auth).
///
/// The lock is opt-in (Settings → App lock). When on, Akilil locks only
/// after it has been in the background longer than the chosen grace period,
/// so answering a message or a permission prompt does not lock you out.
/// It never locks during a video session or a live room.
/// Unlock happens via biometric (Face ID / fingerprint) or password re-entry.
class AppLockController extends StateNotifier<bool> {
  AppLockController() : super(false) {
    _init();
  }

  final _auth = LocalAuthentication();
  final _secure = const FlutterSecureStorage(
    aOptions: AndroidOptions(encryptedSharedPreferences: true),
  );

  bool _initialized = false;
  bool _biometricsAvailable = false;
  bool get biometricsAvailable => _biometricsAvailable;

  bool _biometricEnabled = false;
  bool get biometricEnabled => _biometricEnabled;

  /// How long Akilil can sit in the background before it asks again.
  Duration _lockAfter = const Duration(minutes: 5);
  Duration get lockAfter => _lockAfter;
  static const lockAfterChoices = [Duration.zero, Duration(minutes: 1), Duration(minutes: 5), Duration(minutes: 15)];

  DateTime? _backgroundedAt;

  static const _kPrefBioEnabled = 'biometric_lock_enabled_v2';
  static const _kPrefLockAfter = 'app_lock_after_seconds';
  static const _kSecBioEmail = 'akilil_bio_email';
  static const _kSecBioPassword = 'akilil_bio_password';

  Future<void> _init() async {
    try {
      final canCheck = await _auth.canCheckBiometrics;
      final isSupported = await _auth.isDeviceSupported();
      _biometricsAvailable = canCheck || isSupported;
    } catch (_) {
      _biometricsAvailable = false;
    }

    try {
      final prefs = await SharedPreferences.getInstance();
      _biometricEnabled = prefs.getBool(_kPrefBioEnabled) ?? false;
      _lockAfter = Duration(seconds: prefs.getInt(_kPrefLockAfter) ?? 300);
    } catch (_) {
      _biometricEnabled = false;
    }

    _initialized = true;
  }

  Future<void> ensureInitialized() async {
    if (!_initialized) {
      await _init();
    }
  }

  /// The app went to the background: start the grace period.
  void backgrounded() {
    _backgroundedAt ??= DateTime.now();
  }

  /// The app came back. Lock only if the lock is on and the grace period
  /// has passed.
  void resumed() {
    final since = _backgroundedAt;
    _backgroundedAt = null;
    if (since == null || state || !_biometricEnabled) return;
    if (DateTime.now().difference(since) >= _lockAfter) state = true;
  }

  /// Forget a pending background timer (a call or live room started).
  void cancelPending() => _backgroundedAt = null;

  Future<void> setLockAfter(Duration value) async {
    _lockAfter = value;
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setInt(_kPrefLockAfter, value.inSeconds);
    } catch (_) {}
  }

  /// Attempt biometric unlock. Returns true if successful.
  Future<bool> unlockWithBiometrics() async {
    await ensureInitialized();
    if (!_biometricsAvailable || !_biometricEnabled) return false;
    try {
      final authenticated = await _auth.authenticate(
        localizedReason: tr('Scan face or fingerprint to unlock Akilil'),
        options: const AuthenticationOptions(
          biometricOnly: false, // allow device PIN fallback if biometric fails
          stickyAuth: true,
        ),
      );
      if (authenticated) {
        state = false;
      }
      return authenticated;
    } catch (_) {
      return false;
    }
  }

  /// Called after a successful password verification — clears the lock.
  void unlockWithPassword() => state = false;

  /// Toggle biometric lock preference.
  Future<void> setBiometricEnabled({required bool enabled}) async {
    _biometricEnabled = enabled;
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setBool(_kPrefBioEnabled, enabled);
    } catch (_) {}
  }

  /// Store credentials securely for 1-tap biometric login from the login screen.
  Future<void> saveBiometricCredentials({
    required String email,
    required String password,
  }) async {
    try {
      await _secure.write(key: _kSecBioEmail, value: email);
      await _secure.write(key: _kSecBioPassword, value: password);
    } catch (_) {}
  }

  /// Check whether credentials exist for biometric login.
  Future<bool> hasSavedBiometricCredentials() async {
    try {
      final email = await _secure.read(key: _kSecBioEmail);
      final pass = await _secure.read(key: _kSecBioPassword);
      return email != null && email.isNotEmpty && pass != null && pass.isNotEmpty;
    } catch (_) {
      return false;
    }
  }

  /// Retrieve saved biometric login credentials.
  Future<({String email, String password})?> getSavedBiometricCredentials() async {
    try {
      final email = await _secure.read(key: _kSecBioEmail);
      final pass = await _secure.read(key: _kSecBioPassword);
      if (email != null && email.isNotEmpty && pass != null && pass.isNotEmpty) {
        return (email: email, password: pass);
      }
    } catch (_) {}
    return null;
  }

  /// Clear saved biometric login credentials (e.g. on manual logout if desired).
  Future<void> clearSavedBiometricCredentials() async {
    try {
      await _secure.delete(key: _kSecBioEmail);
      await _secure.delete(key: _kSecBioPassword);
    } catch (_) {}
  }
}

final appLockProvider =
    StateNotifierProvider<AppLockController, bool>((_) => AppLockController());
