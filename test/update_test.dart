import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:flw_downloader/app_version.dart';
import 'package:flw_downloader/services/update_service.dart';

void main() {
  Map<String, dynamic> answer({int build = 99, String? url, String? sum}) => {
        'version': '9.0.0',
        'build': build,
        'url': url ?? '/download/flw-downloader-9.0.0-arm64-v8a.apk',
        'sha256': sum ?? 'a' * 64,
        'size': 10,
        'notes_url': '/versoes/9.0.0',
      };

  test('a versão do código é a do pubspec', () {
    final pubspec = File('pubspec.yaml').readAsStringSync();
    expect(pubspec,
        contains('version: ${AppVersion.name}+${AppVersion.build}\n'));
  });

  test('só uma compilação maior é uma atualização', () {
    expect(Release.parse(answer())!.isNewer, isTrue);
    expect(Release.parse(answer(build: AppVersion.build))!.isNewer, isFalse);
  });

  test('recusa outros endereços e somas inválidas', () {
    expect(Release.parse(answer(url: 'https://outro.example/a.apk')), isNull);
    expect(Release.parse(answer(sum: 'abc')), isNull);
    expect(Release.parse({'version': null, 'build': 0}), isNull);
  });

  test('o ficheiro tem de coincidir com o SHA-256', () async {
    final folder = Directory.systemTemp.createTempSync('flw');
    final file = File('${folder.path}/a.apk')..writeAsStringSync('abc');
    const sum =
        'ba7816bf8f01cfea414140de5dae2223b00361a396177a9cb410ff61f20015ad';
    expect(await UpdateService.matches(file, sum), isTrue);
    expect(await UpdateService.matches(file, 'a' * 64), isFalse);
    folder.deleteSync(recursive: true);
  });
}
