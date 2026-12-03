import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';

/// Direct local/LAN adapter for a user's self-hosted ACE-Step 1.5 API.
/// Credentials are stored in the platform secure storage, never in SQLite.
class LocalAiMusicEngine {
  LocalAiMusicEngine({HttpClient? client})
      : _client = client ?? HttpClient(),
        _ownsClient = client == null;

  static const _storage = FlutterSecureStorage();
  static const _urlKey = 'ai_music_local_engine_url';
  static const _apiKeyKey = 'ai_music_local_engine_api_key';

  final HttpClient _client;
  final bool _ownsClient;

  Future<String?> get configuredBaseUrl async =>
      (await _storage.read(key: _urlKey))?.trim();

  Future<void> saveConfiguration({
    required String baseUrl,
    String? apiKey,
  }) async {
    final uri = Uri.tryParse(baseUrl.trim());
    if (uri == null ||
        !uri.hasAuthority ||
        !const {'http', 'https'}.contains(uri.scheme) ||
        uri.host.isEmpty ||
        uri.userInfo.isNotEmpty ||
        uri.query.isNotEmpty ||
        uri.fragment.isNotEmpty) {
      throw ArgumentError('Enter a valid local engine URL, for example http://192.168.1.10:8001');
    }
    if (uri.scheme == 'http' && !_isPrivateNetworkHost(uri.host)) {
      throw ArgumentError('Unencrypted HTTP is allowed only for a private LAN address or .local host. Use HTTPS for remote engines.');
    }
    final normalized = baseUrl.trim().replaceFirst(RegExp(r'/+$'), '');
    await _storage.write(key: _urlKey, value: normalized);
    if (apiKey != null) {
      if (apiKey.trim().isEmpty) {
        await _storage.delete(key: _apiKeyKey);
      } else {
        await _storage.write(key: _apiKeyKey, value: apiKey.trim());
      }
    }
  }

  bool _isPrivateNetworkHost(String host) {
    if (host == 'localhost' || host.endsWith('.local')) return true;
    final address = InternetAddress.tryParse(host);
    if (address == null) return false;
    if (address.type == InternetAddressType.IPv4) {
      final b = address.rawAddress;
      return b[0] == 10 ||
          b[0] == 127 ||
          (b[0] == 192 && b[1] == 168) ||
          (b[0] == 172 && b[1] >= 16 && b[1] <= 31) ||
          (b[0] == 169 && b[1] == 254);
    }
    final first = address.rawAddress.first;
    return (first & 0xfe) == 0xfc || (first == 0xfe && (address.rawAddress[1] & 0xc0) == 0x80);
  }

  Future<void> clearConfiguration() async {
    await _storage.delete(key: _urlKey);
    await _storage.delete(key: _apiKeyKey);
  }

  Future<Map<String, dynamic>> _requestJson(
    String baseUrl,
    String path, {
    Map<String, Object?>? body,
  }) async {
    final uri = Uri.parse(baseUrl).resolve(path);
    final request = await _client.openUrl(body == null ? 'GET' : 'POST', uri)
        .timeout(const Duration(seconds: 20));
    request.headers.set(HttpHeaders.acceptHeader, 'application/json');
    if (body != null) {
      request.headers.contentType = ContentType.json;
      request.write(jsonEncode(body));
    }
    final key = await _storage.read(key: _apiKeyKey);
    if (key != null && key.isNotEmpty) {
      request.headers.set(HttpHeaders.authorizationHeader, 'Bearer $key');
    }
    final response = await request.close().timeout(const Duration(seconds: 90));
    final text = await utf8.decoder.bind(response).join();
    if (response.statusCode < 200 || response.statusCode >= 300) {
      throw HttpException('Local ACE-Step returned HTTP ${response.statusCode}: ${text.substring(0, text.length > 400 ? 400 : text.length)}', uri: uri);
    }
    final decoded = jsonDecode(text);
    if (decoded is! Map<String, dynamic>) {
      throw const FormatException('Local ACE-Step returned an invalid JSON response.');
    }
    if (decoded['code'] is num && decoded['code'] != 200) {
      throw StateError(decoded['error']?.toString() ?? 'Local ACE-Step rejected the request.');
    }
    final data = decoded['data'];
    if (data is Map<String, dynamic>) return data;
    return decoded;
  }

  /// Verifies that the configured API accepts a harmless model metadata request.
  /// ACE-Step exposes /v1/models on supported API builds.
  Future<void> testConnection() async {
    final base = await configuredBaseUrl;
    if (base == null || base.isEmpty) throw StateError('Configure your local engine URL first.');
    await _requestJson(base, '/v1/models');
  }

  Future<File> generate({
    required String prompt,
    required String lyrics,
    required String language,
    required int durationSeconds,
    required bool instrumental,
    required String modelKey,
  }) async {
    final base = await configuredBaseUrl;
    if (base == null || base.isEmpty) throw StateError('No local AI engine is configured.');
    final languageCodes = <String, String>{
      'Saraiki': 'ur', 'Urdu': 'ur', 'Punjabi': 'pa',
      'English': 'en', 'Arabic': 'ar',
    };
    final submitted = await _requestJson(base, '/release_task', body: {
      'prompt': prompt,
      'lyrics': instrumental ? '' : lyrics,
      'audio_duration': durationSeconds,
      'vocal_language': languageCodes[language] ?? 'ur',
      'model': modelKey,
      'thinking': true,
      'use_format': true,
      'task_type': 'text2music',
    });
    final taskId = submitted['task_id']?.toString();
    if (taskId == null || taskId.isEmpty) {
      throw StateError('Local engine did not return a generation task ID.');
    }

    Map<String, dynamic>? completed;
    for (var attempt = 0; attempt < 180; attempt++) {
      await Future<void>.delayed(const Duration(seconds: 5));
      final result = await _requestJson(base, '/query_result',
          body: {'task_id_list': [taskId]});
      final rawTasks = result['data'] ?? result['results'] ?? result;
      final tasks = rawTasks is List ? rawTasks : <dynamic>[];
      dynamic task;
      for (final candidate in tasks) {
        if (candidate is Map && candidate['task_id']?.toString() == taskId) {
          task = candidate;
          break;
        }
      }
      if (task is! Map) continue;
      final status = task['status'];
      if (status == 1 || status == 'completed' || status == 'success') {
        final raw = task['result'];
        final parsed = raw is String ? jsonDecode(raw) : raw;
        if (parsed is List && parsed.isNotEmpty && parsed.first is Map) {
          completed = Map<String, dynamic>.from(parsed.first as Map);
          break;
        }
        if (parsed is Map<String, dynamic>) {
          completed = parsed;
          break;
        }
        throw StateError('Local engine completed without a readable audio result.');
      }
      if (status == 2 || status == 'failed' || status == 'error') {
        throw StateError(task['error']?.toString() ?? 'Local ACE-Step generation failed.');
      }
    }
    if (completed == null) {
      throw TimeoutException('Local song generation is still running. Check the engine queue before retrying.');
    }

    final audioPath = completed['file']?.toString();
    if (audioPath == null || audioPath.isEmpty) {
      throw StateError('Local engine completed without an audio file path.');
    }
    final audioUri = Uri.parse(base).resolve(audioPath);
    final baseUri = Uri.parse(base);
    if (audioUri.host != baseUri.host || audioUri.port != baseUri.port ||
        audioUri.scheme != baseUri.scheme ||
        !audioUri.path.startsWith('/v1/audio')) {
      throw StateError('Local engine returned an unexpected audio URL.');
    }
    final request = await _client.getUrl(audioUri).timeout(const Duration(seconds: 20));
    final key = await _storage.read(key: _apiKeyKey);
    if (key != null && key.isNotEmpty) {
      request.headers.set(HttpHeaders.authorizationHeader, 'Bearer $key');
    }
    final response = await request.close().timeout(const Duration(minutes: 3));
    if (response.statusCode != HttpStatus.ok) {
      throw HttpException('Could not download local audio master (HTTP ${response.statusCode}).');
    }
    final directory = await getTemporaryDirectory();
    final extension = p.extension(audioPath).isEmpty ? '.mp3' : p.extension(audioPath);
    final file = File(p.join(directory.path,
        'ai_music_${DateTime.now().microsecondsSinceEpoch}$extension'));
    await response.pipe(file.openWrite());
    if (!await file.exists() || await file.length() == 0) {
      throw StateError('Local engine returned an empty audio file.');
    }
    return file;
  }

  void dispose() {
    if (_ownsClient) _client.close(force: true);
  }
}
