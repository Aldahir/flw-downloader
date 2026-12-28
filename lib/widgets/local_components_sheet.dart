import 'dart:async';
import 'package:flutter/material.dart';
import '../controllers/app_settings_controller.dart';
import '../services/local_media_service.dart';
import '../theme/app_tokens.dart';
import 'gradient_button.dart';

/// Opens the modal bottom sheet informing recommended requirements and verifying/
/// downloading real local components (FFmpeg native library & Whisper ggml-base.bin).
Future<void> showLocalComponentsSheet(BuildContext context) {
  return showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    backgroundColor: Colors.transparent,
    builder: (_) => const _LocalComponentsSheet(),
  );
}

enum _ComponentState { pending, downloading, installed, error }

class _LocalComponentsSheet extends StatefulWidget {
  const _LocalComponentsSheet();

  @override
  State<_LocalComponentsSheet> createState() => _LocalComponentsSheetState();
}

class _LocalComponentsSheetState extends State<_LocalComponentsSheet> {
  _ComponentState _ffmpegState = _ComponentState.pending;
  _ComponentState _whisperState = _ComponentState.pending;
  double _ffmpegProgress = 0.0;
  double _whisperProgress = 0.0;
  String? _whisperDetail;
  String? _errorMessage;
  bool _isRunning = false;

  @override
  void initState() {
    super.initState();
    _syncRealStatus();
  }

  Future<void> _syncRealStatus() async {
    final controller = AppSettingsController.instance;
    final whisperOnDisk =
        await LocalMediaService.instance.isWhisperModelInstalled();
    if (!mounted) return;
    setState(() {
      _ffmpegState = controller.ffmpegInstalled
          ? _ComponentState.installed
          : _ComponentState.pending;
      _ffmpegProgress = controller.ffmpegInstalled ? 1.0 : 0.0;
      _whisperState =
          whisperOnDisk ? _ComponentState.installed : _ComponentState.pending;
      _whisperProgress = whisperOnDisk ? 1.0 : 0.0;
    });
    await controller.setWhisperInstalled(whisperOnDisk);
  }

  String _statusLabel(_ComponentState state) => switch (state) {
        _ComponentState.pending => 'Pendente',
        _ComponentState.downloading => 'A descarregar...',
        _ComponentState.installed => 'Instalado',
        _ComponentState.error => 'Erro',
      };

  Future<void> _startDownloadAll() async {
    if (_isRunning) return;
    final allDone = _ffmpegState == _ComponentState.installed &&
        _whisperState == _ComponentState.installed;
    if (allDone) {
      await AppSettingsController.instance.markLocalComponentsPromptSeen();
      if (mounted) Navigator.of(context).pop();
      return;
    }

    setState(() {
      _isRunning = true;
      _errorMessage = null;
    });

    // 1. FFmpeg (native library bundled in app — real runtime probe)
    if (_ffmpegState != _ComponentState.installed) {
      setState(() {
        _ffmpegState = _ComponentState.downloading;
        _ffmpegProgress = 0.35;
      });
      final ready = await LocalMediaService.instance.isFfmpegReady();
      if (!mounted) return;
      await AppSettingsController.instance.setFfmpegInstalled(ready);
      setState(() {
        _ffmpegState =
            ready ? _ComponentState.installed : _ComponentState.error;
        _ffmpegProgress = ready ? 1.0 : 0.0;
        if (!ready) {
          _errorMessage =
              'FFmpeg nativo não disponível neste build. Corre flutter pub get && flutter run.';
        }
      });
    }

    // 2. Whisper (real HTTP download of ggml-base.bin ~142 MB)
    if (_whisperState != _ComponentState.installed) {
      setState(() {
        _whisperState = _ComponentState.downloading;
        _whisperProgress = 0.0;
        _whisperDetail = 'A ligar ao servidor de modelos...';
      });
      final res = await LocalMediaService.instance.downloadWhisperModel(
        onProgress: (received, total) {
          if (!mounted || total <= 0) return;
          final frac = (received / total).clamp(0.0, 1.0);
          final recMb = (received / (1024 * 1024)).toStringAsFixed(1);
          final totMb = (total / (1024 * 1024)).toStringAsFixed(1);
          setState(() {
            _whisperProgress = frac;
            _whisperDetail = '$recMb MB / $totMb MB';
          });
        },
      );
      if (!mounted) return;
      if (res.ok) {
        await AppSettingsController.instance.setWhisperInstalled(true);
        setState(() {
          _whisperState = _ComponentState.installed;
          _whisperProgress = 1.0;
          _whisperDetail = '${res.sizeMb.toStringAsFixed(1)} MB guardados';
        });
      } else {
        await AppSettingsController.instance.setWhisperInstalled(false);
        setState(() {
          _whisperState = _ComponentState.error;
          _whisperProgress = 0.0;
          _whisperDetail = null;
          _errorMessage = res.error;
        });
      }
    }

    if (_ffmpegState == _ComponentState.installed &&
        _whisperState == _ComponentState.installed) {
      await AppSettingsController.instance.markLocalComponentsPromptSeen();
    }

    if (mounted) {
      setState(() => _isRunning = false);
    }
  }

  Future<void> _dismissLater() async {
    await AppSettingsController.instance.markLocalComponentsPromptSeen();
    if (mounted) Navigator.of(context).pop();
  }

  @override
  Widget build(BuildContext context) {
    final allInstalled = _ffmpegState == _ComponentState.installed &&
        _whisperState == _ComponentState.installed;

    return Container(
      decoration: BoxDecoration(
        color: AppColors.surfaceOf(context),
        borderRadius: const BorderRadius.vertical(top: Radius.circular(28)),
      ),
      child: SafeArea(
        top: false,
        child: SingleChildScrollView(
          padding: const EdgeInsets.fromLTRB(
            AppSpacing.lg,
            12,
            AppSpacing.lg,
            AppSpacing.lg,
          ),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Center(
                child: Container(
                  width: 40,
                  height: 4,
                  decoration: BoxDecoration(
                    color: AppColors.borderOf(context),
                    borderRadius: BorderRadius.circular(AppRadius.pill),
                  ),
                ),
              ),
              const SizedBox(height: AppSpacing.lg),

              Row(
                children: [
                  Container(
                    width: 42,
                    height: 42,
                    decoration: BoxDecoration(
                      gradient: AppColors.brandGradient,
                      borderRadius: BorderRadius.circular(12),
                    ),
                    child: const Icon(
                      Icons.download_for_offline_rounded,
                      color: Colors.white,
                      size: 22,
                    ),
                  ),
                  const SizedBox(width: AppSpacing.md),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          'Componentes locais opcionais',
                          style: TextStyle(
                            fontSize: 16.5,
                            fontWeight: FontWeight.w800,
                            color: AppColors.textOf(context),
                          ),
                        ),
                        const SizedBox(height: 2),
                        Text(
                          'Para converter e transcrever diretamente no telemóvel.',
                          style: TextStyle(
                            fontSize: 12,
                            color: AppColors.mutedOf(context),
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
              const SizedBox(height: AppSpacing.lg),

              Container(
                padding: const EdgeInsets.all(AppSpacing.md),
                decoration: BoxDecoration(
                  color: AppColors.surfaceTintOf(context),
                  borderRadius: BorderRadius.circular(AppRadius.md),
                  border: Border.all(color: AppColors.borderOf(context)),
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'Requisitos recomendados',
                      style: TextStyle(
                        fontSize: 12,
                        fontWeight: FontWeight.w700,
                        color: AppColors.accentTextOf(context),
                      ),
                    ),
                    const SizedBox(height: 8),
                    const _RequirementRow(
                      icon: Icons.storage_rounded,
                      text: 'Pelo menos 1,5 GB de armazenamento livre',
                    ),
                    const SizedBox(height: 6),
                    const _RequirementRow(
                      icon: Icons.memory_rounded,
                      text: 'Memória RAM mínima recomendada: 4 GB',
                    ),
                    const SizedBox(height: 6),
                    const _RequirementRow(
                      icon: Icons.wifi_rounded,
                      text: 'Ligação Wi-Fi recomendada para o download inicial',
                    ),
                  ],
                ),
              ),
              const SizedBox(height: AppSpacing.lg),

              _ComponentCard(
                icon: Icons.movie_creation_outlined,
                title: 'FFmpeg',
                description:
                    'Prepara o áudio para a transcrição no telemóvel. Já vem incluído na app: só é verificado. A conversão para MP3 é feita no servidor.',
                state: _ffmpegState,
                statusLabel: _statusLabel(_ffmpegState),
                progress: _ffmpegProgress,
              ),
              const SizedBox(height: AppSpacing.md),

              _ComponentCard(
                icon: Icons.subtitles_outlined,
                title: 'Whisper (ggml-base.bin · ~142 MB)',
                description:
                    'Modelo para transcrever áudio em texto no telemóvel, sem ligação à internet.',
                state: _whisperState,
                statusLabel: _statusLabel(_whisperState),
                progress: _whisperProgress,
                detail: _whisperDetail,
              ),

              if (_errorMessage != null) ...[
                const SizedBox(height: AppSpacing.md),
                Container(
                  padding: const EdgeInsets.all(10),
                  decoration: BoxDecoration(
                    color: AppColors.dangerBg,
                    borderRadius: BorderRadius.circular(AppRadius.sm),
                  ),
                  child: Text(
                    _errorMessage!,
                    style: const TextStyle(
                      fontSize: 11.5,
                      fontWeight: FontWeight.w600,
                      color: AppColors.danger,
                    ),
                  ),
                ),
              ],
              const SizedBox(height: AppSpacing.xl),

              GradientButton(
                label: allInstalled
                    ? 'Concluir'
                    : (_isRunning ? 'A instalar...' : 'Descarregar agora'),
                icon: allInstalled
                    ? Icons.check_rounded
                    : Icons.download_rounded,
                onPressed: _isRunning ? null : _startDownloadAll,
              ),
              const SizedBox(height: AppSpacing.sm),
              TextButton(
                onPressed: _isRunning ? null : _dismissLater,
                child: Text(
                  allInstalled ? 'Fechar' : 'Mais tarde',
                  style: TextStyle(
                    fontWeight: FontWeight.w700,
                    color: AppColors.mutedOf(context),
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

class _RequirementRow extends StatelessWidget {
  const _RequirementRow({required this.icon, required this.text});

  final IconData icon;
  final String text;

  @override
  Widget build(BuildContext context) {
    return Row(
      children: [
        Icon(icon, size: 16, color: AppColors.accentTextOf(context)),
        const SizedBox(width: 8),
        Expanded(
          child: Text(
            text,
            style: TextStyle(
              fontSize: 12,
              fontWeight: FontWeight.w500,
              color: AppColors.textOf(context),
            ),
          ),
        ),
      ],
    );
  }
}

class _ComponentCard extends StatelessWidget {
  const _ComponentCard({
    required this.icon,
    required this.title,
    required this.description,
    required this.state,
    required this.statusLabel,
    required this.progress,
    this.detail,
  });

  final IconData icon;
  final String title;
  final String description;
  final _ComponentState state;
  final String statusLabel;
  final double progress;
  final String? detail;

  @override
  Widget build(BuildContext context) {
    final isInstalled = state == _ComponentState.installed;
    final isDownloading = state == _ComponentState.downloading;
    final isError = state == _ComponentState.error;

    final badgeColor = isInstalled
        ? AppColors.successBg
        : (isError
            ? AppColors.dangerBg
            : (isDownloading
                ? AppColors.surfaceTintOf(context)
                : AppColors.surfaceMutedOf(context)));
    final badgeTextColor = isInstalled
        ? AppColors.success
        : (isError
            ? AppColors.danger
            : (isDownloading
                ? AppColors.accentTextOf(context)
                : AppColors.mutedOf(context)));

    return Container(
      padding: const EdgeInsets.all(AppSpacing.md),
      decoration: BoxDecoration(
        color: AppColors.bgOf(context),
        borderRadius: BorderRadius.circular(AppRadius.md),
        border: Border.all(color: AppColors.borderOf(context)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Icon(icon, size: 20, color: AppColors.accentTextOf(context)),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  title,
                  style: TextStyle(
                    fontSize: 14,
                    fontWeight: FontWeight.w700,
                    color: AppColors.textOf(context),
                  ),
                ),
              ),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 3),
                decoration: BoxDecoration(
                  color: badgeColor,
                  borderRadius: BorderRadius.circular(AppRadius.pill),
                ),
                child: Text(
                  statusLabel,
                  style: TextStyle(
                    fontSize: 11,
                    fontWeight: FontWeight.w700,
                    color: badgeTextColor,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 6),
          Text(
            description,
            style: TextStyle(
              fontSize: 11.5,
              color: AppColors.mutedOf(context),
            ),
          ),
          if (detail != null) ...[
            const SizedBox(height: 4),
            Text(
              detail!,
              style: TextStyle(
                fontSize: 11,
                fontWeight: FontWeight.w600,
                color: AppColors.accentTextOf(context),
              ),
            ),
          ],
          const SizedBox(height: 10),
          ClipRRect(
            borderRadius: BorderRadius.circular(AppRadius.pill),
            child: LinearProgressIndicator(
              value: progress,
              minHeight: 5.5,
              backgroundColor: AppColors.surfaceMutedOf(context),
              valueColor: AlwaysStoppedAnimation<Color>(
                isInstalled
                    ? AppColors.success
                    : (isError ? AppColors.danger : AppColors.accent),
              ),
            ),
          ),
        ],
      ),
    );
  }
}
