import 'dart:async';
import 'dart:convert';

import 'package:firebase_auth/firebase_auth.dart';
import 'package:firebase_core/firebase_core.dart';
import 'package:http/http.dart' as http;

class StudyAiProblem implements Exception {
  const StudyAiProblem(this.message);
  final String message;
  @override
  String toString() => message;
}

// Shared whitelist; neither free-text notes nor saved history enters this API.
const studySkillTopics = <String, String>{
  'study-planning': 'Plan a study session',
  'active-recall': 'Learn active recall',
  'spaced-repetition': 'Try spaced repetition',
  'exam-preparation': 'Prepare for an exam',
  'focus-techniques': 'Improve focus',
};

abstract final class StudyAiClient {
  static const origin = String.fromEnvironment(
    'STUDYSYNC_AI_ORIGIN',
    defaultValue: 'https://gfsttmsfduhlmzxnsqka.supabase.co',
  );
  static bool get configured => endpointFor(origin) != null;

  static Uri? endpointFor(String origin) {
    final uri = Uri.tryParse(origin.trim());
    if (uri == null ||
        uri.scheme != 'https' ||
        uri.userInfo.isNotEmpty ||
        uri.hasPort ||
        uri.hasQuery ||
        uri.hasFragment ||
        (uri.path.isNotEmpty && uri.path != '/') ||
        !RegExp(r'^[a-z0-9-]+\.supabase\.co$').hasMatch(uri.host)) {
      return null;
    }
    return Uri.https(uri.host, '/functions/v1/studysync-ai');
  }

  static String unavailableReason() {
    if (Firebase.apps.isEmpty || !configured) {
      return 'The study-skills service is not configured in this build. '
          'Your offline study tools still work.';
    }
    final user = FirebaseAuth.instance.currentUser;
    if (user == null) {
      return 'Sign in to use the AI assistant. Your offline study tools still work.';
    }
    if (!user.emailVerified) {
      return 'Verify your email and refresh your sign-in to use the AI assistant.';
    }
    return 'AI is available in the assistant for preset study skills only. '
        'Manual study tools still work.';
  }

  static Future<String> request(
    String topic, {
    required String expectedUid,
  }) async {
    if (!studySkillTopics.containsKey(topic)) {
      throw const StudyAiProblem('Choose a supported public study skill.');
    }
    final endpoint = endpointFor(origin);
    if (endpoint == null || Firebase.apps.isEmpty) {
      throw StudyAiProblem(unavailableReason());
    }
    final auth = FirebaseAuth.instance;
    final user = auth.currentUser;
    if (user == null || user.uid != expectedUid || !user.emailVerified) {
      throw StudyAiProblem(unavailableReason());
    }
    final client = http.Client();
    try {
      var token = await user.getIdToken().timeout(const Duration(seconds: 8));
      if (token == null ||
          token.isEmpty ||
          auth.currentUser?.uid != expectedUid) {
        throw const StudyAiProblem('Sign in again to use the AI assistant.');
      }
      String? answer;
      try {
        answer = await sendTopic(
          client: client,
          endpoint: endpoint,
          idToken: token,
          topic: topic,
        );
      } on _StudyAiSessionExpired {
        token = await user.getIdToken(true).timeout(const Duration(seconds: 8));
        if (token == null ||
            token.isEmpty ||
            auth.currentUser?.uid != expectedUid) {
          throw const StudyAiProblem('Sign in again to use the AI assistant.');
        }
        answer = await sendTopic(
          client: client,
          endpoint: endpoint,
          idToken: token,
          topic: topic,
        );
      }
      if (auth.currentUser?.uid != expectedUid) {
        throw const StudyAiProblem(
          'Your account changed. Sign in again to retry.',
        );
      }
      return answer;
    } on _StudyAiSessionExpired {
      throw const StudyAiProblem('Your session expired. Sign in again.');
    } on FirebaseAuthException {
      throw const StudyAiProblem(
        'Could not verify your session. Sign in again.',
      );
    } on TimeoutException {
      throw const StudyAiProblem('Study AI timed out. Try again.');
    } on http.ClientException {
      throw const StudyAiProblem(
        'Could not reach Study AI. Check your connection.',
      );
    } finally {
      client.close();
    }
  }

  static Future<String> sendTopic({
    required http.Client client,
    required Uri endpoint,
    required String idToken,
    required String topic,
  }) async {
    if (!studySkillTopics.containsKey(topic)) {
      throw const StudyAiProblem('Choose a supported public study skill.');
    }
    if (endpoint != endpointFor('https://${endpoint.host}')) {
      throw const StudyAiProblem('The study-skills service is not configured.');
    }
    final request = http.Request('POST', endpoint)
      ..followRedirects = false
      ..headers.addAll({
        'authorization': 'Bearer $idToken',
        'content-type': 'application/json',
        'accept': 'application/json',
      })
      ..body = jsonEncode({'app': 'studysync', 'topic': topic});
    final response = await (() async {
      final stream = await client.send(request);
      if (stream.statusCode != 200) {
        await stream.stream.listen((_) {}).cancel();
        return (stream.statusCode, null);
      }
      final bytes = <int>[];
      await for (final chunk in stream.stream) {
        if (bytes.length + chunk.length > 65536) {
          throw const StudyAiProblem(
            'The AI response was too large. Try again.',
          );
        }
        bytes.addAll(chunk);
      }
      return (stream.statusCode, bytes);
    })().timeout(const Duration(seconds: 35));
    switch (response.$1) {
      case 200:
        try {
          final result = jsonDecode(utf8.decode(response.$2!));
          final answer = result is Map ? result['answer'] : null;
          if (answer is String && answer.trim().isNotEmpty)
            return answer.trim();
        } on FormatException {
          // Never reveal upstream bodies or provider details in the UI.
        }
        throw const StudyAiProblem('No valid answer came back. Try again.');
      case 401:
        throw const _StudyAiSessionExpired();
      case 403:
        throw const StudyAiProblem(
          'This session cannot use the study assistant. Check email verification.',
        );
      case 429:
        throw const StudyAiProblem(
          'Study AI is at its usage limit. Try again later.',
        );
      default:
        throw const StudyAiProblem(
          'Study AI is unavailable right now. Try again later.',
        );
    }
  }
}

class _StudyAiSessionExpired implements Exception {
  const _StudyAiSessionExpired();
}
