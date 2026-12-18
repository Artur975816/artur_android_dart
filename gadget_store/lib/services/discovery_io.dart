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
    for (var i = 0; i < 3; i++) {
      socket.send(
        utf8.encode('FIND_GADGET_STORE_36'),
        InternetAddress('255.255.255.255'),
        8083,
      );
      await Future<void>.delayed(const Duration(milliseconds: 500));
    }
    return found.toList();
  } finally {
    socket.close();
  }
}
