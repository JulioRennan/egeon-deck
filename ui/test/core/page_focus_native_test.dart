import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

void main() {
  test(
    'a página clicada fica com o teclado até um gesto fora dela',
    () {
      final dir = Directory.systemTemp.createTempSync('page-focus');
      addTearDown(() => dir.deleteSync(recursive: true));
      final built = Process.runSync('xcrun', [
        'swiftc',
        '-parse-as-library',
        '-o',
        '${dir.path}/check',
        'macos/Runner/Web/PageFocus.swift',
        'macos/RunnerTests/page_focus_check.swift',
      ]);
      expect(built.exitCode, 0, reason: '${built.stderr}');
      final run = Process.runSync('${dir.path}/check', const []);
      expect((run.stdout as String).trim(), 'ok');
    },
    skip: Platform.isMacOS ? false : 'só existe no macOS',
    timeout: const Timeout(Duration(minutes: 2)),
  );
}
