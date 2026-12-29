import 'package:flutter/material.dart';
import 'package:url_launcher/url_launcher.dart';

import '../app_version.dart';
import '../controllers/app_settings_controller.dart';
import '../services/update_service.dart';
import '../theme/app_tokens.dart';
import '../widgets/app_header.dart';
import '../widgets/flw_logo.dart';
import '../widgets/surface_card.dart';

/// Sobre a app: versão, atualização para este telemóvel e propriedade.
class AboutView extends StatefulWidget {
  const AboutView({super.key});

  @override
  State<AboutView> createState() => _AboutViewState();
}

class _AboutViewState extends State<AboutView> {
  bool _checking = false;
  String _owner = AppVersion.owner;
  ({UpdateState state, Release? release, String owner})? _result;
  ({String model, String abi})? _device;
  double? _progress;
  String? _error;

  @override
  void initState() {
    super.initState();
    UpdateService.check().then((result) {
      if (mounted) setState(() => _owner = result.owner);
    });
  }

  Future<void> _check() async {
    setState(() {
      _checking = true;
      _result = null;
      _error = null;
    });
    final device = await UpdateService.device();
    final result = await UpdateService.check();
    if (!mounted) return;
    setState(() {
      _checking = false;
      _owner = result.owner;
      _device = device;
      _result = result;
    });
  }

  Future<void> _download(Release release) async {
    setState(() {
      _progress = 0;
      _error = null;
    });
    final error = await UpdateService.downloadAndInstall(release, (value) {
      if (mounted) setState(() => _progress = value);
    });
    if (!mounted) return;
    setState(() {
      _progress = null;
      _error = error;
    });
  }

  void _open(String url) =>
      launchUrl(Uri.parse(url), mode: LaunchMode.externalApplication);

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: AppColors.bgOf(context),
      body: SafeArea(
        child: Column(
          children: [
            const VidSnapAppBar(
              title: 'Sobre a app',
              trailing: SizedBox(width: 38),
            ),
            Expanded(
              child: ListView(
                padding: const EdgeInsets.all(AppSpacing.lg),
                children: [
                  const Center(child: FlwMark(size: 72)),
                  const SizedBox(height: AppSpacing.md),
                  const Center(child: FlwWordmark(fontSize: 22)),
                  const SizedBox(height: AppSpacing.xs),
                  Text(
                    'Versão ${AppVersion.name} • Build ${AppVersion.build}',
                    textAlign: TextAlign.center,
                    style: Theme.of(context).textTheme.bodySmall,
                  ),
                  const SizedBox(height: AppSpacing.xl),
                  _updateCard(context),
                  const SizedBox(height: AppSpacing.lg),
                  SurfaceCard(
                    child: Column(
                      children: [
                        _Row('Propriedade', _owner),
                        const CardDivider(),
                        const _Row(
                            'Ano de lançamento', '${AppVersion.releaseYear}'),
                        const CardDivider(),
                        ListTile(
                          title: const Text('Novidades e vantagens da app'),
                          trailing: const Icon(Icons.open_in_new_rounded,
                              size: 20),
                          onTap: () => _open(
                              '${AppSettingsController.instance.apiBaseUrl}/versoes'),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _updateCard(BuildContext context) {
    final result = _result;
    final release = result?.release;
    final newer = result?.state == UpdateState.available;
    // Uma versão mais antiga que a instalada o Android recusa: não se oferece.
    final canDownload = release != null &&
        release.build >= AppVersion.build &&
        UpdateService.canInstall;

    final (icon, color, title, detail) = switch (result?.state) {
      null => (
          Icons.system_update_rounded,
          AppColors.accentTextOf(context),
          'Atualizações',
          'Vê se há uma versão nova para o teu telemóvel.',
        ),
      UpdateState.current => (
          Icons.check_circle_outline_rounded,
          AppColors.accentTextOf(context),
          'Tens a versão mais recente.',
          null,
        ),
      UpdateState.available => (
          Icons.new_releases_outlined,
          AppColors.warn,
          'Versão ${release!.version} disponível',
          'Tens a ${AppVersion.name}.',
        ),
      UpdateState.unreachable => (
          Icons.wifi_off_rounded,
          AppColors.danger,
          'Não foi possível verificar.',
          'Verifica a ligação à Internet.',
        ),
    };

    return SurfaceCard(
      child: Padding(
        padding: const EdgeInsets.all(AppSpacing.lg),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              children: [
                Icon(icon, color: color, size: 28),
                const SizedBox(width: AppSpacing.md),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(title,
                          style: Theme.of(context).textTheme.titleMedium),
                      if (detail != null)
                        Text(detail,
                            style: Theme.of(context).textTheme.bodySmall),
                    ],
                  ),
                ),
              ],
            ),
            if (release != null && _device != null) ...[
              const SizedBox(height: AppSpacing.md),
              const CardDivider(),
              if (_device!.model.isNotEmpty)
                _Row('O teu telemóvel', _device!.model, dense: true),
              _Row(
                'Ficheiro indicado',
                _device!.abi == 'arm64-v8a'
                    ? '64 bits (arm64)'
                    : '32 bits (armv7)',
                dense: true,
              ),
              _Row('Versão no servidor', release.version, dense: true),
              if (release.size > 0)
                _Row('Tamanho',
                    '${(release.size / 1048576).toStringAsFixed(0)} MB',
                    dense: true),
            ],
            const SizedBox(height: AppSpacing.md),
            if (_progress != null) ...[
              LinearProgressIndicator(value: _progress),
              const SizedBox(height: AppSpacing.sm),
              Text('A descarregar… ${(_progress! * 100).round()}%',
                  textAlign: TextAlign.center),
              const SizedBox(height: AppSpacing.sm),
            ],
            if (_error != null) ...[
              Text(
                _error!,
                textAlign: TextAlign.center,
                style: const TextStyle(color: AppColors.danger),
              ),
              const SizedBox(height: AppSpacing.sm),
            ],
            if (canDownload) ...[
              FilledButton.icon(
                onPressed:
                    _progress == null ? () => _download(release) : null,
                icon: const Icon(Icons.download_rounded),
                label: Text(newer
                    ? 'Descarregar e atualizar'
                    : 'Descarregar esta versão'),
              ),
              const SizedBox(height: AppSpacing.sm),
            ],
            OutlinedButton.icon(
              onPressed: _checking || _progress != null ? null : _check,
              icon: _checking
                  ? const SizedBox.square(
                      dimension: 18,
                      child: CircularProgressIndicator(strokeWidth: 2),
                    )
                  : const Icon(Icons.refresh_rounded),
              label: const Text('Verificar atualização'),
            ),
          ],
        ),
      ),
    );
  }
}

/// Nome à esquerda, valor à direita.
class _Row extends StatelessWidget {
  const _Row(this.label, this.value, {this.dense = false});

  final String label;
  final String value;
  final bool dense;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: EdgeInsets.symmetric(
        horizontal: dense ? 0 : AppSpacing.lg,
        vertical: dense ? AppSpacing.xs : AppSpacing.md,
      ),
      child: Row(
        children: [
          Text(label, style: Theme.of(context).textTheme.bodyMedium),
          const SizedBox(width: AppSpacing.md),
          Expanded(
            child: Text(
              value,
              textAlign: TextAlign.end,
              style: const TextStyle(fontWeight: FontWeight.w700),
            ),
          ),
        ],
      ),
    );
  }
}
