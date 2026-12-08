import 'dart:io';

import '../../../domain/entities/presentation.dart';

class NetworkService {
  Future<List<NetworkAddress>> addresses() async {
    final interfaces = await NetworkInterface.list(
      type: InternetAddressType.IPv4,
      includeLinkLocal: false,
    );
    final addresses = <NetworkAddress>[];
    for (final interface in interfaces) {
      for (final ip in interface.addresses) {
        if (!ip.isLoopback) {
          addresses.add(NetworkAddress(interface.name, ip.address));
        }
      }
    }
    // Physical/private LAN addresses before common VM and VPN adapters.
    addresses.sort((a, b) {
      int rank(NetworkAddress n) =>
          RegExp(
            r'virtual|vmware|vethernet|vpn|wsl',
            caseSensitive: false,
          ).hasMatch(n.name)
          ? 2
          : n.address.startsWith('192.168.')
          ? 0
          : 1;
      return rank(a).compareTo(rank(b));
    });
    return addresses;
  }
}
