import 'package:flutter/material.dart';
import 'package:url_launcher/url_launcher.dart';

void main() => runApp(const App());

// ---------- МОДЕЛИ ----------
enum Mode { mm, allies }
enum Side { t, ct }

class GameMap {
  final String id, name;
  const GameMap(this.id, this.name);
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
  final List<String> images; // пути к assets
  final String? videoUrl;
  const Tactic({
    required this.mapId,
    required this.mode,
    required this.side,
    required this.category,
    required this.title,
    required this.buy,
    required this.steps,
    this.images = const [],
    this.videoUrl,
  });
}

// ---------- ДАННЫЕ (список карт сверь с игрой!) ----------
const maps = [
  GameMap('sandstone', 'Sandstone'),
  GameMap('rust', 'Rust'),
  GameMap('province', 'Province'),
  GameMap('dune', 'Dune'),
  GameMap('sakura', 'Sakura'),
  GameMap('zone9', 'Zone 9'),
  GameMap('breeze', 'Breeze'),
];

const categories = [
  Category('raskid', 'Раскид'),
  Category('pistol', 'Пистолетка'),
  Category('eco', 'Эко'),
  Category('force', 'Форс'),
  Category('buy2000', 'Бай до 2к'),
  Category('full', 'Фулл-бай'),
];

// Тестовая заглушка, не реальная тактика. Замени своими наработками.
const tactics = [
  Tactic(
    mapId: 'sandstone',
    mode: Mode.mm,
    side: Side.t,
    category: 'force',
    title: 'ПРИМЕР: быстрый B',
    buy: 'Заполни закуп',
    steps: ['Шаг 1', 'Шаг 2', 'Шаг 3'],
  ),
];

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
            for (final m in Mode.values)
              Expanded(
                child: Card(
                  child: InkWell(
                    onTap: () => Navigator.push(context,
                        MaterialPageRoute(builder: (_) => MapsScreen(mode: m))),
                    child: Center(
                      child: Text(modeLabel(m).toUpperCase(),
                          style: const TextStyle(
                              fontSize: 26, fontWeight: FontWeight.bold)),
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
  Widget build(BuildContext context) => Scaffold(
        appBar: AppBar(title: Text(modeLabel(mode))),
        body: GridView.count(
          crossAxisCount: 2,
          padding: const EdgeInsets.all(12),
          mainAxisSpacing: 12,
          crossAxisSpacing: 12,
          children: [
            for (final m in maps)
              Card(
                child: InkWell(
                  onTap: () => Navigator.push(
                      context,
                      MaterialPageRoute(
                          builder: (_) => MapScreen(map: m, mode: mode))),
                  child: Center(
                      child: Text(m.name, style: const TextStyle(fontSize: 20))),
                ),
              ),
          ],
        ),
      );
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
                    items: tactics
                        .where((t) =>
                            t.mapId == widget.map.id &&
                            t.mode == widget.mode &&
                            t.side == side &&
                            t.category == c.id)
                        .toList(),
                  ),
              ]),
            ),
          ]),
        ),
      );
}

class TacticList extends StatelessWidget {
  final List<Tactic> items;
  const TacticList({super.key, required this.items});
  @override
  Widget build(BuildContext context) {
    if (items.isEmpty) {
      return const Center(child: Text('Пока пусто'));
    }
    return ListView(
      padding: const EdgeInsets.symmetric(horizontal: 12),
      children: [for (final t in items) TacticCard(t: t)],
    );
  }
}

class TacticCard extends StatelessWidget {
  final Tactic t;
  const TacticCard({super.key, required this.t});
  @override
  Widget build(BuildContext context) => Card(
        child: ExpansionTile(
          title: Text(t.title),
          subtitle: Text('Закуп: ${t.buy}'),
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
                child: Image.asset(img),
              ),
            if (t.videoUrl != null)
              TextButton.icon(
                icon: const Icon(Icons.play_circle),
                label: const Text('Смотреть момент'),
                onPressed: () => launchUrl(Uri.parse(t.videoUrl!),
                    mode: LaunchMode.externalApplication),
              ),
          ],
        ),
      );
}
