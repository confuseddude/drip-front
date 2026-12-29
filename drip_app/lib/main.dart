import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:image_picker_android/image_picker_android.dart';
import 'package:image_picker_platform_interface/image_picker_platform_interface.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import 'app.dart';
import 'core/config/env.dart';
import 'core/errors/error_reporter.dart';
import 'data/api/kept_answers.dart';
import 'data/providers.dart';
import 'data/repositories/local_store.dart';
import 'features/home/warm_up.dart';

/// Everything runs in a zone that hands uncaught errors to the app's own
/// error reports (see [ErrorReporter]).
void main() {
  runZonedGuarded(_start, ErrorReporter.instance.recordError);
}

Future<void> _start() async {
  WidgetsFlutterBinding.ensureInitialized();
  ErrorReporter.instance.install();
  SystemChrome.setSystemUIOverlayStyle(
    const SystemUiOverlayStyle(
      statusBarColor: Colors.transparent,
      statusBarIconBrightness: Brightness.light,
      statusBarBrightness: Brightness.dark,
      systemNavigationBarColor: Color(0xFF0E1018),
      systemNavigationBarIconBrightness: Brightness.light,
    ),
  );
  SystemChrome.setPreferredOrientations(const [DeviceOrientation.portraitUp])
      .ignore();

  // Android's system Photo Picker: the user picks, the app sees only those
  // photos, and no gallery permission is ever asked for (Google Play's photo
  // policy). Falls back to the system file picker on older phones.
  final picker = ImagePickerPlatform.instance;
  if (picker is ImagePickerAndroid) picker.useAndroidPhotoPicker = true;

  if (!Env.isConfigured) {
    runApp(const _MissingConfigApp());
    return;
  }

  // Supabase is only for sign-in (session storage + token refresh); the app
  // talks to the Drip API for everything else.
  // Read alongside the saved preferences: neither waits for the other.
  final (_, prefs, kept) = await (
    Supabase.initialize(
      url: Env.supabaseUrl,
      publishableKey: Env.supabasePublishableKey,
    ),
    SharedPreferences.getInstance().then((prefs) {
      decodeFirstPick(LocalStore(prefs));
      return prefs;
    }),
    KeptAnswers.open(),
  ).wait;

  runApp(
    ProviderScope(
      overrides: [
        sharedPreferencesProvider.overrideWithValue(prefs),
        keptAnswersProvider.overrideWithValue(kept),
      ],
      // Surface failures in the UI (error states) instead of silently retrying.
      retry: (retryCount, error) => null,
      child: const DripApp(),
    ),
  );
}

/// Shown when the app was built without its `--dart-define`s, instead of
/// failing on the first network call.
class _MissingConfigApp extends StatelessWidget {
  const _MissingConfigApp();

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      debugShowCheckedModeBanner: false,
      home: Scaffold(
        backgroundColor: const Color(0xFF0E1018),
        body: Padding(
          padding: const EdgeInsets.all(28),
          child: Center(
            child: Text(
              'Drip is missing its configuration: '
              '${Env.missing.join(', ')}.\n\nRun with:\n'
              'flutter run --dart-define-from-file=config/dev.json',
              style: const TextStyle(color: Colors.white, height: 1.5),
            ),
          ),
        ),
      ),
    );
  }
}
