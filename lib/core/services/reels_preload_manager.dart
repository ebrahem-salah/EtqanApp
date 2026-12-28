import 'dart:io';
import 'package:flutter/material.dart';
import 'package:video_player/video_player.dart';

/// مدير الكاشينج والتحميل المسبق لمقاطع ريلز القرآن (Preloading & Instant Playback)
class ReelsPreloadManager {
  ReelsPreloadManager._();
  static final ReelsPreloadManager instance = ReelsPreloadManager._();

  // خريطة الكاش للمشغلات الجاهزة للعمل فوراً
  final Map<String, VideoPlayerController> _controllerCache = {};

  // قائمة الروابط المرتبة
  List<String> _videoUrls = [];

  /// تهيئة قائمة الفيديوهات
  void setVideos(List<String> urls) {
    _videoUrls = urls;
  }

  /// الحصول على مشغل فيديو جاهز أو تهيئته فوراً عبر المسار
  Future<VideoPlayerController> getControllerForPath(String path) async {
    if (path.isEmpty) {
      throw Exception('Empty video path');
    }
    if (_controllerCache.containsKey(path) && _controllerCache[path]!.value.isInitialized) {
      return _controllerCache[path]!;
    }
    final controller = _createController(path);
    await controller.initialize();
    controller.setLooping(true);
    _controllerCache[path] = controller;
    return controller;
  }

  /// الحصول على مشغل فيديو جاهز أو تهيئته فوراً
  Future<VideoPlayerController> getControllerForIndex(int index) async {
    if (index < 0 || index >= _videoUrls.length) {
      throw Exception('Index out of range');
    }
    final path = _videoUrls[index];
    return getControllerForPath(path);
  }

  /// التحميل المسبق للفيديو التالي والسابق لضمان سرعة التمرير
  void preloadAdjacentReels(int currentIndex) {
    // تحميل الفيديو التالي مسبقاً في الخلفية
    if (currentIndex + 1 < _videoUrls.length) {
      _preloadIndex(currentIndex + 1);
    }

    // إبقاء الفيديو السابق في الكاش للرجوع الفوري
    if (currentIndex - 1 >= 0) {
      _preloadIndex(currentIndex - 1);
    }

    // تنظيف المشغلات البعيدة لتوفير الذاكرة RAM
    _cleanDistantControllers(currentIndex);
  }

  Future<void> _preloadIndex(int index) async {
    final path = _videoUrls[index];
    if (path.isEmpty || _controllerCache.containsKey(path)) return;

    try {
      final controller = _createController(path);
      await controller.initialize();
      controller.setLooping(true);
      // كتم الصوت مؤقتاً أثناء التحميل المسبق بالخلفية
      await controller.setVolume(0.0);
      _controllerCache[path] = controller;
      debugPrint('تم التحميل المسبق بنجاح للريل: $path');
    } catch (e) {
      debugPrint('فشل التحميل المسبق للريل $path: $e');
    }
  }

  VideoPlayerController _createController(String path) {
    if (path.startsWith('http://') || path.startsWith('https://')) {
      return VideoPlayerController.networkUrl(Uri.parse(path));
    } else if (File(path).existsSync() || path.startsWith('/') || path.contains('\\')) {
      return VideoPlayerController.file(File(path));
    } else {
      return VideoPlayerController.asset(path);
    }
  }

  /// تحرير الذاكرة من المشغلات البعيدة عن الموضع الحالي
  void _cleanDistantControllers(int currentIndex) {
    final keepIndices = {currentIndex - 1, currentIndex, currentIndex + 1};
    final keepUrls = keepIndices
        .where((i) => i >= 0 && i < _videoUrls.length && _videoUrls[i].isNotEmpty)
        .map((i) => _videoUrls[i])
        .toSet();

    final urlsToRemove = _controllerCache.keys.where((url) => !keepUrls.contains(url)).toList();

    for (final url in urlsToRemove) {
      final ctrl = _controllerCache.remove(url);
      if (ctrl == null) continue;
      try {
        if (ctrl.value.isInitialized && ctrl.value.isPlaying) {
          ctrl.pause();
        }
      } catch (_) {}
      try {
        ctrl.dispose();
      } catch (_) {}
      debugPrint('تم تحرير كاش الفيديو البعيد لتوفير الذاكرة: $url');
    }
  }

  /// إيقاف تشغيل كافة الفيديوهات المحملة في الكاش لمنع استمرار الصوت بالخلفية
  void pauseAll() {
    for (final controller in _controllerCache.values.toList()) {
      try {
        if (!controller.value.isInitialized) continue;
        controller.setVolume(0.0);
        if (controller.value.isPlaying) {
          controller.pause();
        }
      } catch (_) {}
    }
  }

  /// استئناف تشغيل فيديو محدد فقط إذا كان عنصر فيديو فعلاً
  void resumeIndex(int index) {
    pauseAll();
    if (index >= 0 && index < _videoUrls.length) {
      final path = _videoUrls[index];
      final ctrl = _controllerCache[path];
      if (path.isNotEmpty && ctrl != null) {
        try {
          if (ctrl.value.isInitialized) {
            ctrl.setVolume(1.0);
            ctrl.play();
          }
        } catch (_) {}
      }
    }
  }

  /// إيقاف وتفريغ كافة الفيديوهات عند مغادرة شاشة الريلز
  void disposeAll() {
    final controllers = _controllerCache.values.toList();
    _controllerCache.clear();
    for (final controller in controllers) {
      try {
        if (controller.value.isInitialized && controller.value.isPlaying) {
          controller.pause();
        }
      } catch (_) {}
      try {
        controller.dispose();
      } catch (_) {}
    }
  }
}
