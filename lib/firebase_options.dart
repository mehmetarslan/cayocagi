// Firebase proje ayarları.
//
// Bu değerler gizli değildir: yalnızca uygulamanın hangi Firebase projesine
// bağlanacağını söyler. Verinin güvenliği firestore.rules ile sağlanır.
//
// Değerler google-services.json dosyasından alınır:
//   apiKey            -> client[0].api_key[0].current_key
//   appId             -> client[0].client_info.mobilesdk_app_id
//   messagingSenderId -> project_info.project_number
//   projectId         -> project_info.project_id
//   storageBucket     -> project_info.storage_bucket
//   googleServerClientId -> client[0].oauth_client içindeki client_type: 3 olan client_id
import 'package:firebase_core/firebase_core.dart';

class CloudConfig {
  static const apiKey = 'AIzaSyAJO4q68gzRECIZVJQ0OLBdpfZiPILWSWw';
  static const appId = '1:1036752724292:android:43a58b31ae0cf786473711';
  static const messagingSenderId = '1036752724292';
  static const projectId = 'cayocagi-f4ed4';
  static const storageBucket = 'cayocagi-f4ed4.firebasestorage.app';
  static const googleServerClientId =
      '1036752724292-84c4lh7ubpg2r3javke09uutpb788u63.apps.googleusercontent.com';

  /// Firebase ayarları girilmediyse uygulama bulutsuz (yerel) modda çalışır.
  static bool get isConfigured => projectId.isNotEmpty && appId.isNotEmpty;

  static const FirebaseOptions android = FirebaseOptions(
    apiKey: apiKey,
    appId: appId,
    messagingSenderId: messagingSenderId,
    projectId: projectId,
    storageBucket: storageBucket,
  );
}
