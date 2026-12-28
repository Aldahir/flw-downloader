import 'package:flutter/material.dart';

import '../services/app_content.dart';
import '../theme/app_tokens.dart';
import '../widgets/app_header.dart';

/// Avisos enviados pela administração. Abrir o ecrã marca-os como lidos.
class NotificationsView extends StatefulWidget {
  const NotificationsView({super.key});

  @override
  State<NotificationsView> createState() => _NotificationsViewState();
}

class _NotificationsViewState extends State<NotificationsView> {
  bool _loading = true;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    await AppContent.instance.refresh();
    if (!mounted) return;
    setState(() => _loading = false);
    await AppContent.instance.markRead();
  }

  IconData _icon(Object? kind) => switch (kind) {
    'success' => Icons.check_circle_outline_rounded,
    'warning' => Icons.warning_amber_rounded,
    _ => Icons.info_outline_rounded,
  };

  Color _color(BuildContext context, Object? kind) => switch (kind) {
    'success' => const Color(0xFF15803D),
    'warning' => AppColors.warn,
    _ => AppColors.accentTextOf(context),
  };

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: AppColors.bgOf(context),
      body: SafeArea(
        child: Column(
          children: [
            const VidSnapAppBar(
              title: 'Notificações',
              trailing: SizedBox(width: 38),
            ),
            Expanded(
              child: ListenableBuilder(
                listenable: AppContent.instance,
                builder: (context, _) {
                  final items = AppContent.instance.notifications;
                  if (items.isEmpty) {
                    return Center(
                      child: _loading
                          ? const CircularProgressIndicator()
                          : const Text('Ainda não tens notificações.'),
                    );
                  }
                  return RefreshIndicator(
                    onRefresh: _load,
                    child: ListView.separated(
                      padding: const EdgeInsets.all(AppSpacing.lg),
                      itemCount: items.length,
                      separatorBuilder: (_, _) =>
                          const SizedBox(height: AppSpacing.sm),
                      itemBuilder: (context, i) {
                        final item = items[i];
                        return Material(
                          color: AppColors.surfaceOf(context),
                          borderRadius: BorderRadius.circular(AppRadius.lg),
                          child: ListTile(
                            leading: Icon(
                              _icon(item['kind']),
                              color: _color(context, item['kind']),
                            ),
                            title: Text(
                              '${item['title']}',
                              style: TextStyle(
                                fontWeight: item['read'] == true
                                    ? FontWeight.w500
                                    : FontWeight.w800,
                              ),
                            ),
                            subtitle: Text('${item['body']}\n${item['date']}'),
                          ),
                        );
                      },
                    ),
                  );
                },
              ),
            ),
          ],
        ),
      ),
    );
  }
}
