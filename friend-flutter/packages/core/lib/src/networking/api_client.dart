import '../util/i18n.dart';
import 'package:dio/dio.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../auth/token_storage.dart';
import '../state/keep_fresh.dart';
import 'server_connection.dart';

/// Single shared Dio instance configured with:
///   - base URL (override at build time)
///   - JSON content negotiation
///   - Sanctum Bearer token via interceptor
///   - structured error logging (Task 4 wires Sentry; this is dev fallback)
///   - 30s timeout
/// Sent all the time, without changing what any page shows.
final _changesNothing = RegExp(r'^/(auth/|device-tokens|conversations|live-streams/\d+/(likes|comments|leave|join|gifts))');

final dioProvider = Provider<Dio>((ref) {
  final storage = ref.watch(tokenStorageProvider);
  final server = ref.read(serverConnectionProvider);
  final dio = Dio(BaseOptions(
    baseUrl: server.baseUrl,
    connectTimeout: const Duration(seconds: 15),
    sendTimeout: const Duration(seconds: 30),
    receiveTimeout: const Duration(seconds: 30),
    headers: {
      'Accept': 'application/json',
      'Content-Type': 'application/json',
    },
  ));

  // Bearer token interceptor — runs on every request.
  dio.interceptors.add(InterceptorsWrapper(
    onRequest: (options, handler) async {
      final address = await server.find();
      if (address == null) {
        return handler.reject(DioException.connectionError(
          requestOptions: options,
          reason: 'The server is not answering.',
        ));
      }
      options.baseUrl = address;
      final token =
          ref.read(tokenStorageProvider).memory ?? await storage.read();
      if (token != null && token.isNotEmpty) {
        options.headers['Authorization'] = 'Bearer $token';
      }
      options.headers['Accept-Language'] = coreLanguageCode;
      handler.next(options);
    },
    onResponse: (res, handler) {
      // Something was saved: pages kept in memory may now be out of date.
      if (res.requestOptions.method != 'GET' && !_changesNothing.hasMatch(res.requestOptions.path)) {
        Freshness.instance.changed();
      }
      handler.next(res);
    },
    onError: (e, handler) {
      if (e.type == DioExceptionType.connectionError ||
          e.type == DioExceptionType.connectionTimeout) {
        server.lost();
      }
      handler.next(e);
    },
  ));

  return dio;
});
