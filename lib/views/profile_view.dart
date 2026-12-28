import 'dart:async';
import 'package:flutter/material.dart';
import '../controllers/app_settings_controller.dart';
import '../l10n/app_strings.dart';
import '../services/api_service.dart';
import '../theme/app_tokens.dart';
import '../widgets/app_header.dart';
import '../widgets/user_avatar.dart';
import 'account_security_view.dart';
import 'legal_view.dart';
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

/// User profile screen with stats, sign out, and delete account confirmation.
class ProfileView extends StatelessWidget {
  const ProfileView({super.key});

  @override
  Widget build(BuildContext context) {
    final s = AppStrings.of(context);
    final controller = AppSettingsController.instance;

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
                  child: ListView(
                    padding: const EdgeInsets.fromLTRB(
                      AppSpacing.lg,
                      AppSpacing.md,
                      AppSpacing.lg,
                      AppSpacing.xxl,
                    ),
                    children: [
                      // Profile summary card
                      Container(
                        padding: const EdgeInsets.all(AppSpacing.xl),
                        decoration: BoxDecoration(
                          color: AppColors.surfaceOf(context),
                          borderRadius: BorderRadius.circular(AppRadius.xl),
                          border:
                              Border.all(color: AppColors.borderOf(context)),
                        ),
                        child: Column(
                          children: [
                            const UserAvatar(size: 72, editable: true),
                            const SizedBox(height: AppSpacing.md),
                            Text(
                              controller.userName,
                              style: Theme.of(context).textTheme.titleLarge,
                            ),
                            const SizedBox(height: 4),
                            Text(
                              controller.userEmail,
                              style: Theme.of(context).textTheme.bodySmall,
                            ),
                            const SizedBox(height: AppSpacing.lg),
                            Row(
                              mainAxisAlignment: MainAxisAlignment.spaceEvenly,
                              children: [
                                _StatChip(
                                  label: s.navDownloads,
                                  value: '${controller.downloads.length}',
                                ),
                                _StatChip(
                                  label: s.actionLike,
                                  value: '${controller.likedIds.length}',
                                ),
                                _StatChip(
                                  label: s.actionSaveLater,
                                  value: '${controller.watchLaterIds.length}',
                                ),
                              ],
                            ),
                          ],
                        ),
                      ),
                      const SizedBox(height: AppSpacing.lg),

                      // Account actions
                      Container(
                        decoration: BoxDecoration(
                          borderRadius: BorderRadius.circular(AppRadius.lg),
                          border:
                              Border.all(color: AppColors.borderOf(context)),
                        ),
                        child: Material(
                          color: AppColors.surfaceOf(context),
                          borderRadius: BorderRadius.circular(AppRadius.lg),
                          clipBehavior: Clip.antiAlias,
                          child: Column(
                            children: [
                              ListTile(
                                leading: Icon(
                                  Icons.manage_accounts_outlined,
                                  color: AppColors.accentTextOf(context),
                                ),
                                title: const Text('Conta e Segurança'),
                                subtitle: const Text(
                                  'Alterar dados e palavra-passe',
                                  style: TextStyle(fontSize: 11.5),
                                ),
                                trailing:
                                    const Icon(Icons.chevron_right_rounded),
                                onTap: () => Navigator.of(context).push(
                                  MaterialPageRoute(
                                    builder: (_) => const AccountSecurityView(),
                                  ),
                                ),
                              ),
                              Divider(
                                height: 1,
                                color: AppColors.borderOf(context),
                              ),
                              ListTile(
                                leading: Icon(
                                  Icons.workspace_premium_outlined,
                                  color: AppColors.accentTextOf(context),
                                ),
                                title: const Text('Planos e Preços'),
                                subtitle: const Text(
                                  'Gratuito · Pro Base, Plus e Max (Kz)',
                                  style: TextStyle(fontSize: 11.5),
                                ),
                                trailing:
                                    const Icon(Icons.chevron_right_rounded),
                                onTap: () => Navigator.of(context).push(
                                  MaterialPageRoute(
                                    builder: (_) => const PlansView(),
                                  ),
                                ),
                              ),
                              Divider(
                                height: 1,
                                color: AppColors.borderOf(context),
                              ),
                              ListTile(
                                leading: Icon(
                                  Icons.privacy_tip_outlined,
                                  color: AppColors.accentTextOf(context),
                                ),
                                title: Text(s.privacyTitle),
                                trailing:
                                    const Icon(Icons.chevron_right_rounded),
                                onTap: () => Navigator.of(context).push(
                                  MaterialPageRoute(
                                    builder: (_) => const LegalView(
                                      docType: LegalDocType.privacy,
                                    ),
                                  ),
                                ),
                              ),
                              Divider(
                                height: 1,
                                color: AppColors.borderOf(context),
                              ),
                              ListTile(
                                leading: Icon(
                                  Icons.logout_rounded,
                                  color: AppColors.textOf(context),
                                ),
                                title: Text(s.signOut),
                                onTap: () => confirmSignOut(context),
                              ),
                              Divider(
                                height: 1,
                                color: AppColors.borderOf(context),
                              ),
                              ListTile(
                                leading: const Icon(
                                  Icons.delete_forever_rounded,
                                  color: AppColors.danger,
                                ),
                                title: Text(
                                  s.deleteAccount,
                                  style: const TextStyle(
                                    color: AppColors.danger,
                                    fontWeight: FontWeight.w600,
                                  ),
                                ),
                                onTap: () => confirmDeleteAccount(context),
                              ),
                            ],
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

class _StatChip extends StatelessWidget {
  const _StatChip({required this.label, required this.value});

  final String label;
  final String value;

  @override
  Widget build(BuildContext context) {
    return Column(
      children: [
        Text(
          value,
          style: TextStyle(
            fontSize: 18,
            fontWeight: FontWeight.w800,
            color: AppColors.accentTextOf(context),
          ),
        ),
        const SizedBox(height: 2),
        ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 88),
          child: Text(
            label,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            textAlign: TextAlign.center,
            style: TextStyle(
              fontSize: 11,
              color: AppColors.mutedOf(context),
            ),
          ),
        ),
      ],
    );
  }
}
