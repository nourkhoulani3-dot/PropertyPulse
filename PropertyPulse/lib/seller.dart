import 'dart:math';
import 'dart:typed_data';

import 'package:firebase_storage/firebase_storage.dart';
import 'package:flutter/material.dart';
import 'package:image/image.dart' as imaging;
import 'package:image_picker/image_picker.dart';

import 'data.dart';
import 'widgets.dart';

class SellerListings extends StatefulWidget {
  const SellerListings({super.key, required this.store});
  final PropertyData store;
  @override
  State<SellerListings> createState() => _SellerListingsState();
}

class _SellerListingsState extends State<SellerListings> {
  late final listings = widget.store.homes
      .where('sellerUid', isEqualTo: widget.store.uid)
      .snapshots();

  void edit([Doc? record]) {
    Navigator.push(
      context,
      MaterialPageRoute<void>(
        builder: (_) => ListingEditor(store: widget.store, record: record),
      ),
    );
  }

  @override
  Widget build(BuildContext context) => Column(
    children: [
      Padding(
        padding: const EdgeInsets.all(12),
        child: Align(
          alignment: Alignment.centerRight,
          child: FilledButton.icon(
            icon: const Icon(Icons.add),
            label: const Text('New listing'),
            onPressed: edit,
          ),
        ),
      ),
      Expanded(
        child: Records(
          stream: listings,
          empty: 'Your drafts and listings will appear here.',
          builder: (rows) => ListView(
            children: [
              for (final row in rows)
                ListTile(
                  leading: const Icon(Icons.home_work_outlined),
                  title: Text(
                    (row.get('address') as String).isEmpty
                        ? 'Untitled listing'
                        : row.get('address') as String,
                  ),
                  subtitle: Text(row.get('status') as String),
                  onTap: () => edit(row),
                  trailing: PopupMenuButton<String>(
                    onSelected: (action) {
                      if (action == 'edit') {
                        edit(row);
                      } else if (action == 'slot') {
                        Navigator.push(
                          context,
                          MaterialPageRoute<void>(
                            builder: (_) =>
                                SellerCalendar(store: widget.store, id: row.id),
                          ),
                        );
                      } else {
                        runAction(context, () async {
                          await widget.store.call('saveListing', {
                            'listingId': row.id,
                            'action': 'archived',
                          });
                        });
                      }
                    },
                    itemBuilder: (_) => [
                      const PopupMenuItem(
                        value: 'edit',
                        child: Text('Edit listing'),
                      ),
                      const PopupMenuItem(
                        value: 'slot',
                        child: Text('Manage viewing times'),
                      ),
                      if (row.get('status') != 'archived')
                        const PopupMenuItem(
                          value: 'archive',
                          child: Text('Archive'),
                        ),
                    ],
                  ),
                ),
            ],
          ),
        ),
      ),
    ],
  );
}

class ListingEditor extends StatefulWidget {
  const ListingEditor({super.key, required this.store, this.record});
  final PropertyData store;
  final Doc? record;
  @override
  State<ListingEditor> createState() => _ListingEditorState();
}

class _ListingEditorState extends State<ListingEditor> {
  late final Data initial = widget.record?.data() ?? {};
  late String? listingId = widget.record?.id;
  late final address = controller('address');
  late final city = controller('city');
  late final zip = controller('zipCode');
  late final price = controller('price');
  late final beds = controller('beds');
  late final baths = controller('baths');
  late final sqft = controller('sqft');
  late final latitude = controller('lat');
  late final longitude = controller('lon');
  late String type = initial['homeType'] as String? ?? 'Single family';
  late final amenities = (initial['amenities'] as List? ?? [])
      .cast<String>()
      .toSet();
  late final photos = (initial['photos'] as List? ?? [])
      .map((photo) => Map<String, dynamic>.from(photo as Map))
      .toList();
  late String status = initial['status'] as String? ?? 'draft';
  bool working = false;
  String? progress;
  final scroll = ScrollController();
  final sections = List.generate(4, (_) => GlobalKey());
  int activeSection = 0;

  void moveToSection(int index) {
    setState(() => activeSection = index);
    final target = sections[index].currentContext;
    if (target != null) {
      Scrollable.ensureVisible(
        target,
        duration: const Duration(milliseconds: 250),
      );
    }
  }

  TextEditingController controller(String key) =>
      TextEditingController(text: initial[key]?.toString() ?? '');
  bool get hasAddress =>
      address.text.trim().isNotEmpty &&
      city.text.trim().isNotEmpty &&
      RegExp(r'^\d{5}$').hasMatch(zip.text.trim());
  bool get hasPrice => (int.tryParse(price.text.trim()) ?? 0) > 0;

  @override
  void dispose() {
    for (final input in [
      address,
      city,
      zip,
      price,
      beds,
      baths,
      sqft,
      latitude,
      longitude,
    ]) {
      input.dispose();
    }
    scroll.dispose();
    super.dispose();
  }

  double? numeric(String input, String name) {
    if (input.trim().isEmpty) return null;
    final value = double.tryParse(input.trim());
    if (value == null || !value.isFinite) throw FormatException(name);
    return value;
  }

  Future<void> save(String action) async {
    final result = await widget.store.call('saveListing', {
      'listingId': listingId,
      'action': action,
      'address': address.text,
      'city': city.text,
      'zipCode': zip.text,
      'price': numeric(price.text, 'price'),
      'beds': numeric(beds.text, 'beds'),
      'baths': numeric(baths.text, 'baths'),
      'sqft': numeric(sqft.text, 'square feet'),
      'homeType': type.isEmpty ? 'Single family' : type,
      'lat': numeric(latitude.text, 'latitude'),
      'lon': numeric(longitude.text, 'longitude'),
      'amenities': amenities.toList(),
      'photos': photos,
    });
    if (mounted) {
      setState(() {
        listingId = result['listingId'] as String;
        status = action;
      });
    }
  }

  Future<void> task(Future<void> Function() operation) async {
    setState(() => working = true);
    try {
      await operation();
    } on FormatException catch (error) {
      if (mounted) {
        feedback(context, 'Enter a valid number for ${error.message}.');
      }
    } catch (error) {
      if (mounted) feedback(context, displayError(error));
    } finally {
      if (mounted) {
        setState(() {
          working = false;
          progress = null;
        });
      }
    }
  }

  Future<void> addPhoto() => task(() async {
    final file = await ImagePicker().pickImage(
      source: ImageSource.gallery,
      maxWidth: 1800,
      imageQuality: 88,
    );
    if (file == null || !mounted) return;
    if (await file.length() > 8 * 1024 * 1024) {
      if (mounted) feedback(context, 'Choose a photo under 8 MB.');
      return;
    }
    final source = imaging.decodeImage(await file.readAsBytes());
    if (source == null) {
      if (mounted) feedback(context, 'Choose a supported image.');
      return;
    }
    final store = widget.store;
    if (listingId == null) await save('draft');
    if (!mounted || listingId == null) return;
    final key =
        '${DateTime.now().microsecondsSinceEpoch}_${Random.secure().nextInt(100000)}';
    final base = 'listingPhotos/${store.uid}/$listingId/$key';
    final full = '$base/full.jpg';
    final thumb = '$base/thumb.jpg';
    final thumbWidth = min(source.width, 420);
    final fullWidth = min(source.width, 1600);
    Future<void> upload(String path, int width) async {
      final bytes = Uint8List.fromList(
        imaging.encodeJpg(
          imaging.copyResize(source, width: width),
          quality: 82,
        ),
      );
      await store.storage
          .ref(path)
          .putData(bytes, SettableMetadata(contentType: 'image/jpeg'));
    }

    setState(() => progress = 'Uploading full photo…');
    await upload(full, fullWidth);
    if (!mounted) return;
    setState(() => progress = 'Uploading thumbnail…');
    await upload(thumb, thumbWidth);
    if (!mounted) return;
    final photo = {'key': key, 'full': full, 'thumb': thumb};
    setState(() => photos.add(photo));
    try {
      await save(status == 'published' ? 'published' : 'draft');
    } catch (_) {
      if (mounted) setState(() => photos.remove(photo));
      rethrow;
    }
  });

  @override
  Widget build(BuildContext context) {
    Widget field(
      TextEditingController input,
      String label, {
      bool number = false,
    }) => Padding(
      padding: const EdgeInsets.only(bottom: 10),
      child: TextField(
        controller: input,
        enabled: !working,
        onChanged: (_) => setState(() {}),
        keyboardType: number
            ? const TextInputType.numberWithOptions(decimal: true, signed: true)
            : TextInputType.text,
        decoration: InputDecoration(labelText: label),
      ),
    );
    final ready = hasAddress && hasPrice && photos.isNotEmpty;
    return Scaffold(
      appBar: AppBar(
        title: Text(listingId == null ? 'New listing' : 'Edit listing'),
      ),
      body: Column(
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 6, 16, 6),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'Publishing checklist',
                  style: Theme.of(context).textTheme.titleMedium,
                ),
                SingleChildScrollView(
                  scrollDirection: Axis.horizontal,
                  child: Row(
                    children: [
                      ChoiceChip(
                        label: Text(hasAddress ? 'Facts ✓' : 'Facts'),
                        selected: activeSection == 0,
                        onSelected: (_) => moveToSection(0),
                      ),
                      const SizedBox(width: 6),
                      ChoiceChip(
                        label: Text(hasPrice ? 'Price ✓' : 'Price'),
                        selected: activeSection == 1,
                        onSelected: (_) => moveToSection(1),
                      ),
                      const SizedBox(width: 6),
                      ChoiceChip(
                        label: const Text('Amenities'),
                        selected: activeSection == 2,
                        onSelected: (_) => moveToSection(2),
                      ),
                      const SizedBox(width: 6),
                      ChoiceChip(
                        label: Text(photos.isNotEmpty ? 'Photos ✓' : 'Photos'),
                        selected: activeSection == 3,
                        onSelected: (_) => moveToSection(3),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
          Expanded(
            child: SingleChildScrollView(
              controller: scroll,
              padding: const EdgeInsets.all(16),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Text(
                    'Property facts',
                    key: sections[0],
                    style: Theme.of(context).textTheme.titleMedium,
                  ),
                  const SizedBox(height: 10),
                  field(address, 'Street address'),
                  field(city, 'City'),
                  field(zip, '5-digit ZIP'),
                  DropdownButtonFormField<String>(
                    initialValue: homeTypes.contains(type)
                        ? type
                        : homeTypes.first,
                    items: homeTypes
                        .map(
                          (value) => DropdownMenuItem(
                            value: value,
                            child: Text(value),
                          ),
                        )
                        .toList(),
                    decoration: const InputDecoration(labelText: 'Home type'),
                    onChanged: working
                        ? null
                        : (value) => setState(() => type = value!),
                  ),
                  const SizedBox(height: 12),
                  field(beds, 'Bedrooms', number: true),
                  field(baths, 'Bathrooms', number: true),
                  field(sqft, 'Square feet', number: true),
                  Text(
                    'Price',
                    key: sections[1],
                    style: Theme.of(context).textTheme.titleMedium,
                  ),
                  const SizedBox(height: 10),
                  field(price, 'Asking price', number: true),
                  Text(
                    'Amenities',
                    key: sections[2],
                    style: Theme.of(context).textTheme.titleMedium,
                  ),
                  Wrap(
                    spacing: 8,
                    children: [
                      for (final amenity in amenityOptions)
                        FilterChip(
                          label: Text(amenity),
                          selected: amenities.contains(amenity),
                          onSelected: working
                              ? null
                              : (selected) => setState(() {
                                  selected
                                      ? amenities.add(amenity)
                                      : amenities.remove(amenity);
                                }),
                        ),
                    ],
                  ),
                  const SizedBox(height: 12),
                  ExpansionTile(
                    title: const Text('Location for comparable homes'),
                    children: [
                      field(latitude, 'Approximate latitude', number: true),
                      field(longitude, 'Approximate longitude', number: true),
                    ],
                  ),
                  Text(
                    'Photos',
                    key: sections[3],
                    style: Theme.of(context).textTheme.titleMedium,
                  ),
                  if (photos.isNotEmpty)
                    SizedBox(
                      height: 100,
                      child: ListView.separated(
                        scrollDirection: Axis.horizontal,
                        itemCount: photos.length,
                        separatorBuilder: (_, _) => const SizedBox(width: 6),
                        itemBuilder: (context, index) => SizedBox(
                          width: 124,
                          child: ListingPhoto(
                            store: widget.store,
                            path: photos[index]['thumb'] as String?,
                          ),
                        ),
                      ),
                    ),
                  OutlinedButton.icon(
                    icon: const Icon(Icons.add_a_photo_outlined),
                    label: Text(progress ?? 'Add photo'),
                    onPressed: working || photos.length >= 20 ? null : addPhoto,
                  ),
                  if (working) const LinearProgressIndicator(),
                  const SizedBox(height: 10),
                  Row(
                    children: [
                      Expanded(
                        child: OutlinedButton(
                          onPressed: working
                              ? null
                              : () => task(() async {
                                  await save(
                                    status == 'published'
                                        ? 'published'
                                        : 'draft',
                                  );
                                  if (context.mounted) {
                                    feedback(
                                      context,
                                      status == 'published'
                                          ? 'Listing updated.'
                                          : 'Draft saved.',
                                    );
                                  }
                                }),
                          child: Text(
                            status == 'published'
                                ? 'Save changes'
                                : 'Save draft',
                          ),
                        ),
                      ),
                      const SizedBox(width: 8),
                      Expanded(
                        child: FilledButton(
                          onPressed: working || !ready
                              ? null
                              : () => task(() async {
                                  await save('published');
                                  if (context.mounted) Navigator.pop(context);
                                }),
                          child: const Text('Publish'),
                        ),
                      ),
                    ],
                  ),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class SellerCalendar extends StatefulWidget {
  const SellerCalendar({super.key, required this.store, required this.id});
  final PropertyData store;
  final String id;
  @override
  State<SellerCalendar> createState() => _SellerCalendarState();
}

class _SellerCalendarState extends State<SellerCalendar> {
  late final slots = widget.store.homes
      .doc(widget.id)
      .collection('slots')
      .orderBy('startsAt')
      .snapshots();
  bool busy = false;

  Future<void> choose() async {
    final now = DateTime.now();
    final day = await showDatePicker(
      context: context,
      initialDate: now,
      firstDate: now,
      lastDate: now.add(const Duration(days: 365)),
    );
    if (day == null || !mounted) return;
    final clock = await showTimePicker(
      context: context,
      initialTime: const TimeOfDay(hour: 10, minute: 0),
    );
    if (clock == null || !mounted) return;
    final when = DateTime(
      day.year,
      day.month,
      day.day,
      clock.hour,
      clock.minute,
    );
    if (clock.minute % 30 != 0 ||
        when.isBefore(now.add(const Duration(minutes: 1)))) {
      feedback(
        context,
        'Choose a future half-hour time such as 10:00 or 10:30.',
      );
      return;
    }
    setState(() => busy = true);
    await runAction(context, () async {
      await widget.store.call('addSlot', {
        'listingId': widget.id,
        'startsAt': when.millisecondsSinceEpoch,
      });
    });
    if (mounted) setState(() => busy = false);
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(title: const Text('Manage viewing times')),
    floatingActionButton: FloatingActionButton.extended(
      onPressed: busy ? null : choose,
      icon: const Icon(Icons.add),
      label: const Text('Add time'),
    ),
    body: Records(
      stream: slots,
      empty: 'Add a 30-minute viewing slot.',
      builder: (docs) => ListView(
        children: [
          for (final row in docs)
            ListTile(
              title: Text(dateText(row.get('startsAt'))),
              subtitle: Text(row.get('status') as String),
            ),
        ],
      ),
    ),
  );
}
