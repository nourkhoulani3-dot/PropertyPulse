import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:cloud_functions/cloud_functions.dart';
import 'package:firebase_analytics/firebase_analytics.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:firebase_core/firebase_core.dart';
import 'package:firebase_crashlytics/firebase_crashlytics.dart';
import 'package:firebase_messaging/firebase_messaging.dart';
import 'package:firebase_remote_config/firebase_remote_config.dart';
import 'package:firebase_storage/firebase_storage.dart';
import 'package:flutter/foundation.dart';
import 'package:intl/intl.dart';

typedef Data = Map<String, dynamic>;
typedef Doc = QueryDocumentSnapshot<Data>;
const homeTypes = ['Single family', 'Townhouse', 'Condo', 'Land'];
const amenityOptions = ['Garage', 'Yard', 'Pool', 'Accessible entry'];
final dollars = NumberFormat.currency(symbol: r'$', decimalDigits: 0);
final dateTimeLabel = DateFormat('EEE, MMM d · h:mm a');

String dateText(dynamic stamp) => stamp is Timestamp
    ? dateTimeLabel.format(stamp.toDate().toLocal())
    : 'Time unavailable';
String priceText(dynamic value) =>
    value is num ? dollars.format(value) : 'Not listed';
String displayError(Object error) {
  if (error is FirebaseFunctionsException) {
    return error.message ?? 'Unable to complete this action.';
  }
  if (error is FirebaseException) {
    return switch (error.code) {
      'permission-denied' => 'Your account cannot perform this action.',
      'invalid-credential' ||
      'wrong-password' ||
      'user-not-found' => 'Check your email and password.',
      'email-already-in-use' => 'An account already uses this email.',
      'weak-password' => 'Use at least six characters for the password.',
      'network-request-failed' ||
      'unavailable' => 'Connection unavailable. Try again when online.',
      _ => error.message ?? 'Something went wrong. Please retry.',
    };
  }
  return 'Unable to complete this action. Please retry.';
}

class SearchFilters {
  const SearchFilters({
    this.location = '',
    this.minPrice,
    this.maxPrice,
    this.homeType = '',
    this.amenity = '',
  });

  final String location;
  final int? minPrice;
  final int? maxPrice;
  final String homeType;
  final String amenity;

  Data get data => {
    'location': location,
    'minPrice': minPrice,
    'maxPrice': maxPrice,
    'homeType': homeType,
    'amenity': amenity,
  };
  bool get active =>
      location.isNotEmpty ||
      minPrice != null ||
      maxPrice != null ||
      homeType.isNotEmpty ||
      amenity.isNotEmpty;

  SearchFilters loosen() {
    if (amenity.isNotEmpty) {
      return SearchFilters(
        location: location,
        minPrice: minPrice,
        maxPrice: maxPrice,
        homeType: homeType,
      );
    }
    if (homeType.isNotEmpty) {
      return SearchFilters(
        location: location,
        minPrice: minPrice,
        maxPrice: maxPrice,
      );
    }
    if (minPrice != null || maxPrice != null) {
      return SearchFilters(location: location);
    }
    return const SearchFilters();
  }

  String get suggestion => amenity.isNotEmpty
      ? 'Try without $amenity'
      : homeType.isNotEmpty
      ? 'Try any home type'
      : minPrice != null || maxPrice != null
      ? 'Try without a price limit'
      : 'Search all locations';
}

class PropertyData {
  PropertyData();
  static const emulatorMode = bool.fromEnvironment(
    'USE_EMULATORS',
    defaultValue: true,
  );
  static const project = String.fromEnvironment(
    'FIREBASE_PROJECT_ID',
    defaultValue: '',
  );
  static const emulatorProject = 'demo-propertypulse';
  static final emulatorHost =
      const String.fromEnvironment('EMULATOR_HOST').isNotEmpty
      ? const String.fromEnvironment('EMULATOR_HOST')
      : defaultTargetPlatform == TargetPlatform.android && !kIsWeb
      ? '10.0.2.2'
      : '127.0.0.1';

  final auth = FirebaseAuth.instance;
  final db = FirebaseFirestore.instance;
  final functions = FirebaseFunctions.instance;
  final storage = FirebaseStorage.instance;
  bool comparableEnabled = true;

  String get uid => auth.currentUser!.uid;
  DocumentReference<Data> get me => db.collection('users').doc(uid);
  CollectionReference<Data> get homes => db.collection('listings');
  CollectionReference<Data> get threads => db.collection('threads');

  static Future<PropertyData> initialize() async {
    const apiKey = String.fromEnvironment('FIREBASE_API_KEY');
    const appId = String.fromEnvironment('FIREBASE_APP_ID');
    const senderId = String.fromEnvironment('FIREBASE_MESSAGING_SENDER_ID');
    const bucket = String.fromEnvironment('FIREBASE_STORAGE_BUCKET');
    if (!emulatorMode &&
        [apiKey, appId, senderId, bucket, project].any((v) => v.isEmpty)) {
      throw StateError(
        'Set Firebase values using the setup instructions in README.md.',
      );
    }
    final projectId = emulatorMode ? emulatorProject : project;
    await Firebase.initializeApp(
      options: FirebaseOptions(
        apiKey: emulatorMode
            ? 'AIzaSy000000000000000000000000000000000'
            : apiKey,
        appId: emulatorMode
            ? '1:1234567890:${kIsWeb ? 'web' : 'android'}:abcd1234abcd1234'
            : appId,
        messagingSenderId: emulatorMode ? '1234567890' : senderId,
        projectId: projectId,
        storageBucket: emulatorMode ? '$projectId.appspot.com' : bucket,
        authDomain: '$projectId.firebaseapp.com',
      ),
    );
    final data = PropertyData();
    if (emulatorMode) {
      await data.auth.useAuthEmulator(emulatorHost, 9099);
      data.db.useFirestoreEmulator(emulatorHost, 8080);
      data.functions.useFunctionsEmulator(emulatorHost, 5001);
      await data.storage.useStorageEmulator(emulatorHost, 9199);
    } else {
      await data.configureTelemetry();
    }
    return data;
  }

  Future<void> configureTelemetry() async {
    if (!kIsWeb && defaultTargetPlatform == TargetPlatform.android) {
      FlutterError.onError =
          FirebaseCrashlytics.instance.recordFlutterFatalError;
      PlatformDispatcher.instance.onError = (error, stack) {
        FirebaseCrashlytics.instance.recordError(error, stack, fatal: true);
        return true;
      };
    }
    try {
      final remote = FirebaseRemoteConfig.instance;
      await remote.setDefaults({'similar_homes_enabled': true});
      await remote.setConfigSettings(
        RemoteConfigSettings(
          fetchTimeout: const Duration(seconds: 5),
          minimumFetchInterval: const Duration(hours: 1),
        ),
      );
      await remote.fetchAndActivate();
      comparableEnabled = remote.getBool('similar_homes_enabled');
    } on FirebaseException {
      comparableEnabled = true;
    }
  }

  Future<void> recordEvent(String name) async {
    if (emulatorMode) return;
    try {
      await FirebaseAnalytics.instance.logEvent(name: name);
    } on FirebaseException {
      /* Telemetry does not block app actions. */
    }
  }

  Future<bool> enableNotifications() async {
    if (emulatorMode || kIsWeb) return false;
    final messaging = FirebaseMessaging.instance;
    final result = await messaging.requestPermission();
    if (result.authorizationStatus != AuthorizationStatus.authorized &&
        result.authorizationStatus != AuthorizationStatus.provisional) {
      return false;
    }
    final token = await messaging.getToken();
    if (token == null) return false;
    await me
        .collection('devices')
        .doc(token.hashCode.toUnsigned(32).toString())
        .set({'token': token});
    return true;
  }

  Future<void> signOut() async {
    if (!emulatorMode && !kIsWeb) {
      final token = await FirebaseMessaging.instance.getToken();
      if (token != null) {
        await me
            .collection('devices')
            .doc(token.hashCode.toUnsigned(32).toString())
            .delete();
        await FirebaseMessaging.instance.deleteToken();
      }
    }
    await auth.signOut();
  }

  Future<Data> call(String function, Data values) async {
    final result = await functions.httpsCallable(function).call<Data>(values);
    return result.data;
  }

  Query<Data> search(SearchFilters filters) {
    Query<Data> query = homes.where('status', isEqualTo: 'published');
    final location = filters.location.trim().toLowerCase();
    if (location.isNotEmpty) {
      query = query.where(
        RegExp(r'^\d{5}$').hasMatch(location) ? 'zipCode' : 'cityKey',
        isEqualTo: location,
      );
    }
    if (filters.homeType.isNotEmpty) {
      query = query.where('homeType', isEqualTo: filters.homeType);
    }
    if (filters.amenity.isNotEmpty) {
      query = query.where('amenities', arrayContains: filters.amenity);
    }
    if (filters.minPrice != null) {
      query = query.where('price', isGreaterThanOrEqualTo: filters.minPrice);
    }
    if (filters.maxPrice != null) {
      query = query.where('price', isLessThanOrEqualTo: filters.maxPrice);
    }
    return query.orderBy('price');
  }

  Future<void> changeFavorite(String listingId, bool saved) async {
    final ref = me.collection('saved').doc(listingId);
    if (saved) {
      await ref.delete();
    } else {
      await ref.set({'savedAt': FieldValue.serverTimestamp()});
    }
  }

  Future<Uint8List?> photo(String path) =>
      storage.ref(path).getData(8 * 1024 * 1024);
}
