# PropertyPulse Architecture

The Flutter dashboard selects buyer or seller navigation from an authenticated profile. The app subscribes to Firestore for search results, saved homes, chat, and viewing status. Future and stream widgets show pending, empty, and error states. Listing media lives in Firebase Storage.

| Data | Ownership and access |
| --- | --- |
| `users/{uid}`, and `saved`, `blocks`, `devices`, `notifications` subcollections | Profile and private subcollections are visible to the owner. The server sets the account type. The client may update only permitted settings such as guide progress. |
| `listings/{id}`, `slots/{id}` | Signed-in buyers can read published listings and available status. Listings and times are authored by validated callables. Sellers can read their own drafts. |
| `slotLocks/{id}` and `viewings/{id}` | The lock is server-only. A viewing is visible to its buyer and seller. The callable updates the availability, private lock, request, and event notifications in one transaction. |
| `threads/{id}` with `messages` and `readState` | Participants alone can read. A callable validates membership and checks blocks in both directions before creating a message. Read receipts are participant-owned timestamps. |
| `listingPhotos/{uid}/{listingId}/{photoId}` | Seller-only writes after draft creation. MIME and byte limits are enforced by Storage rules. The app fetches thumbnails and loads the larger image when selected. |

Search combines published status, optional exact normalized city or ZIP, inclusive price bounds, home type and one amenity. The supported combinations have composite indexes in `firestore.indexes.json`. Load More increases the read limit on the current query. An empty result suggests dropping one restriction at the buyer’s discretion.

The viewing lock and public availability are separate documents so a buyer never sees another buyer’s user ID or request ID. Transaction contention is resolved against the same slot and lock documents. A request holds a half-hour slot until confirmed, declined, canceled, or no longer offered. This version has no automatic hold expiry before the viewing time, so sellers should decline requests they cannot honor. The in-app calendar is the authoritative calendar.

Similar Homes uses listing attributes only. Both rankers use the same eligibility rules. Relative price gaps and distance are capped when scoring outliers. The featured scorer can also use home type, bedrooms, bathrooms, square footage and amenities. Optional missing fields are omitted, and scores are normalized by remaining weights. The app explains a fallback when there are fewer than three candidates or the reference lacks required price/location.
