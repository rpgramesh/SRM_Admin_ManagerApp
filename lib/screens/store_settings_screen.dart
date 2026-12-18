import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter/material.dart';

import '../services/notification_service.dart';

/// Phase 2: Store settings (Uber Eats Manager style).
///
/// Writes storeSettings/main. Customer app reads isOpen, holidayClosed,
/// busyMode, prepMinutes and busyExtraMinutes before checkout.
/// Firestore rules must allow: public read, manager write.
class StoreSettingsScreen extends StatefulWidget {
  const StoreSettingsScreen({super.key});

  @override
  State<StoreSettingsScreen> createState() => _StoreSettingsScreenState();
}

class _StoreSettingsScreenState extends State<StoreSettingsScreen> {
  static const _days = [
    'Monday',
    'Tuesday',
    'Wednesday',
    'Thursday',
    'Friday',
    'Saturday',
    'Sunday',
  ];

  final _name = TextEditingController(text: 'Delhi Nights');
  final _address = TextEditingController();
  final _phone = TextEditingController();
  final _pickup = TextEditingController();
  final _delivery = TextEditingController();
  final _prep = TextEditingController(text: '20');
  final _busyExtra = TextEditingController(text: '15');
  final _holidayNote = TextEditingController();
  final Map<String, TextEditingController> _hours = {
    for (final d in _days) d: TextEditingController(text: '11:00-22:00'),
  };

  bool _isOpen = true;
  bool _busyMode = false;
  String _deliveryProvider = 'auto';
  bool _ownDriverEnabled = true;
  bool _uberDriverEnabled = false;
  bool _doordashEnabled = false;
  bool _holidayClosed = false;
  bool _specialRequests = true;
  bool _allergyRequests = true;
  bool _loaded = false;
  bool _saving = false;

  DocumentReference<Map<String, dynamic>> get _doc =>
      FirebaseFirestore.instance.collection('storeSettings').doc('main');

  void _load(Map<String, dynamic> data) {
    if (_loaded) return;
    _loaded = true;
    _name.text = data['name']?.toString() ?? 'Delhi Nights';
    _address.text = data['address']?.toString() ?? '';
    _phone.text = data['phone']?.toString() ?? '';
    _pickup.text = data['pickupInstructions']?.toString() ?? '';
    _delivery.text = data['deliveryInstructions']?.toString() ?? '';
    _prep.text = '${(data['prepMinutes'] as num?)?.toInt() ?? 20}';
    _busyExtra.text = '${(data['busyExtraMinutes'] as num?)?.toInt() ?? 15}';
    _holidayNote.text = data['holidayNote']?.toString() ?? '';
    _isOpen = data['isOpen'] != false;
    _busyMode = data['busyMode'] == true;
    _deliveryProvider = data['deliveryProvider']?.toString() ?? 'auto';
    _ownDriverEnabled = data['ownDriverEnabled'] != false;
    _uberDriverEnabled = data['uberDriverEnabled'] == true;
    _doordashEnabled = data['doordashEnabled'] == true;
    _holidayClosed = data['holidayClosed'] == true;
    _specialRequests = data['specialRequestsEnabled'] != false;
    _allergyRequests = data['allergyRequestsEnabled'] != false;
    final hours = data['hours'];
    if (hours is Map) {
      for (final d in _days) {
        final v = hours[d]?.toString();
        if (v != null && v.isNotEmpty) _hours[d]!.text = v;
      }
    }
  }

  Future<void> _save() async {
    setState(() => _saving = true);
    try {
      await _doc.set({
        'name': _name.text.trim(),
        'address': _address.text.trim(),
        'phone': _phone.text.trim(),
        'pickupInstructions': _pickup.text.trim(),
        'deliveryInstructions': _delivery.text.trim(),
        'isOpen': _isOpen,
        'busyMode': _busyMode,
        'prepMinutes': int.tryParse(_prep.text.trim()) ?? 20,
        'busyExtraMinutes': int.tryParse(_busyExtra.text.trim()) ?? 15,
        'holidayClosed': _holidayClosed,
        'holidayNote': _holidayNote.text.trim(),
        'specialRequestsEnabled': _specialRequests,
        'allergyRequestsEnabled': _allergyRequests,
        'hours': {for (final d in _days) d: _hours[d]!.text.trim()},
        'updatedAt': FieldValue.serverTimestamp(),
      }, SetOptions(merge: true));
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Store settings saved')),
      );
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            'Save failed: $e\nIf permission-denied, publish the updated firestore.rules (storeSettings) in Firebase Console.',
          ),
          duration: const Duration(seconds: 8),
        ),
      );
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }


  Future<void> _autoSave(String field, Object value) async {
    try {
      await _doc.set({
        field: value,
        'prepMinutes': int.tryParse(_prep.text.trim()) ?? 20,
        'busyExtraMinutes': int.tryParse(_busyExtra.text.trim()) ?? 15,
        'updatedAt': FieldValue.serverTimestamp(),
      }, SetOptions(merge: true));
      final storeMessages = {
        'isOpen': value == true
            ? ('Delhi Nights is open', 'We are open and taking orders.')
            : ('Delhi Nights is closed', 'We are currently closed. See you soon.'),
        'busyMode': value == true
            ? ('Kitchen is busy', 'Preparation may take a little longer than usual.')
            : ('Kitchen back to normal', 'Normal preparation times have resumed.'),
        'holidayClosed': value == true
            ? ('Holiday closure', 'Delhi Nights is closed for a holiday.')
            : ('We are back', 'Holiday closure has ended.'),
      };
      final storeMessage = storeMessages[field];
      if (storeMessage != null) {
        try {
          await NotificationService().notifyCustomer(
            userId: null,
            type: 'store',
            title: storeMessage.$1,
            body: storeMessage.$2,
          );
        } catch (_) {}
      }
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(field == 'hours' ? 'Saved: Opening hours' : 'Saved: $field ${value is bool ? (value ? 'ON' : 'OFF') : value}')), 
      );
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Save failed: $e')),
      );
    }
  }

  @override
  void dispose() {
    for (final c in [
      _name,
      _address,
      _phone,
      _pickup,
      _delivery,
      _prep,
      _busyExtra,
      _holidayNote,
      ..._hours.values,
    ]) {
      c.dispose();
    }
    super.dispose();
  }

  Widget _field(String label, TextEditingController c,
      {TextInputType? keyboard, int maxLines = 1}) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 12),
      child: TextField(
        controller: c,
        keyboardType: keyboard,
        maxLines: maxLines,
        decoration: InputDecoration(
          labelText: label,
          border: const OutlineInputBorder(),
        ),
      ),
    );
  }


  TimeOfDay _parseTime(String text, int index, TimeOfDay fallback) {
    final m = RegExp(r'(\d{1,2}):(\d{2})').allMatches(text).toList();
    if (m.length <= index) return fallback;
    return TimeOfDay(hour: int.parse(m[index].group(1)!) % 24,
        minute: int.parse(m[index].group(2)!));
  }

  String _fmt(TimeOfDay t) =>
      '${t.hour.toString().padLeft(2, '0')}:${t.minute.toString().padLeft(2, '0')}';

  Future<void> _pickTime(String day, bool isOpen) async {
    final text = _hours[day]!.text;
    final initial = _parseTime(text, isOpen ? 0 : 1,
        isOpen ? const TimeOfDay(hour: 11, minute: 0) : const TimeOfDay(hour: 22, minute: 0));
    final picked = await showTimePicker(context: context, initialTime: initial);
    if (picked == null) return;
    final open = isOpen ? picked : _parseTime(text, 0, const TimeOfDay(hour: 11, minute: 0));
    final close = isOpen ? _parseTime(text, 1, const TimeOfDay(hour: 22, minute: 0)) : picked;
    setState(() => _hours[day]!.text = '${_fmt(open)}-${_fmt(close)}');
    _autoSave('hours', {for (final d in _days) d: _hours[d]!.text.trim()});
  }

  Widget _hoursRow(String day) {
    final text = _hours[day]!.text;
    final closed = text.toLowerCase().contains('closed');
    final open = _parseTime(text, 0, const TimeOfDay(hour: 11, minute: 0));
    final close = _parseTime(text, 1, const TimeOfDay(hour: 22, minute: 0));
    return Card(
      margin: const EdgeInsets.only(bottom: 8),
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 8),
        child: Row(children: [
          SizedBox(width: 84, child: Text(day,
              style: const TextStyle(fontWeight: FontWeight.w700))),
          if (!closed) ...[
            OutlinedButton(onPressed: () => _pickTime(day, true),
                child: Text('Open ${open.format(context)}')),
            const SizedBox(width: 8),
            OutlinedButton(onPressed: () => _pickTime(day, false),
                child: Text('Close ${close.format(context)}')),
          ] else
            const Text('Closed', style: TextStyle(color: Colors.red, fontWeight: FontWeight.w700)),
          const Spacer(),
          Switch(value: !closed, onChanged: (v) {
            setState(() => _hours[day]!.text = v ? '11:00-22:00' : 'Closed');
            _autoSave('hours', {for (final d in _days) d: _hours[d]!.text.trim()});
          }),
        ]),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return StreamBuilder<DocumentSnapshot<Map<String, dynamic>>>(
      stream: _doc.snapshots(),
      builder: (context, snapshot) {
        if (snapshot.hasError) {
          return Center(
            child: Padding(
              padding: const EdgeInsets.all(24),
              child: Text(
                'Store settings error: ${snapshot.error}\n\n'
                'Publish updated firestore.rules with storeSettings '
                '(public read, manager write), then reopen Store.',
              ),
            ),
          );
        }
        if (!snapshot.hasData) {
          return const Center(child: CircularProgressIndicator());
        }
        _load(snapshot.data!.data() ?? {});

        final effectivePrep = (int.tryParse(_prep.text.trim()) ?? 20) +
            (_busyMode ? (int.tryParse(_busyExtra.text.trim()) ?? 15) : 0);

        return SingleChildScrollView(
          padding: const EdgeInsets.all(20),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const Text(
                'Store',
                style: TextStyle(fontSize: 28, fontWeight: FontWeight.bold),
              ),
              const SizedBox(height: 4),
              Text(
                _holidayClosed
                    ? 'Holiday closed'
                    : _isOpen
                        ? 'Open - prep about $effectivePrep min${_busyMode ? ' (Busy Mode)' : ''}'
                        : 'Closed - customers cannot checkout',
              ),
              const SizedBox(height: 20),
              Card(
                child: Column(
                  children: [
                    SwitchListTile(
                      title: const Text('Store open'),
                      subtitle: const Text(
                          'Off = Customer app blocks checkout with closed message'),
                      value: _isOpen,
                      onChanged: (v) { setState(() => _isOpen = v); _autoSave('isOpen', v); },
                    ),
                    SwitchListTile(
                      title: const Text('Busy Mode'),
                      subtitle: const Text(
                          'Adds extra prep minutes and warns customer before payment'),
                      value: _busyMode,
                      onChanged: (v) { setState(() => _busyMode = v); _autoSave('busyMode', v); },
                    ),

                    // Delivery provider disabled for now; configure later.
                    if (false) ...[
                    const SizedBox(height: 8),
                    DropdownButtonFormField<String>(
                      value: _deliveryProvider,
                      decoration: const InputDecoration(labelText: 'Delivery provider',
                          helperText: 'Auto: own driver first, Uber courier if driver unavailable'),
                      items: const [
                        DropdownMenuItem(value: 'auto', child: Text('Auto (Own driver, else Uber)')),
                        DropdownMenuItem(value: 'own', child: Text('Own driver only')),
                        DropdownMenuItem(value: 'uber', child: Text('Uber courier only')),
                        DropdownMenuItem(value: 'doordash', child: Text('DoorDash courier only')),
                      ],
                      onChanged: (v) { if (v == null) return;
                        setState(() => _deliveryProvider = v); _autoSave('deliveryProvider', v); },
                    ),

                    Material(color: Colors.transparent, child: SwitchListTile(
                      title: const Text('🛵 Own driver'),
                      subtitle: const Text('Restaurant delivery person'),
                      value: _ownDriverEnabled,
                      onChanged: (v) { setState(() => _ownDriverEnabled = v); _autoSave('ownDriverEnabled', v); },
                    )),
                    Material(color: Colors.transparent, child: SwitchListTile(
                      title: const Text('🚗 Uber driver (Uber Direct)'),
                      subtitle: const Text('Needs Uber Direct account + API keys on server'),
                      value: _uberDriverEnabled,
                      onChanged: (v) { setState(() => _uberDriverEnabled = v); _autoSave('uberDriverEnabled', v); },
                    )),
                    Material(color: Colors.transparent, child: SwitchListTile(
                      title: const Text('🛍️ DoorDash driver (DoorDash Drive)'),
                      subtitle: const Text('Needs DoorDash Drive account + API keys on server'),
                      value: _doordashEnabled,
                      onChanged: (v) { setState(() => _doordashEnabled = v); _autoSave('doordashEnabled', v); },
                    )),
                    ],
                    SwitchListTile(
                      title: const Text('Holiday closed'),
                      subtitle: const Text('Blocks checkout until turned off'),
                      value: _holidayClosed,
                      onChanged: (v) { setState(() => _holidayClosed = v); _autoSave('holidayClosed', v); },
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 16),
              Row(
                children: [
                  Expanded(
                    child: _field('Preparation minutes', _prep,
                        keyboard: TextInputType.number),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: _field('Busy extra minutes', _busyExtra,
                        keyboard: TextInputType.number),
                  ),
                ],
              ),
              _field('Holiday note (shown to customer)', _holidayNote),
              const SizedBox(height: 8),
              const Text('Shop info',
                  style: TextStyle(fontSize: 20, fontWeight: FontWeight.bold)),
              const SizedBox(height: 12),
              _field('Restaurant name', _name),
              _field('Address', _address),
              _field('Phone', _phone, keyboard: TextInputType.phone),
              _field('Pickup instructions', _pickup, maxLines: 2),
              const SizedBox(height: 8),
              const Text('Opening hours',
                  style: TextStyle(fontSize: 20, fontWeight: FontWeight.bold)),
              const SizedBox(height: 4),
              const Text('Tap Open / Close time. Close after midnight is OK, e.g. 2:00 AM.'),
              const SizedBox(height: 12),
              for (final d in _days) _hoursRow(d),
              Card(
                child: Column(
                  children: [
                    SwitchListTile(
                      title: const Text('Special requests'),
                      value: _specialRequests,
                      onChanged: (v) { setState(() => _specialRequests = v); _autoSave('specialRequestsEnabled', v); },
                    ),
                    SwitchListTile(
                      title: const Text('Allergy requests'),
                      value: _allergyRequests,
                      onChanged: (v) { setState(() => _allergyRequests = v); _autoSave('allergyRequestsEnabled', v); },
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 20),
              SizedBox(
                width: double.infinity,
                child: ElevatedButton(
                  onPressed: _saving ? null : _save,
                  child: Text(_saving ? 'Saving...' : 'Save store settings'),
                ),
              ),
            ],
          ),
        );
      },
    );
  }
}
