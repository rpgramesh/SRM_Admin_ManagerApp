import 'dart:convert';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter/foundation.dart';
import 'package:http/http.dart' as http;
import 'package:flutter/material.dart';

import '../services/order_analytics.dart';
import '../services/notification_service.dart';

/// Phase 4: Customers + Reviews (Uber Eats Manager style).
class CustomersScreen extends StatelessWidget {
  const CustomersScreen({super.key});

  Future<void> _reply(
      BuildContext context, String reviewId, String current) async {
    final controller = TextEditingController(text: current);
    final saved = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Reply to review'),
        content: TextField(
          controller: controller,
          maxLines: 3,
          decoration: const InputDecoration(
            labelText: 'Reply',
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
            child: const Text('Save reply'),
          ),
        ],
      ),
    );
    if (saved != true) return;
    try {
      await FirebaseFirestore.instance
          .collection('reviews')
          .doc(reviewId)
          .update({
        'reply': controller.text.trim(),
        'repliedAt': FieldValue.serverTimestamp(),
      });
      try {
        final review = await FirebaseFirestore.instance
            .collection('reviews')
            .doc(reviewId)
            .get();
        final reviewerId = review.data()?['userId']?.toString();
        if (reviewerId != null && reviewerId.isNotEmpty) {
          await NotificationService().notifyCustomer(
            userId: reviewerId,
            type: 'review_reply',
            title: 'Reply to your review',
            body: controller.text.trim(),
          );
        }
      } catch (_) {}
      if (!context.mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Reply saved')),
      );
    } catch (e) {
      if (!context.mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Reply failed: $e')),
      );
    }
  }


  Widget _googleReviewsSection() {
    const configured = String.fromEnvironment('STRIPE_API_BASE_URL');
    final baseUrl = configured.isNotEmpty
        ? configured
        : (kIsWeb &&
                (Uri.base.host == 'localhost' || Uri.base.host == '127.0.0.1')
            ? 'http://localhost:4242'
            : 'https://delhinights-payments.vercel.app/delhi');
    return FutureBuilder<Map<String, dynamic>>(
      future: () async {
        final res = await http.get(Uri.parse('$baseUrl/google-reviews'))
            .timeout(const Duration(seconds: 15));
        return json.decode(res.body) as Map<String, dynamic>;
      }(),
      builder: (context, snap) {
        if (snap.connectionState == ConnectionState.waiting) {
          return const CircularProgressIndicator(color: Color(0xFF173D2A));
        }
        final data = snap.data;
        if (snap.hasError || data == null) {
          return const Card(child: Padding(padding: EdgeInsets.all(16),
              child: Text('Google reviews unavailable. Check the online payment server and reopen Customers.')));
        }
        if (data['configured'] != true) {
          return Card(child: Padding(padding: const EdgeInsets.all(16),
              child: Text(data['message']?.toString() ?? 'Google reviews not configured on payment server.')));
        }
        final reviews = ((data['reviews'] as List?) ?? []).cast<Map>();
        return Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Card(child: ListTile(
            leading: const Icon(Icons.star, color: Color(0xFFF59E0B), size: 32),
            title: Text('${data['rating'] ?? '-'} on Google',
                style: const TextStyle(fontWeight: FontWeight.w900, color: Color(0xFF173D2A))),
            subtitle: Text('${data['total'] ?? 0} Google reviews \u00b7 Latest 5 shown'),
          )),
          if (((data['photos'] as List?) ?? []).isNotEmpty) ...[
            const SizedBox(height: 12),
            const Text('Photos from Google',
                style: TextStyle(fontWeight: FontWeight.w900, color: Color(0xFF173D2A))),
            const SizedBox(height: 8),
            SizedBox(height: 120, child: ListView.separated(
              scrollDirection: Axis.horizontal,
              itemCount: (data['photos'] as List).length,
              separatorBuilder: (_, __) => const SizedBox(width: 10),
              itemBuilder: (_, i) => ClipRRect(
                borderRadius: BorderRadius.circular(14),
                child: Image.network(
                  '$baseUrl/google-photo?name=${Uri.encodeQueryComponent((data['photos'] as List)[i].toString())}',
                  width: 160, height: 120, fit: BoxFit.cover,
                  errorBuilder: (_, __, ___) => Container(width: 160, height: 120,
                      color: const Color(0xFFF3EAD3),
                      child: const Icon(Icons.image_not_supported, color: Color(0xFF173D2A))),
                ),
              ),
            )),
            const SizedBox(height: 12),
          ],
          for (final r in reviews)
            Card(child: ListTile(
              leading: Text('${(r['rating'] as num?)?.toInt() ?? 0}\u2605',
                  style: const TextStyle(fontSize: 18, fontWeight: FontWeight.bold, color: Color(0xFF173D2A))),
              title: Text(r['author']?.toString() ?? 'Google user'),
              subtitle: Text('${r['relativeTime'] ?? ''}\n${r['text'] ?? ''}'),
            )),
        ]);
      },
    );
  }

  @override
  Widget build(BuildContext context) {
    return StreamBuilder<QuerySnapshot<Map<String, dynamic>>>(
      stream: FirebaseFirestore.instance.collection('orders').snapshots(),
      builder: (context, orderSnapshot) {
        if (orderSnapshot.hasError) {
          return Center(child: Text('Customers error: ${orderSnapshot.error}'));
        }
        if (!orderSnapshot.hasData) {
          return const Center(child: CircularProgressIndicator());
        }
        final paid = orderSnapshot.data!.docs
            .where((d) => OrderAnalytics.isPaid(d.data()))
            .toList();

        final byCustomer = <String, Map<String, dynamic>>{};
        for (final doc in paid) {
          final d = doc.data();
          final key = (d['userEmail'] ?? d['customerEmail'] ?? d['userId'] ?? 'unknown')
              .toString();
          final entry = byCustomer.putIfAbsent(
            key,
            () => {
              'name': d['customerName']?.toString() ?? 'Customer',
              'email': key,
              'phone': d['customerPhone']?.toString() ?? '',
              'orders': 0,
              'spend': 0.0,
              'last': null as DateTime?,
            },
          );
          entry['orders'] = (entry['orders'] as int) + 1;
          entry['spend'] =
              (entry['spend'] as double) + OrderAnalytics.total(d);
          final date = OrderAnalytics.orderDate(d);
          final last = entry['last'] as DateTime?;
          if (date != null && (last == null || date.isAfter(last))) {
            entry['last'] = date;
          }
          if ((entry['phone'] as String).isEmpty) {
            entry['phone'] = d['customerPhone']?.toString() ?? '';
          }
        }
        final customers = byCustomer.values.toList()
          ..sort((a, b) =>
              (b['spend'] as double).compareTo(a['spend'] as double));

        return SingleChildScrollView(
          padding: const EdgeInsets.all(20),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const Text(
                'Google Reviews - Cobblebank',
                style: TextStyle(fontSize: 24, fontWeight: FontWeight.bold, color: Color(0xFF173D2A)),
              ),
              const SizedBox(height: 4),
              const Text('Configured once on payment server. No API key needed in Admin app.'),
              const SizedBox(height: 8),
              _googleReviewsSection(),
              const SizedBox(height: 24),
              const Text(
                'Customers',
                style: TextStyle(fontSize: 28, fontWeight: FontWeight.bold),
              ),
              const SizedBox(height: 4),
              Text('${customers.length} customers from paid orders'),
              const SizedBox(height: 16),
              if (customers.isEmpty)
                const Text('No paid-order customers yet.')
              else
                for (final c in customers)
                  Card(
                    child: ListTile(
                      leading: const CircleAvatar(
                          child: Icon(Icons.person_outline)),
                      title: Text('${c['name']}'),
                      subtitle: Text(
                        '${c['email']}'
                        '${(c['phone'] as String).isEmpty ? '' : ' - ${c['phone']}'}'
                        '\n${c['orders']} order(s)'
                        '${c['last'] == null ? '' : ' - last ${(c['last'] as DateTime).toLocal().toString().substring(0, 16)}'}',
                      ),
                      trailing: Text(
                        '\$${(c['spend'] as double).toStringAsFixed(2)}',
                        style: const TextStyle(fontWeight: FontWeight.bold),
                      ),
                    ),
                  ),
              const SizedBox(height: 24),
              const Text(
                'App Reviews',
                style: TextStyle(fontSize: 24, fontWeight: FontWeight.bold),
              ),
              const SizedBox(height: 8),
              StreamBuilder<QuerySnapshot<Map<String, dynamic>>>(
                stream: FirebaseFirestore.instance
                    .collection('reviews')
                    .snapshots(),
                builder: (context, reviewSnapshot) {
                  if (reviewSnapshot.hasError) {
                    return Text(
                      'Reviews error: ${reviewSnapshot.error}\n'
                      'Publish updated firestore.rules with reviews block, then reopen.',
                    );
                  }
                  if (!reviewSnapshot.hasData) {
                    return const CircularProgressIndicator();
                  }
                  final reviews = reviewSnapshot.data!.docs.toList()
                    ..sort((a, b) {
                      final da = a.data()['createdAt'];
                      final db = b.data()['createdAt'];
                      final ta = da is Timestamp ? da.toDate() : DateTime(2000);
                      final tb = db is Timestamp ? db.toDate() : DateTime(2000);
                      return tb.compareTo(ta);
                    });
                  if (reviews.isEmpty) {
                    return const Text(
                        'No reviews yet. Customer rating prompt is on Payment Successful screen.');
                  }
                  final ratings = reviews
                      .map((d) => (d.data()['rating'] as num?)?.toDouble() ?? 0)
                      .toList();
                  final average =
                      ratings.fold<double>(0, (a, b) => a + b) / ratings.length;
                  return Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        'Average ${average.toStringAsFixed(1)} / 5 '
                        'from ${reviews.length} review(s)',
                        style: const TextStyle(fontWeight: FontWeight.bold),
                      ),
                      const SizedBox(height: 8),
                      for (final doc in reviews)
                        Card(
                          child: ListTile(
                            leading: Text(
                              '${(doc.data()['rating'] as num?)?.toInt() ?? 0}★',
                              style: const TextStyle(
                                  fontSize: 18, fontWeight: FontWeight.bold),
                            ),
                            title: Text(
                                doc.data()['customerName']?.toString() ??
                                    'Customer'),
                            subtitle: Text(
                              '${doc.data()['comment'] ?? ''}'
                              '${(doc.data()['reply']?.toString() ?? '').isEmpty ? '' : '\nReply: ${doc.data()['reply']}'}',
                            ),
                            trailing: IconButton(
                              tooltip: 'Reply',
                              icon: const Icon(Icons.reply_outlined),
                              onPressed: () => _reply(
                                context,
                                doc.id,
                                doc.data()['reply']?.toString() ?? '',
                              ),
                            ),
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
