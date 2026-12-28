import 'package:flutter/material.dart';
import 'package:url_launcher/url_launcher.dart';

import '../controllers/app_settings_controller.dart';
import '../services/api_service.dart';
import '../services/app_content.dart';
import '../theme/app_tokens.dart';

/// Espaço de publicidade definido na administração. Vazio se não houver anúncio.
class AdSlot extends StatelessWidget {
  const AdSlot(this.placement, {super.key});

  final String placement;

  Future<void> _open(Map ad) async {
    await ApiService.instance.postJson('/api/ads/${ad['id']}/click', const {});
    final link = Uri.tryParse('${ad['link_url'] ?? ''}');
    if (link == null || link.scheme != 'https') return;
    await launchUrl(link, mode: LaunchMode.externalApplication);
  }

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: AppContent.instance,
      builder: (context, _) {
        final ad = AppContent.instance.ads[placement];
        if (ad is! Map) return const SizedBox.shrink();
        var image = '${ad['image_url'] ?? ''}';
        if (image.startsWith('/')) {
          image = '${AppSettingsController.instance.apiBaseUrl}$image';
        }
        final title = Padding(
          padding: const EdgeInsets.all(AppSpacing.md),
          child: Text(
            '${ad['title']}',
            style: const TextStyle(fontWeight: FontWeight.w700),
          ),
        );
        return Padding(
          padding: const EdgeInsets.only(bottom: AppSpacing.md),
          child: Semantics(
            label: 'Publicidade: ${ad['title']}',
            button: true,
            child: Material(
              color: AppColors.surfaceOf(context),
              borderRadius: BorderRadius.circular(AppRadius.lg),
              clipBehavior: Clip.antiAlias,
              child: InkWell(
                onTap: () => _open(ad),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Padding(
                      padding: const EdgeInsets.fromLTRB(
                        AppSpacing.md,
                        6,
                        AppSpacing.md,
                        0,
                      ),
                      child: Text(
                        'Publicidade',
                        style: TextStyle(
                          fontSize: 10,
                          color: AppColors.mutedOf(context),
                        ),
                      ),
                    ),
                    if (image.startsWith('http'))
                      ConstrainedBox(
                        constraints: const BoxConstraints(maxHeight: 110),
                        child: Image.network(
                          image,
                          fit: BoxFit.contain,
                          errorBuilder: (_, _, _) => title,
                        ),
                      )
                    else
                      title,
                  ],
                ),
              ),
            ),
          ),
        );
      },
    );
  }
}
