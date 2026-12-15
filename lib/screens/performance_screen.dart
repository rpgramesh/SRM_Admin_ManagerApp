import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter/material.dart';

import '../services/order_analytics.dart';

/// Phase 3: Performance / Sales (Uber Eats Manager style).
class PerformanceScreen extends StatefulWidget {
  const PerformanceScreen({super.key});

  @override
  State<PerformanceScreen> createState() => _PerformanceScreenState();
}

class _PerformanceScreenState extends State<PerformanceScreen> {
  String _range = 'today';

  static const _ranges = {
    'today': 'Today',
    'week': 'Last 7 days',
    'month': 'This month',
    'all': 'All time',
  };

  @override
  Widget build(BuildContext context) {
    return StreamBuilder<QuerySnapshot<Map<String, dynamic>>>(
      stream: FirebaseFirestore.instance.collection('orders').snapshots(),
      builder: (context, snapshot) {
        if (snapshot.hasError) {
          return Center(child: Text('Performance error: ${snapshot.error}'));
        }
        if (!snapshot.hasData) {
          return const Center(child: CircularProgressIndicator());
        }
        final docs = OrderAnalytics.paidInRange(snapshot.data!.docs, _range);
        final sales =
            docs.fold<double>(0, (sum, d) => sum + OrderAnalytics.total(d.data()));
        final average = docs.isEmpty ? 0.0 : sales / docs.length;
        final completed = docs
            .where((d) => ['completed', 'delivered', 'readyForPickup']
                .contains(d.data()['status']?.toString()))
            .length;
        final pending = docs
            .where((d) => d.data()['status']?.toString() == 'pending')
            .length;

        final hourly = List<double>.filled(24, 0);
        final hourlyOrders = List<int>.filled(24, 0);
        for (final doc in docs) {
          final date = OrderAnalytics.orderDate(doc.data());
          if (date == null) continue;
          hourly[date.hour] += OrderAnalytics.total(doc.data());
          hourlyOrders[date.hour] += 1;
        }
        final maxHourly =
            hourly.fold<double>(0, (m, v) => v > m ? v : m);

        final items = OrderAnalytics.topItems(docs).entries.toList()
          ..sort((a, b) => b.value.quantity.compareTo(a.value.quantity));
        final top = items.take(10).toList();
        final slowest = items.reversed.take(5).toList();

        return SingleChildScrollView(
          padding: const EdgeInsets.all(20),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const Text(
                'Performance',
                style: TextStyle(fontSize: 28, fontWeight: FontWeight.bold),
              ),
              const SizedBox(height: 4),
              const Text('Paid orders only. Draft/unpaid carts excluded.'),
              const SizedBox(height: 16),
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
              const SizedBox(height: 20),
              Wrap(
                spacing: 12,
                runSpacing: 12,
                children: [
                  _card('Sales', '\$${sales.toStringAsFixed(2)}'),
                  _card('Paid orders', '${docs.length}'),
                  _card('Average order', '\$${average.toStringAsFixed(2)}'),
                  _card('Completed / ready', '$completed'),
                  _card('Pending', '$pending'),
                ],
              ),
              const SizedBox(height: 24),
              const Text(
                'Sales by hour',
                style: TextStyle(fontSize: 20, fontWeight: FontWeight.bold),
              ),
              const SizedBox(height: 12),
              if (maxHourly == 0)
                const Text('No paid orders in this range yet.')
              else
                SizedBox(
                  height: 180,
                  child: Row(
                    crossAxisAlignment: CrossAxisAlignment.end,
                    children: [
                      for (var h = 0; h < 24; h++)
                        Expanded(
                          child: Column(
                            mainAxisAlignment: MainAxisAlignment.end,
                            children: [
                              if (hourlyOrders[h] > 0)
                                Text(
                                  '${hourlyOrders[h]}',
                                  style: const TextStyle(fontSize: 10),
                                ),
                              Container(
                                margin:
                                    const EdgeInsets.symmetric(horizontal: 1),
                                height: 120 * (hourly[h] / maxHourly),
                                color: const Color(0xFF2E7D32),
                              ),
                              const SizedBox(height: 4),
                              Text(
                                h % 3 == 0 ? '$h' : '',
                                style: const TextStyle(fontSize: 10),
                              ),
                            ],
                          ),
                        ),
                    ],
                  ),
                ),
              const SizedBox(height: 24),
              const Text(
                'Top selling items',
                style: TextStyle(fontSize: 20, fontWeight: FontWeight.bold),
              ),
              const SizedBox(height: 8),
              if (top.isEmpty)
                const Text('No items sold in this range yet.')
              else
                for (final e in top)
                  Card(
                    child: ListTile(
                      leading: const Icon(Icons.restaurant_menu_outlined),
                      title: Text(e.key),
                      subtitle: Text('Sold ${e.value.quantity}'),
                      trailing:
                          Text('\$${e.value.revenue.toStringAsFixed(2)}'),
                    ),
                  ),
              if (slowest.isNotEmpty && items.length > 5) ...[
                const SizedBox(height: 16),
                const Text(
                  'Slowest items - consider an offer',
                  style:
                      TextStyle(fontSize: 20, fontWeight: FontWeight.bold),
                ),
                const SizedBox(height: 8),
                for (final e in slowest)
                  Card(
                    child: ListTile(
                      leading: const Icon(Icons.trending_down_outlined),
                      title: Text(e.key),
                      subtitle: Text('Sold ${e.value.quantity}'),
                      trailing:
                          Text('\$${e.value.revenue.toStringAsFixed(2)}'),
                    ),
                  ),
              ],
            ],
          ),
        );
      },
    );
  }

  Widget _card(String label, String value) {
    return SizedBox(
      width: 170,
      child: Card(
        child: Padding(
          padding: const EdgeInsets.all(16),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(label, style: const TextStyle(color: Colors.grey)),
              const SizedBox(height: 8),
              Text(
                value,
                style:
                    const TextStyle(fontSize: 24, fontWeight: FontWeight.bold),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
