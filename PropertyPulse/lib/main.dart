import 'dart:async';

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/material.dart';

import 'browse.dart';
import 'data.dart';
import 'interactions.dart';
import 'seller.dart';
import 'widgets.dart';

void main() {
  WidgetsFlutterBinding.ensureInitialized();
  runApp(const PropertyPulse());
}

class PropertyPulse extends StatefulWidget {
  const PropertyPulse({super.key});
  @override
  State<PropertyPulse> createState() => _PropertyPulseState();
}

class _PropertyPulseState extends State<PropertyPulse> {
  late Future<PropertyData> setup = PropertyData.initialize();

  @override
  Widget build(BuildContext context) => MaterialApp(
    title: 'PropertyPulse',
    debugShowCheckedModeBanner: false,
    theme: ThemeData(
      colorScheme: ColorScheme.fromSeed(seedColor: const Color(0xFF4E36B6)),
      scaffoldBackgroundColor: const Color(0xFFFAF9FD),
      inputDecorationTheme: const InputDecorationTheme(
        border: OutlineInputBorder(),
      ),
    ),
    home: FutureBuilder<PropertyData>(
      future: setup,
      builder: (context, snapshot) {
        if (snapshot.hasError) {
          return Scaffold(
            body: Center(
              child: Padding(
                padding: const EdgeInsets.all(24),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    const Text(
                      'PropertyPulse could not connect. Check the Firebase setup or emulator address.',
                    ),
                    const SizedBox(height: 12),
                    FilledButton(
                      onPressed: () =>
                          setState(() => setup = PropertyData.initialize()),
                      child: const Text('Retry'),
                    ),
                  ],
                ),
              ),
            ),
          );
        }
        return snapshot.hasData
            ? Session(store: snapshot.data!)
            : const Scaffold(body: Center(child: CircularProgressIndicator()));
      },
    ),
  );
}

class Session extends StatelessWidget {
  const Session({super.key, required this.store});
  final PropertyData store;
  @override
  Widget build(BuildContext context) => StreamBuilder<User?>(
    stream: store.auth.authStateChanges(),
    builder: (context, auth) {
      if (auth.connectionState == ConnectionState.waiting) {
        return const Scaffold(body: Center(child: CircularProgressIndicator()));
      }
      final user = auth.data;
      if (user == null) return AccountPage(store: store);
      return StreamBuilder<DocumentSnapshot<Data>>(
        key: ValueKey(user.uid),
        stream: store.db.collection('users').doc(user.uid).snapshots(),
        builder: (context, snapshot) {
          if (snapshot.hasError) {
            return Scaffold(
              body: Center(child: Text(displayError(snapshot.error!))),
            );
          }
          if (!snapshot.hasData) {
            return const Scaffold(
              body: Center(child: CircularProgressIndicator()),
            );
          }
          final profile = snapshot.data!.data();
          return profile == null
              ? AccountPage(store: store, profileOnly: true)
              : Dashboard(store: store, profile: profile);
        },
      );
    },
  );
}

class AccountPage extends StatefulWidget {
  const AccountPage({super.key, required this.store, this.profileOnly = false});
  final PropertyData store;
  final bool profileOnly;
  @override
  State<AccountPage> createState() => _AccountPageState();
}

class _AccountPageState extends State<AccountPage> {
  final email = TextEditingController();
  final password = TextEditingController();
  final name = TextEditingController();
  final form = GlobalKey<FormState>();
  bool register = false;
  bool busy = false;
  String role = 'buyer';

  @override
  void dispose() {
    email.dispose();
    password.dispose();
    name.dispose();
    super.dispose();
  }

  Future<void> submit() async {
    if (!form.currentState!.validate()) return;
    final createProfile = register || widget.profileOnly;
    final displayName = name.text.trim();
    final chosenRole = role;
    setState(() => busy = true);
    final store = widget.store;
    try {
      if (register && !widget.profileOnly) {
        await store.auth.createUserWithEmailAndPassword(
          email: email.text.trim(),
          password: password.text,
        );
      } else if (!widget.profileOnly) {
        await store.auth.signInWithEmailAndPassword(
          email: email.text.trim(),
          password: password.text,
        );
      }
      if (createProfile && store.auth.currentUser != null) {
        await store.call('completeProfile', {
          'name': displayName,
          'role': chosenRole,
        });
      }
    } catch (error) {
      if (mounted) feedback(context, displayError(error));
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final creating = register || widget.profileOnly;
    return Scaffold(
      body: Center(
        child: SingleChildScrollView(
          padding: const EdgeInsets.all(24),
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 400),
            child: Form(
              key: form,
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  const Icon(Icons.house_outlined, size: 52),
                  Text(
                    'PropertyPulse',
                    textAlign: TextAlign.center,
                    style: Theme.of(context).textTheme.headlineMedium,
                  ),
                  const SizedBox(height: 8),
                  Text(
                    creating
                        ? 'Set up your account'
                        : 'Sign in to find your next home',
                    textAlign: TextAlign.center,
                  ),
                  const SizedBox(height: 24),
                  if (creating) ...[
                    TextFormField(
                      controller: name,
                      decoration: const InputDecoration(labelText: 'Name'),
                      validator: (value) => (value ?? '').trim().isEmpty
                          ? 'Enter your name'
                          : null,
                    ),
                    const SizedBox(height: 12),
                    DropdownButtonFormField<String>(
                      initialValue: role,
                      decoration: const InputDecoration(
                        labelText: 'Account type',
                      ),
                      items: const [
                        DropdownMenuItem(value: 'buyer', child: Text('Buyer')),
                        DropdownMenuItem(
                          value: 'seller',
                          child: Text('Seller'),
                        ),
                      ],
                      onChanged: busy
                          ? null
                          : (value) => setState(() => role = value!),
                    ),
                    const SizedBox(height: 12),
                  ],
                  if (!widget.profileOnly) ...[
                    TextFormField(
                      controller: email,
                      keyboardType: TextInputType.emailAddress,
                      decoration: const InputDecoration(labelText: 'Email'),
                      validator: (value) => (value ?? '').contains('@')
                          ? null
                          : 'Enter an email address',
                    ),
                    const SizedBox(height: 12),
                    TextFormField(
                      controller: password,
                      obscureText: true,
                      decoration: const InputDecoration(labelText: 'Password'),
                      validator: (value) => (value?.length ?? 0) >= 6
                          ? null
                          : 'Enter at least six characters',
                    ),
                    const SizedBox(height: 16),
                  ],
                  FilledButton(
                    onPressed: busy ? null : submit,
                    child: Text(
                      busy
                          ? 'Please wait…'
                          : creating
                          ? 'Continue'
                          : 'Sign in',
                    ),
                  ),
                  if (!widget.profileOnly)
                    TextButton(
                      onPressed: busy
                          ? null
                          : () => setState(() => register = !register),
                      child: Text(
                        register ? 'Back to sign in' : 'Create an account',
                      ),
                    ),
                  if (widget.profileOnly)
                    TextButton(
                      onPressed: busy
                          ? null
                          : () => unawaited(widget.store.auth.signOut()),
                      child: const Text('Sign out'),
                    ),
                  if (PropertyData.emulatorMode)
                    const Text(
                      'Local development mode',
                      textAlign: TextAlign.center,
                    ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class Dashboard extends StatefulWidget {
  const Dashboard({super.key, required this.store, required this.profile});
  final PropertyData store;
  final Data profile;
  @override
  State<Dashboard> createState() => _DashboardState();
}

class _DashboardState extends State<Dashboard> {
  int selected = 0;
  @override
  Widget build(BuildContext context) {
    final store = widget.store;
    final seller = widget.profile['role'] == 'seller';
    final items = [
      seller
          ? SellerListings(store: store)
          : BrowsePage(
              store: store,
              guideStep: widget.profile['guideStep'] as int? ?? 0,
            ),
      if (!seller) SavedHomesPage(store: store),
      InboxPage(store: store),
      ViewingsPage(store: store, seller: seller),
    ];
    final destinations = [
      NavigationDestination(
        icon: Icon(seller ? Icons.home_work_outlined : Icons.home_outlined),
        label: seller ? 'My Listings' : 'Home',
      ),
      if (!seller)
        const NavigationDestination(
          icon: Icon(Icons.favorite_border),
          label: 'Saved',
        ),
      const NavigationDestination(
        icon: Icon(Icons.chat_bubble_outline),
        label: 'Messages',
      ),
      const NavigationDestination(
        icon: Icon(Icons.event_outlined),
        label: 'Viewings',
      ),
    ];
    return Scaffold(
      appBar: AppBar(
        title: const Text('PropertyPulse'),
        actions: [
          IconButton(
            tooltip: 'Notifications',
            icon: const Icon(Icons.notifications_outlined),
            onPressed: () => Navigator.of(context).push(
              MaterialPageRoute<void>(
                builder: (_) => NoticesPage(store: store),
              ),
            ),
          ),
          PopupMenuButton<String>(
            icon: const Icon(Icons.settings_outlined),
            tooltip: 'Settings',
            onSelected: (value) => runAction(context, () async {
              if (value == 'guide') {
                await store.me.update({'guideStep': 1});
              } else if (value == 'notifications') {
                final enabled = await store.enableNotifications();
                if (context.mounted) {
                  feedback(
                    context,
                    enabled
                        ? 'Push notifications enabled.'
                        : 'In-app notifications are available under the bell.',
                  );
                }
              } else {
                await store.signOut();
              }
            }),
            itemBuilder: (_) => [
              if (!seller)
                const PopupMenuItem(
                  value: 'guide',
                  child: Text('Restart Home Buying Guide'),
                ),
              const PopupMenuItem(
                value: 'notifications',
                child: Text('Enable push notifications'),
              ),
              const PopupMenuItem(value: 'signout', child: Text('Sign out')),
            ],
          ),
        ],
      ),
      body: IndexedStack(index: selected, children: items),
      bottomNavigationBar: NavigationBar(
        selectedIndex: selected,
        destinations: destinations,
        onDestinationSelected: (index) => setState(() => selected = index),
      ),
    );
  }
}
