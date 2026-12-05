import 'package:firebase_core/firebase_core.dart' show FirebaseOptions;
import 'package:flutter/foundation.dart' show kIsWeb;

class DefaultFirebaseOptions {
  static FirebaseOptions get currentPlatform => kIsWeb ? web : android;

  static const FirebaseOptions web = FirebaseOptions(
    apiKey: 'AIzaSyCN2MKxckL1wIdUVFu-nuMYW7O1a_B0puw',
    appId: '1:695861637742:web:70783c55f4796df4a1ac7f',
    messagingSenderId: '695861637742',
    projectId: 'pharmavault-pro',
    authDomain: 'pharmavault-pro.firebaseapp.com',
    storageBucket: 'pharmavault-pro.firebasestorage.app',
  );

  static const FirebaseOptions android = FirebaseOptions(
    apiKey: 'AIzaSyDbLXcvMN40Fray15vC0VCCr2mW5e9YpXo',
    appId: '1:695861637742:android:d9306eb5ecb19b88a1ac7f',
    messagingSenderId: '695861637742',
    projectId: 'pharmavault-pro',
    storageBucket: 'pharmavault-pro.firebasestorage.app',
  );
}
