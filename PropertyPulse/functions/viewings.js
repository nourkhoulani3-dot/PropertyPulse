"use strict";

function changeBooking(state, command) {
  const { listing, slot, owner, viewing } = state;
  const { action, uid, requestId, time } = command;
  const fail = (error, message) => ({ error, message });
  if (action === "request") {
    if (listing.status !== "published" || slot.startsAt.toMillis() <= time) {
      return fail("failed-precondition", "This viewing time is no longer offered.");
    }
    if (owner === requestId && viewing?.buyerUid === uid) return { status: viewing.status, changed: false };
    if (slot.status !== "available" || owner) return fail("already-exists", "That time was just taken. See other times.");
    return { status: "requested", slotStatus: "held", changed: true };
  }
  if (!viewing) return fail("not-found", "The viewing request is no longer available.");
  const seller = listing.sellerUid === uid;
  const buyer = viewing.buyerUid === uid;
  if (!seller && !(buyer && action === "cancel")) return fail("permission-denied", "This viewing belongs to other users.");
  const status = { confirm: "confirmed", decline: "declined", cancel: "canceled" }[action];
  if (!status) return fail("invalid-argument", "Invalid booking action.");
  if (viewing.status === status) return { status, changed: false };
  if (owner !== requestId) return fail("failed-precondition", "This request no longer holds the time.");
  if (action === "confirm" && (listing.status !== "published" || slot.startsAt.toMillis() <= time)) {
    return fail("failed-precondition", "That time is no longer offered.");
  }
  if (viewing.status !== "requested" && !(viewing.status === "confirmed" && action === "cancel")) {
    return fail("failed-precondition", "That viewing cannot be changed this way.");
  }
  const release = action !== "confirm";
  return { status, release, slotStatus: release ? "available" : "booked", changed: true };
}

module.exports = { changeBooking };
