import 'dart:async';
import 'package:flutter/material.dart';
import '../controllers/app_settings_controller.dart';
import '../l10n/app_strings.dart';
import '../services/api_service.dart';
import '../services/platform_bridge.dart';
import '../app_version.dart';
import '../theme/app_tokens.dart';
import '../widgets/app_header.dart';
import '../widgets/surface_card.dart';
import '../widgets/user_avatar.dart';
import 'account_security_view.dart';
import 'legal_view.dart';
import 'notifications_view.dart';
import 'plans_view.dart';

/// Confirma e termina a sessão neste telemóvel, sem esperar pelo servidor.
Future<void> confirmSignOut(BuildContext context) async {
  final s = AppStrings.of(context);
  final confirmed = await showDialog<bool>(
    context: context,
    builder: (dialogContext) => AlertDialog(
      title: Text(s.signOut),
      content: const Text('Queres terminar a sessão neste telemóvel?'),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(dialogContext).pop(false),
          child: Text(s.cancel),
        ),
        FilledButton(
          onPressed: () => Navigator.of(dialogContext).pop(true),
          child: Text(s.signOut),
        ),
      ],
    ),
  );
  if (confirmed != true) return;
  // O pedido leva a chave atual; se não houver rede, a sessão local sai na mesma.
  unawaited(ApiService.instance.logout());
  await AppSettingsController.instance.signOut();
}

/// Pede a palavra-passe e elimina a conta no servidor e no telemóvel.
Future<void> confirmDeleteAccount(BuildContext context) async {
  final s = AppStrings.of(context);
  final messenger = ScaffoldMessenger.of(context);
  var password = '';
  final confirmed = await showDialog<bool>(
    context: context,
    builder: (dialogContext) => AlertDialog(
      backgroundColor: AppColors.surfaceOf(dialogContext),
      title: Text(s.deleteAccount),
      content: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Text(s.deleteAccountConfirm),
          const SizedBox(height: AppSpacing.md),
          TextField(
            obscureText: true,
            onChanged: (v) => password = v,
            decoration: InputDecoration(labelText: s.passwordLabel),
          ),
        ],
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(dialogContext).pop(false),
          child: Text(s.cancel),
        ),
        FilledButton(
          style: FilledButton.styleFrom(backgroundColor: AppColors.danger),
          onPressed: () => Navigator.of(dialogContext).pop(true),
          child: Text(s.confirm),
        ),
      ],
    ),
  );
  if (confirmed != true) return;
  final res = await ApiService.instance.deleteMe(password);
  if (res.ok) await AppSettingsController.instance.deleteAccount();
  messenger.showSnackBar(
    SnackBar(behavior: SnackBarBehavior.floating, content: Text(res.message)),
  );
}

/// Perfil: foto, contadores, atalhos da conta e versão da app.
class ProfileView extends StatelessWidget {
  const ProfileView({super.key});

  /// No Android abre as definições de notificações da app; nos outros
  /// sistemas mostra os avisos.
  Future<void> _manageNotifications(BuildContext context) async {
    final navigator = Navigator.of(context);
    if (await PlatformBridge.instance.openNotificationSettings()) return;
    navigator.push(
      MaterialPageRoute(builder: (_) => const NotificationsView()),
    );
  }

  @override
  Widget build(BuildContext context) {
    final s = AppStrings.of(context);
    final controller = AppSettingsController.instance;

    void open(Widget view) =>
        Navigator.of(context).push(MaterialPageRoute(builder: (_) => view));

    return ListenableBuilder(
      listenable: controller,
      builder: (context, _) {
        return Scaffold(
          backgroundColor: AppColors.bgOf(context),
          body: SafeArea(
            child: Column(
              children: [
                VidSnapAppBar(
                  title: s.profileTitle,
                  trailing: const SizedBox(width: 38),
                ),
                Expanded(
                  // O rodapé fica no fundo quando sobra espaço.
                  child: CustomScrollView(
                    slivers: [
                      SliverPadding(
                        padding: const EdgeInsets.fromLTRB(
                          AppSpacing.lg,
                          AppSpacing.md,
                          AppSpacing.lg,
                          0,
                        ),
                        sliver: SliverList.list(
                          children: [
                            SurfaceCard(
                              child: Padding(
                                padding: const EdgeInsets.symmetric(
                                  horizontal: AppSpacing.md,
                                  vertical: AppSpacing.xl,
                                ),
                                child: Column(
                                  children: [
                                    const UserAvatar(size: 84, editable: true),
                                    const SizedBox(height: AppSpacing.md),
                                    Text(
                                      controller.userName,
                                      textAlign: TextAlign.center,
                                      style: Theme.of(context)
                                          .textTheme
                                          .titleLarge,
                                    ),
                                    const SizedBox(height: AppSpacing.xl),
                                    Row(
                                      children: [
                                        _Stat(
                                          label: s.navDownloads,
                                          value: controller.downloads.length,
                                        ),
                                        _Stat(
                                          label: 'Gostos',
                                          value: controller.likedIds.length,
                                        ),
                                        _Stat(
                                          label: 'Guardados',
                                          value:
                                              controller.watchLaterIds.length,
                                        ),
                                        _Stat(
                                          label: 'Legendas',
                                          value: controller.transcribedCount,
                                        ),
                                      ],
                                    ),
                                  ],
                                ),
                              ),
                            ),
                            const SizedBox(height: AppSpacing.lg),
                            SurfaceCard(
                              child: Column(
                                children: [
                                  _Entry(
                                    icon: Icons.manage_accounts_outlined,
                                    title: 'Conta e Segurança',
                                    subtitle: 'Alterar dados e palavra-passe',
                                    onTap: () =>
                                        open(const AccountSecurityView()),
                                  ),
                                  const CardDivider(),
                                  _Entry(
                                    icon: Icons.workspace_premium_outlined,
                                    title: 'Planos e Preços',
                                    subtitle: 'Gratuito · Pro Base, Plus e Max',
                                    onTap: () => open(const PlansView()),
                                  ),
                                  const CardDivider(),
                                  _Entry(
                                    icon: Icons.privacy_tip_outlined,
                                    title: s.privacyTitle,
                                    onTap: () => open(const LegalView(
                                      docType: LegalDocType.privacy,
                                    )),
                                  ),
                                  const CardDivider(),
                                  _Entry(
                                    icon: Icons.notifications_none_rounded,
                                    title: 'Gerir Notificações',
                                    onTap: () => _manageNotifications(context),
                                  ),
                                  const CardDivider(),
                                  _Entry(
                                    icon: Icons.logout_rounded,
                                    title: s.signOut,
                                    chevron: false,
                                    color: AppColors.textOf(context),
                                    onTap: () => confirmSignOut(context),
                                  ),
                                ],
                              ),
                            ),
                          ],
                        ),
                      ),
                      SliverFillRemaining(
                        hasScrollBody: false,
                        child: Align(
                          alignment: Alignment.bottomCenter,
                          child: Padding(
                            padding: const EdgeInsets.all(AppSpacing.lg),
                            child: Text(
                              'Versão ${AppVersion.name} • Build ${AppVersion.build}\n'
                              'FLW Downloader • Todos os direitos reservados\n'
                              '${AppVersion.releaseYear} ${AppVersion.owner}',
                              textAlign: TextAlign.center,
                              style: Theme.of(context).textTheme.bodySmall,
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
        );
      },
    );
  }
}

class _Entry extends StatelessWidget {
  const _Entry({
    required this.icon,
    required this.title,
    required this.onTap,
    this.subtitle,
    this.chevron = true,
    this.color,
  });

  final IconData icon;
  final String title;
  final String? subtitle;
  final bool chevron;
  final Color? color;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final subtitle = this.subtitle;
    return ListTile(
      minTileHeight: 60,
      contentPadding: const EdgeInsets.symmetric(
        horizontal: AppSpacing.lg,
        vertical: AppSpacing.xs,
      ),
      leading: Icon(icon, color: color ?? AppColors.accentTextOf(context)),
      title: Text(title),
      subtitle: subtitle == null
          ? null
          : Text(subtitle, style: Theme.of(context).textTheme.bodySmall),
      trailing: chevron ? const Icon(Icons.chevron_right_rounded) : null,
      onTap: onTap,
    );
  }
}

/// Um contador do cartão do perfil; os quatro repartem a largura.
class _Stat extends StatelessWidget {
  const _Stat({required this.label, required this.value});

  final String label;
  final int value;

  @override
  Widget build(BuildContext context) {
    return Expanded(
      child: Column(
        children: [
          Text(
            '$value',
            style: TextStyle(
              fontSize: 20,
              fontWeight: FontWeight.w800,
              color: AppColors.accentTextOf(context),
            ),
          ),
          const SizedBox(height: 2),
          FittedBox(
            fit: BoxFit.scaleDown,
            child: Text(
              label,
              style: TextStyle(
                fontSize: 12,
                color: AppColors.mutedOf(context),
              ),
            ),
          ),
        ],
      ),
    );
  }
}
