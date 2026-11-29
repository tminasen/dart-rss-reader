import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:server/src/healthcheck_command.dart';
import 'package:test/test.dart';

void main() {
  group('runHealthcheckCommand', () {
    late http.BaseRequest? captured;
    late MockClient okClient;

    setUp(() {
      captured = null;
      okClient = MockClient((request) async {
        captured = request;
        return http.Response('ok', 200);
      });
    });

    test('should return 0 when /healthz responds with 200', () async {
      // Given: 200 を返す HTTP クライアントと PORT=8080
      final environment = {'PORT': '8080'};

      // When: healthcheck を実行する
      final code = await runHealthcheckCommand(
        environment: environment,
        createHttpClient: () => okClient,
      );

      // Then: 終了コード 0
      expect(code, equals(0));
    });

    test('should request port 8080 when PORT is not set', () async {
      // Given: PORT 未指定の環境変数
      final environment = <String, String>{};

      // When: healthcheck を実行する
      await runHealthcheckCommand(
        environment: environment,
        createHttpClient: () => okClient,
      );

      // Then: 127.0.0.1:8080 の /healthz に GET する
      expect(captured?.method, equals('GET'));
      expect(captured?.url, equals(Uri.parse('http://127.0.0.1:8080/healthz')));
    });

    test('should request the given port when PORT is set', () async {
      // Given: PORT=9090 の環境変数
      final environment = {'PORT': '9090'};

      // When: healthcheck を実行する
      await runHealthcheckCommand(
        environment: environment,
        createHttpClient: () => okClient,
      );

      // Then: 127.0.0.1:9090 の /healthz に問い合わせる
      expect(captured?.url, equals(Uri.parse('http://127.0.0.1:9090/healthz')));
    });

    test('should return 1 when /healthz responds with non-200', () async {
      // Given: 503 を返す HTTP クライアント
      final client = MockClient((request) async => http.Response('ng', 503));

      // When: healthcheck を実行する
      final code = await runHealthcheckCommand(
        environment: {'PORT': '8080'},
        createHttpClient: () => client,
      );

      // Then: 終了コード 1
      expect(code, equals(1));
    });

    test('should return 1 when the connection fails', () async {
      // Given: 接続失敗の例外を投げる HTTP クライアント
      final client = MockClient(
        (request) async => throw http.ClientException('refused'),
      );

      // When: healthcheck を実行する
      final code = await runHealthcheckCommand(
        environment: {'PORT': '8080'},
        createHttpClient: () => client,
      );

      // Then: 例外は外に出ず、終了コード 1
      expect(code, equals(1));
    });

    test('should return 1 without calling HTTP when PORT is invalid', () async {
      // Given: 不正な PORT と、呼び出し回数を数える createHttpClient
      var createCount = 0;

      // When: healthcheck を実行する
      final code = await runHealthcheckCommand(
        environment: {'PORT': 'abc'},
        createHttpClient: () {
          createCount++;
          return okClient;
        },
      );

      // Then: 終了コード 1、HTTP クライアントは作られない
      expect(code, equals(1));
      expect(createCount, equals(0));
    });
  });
}
