import 'dart:typed_data';
import 'package:quds_office_engine/quds_office_engine.dart';

/// Text-only importer for InPage OLE/CFB documents.
/// Extracts readable text from InPage OLE/CFB documents without importing the original layout.
/// The embedded Urdu character map converts legacy encoded text into Unicode.
class InPageImportService {
  InPageImportService._();
  static const int maxFileBytes = 50 * 1024 * 1024;
  static const Map<int, String> _urdu = {
    0x81:'ا',0x82:'ب',0x83:'پ',0x84:'ت',0x85:'ٹ',0x86:'ث',0x87:'ج',0x88:'چ',
    0x89:'ح',0x8A:'خ',0x8B:'د',0x8C:'ڈ',0x8D:'ذ',0x8E:'ر',0x8F:'ڑ',0x90:'ز',
    0x91:'ژ',0x92:'س',0x93:'ش',0x94:'ص',0x95:'ض',0x96:'ط',0x97:'ظ',0x98:'ع',
    0x99:'غ',0x9A:'ف',0x9B:'ق',0x9C:'ک',0x9D:'گ',0x9E:'ل',0x9F:'م',0xA0:'ن',
    0xA1:'ں',0xA2:'و',0xA3:'ء',0xA4:'ی',0xA5:'ے',0xA6:'ہ',0xA7:'ھ',
    0xA8:'ٍ',0xA9:'ـ',0xAA:'ِ',0xAB:'َ',0xAC:'ُ',0xAD:'ّ',0xAE:'ؑ',
    0xB0:'ٖ',0xB1:'ْ',0xB3:'ٓ',0xB5:'ٌ',0xB9:'ۃ',0xBD:'ٰ',0xBE:'ٗ',
    0xBF:'ٔ',0xC1:'ٗ',0xC2:'ٔ',0xC3:'ٕ',0xC6:'ّ',0xC7:'ً',0xC9:'ٰ',
    0xCA:'ٖ',0xCC:'ؔ',0xCD:'،',0xCF:'ؔ',
    0xD0:'۰',0xD1:'۱',0xD2:'۲',0xD3:'۳',0xD4:'۴',0xD5:'۵',0xD6:'۶',
    0xD7:'۷',0xD8:'۸',0xD9:'۹',0xDA:'!',0xDB:'﴾',0xDC:'﴿',0xDF:'/',
    0xE1:')',0xE2:'(',0xE4:'+',0xE6:'ؓ',0xE7:'ؒ',0xE8:'٭',0xE9:':',
    0xEA:'؛',0xEB:'×',0xEC:'=',0xED:'،',0xEE:'؟',0xEF:'÷',0xF1:'/',
    0xF2:'؎',0xF3:'۔',0xF5:'-',0xF6:'ﷺ',0xF7:'؁',0xF8:'ؐ',0xF9:',',
    0xFA:']',0xFB:'[',0xFC:'.',0xFD:'‘',0xFE:'’',0x20:' ',
  };

  static String importBytes(Uint8List bytes) {
    if (bytes.isEmpty || bytes.length > maxFileBytes) {
      throw const FormatException('File is empty or exceeds the 50 MB import limit.');
    }
    if (!CfbfFile.isCfbf(bytes)) {
      throw const FormatException('This is not a valid InPage OLE/CFB file.');
    }
    final file = CfbfFile.fromBytes(bytes);
    final v3 = file.readStream('InPage300');
    final v2 = file.readStream('InPage200');
    final v1 = file.readStream('InPage100');
    final stream = v3 ?? v2 ?? v1;
    if (stream == null) {
      throw const FormatException('No supported InPage100, InPage200 or InPage300 stream was found.');
    }
    final result = (v3 != null ? _decodeV3(stream) : _decodeLegacy(stream))
        .replaceAll('\u0000', '')
        .replaceAll(RegExp(r'[\t ]+\n'), '\n')
        .replaceAll(RegExp(r'\n{3,}'), '\n\n')
        .trim();
    if (result.isEmpty) {
      throw const FormatException('No readable text was found in this InPage document.');
    }
    return result;
  }

  static String _decodeLegacy(Uint8List data) {
    final out = StringBuffer();
    var pendingSpace = false;
    var i = 0;
    while (i < data.length) {
      final b = data[i];
      if (b == 0x0D || b == 0x0C) {
        out.write('\n');
        pendingSpace = false;
        i++;
        if (b == 0x0D && i < data.length && data[i] == 0x0A) i++;
        continue;
      }
      if (b == 0x0A) { out.write(' '); pendingSpace = false; i++; continue; }
      if (b == 0x09) { out.write('\t'); pendingSpace = false; i++; continue; }
      if (b == 0x04 && i + 1 < data.length) {
        final nextByte = data[i + 1];
        if (pendingSpace && out.length > 0) out.write(' ');
        pendingSpace = false;
        if (i + 3 < data.length && data[i + 2] == 0x04) {
          final key = '${nextByte.toRadixString(16).padLeft(2, '0').toUpperCase()}_${data[i + 3].toRadixString(16).padLeft(2, '0').toUpperCase()}';
          const composites = {'81_BF':'أ','81_B3':'آ','A2_BF':'ؤ','A4_BF':'یئ'};
          if (composites.containsKey(key)) {
            out.write(composites[key]); i += 4; continue;
          }
        }
        out.write(_urdu[nextByte] ?? '');
        i += 2; continue;
      }
      if (b >= 0x20 && b <= 0x7E) {
        if (pendingSpace && out.length > 0) out.write(' ');
        out.writeCharCode(b);
        pendingSpace = false;
      } else if (out.length > 0) {
        pendingSpace = true;
      }
      i++;
    }
    return out.toString();
  }

  static String _decodeV3(Uint8List data) {
    final view = ByteData.sublistView(data);
    var marker = -1;
    for (var i = 0x1000; i + 6 <= data.length; i += 2) {
      if (view.getUint32(i, Endian.little) == 0xFFFFFFFF &&
          view.getUint16(i + 4, Endian.little) == 0x000D) { marker = i; break; }
    }
    if (marker < 0) {
      for (var i = 0; i + 6 <= data.length && i < 0x1000; i += 2) {
        if (view.getUint32(i, Endian.little) == 0xFFFFFFFF &&
            view.getUint16(i + 4, Endian.little) == 0x000D) { marker = i; break; }
      }
    }
    if (marker < 0) return _decodeV3Fallback(data);
    final spans = <({int style, int length})>[];
    var pos = marker - 8;
    while (pos >= 0) {
      final style = view.getUint32(pos, Endian.little);
      final length = view.getUint32(pos + 4, Endian.little);
      if (style > 1000 || length > 100000 || (style == 0 && length == 0)) break;
      spans.insert(0, (style: style, length: length));
      pos -= 8;
    }
    var cursor = marker + 6;
    final out = StringBuffer();
    for (final span in spans) {
      if (cursor + span.length > data.length) break;
      final end = cursor + span.length;
      for (var i = cursor; i + 1 < end;) {
        final cp = view.getUint16(i, Endian.little);
        if (cp == 0x000D) { out.write('\n'); i += 2; continue; }
        if (cp == 0x0009) out.write('\t');
        else if (cp == 0x000A || cp >= 0x0020) out.writeCharCode(cp);
        else if (((cp >= 1 && cp <= 0x001F) || cp == 0x007E) && i + 3 < end) {
          final n = view.getUint16(i + 2, Endian.little);
          i += 4 + n; continue;
        }
        i += 2;
      }
      cursor = end;
    }
    return out.toString();
  }

  static String _decodeV3Fallback(Uint8List data) {
    final view = ByteData.sublistView(data);
    final runs = <String>[];
    var current = StringBuffer();
    var urduCount = 0;
    for (var i = 0; i + 1 < data.length; i += 2) {
      final cp = view.getUint16(i, Endian.little);
      final valid = cp == 9 || cp == 10 || cp == 13 ||
          (cp >= 0x20 && cp <= 0x7E) ||
          (cp >= 0x0600 && cp <= 0x06FF) ||
          (cp >= 0x0750 && cp <= 0x077F);
      if (valid) {
        current.writeCharCode(cp);
        if (cp >= 0x0600 && cp <= 0x06FF) urduCount++;
      } else {
        if (urduCount >= 12) runs.add(current.toString());
        current = StringBuffer(); urduCount = 0;
      }
    }
    if (urduCount >= 12) runs.add(current.toString());
    return runs.join('\n');
  }
}
