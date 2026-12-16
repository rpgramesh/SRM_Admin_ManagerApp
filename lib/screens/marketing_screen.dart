import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter/material.dart';

import '../services/notification_service.dart';

/// Phase 4: Marketing / Offers builder (Uber Eats Manager style).
/// Writes promo_codes in the format Customer PromoService reads:
/// code, type percentage|fixed_amount|free_delivery, value,
/// minOrderAmount, isActive, expiryDate + validFrom/validUntil.
class MarketingScreen extends StatefulWidget {
  const MarketingScreen({super.key});

  @override
  State<MarketingScreen> createState() => _MarketingScreenState();
}

class _MarketingScreenState extends State<MarketingScreen> {
  final _code = TextEditingController();
  final _title = TextEditingController();
  final _value = TextEditingController(text: '10');
  final _minOrder = TextEditingController(text: '30');
  final _days = TextEditingController(text: '30');
  final _usageLimit = TextEditingController(text: '1');
  final _giftAmount = TextEditingController(text: '25');
  String _lastGiftCode = '';
  String _type = 'percentage';
  String _audience = 'all';
  bool _saving = false;

  static const _types = {
    'percentage': 'Percentage off (%)',
    'fixed_amount': 'Fixed amount off (\$)',
    'free_delivery': 'Free delivery',
  };
  static const _audiences = {
    'all': 'All customers',
    'new': 'New customers',
    'loyalty': 'Loyalty members',
  };

  CollectionReference<Map<String, dynamic>> get _promos =>
      FirebaseFirestore.instance.collection('promo_codes');

  Future<void> _create() async {
    final code = _code.text.trim().toUpperCase();
    if (code.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Enter an offer code, e.g. WELCOME10')),
      );
      return;
    }
    setState(() => _saving = true);
    try {
      final now = DateTime.now();
      final days = int.tryParse(_days.text.trim()) ?? 30;
      final expiry = now.add(Duration(days: days));
      final doc = _promos.doc();
      await doc.set({
        'id': doc.id,
        'code': code,
        'title': _title.text.trim().isEmpty ? code : _title.text.trim(),
        'description': _title.text.trim(),
        'type': _type,
        'value': double.tryParse(_value.text.trim()) ?? 0,
        'minOrderAmount': double.tryParse(_minOrder.text.trim()) ?? 0,
        'maxDiscountAmount': null,
        'isActive': true,
        'audience': _audience,
        'offerType': _type,
        'validFrom': now.millisecondsSinceEpoch,
        'validUntil': expiry.millisecondsSinceEpoch,
        'expiryDate': Timestamp.fromDate(expiry),
        'startsAt': Timestamp.fromDate(now),
        'endsAt': Timestamp.fromDate(expiry),
        'usageLimit': int.tryParse(_usageLimit.text.trim()) ?? 1,
        'usageCount': 0,
        'redeemedCount': 0,
        'applicableCategories': <String>[],
        'excludedItems': <String>[],
        'isFirstOrderOnly': _audience == 'new',
        'iconName': 'local_offer',
        'color': 'green',
        'createdAt': FieldValue.serverTimestamp(),
        'updatedAt': FieldValue.serverTimestamp(),
      });
      try {
        await NotificationService().notifyCustomer(
          userId: null,
          type: 'promo',
          title: 'New offer: $code',
          body: _title.text.trim().isEmpty
              ? 'Use code $code at checkout.'
              : _title.text.trim(),
        );
      } catch (_) {}
      if (!mounted) return;
      _code.clear();
      _title.clear();
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Offer $code created and active')),
      );
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Create offer failed: $e')),
      );
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  Future<void> _createGiftCard() async {
    final amount = double.tryParse(_giftAmount.text.trim()) ?? 0;
    if (amount <= 0) return;
    setState(() => _saving = true);
    try {
      final code =
          'DN${DateTime.now().millisecondsSinceEpoch.toRadixString(36).toUpperCase()}';
      await FirebaseFirestore.instance.collection('gift_cards').add({
        'code': code,
        'title': 'Delhi Nights Gift Card',
        'balance': amount,
        'initialBalance': amount,
        'ownerId': '',
        'expiresAt': Timestamp.fromDate(
            DateTime.now().add(const Duration(days: 365))),
        'createdAt': FieldValue.serverTimestamp(),
        'updatedAt': FieldValue.serverTimestamp(),
      });
      setState(() => _lastGiftCode = code);
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Gift card $code created: A\$$amount')),
      );
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Create gift card failed: $e')),
      );
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  Widget _field(String label, TextEditingController c,
      {TextInputType? keyboard}) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 12),
      child: TextField(
        controller: c,
        keyboardType: keyboard,
        decoration: InputDecoration(
          labelText: label,
          border: const OutlineInputBorder(),
        ),
      ),
    );
  }

  @override
  void dispose() {
    for (final c in [_code, _title, _value, _minOrder, _days, _usageLimit, _giftAmount]) {
      c.dispose();
    }
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return SingleChildScrollView(
      padding: const EdgeInsets.all(20),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Text(
            'Marketing',
            style: TextStyle(fontSize: 28, fontWeight: FontWeight.bold),
          ),
          const SizedBox(height: 4),
          const Text('Create offers customers can use with a promo code at checkout.'),
          const SizedBox(height: 20),
          const Text(
            'Create offer',
            style: TextStyle(fontSize: 20, fontWeight: FontWeight.bold),
          ),
          const SizedBox(height: 12),
          _field('Offer code (e.g. WELCOME10)', _code),
          _field('Title (e.g. 10% off over \$30)', _title),
          DropdownButtonFormField<String>(
            value: _type,
            decoration: const InputDecoration(
              labelText: 'Offer type',
              border: OutlineInputBorder(),
            ),
            items: [
              for (final e in _types.entries)
                DropdownMenuItem(value: e.key, child: Text(e.value)),
            ],
            onChanged: (v) => setState(() => _type = v ?? 'percentage'),
          ),
          const SizedBox(height: 12),
          Row(
            children: [
              Expanded(
                child: _field(
                  _type == 'percentage' ? 'Value (%)' : 'Value (\$)',
                  _value,
                  keyboard: TextInputType.number,
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: _field('Minimum order (\$)', _minOrder,
                    keyboard: TextInputType.number),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: _field('Valid days', _days,
                    keyboard: TextInputType.number),
              ),
            ],
          ),
          _field('Uses per customer (1 = once only)', _usageLimit,
              keyboard: TextInputType.number),
          DropdownButtonFormField<String>(
            value: _audience,
            decoration: const InputDecoration(
              labelText: 'Audience',
              border: OutlineInputBorder(),
            ),
            items: [
              for (final e in _audiences.entries)
                DropdownMenuItem(value: e.key, child: Text(e.value)),
            ],
            onChanged: (v) => setState(() => _audience = v ?? 'all'),
          ),
          const SizedBox(height: 16),
          SizedBox(
            width: double.infinity,
            child: ElevatedButton(
              onPressed: _saving ? null : _create,
              child: Text(_saving ? 'Creating...' : 'Create active offer'),
            ),
          ),
          const SizedBox(height: 24),
          const Text(
            'Create gift card',
            style: TextStyle(fontSize: 20, fontWeight: FontWeight.bold),
          ),
          const SizedBox(height: 12),
          _field('Gift card amount (\$)', _giftAmount,
              keyboard: TextInputType.number),
          SizedBox(
            width: double.infinity,
            child: ElevatedButton(
              onPressed: _saving ? null : _createGiftCard,
              child: const Text('Create gift card code'),
            ),
          ),
          if (_lastGiftCode.isNotEmpty)
            Padding(
              padding: const EdgeInsets.only(top: 10),
              child: SelectableText(
                'New gift card code: $_lastGiftCode',
                style: const TextStyle(
                    fontSize: 18, fontWeight: FontWeight.bold),
              ),
            ),
          const SizedBox(height: 24),
          const Text(
            'Gift cards',
            style: TextStyle(fontSize: 20, fontWeight: FontWeight.bold),
          ),
          const SizedBox(height: 8),
          StreamBuilder<QuerySnapshot<Map<String, dynamic>>>(
            stream: FirebaseFirestore.instance
                .collection('gift_cards')
                .snapshots(),
            builder: (context, snapshot) {
              if (snapshot.hasError) {
                return Text('Gift cards error: ${snapshot.error}');
              }
              if (!snapshot.hasData) {
                return const CircularProgressIndicator();
              }
              final docs = snapshot.data!.docs.toList()
                ..sort((a, b) => '${b.data()['code'] ?? ''}'
                    .compareTo('${a.data()['code'] ?? ''}'));
              if (docs.isEmpty) return const Text('No gift cards yet.');
              return Column(
                children: [
                  for (final doc in docs)
                    Card(
                      child: ListTile(
                        leading: const Icon(Icons.card_giftcard_outlined),
                        title: Text('${doc.data()['code'] ?? ''}'),
                        subtitle: Text(
                          'Balance A\$${((doc.data()['balance'] as num?)?.toDouble() ?? 0).toStringAsFixed(2)}'
                          ' - ${doc.data()['source'] ?? 'admin'}'
                          ' - owner ${('${doc.data()['ownerId'] ?? ''}').isEmpty ? 'unclaimed' : doc.data()['ownerId']}',
                        ),
                        trailing: Text(
                          ((doc.data()['balance'] as num?)?.toDouble() ?? 0) > 0
                              ? 'Active'
                              : 'Used',
                        ),
                      ),
                    ),
                ],
              );
            },
          ),
          const SizedBox(height: 24),
          const Text(
            'Offers',
            style: TextStyle(fontSize: 20, fontWeight: FontWeight.bold),
          ),
          const SizedBox(height: 8),
          StreamBuilder<QuerySnapshot<Map<String, dynamic>>>(
            stream: _promos.snapshots(),
            builder: (context, snapshot) {
              if (snapshot.hasError) {
                return Text('Offers error: ${snapshot.error}');
              }
              if (!snapshot.hasData) {
                return const CircularProgressIndicator();
              }
              final docs = snapshot.data!.docs.toList()
                ..sort((a, b) => '${a.data()['code'] ?? ''}'
                    .compareTo('${b.data()['code'] ?? ''}'));
              if (docs.isEmpty) return const Text('No offers yet.');
              return Column(
                children: [
                  for (final doc in docs)
                    Card(
                      child: ListTile(
                        leading: const Icon(Icons.local_offer_outlined),
                        title: Text(
                          '${doc.data()['code'] ?? ''} - ${doc.data()['title'] ?? ''}',
                        ),
                        subtitle: Text(
                          '${doc.data()['type'] ?? ''} ${doc.data()['value'] ?? ''}'
                          ' - min \$${doc.data()['minOrderAmount'] ?? 0}'
                          ' - ${doc.data()['audience'] ?? 'all'}'
                          ' - used ${doc.data()['redeemedCount'] ?? doc.data()['usageCount'] ?? 0}',
                        ),
                        trailing: Switch(
                          value: doc.data()['isActive'] != false,
                          onChanged: (v) async {
                            try {
                              await doc.reference.update({
                                'isActive': v,
                                'updatedAt': FieldValue.serverTimestamp(),
                              });
                            } catch (e) {
                              if (!context.mounted) return;
                              ScaffoldMessenger.of(context).showSnackBar(
                                SnackBar(content: Text('Update failed: $e')),
                              );
                            }
                          },
                        ),
                      ),
                    ),
                ],
              );
            },
          ),
        ],
      ),
    );
  }
}
