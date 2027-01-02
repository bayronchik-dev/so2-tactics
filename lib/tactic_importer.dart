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

    final ext = _extensionOf(picked.extension ?? picked.name);

    if (!supportedExtensions.contains(ext)) {
      throw ImportException(
        'Формат «${ext.isEmpty ? '?' : ext}» не поддерживается. Нужен TXT, PDF или DOCX.',
      );
    }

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

  static String _extensionOf(String name) {
    final dot = name.lastIndexOf('.');
    if (dot < 0 || dot == name.length - 1) return '';
    return name.substring(dot + 1).toLowerCase();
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
