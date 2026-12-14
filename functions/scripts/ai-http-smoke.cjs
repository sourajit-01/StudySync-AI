"use strict";

// Calls the real Firebase Functions HTTPS callable wrapper with Auth Emulator
// ID tokens and real Firestore Emulator quota writes. Only Gemini is mocked.
const assert = require("node:assert/strict");
const express = require("express");
const { once } = require("node:events");
const { initializeApp, deleteApp, getApps } = require("firebase-admin/app");
const { getAuth } = require("firebase-admin/auth");
const { getFirestore } = require("firebase-admin/firestore");

const projectId = "demo-studysync";
const authHost = "127.0.0.1:9099";
const firestoreHost = "127.0.0.1:8080";
if (process.env.FIREBASE_AUTH_EMULATOR_HOST !== authHost ||
    process.env.FIRESTORE_EMULATOR_HOST !== firestoreHost) {
  throw new Error("Run with the local Firebase Auth + Firestore emulators. See BACKEND.md.");
}
process.env.FIREBASE_CONFIG = JSON.stringify({ projectId });
process.env.GCLOUD_PROJECT = projectId;
process.env.GEMINI_API_KEY = "emulator-only-test-not-a-real-api-key";
process.env.STUDYSYNC_GEMINI_MODEL = "gemini-3.5-flash-lite";
process.env.STUDYSYNC_REQUIRE_APP_CHECK = "false";
const app = initializeApp({ projectId }, "ai-http-smoke");
const auth = getAuth(app);
const db = getFirestore(app);
const nativeFetch = globalThis.fetch;
let mode = "success";
let providerCalls = 0;
globalThis.fetch = (request, init) => {
  const url = String(request);
  if (!url.startsWith("https://generativelanguage.googleapis.com/")) {
    return nativeFetch(request, init);
  }
  assert.equal(url, "https://generativelanguage.googleapis.com/v1beta/models/gemini-3.5-flash-lite:generateContent");
  assert.equal(init.headers["x-goog-api-key"], process.env.GEMINI_API_KEY);
  assert.equal(init.method, "POST");
  const body = JSON.parse(init.body);
  assert.ok(body.contents[0].parts[0].text.includes("scientific method"));
  providerCalls++;
  if (mode === "rate") return Promise.resolve(new Response(null, { status: 429 }));
  if (mode === "provider-config") return Promise.resolve(new Response(null, { status: 404 }));
  if (mode === "quiz") {
    assert.equal(body.generationConfig.responseMimeType, "application/json");
    assert.deepEqual(body.generationConfig.responseJsonSchema.required, ["questions"]);
    return Promise.resolve(Response.json({
      candidates: [{ content: { parts: [{ text: JSON.stringify({
        questions: [{ question: "Which comes first?", options: [], answer: "Observation",
          explanation: "An observation motivates a question." }],
      }) }] } }],
    }));
  }
  return Promise.resolve(Response.json({
    candidates: [{ content: { parts: [{ thought: true, text: "should not surface" },
      { text: "Observe a phenomenon, then propose a testable explanation." }] } }],
  }));
};

const { studyAi } = require("../index");
const api = express();
api.use(express.json({ limit: "150kb" }));
api.post("/studyAi", studyAi);
const server = api.listen(0, "127.0.0.1");

async function session(verified) {
  const identifier = `${Date.now()}-${Date.now() % 101}-${verified}`;
  const email = `ai-http-${identifier}@example.test`;
  const password = `Test_Only_${identifier}!93`;
  const user = await auth.createUser({ email, password, emailVerified: verified });
  const response = await nativeFetch(
    `http://${authHost}/identitytoolkit.googleapis.com/v1/accounts:signInWithPassword?key=demo`,
    {
      method: "POST",
      headers: { "Content-Type": "application/json" },
      body: JSON.stringify({ email, password, returnSecureToken: true }),
    },
  );
  const session = await response.json();
  assert.equal(response.status, 200, JSON.stringify(session));
  assert.equal(session.localId, user.uid);
  return { uid: user.uid, token: session.idToken };
}

async function invoke(token, tool = "chat") {
  const { port } = server.address();
  const response = await nativeFetch(`http://127.0.0.1:${port}/studyAi`, {
    method: "POST",
    headers: { "Content-Type": "application/json", ...(token ? { Authorization: `Bearer ${token}` } : {}) },
    body: JSON.stringify({ data: { mode: tool, prompt: "Explain the scientific method" } }),
  });
  return { status: response.status, body: await response.json() };
}

(async () => {
  await once(server, "listening");
  const verified = await session(true);
  const unverified = await session(false);
  const noAuth = await invoke(null);
  assert.equal(noAuth.status, 401, JSON.stringify(noAuth));
  const noVerification = await invoke(unverified.token);
  assert.equal(noVerification.status, 403, JSON.stringify(noVerification));
  assert.equal(noVerification.body.error.details.reason, "email-unverified");
  assert.equal((await invoke(verified.token, "wrong-mode")).status, 400);
  assert.equal(providerCalls, 0);

  const ok = await invoke(verified.token);
  assert.equal(ok.status, 200, JSON.stringify(ok));
  assert.match(ok.body.result.text, /testable explanation/);
  assert.doesNotMatch(ok.body.result.text, /should not surface/);
  const day = new Date().toISOString().slice(0,10);
  const quota = db.collection("serverQuotas").doc(verified.uid).collection("days").doc("ai-" + day);
  assert.equal((await quota.get()).get("count"), 1);

  mode = "quiz";
  const quiz = await invoke(verified.token, "quiz");
  assert.equal(quiz.status, 200, JSON.stringify(quiz));
  assert.equal(JSON.parse(quiz.body.result.text).questions[0].answer, "Observation");

  mode = "rate";
  const upstreamLimit = await invoke(verified.token);
  assert.equal(upstreamLimit.status, 429);
  mode = "provider-config";
  const deploymentProblem = await invoke(verified.token);
  assert.equal(deploymentProblem.status, 400);
  assert.equal(deploymentProblem.body.error.details.reason, "provider-config");
  assert.equal(providerCalls, 4);
  assert.equal((await quota.get()).get("count"), 4);

  await quota.set({ count: 20 }, { merge: true });
  const userLimit = await invoke(verified.token);
  assert.equal(userLimit.status, 429);
  assert.equal(providerCalls, 4);
  await invoke("not-an-id-token").then(invalid => assert.equal(invalid.status, 401));

  console.log("Study AI callable verified: Firebase Auth Emulator token, email gate, token rejection, response stripping, Gemini request and structured quiz shape via mock, quota counters and limit enforcement.");
})().catch(error => {
  console.error(error);
  process.exitCode = 1;
}).finally(async () => {
  server.close();
  await Promise.allSettled(getApps().map(async firebaseApp => {
    await getFirestore(firebaseApp).terminate();
    await deleteApp(firebaseApp);
  }));
});
