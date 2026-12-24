import 'dart:async';

// ignore: deprecated_member_use
import 'package:flutter/material.dart';

import '../ai/external_api.dart';
import '../ai/external_api_settings.dart';
import '../l10n/app_localizations.dart';
import '../theme/app_theme.dart';
import '../theme/expressive_metrics.dart';
import '../util/haptics.dart';
import 'expressive_components.dart';

/// Sets up external providers: pick one, enter the key, load its models.
///
/// A saved key is never shown again. The field only says that there is one.
class ExternalApiForm extends StatefulWidget {
  const ExternalApiForm({required this.settings, super.key});

  final ExternalApiSettings settings;

  @override
  State<ExternalApiForm> createState() => _ExternalApiFormState();
}

class _ExternalApiFormState extends State<ExternalApiForm> {
  late ExternalProvider _provider = ExternalProvider.all.firstWhere(
    (provider) => widget.settings.connection(provider.id) != null,
    orElse: () => ExternalProvider.all.first,
  );
  final TextEditingController _key = TextEditingController();
  late final TextEditingController _url = TextEditingController(
    text: _savedUrl,
  );

  String get _savedUrl =>
      '${widget.settings.connection(ExternalProvider.custom.id)?.baseUrl ?? ''}';

  @override
  void dispose() {
    _key.dispose();
    _url.dispose();
    super.dispose();
  }

  void _pick(ExternalProvider provider) {
    if (provider.id == _provider.id) return;
    Haptics.select();
    // A key typed for one provider must not be sent to another.
    _key.clear();
    widget.settings.clearError();
    setState(() => _provider = provider);
  }

  Future<void> _save() async {
    FocusManager.instance.primaryFocus?.unfocus();
    final saved = await widget.settings.save(
      _provider,
      key: _key.text,
      url: _url.text,
    );
    if (!mounted) return;
    if (saved) {
      Haptics.success();
      _key.clear();
      _url.text = _savedUrl;
    } else {
      Haptics.warning();
    }
  }

  Future<void> _remove() async {
    Haptics.tap();
    await widget.settings.remove(_provider);
    if (!mounted) return;
    _key.clear();
    if (_provider.isCustom) _url.clear();
  }

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: widget.settings,
    builder: (context, _) {
      final scheme = context.scheme;
      final l10n = context.l10n;
      final settings = widget.settings;
      final connection = settings.connection(_provider.id);
      final hasKey = connection?.apiKey != null;
      final error = settings.error;
      return Padding(
        padding: const EdgeInsets.symmetric(
          vertical: ExpressiveMetrics.spacingS,
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Wrap(
              spacing: ExpressiveMetrics.spacingS,
              runSpacing: ExpressiveMetrics.spacingS,
              children: [
                for (final provider in ExternalProvider.all)
                  _ProviderChip(
                    label: l10n.t(provider.name),
                    selected: provider.id == _provider.id,
                    connected: settings.connection(provider.id) != null,
                    onTap: settings.busy ? null : () => _pick(provider),
                  ),
              ],
            ),
            const SizedBox(height: ExpressiveMetrics.spacingM),
            SmoothSize(
              child: _provider.isCustom
                  ? Padding(
                      padding: const EdgeInsets.only(
                        bottom: ExpressiveMetrics.spacingM,
                      ),
                      child: _Field(
                        controller: _url,
                        label: l10n.t('API URL'),
                        hint: 'https://api.example.com/v1',
                        keyboardType: TextInputType.url,
                      ),
                    )
                  : const SizedBox(width: double.infinity),
            ),
            _Field(
              controller: _key,
              label: l10n.t('API Key'),
              hint: hasKey
                  ? l10n.t('Saved. Enter a new key to replace it.')
                  : l10n.t('Enter your API key'),
              secret: true,
              onSubmitted: () => unawaited(_save()),
            ),
            const SizedBox(height: ExpressiveMetrics.spacingS),
            Text(
              l10n.t(
                'Chats, images and requests for lessons go to this provider when you use its models, and it may charge you. Your key is stored encrypted on this device.',
              ),
              style: ExpressiveMetrics.caption(context).copyWith(height: 1.4),
            ),
            SmoothSize(
              child: error != null || connection != null
                  ? Padding(
                      padding: const EdgeInsets.only(
                        top: ExpressiveMetrics.spacingM,
                      ),
                      child: Text(
                        error != null
                            ? l10n.t(error)
                            : l10n.t('{count} models available', {
                                'count': connection!.models.length,
                              }),
                        style: ExpressiveMetrics.subtitle(context).copyWith(
                          color: error != null ? scheme.error : scheme.primary,
                        ),
                      ),
                    )
                  : const SizedBox(width: double.infinity),
            ),
            const SizedBox(height: ExpressiveMetrics.spacingM),
            Row(
              children: [
                Expanded(
                  child: FilledButton(
                    onPressed: settings.busy ? null : () => unawaited(_save()),
                    style: expressivePrimaryButton(
                      context,
                      height: ExpressiveMetrics.minTouchTarget,
                      fontSize: 15,
                    ),
                    child: settings.busy
                        ? SizedBox.square(
                            dimension: 20,
                            child: CircularProgressIndicator(
                              strokeWidth: 2.5,
                              color: scheme.onPrimary,
                            ),
                          )
                        : FittedBox(
                            fit: BoxFit.scaleDown,
                            child: Text(l10n.t('Save and load models')),
                          ),
                  ),
                ),
                if (connection != null) ...[
                  const SizedBox(width: ExpressiveMetrics.spacingS),
                  IconButton(
                    tooltip: l10n.t('Remove provider and key'),
                    onPressed: settings.busy
                        ? null
                        : () => unawaited(_remove()),
                    icon: const Icon(Icons.delete_outline_rounded),
                    style: IconButton.styleFrom(
                      foregroundColor: scheme.error,
                      fixedSize: const Size.square(
                        ExpressiveMetrics.minTouchTarget,
                      ),
                    ),
                  ),
                ],
              ],
            ),
          ],
        ),
      );
    },
  );
}

class _ProviderChip extends StatelessWidget {
  const _ProviderChip({
    required this.label,
    required this.selected,
    required this.connected,
    required this.onTap,
  });

  final String label;
  final bool selected;

  /// A key is saved and the models are loaded.
  final bool connected;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final scheme = context.scheme;
    final x = ExpressiveColors.of(context);
    final foreground = selected ? scheme.onPrimary : x.ink;
    return Semantics(
      button: true,
      selected: selected,
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: onTap,
        child: AnimatedContainer(
          duration: MediaQuery.disableAnimationsOf(context)
              ? Duration.zero
              : const Duration(milliseconds: 240),
          curve: Curves.easeOutCubic,
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
          decoration: BoxDecoration(
            color: selected ? scheme.primary : x.tileAlt,
            borderRadius: BorderRadius.circular(
              selected ? ExpressiveMetrics.radiusL : ExpressiveMetrics.radiusS,
            ),
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              if (connected) ...[
                Icon(Icons.check_rounded, size: 15, color: foreground),
                const SizedBox(width: ExpressiveMetrics.spacingXS),
              ],
              Flexible(
                child: Text(
                  label,
                  style: TextStyle(
                    color: foreground,
                    fontSize: 13,
                    height: 1.2,
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _Field extends StatelessWidget {
  const _Field({
    required this.controller,
    required this.label,
    required this.hint,
    this.secret = false,
    this.keyboardType,
    this.onSubmitted,
  });

  final TextEditingController controller;
  final String label;
  final String hint;
  final bool secret;
  final TextInputType? keyboardType;
  final VoidCallback? onSubmitted;

  @override
  Widget build(BuildContext context) {
    final scheme = context.scheme;
    return TextField(
      controller: controller,
      obscureText: secret,
      // Keeps the key out of the keyboard's dictionary and suggestions.
      autocorrect: false,
      enableSuggestions: false,
      keyboardType: keyboardType,
      onSubmitted: onSubmitted == null ? null : (_) => onSubmitted!(),
      style: TextStyle(color: scheme.onSurface, fontSize: 14),
      decoration: InputDecoration(
        labelText: label,
        hintText: hint,
        floatingLabelBehavior: FloatingLabelBehavior.always,
        filled: true,
        fillColor: ExpressiveColors.of(
          context,
        ).tileAlt.withValues(alpha: 0.45),
        contentPadding: const EdgeInsets.symmetric(
          horizontal: ExpressiveMetrics.spacingL,
          vertical: ExpressiveMetrics.spacingM,
        ),
        // An underline border keeps the label inside the filled area.
        border: const UnderlineInputBorder(
          borderRadius: ExpressiveMetrics.borderRadiusM,
          borderSide: BorderSide.none,
        ),
      ),
    );
  }
}
