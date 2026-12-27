import 'package:flutter/material.dart';
import 'package:url_launcher/url_launcher.dart';

class VideoScreen extends StatelessWidget {
  final String url;
  final String title;
  const VideoScreen({super.key, required this.url, required this.title});

  @override
  Widget build(BuildContext context) => Scaffold(
        appBar: AppBar(
          title: Text(title, style: const TextStyle(fontSize: 14)),
        ),
        body: Center(
          child: ElevatedButton.icon(
            icon: const Icon(Icons.play_circle),
            label: const Text('Открыть видео в YouTube'),
            onPressed: () => launchUrl(Uri.parse(url),
                mode: LaunchMode.externalApplication),
          ),
        ),
      );
}
