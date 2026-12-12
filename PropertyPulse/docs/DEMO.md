# PropertyPulse Demo and Recording Plan

Record the actual app and tests using fictional accounts. The course calls for a 20–25 minute recording and both undergraduate PropertyPulse questions. The team should assign presenters based on work they actually performed.

| Time | Content |
| --- | --- |
| 0:00–2:00 | Introduce PropertyPulse, first-time homebuyers, the team, and the scope. Show the proposal wireframe and the running Buyer Home. |
| 2:00–7:30 | **PRO-U1.** Seller creates a draft, shows the incomplete publishing checklist, uploads a valid photo, and retries an interrupted upload. Publish the listing and show it from a buyer account. |
| 7:30–11:00 | **PRO-U1.** Combine ZIP 30060, price 325000–325000, Single family and Garage. Confirm the boundary match, add an excluded amenity, and show the no-result recovery. Save and compare homes. |
| 11:00–15:30 | **PRO-U1.** Run the race test as buyer A and buyer B. Show only one hold, a rejected second request, a seller confirmation, and the in-app notice. Show where the buyer can choose another time. |
| 15:30–19:30 | **PRO-U2.** Open Find homes like this one. Compare the weighted ranker with the baseline using the same fixture. Show missing square footage, the $2.2M outlier, and the fallback for missing or insufficient data. |
| 19:30–22:00 | Present each member’s owned lifecycle answer. Possible questions are UG-03 (trace a UI action) and UG-05 (explain the race test). Show actual commits or test evidence for the owned work. Identify what was tested in the emulator and any production verification still pending. |

## Record results as observed

- Run `npm --prefix functions run evaluate` to get actual output for both ranking methods. Read the reported denominator and the number of fallbacks.
- Run `flutter test` and the emulator smoke test from the README. Show the terminal output and use the app for a live walk-through.
- If testing an upload failure in the app, interrupt connectivity during the upload or choose a file that exceeds the limit. Verify that the app warns the seller, keeps the draft, and can retry.
- If the slot updates on screen before both people tap, use the concurrent smoke test to demonstrate the server-side race. The UI also handles the stale-screen conflict and shows **See other times**.

## Final submission

Add the slides and tested APK to the repository or link them from the README. Record and upload the demo with instructor access. Submit the repository URL and accessible demo video URL by December 13, 2026 at 11:59 p.m. Eastern.
