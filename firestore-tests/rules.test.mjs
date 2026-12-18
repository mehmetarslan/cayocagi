// Güvenlik kuralları testleri: Firestore emülatörüne karşı çalışır.
// Çalıştırma: cd firestore-tests && npm ci && npm test
import { readFileSync } from 'node:fs';
import { after, before, beforeEach, describe, test } from 'node:test';
import {
  assertFails,
  assertSucceeds,
  initializeTestEnvironment,
} from '@firebase/rules-unit-testing';
import {
  arrayRemove,
  arrayUnion,
  collection,
  deleteDoc,
  doc,
  getDoc,
  getDocs,
  query,
  serverTimestamp,
  setDoc,
  updateDoc,
  where,
} from 'firebase/firestore';

let env;
const OCAK = 'ocak1';

const users = {
  owner: { uid: 'u-owner', email: 'sahip@example.com' },
  admin: { uid: 'u-admin', email: 'yonetici@example.com' },
  stranger: { uid: 'u-stranger', email: 'yabanci@example.com' },
  unverified: { uid: 'u-unv', email: 'yonetici@example.com', verified: false },
};

function db(who) {
  if (!who) return env.unauthenticatedContext().firestore();
  const u = users[who];
  return env
    .authenticatedContext(u.uid, {
      email: u.email,
      email_verified: u.verified ?? true,
    })
    .firestore();
}

const baseOcak = () => ({
  name: 'Yazılım Çay Ocağı',
  ownerUid: users.owner.uid,
  ownerEmail: users.owner.email,
  adminEmails: [users.owner.email, users.admin.email],
  settings: { dueDay: 10 },
});

before(async () => {
  env = await initializeTestEnvironment({
    projectId: 'demo-cayocagi',
    firestore: { rules: readFileSync('../firestore.rules', 'utf8') },
  });
});

after(async () => env?.cleanup());

beforeEach(async () => {
  await env.clearFirestore();
  await env.withSecurityRulesDisabled(async (ctx) => {
    const f = ctx.firestore();
    await setDoc(doc(f, 'ocaks', OCAK), baseOcak());
    await setDoc(doc(f, 'ocaks', OCAK, 'people', 'p1'), { id: 'p1', name: 'Ali' });
  });
});

describe('ocak oluşturma', () => {
  test('giriş yapmış kullanıcı kendi ocağını kurabilir', async () => {
    await assertSucceeds(
      setDoc(doc(db('stranger'), 'ocaks', 'yeni'), {
        name: 'Benim Ocağım',
        ownerUid: users.stranger.uid,
        ownerEmail: users.stranger.email,
        adminEmails: [users.stranger.email],
        createdAt: serverTimestamp(),
        settings: {},
      }),
    );
  });

  test('girişsiz kullanıcı ocak kuramaz', async () => {
    await assertFails(
      setDoc(doc(db(null), 'ocaks', 'yeni'), { ...baseOcak() }),
    );
  });

  test('başkası adına (sahip uid sahte) ocak kurulamaz', async () => {
    await assertFails(
      setDoc(doc(db('stranger'), 'ocaks', 'yeni'), {
        ...baseOcak(),
        adminEmails: [users.owner.email],
      }),
    );
  });

  test('kurarken başkalarını yönetici listesine sokamaz', async () => {
    await assertFails(
      setDoc(doc(db('stranger'), 'ocaks', 'yeni'), {
        name: 'X',
        ownerUid: users.stranger.uid,
        ownerEmail: users.stranger.email,
        adminEmails: [users.stranger.email, users.admin.email],
        settings: {},
      }),
    );
  });

  test('e-postası doğrulanmamış hesap kuramaz', async () => {
    await assertFails(
      setDoc(doc(db('unverified'), 'ocaks', 'yeni'), {
        name: 'X',
        ownerUid: users.unverified.uid,
        ownerEmail: users.unverified.email,
        adminEmails: [users.unverified.email],
        settings: {},
      }),
    );
  });

  test('beklenmeyen alan eklenemez', async () => {
    await assertFails(
      setDoc(doc(db('stranger'), 'ocaks', 'yeni'), {
        name: 'X',
        ownerUid: users.stranger.uid,
        ownerEmail: users.stranger.email,
        adminEmails: [users.stranger.email],
        settings: {},
        isAdmin: true,
      }),
    );
  });
});

describe('okuma', () => {
  test('yöneticiler ocağı ve verisini okur', async () => {
    await assertSucceeds(getDoc(doc(db('owner'), 'ocaks', OCAK)));
    await assertSucceeds(getDoc(doc(db('admin'), 'ocaks', OCAK)));
    await assertSucceeds(getDocs(collection(db('admin'), 'ocaks', OCAK, 'people')));
  });

  test('yabancı ocağı ve verisini okuyamaz', async () => {
    await assertFails(getDoc(doc(db('stranger'), 'ocaks', OCAK)));
    await assertFails(getDocs(collection(db('stranger'), 'ocaks', OCAK, 'people')));
    await assertFails(getDoc(doc(db('stranger'), 'ocaks', OCAK, 'people', 'p1')));
  });

  test('girişsiz ve doğrulanmamış hesap okuyamaz', async () => {
    await assertFails(getDoc(doc(db(null), 'ocaks', OCAK)));
    await assertFails(getDoc(doc(db('unverified'), 'ocaks', OCAK)));
  });

  test('ocak listesi sorgusu yalnızca kendi e-postasıyla yapılabilir', async () => {
    const mine = query(
      collection(db('admin'), 'ocaks'),
      where('adminEmails', 'array-contains', users.admin.email),
    );
    await assertSucceeds(getDocs(mine));
    const others = query(
      collection(db('stranger'), 'ocaks'),
      where('adminEmails', 'array-contains', users.owner.email),
    );
    await assertFails(getDocs(others));
    await assertFails(getDocs(collection(db('stranger'), 'ocaks')));
  });
});

describe('veri yazma', () => {
  test('yönetici kişi/ödeme/harcama/grup yazar ve siler', async () => {
    const f = db('admin');
    await assertSucceeds(setDoc(doc(f, 'ocaks', OCAK, 'people', 'p2'), { id: 'p2', name: 'Veli' }));
    await assertSucceeds(setDoc(doc(f, 'ocaks', OCAK, 'payments', 'p2_2026-12'), { amount: 300 }));
    await assertSucceeds(setDoc(doc(f, 'ocaks', OCAK, 'expenses', 'e1'), { amount: 100 }));
    await assertSucceeds(setDoc(doc(f, 'ocaks', OCAK, 'groups', 'g1'), { name: 'Analistler' }));
    await assertSucceeds(deleteDoc(doc(f, 'ocaks', OCAK, 'people', 'p2')));
  });

  test('yönetici para teslimi kaydeder, yabancı kaydedemez', async () => {
    const h = { id: 'h1', from: 'a@x.com', to: 'b@x.com', amount: 500 };
    await assertSucceeds(setDoc(doc(db('admin'), 'ocaks', OCAK, 'handovers', 'h1'), h));
    await assertFails(setDoc(doc(db('stranger'), 'ocaks', OCAK, 'handovers', 'h2'), h));
    await assertFails(getDoc(doc(db('stranger'), 'ocaks', OCAK, 'handovers', 'h1')));
  });

  test('yabancı veri yazamaz/silemez', async () => {
    const f = db('stranger');
    await assertFails(setDoc(doc(f, 'ocaks', OCAK, 'people', 'p9'), { name: 'Hacker' }));
    await assertFails(updateDoc(doc(f, 'ocaks', OCAK, 'people', 'p1'), { name: 'X' }));
    await assertFails(deleteDoc(doc(f, 'ocaks', OCAK, 'people', 'p1')));
  });

  test('bilinmeyen koleksiyona yazılamaz', async () => {
    await assertFails(setDoc(doc(db('admin'), 'ocaks', OCAK, 'gizli', 'x'), { a: 1 }));
    await assertFails(setDoc(doc(db('admin'), 'baska', 'x'), { a: 1 }));
  });
});

describe('yönetici listesi', () => {
  test('sahip yönetici ekler ve çıkarır', async () => {
    const ref = doc(db('owner'), 'ocaks', OCAK);
    await assertSucceeds(updateDoc(ref, { adminEmails: arrayUnion('yeni@example.com') }));
    await assertSucceeds(updateDoc(ref, { adminEmails: arrayRemove(users.admin.email) }));
  });

  test('sahip kendini listeden çıkaramaz', async () => {
    await assertFails(
      updateDoc(doc(db('owner'), 'ocaks', OCAK), { adminEmails: arrayRemove(users.owner.email) }),
    );
  });

  test('yönetici başkasını ekleyemez/çıkaramaz', async () => {
    const ref = doc(db('admin'), 'ocaks', OCAK);
    await assertFails(updateDoc(ref, { adminEmails: arrayUnion('arkadas@example.com') }));
    await assertFails(updateDoc(ref, { adminEmails: arrayRemove(users.owner.email) }));
  });

  test('yönetici kendini çıkarabilir (ocaktan ayrılma)', async () => {
    await assertSucceeds(
      updateDoc(doc(db('admin'), 'ocaks', OCAK), { adminEmails: arrayRemove(users.admin.email) }),
    );
    await assertFails(getDoc(doc(db('admin'), 'ocaks', OCAK)));
  });

  test('yabancı kendini listeye ekleyemez', async () => {
    await assertFails(
      updateDoc(doc(db('stranger'), 'ocaks', OCAK), { adminEmails: arrayUnion(users.stranger.email) }),
    );
  });

  test('sahiplik ele geçirilemez', async () => {
    const ref = doc(db('admin'), 'ocaks', OCAK);
    await assertFails(updateDoc(ref, { ownerUid: users.admin.uid }));
    await assertFails(updateDoc(ref, { ownerEmail: users.admin.email }));
    await assertFails(updateDoc(doc(db('owner'), 'ocaks', OCAK), { ownerUid: users.admin.uid }));
  });

  test('yönetici ad ve ayarları değiştirebilir', async () => {
    await assertSucceeds(
      updateDoc(doc(db('admin'), 'ocaks', OCAK), { name: 'Yeni ad', settings: { dueDay: 5 } }),
    );
  });
});

describe('ocak silme', () => {
  test('yalnızca sahip silebilir', async () => {
    await assertFails(deleteDoc(doc(db('admin'), 'ocaks', OCAK)));
    await assertFails(deleteDoc(doc(db('stranger'), 'ocaks', OCAK)));
    await assertSucceeds(deleteDoc(doc(db('owner'), 'ocaks', OCAK)));
  });
});
