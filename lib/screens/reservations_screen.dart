import 'package:flutter/material.dart';
import 'package:cloud_firestore/cloud_firestore.dart';

class ReservationsScreen extends StatefulWidget {
  const ReservationsScreen({super.key});
  @override
  State<ReservationsScreen> createState() => _ReservationsScreenState();
}

class _ReservationsScreenState extends State<ReservationsScreen> {
  String _filter = 'all';

  Future<void> _setStatus(DocumentSnapshot<Map<String, dynamic>> doc, String status) async {
    final data = doc.data() ?? const <String, dynamic>{};
    await doc.reference.update({'status': status, 'updatedAt': FieldValue.serverTimestamp()});
    if (status == 'completed' || status == 'cancelled') {
      final lockId = data['tableLockId'];
      if (lockId is String && lockId.isNotEmpty) {
        try { await FirebaseFirestore.instance.collection('tableLocks').doc(lockId).delete(); } catch (_) {}
      }
    }
    final userId = data['userId'];
    if (userId is String && userId.isNotEmpty) {
      try {
        await FirebaseFirestore.instance.collection('notifications').add({
          'audience': 'customer', 'userId': userId, 'type': 'reservation',
          'title': status == 'confirmed' ? 'Table reservation confirmed'
              : status == 'cancelled' ? 'Table reservation cancelled'
              : 'Table reservation update',
          'body': 'Your table for ${data['partySize'] ?? ''} on ${data['date'] ?? ''} at ${data['time'] ?? ''} is $status.',
          'orderId': doc.id, 'readBy': <String>[],
          'createdAt': FieldValue.serverTimestamp(),
        });
      } catch (_) {}
    }
    if (mounted) {
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('Reservation $status')));
    }
  }

  Color _statusColor(String s) => switch (s) {
        'confirmed' => Colors.green,
        'cancelled' => Colors.red,
        'completed' => Colors.blueGrey,
        _ => Colors.orange,
      };

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: const Color(0xFFF7F3EF),
      appBar: AppBar(backgroundColor: Colors.transparent, elevation: 0,
          title: const Text('Reservations', style: TextStyle(fontWeight: FontWeight.w800, color: Color(0xFF30221E)))),
      body: Column(children: [
        SingleChildScrollView(scrollDirection: Axis.horizontal, padding: const EdgeInsets.fromLTRB(16, 4, 16, 8),
          child: Row(children: ['all', 'pending', 'confirmed', 'completed', 'cancelled'].map((f) =>
            Padding(padding: const EdgeInsets.only(right: 8), child: ChoiceChip(
              label: Text(f[0].toUpperCase() + f.substring(1)), selected: _filter == f,
              onSelected: (_) => setState(() => _filter = f)))).toList())),
        Expanded(child: StreamBuilder<QuerySnapshot<Map<String, dynamic>>>(
          stream: FirebaseFirestore.instance.collection('reservations')
              .orderBy('reservationAt', descending: false).snapshots(),
          builder: (context, snap) {
            if (snap.hasError) return Center(child: Text('Could not load reservations: ${snap.error}'));
            if (!snap.hasData) return const Center(child: CircularProgressIndicator());
            final docs = snap.data!.docs.where((d) =>
                _filter == 'all' || (d.data()['status'] ?? 'pending') == _filter).toList();
            if (docs.isEmpty) return const Center(child: Text('No reservations yet.'));
            return ListView.builder(padding: const EdgeInsets.fromLTRB(16, 0, 16, 16),
              itemCount: docs.length, itemBuilder: (context, i) {
                final doc = docs[i]; final d = doc.data();
                final status = (d['status'] ?? 'pending').toString();
                final items = (d['items'] as List?) ?? const [];
                final total = (d['itemsTotal'] as num?)?.toDouble() ?? 0;
                return Card(margin: const EdgeInsets.only(bottom: 12), shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
                  child: Padding(padding: const EdgeInsets.all(16), child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                    Row(children: [
                      Expanded(child: Text('${d['customerName'] ?? 'Guest'} - Table ${d['tableNumber'] ?? '-'} for ${d['partySize'] ?? ''}',
                          style: const TextStyle(fontSize: 17, fontWeight: FontWeight.w800))),
                      Chip(label: Text(status.toUpperCase(), style: const TextStyle(color: Colors.white, fontSize: 11, fontWeight: FontWeight.w800)),
                          backgroundColor: _statusColor(status), visualDensity: VisualDensity.compact),
                    ]),
                    const SizedBox(height: 4),
                    Text('📅 ${d['date'] ?? ''}   🕐 ${d['time'] ?? ''}   ⏱ ${d['durationMinutes'] ?? 90} min', style: const TextStyle(fontWeight: FontWeight.w700)),
                    Text('📞 ${d['customerPhone'] ?? ''}   ✉️ ${d['customerEmail'] ?? ''}',
                        style: const TextStyle(color: Color(0xFF735A52))),
                    Text('💳 Payment: ${d['paymentMethod'] == 'pay_now' ? 'Paid online' : d['paymentMethod'] == 'cash' ? 'Pay by cash' : 'Pay at counter'} - ${(d['paymentStatus'] ?? 'unpaid').toString().toUpperCase()}',
                        style: TextStyle(fontWeight: FontWeight.w800, color: d['paymentStatus'] == 'paid' ? Colors.green : Colors.orange)),
                    if ((d['specialRequests'] ?? '').toString().isNotEmpty)
                      Text('📝 ${d['specialRequests']}', style: const TextStyle(color: Color(0xFF735A52))),
                    if (items.isNotEmpty) ...[
                      const Divider(),
                      const Text('Pre-order items - keep ready on arrival', style: TextStyle(fontWeight: FontWeight.w800)),
                      ...items.map((raw) {
                        final it = Map<String, dynamic>.from(raw as Map);
                        return Row(mainAxisAlignment: MainAxisAlignment.spaceBetween, children: [
                          Text('${it['name']} x${it['quantity']}'),
                          Text('A\$${((it['total'] as num?)?.toDouble() ?? 0).toStringAsFixed(2)}'),
                        ]);
                      }),
                      Row(mainAxisAlignment: MainAxisAlignment.spaceBetween, children: [
                        const Text('Items total (pay at restaurant)', style: TextStyle(fontWeight: FontWeight.w800)),
                        Text('A\$${total.toStringAsFixed(2)}', style: const TextStyle(fontWeight: FontWeight.w900, color: Color(0xFFB63D12))),
                      ]),
                    ],
                    const SizedBox(height: 10),
                    Wrap(spacing: 8, children: [
                      if (status != 'confirmed')
                        FilledButton(onPressed: () => _setStatus(doc, 'confirmed'), child: const Text('Confirm')),
                      if (status == 'confirmed' || status == 'pending')
                        FilledButton(onPressed: () => _setStatus(doc, 'completed'), child: const Text('Release Table')),
                      if (status != 'cancelled')
                        OutlinedButton(onPressed: () => _setStatus(doc, 'cancelled'),
                            child: const Text('Cancel', style: TextStyle(color: Colors.red))),
                    ]),
                  ])));
              });
          })),
      ]),
    );
  }
}
