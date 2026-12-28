import 'dart:io';

import 'package:upwatch_flutter/src/symbol_upload.dart';

/// `dart run upwatch_flutter:upload_symbols`, see [usage].
Future<void> main(List<String> arguments) async {
  exitCode = await uploadSymbols(arguments, environment: Platform.environment);
}
