import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:cloud_functions/cloud_functions.dart';
import 'package:flutter/material.dart';

import 'browse.dart';
import 'data.dart';
import 'widgets.dart';

class CalendarPage extends StatefulWidget {
  const CalendarPage({
    super.key,
    required this.store,
    required this.id,
    required this.address,
  });
  final PropertyData store;
  final String id;
  final String address;
  @override
  State<CalendarPage> createState() => _CalendarPageState();
}

class _CalendarPageState extends State<CalendarPage> {
  late final times = widget.store.homes
      .doc(widget.id)
      .collection('slots')
      .orderBy('startsAt')
      .snapshots();
  bool busy = false;
  bool conflict = false;
  bool availableOnly = false;

  Future<void> reserve(String slot) async {
    setState(() {
      busy = true;
      conflict = false;
    });
    try {
      await widget.store.call('booking', {
        'action': 'request',
        'listingId': widget.id,
        'slotId': slot,
      });
      await widget.store.recordEvent('viewing_requested');
      if (mounted) {
        feedback(context, 'Request sent. Check Viewings for confirmation.');
      }
    } on FirebaseFunctionsException catch (error) {
      if (!mounted) return;
      if (error.code == 'already-exists') {
        setState(() => conflict = true);
      } else {
        feedback(context, displayError(error));
      }
    } catch (error) {
      if (mounted) feedback(context, displayError(error));
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(title: const Text('Viewing calendar')),
    body: Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Padding(
          padding: const EdgeInsets.all(16),
          child: Text(
            widget.address,
            style: Theme.of(context).textTheme.titleLarge,
          ),
        ),
        if (conflict)
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 16),
            child: Card(
              child: ListTile(
                title: const Text('That time was just taken.'),
                trailing: TextButton(
                  onPressed: () => setState(() {
                    conflict = false;
                    availableOnly = true;
                  }),
                  child: const Text('See other times'),
                ),
              ),
            ),
          ),
        Expanded(
          child: Records(
            stream: times,
            empty: 'The seller has not posted any viewing times.',
            builder: (docs) {
              final candidates = availableOnly
                  ? docs.where((record) => record.get('status') == 'available')
                  : docs;
              final futureSlots = candidates
                  .where(
                    (record) => (record.get('startsAt') as Timestamp)
                        .toDate()
                        .isAfter(DateTime.now()),
                  )
                  .toList();
              if (futureSlots.isEmpty) {
                return const Center(child: Text('No upcoming viewing times.'));
              }
              return ListView.builder(
                itemCount: futureSlots.length,
                itemBuilder: (context, index) {
                  final record = futureSlots[index];
                  final available = record.get('status') == 'available';
                  return ListTile(
                    title: Text(dateText(record.get('startsAt'))),
                    subtitle: Text(available ? 'Available' : 'Taken'),
                    trailing: FilledButton.tonal(
                      onPressed: busy || !available
                          ? null
                          : () => reserve(record.id),
                      child: const Text('Request'),
                    ),
                  );
                },
              );
            },
          ),
        ),
      ],
    ),
  );
}

class ViewingsPage extends StatefulWidget {
  const ViewingsPage({super.key, required this.store, required this.seller});
  final PropertyData store;
  final bool seller;
  @override
  State<ViewingsPage> createState() => _ViewingsPageState();
}

class _ViewingsPageState extends State<ViewingsPage> {
  late final viewings = widget.store.db
      .collection('viewings')
      .where(
        widget.seller ? 'sellerUid' : 'buyerUid',
        isEqualTo: widget.store.uid,
      )
      .snapshots();
  final busy = <String>{};

  Future<void> update(Doc doc, String action) async {
    final viewing = doc.data();
    setState(() => busy.add(doc.id));
    try {
      await widget.store.call('booking', {
        'action': action,
        'listingId': viewing['listingId'],
        'slotId': viewing['slotId'],
        'requestId': doc.id,
      });
    } catch (error) {
      if (mounted) feedback(context, displayError(error));
    } finally {
      if (mounted) setState(() => busy.remove(doc.id));
    }
  }

  @override
  Widget build(BuildContext context) => Records(
    stream: viewings,
    empty: 'Viewing requests will appear here.',
    builder: (items) {
      final sorted = [...items]
        ..sort(
          (a, b) => (b.get('startsAt') as Timestamp).compareTo(
            a.get('startsAt') as Timestamp,
          ),
        );
      return ListView(
        padding: const EdgeInsets.all(12),
        children: [
          for (final viewing in sorted)
            Card(
              child: Padding(
                padding: const EdgeInsets.all(12),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      viewing.get('address') as String,
                      style: Theme.of(context).textTheme.titleMedium,
                    ),
                    Text(dateText(viewing.get('startsAt'))),
                    Chip(label: Text(viewing.get('status') as String)),
                    if (viewing.get('status') == 'requested' && widget.seller)
                      Wrap(
                        spacing: 8,
                        children: [
                          FilledButton(
                            onPressed: busy.contains(viewing.id)
                                ? null
                                : () => update(viewing, 'confirm'),
                            child: const Text('Confirm'),
                          ),
                          OutlinedButton(
                            onPressed: busy.contains(viewing.id)
                                ? null
                                : () => update(viewing, 'decline'),
                            child: const Text('Decline'),
                          ),
                        ],
                      ),
                    if (viewing.get('status') == 'confirmed' ||
                        (viewing.get('status') == 'requested' &&
                            !widget.seller))
                      OutlinedButton(
                        onPressed: busy.contains(viewing.id)
                            ? null
                            : () => update(viewing, 'cancel'),
                        child: const Text('Cancel viewing'),
                      ),
                  ],
                ),
              ),
            ),
        ],
      );
    },
  );
}

class NoticesPage extends StatefulWidget {
  const NoticesPage({super.key, required this.store});
  final PropertyData store;
  @override
  State<NoticesPage> createState() => _NoticesPageState();
}

class _NoticesPageState extends State<NoticesPage> {
  late final events = widget.store.me
      .collection('notifications')
      .orderBy('createdAt', descending: true)
      .limit(50)
      .snapshots();
  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(title: const Text('Notifications')),
    body: Records(
      stream: events,
      empty: 'No viewing updates yet.',
      builder: (items) => ListView(
        children: [
          for (final item in items)
            ListTile(
              leading: const Icon(Icons.event_note),
              title: Text("Viewing ${item.get('status')}"),
              subtitle: Text(dateText(item.get('createdAt'))),
            ),
        ],
      ),
    ),
  );
}

class InboxPage extends StatefulWidget {
  const InboxPage({super.key, required this.store});
  final PropertyData store;
  @override
  State<InboxPage> createState() => _InboxPageState();
}

class _InboxPageState extends State<InboxPage> {
  late final inbox = widget.store.threads
      .where('participants', arrayContains: widget.store.uid)
      .snapshots();
  @override
  Widget build(BuildContext context) => Records(
    stream: inbox,
    empty: 'No conversations yet.',
    builder: (items) {
      final sorted = [...items]
        ..sort(
          (a, b) => (b.data()['updatedAt'] as Timestamp? ?? Timestamp(0, 0))
              .compareTo(
                a.data()['updatedAt'] as Timestamp? ?? Timestamp(0, 0),
              ),
        );
      return ListView(
        children: [
          for (final thread in sorted)
            ListTile(
              leading: const Icon(Icons.chat_bubble_outline),
              title: Text(thread.get('address') as String),
              subtitle: Text(dateText(thread.data()['updatedAt'])),
              onTap: () => Navigator.push(
                context,
                MaterialPageRoute<void>(
                  builder: (_) =>
                      ThreadPage(store: widget.store, id: thread.id),
                ),
              ),
            ),
        ],
      );
    },
  );
}

class ThreadPage extends StatefulWidget {
  const ThreadPage({super.key, required this.store, required this.id});
  final PropertyData store;
  final String id;
  @override
  State<ThreadPage> createState() => _ThreadPageState();
}

class _ThreadPageState extends State<ThreadPage> {
  final entry = TextEditingController();
  late final thread = widget.store.threads.doc(widget.id);
  late final metadata = thread.snapshots();
  late final messages = thread
      .collection('messages')
      .orderBy('sentAt', descending: true)
      .limit(100)
      .snapshots();
  bool sending = false;
  String? pendingId;
  String? pendingBody;

  @override
  void dispose() {
    entry.dispose();
    super.dispose();
  }

  Future<void> send() async {
    final body = entry.text.trim();
    if (body.isEmpty || sending) return;
    if (pendingBody != body) {
      pendingId = DateTime.now().microsecondsSinceEpoch.toString();
      pendingBody = body;
    }
    setState(() => sending = true);
    try {
      await widget.store.call('sendMessage', {
        'threadId': widget.id,
        'body': body,
        'clientId': pendingId,
      });
      if (mounted && entry.text.trim() == body) entry.clear();
      pendingBody = null;
    } catch (error) {
      if (mounted) feedback(context, displayError(error));
    } finally {
      if (mounted) setState(() => sending = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final store = widget.store;
    return Scaffold(
      appBar: AppBar(title: const Text('Private conversation')),
      body: StreamBuilder<DocumentSnapshot<Data>>(
        stream: metadata,
        builder: (context, snapshot) {
          if (snapshot.hasError) {
            return Center(child: Text(displayError(snapshot.error!)));
          }
          if (!snapshot.hasData) {
            return const Center(child: CircularProgressIndicator());
          }
          final data = snapshot.data!.data();
          if (data == null) {
            return const Center(child: Text('Conversation unavailable'));
          }
          final peer =
              (data['participants'] as List).firstWhere(
                    (value) => value != store.uid,
                  )
                  as String;
          final blocked = store.me.collection('blocks').doc(peer);
          return StreamBuilder<DocumentSnapshot<Data>>(
            stream: blocked.snapshots(),
            builder: (context, block) {
              final isBlocked = block.data?.exists == true;
              return Column(
                children: [
                  ListTile(
                    leading: SizedBox(
                      width: 56,
                      child: StreamBuilder<DocumentSnapshot<Data>>(
                        stream: store.homes
                            .doc(data['listingId'] as String)
                            .snapshots(),
                        builder: (context, listing) => ClipRRect(
                          borderRadius: BorderRadius.circular(6),
                          child: ListingPhoto(
                            store: store,
                            path: photoPath(listing.data?.data() ?? {}),
                            height: 42,
                          ),
                        ),
                      ),
                    ),
                    title: Text(data['address'] as String),
                    subtitle: data['buyerUid'] == store.uid
                        ? const Text('View listing')
                        : null,
                    onTap: () {
                      if (data['buyerUid'] == store.uid) {
                        openListing(
                          context,
                          store,
                          data['listingId'] as String,
                        );
                      }
                    },
                    trailing: PopupMenuButton<String>(
                      onSelected: (choice) => runAction(context, () async {
                        if (choice == 'read') {
                          await thread
                              .collection('readState')
                              .doc(store.uid)
                              .set({
                                'lastReadAt': FieldValue.serverTimestamp(),
                              });
                          if (context.mounted) {
                            feedback(context, 'Marked as read.');
                          }
                        } else if (isBlocked) {
                          await blocked.delete();
                        } else {
                          await blocked.set({
                            'blockedAt': FieldValue.serverTimestamp(),
                          });
                        }
                      }),
                      itemBuilder: (_) => [
                        const PopupMenuItem(
                          value: 'read',
                          child: Text('Mark as read'),
                        ),
                        PopupMenuItem(
                          value: 'block',
                          child: Text(
                            isBlocked ? 'Unblock user' : 'Block user',
                          ),
                        ),
                      ],
                    ),
                  ),
                  Expanded(
                    child: StreamBuilder<DocumentSnapshot<Data>>(
                      stream: thread
                          .collection('readState')
                          .doc(peer)
                          .snapshots(),
                      builder: (context, receipts) {
                        final readAt =
                            receipts.data?.data()?['lastReadAt'] as Timestamp?;
                        return Records(
                          stream: messages,
                          empty: 'Start the conversation.',
                          builder: (rows) => ListView.builder(
                            reverse: true,
                            padding: const EdgeInsets.all(12),
                            itemCount: rows.length,
                            itemBuilder: (context, index) {
                              final message = rows[index].data();
                              final mine = message['senderUid'] == store.uid;
                              final sent = message['sentAt'] as Timestamp?;
                              final seen =
                                  mine &&
                                  readAt != null &&
                                  sent != null &&
                                  readAt.compareTo(sent) >= 0;
                              return Align(
                                alignment: mine
                                    ? Alignment.centerRight
                                    : Alignment.centerLeft,
                                child: Card(
                                  color: mine
                                      ? Theme.of(
                                          context,
                                        ).colorScheme.primaryContainer
                                      : null,
                                  child: Padding(
                                    padding: const EdgeInsets.all(10),
                                    child: Column(
                                      crossAxisAlignment:
                                          CrossAxisAlignment.start,
                                      children: [
                                        Text(message['body'] as String),
                                        Text(
                                          '${dateText(sent)}${seen ? ' · Read' : ''}',
                                          style: Theme.of(
                                            context,
                                          ).textTheme.labelSmall,
                                        ),
                                      ],
                                    ),
                                  ),
                                ),
                              );
                            },
                          ),
                        );
                      },
                    ),
                  ),
                  SafeArea(
                    top: false,
                    child: Padding(
                      padding: const EdgeInsets.all(12),
                      child: Row(
                        children: [
                          Expanded(
                            child: TextField(
                              controller: entry,
                              enabled: !isBlocked && !sending,
                              maxLength: 1000,
                              decoration: InputDecoration(
                                hintText: isBlocked
                                    ? 'You blocked this user'
                                    : 'Message',
                                counterText: '',
                              ),
                              onSubmitted: (_) => send(),
                            ),
                          ),
                          IconButton(
                            tooltip: 'Send message',
                            icon: const Icon(Icons.send),
                            onPressed: sending || isBlocked ? null : send,
                          ),
                        ],
                      ),
                    ),
                  ),
                ],
              );
            },
          );
        },
      ),
    );
  }
}
