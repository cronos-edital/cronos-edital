import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

void main() {
  test('imagem CI contém SDK Android exigido pelo release', () {
    final pipeline = File('.gitlab-ci.yml').readAsStringSync();
    final dockerfile = File('ci/android/Dockerfile').readAsStringSync();

    expect(
      pipeline,
      contains('henrique/flutter-android-ci:3.44.9-android-sdk'),
    );
    expect(dockerfile, contains('"ndk;28.2.13676358"'));
    expect(dockerfile, contains('"build-tools;35.0.0"'));
    expect(dockerfile, contains('"platforms;android-35"'));
    expect(dockerfile, contains('"cmake;3.22.1"'));
  });

  test('release só começa depois dos testes do backend Laravel', () {
    final release = File('.gitlab/ci/release.yml').readAsStringSync();
    final quality = File('.gitlab/ci/quality.yml').readAsStringSync();
    final prepare = release.substring(
      release.indexOf('prepare-android-release:'),
      release.indexOf('  rules:'),
    );
    final job = quality.substring(quality.indexOf('licenciadora-laravel:'));

    expect(prepare, contains('- job: licenciadora-laravel\n'));
    expect(job, contains('php vendor/bin/phpunit'));
    expect(job.split('\n\n\n').first, isNot(contains('allow_failure')));
  });

  test('release valida a senha da chave antes do build Android', () {
    final pipeline = File('.gitlab/ci/release.yml').readAsStringSync();
    final validator = File(
      'tool/VerifyAndroidKeystoreKey.java',
    ).readAsStringSync();

    final validation = pipeline.indexOf(
      'java tool/VerifyAndroidKeystoreKey.java',
    );
    final build = pipeline.indexOf('flutter build apk --release');

    expect(validation, greaterThanOrEqualTo(0));
    expect(validation, lessThan(build));
    expect(pipeline, contains('Validando certificado e alias do keystore.'));
    expect(pipeline, contains('Validando senha da chave privada.'));
    expect(pipeline, contains('ERRO: não foi possível abrir o keystore'));
    expect(pipeline, isNot(contains('keytool -importkeystore')));
    expect(pipeline, isNot(contains('"\$ANDROID_KEY_PASSWORD"')));
    expect(validator, contains('requiredEnvironment("ANDROID_KEY_PASSWORD")'));
  });

  test('release só é criada se o publicado for igual ao verificado', () {
    final release = File('.gitlab/ci/release.yml').readAsStringSync();

    final comparacao = release.indexOf('cmp "\$file" /tmp/publicado');
    final criacao = release.indexOf('--output /tmp/release-response.json');
    final segredos = release.indexOf('python3 tool/scan_apk_secrets.py');

    expect(segredos, greaterThanOrEqualTo(0));
    expect(comparacao, greaterThan(segredos));
    expect(criacao, greaterThan(comparacao));
  });

  test('limpeza mantém as cinco versões mais novas e a atual', () async {
    const codigo =
        'import json,sys\n'
        'sys.path.insert(0, "tool")\n'
        'from prune_release_packages import obsolete\n'
        'p = [{"id": i, "name": "android-release", "version": f"1.0.{i}"}\n'
        '     for i in range(1, 13)]\n'
        'p += [{"id": 90, "name": "android-release", "version": "teste"},\n'
        '      {"id": 91, "name": "outro", "version": "0.0.1"}]\n'
        'print(json.dumps([obsolete(p, "1.0.12"), obsolete(p, "1.0.2")]))\n';

    final resultado = await Process.run('python3', ['-B', '-c', codigo]);

    expect(resultado.exitCode, 0, reason: '${resultado.stderr}');
    expect(
      (resultado.stdout as String).trim(),
      '[[7, 6, 5, 4, 3, 2, 1], [7, 6, 5, 4, 3, 1]]',
    );
    expect(
      File('.gitlab/ci/release.yml').readAsStringSync(),
      contains('tool/prune_release_packages.py'),
    );
    expect(
      File('.gitlab/ci/release.yml').readAsStringSync(),
      contains('"\${PRUNE_RELEASE_PACKAGES:-false}" == "true"'),
    );
  });

  test('release não duplica APK e AAB nos artefatos do job', () {
    final pipeline = File('.gitlab/ci/release.yml').readAsStringSync();
    final artifactSection = pipeline.substring(
      pipeline.lastIndexOf('  artifacts:'),
    );

    expect(artifactSection, contains('when: on_success'));
    expect(artifactSection, contains('- SHA256SUMS.txt'));
    expect(artifactSection, contains('- provenance.json'));
    expect(artifactSection, contains('- release-metadata/'));
    expect(artifactSection, isNot(contains('- release-assets/')));
    expect(
      artifactSection,
      isNot(contains('- build/app/outputs/flutter-apk/app-release.apk')),
    );
    expect(
      artifactSection,
      isNot(contains('- build/app/outputs/bundle/release/')),
    );
  });

  test('release publica o instalador com nome Cronos Edital', () {
    final pipeline = File('.gitlab/ci/release.yml').readAsStringSync();

    expect(pipeline, contains('release-assets/cronoseditais.apk'));
    expect(pipeline, contains('"cronoseditais.apk",'));
    expect(pipeline, isNot(contains('release-assets/app-release.apk')));
    expect(
      pipeline,
      contains(r'^(lib/|android/|assets/|\.gitlab/ci/release\.yml$|pubspec'),
    );
  });
}
