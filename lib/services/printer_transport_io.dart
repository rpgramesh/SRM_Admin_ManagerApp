import 'dart:io';

/// Network ESC/POS transport (Ethernet/Wi-Fi printer, usually port 9100).
Future<void> sendToPrinter(String host, int port, List<int> bytes) async {
  final socket = await Socket.connect(
    host,
    port,
    timeout: const Duration(seconds: 8),
  );
  try {
    socket.add(bytes);
    await socket.flush();
  } finally {
    await socket.close();
  }
}
