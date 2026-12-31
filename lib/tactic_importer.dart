import 'dart:io';
import 'package:file_picker/file_picker.dart';
import 'package:syncfusion_flutter_pdf/pdf.dart';
import 'package:docx_to_text/docx_to_text.dart';

class ImportedDoc {
  final String title;
  final List<String> steps;

  const ImportedDoc({required this.title, required this.steps});
}

class TacticImporter {
  static Future<ImportedDoc?> pickAndParse() async {
    final result = await FilePicker.platform.pickFiles(
      type: FileType.custom,
      allowedExtensions: ['txt', 'pdf', 'docx'],
    );

    if (result == null || result.files.single.path == null) return null;

    final file = File(result.files.single.path!);
    final ext = result.files.single.extension?.toLowerCase();
    final rawName = result.files.single.name;
    final title = rawName.replaceAll(RegExp(r'\.[^\.]+$'), '');

    String text = '';
    if (ext == 'txt') {
      text = await file.readAsString();
    } else if (ext == 'pdf') {
      final bytes = await file.readAsBytes();
      final doc = PdfDocument(inputBytes: bytes);
      text = PdfTextExtractor(doc).extractText();
      doc.dispose();
    } else if (ext == 'docx') {
      final bytes = await file.readAsBytes();
      text = docxToText(bytes);
    }

    // Разбиваем считанный текст на пункты (по строкам)
    final lines = text
        .split(RegExp(r'\r?\n'))
        .map((e) => e.trim())
        .where((e) => e.isNotEmpty)
        .toList();

    if (lines.isEmpty) return null;

    return ImportedDoc(title: title, steps: lines);
  }
}
