"use strict";

const { initializeApp } = require("firebase-admin/app");
const { getFirestore, FieldValue, Timestamp } = require("firebase-admin/firestore");
const { getMessaging } = require("firebase-admin/messaging");
const { onCall, HttpsError } = require("firebase-functions/v2/https");
const { onDocumentCreated } = require("firebase-functions/v2/firestore");
const { rank } = require("./rank");
const { changeBooking } = require("./viewings");

initializeApp();
const db = getFirestore();
const now = () => FieldValue.serverTimestamp();
const fail = (code, message) => { throw new HttpsError(code, message); };
// Validate incoming Cloud Function request data.
function validateRequestData(request) {
  const data = request.data;

  if (!data || typeof data !== "object" || Array.isArray(data)) {
    fail("invalid-argument", "Invalid request data.");
  }

  return data;
}
function signedIn(request) {
  if (!request.auth) fail("unauthenticated", "Please sign in to continue.");
  return request.auth.uid;
}
function id(value) {
  if (typeof value !== "string" || !/^[a-zA-Z0-9_-]{1,120}$/.test(value)) fail("invalid-argument", "Invalid identifier.");
  return value;
}
function text(value, max, required = false) {
  const output = typeof value === "string" ? value.trim() : "";
  if (output.length > max || (required && !output)) fail("invalid-argument", "Check the required fields and lengths.");
  return output;
}
function number(value, min, max) {
  if (typeof value !== "number" || !Number.isFinite(value) || value < min || value > max) {
    fail("invalid-argument", "Enter a number within the allowed range.");
  }
  return value;
}
function found(snap, message = "This item is no longer available.") {
  if (!snap.exists) fail("not-found", message);
  return snap.data();
}
async function role(uid, expected) {
  if ((await db.doc(`users/${uid}`).get()).get("role") !== expected) {
    fail("permission-denied", `This action requires a ${expected} profile.`);
  }
}
const homes = db.collection("listings");
const profiles = db.collection("users");
const slotPath = (listingId, slotId) => homes.doc(listingId).collection("slots").doc(slotId);

exports.completeProfile = onCall(async (request) => {
  validateRequestData(request);
  const uid = signedIn(request);
  const { role: selectedRole, name } = request.data;
  if (!["buyer", "seller"].includes(selectedRole)) fail("invalid-argument", "Choose buyer or seller.");
  const displayName = text(name, 80, true);
  const ref = profiles.doc(uid);
  await db.runTransaction(async (tx) => {
    const snap = await tx.get(ref);
    if (!snap.exists) tx.create(ref, { displayName, role: selectedRole, guideStep: 0, createdAt: now() });
  });
  return { ok: true };
});

exports.saveListing = onCall(async (request) => {
  validateRequestData(request);
  const uid = signedIn(request);
  await role(uid, "seller");
  const data = request.data;
  const action = data.action;
  if (!["draft", "published", "archived"].includes(action)) fail("invalid-argument", "Invalid listing action.");
  const ref = data.listingId ? homes.doc(id(data.listingId)) : homes.doc();
  await db.runTransaction(async (tx) => {
    const snap = await tx.get(ref);
    if (snap.exists && snap.get("sellerUid") !== uid) fail("permission-denied", "Only the listing owner can edit it.");
    if (action === "archived") {
      found(snap);
      tx.update(ref, { status: "archived", updatedAt: now() });
      return;
    }
    const published = action === "published";
    const address = text(data.address, 120, published);
    const city = text(data.city, 64, published);
    const zipCode = text(data.zipCode, 5, published);
    const homeType = text(data.homeType, 30, published);
    const price = number(data.price ?? 0, published ? 1 : 0, 100000000);
    const amenities = Array.isArray(data.amenities) ? [...new Set(data.amenities.slice(0, 12).map((v) => text(v, 30, true)))].sort() : [];
    const photos = Array.isArray(data.photos) ? data.photos.slice(0, 20).map((photo) => {
      const key = id(photo.key);
      const base = `listingPhotos/${uid}/${ref.id}/${key}`;
      return { full: base + "/full.jpg", thumb: base + "/thumb.jpg", key };
    }) : [];
    const lat = data.lat == null ? null : number(data.lat, -90, 90);
    const lon = data.lon == null ? null : number(data.lon, -180, 180);
    if (published && (!/^\d{5}$/.test(zipCode) || !photos.length || !["Single family", "Townhouse", "Condo", "Land"].includes(homeType))) {
      fail("invalid-argument", "Publishing requires a valid ZIP, home type, and at least one photo.");
    }
    tx.set(ref, {
      sellerUid: uid, address, city, cityKey: city.toLowerCase(), zipCode, homeType, price, amenities, photos, lat, lon,
      beds: number(data.beds ?? 0, 0, 30), baths: number(data.baths ?? 0, 0, 30),
      sqft: data.sqft == null ? null : number(data.sqft, 1, 100000),
      status: action, updatedAt: now(),
      ...(!snap.exists ? { createdAt: now() } : {}),
    }, { merge: true });
  });
  return { listingId: ref.id };
});

exports.addSlot = onCall(async (request) => {
  validateRequestData(request);
  const uid = signedIn(request);
  const listingId = id(request.data.listingId);
  const milliseconds = number(request.data.startsAt, Date.now() + 60000, Date.now() + 86400000 * 365);
  if (milliseconds % 1800000) fail("invalid-argument", "Choose a 30-minute viewing time.");
  const ref = slotPath(listingId, String(milliseconds));
  await db.runTransaction(async (tx) => {
    const [listing, slot] = await Promise.all([tx.get(homes.doc(listingId)), tx.get(ref)]);
    if (found(listing).sellerUid !== uid) fail("permission-denied", "Only the seller can add viewing times.");
    if (!slot.exists) tx.create(ref, { startsAt: Timestamp.fromMillis(milliseconds), status: "available" });
  });
  return { ok: true };
});

exports.booking = onCall(async (request) => {
  validateRequestData(request);
  const uid = signedIn(request);
  const listingId = id(request.data.listingId);
  const slotId = id(request.data.slotId);
  const action = request.data.action;
  if (!["request", "confirm", "decline", "cancel"].includes(action)) fail("invalid-argument", "Invalid booking action.");
  if (action === "request") await role(uid, "buyer");
  const viewId = action === "request" ? `${listingId}_${slotId}_${uid}` : id(request.data.requestId);
  const slotRef = slotPath(listingId, slotId);
  const reservationRef = db.doc(`slotLocks/${listingId}_${slotId}`);
  const viewRef = db.doc(`viewings/${viewId}`);
  return db.runTransaction(async (tx) => {
    const [listing, slot, lock, record] = await Promise.all([
      tx.get(homes.doc(listingId)), tx.get(slotRef), tx.get(reservationRef), tx.get(viewRef),
    ]);
    const home = found(listing);
    const time = found(slot, "That time is no longer available.");
    const viewing = record.data();
    if (viewing && (viewing.listingId !== listingId || viewing.slotId !== slotId)) fail("invalid-argument", "The viewing and slot do not match.");
    const original = { listing: home, slot: time, owner: lock.data()?.verifiedRequestId, viewing };
    const result = changeBooking(original, { action, uid, requestId: viewId, time: Date.now() });
    if (result.error) fail(result.error, result.message);
    if (!result.changed) return { status: result.status, requestId: viewId };
    tx.update(slotRef, { status: result.slotStatus });
    if (result.release) tx.delete(reservationRef);
    else tx.set(reservationRef, { verifiedRequestId: viewId });
    const details = {
      listingId, slotId, sellerUid: home.sellerUid, buyerUid: viewing?.buyerUid ?? uid,
      address: home.address, startsAt: time.startsAt, status: result.status,
      revision: (viewing?.revision ?? 0) + 1, updatedAt: now(),
    };
    tx.set(viewRef, details);
    for (const recipient of new Set([details.buyerUid, details.sellerUid])) {
      const notice = profiles.doc(recipient).collection("notifications").doc(`${viewId}_${details.revision}`);
      tx.create(notice, { viewingId: viewId, listingId, status: result.status, createdAt: now() });
    }
    return { status: result.status, requestId: viewId };
  });
});

exports.notifyViewing = onDocumentCreated("users/{uid}/notifications/{noticeId}", async (event) => {
  if (process.env.FUNCTIONS_EMULATOR) return;
  const tokens = (await profiles.doc(event.params.uid).collection("devices").limit(10).get())
    .docs.map((device) => device.get("token")).filter((v) => typeof v === "string" && v.length);
  if (tokens.length) {
    await getMessaging().sendEachForMulticast({ tokens, notification: { title: "PropertyPulse", body: "A viewing status changed." },
      data: { viewingId: event.data.get("viewingId") } });
  }
});

exports.openThread = onCall(async (request) => {
  validateRequestData(request);
  const buyerUid = signedIn(request);
  await role(buyerUid, "buyer");
  const listingId = id(request.data.listingId);
  const home = found(await homes.doc(listingId).get());
  if (home.status !== "published") fail("failed-precondition", "This listing is no longer published.");
  const sellerUid = home.sellerUid;
  if (buyerUid === sellerUid) fail("invalid-argument", "Choose another seller.");
  const ref = db.doc(`threads/${listingId}_${buyerUid}`);
  await db.runTransaction(async (tx) => {
    const [thread, blockedByBuyer, blockedBySeller] = await Promise.all([
      tx.get(ref), tx.get(profiles.doc(buyerUid).collection("blocks").doc(sellerUid)),
      tx.get(profiles.doc(sellerUid).collection("blocks").doc(buyerUid)),
    ]);
    if (blockedByBuyer.exists || blockedBySeller.exists) fail("permission-denied", "Messaging between these accounts is unavailable.");
    if (!thread.exists) tx.create(ref, { listingId, address: home.address, buyerUid, sellerUid,
      participants: [buyerUid, sellerUid], updatedAt: now() });
  });
  return { threadId: ref.id };
});

exports.sendMessage = onCall(async (request) => {
  validateRequestData(request);
  const uid = signedIn(request);
  const thread = db.doc(`threads/${id(request.data.threadId)}`);
  const message = thread.collection("messages").doc(`${uid}_${id(request.data.clientId)}`);
  const body = text(request.data.body, 1000, true);
  await db.runTransaction(async (tx) => {
    const target = found(await tx.get(thread));
    if (!target.participants.includes(uid)) fail("permission-denied", "This thread is private.");
    const peer = target.participants.find((person) => person !== uid);
    const [ownBlock, peerBlock, prior] = await Promise.all([
      tx.get(profiles.doc(uid).collection("blocks").doc(peer)), tx.get(profiles.doc(peer).collection("blocks").doc(uid)),
      tx.get(message),
    ]);
    if (prior.exists) return;
    if (ownBlock.exists || peerBlock.exists) fail("permission-denied", "Messaging between these accounts is unavailable.");
    tx.create(message, { senderUid: uid, body, sentAt: now() });
    tx.update(thread, { updatedAt: now(), lastSenderUid: uid, lastMessageAt: now() });
  });
  return { ok: true };
});

exports.similarHomes = onCall(async (request) => {
  validateRequestData(request);
  signedIn(request);
  const snap = await homes.doc(id(request.data.listingId)).get();
  const reference = { ...found(snap), id: snap.id };
  if (reference.status !== "published") fail("not-found", "This listing is no longer published.");
  const filters = request.data.filters ?? {};
  const minPrice = filters.minPrice == null ? null : number(filters.minPrice, 0, 100000000);
  const maxPrice = filters.maxPrice == null ? null : number(filters.maxPrice, 0, 100000000);
  if (minPrice !== null && maxPrice !== null && minPrice > maxPrice) fail("invalid-argument", "Minimum price exceeds maximum price.");
  const location = text(filters.location, 64).toLowerCase();
  const homeType = text(filters.homeType, 30);
  const amenity = text(filters.amenity, 30);
  let query = homes.where("status", "==", "published");
  if (location) query = query.where(/^\d{5}$/.test(location) ? "zipCode" : "cityKey", "==", location);
  if (homeType) query = query.where("homeType", "==", homeType);
  if (amenity) query = query.where("amenities", "array-contains", amenity);
  if (minPrice !== null) query = query.where("price", ">=", minPrice);
  if (maxPrice !== null) query = query.where("price", "<=", maxPrice);
  const candidates = (await query.orderBy("price").limit(120).get()).docs.map((doc) => ({ ...doc.data(), id: doc.id }));
  return rank(reference, candidates);
});
