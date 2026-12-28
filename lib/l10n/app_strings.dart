import 'package:flutter/material.dart';

/// Lightweight zero-dependency localization supporting PT (fallback), EN, and FR.
class AppStrings {
  const AppStrings._(this.code);

  final String code;

  static const List<Locale> supportedLocales = [
    Locale('pt'),
    Locale('en'),
    Locale('fr'),
  ];

  static AppStrings of(BuildContext context) {
    final locale = Localizations.maybeLocaleOf(context);
    final lang = locale?.languageCode.toLowerCase() ?? 'pt';
    if (lang == 'en') return const AppStrings._('en');
    if (lang == 'fr') return const AppStrings._('fr');
    return const AppStrings._('pt');
  }

  String _pick(String pt, String en, String fr) => switch (code) {
        'en' => en,
        'fr' => fr,
        _ => pt,
      };

  // Navigation
  String get navHome => _pick('Início', 'Home', 'Accueil');
  String get navProgress => _pick('Progresso', 'Progress', 'Progression');
  String get navDownloads => _pick('Downloads', 'Downloads', 'Téléchargements');
  String get navSettings => _pick('Definições', 'Settings', 'Paramètres');

  // Home
  String get welcomeBack => _pick('Bem-vindo de volta', 'Welcome back', 'Bon retour');
  String get heroTitle => _pick(
        'Baixa qualquer vídeo,\na qualquer hora.',
        'Download anything,\nanytime.',
        'Téléchargez tout,\nà tout moment.',
      );
  String get pasteHint => _pick(
        'Cola o link do vídeo aqui',
        'Paste video link here',
        'Collez le lien vidéo ici',
      );
  String get chooseDownloader => _pick(
        'Escolher downloader',
        'Choose downloader',
        'Choisir le téléchargeur',
      );
  String get chooseAction => _pick(
        'Crie ou leia Códigos QR',
        'Create or read QR codes',
        'Créez ou lisez des codes QR',
      );
  String get supportedPlatforms => _pick(
        'Plataformas suportadas',
        'Supported platforms',
        'Plateformes prises en charge',
      );
  String get recentDownloads => _pick(
        'Downloads recentes',
        'Recent downloads',
        'Téléchargements récents',
      );
  String get seeAll => _pick('Ver tudo', 'See all', 'Tout voir');

  // Long press actions
  String get actionReport => _pick('Reportar / Denunciar', 'Report', 'Signaler');
  String get actionDownload => _pick('Baixar', 'Download', 'Télécharger');
  String get actionLike => _pick('Gostar', 'Like', 'J\'aime');
  String get actionUnlike => _pick('Remover gosto', 'Unlike', 'Ne plus aimer');
  String get actionSaveLater => _pick(
        'Salvar para ver depois',
        'Save for later',
        'Enregistrer pour plus tard',
      );
  String get actionRemoveSaved => _pick(
        'Remover de ver depois',
        'Remove from saved',
        'Retirer des favoris',
      );
  String get actionDelete => _pick('Apagar', 'Delete', 'Supprimer');
  String get reportSent => _pick(
        'Denúncia enviada para revisão.',
        'Report submitted for review.',
        'Signalement envoyé pour examen.',
      );
  String get addedToQueue => _pick(
        'Adicionado à fila de download.',
        'Added to download queue.',
        'Ajouté à la file de téléchargement.',
      );
  String get deletedItem => _pick(
        'Ficheiro apagado dos downloads.',
        'File deleted from downloads.',
        'Fichier supprimé des téléchargements.',
      );

  // Settings
  String get appearance => _pick('Aparência', 'Appearance', 'Apparence');
  String get themeTitle => _pick('Tema', 'Theme', 'Thème');
  String get themeSystem => _pick(
        'Predefinição do sistema',
        'System default',
        'Par défaut du système',
      );
  String get themeLight => _pick('Claro', 'Light', 'Clair');
  String get themeDark => _pick('Escuro', 'Dark', 'Sombre');
  String get languageTitle => _pick('Idioma', 'Language', 'Langue');
  String get accountSection => _pick('Conta', 'Account', 'Compte');
  String get profileTitle => _pick('Perfil', 'Profile', 'Profil');
  String get signInTitle => _pick('Iniciar sessão', 'Sign in', 'Connexion');
  String get createAccountTitle => _pick(
        'Criar conta',
        'Create account',
        'Créer un compte',
      );
  String get signOut => _pick('Terminar sessão', 'Sign out', 'Déconnexion');
  String get deleteAccount => _pick(
        'Eliminar conta',
        'Delete account',
        'Supprimer le compte',
      );
  String get deleteAccountConfirm => _pick(
        'Esta ação remove os teus dados locais e termina a sessão. Queres continuar?',
        'This removes your local profile data and signs you out. Continue?',
        'Cette action supprime vos données locales et vous déconnecte. Continuer ?',
      );
  String get cancel => _pick('Cancelar', 'Cancel', 'Annuler');
  String get confirm => _pick('Confirmar', 'Confirm', 'Confirmer');
  String get legalSection => _pick(
        'Termos e políticas',
        'Terms & policies',
        'Conditions et politiques',
      );
  String get termsTitle => _pick(
        'Termos de Utilização',
        'Terms of Use',
        'Conditions d\'utilisation',
      );
  String get privacyTitle => _pick(
        'Política de Privacidade',
        'Privacy Policy',
        'Politique de confidentialité',
      );
  String get copyrightTitle => _pick(
        'Direitos de Autor e Remoção',
        'Copyright & Removal',
        'Droits d\'auteur et retrait',
      );

  // Auth
  String get emailLabel => _pick('Email', 'Email', 'E-mail');
  String get passwordLabel => _pick('Palavra-passe', 'Password', 'Mot de passe');
  String get confirmPasswordLabel => _pick(
        'Confirmar palavra-passe',
        'Confirm password',
        'Confirmer le mot de passe',
      );
  String get fullNameLabel => _pick('Nome completo', 'Full name', 'Nom complet');
  String get acceptPolicies => _pick(
        'Aceito os Termos de Utilização e a Política de Privacidade',
        'I accept the Terms of Use and Privacy Policy',
        'J\'accepte les Conditions et la Politique de confidentialité',
      );
}
