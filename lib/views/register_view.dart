import 'package:flutter/material.dart';
import '../controllers/app_settings_controller.dart';
import '../l10n/app_strings.dart';
import '../services/api_service.dart';
import '../theme/app_tokens.dart';
import '../widgets/app_header.dart';
import '../widgets/gradient_button.dart';
import 'legal_view.dart';
import 'login_view.dart';

/// Account registration screen for FlowDownloader (flw).
class RegisterView extends StatefulWidget {
  const RegisterView({super.key});

  @override
  State<RegisterView> createState() => _RegisterViewState();
}

class _RegisterViewState extends State<RegisterView> {
  final _formKey = GlobalKey<FormState>();
  final _nameController = TextEditingController();
  final _emailController = TextEditingController();
  final _passwordController = TextEditingController();
  final _confirmController = TextEditingController();
  bool _acceptedPolicies = false;
  bool _obscurePassword = true;
  bool _submitting = false;

  @override
  void dispose() {
    _nameController.dispose();
    _emailController.dispose();
    _passwordController.dispose();
    _confirmController.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    if (!_formKey.currentState!.validate()) return;
    if (!_acceptedPolicies) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          behavior: SnackBarBehavior.floating,
          content: Text(AppStrings.of(context).acceptPolicies),
        ),
      );
      return;
    }
    setState(() => _submitting = true);
    final res = await ApiService.instance.register(
      name: _nameController.text,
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

  @override
  Widget build(BuildContext context) {
    final s = AppStrings.of(context);

    return Scaffold(
      backgroundColor: AppColors.bgOf(context),
      body: SafeArea(
        child: Column(
          children: [
            VidSnapAppBar(
              title: s.createAccountTitle,
              trailing: const SizedBox(width: 38),
            ),
            Expanded(
              child: SingleChildScrollView(
                padding: const EdgeInsets.fromLTRB(
                  AppSpacing.lg,
                  AppSpacing.sm,
                  AppSpacing.lg,
                  AppSpacing.xxl,
                ),
                child: Form(
                  key: _formKey,
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      TextFormField(
                        controller: _nameController,
                        textCapitalization: TextCapitalization.words,
                        decoration: InputDecoration(
                          labelText: s.fullNameLabel,
                          prefixIcon: const Icon(Icons.person_outline_rounded),
                          filled: true,
                          fillColor: AppColors.surfaceOf(context),
                          border: OutlineInputBorder(
                            borderRadius: BorderRadius.circular(AppRadius.md),
                          ),
                        ),
                        validator: (v) => (v == null || v.trim().length < 2)
                            ? 'Nome inválido'
                            : null,
                      ),
                      const SizedBox(height: AppSpacing.md),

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
                          ),
                        ),
                        validator: (v) => (v == null || !v.contains('@'))
                            ? 'Email inválido'
                            : null,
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
                          ),
                        ),
                        validator: (v) => (v == null || v.length < 8)
                            ? 'Mínimo 8 caracteres'
                            : null,
                      ),
                      const SizedBox(height: AppSpacing.md),

                      TextFormField(
                        controller: _confirmController,
                        obscureText: _obscurePassword,
                        decoration: InputDecoration(
                          labelText: s.confirmPasswordLabel,
                          prefixIcon: const Icon(Icons.lock_reset_rounded),
                          filled: true,
                          fillColor: AppColors.surfaceOf(context),
                          border: OutlineInputBorder(
                            borderRadius: BorderRadius.circular(AppRadius.md),
                          ),
                        ),
                        validator: (v) => (v != _passwordController.text)
                            ? 'As palavras-passe não coincidem'
                            : null,
                      ),
                      const SizedBox(height: AppSpacing.md),

                      CheckboxListTile(
                        value: _acceptedPolicies,
                        contentPadding: EdgeInsets.zero,
                        controlAffinity: ListTileControlAffinity.leading,
                        activeColor: AppColors.accent,
                        onChanged: (v) =>
                            setState(() => _acceptedPolicies = v ?? false),
                        title: Wrap(
                          spacing: 4,
                          children: [
                            Text(
                              s.acceptPolicies,
                              style: TextStyle(
                                fontSize: 12.5,
                                color: AppColors.mutedOf(context),
                              ),
                            ),
                            InkWell(
                              onTap: () => Navigator.of(context).push(
                                MaterialPageRoute(
                                  builder: (_) => const LegalView(
                                    docType: LegalDocType.terms,
                                  ),
                                ),
                              ),
                              child: Text(
                                s.termsTitle,
                                style: TextStyle(
                                  fontSize: 12.5,
                                  fontWeight: FontWeight.w700,
                                  color: AppColors.accentTextOf(context),
                                ),
                              ),
                            ),
                            InkWell(
                              onTap: () => Navigator.of(context).push(
                                MaterialPageRoute(
                                  builder: (_) => const LegalView(
                                    docType: LegalDocType.privacy,
                                  ),
                                ),
                              ),
                              child: Text(
                                s.privacyTitle,
                                style: TextStyle(
                                  fontSize: 12.5,
                                  fontWeight: FontWeight.w700,
                                  color: AppColors.accentTextOf(context),
                                ),
                              ),
                            ),
                          ],
                        ),
                      ),
                      const SizedBox(height: AppSpacing.lg),

                      GradientButton(
                        label: _submitting ? 'A criar conta...' : s.createAccountTitle,
                        onPressed: _submitting ? null : _submit,
                      ),
                      const SizedBox(height: AppSpacing.md),

                      TextButton(
                        onPressed: () {
                          Navigator.of(context).pushReplacement(
                            MaterialPageRoute(
                              builder: (_) => const LoginView(),
                            ),
                          );
                        },
                        child: Text(
                          s.signInTitle,
                          style: TextStyle(
                            fontWeight: FontWeight.w700,
                            color: AppColors.accentTextOf(context),
                          ),
                        ),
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
