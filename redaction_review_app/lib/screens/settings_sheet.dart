import 'package:flutter/material.dart';

import '../models/redaction_models.dart';

class RuntimeSettingsSheet extends StatefulWidget {
  const RuntimeSettingsSheet({
    super.key,
    required this.initialConfig,
  });

  final RuntimeConfig initialConfig;

  @override
  State<RuntimeSettingsSheet> createState() => _RuntimeSettingsSheetState();
}

class _RuntimeSettingsSheetState extends State<RuntimeSettingsSheet> {
  final _formKey = GlobalKey<FormState>();
  late final TextEditingController _urlController;
  late final TextEditingController _tokenController;
  late final TextEditingController _modelController;
  late bool _forceInvalidOutputForDemo;
  bool _obscureToken = true;

  @override
  void initState() {
    super.initState();
    _urlController =
        TextEditingController(text: widget.initialConfig.serviceUrl);
    _tokenController =
        TextEditingController(text: widget.initialConfig.apiToken);
    _modelController =
        TextEditingController(text: widget.initialConfig.modelName);
    _forceInvalidOutputForDemo = widget.initialConfig.forceInvalidOutputForDemo;
  }

  @override
  void dispose() {
    _urlController.dispose();
    _tokenController.dispose();
    _modelController.dispose();
    super.dispose();
  }

  void _save() {
    if (!_formKey.currentState!.validate()) return;

    final updated = RuntimeConfig(
      serviceUrl: _urlController.text.trim(),
      apiToken: _tokenController.text.trim(),
      modelName: _modelController.text.trim(),
      forceInvalidOutputForDemo: _forceInvalidOutputForDemo,
    );
    Navigator.of(context).pop(updated);
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final bottomInset = MediaQuery.of(context).viewInsets.bottom;

    return Padding(
      padding: EdgeInsets.fromLTRB(20, 20, 20, bottomInset + 24),
      child: SingleChildScrollView(
        child: Form(
          key: _formKey,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: <Widget>[
              Row(
                children: <Widget>[
                  Icon(Icons.tune_rounded, color: theme.colorScheme.primary),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Text(
                      'Runtime SaaS Configuration',
                      style: theme.textTheme.titleLarge?.copyWith(
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                  ),
                  IconButton(
                    onPressed: () => Navigator.of(context).pop(),
                    icon: const Icon(Icons.close),
                    tooltip: 'Close',
                  ),
                ],
              ),
              const SizedBox(height: 6),
              Text(
                'Configure your private Open WebUI endpoint and Bearer token '
                'at runtime. Credentials are kept in memory only and never '
                'hard-coded in source files.',
                style: theme.textTheme.bodySmall?.copyWith(
                  color: theme.colorScheme.onSurfaceVariant,
                ),
              ),
              const SizedBox(height: 18),
              TextFormField(
                controller: _urlController,
                keyboardType: TextInputType.url,
                decoration: const InputDecoration(
                  labelText: 'Open WebUI Service URL',
                  hintText: 'http://100.x.y.z:3000',
                  prefixIcon: Icon(Icons.lan_outlined),
                  border: OutlineInputBorder(),
                  helperText:
                      'Use your host laptop Tailscale IP and port 3000.',
                ),
                validator: (value) {
                  if (value == null || value.trim().isEmpty) {
                    return 'Enter the Open WebUI service URL.';
                  }
                  return null;
                },
              ),
              const SizedBox(height: 16),
              TextFormField(
                controller: _tokenController,
                obscureText: _obscureToken,
                enableSuggestions: false,
                autocorrect: false,
                decoration: InputDecoration(
                  labelText: 'API Bearer Token',
                  hintText: 'Paste designated Open WebUI token',
                  prefixIcon: const Icon(Icons.vpn_key_outlined),
                  border: const OutlineInputBorder(),
                  helperText:
                      'Keep token masked when taking report screenshots.',
                  suffixIcon: IconButton(
                    onPressed: () {
                      setState(() {
                        _obscureToken = !_obscureToken;
                      });
                    },
                    tooltip: _obscureToken ? 'Show token' : 'Hide token',
                    icon: Icon(
                      _obscureToken
                          ? Icons.visibility_off_outlined
                          : Icons.visibility_outlined,
                    ),
                  ),
                ),
                validator: (value) {
                  if (value == null || value.trim().isEmpty) {
                    return 'Enter the API Bearer token.';
                  }
                  return null;
                },
              ),
              const SizedBox(height: 16),
              TextFormField(
                controller: _modelController,
                decoration: const InputDecoration(
                  labelText: 'Ollama Model ID',
                  hintText: 'qwen2.5:3b',
                  prefixIcon: Icon(Icons.memory_outlined),
                  border: OutlineInputBorder(),
                ),
                validator: (value) {
                  if (value == null || value.trim().isEmpty) {
                    return 'Enter the Ollama model name (e.g. qwen2.5:3b).';
                  }
                  return null;
                },
              ),
              const SizedBox(height: 14),
              Container(
                decoration: BoxDecoration(
                  color: theme.colorScheme.surfaceContainerHighest
                      .withValues(alpha: 0.45),
                  borderRadius: BorderRadius.circular(12),
                  border: Border.all(color: theme.colorScheme.outlineVariant),
                ),
                child: SwitchListTile(
                  title: const Text(
                    'Test Failure Case: Invalid Model Output',
                    style: TextStyle(fontSize: 14, fontWeight: FontWeight.w600),
                  ),
                  subtitle: const Text(
                    'Sends a live request instructing the LLM to reply in '
                    'plain text instead of JSON so you can demonstrate '
                    'schema validation failure handling.',
                    style: TextStyle(fontSize: 12),
                  ),
                  value: _forceInvalidOutputForDemo,
                  onChanged: (val) {
                    setState(() {
                      _forceInvalidOutputForDemo = val;
                    });
                  },
                ),
              ),
              const SizedBox(height: 20),
              SizedBox(
                width: double.infinity,
                child: FilledButton.icon(
                  onPressed: _save,
                  icon: const Icon(Icons.check_circle_outline),
                  label: const Text('Apply Runtime Configuration'),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
