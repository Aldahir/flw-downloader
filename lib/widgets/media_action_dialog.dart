import 'package:flutter/material.dart';
import '../controllers/app_settings_controller.dart';
import '../l10n/app_strings.dart';
import '../models/media_models.dart';
import '../services/download_manager.dart';
import '../views/contact_view.dart';
import '../theme/app_tokens.dart';

/// Displays the long-press action dialog for a media item.
/// Shows: Report/Denounce, Download, Like, Save for later, and Delete (only if downloaded).
Future<void> showMediaActionDialog({
  required BuildContext context,
  required MediaItem item,
  required bool isDownloaded,
}) {
  final s = AppStrings.of(context);
  final controller = AppSettingsController.instance;
  final isLiked = controller.isLiked(item.id);
  final isSaved = controller.isSavedForLater(item.id);
  final messenger = ScaffoldMessenger.of(context);
  final navigator = Navigator.of(context);
  void notify(String message) => messenger.showSnackBar(
        SnackBar(
          behavior: SnackBarBehavior.floating,
          content: Text(message),
        ),
      );

  return showDialog<void>(
    context: context,
    builder: (dialogContext) {
      final surface = AppColors.surfaceOf(dialogContext);
      final textColor = AppColors.textOf(dialogContext);
      final mutedColor = AppColors.mutedOf(dialogContext);
      final borderColor = AppColors.borderOf(dialogContext);

      return Dialog(
        backgroundColor: surface,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(AppRadius.xl),
          side: BorderSide(color: borderColor),
        ),
        insetPadding: const EdgeInsets.symmetric(horizontal: 28),
        child: Padding(
          padding: const EdgeInsets.fromLTRB(16, 18, 16, 10),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                item.title,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(
                  fontSize: 15.5,
                  fontWeight: FontWeight.w700,
                  color: textColor,
                ),
              ),
              const SizedBox(height: 2),
              Text(
                '${item.platform.label} · ${item.summaryMeta}',
                style: TextStyle(fontSize: 12, color: mutedColor),
              ),
              const SizedBox(height: 12),
              Divider(height: 1, color: borderColor),
              const SizedBox(height: 6),

              if (item.localPath == null)
                _DialogActionTile(
                  icon: Icons.download_rounded,
                  label: s.actionDownload,
                  color: AppColors.accentTextOf(dialogContext),
                  onTap: () async {
                    Navigator.of(dialogContext).pop();
                    notify('A guardar no telemóvel...');
                    final res =
                        await DownloadManager.instance.saveToDevice(item);
                    notify(res.message);
                  },
                ),
              if (!item.type.isAudio)
                _DialogActionTile(
                  icon: Icons.music_note_rounded,
                  label: 'Converter para MP3',
                  color: AppColors.accentTextOf(dialogContext),
                  onTap: () async {
                    Navigator.of(dialogContext).pop();
                    notify('A preparar a conversão...');
                    notify(await DownloadManager.instance.convertToMp3(item));
                  },
                ),
              _DialogActionTile(
                icon: isLiked
                    ? Icons.favorite_rounded
                    : Icons.favorite_border_rounded,
                label: isLiked ? s.actionUnlike : s.actionLike,
                color: isLiked ? AppColors.accentPink : textColor,
                onTap: () {
                  controller.toggleLike(item.id);
                  Navigator.of(dialogContext).pop();
                },
              ),
              _DialogActionTile(
                icon: isSaved
                    ? Icons.bookmark_rounded
                    : Icons.bookmark_border_rounded,
                label: isSaved ? s.actionRemoveSaved : s.actionSaveLater,
                color: isSaved
                    ? AppColors.accentTextOf(dialogContext)
                    : textColor,
                onTap: () {
                  controller.toggleWatchLater(item.id);
                  Navigator.of(dialogContext).pop();
                },
              ),
              _DialogActionTile(
                icon: Icons.flag_outlined,
                label: s.actionReport,
                color: AppColors.warn,
                onTap: () {
                  Navigator.of(dialogContext).pop();
                  navigator.push(
                    MaterialPageRoute(
                      builder: (_) => ContactView(
                        initialKind: 1,
                        initialSubject: 'Denúncia: ${item.title}',
                        initialMessage: 'Link: ${item.sourceUrl ?? item.id}\nMotivo: ',
                      ),
                    ),
                  );
                },
              ),
              if (isDownloaded) ...[
                Divider(height: 8, color: borderColor),
                _DialogActionTile(
                  icon: Icons.delete_outline_rounded,
                  label: s.actionDelete,
                  color: AppColors.danger,
                  onTap: () async {
                    Navigator.of(dialogContext).pop();
                    final sure = await showDialog<bool>(
                      context: navigator.context,
                      builder: (ctx) => AlertDialog(
                        title: const Text('Apagar ficheiro?'),
                        content: const Text(
                            'É removido da lista e do telemóvel.'),
                        actions: [
                          TextButton(
                            onPressed: () => Navigator.of(ctx).pop(false),
                            child: Text(s.cancel),
                          ),
                          FilledButton(
                            style: FilledButton.styleFrom(
                                backgroundColor: AppColors.danger),
                            onPressed: () => Navigator.of(ctx).pop(true),
                            child: Text(s.actionDelete),
                          ),
                        ],
                      ),
                    );
                    if (sure != true) return;
                    await DownloadManager.instance.delete(item.id);
                    notify(s.deletedItem);
                  },
                ),
              ],
            ],
          ),
        ),
      );
    },
  );
}

class _DialogActionTile extends StatelessWidget {
  const _DialogActionTile({
    required this.icon,
    required this.label,
    required this.color,
    required this.onTap,
  });

  final IconData icon;
  final String label;
  final Color color;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(AppRadius.sm),
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 11),
        child: Row(
          children: [
            Icon(icon, size: 20, color: color),
            const SizedBox(width: 12),
            Expanded(
              child: Text(
                label,
                style: TextStyle(
                  fontSize: 13.5,
                  fontWeight: FontWeight.w600,
                  color: color == AppColors.danger
                      ? AppColors.danger
                      : AppColors.textOf(context),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
