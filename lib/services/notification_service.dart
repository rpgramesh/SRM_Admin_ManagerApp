import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';

/// Shared in-app notifications.
/// audience: 'admin' (staff) or 'customer' (userId set, or null = broadcast).
class NotificationService {
  final FirebaseFirestore _db = FirebaseFirestore.instance;

  CollectionReference<Map<String, dynamic>> get _col =>
      _db.collection('notifications');

  /// Compatibility with existing Admin code (sample_data_service).
  Future<void> initialize() async {}

  /// Compatibility with existing dasher assignment flow.
  Future<void> notifyDasherAssigned(dynamic route) async {
    try {
      await _db.collection('dasher_notifications').add({
        'type': 'dasher_assigned',
        'route': route?.toString(),
        'timestamp': FieldValue.serverTimestamp(),
      });
    } catch (_) {}
  }

  Future<void> notifyCustomer({
    required String? userId,
    required String type,
    required String title,
    required String body,
    String? orderId,
    String? dedupeKey,
  }) async {
    final data = {
      'audience': 'customer',
      'userId': userId,
      'type': type,
      'title': title,
      'body': body,
      'orderId': orderId,
      'readBy': <String>[],
      'createdAt': FieldValue.serverTimestamp(),
    };
    if (dedupeKey != null) {
      await _col.doc(dedupeKey).set(data, SetOptions(merge: true));
    } else {
      await _col.add(data);
    }
  }

  Future<void> notifyOrderStatus(String orderId, String status) async {
    try {
      final order = await _db.collection('orders').doc(orderId).get();
      final userId = order.data()?['userId']?.toString();
      if (userId == null || userId.isEmpty) return;
      final short = orderId.substring(0, orderId.length > 8 ? 8 : orderId.length);
      final messages = {
        'pending': ('Order received', 'Order #$short is waiting for confirmation.'),
        'confirmed': ('Order confirmed', 'Order #$short has been confirmed.'),
        'preparing': ('Preparing your order', 'Order #$short is being prepared.'),
        'readyForPickup': ('Ready for pickup', 'Order #$short is ready. Please collect it.'),
        'outForDelivery': ('Out for delivery', 'Order #$short is on its way.'),
        'delivered': ('Delivered', 'Order #$short has been delivered. Enjoy!'),
        'completed': ('Order completed', 'Thanks for ordering from Delhi Nights.'),
        'cancelled': ('Order cancelled', 'Order #$short was cancelled. Contact us for help.'),
      };
      final message = messages[status] ??
          ('Order update', 'Order #$short status: $status.');
      await notifyCustomer(
        userId: userId,
        type: 'order_status',
        title: message.$1,
        body: message.$2,
        orderId: orderId,
        dedupeKey: '${orderId}_status_$status',
      );
    } catch (_) {}
  }

  Stream<List<QueryDocumentSnapshot<Map<String, dynamic>>>> adminStream() {
    return _col
        .where('audience', isEqualTo: 'admin')
        .snapshots()
        .map((s) => s.docs.toList()
          ..sort((a, b) => _date(b.data()).compareTo(_date(a.data()))));
  }

  Future<void> markRead(String docId) async {
    final uid = FirebaseAuth.instance.currentUser?.uid;
    if (uid == null) return;
    await _col.doc(docId).update({
      'readBy': FieldValue.arrayUnion([uid]),
    });
  }

  static DateTime _date(Map<String, dynamic> d) {
    final v = d['createdAt'];
    return v is Timestamp ? v.toDate() : DateTime.fromMillisecondsSinceEpoch(0);
  }
}
