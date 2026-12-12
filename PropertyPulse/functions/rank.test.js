"use strict";
const test = require("node:test");
const assert = require("node:assert/strict");
const { evaluate } = require("./evaluation");

test("similarity ranker covers typical homes, missing optional data and price outliers", () => {
  for (const result of evaluate().slice(0, 2)) {
    assert.equal(result.featured.precisionAt3, 1);
    assert.ok(result.featured.ids.includes("birch"));
    assert.ok(!result.featured.ids.includes("estate"));
    assert.ok(result.baseline.precisionAt3 < result.featured.precisionAt3);
  }
});
test("both rankers fall back when required data or candidate coverage is missing", () => {
  for (const result of evaluate().slice(2)) {
    assert.ok(result.featured.fallback);
    assert.ok(result.baseline.fallback);
  }
});
