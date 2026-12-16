import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter/material.dart';
import '../widgets/menu_management_widget.dart';

/// Phase 2: Menu control (Uber Eats Manager style).
///
/// Availability toggle writes inStock + isAvailable on menuItems/{id}.
/// Edit price writes price. Manager write is already allowed in rules v4.
class MenuControlScreen extends StatefulWidget {
  const MenuControlScreen({super.key});

  @override
  State<MenuControlScreen> createState() => _MenuControlScreenState();
}

class _MenuControlScreenState extends State<MenuControlScreen> {
  String _query = '';

  CollectionReference<Map<String, dynamic>> get _menu =>
      FirebaseFirestore.instance.collection('menuItems');

  Future<void> _setAvailable(String id, bool available) async {
    try {
      await _menu.doc(id).update({
        'inStock': available,
        'isAvailable': available,
        'updatedAt': FieldValue.serverTimestamp(),
      });
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Update failed: $e')),
      );
    }
  }

  Future<void> _editPrice(
      String id, String name, double currentPrice) async {
    final controller =
        TextEditingController(text: currentPrice.toStringAsFixed(2));
    final saved = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: Text('Price - $name'),
        content: TextField(
          controller: controller,
          keyboardType: const TextInputType.numberWithOptions(decimal: true),
          decoration: const InputDecoration(
            labelText: 'Price (AUD)',
            prefixText: '\$',
            border: OutlineInputBorder(),
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: const Text('Cancel'),
          ),
          ElevatedButton(
            onPressed: () => Navigator.pop(context, true),
            child: const Text('Save'),
          ),
        ],
      ),
    );
    if (saved != true) return;
    final price = double.tryParse(controller.text.trim());
    if (price == null || price < 0) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Enter a valid price')),
      );
      return;
    }
    try {
      await _menu.doc(id).update({
        'price': price,
        'updatedAt': FieldValue.serverTimestamp(),
      });
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('$name price saved: \$${price.toStringAsFixed(2)}')),
      );
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Price update failed: $e')),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    return DefaultTabController(
      length: 2,
      child: Column(children: [
        const TabBar(tabs: [
          Tab(icon: Icon(Icons.toggle_on), text: 'Availability'),
          Tab(icon: Icon(Icons.restaurant_menu), text: 'Menu Management'),
        ]),
        Expanded(child: TabBarView(children: [
          _buildAvailability(),
          const MenuManagementWidget(),
        ])),
      ]),
    );
  }

  Widget _buildAvailability() {
    return StreamBuilder<QuerySnapshot<Map<String, dynamic>>>(
      stream: _menu.snapshots(),
      builder: (context, snapshot) {
        if (snapshot.hasError) {
          return Center(child: Text('Menu error: ${snapshot.error}'));
        }
        if (!snapshot.hasData) {
          return const Center(child: CircularProgressIndicator());
        }
        final docs = snapshot.data!.docs.where((doc) {
          if (_query.isEmpty) return true;
          final data = doc.data();
          final text =
              '${data['name'] ?? ''} ${data['category'] ?? ''}'.toLowerCase();
          return text.contains(_query.toLowerCase());
        }).toList()
          ..sort((a, b) => '${a.data()['name'] ?? ''}'
              .toLowerCase()
              .compareTo('${b.data()['name'] ?? ''}'.toLowerCase()));

        final soldOut = docs
            .where((d) => d.data()['inStock'] == false || d.data()['isAvailable'] == false)
            .length;
        final missingPhoto = docs
            .where((d) => (d.data()['imageUrl']?.toString() ?? '').isEmpty)
            .length;

        return Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(20, 20, 20, 8),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const Text(
                    'Menu',
                    style: TextStyle(fontSize: 28, fontWeight: FontWeight.bold),
                  ),
                  const SizedBox(height: 4),
                  Text(
                    '${docs.length} items - $soldOut sold out - $missingPhoto missing photo',
                  ),
                  const SizedBox(height: 12),
                  TextField(
                    onChanged: (v) => setState(() => _query = v.trim()),
                    decoration: const InputDecoration(
                      labelText: 'Search menu',
                      prefixIcon: Icon(Icons.search),
                      border: OutlineInputBorder(),
                    ),
                  ),
                ],
              ),
            ),
            Expanded(
              child: docs.isEmpty
                  ? const Center(child: Text('No menu items found'))
                  : ListView.builder(
                      padding: const EdgeInsets.fromLTRB(20, 8, 20, 20),
                      itemCount: docs.length,
                      itemBuilder: (context, i) {
                        final doc = docs[i];
                        final data = doc.data();
                        final name = data['name']?.toString() ?? 'Unnamed';
                        final category =
                            data['category']?.toString() ?? 'General';
                        final price =
                            (data['price'] as num?)?.toDouble() ?? 0;
                        final imageUrl = data['imageUrl']?.toString() ?? '';
                        final available = data['inStock'] != false &&
                            data['isAvailable'] != false;
                        return Card(
                          child: ListTile(
                            leading: imageUrl.startsWith('http')
                                ? ClipRRect(
                                    borderRadius: BorderRadius.circular(8),
                                    child: Image.network(
                                      imageUrl,
                                      width: 52,
                                      height: 52,
                                      fit: BoxFit.cover,
                                      errorBuilder: (_, __, ___) =>
                                          const Icon(Icons.restaurant, size: 40),
                                    ),
                                  )
                                : const Icon(Icons.restaurant, size: 40),
                            title: Text(name),
                            subtitle: Text(
                              '$category - \$${price.toStringAsFixed(2)}'
                              '${available ? '' : ' - SOLD OUT'}'
                              '${imageUrl.isEmpty ? ' - no photo' : ''}',
                            ),
                            trailing: Row(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                IconButton(
                                  tooltip: 'Edit price',
                                  icon: const Icon(Icons.edit_outlined),
                                  onPressed: () =>
                                      _editPrice(doc.id, name, price),
                                ),
                                Switch(
                                  value: available,
                                  onChanged: (v) =>
                                      _setAvailable(doc.id, v),
                                ),
                              ],
                            ),
                          ),
                        );
                      },
                    ),
            ),
          ],
        );
      },
    );
  }
}
