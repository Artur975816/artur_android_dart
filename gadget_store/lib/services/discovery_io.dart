import 'dart:convert';
import 'dart:io';

Future<List<String>> findStores() async {
  final found = <String>{};
  final socket = await RawDatagramSocket.bind(InternetAddress.anyIPv4, 0);
  try {
    socket.broadcastEnabled = true;
    socket.listen((event) {
      if (event != RawSocketEvent.read) return;
      final packet = socket.receive();
      if (packet == null || packet.port != 8083) return;
      if (utf8.decode(packet.data, allowMalformed: true) == 'GADGET_STORE_36') {
        found.add(packet.address.address);
      }
    }, onError: (Object _) {});
    // A VPN can take the default broadcast route. Also try the common
    // /24 broadcast for each private Wi-Fi or hotspot address.
    final targets = {'255.255.255.255'};
    try {
      for (final adapter in await NetworkInterface.list(
        type: InternetAddressType.IPv4,
      )) {
        for (final ip in adapter.addresses) {
          final bytes = ip.rawAddress;
          if (bytes[0] == 10 ||
              (bytes[0] == 172 && bytes[1] >= 16 && bytes[1] <= 31) ||
              (bytes[0] == 192 && bytes[1] == 168)) {
            targets.add('${bytes.take(3).join('.')}.255');
          }
        }
      }
    } on SocketException {
      // Limited broadcast still works on devices that hide interface details.
    }
    final request = utf8.encode('FIND_GADGET_STORE_36');
    for (var i = 0; i < 3; i++) {
      for (final target in targets) {
        try {
          socket.send(request, InternetAddress(target), 8083);
        } on SocketException {
          continue;
        }
      }
      await Future<void>.delayed(const Duration(milliseconds: 500));
    }
    return found.toList();
  } finally {
    socket.close();
  }
}
