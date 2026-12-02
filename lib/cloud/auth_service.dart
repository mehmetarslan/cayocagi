import 'package:firebase_auth/firebase_auth.dart';
import 'package:google_sign_in/google_sign_in.dart';

import '../firebase_options.dart';

/// Google hesabıyla giriş/çıkış.
class AuthService {
  AuthService(this.auth);

  final FirebaseAuth auth;
  bool _initialized = false;

  Stream<User?> get userChanges => auth.authStateChanges();
  User? get user => auth.currentUser;

  Future<void> _init() async {
    if (_initialized) return;
    await GoogleSignIn.instance.initialize(
      serverClientId: CloudConfig.googleServerClientId,
    );
    _initialized = true;
  }

  /// Google ile giriş yapar. Kullanıcı vazgeçerse null döner.
  Future<User?> signInWithGoogle() async {
    await _init();
    final GoogleSignInAccount account;
    try {
      account = await GoogleSignIn.instance.authenticate();
    } on GoogleSignInException catch (e) {
      if (e.code == GoogleSignInExceptionCode.canceled) return null;
      rethrow;
    }
    final idToken = account.authentication.idToken;
    if (idToken == null) {
      throw StateError('Google kimlik bilgisi alınamadı');
    }
    final cred = await auth.signInWithCredential(
      GoogleAuthProvider.credential(idToken: idToken),
    );
    return cred.user;
  }

  Future<void> signOut() async {
    await auth.signOut();
    try {
      await _init();
      await GoogleSignIn.instance.signOut();
    } catch (_) {
      // Google oturumu zaten kapalıysa sorun değil.
    }
  }
}
