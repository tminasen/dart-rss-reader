import 'dart:convert';

/// Cloud Logging 準拠のログ重大度。
enum LogSeverity {
  info('INFO'),
  warning('WARNING'),
  error('ERROR');

  const LogSeverity(this.value);

  final String value;
}

/// 1 行の JSON ログを出力するロガー。
final class JsonLogger {
  const JsonLogger(this._sink);

  final StringSink _sink;

  /// [severity] と [message] を 1 行の JSON として出力する。
  void log(LogSeverity severity, String message) {
    _sink.writeln(jsonEncode({'severity': severity.value, 'message': message}));
  }

  /// エラーログ（`severity: "ERROR"`）を 1 行の JSON として出力する。
  void error(String message) => log(LogSeverity.error, message);
}
