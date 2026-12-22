import 'dart:io';
import 'package:flutter/foundation.dart';
import 'package:pdf/widgets.dart' as pw;

/// Letters written right to left: Arabic script, including the
/// presentation forms that some keyboards and fonts produce for Urdu.
final _rtlLetter =
    RegExp(r'[\u0600-\u06FF\u0750-\u077F\uFB50-\uFDFF\uFE70-\uFEFC]');

bool hasUrdu(String text) => _rtlLetter.hasMatch(text);

/// The receipt's Courier font only covers Latin-1, so names in Urdu (or with
/// curly quotes) need another font. Tahoma comes with Windows and has the
/// joined Urdu letter shapes; Arial is the second choice. Reading the PC's
/// own copy keeps printing offline.
const _candidates = {
  false: ['tahoma.ttf', 'arial.ttf'],
  true: ['tahomabd.ttf', 'arialbd.ttf'],
};

final Map<bool, ByteData?> _cache = {};

/// Fonts to fall back to for [texts]: empty when Courier can print them all,
/// or when this PC has none of the fonts.
Future<List<pw.Font>> receiptFallbackFonts(Iterable<String> texts,
    {bool bold = false}) async {
  if (!texts.any((t) => t.codeUnits.any((c) => c > 0xFF))) return const [];
  if (!_cache.containsKey(bold)) _cache[bold] = await _load(_candidates[bold]!);
  final data = _cache[bold];
  return data == null ? const [] : [pw.Font.ttf(data)];
}

Future<ByteData?> _load(List<String> names) async {
  if (!Platform.isWindows) return null;
  final windows = Platform.environment['WINDIR'] ?? r'C:\Windows';
  for (final name in names) {
    try {
      final file = File('$windows\\Fonts\\$name');
      if (await file.exists()) {
        return ByteData.sublistView(await file.readAsBytes());
      }
    } catch (e) {
      debugPrint('Receipt font $name could not be read: $e');
    }
  }
  return null;
}
