import 'dart:async';
import 'dart:convert';

import 'package:cloud_firestore/cloud_firestore.dart';

import '../store.dart';

/// Bir ocağın verisini Firestore ile eşitler.
///
/// Yapı:
///   ocaks/{ocakId}                 ad, sahip, yönetici e-postaları, settings
///   ocaks/{ocakId}/people/{id}
///   ocaks/{ocakId}/payments/{personId_ay}
///   ocaks/{ocakId}/expenses/{id}
///   ocaks/{ocakId}/groups/{id}
///   ocaks/{ocakId}/handovers/{id}     yöneticiler arası para teslimi
///
/// Her değişiklikte yalnızca değişen belgeler yazılır; böylece iki yönetici
/// aynı anda farklı kayıtları düzenlerse birbirinin işini ezmez.
/// Firestore'un çevrimdışı önbelleği sayesinde internet yokken de çalışır.
class FirestoreSync implements StoreSync {
  FirestoreSync(this.db, this.ocakId);

  final FirebaseFirestore db;
  final String ocakId;

  DocumentReference<Map<String, dynamic>> get ocakRef =>
      db.collection('ocaks').doc(ocakId);

  /// Son bilinen (yazılmış veya okunmuş) durum: koleksiyon -> id -> JSON metni.
  final Map<String, Map<String, String>> _known = {};
  String? _knownSettings;
  final List<StreamSubscription<Object?>> _subs = [];

  /// Ocak silinirse veya erişim kaldırılırsa çağrılır.
  void Function(Object error)? onAccessLost;

  @override
  Future<void> attach(AppStore store) async {
    final firstLoads = <Future<void>>[];

    final settingsReady = Completer<void>();
    firstLoads.add(settingsReady.future);
    _subs.add(
      ocakRef.snapshots().listen(
        (snap) {
          final settings = snap.data()?['settings'];
          if (settings is Map<String, dynamic>) {
            store.setSettingsFromRemote(settings);
            _knownSettings = jsonEncode(store.settingsJson());
          } else if (!snap.exists && !snap.metadata.isFromCache) {
            onAccessLost?.call(StateError('Ocak bulunamadı'));
          }
          if (!settingsReady.isCompleted) settingsReady.complete();
        },
        onError: (Object e) {
          if (!settingsReady.isCompleted) settingsReady.completeError(e);
          onAccessLost?.call(e);
        },
      ),
    );

    for (final name in AppStore.collections) {
      final ready = Completer<void>();
      firstLoads.add(ready.future);
      _subs.add(
        ocakRef
            .collection(name)
            .snapshots()
            .listen(
              (snap) {
                final docs = [for (final d in snap.docs) d.data()];
                store.setCollectionFromRemote(name, docs);
                _known[name] = {
                  for (final e in store.collectionDocs(name).entries)
                    e.key: jsonEncode(e.value),
                };
                if (!ready.isCompleted) ready.complete();
              },
              // Ocağa erişim yoksa ocak belgesinin dinleyicisi zaten haber
              // verir. Burada hata, kuralları henüz yayınlanmamış yeni bir
              // koleksiyon olabilir: ocak yine de açılsın.
              onError: (Object e) {
                if (!ready.isCompleted) ready.complete();
              },
            ),
      );
    }
    await Future.wait(firstLoads);
  }

  @override
  Future<void> push(AppStore store) async {
    final ops = <void Function(WriteBatch)>[];

    for (final name in AppStore.collections) {
      final known = _known[name] ?? {};
      final current = {
        for (final e in store.collectionDocs(name).entries)
          e.key: jsonEncode(e.value),
      };
      for (final e in current.entries) {
        if (known[e.key] != e.value) {
          final ref = ocakRef.collection(name).doc(e.key);
          final data = jsonDecode(e.value) as Map<String, dynamic>;
          ops.add((b) => b.set(ref, data));
        }
      }
      for (final id in known.keys) {
        if (!current.containsKey(id)) {
          final ref = ocakRef.collection(name).doc(id);
          ops.add((b) => b.delete(ref));
        }
      }
      _known[name] = current;
    }

    final settings = jsonEncode(store.settingsJson());
    if (settings != _knownSettings) {
      final data = store.settingsJson();
      ops.add((b) => b.update(ocakRef, {'settings': data}));
      _knownSettings = settings;
    }

    // Firestore toplu yazma sınırı 500 işlem.
    for (var i = 0; i < ops.length; i += 450) {
      final batch = db.batch();
      for (final op in ops.skip(i).take(450)) {
        op(batch);
      }
      // Çevrimdışıyken commit, bağlantı gelene kadar tamamlanmaz;
      // yerel önbellek değişikliği hemen gösterdiği için beklemiyoruz.
      unawaited(batch.commit().catchError((Object e) => onAccessLost?.call(e)));
    }
  }

  @override
  void dispose() {
    for (final s in _subs) {
      s.cancel();
    }
    _subs.clear();
  }
}
