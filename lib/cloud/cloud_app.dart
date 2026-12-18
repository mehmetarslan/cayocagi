import 'dart:async';

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../main.dart';
import '../store.dart';
import '../widgets.dart';
import 'auth_service.dart';
import 'firestore_sync.dart';
import 'ocak_service.dart';

/// Oturumdaki kullanıcı.
class AppUser {
  const AppUser({required this.uid, required this.email, this.name});

  final String uid;
  final String email;
  final String? name;
}

/// Giriş işlemleri (testlerde sahtesi kullanılır).
abstract class AuthGateway {
  Stream<AppUser?> get changes;
  Future<void> signIn();
  Future<void> signOut();
}

class FirebaseAuthGateway implements AuthGateway {
  FirebaseAuthGateway(this._auth) : _service = AuthService(_auth);

  final FirebaseAuth _auth;
  final AuthService _service;

  @override
  Stream<AppUser?> get changes => _auth.authStateChanges().map(
    (u) => u == null || u.email == null
        ? null
        : AppUser(uid: u.uid, email: u.email!, name: u.displayName),
  );

  @override
  Future<void> signIn() => _service.signInWithGoogle();

  @override
  Future<void> signOut() => _service.signOut();
}

/// Bulut oturumu: giriş yapan kullanıcı, açık ocak ve onun verisi.
class CloudSession extends ChangeNotifier {
  CloudSession({required this.db, required this.auth, this.clock})
    : ocaks = OcakService(db) {
    _authSub = auth.changes.listen(_onUser);
  }

  factory CloudSession.firebase() => CloudSession(
    db: FirebaseFirestore.instance,
    auth: FirebaseAuthGateway(FirebaseAuth.instance),
  );

  static const _lastOcakKey = 'cloud_last_ocak';
  static const legacyImportedKey = 'cloud_legacy_imported';

  final FirebaseFirestore db;
  final AuthGateway auth;
  final OcakService ocaks;
  final DateTime Function()? clock;

  late final StreamSubscription<AppUser?> _authSub;
  StreamSubscription<OcakInfo?>? _ocakSub;

  bool authResolved = false;
  AppUser? user;
  OcakInfo? ocak;
  AppStore? store;
  bool opening = false;

  /// Kullanıcıya gösterilecek son uyarı (ör. ocaktan çıkarıldınız).
  String? notice;

  bool get isOwner =>
      ocak != null && user != null && ocak!.ownerUid == user!.uid;

  Future<void> _onUser(AppUser? u) async {
    final changed = u?.uid != user?.uid;
    user = u;
    authResolved = true;
    if (changed) _closeStore();
    notifyListeners();
    if (u != null && changed) {
      final prefs = await SharedPreferences.getInstance();
      final last = prefs.getString('${_lastOcakKey}_${u.uid}');
      if (last != null) {
        try {
          await openOcak(last);
        } catch (_) {
          // Ocak silinmiş veya erişim kalkmış olabilir: listeyi göster.
          _closeStore();
          notifyListeners();
        }
      }
    }
  }

  Future<void> signIn() => auth.signIn();

  Future<void> signOut() async {
    _closeStore();
    await auth.signOut();
  }

  Future<void> openOcak(String ocakId) async {
    final u = user;
    if (u == null) return;
    _closeStore();
    opening = true;
    notifyListeners();
    try {
      final sync = FirestoreSync(db, ocakId)
        ..onAccessLost = (_) => _lostAccess();
      final s = AppStore(clock: clock, sync: sync)
        ..actor = normalizeEmail(u.email);
      try {
        await s.load().timeout(const Duration(seconds: 20));
      } catch (_) {
        s.dispose();
        rethrow;
      }
      store = s;
      _ocakSub = ocaks.watch(ocakId).listen((info) {
        if (info == null ||
            !info.adminEmails.contains(normalizeEmail(u.email))) {
          _lostAccess();
          return;
        }
        ocak = info;
        s.setAdmins(owner: info.ownerEmail, admins: info.adminEmails);
        notifyListeners();
      }, onError: (_) => _lostAccess());
      final info = ocak = await ocaks.watch(ocakId).first;
      if (info != null) {
        s.setAdmins(owner: info.ownerEmail, admins: info.adminEmails);
      }
      unawaited(s.registerName(normalizeEmail(u.email), u.name));
      final prefs = await SharedPreferences.getInstance();
      await prefs.setString('${_lastOcakKey}_${u.uid}', ocakId);
    } finally {
      opening = false;
      notifyListeners();
    }
  }

  void _lostAccess() {
    if (store == null) return;
    notice = '"${ocak?.name ?? 'Ocak'}" ocağına erişiminiz kalmadı.';
    _closeStore();
    notifyListeners();
  }

  /// Ocak listesine döner.
  Future<void> closeOcak() async {
    _closeStore();
    final u = user;
    if (u != null) {
      final prefs = await SharedPreferences.getInstance();
      await prefs.remove('${_lastOcakKey}_${u.uid}');
    }
    notifyListeners();
  }

  void _closeStore() {
    _ocakSub?.cancel();
    _ocakSub = null;
    store?.dispose();
    store = null;
    ocak = null;
  }

  @override
  void dispose() {
    _authSub.cancel();
    _closeStore();
    super.dispose();
  }
}

class SessionScope extends InheritedNotifier<CloudSession> {
  const SessionScope({
    super.key,
    required CloudSession session,
    required super.child,
  }) : super(notifier: session);

  /// Bulutsuz modda null döner.
  static CloudSession? maybeOf(BuildContext context) =>
      context.dependOnInheritedWidgetOfExactType<SessionScope>()?.notifier;
}

/// Bulut modu uygulaması.
class CloudApp extends StatefulWidget {
  const CloudApp({super.key, required this.session});

  final CloudSession session;

  @override
  State<CloudApp> createState() => _CloudAppState();
}

class _CloudAppState extends State<CloudApp> {
  final _navKey = GlobalKey<NavigatorState>();
  AppStore? _lastStore;

  @override
  Widget build(BuildContext context) {
    return SessionScope(
      session: widget.session,
      child: ListenableBuilder(
        listenable: widget.session,
        builder: (context, _) {
          final s = widget.session;
          // Ocak değişince açık sayfaları kapat.
          if (!identical(_lastStore, s.store)) {
            _lastStore = s.store;
            WidgetsBinding.instance.addPostFrameCallback(
              (_) => _navKey.currentState?.popUntil((r) => r.isFirst),
            );
          }
          final Widget home;
          if (!s.authResolved || s.opening) {
            home = const _Loading();
          } else if (s.user == null) {
            home = const LoginScreen();
          } else if (s.store == null) {
            home = const OcakListScreen();
          } else {
            home = HomeShell(key: ValueKey(s.ocak?.id));
          }
          return buildMaterialApp(
            navigatorKey: _navKey,
            home: home,
            builder: (context, child) => s.store == null
                ? child!
                : StoreScope(store: s.store!, child: child!),
          );
        },
      ),
    );
  }
}

class _Loading extends StatelessWidget {
  const _Loading();

  @override
  Widget build(BuildContext context) =>
      const Scaffold(body: Center(child: CircularProgressIndicator()));
}

/// Google ile giriş ekranı.
class LoginScreen extends StatefulWidget {
  const LoginScreen({super.key});

  @override
  State<LoginScreen> createState() => _LoginScreenState();
}

class _LoginScreenState extends State<LoginScreen> {
  bool _busy = false;
  String? _error;

  @override
  Widget build(BuildContext context) {
    final session = SessionScope.maybeOf(context)!;
    final t = Theme.of(context).textTheme;
    return Scaffold(
      body: SafeArea(
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              ClipRRect(
                borderRadius: BorderRadius.circular(28),
                child: Image.asset(
                  'assets/icon/icon.png',
                  height: 120,
                  width: 120,
                ),
              ),
              const SizedBox(height: 24),
              Text(
                'Çay Ocağı',
                style: t.headlineMedium,
                textAlign: TextAlign.center,
              ),
              const SizedBox(height: 8),
              const Text(
                'Aylık çay paralarını birden fazla yöneticiyle, her telefondan '
                'eş zamanlı takip edin.',
                textAlign: TextAlign.center,
              ),
              const SizedBox(height: 32),
              FilledButton.icon(
                icon: _busy
                    ? const SizedBox(
                        width: 18,
                        height: 18,
                        child: CircularProgressIndicator(strokeWidth: 2),
                      )
                    : const Icon(Icons.login),
                label: const Text('Google ile giriş yap'),
                onPressed: _busy
                    ? null
                    : () async {
                        setState(() {
                          _busy = true;
                          _error = null;
                        });
                        try {
                          await session.signIn();
                        } catch (e) {
                          setState(() => _error = 'Giriş yapılamadı: $e');
                        } finally {
                          if (mounted) setState(() => _busy = false);
                        }
                      },
              ),
              if (_error != null) ...[
                const SizedBox(height: 12),
                Text(
                  _error!,
                  style: TextStyle(color: Theme.of(context).colorScheme.error),
                  textAlign: TextAlign.center,
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }
}

/// Kullanıcının yönetici olduğu ocaklar + yeni ocak kurma.
class OcakListScreen extends StatefulWidget {
  const OcakListScreen({super.key});

  @override
  State<OcakListScreen> createState() => _OcakListScreenState();
}

class _OcakListScreenState extends State<OcakListScreen> {
  Map<String, dynamic>? _legacy;
  Stream<List<OcakInfo>>? _stream;
  String? _streamEmail;

  @override
  void initState() {
    super.initState();
    _checkLegacy();
  }

  Future<void> _checkLegacy() async {
    final prefs = await SharedPreferences.getInstance();
    if (prefs.getBool(CloudSession.legacyImportedKey) ?? false) return;
    final legacy = await LocalSync.readLegacy();
    if (mounted) setState(() => _legacy = legacy);
  }

  @override
  Widget build(BuildContext context) {
    final session = SessionScope.maybeOf(context)!;
    final user = session.user!;
    if (_streamEmail != user.email) {
      _streamEmail = user.email;
      _stream = session.ocaks.myOcaks(user.email);
    }
    final notice = session.notice;
    if (notice != null) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (!mounted) return;
        showSnack(context, notice);
        session.notice = null;
      });
    }

    return Scaffold(
      appBar: AppBar(
        title: const Text('Çay ocaklarım'),
        actions: [
          IconButton(
            tooltip: 'Çıkış yap',
            icon: const Icon(Icons.logout),
            onPressed: () => session.signOut(),
          ),
        ],
      ),
      floatingActionButton: FloatingActionButton.extended(
        heroTag: 'fab-ocak',
        icon: const Icon(Icons.add_business_outlined),
        label: const Text('Yeni ocak kur'),
        onPressed: () => _create(context, session),
      ),
      body: StreamBuilder<List<OcakInfo>>(
        stream: _stream,
        builder: (context, snap) {
          if (snap.hasError) {
            return Center(child: Text('Ocaklar yüklenemedi: ${snap.error}'));
          }
          if (!snap.hasData) {
            return const Center(child: CircularProgressIndicator());
          }
          final list = snap.data!;
          return ListView(
            padding: const EdgeInsets.only(bottom: 88),
            children: [
              ListTile(
                leading: const Icon(Icons.account_circle_outlined),
                title: Text(user.name ?? user.email),
                subtitle: Text(user.email),
              ),
              if (_legacy != null)
                NoticeBanner(
                  icon: Icons.phone_android,
                  text:
                      'Bu telefonda bulut öncesinden kalan veriler var. '
                      '"Yeni ocak kur" ile bu verileri buluta aktarabilirsiniz.',
                ),
              if (list.isEmpty)
                const Padding(
                  padding: EdgeInsets.all(32),
                  child: Text(
                    'Henüz bir ocağınız yok.\n\n'
                    'Yeni bir ocak kurabilir ya da bir ocağın sahibinden sizi '
                    'bu e-posta adresiyle yönetici olarak eklemesini isteyebilirsiniz.',
                    textAlign: TextAlign.center,
                  ),
                ),
              for (final o in list)
                ListTile(
                  leading: const CircleAvatar(
                    child: Icon(Icons.emoji_food_beverage_outlined),
                  ),
                  title: Text(o.name),
                  subtitle: Text(
                    o.ownerUid == user.uid
                        ? 'Sahibi sizsiniz • ${o.adminEmails.length} yönetici'
                        : 'Sahibi: ${o.ownerEmail}',
                  ),
                  trailing: const Icon(Icons.chevron_right),
                  onTap: () => _open(context, session, o.id),
                ),
            ],
          );
        },
      ),
    );
  }

  Future<void> _open(
    BuildContext context,
    CloudSession session,
    String id,
  ) async {
    try {
      await session.openOcak(id);
    } catch (e) {
      if (context.mounted) showSnack(context, 'Ocak açılamadı: $e');
    }
  }

  Future<void> _create(BuildContext context, CloudSession session) async {
    final ctrl = TextEditingController();
    final formKey = GlobalKey<FormState>();
    var importLegacy = _legacy != null;
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setState) => AlertDialog(
          title: const Text('Yeni çay ocağı'),
          content: Form(
            key: formKey,
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                TextFormField(
                  controller: ctrl,
                  autofocus: true,
                  maxLength: 60,
                  textCapitalization: TextCapitalization.sentences,
                  decoration: const InputDecoration(
                    labelText: 'Ocak adı',
                    hintText: 'ör. 3. Kat Çay Ocağı',
                    border: OutlineInputBorder(),
                  ),
                  validator: (v) =>
                      (v ?? '').trim().isEmpty ? 'Ad girin' : null,
                ),
                if (_legacy != null)
                  CheckboxListTile(
                    contentPadding: EdgeInsets.zero,
                    value: importLegacy,
                    onChanged: (v) => setState(() => importLegacy = v ?? false),
                    title: const Text('Telefondaki verileri bu ocağa aktar'),
                  ),
              ],
            ),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(ctx, false),
              child: const Text('Vazgeç'),
            ),
            FilledButton(
              onPressed: () {
                if (formKey.currentState!.validate()) Navigator.pop(ctx, true);
              },
              child: const Text('Kur'),
            ),
          ],
        ),
      ),
    );
    if (ok != true) return;
    final user = session.user!;
    try {
      final id = await session.ocaks.createOcak(
        name: ctrl.text,
        uid: user.uid,
        email: user.email,
        initialData: importLegacy ? _legacy : null,
      );
      if (importLegacy) {
        final prefs = await SharedPreferences.getInstance();
        await prefs.setBool(CloudSession.legacyImportedKey, true);
        if (mounted) setState(() => _legacy = null);
      }
      await session.openOcak(id);
    } catch (e) {
      if (context.mounted) showSnack(context, 'Ocak kurulamadı: $e');
    }
  }
}

/// Ocağın yöneticileri: sahip ekler/çıkarır, diğerleri ayrılabilir.
class AdminsScreen extends StatelessWidget {
  const AdminsScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final session = SessionScope.maybeOf(context)!;
    final ocak = session.ocak;
    final me = normalizeEmail(session.user?.email ?? '');
    if (ocak == null) return const Scaffold(body: SizedBox());
    final owner = session.isOwner;

    return Scaffold(
      appBar: AppBar(title: const Text('Yöneticiler')),
      floatingActionButton: owner
          ? FloatingActionButton.extended(
              heroTag: 'fab-admin',
              icon: const Icon(Icons.person_add_alt_1),
              label: const Text('Yönetici ekle'),
              onPressed: () => _add(context, session, ocak),
            )
          : null,
      body: ListView(
        padding: const EdgeInsets.only(bottom: 88),
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 12, 16, 8),
            child: Text(
              owner
                  ? 'Eklediğiniz kişi bu Google hesabıyla giriş yapınca ocağı görür ve '
                        'kişi, ödeme, harcama ekleyip düzenleyebilir. Yönetici ekleme/çıkarma '
                        've ocağı silme yalnızca sahibe aittir.'
                  : 'Yönetici ekleme ve çıkarma yalnızca ocak sahibine aittir.',
            ),
          ),
          for (final e in ocak.adminEmails)
            ListTile(
              leading: Icon(
                e == ocak.ownerEmail
                    ? Icons.verified_user
                    : Icons.person_outline,
              ),
              title: Text(e),
              subtitle: Text(
                [
                  if (e == ocak.ownerEmail) 'Sahip' else 'Yönetici',
                  if (e == me) 'siz',
                ].join(' • '),
              ),
              trailing: owner && e != ocak.ownerEmail
                  ? IconButton(
                      tooltip: 'Çıkar',
                      icon: const Icon(Icons.person_remove_outlined),
                      onPressed: () async {
                        final ok = await confirm(
                          context,
                          title: 'Yöneticiyi çıkar',
                          message: '$e bu ocağa artık erişemeyecek.',
                          okText: 'Çıkar',
                          destructive: true,
                        );
                        if (!ok) return;
                        try {
                          await session.ocaks.removeAdmin(ocak, e);
                        } catch (err) {
                          if (context.mounted) showSnack(context, '$err');
                        }
                      },
                    )
                  : null,
            ),
          if (!owner)
            Padding(
              padding: const EdgeInsets.all(16),
              child: OutlinedButton.icon(
                icon: const Icon(Icons.exit_to_app),
                label: const Text('Bu ocaktan ayrıl'),
                onPressed: () async {
                  final ok = await confirm(
                    context,
                    title: 'Ocaktan ayrıl',
                    message:
                        '"${ocak.name}" ocağına erişiminiz kalkacak. Tekrar katılmak için '
                        'sahibin sizi yeniden eklemesi gerekir.',
                    okText: 'Ayrıl',
                    destructive: true,
                  );
                  if (!ok) return;
                  final o = ocak;
                  await session.closeOcak();
                  await session.ocaks.removeAdmin(o, me);
                },
              ),
            ),
        ],
      ),
    );
  }

  Future<void> _add(
    BuildContext context,
    CloudSession session,
    OcakInfo ocak,
  ) async {
    final ctrl = TextEditingController();
    final formKey = GlobalKey<FormState>();
    final email = await showDialog<String>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Yönetici ekle'),
        content: Form(
          key: formKey,
          child: TextFormField(
            controller: ctrl,
            autofocus: true,
            keyboardType: TextInputType.emailAddress,
            decoration: const InputDecoration(
              labelText: 'Google hesabının e-postası',
              border: OutlineInputBorder(),
            ),
            validator: (v) {
              final e = normalizeEmail(v ?? '');
              if (!isValidEmail(e)) return 'Geçerli bir e-posta girin';
              if (ocak.adminEmails.contains(e)) return 'Zaten yönetici';
              return null;
            },
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx),
            child: const Text('Vazgeç'),
          ),
          FilledButton(
            onPressed: () {
              if (formKey.currentState!.validate()) {
                Navigator.pop(ctx, ctrl.text);
              }
            },
            child: const Text('Ekle'),
          ),
        ],
      ),
    );
    if (email == null) return;
    try {
      await session.ocaks.addAdmin(ocak, email);
      if (context.mounted) {
        showSnack(context, '${normalizeEmail(email)} eklendi');
      }
    } catch (e) {
      if (context.mounted) showSnack(context, '$e');
    }
  }
}
