import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:crypto/crypto.dart';

import 'version.dart';

// The command `upload_symbols`: sends the files that turn the addresses and short names of a build
// with --split-debug-info / --obfuscate back into code (protocol §9.3 to §9.5). No Flutter imports:
// it runs with `dart run`.

const String usage = '''
Uploads the Dart symbols of a Flutter release build to Upwatch.

  dart run upwatch_flutter:upload_symbols --symbols=<dir> [--obfuscation-map=<file>] [options]

  --symbols=<path>          the --split-debug-info directory of the build, or one .symbols file;
                            can be given several times
  --obfuscation-map=<file>  the --save-obfuscation-map file of the same build (one OS per run)
  --dsn=<dsn>               default: UPWATCH_DSN, then upwatch.dsn in the properties file
  --properties=<file>       reads upwatch.authToken and upwatch.dsn, e.g. android/local.properties
  --release=<release>       default: UPWATCH_RELEASE; <application id>@<version>+<build>, for display
  --dry-run                 only lists what would be uploaded
  --help

The upload token comes from UPWATCH_AUTH_TOKEN or the properties file, never from an option: the
command line is visible to other processes and ends up in logs.''';

const String _sdk = 'upwatch.flutter-cli/$packageVersion';
const Duration _connectTimeout = Duration(seconds: 30);
const Duration _uploadTimeout = Duration(minutes: 10);

/// An error for the user, printed without a stack trace.
class UploadError implements Exception {
  UploadError(this.message);

  final String message;

  @override
  String toString() => message;
}

/// Runs the command and returns the exit code. A failed file does not stop the others.
Future<int> uploadSymbols(
  List<String> arguments, {
  required Map<String, String> environment,
  void Function(String line)? print,
}) async {
  final void Function(String) out = print ?? stdout.writeln;
  try {
    final options = _Options.parse(arguments);
    if (options.help) {
      out(usage);
      return 0;
    }
    return await _run(options, environment, out);
  } on UploadError catch (e) {
    out('upwatch: error: $e');
    return 1;
  } on FileSystemException catch (e) {
    out('upwatch: error: ${e.message}: ${e.path}');
    return 1;
  }
}

Future<int> _run(_Options options, Map<String, String> environment, void Function(String) out) async {
  final files = <DartSymbolFile>[
    for (final path in options.symbols)
      for (final file in _symbolFilesIn(path)) DartSymbolFile.read(file),
  ];
  final uploads = [for (final f in files) SymbolUpload.symbols(f)];
  final map = options.obfuscationMap;
  if (map != null) {
    if (files.any((f) => f.apple) && files.any((f) => !f.apple)) {
      throw UploadError('the obfuscation map belongs to one build: pass the symbols of Android and iOS in separate runs');
    }
    final bytes = File(map).readAsBytesSync();
    _checkObfuscationMap(map, bytes);
    uploads.addAll([for (final f in files) SymbolUpload.obfuscationMap(f, bytes)]);
  }

  if (options.dryRun) {
    for (final u in uploads) {
      out('upwatch: would upload ${u.name} (${u.bytes.length} bytes)');
    }
    return 0;
  }

  final properties = options.properties == null ? const <String, String>{} : readProperties(options.properties!);
  String? setting(String? option, String variable, String property) =>
      [option, environment[variable], properties[property]].where((v) => v != null && v.trim().isNotEmpty).firstOrNull?.trim();
  final dsn = setting(options.dsn, 'UPWATCH_DSN', 'upwatch.dsn');
  if (dsn == null) throw UploadError('no DSN: pass --dsn, set UPWATCH_DSN or upwatch.dsn in the --properties file');
  final target = parseUploadTarget(dsn, allowInsecure: environment['UPWATCH_ALLOW_INSECURE_UPLOAD'] == '1');
  final token = setting(null, 'UPWATCH_AUTH_TOKEN', 'upwatch.authToken');
  if (token == null) {
    throw UploadError('no upload token: set UPWATCH_AUTH_TOKEN or upwatch.authToken in the --properties file');
  }
  if (!RegExp(r'^[A-Za-z0-9._~+/=-]+$').hasMatch(token)) throw UploadError('the upload token has invalid characters');
  final release = options.release ?? environment['UPWATCH_RELEASE'];

  final client = HttpClient()..connectionTimeout = _connectTimeout;
  var failed = 0;
  try {
    for (final u in uploads) {
      try {
        out('upwatch: ${await _upload(client, target, token, release, u)}');
      } on UploadError catch (e) {
        failed++;
        out('upwatch: error: $e');
      }
    }
  } finally {
    client.close(force: true);
  }
  return failed == 0 ? 0 : 1;
}

/// Uploads one file unless the server has it (DSYM-8, NSYM-8, DMAP-6); returns what to print.
Future<String> _upload(HttpClient client, Uri project, String token, String? release, SymbolUpload u) async {
  final url = project.replace(path: '${project.path}/${u.endpoint}/${u.id}');
  final sha = '${sha256.convert(u.bytes)}';

  Future<(int, String)> send(String method, [List<int> body = const []]) async {
    try {
      return await () async {
        final request = await client.openUrl(method, url);
        // never forward the token to wherever a redirect points
        request.followRedirects = false;
        request.headers
          ..set(HttpHeaders.authorizationHeader, 'Bearer $token')
          ..set(HttpHeaders.userAgentHeader, _sdk)
          ..set('X-Upwatch-Sdk', _sdk);
        if (method == 'PUT') {
          request.headers
            ..set(HttpHeaders.contentTypeHeader, u.contentType)
            ..set(HttpHeaders.contentEncodingHeader, 'gzip')
            ..set(u.shaHeader, sha);
          u.headers.forEach(request.headers.set);
          if (release != null && release.isNotEmpty) request.headers.set('X-Upwatch-Release', release);
          request.contentLength = body.length;
          request.add(body);
        }
        final response = await request.close();
        return (response.statusCode, await response.transform(const Utf8Decoder(allowMalformed: true)).join());
      }()
          .timeout(_uploadTimeout);
    } on TimeoutException {
      throw UploadError('${u.name}: no answer from ${project.host}');
    } on IOException catch (e) {
      throw UploadError('${u.name}: could not reach ${project.host}: ${e is SocketException ? e.message : e}');
    }
  }

  // The Upwatch Gradle plugin sends libapp.so, which has the same build ID.
  final other = '${u.name}: a different file with this ID was already uploaded (for example by the Upwatch Gradle '
      'plugin); the server keeps that one';
  final (known, answer) = await send('GET');
  // Asked first also because a refused token would otherwise break off a long upload.
  if (known == 200) {
    final stored = _sha256In(answer);
    return stored == null || stored == sha ? '${u.name} was already uploaded' : other;
  }
  final status = known == 404 ? (await send('PUT', gzip.encode(u.bytes))).$1 : known;
  return switch (status) {
    201 => 'uploaded ${u.name}',
    200 => '${u.name} was already uploaded',
    409 => other,
    _ => throw UploadError(
        '${u.name}: HTTP $status${switch (status) {
          401 => ' (the upload token is invalid or lacks ${u.permission})',
          413 => ' (the file is too large)',
          422 => ' (the server rejected the file)',
          429 => ' (rate limited, try again later)',
          >= 300 && < 400 => ' (redirects are not followed; check the DSN)',
          _ => '',
        }}'),
  };
}

String? _sha256In(String answer) {
  try {
    if (jsonDecode(answer) case {'data': {'sha256': final String sha}}) return sha;
  } on FormatException {
    // only the note is less exact
  }
  return null;
}

/// One request of the command.
class SymbolUpload {
  SymbolUpload.symbols(DartSymbolFile file)
      : name = '${file.name} (${file.arch}, ${file.id})',
        endpoint = file.apple ? 'dsyms' : 'native-symbols',
        id = file.id,
        bytes = file.bytes,
        contentType = 'application/octet-stream',
        shaHeader = file.apple ? 'X-Upwatch-Dsym-Sha256' : 'X-Upwatch-Debug-File-Sha256',
        permission = file.apple ? 'dsyms:write' : 'native_symbols:write',
        headers = {'X-Upwatch-Code-File': file.apple ? 'App' : 'libapp.so', 'X-Upwatch-Arch': file.arch};

  /// The map is the same for every architecture of a build; the server looks it up by build ID.
  SymbolUpload.obfuscationMap(DartSymbolFile file, this.bytes)
      : name = 'obfuscation map (${file.arch}, ${file.buildId})',
        endpoint = 'dart-obfuscation-maps',
        id = file.buildId,
        contentType = 'application/json',
        shaHeader = 'X-Upwatch-Map-Sha256',
        permission = 'mappings:write',
        headers = const {};

  final String name;
  final String endpoint;
  final String id;
  final Uint8List bytes;
  final String contentType;
  final String shaHeader;
  final String permission;
  final Map<String, String> headers;
}

/// A file of the `--split-debug-info` directory: ELF for Android, a Mach-O dSYM companion for iOS
/// (NSYM-10).
class DartSymbolFile {
  DartSymbolFile._(this.name, this.bytes, this.apple, this.buildId, this.arch);

  factory DartSymbolFile.read(File file) => DartSymbolFile.parse(file.uri.pathSegments.last, file.readAsBytesSync());

  factory DartSymbolFile.parse(String name, Uint8List bytes) {
    final data = ByteData.sublistView(bytes);
    try {
      if (bytes.length > 64 && data.getUint32(0) == 0x7f454c46) return _elf(name, bytes, data);
      if (bytes.length > 32 && data.getUint32(0, Endian.little) == 0xfeedfacf) return _machO(name, bytes, data);
    } on RangeError {
      throw UploadError('$name is damaged');
    }
    throw UploadError('$name is not a Dart symbol file');
  }

  final String name;
  final Uint8List bytes;

  /// Mach-O, for the dSYM endpoint.
  final bool apple;

  /// Lowercase hex, as Dart prints it in stack traces.
  final String buildId;

  /// `arm64`, `arm`, `x64`, as Dart names it.
  final String arch;

  /// The key of the endpoint: the build ID, for Mach-O written as a UUID.
  String get id => apple
      ? '${buildId.substring(0, 8)}-${buildId.substring(8, 12)}-${buildId.substring(12, 16)}-'
          '${buildId.substring(16, 20)}-${buildId.substring(20)}'
      : buildId;

  static DartSymbolFile _elf(String name, Uint8List bytes, ByteData data) {
    const le = Endian.little;
    final is64 = bytes[4] == 2;
    int word(int offset) => is64 ? data.getUint64(offset, le) : data.getUint32(offset, le);
    final arch = switch (data.getUint16(18, le)) {
      183 => 'arm64',
      40 => 'arm',
      62 => 'x64',
      3 => 'ia32',
      243 => 'riscv64',
      final m => throw UploadError('$name: unknown architecture $m'),
    };

    String? note(int offset, int size) {
      final end = offset + size;
      while (offset + 12 <= end) {
        final nameSize = data.getUint32(offset, le), descSize = data.getUint32(offset + 4, le);
        final desc = offset + 12 + ((nameSize + 3) & ~3);
        // NT_GNU_BUILD_ID, owner "GNU\0"
        if (data.getUint32(offset + 8, le) == 3 && nameSize == 4 && data.getUint32(offset + 12) == 0x474e5500) {
          return _hex(bytes, desc, descSize);
        }
        offset = desc + ((descSize + 3) & ~3);
      }
      return null;
    }

    // Section headers: symbol files have no loaded content, so their segments can be empty.
    final sections = word(is64 ? 40 : 32);
    final sectionSize = data.getUint16(is64 ? 58 : 46, le), sectionCount = data.getUint16(is64 ? 60 : 48, le);
    for (var i = 0; i < sectionCount; i++) {
      final s = sections + i * sectionSize;
      if (data.getUint32(s + 4, le) != 7) continue; // SHT_NOTE
      final id = note(word(s + (is64 ? 24 : 16)), word(s + (is64 ? 32 : 20)));
      if (id != null) return DartSymbolFile._(name, bytes, false, id, arch);
    }
    throw UploadError('$name has no build ID');
  }

  static DartSymbolFile _machO(String name, Uint8List bytes, ByteData data) {
    const le = Endian.little;
    final arch = switch (data.getUint32(4, le)) {
      0x0100000c => 'arm64',
      0x01000007 => 'x64',
      final c => throw UploadError('$name: unknown architecture $c'),
    };
    if (data.getUint32(12, le) != 0xa) throw UploadError('$name is not a dSYM file'); // MH_DSYM
    var offset = 32;
    for (var i = data.getUint32(16, le); i > 0; i--) {
      if (data.getUint32(offset, le) == 0x1b) {
        return DartSymbolFile._(name, bytes, true, _hex(bytes, offset + 8, 16), arch); // LC_UUID
      }
      offset += data.getUint32(offset + 4, le);
    }
    throw UploadError('$name has no UUID');
  }

  static String _hex(Uint8List bytes, int start, int length) =>
      [for (final b in Uint8List.sublistView(bytes, start, start + length)) b.toRadixString(16).padLeft(2, '0')].join();
}

List<File> _symbolFilesIn(String path) {
  if (FileSystemEntity.isFileSync(path)) return [File(path)];
  final directory = Directory(path);
  if (!directory.existsSync()) throw UploadError('not found: $path');
  final files = directory.listSync().whereType<File>().where((f) => f.path.endsWith('.symbols')).toList()
    ..sort((a, b) => a.path.compareTo(b.path));
  if (files.isEmpty) throw UploadError('no .symbols files in $path: build with --split-debug-info=$path');
  return files;
}

void _checkObfuscationMap(String path, Uint8List bytes) {
  try {
    final map = jsonDecode(utf8.decode(bytes));
    if (map is List && map.length.isEven && map.every((e) => e is String)) return;
  } on FormatException {
    // not JSON
  }
  throw UploadError('$path is not an obfuscation map (--extra-gen-snapshot-options=--save-obfuscation-map=<file>)');
}

/// `https://{host}[:{port}][/{prefix}]/ingest/v1/projects/{project}` from a DSN
/// (`https://{key}@{host}[:{port}][/{prefix}]/{project}`, §2.2). The upload token is a secret: https,
/// or plain http to this machine (the mock server).
Uri parseUploadTarget(String dsn, {bool allowInsecure = false}) {
  final uri = Uri.tryParse(dsn);
  final segments = uri?.pathSegments.where((s) => s.isNotEmpty).toList() ?? const [];
  if (uri == null || uri.host.isEmpty || uri.userInfo.isEmpty || segments.isEmpty) {
    throw UploadError('invalid DSN: expected https://<key>@<host>/<project-id>');
  }
  final loopback = const {'localhost', '127.0.0.1', '::1'}.contains(uri.host);
  if (!uri.isScheme('https') && !(uri.isScheme('http') && (loopback || allowInsecure))) {
    throw UploadError('refusing to send the upload token to ${uri.scheme}://${uri.host}: the DSN must use https '
        '(http is allowed only for localhost; set UPWATCH_ALLOW_INSECURE_UPLOAD=1 to override)');
  }
  return Uri(
    scheme: uri.scheme,
    host: uri.host,
    port: uri.hasPort ? uri.port : null,
    pathSegments: [...segments.take(segments.length - 1), 'ingest', 'v1', 'projects', segments.last],
  );
}

/// `key=value` lines, as in `local.properties` and `gradle.properties`.
Map<String, String> readProperties(String path) {
  final properties = <String, String>{};
  for (final line in File(path).readAsLinesSync()) {
    final eq = line.indexOf('=');
    if (eq <= 0 || line.trimLeft().startsWith('#')) continue;
    // Java escapes ':' and '=' when it writes such a file
    properties[line.substring(0, eq).trim()] =
        line.substring(eq + 1).trim().replaceAllMapped(RegExp(r'\\([:=#!\\])'), (m) => m.group(1)!);
  }
  return properties;
}

class _Options {
  final List<String> symbols = [];
  String? obfuscationMap;
  String? dsn;
  String? properties;
  String? release;
  bool dryRun = false;
  bool help = false;

  static _Options parse(List<String> arguments) {
    final o = _Options();
    for (var i = 0; i < arguments.length; i++) {
      final eq = arguments[i].indexOf('=');
      final name = eq > 0 ? arguments[i].substring(0, eq) : arguments[i];
      String value() {
        final v = eq > 0 ? arguments[i].substring(eq + 1) : (i + 1 < arguments.length ? arguments[++i] : '');
        if (v.isEmpty || v.startsWith('--')) throw UploadError('$name needs a value');
        return v;
      }

      switch (name) {
        case '--symbols':
          o.symbols.add(value());
        case '--obfuscation-map':
          o.obfuscationMap = value();
        case '--dsn':
          o.dsn = value();
        case '--properties':
          o.properties = value();
        case '--release':
          o.release = value();
        case '--dry-run':
          o.dryRun = true;
        case '--help' || '-h':
          o.help = true;
        case '--auth-token' || '--token':
          throw UploadError('the token is not an option (other processes can see it): '
              'set UPWATCH_AUTH_TOKEN or use --properties');
        default:
          throw UploadError('unknown option $name, see --help');
      }
    }
    if (!o.help && o.symbols.isEmpty) throw UploadError('--symbols is missing, see --help');
    return o;
  }
}
