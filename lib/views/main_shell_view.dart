import 'package:flutter/material.dart';
import '../controllers/app_settings_controller.dart';
import '../services/app_content.dart';
import '../services/platform_bridge.dart';
import '../widgets/bottom_nav_bar.dart';
import '../widgets/local_components_sheet.dart';
import '../widgets/mini_player.dart';
import 'downloads_view.dart';
import 'home_view.dart';
import 'progress_view.dart';
import 'settings_view.dart';

/// Main shell hosting the 4 persistent bottom navigation tabs.
class MainShellView extends StatefulWidget {
  const MainShellView({super.key});

  @override
  State<MainShellView> createState() => _MainShellViewState();
}

class _MainShellViewState extends State<MainShellView>
    with WidgetsBindingObserver {
  static const _screens = ['home', 'progress', 'downloads', 'settings'];

  int _currentIndex = 0;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    AppContent.instance.refresh();
    PlatformBridge.instance.tabRequest.addListener(_onTabRequest);
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) PlatformBridge.instance.ready = true;
    });
    // Primeira utilização: só abre com o ecrã principal à frente de tudo.
    WidgetsBinding.instance.addPostFrameCallback((_) async {
      await Future<void>.delayed(const Duration(milliseconds: 800));
      if (!mounted || !(ModalRoute.of(context)?.isCurrent ?? false)) return;
      final settings = AppSettingsController.instance;
      if (settings.shouldAutoPromptLocalComponents) {
        await showLocalComponentsSheet(context);
        await settings.markLocalComponentsPromptSeen();
      }
    });
  }

  void _onTabRequest() {
    final tab = PlatformBridge.instance.tabRequest.value;
    if (tab != null && mounted) _selectTab(tab);
  }

  @override
  void dispose() {
    PlatformBridge.instance.tabRequest.removeListener(_onTabRequest);
    PlatformBridge.instance.ready = false;
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) AppContent.instance.refresh();
  }

  void _selectTab(int index) {
    if (index != _currentIndex) {
      AppContent.instance.track('screen', _screens[index]);
    }
    setState(() => _currentIndex = index);
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: IndexedStack(
        index: _currentIndex,
        children: [
          HomeView(onSeeAllDownloads: () => _selectTab(2)),
          const ProgressView(),
          const DownloadsView(),
          const SettingsView(),
        ],
      ),
      bottomNavigationBar: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          const MiniPlayer(),
          VidSnapBottomNavBar(
            currentIndex: _currentIndex,
            onTap: _selectTab,
          ),
        ],
      ),
    );
  }
}
