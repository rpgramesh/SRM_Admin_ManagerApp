import 'package:cloud_firestore/cloud_firestore.dart';
import 'dart:async';

import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../providers/auth_provider.dart';
import 'admin_app_screen.dart';
import 'kitchen_order_screen.dart';
import 'menu_control_screen.dart';
import 'store_settings_screen.dart';
import 'order_management_screen.dart';
import 'customers_screen.dart';
import 'marketing_screen.dart';
import 'payments_screen.dart';
import 'performance_screen.dart';
import 'printer_settings_screen.dart';
import 'notifications_screen.dart';
import 'reservations_screen.dart';
import '../services/receipt_printer.dart';
import '../widgets/admin_voice_assistant.dart';
import 'reports_screen.dart';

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
  StreamSubscription<QuerySnapshot<Map<String, dynamic>>>? _orderSub;
  StreamSubscription<DocumentSnapshot<Map<String, dynamic>>>? _settingsSub;
  Map<String, dynamic> _printerSettings = {};
  final Set<String> _printing = {};
  final DateTime _startedAt = DateTime.now();

  @override
  void initState() {
    super.initState();
    _settingsSub = FirebaseFirestore.instance
        .collection('storeSettings')
        .doc('main')
        .snapshots()
        .listen((doc) => _printerSettings = doc.data() ?? {});
    _orderSub = FirebaseFirestore.instance
        .collection('orders')
        .snapshots()
        .listen(_autoPrintNewOrders);
  }

  @override
  void dispose() {
    _orderSub?.cancel();
    _settingsSub?.cancel();
    super.dispose();
  }

  Future<void> _autoPrintNewOrders(
      QuerySnapshot<Map<String, dynamic>> snapshot) async {
    if (_printerSettings['printerAutoPrint'] != true) return;
    final host = _printerSettings['printerIp']?.toString() ?? '';
    if (host.isEmpty) return;
    final port =
        (_printerSettings['printerPort'] as num?)?.toInt() ?? 9100;
    final copies =
        (_printerSettings['printerCopies'] as num?)?.toInt() ?? 1;
    for (final doc in snapshot.docs) {
      final d = doc.data();
      if (d['paymentStatus'] != 'succeeded') continue;
      if (d['status']?.toString() != 'pending') continue;
      if (d['printStatus'] != null) continue;
      if (_printing.contains(doc.id)) continue;
      final paidAt = d['paidAt'] ?? d['createdAt'];
      final date = paidAt is Timestamp ? paidAt.toDate() : null;
      // Only orders arriving while Admin is running; never bulk-reprint old.
      if (date == null ||
          date.isBefore(_startedAt.subtract(const Duration(minutes: 2)))) {
        continue;
      }
      _printing.add(doc.id);
      try {
        // Claim first so two Admin devices do not both print.
        final claimed = await FirebaseFirestore.instance
            .runTransaction<bool>((tx) async {
          final fresh = await tx.get(doc.reference);
          if (fresh.data()?['printStatus'] != null) return false;
          tx.update(doc.reference, {
            'printStatus': 'printing',
            'updatedAt': FieldValue.serverTimestamp(),
          });
          return true;
        });
        if (!claimed) continue;
        await ReceiptPrinter.printOrder(
          host: host,
          port: port,
          orderId: doc.id,
          data: d,
          copies: copies,
        );
        await doc.reference.update({
          'printStatus': 'printed',
          'printedAt': FieldValue.serverTimestamp(),
          'updatedAt': FieldValue.serverTimestamp(),
        });
      } catch (e) {
        try {
          await doc.reference.update({
            'printStatus': 'failed',
            'printError': '$e',
            'updatedAt': FieldValue.serverTimestamp(),
          });
        } catch (_) {}
      } finally {
        _printing.remove(doc.id);
      }
    }
  }

  static const _items = <_NavItem>[
    _NavItem(Icons.home_outlined, 'Home'),
    _NavItem(Icons.receipt_long_outlined, 'Orders'),
    _NavItem(Icons.event_seat_outlined, 'Reservations'),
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
    _NavItem(Icons.notifications_outlined, 'Notifications'),
  ];

  Widget _page() {
    switch (_index) {
      case 0:
        return _HomePage(onOpenOrders: () => setState(() => _index = 1), onOpenReservations: () => setState(() => _index = 2));
      case 1:
        return const OrderManagementScreen();
      case 2:
        return const ReservationsScreen();
      case 3:
        return const KitchenOrderScreen();
      case 4:
        return const MenuControlScreen();
      case 5:
        return const StoreSettingsScreen();
      case 11:
        return const AdminAppScreen();
      case 12:
        return const PrinterSettingsScreen();
      case 13:
        return const AdminNotificationsScreen();
      case 6:
        return const PerformanceScreen();
      case 7:
        return const CustomersScreen();
      case 8:
        return const MarketingScreen();
      case 9:
        return const PaymentsScreen();
      case 10:
        return const ReportsScreen();
      default:
        return _ComingSoonPage(
          title: _items[_index].label,
          phase: _phaseFor(_items[_index].label),
        );
    }
  }

  String _phaseFor(String label) {
    switch (label) {
      case 'Payments':
        return 'Phase 5: Stripe payouts, refunds and fees via server endpoint.';
      default:
        return 'Coming in a later phase.';
    }
  }

  // Same mic button design as Customer app bottom nav (customNavBar.dart):
  // 36x36 gold circle, white 2px border, soft shadow, dark green mic icon,
  // no label. Shown at bottom on all Admin pages via floatingActionButton.
  Widget _voiceFab(BuildContext context) {
    return Tooltip(
      message: 'Talk to Delhi Nights assistant',
      child: GestureDetector(
        onTap: () => AdminVoiceAssistant.show(context,
            onNavigate: (i) => setState(() => _index = i)),
        child: Container(
          width: 36,
          height: 36,
          decoration: BoxDecoration(
            color: const Color(0xFFC9A227),
            shape: BoxShape.circle,
            border: Border.all(color: Colors.white, width: 2),
            boxShadow: const [
              BoxShadow(
                  color: Colors.black26, blurRadius: 5, offset: Offset(0, 2))
            ],
          ),
          child: const Icon(Icons.mic, size: 21, color: Color(0xFF173D2A)),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final email = context.watch<AuthProvider>().user?.email ?? '';
    final uid = context.watch<AuthProvider>().user?.uid ?? '';
    final wide = MediaQuery.of(context).size.width >= 900;

    final sidebar = Container(
      width: 230,
      color: const Color(0xFF173D2A),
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
              child: StreamBuilder<QuerySnapshot<Map<String, dynamic>>>(
                stream: FirebaseFirestore.instance.collection('notifications')
                    .where('audience', isEqualTo: 'admin').snapshots(),
                builder: (context, notifSnap) {
                  final unread = (notifSnap.data?.docs ?? const [])
                      .where((d) => !((d.data()['readBy'] as List?) ?? []).contains(uid))
                      .length;
                  return ListView.builder(
                itemCount: _items.length,
                itemBuilder: (context, i) {
                  final selected = i == _index;
                  return Material(color: Colors.transparent, child: ListTile(
                    leading: Icon(
                      _items[i].icon,
                      color: selected ? const Color(0xFF173D2A) : Colors.white70,
                    ),
                    title: Text(
                      _items[i].label,
                      style: TextStyle(
                        color: selected ? const Color(0xFF173D2A) : Colors.white70,
                        fontWeight:
                            selected ? FontWeight.bold : FontWeight.normal,
                      ),
                    ),
                    trailing: (_items[i].label == 'Notifications' && unread > 0)
                        ? Badge(label: Text('$unread'))
                        : null,
                    selected: selected,
                    selectedTileColor: const Color(0xFFC9A227),
                    onTap: () {
                      setState(() => _index = i);
                      if (!wide) Navigator.of(context).pop();
                    },
                  ));
                },
                  );
                },
              ),
            ),
            Material(color: Colors.transparent, child: ListTile(
              leading: const Icon(Icons.logout, color: Colors.white70),
              title: const Text(
                'Sign out',
                style: TextStyle(color: Colors.white70),
              ),
              onTap: () => context.read<AuthProvider>().signOut(),
            )),
          ],
        ),
      ),
    );

    if (wide) {
      return Scaffold(
        floatingActionButton: _voiceFab(context),
        floatingActionButtonLocation: FloatingActionButtonLocation.endFloat,
        body: Row(
          children: [
            sidebar,
            Expanded(child: Padding(padding: const EdgeInsets.only(bottom: 52), child: _page())),
          ],
        ),
      );
    }

    return Scaffold(
      appBar: AppBar(
        title: Text('Delhi Nights Manager - ${_items[_index].label}'),
        backgroundColor: const Color(0xFF173D2A),
        foregroundColor: Colors.white,
        actions: [
          StreamBuilder<QuerySnapshot<Map<String, dynamic>>>(
            stream: FirebaseFirestore.instance.collection('notifications')
                .where('audience', isEqualTo: 'admin').snapshots(),
            builder: (context, notifSnap) {
              final unread = (notifSnap.data?.docs ?? const [])
                  .where((d) => !((d.data()['readBy'] as List?) ?? []).contains(uid))
                  .length;
              return IconButton(
                tooltip: 'Notifications',
                icon: Badge(isLabelVisible: unread > 0, label: Text('$unread'),
                    child: const Icon(Icons.notifications_outlined)),
                onPressed: () => setState(() => _index = 13),
              );
            },
          ),
        ],
      ),
      drawer: Drawer(child: sidebar),
      floatingActionButton: _voiceFab(context),
      floatingActionButtonLocation: FloatingActionButtonLocation.endFloat,
      body: Padding(
        padding: const EdgeInsets.only(bottom: 52),
        child: _page(),
      ),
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

class _HomePage extends StatefulWidget {
  final VoidCallback onOpenOrders;
  final VoidCallback onOpenReservations;
  const _HomePage({required this.onOpenOrders, required this.onOpenReservations});
  @override
  State<_HomePage> createState() => _HomePageState();
}

class _HomePageState extends State<_HomePage> {
  Timer? _tick;
  DateTime _now = DateTime.now();
  // Cached streams so the 1-second timer does not resubscribe and flicker.
  late final _ordersStream =
      FirebaseFirestore.instance.collection('orders').snapshots();
  late final _reservationsStream = FirebaseFirestore.instance
      .collection('reservations')
      .where('date', isEqualTo: '${_now.year}-${_now.month.toString().padLeft(2, '0')}-${_now.day.toString().padLeft(2, '0')}')
      .snapshots();

  @override
  void initState() {
    super.initState();
    _tick = Timer.periodic(const Duration(seconds: 1), (_) {
      if (mounted) setState(() => _now = DateTime.now());
    });
  }

  @override
  void dispose() {
    _tick?.cancel();
    super.dispose();
  }

  DateTime? _reservationStart(Map<String, dynamic> d) {
    final date = DateTime.tryParse((d['date'] ?? '').toString());
    if (date == null) return null;
    final m = RegExp(r'(\d{1,2}):(\d{2})\s*([AaPp][Mm])?')
        .firstMatch((d['time'] ?? '').toString());
    if (m == null) return null;
    var hour = int.parse(m.group(1)!);
    final minute = int.parse(m.group(2)!);
    final ampm = m.group(3)?.toUpperCase();
    if (ampm == 'PM' && hour < 12) hour += 12;
    if (ampm == 'AM' && hour == 12) hour = 0;
    return DateTime(date.year, date.month, date.day, hour, minute);
  }

  String _fmtCountdown(Duration diff) {
    final totalSeconds = diff.inSeconds.abs();
    final h = totalSeconds ~/ 3600;
    final m = (totalSeconds % 3600) ~/ 60;
    final sec = totalSeconds % 60;
    if (h > 0) return '${h}h ${m.toString().padLeft(2, '0')}m ${sec.toString().padLeft(2, '0')}s';
    return '${m.toString().padLeft(2, '0')}:${sec.toString().padLeft(2, '0')}';
  }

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
      stream: _ordersStream,
      builder: (context, snapshot) {
        if (snapshot.hasError) {
          return Center(child: Text('Orders error: ${snapshot.error}'));
        }
        if (!snapshot.hasData) {
          return const Center(child: CircularProgressIndicator());
        }

        final now = _now;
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

              const SizedBox(height: 16),
              StreamBuilder<QuerySnapshot<Map<String, dynamic>>>(
                stream: _reservationsStream,
                builder: (context, resSnap) {
                  final docs = resSnap.data?.docs ?? const [];
                  final active = docs.where((d) {
                    final st = (d.data()['status'] ?? 'pending').toString();
                    return st == 'pending' || st == 'confirmed';
                  }).toList();
                  final pendingRes = active.where((d) => (d.data()['status'] ?? 'pending') == 'pending').length;
                  // Next table today: earliest start not yet finished.
                  final upcoming = active
                      .map((d) => (doc: d, start: _reservationStart(d.data())))
                      .where((e) => e.start != null &&
                          e.start!.add(Duration(minutes: (e.doc.data()['durationMinutes'] as num?)?.toInt() ?? 90)).isAfter(now))
                      .toList()
                    ..sort((a, b) => a.start!.compareTo(b.start!));
                  final next = upcoming.isEmpty ? null : upcoming.first;
                  final nextText = next == null ? null
                      : now.isBefore(next.start!)
                          ? 'Next: Table ${next.doc.data()['tableNumber'] ?? '-'} · ${next.doc.data()['time'] ?? ''} · Starts in ${_fmtCountdown(next.start!.difference(now))}'
                          : 'Now: Table ${next.doc.data()['tableNumber'] ?? '-'} · started ${next.doc.data()['time'] ?? ''}';
                  return Card(
                    color: pendingRes > 0 ? const Color(0xFFFFF3E0) : const Color(0xFFE8F5E9),
                    elevation: 0,
                    shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(18),
                        side: const BorderSide(color: Color(0xFFE3D5B8))),
                    child: ListTile(
                      leading: const Text('🪑', style: TextStyle(fontSize: 26)),
                      title: Text('Today Reservations: ${active.length}',
                          style: const TextStyle(fontWeight: FontWeight.w900, color: Color(0xFF173D2A))),
                      subtitle: Text([
                        pendingRes > 0
                            ? '$pendingRes new reservation(s) need confirmation'
                            : 'No pending reservations.',
                        if (nextText != null) nextText,
                      ].join('\n')),
                      trailing: FilledButton(
                          style: FilledButton.styleFrom(backgroundColor: const Color(0xFF173D2A),
                              foregroundColor: Colors.white,
                              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(999))),
                          onPressed: widget.onOpenReservations,
                          child: const Text('Open Reservations')),
                      onTap: widget.onOpenReservations,
                    ),
                  );
                },
              ),
              const SizedBox(height: 24),
              if (pending > 0)
                Card(
                  color: const Color(0xFFFFF3E0),
                  child: ListTile(
                    leading: const Icon(Icons.notifications_active_outlined),
                    title: Text('$pending new pending order(s) need attention'),
                    trailing: ElevatedButton(
                      onPressed: widget.onOpenOrders,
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
                text: 'Check Store: hours, Busy Mode and preparation time',
              ),
              const _TaskTile(
                done: false,
                text: 'Check Menu: photos, price and sold-out availability',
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
