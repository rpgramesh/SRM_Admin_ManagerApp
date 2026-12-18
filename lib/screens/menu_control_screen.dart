import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter/material.dart';
import '../data/truganina_menu_import.dart';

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
  bool _soldOutOnly = false;
  bool _importing = false;

  CollectionReference<Map<String, dynamic>> get _menu =>
      FirebaseFirestore.instance.collection('menuItems');


  Future<void> _importTruganinaMenu() async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Import Truganina menu?'),
        content: Text(
            'This adds/updates ${truganinaMenuImport.length} items from '
            'delhinights.au in Menu. Existing sold-out switches are kept.'),
        actions: [
          TextButton(
              onPressed: () => Navigator.pop(context, false),
              child: const Text('Cancel')),
          FilledButton(
              onPressed: () => Navigator.pop(context, true),
              child: const Text('Import')),
        ],
      ),
    );
    if (confirmed != true || _importing) return;
    setState(() => _importing = true);
    try {
      final existing = await _menu.get();
      final existingIds = existing.docs.map((d) => d.id).toSet();
      final batch = FirebaseFirestore.instance.batch();
      for (final item in truganinaMenuImport) {
        final id = item['id'] as String;
        final data = <String, dynamic>{
          'name': item['name'],
          'description': item['description'],
          'price': item['price'],
          'imageUrl': item['imageUrl'],
          'category': item['category'],
          'isVegetarian': item['isVegetarian'],
          'isSpicy': false,
          'isRecommended': false,
          'hasOffer': false,
          'variants': item['variants'],
          'source': 'delhinights.au-truganina',
          'updatedAt': FieldValue.serverTimestamp(),
        };
        if (!existingIds.contains(id)) {
          data['inStock'] = true;
          data['isAvailable'] = true;
        }
        batch.set(_menu.doc(id), data, SetOptions(merge: true));
      }
      await batch.commit();
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(
          content: Text(
              'Imported ${truganinaMenuImport.length} Truganina menu items')));
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context)
          .showSnackBar(SnackBar(content: Text('Import failed: $e')));
    } finally {
      if (mounted) setState(() => _importing = false);
    }
  }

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

  Future<void> _addItem() => _editItem(null, const {});

  Future<void> _editItem(String? id, Map<String, dynamic> data) async {
    final nameC = TextEditingController(text: data['name']?.toString() ?? '');
    final catC = TextEditingController(text: data['category']?.toString() ?? 'Main Course');
    final priceC = TextEditingController(text: ((data['price'] as num?)?.toDouble() ?? 0).toStringAsFixed(2));
    final descC = TextEditingController(text: data['description']?.toString() ?? '');
    final imageC = TextEditingController(text: data['imageUrl']?.toString() ?? '');
    final saved = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: Text(id == null ? 'Add menu item' : 'Edit menu item'),
        content: SingleChildScrollView(child: Column(mainAxisSize: MainAxisSize.min, children: [
          TextField(controller: nameC, decoration: const InputDecoration(labelText: 'Name')),
          TextField(controller: catC, decoration: const InputDecoration(labelText: 'Category')),
          TextField(controller: priceC, keyboardType: const TextInputType.numberWithOptions(decimal: true),
              decoration: const InputDecoration(labelText: 'Price (AUD)', prefixText: '\$')),
          TextField(controller: descC, maxLines: 2, decoration: const InputDecoration(labelText: 'Description')),
          TextField(controller: imageC, decoration: const InputDecoration(
              labelText: 'Image path / URL',
              hintText: 'assets/images/aloo_puri.jpg or https://...')),
        ])),
        actions: [
          TextButton(onPressed: () => Navigator.pop(context, false), child: const Text('Cancel')),
          if (id != null)
            TextButton(onPressed: () async {
              await _menu.doc(id).delete();
              if (context.mounted) Navigator.pop(context, false);
            }, child: const Text('Delete', style: TextStyle(color: Colors.red))),
          ElevatedButton(onPressed: () => Navigator.pop(context, true), child: const Text('Save')),
        ],
      ),
    );
    if (saved != true || nameC.text.trim().isEmpty) return;
    final values = {
      'name': nameC.text.trim(),
      'category': catC.text.trim(),
      'price': double.tryParse(priceC.text.trim()) ?? 0,
      'description': descC.text.trim(),
      'imageUrl': imageC.text.trim(),
      'updatedAt': FieldValue.serverTimestamp(),
    };
    if (id == null) {
      await _menu.add({...values, 'inStock': true, 'isAvailable': true});
    } else {
      await _menu.doc(id).update(values);
    }
  }

  Widget build(BuildContext context) => _buildAvailability();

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
        final allDocs = snapshot.data!.docs;
        final totalSoldOut = allDocs
            .where((d) => d.data()['inStock'] == false || d.data()['isAvailable'] == false)
            .length;
        final docs = allDocs.where((doc) {
          if (_soldOutOnly &&
              doc.data()['inStock'] != false &&
              doc.data()['isAvailable'] != false) return false;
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
                  Row(children: [
                    const Expanded(child: Text('Item availability',
                        style: TextStyle(fontSize: 28, fontWeight: FontWeight.bold))),
                    OutlinedButton.icon(
                        onPressed: _importing ? null : _importTruganinaMenu,
                        icon: const Icon(Icons.download),
                        label: Text(_importing ? 'Importing...' : 'Import Truganina')),
                    const SizedBox(width: 8),
                    FilledButton.icon(onPressed: _addItem,
                        icon: const Icon(Icons.add), label: const Text('Add item')),
                  ]),
                  const SizedBox(height: 4),
                  Text(
                    '${docs.length} items - $soldOut sold out - $missingPhoto missing photo',
                  ),
                  const SizedBox(height: 12),
                  TextField(
                    onChanged: (v) => setState(() => _query = v.trim()),
                    decoration: const InputDecoration(
                      labelText: 'Search by item or modifier',
                      prefixIcon: Icon(Icons.search),
                      border: OutlineInputBorder(),
                    ),
                  ),
                  const SizedBox(height: 12),
                  Row(children: [
                    ChoiceChip(
                      label: const Text('All items'),
                      selected: !_soldOutOnly,
                      selectedColor: const Color(0xFF173D2A),
                      labelStyle: TextStyle(color: !_soldOutOnly ? Colors.white : const Color(0xFF173D2A), fontWeight: FontWeight.w700),
                      onSelected: (_) => setState(() => _soldOutOnly = false),
                    ),
                    const SizedBox(width: 8),
                    ChoiceChip(
                      label: Text('Sold out ($totalSoldOut)'),
                      selected: _soldOutOnly,
                      selectedColor: const Color(0xFF173D2A),
                      labelStyle: TextStyle(color: _soldOutOnly ? Colors.white : const Color(0xFF173D2A), fontWeight: FontWeight.w700),
                      onSelected: (_) => setState(() => _soldOutOnly = true),
                    ),
                  ]),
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
                        final rawImageUrl = data['imageUrl']?.toString() ?? '';
                        final imageUrl = rawImageUrl.isNotEmpty
                            ? rawImageUrl
                            : switch (category) {
                                'Sweets' => 'assets/images/category_sweets.jpg',
                                'Snacks' => 'assets/images/category_snacks.jpg',
                                'Jumbo Packs' ||
                                'Bulk Packs' =>
                                  'assets/images/category_catering.jpg',
                                'Tiffin Curries' ||
                                'Tiffin Packs' =>
                                  'assets/images/category_tiffin.jpg',
                                _ => '',
                              };
                        final available = data['inStock'] != false &&
                            data['isAvailable'] != false;
                        return Card(
                          child: ListTile(
                            leading: ClipRRect(
                              borderRadius: BorderRadius.circular(8),
                              child: imageUrl.startsWith('http')
                                  ? Image.network(imageUrl, width: 56, height: 56, fit: BoxFit.cover,
                                      errorBuilder: (_, __, ___) => const Icon(Icons.restaurant, size: 40))
                                  : imageUrl.isNotEmpty
                                      ? Image.asset(imageUrl, width: 56, height: 56, fit: BoxFit.cover,
                                          errorBuilder: (_, __, ___) => const Icon(Icons.restaurant, size: 40))
                                      : const Icon(Icons.restaurant, size: 40),
                            ),
                            title: Text(name),
                            subtitle: Text(
                              '$category - \$${price.toStringAsFixed(2)}'
                              '${available ? '' : ' - SOLD OUT'}'
                              '${rawImageUrl.isEmpty ? ' - category image' : ''}',
                            ),
                            trailing: Row(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                IconButton(
                                  tooltip: 'Edit item',
                                  icon: const Icon(Icons.edit_outlined),
                                  onPressed: () =>
                                      _editItem(doc.id, data),
                                ),
                                Chip(
                                  label: Text(available ? 'In stock' : 'Sold out'),
                                  backgroundColor: available ? const Color(0xFFF3EAD3) : Colors.red.shade50,
                                  side: const BorderSide(color: Color(0xFFE3D5B8)),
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
