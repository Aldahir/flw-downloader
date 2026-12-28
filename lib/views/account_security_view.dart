import 'dart:convert';
import 'package:flutter/material.dart';
import 'package:share_plus/share_plus.dart';
import '../controllers/app_settings_controller.dart';
import '../services/api_service.dart';
import '../theme/app_tokens.dart';
import '../widgets/app_header.dart';
import '../widgets/gradient_button.dart';
import 'profile_view.dart';

/// Account data editing & security view for signed-in users.
/// Aligned with the repo's "O meu perfil › Segurança" features:
/// edit profile data, change password, active sessions, data export (Lei 22/11), and account deletion.
class AccountSecurityView extends StatefulWidget {
  const AccountSecurityView({super.key});

  @override
  State<AccountSecurityView> createState() => _AccountSecurityViewState();
}

class _AccountSecurityViewState extends State<AccountSecurityView> {
  final _profileKey = GlobalKey<FormState>();
  final _passKey = GlobalKey<FormState>();

  late TextEditingController _nameController;
  late TextEditingController _emailController;

  final _currentPassController = TextEditingController();
  final _newPassController = TextEditingController();
  final _confirmPassController = TextEditingController();
  bool _obscurePass = true;
  bool _obscureApiKey = true;

  @override
  void initState() {
    super.initState();
    final c = AppSettingsController.instance;
    _nameController = TextEditingController(text: c.userName);
    _emailController = TextEditingController(text: c.userEmail);
  }

  @override
  void dispose() {
    _nameController.dispose();
    _emailController.dispose();
    _currentPassController.dispose();
    _newPassController.dispose();
    _confirmPassController.dispose();
    super.dispose();
  }

  void _notify(String message) {
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(behavior: SnackBarBehavior.floating, content: Text(message)),
    );
  }

  Future<void> _saveProfile() async {
    if (!_profileKey.currentState!.validate()) return;
    final name = _nameController.text.trim();
    final email = _emailController.text.trim().toLowerCase();
    final res = await ApiService.instance.updateMe(name: name, email: email);
    if (res.ok) {
      await AppSettingsController.instance
          .updateProfile(name: name, email: email);
    }
    if (mounted) _notify(res.message);
  }

  Future<void> _changePassword() async {
    if (!_passKey.currentState!.validate()) return;
    final res = await ApiService.instance.changePassword(
      _currentPassController.text,
      _newPassController.text,
    );
    if (!mounted) return;
    if (res.ok) {
      _currentPassController.clear();
      _newPassController.clear();
      _confirmPassController.clear();
    }
    _notify(res.message);
  }

  Future<void> _requestDataExport() async {
    final box = context.findRenderObject() as RenderBox?;
    final origin =
        box == null ? null : box.localToGlobal(Offset.zero) & box.size;
    final data = await ApiService.instance.exportAccountData();
    if (!mounted) return;
    if (data == null) {
      _notify('Não foi possível exportar os dados.');
      return;
    }
    await SharePlus.instance.share(
      ShareParams(
        files: [XFile.fromData(utf8.encode(data), mimeType: 'application/json')],
        fileNameOverrides: ['flw-os-meus-dados.json'],
        sharePositionOrigin: origin,
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: AppColors.bgOf(context),
      body: SafeArea(
        child: Column(
          children: [
            const VidSnapAppBar(
              title: 'Conta e Segurança',
              trailing: SizedBox(width: 38),
            ),
            Expanded(
              child: ListView(
                padding: const EdgeInsets.fromLTRB(
                  AppSpacing.lg,
                  AppSpacing.sm,
                  AppSpacing.lg,
                  AppSpacing.xxl,
                ),
                children: [
                  // Edit account data
                  _CardSection(
                    title: 'Dados da conta',
                    child: Form(
                      key: _profileKey,
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          TextFormField(
                            controller: _nameController,
                            decoration: _inputDeco(
                              context,
                              'Nome completo',
                              Icons.person_outline_rounded,
                            ),
                            validator: (v) =>
                                (v == null || v.trim().length < 2)
                                    ? 'Nome inválido'
                                    : null,
                          ),
                          const SizedBox(height: AppSpacing.md),
                          TextFormField(
                            controller: _emailController,
                            keyboardType: TextInputType.emailAddress,
                            decoration: _inputDeco(
                              context,
                              'Email',
                              Icons.email_outlined,
                            ),
                            validator: (v) =>
                                (v == null || !v.contains('@'))
                                    ? 'Email inválido'
                                    : null,
                          ),
                          const SizedBox(height: AppSpacing.lg),
                          GradientButton(
                            label: 'Guardar alterações',
                            height: 46,
                            onPressed: _saveProfile,
                          ),
                        ],
                      ),
                    ),
                  ),
                  const SizedBox(height: AppSpacing.lg),

                  // Change password
                  _CardSection(
                    title: 'Alterar palavra-passe',
                    child: Form(
                      key: _passKey,
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          TextFormField(
                            controller: _currentPassController,
                            obscureText: _obscurePass,
                            decoration: _inputDeco(
                              context,
                              'Palavra-passe atual',
                              Icons.lock_outline_rounded,
                            ),
                            validator: (v) =>
                                (v == null || v.length < 6)
                                    ? 'Obrigatória'
                                    : null,
                          ),
                          const SizedBox(height: AppSpacing.md),
                          TextFormField(
                            controller: _newPassController,
                            obscureText: _obscurePass,
                            decoration: _inputDeco(
                              context,
                              'Nova palavra-passe',
                              Icons.lock_reset_rounded,
                            ).copyWith(
                              suffixIcon: IconButton(
                                onPressed: () => setState(
                                  () => _obscurePass = !_obscurePass,
                                ),
                                icon: Icon(
                                  _obscurePass
                                      ? Icons.visibility_outlined
                                      : Icons.visibility_off_outlined,
                                ),
                              ),
                            ),
                            validator: (v) =>
                                (v == null || v.length < 8)
                                    ? 'Mínimo 8 caracteres'
                                    : null,
                          ),
                          const SizedBox(height: AppSpacing.md),
                          TextFormField(
                            controller: _confirmPassController,
                            obscureText: _obscurePass,
                            decoration: _inputDeco(
                              context,
                              'Confirmar nova palavra-passe',
                              Icons.check_circle_outline_rounded,
                            ),
                            validator: (v) => v != _newPassController.text
                                ? 'As palavras-passe não coincidem'
                                : null,
                          ),
                          const SizedBox(height: AppSpacing.lg),
                          OutlinedButton(
                            style: OutlinedButton.styleFrom(
                              padding: const EdgeInsets.symmetric(vertical: 13),
                              side: BorderSide(
                                color: AppColors.accentTextOf(context),
                              ),
                              shape: RoundedRectangleBorder(
                                borderRadius:
                                    BorderRadius.circular(AppRadius.pill),
                              ),
                            ),
                            onPressed: _changePassword,
                            child: Text(
                              'Atualizar palavra-passe',
                              style: TextStyle(
                                color: AppColors.accentTextOf(context),
                                fontWeight: FontWeight.w700,
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                  const SizedBox(height: AppSpacing.lg),

                  // Security info & Privacy rights
                  _CardSection(
                    title: 'Segurança e privacidade',
                    child: Column(
                      children: [
                        ListTile(
                          contentPadding: EdgeInsets.zero,
                          leading: Icon(
                            Icons.vpn_key_outlined,
                            color: AppColors.accentTextOf(context),
                          ),
                          title: const Text(
                            'Chave de API (JWT)',
                            style: TextStyle(
                              fontSize: 13.5,
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                          subtitle: Text(
                            AppSettingsController.instance.hasApiKey
                                ? (_obscureApiKey
                                    ? 'Guardada · ••••••••••••••••'
                                    : AppSettingsController.instance.apiKey)
                                : 'Sem chave guardada — faz login para gerar',
                            maxLines: 2,
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(
                              fontSize: 11.5,
                              color: AppColors.mutedOf(context),
                            ),
                          ),
                          trailing: AppSettingsController.instance.hasApiKey
                              ? IconButton(
                                  onPressed: () => setState(
                                    () => _obscureApiKey = !_obscureApiKey,
                                  ),
                                  icon: Icon(
                                    _obscureApiKey
                                        ? Icons.visibility_outlined
                                        : Icons.visibility_off_outlined,
                                    size: 20,
                                  ),
                                )
                              : null,
                        ),
                        Divider(height: 1, color: AppColors.borderOf(context)),
                        ListTile(
                          contentPadding: EdgeInsets.zero,
                          leading: Icon(
                            Icons.devices_rounded,
                            color: AppColors.accentTextOf(context),
                          ),
                          title: const Text(
                            'Sessões ativas',
                            style: TextStyle(
                              fontSize: 13.5,
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                          subtitle: Text(
                            'Este aparelho · chave válida por 1 ano',
                            style: TextStyle(
                              fontSize: 11.5,
                              color: AppColors.mutedOf(context),
                            ),
                          ),
                        ),
                        Divider(height: 1, color: AppColors.borderOf(context)),
                        ListTile(
                          contentPadding: EdgeInsets.zero,
                          leading: Icon(
                            Icons.download_for_offline_outlined,
                            color: AppColors.accentTextOf(context),
                          ),
                          title: const Text(
                            'Pedir os meus dados',
                            style: TextStyle(
                              fontSize: 13.5,
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                          subtitle: Text(
                            'Cópia portátil conforme Lei n.º 22/11 (Angola)',
                            style: TextStyle(
                              fontSize: 11.5,
                              color: AppColors.mutedOf(context),
                            ),
                          ),
                          trailing: const Icon(Icons.chevron_right_rounded),
                          onTap: _requestDataExport,
                        ),
                        Divider(height: 1, color: AppColors.borderOf(context)),
                        ListTile(
                          contentPadding: EdgeInsets.zero,
                          leading: const Icon(
                            Icons.delete_forever_rounded,
                            color: AppColors.danger,
                          ),
                          title: const Text(
                            'Eliminar conta',
                            style: TextStyle(
                              fontSize: 13.5,
                              fontWeight: FontWeight.w700,
                              color: AppColors.danger,
                            ),
                          ),
                          onTap: () => confirmDeleteAccount(context),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }

  InputDecoration _inputDeco(
    BuildContext context,
    String label,
    IconData icon,
  ) {
    return InputDecoration(
      labelText: label,
      prefixIcon: Icon(icon, size: 20),
      filled: true,
      fillColor: AppColors.bgOf(context),
      border: OutlineInputBorder(
        borderRadius: BorderRadius.circular(8),
        borderSide: BorderSide(color: AppColors.borderOf(context)),
      ),
      enabledBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(8),
        borderSide: BorderSide(color: AppColors.borderOf(context)),
      ),
    );
  }
}

class _CardSection extends StatelessWidget {
  const _CardSection({required this.title, required this.child});

  final String title;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    return Container(
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(AppRadius.lg),
        border: Border.all(color: AppColors.borderOf(context)),
      ),
      child: Material(
        color: AppColors.surfaceOf(context),
        borderRadius: BorderRadius.circular(AppRadius.lg),
        clipBehavior: Clip.antiAlias,
        child: Padding(
          padding: const EdgeInsets.all(AppSpacing.lg),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                title,
                style: TextStyle(
                  fontSize: 14.5,
                  fontWeight: FontWeight.w700,
                  color: AppColors.textOf(context),
                ),
              ),
              const SizedBox(height: AppSpacing.md),
              child,
            ],
          ),
        ),
      ),
    );
  }
}
