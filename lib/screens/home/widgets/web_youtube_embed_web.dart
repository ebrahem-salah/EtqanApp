// ignore_for_file: avoid_web_libraries_in_flutter, deprecated_member_use
import 'dart:html' as html;
import 'dart:ui_web' as ui_web;
import 'package:flutter/material.dart';

class WebYouTubeEmbed extends StatefulWidget {
  final String videoId;

  const WebYouTubeEmbed({super.key, required this.videoId});

  @override
  State<WebYouTubeEmbed> createState() => _WebYouTubeEmbedState();
}

class _WebYouTubeEmbedState extends State<WebYouTubeEmbed> {
  late final String _viewType;

  @override
  void initState() {
    super.initState();
    _viewType = 'etqan-yt-embed-${widget.videoId}';
    ui_web.platformViewRegistry.registerViewFactory(_viewType, (int viewId) {
      final iframe = html.IFrameElement()
        ..src = 'https://www.youtube.com/embed/${widget.videoId}?autoplay=1&rel=0&modestbranding=1&playsinline=1'
        ..style.border = 'none'
        ..style.width = '100%'
        ..style.height = '100%'
        ..allow = 'accelerometer; autoplay; clipboard-write; encrypted-media; gyroscope; picture-in-picture; fullscreen'
        ..allowFullscreen = true;
      return iframe;
    });
  }

  @override
  Widget build(BuildContext context) {
    return SizedBox.expand(
      child: HtmlElementView(viewType: _viewType),
    );
  }
}
