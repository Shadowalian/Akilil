import 'package:core/core.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  const https = 'https://a/api', http = 'http://a/api';

  test('connects by itself once the server is live', () async {
    var live = false;
    final s = ServerConnection(
      addresses: [https, http],
      probe: (a) async => live && a == https,
      retryEvery: const Duration(milliseconds: 20),
    );
    expect(await s.find(), isNull);
    expect(s.offline, isTrue);
    live = true;
    await Future<void>.delayed(const Duration(milliseconds: 80));
    expect(s.offline, isFalse);
    expect(s.baseUrl, https);
    expect(s.generation, 1);
    s.dispose();
  });

  test('uses http only until https has been seen', () async {
    var up = {http};
    final s = ServerConnection(
      addresses: [https, http],
      probe: (a) async => up.contains(a),
      retryEvery: const Duration(seconds: 5),
    );
    expect(await s.find(), http);
    up = {https, http};
    s.lost();
    expect(await s.find(), https);
    up = {http};
    s.lost();
    expect(await s.find(), isNull);
    s.dispose();
  });
}
