# Device features

## Optional biometric app lock

StudySync uses the device's local_auth prompt and stores only a true/false preference in shared_preferences. App lock does not collect biometric templates, replace Firebase sign-in, encrypt the database, or change the signed-in account. It protects the UI after app backgrounding and restart. The owner can use the phone's OS credential fallback if fingerprint/face is unavailable.

Create one DeviceLockController, wrap the app Navigator in DeviceLockGate via MaterialApp.builder, and use DevicePreferencesTile in Profile. Keep the entire navigation tree inside the gate so no route can be displayed above it. On first load of a previously locked workspace, the child is not built until it is unlocked. The gate is mobile-only by default.

Android:
- Use FlutterFragmentActivity, declare android.permission.USE_BIOMETRIC and use an AppCompat-derived launch theme.
- Minimum API 24 for local_auth 3.0.2.

iOS (not verified): configure NSFaceIDUsageDescription in Info.plist and follow the app's iOS minimum. Test on hardware with enrolled biometrics.

## Planner/focus alerts

StudyReminders.instance.schedule creates one-shot OS notifications. Use a stable key to replace existing reminders; cancel(key) removes one. Use cancelAll() on signed-in account changes if private alerts were scheduled. The APIs report denied permission and unsupported devices. No push request is made to Firebase by this module.

Android:
- Declare POST_NOTIFICATIONS and RECEIVE_BOOT_COMPLETED.
- Declare com.dexterous.flutterlocalnotifications.ScheduledNotificationReceiver and com.dexterous.flutterlocalnotifications.ScheduledNotificationBootReceiver with exported=false; the boot receiver needs BOOT_COMPLETED and MY_PACKAGE_REPLACED intent actions.
- Include ic_stat_study.xml in android/app/src/main/res/drawable. Preserve the drawable using a raw tools:keep file for resource shrinking.
- For exact focus alerts include SCHEDULE_EXACT_ALARM. On newer Android versions grant **Alarms & reminders** from system settings. Without the grant, the exact scheduling operation reports the requirement and does not create an inexact reminder. Standard study alerts need no alarm access and can arrive late in power-saving mode. Force-stopping the app and vendor restrictions can also delay or prevent notifications.
- For flutter_local_notifications 22.0.1 use compileSdk 36+, AGP 8.11.1+, core-library desugaring with com.android.tools:desugar_jdk_libs:2.1.4, and Java and Kotlin 17. Version 23.0.4 raises compileSdk to 37 and AGP to 9.1.1.
- iOS (not verified): test foreground presentation and the system limit on pending notifications.

## Manual checks

1. Enable the app lock and verify it hides private pages on backgrounding and app restart. Confirm successful device authentication opens them and cancellation leaves them locked. Try device credential fallback.
2. Schedule an assignment two minutes from now and grant notification permission to check delivery. Repeat with permission denied to confirm visible failure.
3. Reschedule a second reminder, edit it and then delete it. Verify the old alert doesn't fire. Reboot and verify eligible reminders are restored.
4. Test the exact focus notification separately with **Alarms & reminders** disabled and enabled.

## Optional Firebase Cloud Messaging for group activity

Android only. Include the firebase_messaging package and set AndroidManifest.xml application metadata firebase_messaging_auto_init_enabled to false. GroupPush.instance.start() must run after Firebase initialization to restore a previously opted-in device. GroupPushTile offers per-device opt-in only with an email-verified Firebase account. It requests OS permission, then registers the installation token under users/{uid}/devices/{installationId}. Disabling the switch deletes the record and revokes the local token; beforeSignOut() handles equivalent best-effort cleanup. Failures remain visible in Profile; no stored password or chat body is sent.

Deploy the separate backend group-message trigger and rules before expecting delivery. Alerts contain a generic activity notice, with no group name, sender, or message body. They are delivered by the operating system while the app is in the background; open the existing groups UI to read the real message. Push delivery was not tested on a configured Android device. Verify this using two email-verified group members. Opt one device in, send a group message from the other, confirm only a generic notification appears, then opt out and repeat to verify alerts stop.

References: [Firebase Cloud Messaging for Flutter](https://firebase.google.com/docs/cloud-messaging/flutter/get-started), [local_auth](https://pub.dev/packages/local_auth), [flutter_local_notifications 22.0.1](https://pub.dev/packages/flutter_local_notifications/versions/22.0.1).
