import 'package:firebase_auth/firebase_auth.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter/foundation.dart';
import 'package:firebase_core/firebase_core.dart';
import 'package:flutter/material.dart';

import 'firebase_options.dart';
import 'screens/entry/entry_screen.dart';

const bool useFirebaseEmulators = bool.fromEnvironment(
  'USE_FIREBASE_EMULATORS',
  defaultValue: false,
);

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();

  if (useFirebaseEmulators) {
    if (kReleaseMode) {
      throw StateError('Emulator mode is forbidden in release builds.');
    }
    if (kIsWeb) {
      await Firebase.initializeApp(
        options: const FirebaseOptions(
          apiKey: 'demo-api-key',
          appId: '1:1234567890:web:1234567890abcdef',
          messagingSenderId: '1234567890',
          projectId: 'demo-ai-menu-apps',
          authDomain: 'demo-ai-menu-apps.firebaseapp.com',
        ),
      );
    } else {
      throw UnsupportedError(
        'Emulator mode is currently supported only on Web.',
      );
    }
    if (Firebase.app().options.projectId != 'demo-ai-menu-apps') {
      throw StateError('Unsafe Firebase project. Startup blocked.');
    }
    final host = !kIsWeb && defaultTargetPlatform == TargetPlatform.android
        ? '10.0.2.2'
        : '127.0.0.1';
    await FirebaseAuth.instance.useAuthEmulator(host, 9099);
    FirebaseFirestore.instance.useFirestoreEmulator(host, 8085);
    debugPrint('FIREBASE MODE: EMULATOR');
  } else {
    await Firebase.initializeApp(
      options: DefaultFirebaseOptions.currentPlatform,
    );
    debugPrint('FIREBASE MODE: PRODUCTION');
  }

  runApp(const AiMenuApps());
}

class AiMenuApps extends StatelessWidget {
  const AiMenuApps({super.key});

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      debugShowCheckedModeBanner: false,
      title: 'AI Menu Apps',
      theme: ThemeData.dark(),
      home: const EntryScreen(),
    );
  }
}
