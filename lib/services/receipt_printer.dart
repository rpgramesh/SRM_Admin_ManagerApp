import 'dart:convert';

import 'printer_transport_stub.dart'
    if (dart.library.io) 'printer_transport_io.dart' as transport;

/// ESC/POS receipt builder for Epson TM-T88 series (80mm) and compatible
/// network thermal printers. Includes QR code (order id) and CODE128
/// barcode (order id) using native ESC/POS commands.
class ReceiptPrinter {
  static const int _width = 42;

  static String _line(String left, String right) {
    final space = _width - left.length - right.length;
    if (space <= 0) return '$left $right';
    return left + (' ' * space) + right;
  }

  static String receiptText(String orderId, Map<String, dynamic> d) {
    final buffer = StringBuffer()
      ..writeln('DELHI NIGHTS')
      ..writeln('Order #${orderId.substring(0, orderId.length > 8 ? 8 : orderId.length)}')
      ..writeln('------------------------------------------')
      ..writeln('Customer: ${d['customerName'] ?? 'Customer'}');
    final phone = d['customerPhone']?.toString() ?? '';
    if (phone.isNotEmpty) buffer.writeln('Phone: $phone');
    final address = d['customerAddress']?.toString() ?? '';
    if (address.isNotEmpty) buffer.writeln('Address: $address');
    buffer
      ..writeln('Status: ${d['status'] ?? ''}  Payment: ${d['paymentStatus'] ?? ''}')
      ..writeln('Prep: ${d['prepMinutes'] ?? 20} min${d['busyMode'] == true ? ' (Busy)' : ''}')
      ..writeln('------------------------------------------');
    final items = d['items'];
    if (items is List) {
      for (final raw in items) {
        if (raw is! Map) continue;
        final name = raw['name']?.toString() ?? 'Item';
        final qty = (raw['quantity'] as num?)?.toInt() ?? 1;
        final price = (raw['price'] as num?)?.toDouble() ?? 0;
        buffer.writeln(
            _line('$name x$qty', '\$${(price * qty).toStringAsFixed(2)}'));
      }
    }
    buffer.writeln('------------------------------------------');
    final subtotal = (d['subtotal'] as num?)?.toDouble();
    final delivery = (d['deliveryFee'] as num?)?.toDouble();
    final tax = (d['tax'] as num?)?.toDouble();
    final discount = (d['discount'] as num?)?.toDouble() ?? 0;
    final total = (d['totalAmount'] as num?)?.toDouble() ?? 0;
    if (subtotal != null) {
      buffer.writeln(_line('Subtotal', '\$${subtotal.toStringAsFixed(2)}'));
    }
    if (delivery != null) {
      buffer.writeln(_line('Delivery', '\$${delivery.toStringAsFixed(2)}'));
    }
    if (tax != null) buffer.writeln(_line('Tax', '\$${tax.toStringAsFixed(2)}'));
    if (discount > 0) {
      buffer.writeln(_line(
          'Discount ${d['promoCode'] ?? ''}', '-\$${discount.toStringAsFixed(2)}'));
    }
    buffer
      ..writeln(_line('TOTAL', '\$${total.toStringAsFixed(2)}'))
      ..writeln('------------------------------------------')
      ..writeln('Thank you!')
      ..writeln('Order ID: $orderId');
    return buffer.toString();
  }

  static List<int> receiptBytes(String orderId, Map<String, dynamic> d) {
    final bytes = <int>[];
    void add(List<int> b) => bytes.addAll(b);
    void text(String t) => add(latin1.encode(t));

    add([0x1B, 0x40]); // ESC @ initialise
    add([0x1B, 0x61, 0x01]); // centre
    add([0x1B, 0x45, 0x01]); // bold on
    add([0x1D, 0x21, 0x11]); // double width+height
    text('DELHI NIGHTS\n');
    add([0x1D, 0x21, 0x00]);
    text(
        'Order #${orderId.substring(0, orderId.length > 8 ? 8 : orderId.length)}\n');
    add([0x1B, 0x45, 0x00]); // bold off
    add([0x1B, 0x61, 0x00]); // left
    // Body without the duplicated header lines.
    final body = receiptText(orderId, d).split('\n').skip(2).join('\n');
    text('$body\n');

    // QR code with order id: GS ( k
    final qrData = utf8.encode('DELHI-NIGHTS-ORDER:$orderId');
    add([0x1B, 0x61, 0x01]);
    add([0x1D, 0x28, 0x6B, 0x04, 0x00, 0x31, 0x41, 0x32, 0x00]); // model 2
    add([0x1D, 0x28, 0x6B, 0x03, 0x00, 0x31, 0x43, 0x08]); // size 8
    add([0x1D, 0x28, 0x6B, 0x03, 0x00, 0x31, 0x45, 0x31]); // error correction M
    final storeLen = qrData.length + 3;
    add([
      0x1D, 0x28, 0x6B, storeLen & 0xFF, (storeLen >> 8) & 0xFF,
      0x31, 0x50, 0x30, ...qrData,
    ]);
    add([0x1D, 0x28, 0x6B, 0x03, 0x00, 0x31, 0x51, 0x30]); // print QR
    text('\nScan QR for order\n');

    // CODE128 barcode with short order id: GS k 73
    final shortId =
        orderId.substring(0, orderId.length > 16 ? 16 : orderId.length);
    final barcodeData = latin1.encode('{B$shortId');
    add([0x1D, 0x48, 0x02]); // HRI below barcode
    add([0x1D, 0x68, 0x50]); // barcode height
    add([0x1D, 0x77, 0x02]); // barcode width
    add([0x1D, 0x6B, 0x49, barcodeData.length, ...barcodeData]);
    text('\n\n\n');
    add([0x1D, 0x56, 0x42, 0x00]); // partial cut
    return bytes;
  }

  static Future<void> printOrder({
    required String host,
    required int port,
    required String orderId,
    required Map<String, dynamic> data,
    int copies = 1,
  }) async {
    final bytes = receiptBytes(orderId, data);
    for (var i = 0; i < copies; i++) {
      await transport.sendToPrinter(host, port, bytes);
    }
  }

  static Future<void> printTest({required String host, required int port}) {
    return printOrder(
      host: host,
      port: port,
      orderId: 'TEST1234',
      data: {
        'customerName': 'Test Customer',
        'customerPhone': '0400 000 000',
        'status': 'pending',
        'paymentStatus': 'succeeded',
        'prepMinutes': 20,
        'items': [
          {'name': 'Butter Chicken', 'quantity': 1, 'price': 18.99},
          {'name': 'Butter Naan', 'quantity': 2, 'price': 4.49},
        ],
        'subtotal': 27.97,
        'deliveryFee': 40.0,
        'tax': 5.03,
        'totalAmount': 73.0,
      },
    );
  }
}
