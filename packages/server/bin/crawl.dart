import 'dart:io';

import 'package:http/http.dart' as http;
import 'package:server/src/crawl_command.dart';
import 'package:server/src/json_logger.dart';

Future<void> main() async {
  exitCode = await runCrawlCommand(
    environment: Platform.environment,
    createHttpClient: http.Client.new,
    logger: JsonLogger(stderr),
  );
}
