import 'package:firebase_core/firebase_core.dart' show FirebaseOptions;
import 'package:flutter/foundation.dart'
    show defaultTargetPlatform, kIsWeb, TargetPlatform;

/// إعدادات Firebase Cloud Messaging الرسمية لمشروع منصة إتقان (etqan-platform-d9cc6)
class DefaultFirebaseOptions {
  static FirebaseOptions get currentPlatform {
    if (kIsWeb) {
      return web;
    }
    switch (defaultTargetPlatform) {
      case TargetPlatform.android:
        return android;
      case TargetPlatform.iOS:
        return ios;
      default:
        return web;
    }
  }

  static const String webVapidKey =
      'BH5P_jf61lDzM69PDJgNTCY-0HxdzhsLfwMOaU_w9CloQR7V2glJqOMc26I08y9C_sUDmUz6lCDSuSDd_RiorI8';

  static const FirebaseOptions web = FirebaseOptions(
    apiKey: 'AIzaSyAL_uj3aq2hPnRv-x3FAwiZj1F8bD0mCo4',
    appId: '1:474906666849:web:27c5a142540c7c018d4720',
    messagingSenderId: '474906666849',
    projectId: 'etqan-platform-d9cc6',
    authDomain: 'etqan-platform-d9cc6.firebaseapp.com',
    storageBucket: 'etqan-platform-d9cc6.firebasestorage.app',
  );

  static const FirebaseOptions android = FirebaseOptions(
    apiKey: 'AIzaSyAL_uj3aq2hPnRv-x3FAwiZj1F8bD0mCo4',
    appId: '1:474906666849:android:e6847183ac2423b48d4720',
    messagingSenderId: '474906666849',
    projectId: 'etqan-platform-d9cc6',
    storageBucket: 'etqan-platform-d9cc6.firebasestorage.app',
  );

  static const FirebaseOptions ios = FirebaseOptions(
    apiKey: 'AIzaSyAL_uj3aq2hPnRv-x3FAwiZj1F8bD0mCo4',
    appId: '1:474906666849:ios:0f9119040e5baf838d4720',
    messagingSenderId: '474906666849',
    projectId: 'etqan-platform-d9cc6',
    storageBucket: 'etqan-platform-d9cc6.firebasestorage.app',
    iosBundleId: 'com.etqan.app',
  );
}
