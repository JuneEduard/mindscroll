import 'dart:async';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:mindscroll/services/internet_connection.dart';

void main() {
  test('reports online when the probe host resolves', () async {
    final checker = DnsInternetConnectionChecker(
      lookup: (_) async => [InternetAddress.loopbackIPv4],
    );

    expect(await checker.isOnline(), isTrue);
  });

  test('reports offline when the probe host has no addresses', () async {
    final checker = DnsInternetConnectionChecker(lookup: (_) async => const []);

    expect(await checker.isOnline(), isFalse);
  });

  test('reports offline when DNS lookup throws', () async {
    final checker = DnsInternetConnectionChecker(
      lookup: (_) async => throw const SocketException('offline'),
    );

    expect(await checker.isOnline(), isFalse);
  });

  test('reports offline when DNS lookup exceeds the timeout', () async {
    final checker = DnsInternetConnectionChecker(
      timeout: const Duration(milliseconds: 10),
      lookup: (_) => Completer<List<InternetAddress>>().future,
    );

    expect(await checker.isOnline(), isFalse);
  });
}
