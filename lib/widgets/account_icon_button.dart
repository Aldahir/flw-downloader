import 'package:flutter/material.dart';
import '../controllers/app_settings_controller.dart';
import '../l10n/app_strings.dart';
import '../theme/app_tokens.dart';
import '../views/login_view.dart';
import '../views/profile_view.dart';
import 'user_avatar.dart';

/// Persistent top-bar account/login button shown on Home, Progress, and Downloads.
/// Displays the user photo when signed in, or a login/profile icon when signed out.
class AccountIconButton extends StatelessWidget {
  const AccountIconButton({super.key, this.size = 38});

  final double size;

  @override
  Widget build(BuildContext context) {
    final controller = AppSettingsController.instance;
    final s = AppStrings.of(context);

    return ListenableBuilder(
      listenable: controller,
      builder: (context, _) {
        final loggedIn = controller.isLoggedIn;
        return Tooltip(
          message: loggedIn ? s.profileTitle : s.signInTitle,
          child: Material(
            color: loggedIn ? Colors.transparent : AppColors.surfaceOf(context),
            shape: CircleBorder(
              side: loggedIn
                  ? BorderSide.none
                  : BorderSide(color: AppColors.borderOf(context), width: 1),
            ),
            child: InkWell(
              customBorder: const CircleBorder(),
              onTap: () {
                final Widget target =
                    loggedIn ? const ProfileView() : const LoginView();
                Navigator.of(context).push(
                  MaterialPageRoute(builder: (_) => target),
                );
              },
              child: Container(
                width: size,
                height: size,
                child: Center(
                  child: loggedIn
                      ? UserAvatar(size: size)
                      : Icon(
                          Icons.person_outline_rounded,
                          size: 20,
                          color: AppColors.accentTextOf(context),
                        ),
                ),
              ),
            ),
          ),
        );
      },
    );
  }
}
