import 'package:flutter/material.dart';
import 'package:url_launcher/url_launcher.dart';
import 'package:webview_flutter/webview_flutter.dart';

// Превращает ссылку youtube.com/watch?v=ID&t=754 в embed-ссылку.
// Таймкод указывается в секундах (t=754 означает 12:34).
String toEmbedUrl(String url) {
  final idMatch =
      RegExp(r'(?:v=|youtu\.be/|embed/)([A-Za-z0-9_-]{11})').firstMatch(url);
  final id = idMatch?.group(1) ?? '';
  final startMatch = RegExp(r'[?&]t=(\d+)').firstMatch(url);
  final start = startMatch?.group(1) ?? '0';
  return 'https://www.youtube.com/embed/$id?start=$start&playsinline=1&rel=0';
}

class VideoScreen extends StatefulWidget {
  final String url;
  final String title;
  const VideoScreen({super.key, required this.url, required this.title});

  @override
  State<VideoScreen> createState() => _VideoScreenState();
}

class _VideoScreenState extends State<VideoScreen> {
  late final WebViewController _controller;
  bool _loading = true;

  @override
  void initState() {
    super.initState();
    _controller = WebViewController()
      ..setJavaScriptMode(JavaScriptMode.unrestricted)
      ..setBackgroundColor(Colors.black)
      ..setNavigationDelegate(NavigationDelegate(
        onPageFinished: (_) {
          if (mounted) setState(() => _loading = false);
        },
      ))
      ..loadRequest(Uri.parse(toEmbedUrl(widget.url)));
  }

  @override
  Widget build(BuildContext context) => Scaffold(
        appBar: AppBar(
          title: Text(widget.title, style: const TextStyle(fontSize: 14)),
          actions: [
            IconButton(
              icon: const Icon(Icons.open_in_new),
              tooltip: 'Открыть в YouTube',
              onPressed: () => launchUrl(Uri.parse(widget.url),
                  mode: LaunchMode.externalApplication),
            ),
          ],
        ),
        body: Stack(children: [
          WebViewWidget(controller: _controller),
          if (_loading) const Center(child: CircularProgressIndicator()),
        ]),
      );
}
