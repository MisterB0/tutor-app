// ignore: deprecated_member_use
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../ai/model_catalog.dart';
import '../l10n/app_localizations.dart';
import '../theme/app_theme.dart';

/// Measures a downloaded model with each backend and speculative decoding on
/// and off. Android writes the full report to a file.
class ModelTestScreen extends StatefulWidget {
  const ModelTestScreen({required this.models, super.key});

  /// The installed models.
  final List<ModelDescriptor> models;

  @override
  State<ModelTestScreen> createState() => _ModelTestScreenState();
}

class _ModelTestScreenState extends State<ModelTestScreen> {
  static const MethodChannel _channel = MethodChannel('app.tutor/model_test');

  late String? _modelId = widget.models.firstOrNull?.id;
  bool _running = false;
  int _done = 0;
  int _total = 0;
  String _step = '';
  String? _path;
  String? _json;
  String? _error;

  @override
  void initState() {
    super.initState();
    _channel.setMethodCallHandler((call) async {
      if (call.method != 'progress' || !mounted) return;
      final value = call.arguments as Map<Object?, Object?>;
      setState(() {
        _done = value['done'] as int;
        _total = value['total'] as int;
        _step = value['label'] as String;
      });
    });
  }

  @override
  void dispose() {
    _channel.setMethodCallHandler(null);
    super.dispose();
  }

  Future<void> _start() async {
    setState(() {
      _running = true;
      _done = 0;
      _total = 0;
      _step = '';
      _path = null;
      _json = null;
      _error = null;
    });
    try {
      final result = await _channel.invokeMapMethod<String, String>(
        'run',
        _modelId,
      );
      if (!mounted) return;
      setState(() {
        _path = result?['path'];
        _json = result?['json'];
      });
    } catch (error) {
      if (mounted) {
        setState(
          () => _error = error is PlatformException
              ? error.message
              : error.toString(),
        );
      }
    } finally {
      if (mounted) setState(() => _running = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final scheme = context.scheme;
    // Leaving would hide a test that still holds the model.
    return PopScope(
      canPop: !_running,
      child: Scaffold(
        appBar: AppBar(title: Text(l10n.t('Model Test'))),
        body: ListView(
          padding: const EdgeInsets.all(20),
          children: [
            Text(
              l10n.t(
                'Runs a few fixed prompts with different settings. This takes several minutes; keep the app open.',
              ),
            ),
            const SizedBox(height: 16),
            if (widget.models.isEmpty)
              Text(l10n.t('Download a model first.'))
            else
              RadioGroup<String>(
                groupValue: _modelId,
                onChanged: (value) {
                  if (!_running) setState(() => _modelId = value);
                },
                child: Column(
                  children: [
                    for (final model in widget.models)
                      RadioListTile<String>(
                        value: model.id,
                        title: Text(model.name),
                      ),
                  ],
                ),
              ),
            const SizedBox(height: 16),
            if (_running) ...[
              LinearProgressIndicator(
                value: _total == 0 ? null : _done / _total,
              ),
              const SizedBox(height: 10),
              Text(l10n.t('Testing {step}', {'step': _step})),
              const SizedBox(height: 10),
              OutlinedButton(
                onPressed: () => _channel.invokeMethod<void>('cancel'),
                child: Text(l10n.t('Cancel')),
              ),
            ] else
              FilledButton(
                onPressed: _modelId == null ? null : _start,
                child: Text(l10n.t('Start test')),
              ),
            if (_error != null) ...[
              const SizedBox(height: 16),
              Text(
                l10n.t('The test failed: {error}', {'error': _error!}),
                style: TextStyle(color: scheme.error),
              ),
            ],
            if (_path != null) ...[
              const SizedBox(height: 16),
              SelectableText(l10n.t('Saved to {path}', {'path': _path!})),
              const SizedBox(height: 10),
              OutlinedButton.icon(
                onPressed: () =>
                    const MethodChannel('app.tutor/share').invokeMethod<void>(
                      'shareText',
                      {'title': l10n.t('Model Test'), 'text': _json},
                    ),
                icon: const Icon(Icons.share_rounded),
                label: Text(l10n.t('Share results')),
              ),
              const SizedBox(height: 10),
              SelectableText(
                _json ?? '',
                style: const TextStyle(fontSize: 11, fontFamily: 'monospace'),
              ),
            ],
          ],
        ),
      ),
    );
  }
}
