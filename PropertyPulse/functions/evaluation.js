"use strict";
const { rank } = require("./rank");
const base = { status: "published", price: 325000, lat: 33.95, lon: -84.55,
  homeType: "Single family", beds: 3, baths: 2, sqft: 1600, amenities: ["Garage"] };
const home = (id, fields) => ({ ...base, id, ...fields });
const reference = home("reference", {});
const candidates = [
  home("oak", { price: 333000, lat: 33.96 }),
  home("elm", { price: 342000, lon: -84.57 }),
  home("birch", { price: 335000, lat: 33.935, sqft: null }),
  home("studio", { homeType: "Condo", beds: 1, baths: 1, sqft: 650 }),
  home("lot", { homeType: "Land", beds: 0, baths: 0, sqft: null }),
  home("estate", { price: 2200000, beds: 7, baths: 7, sqft: 6200 }),
  home("draft", { status: "draft" }),
];
const relevant = new Set(["oak", "elm", "birch"]);
const cases = [
  { name: "typical", reference, candidates: candidates.filter((row) => row.id !== "estate") },
  { name: "outlier present", reference, candidates },
  { name: "reference missing price", reference: { ...reference, price: null }, candidates },
  { name: "insufficient candidates", reference, candidates: candidates.slice(0, 2) },
];
function evaluate() {
  return cases.map((entry) => {
    const outcome = (baseline) => {
      const result = rank(entry.reference, entry.candidates, baseline);
      const ids = result.items.map((item) => item.id);
      return { ids, precisionAt3: result.fallback ? null : ids.filter((id) => relevant.has(id)).length / 3, fallback: result.fallback };
    };
    return { scenario: entry.name, featured: outcome(false), baseline: outcome(true) };
  });
}
if (require.main === module) {
  const results = evaluate();
  console.log(JSON.stringify({ cases: results, means: Object.fromEntries(["featured", "baseline"].map((key) => {
    const scores = results.map((row) => row[key].precisionAt3).filter((score) => score !== null);
    return [key, scores.reduce((a, b) => a + b, 0) / scores.length];
  })) }, null, 2));
}
module.exports = { evaluate };
