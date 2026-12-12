import 'dart:typed_data';

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter/material.dart';

import 'data.dart';

void feedback(BuildContext context, String message) {
  ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(message)));
}

Future<void> runAction(
  BuildContext context,
  Future<void> Function() task,
) async {
  try {
    await task();
  } catch (error) {
    if (context.mounted) feedback(context, displayError(error));
  }
}

class Records extends StatelessWidget {
  const Records({
    super.key,
    required this.stream,
    required this.builder,
    required this.empty,
  });
  final Stream<QuerySnapshot<Data>> stream;
  final Widget Function(List<Doc>) builder;
  final String empty;
  @override
  Widget build(BuildContext context) => StreamBuilder<QuerySnapshot<Data>>(
    stream: stream,
    builder: (context, snapshot) {
      if (snapshot.hasError) {
        return Center(
          child: Padding(
            padding: const EdgeInsets.all(20),
            child: Text(displayError(snapshot.error!)),
          ),
        );
      }
      if (!snapshot.hasData) {
        return const Center(child: CircularProgressIndicator());
      }
      final docs = snapshot.data!.docs;
      return docs.isEmpty ? Center(child: Text(empty)) : builder(docs);
    },
  );
}

class ListingPhoto extends StatefulWidget {
  const ListingPhoto({
    super.key,
    required this.store,
    required this.path,
    this.height = 130,
  });
  final PropertyData store;
  final String? path;
  final double height;
  @override
  State<ListingPhoto> createState() => _ListingPhotoState();
}

class _ListingPhotoState extends State<ListingPhoto> {
  Future<Uint8List?>? photo;
  @override
  void initState() {
    super.initState();
    load();
  }

  @override
  void didUpdateWidget(covariant ListingPhoto oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.path != widget.path) load();
  }

  void load() {
    final path = widget.path;
    photo = path == null ? null : widget.store.photo(path);
  }

  @override
  Widget build(BuildContext context) => SizedBox(
    height: widget.height,
    width: double.infinity,
    child: ColoredBox(
      color: const Color(0xFFEDE9F9),
      child: FutureBuilder<Uint8List?>(
        future: photo,
        builder: (context, snapshot) {
          final image = snapshot.data;
          if (image != null) {
            return Image.memory(
              image,
              fit: BoxFit.cover,
              gaplessPlayback: true,
            );
          }
          if (snapshot.hasError) {
            return Center(
              child: TextButton.icon(
                onPressed: () => setState(load),
                icon: const Icon(Icons.refresh),
                label: const Text('Retry photo'),
              ),
            );
          }
          if (snapshot.connectionState == ConnectionState.waiting) {
            return const Center(child: CircularProgressIndicator());
          }
          return const Center(child: Icon(Icons.home_outlined, size: 44));
        },
      ),
    ),
  );
}
