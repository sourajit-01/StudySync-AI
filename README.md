<div align="center">
<img src="assets/branding/studysync.png" width="90" alt="StudySync AI app icon">

# StudySync AI

**Learn smarter. Stay organized. Achieve more.**

A Flutter study workspace for planning academic deadlines, protecting focus time, and making study materials easier to revisit.

![Flutter](https://img.shields.io/badge/Flutter-3.50-a43723)
![Android](https://img.shields.io/badge/Android-API%2024%2B-765127)
![Firebase](https://img.shields.io/badge/Firebase-optional%20cloud-55562a)

</div>

## Design

The notebook-inspired redesign uses cream paper, terracotta, amber, and olive. It adds a chapter-style dock, a daily desk layout, numbered deadlines, and a ticket-style Pomodoro display. The dark theme uses warm cocoa instead of navy. Manrope and Inter are still bundled. See the updated Flutter captures in `screenshots/`.

## Sign in and Study AI

The account screen supports email/password sign-in, account creation, and password recovery. **Continue on this device** keeps the study planner usable without Firebase. The form now stays visible when no Firebase config is supplied and explains why sign-in is disabled. You can return to it from **You → Sign in to sync**.

With the app connected to its own Firebase project, enable the Email/Password provider. Then deploy `studyAi` with a server-side Gemini secret for verified accounts. The assistant distinguishes missing setup, unverified email, an expired session and quota errors instead of returning a dummy answer. See [SETUP_GUIDE.txt](SETUP_GUIDE.txt) and [BACKEND.md](BACKEND.md).

## What you can use

| Area | On-device workspace | With configured Firebase |
|---|---|---|
| Home & Analytics | Daily target, streak, completed tasks, recent deadlines, actual focus chart, subject time, quiz accuracy and milestones | Account-specific records sync |
| Planner | Assignments, exams, study sessions, dates, priorities, recurring study, preparation tracking, linked notes, optional reminders | AI schedule suggestions require verified email and Gemini |
| Focus | Custom focus/break durations, pause/resume, restored countdown, history and opt-in OS notifications | Completed sessions sync |
| Study tools | Write and organize notes, create quizzes and flashcards manually, score attempts, spaced flashcard reviews | Gemini assistant, generated notes, quizzes, and decks |
| Library | Search and favorite notes, links and imported files; image preview; ML Kit camera/gallery OCR and cropping; PDF sharing | Notes and bookmarks sync; imported device files do not |
| Profile & groups | Editable learning profile, light/dark themes, optional biometric app lock | Email login/recovery/verification, private avatar, invite groups, real-time chat and optional generic Android push |

The Android build starts with an empty workspace. The screenshots use sample data to show what a populated workspace looks like. Gemini is not simulated when a provider is missing.

## Run on Windows

1. Open the extracted **StudySyncAI** folder in Android Studio (the one containing `pubspec.yaml`).
2. Select a connected Android phone or emulator. Run in the project terminal:

   ```powershell
   flutter pub get
   flutter run
   ```

3. Tap **Continue on this device** to try the offline features. Firebase is not needed for those.

To add Firebase, follow [SETUP_GUIDE.txt](SETUP_GUIDE.txt) and [BACKEND.md](BACKEND.md). Read [DEVICE.md](DEVICE.md) for notifications and biometrics.

## Architecture

- Flutter Material 3 with bundled **Manrope** headings and **Inter** body text, Riverpod workspace state, GoRouter, and FL Chart.
- Each workspace has its own SQLite scope. Firebase accounts sync versioned private records through Firestore; guest records and imported local files stay on that device. Guest data is not silently migrated to an account.
- Firebase Auth owns authentication. Firestore and Storage rules restrict access to the account or study group. Cloud Functions verify account state and bound Gemini use; API secrets remain server-side.
- Feature code lives in `lib/features/`, data/theme in `lib/core/`, and Cloud Functions in `functions/`.

## Verification and limits

Flutter screens were rendered from source, not drawn as mockups. The included Dart test files cover offline and sign-in form interactions. The local HTTPS callable smoke test exercises Firebase Auth and Firestore emulators and substitutes only the Gemini provider. The assistant screenshot uses a labeled sample response. The cloud project is **not deployed or connected** here. A signed Android release, live Gemini responses, live push, camera/OCR and biometric hardware require your configured project/device and have not been verified here.

This Android delivery does not add Google OAuth, ambient audio, Lottie, PDF text extraction, streaming chat, a rich PDF viewer, group file sharing, or a store release. Import PDF files into the library and use your phone’s PDF app, or paste extracted text into the study generator. AI-generated material should be checked before relying on it.

See [Firebase setup](https://firebase.google.com/docs/flutter/setup) and [Firebase Functions secrets](https://firebase.google.com/docs/functions/config-env).
