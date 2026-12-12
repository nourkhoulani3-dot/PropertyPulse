"use strict";

const { test } = require("node:test");
const assert = require("node:assert/strict");
const functions = require("./index");

test("callable functions reject invalid request data", async () => {
  const names = [
    "completeProfile",
    "saveListing",
    "addSlot",
    "booking",
    "openThread",
    "sendMessage",
    "similarHomes"
  ];

  for (const name of names) {
    for (const data of [null, undefined, [], "invalid", 123]) {
      await assert.rejects(
        async () => functions[name].run({
          data,
          auth: { uid: "test-user" }
        }),
        { code: "invalid-argument" }
      );
    }
  }
});
