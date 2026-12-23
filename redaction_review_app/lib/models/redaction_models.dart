enum EntityType {
  name('name', 'Name', '[NAME]'),
  email('email', 'Email', '[EMAIL]'),
  phone('phone', 'Phone', '[PHONE]');

  const EntityType(this.apiValue, this.displayLabel, this.placeholderTag);

  final String apiValue;
  final String displayLabel;
  final String placeholderTag;

  static EntityType? tryParse(String raw) {
    for (final candidate in EntityType.values) {
      if (candidate.apiValue == raw) {
        return candidate;
      }
    }
    return null;
  }
}

class RedactionMatch {
  const RedactionMatch({
    required this.exactText,
    required this.type,
  });

  final String exactText;
  final EntityType type;

  Map<String, dynamic> toJson() => <String, dynamic>{
        'exact_text': exactText,
        'type': type.apiValue,
      };
}

class RedactionOccurrence {
  RedactionOccurrence({
    required this.id,
    required this.exactText,
    required this.type,
    required this.startIndex,
    required this.endIndex,
    required this.occurrenceNumber,
    required this.totalForSpan,
    this.confirmed = true,
  });

  final String id;
  final String exactText;
  final EntityType type;
  final int startIndex;
  final int endIndex;
  final int occurrenceNumber;
  final int totalForSpan;
  bool confirmed;

  String contextPreview(String sourceNotice, {int radius = 20}) {
    final prefixStart = (startIndex - radius).clamp(0, sourceNotice.length);
    final suffixEnd = (endIndex + radius).clamp(0, sourceNotice.length);
    final prefix = prefixStart > 0 ? '...' : '';
    final suffix = suffixEnd < sourceNotice.length ? '...' : '';
    final before = sourceNotice.substring(prefixStart, startIndex);
    final match = sourceNotice.substring(startIndex, endIndex);
    final after = sourceNotice.substring(endIndex, suffixEnd);
    return '$prefix$before[$match]$after$suffix'.replaceAll('\n', ' ');
  }
}

class RedactionAnalysisResult {
  const RedactionAnalysisResult({
    required this.sourceNotice,
    required this.inputPayloadJson,
    required this.validatedOutputJson,
    required this.matches,
    required this.occurrences,
  });

  final String sourceNotice;
  final String inputPayloadJson;
  final String validatedOutputJson;
  final List<RedactionMatch> matches;
  final List<RedactionOccurrence> occurrences;
}

class RuntimeConfig {
  const RuntimeConfig({
    this.serviceUrl = '',
    this.apiToken = '',
    this.modelName = 'qwen2.5:3b',
    this.forceInvalidOutputForDemo = false,
  });

  final String serviceUrl;
  final String apiToken;
  final String modelName;
  final bool forceInvalidOutputForDemo;

  bool get isConfigured =>
      serviceUrl.trim().isNotEmpty &&
      apiToken.trim().isNotEmpty &&
      modelName.trim().isNotEmpty;

  RuntimeConfig copyWith({
    String? serviceUrl,
    String? apiToken,
    String? modelName,
    bool? forceInvalidOutputForDemo,
  }) {
    return RuntimeConfig(
      serviceUrl: serviceUrl ?? this.serviceUrl,
      apiToken: apiToken ?? this.apiToken,
      modelName: modelName ?? this.modelName,
      forceInvalidOutputForDemo:
          forceInvalidOutputForDemo ?? this.forceInvalidOutputForDemo,
    );
  }
}

String buildMaskedNotice(
  String sourceNotice,
  List<RedactionOccurrence> occurrences,
) {
  final confirmed = occurrences.where((item) => item.confirmed).toList()
    ..sort((a, b) {
      final startCompare = a.startIndex.compareTo(b.startIndex);
      if (startCompare != 0) return startCompare;
      return b.endIndex.compareTo(a.endIndex);
    });

  if (confirmed.isEmpty) {
    return sourceNotice;
  }

  final buffer = StringBuffer();
  var cursor = 0;

  for (final span in confirmed) {
    if (span.startIndex < cursor || span.endIndex > sourceNotice.length) {
      continue;
    }
    buffer.write(sourceNotice.substring(cursor, span.startIndex));
    buffer.write(span.type.placeholderTag);
    cursor = span.endIndex;
  }

  if (cursor < sourceNotice.length) {
    buffer.write(sourceNotice.substring(cursor));
  }

  return buffer.toString();
}
