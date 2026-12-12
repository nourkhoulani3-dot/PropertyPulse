"use strict";
const { test } = require("node:test");
const assert = require("node:assert/strict");
const { changeBooking } = require("./viewings");

const slot = { startsAt: { toMillis: () => 2000 }, status: "available" };
const listing = { status: "published", sellerUid: "seller" };
const request = { action: "request", uid: "first", requestId: "one", time: 1000 };
const viewing = { buyerUid: "first", status: "requested" };
const held = { listing, viewing, slot: { ...slot, status: "held" }, owner: "one" };

test("a competing request loses, and the first buyer can retry safely", () => {
  assert.equal(changeBooking({ listing, slot }, request).slotStatus, "held");
  assert.equal(changeBooking(held, { ...request, uid: "other", requestId: "two" }).error, "already-exists");
  assert.deepEqual(changeBooking(held, request), { status: "requested", changed: false });
});

test("only the seller can confirm and cancellation releases the slot", () => {
  assert.equal(changeBooking(held, { ...request, action: "confirm" }).error, "permission-denied");
  assert.equal(changeBooking(held, { ...request, uid: "seller", action: "confirm" }).slotStatus, "booked");
  assert.equal(changeBooking(held, { ...request, action: "cancel" }).slotStatus, "available");
});

test("an expired time cannot be requested or confirmed", () => {
  assert.equal(changeBooking({ listing, slot }, { ...request, time: 2000 }).error, "failed-precondition");
  assert.equal(changeBooking(held, { ...request, time: 2000, uid: "seller", action: "confirm" }).error, "failed-precondition");
});
