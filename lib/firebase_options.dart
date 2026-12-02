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
  static const apiKey = '';
  static const appId = '';
  static const messagingSenderId = '';
  static const projectId = '';
  static const storageBucket = '';
  static const googleServerClientId = '';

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
