import 'dart:io';

import 'package:crypto/crypto.dart';
import 'package:flutter/services.dart';
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';

/// Downloads and verifies the redistributable GeneralUser GS SoundFont outside
/// the APK. The 32 MB asset is retained between app launches and updates.
class SoundFontManager {
  static const String _url =
      'https://github.com/HKT0131/audio-assets/releases/download/v2.0.3/GeneralUser-GS.sf2';
  static const int _expectedBytes = 32319396;
  static const String _sha256 =
      '9575028c7a1f589f5770fccc8cff2734566af40cd26ed836944e9a5152688cfe';

  Future<File> ensureGeneralUser({
    void Function(int received, int total)? onProgress,
  }) async {
    final documents = await getApplicationDocumentsDirectory();
    final directory = Directory(p.join(documents.path, 'MyFinance', 'SoundFonts'));
    await directory.create(recursive: true);
    final license = File(p.join(directory.path, 'LICENSE-GeneralUser-GS.txt'));
    if (!await license.exists()) {
      await license.writeAsString(
        await rootBundle.loadString('assets/licenses/GeneralUser-GS-LICENSE.txt'),
        flush: true,
      );
    }
    final target = File(p.join(directory.path, 'GeneralUser-GS.sf2'));
    if (await _isValid(target)) return target;

    final temporary = File('${target.path}.download');
    final client = HttpClient()..connectionTimeout = const Duration(seconds: 30);
    IOSink? sink;
    try {
      final request = await client.getUrl(Uri.parse(_url));
      final response = await request.close().timeout(const Duration(minutes: 5));
      if (response.statusCode != HttpStatus.ok) {
        throw HttpException('SoundFont download failed (HTTP ${response.statusCode}).');
      }
      if (response.contentLength != _expectedBytes) {
        throw const FormatException('SoundFont server returned an unexpected file size.');
      }
      sink = temporary.openWrite();
      var received = 0;
      await for (final chunk in response.timeout(const Duration(minutes: 2))) {
        received += chunk.length;
        if (received > _expectedBytes) {
          throw const FormatException('SoundFont download exceeded the verified size.');
        }
        sink.add(chunk);
        onProgress?.call(received, _expectedBytes);
      }
      await sink.flush();
      await sink.close();
      sink = null;
      if (received != _expectedBytes || !await _isValid(temporary)) {
        throw const FormatException('SoundFont SHA-256 verification failed.');
      }
      if (await target.exists()) await target.delete();
      return await temporary.rename(target.path);
    } catch (_) {
      try { await sink?.close(); } catch (_) {}
      try { if (await temporary.exists()) await temporary.delete(); } catch (_) {}
      rethrow;
    } finally {
      client.close(force: true);
    }
  }

  Future<bool> _isValid(File file) async {
    if (!await file.exists() || await file.length() != _expectedBytes) return false;
    final digest = await sha256.bind(file.openRead()).first;
    return digest.toString() == _sha256;
  }
}
