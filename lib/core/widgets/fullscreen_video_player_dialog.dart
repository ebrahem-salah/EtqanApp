import 'dart:io';
import 'package:flutter/material.dart';
import 'package:video_player/video_player.dart';
import 'package:youtube_player_flutter/youtube_player_flutter.dart';
import '../services/user_videos_service.dart';

/// مشغّل فيديو حقيقي بملء الشاشة (يدعم مقاطع MP4 من السيرفر ومقاطع YouTube)
class FullscreenVideoPlayerDialog extends StatefulWidget {
  final String videoUrl;
  final String caption;
  final bool isLiveTv;

  const FullscreenVideoPlayerDialog({
    super.key,
    required this.videoUrl,
    this.caption = '',
    this.isLiveTv = false,
  });

  static Future<void> show(
    BuildContext context, {
    required String videoUrl,
    String caption = '',
    bool isLiveTv = false,
  }) async {
    final trimmed = videoUrl.trim();
    if (trimmed.isEmpty) return;
    await showDialog<void>(
      context: context,
      useSafeArea: false,
      builder: (_) => FullscreenVideoPlayerDialog(
        videoUrl: trimmed,
        caption: caption,
        isLiveTv: isLiveTv,
      ),
    );
  }

  @override
  State<FullscreenVideoPlayerDialog> createState() => _FullscreenVideoPlayerDialogState();
}

class _FullscreenVideoPlayerDialogState extends State<FullscreenVideoPlayerDialog> {
  VideoPlayerController? _videoController;
  YoutubePlayerController? _ytController;
  bool _hasError = false;
  bool _showControls = true;

  @override
  void initState() {
    super.initState();
    _initPlayer();
  }

  Future<void> _initPlayer() async {
    final ytId = UserVideosService.instance.extractYouTubeId(widget.videoUrl);
    if (ytId != null && ytId.isNotEmpty) {
      _ytController = YoutubePlayerController(
        initialVideoId: ytId,
        flags: YoutubePlayerFlags(
          autoPlay: true,
          mute: false,
          isLive: widget.isLiveTv,
          loop: !widget.isLiveTv,
        ),
      );
      if (mounted) setState(() {});
      return;
    }

    try {
      final uri = Uri.tryParse(widget.videoUrl);
      final ctrl = (uri != null && (uri.scheme == 'http' || uri.scheme == 'https'))
          ? VideoPlayerController.networkUrl(uri)
          : VideoPlayerController.file(File(widget.videoUrl));
      _videoController = ctrl;
      ctrl.addListener(_onTick);
      await ctrl.initialize();
      await ctrl.setLooping(true);
      await ctrl.setVolume(1.0);
      await ctrl.play();
      if (mounted) setState(() {});
    } catch (_) {
      if (mounted) setState(() => _hasError = true);
    }
  }

  void _onTick() {
    if (mounted) setState(() {});
  }

  @override
  void dispose() {
    try {
      _videoController?.removeListener(_onTick);
      _videoController?.dispose();
    } catch (_) {}
    try {
      _ytController?.dispose();
    } catch (_) {}
    super.dispose();
  }

  String _fmt(Duration d) {
    final totalSecs = d.inSeconds.clamp(0, 359999);
    final mins = (totalSecs ~/ 60).toString().padLeft(2, '0');
    final secs = (totalSecs % 60).toString().padLeft(2, '0');
    return '$mins:$secs';
  }

  @override
  Widget build(BuildContext context) {
    if (_ytController != null) {
      return Scaffold(
        backgroundColor: Colors.black,
        body: Stack(
          children: [
            Center(
              child: YoutubePlayer(
                controller: _ytController!,
                showVideoProgressIndicator: !widget.isLiveTv,
                progressIndicatorColor: const Color(0xFF00875A),
              ),
            ),
            SafeArea(
              child: Align(
                alignment: Alignment.topLeft,
                child: Padding(
                  padding: const EdgeInsets.all(14),
                  child: GestureDetector(
                    onTap: () => Navigator.pop(context),
                    child: Container(
                      padding: const EdgeInsets.all(9),
                      decoration: const BoxDecoration(
                        color: Colors.black54,
                        shape: BoxShape.circle,
                      ),
                      child: const Icon(Icons.close_rounded, color: Colors.white, size: 24),
                    ),
                  ),
                ),
              ),
            ),
          ],
        ),
      );
    }

    final ctrl = _videoController;
    final initialized = ctrl != null && ctrl.value.isInitialized;
    final isPlaying = initialized && ctrl.value.isPlaying;
    final pos = initialized ? ctrl.value.position : Duration.zero;
    final dur = initialized ? ctrl.value.duration : Duration.zero;

    return Scaffold(
      backgroundColor: Colors.black,
      body: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: () => setState(() => _showControls = !_showControls),
        child: Stack(
          fit: StackFit.expand,
          children: [
            if (_hasError)
              const Center(
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Icon(Icons.error_outline_rounded, color: Colors.white54, size: 48),
                    SizedBox(height: 10),
                    Text(
                      'تعذر تشغيل الفيديو بملء الشاشة',
                      style: TextStyle(color: Colors.white70, fontFamily: 'Dubai', fontSize: 15),
                    ),
                  ],
                ),
              )
            else if (!initialized)
              const Center(
                child: CircularProgressIndicator(color: Color(0xFF00875A)),
              )
            else
              Center(
                child: AspectRatio(
                  aspectRatio: ctrl.value.aspectRatio > 0 ? ctrl.value.aspectRatio : 9 / 16,
                  child: VideoPlayer(ctrl),
                ),
              ),

            SafeArea(
              child: Align(
                alignment: Alignment.topLeft,
                child: Padding(
                  padding: const EdgeInsets.all(14),
                  child: GestureDetector(
                    onTap: () => Navigator.pop(context),
                    child: Container(
                      padding: const EdgeInsets.all(9),
                      decoration: const BoxDecoration(
                        color: Colors.black54,
                        shape: BoxShape.circle,
                      ),
                      child: const Icon(Icons.close_rounded, color: Colors.white, size: 24),
                    ),
                  ),
                ),
              ),
            ),

            if (initialized && (_showControls || !isPlaying))
              Center(
                child: GestureDetector(
                  onTap: () {
                    if (isPlaying) {
                      ctrl.pause();
                    } else {
                      ctrl.play();
                    }
                    setState(() {});
                  },
                  child: Container(
                    width: 66,
                    height: 66,
                    decoration: BoxDecoration(
                      shape: BoxShape.circle,
                      color: Colors.black54,
                      border: Border.all(color: Colors.white, width: 2),
                    ),
                    child: Center(
                      child: Icon(
                        isPlaying ? Icons.pause_rounded : Icons.play_arrow_rounded,
                        color: Colors.white,
                        size: 36,
                      ),
                    ),
                  ),
                ),
              ),

            if (initialized && _showControls)
              Positioned(
                bottom: MediaQuery.of(context).padding.bottom + 20,
                left: 18,
                right: 18,
                child: Container(
                  padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
                  decoration: BoxDecoration(
                    color: Colors.black.withValues(alpha: 0.55),
                    borderRadius: BorderRadius.circular(14),
                  ),
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      if (widget.caption.trim().isNotEmpty) ...[
                        Text(
                          widget.caption.trim(),
                          maxLines: 2,
                          overflow: TextOverflow.ellipsis,
                          textAlign: TextAlign.right,
                          style: const TextStyle(
                            color: Colors.white,
                            fontFamily: 'Dubai',
                            fontSize: 13,
                            fontWeight: FontWeight.bold,
                          ),
                        ),
                        const SizedBox(height: 6),
                      ],
                      Row(
                        children: [
                          Text(
                            _fmt(pos),
                            style: const TextStyle(color: Colors.white, fontSize: 12, fontWeight: FontWeight.bold),
                          ),
                          const SizedBox(width: 10),
                          Expanded(
                            child: VideoProgressIndicator(
                              ctrl,
                              allowScrubbing: true,
                              padding: const EdgeInsets.symmetric(vertical: 6),
                              colors: const VideoProgressColors(
                                playedColor: Color(0xFF00875A),
                                bufferedColor: Colors.white38,
                                backgroundColor: Colors.white24,
                              ),
                            ),
                          ),
                          const SizedBox(width: 10),
                          Text(
                            _fmt(dur),
                            style: const TextStyle(color: Colors.white, fontSize: 12, fontWeight: FontWeight.bold),
                          ),
                        ],
                      ),
                    ],
                  ),
                ),
              ),
          ],
        ),
      ),
    );
  }
}
