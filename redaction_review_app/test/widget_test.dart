import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:redaction_review_app/main.dart';
import 'package:redaction_review_app/models/redaction_models.dart';
import 'package:redaction_review_app/services/redaction_validator.dart';

void main() {
  group('Option 4 RedactionValidator & Masking Rules', () {
    test('Validates Appendix A sample input and produces expected masked notice',
        () {
      const sourceNotice =
          'Contact Aina Rahman at aina@example.com or 012-000 0000.';
      final envelope = jsonEncode(<String, dynamic>{
        'choices': <Map<String, dynamic>>[
          <String, dynamic>{
            'message': <String, dynamic>{
              'content': jsonEncode(<String, dynamic>{
                'redactions': <Map<String, String>>[
                  <String, String>{
                    'exact_text': 'Aina Rahman',
                    'type': 'name',
                  },
                  <String, String>{
                    'exact_text': 'aina@example.com',
                    'type': 'email',
                  },
                  <String, String>{
                    'exact_text': '012-000 0000',
                    'type': 'phone',
                  },
                ],
              }),
            },
          },
        ],
      });

      final matches = RedactionValidator.parseAndValidateEnvelope(
        rawResponseBody: envelope,
        sourceNotice: sourceNotice,
        requestedTypes: EntityType.values.toSet(),
      );
      expect(matches.length, 3);

      final occurrences = RedactionValidator.expandOccurrences(
        sourceNotice: sourceNotice,
        matches: matches,
      );
      expect(occurrences.length, 3);

      final preview = buildMaskedNotice(sourceNotice, occurrences);
      expect(preview, 'Contact [NAME] at [EMAIL] or [PHONE].');
    });

    test('Expands repeated spans individually and masks only confirmed spans',
        () {
      const sourceNotice =
          'Ask Aina Rahman first; if urgent, call Aina Rahman directly.';
      final matches = RedactionValidator.parseAndValidateModelContent(
        rawModelContent:
            '{"redactions":[{"exact_text":"Aina Rahman","type":"name"}]}',
        sourceNotice: sourceNotice,
        requestedTypes: <EntityType>{EntityType.name},
      );

      final occurrences = RedactionValidator.expandOccurrences(
        sourceNotice: sourceNotice,
        matches: matches,
      );
      expect(occurrences.length, 2);
      expect(occurrences[0].occurrenceNumber, 1);
      expect(occurrences[1].occurrenceNumber, 2);

      // User unselects the second occurrence
      occurrences[1].confirmed = false;
      final preview = buildMaskedNotice(sourceNotice, occurrences);
      expect(
        preview,
        'Ask [NAME] first; if urgent, call Aina Rahman directly.',
      );
    });

    test('Accepts empty redactions array as valid', () {
      const sourceNotice = 'Library closes at 10 PM tonight.';
      final matches = RedactionValidator.parseAndValidateModelContent(
        rawModelContent: '{"redactions": []}',
        sourceNotice: sourceNotice,
        requestedTypes: EntityType.values.toSet(),
      );
      expect(matches, isEmpty);
    });

    test('Rejects disallowed entity type', () {
      expect(
        () => RedactionValidator.parseAndValidateModelContent(
          rawModelContent:
              '{"redactions":[{"exact_text":"Block B","type":"location"}]}',
          sourceNotice: 'Meet at Block B.',
          requestedTypes: EntityType.values.toSet(),
        ),
        throwsA(isA<InvalidModelResultException>()),
      );
    });

    test('Rejects exact_text that does not exist in source notice', () {
      expect(
        () => RedactionValidator.parseAndValidateModelContent(
          rawModelContent:
              '{"redactions":[{"exact_text":"Someone Else","type":"name"}]}',
          sourceNotice: 'Contact Aina Rahman.',
          requestedTypes: EntityType.values.toSet(),
        ),
        throwsA(isA<InvalidModelResultException>()),
      );
    });
  });

  testWidgets('Renders task-specific Redaction Review workflow screen',
      (WidgetTester tester) async {
    await tester.pumpWidget(const RedactionReviewApp());

    expect(find.text('Notice Redaction Review'), findsOneWidget);
    expect(find.text('Sample Notice & Entity Types'), findsOneWidget);
    expect(find.text('Identify Personal Information'), findsOneWidget);
  });
}
