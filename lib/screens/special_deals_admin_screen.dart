import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter/material.dart';

import '../models/special_deal.dart';
import '../services/notification_service.dart';

const _green = Color(0xFF173D2A);
const _gold = Color(0xFFC9A227);
const _border = Color(0xFFE3D5B8);

const _branches = {
  'all': 'All branches',
  'cobblebank': 'Cobblebank',
  'truganina': 'Truganina',
  'hoppers_crossing': 'Hoppers Crossing',
};

/// Admin builder for Party / Bulk / Takeaway special deals.
/// Published deals appear live in Customer Home + Offers.
class SpecialDealsAdminSection extends StatelessWidget {
  const SpecialDealsAdminSection({super.key});

  CollectionReference<Map<String, dynamic>> get _deals =>
      FirebaseFirestore.instance.collection('special_deals');

  Future<void> _seedSamples(BuildContext context) async {
    try {
      final batch = FirebaseFirestore.instance.batch();
      for (final deal in SpecialDeal.samples()) {
        batch.set(_deals.doc(deal.id), {
          ...deal.toMap(),
          'isPublished': true,
          'createdAt': FieldValue.serverTimestamp(),
          'updatedAt': FieldValue.serverTimestamp(),
        }, SetOptions(merge: true));
      }
      await batch.commit();
      if (!context.mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(const SnackBar(
          content: Text('Sample Party/Bulk/Takeaway deals published. Edit prices before real selling.')));
    } catch (e) {
      if (!context.mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(
          content: Text('Seed failed. Publish updated firestore.rules first. $e')));
    }
  }

  Future<void> _edit(BuildContext context, [SpecialDeal? deal]) async {
    final saved = await Navigator.push<bool>(context, MaterialPageRoute(
        builder: (_) => SpecialDealEditScreen(deal: deal)));
    if (saved == true && context.mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Special deal saved. Published deals show in Customer app.')));
    }
  }

  @override
  Widget build(BuildContext context) {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.fromLTRB(16, 14, 16, 16),
      decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(18),
          border: Border.all(color: _border),
          boxShadow: const [BoxShadow(color: Color(0x14173D2A), blurRadius: 12, offset: Offset(0, 4))]),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        const Row(children: [
          Icon(Icons.celebration_outlined, color: _green),
          SizedBox(width: 8),
          Expanded(child: Text('Special Deals - Party, Bulk, Takeaway',
              style: TextStyle(fontSize: 18, fontWeight: FontWeight.w900, color: _green))),
        ]),
        const SizedBox(height: 6),
        const Text('Create multiple deals and publish them to Customer Home and Offers. Pickup only, pre-order lead time per deal.',
            style: TextStyle(color: Color(0xFF5F6F66))),
        const SizedBox(height: 12),
        Wrap(spacing: 10, runSpacing: 10, children: [
          FilledButton.icon(
            style: FilledButton.styleFrom(backgroundColor: _green, foregroundColor: Colors.white),
            onPressed: () => _edit(context),
            icon: const Icon(Icons.add), label: const Text('Create special deal'),
          ),
          OutlinedButton.icon(
            onPressed: () => _seedSamples(context),
            icon: const Icon(Icons.auto_awesome),
            label: const Text('Publish sample deals'),
          ),
        ]),
        const SizedBox(height: 14),
        StreamBuilder<QuerySnapshot<Map<String, dynamic>>>(
          stream: _deals.snapshots(),
          builder: (context, snap) {
            if (snap.hasError) {
              return Text('Special deals error: ${snap.error}. Publish updated firestore.rules.',
                  style: const TextStyle(color: Colors.red));
            }
            if (!snap.hasData) return const CircularProgressIndicator();
            final deals = snap.data!.docs.map(SpecialDeal.fromDoc).toList()
              ..sort((a, b) => a.sortOrder.compareTo(b.sortOrder));
            if (deals.isEmpty) {
              return const Text('No special deals yet. Create one or publish sample deals.');
            }
            return Column(children: [
              for (final deal in deals)
                Card(
                  color: const Color(0xFFFBF8F1), elevation: 0,
                  shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14),
                      side: const BorderSide(color: _border)),
                  child: ListTile(
                    leading: CircleAvatar(backgroundColor: _green,
                        child: Text(deal.type == 'party' ? '🎉' : deal.type == 'bulk' ? '🍲' : '🥡')),
                    title: Text('${deal.typeLabel}: ${deal.title}',
                        style: const TextStyle(fontWeight: FontWeight.w900, color: _green)),
                    subtitle: Text('A\$${deal.price.toStringAsFixed(2)}'
                        '${deal.serves.isEmpty ? '' : ' · ${deal.serves}'}'
                        ' · ${deal.branchName} · pre-order ${deal.preorderLeadHours}h'
                        '${deal.isSample ? ' · SAMPLE' : ''}\n'
                        '${deal.isPublished && deal.isActive ? 'Published to Customer' : 'Not published'}'),
                    isThreeLine: true,
                    trailing: Wrap(spacing: 2, children: [
                      Switch(
                        activeThumbColor: _green,
                        value: deal.isPublished && deal.isActive,
                        onChanged: (v) => _deals.doc(deal.id).update({
                          'isPublished': v, 'isActive': true,
                          'updatedAt': FieldValue.serverTimestamp(),
                        }),
                      ),
                      IconButton(icon: const Icon(Icons.copy_outlined), tooltip: 'Duplicate',
                          onPressed: () async {
                            final ref = _deals.doc();
                            await ref.set({...deal.toMap(), 'title': '${deal.title} copy',
                              'isPublished': false, 'isSample': false,
                              'createdAt': FieldValue.serverTimestamp(),
                              'updatedAt': FieldValue.serverTimestamp()});
                          }),
                      IconButton(icon: const Icon(Icons.edit_outlined), tooltip: 'Edit',
                          onPressed: () => _edit(context, deal)),
                      IconButton(icon: const Icon(Icons.delete_outline), tooltip: 'Delete',
                          onPressed: () async {
                            final ok = await showDialog<bool>(context: context,
                                builder: (_) => AlertDialog(
                                      title: const Text('Delete deal?'),
                                      content: Text(deal.title),
                                      actions: [
                                        TextButton(onPressed: () => Navigator.pop(context, false), child: const Text('Cancel')),
                                        FilledButton(onPressed: () => Navigator.pop(context, true), child: const Text('Delete')),
                                      ],
                                    ));
                            if (ok == true) await _deals.doc(deal.id).delete();
                          }),
                    ]),
                  ),
                ),
            ]);
          },
        ),
      ]),
    );
  }
}

class SpecialDealEditScreen extends StatefulWidget {
  final SpecialDeal? deal;
  const SpecialDealEditScreen({super.key, this.deal});
  @override
  State<SpecialDealEditScreen> createState() => _SpecialDealEditScreenState();
}

class _SpecialDealEditScreenState extends State<SpecialDealEditScreen> {
  late String _type = widget.deal?.type ?? 'party';
  late String _branchId = widget.deal?.branchId ?? 'all';
  late bool _published = widget.deal?.isPublished ?? true;
  late bool _active = widget.deal?.isActive ?? true;
  DateTime? _startsAt;
  DateTime? _endsAt;
  bool _saving = false;

  final _title = TextEditingController();
  final _description = TextEditingController();
  final _serves = TextEditingController();
  final _price = TextEditingController();
  final _oldPrice = TextEditingController();
  final _includes = TextEditingController();
  final _choices = TextEditingController();
  final _addons = TextEditingController();
  final _leadHours = TextEditingController(text: '24');
  final _imageUrl = TextEditingController();
  final _sort = TextEditingController(text: '0');

  @override
  void initState() {
    super.initState();
    final d = widget.deal;
    if (d != null) {
      _title.text = d.title; _description.text = d.description; _serves.text = d.serves;
      _price.text = d.price.toStringAsFixed(2);
      _oldPrice.text = d.oldPrice?.toStringAsFixed(2) ?? '';
      _includes.text = d.includes.join(', ');
      _choices.text = d.choiceGroups
          .map((g) => '${g.label} | ${g.choose} | ${g.options.join(', ')}').join('\n');
      _addons.text = d.addons.map((a) => '${a.name} : ${a.price.toStringAsFixed(2)}').join('\n');
      _leadHours.text = '${d.preorderLeadHours}';
      _imageUrl.text = d.imageUrl; _sort.text = '${d.sortOrder}';
      _startsAt = d.startsAt; _endsAt = d.endsAt;
    }
  }

  @override
  void dispose() {
    for (final c in [_title, _description, _serves, _price, _oldPrice, _includes,
      _choices, _addons, _leadHours, _imageUrl, _sort]) { c.dispose(); }
    super.dispose();
  }

  List<String> _csv(String v) => v.split(',').map((e) => e.trim()).where((e) => e.isNotEmpty).toList();

  List<DealChoiceGroup> _parseChoices() {
    final groups = <DealChoiceGroup>[];
    for (final line in _choices.text.split('\n')) {
      final parts = line.split('|').map((e) => e.trim()).toList();
      if (parts.length < 3 || parts[0].isEmpty) continue;
      groups.add(DealChoiceGroup(label: parts[0],
          choose: int.tryParse(parts[1]) ?? 1, options: _csv(parts.sublist(2).join('|'))));
    }
    return groups;
  }

  List<DealAddon> _parseAddons() {
    final addons = <DealAddon>[];
    for (final line in _addons.text.split('\n')) {
      final i = line.lastIndexOf(':');
      if (i <= 0) continue;
      addons.add(DealAddon(name: line.substring(0, i).trim(),
          price: double.tryParse(line.substring(i + 1).trim()) ?? 0));
    }
    return addons;
  }

  Future<void> _pickDate(bool start) async {
    final now = DateTime.now();
    final picked = await showDatePicker(context: context,
        initialDate: (start ? _startsAt : _endsAt) ?? now,
        firstDate: DateTime(now.year - 1), lastDate: DateTime(now.year + 2));
    if (picked != null) setState(() => start ? _startsAt = picked : _endsAt = picked);
  }

  Future<void> _save() async {
    final title = _title.text.trim();
    final price = double.tryParse(_price.text.trim()) ?? 0;
    if (title.isEmpty || price <= 0) {
      ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Enter deal title and price.')));
      return;
    }
    setState(() => _saving = true);
    try {
      final deal = SpecialDeal(
        id: widget.deal?.id ?? '', type: _type, title: title,
        description: _description.text.trim(), serves: _serves.text.trim(),
        price: price, oldPrice: double.tryParse(_oldPrice.text.trim()),
        includes: _csv(_includes.text), choiceGroups: _parseChoices(), addons: _parseAddons(),
        branchId: _branchId, branchName: _branches[_branchId] ?? 'All branches',
        pickupOnly: true,
        preorderLeadHours: int.tryParse(_leadHours.text.trim()) ?? 2,
        startsAt: _startsAt, endsAt: _endsAt,
        isActive: _active, isPublished: _published,
        imageUrl: _imageUrl.text.trim(),
        sortOrder: int.tryParse(_sort.text.trim()) ?? 0,
        isSample: widget.deal?.isSample ?? false,
      );
      final col = FirebaseFirestore.instance.collection('special_deals');
      final ref = deal.id.isEmpty ? col.doc() : col.doc(deal.id);
      await ref.set({...deal.toMap(),
        if (deal.id.isEmpty) 'createdAt': FieldValue.serverTimestamp(),
        'updatedAt': FieldValue.serverTimestamp()}, SetOptions(merge: true));
      if (_published && _active) {
        try {
          await NotificationService().notifyCustomer(userId: null, type: 'promo',
              title: 'New ${deal.typeLabel}: $title',
              body: 'A\$${price.toStringAsFixed(2)}${deal.serves.isEmpty ? '' : ' for ${deal.serves}'}. Pickup only, pre-order required.');
        } catch (_) {}
      }
      if (mounted) Navigator.pop(context, true);
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(
          content: Text('Save failed. Publish updated firestore.rules first. $e')));
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  Widget _field(String label, TextEditingController c,
      {String? hint, int lines = 1, TextInputType? keyboard}) => Padding(
        padding: const EdgeInsets.only(bottom: 12),
        child: TextField(controller: c, maxLines: lines, keyboardType: keyboard,
            decoration: InputDecoration(labelText: label, hintText: hint, filled: true,
                fillColor: const Color(0xFFFBF8F1),
                border: OutlineInputBorder(borderRadius: BorderRadius.circular(12),
                    borderSide: const BorderSide(color: _border)))),
      );

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: const Color(0xFFF7F3EF),
      appBar: AppBar(backgroundColor: _green, foregroundColor: Colors.white,
          title: Text(widget.deal == null ? 'Create special deal' : 'Edit special deal')),
      body: ListView(padding: const EdgeInsets.all(20), children: [
        DropdownButtonFormField<String>(
          value: _type,
          decoration: const InputDecoration(labelText: 'Deal type', filled: true, fillColor: Colors.white),
          items: const [
            DropdownMenuItem(value: 'party', child: Text('🎉 Party Deal')),
            DropdownMenuItem(value: 'bulk', child: Text('🍲 Bulk Orders')),
            DropdownMenuItem(value: 'takeaway', child: Text('🥡 Takeaway Special Deal')),
          ],
          onChanged: (v) => setState(() => _type = v ?? 'party'),
        ),
        const SizedBox(height: 12),
        _field('Title', _title, hint: 'Party Deal / Bulk Chicken Tikka Tray / Takeaway Deal 1'),
        _field('Description', _description, lines: 3),
        Row(children: [
          Expanded(child: _field('Serves', _serves, hint: '10-12 people')),
          const SizedBox(width: 12),
          Expanded(child: _field('Price A\$', _price, keyboard: TextInputType.number)),
          const SizedBox(width: 12),
          Expanded(child: _field('Old price A\$ optional', _oldPrice, keyboard: TextInputType.number)),
        ]),
        _field('Deal includes, comma separated', _includes, hint: 'Rice, Naan, Raita'),
        _field('Choice groups, one per line: Label | choose | option, option', _choices, lines: 4,
            hint: 'Starters of your choice | 2 | Veg Samosa, Chicken Tikka, Paneer Tikka\n'
                'Mains of your choice | 3 | Butter Chicken, Lamb Rogan Josh, Daal Makhani\n'
                'Soft drink can | 1 | Coke, Sprite, Fanta'),
        _field('Add-ons, one per line: Name : price', _addons, lines: 3,
            hint: 'Add one more starter : 39\nAdd dessert : 20'),
        Row(children: [
          Expanded(child: DropdownButtonFormField<String>(
            value: _branchId,
            decoration: const InputDecoration(labelText: 'Branch', filled: true, fillColor: Colors.white),
            items: [for (final e in _branches.entries)
              DropdownMenuItem(value: e.key, child: Text(e.value))],
            onChanged: (v) => setState(() => _branchId = v ?? 'all'),
          )),
          const SizedBox(width: 12),
          Expanded(child: _field('Pre-order lead hours', _leadHours, keyboard: TextInputType.number)),
          const SizedBox(width: 12),
          Expanded(child: _field('Sort order', _sort, keyboard: TextInputType.number)),
        ]),
        _field('Image URL or asset path optional', _imageUrl,
            hint: 'Blank = Delhi Nights generated category image'),
        Row(children: [
          Expanded(child: OutlinedButton.icon(onPressed: () => _pickDate(true),
              icon: const Icon(Icons.calendar_month),
              label: Text(_startsAt == null ? 'Start date' : 'From ${_startsAt!.day}/${_startsAt!.month}/${_startsAt!.year}'))),
          const SizedBox(width: 10),
          Expanded(child: OutlinedButton.icon(onPressed: () => _pickDate(false),
              icon: const Icon(Icons.event_busy),
              label: Text(_endsAt == null ? 'End date' : 'Until ${_endsAt!.day}/${_endsAt!.month}/${_endsAt!.year}'))),
        ]),
        SwitchListTile(title: const Text('Publish to Customer app'),
            subtitle: const Text('Shows on Customer Home and Offers'),
            activeThumbColor: _green, value: _published,
            onChanged: (v) => setState(() => _published = v)),
        SwitchListTile(title: const Text('Active'),
            activeThumbColor: _green, value: _active,
            onChanged: (v) => setState(() => _active = v)),
        const ListTile(leading: Icon(Icons.shopping_bag_outlined, color: _gold),
            title: Text('Pickup only'), subtitle: Text('Delivery remains disabled.')),
        const SizedBox(height: 12),
        FilledButton(
          style: FilledButton.styleFrom(backgroundColor: _green, foregroundColor: Colors.white,
              padding: const EdgeInsets.symmetric(vertical: 16)),
          onPressed: _saving ? null : _save,
          child: Text(_saving ? 'Saving...' : 'Save and publish deal',
              style: const TextStyle(fontWeight: FontWeight.w900)),
        ),
      ]),
    );
  }
}
