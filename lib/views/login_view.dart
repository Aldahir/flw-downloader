import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import '../controllers/app_settings_controller.dart';
import '../l10n/app_strings.dart';
import '../services/api_service.dart';
import '../theme/app_tokens.dart';
import '../widgets/app_header.dart';
import '../widgets/flw_logo.dart';
import '../widgets/gradient_button.dart';
import 'forgot_password_view.dart';
import 'legal_view.dart';
import 'register_view.dart';

/// User login screen for FlowDownloader (flw).
class LoginView extends StatefulWidget {
  const LoginView({super.key});

  @override
  State<LoginView> createState() => _LoginViewState();
}

class _LoginViewState extends State<LoginView> {
  final _formKey = GlobalKey<FormState>();
  final _emailController = TextEditingController();
  final _passwordController = TextEditingController();
  bool _obscurePassword = true;
  bool _submitting = false;

  @override
  void dispose() {
    _emailController.dispose();
    _passwordController.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    if (!_formKey.currentState!.validate()) return;
    setState(() => _submitting = true);
    final res = await ApiService.instance.login(
      email: _emailController.text,
      password: _passwordController.text,
    );
    if (!mounted) return;
    setState(() => _submitting = false);

    if (!res.ok || res.accessToken == null) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          behavior: SnackBarBehavior.floating,
          content: Text(res.message),
        ),
      );
      return;
    }

    // O main.dart volta ao ecrã principal assim que a sessão começa.
    await AppSettingsController.instance.signIn(
      userId: res.userId!,
      email: res.email ?? _emailController.text,
      name: res.name,
      apiKey: res.accessToken!,
      tokenId: res.tokenId,
      tokenExpiresAt: res.expiresAt,
    );
  }

  Future<void> _editServerUrl() async {
    final controller =
        TextEditingController(text: AppSettingsController.instance.apiBaseUrl);
    final saved = await showDialog<String>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Endereço da API'),
        content: TextField(
          controller: controller,
          keyboardType: TextInputType.url,
          autocorrect: false,
          decoration: const InputDecoration(
            labelText: 'URL do servidor',
            hintText: 'Ex.: IP do computador na rede Wi-Fi',
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(),
            child: const Text('Cancelar'),
          ),
          FilledButton(
            onPressed: () => Navigator.of(ctx).pop(controller.text),
            child: const Text('Guardar'),
          ),
        ],
      ),
    );
    controller.dispose();
    if (saved == null || saved.trim().isEmpty) return;
    await AppSettingsController.instance.setApiBaseUrl(saved);
    if (!mounted) return;
    setState(() {});
  }

  @override
  Widget build(BuildContext context) {
    final s = AppStrings.of(context);

    return Scaffold(
      backgroundColor: AppColors.bgOf(context),
      body: SafeArea(
        child: Column(
          children: [
            VidSnapAppBar(
              title: s.signInTitle,
              trailing: const SizedBox(width: 38),
            ),
            Expanded(
              child: SingleChildScrollView(
                padding: const EdgeInsets.fromLTRB(
                  AppSpacing.lg,
                  AppSpacing.md,
                  AppSpacing.lg,
                  AppSpacing.xxl,
                ),
                child: Form(
                  key: _formKey,
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      Center(
                        child: const FlwMark(size: 72),
                      ),
                      const SizedBox(height: AppSpacing.lg),
                      const Center(child: FlwWordmark(fontSize: 24)),
                      const SizedBox(height: AppSpacing.xxl),

                      TextFormField(
                        controller: _emailController,
                        keyboardType: TextInputType.emailAddress,
                        decoration: InputDecoration(
                          labelText: s.emailLabel,
                          prefixIcon: const Icon(Icons.email_outlined),
                          filled: true,
                          fillColor: AppColors.surfaceOf(context),
                          border: OutlineInputBorder(
                            borderRadius: BorderRadius.circular(AppRadius.md),
                            borderSide: BorderSide(
                              color: AppColors.borderOf(context),
                            ),
                          ),
                        ),
                        validator: (v) {
                          if (v == null || !v.contains('@')) {
                            return 'Email inválido';
                          }
                          return null;
                        },
                      ),
                      const SizedBox(height: AppSpacing.md),

                      TextFormField(
                        controller: _passwordController,
                        obscureText: _obscurePassword,
                        decoration: InputDecoration(
                          labelText: s.passwordLabel,
                          prefixIcon: const Icon(Icons.lock_outline_rounded),
                          suffixIcon: IconButton(
                            onPressed: () => setState(
                              () => _obscurePassword = !_obscurePassword,
                            ),
                            icon: Icon(
                              _obscurePassword
                                  ? Icons.visibility_outlined
                                  : Icons.visibility_off_outlined,
                            ),
                          ),
                          filled: true,
                          fillColor: AppColors.surfaceOf(context),
                          border: OutlineInputBorder(
                            borderRadius: BorderRadius.circular(AppRadius.md),
                            borderSide: BorderSide(
                              color: AppColors.borderOf(context),
                            ),
                          ),
                        ),
                        validator: (v) {
                          if (v == null || v.length < 6) {
                            return 'Mínimo 6 caracteres';
                          }
                          return null;
                        },
                      ),
                      const SizedBox(height: AppSpacing.xs),
                      Align(
                        alignment: Alignment.centerRight,
                        child: TextButton(
                          onPressed: () => Navigator.of(context).push(
                            MaterialPageRoute(
                              builder: (_) => ForgotPasswordView(
                                initialEmail: _emailController.text.trim(),
                              ),
                            ),
                          ),
                          child: Text(
                            'Esqueci a palavra-passe',
                            style: TextStyle(
                              fontSize: 12.5,
                              fontWeight: FontWeight.w600,
                              color: AppColors.accentTextOf(context),
                            ),
                          ),
                        ),
                      ),
                      const SizedBox(height: AppSpacing.md),

                      GradientButton(
                        label: _submitting ? 'A entrar...' : s.signInTitle,
                        onPressed: _submitting ? null : _submit,
                      ),
                      const SizedBox(height: AppSpacing.md),

                      TextButton(
                        onPressed: () {
                          Navigator.of(context).pushReplacement(
                            MaterialPageRoute(
                              builder: (_) => const RegisterView(),
                            ),
                          );
                        },
                        child: Text(
                          s.createAccountTitle,
                          style: TextStyle(
                            fontWeight: FontWeight.w700,
                            color: AppColors.accentTextOf(context),
                          ),
                        ),
                      ),
                      const SizedBox(height: AppSpacing.xs),
                      if (kDebugMode) Center(
                        child: TextButton.icon(
                          onPressed: _editServerUrl,
                          icon: Icon(
                            Icons.dns_outlined,
                            size: 15,
                            color: AppColors.mutedOf(context),
                          ),
                          label: Text(
                            AppSettingsController.instance.apiBaseUrl,
                            style: TextStyle(
                              fontSize: 12,
                              color: AppColors.mutedOf(context),
                            ),
                          ),
                        ),
                      ),
                      const SizedBox(height: AppSpacing.sm),

                      Row(
                        mainAxisAlignment: MainAxisAlignment.center,
                        children: [
                          TextButton(
                            onPressed: () => Navigator.of(context).push(
                              MaterialPageRoute(
                                builder: (_) => const LegalView(
                                  docType: LegalDocType.terms,
                                ),
                              ),
                            ),
                            child: Text(
                              s.termsTitle,
                              style: TextStyle(
                                fontSize: 11.5,
                                color: AppColors.mutedOf(context),
                              ),
                            ),
                          ),
                          Text('·',
                              style:
                                  TextStyle(color: AppColors.mutedOf(context))),
                          TextButton(
                            onPressed: () => Navigator.of(context).push(
                              MaterialPageRoute(
                                builder: (_) => const LegalView(
                                  docType: LegalDocType.privacy,
                                ),
                              ),
                            ),
                            child: Text(
                              s.privacyTitle,
                              style: TextStyle(
                                fontSize: 11.5,
                                color: AppColors.mutedOf(context),
                              ),
                            ),
                          ),
                        ],
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
