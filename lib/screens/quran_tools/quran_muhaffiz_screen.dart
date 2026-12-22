import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'package:audioplayers/audioplayers.dart';
import 'package:dio/dio.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:path_provider/path_provider.dart';
import 'package:provider/provider.dart';
import '../../core/services/student_rating_service.dart';
import '../../core/utils/app_feedback.dart';
import '../../providers/auth_provider.dart';
import '../call/widgets/room_mushaf_sheet.dart';

class _SurahMeta {
  final int number;
  final String name;
  final int ayahs;
  const _SurahMeta(this.number, this.name, this.ayahs);
}

class _ReciterMeta {
  final String key;
  final String name;
  final String? islamicNetworkId;
  const _ReciterMeta(this.key, this.name, {this.islamicNetworkId});
}

class QuranMuhaffizScreen extends StatefulWidget {
  const QuranMuhaffizScreen({super.key});

  @override
  State<QuranMuhaffizScreen> createState() => _QuranMuhaffizScreenState();
}

class _QuranMuhaffizScreenState extends State<QuranMuhaffizScreen> {
  final AudioPlayer _player = AudioPlayer();
  final Dio _dio = Dio(
    BaseOptions(
      connectTimeout: const Duration(seconds: 15),
      receiveTimeout: const Duration(seconds: 30),
      followRedirects: true,
    ),
  );
  StreamSubscription<void>? _completeSub;

  static const List<_SurahMeta> _surahs = [
    _SurahMeta(1, 'الفاتحة', 7), _SurahMeta(2, 'البقرة', 286), _SurahMeta(3, 'آل عمران', 200),
    _SurahMeta(4, 'النساء', 176), _SurahMeta(5, 'المائدة', 120), _SurahMeta(6, 'الأنعام', 165),
    _SurahMeta(7, 'الأعراف', 206), _SurahMeta(8, 'الأنفال', 75), _SurahMeta(9, 'التوبة', 129),
    _SurahMeta(10, 'يونس', 109), _SurahMeta(11, 'هود', 123), _SurahMeta(12, 'يوسف', 111),
    _SurahMeta(13, 'الرعد', 43), _SurahMeta(14, 'إبراهيم', 52), _SurahMeta(15, 'الحجر', 99),
    _SurahMeta(16, 'النحل', 128), _SurahMeta(17, 'الإسراء', 111), _SurahMeta(18, 'الكهف', 110),
    _SurahMeta(19, 'مريم', 98), _SurahMeta(20, 'طه', 135), _SurahMeta(21, 'الأنبياء', 112),
    _SurahMeta(22, 'الحج', 78), _SurahMeta(23, 'المؤمنون', 118), _SurahMeta(24, 'النور', 64),
    _SurahMeta(25, 'الفرقان', 77), _SurahMeta(26, 'الشعراء', 227), _SurahMeta(27, 'النمل', 93),
    _SurahMeta(28, 'القصص', 88), _SurahMeta(29, 'العنكبوت', 69), _SurahMeta(30, 'الروم', 60),
    _SurahMeta(31, 'لقمان', 34), _SurahMeta(32, 'السجدة', 30), _SurahMeta(33, 'الأحزاب', 73),
    _SurahMeta(34, 'سبأ', 54), _SurahMeta(35, 'فاطر', 45), _SurahMeta(36, 'يس', 83),
    _SurahMeta(37, 'الصافات', 182), _SurahMeta(38, 'ص', 88), _SurahMeta(39, 'الزمر', 75),
    _SurahMeta(40, 'غافر', 85), _SurahMeta(41, 'فصلت', 54), _SurahMeta(42, 'الشورى', 53),
    _SurahMeta(43, 'الزخرف', 89), _SurahMeta(44, 'الدخان', 59), _SurahMeta(45, 'الجاثية', 37),
    _SurahMeta(46, 'الأحقاف', 35), _SurahMeta(47, 'محمد', 38), _SurahMeta(48, 'الفتح', 29),
    _SurahMeta(49, 'الحجرات', 18), _SurahMeta(50, 'ق', 45), _SurahMeta(51, 'الذاريات', 60),
    _SurahMeta(52, 'الطور', 49), _SurahMeta(53, 'النجم', 62), _SurahMeta(54, 'القمر', 55),
    _SurahMeta(55, 'الرحمن', 78), _SurahMeta(56, 'الواقعة', 96), _SurahMeta(57, 'الحديد', 29),
    _SurahMeta(58, 'المجادلة', 22), _SurahMeta(59, 'الحشر', 24), _SurahMeta(60, 'الممتحنة', 13),
    _SurahMeta(61, 'الصف', 14), _SurahMeta(62, 'الجمعة', 11), _SurahMeta(63, 'المنافقون', 11),
    _SurahMeta(64, 'التغابن', 18), _SurahMeta(65, 'الطلاق', 12), _SurahMeta(66, 'التحريم', 12),
    _SurahMeta(67, 'الملك', 30), _SurahMeta(68, 'القلم', 52), _SurahMeta(69, 'الحاقة', 52),
    _SurahMeta(70, 'المعارج', 44), _SurahMeta(71, 'نوح', 28), _SurahMeta(72, 'الجن', 28),
    _SurahMeta(73, 'المزمل', 20), _SurahMeta(74, 'المدثر', 56), _SurahMeta(75, 'القيامة', 40),
    _SurahMeta(76, 'الإنسان', 31), _SurahMeta(77, 'المرسلات', 50), _SurahMeta(78, 'النبأ', 40),
    _SurahMeta(79, 'النازعات', 46), _SurahMeta(80, 'عبس', 42), _SurahMeta(81, 'التكوير', 29),
    _SurahMeta(82, 'الانفطار', 19), _SurahMeta(83, 'المطففين', 36), _SurahMeta(84, 'الانشقاق', 25),
    _SurahMeta(85, 'البروج', 22), _SurahMeta(86, 'الطارق', 17), _SurahMeta(87, 'الأعلى', 19),
    _SurahMeta(88, 'الغاشية', 26), _SurahMeta(89, 'الفجر', 30), _SurahMeta(90, 'البلد', 20),
    _SurahMeta(91, 'الشمس', 15), _SurahMeta(92, 'الليل', 21), _SurahMeta(93, 'الضحى', 11),
    _SurahMeta(94, 'الشرح', 8), _SurahMeta(95, 'التين', 8), _SurahMeta(96, 'العلق', 19),
    _SurahMeta(97, 'القدر', 5), _SurahMeta(98, 'البينة', 8), _SurahMeta(99, 'الزلزلة', 8),
    _SurahMeta(100, 'العاديات', 11), _SurahMeta(101, 'القارعة', 11), _SurahMeta(102, 'التكاثر', 8),
    _SurahMeta(103, 'العصر', 3), _SurahMeta(104, 'الهمزة', 9), _SurahMeta(105, 'الفيل', 5),
    _SurahMeta(106, 'قريش', 4), _SurahMeta(107, 'الماعون', 7), _SurahMeta(108, 'الكوثر', 3),
    _SurahMeta(109, 'الكافرون', 6), _SurahMeta(110, 'النصر', 3), _SurahMeta(111, 'المسد', 5),
    _SurahMeta(112, 'الإخلاص', 4), _SurahMeta(113, 'الفلق', 5), _SurahMeta(114, 'الناس', 6),
  ];

  static const List<_ReciterMeta> _reciters = [
    _ReciterMeta('Alafasy_128kbps', 'مشاري راشد العفاسي', islamicNetworkId: 'ar.alafasy'),
    _ReciterMeta('Husary_Muallim_128kbps', 'محمود خليل الحصري (المعلم)', islamicNetworkId: 'ar.husarymujawwad'),
    _ReciterMeta('Husary_128kbps', 'محمود خليل الحصري (مرتل)', islamicNetworkId: 'ar.husary'),
    _ReciterMeta('Minshawy_Mujawwad_192kbps', 'محمد صديق المنشاوي (مجود)', islamicNetworkId: 'ar.minshawimujawwad'),
    _ReciterMeta('Minshawy_Murattal_128kbps', 'محمد صديق المنشاوي (مرتل)', islamicNetworkId: 'ar.minshawi'),
    _ReciterMeta('Abdul_Basit_Murattal_192kbps', 'عبد الباسط عبد الصمد', islamicNetworkId: 'ar.abdulbasitmurattal'),
    _ReciterMeta('MaherAlMuaiqly128kbps', 'ماهر المعيقلي', islamicNetworkId: 'ar.mahermuaiqly'),
    _ReciterMeta('Yasser_Ad-Dussary_128kbps', 'ياسر الدوسري'),
    _ReciterMeta('Saood_ash-Shuraym_128kbps', 'سعود الشريم', islamicNetworkId: 'ar.saoodshuraym'),
    _ReciterMeta('Ahmed_ibn_Ali_al-Ajamy_128kbps_ketaballah.net', 'أحمد بن علي العجمي', islamicNetworkId: 'ar.ahmedajamy'),
  ];

  _SurahMeta _selectedSurah = _surahs.last; // الناس كبداية سريعة
  String _selectedReciter = _reciters.first.key;
  int _fromAyah = 1;
  int _toAyah = 6;
  int _repeatPerAyah = 3;
  bool _loopRange = true;

  bool _isPlaying = false;
  bool _isBuffering = false;
  bool _isDownloadingSurah = false;
  int _downloadedAyahsCount = 0;
  int _downloadProgressCount = 0;
  int _currentAyah = 1;
  int _currentRepeat = 1;
  String? _homeworkHint;
  List<String> _recentNotes = [];
  Map<int, String> _surahAyahTexts = {};

  @override
  void initState() {
    super.initState();
    _player.setReleaseMode(ReleaseMode.stop);
    _completeSub = _player.onPlayerComplete.listen((_) => _onAyahCompleted());
    _loadHomeworkAndNotes();
    _refreshOfflineStatus();
    _loadSurahTexts(_selectedSurah.number);
  }

  @override
  void dispose() {
    _completeSub?.cancel();
    _player.dispose();
    super.dispose();
  }

  int _globalAyahNumber(int surah, int ayah) {
    int offset = 0;
    for (int i = 0; i < surah - 1; i++) {
      offset += _surahs[i].ayahs;
    }
    return offset + ayah;
  }

  Future<File> _getLocalAyahFile(String reciterKey, int surah, int ayah) async {
    final dir = await getApplicationDocumentsDirectory();
    final s = surah.toString().padLeft(3, '0');
    final a = ayah.toString().padLeft(3, '0');
    final folder = Directory('${dir.path}/etqan_muhaffiz/$reciterKey/$s');
    if (!await folder.exists()) {
      await folder.create(recursive: true);
    }
    return File('${folder.path}/$a.mp3');
  }

  Future<void> _loadSurahTexts(int surahNum) async {
    try {
      File? textFile;
      if (!kIsWeb) {
        final dir = await getApplicationDocumentsDirectory();
        final s = surahNum.toString().padLeft(3, '0');
        textFile = File('${dir.path}/etqan_muhaffiz/text_$s.json');
        if (await textFile.exists()) {
          final raw = await textFile.readAsString();
          final decoded = jsonDecode(raw) as Map<String, dynamic>;
          if (mounted) {
            setState(() {
              _surahAyahTexts = {
                for (final e in decoded.entries) int.parse(e.key): e.value.toString(),
              };
            });
          }
          return;
        }
      }

      final res = await _dio.get('https://api.alquran.cloud/v1/surah/$surahNum/quran-uthmani');
      if (res.statusCode == 200 && res.data?['data']?['ayahs'] is List) {
        final List ayahs = res.data['data']['ayahs'];
        final map = <int, String>{};
        for (final item in ayahs) {
          if (item is Map) {
            final numInSurah = int.tryParse('${item['numberInSurah'] ?? ''}');
            final txt = item['text']?.toString() ?? '';
            if (numInSurah != null && txt.isNotEmpty) {
              map[numInSurah] = txt;
            }
          }
        }
        if (textFile != null) {
          await textFile.parent.create(recursive: true);
          await textFile.writeAsString(jsonEncode({for (final e in map.entries) '${e.key}': e.value}));
        }
        if (mounted && _selectedSurah.number == surahNum) {
          setState(() => _surahAyahTexts = map);
        }
      }
    } catch (_) {}
  }

  Future<void> _refreshOfflineStatus() async {
    if (kIsWeb) return;
    try {
      int count = 0;
      for (int a = 1; a <= _selectedSurah.ayahs; a++) {
        final f = await _getLocalAyahFile(_selectedReciter, _selectedSurah.number, a);
        if (await f.exists() && await f.length() > 500) {
          count++;
        }
      }
      if (mounted) {
        setState(() => _downloadedAyahsCount = count);
      }
    } catch (_) {}
  }

  Future<void> _loadHomeworkAndNotes() async {
    try {
      final uid = Provider.of<AuthProvider>(context, listen: false).currentUser?.id ?? 0;
      if (uid <= 0) return;
      final summary = await StudentRatingService.instance.fetchStudentRating(uid);
      final notes = <String>[];
      String? hw;
      for (final r in summary.records.take(6)) {
        final msg = (r['message'] ?? '').toString().trim();
        if (msg.isEmpty) continue;
        final m = RegExp(r'المقرر القادم:\s*(.+)$').firstMatch(msg);
        if (m != null && hw == null) {
          hw = m.group(1)?.trim();
        }
        if (msg.contains('خطأ') || msg.contains('تلعثم') || msg.contains('تنبيه')) {
          notes.add(msg);
        }
      }
      if (mounted) {
        setState(() {
          _homeworkHint = hw;
          _recentNotes = notes.take(3).toList();
        });
      }
    } catch (_) {}
  }

  List<String> _buildCandidateUrls(String reciterKey, int surah, int ayah) {
    final s = surah.toString().padLeft(3, '0');
    final a = ayah.toString().padLeft(3, '0');
    final reciter = _reciters.firstWhere(
      (r) => r.key == reciterKey,
      orElse: () => _reciters.first,
    );
    final urls = <String>[];
    if (reciter.islamicNetworkId != null) {
      final g = _globalAyahNumber(surah, ayah);
      urls.add('https://cdn.islamic.network/quran/audio/128/${reciter.islamicNetworkId}/$g.mp3');
    }
    urls.add('https://everyayah.com/data/$reciterKey/$s$a.mp3');
    return urls;
  }

  Future<File> _ensureAyahFile(String reciterKey, int surah, int ayah) async {
    final file = await _getLocalAyahFile(reciterKey, surah, ayah);
    if (await file.exists() && await file.length() > 500) {
      return file;
    }

    final urls = _buildCandidateUrls(reciterKey, surah, ayah);
    Object? lastErr;
    for (final url in urls) {
      try {
        await _dio.download(url, file.path);
        if (await file.exists() && await file.length() > 500) {
          return file;
        }
      } catch (e) {
        lastErr = e;
        if (await file.exists()) {
          try {
            await file.delete();
          } catch (_) {}
        }
      }
    }
    throw lastErr ?? Exception('تعذر تحميل صوت الآية');
  }

  Future<void> _downloadFullSurah() async {
    if (kIsWeb) {
      AppFeedback.showError(
        context,
        'التحميل بدون إنترنت',
        'التحميل للاستماع بدون إنترنت متاح في تطبيق الموبايل فقط — على المتصفح يمكنك التشغيل مباشرة.',
      );
      return;
    }
    if (_isDownloadingSurah) return;
    final reciter = _selectedReciter;
    final surah = _selectedSurah;
    setState(() {
      _isDownloadingSurah = true;
      _downloadProgressCount = 0;
    });
    try {
      await _loadSurahTexts(surah.number);
      for (int a = 1; a <= surah.ayahs; a++) {
        if (!mounted) return;
        await _ensureAyahFile(reciter, surah.number, a);
        if (mounted) {
          setState(() => _downloadProgressCount = a);
        }
      }
      await _refreshOfflineStatus();
      if (mounted) {
        AppFeedback.showSuccess(
          context,
          'تم تحميل سورة ${surah.name} كاملة للاستماع والقراءة بدون إنترنت',
        );
      }
    } catch (e) {
      if (mounted) {
        AppFeedback.showError(context, 'تحميل السورة', e);
      }
    } finally {
      if (mounted) {
        setState(() => _isDownloadingSurah = false);
      }
    }
  }

  Future<void> _playCurrent() async {
    if (!mounted) return;
    setState(() => _isBuffering = true);
    try {
      await _player.stop();
      if (kIsWeb) {
        final urls = _buildCandidateUrls(_selectedReciter, _selectedSurah.number, _currentAyah);
        Object? lastErr;
        bool played = false;
        for (final url in urls) {
          try {
            await _player.play(UrlSource(url));
            played = true;
            break;
          } catch (e) {
            lastErr = e;
          }
        }
        if (!played) {
          throw lastErr ?? Exception('تعذر تشغيل صوت الآية');
        }
      } else {
        final file = await _ensureAyahFile(_selectedReciter, _selectedSurah.number, _currentAyah);
        await _player.play(DeviceFileSource(file.path));
      }
      if (mounted) {
        setState(() {
          _isPlaying = true;
          _isBuffering = false;
        });
      }
      _refreshOfflineStatus();
    } catch (e) {
      if (mounted) {
        setState(() {
          _isPlaying = false;
          _isBuffering = false;
        });
        AppFeedback.showError(context, 'تشغيل تلاوة الآية', e);
      }
    }
  }

  Future<void> _startSession() async {
    if (_fromAyah > _toAyah) {
      setState(() => _toAyah = _fromAyah);
    }
    setState(() {
      _currentAyah = _fromAyah;
      _currentRepeat = 1;
    });
    await _playCurrent();
  }

  Future<void> _stopSession() async {
    await _player.stop();
    if (mounted) {
      setState(() {
        _isPlaying = false;
        _isBuffering = false;
        _currentRepeat = 1;
      });
    }
  }

  Future<void> _onAyahCompleted() async {
    if (!mounted || !_isPlaying) return;
    if (_currentRepeat < _repeatPerAyah) {
      setState(() => _currentRepeat += 1);
      await _playCurrent();
      return;
    }

    if (_currentAyah < _toAyah) {
      setState(() {
        _currentAyah += 1;
        _currentRepeat = 1;
      });
      await _playCurrent();
      return;
    }

    if (_loopRange) {
      setState(() {
        _currentAyah = _fromAyah;
        _currentRepeat = 1;
      });
      await _playCurrent();
    } else {
      setState(() => _isPlaying = false);
      AppFeedback.showSuccess(context, 'أتممت سماع وتكرار المقطع بنجاح');
    }
  }

  void _openMushafAtSurah() {
    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      constraints: const BoxConstraints(maxWidth: double.infinity),
      backgroundColor: Colors.transparent,
      builder: (_) => SizedBox(
        width: double.infinity,
        height: MediaQuery.of(context).size.height * 0.96,
        child: RoomMushafSheet(
          initialSurah: _selectedSurah.number,
          isSheikh: false,
          initialAllowedForStudents: true,
          onSurahChanged: (_) {},
          onToggleAllowForStudents: (_) {},
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final bool isSurahOfflineReady = _downloadedAyahsCount >= _selectedSurah.ayahs;
    final String? activeAyahText = _surahAyahTexts[_currentAyah];

    return Directionality(
      textDirection: TextDirection.rtl,
      child: Scaffold(
        backgroundColor: const Color(0xFFFCFBE8),
        appBar: AppBar(
          backgroundColor: const Color(0xFF00875A),
          foregroundColor: Colors.white,
          iconTheme: const IconThemeData(color: Colors.white),
          actionsIconTheme: const IconThemeData(color: Colors.white),
          title: const Text(
            'المُحفّظ بالتكرار (قبل الحلقة)',
            style: TextStyle(fontFamily: 'Dubai', fontWeight: FontWeight.bold, fontSize: 16, color: Colors.white),
          ),
          actions: [
            IconButton(
              tooltip: 'فتح المصحف على السورة',
              icon: const Icon(Icons.menu_book_rounded),
              onPressed: _openMushafAtSurah,
            ),
          ],
        ),
        body: SafeArea(
          top: false,
          bottom: true,
          child: ListView(
            padding: const EdgeInsets.fromLTRB(16, 16, 16, 24),
            children: [
              if (_homeworkHint != null && _homeworkHint!.isNotEmpty)
                Container(
                  margin: const EdgeInsets.only(bottom: 12),
                  padding: const EdgeInsets.all(12),
                  decoration: BoxDecoration(
                    color: const Color(0xFFECFDF5),
                    borderRadius: BorderRadius.circular(14),
                    border: Border.all(color: const Color(0xFF00875A).withOpacity(0.4)),
                  ),
                  child: Row(
                    children: [
                      const Icon(Icons.assignment_turned_in_rounded, color: Color(0xFF00875A)),
                      const SizedBox(width: 10),
                      Expanded(
                        child: Text(
                          'واجبك القادم: $_homeworkHint',
                          style: const TextStyle(
                            fontFamily: 'Dubai',
                            fontWeight: FontWeight.bold,
                            color: Color(0xFF065F46),
                          ),
                        ),
                      ),
                    ],
                  ),
                ),

              if (_recentNotes.isNotEmpty)
                Container(
                  margin: const EdgeInsets.only(bottom: 14),
                  padding: const EdgeInsets.all(12),
                  decoration: BoxDecoration(
                    color: Colors.amber.shade50,
                    borderRadius: BorderRadius.circular(14),
                    border: Border.all(color: Colors.amber.shade300),
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      const Text(
                        'ملاحظات التسميع السابقة للانتباه لها:',
                        style: TextStyle(fontFamily: 'Dubai', fontWeight: FontWeight.bold, fontSize: 13),
                      ),
                      const SizedBox(height: 4),
                      ..._recentNotes.map(
                        (n) => Text(
                          '• $n',
                          style: const TextStyle(fontFamily: 'Dubai', fontSize: 12, height: 1.4),
                        ),
                      ),
                    ],
                  ),
                ),

              // Settings Card
              Container(
                padding: const EdgeInsets.all(16),
                decoration: BoxDecoration(
                  color: Colors.white,
                  borderRadius: BorderRadius.circular(18),
                  border: Border.all(color: Colors.grey.shade200),
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    DropdownButtonFormField<String>(
                      value: _selectedReciter,
                      decoration: const InputDecoration(
                        labelText: 'القارئ / الشيخ',
                        border: OutlineInputBorder(),
                      ),
                      items: _reciters
                          .map((r) => DropdownMenuItem(value: r.key, child: Text(r.name, style: const TextStyle(fontFamily: 'Dubai'))))
                          .toList(),
                      onChanged: (v) {
                        if (v == null) return;
                        setState(() => _selectedReciter = v);
                        _refreshOfflineStatus();
                      },
                    ),
                    const SizedBox(height: 12),
                    DropdownButtonFormField<int>(
                      value: _selectedSurah.number,
                      decoration: const InputDecoration(
                        labelText: 'السورة',
                        border: OutlineInputBorder(),
                      ),
                      items: _surahs
                          .map(
                            (s) => DropdownMenuItem(
                              value: s.number,
                              child: Text('${s.number}. ${s.name} (${s.ayahs} آية)', style: const TextStyle(fontFamily: 'Dubai')),
                            ),
                          )
                          .toList(),
                      onChanged: (num) {
                        if (num == null) return;
                        final found = _surahs.firstWhere((s) => s.number == num);
                        setState(() {
                          _selectedSurah = found;
                          _fromAyah = 1;
                          _toAyah = found.ayahs;
                          _currentAyah = 1;
                          _surahAyahTexts = {};
                        });
                        _refreshOfflineStatus();
                        _loadSurahTexts(found.number);
                      },
                    ),
                    const SizedBox(height: 12),

                    // Offline Download Bar
                    Container(
                      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
                      decoration: BoxDecoration(
                        color: isSurahOfflineReady ? const Color(0xFFECFDF5) : const Color(0xFFF8FAFC),
                        borderRadius: BorderRadius.circular(12),
                        border: Border.all(
                          color: isSurahOfflineReady ? const Color(0xFF00875A) : Colors.grey.shade300,
                        ),
                      ),
                      child: Row(
                        children: [
                          Icon(
                            isSurahOfflineReady ? Icons.offline_pin_rounded : Icons.cloud_download_outlined,
                            color: const Color(0xFF00875A),
                          ),
                          const SizedBox(width: 10),
                          Expanded(
                            child: Text(
                              _isDownloadingSurah
                                  ? 'جاري التحميل: $_downloadProgressCount / ${_selectedSurah.ayahs} آية...'
                                  : (isSurahOfflineReady
                                      ? 'السورة محمّلة وتعمل بدون نت'
                                      : 'تم تحميل $_downloadedAyahsCount من ${_selectedSurah.ayahs} آية'),
                              style: const TextStyle(fontFamily: 'Dubai', fontSize: 12.5, fontWeight: FontWeight.bold),
                            ),
                          ),
                          if (!isSurahOfflineReady)
                            TextButton(
                              onPressed: _isDownloadingSurah ? null : _downloadFullSurah,
                              child: Text(
                                _isDownloadingSurah ? '...' : 'تحميل السورة',
                                style: const TextStyle(fontFamily: 'Dubai', fontWeight: FontWeight.bold, color: Color(0xFF00875A)),
                              ),
                            ),
                        ],
                      ),
                    ),

                    const SizedBox(height: 12),
                    Row(
                      children: [
                        Expanded(
                          child: DropdownButtonFormField<int>(
                            value: _fromAyah,
                            decoration: const InputDecoration(labelText: 'من آية', border: OutlineInputBorder()),
                            items: List.generate(
                              _selectedSurah.ayahs,
                              (i) => DropdownMenuItem(value: i + 1, child: Text('${i + 1}')),
                            ),
                            onChanged: (v) {
                              if (v == null) return;
                              setState(() {
                                _fromAyah = v;
                                if (_toAyah < _fromAyah) _toAyah = _fromAyah;
                              });
                            },
                          ),
                        ),
                        const SizedBox(width: 10),
                        Expanded(
                          child: DropdownButtonFormField<int>(
                            value: _toAyah,
                            decoration: const InputDecoration(labelText: 'إلى آية', border: OutlineInputBorder()),
                            items: List.generate(
                              _selectedSurah.ayahs,
                              (i) => DropdownMenuItem(value: i + 1, child: Text('${i + 1}')),
                            ),
                            onChanged: (v) {
                              if (v == null) return;
                              setState(() {
                                _toAyah = v < _fromAyah ? _fromAyah : v;
                              });
                            },
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 14),
                    const Text(
                      'عدد مرات تكرار كل آية:',
                      style: TextStyle(fontFamily: 'Dubai', fontWeight: FontWeight.bold, fontSize: 13.5),
                    ),
                    const SizedBox(height: 6),
                    Wrap(
                      spacing: 8,
                      children: [1, 3, 5, 7].map((cnt) {
                        final selected = _repeatPerAyah == cnt;
                        return ChoiceChip(
                          label: Text('$cnt مرات', style: const TextStyle(fontFamily: 'Dubai')),
                          selected: selected,
                          selectedColor: const Color(0xFF00875A),
                          labelStyle: TextStyle(color: selected ? Colors.white : Colors.black87, fontFamily: 'Dubai'),
                          onSelected: (_) => setState(() => _repeatPerAyah = cnt),
                        );
                      }).toList(),
                    ),
                    SwitchListTile(
                      contentPadding: EdgeInsets.zero,
                      activeColor: const Color(0xFF00875A),
                      title: const Text('تكرار المقطع بالكامل تلقائياً', style: TextStyle(fontFamily: 'Dubai', fontSize: 13.5)),
                      value: _loopRange,
                      onChanged: (v) => setState(() => _loopRange = v),
                    ),
                  ],
                ),
              ),

              const SizedBox(height: 14),

              // Live Player + Active Ayah Text + Open Mushaf Card
              Container(
                padding: const EdgeInsets.all(18),
                decoration: BoxDecoration(
                  color: const Color(0xFF103525),
                  borderRadius: BorderRadius.circular(18),
                ),
                child: Column(
                  children: [
                    Text(
                      'سورة ${_selectedSurah.name} — الآية $_currentAyah',
                      style: const TextStyle(
                        fontFamily: 'Dubai',
                        color: Colors.white,
                        fontSize: 18,
                        fontWeight: FontWeight.bold,
                      ),
                    ),
                    const SizedBox(height: 4),
                    Text(
                      _isBuffering
                          ? 'جاري تجهيز صوت الآية...'
                          : (_isPlaying
                              ? 'التكرار $_currentRepeat من $_repeatPerAyah'
                              : 'جاهز للتشغيل من الآية $_fromAyah إلى $_toAyah'),
                      style: const TextStyle(fontFamily: 'Dubai', color: Colors.white70, fontSize: 13),
                    ),
                    if (activeAyahText != null && activeAyahText.isNotEmpty) ...[
                      const SizedBox(height: 12),
                      Container(
                        width: double.infinity,
                        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
                        decoration: BoxDecoration(
                          color: Colors.white.withOpacity(0.1),
                          borderRadius: BorderRadius.circular(12),
                          border: Border.all(color: Colors.white24),
                        ),
                        child: Text(
                          '$activeAyahText ﴿$_currentAyah﴾',
                          textAlign: TextAlign.center,
                          style: const TextStyle(
                            fontFamily: 'AmiriQuran',
                            color: Colors.white,
                            fontSize: 20,
                            height: 2.0,
                          ),
                        ),
                      ),
                    ],
                    const SizedBox(height: 14),
                    Row(
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        IconButton(
                          iconSize: 32,
                          color: Colors.white,
                          disabledColor: Colors.white30,
                          icon: const Icon(Icons.skip_next_rounded),
                          onPressed: _currentAyah > _fromAyah
                              ? () {
                                  setState(() {
                                    _currentAyah -= 1;
                                    _currentRepeat = 1;
                                  });
                                  if (_isPlaying) _playCurrent();
                                }
                              : null,
                        ),
                        const SizedBox(width: 10),
                        ElevatedButton.icon(
                          style: ElevatedButton.styleFrom(
                            minimumSize: const Size(135, 46),
                            backgroundColor: _isPlaying ? Colors.redAccent : const Color(0xFF00875A),
                            foregroundColor: Colors.white,
                            padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 11),
                            shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(30)),
                          ),
                          onPressed: _isPlaying ? _stopSession : _startSession,
                          icon: Icon(_isPlaying ? Icons.stop_rounded : Icons.play_arrow_rounded),
                          label: Text(
                            _isPlaying ? 'إيقاف' : 'تشغيل التلاوة',
                            style: const TextStyle(fontFamily: 'Dubai', fontWeight: FontWeight.bold, fontSize: 14.5),
                          ),
                        ),
                        const SizedBox(width: 10),
                        IconButton(
                          iconSize: 32,
                          color: Colors.white,
                          disabledColor: Colors.white30,
                          icon: const Icon(Icons.skip_previous_rounded),
                          onPressed: _currentAyah < _toAyah
                              ? () {
                                  setState(() {
                                    _currentAyah += 1;
                                    _currentRepeat = 1;
                                  });
                                  if (_isPlaying) _playCurrent();
                                }
                              : null,
                        ),
                      ],
                    ),
                    const SizedBox(height: 10),
                    OutlinedButton.icon(
                      style: OutlinedButton.styleFrom(
                        minimumSize: const Size(180, 40),
                        foregroundColor: Colors.white,
                        side: const BorderSide(color: Colors.white54),
                        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                      ),
                      onPressed: _openMushafAtSurah,
                      icon: const Icon(Icons.menu_book_rounded, size: 18),
                      label: Text(
                        'فتح سورة ${_selectedSurah.name} في المصحف 📖',
                        style: const TextStyle(fontFamily: 'Dubai', fontWeight: FontWeight.bold, fontSize: 13),
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
