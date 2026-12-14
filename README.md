<div align="center">

<img src="assets/branding/studysync.png" alt="StudySync AI logo" width="120">

# 📚 StudySync AI

### Learn smarter. Stay organized. Achieve more.

Your personal study planner, focus companion and AI learning workspace.

[![Download APK](https://img.shields.io/badge/Download-APK-15803D?style=for-the-badge&logo=android&logoColor=white)](https://github.com/sourajit-01/StudySync-AI/releases/download/v1.0.0/StudySync-AI.apk)
[![Version](https://img.shields.io/badge/Version-v1.0.0-2563EB?style=for-the-badge)](https://github.com/sourajit-01/StudySync-AI/releases)
![Android](https://img.shields.io/badge/Android-API%2024%2B-3DDC84?style=for-the-badge&logo=android&logoColor=white)
![Tests](https://img.shields.io/badge/Tests-14%20passed-22C55E?style=for-the-badge)

![Flutter](https://img.shields.io/badge/Flutter-02569B?style=flat-square&logo=flutter&logoColor=white)
![Dart](https://img.shields.io/badge/Dart-0175C2?style=flat-square&logo=dart&logoColor=white)
![Firebase](https://img.shields.io/badge/Firebase-FFCA28?style=flat-square&logo=firebase&logoColor=black)
![Supabase](https://img.shields.io/badge/Supabase-3FCF8E?style=flat-square&logo=supabase&logoColor=white)
![Gemini](https://img.shields.io/badge/Gemini-AI-8E75B2?style=flat-square&logo=googlegemini&logoColor=white)
![SQLite](https://img.shields.io/badge/SQLite-003B57?style=flat-square&logo=sqlite&logoColor=white)
![Riverpod](https://img.shields.io/badge/Riverpod-7C3AED?style=flat-square)
![ML Kit](https://img.shields.io/badge/Google-ML%20Kit-4285F4?style=flat-square&logo=google&logoColor=white)

</div>

---

## 👋 About

**StudySync AI** is an Android-first Flutter application that brings academic planning, focus sessions, study materials and AI-assisted learning into a single workspace. Its notebook-inspired interface combines a daily desk, a chapter-style navigation dock, warm typography and light/dark themes.

Students can use the core study tools offline or sign in to a configured Firebase account to enable supported cloud features.

## ✨ Features

| Feature | Description |
| --- | --- |
| 📅 Study planner | Organize assignments, exams, deadlines, priorities and study sessions |
| ⏱️ Focus timer | Customize Pomodoro sessions and breaks, track completed focus time and set reminders |
| 🤖 AI study assistant | Explore preset study skills such as active recall, spaced repetition and exam preparation through Gemini |
| 📝 Study notes | Create, edit, organize and save notes in the study library |
| 🧠 Quizzes | Create manual quizzes, review scores and track attempts |
| 🗂️ Flashcards | Build decks and schedule spaced-repetition reviews |
| 📚 Study library | Search and bookmark notes, links and imported files |
| 🔍 OCR | Extract text from images using on-device Google ML Kit |
| 📊 Analytics | Review study streaks, focus time, goals and quiz performance |
| 👥 Study groups | Invite members and exchange messages with configured cloud services |
| 🔐 Account and security | Email/password sign-in, verification, password recovery and optional biometric lock |
| 📴 Offline workspace | Store device-only records using SQLite |
| 🌗 Appearance | Light and dark themes, custom branding and coordinated splash screens |

AI, group messaging and cloud sync require the relevant backend configuration. Notes, quizzes and flashcards can be created manually without AI.

## 📲 Download & install

<div align="center">

[![Download StudySync AI APK](https://img.shields.io/badge/Download_StudySync_AI-APK-16A34A?style=for-the-badge&logo=android&logoColor=white)](https://github.com/sourajit-01/StudySync-AI/releases/download/v1.0.0/StudySync-AI.apk)

[View GitHub Releases](https://github.com/sourajit-01/StudySync-AI/releases)

</div>

1. Open the Releases page and download `StudySync-AI.apk` once the v1.0.0 asset is published.
2. Open the APK on a compatible Android device and allow installation from that source if prompted.
3. Sign in or choose **Continue on this device** to start studying.

This is an Android testing build, not an iOS or Play Store release. The download buttons target the planned v1.0.0 asset and become usable after it is uploaded.

## 📸 App previews

<p align="center">
  <img src="screenshots/03-Today.png" alt="Today dashboard" width="24%">
  <img src="screenshots/04-Planner.png" alt="Study planner" width="24%">
  <img src="screenshots/05-AI-Assistant.png" alt="AI assistant" width="24%">
  <img src="screenshots/06-Library.png" alt="Study library" width="24%">
</p>

<p align="center">
  <img src="screenshots/08-Focus-Timer.png" alt="Focus timer" width="24%">
  <img src="screenshots/09-Study-Tools.png" alt="Study tools" width="24%">
  <img src="screenshots/10-Analytics.png" alt="Analytics" width="24%">
  <img src="screenshots/11-Dark-Mode.png" alt="Dark mode" width="24%">
</p>

See [all screenshots](screenshots/). Screenshots may contain illustrative sample data and older layouts; the app starts with an empty workspace.

## 🛠️ Tech stack

| Technology | Purpose |
| --- | --- |
| Flutter & Dart | Mobile UI and application logic |
| Material UI | Theming and interface components |
| Riverpod & GoRouter | State management and navigation |
| Firebase Authentication | Account authentication |
| Cloud Firestore & Firebase Storage | Private cloud records and supported media |
| Firebase Cloud Messaging & Cloud Functions | Optional group notifications and backend operations |
| Supabase Edge Functions & Gemini AI | Authenticated preset study-skill assistance |
| SQLite (sqflite) & SharedPreferences | Local persistence and preferences |
| Google ML Kit | On-device text recognition |
| FL Chart | Study analytics and visualization |
| Java & Gradle | Native Android integration and builds |

## 🚀 Run locally

Install Flutter, Android Studio, Android SDK and a compatible JDK.

```bash
git clone https://github.com/sourajit-01/StudySync-AI.git
cd StudySync-AI
flutter pub get
flutter run
```

The offline workspace does not require Firebase. For account features, configure the Android Firebase client as described in [SETUP_GUIDE.txt](SETUP_GUIDE.txt). See [BACKEND.md](BACKEND.md) for the current Supabase AI endpoint and separate Firebase backend setup.

### 🧪 Analyze and test

```bash
flutter analyze
flutter test
```

The reported local verification before packaging was **no analyzer issues and 14 passing Flutter tests**. Live backend functionality and device compatibility require separate testing.

### 📦 Build an Android APK

```bash
flutter build apk --release
```

Output: `build/app/outputs/flutter-apk/app-release.apk`.

If you use a custom Firebase client configuration or Supabase origin, pass the corresponding build defines from the setup guide. The current Gradle configuration signs release-mode builds with the debug key for testing.

## 🔒 Privacy & backend configuration

- The Android AI client sends an approved public study-skill ID to the Supabase gateway using Firebase authentication. It does not send free-form notes or conversation history to that endpoint.
- AI requires a verified account, internet access, a working server endpoint and available quota.
- Guest records remain local; imported device files do not automatically sync.
- Keep Gemini API keys, service-account credentials and private signing material out of the repository and APK.
- Review the Firebase rules and backend access checks before using cloud features.

See [Backend guide](BACKEND.md), [Device features](DEVICE.md) and [Setup guide](SETUP_GUIDE.txt).

## 📂 Project structure

| Path | Contents |
| --- | --- |
| `lib/` | Flutter application and feature screens |
| `assets/` | Branding and fonts |
| `android/` | Android build configuration and native integration |
| `functions/` | Firebase backend functions |
| `test/` | Flutter tests |
| `screenshots/` | Application previews |

## 📦 Release

| Item | Details |
| --- | --- |
| Version | v1.0.0 |
| Platform | Android (API 24+) |
| Package | StudySync-AI.apk |
| Distribution | GitHub testing pre-release |

## 👨‍💻 Developer

**Sourajit Mukherjee**

[![GitHub](https://img.shields.io/badge/GitHub-sourajit--01-181717?style=for-the-badge&logo=github)](https://github.com/sourajit-01)
[![Portfolio](https://img.shields.io/badge/Portfolio-FF4F2E?style=for-the-badge&logo=vercel&logoColor=white)](https://sourajit-dev.vercel.app/)

---

<div align="center">

**📖 Learn smarter, one study session at a time.**

⭐ Star the repository if you find StudySync AI useful!

Built with Flutter & Dart 💙

</div>
