import 'package:flutter/services.dart';
import 'package:flutter_inappwebview/flutter_inappwebview.dart';

/// The copy of the call engine packed in the app is this server release.
/// When the server moves on, the page asks for another version and the app
/// simply downloads it.
const _packedVersion = 'akilil4';

const _packed = {
  '/libs/app.bundle.min.js': 'packages/core/assets/meet/app.bundle.min.js',
  '/libs/lib-jitsi-meet.min.js': 'packages/core/assets/meet/lib-jitsi-meet.min.js',
};

/// Serves the two big engine files from the app, so joining a call on slow
/// internet does not start with a 4.7 MB download.
Future<WebResourceResponse?> packedCallEngine(Uri url, String roomHost) async {
  final asset = _packed[url.path];
  if (asset == null || url.host != roomHost || url.queryParameters['v'] != _packedVersion) return null;
  try {
    final data = await rootBundle.load(asset);
    return WebResourceResponse(
      contentType: 'application/javascript',
      contentEncoding: 'utf-8',
      statusCode: 200,
      reasonPhrase: 'OK',
      data: data.buffer.asUint8List(data.offsetInBytes, data.lengthInBytes),
    );
  } catch (_) {
    return null;
  }
}
