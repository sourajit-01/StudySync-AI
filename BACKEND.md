# Android AI: Supabase setup

Firebase Authentication and Firestore remain the sign-in and saved-data services. Android Studio debug and signed release builds use the same Supabase Edge Function contract. Set the build option STUDYSYNC_AI_ORIGIN to https://YOUR_PROJECT_REF.supabase.co using --dart-define=STUDYSYNC_AI_ORIGIN=...; this origin is not a secret. In Android Studio use Additional run args. An unset origin fails closed and leaves offline tools available.

The app POSTs only {app: studysync, topic: approved fixed public study skill} to /functions/v1/studysync-ai, using a Firebase ID token as the Authorization bearer. The server must validate the Firebase signature, tenant/project audience, issuer, expiry and verified email and enforce a free-tier rate limit. Firebase tokens are not sent to Gemini. The app expects a JSON object with answer. It does not send free-form prompts, notes, saved tasks, conversation context, or student material to the AI service.

The original Firebase Functions reference below documents separate study-group and account-deletion features and the legacy callable; it is not the Android assistant route. Group and account data are unchanged.

# StudySync AI backend

The app does not bundle a Gemini key and does not use a simulated AI service. AI and study groups are available after a Firebase project with email/password sign-in is connected, the Firebase backend is deployed, and the user verifies their email. The local Flutter features do not require this deployment.

## Setup

1. Create a dedicated Firebase project. In Authentication, enable Email/Password. This build uses email/password; Google sign-in is not included.
2. Create **Cloud Firestore in production mode** and register the Android app with the application ID from the included Android Gradle configuration. Use the public Flutter client configuration described in SETUP_GUIDE.txt. See [Firebase's Flutter setup](https://firebase.google.com/docs/flutter/setup).
3. Enable Cloud Storage if using uploaded resources or profile media, and enable billing only if you intend to use features that require it. Read the current [Firebase pricing and plan limits](https://firebase.google.com/pricing) first. Functions v2 deployment requires a Blaze project; set budget alerts and check Gemini billing separately. Alerts are not a hard spending cap.
4. From the project root, sign in with the Firebase CLI, then supply the key directly in Secret Manager via the masked CLI prompt. Run these with Node.js 22 installed.

   ```sh
   firebase login
   npm --prefix functions ci
   npm --prefix functions test
   firebase functions:secrets:set GEMINI_API_KEY --project YOUR_FIREBASE_PROJECT_ID
   firebase deploy --only firestore,functions --project YOUR_FIREBASE_PROJECT_ID
   # Only if you want Cloud Storage features and have set up the bucket:
   firebase deploy --only storage --project YOUR_FIREBASE_PROJECT_ID
   ```

   Never put `GEMINI_API_KEY` in Flutter, the Android build config, or a tracked dotenv file. Create a Gemini API key restricted to the Generative Language API. The current default is [Gemini 3.5 Flash-Lite](https://aistudio.google.com/docs/models/gemini-3.5-flash-lite). To switch, set `STUDYSYNC_GEMINI_MODEL` in a local, git-ignored `functions/.env.YOUR_FIREBASE_PROJECT_ID` before redeploying. See [Firebase function secrets](https://firebase.google.com/docs/functions/config-env).

5. Sign in on the device, complete email verification, then refresh the sign-in token. Verify that the app and CLI use the **same** Firebase project. All callables are in `us-central1`. To require App Check, first add and configure the Firebase App Check Android client (not included in this build), verify that valid tokens arrive, then set `STUDYSYNC_REQUIRE_APP_CHECK=true` and redeploy. Without this setting, the callables still require verified Authentication and server-side limits for AI and groups.
6. If Storage rules deployment asks for cross-service permissions, complete Firebase's official Storage-to-Firestore integration step. Both rulesets use the account deletion marker to guard existing tokens; private Storage paths never require public bucket access.

## Callable contracts

| Callable | Input | Output |
| --- | --- | --- |
| `studyAi` | `{ mode, prompt }`: mode is chat, notes, quiz, flashcards, plan, or insights; prompt 1–18,000 chars | `{ text }` |
| `createStudyGroup` | `{ name }`: 2–80 chars | `{ id }` |
| `joinStudyGroup` | `{ code }`: 12-character Crockford invite code, spaces/hyphens accepted | `{ id }` |
| `leaveStudyGroup` | `{ id }` | `{ id }` |
| `removeStudyGroupMember` | `{ id, memberId }`, owner only | `{ id }` |
| `reportStudyMessage` | `{ id, messageId, reason }`: reason 5–400 chars | `{ reported: true }` |
| `deleteStudyAccount` | `{}` after re-authentication within the previous five minutes | `{ deleted: true }` |

AI is limited to 20 requests per verified user and 350 per project per UTC day, each bounded to 4,096 output tokens, excluding any provider limits as separate constraints. Requests that reach the Gemini provider count even if the provider fails. User documents and prompts are not logged by these callables; prompts sent by the user are processed by Gemini and are subject to the [Gemini API terms](https://ai.google.dev/gemini-api/terms). Do not enter secrets or sensitive student records.

## Data paths and access

- `users/{uid}/records/{key}` contains a private structured study record: `{ collection, id, data, updatedAt, removed? }`. `updatedAt` is a Firestore timestamp or integer Unix milliseconds. Tombstones are stored as `removed: true`. A user cannot access a different UID's records. The server-side collections are client-denied.
- `groups/{id}` stores the name, owner UID, member UIDs and server creation time. Only current verified members can read the group. Query with `where('memberIds', arrayContains: uid)`. The group ID is its invite code; only share it with intended members. Server callables enforce membership changes and a 50-member cap. When an owner leaves, another member becomes owner; empty groups are deleted.
- `groups/{id}/messages/{id}` holds `{ senderId, text, createdAt }`. Use `FieldValue.serverTimestamp()` on writes, max 2,000 characters, and read a bounded page ordered by `createdAt`. Membership and sender identity are checked with Security Rules. Reports go to the admin-only `studyReports` collection for manual review in Firebase Console; there is no automatic moderation.
- `users/{uid}/profile/{fileName}` accepts up to 5 MiB of approved image MIME types; `users/{uid}/resources/{resourceId}/{fileName}` accepts up to 15 MiB of those images, PDF or plain text. Use authenticated Storage references rather than publishing tokenized public download URLs. Rules check declared MIME metadata, not the file's bytes; do not treat this as antivirus scanning.
- `users/{uid}/devices/{installationId}` stores a verified user's opt-in FCM device token. The group-message trigger sends a generic notification to other current members; it never includes message text, group name, or sender information. Each group is limited to one notification wave per 30 seconds. Registrations older than 30 days are ignored and invalid registrations are pruned. Live FCM delivery requires Firebase Cloud Messaging and a real Android device or a Google Play emulator; local emulator runs deliberately skip FCM.
- `deleteStudyAccount` locks writes, removes private records, authored group messages, reports filed by the user, configured bucket media under their UID, and the Firebase Auth account. If interrupted, reauthenticate and invoke the deletion again. The marker remains temporarily to block unexpired tokens; if configuring TTL, apply it to `expiresAt` on `accountDeletions`, `days`, `serverQuotasGlobal` and `groupPushWindows`.

## Local tests

`npm --prefix functions test` checks request validators with Node's test runner. You can run the Emulator Suite with `firebase emulators:start --project demo-studysync --only auth,firestore,functions,storage`. To call real Gemini from a Functions emulator, provide `GEMINI_API_KEY` in an untracked `functions/.secret.local`; never use that developer-only secret file in the released app. Use the demo project to avoid writes to production. A fresh account, a second account, and a malicious record/message write attempted by a non-member are useful post-deploy checks.

The bundled backend smoke test uses local Auth, Firestore, and Storage emulators plus Firebase SDK callable-handler invocation. It checks account/group authorization, cross-user record and storage denial, chat sender spoof rejection, device token permissions, and account deletion without contacting Gemini or FCM:

```sh
firebase emulators:exec --project demo-studysync --only auth,firestore,storage "node functions/scripts/emulator-smoke.cjs"
```

For a signed-in AI request smoke test, use the actual HTTPS callable wrapper with Auth Emulator ID tokens, the Firestore quota transaction, and a test-only Gemini response. It verifies transport and authentication without a live Gemini key or charges:

```sh
firebase emulators:exec --project demo-studysync --only auth,firestore "node functions/scripts/ai-http-smoke.cjs"
```

A successful mock-provider check does not establish access to live Gemini. After configuring your own Firebase project, sign in with a verified email, open AI Assistant, and send a short academic question to verify production end to end.
