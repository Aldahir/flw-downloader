import 'package:flutter/material.dart';
import '../controllers/app_settings_controller.dart';
import '../l10n/app_strings.dart';
import '../theme/app_tokens.dart';
import '../widgets/flw_logo.dart';
import '../widgets/gradient_button.dart';
import 'legal_view.dart';
import 'login_view.dart';
import 'main_shell_view.dart';
import 'register_view.dart';

/// Forces authentication before entering the main app.
/// Automatically switches to [MainShellView] once signed in with a valid apiKey.
class AuthGateView extends StatelessWidget {
  const AuthGateView({super.key});

  @override
  Widget build(BuildContext context) {
    final controller = AppSettingsController.instance;
    final s = AppStrings.of(context);

    return ListenableBuilder(
      listenable: controller,
      builder: (context, _) {
        if (controller.isAuthenticated) {
          // Um utilizador novo recebe um ecrã principal novo, sem estado antigo.
          return MainShellView(key: ValueKey(controller.userId));
        }

        return Scaffold(
          backgroundColor: AppColors.bgOf(context),
          body: SafeArea(
            child: Padding(
              padding: const EdgeInsets.all(AppSpacing.xl),
              child: Column(
                mainAxisAlignment: MainAxisAlignment.center,
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  const Spacer(),
                  Center(
                    child: const FlwMark(size: 88),
                  ),
                  const SizedBox(height: AppSpacing.lg),
                  const Center(child: FlwWordmark(fontSize: 24)),
                  const SizedBox(height: AppSpacing.sm),
                  Text(
                    'Inicia sessão ou cria uma conta para pesquisar, descarregar e sincronizar os teus ficheiros com a API.',
                    textAlign: TextAlign.center,
                    style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                          color: AppColors.mutedOf(context),
                        ),
                  ),
                  const Spacer(),
                  GradientButton(
                    label: s.signInTitle,
                    icon: Icons.login_rounded,
                    onPressed: () => Navigator.of(context).push(
                      MaterialPageRoute(builder: (_) => const LoginView()),
                    ),
                  ),
                  const SizedBox(height: AppSpacing.md),
                  OutlinedButton.icon(
                    style: OutlinedButton.styleFrom(
                      padding: const EdgeInsets.symmetric(vertical: 14),
                      side: BorderSide(color: AppColors.accentTextOf(context)),
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(AppRadius.pill),
                      ),
                    ),
                    onPressed: () => Navigator.of(context).push(
                      MaterialPageRoute(builder: (_) => const RegisterView()),
                    ),
                    icon: Icon(
                      Icons.person_add_alt_1_outlined,
                      color: AppColors.accentTextOf(context),
                    ),
                    label: Text(
                      s.createAccountTitle,
                      style: TextStyle(
                        fontWeight: FontWeight.w700,
                        color: AppColors.accentTextOf(context),
                      ),
                    ),
                  ),
                  const SizedBox(height: AppSpacing.lg),
                  Row(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      TextButton(
                        onPressed: () => Navigator.of(context).push(
                          MaterialPageRoute(
                            builder: (_) =>
                                const LegalView(docType: LegalDocType.terms),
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
                          style: TextStyle(color: AppColors.mutedOf(context))),
                      TextButton(
                        onPressed: () => Navigator.of(context).push(
                          MaterialPageRoute(
                            builder: (_) =>
                                const LegalView(docType: LegalDocType.privacy),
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
        );
      },
    );
  }
}
