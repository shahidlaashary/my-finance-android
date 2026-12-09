import 'dart:convert';
import 'dart:io';
import 'package:crypto/crypto.dart';
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';

/// Downloads and verifies Spotify Basic Pitch's pinned ONNX checkpoint.
class PolyphonicModelManager {
  PolyphonicModelManager({HttpClient? httpClient}) : _httpClient = httpClient ?? HttpClient();
  static const String modelKey = 'spotify_basic_pitch';
  static const String modelVersion = 'icassp_2022_onnx_v0.4.0';
  static const String modelUrl = 'https://raw.githubusercontent.com/spotify/basic-pitch/v0.4.0/basic_pitch/saved_models/icassp_2022/nmp.onnx';
  static const int expectedBytes = 230444;
  static const String expectedGitBlobSha1 = 'c30e5f9438e798604b7177aa26be1fe64482f767';

  final HttpClient _httpClient;
  Future<Directory>? _rootFuture;
  Future<Directory> get rootDirectory => _rootFuture ??= _createRootDirectory();

  Future<Directory> _createRootDirectory() async {
    final support = await getApplicationSupportDirectory();
    final root = Directory(p.join(support.path, 'content_id', 'composition_match'));
    await root.create(recursive: true);
    return root;
  }

  Future<Directory> get modelDirectory async {
    final directory = Directory(p.join((await rootDirectory).path, 'models'));
    await directory.create(recursive: true);
    return directory;
  }

  Future<Directory> get temporaryDirectory async {
    final directory = Directory(p.join((await rootDirectory).path, 'temporary'));
    await directory.create(recursive: true);
    return directory;
  }

  Future<String> ensureModel({void Function(int receivedBytes, int totalBytes)? onProgress}) async {
    final target = File(p.join((await modelDirectory).path, 'basic_pitch_icassp_2022.onnx'));
    if (await target.exists() && await _isValid(target)) return target.path;
    if (await target.exists()) await target.delete();
    final partial = File(target.path + '.download');
    if (await partial.exists()) await partial.delete();
    try {
      final request = await _httpClient.getUrl(Uri.parse(modelUrl));
      request.headers.set(HttpHeaders.userAgentHeader, 'MyFinance-ContentID');
      final response = await request.close().timeout(const Duration(seconds: 90));
      if (response.statusCode != HttpStatus.ok) {
        throw HttpException('Polyphonic model download failed (HTTP ' + response.statusCode.toString() + ').');
      }
      final total = response.contentLength > 0 ? response.contentLength : expectedBytes;
      final sink = partial.openWrite();
      var received = 0;
      try {
        await for (final chunk in response) {
          received += chunk.length;
          if (received > expectedBytes) throw const FormatException('Downloaded polyphonic model has an unexpected size.');
          sink.add(chunk);
          onProgress?.call(received, total);
        }
        await sink.flush();
      } finally {
        await sink.close();
      }
      if (!await _isValid(partial)) throw const FormatException('Downloaded polyphonic model failed its integrity check.');
      await partial.rename(target.path);
      return target.path;
    } catch (_) {
      if (await partial.exists()) await partial.delete();
      rethrow;
    }
  }

  Future<bool> _isValid(File file) async {
    if (!await file.exists() || await file.length() != expectedBytes) return false;
    final bytes = await file.readAsBytes();
    final header = utf8.encode('blob $expectedBytes\u0000');
    return sha1.convert(<int>[...header, ...bytes]).toString() == expectedGitBlobSha1;
  }
}
