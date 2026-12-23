import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../models/redaction_models.dart';
import '../services/open_webui_service.dart';
import '../services/redaction_validator.dart';
import 'settings_sheet.dart';

class SampleNoticeFixture {
  const SampleNoticeFixture({
    required this.label,
    required this.noticeText,
  });

  final String label;
  final String noticeText;
}

class RedactionHomeScreen extends StatefulWidget {
  const RedactionHomeScreen({
    super.key,
    this.service,
  });

  final OpenWebUiService? service;

  @override
  State<RedactionHomeScreen> createState() => _RedactionHomeScreenState();
}

class _RedactionHomeScreenState extends State<RedactionHomeScreen> {
  static const List<SampleNoticeFixture> _fixtures = <SampleNoticeFixture>[
    SampleNoticeFixture(
      label: 'Sample 1 (Appendix A)',
      noticeText:
          'Contact Aina Rahman at aina@example.com or 012-000 0000.',
    ),
    SampleNoticeFixture(
      label: 'Sample 2 (Repeated Spans)',
      noticeText:
          ' Bursary Briefing Notice: Students with pending forms must email '
          'Hafiz Zulkifli at hafiz.zul@campus.edu.my before Friday. Walk-in '
          'queries for Hafiz Zulkifli can also reach 019-445 8821 or the '
          'faculty desk at 03-5544 2000.',
    ),
    SampleNoticeFixture(
      label: 'Sample 3 (No PII)',
      noticeText:
          'Main Library Notice: Study rooms on Level 3 will close at 10:00 PM '
          'this Saturday for air-conditioning maintenance.',
    ),
  ];

  final _formKey = GlobalKey<FormState>();
  late final OpenWebUiService _service;
  late final TextEditingController _noticeController;

  RuntimeConfig _config = const RuntimeConfig();
  final Set<EntityType> _selectedTypes = <EntityType>{
    EntityType.name,
    EntityType.email,
    EntityType.phone,
  };

  bool _isLoading = false;
  RedactionServiceException? _activeError;
  RedactionAnalysisResult? _result;

  @override
  void initState() {
    super.initState();
    _service = widget.service ?? OpenWebUiService();
    _noticeController = TextEditingController(
      text: _fixtures.first.noticeText,
    );
  }

  @override
  void dispose() {
    _noticeController.dispose();
    super.dispose();
  }

  Future<void> _openSettings() async {
    final updated = await showModalBottomSheet<RuntimeConfig>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      builder: (_) => RuntimeSettingsSheet(initialConfig: _config),
    );
    if (updated != null && mounted) {
      setState(() {
        _config = updated;
        _activeError = null;
      });
    }
  }

  void _loadFixture(SampleNoticeFixture fixture) {
    setState(() {
      _noticeController.text = fixture.noticeText.trim();
      _result = null;
      _activeError = null;
    });
  }

  Future<void> _runRedactionScan() async {
    if (!_formKey.currentState!.validate()) return;
    if (_selectedTypes.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Select at least one entity type to mask.'),
        ),
      );
      return;
    }

    FocusScope.of(context).unfocus();
    setState(() {
      _isLoading = true;
      _activeError = null;
    });

    try {
      final orderedTypes = EntityType.values
          .where(_selectedTypes.contains)
          .toList(growable: false);
      final analysis = await _service.analyzeNotice(
        config: _config,
        noticeText: _noticeController.text.trim(),
        selectedTypes: orderedTypes,
      );
      if (!mounted) return;
      setState(() {
        _result = analysis;
      });
    } on RedactionServiceException catch (error) {
      if (!mounted) return;
      setState(() {
        _activeError = error;
        _result = null;
      });
    } catch (unexpected) {
      if (!mounted) return;
      setState(() {
        _activeError = InvalidModelResultException(
          'Unexpected processing error: $unexpected',
        );
        _result = null;
      });
    } finally {
      if (mounted) {
        setState(() {
          _isLoading = false;
        });
      }
    }
  }

  Future<void> _copyMaskedText(String maskedText) async {
    await Clipboard.setData(ClipboardData(text: maskedText));
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      const SnackBar(
        content: Text('Confirmed masked notice copied to clipboard.'),
      ),
    );
  }

  void _setAllConfirmations(bool confirmed) {
    final current = _result;
    if (current == null) return;
    setState(() {
      for (final item in current.occurrences) {
        item.confirmed = confirmed;
      }
    });
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final result = _result;
    final maskedPreview = result == null
        ? null
        : buildMaskedNotice(result.sourceNotice, result.occurrences);

    return Scaffold(
      appBar: AppBar(
        title: const Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: <Widget>[
            Text(
              'Notice Redaction Review',
              style: TextStyle(fontWeight: FontWeight.w700, fontSize: 18),
            ),
            Text(
              'ITT632 Private SaaS • Option 4 Workflow',
              style: TextStyle(fontSize: 12),
            ),
          ],
        ),
        actions: <Widget>[
          Padding(
            padding: const EdgeInsets.only(right: 8),
            child: FilledButton.tonalIcon(
              onPressed: _openSettings,
              icon: Icon(
                _config.isConfigured
                    ? Icons.verified_user_outlined
                    : Icons.settings_outlined,
                size: 18,
              ),
              label: Text(_config.isConfigured ? 'SaaS Ready' : 'Configure'),
            ),
          ),
        ],
      ),
      body: SafeArea(
        child: ListView(
          padding: const EdgeInsets.all(16),
          children: <Widget>[
            _buildConnectionBanner(theme),
            const SizedBox(height: 14),
            _buildInputFormCard(theme),
            if (_isLoading) ...<Widget>[
              const SizedBox(height: 16),
              _buildLoadingCard(theme),
            ],
            if (_activeError != null) ...<Widget>[
              const SizedBox(height: 16),
              _buildErrorCard(theme, _activeError!),
            ],
            if (result != null && !_isLoading) ...<Widget>[
              const SizedBox(height: 16),
              _buildReviewOccurrencesCard(theme, result),
              const SizedBox(height: 16),
              _buildMaskedPreviewCard(theme, result, maskedPreview!),
              const SizedBox(height: 16),
              _buildContractInspectorCard(theme, result),
            ],
          ],
        ),
      ),
    );
  }

  Widget _buildConnectionBanner(ThemeData theme) {
    final configured = _config.isConfigured;
    final bgColor = configured
        ? theme.colorScheme.primaryContainer.withValues(alpha: 0.55)
        : theme.colorScheme.tertiaryContainer.withValues(alpha: 0.65);

    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
      decoration: BoxDecoration(
        color: bgColor,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(
          color: configured
              ? theme.colorScheme.primary.withValues(alpha: 0.35)
              : theme.colorScheme.tertiary.withValues(alpha: 0.45),
        ),
      ),
      child: Row(
        children: <Widget>[
          Icon(
            configured ? Icons.cloud_done_outlined : Icons.info_outline,
            color: configured
                ? theme.colorScheme.primary
                : theme.colorScheme.onTertiaryContainer,
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: <Widget>[
                Text(
                  configured
                      ? 'Endpoint: ${_config.serviceUrl}  •  Model: ${_config.modelName}'
                      : 'Runtime configuration required before scanning',
                  style: theme.textTheme.bodyMedium?.copyWith(
                    fontWeight: FontWeight.w600,
                  ),
                ),
                Text(
                  _config.forceInvalidOutputForDemo
                      ? 'Warning: Invalid-output test mode is ON in Settings.'
                      : configured
                          ? 'Bearer token loaded in memory (hidden for security).'
                          : 'Tap "Configure" to set Open WebUI Tailscale URL and API token.',
                  style: theme.textTheme.bodySmall,
                ),
              ],
            ),
          ),
          TextButton(
            onPressed: _openSettings,
            child: const Text('Edit'),
          ),
        ],
      ),
    );
  }

  Widget _buildInputFormCard(ThemeData theme) {
    return Card(
      elevation: 0,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(14),
        side: BorderSide(color: theme.colorScheme.outlineVariant),
      ),
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Form(
          key: _formKey,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: <Widget>[
              Row(
                children: <Widget>[
                  CircleAvatar(
                    radius: 13,
                    backgroundColor: theme.colorScheme.primary,
                    foregroundColor: theme.colorScheme.onPrimary,
                    child: const Text(
                      '1',
                      style:
                          TextStyle(fontSize: 12, fontWeight: FontWeight.bold),
                    ),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Text(
                      'Sample Notice & Entity Types',
                      style: theme.textTheme.titleMedium?.copyWith(
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                  ),
                  TextButton.icon(
                    onPressed: _isLoading
                        ? null
                        : () {
                            setState(() {
                              _noticeController.clear();
                              _result = null;
                              _activeError = null;
                            });
                          },
                    icon: const Icon(Icons.clear_all, size: 18),
                    label: const Text('Clear'),
                  ),
                ],
              ),
              const SizedBox(height: 8),
              SingleChildScrollView(
                scrollDirection: Axis.horizontal,
                child: Row(
                  children: _fixtures
                      .map(
                        (fixture) => Padding(
                          padding: const EdgeInsets.only(right: 8),
                          child: ActionChip(
                            avatar: const Icon(Icons.description_outlined,
                                size: 16),
                            label: Text(fixture.label),
                            onPressed:
                                _isLoading ? null : () => _loadFixture(fixture),
                          ),
                        ),
                      )
                      .toList(),
                ),
              ),
              const SizedBox(height: 12),
              TextFormField(
                controller: _noticeController,
                minLines: 3,
                maxLines: 6,
                enabled: !_isLoading,
                decoration: const InputDecoration(
                  labelText: 'Fictional Campus Notice',
                  hintText:
                      'Paste a fictional notice containing names, emails, or phone numbers...',
                  border: OutlineInputBorder(),
                  alignLabelWithHint: true,
                ),
                validator: (value) {
                  if (value == null || value.trim().isEmpty) {
                    return 'Paste or enter a sample notice before scanning.';
                  }
                  return null;
                },
              ),
              const SizedBox(height: 14),
              Text(
                'Personal Information Types to Mask:',
                style: theme.textTheme.labelLarge,
              ),
              const SizedBox(height: 8),
              Wrap(
                spacing: 8,
                runSpacing: 8,
                children: EntityType.values.map((type) {
                  final selected = _selectedTypes.contains(type);
                  return FilterChip(
                    selected: selected,
                    label: Text('${type.displayLabel} (${type.placeholderTag})'),
                    onSelected: _isLoading
                        ? null
                        : (val) {
                            setState(() {
                              if (val) {
                                _selectedTypes.add(type);
                              } else {
                                _selectedTypes.remove(type);
                              }
                            });
                          },
                  );
                }).toList(),
              ),
              const SizedBox(height: 16),
              SizedBox(
                width: double.infinity,
                child: FilledButton.icon(
                  onPressed: _isLoading ? null : _runRedactionScan,
                  icon: const Icon(Icons.manage_search),
                  label: const Padding(
                    padding: EdgeInsets.symmetric(vertical: 12),
                    child: Text(
                      'Identify Personal Information',
                      style:
                          TextStyle(fontWeight: FontWeight.w600, fontSize: 15),
                    ),
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildLoadingCard(ThemeData theme) {
    return Card(
      elevation: 0,
      color: theme.colorScheme.secondaryContainer.withValues(alpha: 0.45),
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
      child: const Padding(
        padding: EdgeInsets.all(20),
        child: Row(
          children: <Widget>[
            SizedBox(
              width: 24,
              height: 24,
              child: CircularProgressIndicator(strokeWidth: 2.8),
            ),
            SizedBox(width: 16),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: <Widget>[
                  Text(
                    'Running LLM inference on Private SaaS...',
                    style: TextStyle(fontWeight: FontWeight.w700),
                  ),
                  SizedBox(height: 2),
                  Text(
                    'Sending authenticated POST /api/chat/completions to Open WebUI '
                    'and validating structured JSON output.',
                    style: TextStyle(fontSize: 12),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildErrorCard(ThemeData theme, RedactionServiceException error) {
    final IconData icon = switch (error.kind) {
      FailureKind.unreachableHost => Icons.wifi_off_rounded,
      FailureKind.authenticationFailure => Icons.lock_person_outlined,
      FailureKind.invalidModelResult => Icons.error_outline_rounded,
    };

    return Card(
      elevation: 0,
      color: theme.colorScheme.errorContainer,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(14),
        side: BorderSide(color: theme.colorScheme.error),
      ),
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: <Widget>[
            Row(
              children: <Widget>[
                Icon(icon, color: theme.colorScheme.onErrorContainer),
                const SizedBox(width: 10),
                Expanded(
                  child: Text(
                    error.title,
                    style: theme.textTheme.titleMedium?.copyWith(
                      color: theme.colorScheme.onErrorContainer,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 8),
            Text(
              error.message,
              style: theme.textTheme.bodyMedium?.copyWith(
                color: theme.colorScheme.onErrorContainer,
              ),
            ),
            const SizedBox(height: 12),
            Row(
              mainAxisAlignment: MainAxisAlignment.end,
              children: <Widget>[
                OutlinedButton.icon(
                  onPressed: _openSettings,
                  icon: const Icon(Icons.settings_outlined, size: 18),
                  label: const Text('Check Settings'),
                ),
                const SizedBox(width: 10),
                FilledButton.icon(
                  onPressed: _runRedactionScan,
                  icon: const Icon(Icons.refresh, size: 18),
                  label: const Text('Retry'),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildReviewOccurrencesCard(
    ThemeData theme,
    RedactionAnalysisResult result,
  ) {
    final totalCount = result.occurrences.length;
    final confirmedCount =
        result.occurrences.where((item) => item.confirmed).length;

    return Card(
      elevation: 0,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(14),
        side: BorderSide(color: theme.colorScheme.outlineVariant),
      ),
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: <Widget>[
            Row(
              children: <Widget>[
                CircleAvatar(
                  radius: 13,
                  backgroundColor: theme.colorScheme.primary,
                  foregroundColor: theme.colorScheme.onPrimary,
                  child: const Text(
                    '2',
                    style: TextStyle(fontSize: 12, fontWeight: FontWeight.bold),
                  ),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: Text(
                    'Confirm Detected Spans ($confirmedCount / $totalCount)',
                    style: theme.textTheme.titleMedium?.copyWith(
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 6),
            Text(
              totalCount == 0
                  ? 'Validated result returned an empty redactions[] list. '
                    'No matching personal information spans were detected.'
                  : 'Review each occurrence matched against the original notice. '
                    'Only confirmed spans will be masked in the preview.',
              style: theme.textTheme.bodySmall?.copyWith(
                color: theme.colorScheme.onSurfaceVariant,
              ),
            ),
            if (totalCount > 0) ...<Widget>[
              const SizedBox(height: 10),
              Row(
                children: <Widget>[
                  TextButton.icon(
                    onPressed: () => _setAllConfirmations(true),
                    icon: const Icon(Icons.select_all, size: 18),
                    label: const Text('Confirm All'),
                  ),
                  const SizedBox(width: 8),
                  TextButton.icon(
                    onPressed: () => _setAllConfirmations(false),
                    icon: const Icon(Icons.deselect, size: 18),
                    label: const Text('Unselect All'),
                  ),
                ],
              ),
              const Divider(),
              ...result.occurrences.map((occurrence) {
                return CheckboxListTile(
                  value: occurrence.confirmed,
                  contentPadding: EdgeInsets.zero,
                  controlAffinity: ListTileControlAffinity.leading,
                  onChanged: (val) {
                    setState(() {
                      occurrence.confirmed = val ?? false;
                    });
                  },
                  title: Wrap(
                    spacing: 8,
                    crossAxisAlignment: WrapCrossAlignment.center,
                    children: <Widget>[
                      _buildTypeBadge(theme, occurrence.type),
                      Text(
                        occurrence.exactText,
                        style: const TextStyle(fontWeight: FontWeight.w700),
                      ),
                      if (occurrence.totalForSpan > 1)
                        Chip(
                          visualDensity: VisualDensity.compact,
                          label: Text(
                            'Occurrence ${occurrence.occurrenceNumber} of '
                            '${occurrence.totalForSpan}',
                            style: const TextStyle(fontSize: 11),
                          ),
                        ),
                    ],
                  ),
                  subtitle: Padding(
                    padding: const EdgeInsets.only(top: 4),
                    child: Text(
                      'Span [${occurrence.startIndex}..${occurrence.endIndex}]: '
                      '${occurrence.contextPreview(result.sourceNotice)}',
                      style: theme.textTheme.bodySmall?.copyWith(
                        fontFamily: 'monospace',
                      ),
                    ),
                  ),
                );
              }),
            ],
          ],
        ),
      ),
    );
  }

  Widget _buildTypeBadge(ThemeData theme, EntityType type) {
    final (Color bg, Color fg) = switch (type) {
      EntityType.name => (Colors.indigo.shade100, Colors.indigo.shade900),
      EntityType.email => (Colors.teal.shade100, Colors.teal.shade900),
      EntityType.phone => (Colors.amber.shade100, Colors.amber.shade900),
    };

    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
      decoration: BoxDecoration(
        color: bg,
        borderRadius: BorderRadius.circular(6),
      ),
      child: Text(
        type.apiValue.toUpperCase(),
        style: TextStyle(
          color: fg,
          fontSize: 11,
          fontWeight: FontWeight.w800,
          letterSpacing: 0.5,
        ),
      ),
    );
  }

  Widget _buildMaskedPreviewCard(
    ThemeData theme,
    RedactionAnalysisResult result,
    String maskedPreview,
  ) {
    return Card(
      elevation: 0,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(14),
        side: BorderSide(color: theme.colorScheme.primary, width: 1.3),
      ),
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: <Widget>[
            Row(
              children: <Widget>[
                CircleAvatar(
                  radius: 13,
                  backgroundColor: theme.colorScheme.primary,
                  foregroundColor: theme.colorScheme.onPrimary,
                  child: const Text(
                    '3',
                    style: TextStyle(fontSize: 12, fontWeight: FontWeight.bold),
                  ),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: Text(
                    'Masked Notice Preview',
                    style: theme.textTheme.titleMedium?.copyWith(
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 12),
            Container(
              width: double.infinity,
              padding: const EdgeInsets.all(14),
              decoration: BoxDecoration(
                color: theme.colorScheme.surfaceContainerHighest
                    .withValues(alpha: 0.5),
                borderRadius: BorderRadius.circular(10),
              ),
              child: SelectableText(
                maskedPreview,
                style: theme.textTheme.bodyLarge?.copyWith(height: 1.45),
              ),
            ),
            const SizedBox(height: 14),
            SizedBox(
              width: double.infinity,
              child: FilledButton.icon(
                onPressed: () => _copyMaskedText(maskedPreview),
                icon: const Icon(Icons.copy_rounded),
                label: const Text('Confirm & Copy Masked Notice'),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildContractInspectorCard(
    ThemeData theme,
    RedactionAnalysisResult result,
  ) {
    return Card(
      elevation: 0,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(14),
        side: BorderSide(color: theme.colorScheme.outlineVariant),
      ),
      child: ExpansionTile(
        leading: const Icon(Icons.data_object_rounded),
        title: const Text(
          'Structured JSON Contract (Validated)',
          style: TextStyle(fontWeight: FontWeight.w600, fontSize: 14),
        ),
        subtitle: const Text(
          'View request payload and validated choices[0].message.content',
          style: TextStyle(fontSize: 12),
        ),
        childrenPadding: const EdgeInsets.fromLTRB(16, 0, 16, 16),
        children: <Widget>[
          Align(
            alignment: Alignment.centerLeft,
            child: Text(
              'Structured Input Sent:',
              style: theme.textTheme.labelMedium
                  ?.copyWith(fontWeight: FontWeight.bold),
            ),
          ),
          const SizedBox(height: 6),
          Container(
            width: double.infinity,
            padding: const EdgeInsets.all(10),
            decoration: BoxDecoration(
              color: theme.colorScheme.surfaceContainerHighest,
              borderRadius: BorderRadius.circular(8),
            ),
            child: SelectableText(
              result.inputPayloadJson,
              style: const TextStyle(fontFamily: 'monospace', fontSize: 12),
            ),
          ),
          const SizedBox(height: 12),
          Align(
            alignment: Alignment.centerLeft,
            child: Text(
              'Validated Structured Output:',
              style: theme.textTheme.labelMedium
                  ?.copyWith(fontWeight: FontWeight.bold),
            ),
          ),
          const SizedBox(height: 6),
          Container(
            width: double.infinity,
            padding: const EdgeInsets.all(10),
            decoration: BoxDecoration(
              color: theme.colorScheme.surfaceContainerHighest,
              borderRadius: BorderRadius.circular(8),
            ),
            child: SelectableText(
              result.validatedOutputJson,
              style: const TextStyle(fontFamily: 'monospace', fontSize: 12),
            ),
          ),
        ],
      ),
    );
  }
}
