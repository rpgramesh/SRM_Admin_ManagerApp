import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../services/order_analytics.dart';

/// Phase 3: Reports with CSV export (copy to clipboard, paste into
/// Excel / Google Sheets). Paid orders only.
class ReportsScreen extends StatefulWidget {
  const ReportsScreen({super.key});

  @override
  State<ReportsScreen> createState() => _ReportsScreenState();
}

class _ReportsScreenState extends State<ReportsScreen> {
  String _range = 'today';
  String _type = 'orders';

  static const _ranges = {
    'today': 'Today',
    'week': 'Last 7 days',
    'month': 'This month',
    'all': 'All time',
  };
  static const _types = {
    'orders': 'Orders',
    'sales': 'Sales summary',
    'items': 'Top items',
  };

  @override
  Widget build(BuildContext context) {
    return StreamBuilder<QuerySnapshot<Map<String, dynamic>>>(
      stream: FirebaseFirestore.instance.collection('orders').snapshots(),
      builder: (context, snapshot) {
        if (snapshot.hasError) {
          return Center(child: Text('Reports error: ${snapshot.error}'));
        }
        if (!snapshot.hasData) {
          return const Center(child: CircularProgressIndicator());
        }
        final docs = OrderAnalytics.paidInRange(snapshot.data!.docs, _range);
        final sales =
            docs.fold<double>(0, (sum, d) => sum + OrderAnalytics.total(d.data()));
        final csv = switch (_type) {
          'sales' => OrderAnalytics.salesSummaryCsv(docs, _range),
          'items' => OrderAnalytics.topItemsCsv(docs),
          _ => OrderAnalytics.ordersCsv(docs),
        };

        return SingleChildScrollView(
          padding: const EdgeInsets.all(20),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const Text(
                'Reports',
                style: TextStyle(fontSize: 28, fontWeight: FontWeight.bold),
              ),
              const SizedBox(height: 4),
              Text(
                '${docs.length} paid orders - sales \$${sales.toStringAsFixed(2)} '
                '(${_ranges[_range]})',
              ),
              const SizedBox(height: 16),
              const Text('Date range',
                  style: TextStyle(fontWeight: FontWeight.bold)),
              const SizedBox(height: 8),
              Wrap(
                spacing: 8,
                children: [
                  for (final entry in _ranges.entries)
                    ChoiceChip(
                      label: Text(entry.value),
                      selected: _range == entry.key,
                      onSelected: (_) => setState(() => _range = entry.key),
                    ),
                ],
              ),
              const SizedBox(height: 16),
              const Text('Report type',
                  style: TextStyle(fontWeight: FontWeight.bold)),
              const SizedBox(height: 8),
              Wrap(
                spacing: 8,
                children: [
                  for (final entry in _types.entries)
                    ChoiceChip(
                      label: Text(entry.value),
                      selected: _type == entry.key,
                      onSelected: (_) => setState(() => _type = entry.key),
                    ),
                ],
              ),
              const SizedBox(height: 20),
              SizedBox(
                width: double.infinity,
                child: ElevatedButton.icon(
                  icon: const Icon(Icons.copy_outlined),
                  label: const Text('Copy CSV - paste into Excel / Sheets'),
                  onPressed: () async {
                    await Clipboard.setData(ClipboardData(text: csv));
                    if (!context.mounted) return;
                    ScaffoldMessenger.of(context).showSnackBar(
                      const SnackBar(
                        content: Text('CSV copied. Paste into Excel or Google Sheets.'),
                      ),
                    );
                  },
                ),
              ),
              const SizedBox(height: 20),
              const Text(
                'Preview',
                style: TextStyle(fontSize: 20, fontWeight: FontWeight.bold),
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
                  csv,
                  style: const TextStyle(fontFamily: 'monospace', fontSize: 12),
                ),
              ),
            ],
          ),
        );
      },
    );
  }
}
