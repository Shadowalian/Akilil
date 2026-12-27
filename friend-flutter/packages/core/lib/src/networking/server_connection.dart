import 'dart:async';

import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../theme/design_tokens.dart';
import '../util/i18n.dart';

/// Where the API may live, best first. One address or several separated by
/// commas: `--dart-define=FRIEND_API_BASE_URL=https://example.com/api`.
const _envBaseUrl = String.fromEnvironment('FRIEND_API_BASE_URL');

/// The server by its https name (it always points at the address in it), then
/// the same server the old way, for as long as https is not set up there.
const _defaults =
    'https://13-140-131-249.sslip.io/api,http://13.140.131.249/api';

/// Finds the server and keeps looking while it is away, so the app connects
/// by itself the moment the server is live.
class ServerConnection extends ChangeNotifier {
  ServerConnection({
    List<String>? addresses,
    Future<bool> Function(String baseUrl)? probe,
    this.retryEvery = const Duration(seconds: 10),
  }) : addresses =
           addresses ??
           (_envBaseUrl.isEmpty ? _defaults : _envBaseUrl)
               .split(',')
               .map((a) => a.trim())
               .where((a) => a.isNotEmpty)
               .toList(),
       _probe = probe ?? _askServer;

  final List<String> addresses;
  final Duration retryEvery;
  final Future<bool> Function(String) _probe;

  String? _current;
  Future<String?>? _search;
  Timer? _timer;
  var _offline = false;
  var _disposed = false;
  var _generation = 0;

  /// The address in use; the preferred one until a server has answered.
  String get baseUrl => _current ?? addresses.first;

  bool get offline => _offline;

  /// Goes up once, when the first connection follows a failed start: screens
  /// that opened without a server then load again.
  int get generation => _generation;

  /// The server's address, or null when none answers right now.
  Future<String?> find() async {
    if (_current != null) return _current;
    return _search ??= _look().whenComplete(() => _search = null);
  }

  Future<String?> _look() async {
    for (final address in addresses) {
      if (!await _probe(address)) continue;
      if (_disposed) return null;
      final waited = _offline;
      _current = address;
      _offline = false;
      _timer?.cancel();
      if (waited && _generation == 0) _generation = 1;
      notifyListeners();
      return address;
    }
    if (_disposed) return null;
    if (!_offline) {
      _offline = true;
      notifyListeners();
    }
    _timer?.cancel();
    _timer = Timer(retryEvery, find);
    return null;
  }

  /// A request could not connect: check again, and keep checking.
  void lost() {
    if (_current == null) return;
    // Once reached over https, never go back to plain http.
    if (_current!.startsWith('https:')) {
      addresses.removeWhere((a) => a.startsWith('http:'));
    }
    _generation = 1; // a dropped line mid-call must not rebuild the screen
    _current = null;
    find();
  }

  static Future<bool> _askServer(String baseUrl) async {
    final dio = Dio(
      BaseOptions(
        connectTimeout: const Duration(seconds: 6),
        receiveTimeout: const Duration(seconds: 8),
        headers: {'Accept': 'application/json'},
      ),
    );
    try {
      final res = await dio.get<dynamic>('$baseUrl/platform-status');
      // A Wi-Fi sign-in page also answers 200, but not with our JSON.
      return res.statusCode == 200 && res.data is Map;
    } catch (_) {
      return false;
    } finally {
      dio.close();
    }
  }

  @override
  void dispose() {
    _disposed = true;
    _timer?.cancel();
    super.dispose();
  }
}

final serverConnectionProvider = ChangeNotifierProvider<ServerConnection>(
  (ref) => ServerConnection(),
);

/// Shows a calm strip while the server is away, and reloads the first screen
/// once it answers.
class ServerConnectionBanner extends ConsumerWidget {
  const ServerConnectionBanner({super.key, required this.child});
  final Widget child;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final server = ref.watch(serverConnectionProvider);
    return Column(
      children: [
        if (server.offline)
          Material(
            color: FriendColors.primary,
            child: SafeArea(
              bottom: false,
              child: Padding(
                padding: const EdgeInsets.symmetric(
                  horizontal: 16,
                  vertical: 8,
                ),
                child: SizedBox(
                  width: double.infinity,
                  child: Text(
                    coreTr(
                      "Can't reach Akilil right now. We keep trying and connect by ourselves.",
                    ),
                    style: const TextStyle(color: Colors.white, fontSize: 13),
                  ),
                ),
              ),
            ),
          ),
        Expanded(
          child: MediaQuery.removePadding(
            context: context,
            removeTop: server.offline,
            child: KeyedSubtree(
              key: ValueKey(server.generation == 0 ? 0 : 1),
              child: child,
            ),
          ),
        ),
      ],
    );
  }
}
