import 'package:flutter/material.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:qr_flutter/qr_flutter.dart';
import 'package:url_launcher/url_launcher.dart';

class ReservationsScreen extends StatefulWidget {
  const ReservationsScreen({super.key});
  @override
  State<ReservationsScreen> createState() => _ReservationsScreenState();
}

class _ReservationsScreenState extends State<ReservationsScreen> {
  String _filter = 'all';
  bool _showManageTables = false;

  Future<void> _releaseTable(DocumentSnapshot<Map<String, dynamic>> doc) async {
    final data = doc.data() ?? const <String, dynamic>{};
    if (data['paymentStatus'] == 'paid') {
      await _setStatus(doc, 'completed');
      return;
    }
    final method = await showDialog<String>(context: context, builder: (context) => AlertDialog(
      title: const Text('Release Table - Payment'),
      content: Text('Payable total A\$${((data['payableTotal'] as num?)?.toDouble() ?? 0).toStringAsFixed(2)}.\nHow did the customer pay?'),
      actions: [
        TextButton(onPressed: () => Navigator.pop(context), child: const Text('Cancel')),
        FilledButton(onPressed: () => Navigator.pop(context, 'counter'), child: const Text('Paid at Counter')),
      ]));
    if (method == null) return;
    await doc.reference.update({'paymentMethod': method, 'paymentStatus': 'paid',
        'paidAt': FieldValue.serverTimestamp()});
    await _setStatus(doc, 'completed');
  }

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
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(status == 'completed' ? 'Table released' : status == 'confirmed' ? 'Reservation confirmed' : 'Reservation cancelled')));
    }
  }

  Color _statusColor(String s) => switch (s) {
        'confirmed' => Colors.green,
        'cancelled' => Colors.red,
        'completed' => Colors.blueGrey,
        _ => Colors.orange,
      };


  Future<void> _editTable([DocumentSnapshot<Map<String, dynamic>>? doc]) async {
    final data = doc?.data() ?? const <String, dynamic>{};
    final numberCtrl = TextEditingController(text: '${data['number'] ?? ''}');
    final capacityCtrl = TextEditingController(text: '${data['capacity'] ?? 4}');
    bool active = data['active'] != false;
    final ok = await showDialog<bool>(context: context, builder: (context) =>
      StatefulBuilder(builder: (context, setLocal) => AlertDialog(
        title: Text(doc == null ? 'Add Table' : 'Edit Table'),
        content: Column(mainAxisSize: MainAxisSize.min, children: [
          TextField(controller: numberCtrl, keyboardType: TextInputType.number,
              decoration: const InputDecoration(labelText: 'Table number')),
          TextField(controller: capacityCtrl, keyboardType: TextInputType.number,
              decoration: const InputDecoration(labelText: 'Capacity (people)')),
          SwitchListTile(title: const Text('Active'), value: active,
              onChanged: (v) => setLocal(() => active = v)),
        ]),
        actions: [
          if (doc != null) TextButton(onPressed: () async {
            await doc.reference.delete();
            if (context.mounted) Navigator.pop(context, false);
          }, child: const Text('Delete', style: TextStyle(color: Colors.red))),
          TextButton(onPressed: () => Navigator.pop(context, false), child: const Text('Cancel')),
          FilledButton(onPressed: () => Navigator.pop(context, true), child: const Text('Save')),
        ])));
    if (ok != true) return;
    final number = int.tryParse(numberCtrl.text.trim());
    final capacity = int.tryParse(capacityCtrl.text.trim());
    if (number == null || capacity == null || capacity < 1) return;
    final col = FirebaseFirestore.instance.collection('restaurantTables');
    if (doc == null) {
      await col.doc('table$number').set({'number': number, 'capacity': capacity, 'active': active,
          'updatedAt': FieldValue.serverTimestamp()});
    } else {
      await doc.reference.update({'number': number, 'capacity': capacity, 'active': active,
          'updatedAt': FieldValue.serverTimestamp()});
    }
  }

  void _showTableQr(Object? number) {
    showDialog(context: context, builder: (context) => AlertDialog(
      backgroundColor: const Color(0xFFFFFBF2),
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20),
          side: const BorderSide(color: Color(0xFFE3D5B8))),
      title: Text('Table $number QR Code', textAlign: TextAlign.center,
          style: const TextStyle(fontWeight: FontWeight.w900, color: Color(0xFF173D2A))),
      content: SizedBox(width: 280, child: Column(mainAxisSize: MainAxisSize.min, children: [
        SizedBox(width: 240, height: 240, child: QrImageView(
            data: 'DELHINIGHTS_TABLE:$number', size: 240,
            backgroundColor: Colors.white)),
        const SizedBox(height: 12),
        Text('Delhi Nights - Table $number', style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w900, color: Color(0xFF173D2A))),
        const Text('Scan with Delhi Nights app to book this table',
            textAlign: TextAlign.center),
        const SizedBox(height: 8),
        const Text('Print this QR code and stick it on the table.',
            style: TextStyle(color: Colors.grey), textAlign: TextAlign.center),
      ])),
      actions: [ElevatedButton(onPressed: () => Navigator.pop(context), style: ElevatedButton.styleFrom(backgroundColor: const Color(0xFF173D2A), foregroundColor: Colors.white, shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(999))), child: const Text('Close'))],
    ));
  }

  Widget _manageTables() {
    return Card(color: Colors.white, elevation: 0, margin: const EdgeInsets.fromLTRB(16, 0, 16, 8),
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(18),
          side: const BorderSide(color: Color(0xFFE3D5B8))),
      child: ExpansionTile(initiallyExpanded: true,
        iconColor: const Color(0xFF173D2A), collapsedIconColor: const Color(0xFF173D2A),
        title: const Text('Manage Tables', style: TextStyle(fontWeight: FontWeight.w800, color: Color(0xFF173D2A))),
        subtitle: const Text('Add tables and set capacity. Customer app updates automatically.'),
        children: [
          StreamBuilder<QuerySnapshot<Map<String, dynamic>>>(
            stream: FirebaseFirestore.instance.collection('restaurantTables').orderBy('number').snapshots(),
            builder: (context, snap) {
              final docs = snap.data?.docs ?? const [];
              if (docs.isEmpty) {
                return const Padding(padding: EdgeInsets.all(12),
                  child: Text('No tables configured yet. Customer cannot book a table until you add tables below.'));
              }
              return Column(children: docs.map((d) {
                final data = d.data();
                return ListTile(dense: true,
                  title: Text('Table ${data['number']} - ${data['capacity']} people${data['active'] == false ? ' (inactive)' : ''}'),
                  trailing: Row(mainAxisSize: MainAxisSize.min, children: [
                    IconButton(icon: const Icon(Icons.qr_code_2), tooltip: 'Table QR code',
                        onPressed: () => _showTableQr(data['number'])),
                    const Icon(Icons.edit_outlined),
                  ]),
                  onTap: () => _editTable(d));
              }).toList());
            }),
          Padding(padding: const EdgeInsets.all(12), child: FilledButton.icon(
              style: FilledButton.styleFrom(backgroundColor: const Color(0xFF173D2A),
                  foregroundColor: Colors.white,
                  shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(999))),
              onPressed: () => _editTable(), icon: const Icon(Icons.add), label: const Text('Add Table'))),
        ]));
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: const Color(0xFFF7F3EF),
      appBar: AppBar(backgroundColor: Colors.transparent, elevation: 0,
          title: const Text('Reservations', style: TextStyle(fontWeight: FontWeight.w800, color: Color(0xFF173D2A))),
          actions: [
            Padding(padding: const EdgeInsets.only(right: 12), child: IconButton.filled(
              tooltip: _showManageTables ? 'Hide Manage Tables' : 'Manage Tables',
              style: IconButton.styleFrom(backgroundColor: const Color(0xFF173D2A),
                  foregroundColor: Colors.white),
              icon: Icon(_showManageTables ? Icons.close : Icons.add),
              onPressed: () => setState(() => _showManageTables = !_showManageTables),
            )),
          ]),
      body: Column(children: [
        if (_showManageTables) _manageTables(),
        SingleChildScrollView(scrollDirection: Axis.horizontal, padding: const EdgeInsets.fromLTRB(16, 4, 16, 8),
          child: Row(children: ['all', 'pending', 'confirmed', 'completed', 'cancelled'].map((f) =>
            Padding(padding: const EdgeInsets.only(right: 8), child: ChoiceChip(
              label: Row(mainAxisSize: MainAxisSize.min, children: [
                Icon(switch (f) {
                  'pending' => Icons.schedule,
                  'confirmed' => Icons.check_circle,
                  'completed' => Icons.done_all,
                  'cancelled' => Icons.cancel,
                  _ => Icons.list_alt,
                }, size: 16,
                    color: _filter == f ? Colors.white
                        : f == 'all' ? const Color(0xFF173D2A) : _statusColor(f)),
                const SizedBox(width: 6),
                Text(f[0].toUpperCase() + f.substring(1)),
              ]), selected: _filter == f,
              selectedColor: const Color(0xFF173D2A), backgroundColor: Colors.white,
              showCheckmark: false,
              labelStyle: TextStyle(color: _filter == f ? Colors.white : const Color(0xFF173D2A),
                  fontWeight: FontWeight.w700),
              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(999),
                  side: const BorderSide(color: Color(0xFFE3D5B8))),
              onSelected: (_) => setState(() => _filter = f)))).toList())),
        Expanded(child: StreamBuilder<QuerySnapshot<Map<String, dynamic>>>(
          stream: FirebaseFirestore.instance.collection('reservations')
              .orderBy('createdAt', descending: true).snapshots(),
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
                return Card(color: Colors.white, elevation: 0, margin: const EdgeInsets.only(bottom: 12), shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(18), side: const BorderSide(color: Color(0xFFE7C7BE))),
                  child: Padding(padding: const EdgeInsets.all(16), child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                    Row(children: [
                      Expanded(child: Text('${d['customerName'] ?? 'Guest'} - Table ${d['tableNumber'] ?? '-'} for ${d['partySize'] ?? ''}',
                          style: const TextStyle(fontSize: 17, fontWeight: FontWeight.w800))),
                      Chip(label: Text(status.toUpperCase(), style: const TextStyle(color: Colors.white, fontSize: 11, fontWeight: FontWeight.w800)),
                          backgroundColor: _statusColor(status), visualDensity: VisualDensity.compact),
                    ]),
                    const SizedBox(height: 4),
                    Text('📅 ${d['date'] ?? ''}   🕐 ${d['time'] ?? ''}   ⏱ ${d['durationMinutes'] ?? 90} min', style: const TextStyle(fontWeight: FontWeight.w700)),
                    const SizedBox(height: 6),
                    Wrap(spacing: 14, children: [
                      InkWell(
                        onTap: () async {
                          final phone = (d['customerPhone'] ?? '').toString().replaceAll(' ', '');
                          if (phone.isEmpty) return;
                          final uri = Uri(scheme: 'tel', path: phone);
                          if (await canLaunchUrl(uri)) await launchUrl(uri);
                        },
                        child: Text('📞 ${d['customerPhone'] ?? ''}',
                            style: const TextStyle(color: Color(0xFFB63D12), fontWeight: FontWeight.w800,
                                decoration: TextDecoration.underline)),
                      ),
                      InkWell(
                        onTap: () async {
                          final email = (d['customerEmail'] ?? '').toString();
                          if (email.isEmpty) return;
                          final uri = Uri(scheme: 'mailto', path: email);
                          if (await canLaunchUrl(uri)) await launchUrl(uri);
                        },
                        child: Text('✉️ ${d['customerEmail'] ?? ''}',
                            style: const TextStyle(color: Color(0xFF735A52), decoration: TextDecoration.underline)),
                      ),
                    ]),
                    const SizedBox(height: 8),
                    Container(width: double.infinity, padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
                      decoration: BoxDecoration(
                        color: d['paymentStatus'] == 'paid' ? const Color(0xFFE8F5E9) : const Color(0xFFFDECEA),
                        borderRadius: BorderRadius.circular(10)),
                      child: Text('💳 ${d['paymentMethod'] == 'pay_now' ? 'Paid online' : d['paymentMethod'] == 'cash' ? 'Pay by cash' : 'Pay at counter'} - ${(d['paymentStatus'] ?? 'unpaid').toString().toUpperCase()}',
                        style: TextStyle(fontWeight: FontWeight.w800, color: d['paymentStatus'] == 'paid' ? Colors.green : Colors.red))),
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
                      if (((d['promoDiscount'] as num?)?.toDouble() ?? 0) > 0)
                        Row(mainAxisAlignment: MainAxisAlignment.spaceBetween, children: [Text('Discount (${d['promoCode']})'), Text('-A\$${((d['promoDiscount'] as num).toDouble()).toStringAsFixed(2)}')]),
                      if (((d['memberMoneyDiscount'] as num?)?.toDouble() ?? 0) > 0)
                        Row(mainAxisAlignment: MainAxisAlignment.spaceBetween, children: [const Text('Discount (Member money)'), Text('-A\$${((d['memberMoneyDiscount'] as num).toDouble()).toStringAsFixed(2)}')]),
                      if (((d['giftCardDiscount'] as num?)?.toDouble() ?? 0) > 0)
                        Row(mainAxisAlignment: MainAxisAlignment.spaceBetween, children: [const Text('Discount (Gift card)'), Text('-A\$${((d['giftCardDiscount'] as num).toDouble()).toStringAsFixed(2)}')]),
                      Row(mainAxisAlignment: MainAxisAlignment.spaceBetween, children: [
                        const Text('Payable total', style: TextStyle(fontWeight: FontWeight.w800)),
                        Text('A\$${((d['payableTotal'] as num?)?.toDouble() ?? total).toStringAsFixed(2)}', style: const TextStyle(fontWeight: FontWeight.w900, color: Color(0xFFB63D12))),
                      ]),
                    ],
                    const SizedBox(height: 10),
                    if (status == 'pending')
                      Row(children: [
                        Expanded(child: FilledButton(
                          style: FilledButton.styleFrom(backgroundColor: const Color(0xFF9A3412)),
                          onPressed: () => _setStatus(doc, 'confirmed'), child: const Text('Confirm'))),
                        const SizedBox(width: 10),
                        Expanded(child: OutlinedButton(onPressed: () => _setStatus(doc, 'cancelled'),
                            child: const Text('Cancel', style: TextStyle(color: Colors.red)))),
                      ]),
                    if (status == 'confirmed')
                      SizedBox(width: double.infinity, child: FilledButton(
                        style: FilledButton.styleFrom(backgroundColor: const Color(0xFF9A3412)),
                        onPressed: () => _releaseTable(doc), child: const Text('Release Table'))),
                  ])));
              });
          })),
      ]),
    );
  }
}
