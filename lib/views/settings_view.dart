import 'package:flutter/material.dart';
import '../controllers/app_settings_controller.dart';
import '../l10n/app_strings.dart';
import '../services/platform_bridge.dart';
import '../theme/app_tokens.dart';
import '../widgets/local_components_sheet.dart';
import 'api_docs_view.dart';
import 'legal_view.dart';
import 'login_view.dart';
import 'profile_view.dart';
import 'register_view.dart';
import 'tools_view.dart';

/// Settings screen with Account/Profile, Theme switcher, Language picker, and Legal policies.
class SettingsView extends StatefulWidget {
  const SettingsView({super.key});

  @override
  State<SettingsView> createState() => _SettingsViewState();
}

class _SettingsViewState extends State<SettingsView> {
  String _themeLabel(AppStrings s, ThemeMode mode) => switch (mode) {
        ThemeMode.light => s.themeLight,
        ThemeMode.dark => s.themeDark,
        ThemeMode.system => s.themeSystem,
      };

  String _languageLabel(BuildContext context, Locale? locale) {
    final code =
        (locale ?? Localizations.maybeLocaleOf(context))?.languageCode ?? 'pt';
    return switch (code) {
      'en' => 'English',
      'fr' => 'Français',
      _ => 'Português',
    };
  }

  Future<void> _pickTheme(BuildContext context) async {
    final s = AppStrings.of(context);
    final controller = AppSettingsController.instance;

    await showModalBottomSheet<void>(
      context: context,
      backgroundColor: AppColors.surfaceOf(context),
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
      ),
      builder: (sheetContext) => SafeArea(
        child: Padding(
          padding: const EdgeInsets.symmetric(vertical: 12),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              for (final mode in [
                ThemeMode.system,
                ThemeMode.light,
                ThemeMode.dark,
              ])
                ListTile(
                  leading: Icon(
                    switch (mode) {
                      ThemeMode.system => Icons.brightness_auto_rounded,
                      ThemeMode.light => Icons.light_mode_outlined,
                      ThemeMode.dark => Icons.dark_mode_outlined,
                    },
                    color: AppColors.accentTextOf(sheetContext),
                  ),
                  title: Text(_themeLabel(s, mode)),
                  trailing: controller.themeMode == mode
                      ? Icon(
                          Icons.check_rounded,
                          color: AppColors.accentTextOf(sheetContext),
                        )
                      : null,
                  onTap: () {
                    controller.setThemeMode(mode);
                    Navigator.of(sheetContext).pop();
                  },
                ),
            ],
          ),
        ),
      ),
    );
  }

  Future<void> _pickLanguage(BuildContext context) async {
    final controller = AppSettingsController.instance;
    final options = <(String, Locale)>[
      ('Português', const Locale('pt')),
      ('English', const Locale('en')),
      ('Français', const Locale('fr')),
    ];
    final currentCode =
        (controller.locale ?? Localizations.maybeLocaleOf(context))
                ?.languageCode ??
            'pt';

    await showModalBottomSheet<void>(
      context: context,
      backgroundColor: AppColors.surfaceOf(context),
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
      ),
      builder: (sheetContext) => SafeArea(
        child: Padding(
          padding: const EdgeInsets.symmetric(vertical: 12),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              for (final (label, loc) in options)
                ListTile(
                  leading: Icon(
                    Icons.language_rounded,
                    color: AppColors.accentTextOf(sheetContext),
                  ),
                  title: Text(label),
                  trailing: currentCode == loc.languageCode
                      ? Icon(
                          Icons.check_rounded,
                          color: AppColors.accentTextOf(sheetContext),
                        )
                      : null,
                  onTap: () {
                    controller.setLocale(loc);
                    Navigator.of(sheetContext).pop();
                  },
                ),
            ],
          ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final s = AppStrings.of(context);
    final controller = AppSettingsController.instance;

    return ListenableBuilder(
      listenable: controller,
      builder: (context, _) {
        return SafeArea(
          bottom: false,
          child: SingleChildScrollView(
            padding: const EdgeInsets.fromLTRB(
              AppSpacing.lg,
              AppSpacing.md,
              AppSpacing.lg,
              AppSpacing.xxl,
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  s.navSettings,
                  style: Theme.of(context).textTheme.headlineMedium,
                ),
                const SizedBox(height: AppSpacing.lg),

                // Account / Profile card
                _SectionLabel(s.accountSection),
                const SizedBox(height: AppSpacing.sm),
                _SettingCard(
                  children: controller.isLoggedIn
                      ? [
                          ListTile(
                            leading: Container(
                              width: 38,
                              height: 38,
                              decoration: const BoxDecoration(
                                gradient: AppColors.brandGradient,
                                shape: BoxShape.circle,
                              ),
                              child: Center(
                                child: Text(
                                  controller.userName.isNotEmpty
                                      ? controller.userName[0].toUpperCase()
                                      : 'F',
                                  style: const TextStyle(
                                    color: Colors.white,
                                    fontWeight: FontWeight.w800,
                                  ),
                                ),
                              ),
                            ),
                            title: Text(
                              controller.userName,
                              style: const TextStyle(
                                fontSize: 14,
                                fontWeight: FontWeight.w700,
                              ),
                            ),
                            subtitle: Text(
                              controller.userEmail,
                              style: TextStyle(
                                fontSize: 11.5,
                                color: AppColors.mutedOf(context),
                              ),
                            ),
                            trailing: const Icon(Icons.chevron_right_rounded),
                            onTap: () => Navigator.of(context).push(
                              MaterialPageRoute(
                                builder: (_) => const ProfileView(),
                              ),
                            ),
                          ),
                        ]
                      : [
                          ListTile(
                            leading: Icon(
                              Icons.login_rounded,
                              color: AppColors.accentTextOf(context),
                            ),
                            title: Text(
                              s.signInTitle,
                              style: const TextStyle(
                                fontSize: 13.5,
                                fontWeight: FontWeight.w600,
                              ),
                            ),
                            trailing: const Icon(Icons.chevron_right_rounded),
                            onTap: () => Navigator.of(context).push(
                              MaterialPageRoute(
                                builder: (_) => const LoginView(),
                              ),
                            ),
                          ),
                          Divider(
                            height: 1,
                            color: AppColors.borderOf(context),
                          ),
                          ListTile(
                            leading: Icon(
                              Icons.person_add_alt_1_outlined,
                              color: AppColors.accentTextOf(context),
                            ),
                            title: Text(
                              s.createAccountTitle,
                              style: const TextStyle(
                                fontSize: 13.5,
                                fontWeight: FontWeight.w600,
                              ),
                            ),
                            trailing: const Icon(Icons.chevron_right_rounded),
                            onTap: () => Navigator.of(context).push(
                              MaterialPageRoute(
                                builder: (_) => const RegisterView(),
                              ),
                            ),
                          ),
                        ],
                ),
                const SizedBox(height: AppSpacing.lg),

                // Appearance & Language
                _SectionLabel(s.appearance),
                const SizedBox(height: AppSpacing.sm),
                _SettingCard(
                  children: [
                    ListTile(
                      leading: Icon(
                        Icons.palette_outlined,
                        color: AppColors.accentTextOf(context),
                      ),
                      title: Text(
                        s.themeTitle,
                        style: const TextStyle(
                          fontSize: 13.5,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                      subtitle: Text(
                        _themeLabel(s, controller.themeMode),
                        style: TextStyle(
                          fontSize: 11.5,
                          color: AppColors.mutedOf(context),
                        ),
                      ),
                      trailing: const Icon(Icons.chevron_right_rounded),
                      onTap: () => _pickTheme(context),
                    ),
                    Divider(height: 1, color: AppColors.borderOf(context)),
                    ListTile(
                      leading: Icon(
                        Icons.language_rounded,
                        color: AppColors.accentTextOf(context),
                      ),
                      title: Text(
                        s.languageTitle,
                        style: const TextStyle(
                          fontSize: 13.5,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                      subtitle: Text(
                        _languageLabel(context, controller.locale),
                        style: TextStyle(
                          fontSize: 11.5,
                          color: AppColors.mutedOf(context),
                        ),
                      ),
                      trailing: const Icon(Icons.chevron_right_rounded),
                      onTap: () => _pickLanguage(context),
                    ),
                  ],
                ),
                const SizedBox(height: AppSpacing.lg),

                if (PlatformBridge.instance.supported) ...[
                  _SettingCard(
                    children: [
                      ListTile(
                        leading: Icon(Icons.widgets_outlined,
                            color: AppColors.accentTextOf(context)),
                        title: const Text('Adicionar widget ao ecrã inicial',
                            style: TextStyle(
                                fontSize: 13.5, fontWeight: FontWeight.w600)),
                        onTap: () async {
                          final messenger = ScaffoldMessenger.of(context);
                          if (!await PlatformBridge.instance.pinWidget()) {
                            messenger.showSnackBar(const SnackBar(
                                content: Text(
                                    'Mantém o dedo no ecrã inicial, abre Widgets e escolhe FLW Downloader.')));
                          }
                        },
                      ),
                      Divider(height: 1, color: AppColors.borderOf(context)),
                      ListTile(
                        leading: Icon(Icons.picture_in_picture_alt_rounded,
                            color: AppColors.accentTextOf(context)),
                        title: const Text('Leitor sobre outras aplicações',
                            style: TextStyle(
                                fontSize: 13.5, fontWeight: FontWeight.w600)),
                        subtitle: Text('Ligar ou desligar',
                            style: TextStyle(
                                fontSize: 11.5,
                                color: AppColors.mutedOf(context))),
                        onTap: () =>
                            PlatformBridge.instance.toggleOverlay(context),
                      ),
                    ],
                  ),
                  const SizedBox(height: AppSpacing.lg),
                ],

                // Preferences
                _SettingCard(
                  children: [
                    SwitchListTile.adaptive(
                      contentPadding:
                          const EdgeInsets.symmetric(horizontal: 14),
                      activeTrackColor: AppColors.accent,
                      title: const Text(
                        'Preferir áudio MP3',
                        style: TextStyle(
                          fontSize: 13.5,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                      subtitle: Text(
                        'Abre o downloader em modo MP3',
                        style: TextStyle(
                          fontSize: 11.5,
                          color: AppColors.mutedOf(context),
                        ),
                      ),
                      value: controller.defaultAudio,
                      onChanged: controller.setDefaultAudio,
                    ),
                    Divider(height: 1, color: AppColors.borderOf(context)),
                    ListTile(
                      leading: Icon(
                        Icons.construction_rounded,
                        color: AppColors.accentTextOf(context),
                      ),
                      title: const Text(
                        'Ferramentas',
                        style: TextStyle(
                          fontSize: 13.5,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                      subtitle: Text(
                        'Transcrição manual (2 000 Kz) · QR · Contacto',
                        style: TextStyle(
                          fontSize: 11.5,
                          color: AppColors.mutedOf(context),
                        ),
                      ),
                      trailing: const Icon(Icons.chevron_right_rounded),
                      onTap: () => Navigator.of(context).push(
                        MaterialPageRoute(builder: (_) => const ToolsView()),
                      ),
                    ),
                    Divider(height: 1, color: AppColors.borderOf(context)),
                    ListTile(
                      leading: Icon(
                        Icons.memory_rounded,
                        color: AppColors.accentTextOf(context),
                      ),
                      title: const Text(
                        'Componentes locais',
                        style: TextStyle(
                          fontSize: 13.5,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                      subtitle: Text(
                        controller.allLocalComponentsInstalled
                            ? 'FFmpeg e Whisper instalados (2/2)'
                            : 'FFmpeg & Whisper · ${controller.installedLocalComponentsCount}/2 instalados',
                        style: TextStyle(
                          fontSize: 11.5,
                          color: AppColors.mutedOf(context),
                        ),
                      ),
                      trailing: const Icon(Icons.chevron_right_rounded),
                      onTap: () => showLocalComponentsSheet(context),
                    ),
                    Divider(height: 1, color: AppColors.borderOf(context)),
                    ListTile(
                      leading: Icon(
                        Icons.api_rounded,
                        color: AppColors.accentTextOf(context),
                      ),
                      title: const Text(
                        'Servidor da API',
                        style: TextStyle(
                          fontSize: 13.5,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                      subtitle: Text(
                        controller.apiBaseUrl,
                        style: TextStyle(
                          fontSize: 11.5,
                          color: AppColors.mutedOf(context),
                        ),
                      ),
                      trailing: const Icon(Icons.chevron_right_rounded),
                      onTap: () => Navigator.of(context).push(
                        MaterialPageRoute(builder: (_) => const ApiDocsView()),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: AppSpacing.lg),

                // Legal & Policies
                _SectionLabel(s.legalSection),
                const SizedBox(height: AppSpacing.sm),
                _SettingCard(
                  children: [
                    ListTile(
                      leading: Icon(
                        Icons.description_outlined,
                        color: AppColors.accentTextOf(context),
                      ),
                      title: Text(
                        s.termsTitle,
                        style: const TextStyle(
                          fontSize: 13.5,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                      trailing: const Icon(Icons.chevron_right_rounded),
                      onTap: () => Navigator.of(context).push(
                        MaterialPageRoute(
                          builder: (_) =>
                              const LegalView(docType: LegalDocType.terms),
                        ),
                      ),
                    ),
                    Divider(height: 1, color: AppColors.borderOf(context)),
                    ListTile(
                      leading: Icon(
                        Icons.privacy_tip_outlined,
                        color: AppColors.accentTextOf(context),
                      ),
                      title: Text(
                        s.privacyTitle,
                        style: const TextStyle(
                          fontSize: 13.5,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                      trailing: const Icon(Icons.chevron_right_rounded),
                      onTap: () => Navigator.of(context).push(
                        MaterialPageRoute(
                          builder: (_) =>
                              const LegalView(docType: LegalDocType.privacy),
                        ),
                      ),
                    ),
                    Divider(height: 1, color: AppColors.borderOf(context)),
                    ListTile(
                      leading: Icon(
                        Icons.gavel_outlined,
                        color: AppColors.accentTextOf(context),
                      ),
                      title: Text(
                        s.copyrightTitle,
                        style: const TextStyle(
                          fontSize: 13.5,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                      trailing: const Icon(Icons.chevron_right_rounded),
                      onTap: () => Navigator.of(context).push(
                        MaterialPageRoute(
                          builder: (_) =>
                              const LegalView(docType: LegalDocType.copyright),
                        ),
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ),
        );
      },
    );
  }
}

class _SectionLabel extends StatelessWidget {
  const _SectionLabel(this.text);

  final String text;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(left: 4),
      child: Text(
        text,
        style: TextStyle(
          fontSize: 12,
          fontWeight: FontWeight.w700,
          color: AppColors.mutedOf(context),
        ),
      ),
    );
  }
}

class _SettingCard extends StatelessWidget {
  const _SettingCard({required this.children});

  final List<Widget> children;

  @override
  Widget build(BuildContext context) {
    return Container(
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(AppRadius.lg),
        border: Border.all(color: AppColors.borderOf(context)),
        boxShadow: AppColors.isDark(context) ? null : AppShadows.card,
      ),
      child: Material(
        color: AppColors.surfaceOf(context),
        borderRadius: BorderRadius.circular(AppRadius.lg),
        clipBehavior: Clip.antiAlias,
        child: Column(children: children),
      ),
    );
  }
}
