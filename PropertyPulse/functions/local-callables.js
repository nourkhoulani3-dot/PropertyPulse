"use strict";

// Local HTTP transport for environments where the Functions Emulator cannot open Unix sockets.
// Firebase's onCall wrapper still validates request shape and uses Auth Emulator tokens.
const http = require("node:http");
const express = require("express");

const projectId = "demo-propertypulse";
const auth = process.env.FIREBASE_AUTH_EMULATOR_HOST;
const firestore = process.env.FIRESTORE_EMULATOR_HOST;
if (!auth || !firestore) throw new Error("Start Auth and Firestore emulators with firebase emulators:exec.");
process.env.GCLOUD_PROJECT = projectId;
process.env.FIREBASE_CONFIG = JSON.stringify({ projectId });
process.env.FUNCTIONS_EMULATOR = "true";

const app = express();
const callables = require("./index");
app.use(express.json());
for (const [name, handler] of Object.entries(callables)) {
  if (name !== "notifyViewing") app.all(`/${projectId}/us-central1/${name}`, handler);
}
http.createServer(app).listen(5001, "127.0.0.1", () => console.log("Callable HTTP transport ready on 5001"));
