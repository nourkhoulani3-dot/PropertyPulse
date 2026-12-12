import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter/material.dart';

import 'data.dart';
import 'interactions.dart';
import 'widgets.dart';

String? photoPath(Data data, [String variant = 'thumb']) {
  final photos = data['photos'] as List?;
  return photos == null || photos.isEmpty
      ? null
      : (photos.first as Map)[variant] as String?;
}

void openListing(
  BuildContext context,
  PropertyData store,
  String id, [
  SearchFilters filters = const SearchFilters(),
]) {
  Navigator.push(
    context,
    MaterialPageRoute<void>(
      builder: (_) => ListingDetails(store: store, id: id, filters: filters),
    ),
  );
}

class BrowsePage extends StatefulWidget {
  const BrowsePage({super.key, required this.store, required this.guideStep});
  final PropertyData store;
  final int guideStep;
  @override
  State<BrowsePage> createState() => _BrowsePageState();
}

class _BrowsePageState extends State<BrowsePage> {
  SearchFilters filters = const SearchFilters();
  int count = 12;
  late Stream<QuerySnapshot<Data>> feed = widget.store
      .search(filters)
      .limit(count)
      .snapshots();
  late final saved = widget.store.me.collection('saved').snapshots();

  void updateFeed(SearchFilters settings, [int size = 12]) {
    setState(() {
      filters = settings;
      count = size;
      feed = widget.store.search(filters).limit(count).snapshots();
    });
  }

  Future<void> editFilters() async {
    final chosen = await showDialog<SearchFilters>(
      context: context,
      builder: (_) => FilterDialog(filters: filters),
    );
    if (chosen == null || !mounted) return;
    updateFeed(chosen);
    await widget.store.recordEvent('search_applied');
  }

  Future<void> guide() async {
    final step = widget.guideStep.clamp(1, 3);
    const headings = ['Find homes', 'Compare favorites', 'Request a viewing'];
    const descriptions = [
      'Search by city or ZIP and narrow the results by price, home type, and amenities.',
      'Tap a heart to save a home. In Saved, select up to three homes to compare.',
      'Open a listing to request an available time. Check Viewings for the seller’s response.',
    ];
    final advance = await showDialog<bool>(
      context: context,
      builder: (_) => AlertDialog(
        title: Text('Step $step of 3 · ${headings[step - 1]}'),
        content: Text(descriptions[step - 1]),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: const Text('Resume later'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(context, true),
            child: Text(step == 3 ? 'Finish' : 'Next'),
          ),
        ],
      ),
    );
    if (!mounted) return;
    if (advance == true || widget.guideStep == 0) {
      await runAction(
        context,
        () => widget.store.me.update({
          'guideStep': advance == true ? step + 1 : 1,
        }),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    final store = widget.store;
    final step = widget.guideStep;
    return Column(
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 8, 16, 6),
          child: Row(
            children: [
              Expanded(
                child: OutlinedButton.icon(
                  onPressed: editFilters,
                  icon: const Icon(Icons.search),
                  label: Text(
                    filters.location.isEmpty
                        ? 'Search by city or ZIP'
                        : filters.location,
                  ),
                ),
              ),
              const SizedBox(width: 8),
              FilledButton.tonalIcon(
                onPressed: editFilters,
                icon: const Icon(Icons.tune),
                label: const Text('Filters'),
              ),
            ],
          ),
        ),
        if (filters.active)
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 16),
            child: Align(
              alignment: Alignment.centerLeft,
              child: TextButton(
                onPressed: () => updateFeed(const SearchFilters()),
                child: const Text('Clear filters'),
              ),
            ),
          ),
        if (step < 4)
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 12),
            child: Card(
              color: Theme.of(context).colorScheme.secondaryContainer,
              child: ListTile(
                leading: const Icon(Icons.menu_book_outlined),
                title: const Text('Home Buying Guide'),
                subtitle: Text(
                  step == 0
                      ? 'Three steps for first-time buyers'
                      : 'Step $step of 3',
                ),
                trailing: TextButton(
                  onPressed: guide,
                  child: Text(step == 0 ? 'Start' : 'Resume'),
                ),
              ),
            ),
          ),
        Expanded(
          child: StreamBuilder<QuerySnapshot<Data>>(
            stream: saved,
            builder: (context, savedSnapshot) {
              final favorites =
                  savedSnapshot.data?.docs.map((doc) => doc.id).toSet() ??
                  <String>{};
              return StreamBuilder<QuerySnapshot<Data>>(
                stream: feed,
                builder: (context, listings) {
                  if (listings.hasError) {
                    return Center(child: Text(displayError(listings.error!)));
                  }
                  if (!listings.hasData) {
                    return const Center(child: CircularProgressIndicator());
                  }
                  final found = listings.data!.docs;
                  if (found.isEmpty) {
                    return Center(
                      child: Column(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          const Text('No homes match these filters.'),
                          if (filters.active)
                            TextButton(
                              onPressed: () => updateFeed(filters.loosen()),
                              child: Text(filters.suggestion),
                            ),
                        ],
                      ),
                    );
                  }
                  return ListView.builder(
                    padding: const EdgeInsets.all(12),
                    itemCount: found.length + (found.length == count ? 1 : 0),
                    itemBuilder: (context, index) {
                      if (index == found.length) {
                        return TextButton(
                          onPressed: () => updateFeed(filters, count + 12),
                          child: const Text('Load more homes'),
                        );
                      }
                      final doc = found[index];
                      final isSaved = favorites.contains(doc.id);
                      return HomeCard(
                        key: ValueKey(doc.id),
                        store: store,
                        home: doc.data(),
                        onOpen: () =>
                            openListing(context, store, doc.id, filters),
                        action: IconButton(
                          tooltip: isSaved ? 'Remove from saved' : 'Save home',
                          icon: Icon(
                            isSaved ? Icons.favorite : Icons.favorite_border,
                          ),
                          onPressed: !savedSnapshot.hasData
                              ? null
                              : () => runAction(
                                  context,
                                  () => store.changeFavorite(doc.id, isSaved),
                                ),
                        ),
                      );
                    },
                  );
                },
              );
            },
          ),
        ),
      ],
    );
  }
}

class FilterDialog extends StatefulWidget {
  const FilterDialog({super.key, required this.filters});
  final SearchFilters filters;
  @override
  State<FilterDialog> createState() => _FilterDialogState();
}

class _FilterDialogState extends State<FilterDialog> {
  late final location = TextEditingController(text: widget.filters.location);
  late final low = TextEditingController(
    text: widget.filters.minPrice?.toString(),
  );
  late final high = TextEditingController(
    text: widget.filters.maxPrice?.toString(),
  );
  late String type = widget.filters.homeType;
  late String amenity = widget.filters.amenity;
  String? error;

  @override
  void dispose() {
    location.dispose();
    low.dispose();
    high.dispose();
    super.dispose();
  }

  void apply() {
    final minPrice = int.tryParse(low.text.trim());
    final maxPrice = int.tryParse(high.text.trim());
    if ((low.text.trim().isNotEmpty && (minPrice == null || minPrice < 0)) ||
        (high.text.trim().isNotEmpty && (maxPrice == null || maxPrice < 0)) ||
        (minPrice != null && maxPrice != null && minPrice > maxPrice)) {
      setState(
        () => error = 'Enter valid prices with the minimum below the maximum.',
      );
      return;
    }
    Navigator.pop(
      context,
      SearchFilters(
        location: location.text.trim(),
        minPrice: minPrice,
        maxPrice: maxPrice,
        homeType: type,
        amenity: amenity,
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    Widget dropdown(
      String label,
      String value,
      List<String> options,
      ValueChanged<String?> onChanged,
    ) => DropdownButtonFormField<String>(
      initialValue: value,
      decoration: InputDecoration(labelText: label),
      items: ['', ...options]
          .map(
            (entry) => DropdownMenuItem(
              value: entry,
              child: Text(entry.isEmpty ? 'Any' : entry),
            ),
          )
          .toList(),
      onChanged: onChanged,
    );
    return AlertDialog(
      title: const Text('Filter homes'),
      content: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            TextField(
              controller: location,
              maxLength: 64,
              decoration: const InputDecoration(
                labelText: 'City or ZIP',
                counterText: '',
              ),
            ),
            const SizedBox(height: 12),
            TextField(
              controller: low,
              keyboardType: TextInputType.number,
              decoration: const InputDecoration(labelText: 'Minimum price'),
            ),
            const SizedBox(height: 12),
            TextField(
              controller: high,
              keyboardType: TextInputType.number,
              decoration: const InputDecoration(labelText: 'Maximum price'),
            ),
            const SizedBox(height: 12),
            dropdown(
              'Home type',
              type,
              homeTypes,
              (value) => setState(() => type = value!),
            ),
            const SizedBox(height: 12),
            dropdown(
              'Amenity',
              amenity,
              amenityOptions,
              (value) => setState(() => amenity = value!),
            ),
            if (error != null)
              Padding(
                padding: const EdgeInsets.only(top: 12),
                child: Text(error!),
              ),
          ],
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(context),
          child: const Text('Cancel'),
        ),
        FilledButton(onPressed: apply, child: const Text('Apply filters')),
      ],
    );
  }
}

class HomeCard extends StatelessWidget {
  const HomeCard({
    super.key,
    required this.store,
    required this.home,
    required this.onOpen,
    this.action,
  });
  final PropertyData store;
  final Data home;
  final VoidCallback onOpen;
  final Widget? action;
  @override
  Widget build(BuildContext context) => Card(
    clipBehavior: Clip.antiAlias,
    margin: const EdgeInsets.only(bottom: 12),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        ListingPhoto(store: store, path: photoPath(home)),
        ListTile(
          onTap: onOpen,
          title: Text(
            priceText(home['price']),
            style: const TextStyle(fontWeight: FontWeight.bold),
          ),
          subtitle: Text(
            "${home['address']} · ${home['city']}\n${home['beds']} beds · ${home['baths']} baths",
          ),
          trailing: action,
        ),
      ],
    ),
  );
}

class ListingDetails extends StatefulWidget {
  const ListingDetails({
    super.key,
    required this.store,
    required this.id,
    required this.filters,
  });
  final PropertyData store;
  final String id;
  final SearchFilters filters;
  @override
  State<ListingDetails> createState() => _ListingDetailsState();
}

class _ListingDetailsState extends State<ListingDetails> {
  late final stream = widget.store.homes.doc(widget.id).snapshots();
  late final favorite = widget.store.me
      .collection('saved')
      .doc(widget.id)
      .snapshots();
  bool working = false;

  Future<void> similar() async {
    setState(() => working = true);
    try {
      final response = await widget.store.call('similarHomes', {
        'listingId': widget.id,
        'filters': widget.filters.data,
      });
      if (!mounted) return;
      if (response['fallback'] != null) {
        await showDialog<void>(
          context: context,
          builder: (_) => AlertDialog(
            title: const Text('Similar homes unavailable'),
            content: Text(response['fallback'] as String),
            actions: [
              TextButton(
                onPressed: () => Navigator.pop(context),
                child: const Text('Back to listing'),
              ),
            ],
          ),
        );
        return;
      }
      final items = (response['items'] as List).cast<Map>();
      await showModalBottomSheet<void>(
        context: context,
        builder: (context) => SafeArea(
          child: ListView(
            shrinkWrap: true,
            padding: const EdgeInsets.all(16),
            children: [
              Text(
                'Find homes like this one',
                style: Theme.of(context).textTheme.titleLarge,
              ),
              for (final match in items)
                FutureBuilder<DocumentSnapshot<Data>>(
                  future: widget.store.homes.doc(match['id'] as String).get(),
                  builder: (context, snapshot) {
                    final home = snapshot.data?.data();
                    if (snapshot.hasError) {
                      return const ListTile(
                        title: Text('This match is unavailable.'),
                      );
                    }
                    if (home == null) {
                      return const ListTile(title: Text('Loading match…'));
                    }
                    return ListTile(
                      title: Text(
                        "${home['address']} · ${priceText(home['price'])}",
                      ),
                      subtitle: Text((match['reasons'] as List).join(' · ')),
                      trailing: const Icon(Icons.chevron_right),
                      onTap: () {
                        Navigator.pop(context);
                        if (mounted) {
                          openListing(
                            this.context,
                            widget.store,
                            match['id'] as String,
                            widget.filters,
                          );
                        }
                      },
                    );
                  },
                ),
            ],
          ),
        ),
      );
    } catch (error) {
      if (mounted) {
        feedback(
          context,
          '${displayError(error)} You can still use the search filters.',
        );
      }
    } finally {
      if (mounted) setState(() => working = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final store = widget.store;
    return Scaffold(
      appBar: AppBar(title: const Text('Property details')),
      body: StreamBuilder<DocumentSnapshot<Data>>(
        stream: stream,
        builder: (context, state) {
          if (state.hasError) {
            return Center(child: Text(displayError(state.error!)));
          }
          if (!state.hasData) {
            return const Center(child: CircularProgressIndicator());
          }
          final home = state.data!.data();
          if (home == null || home['status'] != 'published') {
            return const Center(
              child: Text('This listing is no longer available.'),
            );
          }
          final photos = (home['photos'] as List? ?? []).cast<Map>();
          return ListView(
            padding: const EdgeInsets.all(16),
            children: [
              if (photos.isEmpty)
                ListingPhoto(store: store, path: null, height: 180),
              if (photos.isNotEmpty)
                SizedBox(
                  height: 195,
                  child: PageView.builder(
                    itemCount: photos.length,
                    itemBuilder: (context, index) => InkWell(
                      onTap: () => showDialog<void>(
                        context: context,
                        builder: (_) => Dialog(
                          child: ListingPhoto(
                            store: store,
                            path: photos[index]['full'] as String?,
                            height: 360,
                          ),
                        ),
                      ),
                      child: Stack(
                        fit: StackFit.expand,
                        children: [
                          ListingPhoto(
                            store: store,
                            path: photos[index]['thumb'] as String?,
                          ),
                          Align(
                            alignment: Alignment.bottomRight,
                            child: Chip(
                              label: Text('${index + 1}/${photos.length}'),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
              ListTile(
                contentPadding: EdgeInsets.zero,
                title: Text(
                  priceText(home['price']),
                  style: Theme.of(context).textTheme.headlineMedium,
                ),
                subtitle: Text(
                  "${home['address']}, ${home['city']} ${home['zipCode']}",
                ),
                trailing: StreamBuilder<DocumentSnapshot<Data>>(
                  stream: favorite,
                  builder: (context, snapshot) {
                    final saved = snapshot.data?.exists == true;
                    return IconButton(
                      tooltip: saved ? 'Remove from saved' : 'Save home',
                      icon: Icon(
                        saved ? Icons.favorite : Icons.favorite_border,
                      ),
                      onPressed: !snapshot.hasData
                          ? null
                          : () => runAction(
                              context,
                              () => store.changeFavorite(widget.id, saved),
                            ),
                    );
                  },
                ),
              ),
              Text(
                "${home['homeType']} · ${home['beds']} beds · ${home['baths']} baths",
              ),
              if (home['sqft'] != null) Text("${home['sqft']} sq ft"),
              Wrap(
                spacing: 8,
                children: [
                  for (final item in (home['amenities'] as List? ?? []))
                    Chip(label: Text(item.toString())),
                ],
              ),
              const SizedBox(height: 14),
              FilledButton.icon(
                icon: const Icon(Icons.event_available),
                label: const Text('Request a viewing'),
                onPressed: () => Navigator.push(
                  context,
                  MaterialPageRoute<void>(
                    builder: (_) => CalendarPage(
                      store: store,
                      id: widget.id,
                      address: home['address'] as String,
                    ),
                  ),
                ),
              ),
              OutlinedButton.icon(
                icon: const Icon(Icons.chat_bubble_outline),
                label: const Text('Message seller'),
                onPressed: () => runAction(context, () async {
                  final result = await store.call('openThread', {
                    'listingId': widget.id,
                  });
                  if (context.mounted) {
                    Navigator.push(
                      context,
                      MaterialPageRoute<void>(
                        builder: (_) => ThreadPage(
                          store: store,
                          id: result['threadId'] as String,
                        ),
                      ),
                    );
                  }
                }),
              ),
              if (store.comparableEnabled)
                TextButton.icon(
                  icon: const Icon(Icons.manage_search),
                  label: Text(
                    working ? 'Finding homes…' : 'Find homes like this one',
                  ),
                  onPressed: working ? null : similar,
                ),
            ],
          );
        },
      ),
    );
  }
}

class SavedHomesPage extends StatefulWidget {
  const SavedHomesPage({super.key, required this.store});
  final PropertyData store;
  @override
  State<SavedHomesPage> createState() => _SavedHomesPageState();
}

class _SavedHomesPageState extends State<SavedHomesPage> {
  late final stream = widget.store.me
      .collection('saved')
      .orderBy('savedAt', descending: true)
      .snapshots();
  final selected = <String, Data>{};

  @override
  Widget build(BuildContext context) {
    final store = widget.store;
    return Records(
      stream: stream,
      empty: 'Homes you save will appear here.',
      builder: (docs) {
        final savedIds = docs.map((doc) => doc.id).toSet();
        final compare = selected.entries
            .where((item) => savedIds.contains(item.key))
            .map((item) => item.value)
            .toList();
        return Column(
          children: [
            Padding(
              padding: const EdgeInsets.all(8),
              child: FilledButton.tonal(
                onPressed: compare.length < 2
                    ? null
                    : () {
                        store.recordEvent('homes_compared');
                        Navigator.push(
                          context,
                          MaterialPageRoute<void>(
                            builder: (_) => ComparePage(homes: compare),
                          ),
                        );
                      },
                child: Text('Compare homes (${compare.length}/3)'),
              ),
            ),
            Expanded(
              child: ListView.builder(
                padding: const EdgeInsets.all(12),
                itemCount: docs.length,
                itemBuilder: (context, index) {
                  final id = docs[index].id;
                  return FutureBuilder<DocumentSnapshot<Data>>(
                    future: store.homes.doc(id).get(),
                    builder: (context, state) {
                      if (state.connectionState == ConnectionState.waiting &&
                          !state.hasData) {
                        return const ListTile(
                          title: Text('Loading saved home…'),
                        );
                      }
                      final home = state.data?.data();
                      if (home == null || home['status'] != 'published') {
                        return ListTile(
                          title: const Text('Listing unavailable'),
                          trailing: IconButton(
                            tooltip: 'Remove saved home',
                            icon: const Icon(Icons.delete_outline),
                            onPressed: () => runAction(
                              context,
                              () => store.changeFavorite(id, true),
                            ),
                          ),
                        );
                      }
                      return HomeCard(
                        store: store,
                        home: home,
                        onOpen: () => openListing(context, store, id),
                        action: Checkbox(
                          semanticLabel: 'Select home to compare',
                          value: selected.containsKey(id),
                          onChanged: (checked) {
                            if (checked == true && compare.length >= 3) {
                              feedback(
                                context,
                                'You can compare up to three homes.',
                              );
                              return;
                            }
                            setState(() {
                              selected.removeWhere(
                                (entry, _) => !savedIds.contains(entry),
                              );
                              if (checked == true) {
                                selected[id] = home;
                              } else {
                                selected.remove(id);
                              }
                            });
                          },
                        ),
                      );
                    },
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

class ComparePage extends StatelessWidget {
  const ComparePage({super.key, required this.homes});
  final List<Data> homes;
  @override
  Widget build(BuildContext context) {
    String value(Data home, String key) {
      final current = home[key];
      if (current == null) return 'Not listed';
      if (key == 'price') return priceText(current);
      if (current is List) {
        return current.isEmpty ? 'None listed' : current.join(', ');
      }
      return current.toString();
    }

    const fields = {
      'price': 'Price',
      'city': 'City',
      'homeType': 'Home type',
      'beds': 'Beds',
      'baths': 'Baths',
      'sqft': 'Square feet',
      'amenities': 'Amenities',
    };
    return Scaffold(
      appBar: AppBar(title: const Text('Compare homes')),
      body: SingleChildScrollView(
        scrollDirection: Axis.horizontal,
        child: DataTable(
          columnSpacing: 24,
          columns: [
            const DataColumn(label: Text('Property detail')),
            for (final home in homes)
              DataColumn(label: Text(home['address'].toString())),
          ],
          rows: [
            for (final field in fields.entries)
              DataRow(
                cells: [
                  DataCell(Text(field.value)),
                  for (final home in homes)
                    DataCell(Text(value(home, field.key))),
                ],
              ),
          ],
        ),
      ),
    );
  }
}
