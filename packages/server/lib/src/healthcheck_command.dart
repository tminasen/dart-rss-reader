import 'package:http/http.dart' as http;

import 'server_config.dart';

/// 自分自身の `/healthz` に問い合わせ、200 なら 0、それ以外なら 1 を返す CLI の本体。
///
/// 問い合わせ先は `127.0.0.1:<PORT>`（`PORT` の解釈は [ServerConfig.fromEnvironment] に従う）。
/// 接続失敗や `PORT` 不正も例外を外に出さず 1 を返す。
Future<int> runHealthcheckCommand({
  required Map<String, String> environment,
  required http.Client Function() createHttpClient,
}) async {
  final int port;
  try {
    port = ServerConfig.fromEnvironment(environment).port;
  } on ArgumentError {
    return 1;
  }
  final client = createHttpClient();
  try {
    final response = await client.get(
      Uri(scheme: 'http', host: '127.0.0.1', port: port, path: '/healthz'),
    );
    return response.statusCode == 200 ? 0 : 1;
  } on Object {
    return 1;
  } finally {
    client.close();
  }
}
