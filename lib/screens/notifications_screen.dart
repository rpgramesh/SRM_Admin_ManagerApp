import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/material.dart';

import '../services/notification_service.dart';

/// Compatibility name used by existing Admin home screen.
class NotificationsScreen extends AdminNotificationsScreen {
  const NotificationsScreen({super.key});
}

class AdminNotificationsScreen extends StatelessWidget {
  const AdminNotificationsScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final uid = FirebaseAuth.instance.currentUser?.uid ?? '';
    return StreamBuilder<List<QueryDocumentSnapshot<Map<String, dynamic>>>>(
      stream: NotificationService().adminStream(),
      builder: (context, snapshot) {
        if (snapshot.hasError) {
          return Center(
            child: Text(
              'Notifications error: ${snapshot.error}\nPublish updated firestore.rules, then reopen.',
              textAlign: TextAlign.center,
            ),
          );
        }
        if (!snapshot.hasData) {
          return const Center(child: CircularProgressIndicator());
        }
        final docs = snapshot.data!;
        final unread = docs
            .where((d) => !((d.data()['readBy'] as List?) ?? []).contains(uid))
            .length;
        return ListView(
          padding: const EdgeInsets.all(20),
          children: [
            Text(
              'Notifications${unread > 0 ? ' ($unread unread)' : ''}',
              style: const TextStyle(fontSize: 28, fontWeight: FontWeight.bold),
            ),
            const SizedBox(height: 4),
            const Text('New reservations, paid orders, reviews and customer activity.'),
            const SizedBox(height: 16),
            if (docs.isEmpty) const Text('No notifications yet.'),
            for (final doc in docs)
              Card(
                child: ListTile(
                  leading: Icon(
                    _icon(doc.data()['type']?.toString() ?? ''),
                    color: ((doc.data()['readBy'] as List?) ?? [])
                            .contains(uid)
                        ? Colors.grey
                        : Colors.green,
                  ),
                  title: Text(
                    doc.data()['title']?.toString() ?? 'Notification',
                    style: TextStyle(
                      fontWeight:
                          ((doc.data()['readBy'] as List?) ?? []).contains(uid)
                              ? FontWeight.normal
                              : FontWeight.bold,
                    ),
                  ),
                  subtitle: Text(doc.data()['body']?.toString() ?? ''),
                  onTap: () => NotificationService().markRead(doc.id),
                ),
              ),
          ],
        );
      },
    );
  }

  IconData _icon(String type) {
    switch (type) {
      case 'new_order':
        return Icons.receipt_long_outlined;
      case 'reservation':
        return Icons.event_seat_outlined;
      case 'review':
        return Icons.star_outline;
      case 'reward_redeemed':
        return Icons.redeem_outlined;
      default:
        return Icons.notifications_outlined;
    }
  }
}
