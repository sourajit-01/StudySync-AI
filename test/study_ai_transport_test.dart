import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:studysync/features/tools/study_ai_client.dart';

void main() {
  final endpoint = StudyAiClient.endpointFor('https://example.supabase.co')!;

  test('uses the app-specific Supabase function slug', () {
    expect(endpoint.path, '/functions/v1/studysync-ai');
  });

  test(
    'sends only approved skill identifier and Firebase authorization',
    () async {
      final client = MockClient((request) async {
        expect(request.method, 'POST');
        expect(request.url, endpoint);
        expect(request.followRedirects, false);
        expect(
          request.headers['authorization'],
          'Bearer synthetic-firebase-id-token',
        );
        expect(jsonDecode(request.body), {
          'app': 'studysync',
          'topic': 'active-recall',
        });
        return http.Response('{"answer":"Test yourself from memory."}', 200);
      });
      expect(
        await StudyAiClient.sendTopic(
          client: client,
          endpoint: endpoint,
          idToken: 'synthetic-firebase-id-token',
          topic: 'active-recall',
        ),
        'Test yourself from memory.',
      );
    },
  );

  test('blocks private or arbitrary text before making any request', () async {
    var contacted = false;
    final client = MockClient((request) async {
      contacted = true;
      return http.Response('{}', 200);
    });
    await expectLater(
      StudyAiClient.sendTopic(
        client: client,
        endpoint: endpoint,
        idToken: 'synthetic',
        topic: 'private note content',
      ),
      throwsA(isA<StudyAiProblem>()),
    );
    expect(contacted, false);
  });

  test('rejects non-Supabase or decorated endpoint origins', () {
    for (final origin in [
      'http://example.supabase.co',
      'https://example.supabase.co/path',
      'https://example.supabase.co?x=1',
      'https://example.supabase.co:444',
      'https://example.supabase.co.untrusted.test',
      'https://user@example.supabase.co',
    ]) {
      expect(StudyAiClient.endpointFor(origin), isNull, reason: origin);
    }
  });
}
