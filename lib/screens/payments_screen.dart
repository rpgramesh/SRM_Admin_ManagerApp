import 'dart:convert';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:http/http.dart' as http;

class PaymentsScreen extends StatefulWidget {
  const PaymentsScreen({super.key});
  @override
  State<PaymentsScreen> createState() => _PaymentsScreenState();
}

class _PaymentsScreenState extends State<PaymentsScreen> {
  String _range = '7d';
  Map<String, dynamic>? _data;
  bool _loading = true;
  String? _error;
  final ScrollController _scroll = ScrollController();

  static String get _baseUrl {
    const configured = String.fromEnvironment('STRIPE_API_BASE_URL');
    if (configured.isNotEmpty) return configured;
    if (kIsWeb) {
      final host = Uri.base.host;
      if (host == 'localhost' || host == '127.0.0.1') {
        return 'http://localhost:4242';
      }
    }
    return 'https://delhinights-payments.vercel.app/delhi';
  }

  String _money(num cents) => 'A\$${(cents / 100).toStringAsFixed(2)}';
  String _date(num seconds) {
    final d = DateTime.fromMillisecondsSinceEpoch((seconds * 1000).toInt());
    return '${d.day}/${d.month}/${d.year} ${d.hour.toString().padLeft(2, '0')}:${d.minute.toString().padLeft(2, '0')}';
  }

  Future<Map<String, String>> _headers() async {
    final token = await FirebaseAuth.instance.currentUser?.getIdToken();
    return {'Content-Type': 'application/json', 'Authorization': 'Bearer $token'};
  }

  @override
  void initState() { super.initState(); _load(); }
  @override
  void dispose() { _scroll.dispose(); super.dispose(); }

  Future<void> _load() async {
    setState(() { _loading = true; _error = null; });
    try {
      final res = await http.get(Uri.parse('$_baseUrl/admin/payments?range=$_range'),
          headers: await _headers()).timeout(const Duration(seconds: 20));
      Map<String, dynamic> data;
      try {
        data = json.decode(res.body) as Map<String, dynamic>;
      } catch (_) {
        throw StateError('Old payment server is running without Payments update. '
            'Stop it with Ctrl+C and start again.');
      }
      if (res.statusCode != 200) throw StateError(data['error']?.toString() ?? 'Could not load payments.');
      _data = data;
    } catch (e) {
      _error = 'Payment server not reachable or payments could not load. '
          'Check https://delhinights-payments.vercel.app/health and Vercel env vars. '
          '${e.toString().replaceFirst('Bad state: ', '')}';
    }
    if (mounted) setState(() => _loading = false);
  }

  Future<void> _refund(Map<String, dynamic> charge) async {
    final refundable = ((charge['amount'] as num) - (charge['amountRefunded'] as num? ?? 0)) / 100;
    final controller = TextEditingController(text: refundable.toStringAsFixed(2));
    final live = _data?['mode'] == 'live';
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Issue refund'),
        content: Column(mainAxisSize: MainAxisSize.min, children: [
          Text('${charge['name'] ?? ''} ${charge['email'] ?? ''}\n'
              '${charge['brand']} \u2022\u2022\u2022\u2022 ${charge['last4']}'),
          if (live) const Padding(padding: EdgeInsets.only(top: 8),
              child: Text('LIVE MODE: this is a real refund.',
                  style: TextStyle(color: Colors.red, fontWeight: FontWeight.w900))),
          const SizedBox(height: 12),
          TextField(controller: controller, keyboardType: TextInputType.number,
              decoration: InputDecoration(labelText: 'Refund amount (max A\$${refundable.toStringAsFixed(2)})')),
        ]),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('Cancel')),
          FilledButton(onPressed: () => Navigator.pop(ctx, true), child: const Text('Refund')),
        ],
      ),
    );
    if (confirmed != true) return;
    final amount = double.tryParse(controller.text.trim()) ?? 0;
    try {
      final res = await http.post(Uri.parse('$_baseUrl/admin/refunds'),
          headers: await _headers(),
          body: json.encode({
            'chargeId': charge['id'],
            'amountCents': (amount * 100).round(),
            'reason': 'requested_by_customer',
            'idempotencyKey': 'refund-${charge['id']}-${(amount * 100).round()}-${DateTime.now().millisecondsSinceEpoch ~/ 60000}',
          })).timeout(const Duration(seconds: 30));
      final data = json.decode(res.body) as Map<String, dynamic>;
      if (res.statusCode != 200) throw StateError(data['error']?.toString() ?? 'Refund failed.');
      final ref = data['reference']?.toString() ?? '';
      if (ref.isNotEmpty) {
        await FirebaseFirestore.instance.collection('orders').doc(ref).set({
          'paymentStatus': 'refunded', 'refundStatus': data['status'],
          'refundAmount': amount, 'refundedAt': FieldValue.serverTimestamp(),
        }, SetOptions(merge: true)).catchError((_) {});
      }
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(content: Text('Refund ${data['status']}: ${_money(data['amount'] as num)}')));
      }
      await _load();
    } catch (e) {
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('$e')));
    }
  }

  Widget _card(String title, IconData icon, List<Widget> children) => Container(
        width: double.infinity, margin: const EdgeInsets.only(bottom: 16),
        padding: const EdgeInsets.fromLTRB(16, 14, 16, 16),
        decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(18),
            border: Border.all(color: const Color(0xFFE3D5B8)),
            boxShadow: const [BoxShadow(color: Color(0x14173D2A), blurRadius: 12, offset: Offset(0, 4))]),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Row(children: [Icon(icon, size: 20, color: const Color(0xFF173D2A)),
            const SizedBox(width: 8),
            Text(title, style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w900, color: Color(0xFF173D2A)))]),
          const SizedBox(height: 12), ...children,
        ]),
      );

  Widget _row(String label, String value, {bool bold = false}) => Padding(
        padding: const EdgeInsets.symmetric(vertical: 3),
        child: Row(mainAxisAlignment: MainAxisAlignment.spaceBetween, children: [
          Text(label, style: const TextStyle(color: Color(0xFF5F6F66))),
          Text(value, style: TextStyle(fontWeight: bold ? FontWeight.w900 : FontWeight.w700,
              color: const Color(0xFF173D2A))),
        ]),
      );

  @override
  Widget build(BuildContext context) {
    final summary = (_data?['summary'] as Map?) ?? {};
    final payouts = ((_data?['payouts'] as List?) ?? []).cast<Map>();
    final charges = ((_data?['charges'] as List?) ?? []).cast<Map>();
    final refunds = ((_data?['refunds'] as List?) ?? []).cast<Map>();
    return Scaffold(
      backgroundColor: const Color(0xFFF7F3EF),
      body: Scrollbar(controller: _scroll, thumbVisibility: true,
        child: SingleChildScrollView(controller: _scroll,
          physics: const AlwaysScrollableScrollPhysics(),
          padding: const EdgeInsets.fromLTRB(20, 20, 20, 40),
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Row(children: [
              const Text('Payments', style: TextStyle(fontSize: 28,
                  fontWeight: FontWeight.w900, color: Color(0xFF173D2A))),
              const SizedBox(width: 12),
              if (_data != null)
                Chip(label: Text(_data!['mode'] == 'live' ? 'Live mode' : 'Test mode'),
                    backgroundColor: const Color(0xFFF3EAD3),
                    side: const BorderSide(color: Color(0xFFE3D5B8))),
              const Spacer(),
              IconButton(onPressed: _load, icon: const Icon(Icons.refresh, color: Color(0xFF173D2A))),
            ]),
            const Text('Stripe balance, payouts, fees and refunds.',
                style: TextStyle(color: Color(0xFF5F6F66))),
            if (_data?['mode'] == 'test')
              const Padding(
                padding: EdgeInsets.only(top: 6),
                child: Text('For Australian domestic fee testing, use Stripe AU test Visa '
                    '4000 0003 6000 0006, any future expiry and CVC. '
                    'Visa 4242 is treated as international for fees.',
                    style: TextStyle(fontSize: 12, color: Color(0xFF5F6F66))),
              ),
            const SizedBox(height: 16),
            Wrap(spacing: 8, children: [
              for (final e in {'today': 'Today', '7d': 'Last 7 days', 'month': 'This month'}.entries)
                ChoiceChip(label: Text(e.value), selected: _range == e.key,
                    onSelected: (_) { setState(() => _range = e.key); _load(); }),
            ]),
            const SizedBox(height: 16),
            if (_loading) const Center(child: CircularProgressIndicator(color: Color(0xFF173D2A)))
            else if (_error != null)
              _card('Payment server', Icons.error_outline, [Text(_error!)])
            else ...[
              _card('Balance', Icons.account_balance_wallet_outlined, [
                _row('Available', _money(_data!['available'] as num), bold: true),
                _row('Pending', _money(_data!['pending'] as num)),
                _row('Payout schedule', '${(_data!['payoutSchedule'] as Map?)?['interval'] ?? 'Automatic'}'),
              ]),
              _card('Summary', Icons.insights_outlined, [
                _row('Payments', '${summary['count'] ?? 0}'),
                _row('Gross', _money(summary['gross'] as num? ?? 0)),
                _row('Stripe fees', '-${_money(summary['fees'] as num? ?? 0)}'),
                _row('Refunds', '-${_money(summary['refunds'] as num? ?? 0)}'),
                const Divider(),
                _row('Net', _money(summary['net'] as num? ?? 0), bold: true),
              ]),
              _card('Payouts', Icons.payments_outlined, [
                if (payouts.isEmpty) const Text('No payouts yet.',
                    style: TextStyle(color: Color(0xFF5F6F66))),
                for (final p in payouts)
                  _row('${_date(p['arrivalDate'] as num)} \u00b7 ${p['status']}',
                      _money(p['amount'] as num)),
              ]),
              _card('Recent payments', Icons.receipt_long_outlined, [
                if (charges.isEmpty) const Text('No payments yet.',
                    style: TextStyle(color: Color(0xFF5F6F66))),
                for (final c in charges)
                  ListTile(
                    contentPadding: EdgeInsets.zero,
                    leading: const Icon(Icons.credit_card, color: Color(0xFF173D2A)),
                    title: Text('${_money(c['amount'] as num)} \u00b7 ${c['brand']} \u2022\u2022\u2022\u2022 ${c['last4']}'
                        '${(c['country'] ?? '').toString().isNotEmpty ? ' \u00b7 ${c['country'] == 'AU' ? 'Australian card' : 'International card (${c['country']})'}' : ''}',
                        style: const TextStyle(fontWeight: FontWeight.w800, color: Color(0xFF173D2A))),
                    subtitle: Text('${_date(c['created'] as num)} \u00b7 ${c['status']}'
                        '${(c['email'] ?? '').toString().isNotEmpty ? ' \u00b7 ${c['email']}' : ''}'
                        '\nFee ${c['fee'] == null ? 'pending' : _money(c['fee'] as num)}'
                        ' \u00b7 Net ${c['net'] == null ? 'pending' : _money(c['net'] as num)}'
                        '${(c['amountRefunded'] as num? ?? 0) > 0 ? ' \u00b7 Refunded ${_money(c['amountRefunded'] as num)}' : ''}'),
                    trailing: (c['status'] == 'succeeded' &&
                            (c['amount'] as num) > (c['amountRefunded'] as num? ?? 0))
                        ? TextButton(onPressed: () => _refund(Map<String, dynamic>.from(c)),
                            child: const Text('Refund'))
                        : null,
                  ),
              ]),
              _card('Refunds', Icons.replay_outlined, [
                if (refunds.isEmpty) const Text('No refunds yet.',
                    style: TextStyle(color: Color(0xFF5F6F66))),
                for (final r in refunds)
                  _row('${_date(r['created'] as num)} \u00b7 ${r['status']}',
                      _money(r['amount'] as num)),
              ]),
            ],
          ]),
        ),
      ),
    );
  }
}
