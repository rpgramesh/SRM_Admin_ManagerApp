import 'package:cloud_firestore/cloud_firestore.dart';

/// Phase 3 shared analytics for Performance + Reports.
/// Paid orders only: draft/unpaid checkout carts are excluded.
class OrderAnalytics {
  static bool isPaid(Map<String, dynamic> data) {
    final payment = data['paymentStatus']?.toString();
    return payment == null || payment == 'succeeded';
  }

  static DateTime? orderDate(Map<String, dynamic> data) {
    final value = data['paidAt'] ?? data['createdAt'] ?? data['orderTime'];
    if (value is Timestamp) return value.toDate();
    return null;
  }

  static double total(Map<String, dynamic> data) =>
      (data['totalAmount'] as num?)?.toDouble() ?? 0;

  /// range: today | week | month | all
  static bool inRange(Map<String, dynamic> data, String range) {
    if (range == 'all') return true;
    final date = orderDate(data);
    if (date == null) return false;
    final now = DateTime.now();
    final startOfToday = DateTime(now.year, now.month, now.day);
    switch (range) {
      case 'today':
        return !date.isBefore(startOfToday);
      case 'week':
        return !date.isBefore(startOfToday.subtract(const Duration(days: 6)));
      case 'month':
        return !date.isBefore(DateTime(now.year, now.month, 1));
      default:
        return true;
    }
  }

  static List<QueryDocumentSnapshot<Map<String, dynamic>>> paidInRange(
    List<QueryDocumentSnapshot<Map<String, dynamic>>> docs,
    String range,
  ) {
    final result = docs
        .where((d) => isPaid(d.data()) && inRange(d.data(), range))
        .toList()
      ..sort((a, b) {
        final da = orderDate(a.data()) ?? DateTime(2000);
        final db = orderDate(b.data()) ?? DateTime(2000);
        return db.compareTo(da);
      });
    return result;
  }

  static Map<String, ({int quantity, double revenue})> topItems(
    List<QueryDocumentSnapshot<Map<String, dynamic>>> docs,
  ) {
    final map = <String, ({int quantity, double revenue})>{};
    for (final doc in docs) {
      final items = doc.data()['items'];
      if (items is! List) continue;
      for (final raw in items) {
        if (raw is! Map) continue;
        final name = raw['name']?.toString() ?? 'Unknown';
        final qty = (raw['quantity'] as num?)?.toInt() ?? 1;
        final price = (raw['price'] as num?)?.toDouble() ?? 0;
        final prev = map[name] ?? (quantity: 0, revenue: 0.0);
        map[name] = (
          quantity: prev.quantity + qty,
          revenue: prev.revenue + price * qty,
        );
      }
    }
    return map;
  }

  static String _csvCell(Object? value) {
    final text = '${value ?? ''}'.replaceAll('"', '""');
    return '"$text"';
  }

  static String ordersCsv(
    List<QueryDocumentSnapshot<Map<String, dynamic>>> docs,
  ) {
    final rows = <String>[
      'orderId,date,customer,email,phone,status,paymentStatus,totalAmount,currency,items',
    ];
    for (final doc in docs) {
      final d = doc.data();
      final items = d['items'] is List
          ? (d['items'] as List)
              .map((i) => i is Map
                  ? '${i['name'] ?? ''} x${i['quantity'] ?? 1}'
                  : '$i')
              .join('; ')
          : '';
      rows.add([
        doc.id,
        orderDate(d)?.toIso8601String() ?? '',
        d['customerName'] ?? '',
        d['userEmail'] ?? d['customerEmail'] ?? '',
        d['customerPhone'] ?? '',
        d['status'] ?? '',
        d['paymentStatus'] ?? '',
        total(d).toStringAsFixed(2),
        d['currency'] ?? 'AUD',
        items,
      ].map(_csvCell).join(','));
    }
    return rows.join('\n');
  }

  static String topItemsCsv(
    List<QueryDocumentSnapshot<Map<String, dynamic>>> docs,
  ) {
    final items = topItems(docs).entries.toList()
      ..sort((a, b) => b.value.quantity.compareTo(a.value.quantity));
    final rows = <String>['item,quantity,revenue'];
    for (final e in items) {
      rows.add([
        e.key,
        e.value.quantity,
        e.value.revenue.toStringAsFixed(2),
      ].map(_csvCell).join(','));
    }
    return rows.join('\n');
  }

  static String salesSummaryCsv(
    List<QueryDocumentSnapshot<Map<String, dynamic>>> docs,
    String range,
  ) {
    final sales = docs.fold<double>(0, (sum, d) => sum + total(d.data()));
    final average = docs.isEmpty ? 0.0 : sales / docs.length;
    return [
      'range,paidOrders,sales,averageOrder',
      [
        range,
        docs.length,
        sales.toStringAsFixed(2),
        average.toStringAsFixed(2),
      ].map(_csvCell).join(','),
    ].join('\n');
  }
}
