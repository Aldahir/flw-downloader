import 'package:flutter/material.dart';
import '../controllers/app_settings_controller.dart';
import '../l10n/app_strings.dart';
import '../models/media_models.dart';
import '../services/api_service.dart';
import '../services/download_manager.dart';
import '../theme/app_tokens.dart';
import '../widgets/account_icon_button.dart';
import '../widgets/ad_slot.dart';
import '../services/app_content.dart';
import 'notifications_view.dart';
import '../widgets/app_drawer.dart';
import '../widgets/app_header.dart';
import '../widgets/flw_logo.dart';
import '../widgets/media_action_dialog.dart';
import '../widgets/media_item_card.dart';
import 'now_playing_audio_view.dart';
import 'now_playing_video_view.dart';
import 'qr_generator_view.dart';
import 'qr_reader_view.dart';
import 'video_downloader_view.dart';

/// Home screen tailored per user instructions:
/// - Vertical 3-line menu icon (no app icon, no greeting, no app name)
/// - `flw` badge visible ONLY when signed in
/// - Account icon button on the right
/// - Hero input fetches live metadata from local API (port 1066) for any link
/// - Top action cards: Scan QR & Gerar QR
/// - Lower action cards: Escolher downloader (Video / MP3)
/// - History of last 5 downloads fetched from API, with "Ver todos" on the LEFT of the title
class HomeView extends StatefulWidget {
  const HomeView({
    super.key,
    required this.onSeeAllDownloads,
  });

  final VoidCallback onSeeAllDownloads;

  @override
  State<HomeView> createState() => _HomeViewState();
}

class _HomeViewState extends State<HomeView> {
  final GlobalKey<ScaffoldState> _scaffoldKey = GlobalKey<ScaffoldState>();
  final TextEditingController _linkController = TextEditingController();

  bool _searchingInfo = false;

  @override
  void dispose() {
    _linkController.dispose();
    super.dispose();
  }

  Future<void> _searchAndOpenLink() async {
    final url = _linkController.text.trim();
    if (url.isEmpty) {
      _openDownloader();
      return;
    }

    setState(() => _searchingInfo = true);
    final res = await ApiService.instance.fetchMediaInfo(url);
    if (!mounted) return;
    setState(() => _searchingInfo = false);

    if (res.data == null) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          behavior: SnackBarBehavior.floating,
          content: Text(res.error ?? 'Não foi possível obter dados do link.'),
        ),
      );
      return;
    }

    _openDownloader(initialUrl: url, initialInfo: res.data);
  }

  void _openDownloader({
    bool? isAudio,
    PlatformType platform = PlatformType.facebook,
    String? initialUrl,
    Map<String, dynamic>? initialInfo,
  }) {
    Navigator.of(context).push(
      MaterialPageRoute(
        builder: (_) => VideoDownloaderView(
          initialPlatform: platform,
          isAudioMode:
              isAudio ?? AppSettingsController.instance.defaultAudio,
          initialUrl: initialUrl,
          initialInfo: initialInfo,
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final s = AppStrings.of(context);
    final controller = AppSettingsController.instance;

    return ListenableBuilder(
      listenable: controller,
      builder: (context, _) {
        final historyItems = controller.downloads.take(5).toList();

        return Scaffold(
          key: _scaffoldKey,
          backgroundColor: AppColors.bgOf(context),
          drawer: AppDrawer(onClose: () => Navigator.of(context).pop()),
          body: SafeArea(
            bottom: false,
            child: RefreshIndicator(
              onRefresh: DownloadManager.instance.sync,
              child: SingleChildScrollView(
                physics: const AlwaysScrollableScrollPhysics(),
                padding: const EdgeInsets.fromLTRB(
                  AppSpacing.lg,
                  AppSpacing.md,
                  AppSpacing.lg,
                  AppSpacing.xxl,
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    // Minimal header: 3 vertical lines menu | optional flw badge (logged-in only) | Account icon
                    Row(
                      children: [
                        Container(
                          height: 38,
                          width: 38,
                          decoration: BoxDecoration(
                            border: Border.all(color: AppColors.borderOf(context), width: 1),
                            borderRadius: BorderRadius.circular(50)
                          ),
                          child: IconButton(
                            icon: Icon(Icons.menu),
                            iconSize: 20,
                            onPressed: () => _scaffoldKey.currentState?.openDrawer(),
                          ),
                        ),
                        const SizedBox(width: AppSpacing.md),
                        const FlwMark(size: 34),
                        const SizedBox(width: AppSpacing.sm),
                        const Flexible(
                          child: FittedBox(
                            fit: BoxFit.scaleDown,
                            child: FlwWordmark(fontSize: 17),
                          ),
                        ),
                        const Spacer(),
                        const AccountIconButton(),
                      ],
                    ),
                    const SizedBox(height: AppSpacing.lg),

                    // Hero gradient card with live API link lookup
                    Container(
                      width: double.infinity,
                      padding: const EdgeInsets.all(AppSpacing.lg),
                      decoration: BoxDecoration(
                        gradient: AppColors.heroGradient,
                        borderRadius: BorderRadius.circular(AppRadius.xl),
                        boxShadow: AppShadows.accentButton,
                      ),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            s.heroTitle,
                            style: const TextStyle(
                              color: AppColors.onAccent,
                              fontSize: 21,
                              fontWeight: FontWeight.w700,
                              height: 1.2,
                              letterSpacing: -0.3,
                            ),
                          ),
                          const SizedBox(height: AppSpacing.lg),
                          Container(
                            padding: const EdgeInsets.fromLTRB(14, 4, 5, 4),
                            decoration: BoxDecoration(
                              color: AppColors.surfaceOf(context),
                              borderRadius:
                                  BorderRadius.circular(AppRadius.pill),
                            ),
                            child: Row(
                              children: [
                                Icon(
                                  Icons.link_rounded,
                                  size: 18,
                                  color: AppColors.mutedOf(context),
                                ),
                                const SizedBox(width: 8),
                                Expanded(
                                  child: TextField(
                                    controller: _linkController,
                                    textInputAction: TextInputAction.search,
                                    style: TextStyle(
                                      fontSize: 12.5,
                                      color: AppColors.textOf(context),
                                    ),
                                    decoration: InputDecoration(
                                      hintText: s.pasteHint,
                                      hintStyle: TextStyle(
                                        fontSize: 12.5,
                                        color: AppColors.mutedOf(context),
                                      ),
                                      border: InputBorder.none,
                                      isDense: true,
                                      contentPadding:
                                          const EdgeInsets.symmetric(
                                        vertical: 10,
                                      ),
                                    ),
                                    onSubmitted: (_) => _searchAndOpenLink(),
                                  ),
                                ),
                                Material(
                                  color: AppColors.accent,
                                  shape: const CircleBorder(),
                                  child: InkWell(
                                    onTap: _searchingInfo
                                        ? null
                                        : _searchAndOpenLink,
                                    customBorder: const CircleBorder(),
                                    child: SizedBox(
                                      width: 34,
                                      height: 34,
                                      child: Center(
                                        child: _searchingInfo
                                            ? const SizedBox(
                                                width: 16,
                                                height: 16,
                                                child:
                                                    CircularProgressIndicator(
                                                  strokeWidth: 2,
                                                  color: Colors.white,
                                                ),
                                              )
                                            : const Icon(
                                                Icons.arrow_forward_rounded,
                                                color: AppColors.onAccent,
                                                size: 18,
                                              ),
                                      ),
                                    ),
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ],
                      ),
                    ),
                    ListenableBuilder(
                      listenable: AppContent.instance,
                      builder: (context, _) {
                        final unread = AppContent.instance.unread;
                        if (unread == 0) return const SizedBox.shrink();
                        return Padding(
                          padding: const EdgeInsets.only(top: AppSpacing.md),
                          child: Material(
                            color: AppColors.surfaceTintOf(context),
                            borderRadius: BorderRadius.circular(AppRadius.md),
                            child: ListTile(
                              leading: Icon(Icons.notifications_active_outlined,
                                  color: AppColors.accentTextOf(context)),
                              title: Text(unread == 1
                                  ? 'Tens 1 notificação nova'
                                  : 'Tens $unread notificações novas'),
                              onTap: () => Navigator.of(context).push(
                                  MaterialPageRoute(
                                      builder: (_) =>
                                          const NotificationsView())),
                            ),
                          ),
                        );
                      },
                    ),
                    const SizedBox(height: AppSpacing.xl),
                    const AdSlot('home_banner'),

                    // High-impact QR tools moved up (same card style)
                    SectionHeader(title: s.chooseAction),
                    const SizedBox(height: AppSpacing.md),
                    Row(
                      children: [
                        Expanded(
                          child: _FeatureGradientCard(
                          title: 'Gerar\nQR Code',
                          subtitle: 'Link · Wi-Fi · WhatsApp',
                          icon: Icons.qr_code_2_rounded,
                          gradient: AppColors.videoGradient,
                          onTap: () => Navigator.of(context).push(
                          MaterialPageRoute(
                          builder: (_) => const QrGeneratorView(),
                          ),
                          ),
                          ),
                        ),
                        const SizedBox(width: AppSpacing.md),
                        Expanded(
                          child: _FeatureGradientCard(
                            title: 'Scan\nQR Code',
                            subtitle: 'Câmara · Imagem',
                            icon: Icons.qr_code_scanner,
                            gradient: AppColors.audioGradient,
                            onTap: () => Navigator.of(context).push(
                              MaterialPageRoute(
                                builder: (_) => const QrReaderView(),
                              ),
                            ),
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: AppSpacing.xl),

                    // History of last 5 downloads (from API), with "Ver todos" on the LEFT of title
                    SectionHeader(
                      title: 'Últimos 5 downloads',
                      actionLabel: s.seeAll,
                      actionOnLeft: true,
                      onAction: widget.onSeeAllDownloads,
                    ),
                    const SizedBox(height: AppSpacing.md),
                    if (historyItems.isEmpty)
                      Container(
                        width: double.infinity,
                        padding: const EdgeInsets.all(AppSpacing.lg),
                        decoration: BoxDecoration(
                          color: AppColors.surfaceOf(context),
                          borderRadius: BorderRadius.circular(AppRadius.lg),
                          border:
                              Border.all(color: AppColors.borderOf(context)),
                        ),
                        child: Text(
                          'Ainda não há downloads registados. Cola um link acima para começar.',
                          textAlign: TextAlign.center,
                          style: Theme.of(context).textTheme.bodySmall,
                        ),
                      )
                    else
                      ...historyItems.map(
                        (item) => Padding(
                          padding: const EdgeInsets.only(bottom: AppSpacing.sm),
                          child: MediaItemCard(
                            item: item,
                            isLiked: controller.isLiked(item.id),
                            isSaved: controller.isSavedForLater(item.id),
                            onTap: () {
                              final Widget player = item.type.isAudio
                                  ? NowPlayingAudioView(
                                      item: item,
                                      queue: AppSettingsController
                                          .instance.downloads
                                          .where((e) => e.type.isAudio)
                                          .toList())
                                  : NowPlayingVideoView(item: item);
                              Navigator.of(context).push(
                                MaterialPageRoute(builder: (_) => player),
                              );
                            },
                            onLongPress: () => showMediaActionDialog(
                              context: context,
                              item: item,
                              isDownloaded: controller.isDownloaded(item.id),
                            ),
                          ),
                        ),
                      ),

                    const SizedBox(height: AppSpacing.xl),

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

class _FeatureGradientCard extends StatelessWidget {
  const _FeatureGradientCard({
    required this.title,
    required this.subtitle,
    required this.icon,
    required this.gradient,
    required this.onTap,
  });

  final String title;
  final String subtitle;
  final IconData icon;
  final Gradient gradient;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Material(
      color: Colors.transparent,
      borderRadius: BorderRadius.circular(AppRadius.lg),
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(AppRadius.lg),
        child: Ink(
          padding: const EdgeInsets.all(AppSpacing.md),
          decoration: BoxDecoration(
            gradient: gradient,
            borderRadius: BorderRadius.circular(AppRadius.lg),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Container(
                width: 34,
                height: 34,
                decoration: BoxDecoration(
                  color: Colors.white.withValues(alpha: 0.22),
                  borderRadius: BorderRadius.circular(10),
                ),
                child: Icon(icon, color: AppColors.onAccent, size: 19),
              ),
              const SizedBox(height: AppSpacing.lg),
              Text(
                title,
                style: const TextStyle(
                  color: AppColors.onAccent,
                  fontSize: 14.5,
                  fontWeight: FontWeight.w700,
                  height: 1.2,
                ),
              ),
              const SizedBox(height: 6),
              Text(
                subtitle,
                style: TextStyle(
                  color: Colors.white.withValues(alpha: 0.9),
                  fontSize: 10.5,
                  fontWeight: FontWeight.w500,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
