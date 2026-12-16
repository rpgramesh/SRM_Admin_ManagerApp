import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter/material.dart';

import '../services/browser_print.dart';
import '../services/order_analytics.dart';
import '../services/receipt_printer.dart';

/// POS printer settings + manual print/reprint.
/// Target: network ESC/POS printer (Epson TM-T88 with Ethernet, port 9100).
/// Serial-only printers need an Ethernet interface card or a print bridge.
class PrinterSettingsScreen extends StatefulWidget {
  const PrinterSettingsScreen({super.key});

  @override
  State<PrinterSettingsScreen> createState() => _PrinterSettingsScreenState();
}

class _PrinterSettingsScreenState extends State<PrinterSettingsScreen> {
  final _ip = TextEditingController();
  final _port = TextEditingController(text: '9100');
  final _copies = TextEditingController(text: '1');
  bool _autoPrint = false;
  bool _loaded = false;
  bool _busy = false;

  DocumentReference<Map<String, dynamic>> get _settings =>
      FirebaseFirestore.instance.collection('storeSettings').doc('main');

  void _load(Map<String, dynamic> d) {
    if (_loaded) return;
    _loaded = true;
    _ip.text = d['printerIp']?.toString() ?? '';
    _port.text = '${(d['printerPort'] as num?)?.toInt() ?? 9100}';
    _copies.text = '${(d['printerCopies'] as num?)?.toInt() ?? 1}';
    _autoPrint = d['printerAutoPrint'] == true;
  }

  Future<void> _save({bool quiet = false}) async {
    await _settings.set({
      'printerIp': _ip.text.trim(),
      'printerPort': int.tryParse(_port.text.trim()) ?? 9100,
      'printerCopies': int.tryParse(_copies.text.trim()) ?? 1,
      'printerAutoPrint': _autoPrint,
      'updatedAt': FieldValue.serverTimestamp(),
    }, SetOptions(merge: true));
    if (!mounted || quiet) return;
    ScaffoldMessenger.of(context).showSnackBar(
      const SnackBar(content: Text('Printer settings saved')),
    );
  }

  Future<void> _run(Future<void> Function() action, String ok) async {
    if (_ip.text.trim().isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Enter printer IP address first')),
      );
      return;
    }
    setState(() => _busy = true);
    try {
      await _save(quiet: true);
      await action();
      if (!mounted) return;
      ScaffoldMessenger.of(context)
          .showSnackBar(SnackBar(content: Text(ok)));
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Print failed: $e'), duration: const Duration(seconds: 8)),
      );
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  int get _portValue => int.tryParse(_port.text.trim()) ?? 9100;
  int get _copiesValue => int.tryParse(_copies.text.trim()) ?? 1;

  @override
  void dispose() {
    _ip.dispose();
    _port.dispose();
    _copies.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return StreamBuilder<DocumentSnapshot<Map<String, dynamic>>>(
      stream: _settings.snapshots(),
      builder: (context, snapshot) {
        if (snapshot.hasError) {
          return Center(child: Text('Printer settings error: ${snapshot.error}'));
        }
        if (!snapshot.hasData) {
          return const Center(child: CircularProgressIndicator());
        }
        _load(snapshot.data!.data() ?? {});

        return SingleChildScrollView(
          padding: const EdgeInsets.all(20),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const Text(
                'POS Printer',
                style: TextStyle(fontSize: 28, fontWeight: FontWeight.bold),
              ),
              const SizedBox(height: 4),
              const Text(
                'Network ESC/POS printer, e.g. Epson TM-T88 with Ethernet. '
                'Receipt includes QR code + barcode with order ID. '
                'Serial-only printers need an Ethernet card or print bridge. '
                'Direct printing works from Admin on Android/Windows/Mac, '
                'not from the web browser.',
              ),
              const SizedBox(height: 16),
              Card(
                child: Padding(
                  padding: const EdgeInsets.all(16),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      const Text('HP / USB printer (browser print)',
                          style: TextStyle(
                              fontSize: 18, fontWeight: FontWeight.bold)),
                      const SizedBox(height: 6),
                      const Text(
                          'For HP DeskJet USB printers: no IP address needed. '
                          'Use the browser print button on a recent order below, '
                          'then choose your HP printer in Chrome print dialog.'),
                      const SizedBox(height: 12),
                      ElevatedButton.icon(
                        onPressed: () async {
                          try {
                            await browserPrintText(
                              'Delhi Nights test receipt',
                              'DELHI NIGHTS\n'
                              'HP browser print test\n'
                              '------------------------------------------\n'
                              'Printer connected successfully.\n'
                              'Thank you!',
                            );
                          } catch (e) {
                            if (!context.mounted) return;
                            ScaffoldMessenger.of(context).showSnackBar(
                              SnackBar(content: Text('Browser print failed: $e')),
                            );
                          }
                        },
                        icon: const Icon(Icons.print_outlined),
                        label: const Text('Print HP test receipt'),
                      ),
                    ],
                  ),
                ),
              ),
              const SizedBox(height: 20),
              TextField(
                controller: _ip,
                decoration: const InputDecoration(
                  labelText: 'Printer IP (e.g. 192.168.1.100)',
                  border: OutlineInputBorder(),
                ),
              ),
              const SizedBox(height: 12),
              Row(
                children: [
                  Expanded(
                    child: TextField(
                      controller: _port,
                      keyboardType: TextInputType.number,
                      decoration: const InputDecoration(
                        labelText: 'Port',
                        border: OutlineInputBorder(),
                      ),
                    ),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: TextField(
                      controller: _copies,
                      keyboardType: TextInputType.number,
                      decoration: const InputDecoration(
                        labelText: 'Copies',
                        border: OutlineInputBorder(),
                      ),
                    ),
                  ),
                ],
              ),
              SwitchListTile(
                title: const Text('Auto-print new paid orders'),
                subtitle: const Text(
                    'When Admin is running, new pending paid orders print once and are marked printed'),
                value: _autoPrint,
                onChanged: (v) async {
                  setState(() => _autoPrint = v);
                  await _save(quiet: true);
                  if (!context.mounted) return;
                  ScaffoldMessenger.of(context).showSnackBar(
                    SnackBar(
                        content:
                            Text('Auto-print ${v ? 'ON' : 'OFF'} saved')),
                  );
                },
              ),
              Row(
                children: [
                  Expanded(
                    child: ElevatedButton(
                      onPressed: _busy ? null : () => _save(),
                      child: const Text('Save printer settings'),
                    ),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: OutlinedButton(
                      onPressed: _busy
                          ? null
                          : () => _run(
                                () => ReceiptPrinter.printTest(
                                    host: _ip.text.trim(), port: _portValue),
                                'Test receipt sent',
                              ),
                      child: const Text('Print test receipt'),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 24),
              const Text(
                'Recent paid orders - print / reprint',
                style: TextStyle(fontSize: 20, fontWeight: FontWeight.bold),
              ),
              const SizedBox(height: 8),
              StreamBuilder<QuerySnapshot<Map<String, dynamic>>>(
                stream: FirebaseFirestore.instance
                    .collection('orders')
                    .snapshots(),
                builder: (context, orderSnapshot) {
                  if (orderSnapshot.hasError) {
                    return Text('Orders error: ${orderSnapshot.error}');
                  }
                  if (!orderSnapshot.hasData) {
                    return const CircularProgressIndicator();
                  }
                  final docs = OrderAnalytics.paidInRange(
                      orderSnapshot.data!.docs, 'all')
                    .take(10)
                    .toList();
                  if (docs.isEmpty) return const Text('No paid orders yet.');
                  return Column(
                    children: [
                      for (final doc in docs)
                        Card(
                          child: ListTile(
                            title: Text(
                              '#${doc.id.substring(0, doc.id.length > 8 ? 8 : doc.id.length)} '
                              '- ${doc.data()['customerName'] ?? 'Customer'}',
                            ),
                            subtitle: Text(
                              '${doc.data()['status'] ?? ''} - '
                              '\$${OrderAnalytics.total(doc.data()).toStringAsFixed(2)} - '
                              'print: ${doc.data()['printStatus'] ?? 'not printed'}',
                            ),
                            trailing: Row(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                IconButton(
                                  tooltip: 'HP browser print',
                                  icon: const Icon(Icons.local_printshop_outlined),
                                  onPressed: () async {
                                    try {
                                      await browserPrintText(
                                        'Delhi Nights receipt',
                                        ReceiptPrinter.receiptText(
                                            doc.id, doc.data()),
                                      );
                                    } catch (e) {
                                      if (!context.mounted) return;
                                      ScaffoldMessenger.of(context)
                                          .showSnackBar(SnackBar(
                                              content: Text(
                                                  'Browser print failed: $e')));
                                    }
                                  },
                                ),
                                IconButton(
                              tooltip: 'Print receipt with QR + barcode',
                              icon: const Icon(Icons.print_outlined),
                              onPressed: _busy
                                  ? null
                                  : () => _run(
                                        () async {
                                          await ReceiptPrinter.printOrder(
                                            host: _ip.text.trim(),
                                            port: _portValue,
                                            orderId: doc.id,
                                            data: doc.data(),
                                            copies: _copiesValue,
                                          );
                                          await doc.reference.update({
                                            'printStatus': 'printed',
                                            'printedAt':
                                                FieldValue.serverTimestamp(),
                                            'updatedAt':
                                                FieldValue.serverTimestamp(),
                                          });
                                        },
                                        'Receipt sent',
                                      ),
                                ),
                              ],
                            ),
                          ),
                        ),
                      const SizedBox(height: 16),
                      const Align(
                        alignment: Alignment.centerLeft,
                        child: Text(
                          'Receipt preview (latest order)',
                          style: TextStyle(fontWeight: FontWeight.bold),
                        ),
                      ),
                      const SizedBox(height: 8),
                      Container(
                        width: double.infinity,
                        padding: const EdgeInsets.all(12),
                        decoration: BoxDecoration(
                          border: Border.all(color: Colors.grey.shade300),
                          borderRadius: BorderRadius.circular(8),
                        ),
                        child: SelectableText(
                          '${ReceiptPrinter.receiptText(docs.first.id, docs.first.data())}'
                          '\n[QR code: order ID]\n[Barcode: order ID]',
                          style: const TextStyle(
                              fontFamily: 'monospace', fontSize: 12),
                        ),
                      ),
                    ],
                  );
                },
              ),
            ],
          ),
        );
      },
    );
  }
}
