import 'dart:convert';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart' show rootBundle;
import 'package:shared_preferences/shared_preferences.dart';
import 'video_screen.dart';
import 'tactic_importer.dart';

// ---------- МОДЕЛИ ----------
enum Mode { mm, allies }
enum Side { t, ct }

// Мягкие парсеры: битое или «чужое» поле не должно ронять всё приложение.
String _asString(Object? v) => v is String ? v : (v?.toString() ?? '');

List<String> _asStringList(Object? v) => v is List
    ? [for (final e in v) if (e != null) e.toString()]
    : const [];

class GameMap {
  final String id, name;
  final List<String> modes;
  const GameMap(this.id, this.name, this.modes);

  factory GameMap.fromJson(Map<String, dynamic> j) {
    final modes = _asStringList(j['modes']);
    return GameMap(
      _asString(j['id']),
      _asString(j['name']),
      modes.isEmpty ? const ['mm', 'allies'] : modes,
    );
  }
}

class Category {
  final String id, label;
  const Category(this.id, this.label);
}

class Tactic {
  final String mapId, category, title, buy;
  final Mode mode;
  final Side side;
  final List<String> steps;
  final List<String> images;
  final String? videoUrl;
  final bool isCustom;

  const Tactic({
    required this.mapId,
    required this.mode,
    required this.side,
    required this.category,
    required this.title,
    required this.buy,
    required this.steps,
    required this.images,
    this.videoUrl,
    this.isCustom = false,
  });

  factory Tactic.fromJson(Map<String, dynamic> j, {bool custom = false}) {
    final video = _asString(j['videoUrl']).trim();
    final title = _asString(j['title']).trim();
    return Tactic(
      mapId: _asString(j['mapId']),
      mode: j['mode'] == 'allies' ? Mode.allies : Mode.mm,
      side: _asString(j['side']).toUpperCase() == 'CT' ? Side.ct : Side.t,
      category: _asString(j['category']),
      title: title.isEmpty ? 'Без названия' : title,
      buy: _asString(j['buy']),
      steps: _asStringList(j['steps']),
      images: _asStringList(j['images']),
      videoUrl: video.isEmpty ? null : video,
      isCustom: custom,
    );
  }

  Map<String, dynamic> toJson() => {
    'mapId': mapId,
    'mode': mode == Mode.allies ? 'allies' : 'mm',
    'side': side == Side.ct ? 'CT' : 'T',
    'category': category,
    'title': title,
    'buy': buy,
    'steps': steps,
    'images': images,
    'videoUrl': videoUrl,
  };
}

const categories = [
  Category('raskid', 'Раскид'),
  Category('pistol', 'Пистолетка'),
  Category('eco', 'Эко'),
  Category('force', 'Форс'),
  Category('buy2000', 'Бай до 2к'),
  Category('full', 'Фулл-бай'),
];

// ---------- БАЗА ----------
class Db {
  static List<GameMap> maps = [];
  static List<Tactic> tactics = [];
  static String? error;
  static const _prefsKey = 'custom_tactics_v1';

  static Future<void> load() async {
    error = null;
    maps = [];
    final loaded = <Tactic>[];

    try {
      final raw = await rootBundle.loadString('assets/tactics.json');
      final j = jsonDecode(raw) as Map<String, dynamic>;

      final mapsJson = j['maps'];
      if (mapsJson is List) {
        for (final m in mapsJson) {
          if (m is Map<String, dynamic>) maps.add(GameMap.fromJson(m));
        }
      }

      final tacticsJson = j['tactics'];
      if (tacticsJson is List) {
        for (final t in tacticsJson) {
          if (t is! Map<String, dynamic>) continue;
          try {
            loaded.add(Tactic.fromJson(t));
          } catch (_) {
            // одна битая запись в tactics.json не должна убивать весь список
          }
        }
      }
    } catch (e) {
      error = e.toString();
    }

    loaded.addAll(await _loadCustom());
    tactics = loaded;
  }

  static Future<List<Tactic>> _loadCustom() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final saved = prefs.getStringList(_prefsKey) ?? const [];
      final out = <Tactic>[];
      for (final s in saved) {
        try {
          final j = jsonDecode(s);
          if (j is Map<String, dynamic>) {
            out.add(Tactic.fromJson(j, custom: true));
          }
        } catch (_) {
          // битую сохранённую тактику пропускаем, остальные остаются
        }
      }
      return out;
    } catch (_) {
      return [];
    }
  }

  /// Возвращает `true`, если тактика не только добавлена, но и сохранена.
  static Future<bool> addCustom(Tactic t) async {
    tactics = [...tactics, t];
    return _saveCustom();
  }

  /// Возвращает `true`, если изменение действительно записалось.
  static Future<bool> removeCustom(Tactic t) async {
    if (!t.isCustom) return false;
    tactics = [
      for (final e in tactics)
        if (!identical(e, t)) e
    ];
    return _saveCustom();
  }

  static Future<bool> _saveCustom() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final customJson = [
        for (final t in tactics)
          if (t.isCustom) jsonEncode(t.toJson())
      ];
      await prefs.setStringList(_prefsKey, customJson);
      return true;
    } catch (e) {
      error = 'Не удалось сохранить тактику: $e';
      return false;
    }
  }
}

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  await Db.load();
  runApp(const App());
}

// ---------- ПРИЛОЖЕНИЕ ----------
class App extends StatelessWidget {
  const App({super.key});
  @override
  Widget build(BuildContext context) => MaterialApp(
    title: 'SO2 Tactics',
    debugShowCheckedModeBanner: false,
    theme: ThemeData.dark(useMaterial3: true).copyWith(
      scaffoldBackgroundColor: const Color(0xFF0E0F13),
      colorScheme: const ColorScheme.dark(primary: Color(0xFFFF9800)),
    ),
    home: const HomeScreen(),
  );
}

String modeLabel(Mode m) => m == Mode.mm ? 'Соревновательный' : 'Союзники';

class HomeScreen extends StatelessWidget {
  const HomeScreen({super.key});
  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(title: const Text('SO2 Tactics')),
    body: Padding(
      padding: const EdgeInsets.all(16),
      child: Column(children: [
        if (Db.error != null)
          Padding(
            padding: const EdgeInsets.only(bottom: 12),
            child: Text(
              'Ошибка данных: ${Db.error}',
              style: const TextStyle(color: Colors.redAccent),
            ),
          ),
        for (final m in Mode.values)
          Expanded(
            child: Card(
              child: InkWell(
                onTap: () => Navigator.push(context,
                    MaterialPageRoute(builder: (_) => MapsScreen(mode: m))),
                child: Center(
                  child: Text(modeLabel(m).toUpperCase(),
                      style: const TextStyle(
                          fontSize: 24, fontWeight: FontWeight.bold)),
                ),
              ),
            ),
          ),
      ]),
    ),
  );
}

class MapsScreen extends StatelessWidget {
  final Mode mode;
  const MapsScreen({super.key, required this.mode});
  @override
  Widget build(BuildContext context) {
    final key = mode == Mode.mm ? 'mm' : 'allies';
    final list = Db.maps.where((m) => m.modes.contains(key)).toList();
    return Scaffold(
      appBar: AppBar(title: Text(modeLabel(mode))),
      body: list.isEmpty
          ? Center(
              child: Padding(
                padding: const EdgeInsets.all(24),
                child: Text(
                  Db.error != null
                      ? 'Не удалось загрузить список карт.\n${Db.error}'
                      : 'Для этого режима пока нет карт',
                  textAlign: TextAlign.center,
                  style: TextStyle(
                    color: Db.error != null ? Colors.redAccent : null,
                  ),
                ),
              ),
            )
          : GridView.count(
              crossAxisCount: 2,
              padding: const EdgeInsets.all(12),
              mainAxisSpacing: 12,
              crossAxisSpacing: 12,
              children: [
                for (final m in list)
                  Card(
                    child: InkWell(
                      onTap: () => Navigator.push(
                        context,
                        MaterialPageRoute(
                            builder: (_) => MapScreen(map: m, mode: mode)),
                      ),
                      child: Center(
                          child:
                              Text(m.name, style: const TextStyle(fontSize: 20))),
                    ),
                  ),
              ],
            ),
    );
  }
}

class MapScreen extends StatefulWidget {
  final GameMap map;
  final Mode mode;
  const MapScreen({super.key, required this.map, required this.mode});
  @override
  State<MapScreen> createState() => _MapScreenState();
}

class _MapScreenState extends State<MapScreen> {
  Side side = Side.t;

  Future<void> _handleImport(String categoryId) async {
    try {
      final parsed = await TacticImporter.pickAndParse();
      if (parsed == null || !mounted) return;

      // Даём поправить название — из имени файла оно часто некрасивое.
      final doc = await _confirmImport(parsed);
      if (doc == null || !mounted) return;

      final newTactic = Tactic(
        mapId: widget.map.id,
        mode: widget.mode,
        side: side,
        category: categoryId,
        title: doc.title,
        buy: '',
        steps: doc.steps,
        images: const [],
        isCustom: true,
      );

      final saved = await Db.addCustom(newTactic);
      if (!mounted) return;
      setState(() {});
      if (saved) {
        _showMessage(
          'Тактика «${newTactic.title}» добавлена (${doc.steps.length} п.)',
        );
      } else {
        _showError(
          'Тактика добавлена, но не сохранилась — после перезапуска пропадёт.',
        );
      }
    } on ImportException catch (e) {
      _showError(e.message);
    } catch (e) {
      _showError('Не удалось прочитать файл: $e');
    }
  }

  Future<ImportedDoc?> _confirmImport(ImportedDoc doc) async {
    final controller = TextEditingController(text: doc.title);
    try {
      final ok = await showDialog<bool>(
        context: context,
        builder: (ctx) => AlertDialog(
          title: const Text('Проверьте тактику'),
          content: SizedBox(
            width: double.maxFinite,
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                TextField(
                  controller: controller,
                  autofocus: true,
                  decoration: const InputDecoration(
                    labelText: 'Название тактики',
                  ),
                ),
                const SizedBox(height: 12),
                Text('Пунктов: ${doc.steps.length}'),
                const SizedBox(height: 8),
                ConstrainedBox(
                  constraints: const BoxConstraints(maxHeight: 140),
                  child: SingleChildScrollView(
                    child: Text(
                      doc.steps.take(8).map((s) => '• $s').join('\n'),
                      style: const TextStyle(fontSize: 12, color: Colors.white70),
                    ),
                  ),
                ),
              ],
            ),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(ctx, false),
              child: const Text('Отмена'),
            ),
            FilledButton(
              onPressed: () => Navigator.pop(ctx, true),
              child: const Text('Добавить'),
            ),
          ],
        ),
      );

      if (ok != true) return null;
      final title = controller.text.trim();
      return doc.copyWith(title: title.isEmpty ? doc.title : title);
    } finally {
      controller.dispose();
    }
  }

  void _showMessage(String text) {
    if (!mounted) return;
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(SnackBar(content: Text(text)));
  }

  void _showError(String text) {
    if (!mounted) return;
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(
        SnackBar(
          content: Text(text),
          backgroundColor: Colors.redAccent.shade700,
        ),
      );
  }

  Future<void> _handleDelete(Tactic t) async {
    final saved = await Db.removeCustom(t);
    if (!mounted) return;
    setState(() {});
    if (saved) {
      _showMessage('Тактика «${t.title}» удалена');
    } else {
      _showError('Удалено из списка, но не сохранилось в памяти устройства.');
    }
  }

  @override
  Widget build(BuildContext context) => DefaultTabController(
    length: categories.length,
    child: Scaffold(
      appBar: AppBar(
        title: Text('${widget.map.name} · ${modeLabel(widget.mode)}'),
        bottom: TabBar(
          isScrollable: true,
          tabs: [for (final c in categories) Tab(text: c.label)],
        ),
      ),
      body: Column(children: [
        Padding(
          padding: const EdgeInsets.all(12),
          child: SegmentedButton<Side>(
            segments: const [
              ButtonSegment(value: Side.t, label: Text('Атака T')),
              ButtonSegment(value: Side.ct, label: Text('Защита CT')),
            ],
            selected: {side},
            onSelectionChanged: (s) => setState(() => side = s.first),
          ),
        ),
        Expanded(
          child: TabBarView(children: [
            for (final c in categories)
              TacticList(
                items: Db.tactics
                    .where((t) =>
                        t.mapId == widget.map.id &&
                        t.mode == widget.mode &&
                        t.side == side &&
                        t.category == c.id)
                    .toList(),
                onImport: () => _handleImport(c.id),
                onDelete: _handleDelete,
              ),
          ]),
        ),
      ]),
    ),
  );
}

class TacticList extends StatelessWidget {
  final List<Tactic> items;
  final VoidCallback onImport;
  final void Function(Tactic) onDelete;

  const TacticList({
    super.key,
    required this.items,
    required this.onImport,
    required this.onDelete,
  });

  @override
  Widget build(BuildContext context) {
    if (items.isEmpty) {
      return Center(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const Text('Пока пусто'),
            const SizedBox(height: 12),
            ElevatedButton.icon(
              icon: const Icon(Icons.upload_file),
              label: const Text('Импорт (TXT, PDF, DOCX)'),
              onPressed: onImport,
            ),
          ],
        ),
      );
    }
    return ListView(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 4),
      children: [
        for (final t in items)
          TacticCard(
            t: t,
            onImport: onImport,
            onDelete: t.isCustom ? () => onDelete(t) : null,
          ),
      ],
    );
  }
}

class TacticCard extends StatelessWidget {
  final Tactic t;
  final VoidCallback onImport;
  final VoidCallback? onDelete;

  const TacticCard({
    super.key,
    required this.t,
    required this.onImport,
    this.onDelete,
  });

  @override
  Widget build(BuildContext context) => Card(
    child: ExpansionTile(
      title: Text(t.title),
      subtitle: t.buy.isNotEmpty ? Text('Закуп: ${t.buy}') : null,
      childrenPadding: const EdgeInsets.all(16),
      expandedCrossAxisAlignment: CrossAxisAlignment.start,
      children: [
        for (var i = 0; i < t.steps.length; i++)
          Padding(
            padding: const EdgeInsets.only(bottom: 6),
            child: Text('${i + 1}. ${t.steps[i]}'),
          ),
        for (final img in t.images)
          Padding(
            padding: const EdgeInsets.only(top: 8),
            child: GestureDetector(
              onTap: () => Navigator.push(
                context,
                MaterialPageRoute(
                  builder: (_) => ImageViewer(path: 'assets/images/$img'),
                ),
              ),
              child: Image.asset(
                'assets/images/$img',
                errorBuilder: (_, __, ___) => Text('Нет файла: assets/images/$img'),
              ),
            ),
          ),
        const SizedBox(height: 8),
        Wrap(
          spacing: 8,
          runSpacing: 8,
          children: [
            if (t.videoUrl != null)
              TextButton.icon(
                icon: const Icon(Icons.play_circle),
                label: const Text('Смотреть момент'),
                onPressed: () => Navigator.push(
                  context,
                  MaterialPageRoute(
                    builder: (_) => VideoScreen(url: t.videoUrl!, title: t.title),
                  ),
                ),
              ),
            OutlinedButton.icon(
              icon: const Icon(Icons.upload_file),
              label: const Text('Импорт'),
              onPressed: onImport,
            ),
            if (onDelete != null)
              TextButton.icon(
                icon: const Icon(Icons.delete_outline, color: Colors.redAccent),
                label: const Text(
                  'Удалить',
                  style: TextStyle(color: Colors.redAccent),
                ),
                onPressed: onDelete,
              ),
          ],
        ),
      ],
    ),
  );
}

class ImageViewer extends StatelessWidget {
  final String path;
  const ImageViewer({super.key, required this.path});

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(),
    body: Center(
      child: InteractiveViewer(maxScale: 5, child: Image.asset(path)),
    ),
  );
}
