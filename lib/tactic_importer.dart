import 'dart:convert';
import 'dart:typed_data';

import 'package:docx_to_text/docx_to_text.dart';
import 'package:file_picker/file_picker.dart';
import 'package:syncfusion_flutter_pdf/pdf.dart';

/// Результат разбора выбранного документа.
class ImportedDoc {
  final String title;
  final List<String> steps;

  const ImportedDoc({required this.title, required this.steps});

  ImportedDoc copyWith({String? title, List<String>? steps}) =>
      ImportedDoc(title: title ?? this.title, steps: steps ?? this.steps);
}

/// Ошибка импорта, которую можно показать пользователю как есть.
class ImportException implements Exception {
  final String message;
  const ImportException(this.message);

  @override
  String toString() => message;
}

class TacticImporter {
  static const List<String> supportedExtensions = ['txt', 'pdf', 'docx'];

  /// Ограничение на размер файла, чтобы не убить память телефона.
  static const int maxBytes = 20 * 1024 * 1024;

  /// Открывает системный выбор файла и возвращает разобранный документ.
  ///
  /// Возвращает `null`, если пользователь закрыл диалог.
  /// Бросает [ImportException] с понятным текстом, если файл не подошёл.
  static Future<ImportedDoc?> pickAndParse() async {
    final picked = await _pickFile();
    if (picked == null) return null;

    // В file_picker 13 свойства size больше нет: сначала берём уже известный
    // размер без чтения с диска, иначе спрашиваем у платформы.
    final size = picked.lengthSync() ?? await picked.length();
    if (size != null && size > maxBytes) {
      throw ImportException(
        'Файл слишком большой (${_megabytes(size)} МБ). Максимум '
        '${_megabytes(maxBytes)} МБ.',
      );
    }

    final bytes = await _readBytes(picked);
    if (bytes.isEmpty) {
      throw ImportException('Файл пустой.');
    }

    final ext = _detectFormat(picked, bytes);
    final rawText = _extractText(ext, bytes);
    final steps = splitSteps(rawText);

    if (steps.isEmpty) {
      throw ImportException(
        'В файле не нашлось текста. Если это PDF, возможно, он отсканирован '
        'картинкой — такой файл нужно сначала распознать.',
      );
    }

    return ImportedDoc(title: _titleFrom(picked.name), steps: steps);
  }

  // ---------- внутреннее ----------

  static Future<PlatformFile?> _pickFile() async {
    // file_picker 13: статический pickFile() вместо FilePicker.platform.pickFiles(),
    // FilePickerResult больше не существует, а отмена — это null.
    try {
      return await FilePicker.pickFile(
        dialogTitle: 'Тактика: TXT, PDF или DOCX',
        type: FileType.custom,
        allowedExtensions: supportedExtensions,
      );
    } catch (e) {
      throw ImportException('Не удалось открыть выбор файла: $e');
    }
  }

  static Future<Uint8List> _readBytes(PlatformFile file) async {
    try {
      // В file_picker 13 байты читаются только так: поля bytes больше нет,
      // а путь на диск есть не на всех платформах.
      return await file.readAsBytes();
    } catch (e) {
      throw ImportException('Не удалось прочитать файл: $e');
    }
  }

  static String _extractText(String ext, Uint8List bytes) {
    if (ext == 'txt') return _decodeText(bytes);

    if (ext == 'pdf') {
      final doc = _openPdf(bytes);
      try {
        return PdfTextExtractor(doc).extractText();
      } catch (e) {
        throw ImportException('Не удалось извлечь текст из PDF: $e');
      } finally {
        doc.dispose();
      }
    }

    if (ext == 'docx') {
      try {
        return docxToText(bytes);
      } catch (e) {
        throw ImportException('DOCX не читается (файл повреждён?): $e');
      }
    }

    throw ImportException('Формат «$ext» не поддерживается.');
  }

  static PdfDocument _openPdf(Uint8List bytes) {
    try {
      return PdfDocument(inputBytes: bytes);
    } catch (e) {
      throw ImportException(
        'PDF не читается (возможно, защищён паролем или состоит из '
        'сканов): $e',
      );
    }
  }

  /// TXT может быть в UTF-8 или в cp1251 (типичный «Блокнот» на Windows).
  /// Ломаться на этом не хотим — определяем кодировку и не падаем.
  static String _decodeText(Uint8List bytes) {
    try {
      return utf8.decode(bytes);
    } on FormatException {
      final asCp1251 = _decodeCp1251(bytes);
      if (!asCp1251.contains('\uFFFD')) return asCp1251;
      return utf8.decode(bytes, allowMalformed: true);
    }
  }

  /// Символы cp1251 для байтов 0x80–0xBF.
  static const String _cp1251High =
      'ЂЃ‚ѓ„…†‡€‰Љ‹ЊЌЋЏђ‘’“”•–—\uFFFD™љ›њќћџ'
      '\u00A0ЎўЈ¤Ґ¦§Ё©Є«¬\u00AD®Ї°±Ііґµ¶·ё№є»јЅѕї';

  static String _decodeCp1251(Uint8List bytes) {
    final buffer = StringBuffer();
    for (final b in bytes) {
      if (b < 0x80) {
        buffer.writeCharCode(b);
      } else if (b < 0xC0) {
        buffer.writeCharCode(_cp1251High.codeUnitAt(b - 0x80));
      } else if (b < 0xE0) {
        buffer.writeCharCode(0x0410 + (b - 0xC0)); // А..Я
      } else {
        buffer.writeCharCode(0x0430 + (b - 0xE0)); // а..я
      }
    }
    return buffer.toString();
  }

  /// Определяет формат файла.
  ///
  /// Важно: `PlatformFile.extension` у file_picker приходит БЕЗ точки
  /// (`docx`, а не `.docx`), поэтому расширение из него нельзя искать через
  /// `lastIndexOf('.')`. А на Android через SAF/облако файл вообще может
  /// прийти без расширения — тогда смотрим на «магию» в начале файла.
  static String _detectFormat(PlatformFile file, Uint8List bytes) {
    final fromExtension = _normalizeExtension(file.extension);
    if (fromExtension.isNotEmpty) return fromExtension;

    final fromName = _extensionFromName(file.name);
    if (fromName.isNotEmpty) return fromName;

    final sniffed = _sniffFormat(bytes);
    if (sniffed != null) return sniffed;

    throw ImportException(
      'Не удалось определить формат файла «${file.name}». '
      'Нужен TXT, PDF или DOCX.',
    );
  }

  static String _normalizeExtension(String? ext) {
    if (ext == null) return '';
    final clean = (ext.startsWith('.') ? ext.substring(1) : ext).trim().toLowerCase();
    return supportedExtensions.contains(clean) ? clean : '';
  }

  static String _extensionFromName(String name) {
    final dot = name.lastIndexOf('.');
    if (dot < 0 || dot == name.length - 1) return '';
    return _normalizeExtension(name.substring(dot + 1));
  }

  static String? _sniffFormat(Uint8List bytes) {
    // "%PDF"
    if (bytes.length >= 4 &&
        bytes[0] == 0x25 &&
        bytes[1] == 0x50 &&
        bytes[2] == 0x44 &&
        bytes[3] == 0x46) {
      return 'pdf';
    }
    // "PK\x03\x04" — zip-контейнер, внутри которого лежит docx
    if (bytes.length >= 4 &&
        bytes[0] == 0x50 &&
        bytes[1] == 0x4B &&
        bytes[2] == 0x03 &&
        bytes[3] == 0x04) {
      return 'docx';
    }
    // OLE2 (D0 CF 11 E0) — старый формат Word .doc
    if (bytes.length >= 4 &&
        bytes[0] == 0xD0 &&
        bytes[1] == 0xCF &&
        bytes[2] == 0x11 &&
        bytes[3] == 0xE0) {
      throw ImportException(
        'Это старый формат Word (.doc). Открой файл и сохрани как .docx или PDF.',
      );
    }
    // "{\rtf"
    if (bytes.length >= 5 &&
        bytes[0] == 0x7B &&
        bytes[1] == 0x5C &&
        bytes[2] == 0x72 &&
        bytes[3] == 0x74 &&
        bytes[4] == 0x66) {
      throw ImportException(
        'Это RTF. Сохрани документ как .docx или PDF и попробуй снова.',
      );
    }
    // Ни PDF, ни zip, и в начале нет нулевых байтов — значит, это текст.
    final head = bytes.length > 4096 ? bytes.sublist(0, 4096) : bytes;
    for (final b in head) {
      if (b == 0) return null;
    }
    return 'txt';
  }

  static String _titleFrom(String fileName) {
    final dot = fileName.lastIndexOf('.');
    final base = dot > 0 ? fileName.substring(0, dot) : fileName;
    final title = base.replaceAll(RegExp(r'[_\s]+'), ' ').trim();
    return title.isEmpty ? 'Импортированная тактика' : title;
  }

  static String _megabytes(int bytes) =>
      (bytes / (1024 * 1024)).toStringAsFixed(bytes < 10 * 1024 * 1024 ? 1 : 0);

  /// Разбивает сырой текст документа на пункты тактики.
  ///
  /// Чистит BOM, `\r\n`, множественные пробелы, маркеры списков и номера
  /// страниц, а «рваные» переносы строк из PDF склеивает обратно в один пункт.
  static List<String> splitSteps(String rawText) {
    final normalized = rawText
        .replaceAll('\uFEFF', '')
        .replaceAll('\r\n', '\n')
        .replaceAll('\r', '\n')
        .replaceAll('\t', ' ');

    final steps = <String>[];

    for (final rawLine in normalized.split('\n')) {
      var line = rawLine.replaceAll(RegExp(r'\s+'), ' ').trim();
      if (line.isEmpty) continue;

      // Маркеры списка: "-", "•", "1.", "2)" и т.п.
      line = line.replaceFirst(RegExp(r'^(?:[-–—•·*]+|\d{1,2}[.)])\s+'), '').trim();
      if (line.isEmpty) continue;

      if (_isPageNoise(line)) continue;

      // Склейка переноса строки внутри одного пункта (частая беда PDF).
      if (steps.isNotEmpty && _continuesPrevious(steps.last, line)) {
        steps[steps.length - 1] = '${steps.last} $line';
        continue;
      }

      steps.add(line);
    }

    return steps;
  }

  static bool _continuesPrevious(String previous, String line) {
    final previousEndsSentence = RegExp(r'[.!?:;»)]$').hasMatch(previous);
    if (previousEndsSentence) return false;

    // Новая строка начинается со строчной буквы/цифры — значит, это продолжение.
    return RegExp(r'^[а-яёa-z0-9(]').hasMatch(line);
  }

  static bool _isPageNoise(String line) {
    if (RegExp(r'^\d{1,3}$').hasMatch(line)) return true; // номер страницы
    if (RegExp(r'^(?:стр\.?|страница|page)\s*\d+', caseSensitive: false)
        .hasMatch(line)) {
      return true;
    }
    if (RegExp(r'^\d{1,3}\s*(?:/|из)\s*\d{1,3}$').hasMatch(line)) return true;
    return false;
  }
}
