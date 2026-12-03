import 'package:firebase_core/firebase_core.dart';
import 'package:flutter/foundation.dart';

import '../../firebase_options.dart';
import 'firebase_web_config.dart';

/// Web API key override for local dev (avoids GCP referrer port churn).
///
/// Create a second Browser key with **Application restrictions → None**, then:
/// `flutter run -d chrome --web-port=8080 --dart-define=FIREBASE_WEB_API_KEY=AIza...`
const _webApiKeyOverride = String.fromEnvironment('FIREBASE_WEB_API_KEY');

FirebaseOptions get runtimeFirebaseOptions {
  const projectId = String.fromEnvironment('BINISOFT_FIREBASE_PROJECT_ID');
  if (kIsWeb && projectId.isNotEmpty) {
    return const FirebaseOptions(
      projectId: projectId,
      apiKey: String.fromEnvironment('BINISOFT_FIREBASE_API_KEY'),
      appId: String.fromEnvironment('BINISOFT_FIREBASE_APP_ID'),
      messagingSenderId: String.fromEnvironment('BINISOFT_FIREBASE_MESSAGING_SENDER_ID'),
      authDomain: String.fromEnvironment('BINISOFT_FIREBASE_AUTH_DOMAIN'),
      storageBucket: String.fromEnvironment('BINISOFT_FIREBASE_STORAGE_BUCKET'),
    );
  }
  final base = firebaseOptionsWithoutRtdb(DefaultFirebaseOptions.currentPlatform);
  if (!kIsWeb || _webApiKeyOverride.isEmpty) {
    return base;
  }
  return FirebaseOptions(
    apiKey: _webApiKeyOverride,
    appId: base.appId,
    messagingSenderId: base.messagingSenderId,
    projectId: base.projectId,
    authDomain: base.authDomain,
    storageBucket: base.storageBucket,
    measurementId: base.measurementId,
  );
}
