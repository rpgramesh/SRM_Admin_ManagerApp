import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../providers/auth_provider.dart';
import 'admin_app_screen.dart';
import 'kitchen_order_screen.dart';
import 'manager_app_screen.dart';
import 'order_management_screen.dart';
import 'today_orders_screen.dart';

/// Phase 1 Uber Eats Manager style shell for Delhi Nights.
///
/// Left sidebar on wide screens, drawer on narrow screens.
/// Existing Orders / Kitchen / Manager / Admin screens are embedded so
/// the proven order flow keeps working while new pages are built in phases.
class ManagerShellScreen extends StatefulWidget {
  const ManagerShellScreen({super.key});

  @override
  State<ManagerShellScreen> createState() => _ManagerShellScreenState();
}

class _ManagerShellScreenState extends State<ManagerShellScreen> {
  int _index = 0;

  static const _items = <_NavItem>[
    _NavItem(Icons.home_outlined, 'Home'),
    _NavItem(Icons.receipt_long_outlined, 'Orders'),
    _NavItem(Icons.soup_kitchen_outlined, 'Kitchen'),
    _NavItem(Icons.restaurant_menu_outlined, 'Menu'),
    _NavItem(Icons.storefront_outlined, 'Store'),
    _NavItem(Icons.insights_outlined, 'Performance'),
    _NavItem(Icons.people_outline, 'Customers'),
    _NavItem(Icons.local_offer_outlined, 'Marketing'),
    _NavItem(Icons.payments_outlined, 'Payments'),
    _NavItem(Icons.assessment_outlined, 'Reports'),
    _NavItem(Icons.admin_panel_settings_outlined, 'Users'),
    _NavItem(Icons.settings_outlined, 'Settings'),
  ];

  Widget _page() {
    switch (_index) {
      case 0:
        return _HomePage(onOpenOrders: () => setState(() => _index = 1));
      case 1:
        return const OrderManagementScreen();
      case 2:
        return const KitchenOrderScreen();
      case 3:
        return const ManagerAppScreen();
      case 10:
        return const AdminAppScreen();
      case 5:
        return const TodayOrdersScreen();
      default:
        return _ComingSoonPage(
          title: _items[_index].label,
          phase: _phaseFor(_items[_index].label),
        );
    }
  }

  String _phaseFor(String label) {
    switch (label) {
      case 'Store':
        return 'Phase 2: store hours, holiday hours, Busy Mode, preparation times.';
      case 'Customers':
        return 'Phase 4: customer list, ratings and reviews.';
      case 'Marketing':
        return 'Phase 4: offers builder, promo campaigns.';
      case 'Payments':
        return 'Phase 5: Stripe payouts, refunds and fees via server endpoint.';
      case 'Reports':
        return 'Phase 3: sales, orders, payments and reviews CSV reports.';
      case 'Settings':
        return 'Phase 5: general settings, documents, page permissions.';
      default:
        return 'Coming in a later phase.';
    }
  }

  @override
  Widget build(BuildContext context) {
    final email = context.watch<AuthProvider>().user?.email ?? '';
    final wide = MediaQuery.of(context).size.width >= 900;

    final sidebar = Container(
      width: 230,
      color: const Color(0xFF141414),
      child: SafeArea(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            const Padding(
              padding: EdgeInsets.fromLTRB(20, 20, 20, 4),
              child: Text(
                'Delhi Nights',
                style: TextStyle(
                  color: Colors.white,
                  fontSize: 22,
                  fontWeight: FontWeight.bold,
                ),
              ),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(20, 0, 20, 16),
              child: Text(
                email,
                style: const TextStyle(color: Colors.white70, fontSize: 12),
                overflow: TextOverflow.ellipsis,
              ),
            ),
            Expanded(
              child: ListView.builder(
                itemCount: _items.length,
                itemBuilder: (context, i) {
                  final selected = i == _index;
                  return ListTile(
                    leading: Icon(
                      _items[i].icon,
                      color: selected ? Colors.white : Colors.white70,
                    ),
                    title: Text(
                      _items[i].label,
                      style: TextStyle(
                        color: selected ? Colors.white : Colors.white70,
                        fontWeight:
                            selected ? FontWeight.bold : FontWeight.normal,
                      ),
                    ),
                    selected: selected,
                    selectedTileColor: const Color(0xFF2E7D32),
                    onTap: () {
                      setState(() => _index = i);
                      if (!wide) Navigator.of(context).pop();
                    },
                  );
                },
              ),
            ),
            ListTile(
              leading: const Icon(Icons.logout, color: Colors.white70),
              title: const Text(
                'Sign out',
                style: TextStyle(color: Colors.white70),
              ),
              onTap: () => context.read<AuthProvider>().signOut(),
            ),
          ],
        ),
      ),
    );

    if (wide) {
      return Scaffold(
        body: Row(
          children: [
            sidebar,
            Expanded(child: _page()),
          ],
        ),
      );
    }

    return Scaffold(
      appBar: AppBar(
        title: Text('Delhi Nights Manager - ${_items[_index].label}'),
        backgroundColor: const Color(0xFF141414),
        foregroundColor: Colors.white,
      ),
      drawer: Drawer(child: sidebar),
      body: _page(),
    );
  }
}

class _NavItem {
  final IconData icon;
  final String label;
  const _NavItem(this.icon, this.label);
}

class _ComingSoonPage extends StatelessWidget {
  final String title;
  final String phase;
  const _ComingSoonPage({required this.title, required this.phase});

  @override
  Widget build(BuildContext context) {
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(24),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const Icon(Icons.construction_outlined, size: 56),
            const SizedBox(height: 16),
            Text(
              title,
              style: const TextStyle(fontSize: 24, fontWeight: FontWeight.bold),
            ),
            const SizedBox(height: 8),
            Text(phase, textAlign: TextAlign.center),
          ],
        ),
      ),
    );
  }
}

class _HomePage extends StatelessWidget {
  final VoidCallback onOpenOrders;
  const _HomePage({required this.onOpenOrders});

  bool _isPaid(Map<String, dynamic> data) {
    final payment = data['paymentStatus']?.toString();
    return payment == null || payment == 'succeeded';
  }

  DateTime? _orderDate(Map<String, dynamic> data) {
    final value = data['createdAt'] ?? data['orderTime'] ?? data['paidAt'];
    if (value is Timestamp) return value.toDate();
    return null;
  }

  @override
  Widget build(BuildContext context) {
    return StreamBuilder<QuerySnapshot>(
      stream: FirebaseFirestore.instance.collection('orders').snapshots(),
      builder: (context, snapshot) {
        if (snapshot.hasError) {
          return Center(child: Text('Orders error: ${snapshot.error}'));
        }
        if (!snapshot.hasData) {
          return const Center(child: CircularProgressIndicator());
        }

        final now = DateTime.now();
        final paid = snapshot.data!.docs
            .map((d) => d.data() as Map<String, dynamic>? ?? {})
            .where(_isPaid)
            .toList();
        final today = paid.where((data) {
          final date = _orderDate(data);
          return date != null &&
              date.year == now.year &&
              date.month == now.month &&
              date.day == now.day;
        }).toList();
        final sales = today.fold<double>(
          0,
          (sum, data) => sum + ((data['totalAmount'] as num?)?.toDouble() ?? 0),
        );
        final pending = paid
            .where((d) => d['status']?.toString() == 'pending')
            .length;
        final preparing = paid
            .where((d) => d['status']?.toString() == 'preparing')
            .length;
        final missingContact = paid.where((d) {
          final phone = d['customerPhone']?.toString() ?? '';
          final address = d['customerAddress']?.toString() ?? '';
          return phone.isEmpty || address.isEmpty;
        }).length;
        final average = today.isEmpty ? 0.0 : sales / today.length;

        return SingleChildScrollView(
          padding: const EdgeInsets.all(20),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const Text(
                'Home',
                style: TextStyle(fontSize: 28, fontWeight: FontWeight.bold),
              ),
              const SizedBox(height: 4),
              const Text('Delhi Nights overview and tasks for today.'),
              const SizedBox(height: 20),
              Wrap(
                spacing: 12,
                runSpacing: 12,
                children: [
                  _StatCard('Today sales', '\$${sales.toStringAsFixed(2)}'),
                  _StatCard('Today orders', '${today.length}'),
                  _StatCard('Average order', '\$${average.toStringAsFixed(2)}'),
                  _StatCard('Pending', '$pending'),
                  _StatCard('Preparing', '$preparing'),
                ],
              ),
              const SizedBox(height: 24),
              if (pending > 0)
                Card(
                  color: const Color(0xFFFFF3E0),
                  child: ListTile(
                    leading: const Icon(Icons.notifications_active_outlined),
                    title: Text('$pending new pending order(s) need attention'),
                    trailing: ElevatedButton(
                      onPressed: onOpenOrders,
                      child: const Text('Open Orders'),
                    ),
                  ),
                ),
              const SizedBox(height: 16),
              const Text(
                'Tasks',
                style: TextStyle(fontSize: 20, fontWeight: FontWeight.bold),
              ),
              const SizedBox(height: 8),
              _TaskTile(
                done: pending == 0,
                text: pending == 0
                    ? 'No pending orders waiting'
                    : 'Accept / prepare $pending pending order(s)',
              ),
              _TaskTile(
                done: missingContact == 0,
                text: missingContact == 0
                    ? 'Customer phone/address complete'
                    : '$missingContact paid order(s) missing phone or address - fix Customer checkout contact fields',
              ),
              const _TaskTile(
                done: false,
                text: 'Phase 2: set store hours, Busy Mode and preparation time',
              ),
              const _TaskTile(
                done: false,
                text: 'Phase 2: check menu photos and sold-out availability',
              ),
            ],
          ),
        );
      },
    );
  }
}

class _StatCard extends StatelessWidget {
  final String label;
  final String value;
  const _StatCard(this.label, this.value);

  @override
  Widget build(BuildContext context) {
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

class _TaskTile extends StatelessWidget {
  final bool done;
  final String text;
  const _TaskTile({required this.done, required this.text});

  @override
  Widget build(BuildContext context) {
    return Card(
      child: ListTile(
        leading: Icon(
          done ? Icons.check_circle_outline : Icons.radio_button_unchecked,
          color: done ? Colors.green : Colors.orange,
        ),
        title: Text(text),
      ),
    );
  }
}
