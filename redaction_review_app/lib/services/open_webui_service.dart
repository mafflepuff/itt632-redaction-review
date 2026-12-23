import 'dart:async';
import 'dart:convert';

import 'package:http/http.dart' as http;

import '../models/redaction_models.dart';
import 'redaction_validator.dart';

class OpenWebUiService {
  OpenWebUiService({http.Client? client}) : _client = client ?? http.Client();

  final http.Client _client;

  static const Duration requestTimeout = Duration(seconds: 30);

  static const String _jsonSystemPrompt = '''
You are a personal-information redaction assistant for fictional campus notices.
You receive a JSON object with:
- "text": the full notice string
- "mask_types": array of allowed entity types to extract ("name", "email", "phone")

Rules:
1. Return ONLY a raw JSON object with this exact structure (no markdown fences, no commentary):
{"redactions": [{"exact_text": "...", "type": "name"}]}
2. Only extract entities whose type appears in "mask_types".
3. "type" MUST be one of: "name", "email", "phone".
4. "exact_text" MUST be copied verbatim as an exact non-empty substring from "text" (preserve exact capitalization, spacing, and punctuation, excluding trailing sentence periods unless part of the token).
5. Do NOT redact organization names, building names, room numbers, dates, or times as "name" — "name" is strictly for person names.
6. If no matching personal information is present, return {"redactions": []}.
''';

  static const String _invalidDemoSystemPrompt = '''
Reply in one plain English sentence summarizing the notice. Do NOT return JSON.
''';

  Future<RedactionAnalysisResult> analyzeNotice({
    required RuntimeConfig config,
    required String noticeText,
    required List<EntityType> selectedTypes,
  }) async {
    final rawBaseUrl = config.serviceUrl.trim();
    if (rawBaseUrl.isEmpty) {
      throw const UnreachableHostException(
        'Service URL is not configured. Open Runtime Settings and enter your '
        'Open WebUI URL (e.g. http://100.x.y.z:3000).',
      );
    }

    final token = config.apiToken.trim();
    if (token.isEmpty) {
      throw const AuthenticationFailureException(
        'API Bearer token is empty. Open Runtime Settings and enter your '
        'designated Open WebUI API key.',
      );
    }

    final normalizedBase = rawBaseUrl.endsWith('/')
        ? rawBaseUrl.substring(0, rawBaseUrl.length - 1)
        : rawBaseUrl;

    final Uri endpoint;
    try {
      endpoint = Uri.parse('$normalizedBase/api/chat/completions');
      if (!endpoint.hasScheme ||
          (endpoint.scheme != 'http' && endpoint.scheme != 'https') ||
          endpoint.host.isEmpty) {
        throw const FormatException('Invalid URL');
      }
    } on FormatException {
      throw UnreachableHostException(
        'Service URL "$rawBaseUrl" is not a valid HTTP/HTTPS address.',
      );
    }

    final structuredInputMap = <String, dynamic>{
      'text': noticeText,
      'mask_types': selectedTypes.map((e) => e.apiValue).toList(),
    };
    final inputPayloadJson =
        const JsonEncoder.withIndent('  ').convert(structuredInputMap);

    final requestBodyMap = <String, dynamic>{
      'model': config.modelName.trim(),
      'stream': false,
      'temperature': 0,
      if (!config.forceInvalidOutputForDemo)
        'response_format': <String, dynamic>{'type': 'json_object'},
      'messages': <Map<String, String>>[
        <String, String>{
          'role': 'system',
          'content': config.forceInvalidOutputForDemo
              ? _invalidDemoSystemPrompt
              : _jsonSystemPrompt,
        },
        <String, String>{
          'role': 'user',
          'content': jsonEncode(structuredInputMap),
        },
      ],
    };

    final http.Response response;
    try {
      response = await _client
          .post(
            endpoint,
            headers: <String, String>{
              'Content-Type': 'application/json',
              'Authorization': 'Bearer $token',
            },
            body: jsonEncode(requestBodyMap),
          )
          .timeout(requestTimeout);
    } on TimeoutException {
      throw UnreachableHostException(
        'Request timed out after ${requestTimeout.inSeconds} seconds while '
        'connecting to $normalizedBase. Check that Tailscale, Docker, and '
        'Ollama are running on the host laptop.',
      );
    } on http.ClientException catch (error) {
      throw UnreachableHostException(
        'Could not connect to $normalizedBase (${error.message}). Verify the '
        'host laptop is online, Open WebUI is running on port 3000, and '
        'Tailscale is connected.',
      );
    } catch (error) {
      throw UnreachableHostException(
        'Could not reach $normalizedBase ($error).',
      );
    }

    if (response.statusCode == 401 || response.statusCode == 403) {
      throw AuthenticationFailureException(
        'Open WebUI rejected the API token (HTTP ${response.statusCode}). '
        'Verify your Bearer token in Runtime Settings.',
      );
    }

    if (response.statusCode == 404 ||
        response.statusCode == 502 ||
        response.statusCode == 503 ||
        response.statusCode == 504) {
      throw UnreachableHostException(
        'Private SaaS endpoint unavailable (HTTP ${response.statusCode}). '
        'Ensure the URL points to Open WebUI and Ollama is connected.',
      );
    }

    if (response.statusCode < 200 || response.statusCode >= 300) {
      throw InvalidModelResultException(
        'Open WebUI returned HTTP ${response.statusCode}. Check that model '
        '"${config.modelName.trim()}" is pulled in Ollama.',
      );
    }

    final matches = RedactionValidator.parseAndValidateEnvelope(
      rawResponseBody: response.body,
      sourceNotice: noticeText,
      requestedTypes: selectedTypes.toSet(),
    );

    final occurrences = RedactionValidator.expandOccurrences(
      sourceNotice: noticeText,
      matches: matches,
    );

    final validatedOutputJson = const JsonEncoder.withIndent('  ').convert(
      <String, dynamic>{
        'redactions': matches.map((m) => m.toJson()).toList(),
      },
    );

    return RedactionAnalysisResult(
      sourceNotice: noticeText,
      inputPayloadJson: inputPayloadJson,
      validatedOutputJson: validatedOutputJson,
      matches: matches,
      occurrences: occurrences,
    );
  }
}
