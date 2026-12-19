import 'dart:convert';

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:http/http.dart' as http;
import 'package:speech_to_text/speech_to_text.dart';

/// Rule-based Admin voice assistant (no AI API key).
/// Mic + text chat sheet: sales, orders, reservations, customers, menu
/// add/edit/sold-out/delete, store status/hours, promos, gift cards,
/// payments summary, Google rating and page navigation.
/// Destructive or store-changing actions always ask for confirmation first.
class AdminVoiceAssistant {
  static Future<void> show(
    BuildContext context, {
    required void Function(int index) onNavigate,
  }) {
    return showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (_) => _AdminAssistantSheet(onNavigate: onNavigate),
    );
  }
}

const _green = Color(0xFF173D2A);
const _gold = Color(0xFFC9A227);
const _cream = Color(0xFFF7F3EF);
const _border = Color(0xFFE3D5B8);

class _Msg {
  final String text;
  final bool mine;
  const _Msg(this.text, this.mine);
}

class _Pending {
  final String label;
  final Future<String> Function() run;
  const _Pending(this.label, this.run);
}

class _AdminAssistantSheet extends StatefulWidget {
  final void Function(int index) onNavigate;
  const _AdminAssistantSheet({required this.onNavigate});
  @override
  State<_AdminAssistantSheet> createState() => _AdminAssistantSheetState();
}

class _AdminAssistantSheetState extends State<_AdminAssistantSheet> {
  final _speech = SpeechToText();
  final _input = TextEditingController();
  final _scroll = ScrollController();
  final List<_Msg> _msgs = [
    const _Msg(
        'Hello, I am your Delhi Nights Admin Voice Assistant. Try: "Total sales today", '
        '"How many pending orders", "Reservations today", "Price of butter chicken", '
        '"Mark aloo puri sold out", "Add menu item paneer tikka price 18 category starters", '
        '"Delete menu item aloo puri", "Store status", "Change opening hours 9:30", "Open orders".',
        false),
  ];
  bool _listening = false;
  bool _starting = false;
  bool _speechReady = false;
  bool _handledFinal = false;
  bool _statusIsError = false;
  bool _busy = false;
  String _status = '';
  String _liveTranscript = '';
  int _micSession = 0;
  _Pending? _pending;

  FirebaseFirestore get _db => FirebaseFirestore.instance;
  static String get _baseUrl =>
      const String.fromEnvironment('STRIPE_API_BASE_URL').isNotEmpty
          ? const String.fromEnvironment('STRIPE_API_BASE_URL')
          : (defaultTargetPlatform == TargetPlatform.android && !kIsWeb
              ? 'http://10.0.2.2:4242'
              : 'http://localhost:4242');

  @override
  void dispose() {
    _speech.stop();
    _input.dispose();
    _scroll.dispose();
    super.dispose();
  }

  void _add(String text, bool mine) {
    if (!mounted) return;
    setState(() => _msgs.add(_Msg(text, mine)));
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (_scroll.hasClients) {
        _scroll.jumpTo(_scroll.position.maxScrollExtent);
      }
    });
  }

  String _money(num v) => 'A\$${v.toStringAsFixed(2)}';

  Future<bool> _isManager() async {
    final user = FirebaseAuth.instance.currentUser;
    if (user == null) return false;
    try {
      final doc = await _db.collection('staff').doc(user.uid).get();
      final role = doc.data()?['role']?.toString();
      return role == 'manager' || role == 'admin';
    } catch (_) {
      return false;
    }
  }

  Future<void> _toggleMic() async {
    // Tap again stops recording and uses words heard so far.
    if (_listening || _speech.isListening) {
      _micSession++; // cancel any start still in progress
      await _speech.stop();
      if (mounted) {
        setState(() {
          _listening = false;
          _starting = false;
          _status = '';
          _statusIsError = false;
        });
      }
      final text = (_liveTranscript.isNotEmpty ? _liveTranscript : _input.text)
          .trim();
      if (text.isNotEmpty && !_handledFinal) {
        _handledFinal = true;
        _submit(text);
      }
      return;
    }
    _handledFinal = false;
    _liveTranscript = '';
    final session = ++_micSession;
    // Show the red Listening banner immediately on tap, before any await,
    // so Admin can see the system is listening (same as Customer app).
    if (mounted) {
      setState(() {
        _listening = true;
        _starting = true;
        _status = 'Listening... speak now';
        _statusIsError = false;
      });
    }
    void fail(String banner, String chat) {
      if (mounted) {
        setState(() {
          _listening = false;
          _starting = false;
          _status = banner;
          _statusIsError = true;
        });
      }
      _add(chat, false);
    }

    try {
      if (!_speechReady) {
        _speechReady = await _speech.initialize(
          debugLogging: true,
          onStatus: (status) {
            if (!mounted) return;
            if (status == 'listening') {
              setState(() {
                _listening = true;
                _statusIsError = false;
                if (_liveTranscript.isEmpty) {
                  _status = 'Listening... speak now';
                }
              });
            } else if ((status == 'done' || status == 'notListening') &&
                !_starting) {
              setState(() {
                _listening = false;
                if (!_statusIsError) _status = '';
              });
            }
          },
          onError: (e) {
            fail(
              'Microphone error - please allow microphone and tap mic again',
              'Microphone error: ${e.errorMsg}. In Chrome, click the lock/tune icon '
              'left of localhost:7357, set Microphone = Allow, reload and tap mic again. '
              'You can also type below.',
            );
          },
        );
      }
      if (session != _micSession || !mounted) return;
      if (!_speechReady) {
        fail(
          'Microphone not available in this browser',
          'Microphone is not available in this browser. Please type below, '
          'or allow microphone for localhost:7357 in Chrome.',
        );
        return;
      }
      if (!await _speech.hasPermission) {
        fail(
          'Microphone permission blocked - set Microphone = Allow in Chrome',
          'Microphone permission blocked. Click the lock/tune icon left of '
          'localhost:7357, Microphone = Allow, reload, then tap mic.',
        );
        return;
      }
      String? locale;
      try {
        final locales = await _speech.locales();
        for (final l in locales) {
          if (l.localeId.toLowerCase().startsWith('en_au') ||
              l.localeId.toLowerCase().startsWith('en-au')) {
            locale = l.localeId;
            break;
          }
        }
        locale ??= (await _speech.systemLocale())?.localeId;
      } catch (_) {}
      if (session != _micSession || !mounted) return;
      // Banner stays visible; starting phase ends as listen() begins.
      setState(() {
        _listening = true;
        _starting = false;
        _status = 'Listening... speak now';
        _statusIsError = false;
      });
      await _speech.listen(
        localeId: locale,
        listenOptions: SpeechListenOptions(
          partialResults: true,
          cancelOnError: false,
          listenMode: ListenMode.dictation,
          listenFor: const Duration(seconds: 25),
          pauseFor: const Duration(seconds: 4),
        ),
        onSoundLevelChange: (level) {
          if (mounted && _listening && _liveTranscript.isEmpty) {
            setState(() => _status = level > 0.5
                ? 'Listening... I can hear you'
                : 'Listening... speak now');
          }
        },
        onResult: (r) {
          if (!mounted) return;
          final words = r.recognizedWords.trim();
          setState(() {
            _liveTranscript = words;
            _input.text = r.recognizedWords;
            _input.selection =
                TextSelection.collapsed(offset: r.recognizedWords.length);
            _status = words.isEmpty
                ? 'Listening... speak now'
                : (r.finalResult ? '' : 'Heard: $words');
            if (r.finalResult) _listening = false;
          });
          if (r.finalResult && words.isNotEmpty && !_handledFinal) {
            _handledFinal = true;
            _submit(words);
          }
        },
      );
    } catch (e) {
      fail(
        'Could not start microphone - please allow microphone and tap mic again',
        'Could not start microphone: $e. Allow microphone in Chrome for '
        'localhost:7357, reload page, or type below.',
      );
    }
  }

  Future<void> _submit(String raw) async {
    final text = raw.trim();
    if (text.isEmpty || _busy) return;
    _input.clear();
    _add(text, true);
    setState(() => _busy = true);
    try {
      final reply = await _handle(text);
      if (reply.isNotEmpty) _add(reply, false);
    } catch (e) {
      _add('Sorry, that failed: $e', false);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  String _norm(String s) => s
      .toLowerCase()
      .replaceAll('a.m.', 'am')
      .replaceAll('p.m.', 'pm')
      .replaceAll(RegExp(r'[^a-z0-9. ]'), ' ')
      .replaceAll(RegExp(r'\s+'), ' ')
      .trim();

  bool _has(String t, List<String> words) => words.any(t.contains);

  DateTime? _dateOf(Map<String, dynamic> d) {
    final v = d['createdAt'] ?? d['orderTime'] ?? d['paidAt'];
    if (v is Timestamp) return v.toDate();
    if (v is num) return DateTime.fromMillisecondsSinceEpoch(v.toInt());
    return null;
  }

  bool _isPaid(Map<String, dynamic> d) {
    final p = d['paymentStatus']?.toString();
    return p == null || p == 'succeeded';
  }

  Future<List<Map<String, dynamic>>> _orders() async {
    final snap = await _db.collection('orders').get();
    return snap.docs.map((d) => {...d.data(), '_id': d.id}).toList();
  }

  Future<String> _salesReply(String t) async {
    final orders = (await _orders()).where(_isPaid).toList();
    final now = DateTime.now();
    final String label;
    final DateTime from;
    if (_has(t, ['month'])) {
      label = 'this month';
      from = DateTime(now.year, now.month, 1);
    } else if (_has(t, ['week', '7 day', 'seven'])) {
      label = 'last 7 days';
      from = now.subtract(const Duration(days: 7));
    } else if (_has(t, ['yesterday'])) {
      label = 'yesterday';
      from = DateTime(now.year, now.month, now.day - 1);
      final to = DateTime(now.year, now.month, now.day);
      final list = orders.where((d) {
        final dt = _dateOf(d);
        return dt != null && !dt.isBefore(from) && dt.isBefore(to);
      }).toList();
      return _salesText(label, list);
    } else {
      label = 'today';
      from = DateTime(now.year, now.month, now.day);
    }
    final list = orders.where((d) {
      final dt = _dateOf(d);
      return dt != null && !dt.isBefore(from);
    }).toList();
    return _salesText(label, list);
  }

  String _salesText(String label, List<Map<String, dynamic>> list) {
    final total = list.fold<double>(
        0, (s, d) => s + ((d['totalAmount'] as num?)?.toDouble() ?? 0));
    final avg = list.isEmpty ? 0.0 : total / list.length;
    final byBranch = <String, double>{};
    for (final d in list) {
      final b = d['branchName']?.toString() ?? 'Cobblebank';
      byBranch[b] =
          (byBranch[b] ?? 0) + ((d['totalAmount'] as num?)?.toDouble() ?? 0);
    }
    final branchText = byBranch.length > 1
        ? '\n' +
            byBranch.entries
                .map((e) => '${e.key}: ${_money(e.value)}')
                .join('\n')
        : '';
    return 'Total sales $label: ${_money(total)} from ${list.length} paid orders. '
        'Average order ${_money(avg)}.$branchText';
  }

  Future<String> _ordersReply(String t) async {
    final orders = await _orders();
    final paid = orders.where(_isPaid).toList();
    int count(String s) =>
        paid.where((d) => d['status']?.toString() == s).length;
    final now = DateTime.now();
    final today = paid.where((d) {
      final dt = _dateOf(d);
      return dt != null &&
          dt.year == now.year &&
          dt.month == now.month &&
          dt.day == now.day;
    }).length;
    if (_has(t, ['pending', 'needs attention', 'attention'])) {
      final pending = paid
          .where((d) => d['status']?.toString() == 'pending')
          .toList()
        ..sort((a, b) => (_dateOf(b) ?? now).compareTo(_dateOf(a) ?? now));
      if (pending.isEmpty) return 'No pending orders. Kitchen is clear.';
      final lines = pending.take(5).map((d) {
        final name = d['customerName']?.toString() ?? 'Guest';
        final total = (d['totalAmount'] as num?)?.toDouble() ?? 0;
        return '#${d['_id'].toString().substring(0, 6)} $name ${_money(total)}';
      }).join('\n');
      return '${pending.length} pending orders need attention:\n$lines\nSay "open orders" to manage them.';
    }
    return 'Orders today: $today paid. Pending ${count('pending')}, '
        'preparing ${count('preparing')}, ready ${count('readyForPickup') + count('ready')}, '
        'completed ${count('completed')}. Say "open orders" to see them.';
  }

  Future<String> _reservationsReply() async {
    final now = DateTime.now();
    final today =
        '${now.year}-${now.month.toString().padLeft(2, '0')}-${now.day.toString().padLeft(2, '0')}';
    final snap = await _db
        .collection('reservations')
        .where('date', isEqualTo: today)
        .get();
    final active = snap.docs
        .map((d) => d.data())
        .where((d) => !['cancelled', 'completed', 'released']
            .contains(d['status']?.toString()))
        .toList();
    if (active.isEmpty) {
      return 'No active reservations today. Say "open reservations" to check other days.';
    }
    final lines = active.take(6).map((d) {
      final tables = (d['tableNumbers'] as List?)?.join(' + ') ??
          '${d['tableNumber'] ?? '?'}';
      return 'Table $tables, ${d['time'] ?? ''}, ${d['partySize'] ?? d['guests'] ?? '?'} guests, '
          '${d['customerName'] ?? d['name'] ?? 'Guest'}, ${d['status'] ?? 'pending'}';
    }).join('\n');
    return '${active.length} reservations today:\n$lines';
  }

  Future<String> _customersReply() async {
    final orders = await _orders();
    final emails = <String>{};
    for (final d in orders) {
      final e = d['customerEmail']?.toString() ?? d['email']?.toString() ?? '';
      if (e.isNotEmpty) emails.add(e.toLowerCase());
    }
    return 'Customers from paid orders: ${emails.length} unique email customers '
        'across ${orders.length} orders. Say "open customers" for the full list and Google reviews.';
  }

  Future<String> _googleReply() async {
    try {
      final res = await http
          .get(Uri.parse('$_baseUrl/google-reviews'))
          .timeout(const Duration(seconds: 12));
      final data = json.decode(res.body) as Map<String, dynamic>;
      if (data['configured'] != true) {
        return 'Google reviews are not configured on the payment server yet.';
      }
      return 'Google rating for ${data['name'] ?? 'Delhi Nights Cobblebank'}: '
          '${data['rating']} stars from ${data['totalReviews'] ?? data['userRatingCount'] ?? '?'} reviews. '
          'Latest 5 reviews are in Customers page.';
    } catch (_) {
      return 'Could not reach payment server for Google reviews. Start it with: '
          'cd ~/Desktop/AllMobApps/SRM_CustomerApp/server && npm start';
    }
  }

  Future<String> _paymentsReply(String t) async {
    final range = _has(t, ['month'])
        ? 'month'
        : _has(t, ['today'])
            ? 'today'
            : '7d';
    try {
      final token = await FirebaseAuth.instance.currentUser?.getIdToken();
      final res = await http.get(
        Uri.parse('$_baseUrl/admin/payments?range=$range'),
        headers: {'Authorization': 'Bearer $token'},
      ).timeout(const Duration(seconds: 15));
      final data = json.decode(res.body) as Map<String, dynamic>;
      if (res.statusCode != 200) {
        return 'Payments error: ${data['error'] ?? res.statusCode}';
      }
      final s = (data['summary'] as Map?) ?? {};
      num cents(String k) => (s[k] as num?) ?? 0;
      return 'Stripe payments ($range, ${data['mode'] ?? ''} mode): '
          'gross ${_money(cents('gross') / 100)}, fees ${_money(cents('fees') / 100)}, '
          'refunds ${_money(cents('refunds') / 100)}, net ${_money(cents('net') / 100)}, '
          '${s['count'] ?? 0} payments. Say "open payments" for payouts and refunds.';
    } catch (_) {
      return 'Payment server not reachable. Start it with: '
          'cd ~/Desktop/AllMobApps/SRM_CustomerApp/server && npm start. '
          'Then say "payments summary" again, or "open payments".';
    }
  }

  Future<List<QueryDocumentSnapshot<Map<String, dynamic>>>> _menuDocs() async {
    final snap = await _db.collection('menuItems').get();
    return snap.docs;
  }

  QueryDocumentSnapshot<Map<String, dynamic>>? _findItem(
      List<QueryDocumentSnapshot<Map<String, dynamic>>> docs, String query) {
    final q = _norm(query);
    if (q.isEmpty) return null;
    QueryDocumentSnapshot<Map<String, dynamic>>? best;
    var bestScore = 0;
    for (final doc in docs) {
      final name = _norm(doc.data()['name']?.toString() ?? '');
      if (name.isEmpty) continue;
      var score = 0;
      if (name == q) score = 100;
      if (q.contains(name)) score = 90;
      if (name.contains(q)) score = 80;
      final words = name.split(' ').where((w) => w.length > 2);
      score += words.where(q.contains).length * 10;
      if (score > bestScore) {
        bestScore = score;
        best = doc;
      }
    }
    return bestScore >= 10 ? best : null;
  }

  String _itemLine(Map<String, dynamic> d) {
    final price = (d['price'] as num?)?.toDouble() ?? 0;
    final available = d['inStock'] != false && d['isAvailable'] != false;
    final desc = d['description']?.toString() ?? '';
    return '${d['name']} - ${d['category'] ?? 'General'} - ${_money(price)} - '
        '${available ? 'In stock' : 'SOLD OUT'}'
        '${desc.isEmpty ? '' : '\n$desc'}';
  }

  double? _priceIn(String t) {
    final m = RegExp(r'(?:price|for|to|at|dollars?|\$)\s*(\d+(?:\.\d{1,2})?)')
        .firstMatch(t);
    if (m != null) return double.tryParse(m.group(1)!);
    final nums = RegExp(r'(\d+(?:\.\d{1,2})?)').allMatches(t).toList();
    if (nums.isEmpty) return null;
    return double.tryParse(nums.last.group(1)!);
  }

  Future<String> _menuReply(String t) async {
    final docs = await _menuDocs();
    if (_has(t, ['sold out items', 'which items are sold', 'sold out list'])) {
      final sold = docs
          .where((d) =>
              d.data()['inStock'] == false || d.data()['isAvailable'] == false)
          .toList();
      if (sold.isEmpty) return 'No items are sold out. All ${docs.length} menu items are in stock.';
      return '${sold.length} sold out items:\n' +
          sold.take(10).map((d) => d.data()['name'].toString()).join(', ');
    }
    if (_has(t, ['how many menu', 'menu count', 'total items'])) {
      final sold = docs
          .where((d) =>
              d.data()['inStock'] == false || d.data()['isAvailable'] == false)
          .length;
      return 'Menu has ${docs.length} items, $sold sold out, ${docs.length - sold} in stock.';
    }
    final item = _findItem(docs, t);
    if (item == null) {
      return 'I could not find that menu item. Say the exact item name, '
          'for example "price of butter chicken".';
    }
    return _itemLine(item.data());
  }

  String _confirm(String label, Future<String> Function() run) {
    _pending = _Pending(label, run);
    return '$label\nTap Confirm below, or say "yes confirm". Say "cancel" to stop.';
  }

  Future<String> _menuWriteReply(String t) async {
    if (!await _isManager()) {
      return 'Menu changes need a manager/admin staff login. Please sign in with a manager account.';
    }
    final docs = await _menuDocs();

    if (_has(t, ['add menu', 'add item', 'new menu', 'create menu', 'add a'])) {
      var rest = t
          .replaceAll(
              RegExp(
                  r'^(please )?(add|create|new)( a)?( menu)?( item)?( called| named)? '),
              '')
          .trim();
      final price = _priceIn(rest);
      String category = 'Main Course';
      final catMatch =
          RegExp(r'category ([a-z ]+?)( price| description|$)').firstMatch(rest);
      if (catMatch != null) {
        category = catMatch.group(1)!.trim();
        category = category[0].toUpperCase() + category.substring(1);
      }
      String description = '';
      final descMatch = RegExp(r'description (.+)$').firstMatch(rest);
      if (descMatch != null) description = descMatch.group(1)!.trim();
      var name = rest
          .replaceAll(RegExp(r'price \d+(?:\.\d+)?( dollars?)?'), '')
          .replaceAll(RegExp(r'category [a-z ]+?(?= price| description|$)'), '')
          .replaceAll(RegExp(r'description .+$'), '')
          .replaceAll(RegExp(r'\b\d+(?:\.\d+)? dollars?\b'), '')
          .trim();
      if (name.isEmpty || price == null) {
        return 'Tell me item name and price. Example: "Add menu item paneer tikka price 18 category starters description grilled cottage cheese".';
      }
      name = name
          .split(' ')
          .map((w) => w.isEmpty ? w : w[0].toUpperCase() + w.substring(1))
          .join(' ');
      final existing = _findItem(docs, name);
      if (existing != null &&
          _norm(existing.data()['name'].toString()) == _norm(name)) {
        return '$name already exists in menu at ${_money((existing.data()['price'] as num?)?.toDouble() ?? 0)}. '
            'Say "change price of $name to ..." to update it.';
      }
      return _confirm(
          'Add new menu item?\n$name - $category - ${_money(price)}'
          '${description.isEmpty ? '' : '\n$description'}',
          () async {
        await _db.collection('menuItems').add({
          'name': name,
          'category': category,
          'price': price,
          'description': description,
          'imageUrl': '',
          'inStock': true,
          'isAvailable': true,
          'isVegetarian': false,
          'isSpicy': false,
          'updatedAt': FieldValue.serverTimestamp(),
        });
        return 'Added $name to menu at ${_money(price)}. It is in stock now.';
      });
    }

    final item = _findItem(docs, t);
    if (item == null) {
      return 'I could not find that menu item. Say exact name, for example "mark butter chicken sold out".';
    }
    final name = item.data()['name'].toString();

    if (_has(t, ['delete', 'remove menu', 'remove item'])) {
      return _confirm(
          'DELETE menu item $name permanently? This cannot be undone.',
          () async {
        await item.reference.delete();
        return 'Deleted $name from menu.';
      });
    }
    if (_has(t, ['sold out', 'out of stock', 'unavailable'])) {
      return _confirm('Mark $name as SOLD OUT?', () async {
        await item.reference.update({
          'inStock': false,
          'isAvailable': false,
          'updatedAt': FieldValue.serverTimestamp(),
        });
        return '$name is now sold out for customers.';
      });
    }
    if (_has(t, ['in stock', 'available', 'back in'])) {
      return _confirm('Mark $name as IN STOCK?', () async {
        await item.reference.update({
          'inStock': true,
          'isAvailable': true,
          'updatedAt': FieldValue.serverTimestamp(),
        });
        return '$name is back in stock.';
      });
    }
    if (_has(t, ['price', 'change', 'update', 'set'])) {
      final price = _priceIn(t);
      if (price == null) {
        return 'Tell me new price. Example: "Change price of $name to 19.99".';
      }
      final old = (item.data()['price'] as num?)?.toDouble() ?? 0;
      return _confirm(
          'Change $name price from ${_money(old)} to ${_money(price)}?',
          () async {
        await item.reference.update({
          'price': price,
          'updatedAt': FieldValue.serverTimestamp(),
        });
        return '$name price updated to ${_money(price)}.';
      });
    }
    return _itemLine(item.data());
  }


  // ---- Opening / closing hours voice commands ----
  // Examples: "please change the opening hours 9:30" (today),
  // "change today opening to 9:30 AM", "Monday opening 9:30",
  // "closing hours 10 PM", "all days opening 11 AM closing 10 PM",
  // "tomorrow closing 9 pm", "set Friday hours 11 am to 10 pm".
  bool _isHoursChange(String t) {
    final mentionsHours = _has(t, [
      'opening', 'closing', 'hours', 'open at', 'close at', 'opens at',
      'closes at'
    ]);
    if (!mentionsHours) return false;
    if (_has(t, ['what', 'status', 'show', 'tell me']) &&
        !_has(t, ['change', 'set', 'update', 'make'])) {
      return false;
    }
    return _has(t, ['change', 'set', 'update', 'make', 'to']) ||
        _parseVoiceTimes(t).isNotEmpty;
  }

  // Returns [hour24, minute, startIndex] for each spoken time.
  // _norm() turns "9:30" into "9 30" and "a.m." into "am".
  List<List<int>> _parseVoiceTimes(String t) {
    final out = <List<int>>[];
    final re = RegExp(r'\b(\d{1,2})(?:[ :](\d{2}))?\s*(am|pm)?\b');
    for (final m in re.allMatches(t)) {
      var hour = int.parse(m.group(1)!);
      final minute = m.group(2) == null ? 0 : int.parse(m.group(2)!);
      final mer = m.group(3);
      if (minute > 59) continue;
      if (mer != null) {
        if (hour < 1 || hour > 12) continue;
        if (mer == 'pm' && hour != 12) hour += 12;
        if (mer == 'am' && hour == 12) hour = 0;
      } else if (hour > 23) {
        continue;
      }
      // A bare number with no minutes and no am/pm is only a time when
      // it follows opening/closing/to/at, e.g. "closing 10".
      if (m.group(2) == null && mer == null) {
        final before = t.substring(0, m.start);
        if (!_has(before, ['opening', 'closing', 'open', 'close', 'hours', ' to ', ' at '])) {
          continue;
        }
      }
      out.add([hour, minute, m.start, mer == null ? 0 : 1]);
    }
    return out;
  }

  String _fmtHM(List<int> hm) =>
      '${hm[0].toString().padLeft(2, '0')}:${hm[1].toString().padLeft(2, '0')}';

  List<int> _existingHM(String text, int index, List<int> fallback) {
    final matches =
        RegExp(r'(\d{1,2}):(\d{2})\s*(am|pm)?', caseSensitive: false)
            .allMatches(text)
            .toList();
    if (matches.length <= index) return fallback;
    var hour = int.parse(matches[index].group(1)!);
    final minute = int.parse(matches[index].group(2)!);
    final mer = matches[index].group(3)?.toLowerCase();
    if (mer == 'pm' && hour != 12) hour += 12;
    if (mer == 'am' && hour == 12) hour = 0;
    return [hour % 24, minute];
  }

  Future<String> _hoursChangeReply(
      String t, DocumentSnapshot<Map<String, dynamic>> doc) async {
    final days = [
      'Monday', 'Tuesday', 'Wednesday', 'Thursday', 'Friday', 'Saturday',
      'Sunday'
    ];
    final times = _parseVoiceTimes(t);
    if (times.isEmpty) {
      return 'Tell me the new time. Examples: "Change opening hours 9:30", '
          '"Monday opening 9:30 AM", "Closing hours 10 PM", '
          '"All days opening 11 AM closing 10 PM".';
    }
    if (!await _isManager()) {
      return 'Opening hours changes need a manager/admin staff login.';
    }
    // Which day(s)?
    final now = DateTime.now();
    final today = days[now.weekday - 1];
    List<String> targetDays;
    String dayLabel;
    if (_has(t, ['all days', 'every day', 'daily', 'all week'])) {
      targetDays = List.of(days);
      dayLabel = 'all days';
    } else {
      final named = days.where((d) => t.contains(d.toLowerCase())).toList();
      if (named.isNotEmpty) {
        targetDays = named;
        dayLabel = named.join(' and ');
      } else if (t.contains('tomorrow')) {
        final d = days[now.add(const Duration(days: 1)).weekday - 1];
        targetDays = [d];
        dayLabel = '$d (tomorrow)';
      } else {
        targetDays = [today];
        dayLabel = '$today (today)';
      }
    }
    // Opening and/or closing time?
    List<int>? openHM;
    List<int>? closeHM;
    for (final tm in times) {
      final before = t.substring(0, tm[2]);
      final lastOpen = before.lastIndexOf(RegExp(r'opening|opens|open'));
      final lastClose = before.lastIndexOf(RegExp(r'closing|closes|close'));
      if (lastClose > lastOpen && closeHM == null) {
        closeHM = [tm[0], tm[1], tm[3]];
      } else if (openHM == null) {
        openHM = [tm[0], tm[1], tm[3]];
      } else if (closeHM == null) {
        closeHM = [tm[0], tm[1], tm[3]];
      }
    }
    // No am/pm spoken: opening 9:30 means morning; closing 10 means night.
    if (closeHM != null &&
        closeHM.length > 2 &&
        closeHM[2] == 0 &&
        closeHM[0] >= 1 &&
        closeHM[0] <= 11) {
      closeHM = [closeHM[0] + 12, closeHM[1]];
    }
    final d = doc.data() ?? {};
    final existing = (d['hours'] as Map?) ?? {};
    final newHours = <String, String>{
      for (final day in days) day: existing[day]?.toString() ?? '11:00-22:00',
    };
    final changes = <String>[];
    for (final day in targetDays) {
      final cur = newHours[day]!;
      final curOpen = _existingHM(cur, 0, [11, 0]);
      final curClose = _existingHM(cur, 1, [22, 0]);
      final o = openHM ?? curOpen;
      final c = closeHM ?? curClose;
      newHours[day] = '${_fmtHM(o)}-${_fmtHM(c)}';
      changes.add('$day: $cur -> ${newHours[day]}');
    }
    final what = openHM != null && closeHM != null
        ? 'opening ${_fmtHM(openHM)} and closing ${_fmtHM(closeHM)}'
        : openHM != null
            ? 'opening time to ${_fmtHM(openHM)}'
            : 'closing time to ${_fmtHM(closeHM!)}';
    return _confirm(
        'Change $dayLabel $what?\n${changes.join('\n')}'
        '${targetDays.length == 1 ? '\nNote: this changes every ${targetDays.first}, not only one date.' : ''}',
        () async {
      await doc.reference.set(
          {'hours': newHours, 'updatedAt': FieldValue.serverTimestamp()},
          SetOptions(merge: true));
      final check = await doc.reference.get();
      final saved = (check.data()?['hours'] as Map?) ?? {};
      final lines =
          targetDays.map((day) => '$day hours now ${saved[day]}').join(', ');
      return 'Saved opening hours. $lines.';
    });
  }

  Future<String> _storeReply(String t) async {
    final doc = await _db.collection('storeSettings').doc('main').get();
    final d = doc.data() ?? {};
    final hours = (d['hours'] as Map?) ?? {};
    final days = [
      'Monday', 'Tuesday', 'Wednesday', 'Thursday', 'Friday', 'Saturday', 'Sunday'
    ];
    final today = days[DateTime.now().weekday - 1];
    if (_isHoursChange(t)) return _hoursChangeReply(t, doc);
    if (_has(t, [
      'close store', 'open store', 'holiday', 'busy', 'turn on', 'turn off',
      'set prep', 'preparation time'
    ]) &&
        !_has(t, ['status', 'what', 'is store', 'opening hours', 'hours today'])) {
      if (!await _isManager()) {
        return 'Store changes need a manager/admin staff login.';
      }
      String? field;
      bool? value;
      String label = '';
      if (_has(t, ['holiday'])) {
        field = 'holidayClosed';
        value = !_has(t, ['off', 'end', 'open', 'back', 'remove']);
        label = value ? 'Turn ON Holiday closed (store closed)?' : 'Turn OFF Holiday closed (store back)?';
      } else if (_has(t, ['busy'])) {
        field = 'busyMode';
        value = !_has(t, ['off', 'normal', 'end']);
        label = value ? 'Turn ON Busy mode?' : 'Turn OFF Busy mode?';
      } else if (_has(t, ['prep', 'preparation'])) {
        final mins = _priceIn(t)?.toInt();
        if (mins == null) return 'Tell me minutes. Example: "Set prep time 25 minutes".';
        return _confirm('Set preparation time to $mins minutes?', () async {
          await doc.reference.set(
              {'prepMinutes': mins, 'updatedAt': FieldValue.serverTimestamp()},
              SetOptions(merge: true));
          return 'Preparation time set to $mins minutes.';
        });
      } else {
        field = 'isOpen';
        value = _has(t, ['open store', 'turn on']);
        label = value ? 'Set Store open ON?' : 'Set Store open OFF? Note: during opening hours, Holiday closed is the manual close.';
      }
      final f = field;
      final v = value;
      return _confirm(label, () async {
        await doc.reference.set(
            {f: v, 'updatedAt': FieldValue.serverTimestamp()},
            SetOptions(merge: true));
        return 'Saved: $f is now ${v ? 'ON' : 'OFF'}.';
      });
    }
    return 'Store status: ${d['name'] ?? 'Delhi Nights'}, '
        'Store open ${d['isOpen'] != false ? 'ON' : 'OFF'}, '
        'Holiday closed ${d['holidayClosed'] == true ? 'ON' : 'OFF'}, '
        'Busy mode ${d['busyMode'] == true ? 'ON' : 'OFF'}, '
        'prep ${d['prepMinutes'] ?? 20} minutes.\n'
        'Today ($today) hours: ${hours[today] ?? 'not set'}.\n'
        'All hours: ${days.map((day) => '$day ${hours[day] ?? '-'}').join(', ')}';
  }

  Future<String> _marketingReply() async {
    final promos = await _db.collection('promo_codes').get();
    final active = promos.docs.where((d) => d.data()['isActive'] != false).toList();
    final gifts = await _db.collection('gift_cards').get();
    final giftBalance = gifts.docs.fold<double>(
        0, (s, d) => s + ((d.data()['balance'] as num?)?.toDouble() ?? 0));
    final promoLines = active.take(6).map((d) {
      final p = d.data();
      final detail = p['type'] == 'percentage'
          ? '${p['value']}% off'
          : p['type'] == 'free_delivery'
              ? 'Free delivery'
              : '${_money((p['value'] as num?)?.toDouble() ?? 0)} off';
      return '${p['code']} - $detail, min ${_money((p['minOrderAmount'] as num?)?.toDouble() ?? 0)}, used ${p['usageCount'] ?? 0}';
    }).join('\n');
    return 'Active promo codes: ${active.length}\n$promoLines\n'
        'Gift cards: ${gifts.docs.length}, total balance ${_money(giftBalance)}. '
        'Say "open marketing" to create offers or gift cards.';
  }

  Future<String> _handle(String raw) async {
    final t = _norm(raw);
    if (_pending != null &&
        _has(t, ['yes', 'confirm', 'ok', 'proceed', 'do it'])) {
      final pending = _pending!;
      _pending = null;
      return pending.run();
    }
    if (_pending != null && _has(t, ['cancel', 'no', 'stop'])) {
      _pending = null;
      return 'Cancelled. Nothing was changed.';
    }
    if (_has(t, ['open ', 'go to', 'show page', 'navigate'])) {
      const pages = {
        'home': 0, 'orders': 1, 'reservations': 2, 'kitchen': 3,
        'menu': 4, 'store': 5, 'performance': 6, 'customers': 7,
        'marketing': 8, 'payments': 9, 'reports': 10, 'users': 11,
        'settings': 12, 'notifications': 13,
      };
      for (final e in pages.entries) {
        if (t.contains(e.key)) {
          widget.onNavigate(e.value);
          if (mounted) Navigator.of(context).pop();
          return '';
        }
      }
    }
    if (_has(t, ['sales', 'revenue', 'earning', 'income', 'how much'])) {
      return _salesReply(t);
    }
    if (_has(t, ['reservation', 'booking', 'table'])) {
      return _reservationsReply();
    }
    if (_has(t, ['google', 'rating', 'reviews'])) return _googleReply();
    if (_has(t, ['payment', 'stripe', 'payout', 'refund', 'fees'])) {
      return _paymentsReply(t);
    }
    if (_has(t, ['promo', 'offer code', 'gift card', 'marketing'])) {
      return _marketingReply();
    }
    if (_has(t, ['customer', 'how many customers'])) return _customersReply();
    if (_has(t, [
      'add menu', 'add item', 'new menu', 'create menu', 'delete', 'remove item',
      'sold out', 'in stock', 'change price', 'update price', 'set price'
    ])) {
      return _menuWriteReply(t);
    }
    if (_has(t, [
      'store', 'opening', 'closing', 'hours', 'holiday', 'busy', 'prep time'
    ])) {
      return _storeReply(t);
    }
    if (_has(t, ['order', 'pending', 'preparing', 'kitchen'])) {
      return _ordersReply(t);
    }
    if (_has(t, ['menu', 'price of', 'item', 'describe', 'what is'])) {
      return _menuReply(t);
    }
    if (_has(t, ['help', 'what can you'])) {
      return 'Ask me: total sales today/week/month, pending orders, reservations today, '
          'customers count, Google rating, payments summary, promo codes, store status, '
          'price of any item, sold out list. Commands: add menu item, change price, '
          'mark sold out/in stock, delete menu item, holiday/busy on or off, open any page. '
          'Changes always ask confirmation first.';
    }
    // Last try: menu item name mentioned.
    final docs = await _menuDocs();
    final item = _findItem(docs, t);
    if (item != null) return _itemLine(item.data());
    return 'I did not understand. Try "total sales today", "pending orders", '
        '"price of butter chicken", "mark aloo puri sold out", or say "help".';
  }

  @override
  Widget build(BuildContext context) {
    final height = MediaQuery.of(context).size.height * 0.78;
    return Container(
      height: height,
      decoration: const BoxDecoration(
        color: _cream,
        borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
      ),
      child: Column(
        children: [
          Container(
            padding: const EdgeInsets.fromLTRB(18, 14, 8, 14),
            decoration: const BoxDecoration(
              color: _green,
              borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
            ),
            child: Row(
              children: [
                const Icon(Icons.mic, color: _gold),
                const SizedBox(width: 10),
                const Expanded(
                  child: Text('Admin Voice Assistant',
                      style: TextStyle(
                          color: Colors.white,
                          fontSize: 18,
                          fontWeight: FontWeight.w900)),
                ),
                IconButton(
                  icon: const Icon(Icons.close, color: Colors.white),
                  onPressed: () => Navigator.of(context).pop(),
                ),
              ],
            ),
          ),
          Expanded(
            child: ListView.builder(
              controller: _scroll,
              padding: const EdgeInsets.all(14),
              itemCount: _msgs.length,
              itemBuilder: (context, i) {
                final m = _msgs[i];
                return Align(
                  alignment:
                      m.mine ? Alignment.centerRight : Alignment.centerLeft,
                  child: Container(
                    margin: const EdgeInsets.only(bottom: 10),
                    padding: const EdgeInsets.symmetric(
                        horizontal: 14, vertical: 10),
                    constraints: BoxConstraints(
                        maxWidth: MediaQuery.of(context).size.width * 0.82),
                    decoration: BoxDecoration(
                      color: m.mine ? _green : Colors.white,
                      borderRadius: BorderRadius.circular(16),
                      border: Border.all(color: _border),
                    ),
                    child: Text(m.text,
                        style: TextStyle(
                            color: m.mine ? Colors.white : _green,
                            height: 1.35)),
                  ),
                );
              },
            ),
          ),
          if (_pending != null)
            Padding(
              padding: const EdgeInsets.fromLTRB(14, 0, 14, 8),
              child: Row(
                children: [
                  Expanded(
                    child: FilledButton.icon(
                      style: FilledButton.styleFrom(backgroundColor: _green),
                      icon: const Icon(Icons.check),
                      label: const Text('Confirm'),
                      onPressed: _busy ? null : () => _submit('yes confirm'),
                    ),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: OutlinedButton.icon(
                      icon: const Icon(Icons.close),
                      label: const Text('Cancel'),
                      onPressed: _busy ? null : () => _submit('cancel'),
                    ),
                  ),
                ],
              ),
            ),
          SafeArea(
            top: false,
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                if (_status.isNotEmpty)
                  Padding(
                    padding: const EdgeInsets.fromLTRB(16, 4, 16, 6),
                    child: Row(
                      children: [
                        Icon(Icons.mic,
                            size: 18,
                            color: (_listening || _statusIsError)
                                ? Colors.red
                                : _green),
                        const SizedBox(width: 6),
                        Expanded(
                          child: Text(_status,
                              style: TextStyle(
                                  color: (_listening || _statusIsError)
                                      ? Colors.red
                                      : _green,
                                  fontSize: 15,
                                  fontWeight: FontWeight.w700)),
                        ),
                      ],
                    ),
                  ),
                Padding(
              padding: const EdgeInsets.fromLTRB(12, 4, 12, 12),
              child: Row(
                children: [
                  Material(
                    color: _listening ? Colors.red : _gold,
                    shape: const CircleBorder(),
                    child: IconButton(
                      tooltip: 'Voice command',
                      icon: Icon(_listening ? Icons.stop : Icons.mic,
                          color: _listening ? Colors.white : _green),
                      onPressed: _busy ? null : _toggleMic,
                    ),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: TextField(
                      controller: _input,
                      decoration: InputDecoration(
                        hintText: _listening
                            ? (_liveTranscript.isEmpty
                                ? 'Listening... speak now'
                                : _liveTranscript)
                            : 'Type or tap mic: total sales today',
                        filled: true,
                        fillColor: Colors.white,
                        border: OutlineInputBorder(
                            borderRadius:
                                BorderRadius.all(Radius.circular(24))),
                      ),
                      onSubmitted: _submit,
                    ),
                  ),
                  const SizedBox(width: 8),
                  IconButton(
                    icon: const Icon(Icons.send, color: _green),
                    onPressed: _busy ? null : () => _submit(_input.text),
                  ),
                ],
              ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}