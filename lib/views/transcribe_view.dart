import 'dart:io';

import 'package:flutter/material.dart';
import '../controllers/app_settings_controller.dart';
import '../models/media_models.dart';
import '../services/api_service.dart';
import '../services/local_media_service.dart';
import '../theme/app_tokens.dart';
import '../widgets/app_header.dart';
import '../widgets/gradient_button.dart';
import '../widgets/local_components_sheet.dart';
import '../widgets/media_thumbnail.dart';

/// Transcrição automática (Whisper no telemóvel) ou manual.
/// Users transcribe their own songs/videos and earn 2 000 Kz after 10 completed items.
class TranscribeView extends StatefulWidget {
  const TranscribeView({super.key, this.initialItem});

  final MediaItem? initialItem;

  @override
  State<TranscribeView> createState() => _TranscribeViewState();
}

class _TranscribeViewState extends State<TranscribeView> {
  MediaItem? _selected;
  final TextEditingController _textController = TextEditingController();
  final TextEditingController _payoutController = TextEditingController();

  @override
  void initState() {
    super.initState();
    final items = AppSettingsController.instance.downloads;
    _selected = widget.initialItem ?? (items.isNotEmpty ? items.first : null);
    if (_selected != null) {
      _textController.text =
          AppSettingsController.instance.transcriptionFor(_selected!.id);
    }
  }

  @override
  void dispose() {
    _textController.dispose();
    _payoutController.dispose();
    super.dispose();
  }

  void _selectItem(MediaItem item) {
    setState(() {
      _selected = item;
      _textController.text =
          AppSettingsController.instance.transcriptionFor(item.id);
    });
  }

  int? _whisperPercent;

  Future<void> _transcribeAutomatically() async {
    final item = _selected;
    final path = item?.localPath;
    final messenger = ScaffoldMessenger.of(context);
    if (!await LocalMediaService.instance.isWhisperModelInstalled()) {
      if (mounted) await showLocalComponentsSheet(context);
      if (!await LocalMediaService.instance.isWhisperModelInstalled()) return;
    }
    if (path == null || !await File(path).exists()) {
      messenger.showSnackBar(const SnackBar(
          content: Text('O ficheiro não está neste telemóvel.')));
      return;
    }
    if (!mounted) return;
    setState(() => _whisperPercent = 0);
    final text = await LocalMediaService.instance.transcribe(
      path,
      onProgress: (p) {
        if (mounted) setState(() => _whisperPercent = p);
      },
    );
    if (!mounted) return;
    setState(() {
      _whisperPercent = null;
      if (text != null && _selected?.id == item!.id) _textController.text = text;
    });
    if (text == null) {
      messenger.showSnackBar(const SnackBar(
          content: Text('Não foi possível transcrever este ficheiro.')));
    }
  }

  void _insertTimestamp() {
    final prefix = _textController.text.isEmpty ? '' : '\n';
    final next = '${_textController.text}$prefix[00:15] ';
    _textController.value = TextEditingValue(
      text: next,
      selection: TextSelection.collapsed(offset: next.length),
    );
  }

  Future<void> _submitTranscription() async {
    final item = _selected;
    if (item == null) return;
    if (_textController.text.trim().length < 10) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          behavior: SnackBarBehavior.floating,
          content: Text('Escreve pelo menos 10 caracteres da transcrição.'),
        ),
      );
      return;
    }

    await AppSettingsController.instance.saveManualTranscription(
      itemId: item.id,
      text: _textController.text,
    );
    if (!mounted) return;
    final count = AppSettingsController.instance.transcribedCount;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        behavior: SnackBarBehavior.floating,
        content: Text(
          'Transcrição guardada! Progresso do prémio: $count / ${AppSettingsController.rewardGoal}.',
        ),
      ),
    );
  }

  Future<void> _claimReward() async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        backgroundColor: AppColors.surfaceOf(dialogContext),
        title: Text('Resgatar prémio de ${AppSettingsController.rewardText}'),
        content: TextField(
          controller: _payoutController,
          decoration: const InputDecoration(
            labelText: 'IBAN ou telefone Multicaixa Express',
            hintText: 'AO06 0000 0000 0000 0000 0000 0',
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(dialogContext).pop(false),
            child: const Text('Cancelar'),
          ),
          FilledButton(
            onPressed: () => Navigator.of(dialogContext).pop(true),
            child: const Text('Pedir prémio'),
          ),
        ],
      ),
    );

    if (confirmed != true) return;
    final payout = _payoutController.text.trim();
    final settings = AppSettingsController.instance;
    final res = payout.isEmpty
        ? (id: null, error: 'Indica o IBAN ou o telefone.')
        : await ApiService.instance.sendContact(
            kind: 'reward',
            name: settings.userName,
            email: settings.userEmail,
            subject: 'Prémio de transcrição (${AppSettingsController.rewardText})',
            message:
                'Transcrições concluídas: ${settings.transcribedCount}. Pagamento para: $payout',
          );
    if (res.id != null) await settings.claimReward();
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        behavior: SnackBarBehavior.floating,
        content: Text(
          res.id != null
              ? 'Pedido enviado para validação. Protocolo: ${res.id}'
              : 'Pedido não enviado: ${res.error}',
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final controller = AppSettingsController.instance;

    return ListenableBuilder(
      listenable: controller,
      builder: (context, _) {
        final count = controller.transcribedCount;
        final goal = AppSettingsController.rewardGoal;
        final progress = (count / goal).clamp(0.0, 1.0);
        final items = controller.downloads;

        return Scaffold(
          backgroundColor: AppColors.bgOf(context),
          body: SafeArea(
            child: Column(
              children: [
                const VidSnapAppBar(
                  title: 'Transcrição',
                  trailing: SizedBox(width: 38),
                ),
                Expanded(
                  child: ListView(
                    padding: const EdgeInsets.fromLTRB(
                      AppSpacing.lg,
                      AppSpacing.xs,
                      AppSpacing.lg,
                      AppSpacing.xxl,
                    ),
                    children: [
                      // Bónus por transcrever (valor definido na administração)
                      if (AppSettingsController.rewardEnabled) Container(
                        padding: const EdgeInsets.all(AppSpacing.lg),
                        decoration: BoxDecoration(
                          gradient: AppColors.brandGradient,
                          borderRadius: BorderRadius.circular(AppRadius.xl),
                          boxShadow: AppShadows.accentButton,
                        ),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Row(
                              mainAxisAlignment: MainAxisAlignment.spaceBetween,
                              children: [
                                Text(
                                  'Prémio: ${AppSettingsController.rewardText}',
                                  style: TextStyle(
                                    color: Colors.white,
                                    fontSize: 18,
                                    fontWeight: FontWeight.w800,
                                  ),
                                ),
                                Container(
                                  padding: const EdgeInsets.symmetric(
                                    horizontal: 10,
                                    vertical: 4,
                                  ),
                                  decoration: BoxDecoration(
                                    color: Colors.white.withValues(alpha: 0.22),
                                    borderRadius:
                                        BorderRadius.circular(AppRadius.pill),
                                  ),
                                  child: Text(
                                    '$count / $goal',
                                    style: const TextStyle(
                                      color: Colors.white,
                                      fontSize: 12,
                                      fontWeight: FontWeight.w800,
                                    ),
                                  ),
                                ),
                              ],
                            ),
                            const SizedBox(height: 6),
                            Text(
                              controller.rewardClaimed
                                  ? 'Prémio solicitado! A aguardar validação.'
                                  : 'Transcreve manualmente $goal músicas ou vídeos para ganhar ${AppSettingsController.rewardText}.',
                              style: TextStyle(
                                color: Colors.white.withValues(alpha: 0.92),
                                fontSize: 12.5,
                              ),
                            ),
                            const SizedBox(height: 12),
                            ClipRRect(
                              borderRadius:
                                  BorderRadius.circular(AppRadius.pill),
                              child: LinearProgressIndicator(
                                value: progress,
                                minHeight: 7,
                                backgroundColor:
                                    Colors.white.withValues(alpha: 0.26),
                                valueColor: const AlwaysStoppedAnimation<Color>(
                                  Colors.white,
                                ),
                              ),
                            ),
                            if (controller.canClaimReward) ...[
                              const SizedBox(height: 12),
                              SizedBox(
                                width: double.infinity,
                                child: FilledButton.icon(
                                  style: FilledButton.styleFrom(
                                    backgroundColor: Colors.white,
                                    foregroundColor: AppColors.accentText,
                                  ),
                                  onPressed: _claimReward,
                                  icon: const Icon(Icons.redeem_rounded),
                                  label: Text(
                                    'Resgatar ${AppSettingsController.rewardText}',
                                    style: const TextStyle(
                                        fontWeight: FontWeight.w800),
                                  ),
                                ),
                              ),
                            ],
                          ],
                        ),
                      ),
                      const SizedBox(height: AppSpacing.lg),

                      // Select track/video to transcribe
                      Text(
                        'Escolhe uma música ou vídeo',
                        style: TextStyle(
                          fontSize: 13.5,
                          fontWeight: FontWeight.w700,
                          color: AppColors.textOf(context),
                        ),
                      ),
                      const SizedBox(height: AppSpacing.sm),
                      SizedBox(
                        height: 68,
                        child: ListView.separated(
                          scrollDirection: Axis.horizontal,
                          itemCount: items.length,
                          separatorBuilder: (_, _) =>
                              const SizedBox(width: AppSpacing.sm),
                          itemBuilder: (context, i) {
                            final item = items[i];
                            final selected = _selected?.id == item.id;
                            final done = controller.isTranscribed(item.id);
                            return InkWell(
                              onTap: () => _selectItem(item),
                              borderRadius: BorderRadius.circular(AppRadius.md),
                              child: Container(
                                width: 196,
                                padding: const EdgeInsets.all(10),
                                decoration: BoxDecoration(
                                  color: selected
                                      ? AppColors.surfaceTintOf(context)
                                      : AppColors.surfaceOf(context),
                                  borderRadius:
                                      BorderRadius.circular(AppRadius.md),
                                  border: Border.all(
                                    color: selected
                                        ? AppColors.accent
                                        : AppColors.borderOf(context),
                                    width: selected ? 1.5 : 1,
                                  ),
                                ),
                                child: Row(
                                  children: [
                                    MediaThumbnail(
                                      type: item.type,
                                      size: 40,
                                      borderRadius: 10,
                                    ),
                                    const SizedBox(width: 10),
                                    Expanded(
                                      child: Column(
                                        mainAxisAlignment:
                                            MainAxisAlignment.center,
                                        crossAxisAlignment:
                                            CrossAxisAlignment.start,
                                        children: [
                                          Text(
                                            item.title,
                                            maxLines: 1,
                                            overflow: TextOverflow.ellipsis,
                                            style: TextStyle(
                                              fontSize: 12,
                                              fontWeight: FontWeight.w700,
                                              color: AppColors.textOf(context),
                                            ),
                                          ),
                                          Text(
                                            done
                                                ? 'Concluída'
                                                : item.formattedDuration,
                                            style: TextStyle(
                                              fontSize: 11,
                                              color: done
                                                  ? AppColors.success
                                                  : AppColors.mutedOf(context),
                                              fontWeight: done
                                                  ? FontWeight.w700
                                                  : FontWeight.w500,
                                            ),
                                          ),
                                        ],
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                            );
                          },
                        ),
                      ),
                      const SizedBox(height: AppSpacing.lg),

                      // Manual editor
                      OutlinedButton.icon(
                        onPressed: _whisperPercent != null || _selected == null
                            ? null
                            : _transcribeAutomatically,
                        icon: const Icon(Icons.auto_awesome_rounded, size: 18),
                        label: Text(_whisperPercent == null
                            ? 'Transcrever automaticamente (Whisper)'
                            : 'A transcrever… $_whisperPercent%'),
                      ),
                      if (_whisperPercent != null)
                        const LinearProgressIndicator(),
                      const SizedBox(height: AppSpacing.md),
                      Row(
                        mainAxisAlignment: MainAxisAlignment.spaceBetween,
                        children: [
                          Text(
                            'Texto da transcrição',
                            style: TextStyle(
                              fontSize: 13.5,
                              fontWeight: FontWeight.w700,
                              color: AppColors.textOf(context),
                            ),
                          ),
                          TextButton.icon(
                            onPressed: _insertTimestamp,
                            icon: const Icon(Icons.schedule_rounded, size: 16),
                            label: const Text('Marcação [00:15]'),
                          ),
                        ],
                      ),
                      Container(
                        padding: const EdgeInsets.all(12),
                        decoration: BoxDecoration(
                          color: AppColors.surfaceOf(context),
                          borderRadius: BorderRadius.circular(AppRadius.lg),
                          border:
                              Border.all(color: AppColors.borderOf(context)),
                        ),
                        child: TextField(
                          controller: _textController,
                          maxLines: 8,
                          style: TextStyle(
                            fontSize: 13.5,
                            height: 1.5,
                            color: AppColors.textOf(context),
                          ),
                          decoration: InputDecoration(
                            hintText:
                                '[00:00] Escreve aqui a letra ou fala da música/vídeo...',
                            hintStyle: TextStyle(
                              color: AppColors.mutedOf(context),
                            ),
                            border: InputBorder.none,
                          ),
                        ),
                      ),
                      const SizedBox(height: AppSpacing.lg),

                      GradientButton(
                        label: 'Guardar transcrição',
                        icon: Icons.check_circle_outline_rounded,
                        onPressed: _submitTranscription,
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
        );
      },
    );
  }
}
