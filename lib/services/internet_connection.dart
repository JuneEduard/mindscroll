import 'dart:async';
import 'dart:io';

/// Minimal connectivity probe used before asking the AI provider for
/// questions. DNS is enough for the import screen's advisory offline state
/// and needs no extra platform plugin or Android permission.
abstract interface class InternetConnectionChecker {
  Future<bool> isOnline();
}

typedef HostLookup = Future<List<InternetAddress>> Function(String host);

class DnsInternetConnectionChecker implements InternetConnectionChecker {
  DnsInternetConnectionChecker({
    this.host = 'one.one.one.one',
    this.timeout = const Duration(seconds: 2),
    HostLookup? lookup,
  }) : _lookup = lookup ?? ((host) => InternetAddress.lookup(host));

  final String host;
  final Duration timeout;
  final HostLookup _lookup;

  @override
  Future<bool> isOnline() async {
    try {
      final addresses = await _lookup(host).timeout(timeout);
      return addresses.isNotEmpty && addresses.first.rawAddress.isNotEmpty;
    } on TimeoutException {
      return false;
    } on SocketException {
      return false;
    } catch (_) {
      // A resolver can surface platform-specific errors; none of them should
      // prevent the import screen from showing its offline prompt.
      return false;
    }
  }
}
