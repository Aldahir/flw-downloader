/// Versão desta compilação. É escrita por `tools/release.py`, a par do `pubspec.yaml`.
abstract final class AppVersion {
  static const name = '1.1.0';
  static const build = 2;
  static const releaseYear = 2026;

  /// Usado quando o servidor não responde; o nome em vigor vem da administração.
  static const owner = 'Aldair Cajicua';
}
