import 'dart:convert';
import 'dart:math';

import 'package:server/src/json_logger.dart';
import 'package:test/test.dart';

void main() {
  group('JsonLogger', () {
    // T1
    test('should output single-line error JSON when error is called', () {
      // Given: StringBuffer に紐づいた JsonLogger
      final sink = StringBuffer();
      final logger = JsonLogger(sink);

      // When: error を呼ぶ
      logger.error('crawl failed: timeout');

      // Then: 末尾改行1つだけの単一行で ERROR と message の JSON が出力される
      final output = sink.toString();
      expect(output, endsWith('\n'));
      final line = output.substring(0, output.length - 1);
      expect(line, isNot(contains('\n')));
      expect(
        jsonDecode(line),
        equals({'severity': 'ERROR', 'message': 'crawl failed: timeout'}),
      );
    });

    // T2
    test('should output uppercase severity JSON when log is called', () {
      // Given: StringBuffer に紐づいた JsonLogger
      final sink = StringBuffer();
      final logger = JsonLogger(sink);

      // When: info と warning を記録する
      logger.log(LogSeverity.info, 'started');
      logger.log(LogSeverity.warning, 'retrying');

      // Then: 2行出力され、各行が対応する大文字 severity と message を持つ
      final output = sink.toString();
      expect(output, endsWith('\n'));
      final lines = output.substring(0, output.length - 1).split('\n');
      expect(lines, hasLength(2));
      expect(
        jsonDecode(lines[0]),
        equals({'severity': 'INFO', 'message': 'started'}),
      );
      expect(
        jsonDecode(lines[1]),
        equals({'severity': 'WARNING', 'message': 'retrying'}),
      );
    });

    // T3
    test(
      'should escape newlines, quotes, and backslashes into a single JSON line',
      () {
        // Given: StringBuffer に紐づいた JsonLogger
        final sink = StringBuffer();
        final logger = JsonLogger(sink);
        const message = 'line1\n"line2"\\end';

        // When: 特殊文字を含むメッセージを error で出力する
        logger.error(message);

        // Then: 末尾 \n を除いた文字列に \n が含まれず、デコード結果の message が元文字列と一致する
        final output = sink.toString();
        expect(output, endsWith('\n'));
        final line = output.substring(0, output.length - 1);
        expect(line, isNot(contains('\n')));
        expect(
          jsonDecode(line),
          equals({'severity': 'ERROR', 'message': message}),
        );
      },
    );
  });

  group('P3: JsonLogger invariants', () {
    final random = Random(42);
    const fragments = [
      'abc',
      ' ',
      '\n',
      '\r',
      '"',
      '\\',
      '\t',
      '\x00',
      '\x1f',
      '日本語テスト',
      '🚀',
    ];

    for (var i = 0; i < 50; i++) {
      final length = 1 + random.nextInt(20);
      final message = [
        for (var j = 0; j < length; j++)
          fragments[random.nextInt(fragments.length)],
      ].join();

      for (final severity in LogSeverity.values) {
        test(
          'should emit a reversible single JSON line for case $i (${severity.name})',
          () {
            // Given: StringBuffer に紐づいた JsonLogger と生成されたメッセージ
            final sink = StringBuffer();
            final logger = JsonLogger(sink);

            // When: 指定の severity で出力する
            logger.log(severity, message);

            // Then: 末尾の改行1文字を除くと改行文字がなく、デコード結果が入力と一致する
            final output = sink.toString();
            expect(output, endsWith('\n'));
            final line = output.substring(0, output.length - 1);
            expect(line, isNot(contains('\n')));
            expect(line, isNot(contains('\r')));
            expect(
              jsonDecode(line),
              equals({'severity': severity.value, 'message': message}),
            );
          },
        );
      }
    }
  });
}
