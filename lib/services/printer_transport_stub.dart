/// Web stub: browsers cannot open raw TCP sockets to a POS printer.
/// Auto/manual printing needs Admin on Android tablet, Windows, macOS,
/// or a small local print-bridge service on the restaurant network.
Future<void> sendToPrinter(String host, int port, List<int> bytes) async {
  throw UnsupportedError(
    'Direct POS printing is not available in the web browser. '
    'Run Admin on an Android tablet / Windows / Mac on the restaurant '
    'network, or use a local print bridge. Printer target was $host:$port.',
  );
}
