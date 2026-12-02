import 'package:cloud_firestore/cloud_firestore.dart';

import '../store.dart';

/// Bir çay ocağının özet bilgisi.
class OcakInfo {
  OcakInfo({
    required this.id,
    required this.name,
    required this.ownerUid,
    required this.ownerEmail,
    required this.adminEmails,
  });

  final String id;
  final String name;
  final String ownerUid;
  final String ownerEmail;
  final List<String> adminEmails;

  bool isOwner(String uid) => ownerUid == uid;

  factory OcakInfo.fromDoc(DocumentSnapshot<Map<String, dynamic>> d) {
    final j = d.data() ?? const {};
    return OcakInfo(
      id: d.id,
      name: (j['name'] as String?) ?? 'Çay Ocağı',
      ownerUid: (j['ownerUid'] as String?) ?? '',
      ownerEmail: (j['ownerEmail'] as String?) ?? '',
      adminEmails: ((j['adminEmails'] as List?) ?? const []).cast<String>(),
    );
  }
}

String normalizeEmail(String email) => email.trim().toLowerCase();

final _emailRe = RegExp(r'^[^@\s]+@[^@\s]+\.[^@\s]+$');
bool isValidEmail(String email) => _emailRe.hasMatch(email.trim());

/// Ocak oluşturma, listeleme ve yönetici işlemleri.
/// Yetki kontrolü sunucuda (firestore.rules) yapılır; buradaki kontroller
/// yalnızca kullanıcıya erken ve anlaşılır hata vermek içindir.
class OcakService {
  OcakService(this.db);

  final FirebaseFirestore db;

  static const maxAdmins = 20;

  CollectionReference<Map<String, dynamic>> get _ocaks =>
      db.collection('ocaks');

  /// Kullanıcının yönetici olduğu ocaklar.
  Stream<List<OcakInfo>> myOcaks(String email) => _ocaks
      .where('adminEmails', arrayContains: normalizeEmail(email))
      .snapshots()
      .map(
        (s) => s.docs.map(OcakInfo.fromDoc).toList()
          ..sort(
            (a, b) => a.name.toLowerCase().compareTo(b.name.toLowerCase()),
          ),
      );

  Stream<OcakInfo?> watch(String ocakId) => _ocaks
      .doc(ocakId)
      .snapshots()
      .map((d) => d.exists ? OcakInfo.fromDoc(d) : null);

  /// Yeni ocak kurar; kuran kişi sahip ve ilk yönetici olur.
  /// [initialData] verilirse (telefondaki eski veriler) ocağa aktarılır.
  Future<String> createOcak({
    required String name,
    required String uid,
    required String email,
    Map<String, dynamic>? initialData,
  }) async {
    final ref = _ocaks.doc();
    final me = normalizeEmail(email);
    final seed = AppStore(sync: _MemorySync());
    if (initialData != null) {
      seed.replaceAllFromJson(initialData);
      seed.afterLoad();
    }
    await ref.set({
      'name': name.trim(),
      'ownerUid': uid,
      'ownerEmail': me,
      'adminEmails': [me],
      'createdAt': FieldValue.serverTimestamp(),
      'settings': seed.settingsJson(),
    });
    if (initialData != null) {
      await _writeAll(ref, seed);
    }
    return ref.id;
  }

  Future<void> _writeAll(
    DocumentReference<Map<String, dynamic>> ref,
    AppStore store,
  ) async {
    final ops = <(String, String, Map<String, dynamic>)>[];
    for (final name in AppStore.collections) {
      for (final e in store.collectionDocs(name).entries) {
        ops.add((name, e.key, e.value));
      }
    }
    for (var i = 0; i < ops.length; i += 450) {
      final batch = db.batch();
      for (final (col, id, data) in ops.skip(i).take(450)) {
        batch.set(ref.collection(col).doc(id), data);
      }
      await batch.commit();
    }
  }

  Future<void> rename(String ocakId, String name) =>
      _ocaks.doc(ocakId).update({'name': name.trim()});

  /// Yönetici ekler (yalnızca sahip).
  Future<void> addAdmin(OcakInfo ocak, String email) async {
    final e = normalizeEmail(email);
    if (!isValidEmail(e)) throw ArgumentError('Geçerli bir e-posta girin');
    if (ocak.adminEmails.contains(e)) {
      throw ArgumentError('Bu kişi zaten yönetici');
    }
    if (ocak.adminEmails.length >= maxAdmins) {
      throw ArgumentError('En fazla $maxAdmins yönetici olabilir');
    }
    await _ocaks.doc(ocak.id).update({
      'adminEmails': FieldValue.arrayUnion([e]),
    });
  }

  /// Yöneticiyi çıkarır (sahip herkesi, diğerleri yalnızca kendini).
  Future<void> removeAdmin(OcakInfo ocak, String email) async {
    final e = normalizeEmail(email);
    if (e == ocak.ownerEmail) {
      throw ArgumentError('Ocak sahibi çıkarılamaz');
    }
    await _ocaks.doc(ocak.id).update({
      'adminEmails': FieldValue.arrayRemove([e]),
    });
  }

  /// Ocağı ve tüm verisini siler (yalnızca sahip).
  Future<void> deleteOcak(String ocakId) async {
    final ref = _ocaks.doc(ocakId);
    for (final name in AppStore.collections) {
      final docs = await ref.collection(name).get();
      for (var i = 0; i < docs.docs.length; i += 450) {
        final batch = db.batch();
        for (final d in docs.docs.skip(i).take(450)) {
          batch.delete(d.reference);
        }
        await batch.commit();
      }
    }
    await ref.delete();
  }
}

class _MemorySync implements StoreSync {
  @override
  Future<void> attach(AppStore store) async {}
  @override
  Future<void> push(AppStore store) async {}
  @override
  void dispose() {}
}
