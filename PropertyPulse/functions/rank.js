"use strict";

const hasNumber = (value) => typeof value === "number" && Number.isFinite(value);
const validPrice = (value) => hasNumber(value) && value > 0;
const validPoint = (p) => hasNumber(p?.lat) && Math.abs(p.lat) <= 90
  && hasNumber(p?.lon) && Math.abs(p.lon) <= 180;
const clamp = (n) => Math.max(0, Math.min(1, n));

function distanceKm(a, b) {
  const rad = Math.PI / 180;
  const h = Math.sin((b.lat - a.lat) * rad / 2) ** 2
    + Math.cos(a.lat * rad) * Math.cos(b.lat * rad) * Math.sin((b.lon - a.lon) * rad / 2) ** 2;
  return 12742 * Math.asin(Math.sqrt(clamp(h)));
}

function rank(reference, candidates, baseline = false) {
  if (!validPrice(reference?.price) || !validPoint(reference)) {
    return { items: [], fallback: "This listing is missing reliable price or location data." };
  }

  const items = candidates.filter((home) => home.id !== reference.id && home.status === "published"
    && validPrice(home.price) && validPoint(home)).map((home) => {
    const distance = distanceKm(reference, home);
    const priceGap = Math.abs(home.price - reference.price) / reference.price;
    const scores = [[3, clamp(1 - priceGap / .45)], [2, clamp(1 - distance / 30)]];
    const reasons = [];
    if (!baseline) {
      if (reference.homeType && home.homeType) {
        const same = reference.homeType === home.homeType;
        scores.push([3, Number(same)]);
        if (same) reasons.push("Same home type");
      }
      for (const [key, maxDifference] of [["beds", 3], ["baths", 3]]) {
        if (hasNumber(reference[key]) && hasNumber(home[key])) {
          const difference = Math.abs(reference[key] - home[key]);
          scores.push([1, clamp(1 - difference / maxDifference)]);
          if (!difference && key === "beds") reasons.push("Same bedroom count");
        }
      }
      if (hasNumber(reference.sqft) && reference.sqft > 0 && hasNumber(home.sqft) && home.sqft > 0) {
        scores.push([1, clamp(1 - Math.abs(reference.sqft - home.sqft) / reference.sqft)]);
      }
      if (reference.amenities?.length && home.amenities?.length) {
        const overlap = reference.amenities.filter((item) => home.amenities.includes(item)).length;
        const union = new Set([...reference.amenities, ...home.amenities]).size;
        scores.push([1, overlap / union]);
      }
    }
    if (priceGap <= .15) reasons.push("Similar asking price");
    if (distance <= 10) reasons.push("Within 10 km");
    const score = scores.reduce((sum, [weight, value]) => sum + weight * value, 0)
      / scores.reduce((sum, [weight]) => sum + weight, 0);
    return { id: home.id, score, reasons: reasons.slice(0, 3) };
  }).sort((a, b) => b.score - a.score || a.id.localeCompare(b.id));
  return items.length < 3
    ? { items: [], fallback: "There are fewer than three comparable listings. Try the regular search filters." }
    : { items: items.slice(0, 3), fallback: null };
}

module.exports = { rank };
