import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../providers/auth_provider.dart';
import 'manager_shell_screen.dart';

/// Login gate for the Admin / Manager app.
///
/// A customer order only appears here when a staff member is signed in to
/// Firebase and the deployed Firestore rules allow staff access. The staff
/// document must be staff/{Firebase Auth UID} with a role field of
/// manager, admin, waiter or kitchen.
class AdminAuthGate extends StatefulWidget {
  const AdminAuthGate({super.key});

  @override
  State<AdminAuthGate> createState() => _AdminAuthGateState();
}

class _AdminAuthGateState extends State<AdminAuthGate> {
  static const _allowedRoles = {'manager', 'admin', 'waiter', 'kitchen'};

  String? _checkedUid;
  Future<DocumentSnapshot<Map<String, dynamic>>>? _staffFuture;

  Future<DocumentSnapshot<Map<String, dynamic>>> _staffDocFor(String uid) {
    if (_checkedUid != uid || _staffFuture == null) {
      _checkedUid = uid;
      _staffFuture =
          FirebaseFirestore.instance.collection('staff').doc(uid).get();
    }
    return _staffFuture!;
  }

  void _retry(String uid) {
    setState(() {
      _checkedUid = null;
      _staffFuture = null;
    });
    _staffDocFor(uid);
  }

  @override
  Widget build(BuildContext context) {
    final auth = context.watch<AuthProvider>();
    final user = auth.user;

    if (user == null) {
      return Scaffold(
        appBar: AppBar(title: const Text('Delhi Nights Admin')),
        body: Center(
          child: Padding(
            padding: const EdgeInsets.all(24),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                const Icon(Icons.admin_panel_settings, size: 64),
                const SizedBox(height: 16),
                const Text(
                  'Staff sign-in required',
                  style: TextStyle(fontSize: 20, fontWeight: FontWeight.bold),
                ),
                const SizedBox(height: 8),
                const Text(
                  'Sign in with the manager Google account to see '
                  'customer orders.',
                  textAlign: TextAlign.center,
                ),
                const SizedBox(height: 24),
                ElevatedButton.icon(
                  onPressed:
                      auth.isLoading ? null : () => auth.signInWithGoogle(),
                  icon: const Icon(Icons.login),
                  label: Text(
                      auth.isLoading ? 'Signing in...' : 'Sign in with Google'),
                ),
              ],
            ),
          ),
        ),
      );
    }

    return FutureBuilder<DocumentSnapshot<Map<String, dynamic>>>(
      future: _staffDocFor(user.uid),
      builder: (context, snapshot) {
        if (snapshot.connectionState == ConnectionState.waiting) {
          return const Scaffold(
            body: Center(child: CircularProgressIndicator()),
          );
        }

        if (snapshot.hasError) {
          return _messageScreen(
            context,
            title: 'Cannot check staff access',
            message:
                'Signed in as ${user.email ?? user.uid}, but Firestore '
                'denied reading staff/${user.uid}. This usually means the '
                'merged staff Firestore rules are not published yet.\n\n'
                'Error: ${snapshot.error}',
            uid: user.uid,
          );
        }

        final data = snapshot.data?.data();
        final role = data?['role']?.toString();
        if (snapshot.data?.exists != true || !_allowedRoles.contains(role)) {
          return _messageScreen(
            context,
            title: 'No staff access for this account',
            message:
                'Signed in as ${user.email ?? user.uid}.\n\n'
                'Create Firestore document staff/${user.uid} with field '
                'role = manager (or admin, waiter, kitchen), then tap Retry.',
            uid: user.uid,
          );
        }

        return const ManagerShellScreen();
      },
    );
  }

  Widget _messageScreen(
    BuildContext context, {
    required String title,
    required String message,
    required String uid,
  }) {
    final auth = context.read<AuthProvider>();
    return Scaffold(
      appBar: AppBar(title: const Text('Delhi Nights Admin')),
      body: Center(
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              const Icon(Icons.lock_outline, size: 56),
              const SizedBox(height: 16),
              Text(
                title,
                style:
                    const TextStyle(fontSize: 20, fontWeight: FontWeight.bold),
                textAlign: TextAlign.center,
              ),
              const SizedBox(height: 12),
              Text(message, textAlign: TextAlign.center),
              const SizedBox(height: 24),
              Row(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  ElevatedButton(
                    onPressed: () => _retry(uid),
                    child: const Text('Retry'),
                  ),
                  const SizedBox(width: 12),
                  OutlinedButton(
                    onPressed: () => auth.signOut(),
                    child: const Text('Sign out'),
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }
}
