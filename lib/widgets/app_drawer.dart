import 'package:flutter/material.dart';

import '../controllers/app_settings_controller.dart';
import '../services/app_content.dart';
import '../theme/app_tokens.dart';
import '../views/about_view.dart';
import '../views/contact_view.dart';
import '../views/help_view.dart';
import '../views/legal_view.dart';
import '../views/notifications_view.dart';
import '../views/plans_view.dart';
import '../views/profile_view.dart';
import '../views/qr_generator_view.dart';
import '../views/qr_reader_view.dart';
import '../views/tools_view.dart';
import '../views/transcribe_view.dart';
import 'user_avatar.dart';

/// Menu lateral.
class AppDrawer extends StatelessWidget {
  const AppDrawer({super.key, required this.onClose});

  final VoidCallback onClose;

  void _open(BuildContext context, Widget page) {
    final navigator = Navigator.of(context);
    onClose();
    navigator.push(MaterialPageRoute(builder: (_) => page));
  }

  Widget _item(
    BuildContext context,
    IconData icon,
    String title,
    Widget page, {
    double indent = 0,
  }) =>
      ListTile(
        contentPadding: EdgeInsets.only(left: AppSpacing.lg + indent),
        leading: Icon(icon, color: AppColors.accentTextOf(context)),
        title: Text(title),
        onTap: () => _open(context, page),
      );

  @override
  Widget build(BuildContext context) {
    final user = AppSettingsController.instance;
    return Drawer(
      backgroundColor: AppColors.surfaceOf(context),
      child: SafeArea(
        child: ListView(
          padding: const EdgeInsets.symmetric(vertical: AppSpacing.md),
          children: [
            // 1. Utilizador
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: AppSpacing.md),
              child: Card(
                margin: EdgeInsets.zero,
                color: AppColors.surfaceTintOf(context),
                elevation: 0,
                child: ListTile(
                  contentPadding: const EdgeInsets.all(AppSpacing.md),
                  leading: const UserAvatar(size: 52),
                  title: Text(
                    user.userName,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(fontWeight: FontWeight.w800),
                  ),
                  subtitle: Text(
                    user.userEmail,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                  ),
                  onTap: () => _open(context, const ProfileView()),
                ),
              ),
            ),
            const SizedBox(height: AppSpacing.sm),
            ListTile(
              contentPadding: const EdgeInsets.symmetric(
                  horizontal: AppSpacing.lg),
              leading: Badge.count(
                count: AppContent.instance.unread,
                isLabelVisible: AppContent.instance.unread > 0,
                child: Icon(Icons.notifications_none_rounded,
                    color: AppColors.accentTextOf(context)),
              ),
              title: const Text('Notificações'),
              onTap: () => _open(context, const NotificationsView()),
            ),
            // 2. Serviços
            ExpansionTile(
              initiallyExpanded: true,
              shape: const Border(),
              leading: Icon(Icons.qr_code_2_rounded,
                  color: AppColors.accentTextOf(context)),
              title: const Text('Serviços'),
              children: [
                _item(context, Icons.qr_code_scanner_rounded, 'Ler QR Code',
                    const QrReaderView(),
                    indent: AppSpacing.xl),
                _item(context, Icons.qr_code_rounded, 'Gerar QR Code',
                    const QrGeneratorView(),
                    indent: AppSpacing.xl),
              ],
            ),
            // 3. Transcrição
            _item(context, Icons.subtitles_outlined, 'Transcrição',
                const TranscribeView()),
            const Divider(),
            _item(context, Icons.construction_rounded, 'Ferramentas',
                const ToolsView()),
            _item(context, Icons.workspace_premium_outlined, 'Planos e preços',
                const PlansView()),
            const Divider(),
            _item(context, Icons.support_agent_rounded, 'Contactos',
                const ContactView()),
            _item(context, Icons.help_outline_rounded, 'Ajuda e FAQs',
                const HelpView()),
            const Divider(),
            _item(context, Icons.description_outlined, 'Termos e condições',
                const LegalView(docType: LegalDocType.terms)),
            _item(context, Icons.privacy_tip_outlined, 'Políticas de privacidade',
                const LegalView(docType: LegalDocType.privacy)),
            _item(context, Icons.info_outline_rounded, 'Sobre a app',
                const AboutView()),
          ],
        ),
      ),
    );
  }
}
