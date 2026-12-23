import 'dart:convert';

import '../models/redaction_models.dart';

enum FailureKind {
  unreachableHost,
  authenticationFailure,
  invalidModelResult,
}

abstract class RedactionServiceException implements Exception {
  const RedactionServiceException({
    required this.kind,
    required this.title,
    required this.message,
  });

  final FailureKind kind;
  final String title;
  final String message;

  @override
  String toString() => '$title: $message';
}

class UnreachableHostException extends RedactionServiceException {
  const UnreachableHostException(String message)
      : super(
          kind: FailureKind.unreachableHost,
          title: 'Unreachable Host or Timeout',
          message: message,
        );
}

class AuthenticationFailureException extends RedactionServiceException {
  const AuthenticationFailureException(String message)
      : super(
          kind: FailureKind.authenticationFailure,
          title: 'Authentication Failure',
          message: message,
        );
}

class InvalidModelResultException extends RedactionServiceException {
  const InvalidModelResultException(String message)
      : super(
          kind: FailureKind.invalidModelResult,
          title: 'Invalid Model Result',
          message: message,
        );
}

class RedactionValidator {
  const RedactionValidator._();

  /// Reads `choices[0].message.content` from the Open WebUI Chat Completions
  /// response envelope, parses it as JSON, and enforces all Option 4 rules:
  /// - `redactions` must be a JSON list (empty array is valid).
  /// - Each item must be an object with `exact_text` (non-empty string) and
  ///   `type` (`name`, `email`, or `phone`).
  /// - `exact_text` must match an actual non-empty substring in `sourceNotice`.
  static List<RedactionMatch> parseAndValidateEnvelope({
    required String rawResponseBody,
    required String sourceNotice,
    required Set<EntityType> requestedTypes,
  }) {
    final dynamic envelope;
    try {
      envelope = jsonDecode(rawResponseBody);
    } on FormatException {
      throw const InvalidModelResultException(
        'Server returned a non-JSON HTTP payload.',
      );
    }

    if (envelope is! Map<String, dynamic>) {
      throw const InvalidModelResultException(
        'Chat completions response envelope is not a JSON object.',
      );
    }

    final choices = envelope['choices'];
    if (choices is! List || choices.isEmpty) {
      throw const InvalidModelResultException(
        'Response envelope is missing a non-empty choices[] list.',
      );
    }

    final firstChoice = choices.first;
    if (firstChoice is! Map<String, dynamic>) {
      throw const InvalidModelResultException(
        'choices[0] is malformed.',
      );
    }

    final message = firstChoice['message'];
    if (message is! Map<String, dynamic>) {
      throw const InvalidModelResultException(
        'choices[0].message is missing or malformed.',
      );
    }

    final content = message['content'];
    if (content is! String || content.trim().isEmpty) {
      throw const InvalidModelResultException(
        'choices[0].message.content is empty or not a string.',
      );
    }

    return parseAndValidateModelContent(
      rawModelContent: content,
      sourceNotice: sourceNotice,
      requestedTypes: requestedTypes,
    );
  }

  static List<RedactionMatch> parseAndValidateModelContent({
    required String rawModelContent,
    required String sourceNotice,
    required Set<EntityType> requestedTypes,
  }) {
    final cleanedContent = _stripOptionalMarkdownFence(rawModelContent.trim());

    final dynamic decoded;
    try {
      decoded = jsonDecode(cleanedContent);
    } on FormatException {
      throw const InvalidModelResultException(
        'Model output in choices[0].message.content is not valid JSON.',
      );
    }

    if (decoded is! Map<String, dynamic>) {
      throw const InvalidModelResultException(
        'Model JSON output must be an object containing "redactions".',
      );
    }

    if (!decoded.containsKey('redactions') || decoded['redactions'] is! List) {
      throw const InvalidModelResultException(
        'Model JSON output is missing required list field "redactions".',
      );
    }

    final rawList = decoded['redactions'] as List<dynamic>;
    final validatedMatches = <RedactionMatch>[];
    final seenPairs = <String>{};

    for (var i = 0; i < rawList.length; i++) {
      final entry = rawList[i];
      if (entry is! Map<String, dynamic>) {
        throw InvalidModelResultException(
          'redactions[$i] must be a JSON object.',
        );
      }

      final rawType = entry['type'];
      if (rawType is! String) {
        throw InvalidModelResultException(
          'redactions[$i].type must be a string (name, email, or phone).',
        );
      }

      final entityType = EntityType.tryParse(rawType.trim().toLowerCase());
      if (entityType == null) {
        throw InvalidModelResultException(
          'redactions[$i].type "$rawType" is not permitted. '
          'Allowed values: name, email, phone.',
        );
      }

      final rawExactText = entry['exact_text'];
      if (rawExactText is! String || rawExactText.trim().isEmpty) {
        throw InvalidModelResultException(
          'redactions[$i].exact_text must be a non-empty string.',
        );
      }

      if (!sourceNotice.contains(rawExactText)) {
        throw InvalidModelResultException(
          'redactions[$i].exact_text "$rawExactText" does not match any span '
          'in the source notice.',
        );
      }

      if (!requestedTypes.contains(entityType)) {
        continue;
      }

      final dedupeKey = '${entityType.apiValue}::$rawExactText';
      if (seenPairs.add(dedupeKey)) {
        validatedMatches.add(
          RedactionMatch(
            exactText: rawExactText,
            type: entityType,
          ),
        );
      }
    }

    return validatedMatches;
  }

  /// Expands each validated match into every occurrence in `sourceNotice`.
  /// When a span occurs more than once, each occurrence is listed separately
  /// so the user can review and confirm individual spans.
  static List<RedactionOccurrence> expandOccurrences({
    required String sourceNotice,
    required List<RedactionMatch> matches,
  }) {
    final sortedMatches = List<RedactionMatch>.from(matches)
      ..sort((a, b) => b.exactText.length.compareTo(a.exactText.length));

    final occupiedRanges = <(int, int)>[];
    final found = <RedactionOccurrence>[];

    for (final match in sortedMatches) {
      final spanIndices = <int>[];
      var searchFrom = 0;
      while (searchFrom <= sourceNotice.length - match.exactText.length) {
        final idx = sourceNotice.indexOf(match.exactText, searchFrom);
        if (idx == -1) break;
        final end = idx + match.exactText.length;
        final overlapsExisting = occupiedRanges.any(
          (range) => idx < range.$2 && end > range.$1,
        );
        if (!overlapsExisting) {
          spanIndices.add(idx);
          occupiedRanges.add((idx, end));
        }
        searchFrom = idx + match.exactText.length;
      }

      for (var i = 0; i < spanIndices.length; i++) {
        final start = spanIndices[i];
        final end = start + match.exactText.length;
        found.add(
          RedactionOccurrence(
            id: '${match.type.apiValue}_${start}_$end',
            exactText: match.exactText,
            type: match.type,
            startIndex: start,
            endIndex: end,
            occurrenceNumber: i + 1,
            totalForSpan: spanIndices.length,
          ),
        );
      }
    }

    found.sort((a, b) => a.startIndex.compareTo(b.startIndex));
    return found;
  }

  static String _stripOptionalMarkdownFence(String text) {
    if (!text.startsWith('```')) {
      return text;
    }
    final firstNewline = text.indexOf('\n');
    if (firstNewline == -1) {
      return text;
    }
    var body = text.substring(firstNewline + 1).trim();
    if (body.endsWith('```')) {
      body = body.substring(0, body.length - 3).trim();
    }
    return body;
  }
}
