import 'dart:io';

import 'package:http/http.dart' as http;
import 'package:server/src/healthcheck_command.dart';

Future<void> main() async {
  exitCode = await runHealthcheckCommand(
    environment: Platform.environment,
    createHttpClient: http.Client.new,
  );
}
