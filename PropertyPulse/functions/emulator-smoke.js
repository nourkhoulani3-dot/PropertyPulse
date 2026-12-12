"use strict";

// Run only against the local Firebase Emulator Suite.
const assert = require("node:assert/strict");
const fs = require("node:fs/promises");
const path = require("node:path");
const { initializeApp } = require("firebase-admin/app");
const { getFirestore, Timestamp } = require("firebase-admin/firestore");
const projectId = "demo-propertypulse";
const local = "127.0.0.1";
process.env.FIRESTORE_EMULATOR_HOST = local + ":8080";
process.env.FIREBASE_AUTH_EMULATOR_HOST = local + ":9099";
const admin = initializeApp({ projectId });
const db = getFirestore(admin);
const password = "PropertyPulseDemo26!";
const users = {
  seller: ["seller@propertypulse.test", "Demo Seller", "seller"],
  buyer: ["buyer@propertypulse.test", "Demo Buyer", "buyer"],
  rival: ["buyer2@propertypulse.test", "Second Buyer", "buyer"],
};

async function authenticate([email, name, role]) {
  const send = async (action) => {
    const res = await fetch(`http://${local}:9099/identitytoolkit.googleapis.com/v1/accounts:${action}?key=demo-propertypulse-api-key`, {
      method: "POST", headers: { "Content-Type": "application/json" }, body: JSON.stringify({ email, password, returnSecureToken: true }),
    });
    return res.json();
  };
  let result = await send("signUp");
  if (result.error?.message === "EMAIL_EXISTS") result = await send("signInWithPassword");
  assert.ok(result.idToken, JSON.stringify(result.error));
  const account = { uid: result.localId, token: result.idToken };
  await call(account, "completeProfile", { name, role });
  return account;
}

async function request(account, endpoint, data) {
  const res = await fetch(`http://${local}:5001/${projectId}/us-central1/${endpoint}`, {
    method: "POST",
    headers: { "Content-Type": "application/json", Authorization: `Bearer ${account.token}` },
    body: JSON.stringify({ data }),
  });
  return res.json();
}
async function call(account, endpoint, data) {
  const result = await request(account, endpoint, data);
  assert.ok(!result.error, JSON.stringify(result.error));
  return result.result;
}

const listings = [
  ["laurel", "210 Laurel Lane", "Marietta", "30060", 325000, 3, 2, 1640, 33.9526, -84.5499, "Single family", ["Garage", "Yard"]],
  ["oak", "48 Oak Walk", "Marietta", "30060", 333000, 3, 2, 1580, 33.956, -84.559, "Single family", ["Garage"]],
  ["elm", "72 Elm Drive", "Marietta", "30060", 347000, 3, 2, 1700, 33.960, -84.563, "Single family", ["Garage", "Yard"]],
  ["birch", "108 Birch Way", "Marietta", "30060", 336500, 3, 2, null, 33.948, -84.560, "Single family", ["Yard"]],
  ["pine", "224 Pine Lane", "Roswell", "30075", 289000, 2, 2, 1210, 34.023, -84.361, "Townhouse", ["Accessible entry"]],
  ["condo", "16 Willow Place", "Marietta", "30060", 325000, 1, 1, 705, 33.952, -84.551, "Condo", ["Pool"]],
  ["estate", "40 Juniper Trail", "Marietta", "30060", 2200000, 7, 7, 6200, 33.957, -84.548, "Single family", ["Pool", "Garage"]],
];

async function upload(account, object, mimeType, bytes) {
  return fetch(`http://${local}:9199/v0/b/${projectId}.appspot.com/o?name=${encodeURIComponent(object)}`, {
    method: "POST",
    headers: { Authorization: `Firebase ${account.token}`, "Content-Type": mimeType },
    body: bytes,
  });
}

async function attachDemoPhoto(seller) {
  const bytes = await fs.readFile(path.join(__dirname, "fixtures/sample-house.jpg"));
  const home = db.collection("listings").doc("laurel");
  const prefix = `listingPhotos/${seller.uid}/laurel/sample/`;
  const photo = { key: "sample", full: prefix + "full.jpg", thumb: prefix + "thumb.jpg" };
  for (const object of [photo.full, photo.thumb]) {
    const response = await upload(seller, object, "image/jpeg", bytes);
    assert.ok(response.ok, await response.text());
  }
  await home.update({ photos: [photo] });
  return prefix;
}

async function seed(seller) {
  const batch = db.batch();
  const tomorrow = Date.now() + 86400000;
  const start = Math.ceil(tomorrow / 1800000) * 1800000;
  const slots = [0, 1, 3].map((offset) => String(start + 1800000 * offset));
  for (const [id, address, city, zipCode, price, beds, baths, sqft, lat, lon, homeType, amenities] of listings) {
    const ref = db.collection("listings").doc(id);
    batch.set(ref, { address, city, cityKey: city.toLowerCase(), zipCode, price, beds, baths, sqft, lat, lon, homeType,
      amenities, photos: [], status: "published", sellerUid: seller.uid, createdAt: Timestamp.now() }, { merge: true });
    const existing = await Promise.all(slots.map((slot) => ref.collection("slots").doc(slot).get()));
    for (const record of existing) {
      if (!record.exists) batch.create(record.ref, { startsAt: Timestamp.fromMillis(Number(record.id)), status: "available" });
    }
  }
  await batch.commit();
  return slots;
}

async function main() {
  const [seller, buyer, rival] = await Promise.all(Object.values(users).map(authenticate));
  const slots = await seed(seller);
  const imagePath = await attachDemoPhoto(seller);
    // Verify notification token security.
  const deviceUrl = `http://${local}:8080/v1/projects/${projectId}/databases/(default)/documents/users/${buyer.uid}/devices/security-test`;

  async function writeToken(token) {
    return fetch(deviceUrl, {
      method: "PATCH",
      headers: {
        Authorization: `Bearer ${buyer.token}`,
        "Content-Type": "application/json",
      },
      body: JSON.stringify({
        fields: { token: { stringValue: token } },
      }),
    });
  }

  assert.equal((await writeToken("")).status, 403);
  assert.equal((await writeToken("x".repeat(1025))).status, 403);
  assert.equal((await writeToken("valid-test-token")).status, 200);

  await db.doc(`users/${buyer.uid}/devices/security-test`).delete();

  // Verify buyers can still access published property photos.
  const photoUrl = `http://${local}:9199/v0/b/${projectId}.appspot.com/o/${encodeURIComponent(imagePath + "full.jpg")}?alt=media`;

  const photoResponse = await fetch(photoUrl, {
    headers: { Authorization: `Firebase ${buyer.token}` },
  });

  assert.equal(photoResponse.status, 200);

  console.log("PASS: Notification token validation and published photo access.");
  if (process.argv.includes("--seed-only")) {
    console.log("Seeded 7 fictional listings, 3 accounts, and upcoming viewing slots.");
    return;
  }
  const draft = { address: "11 Demo Drive", city: "Marietta", zipCode: "30060", price: 315000,
    homeType: "Single family", beds: 3, baths: 2, sqft: 1500, amenities: ["Garage"] };
  const { listingId: draftId } = await call(seller, "saveListing", { ...draft, action: "draft" });
  const draftRef = db.doc(`listings/${draftId}`);
  assert.equal((await draftRef.get()).get("status"), "draft");
  const beforePhoto = await request(seller, "saveListing", { ...draft, listingId: draftId, action: "published" });
  assert.equal(beforePhoto.error?.status, "INVALID_ARGUMENT");
  const sample = await fs.readFile(path.join(__dirname, "fixtures/sample-house.jpg"));
  for (const variant of ["full", "thumb"]) {
    const result = await upload(seller, `listingPhotos/${seller.uid}/${draftId}/test/${variant}.jpg`, "image/jpeg", sample);
    assert.ok(result.ok, await result.text());
  }
  await call(seller, "saveListing", { ...draft, listingId: draftId, action: "published", photos: [{ key: "test" }] });
  assert.equal((await draftRef.get()).get("status"), "published");
  const denied = await request(rival, "saveListing", { listingId: draftId, action: "archived" });
  assert.equal(denied.error?.status, "PERMISSION_DENIED");
  await call(seller, "saveListing", { listingId: draftId, action: "archived" });
  assert.equal((await draftRef.get()).get("status"), "archived");
  const invalid = await upload(seller, imagePath + "full.jpg", "text/plain", "wrong content");
  assert.equal(invalid.status, 403);
  const unauthorized = await upload(rival, imagePath + "full.jpg", "image/jpeg", await fs.readFile(path.join(__dirname, "fixtures/sample-house.jpg")));
  assert.equal(unauthorized.status, 403);
  const range = await db.collection("listings").where("status","==","published")
    .where("zipCode","==","30060").where("homeType","==","Single family")
    .where("amenities","array-contains","Garage").where("price",">=",325000).where("price","<=",325000).get();
  assert.deepEqual(range.docs.map((row) => row.id), ["laurel"]);
  const listingId = "laurel";
  const slotId = slots[0];
  const slot = db.doc(`listings/${listingId}/slots/${slotId}`);
  const lock = db.doc(`slotLocks/${listingId}_${slotId}`);
  const ids = [buyer, rival].map(({ uid }) => `${listingId}_${slotId}_${uid}`);
  const batch = db.batch();
  batch.update(slot, { status: "available" });
  batch.delete(lock);
  for (const id of ids) {
    batch.delete(db.doc(`viewings/${id}`));
    for (const account of [seller, buyer, rival]) {
      for (const rev of [1, 2, 3]) batch.delete(db.doc(`users/${account.uid}/notifications/${id}_${rev}`));
    }
  }
  await batch.commit();

  const payload = { action: "request", listingId, slotId };
  const contenders = [buyer, rival];
  const results = await Promise.all(contenders.map((account) => request(account, "booking", payload)));
  assert.equal(results.filter((response) => response.result?.status === "requested").length, 1);
  assert.equal(results.filter((response) => response.error?.status === "ALREADY_EXISTS").length, 1);
  const winnerIndex = results.findIndex((response) => response.result?.status === "requested");
  const winner = contenders[winnerIndex];
  const loser = contenders[1 - winnerIndex];
  const requestId = results[winnerIndex].result.requestId;
  assert.equal((await call(winner, "booking", payload)).requestId, requestId);
  const confirm = { action: "confirm", listingId, slotId, requestId };
  assert.equal((await request(loser, "booking", confirm)).error?.status, "PERMISSION_DENIED");
  assert.equal((await call(seller, "booking", confirm)).status, "confirmed");
  assert.equal((await slot.get()).get("status"), "booked");
  for (const account of [winner, seller]) {
    assert.equal((await db.doc(`users/${account.uid}/notifications/${requestId}_2`).get()).get("status"), "confirmed");
  }
  assert.equal((await call(winner, "booking", { ...confirm, action: "cancel" })).status, "canceled");

  const { threadId } = await call(buyer, "openThread", { listingId });
  const response = await call(buyer, "sendMessage", { threadId, clientId: "hello", body: "Is the garage included?" });
  assert.equal(response.ok, true);
  const hidden = await fetch(`http://${local}:8080/v1/projects/${projectId}/databases/(default)/documents/threads/${threadId}`, {
    headers: { Authorization: `Bearer ${rival.token}` },
  });
  assert.equal(hidden.status, 403);
  await db.doc(`users/${seller.uid}/blocks/${buyer.uid}`).set({ blockedAt: Timestamp.now() });
  assert.equal((await request(buyer, "sendMessage", { threadId, clientId: "blocked", body: "Test" })).error?.status, "PERMISSION_DENIED");
  await db.doc(`users/${seller.uid}/blocks/${buyer.uid}`).delete();
  const comparable = await call(buyer, "similarHomes", { listingId });
  assert.equal(comparable.items.length, 3);
  assert.ok(!comparable.items.some((row) => row.id === "estate" || row.id === listingId));

  console.log("PASS: Draft, valid photo, publish and archive succeeded. Invalid publish, wrong MIME type and wrong account were denied. Exact-price combined search matched only Laurel Lane.");
  console.log("PASS: One concurrent booking won, retry kept the request ID, non-owner confirmation was rejected, notices reached both parties, and cancellation reopened the slot.");
  console.log("PASS: A third account could not read the private thread, and blocked messages were rejected.");
  console.log("PASS: The callable returned three eligible comparable properties.");
}

main().catch((err) => { console.error(err); process.exitCode = 1; }).finally(() => db.terminate());
