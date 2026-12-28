import 'dart:async';
import 'dart:convert';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:file_picker/file_picker.dart';
import 'package:permission_handler/permission_handler.dart';
import 'package:provider/provider.dart';
import 'package:zego_express_engine/zego_express_engine.dart';
import '../../core/constants/app_colors.dart';
import '../../core/network/api_client.dart';
import '../../core/services/deep_link_service.dart';
import '../../core/services/exam_lock_service.dart';
import '../../core/services/moderation_service.dart';
import '../../core/services/zego_cloud_service.dart';
import '../../core/services/zego_token_service.dart';
import '../../core/services/rtmp_relay_service.dart';
import '../../core/services/session_audio_recorder_service.dart';
import '../../core/services/reels_preload_manager.dart';
import '../../core/services/user_chapters_service.dart';
import '../../core/utils/age_stage_helper.dart';
import '../../core/utils/app_feedback.dart';
import '../../models/user_model.dart';
import '../../providers/auth_provider.dart';
import '../competitions/widgets/competition_exam_sheet.dart';
import '../booking/circle_booking_screen.dart';
import '../student/student_record_screen.dart';
import '../sections/11_certificates/issue_certificate_dialog.dart';
import '../sheikh_dashboard/sheikh_stream_channels_sheet.dart';
import 'widgets/room_mushaf_sheet.dart';

class LiveRecitationRoom extends StatefulWidget {
  final String roomId;
  final String circleTitle;
  final bool isSheikh;
  final bool isPeerOrganizer;
  final bool isRecorded;
  final bool autoStartCall;
  final int? classRoomId;
  final String? sheikhName;
  final int? subscribersCount;
  final int? capacity;

  const LiveRecitationRoom({
    super.key,
    required this.roomId,
    required this.circleTitle,
    this.isSheikh = false,
    this.isPeerOrganizer = false,
    this.isRecorded = false,
    this.autoStartCall = false,
    this.classRoomId,
    this.sheikhName,
    this.subscribersCount,
    this.capacity,
  });

  @override
  State<LiveRecitationRoom> createState() => _LiveRecitationRoomState();
}

class _LiveRecitationRoomState extends State<LiveRecitationRoom> with WidgetsBindingObserver {
  // RTC & Controls State
  bool _isEngineReady = false;
  bool _isMicMuted = false;
  bool _isCameraOn = false; // الصوت فقط هو الافتراضي لتقليل التكلفة وحماية الخصوصية
  bool _isSpeakerOn = true;
  bool _isHandRaised = false;
  bool _isStudentMicApproved = false;

  // UI Modes matching screenshots 4, 5, 6, 8, 9, 13, 14
  bool _isCallActive = false; // هل المكالمة قيد التشغيل (صوت أو فيديو)
  bool _isCallStarted = false; // هل تم الضغط على زر Start البنفسجي
  bool _isScreenSharing = false; // وضع مشاركة الشاشة من الصورة 8
  bool _isPipMode = false; // وضع النافذة العائمة Picture-in-Picture من الصورة 9
  bool _isVoiceOnly = true; // مكالمة صوتية فقط افتراضياً (ويمكن فتح الكاميرا يدوياً بدقة 360p)

  // Timer & Duration
  Timer? _callTimer;
  int _callSeconds = 2; // عداد المكالمة الحية (00:02)
  int _chapterMinutes = 2; // مدة الحلقة (02:25)

  // Recording State (تسجيل الصوت المختلط للشيخ والطلاب ورفعه للسيرفر)
  bool _isRecording = false;
  bool _isRecordingBusy = false;
  bool _allowRecordingAuto = false;
  int _recordedSeconds = 0;
  Timer? _recordTimer;
  String? _pendingRecordingPath;
  String? _uploadedRecordUrl;
  final SessionAudioRecorderService _audioRecorder = SessionAudioRecorderService();
  final ApiClient _apiClient = ApiClient();

  Widget? _localVideoWidget;
  int? _localViewID;
  final Map<String, Widget> _remoteStreams = {};
  final Map<String, bool> _remoteCameraOn = {};
  final Map<String, int> _remoteViewIDs = {};
  final Set<String> _remotePlayingStreams = {};
  final Map<String, int> _remoteAttachSeq = {};
  final Map<String, String> _remoteUsers = {};
  bool _isPublishing = false;
  bool _hasJoinedZegoRoom = false;
  bool _hasEndedClass = false;
  bool _isLeavingRoom = false;
  List<String> _activeCdnUrls = [];
  bool _notifiedLiveOnce = false;
  bool _useFrontCamera = true;
  double _soundLevel = 0.0;
  final TextEditingController _messageController = TextEditingController();
  final ScrollController _chatScrollController = ScrollController();

  // Chat Messages - تبدأ فاضية وتتملأ بالرسائل الحقيقية فقط
  final List<Map<String, dynamic>> _messages = [];
  Timer? _messagesPollTimer;

  // بيانات المستخدم الحالي والشيخ (يتم جلبها من AuthProvider والخادم)
  int? _currentUserId;
  String _currentUserName = '';
  String _displaySheikhName = '';
  int _subscribersCount = 1;
  int _capacity = 30;
  String _zegoUserId = '';
  String _roomDiagnosticStatus = 'جاري تهيئة الغرفة...';
  bool _roomDiagnosticIsError = false;
  bool _msgLoadErrorShown = false;
  bool _isDisposed = false;

  bool get _isAdminOrSupervisor {
    final role = Provider.of<AuthProvider>(context, listen: false).currentUser?.role;
    return role == UserRole.admin || role == UserRole.supervisor || role == UserRole.institution;
  }

  /// هل يملك المستخدم صلاحية تنظيم الحلقة (الشيخ، الأدمن/المشرف، أو أول من فتح حلقة المراجعة/فمي بشوق)؟
  bool get _canOrganizeRoom => widget.isSheikh || widget.isPeerOrganizer || _isAdminOrSupervisor;

  bool get _isReviewOrFamiCircle {
    final t = widget.circleTitle.toLowerCase();
    return t.contains('مراجعة') || t.contains('فمي');
  }

  bool get _isSoloInRoom => _remoteUsers.isEmpty;

  bool get _canCloseCircle {
    if (_canOrganizeRoom) return true;
    if (_isSoloInRoom) return true;
    return false;
  }

  // بيانات المشتركين وتقييم كل طالب أثناء التسميع
  List<Map<String, dynamic>> _enrolledStudents = [];
  List<Map<String, dynamic>> _pendingJoinRequests = [];
  bool _isLoadingJoinRequests = false;
  bool _requiresApproval = false;
  final Map<int, Map<String, dynamic>> _studentEvaluations = {};
  final Map<int, DateTime> _raisedHands = {};
  final Map<int, int> _studentViolations = {};
  int? _activeEvalStudentId;
  String? _activeEvalStudentName;
  int _evalMajorErrors = 0;
  int _evalHesitations = 0;
  int _evalTajweedNotes = 0;
  String _evalCustomNote = '';
  String _evalNextHomework = '';
  bool _isSavingEval = false;
  int _studentTurnSeconds = 0;
  bool _isSilentSupervisor = false;
  String? _queueCurrentSpeakerName;
  List<int> _queueWaitingUserIds = [];

  // صلاحيات الغرفة والمصحف والكاميرا والكتب ومنع الغش (بيد الشيخ / المشرف / الأدمن)
  bool _allowStudentsMushaf = false;
  bool _allowStudentsCamera = false; // مقفولة افتراضياً عن كل الطلاب حتى يأذن الشيخ أو المشرف أو الأدمن
  bool _isCameraLockedByHost = false;
  bool _isCameraAllowedByHost = false;
  final Set<int> _cameraLockedUserIds = {};
  final Set<int> _cameraAllowedUserIds = {};
  bool _manualMushafOverride = false;

  /// هل يملك المستخدم الحالي صلاحية فتح الكاميرا الآن؟
  bool get _canOpenCameraNow {
    if (_canOrganizeRoom) return true;
    if (_isCameraLockedByHost) return false;
    return _allowStudentsCamera || _isCameraAllowedByHost;
  }
  int _syncedMushafSurah = 19;
  int _syncedContentTab = 0; // 0: المصحف, 1: الكتب والشروحات
  String? _syncedBookTitle;
  String? _syncedBookChapter;
  String? _syncedBookText;
  int? _syncedHighlightedLine;
  bool _strictExamMode = false;
  bool _isMushafSheetOpen = false;
  DateTime? _backgroundLeftAt;
  int _studentAppLeaveCount = 0;
  static const String _cmdPrefix = '__ETQAN_CMD__:';

  // Drag position for Floating Window (PiP mode)
  Offset _pipPosition = const Offset(100, 150);

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _allowRecordingAuto = widget.isRecorded;
    ReelsPreloadManager.instance.pauseAll();
    _applyAutoPresetForCircleText(widget.circleTitle);
    _initUserName();
    _initZegoRTC();
    _startTimer();
    _joinAndLoadRoomData();
  }

  /// الضبط التلقائي حسب نوع الحلقة (تسميع/مسابقة => مصحف مقفول | تلاوة/نورانية/كتب => مفتوح تلقائياً)
  void _applyAutoPresetForCircleText(String titleOrCategory) {
    if (_manualMushafOverride) return;
    final t = titleOrCategory.toLowerCase();
    final isExamOrMemorize = t.contains('حفظ') ||
        t.contains('تسميع') ||
        t.contains('مسابقة') ||
        t.contains('اختبار') ||
        t.contains('مراجعة');
    final isBooksOrLesson = t.contains('كتاب') ||
        t.contains('كتب') ||
        t.contains('شرح') ||
        t.contains('فقه') ||
        t.contains('حديث') ||
        t.contains('سنة') ||
        t.contains('سيرة') ||
        t.contains('جزرية') ||
        t.contains('نورانية');
    final isOpenReading = isBooksOrLesson ||
        t.contains('تلاوة') ||
        t.contains('تصحيح') ||
        t.contains('قراءة') ||
        t.contains('تلقين') ||
        t.contains('تجويد') ||
        t.contains('تفسير');

    if (t.contains('مسابقة') || t.contains('اختبار')) {
      _allowStudentsMushaf = false;
    } else if (isOpenReading && !isExamOrMemorize) {
      _allowStudentsMushaf = true;
      if (isBooksOrLesson) _syncedContentTab = 1;
    }
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (_isDisposed || widget.isSheikh) return;
    final bool shouldMonitor = _strictExamMode || _isCallActive || _isStudentMicApproved;
    if (!shouldMonitor) return;

    if (state == AppLifecycleState.paused || state == AppLifecycleState.hidden) {
      _backgroundLeftAt = DateTime.now();
      _studentAppLeaveCount++;
      _sendRoomCommand({
        'cmd': 'student_left_app',
        'user_id': _currentUserId,
        'name': _currentUserName,
        'count': _studentAppLeaveCount,
      });
    } else if (state == AppLifecycleState.resumed && _backgroundLeftAt != null) {
      final elapsedSec = DateTime.now().difference(_backgroundLeftAt!).inSeconds;
      _backgroundLeftAt = null;
      if (elapsedSec >= 2 && mounted) {
        _sendRoomCommand({
          'cmd': 'student_returned_app',
          'user_id': _currentUserId,
          'name': _currentUserName,
          'seconds': elapsedSec,
          'count': _studentAppLeaveCount,
        });
        AppFeedback.showError(
          context,
          'تحذير المراقبة',
          'تم رصد خروجك من التطبيق لمدة $elapsedSec ثانية وإبلاغ الشيخ بذلك (المخالفة رقم $_studentAppLeaveCount)',
        );
      }
    }
  }

  void _initUserName() {
    final auth = Provider.of<AuthProvider>(context, listen: false);
    final user = auth.currentUser;
    _currentUserId = user?.id;
    _currentUserName = (user?.name != null && user!.name.isNotEmpty) ? user.name : 'مستخدم إتقان';
    _displaySheikhName = (widget.sheikhName != null && widget.sheikhName!.isNotEmpty)
        ? widget.sheikhName!
        : (widget.isSheikh ? _currentUserName : 'الشيخ المقرئ');
    _subscribersCount = widget.subscribersCount ?? 1;
    _capacity = widget.capacity ?? 30;
    _zegoUserId = _currentUserId != null
        ? 'user_$_currentUserId'
        : 'guest_${DateTime.now().millisecondsSinceEpoch % 100000}';
    final bool isSupOrInst = user?.role == UserRole.supervisor || user?.role == UserRole.institution;
    if (!widget.isSheikh && isSupOrInst) {
      _isSilentSupervisor = true;
      _isMicMuted = true;
      _isCameraOn = false;
    }
  }

  Future<void> _joinAndLoadRoomData() async {
    if (widget.classRoomId == null) {
      if (mounted) {
        setState(() {
          _roomDiagnosticStatus = '⚠️ الغرفة تعمل محلياً فقط (بدون معرف سيرفر — لن تصل الرسائل عبر الخادم)';
          _roomDiagnosticIsError = true;
        });
      }
      return;
    }
    if (!widget.isSheikh && !_isSilentSupervisor) {
      try {
        final joinRes = await _apiClient.joinClass(widget.classRoomId!);
        final resData = joinRes.data is Map ? joinRes.data as Map : {};
        if (joinRes.statusCode == 202 || resData['pending_approval'] == true) {
          if (mounted) {
            _isDisposed = true;
            _messagesPollTimer?.cancel();
            AppFeedback.showSuccess(
              context,
              (resData['message'] ?? '⏳ تم إرسال طلب الانضمام — في انتظار موافقة المشرف.').toString(),
            );
            Navigator.of(context).pop();
          }
          return;
        }
      } catch (e) {
        final errTxt = AppFeedback.formatError(e);
        final isApprovalBlocked = errTxt.contains('رفض') ||
            errTxt.contains('rejected') ||
            errTxt.contains('pending_approval') ||
            errTxt.contains('إذن المشرف') ||
            errTxt.contains('موافقة');
        if (isApprovalBlocked && mounted) {
          _isDisposed = true;
          _messagesPollTimer?.cancel();
          AppFeedback.showError(context, 'دخول الحلقة', e);
          Navigator.of(context).pop();
          return;
        }
        final isPaymentRequired = errTxt.contains('402') ||
            errTxt.contains('مدفوعة') ||
            errTxt.contains('الدفع مطلوب') ||
            errTxt.contains('سداد');
        if (isPaymentRequired && mounted) {
          _isDisposed = true;
          _messagesPollTimer?.cancel();
          double? classPrice;
          try {
            final details = await _apiClient.getClassDetails(widget.classRoomId!);
            classPrice = double.tryParse('${details.data?['data']?['price'] ?? ''}');
          } catch (_) {}
          if (!mounted) return;
          AppFeedback.showError(
            context,
            'حلقة مدفوعة',
            'هذه الحلقة مدفوعة — يتم الاشتراك فيها عبر متجر Google Play أو Apple App Store.',
          );
          Navigator.of(context).pushReplacement(
            MaterialPageRoute(
              builder: (_) => CircleBookingScreen(
                classId: widget.classRoomId,
                circleTitle: widget.circleTitle,
                sheikhName: _displaySheikhName,
                classPrice: (classPrice != null && classPrice > 0) ? classPrice : 5.0,
                initialPaidSession: true,
              ),
            ),
          );
          return;
        }
        if (!errTxt.contains('منضم') && !errTxt.contains('مسجل') && !errTxt.contains('already') && mounted) {
          AppFeedback.showError(context, 'تسجيل الانضمام للحلقة', e);
        }
      }
    }
    await _loadClassDetails();
    await _loadServerAppreciations();
    await _loadServerMessages();
    _messagesPollTimer = Timer.periodic(const Duration(seconds: 3), (_) {
      _loadServerMessages(isPoll: true);
    });
  }

  Future<void> _loadClassDetails({bool silent = false}) async {
    if (widget.classRoomId == null || _isDisposed) return;
    try {
      final res = await _apiClient.getClassDetails(widget.classRoomId!);
      if (res.statusCode == 200 && res.data != null && mounted && !_isDisposed) {
        final data = res.data['data'];
        if (data is Map<String, dynamic>) {
          final auth = Provider.of<AuthProvider>(context, listen: false);
          if (!AgeStageHelper.canUserViewClass(data, auth.currentUser)) {
            _isDisposed = true;
            _messagesPollTimer?.cancel();
            AppFeedback.showError(
              context,
              'دخول الحلقة',
              'عذراً، هذه الحلقة مخصصة للنساء فقط ولا يمكن للرجال دخولها',
            );
            Navigator.of(context).pop();
            return;
          }
          final sheikhObj = data['sheikh'] ?? data['creator']?['user'] ?? data['creator'];
          final sName = sheikhObj?['name']?.toString();
          final List rawStudents = data['students'] is List ? data['students'] : [];
          final parsedStudents = rawStudents.map<Map<String, dynamic>>((s) {
            final userObj = s['user'] is Map ? s['user'] : {};
            final int? sid = int.tryParse('${s['id'] ?? userObj['id'] ?? ''}');
            final int? uid = int.tryParse('${userObj['id'] ?? s['user_id'] ?? s['id'] ?? ''}');
            final studentName = (userObj['name'] ?? s['name'] ?? 'طالب').toString();
            return {
              'student_id': sid,
              'user_id': uid,
              'name': studentName,
              'avatar_url': userObj['avatar_url'],
              'code': s['code']?.toString() ?? '',
              'general_rating': s['general_rating'] ?? s['overall_rating'] ?? 0,
              'session_rating': s['session_rating'],
            };
          }).where((s) => s['student_id'] != null).toList();

          final int srvCount = int.tryParse('${data['students_count'] ?? parsedStudents.length}') ??
              parsedStudents.length;
          final int liveConnected = 1 + _remoteUsers.length;

          setState(() {
            if (sName != null && sName.isNotEmpty && !sName.contains('???')) {
              _displaySheikhName = sName;
            }
            final catName = data['category']?['name']?.toString() ?? '';
            if (catName.isNotEmpty && !_manualMushafOverride) {
              _applyAutoPresetForCircleText('${widget.circleTitle} $catName');
            }
            _enrolledStudents = parsedStudents;
            _subscribersCount = srvCount > liveConnected ? srvCount : liveConnected;
            if (data['capacity'] != null) {
              _capacity = int.tryParse('${data['capacity']}') ?? _capacity;
            }
            if (data['allow_recording'] == true) {
              _allowRecordingAuto = true;
            }
            _requiresApproval = data['requires_approval'] == true;
          });
        }
      }
    } catch (e) {
      if (!silent && mounted && !_isDisposed) {
        AppFeedback.showError(context, 'جلب تفاصيل الحلقة', e);
      }
    }
  }

  Future<void> _loadServerAppreciations() async {
    if (widget.classRoomId == null || _isDisposed) return;
    try {
      final res = await _apiClient.getClassAppreciations(widget.classRoomId!);
      if (res.statusCode == 200 && res.data != null && mounted && !_isDisposed) {
        final List items = res.data['data'] ?? [];
        setState(() {
          for (final item in items) {
            final int? sid = int.tryParse('${item['student_id'] ?? ''}');
            if (sid == null) continue;
            final String msg = item['message']?.toString() ?? '';
            final String status = msg.contains('[غياب]')
                ? 'absent'
                : (msg.contains('[لم يُسمّع]') ? 'not_recited' : 'present');
            _studentEvaluations[sid] = {
              'student_id': sid,
              'type': item['type']?.toString() ?? 'thank',
              'message': msg,
              'attendance_status': status,
              'scoreText': _extractScoreFromMessage(msg),
              'savedOnServer': true,
            };
          }
        });
      }
    } catch (_) {}
  }

  String _extractScoreFromMessage(String msg) {
    if (msg.contains('[غياب]')) return 'غائب ❌';
    if (msg.contains('[لم يُسمّع]')) return 'لم يُسمّع ⚠️';
    final match = RegExp(r'(\d+(?:\.\d+)?)\s*/\s*10').firstMatch(msg);
    if (match != null) return '${match.group(1)}/10';
    return 'تم التقييم';
  }

  /// جلب الرسائل الحقيقية من السيرفر ومزامنتها
  Future<void> _loadServerMessages({bool isPoll = false}) async {
    if (widget.classRoomId == null || !mounted || _isDisposed) return;
    try {
      final res = await _apiClient.getClassMessages(widget.classRoomId!);
      if (!mounted || _isDisposed) return;
      if (res.statusCode == 200 && res.data != null) {
        final List items = res.data['data'] ?? [];
        if (mounted && !_isDisposed) {
          final List<Map<String, dynamic>> parsed = items.map<Map<String, dynamic>>((msg) {
            final senderObj = msg['sender'] ?? msg['user'] ?? {};
            final senderId = int.tryParse('${senderObj['id'] ?? ''}');
            final senderName = senderObj['name']?.toString() ?? 'مستخدم';
            final text = msg['message']?.toString() ?? '';
            final time = msg['created_at_human']?.toString() ?? msg['created_at']?.toString() ?? '';
            final isMe = (_currentUserId != null && senderId != null && senderId == _currentUserId);
            return {
              'id': msg['id'],
              'sender': senderName,
              'role': senderObj['user_type']?.toString() ?? senderObj['type']?.toString() ?? 'student',
              'message': text,
              'image_url': (msg['image_url'] ?? '').toString(),
              'time': time,
              'isMe': isMe,
            };
          }).toList();

          if (parsed.length != _messages.length ||
              (parsed.isNotEmpty && _messages.isNotEmpty && parsed.last['id'] != _messages.last['id'])) {
            setState(() {
              _messages
                ..clear()
                ..addAll(parsed);
            });
            _scrollToBottom();
          }
        }
      }
    } catch (e) {
      if (!isPoll && !_msgLoadErrorShown && mounted && !_isDisposed) {
        _msgLoadErrorShown = true;
        AppFeedback.showError(context, 'تحديث رسائل الشات من السيرفر', e);
      } else if (isPoll && mounted && !_isDisposed) {
        setState(() {
          _roomDiagnosticStatus = '⚠️ تعذر تحديث الشات: ${AppFeedback.formatError(e)}';
        });
      }
    }
  }

  void _scrollToBottom() {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (_chatScrollController.hasClients) {
        _chatScrollController.animateTo(
          _chatScrollController.position.maxScrollExtent,
          duration: const Duration(milliseconds: 250),
          curve: Curves.easeOut,
        );
      }
    });
  }

  void _startTimer() {
    _callTimer = Timer.periodic(const Duration(seconds: 1), (t) {
      if (mounted) {
        setState(() {
          _callSeconds++;
          if (_activeEvalStudentId != null) {
            _studentTurnSeconds++;
          }
        });
      }
    });
  }

  @override
  void dispose() {
    _isDisposed = true;
    WidgetsBinding.instance.removeObserver(this);
    ExamLockService.instance.setSecureScreen(false);
    ExamLockService.instance.stopLockTask();
    ZegoExpressEngine.onRoomStateUpdate = null;
    _callTimer?.cancel();
    _recordTimer?.cancel();
    _messagesPollTimer?.cancel();
    _messageController.dispose();
    _chatScrollController.dispose();
    _destroyZego();
    super.dispose();
  }

  Future<void> _startMixedAudioRecording({bool silentIfNotReady = false}) async {
    if (_isRecording || _isRecordingBusy) return;
    if (!_isPublishing && _remoteStreams.isEmpty) {
      if (!silentIfNotReady && mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text('⚠️ ابدأ المكالمة المباشرة أولاً ليتم التقاط الصوت المختلط', style: TextStyle(fontFamily: 'Dubai')),
            backgroundColor: Colors.orange,
          ),
        );
      }
      return;
    }

    _isRecordingBusy = true;
    try {
      await _audioRecorder.startRecording(roomId: widget.roomId);
      _recordTimer?.cancel();
      _recordedSeconds = 0;
      _recordTimer = Timer.periodic(const Duration(seconds: 1), (_) {
        if (mounted) setState(() => _recordedSeconds++);
      });
      if (mounted) {
        setState(() => _isRecording = true);
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Row(
              children: [
                Icon(Icons.fiber_manual_record, color: Colors.red, size: 18),
                SizedBox(width: 8),
                Expanded(
                  child: Text(
                    'جاري تسجيل صوت الحلقة المختلط (الشيخ + الطلاب) 🔴',
                    style: TextStyle(fontFamily: 'Dubai'),
                  ),
                ),
              ],
            ),
            backgroundColor: Color(0xFF191919),
            duration: Duration(seconds: 2),
          ),
        );
      }
    } catch (e) {
      if (mounted) {
        AppFeedback.showError(context, 'بدء تسجيل الصوت المختلط', e);
      }
    } finally {
      _isRecordingBusy = false;
    }
  }

  Future<String?> _stopMixedAudioRecording() async {
    if (!_isRecording) return _pendingRecordingPath;
    _recordTimer?.cancel();
    if (mounted) setState(() => _isRecording = false);
    final path = await _audioRecorder.stopRecording();
    if (path != null) {
      _pendingRecordingPath = path;
    }
    return path;
  }

  Future<String?> _uploadRecordingToServer({bool keepOpen = false}) async {
    await _stopMixedAudioRecording();
    final localPath = _pendingRecordingPath;
    if (localPath == null || widget.classRoomId == null) {
      return _uploadedRecordUrl ?? localPath;
    }

    double uploadProgress = 0.0;
    void Function(void Function())? updateDialogState;
    BuildContext? dialogCtx;

    if (mounted && !keepOpen) {
      showDialog(
        context: context,
        barrierDismissible: false,
        builder: (_) => StatefulBuilder(
          builder: (dCtx, setDlgState) {
            dialogCtx = dCtx;
            updateDialogState = setDlgState;
            final pct = (uploadProgress * 100).clamp(0, 100).toInt();
            return AlertDialog(
              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
              content: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  const CircularProgressIndicator(color: Color(0xFF00875A)),
                  const SizedBox(height: 14),
                  const Text(
                    'جاري رفع تسجيل الحلقة الصوتية إلى السيرفر...',
                    textAlign: TextAlign.center,
                    style: TextStyle(fontFamily: 'Dubai', fontWeight: FontWeight.bold, fontSize: 14),
                  ),
                  const SizedBox(height: 10),
                  LinearProgressIndicator(
                    value: uploadProgress > 0 ? uploadProgress : null,
                    backgroundColor: Colors.grey.shade200,
                    valueColor: const AlwaysStoppedAnimation<Color>(Color(0xFF00875A)),
                  ),
                  const SizedBox(height: 6),
                  Text(
                    '$pct%',
                    style: const TextStyle(fontFamily: 'Dubai', fontSize: 12, fontWeight: FontWeight.bold, color: Color(0xFF00875A)),
                  ),
                ],
              ),
            );
          },
        ),
      );
    }

    try {
      final res = await _apiClient.saveClassRecording(
        widget.classRoomId!,
        filePath: localPath,
        keepOpen: keepOpen,
        onProgress: (sent, total) {
          if (total > 0) {
            uploadProgress = sent / total;
            updateDialogState?.call(() {});
          }
        },
      );
      if (res.statusCode == 200 || res.statusCode == 201) {
        final serverUrl = res.data?['data']?['record_url']?.toString();
        if (serverUrl != null && serverUrl.isNotEmpty) {
          _uploadedRecordUrl = serverUrl;
        }
        await _audioRecorder.deleteLocalFile(localPath);
        _pendingRecordingPath = null;
      }
    } catch (e) {
      if (mounted) {
        AppFeedback.showError(context, 'رفع تسجيل الحلقة للسيرفر', e);
      }
    } finally {
      if (dialogCtx != null && dialogCtx!.mounted) {
        Navigator.of(dialogCtx!).pop();
      }
    }
    return _uploadedRecordUrl ?? _pendingRecordingPath;
  }

  Future<void> _completeAndEndSession() async {
    await _stopMixedAudioRecording();

    if (widget.classRoomId != null) {
      _hasEndedClass = true;
      try {
        await _apiClient.endClass(
          widget.classRoomId!,
          recordUrl: _uploadedRecordUrl,
          liveCount: _remoteUsers.length,
        );
      } catch (_) {}
    }

    final finalRecordUrl = await _uploadRecordingToServer(keepOpen: false);

    await UserChaptersService.instance.endAndSaveChapter(
      roomId: widget.roomId,
      title: widget.circleTitle,
      durationFormatted: _formatCallTimer(_callSeconds > 0 ? _callSeconds : 150),
      recordUrl: finalRecordUrl,
    );
  }

  Future<void> _toggleRecording() async {
    if (_isRecordingBusy) return;
    if (!_isRecording) {
      await _startMixedAudioRecording();
      return;
    }

    _isRecordingBusy = true;
    try {
      final path = await _stopMixedAudioRecording();
      if (!mounted) return;
      if (path == null) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text('⚠️ لم يتم التقاط بيانات صوتية كافية أثناء التسجيل', style: TextStyle(fontFamily: 'Dubai')),
            backgroundColor: Colors.orange,
          ),
        );
        return;
      }

      if (widget.classRoomId != null) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text('جاري رفع التسجيل الصوتي إلى السيرفر...', style: TextStyle(fontFamily: 'Dubai')),
            backgroundColor: Color(0xFF191919),
            duration: Duration(seconds: 2),
          ),
        );
        final url = await _uploadRecordingToServer(keepOpen: true);
        if (mounted && url != null && url.startsWith('http')) {
          ScaffoldMessenger.of(context).showSnackBar(
            const SnackBar(
              content: Row(
                children: [
                  Icon(Icons.cloud_done_rounded, color: Color(0xFF00875A), size: 18),
                  SizedBox(width: 8),
                  Expanded(
                    child: Text(
                      'تم حفظ ورفع التسجيل على السيرفر، وسيتاح للمشتركين بعد انتهاء الحلقة',
                      style: TextStyle(fontFamily: 'Dubai'),
                    ),
                  ),
                ],
              ),
              backgroundColor: Color(0xFF191919),
              duration: Duration(seconds: 3),
            ),
          );
        }
      } else {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text('تم حفظ التسجيل مؤقتاً وسيتاح بعد انتهاء الجلسة', style: TextStyle(fontFamily: 'Dubai')),
            backgroundColor: Color(0xFF191919),
            duration: Duration(seconds: 2),
          ),
        );
      }
    } finally {
      _isRecordingBusy = false;
    }
  }

  List<Map<String, dynamic>> _getMergedParticipantsList() {
    final List<Map<String, dynamic>> list = [];
    final Set<int> seenUserIds = {};
    final Set<String> seenNames = {};

    bool isOnlineByIdsOrName(int? uid, String name) {
      if (_currentUserId != null && uid == _currentUserId) return true;
      for (final entry in _remoteUsers.entries) {
        if (uid != null && entry.key.startsWith('u_${uid}_')) return true;
        if (name.isNotEmpty && entry.value.trim() == name.trim()) return true;
      }
      return false;
    }

    for (final s in _enrolledStudents) {
      final int? sid = s['student_id'] as int?;
      final int? uid = s['user_id'] as int?;
      final String name = (s['name'] ?? 'طالب').toString();
      if (uid != null) seenUserIds.add(uid);
      seenNames.add(name.trim());
      list.add({
        'student_id': sid,
        'user_id': uid,
        'name': name,
        'isOnline': isOnlineByIdsOrName(uid, name),
        'handRaised': (uid != null && _raisedHands.containsKey(uid)) ||
            (sid != null && _raisedHands.containsKey(sid)),
        'raisedAt': _raisedHands[uid] ?? _raisedHands[sid],
        'violations': _studentViolations[uid] ?? _studentViolations[sid] ?? 0,
        'evaluation': sid != null ? _studentEvaluations[sid] : null,
      });
    }

    // أي متصل عبر Zego لم يظهر بعد في students من السيرفر
    for (final entry in _remoteUsers.entries) {
      int? parsedUid;
      final match = RegExp(r'^u_(\d+)_').firstMatch(entry.key);
      if (match != null) parsedUid = int.tryParse(match.group(1)!);
      final name = entry.value.isNotEmpty ? entry.value : 'مشارك';
      if (parsedUid != null && seenUserIds.contains(parsedUid)) continue;
      if (seenNames.contains(name.trim())) continue;
      seenNames.add(name.trim());
      list.add({
        'student_id': parsedUid,
        'user_id': parsedUid,
        'name': name,
        'isOnline': true,
        'handRaised': parsedUid != null && _raisedHands.containsKey(parsedUid),
        'raisedAt': parsedUid != null ? _raisedHands[parsedUid] : null,
        'violations': parsedUid != null ? (_studentViolations[parsedUid] ?? 0) : 0,
        'evaluation': parsedUid != null ? _studentEvaluations[parsedUid] : null,
      });
    }

    // وضع الطالب الحالي إن لم يكن مضافاً بعد
    if (_currentUserId != null && !seenUserIds.contains(_currentUserId)) {
      list.insert(0, {
        'student_id': _currentUserId,
        'user_id': _currentUserId,
        'name': _currentUserName,
        'isOnline': true,
        'handRaised': _isHandRaised,
        'raisedAt': _raisedHands[_currentUserId],
        'violations': _studentAppLeaveCount,
        'evaluation': _studentEvaluations[_currentUserId],
      });
    }

    // ترتيب القائمة: رافعو الأيدي ✋ أولاً بالترتيب الزمني ثم المتصلون ثم الباقون
    list.sort((a, b) {
      final bool ha = a['handRaised'] == true;
      final bool hb = b['handRaised'] == true;
      if (ha != hb) return ha ? -1 : 1;
      if (ha && hb) {
        final da = a['raisedAt'] as DateTime?;
        final db = b['raisedAt'] as DateTime?;
        if (da != null && db != null) return da.compareTo(db);
      }
      final bool oa = a['isOnline'] == true;
      final bool ob = b['isOnline'] == true;
      if (oa != ob) return oa ? -1 : 1;
      return 0;
    });

    return list;
  }

  Future<void> _sendRoomCommand(Map<String, dynamic> cmd) async {
    try {
      await ZegoExpressEngine.instance.sendBroadcastMessage(
        widget.roomId,
        '$_cmdPrefix${jsonEncode(cmd)}',
      );
    } catch (_) {}
  }

  void _handleRoomCommand(Map<String, dynamic> cmd, String senderName) {
    if (!mounted || _isDisposed) return;
    final String type = (cmd['cmd'] ?? '').toString();
    switch (type) {
      case 'hand_raise':
        final int? uid = int.tryParse('${cmd['user_id'] ?? ''}');
        final bool raised = cmd['raised'] == true;
        final String name = (cmd['name'] ?? senderName).toString();
        setState(() {
          if (uid != null) {
            if (raised) {
              _raisedHands[uid] = DateTime.now();
            } else {
              _raisedHands.remove(uid);
            }
          }
        });
        if (widget.isSheikh && raised) {
          AppFeedback.showSuccess(context, '✋ الطالب $name يرفع يده لطلب التسميع');
        }
        break;

      case 'mic_permission':
        final int? targetUid = int.tryParse('${cmd['target_user_id'] ?? ''}');
        final bool approved = cmd['approved'] == true;
        if (!_canOrganizeRoom && targetUid != null && targetUid == _currentUserId) {
          setState(() {
            _isStudentMicApproved = approved;
            _isMicMuted = !approved;
            if (approved) _isHandRaised = false;
          });
          try {
            ZegoExpressEngine.instance.muteMicrophone(_isMicMuted);
            ZegoExpressEngine.instance.mutePublishStreamAudio(_isMicMuted);
          } catch (_) {}
          if (approved) {
            AppFeedback.showSuccess(context, '🎙️ تم فتح المايك لك الآن للتلاوة');
          } else {
            AppFeedback.showError(context, 'صلاحية الصوت', 'تم كتم المايك من قِبل منظّم/مشرف الحلقة');
          }
        }
        break;

      case 'kick_user':
        final int? targetUid = int.tryParse('${cmd['target_user_id'] ?? ''}');
        if (!_isAdminOrSupervisor && targetUid != null && targetUid == _currentUserId) {
          _handleForcedKickFromRoom();
        }
        break;

      case 'mute_all':
        if (!_canOrganizeRoom) {
          setState(() {
            _isStudentMicApproved = false;
            _isMicMuted = true;
          });
          try {
            ZegoExpressEngine.instance.muteMicrophone(true);
            ZegoExpressEngine.instance.mutePublishStreamAudio(true);
          } catch (_) {}
          AppFeedback.showSuccess(context, '🔇 قام منظّم/مشرف الحلقة بكتم الجميع للاستماع');
        }
        break;

      case 'camera_lock':
        final bool camAllowed = cmd['allowed'] == true;
        if (!_canOrganizeRoom) {
          setState(() {
            _allowStudentsCamera = camAllowed;
            if (!camAllowed) {
              _isCameraAllowedByHost = false;
              _isCameraOn = false;
              _isVoiceOnly = true;
              _localVideoWidget = null;
              _localViewID = null;
            } else {
              _isCameraLockedByHost = false;
            }
          });
          if (!camAllowed) {
            try {
              ZegoExpressEngine.instance.enableCamera(false);
              ZegoExpressEngine.instance.stopPreview();
            } catch (_) {}
            AppFeedback.showError(context, 'صلاحية الكاميرا', '📷 أغلق مشرف/شيخ الحلقة الكاميرا عن جميع المشاركين');
          } else {
            AppFeedback.showSuccess(context, '📷 سمح مشرف/شيخ الحلقة بفتح الكاميرا للمشاركين');
          }
        }
        break;

      case 'camera_user':
        final int? targetCamUid = int.tryParse('${cmd['target_user_id'] ?? ''}');
        final bool locked = cmd['locked'] == true;
        final bool allowed = cmd['allowed'] == true || !locked;
        if (!_canOrganizeRoom && targetCamUid != null && targetCamUid == _currentUserId) {
          setState(() {
            _isCameraLockedByHost = locked;
            _isCameraAllowedByHost = !locked && allowed;
            if (locked) {
              _isCameraOn = false;
              _isVoiceOnly = true;
              _localVideoWidget = null;
              _localViewID = null;
            }
          });
          if (locked) {
            try {
              ZegoExpressEngine.instance.enableCamera(false);
              ZegoExpressEngine.instance.stopPreview();
            } catch (_) {}
            AppFeedback.showError(context, 'صلاحية الكاميرا', '📷 قام مشرف/شيخ الحلقة بقفل الكاميرا لديك');
          } else {
            AppFeedback.showSuccess(context, '📷 أذن لك مشرف/شيخ الحلقة بفتح الكاميرا الآن');
          }
        }
        break;

      case 'queue_update':
        final rawIds = (cmd['waiting_ids'] as List?) ?? [];
        setState(() {
          _queueCurrentSpeakerName = cmd['current_name']?.toString();
          _queueWaitingUserIds = rawIds
              .map((e) => int.tryParse('$e') ?? 0)
              .where((id) => id > 0)
              .toList();
        });
        break;

      case 'mushaf_lock':
        final bool allowed = cmd['allowed'] == true;
        final int surah = int.tryParse('${cmd['surah'] ?? _syncedMushafSurah}') ?? _syncedMushafSurah;
        if (!_canOrganizeRoom) {
          setState(() {
            _allowStudentsMushaf = allowed;
            _syncedMushafSurah = surah.clamp(1, 114);
            if (cmd.containsKey('tab')) {
              _syncedContentTab = int.tryParse('${cmd['tab'] ?? 0}') ?? 0;
            }
          });
          if (!allowed && _isMushafSheetOpen && Navigator.of(context).canPop()) {
            Navigator.of(context).pop();
            AppFeedback.showError(context, 'قفل المحتوى', 'تم إغلاق المصحف والكتب الآن للتسميع غيباً');
          }
        }
        break;

      case 'library_sync':
        if (!widget.isSheikh) {
          final bool allowed = cmd['allowed'] == true;
          final int? hl = int.tryParse('${cmd['highlighted_line'] ?? ''}');
          setState(() {
            _allowStudentsMushaf = allowed;
            _syncedContentTab = 1;
            _syncedBookTitle = cmd['title']?.toString();
            _syncedBookChapter = cmd['chapter']?.toString();
            _syncedBookText = cmd['text']?.toString();
            _syncedHighlightedLine = hl;
          });
          if (allowed && _syncedBookTitle != null && hl == null) {
            AppFeedback.showSuccess(context, '📚 فتح الشيخ شرح: $_syncedBookTitle');
          }
        }
        break;

      case 'strict_mode':
        final bool enabled = cmd['enabled'] == true;
        if (!widget.isSheikh) {
          setState(() {
            _strictExamMode = enabled;
            if (enabled) {
              _allowStudentsMushaf = false;
              _isPipMode = false;
              _isScreenSharing = false;
            }
          });
          ExamLockService.instance.setSecureScreen(enabled);
          if (enabled) {
            ExamLockService.instance.startLockTask();
            if (_isMushafSheetOpen && Navigator.of(context).canPop()) {
              Navigator.of(context).pop();
            }
            AppFeedback.showError(
              context,
              'وضع المراقبة المشدد 🔒',
              'فعّل الشيخ وضع التسميع المشدد: يُمنع مغادرة التطبيق أو فتح المصحف',
            );
          } else {
            ExamLockService.instance.stopLockTask();
            AppFeedback.showSuccess(context, 'تم إنهاء وضع المراقبة المشدد');
          }
        }
        break;

      case 'student_left_app':
        final int? uid = int.tryParse('${cmd['user_id'] ?? ''}');
        final int cnt = int.tryParse('${cmd['count'] ?? 1}') ?? 1;
        final String name = (cmd['name'] ?? senderName).toString();
        if (widget.isSheikh) {
          if (uid != null) setState(() => _studentViolations[uid] = cnt);
          AppFeedback.showError(context, 'تنبيه مراقبة', '⚠️ الطالب $name غادر شاشة التطبيق الآن (مخالفة $cnt)');
        }
        break;

      case 'student_returned_app':
        final int secs = int.tryParse('${cmd['seconds'] ?? 0}') ?? 0;
        final String name = (cmd['name'] ?? senderName).toString();
        if (widget.isSheikh) {
          AppFeedback.showError(context, 'عودة الطالب', '⚠️ عاد الطالب $name بعد الخروج لمدة $secs ثانية');
        }
        break;

      case 'student_camera_off':
        final String name = (cmd['name'] ?? senderName).toString();
        if (widget.isSheikh) {
          AppFeedback.showError(context, 'تنبيه الكاميرا', '📷 أغلق الطالب $name الكاميرا أثناء دوره');
        }
        break;

      case 'student_eval_result':
        final int? targetUid = int.tryParse('${cmd['target_user_id'] ?? ''}');
        final String scoreText = (cmd['score'] ?? '').toString();
        if (!widget.isSheikh && targetUid != null && targetUid == _currentUserId) {
          AppFeedback.showSuccess(context, '🌟 اعتمد الشيخ تقييم تلاوتك: $scoreText');
        }
        break;
    }
  }

  void _toggleHandRaise() {
    setState(() => _isHandRaised = !_isHandRaised);
    _sendRoomCommand({
      'cmd': 'hand_raise',
      'user_id': _currentUserId,
      'name': _currentUserName,
      'raised': _isHandRaised,
    });
    AppFeedback.showSuccess(
      context,
      _isHandRaised ? '✋ تم رفع يدك لطلب التسميع عند الشيخ' : 'تم خفض اليد',
    );
  }

  void _toggleStudentsMushaf([bool? forceVal]) {
    final next = forceVal ?? !_allowStudentsMushaf;
    setState(() {
      _manualMushafOverride = true;
      _allowStudentsMushaf = next;
    });
    _sendRoomCommand({
      'cmd': 'mushaf_lock',
      'allowed': next,
      'surah': _syncedMushafSurah,
    });
    AppFeedback.showSuccess(
      context,
      next ? '📖 تم فتح المصحف للطلاب' : '🔒 تم قفل المصحف عن الطلاب للتسميع غيباً',
    );
  }

  void _toggleStrictMode([bool? forceVal]) {
    final next = forceVal ?? !_strictExamMode;
    setState(() {
      _strictExamMode = next;
      if (next) _allowStudentsMushaf = false;
    });
    _sendRoomCommand({'cmd': 'strict_mode', 'enabled': next});
    AppFeedback.showSuccess(
      context,
      next ? '🔒 تم تفعيل وضع المراقبة المشدد للطلاب' : 'تم إيقاف وضع المراقبة المشدد',
    );
  }

  void _muteAllStudents() {
    _sendRoomCommand({'cmd': 'mute_all'});
    AppFeedback.showSuccess(context, '🔇 تم إرسال أمر كتم جميع الطلاب');
  }

  void _toggleStudentsCameraLock({bool? forceAllow}) {
    if (!_canOrganizeRoom) return;
    final nextAllow = forceAllow ?? !_allowStudentsCamera;
    setState(() {
      _allowStudentsCamera = nextAllow;
      if (!nextAllow) {
        _cameraAllowedUserIds.clear();
      } else {
        _cameraLockedUserIds.clear();
      }
    });
    _sendRoomCommand({'cmd': 'camera_lock', 'allowed': nextAllow});
    AppFeedback.showSuccess(
      context,
      nextAllow ? '📷 تم السماح للطلاب بفتح الكاميرا' : '📷🚫 تم قفل الكاميرا عن جميع الطلاب',
    );
  }

  Future<void> _setParticipantCameraLock(int targetUid, String name, {required bool lock}) async {
    if (!_canOrganizeRoom) return;
    setState(() {
      if (lock) {
        _cameraLockedUserIds.add(targetUid);
        _cameraAllowedUserIds.remove(targetUid);
      } else {
        _cameraLockedUserIds.remove(targetUid);
        _cameraAllowedUserIds.add(targetUid);
      }
    });
    await _sendRoomCommand({
      'cmd': 'camera_user',
      'target_user_id': targetUid,
      'locked': lock,
      'allowed': !lock,
    });
    if (mounted) {
      AppFeedback.showSuccess(
        context,
        lock ? '📷🚫 تم قفل الكاميرا عن "$name"' : '📷 تم منح الإذن لـ "$name" بفتح الكاميرا',
      );
    }
  }

  Future<void> _handleForcedKickFromRoom() async {
    if (_isDisposed) return;
    try {
      if (_isPublishing) {
        await ZegoExpressEngine.instance.stopPublishingStream();
        _isPublishing = false;
      }
      await ZegoExpressEngine.instance.stopPreview();
      await ZegoExpressEngine.instance.logoutRoom(widget.roomId);
    } catch (_) {}
    if (!mounted) return;
    if (_isMushafSheetOpen && Navigator.of(context).canPop()) {
      Navigator.of(context).pop();
    }
    AppFeedback.showError(
      context,
      'إخراج من الحلقة',
      'تم إخراجك من الحلقة من قِبل مشرف أو منظّم الحلقة.',
    );
    if (Navigator.of(context).canPop()) {
      Navigator.of(context).pop();
    }
  }

  Future<void> _muteOrUnmuteParticipant(int targetUid, String name, {required bool mute}) async {
    await _sendRoomCommand({
      'cmd': 'mic_permission',
      'target_user_id': targetUid,
      'approved': !mute,
    });
    if (mounted) {
      AppFeedback.showSuccess(
        context,
        mute ? '🔇 تم كتم صوت "$name"' : '🎙️ تم السماح لـ "$name" بفتح المايك',
      );
    }
  }

  Future<void> _confirmKickParticipant(BuildContext sheetCtx, int targetUid, String name) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (dCtx) => Directionality(
        textDirection: TextDirection.rtl,
        child: AlertDialog(
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
          title: const Text('إخراج مشارك من الحلقة', style: TextStyle(fontFamily: 'Dubai', fontWeight: FontWeight.bold)),
          content: Text('هل تريد إخراج "$name" من هذه الحلقة الآن؟', style: const TextStyle(fontFamily: 'Dubai')),
          actions: [
            TextButton(onPressed: () => Navigator.pop(dCtx, false), child: const Text('إلغاء')),
            ElevatedButton(
              style: ElevatedButton.styleFrom(backgroundColor: Colors.red.shade700, foregroundColor: Colors.white),
              onPressed: () => Navigator.pop(dCtx, true),
              child: const Text('طرد من الحلقة', style: TextStyle(fontFamily: 'Dubai', fontWeight: FontWeight.bold)),
            ),
          ],
        ),
      ),
    );
    if (confirmed != true) return;
    await _sendRoomCommand({
      'cmd': 'kick_user',
      'target_user_id': targetUid,
      'target_name': name,
    });
    if (widget.classRoomId != null) {
      try {
        await _apiClient.kickRoomMember(classId: widget.classRoomId!, targetUserId: targetUid);
      } catch (_) {}
    }
    setState(() {
      _enrolledStudents.removeWhere((s) => s['user_id'] == targetUid || s['student_id'] == targetUid);
      _remoteUsers.removeWhere((k, _) => k == '$targetUid' || k.endsWith('_$targetUid'));
    });
    if (sheetCtx.mounted) Navigator.pop(sheetCtx);
    if (mounted) {
      AppFeedback.showSuccess(context, '🚪 تم إخراج "$name" من الحلقة');
    }
  }

  Future<void> _openRoomMushaf() async {
    if (!_canOrganizeRoom && (!_allowStudentsMushaf || _strictExamMode)) {
      AppFeedback.showError(
        context,
        'المحتوى مقفول 🔒',
        'قام مشرف الحلقة بإغلاق المصحف والكتب أثناء التسميع غيباً',
      );
      return;
    }
    _isMushafSheetOpen = true;
    await showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      constraints: const BoxConstraints(maxWidth: double.infinity),
      backgroundColor: Colors.transparent,
      builder: (_) => RoomMushafSheet(
        initialTabIndex: _syncedContentTab,
        initialSurah: _syncedMushafSurah,
        initialBookTitle: _syncedBookTitle,
        initialBookChapter: _syncedBookChapter,
        initialBookText: _syncedBookText,
        initialHighlightedLine: _syncedHighlightedLine,
        isSheikh: _canOrganizeRoom,
        initialAllowedForStudents: _allowStudentsMushaf,
        onSurahChanged: (surahNum) {
          setState(() {
            _syncedContentTab = 0;
            _syncedMushafSurah = surahNum;
          });
          if (_canOrganizeRoom) {
            _sendRoomCommand({
              'cmd': 'mushaf_lock',
              'allowed': _allowStudentsMushaf,
              'surah': surahNum,
              'tab': 0,
            });
          }
        },
        onLibrarySynced: (title, chapter, text, hl) {
          setState(() {
            _syncedContentTab = 1;
            _syncedBookTitle = title;
            _syncedBookChapter = chapter;
            _syncedBookText = text;
            _syncedHighlightedLine = hl;
          });
          if (_canOrganizeRoom) {
            _sendRoomCommand({
              'cmd': 'library_sync',
              'allowed': _allowStudentsMushaf,
              'title': title,
              'chapter': chapter,
              'text': text,
              'highlighted_line': hl,
            });
          }
        },
        onShareAttachment: _pickChatAttachment,
        onToggleAllowForStudents: (allowed) => _toggleStudentsMushaf(allowed),
      ),
    );
    _isMushafSheetOpen = false;
  }

  double get _currentEvalScore {
    final s = 10.0 - (_evalMajorErrors * 1.0) - (_evalHesitations * 0.5) - (_evalTajweedNotes * 0.25);
    return s < 0 ? 0.0 : s;
  }

  void _startEvaluatingStudent(Map<String, dynamic> student) {
    final int? sid = student['student_id'] as int?;
    final int? uid = student['user_id'] as int? ?? sid;
    final String name = (student['name'] ?? 'طالب').toString();
    if (sid == null) {
      AppFeedback.showError(context, 'تحديد الطالب', 'لا يوجد معرف للطالب على السيرفر بعد');
      return;
    }
    setState(() {
      _activeEvalStudentId = sid;
      _activeEvalStudentName = name;
      _studentTurnSeconds = 0;
      if (uid != null) _raisedHands.remove(uid);
      _raisedHands.remove(sid);
      final existing = _studentEvaluations[sid];
      _evalMajorErrors = existing?['majorErrors'] as int? ?? 0;
      _evalHesitations = existing?['hesitations'] as int? ?? 0;
      _evalTajweedNotes = existing?['tajweedNotes'] as int? ?? 0;
      _evalCustomNote = existing?['notes']?.toString() ?? '';
      _evalNextHomework = existing?['homework']?.toString() ?? '';
    });
    _sendRoomCommand({
      'cmd': 'mic_permission',
      'target_user_id': uid,
      'approved': true,
    });
  }

  void _callNextStudentInQueue() {
    final participants = _getMergedParticipantsList();
    if (participants.isEmpty) {
      AppFeedback.showError(context, 'طابور التسميع', 'لا يوجد طلاب في الغرفة حالياً');
      return;
    }

    final raisedList = participants.where((p) => p['handRaised'] == true).toList();
    final unevaluatedOnline = participants
        .where((p) => p['isOnline'] == true && p['evaluation'] == null && p['student_id'] != _activeEvalStudentId)
        .toList();
    final fallbackOnline = participants
        .where((p) => p['student_id'] != _activeEvalStudentId)
        .toList();

    final candidates = raisedList.isNotEmpty
        ? raisedList
        : (unevaluatedOnline.isNotEmpty ? unevaluatedOnline : fallbackOnline);

    if (candidates.isEmpty) {
      AppFeedback.showSuccess(context, 'تم الانتهاء من جميع الطلاب في الطابور');
      return;
    }

    final nextStudent = candidates.first;
    final nextUid = nextStudent['user_id'] as int? ?? nextStudent['student_id'] as int?;
    final waitingIds = candidates
        .skip(1)
        .map((p) => p['user_id'] as int? ?? p['student_id'] as int? ?? 0)
        .where((id) => id > 0)
        .toList();

    _muteAllStudents();
    _startEvaluatingStudent(nextStudent);
    setState(() {
      _queueCurrentSpeakerName = nextStudent['name']?.toString();
      _queueWaitingUserIds = waitingIds;
    });
    _sendRoomCommand({
      'cmd': 'queue_update',
      'current_uid': nextUid,
      'current_name': nextStudent['name']?.toString() ?? 'طالب',
      'waiting_ids': waitingIds,
    });
    AppFeedback.showSuccess(context, '🎙️ الدور الآن للطالب: ${nextStudent['name'] ?? 'طالب'}');
  }

  Future<void> _showEvalNoteDialog() async {
    final noteCtrl = TextEditingController(text: _evalCustomNote);
    final hwCtrl = TextEditingController(text: _evalNextHomework);
    final res = await showDialog<Map<String, String>>(
      context: context,
      builder: (ctx) => AlertDialog(
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
        title: Text(
          'ملاحظات والمقرر القادم — ${_activeEvalStudentName ?? ''}',
          textAlign: TextAlign.right,
          style: const TextStyle(fontFamily: 'Dubai', fontWeight: FontWeight.bold, fontSize: 15),
        ),
        content: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              TextField(
                controller: noteCtrl,
                maxLines: 2,
                textAlign: TextAlign.right,
                decoration: InputDecoration(
                  labelText: 'ملاحظات الشيخ والتجويد (اختياري)',
                  hintStyle: const TextStyle(fontFamily: 'Dubai', fontSize: 12),
                  border: OutlineInputBorder(borderRadius: BorderRadius.circular(12)),
                ),
              ),
              const SizedBox(height: 10),
              TextField(
                controller: hwCtrl,
                maxLines: 2,
                textAlign: TextAlign.right,
                decoration: InputDecoration(
                  labelText: 'المقرر القادم / الواجب (مثال: البقرة ١-٢٠)',
                  hintStyle: const TextStyle(fontFamily: 'Dubai', fontSize: 12),
                  border: OutlineInputBorder(borderRadius: BorderRadius.circular(12)),
                ),
              ),
            ],
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx),
            child: const Text('إلغاء', style: TextStyle(fontFamily: 'Dubai', color: Colors.grey)),
          ),
          ElevatedButton(
            style: ElevatedButton.styleFrom(backgroundColor: const Color(0xFF00875A)),
            onPressed: () => Navigator.pop(ctx, {
              'note': noteCtrl.text.trim(),
              'homework': hwCtrl.text.trim(),
            }),
            child: const Text('حفظ', style: TextStyle(fontFamily: 'Dubai', color: Colors.white)),
          ),
        ],
      ),
    );
    if (res != null && mounted) {
      setState(() {
        _evalCustomNote = res['note'] ?? '';
        _evalNextHomework = res['homework'] ?? '';
      });
    }
  }

  Future<void> _saveActiveStudentEvaluation() async {
    final int? sid = _activeEvalStudentId;
    final String studentName = _activeEvalStudentName ?? 'طالب';
    if (sid == null || _isSavingEval) return;

    final double score = _currentEvalScore;
    final String summary =
        'التقييم: ${score.toStringAsFixed(1)}/10 | أخطاء جلية: $_evalMajorErrors | تلعثم: $_evalHesitations | تجويد: $_evalTajweedNotes'
        '${_evalCustomNote.isNotEmpty ? ' | ملاحظات: $_evalCustomNote' : ''}'
        '${_evalNextHomework.isNotEmpty ? ' | المقرر القادم: $_evalNextHomework' : ''}';

    setState(() => _isSavingEval = true);
    bool savedOnServer = false;
    if (widget.classRoomId != null) {
      try {
        await _apiClient.sendAppreciation(widget.classRoomId!, {
          'appreciations': [
            {
              'student_id': sid,
              'type': score >= 7.0 ? 'thank' : 'warning',
              'message': summary,
            }
          ],
        });
        savedOnServer = true;
      } catch (e) {
        if (mounted) {
          AppFeedback.showError(context, 'حفظ تقييم الطالب على السيرفر', e);
        }
      }
    }

    if (!mounted) return;
    setState(() {
      _isSavingEval = false;
      _studentEvaluations[sid] = {
        'student_id': sid,
        'name': studentName,
        'score': score,
        'scoreText': '${score.toStringAsFixed(1)}/10',
        'majorErrors': _evalMajorErrors,
        'hesitations': _evalHesitations,
        'tajweedNotes': _evalTajweedNotes,
        'notes': _evalCustomNote,
        'homework': _evalNextHomework,
        'message': summary,
        'savedOnServer': savedOnServer,
      };
      if (savedOnServer) {
        _activeEvalStudentId = null;
        _activeEvalStudentName = null;
        _evalMajorErrors = 0;
        _evalHesitations = 0;
        _evalTajweedNotes = 0;
        _evalCustomNote = '';
        _evalNextHomework = '';
      }
    });

    if (savedOnServer) {
      _sendRoomCommand({
        'cmd': 'student_eval_result',
        'target_user_id': sid,
        'score': '${score.toStringAsFixed(1)}/10',
        'summary': summary,
      });
      setState(() => _studentTurnSeconds = 0);
      AppFeedback.showSuccess(
        context,
        'تم حفظ تقييم $studentName (${score.toStringAsFixed(1)}/10) — يمكنك اختيار الطالب التالي',
      );
    }
  }

  String _buildAttendanceMessage(String status) {
    if (status == 'absent') {
      return '[غياب] تغيّب الطالب عن حضور حلقة (${widget.circleTitle}) اليوم — يرجى متابعة ولي الأمر';
    }
    return '[لم يُسمّع] حضر الطالب حلقة (${widget.circleTitle}) ولم يُسمّع المقرر المطلوب — يرجى متابعة ولي الأمر';
  }

  Future<void> _markStudentAttendance(Map<String, dynamic> student, String status) async {
    final int? sid = student['student_id'] as int?;
    final String studentName = (student['name'] ?? 'طالب').toString();
    if (sid == null) {
      AppFeedback.showError(context, 'تسجيل الحضور', 'لا يوجد معرف للطالب على السيرفر بعد');
      return;
    }

    final String msg = _buildAttendanceMessage(status);
    final String badgeText = status == 'absent' ? 'غائب ❌' : 'لم يُسمّع ⚠️';
    bool savedOnServer = false;

    if (widget.classRoomId != null) {
      try {
        await _apiClient.sendAppreciation(widget.classRoomId!, {
          'appreciations': [
            {
              'student_id': sid,
              'type': 'warning',
              'message': msg,
            }
          ],
        });
        savedOnServer = true;
      } catch (e) {
        if (mounted) AppFeedback.showError(context, 'حفظ سجل الحضور والغياب', e);
      }
    }

    if (!mounted) return;
    setState(() {
      _studentEvaluations[sid] = {
        'student_id': sid,
        'name': studentName,
        'attendance_status': status,
        'type': 'warning',
        'message': msg,
        'scoreText': badgeText,
        'savedOnServer': savedOnServer,
      };
      if (_activeEvalStudentId == sid) {
        _activeEvalStudentId = null;
        _activeEvalStudentName = null;
      }
    });

    if (savedOnServer) {
      _sendRoomCommand({
        'cmd': 'student_eval_result',
        'target_user_id': sid,
        'score': badgeText,
        'summary': msg,
      });
      AppFeedback.showSuccess(
        context,
        status == 'absent'
            ? 'تم تسجيل غياب $studentName وإرسال تنبيه لولي الأمر ❌'
            : 'تم تسجيل أن $studentName لم يُسمّع وإرسال تنبيه لولي الأمر ⚠️',
      );
    }
  }

  Future<void> _batchRecordUnmarkedAttendance(List<Map<String, dynamic>> targets) async {
    if (targets.isEmpty || widget.classRoomId == null) return;
    final List<Map<String, dynamic>> payload = [];
    for (final s in targets) {
      final int? sid = s['student_id'] as int?;
      if (sid == null) continue;
      final String status = s['isOnline'] == true ? 'not_recited' : 'absent';
      final String msg = _buildAttendanceMessage(status);
      payload.add({
        'student_id': sid,
        'type': 'warning',
        'message': msg,
      });
      _studentEvaluations[sid] = {
        'student_id': sid,
        'name': (s['name'] ?? 'طالب').toString(),
        'attendance_status': status,
        'type': 'warning',
        'message': msg,
        'scoreText': status == 'absent' ? 'غائب ❌' : 'لم يُسمّع ⚠️',
        'savedOnServer': true,
      };
    }
    if (payload.isEmpty) return;
    try {
      await _apiClient.sendAppreciation(widget.classRoomId!, {
        'appreciations': payload,
      });
    } catch (_) {}
  }

  Future<void> _loadPendingJoinRequests() async {
    if (widget.classRoomId == null || !_canOrganizeRoom || _isDisposed) return;
    _isLoadingJoinRequests = true;
    try {
      final res = await _apiClient.getClassJoinRequests(widget.classRoomId!);
      if (res.statusCode == 200 && res.data is Map && res.data['data'] is List) {
        final raw = res.data['data'] as List;
        final parsed = raw
            .whereType<Map>()
            .map((e) => Map<String, dynamic>.from(e))
            .toList();
        if (mounted && !_isDisposed) {
          setState(() {
            _pendingJoinRequests = parsed;
          });
        }
      }
    } catch (_) {
    } finally {
      _isLoadingJoinRequests = false;
    }
  }

  Future<void> _showParticipantsAndEvaluateSheet() async {
    await _loadClassDetails(silent: true);
    if (_canOrganizeRoom) {
      await _loadPendingJoinRequests();
    }
    if (!mounted) return;

    await showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (bCtx) {
        return StatefulBuilder(
          builder: (ctx, setSheetState) {
            final participants = _getMergedParticipantsList();
            return Container(
              constraints: BoxConstraints(maxHeight: MediaQuery.of(ctx).size.height * 0.72),
              padding: EdgeInsets.fromLTRB(18, 12, 18, MediaQuery.of(ctx).viewPadding.bottom + 20),
              decoration: const BoxDecoration(
                color: Colors.white,
                borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
              ),
              child: SafeArea(
                top: false,
                child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Container(
                    width: 42,
                    height: 4,
                    decoration: BoxDecoration(color: Colors.grey.shade300, borderRadius: BorderRadius.circular(4)),
                  ),
                  const SizedBox(height: 12),
                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      IconButton(
                        icon: const Icon(Icons.refresh_rounded, color: Color(0xFF00875A)),
                        onPressed: () async {
                          await _loadClassDetails(silent: true);
                          await _loadServerAppreciations();
                          if (_canOrganizeRoom) {
                            await _loadPendingJoinRequests();
                          }
                          if (ctx.mounted) setSheetState(() {});
                        },
                      ),
                      Column(
                        crossAxisAlignment: CrossAxisAlignment.end,
                        children: [
                          Text(
                            'المشتركون في الحلقة (${participants.length} / $_capacity)',
                            style: const TextStyle(fontFamily: 'Dubai', fontWeight: FontWeight.bold, fontSize: 16),
                          ),
                          Text(
                            'متصل بالبث الآن: ${1 + _remoteUsers.length} | تم تقييمهم: ${_studentEvaluations.length}',
                            style: TextStyle(fontFamily: 'Dubai', fontSize: 11, color: Colors.grey.shade600),
                          ),
                        ],
                      ),
                    ],
                  ),
                  const Divider(),
                  if (_canOrganizeRoom) ...[
                    Padding(
                      padding: const EdgeInsets.only(bottom: 10),
                      child: Wrap(
                        spacing: 8,
                        runSpacing: 6,
                        alignment: WrapAlignment.center,
                        children: [
                          ActionChip(
                            avatar: Icon(
                              _allowStudentsMushaf ? Icons.menu_book_rounded : Icons.lock_outline,
                              size: 16,
                              color: _allowStudentsMushaf ? const Color(0xFF00875A) : Colors.deepOrange,
                            ),
                            label: Text(
                              _allowStudentsMushaf ? 'المصحف مفتوح للمشاركين' : 'المصحف مقفول عن المشاركين',
                              style: const TextStyle(fontFamily: 'Dubai', fontSize: 11, fontWeight: FontWeight.bold),
                            ),
                            onPressed: () {
                              _toggleStudentsMushaf();
                              setSheetState(() {});
                            },
                          ),
                          ActionChip(
                            avatar: const Icon(Icons.menu_book_outlined, size: 16, color: Color(0xFF00875A)),
                            label: const Text(
                              'عرض المصحف 📖',
                              style: TextStyle(fontFamily: 'Dubai', fontSize: 11, fontWeight: FontWeight.bold),
                            ),
                            onPressed: () {
                              Navigator.pop(bCtx);
                              _openRoomMushaf();
                            },
                          ),
                          if (widget.isSheikh)
                            ActionChip(
                              avatar: Icon(
                                Icons.security_rounded,
                                size: 16,
                                color: _strictExamMode ? Colors.red : Colors.grey.shade700,
                              ),
                              label: Text(
                                _strictExamMode ? 'وضع المراقبة: مُفعّل' : 'تفعيل المراقبة المشددة',
                                style: const TextStyle(fontFamily: 'Dubai', fontSize: 11, fontWeight: FontWeight.bold),
                              ),
                              onPressed: () {
                                _toggleStrictMode();
                                setSheetState(() {});
                              },
                            ),
                          ActionChip(
                            avatar: const Icon(Icons.volume_off_rounded, size: 16, color: Colors.black87),
                            label: const Text(
                              'كتم الجميع 🔇',
                              style: TextStyle(fontFamily: 'Dubai', fontSize: 11, fontWeight: FontWeight.bold),
                            ),
                            onPressed: _muteAllStudents,
                          ),
                          ActionChip(
                            avatar: Icon(
                              _allowStudentsCamera ? Icons.videocam_off_rounded : Icons.videocam_rounded,
                              size: 16,
                              color: _allowStudentsCamera ? Colors.red.shade700 : const Color(0xFF00875A),
                            ),
                            label: Text(
                              _allowStudentsCamera ? 'قفل الكاميرا عن الجميع 📷🚫' : 'السماح بالكاميرا للجميع 📷',
                              style: const TextStyle(fontFamily: 'Dubai', fontSize: 11, fontWeight: FontWeight.bold),
                            ),
                            onPressed: () {
                              _toggleStudentsCameraLock();
                              setSheetState(() {});
                            },
                          ),
                          if (widget.isSheikh)
                            ActionChip(
                              avatar: const Icon(Icons.skip_next_rounded, size: 16, color: Colors.white),
                              backgroundColor: const Color(0xFF00875A),
                              label: const Text(
                                'الطالب التالي 🎙️',
                                style: TextStyle(fontFamily: 'Dubai', fontSize: 11, fontWeight: FontWeight.bold, color: Colors.white),
                              ),
                              onPressed: () {
                                _callNextStudentInQueue();
                                setSheetState(() {});
                              },
                            ),
                        ],
                      ),
                    ),
                  ],
                  if (_canOrganizeRoom && (_pendingJoinRequests.isNotEmpty || _requiresApproval)) ...[
                    Container(
                      width: double.infinity,
                      margin: const EdgeInsets.only(bottom: 10),
                      padding: const EdgeInsets.all(12),
                      decoration: BoxDecoration(
                        color: const Color(0xFFFFF8E1),
                        borderRadius: BorderRadius.circular(14),
                        border: Border.all(color: Colors.amber.shade400),
                      ),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.end,
                        children: [
                          Row(
                            mainAxisAlignment: MainAxisAlignment.spaceBetween,
                            children: [
                              if (_isLoadingJoinRequests)
                                const SizedBox(
                                  width: 14,
                                  height: 14,
                                  child: CircularProgressIndicator(strokeWidth: 2),
                                )
                              else
                                Text(
                                  '${_pendingJoinRequests.length} طلب',
                                  style: TextStyle(
                                    fontFamily: 'Dubai',
                                    fontSize: 11,
                                    fontWeight: FontWeight.bold,
                                    color: Colors.amber.shade900,
                                  ),
                                ),
                              const Text(
                                '🔒 طلبات الدخول المعلّقة',
                                style: TextStyle(
                                  fontFamily: 'Dubai',
                                  fontSize: 13,
                                  fontWeight: FontWeight.bold,
                                  color: Color(0xFF6D4C00),
                                ),
                              ),
                            ],
                          ),
                          const SizedBox(height: 8),
                          if (_pendingJoinRequests.isEmpty)
                            Text(
                              'لا توجد طلبات معلّقة حالياً',
                              style: TextStyle(
                                fontFamily: 'Dubai',
                                fontSize: 11,
                                color: Colors.brown.shade600,
                              ),
                            )
                          else
                            ..._pendingJoinRequests.map((req) {
                              final int? reqUserId = int.tryParse('${req['user_id'] ?? req['student_id'] ?? ''}');
                              final String reqName = (req['name'] ?? 'طالب').toString();
                              final ageVal = req['age'];
                              final String subtitle = ageVal != null ? 'العمر: $ageVal سنة' : 'بانتظار موافقتك للدخول';
                              return Container(
                                margin: const EdgeInsets.only(top: 6),
                                padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
                                decoration: BoxDecoration(
                                  color: Colors.white,
                                  borderRadius: BorderRadius.circular(10),
                                  border: Border.all(color: Colors.amber.shade200),
                                ),
                                child: Row(
                                  children: [
                                    if (reqUserId != null) ...[
                                      InkWell(
                                        onTap: () async {
                                          try {
                                            await _apiClient.decideClassJoinRequest(
                                              classId: widget.classRoomId!,
                                              studentUserId: reqUserId,
                                              decision: 'reject',
                                            );
                                            if (mounted) {
                                              AppFeedback.showSuccess(context, 'تم رفض طلب $reqName');
                                            }
                                            await _loadPendingJoinRequests();
                                            await _loadClassDetails(silent: true);
                                            if (ctx.mounted) setSheetState(() {});
                                          } catch (e) {
                                            if (mounted) AppFeedback.showError(context, 'رفض الطلب', e);
                                          }
                                        },
                                        borderRadius: BorderRadius.circular(8),
                                        child: Container(
                                          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
                                          decoration: BoxDecoration(
                                            color: Colors.red.shade50,
                                            borderRadius: BorderRadius.circular(8),
                                            border: Border.all(color: Colors.red.shade300),
                                          ),
                                          child: Text(
                                            '❌ رفض',
                                            style: TextStyle(
                                              fontFamily: 'Dubai',
                                              fontSize: 11,
                                              fontWeight: FontWeight.bold,
                                              color: Colors.red.shade800,
                                            ),
                                          ),
                                        ),
                                      ),
                                      const SizedBox(width: 6),
                                      InkWell(
                                        onTap: () async {
                                          try {
                                            await _apiClient.decideClassJoinRequest(
                                              classId: widget.classRoomId!,
                                              studentUserId: reqUserId,
                                              decision: 'approve',
                                            );
                                            if (mounted) {
                                              AppFeedback.showSuccess(context, 'تم قبول $reqName بنجاح');
                                            }
                                            await _loadPendingJoinRequests();
                                            await _loadClassDetails(silent: true);
                                            if (ctx.mounted) setSheetState(() {});
                                          } catch (e) {
                                            if (mounted) AppFeedback.showError(context, 'قبول الطلب', e);
                                          }
                                        },
                                        borderRadius: BorderRadius.circular(8),
                                        child: Container(
                                          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
                                          decoration: BoxDecoration(
                                            color: const Color(0xFF00875A),
                                            borderRadius: BorderRadius.circular(8),
                                          ),
                                          child: const Text(
                                            '✅ قبول',
                                            style: TextStyle(
                                              fontFamily: 'Dubai',
                                              fontSize: 11,
                                              fontWeight: FontWeight.bold,
                                              color: Colors.white,
                                            ),
                                          ),
                                        ),
                                      ),
                                    ],
                                    const SizedBox(width: 8),
                                    Expanded(
                                      child: Column(
                                        crossAxisAlignment: CrossAxisAlignment.end,
                                        children: [
                                          Text(
                                            reqName,
                                            overflow: TextOverflow.ellipsis,
                                            style: const TextStyle(
                                              fontFamily: 'Dubai',
                                              fontSize: 12,
                                              fontWeight: FontWeight.bold,
                                            ),
                                          ),
                                          Text(
                                            subtitle,
                                            style: TextStyle(
                                              fontFamily: 'Dubai',
                                              fontSize: 10,
                                              color: Colors.grey.shade600,
                                            ),
                                          ),
                                        ],
                                      ),
                                    ),
                                  ],
                                ),
                              );
                            }),
                        ],
                      ),
                    ),
                  ],
                  if (participants.isEmpty)
                    Padding(
                      padding: const EdgeInsets.symmetric(vertical: 28),
                      child: Text(
                        'لا يوجد مشتركين منضمين لهذه الحلقة حتى الآن',
                        style: TextStyle(fontFamily: 'Dubai', fontSize: 13, color: Colors.grey.shade600),
                      ),
                    )
                  else
                    Flexible(
                      child: ListView.separated(
                        shrinkWrap: true,
                        itemCount: participants.length,
                        separatorBuilder: (_, __) => const SizedBox(height: 8),
                        itemBuilder: (_, idx) {
                          final student = participants[idx];
                          final int? sid = student['student_id'] as int?;
                          final int? targetUid = (student['user_id'] as int?) ?? sid;
                          final bool isSelfRow = targetUid != null && targetUid == _currentUserId;
                          final String name = (student['name'] ?? 'طالب').toString();
                          final bool isOnline = student['isOnline'] == true;
                          final bool handRaised = student['handRaised'] == true;
                          final int violations = student['violations'] as int? ?? 0;
                          final eval = student['evaluation'] as Map<String, dynamic>?;
                          final bool isCurrentlyEvaluating = sid != null && sid == _activeEvalStudentId;

                          return Directionality(
                            textDirection: TextDirection.rtl,
                            child: Container(
                              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
                              decoration: BoxDecoration(
                                color: isCurrentlyEvaluating
                                    ? const Color(0xFFE8F5E9)
                                    : (handRaised ? const Color(0xFFFFF8E1) : const Color(0xFFFAFAFA)),
                                borderRadius: BorderRadius.circular(14),
                                border: Border.all(
                                  color: isCurrentlyEvaluating
                                      ? const Color(0xFF00875A)
                                      : (handRaised ? Colors.amber.shade700 : Colors.grey.shade200),
                                ),
                              ),
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.stretch,
                                children: [
                                  // Top Row: Avatar + Full Name & Status + Primary Evaluation CTA
                                  Row(
                                    children: [
                                      CircleAvatar(
                                        radius: 18,
                                        backgroundColor: const Color(0xFF00875A).withOpacity(0.12),
                                        child: Text(
                                          name.isNotEmpty ? String.fromCharCode(name.runes.first) : 'ط',
                                          style: const TextStyle(
                                            fontFamily: 'Dubai',
                                            fontWeight: FontWeight.bold,
                                            color: Color(0xFF00875A),
                                          ),
                                        ),
                                      ),
                                      const SizedBox(width: 10),
                                      Expanded(
                                        child: GestureDetector(
                                          onTap: sid == null
                                              ? null
                                              : () {
                                                  Navigator.of(context).push(
                                                    MaterialPageRoute(
                                                      builder: (_) => StudentRecordScreen(
                                                        studentId: sid,
                                                        studentName: name,
                                                      ),
                                                    ),
                                                  );
                                                },
                                          child: Column(
                                            crossAxisAlignment: CrossAxisAlignment.start,
                                            children: [
                                              Text(
                                                '${handRaised ? '✋ ' : ''}$name',
                                                maxLines: 2,
                                                overflow: TextOverflow.ellipsis,
                                                style: const TextStyle(
                                                  fontFamily: 'Dubai',
                                                  fontWeight: FontWeight.bold,
                                                  fontSize: 14,
                                                  decoration: TextDecoration.underline,
                                                ),
                                              ),
                                              const SizedBox(height: 2),
                                              Wrap(
                                                spacing: 6,
                                                runSpacing: 3,
                                                children: [
                                                  Text(
                                                    isOnline ? 'متصل بالبث الآن 🟢' : 'مسجل بالحلقة',
                                                    style: TextStyle(
                                                      fontFamily: 'Dubai',
                                                      fontSize: 11,
                                                      color: isOnline ? const Color(0xFF00875A) : Colors.grey.shade600,
                                                    ),
                                                  ),
                                                  if (eval != null)
                                                    Container(
                                                      padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 1),
                                                      decoration: BoxDecoration(
                                                        color: eval['attendance_status'] == 'absent'
                                                            ? Colors.red.shade50
                                                            : (eval['attendance_status'] == 'not_recited'
                                                                ? Colors.orange.shade50
                                                                : const Color(0xFFD3EADB)),
                                                        borderRadius: BorderRadius.circular(8),
                                                      ),
                                                      child: Text(
                                                        eval['attendance_status'] == 'absent' ||
                                                                eval['attendance_status'] == 'not_recited'
                                                            ? '${eval['scoreText']}'
                                                            : '${eval['scoreText'] ?? 'تم التقييم'} ✓',
                                                        style: TextStyle(
                                                          fontFamily: 'Dubai',
                                                          fontSize: 10,
                                                          fontWeight: FontWeight.bold,
                                                          color: eval['attendance_status'] == 'absent'
                                                              ? Colors.red.shade700
                                                              : (eval['attendance_status'] == 'not_recited'
                                                                  ? Colors.orange.shade900
                                                                  : const Color(0xFF00875A)),
                                                        ),
                                                      ),
                                                    ),
                                                  if (violations > 0)
                                                    Container(
                                                      padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 1),
                                                      decoration: BoxDecoration(
                                                        color: Colors.red.shade50,
                                                        borderRadius: BorderRadius.circular(8),
                                                      ),
                                                      child: Text(
                                                        '⚠️ خروج: $violations',
                                                        style: TextStyle(
                                                          fontFamily: 'Dubai',
                                                          fontSize: 10,
                                                          fontWeight: FontWeight.bold,
                                                          color: Colors.red.shade700,
                                                        ),
                                                      ),
                                                    ),
                                                ],
                                              ),
                                            ],
                                          ),
                                        ),
                                      ),
                                      if (widget.isSheikh) ...[
                                        const SizedBox(width: 8),
                                        ElevatedButton(
                                          style: ElevatedButton.styleFrom(
                                            backgroundColor: isCurrentlyEvaluating
                                                ? const Color(0xFF005F3F)
                                                : const Color(0xFF00875A),
                                            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 7),
                                            minimumSize: Size.zero,
                                            tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                                            shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
                                          ),
                                          onPressed: () {
                                            Navigator.pop(bCtx);
                                            _startEvaluatingStudent(student);
                                          },
                                          child: Text(
                                            isCurrentlyEvaluating
                                                ? 'يسمّع الآن'
                                                : (eval != null ? 'تقييم' : 'فتح المايك'),
                                            style: const TextStyle(
                                              fontFamily: 'Dubai',
                                              fontSize: 11,
                                              color: Colors.white,
                                              fontWeight: FontWeight.bold,
                                            ),
                                          ),
                                        ),
                                      ],
                                    ],
                                  ),

                                  // Bottom Row: Responsive Wrap for All Secondary Actions (Never Overflows)
                                  if ((widget.isSheikh && sid != null) || (!isSelfRow && targetUid != null)) ...[
                                    const SizedBox(height: 8),
                                    Wrap(
                                      spacing: 6,
                                      runSpacing: 6,
                                      children: [
                                        if (widget.isSheikh && sid != null) ...[
                                          InkWell(
                                            onTap: () async {
                                              await _markStudentAttendance(student, 'absent');
                                              if (ctx.mounted) setSheetState(() {});
                                            },
                                            borderRadius: BorderRadius.circular(8),
                                            child: Container(
                                              padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                                              decoration: BoxDecoration(
                                                color: eval?['attendance_status'] == 'absent'
                                                    ? Colors.red.shade600
                                                    : Colors.red.shade50,
                                                borderRadius: BorderRadius.circular(8),
                                                border: Border.all(color: Colors.red.shade300),
                                              ),
                                              child: Text(
                                                'غائب ❌',
                                                style: TextStyle(
                                                  fontFamily: 'Dubai',
                                                  fontSize: 10.5,
                                                  fontWeight: FontWeight.bold,
                                                  color: eval?['attendance_status'] == 'absent'
                                                      ? Colors.white
                                                      : Colors.red.shade700,
                                                ),
                                              ),
                                            ),
                                          ),
                                          InkWell(
                                            onTap: () async {
                                              await _markStudentAttendance(student, 'not_recited');
                                              if (ctx.mounted) setSheetState(() {});
                                            },
                                            borderRadius: BorderRadius.circular(8),
                                            child: Container(
                                              padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                                              decoration: BoxDecoration(
                                                color: eval?['attendance_status'] == 'not_recited'
                                                    ? Colors.orange.shade700
                                                    : Colors.orange.shade50,
                                                borderRadius: BorderRadius.circular(8),
                                                border: Border.all(color: Colors.orange.shade300),
                                              ),
                                              child: Text(
                                                'لم يُسمّع ⚠️',
                                                style: TextStyle(
                                                  fontFamily: 'Dubai',
                                                  fontSize: 10.5,
                                                  fontWeight: FontWeight.bold,
                                                  color: eval?['attendance_status'] == 'not_recited'
                                                      ? Colors.white
                                                      : Colors.orange.shade900,
                                                ),
                                              ),
                                            ),
                                          ),
                                          InkWell(
                                            onTap: () {
                                              IssueCertificateDialog.show(
                                                context,
                                                studentUserId: sid,
                                                studentName: name,
                                                classId: widget.classRoomId,
                                              );
                                            },
                                            borderRadius: BorderRadius.circular(8),
                                            child: Container(
                                              padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                                              decoration: BoxDecoration(
                                                color: const Color(0xFFFFF8E1),
                                                borderRadius: BorderRadius.circular(8),
                                                border: Border.all(color: const Color(0xFFD4AF37)),
                                              ),
                                              child: const Text(
                                                'شهادة 🎖️',
                                                style: TextStyle(
                                                  fontFamily: 'Dubai',
                                                  fontSize: 10.5,
                                                  fontWeight: FontWeight.bold,
                                                  color: Color(0xFF9A6D00),
                                                ),
                                              ),
                                            ),
                                          ),
                                        ],
                                        if (!isSelfRow && targetUid != null) ...[
                                          if (_canOrganizeRoom) ...[
                                            InkWell(
                                              onTap: () => _muteOrUnmuteParticipant(targetUid, name, mute: true),
                                              borderRadius: BorderRadius.circular(8),
                                              child: Container(
                                                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                                                decoration: BoxDecoration(
                                                  color: Colors.blueGrey.shade50,
                                                  borderRadius: BorderRadius.circular(8),
                                                  border: Border.all(color: Colors.blueGrey.shade300),
                                                ),
                                                child: const Text(
                                                  'كتم 🔇',
                                                  style: TextStyle(fontFamily: 'Dubai', fontSize: 10.5, fontWeight: FontWeight.bold),
                                                ),
                                              ),
                                            ),
                                            InkWell(
                                              onTap: () => _muteOrUnmuteParticipant(targetUid, name, mute: false),
                                              borderRadius: BorderRadius.circular(8),
                                              child: Container(
                                                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                                                decoration: BoxDecoration(
                                                  color: const Color(0xFFE8F5E9),
                                                  borderRadius: BorderRadius.circular(8),
                                                  border: Border.all(color: const Color(0xFF81C784)),
                                                ),
                                                child: const Text(
                                                  'مايك 🎙️',
                                                  style: TextStyle(fontFamily: 'Dubai', fontSize: 10.5, fontWeight: FontWeight.bold, color: Color(0xFF00875A)),
                                                ),
                                              ),
                                            ),
                                            InkWell(
                                              onTap: () async {
                                                final canUseCam = !_cameraLockedUserIds.contains(targetUid) &&
                                                    (_allowStudentsCamera || _cameraAllowedUserIds.contains(targetUid));
                                                await _setParticipantCameraLock(targetUid, name, lock: canUseCam);
                                                if (ctx.mounted) setSheetState(() {});
                                              },
                                              borderRadius: BorderRadius.circular(8),
                                              child: Container(
                                                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                                                decoration: BoxDecoration(
                                                  color: (!_cameraLockedUserIds.contains(targetUid) &&
                                                          (_allowStudentsCamera || _cameraAllowedUserIds.contains(targetUid)))
                                                      ? Colors.purple.shade50
                                                      : const Color(0xFFE8F5E9),
                                                  borderRadius: BorderRadius.circular(8),
                                                  border: Border.all(
                                                    color: (!_cameraLockedUserIds.contains(targetUid) &&
                                                            (_allowStudentsCamera || _cameraAllowedUserIds.contains(targetUid)))
                                                        ? Colors.purple.shade300
                                                        : const Color(0xFF81C784),
                                                  ),
                                                ),
                                                child: Text(
                                                  (!_cameraLockedUserIds.contains(targetUid) &&
                                                          (_allowStudentsCamera || _cameraAllowedUserIds.contains(targetUid)))
                                                      ? 'قفل كاميرا 📷🚫'
                                                      : 'إذن كاميرا 📷',
                                                  style: TextStyle(
                                                    fontFamily: 'Dubai',
                                                    fontSize: 10.5,
                                                    fontWeight: FontWeight.bold,
                                                    color: (!_cameraLockedUserIds.contains(targetUid) &&
                                                            (_allowStudentsCamera || _cameraAllowedUserIds.contains(targetUid)))
                                                        ? Colors.purple.shade800
                                                        : const Color(0xFF00875A),
                                                  ),
                                                ),
                                              ),
                                            ),
                                            InkWell(
                                              onTap: () => _confirmKickParticipant(bCtx, targetUid, name),
                                              borderRadius: BorderRadius.circular(8),
                                              child: Container(
                                                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                                                decoration: BoxDecoration(
                                                  color: Colors.red.shade50,
                                                  borderRadius: BorderRadius.circular(8),
                                                  border: Border.all(color: Colors.red.shade300),
                                                ),
                                                child: Text(
                                                  'طرد 🚪',
                                                  style: TextStyle(fontFamily: 'Dubai', fontSize: 10.5, fontWeight: FontWeight.bold, color: Colors.red.shade800),
                                                ),
                                              ),
                                            ),
                                          ],
                                          InkWell(
                                            onTap: () {
                                              Navigator.pop(bCtx);
                                              ModerationService.instance.showReportOrBlockSheet(
                                                context,
                                                contentType: 'live_room',
                                                contentId: '${widget.classRoomId ?? widget.roomId}',
                                                targetUserId: targetUid,
                                                targetUserName: name,
                                              );
                                            },
                                            borderRadius: BorderRadius.circular(8),
                                            child: Container(
                                              padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                                              decoration: BoxDecoration(
                                                color: const Color(0xFFFFF3E0),
                                                borderRadius: BorderRadius.circular(8),
                                                border: Border.all(color: Colors.deepOrange.shade200),
                                              ),
                                              child: Text(
                                                'إبلاغ 🚩',
                                                style: TextStyle(fontFamily: 'Dubai', fontSize: 10.5, fontWeight: FontWeight.bold, color: Colors.deepOrange.shade800),
                                              ),
                                            ),
                                          ),
                                        ],
                                      ],
                                    ),
                                  ],
                                ],
                              ),
                            ),
                          );
                        },
                      ),
                    ),
                ],
              ),
              ),
            );
          },
        );
      },
    );
  }

  Widget _buildLiveStudentEvaluationOverlay({bool darkTheme = true}) {
    final score = _currentEvalScore;
    final Color scoreColor = score >= 9.0
        ? const Color(0xFF00C48C)
        : (score >= 7.0 ? const Color(0xFFFFB300) : const Color(0xFFFF5252));

    return Container(
      padding: const EdgeInsets.fromLTRB(12, 10, 12, 10),
      decoration: BoxDecoration(
        color: darkTheme ? const Color(0xEE181A1E) : Colors.white,
        borderRadius: BorderRadius.circular(18),
        border: Border.all(
          color: darkTheme ? const Color(0xFF00875A).withOpacity(0.75) : const Color(0xFF00875A),
          width: 1.3,
        ),
        boxShadow: const [BoxShadow(color: Colors.black38, blurRadius: 12, offset: Offset(0, 4))],
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          // السطر العلوي: اسم الطالب + الدرجة اللحظية + ملاحظة + إغلاق
          Row(
            children: [
              GestureDetector(
                onTap: () => setState(() => _activeEvalStudentId = null),
                child: Icon(Icons.close, size: 18, color: darkTheme ? Colors.white60 : Colors.grey),
              ),
              const SizedBox(width: 8),
              GestureDetector(
                onTap: _showEvalNoteDialog,
                child: Container(
                  padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                  decoration: BoxDecoration(
                    color: _evalCustomNote.isNotEmpty
                        ? const Color(0xFF00875A).withOpacity(0.25)
                        : (darkTheme ? Colors.white12 : Colors.grey.shade100),
                    borderRadius: BorderRadius.circular(10),
                  ),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Icon(Icons.edit_note_rounded, size: 15, color: darkTheme ? Colors.white : Colors.black87),
                      const SizedBox(width: 2),
                      Text(
                        'ملاحظة',
                        style: TextStyle(fontFamily: 'Dubai', fontSize: 10, color: darkTheme ? Colors.white : Colors.black87),
                      ),
                    ],
                  ),
                ),
              ),
              const SizedBox(width: 8),
              Expanded(
                child: GestureDetector(
                  onTap: _showParticipantsAndEvaluateSheet,
                  child: Row(
                    mainAxisAlignment: MainAxisAlignment.end,
                    children: [
                      Flexible(
                        child: Text(
                          'يسمّع الآن: ${_activeEvalStudentName ?? ''} (${_formatCallTimer(_studentTurnSeconds)})',
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(
                            fontFamily: 'Dubai',
                            fontWeight: FontWeight.bold,
                            fontSize: 12,
                            color: darkTheme ? Colors.white : const Color(0xFF191919),
                          ),
                        ),
                      ),
                      const SizedBox(width: 4),
                      Icon(Icons.swap_horiz_rounded, size: 16, color: scoreColor),
                    ],
                  ),
                ),
              ),
              const SizedBox(width: 8),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 3),
                decoration: BoxDecoration(color: scoreColor, borderRadius: BorderRadius.circular(10)),
                child: Text(
                  '${score.toStringAsFixed(1)}/10',
                  style: const TextStyle(fontFamily: 'Dubai', fontWeight: FontWeight.bold, fontSize: 12, color: Colors.white),
                ),
              ),
            ],
          ),
          const SizedBox(height: 8),
          // أزرار اللمس السريع الثلاثة
          Row(
            children: [
              _buildQuickRubricChip(
                label: 'خطأ (-1)',
                count: _evalMajorErrors,
                color: const Color(0xFFE53935),
                darkTheme: darkTheme,
                onTap: () => setState(() => _evalMajorErrors++),
                onUndo: _evalMajorErrors > 0 ? () => setState(() => _evalMajorErrors--) : null,
              ),
              const SizedBox(width: 6),
              _buildQuickRubricChip(
                label: 'تلعثم (-0.5)',
                count: _evalHesitations,
                color: const Color(0xFFFB8C00),
                darkTheme: darkTheme,
                onTap: () => setState(() => _evalHesitations++),
                onUndo: _evalHesitations > 0 ? () => setState(() => _evalHesitations--) : null,
              ),
              const SizedBox(width: 6),
              _buildQuickRubricChip(
                label: 'تجويد (-0.25)',
                count: _evalTajweedNotes,
                color: const Color(0xFF1E88E5),
                darkTheme: darkTheme,
                onTap: () => setState(() => _evalTajweedNotes++),
                onUndo: _evalTajweedNotes > 0 ? () => setState(() => _evalTajweedNotes--) : null,
              ),
            ],
          ),
          const SizedBox(height: 8),
          SizedBox(
            width: double.infinity,
            height: 36,
            child: ElevatedButton.icon(
              style: ElevatedButton.styleFrom(
                backgroundColor: const Color(0xFF00875A),
                shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
              ),
              onPressed: _isSavingEval ? null : _saveActiveStudentEvaluation,
              icon: _isSavingEval
                  ? const SizedBox(
                      width: 14,
                      height: 14,
                      child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white),
                    )
                  : const Icon(Icons.check_circle_outline, size: 16, color: Colors.white),
              label: Text(
                _isSavingEval ? 'جاري الحفظ...' : 'اعتماد وحفظ التقييم (${score.toStringAsFixed(1)}/10)',
                style: const TextStyle(fontFamily: 'Dubai', fontWeight: FontWeight.bold, fontSize: 12, color: Colors.white),
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildQuickRubricChip({
    required String label,
    required int count,
    required Color color,
    required bool darkTheme,
    required VoidCallback onTap,
    required VoidCallback? onUndo,
  }) {
    return Expanded(
      child: GestureDetector(
        onTap: onTap,
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 6),
          decoration: BoxDecoration(
            color: color.withOpacity(darkTheme ? 0.22 : 0.10),
            borderRadius: BorderRadius.circular(10),
            border: Border.all(color: color.withOpacity(0.75)),
          ),
          child: Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              if (onUndo != null)
                GestureDetector(
                  onTap: onUndo,
                  child: Container(
                    padding: const EdgeInsets.all(2),
                    decoration: BoxDecoration(
                      color: darkTheme ? Colors.black38 : Colors.white,
                      shape: BoxShape.circle,
                    ),
                    child: Icon(Icons.remove, size: 12, color: darkTheme ? Colors.white : color),
                  ),
                )
              else
                const SizedBox(width: 14),
              Expanded(
                child: Text(
                  '$label${count > 0 ? ' ($count)' : ''}',
                  textAlign: TextAlign.center,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    fontFamily: 'Dubai',
                    fontSize: 10.5,
                    fontWeight: FontWeight.bold,
                    color: darkTheme ? Colors.white : color,
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  void _endSessionPrompt() {
    if (!_canOrganizeRoom) {
      if (!_isSoloInRoom) {
        AppFeedback.showError(context, 'إغلاق الحلقة', 'لا يمكن إغلاق الحلقة لوجود مشتركين آخرين فيها');
        return;
      }
      showDialog(
        context: context,
        builder: (ctx) => AlertDialog(
          title: const Text('إغلاق الحلقة', textAlign: TextAlign.right, style: TextStyle(fontFamily: 'Dubai', fontWeight: FontWeight.bold)),
          content: const Text(
            'أنت وحدك في الحلقة الآن. هل ترغب في إغلاقها وإنهائها؟',
            textAlign: TextAlign.right,
            style: TextStyle(fontFamily: 'Dubai'),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(ctx),
              child: const Text('إلغاء', style: TextStyle(fontFamily: 'Dubai')),
            ),
            ElevatedButton(
              style: ElevatedButton.styleFrom(backgroundColor: Colors.red.shade700),
              onPressed: () async {
                Navigator.pop(ctx);
                await _completeAndEndSession();
                if (mounted) {
                  AppFeedback.showSuccess(context, 'تم إغلاق الحلقة بنجاح');
                  Navigator.pop(context);
                }
              },
              child: const Text('إغلاق الحلقة', style: TextStyle(fontFamily: 'Dubai', color: Colors.white, fontWeight: FontWeight.bold)),
            ),
          ],
        ),
      );
      return;
    }

    final unmarkedStudents = _getMergedParticipantsList()
        .where((s) => s['student_id'] != null && s['user_id'] != _currentUserId && s['evaluation'] == null)
        .toList();

    showDialog(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('إنهاء الحلقة والتسميع', textAlign: TextAlign.right, style: TextStyle(fontFamily: 'Dubai', fontWeight: FontWeight.bold)),
        content: Text(
          unmarkedStudents.isNotEmpty
              ? 'تم تقييم ${_studentEvaluations.length} طالب.\nيوجد ${unmarkedStudents.length} طالب مشترك لم يُسمّع أو لم يحضر بعد — يمكنك تسجيلهم تلقائياً وإرسال تنبيه لولي الأمر قبل إنهاء الحلقة.'
              : (_studentEvaluations.isNotEmpty
                  ? 'تم حفظ سجل وتقييم ${_studentEvaluations.length} طالب في هذه الحلقة.\nهل ترغب في إنهاء الحلقة الآن وحفظ التسجيل؟'
                  : (_isRecording
                      ? 'هل ترغب في إنهاء الحلقة، وتدوين تقييم الطالب (الأخطاء والتلعثم)، وحفظ التسجيل؟'
                      : 'هل ترغب في إنهاء جلسة التسميع أو تقييم طالب قبل الخروج؟')),
          textAlign: TextAlign.right,
          style: const TextStyle(fontFamily: 'Dubai'),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx),
            child: const Text('إلغاء', style: TextStyle(fontFamily: 'Dubai')),
          ),
          if (unmarkedStudents.isNotEmpty)
            ElevatedButton(
              style: ElevatedButton.styleFrom(backgroundColor: Colors.red.shade700),
              onPressed: () async {
                Navigator.pop(ctx);
                await _batchRecordUnmarkedAttendance(unmarkedStudents);
                await _completeAndEndSession();
                if (mounted) {
                  AppFeedback.showSuccess(
                    context,
                    'تم تسجيل حضور/غياب غير المقيّمين (${unmarkedStudents.length}) وإشعار أولياء الأمور ثم إنهاء الحلقة',
                  );
                  Navigator.pop(context);
                }
              },
              child: Text(
                'رصد غياب غير المقيّمين (${unmarkedStudents.length}) وإنهاء 📢',
                style: const TextStyle(fontFamily: 'Dubai', color: Colors.white, fontWeight: FontWeight.bold, fontSize: 12),
              ),
            ),
          if (_studentEvaluations.isNotEmpty)
            ElevatedButton(
              style: ElevatedButton.styleFrom(backgroundColor: const Color(0xFF00875A)),
              onPressed: () async {
                Navigator.pop(ctx);
                await _completeAndEndSession();
                if (mounted) {
                  AppFeedback.showSuccess(
                    context,
                    'تم إنهاء الحلقة وحفظ تقييمات (${_studentEvaluations.length}) طلاب',
                  );
                  Navigator.pop(context);
                }
              },
              child: const Text('إنهاء الحلقة وحفظ السجل', style: TextStyle(fontFamily: 'Dubai', color: Colors.white, fontWeight: FontWeight.bold)),
            )
          else if (unmarkedStudents.isEmpty)
            ElevatedButton(
              style: ElevatedButton.styleFrom(backgroundColor: const Color(0xFF00875A)),
              onPressed: () async {
                Navigator.pop(ctx);
                await _showRecitationEvaluationSheet();
              },
              child: const Text('تقييم طالب وإنهاء', style: TextStyle(fontFamily: 'Dubai', color: Colors.white, fontWeight: FontWeight.bold)),
            ),
        ],
      ),
    );
  }

  /// نافذة تقييم التلاوة الاحترافية (احتساب أخطاء الحفظ، التلعثم، والتجويد)
  Future<void> _showRecitationEvaluationSheet() async {
    int majorErrors = 0; // خطأ جلي (-1.0)
    int hesitations = 0; // تلعثم وتردد (-0.5)
    int tajweedNotes = 0; // ملاحظة تجويد (-0.25)
    final notesController = TextEditingController();

    await showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (bCtx) {
        return StatefulBuilder(
          builder: (context, setSheetState) {
            // حساب الدرجة آلياً بدقة
            double calculatedScore = 10.0 - (majorErrors * 1.0) - (hesitations * 0.5) - (tajweedNotes * 0.25);
            if (calculatedScore < 0) calculatedScore = 0.0;

            String gradeText;
            Color gradeColor;
            if (calculatedScore >= 9.0) {
              gradeText = 'ممتاز مع مرتبة الشرف 🌟';
              gradeColor = const Color(0xFF00875A);
            } else if (calculatedScore >= 8.0) {
              gradeText = 'جيد جداً مرتفع 👏';
              gradeColor = const Color(0xFF2E7D32);
            } else if (calculatedScore >= 7.0) {
              gradeText = 'جيد جداً 👍';
              gradeColor = const Color(0xFF1E88E5);
            } else if (calculatedScore >= 6.0) {
              gradeText = 'مقبول / يحتاج عناية ⚠️';
              gradeColor = const Color(0xFFF57F17);
            } else {
              gradeText = 'يحتاج إعادة تثبيت ومراجعة 📖';
              gradeColor = const Color(0xFFD32F2F);
            }

            return Container(
              padding: EdgeInsets.only(
                left: 20,
                right: 20,
                top: 20,
                bottom: MediaQuery.of(bCtx).viewInsets.bottom + MediaQuery.of(bCtx).viewPadding.bottom + 24,
              ),
              decoration: const BoxDecoration(
                color: Colors.white,
                borderRadius: BorderRadius.vertical(top: Radius.circular(28)),
              ),
              child: SafeArea(
                top: false,
                child: SingleChildScrollView(
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Container(width: 44, height: 4, decoration: BoxDecoration(color: Colors.grey.shade300, borderRadius: BorderRadius.circular(4))),
                    const SizedBox(height: 14),
                    const Row(
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        Icon(Icons.rate_review_rounded, color: Color(0xFF00875A)),
                        SizedBox(width: 8),
                        Text(
                          'تقييم جلسة التسميع والتلاوة',
                          style: TextStyle(fontFamily: 'Dubai', fontSize: 18, fontWeight: FontWeight.bold, color: Color(0xFF191919)),
                        ),
                      ],
                    ),
                    const SizedBox(height: 4),
                    Text(
                      'حساب درجات الطالب بناءً على معايير التحكيم المعتمدة',
                      style: TextStyle(fontFamily: 'Dubai', fontSize: 11, color: Colors.grey.shade600),
                    ),
                    const SizedBox(height: 16),

                    // بطاقة النتيجة اللحظية الآلية
                    Container(
                      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
                      decoration: BoxDecoration(
                        color: gradeColor.withOpacity(0.08),
                        borderRadius: BorderRadius.circular(16),
                        border: Border.all(color: gradeColor.withOpacity(0.3)),
                      ),
                      child: Row(
                        mainAxisAlignment: MainAxisAlignment.spaceBetween,
                        children: [
                          Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                gradeText,
                                style: TextStyle(fontFamily: 'Dubai', fontSize: 14, fontWeight: FontWeight.bold, color: gradeColor),
                              ),
                              Text(
                                'خصم أخطاء: ${(10.0 - calculatedScore).toStringAsFixed(2)} درجة',
                                style: TextStyle(fontFamily: 'Dubai', fontSize: 11, color: Colors.grey.shade700),
                              ),
                            ],
                          ),
                          Container(
                            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 6),
                            decoration: BoxDecoration(color: gradeColor, borderRadius: BorderRadius.circular(12)),
                            child: Text(
                              '${calculatedScore.toStringAsFixed(1)} / 10',
                              style: const TextStyle(fontFamily: 'Dubai', fontSize: 18, fontWeight: FontWeight.bold, color: Colors.white),
                            ),
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(height: 16),

                    // 1. عداد أخطاء الحفظ الجلية (-1.0)
                    _buildRubricCounterRow(
                      title: 'أخطاء الحفظ الجلية (لحن جلي)',
                      subtitle: 'نسيان كلمة أو تبديل حرف أو حركة تغير المعنى (-1.0)',
                      count: majorErrors,
                      color: const Color(0xFFD32F2F),
                      onDecrement: majorErrors > 0 ? () => setSheetState(() => majorErrors--) : null,
                      onIncrement: () => setSheetState(() => majorErrors++),
                    ),
                    const SizedBox(height: 10),

                    // 2. عداد التردد والتلعثم (-0.5)
                    _buildRubricCounterRow(
                      title: 'التردد والتلعثم والوقف الطويل',
                      subtitle: 'تكرار الآية أكثر من مرتين أو توقف متردد (-0.5)',
                      count: hesitations,
                      color: const Color(0xFFF57F17),
                      onDecrement: hesitations > 0 ? () => setSheetState(() => hesitations--) : null,
                      onIncrement: () => setSheetState(() => hesitations++),
                    ),
                    const SizedBox(height: 10),

                    // 3. عداد أحكام التجويد والمخارج (-0.25)
                    _buildRubricCounterRow(
                      title: 'ملاحظات التجويد والمخارج',
                      subtitle: 'نقص غنة، تفريط بمد، عدم ضبط قلقلة أو صفة (-0.25)',
                      count: tajweedNotes,
                      color: const Color(0xFF1E88E5),
                      onDecrement: tajweedNotes > 0 ? () => setSheetState(() => tajweedNotes--) : null,
                      onIncrement: () => setSheetState(() => tajweedNotes++),
                    ),
                    const SizedBox(height: 14),

                    // حقل ملاحظات وتوجيهات الشيخ
                    TextField(
                      controller: notesController,
                      decoration: InputDecoration(
                        hintText: 'ملاحظات الشيخ وتوجيهات الحفظ للطالب (اختياري)...',
                        hintStyle: const TextStyle(fontFamily: 'Dubai', fontSize: 12),
                        contentPadding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
                        border: OutlineInputBorder(borderRadius: BorderRadius.circular(12), borderSide: BorderSide(color: Colors.grey.shade300)),
                      ),
                    ),
                    const SizedBox(height: 18),

                    // أزرار الحفظ والخروج
                    Row(
                      children: [
                        Expanded(
                          child: ElevatedButton.icon(
                            style: ElevatedButton.styleFrom(
                              backgroundColor: const Color(0xFF00875A),
                              padding: const EdgeInsets.symmetric(vertical: 12),
                              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                            ),
                            onPressed: () async {
                              Navigator.pop(bCtx);
                              await _completeAndEndSession();
                              if (mounted) {
                                ScaffoldMessenger.of(context).showSnackBar(
                                  SnackBar(
                                    content: Text('🎉 تم اعتماد نتيجة التسميع (${calculatedScore.toStringAsFixed(1)}/10) وحفظها بسجل الطالب!'),
                                    backgroundColor: const Color(0xFF00875A),
                                  ),
                                );
                                Navigator.pop(context);
                              }
                            },
                            icon: const Icon(Icons.check_circle_rounded, color: Colors.white, size: 18),
                            label: const Text('اعتماد التقييم وإنهاء الجلسة', style: TextStyle(fontFamily: 'Dubai', fontWeight: FontWeight.bold, color: Colors.white, fontSize: 13)),
                          ),
                        ),
                        const SizedBox(width: 10),
                        TextButton(
                          onPressed: () async {
                            Navigator.pop(bCtx);
                            await _completeAndEndSession();
                            if (mounted) Navigator.pop(context);
                          },
                          child: const Text('تخطي وخروج', style: TextStyle(fontFamily: 'Dubai', color: Colors.grey, fontWeight: FontWeight.bold)),
                        ),
                      ],
                    ),
                  ],
                ),
              ),
              ),
            );
          },
        );
      },
    );
  }

  Widget _buildRubricCounterRow({
    required String title,
    required String subtitle,
    required int count,
    required Color color,
    required VoidCallback? onDecrement,
    required VoidCallback onIncrement,
  }) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
      decoration: BoxDecoration(
        color: const Color(0xFFFAFAFA),
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: Colors.grey.shade200),
      ),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: [
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(title, style: const TextStyle(fontFamily: 'Dubai', fontWeight: FontWeight.bold, fontSize: 13, color: Color(0xFF191919))),
                Text(subtitle, style: TextStyle(fontFamily: 'Dubai', fontSize: 10, color: Colors.grey.shade600)),
              ],
            ),
          ),
          Row(
            children: [
              IconButton(
                icon: const Icon(Icons.remove_circle_outline),
                color: onDecrement != null ? color : Colors.grey.shade400,
                onPressed: onDecrement,
                iconSize: 22,
                padding: EdgeInsets.zero,
                constraints: const BoxConstraints(),
              ),
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 10.0),
                child: Text(
                  '$count',
                  style: TextStyle(fontFamily: 'Dubai', fontSize: 16, fontWeight: FontWeight.bold, color: count > 0 ? color : Colors.black87),
                ),
              ),
              IconButton(
                icon: const Icon(Icons.add_circle),
                color: color,
                onPressed: onIncrement,
                iconSize: 22,
                padding: EdgeInsets.zero,
                constraints: const BoxConstraints(),
              ),
            ],
          ),
        ],
      ),
    );
  }

  Future<void> _initZegoRTC() async {
    try {
      // طلب أذونات الكاميرا والميكروفون والتحقق منها صراحةً
      final camStatus = await Permission.camera.request();
      final micStatus = await Permission.microphone.request();
      if ((!camStatus.isGranted || !micStatus.isGranted) && mounted) {
        AppFeedback.showError(
          context,
          'صلاحيات المكالمة',
          'يرجى منح إذن الكاميرا والمايكروفون ليعمل الصوت والفيديو',
        );
      }

      // تنظيف أي محرك قديم إن وُجد
      try {
        await ZegoExpressEngine.destroyEngine();
      } catch (_) {}

      final zegoCreds = await ZegoTokenService.fetchServerCredentials(roomId: widget.roomId);
      final resolvedAppId = zegoCreds.appId > 0 ? zegoCreds.appId : ZegoCloudConfig.appID;
      final profile = zegoCreds.appSign.isNotEmpty
          ? ZegoEngineProfile(
              resolvedAppId,
              ZegoScenario.StandardVideoCall,
              appSign: zegoCreds.appSign,
            )
          : ZegoEngineProfile(
              resolvedAppId,
              ZegoScenario.StandardVideoCall,
            );
      await ZegoExpressEngine.createEngineWithProfile(profile);

      // قفل دقة الفيديو على 360p (15fps / 500kbps) لمنع شريحة 1080p وحماية فاتورة ZEGOCLOUD
      try {
        final vCfg = ZegoVideoConfig.preset(ZegoVideoConfigPreset.Preset360P)
          ..fps = 15
          ..bitrate = 500;
        await ZegoExpressEngine.instance.setVideoConfig(vCfg);
        await ZegoExpressEngine.instance.enableCamera(false);
      } catch (_) {}

      // تحسين جودة صوت المكالمة ومنع الصدى وكتم الضوضاء على الهواتف
      if (!kIsWeb) {
        try {
          await ZegoExpressEngine.instance.enableAEC(true);
          await ZegoExpressEngine.instance.enableANS(true);
          await ZegoExpressEngine.instance.enableAGC(true);
          await ZegoExpressEngine.instance.enableAudioCaptureDevice(true);
          await ZegoExpressEngine.instance.setAudioRouteToSpeaker(_isSpeakerOn);
        } catch (_) {}
      }
      try {
        ZegoExpressEngine.onCapturedSoundLevelUpdate = (double soundLevel) {
          if (mounted && !_isDisposed && (soundLevel - _soundLevel).abs() > 2) {
            setState(() => _soundLevel = soundLevel);
          }
        };
        await ZegoExpressEngine.instance.startSoundLevelMonitor();
      } catch (_) {}

      ZegoExpressEngine.onRoomStateUpdate = (roomID, state, errorCode, extendedData) {
        if (!mounted || _isDisposed || roomID != widget.roomId) return;
        final isTransientReconnect =
            errorCode == 1002051 ||
            errorCode == 1002001 ||
            state == ZegoRoomState.Connecting;
        setState(() {
          if (state == ZegoRoomState.Connected && errorCode == 0) {
            _hasJoinedZegoRoom = true;
            _roomDiagnosticStatus = '✅ متصل بالبث المباشر (${widget.roomId})';
            _roomDiagnosticIsError = false;
          } else if (isTransientReconnect) {
            _roomDiagnosticStatus =
                '⚠️ جاري إعادة الاتصال بغرفة البث تلقائياً${errorCode != 0 ? ' ($errorCode)' : ''}...';
            _roomDiagnosticIsError = false;
          } else {
            _roomDiagnosticStatus = '❌ انقطاع الاتصال بغرفة البث (كود: $errorCode)';
            _roomDiagnosticIsError = true;
          }
        });
        if (errorCode != 0 && !isTransientReconnect) {
          AppFeedback.showError(context, 'اتصال البث المباشر Zego', 'كود الخطأ: $errorCode');
        }
      };

      // استقبال تيارات الفيديو والصوت للمشتركين عن بُعد (الشيخ والطلاب في نفس الغرفة)
      ZegoExpressEngine.onRoomStreamUpdate = (roomID, updateType, streamList, extendedData) async {
        if (!mounted || _isDisposed || roomID != widget.roomId) return;
        if (updateType == ZegoUpdateType.Add) {
          for (var stream in streamList) {
            final streamID = stream.streamID;
            if (_remoteStreams.containsKey(streamID)) {
              final existingViewId = _remoteViewIDs[streamID];
              if (existingViewId != null) {
                _attachRemoteStreamToView(streamID, existingViewId);
              }
              continue;
            }
            // على الويب وغيره: نستدعي startPlayingStream / updatePlayingCanvas داخل onViewCreated
            // لأن ZegoExpressPlatformViewImpl لا يطلق onViewCreated إلا بعد وجود zego-view-ID فعلياً في الـ DOM
            final widgetView = await ZegoExpressEngine.instance.createCanvasView(
              (viewID) {
                _attachRemoteStreamToView(streamID, viewID);
              },
              key: ValueKey('remote_stream_$streamID'),
            );
            if (mounted && !_isDisposed && widgetView != null) {
              setState(() {
                _remoteStreams[streamID] = widgetView;
                _remoteCameraOn.putIfAbsent(streamID, () => true);
              });
            }
          }
        } else if (updateType == ZegoUpdateType.Delete) {
          for (var stream in streamList) {
            final streamID = stream.streamID;
            _remoteAttachSeq[streamID] = (_remoteAttachSeq[streamID] ?? 0) + 1;
            try {
              await ZegoExpressEngine.instance.stopPlayingStream(streamID);
            } catch (_) {}
            if (mounted) {
              setState(() {
                _remoteStreams.remove(streamID);
                _remoteCameraOn.remove(streamID);
                _remoteViewIDs.remove(streamID);
                _remotePlayingStreams.remove(streamID);
                _remoteAttachSeq.remove(streamID);
              });
            }
          }
        }
      };

      // تحديث قائمة المتواجدين داخل الغرفة
      ZegoExpressEngine.onRoomUserUpdate = (roomID, updateType, userList) {
        if (!mounted || _isDisposed || roomID != widget.roomId) return;
        setState(() {
          for (var u in userList) {
            if (updateType == ZegoUpdateType.Add) {
              _remoteUsers[u.userID] = u.userName;
            } else {
              _remoteUsers.remove(u.userID);
            }
          }
          final int liveConnected = 1 + _remoteUsers.length;
          if (liveConnected > _subscribersCount) {
            _subscribersCount = liveConnected;
          }
        });
        _loadClassDetails(silent: true);
        if (widget.isSheikh && updateType == ZegoUpdateType.Add) {
          Future.delayed(const Duration(milliseconds: 800), () {
            if (!mounted || _isDisposed) return;
            _sendRoomCommand({
              'cmd': 'mushaf_lock',
              'allowed': _allowStudentsMushaf,
              'surah': _syncedMushafSurah,
              'tab': _syncedContentTab,
            });
            if (_syncedContentTab == 1 && _syncedBookTitle != null) {
              _sendRoomCommand({
                'cmd': 'library_sync',
                'allowed': _allowStudentsMushaf,
                'title': _syncedBookTitle,
                'chapter': _syncedBookChapter ?? '',
                'text': _syncedBookText ?? '',
                'highlighted_line': _syncedHighlightedLine,
              });
            }
            if (_strictExamMode) {
              _sendRoomCommand({'cmd': 'strict_mode', 'enabled': true});
            }
            _sendRoomCommand({'cmd': 'camera_lock', 'allowed': _allowStudentsCamera});
          });
        }
      };

      // استقبال رسائل الدردشة الفورية والأوامر الحية عبر ZEGOCLOUD
      ZegoExpressEngine.onIMRecvBroadcastMessage = (roomID, messageList) {
        if (!mounted || _isDisposed || roomID != widget.roomId) return;
        bool addedChat = false;
        for (var msg in messageList) {
          final senderName = msg.fromUser.userName.isNotEmpty ? msg.fromUser.userName : 'مشارك';
          final rawMsg = msg.message;
          if (rawMsg.startsWith(_cmdPrefix)) {
            try {
              final decoded = jsonDecode(rawMsg.substring(_cmdPrefix.length));
              if (decoded is Map<String, dynamic>) {
                _handleRoomCommand(decoded, senderName);
              }
            } catch (_) {}
            continue;
          }
          if (ModerationService.instance.containsProfanity(rawMsg)) {
            continue;
          }
          final alreadyExists = _messages.any(
            (m) => m['sender'] == senderName && m['message'] == rawMsg,
          );
          if (!alreadyExists) {
            final now = TimeOfDay.now();
            setState(() {
              _messages.add({
                'sender': senderName,
                'role': 'remote',
                'message': rawMsg,
                'time': '${now.hour.toString().padLeft(2, '0')}:${now.minute.toString().padLeft(2, '0')}',
                'isMe': false,
              });
            });
            addedChat = true;
          }
        }
        if (addedChat) _scrollToBottom();
      };

      // متابعة حالة كاميرا الطرف الآخر (لعدم عرض شاشة سوداء إذا أغلق الكاميرا فعلياً فقط)
      ZegoExpressEngine.onRemoteCameraStateUpdate = (streamID, state) {
        if (!mounted || _isDisposed) return;
        final isExplicitlyOff = state == ZegoRemoteDeviceState.Disable ||
            state == ZegoRemoteDeviceState.Mute ||
            state == ZegoRemoteDeviceState.Unplugged ||
            state == ZegoRemoteDeviceState.NoAuthorization;
        final isExplicitlyOn = state == ZegoRemoteDeviceState.Open ||
            state == ZegoRemoteDeviceState.NotSupport;
        if (!isExplicitlyOff && !isExplicitlyOn) return;
        setState(() {
          _remoteCameraOn[streamID] = !isExplicitlyOff;
        });
        if (!isExplicitlyOff) {
          ZegoExpressEngine.instance.mutePlayStreamVideo(streamID, false).catchError((_) {});
          final viewId = _remoteViewIDs[streamID];
          if (viewId != null && _remotePlayingStreams.contains(streamID)) {
            final canvas = ZegoCanvas(
              viewId,
              viewMode: kIsWeb ? ZegoViewMode.AspectFit : ZegoViewMode.AspectFill,
            );
            ZegoExpressEngine.instance.updatePlayingCanvas(streamID, canvas).catchError((_) => -1);
          }
        }
      };

      // الدخول الموثق عبر بيانات السيرفر (AppSign أو Token04)
      final user = ZegoUser(_zegoUserId, _currentUserName);
      final roomConfig = ZegoRoomConfig.defaultConfig()
        ..isUserStatusNotify = true
        ..token = zegoCreds.appSign.isNotEmpty ? '' : zegoCreds.token;
      var loginRes = await ZegoExpressEngine.instance.loginRoom(widget.roomId, user, config: roomConfig);

      // إعداد الكاميرا المحلية مسبقاً عند فتح الفيديو لاحقاً
      if (!kIsWeb) {
        await ZegoExpressEngine.instance.setAudioRouteToSpeaker(_isSpeakerOn);
      }
      if (mounted) {
        setState(() {
          _isEngineReady = true;
          if (loginRes.errorCode != 0) {
            _roomDiagnosticStatus = '❌ فشل دخول غرفة البث (كود: ${loginRes.errorCode})';
            _roomDiagnosticIsError = true;
          } else {
            _hasJoinedZegoRoom = true;
            _roomDiagnosticStatus = '✅ متصل بغرفة البث (${widget.roomId})';
            _roomDiagnosticIsError = false;
          }
        });
        if (loginRes.errorCode != 0) {
          AppFeedback.showError(context, 'دخول غرفة Zego', 'كود الخطأ: ${loginRes.errorCode}');
        } else if (widget.autoStartCall && !_isCallStarted) {
          await _startCallPublish(video: false);
        }
      }
    } catch (e) {
      if (mounted) {
        setState(() {
          _isEngineReady = true;
          _roomDiagnosticStatus = '❌ فشل تهيئة البث: ${AppFeedback.formatError(e)}';
          _roomDiagnosticIsError = true;
        });
        AppFeedback.showError(context, 'تهيئة محرك الصوت والفيديو', e);
      }
    }
  }

  /// بدء بث الصوت أو الفيديو عند ضغط زر المكالمة الصوتية أو المرئية
  Future<void> _startCallPublish({required bool video}) async {
    if (video && !_canOpenCameraNow) {
      video = false;
      if (mounted) {
        AppFeedback.showError(
          context,
          'الكاميرا مغلقة',
          '📷 الكاميرا مغلقة افتراضياً — بانتظار إذن الشيخ أو المشرف لفتحها.',
        );
      }
    }
    try {
      // التحقق من إذن الميكروفون فعلياً قبل بدء البث على الهواتف حتى لا يُبث صوت صامت
      if (!kIsWeb) {
        var micStatus = await Permission.microphone.status;
        if (!micStatus.isGranted) {
          micStatus = await Permission.microphone.request();
        }
        if (!micStatus.isGranted) {
          if (mounted) {
            await showDialog<void>(
              context: context,
              builder: (ctx) => AlertDialog(
                shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
                title: const Text('إذن الميكروفون مطلوب', style: TextStyle(fontFamily: 'Dubai', fontWeight: FontWeight.bold)),
                content: const Text(
                  'لا يمكن سماع صوتك بدون السماح للتطبيق باستخدام الميكروفون. يرجى تفعيل إذن الميكروفون من إعدادات الهاتف.',
                  style: TextStyle(fontFamily: 'Dubai', height: 1.5),
                ),
                actions: [
                  TextButton(
                    onPressed: () => Navigator.of(ctx).pop(),
                    child: const Text('إلغاء', style: TextStyle(fontFamily: 'Dubai')),
                  ),
                  ElevatedButton(
                    style: ElevatedButton.styleFrom(backgroundColor: const Color(0xFF00875A)),
                    onPressed: () {
                      Navigator.of(ctx).pop();
                      openAppSettings();
                    },
                    child: const Text('فتح الإعدادات', style: TextStyle(fontFamily: 'Dubai', color: Colors.white)),
                  ),
                ],
              ),
            );
          }
          return;
        }
        if (video) {
          final camStatus = await Permission.camera.status;
          if (!camStatus.isGranted) {
            await Permission.camera.request();
          }
        }
      }

      // إيقاف المعاينة المؤقتة وإعادة إنشاء Canvas جديد لشاشة المكالمة النشطة
      if (video && !_isCallStarted) {
        try {
          await ZegoExpressEngine.instance.stopPreview();
        } catch (_) {}
        _localVideoWidget = null;
        _localViewID = null;
      }

      setState(() {
        _isVoiceOnly = !video;
        _isCameraOn = video;
        _isMicMuted = false;
        _isCallActive = true;
        _isCallStarted = true;
      });

      if (video) {
        try {
          final vCfg = ZegoVideoConfig.preset(ZegoVideoConfigPreset.Preset360P)
            ..fps = 15
            ..bitrate = 500;
          await ZegoExpressEngine.instance.setVideoConfig(vCfg);
        } catch (_) {}
      }
      await ZegoExpressEngine.instance.enableCamera(video);
      if (!kIsWeb) {
        try {
          await ZegoExpressEngine.instance.enableAudioCaptureDevice(true);
        } catch (_) {}
      }
      await ZegoExpressEngine.instance.muteMicrophone(false);
      try {
        await ZegoExpressEngine.instance.mutePublishStreamAudio(false);
      } catch (_) {}
      try {
        await ZegoExpressEngine.instance.muteAllPlayStreamAudio(false);
      } catch (_) {}
      if (!kIsWeb) {
        await ZegoExpressEngine.instance.setAudioRouteToSpeaker(_isSpeakerOn);
      }

      if (video) {
        await ZegoExpressEngine.instance.createCanvasView((viewID) {
          _localViewID = viewID;
          final canvas = ZegoCanvas(viewID, viewMode: ZegoViewMode.AspectFill);
          ZegoExpressEngine.instance.startPreview(canvas: canvas);
        }).then((widgetView) {
          if (mounted && widgetView != null) {
            setState(() => _localVideoWidget = widgetView);
          }
        });
      }

      if (!_isPublishing) {
        final streamId = 'stream_${widget.roomId}_$_zegoUserId';
        await ZegoExpressEngine.instance.startPublishingStream(streamId);
        _isPublishing = true;
        if (!kIsWeb) {
          try {
            await ZegoExpressEngine.instance.setAudioRouteToSpeaker(_isSpeakerOn);
          } catch (_) {}
        }
        if (widget.isSheikh) {
          await _syncCdnRelays(streamId);
          _notifyFollowersLiveOnce();
        }
      }
      if (mounted) {
        AppFeedback.showSuccess(
          context,
          video ? 'بدأ بث الفيديو والصوت في غرفة ${widget.roomId}' : 'بدأت المكالمة الصوتية في غرفة ${widget.roomId}',
        );
      }
      if (widget.isSheikh && _allowRecordingAuto && !_isRecording) {
        await _startMixedAudioRecording(silentIfNotReady: true);
      }
    } catch (e) {
      if (mounted) {
        AppFeedback.showError(context, 'بدء المكالمة', e);
      }
    }
  }

  Future<void> _attachRemoteStreamToView(String streamID, int viewID) async {
    if (!mounted || _isDisposed || !_remoteStreams.containsKey(streamID)) return;
    final seq = (_remoteAttachSeq[streamID] ?? 0) + 1;
    _remoteAttachSeq[streamID] = seq;
    _remoteViewIDs[streamID] = viewID;

    final canvas = ZegoCanvas(
      viewID,
      viewMode: kIsWeb ? ZegoViewMode.AspectFit : ZegoViewMode.AspectFill,
    );

    try {
      if (_remotePlayingStreams.contains(streamID)) {
        try {
          await ZegoExpressEngine.instance.updatePlayingCanvas(streamID, canvas);
        } catch (_) {
          if (!mounted || _isDisposed || _remoteAttachSeq[streamID] != seq) return;
          try {
            await ZegoExpressEngine.instance.stopPlayingStream(streamID);
          } catch (_) {}
          await ZegoExpressEngine.instance.startPlayingStream(streamID, canvas: canvas);
        }
      } else {
        await ZegoExpressEngine.instance.startPlayingStream(streamID, canvas: canvas);
        _remotePlayingStreams.add(streamID);
      }

      if (!mounted || _isDisposed || _remoteAttachSeq[streamID] != seq) return;
      await ZegoExpressEngine.instance.mutePlayStreamVideo(streamID, false);
      await ZegoExpressEngine.instance.mutePlayStreamAudio(streamID, false);
      await ZegoExpressEngine.instance.setPlayVolume(streamID, 100);
      await ZegoExpressEngine.instance.setAllPlayStreamVolume(100);
      await ZegoExpressEngine.instance.muteAllPlayStreamAudio(false);
      if (!kIsWeb) {
        try {
          await ZegoExpressEngine.instance.setAudioRouteToSpeaker(_isSpeakerOn);
        } catch (_) {}
      }
    } catch (e) {
      debugPrint('Zego remote attach failed ($streamID / view $viewID): $e');
      if (mounted && !_isDisposed && _remoteAttachSeq[streamID] == seq) {
        setState(() {
          _roomDiagnosticStatus = '⚠️ تعذّر عرض بث الطرف الآخر — أعد المحاولة';
          _roomDiagnosticIsError = true;
        });
      }
    }
  }

  void _notifyFollowersLiveOnce() {
    if (_notifiedLiveOnce || widget.classRoomId == null) return;
    _notifiedLiveOnce = true;
    _apiClient.notifyClassLive(widget.classRoomId!).then((_) {}, onError: (_) {});
  }

  Future<void> _syncCdnRelays(String streamId) async {
    final targetUrls = await RtmpRelayService.loadAllEnabledUrls();
    // Remove old CDN targets not in new list
    for (final oldUrl in List<String>.from(_activeCdnUrls)) {
      if (!targetUrls.contains(oldUrl)) {
        try {
          await ZegoExpressEngine.instance.removePublishCdnUrl(streamId, oldUrl);
        } catch (_) {}
      }
    }
    final active = <String>[];
    for (final url in targetUrls) {
      try {
        final res = await ZegoExpressEngine.instance.addPublishCdnUrl(streamId, url);
        if (res.errorCode == 0) {
          active.add(url);
        } else if (mounted) {
          AppFeedback.showError(context, 'تعذر ربط البث الخارجي (RTMP)', 'كود Zego: ${res.errorCode}');
        }
      } catch (_) {}
    }
    if (mounted) {
      setState(() => _activeCdnUrls = active);
    }
  }

  Future<void> _clearCdnRelays(String streamId) async {
    for (final url in List<String>.from(_activeCdnUrls)) {
      try {
        await ZegoExpressEngine.instance.removePublishCdnUrl(streamId, url);
      } catch (_) {}
    }
    if (mounted) {
      setState(() => _activeCdnUrls = []);
    }
  }

  Future<void> _showRtmpRelaySheet() async {
    if (!mounted) return;
    await SheikhStreamChannelsSheet.show(
      context,
      onChanged: () async {
        if (_isPublishing) {
          final streamId = 'stream_${widget.roomId}_$_zegoUserId';
          await _syncCdnRelays(streamId);
        }
      },
    );
  }

  Future<void> _autoCloseRoomIfEmpty() async {
    if (_hasEndedClass || widget.classRoomId == null) return;
    if (_remoteUsers.isNotEmpty) return;
    _hasEndedClass = true;
    try {
      await _apiClient
          .endClass(
            widget.classRoomId!,
            autoCloseEmpty: true,
            liveCount: 0,
          )
          .timeout(const Duration(seconds: 4));
    } catch (_) {}
  }

  Future<void> _leaveRoomGracefully() async {
    if (_isLeavingRoom) return;
    _isLeavingRoom = true;
    try {
      if (_isRecording) {
        await _stopMixedAudioRecording();
        if (widget.classRoomId != null && _pendingRecordingPath != null) {
          await _uploadRecordingToServer(keepOpen: true);
        }
      }
      try {
        await ZegoExpressEngine.instance.stopPreview();
        if (_isPublishing) {
          final streamId = 'stream_${widget.roomId}_$_zegoUserId';
          if (_activeCdnUrls.isNotEmpty) {
            await _clearCdnRelays(streamId);
          }
          await ZegoExpressEngine.instance.stopPublishingStream();
          _isPublishing = false;
        }
      } catch (_) {}
      await _autoCloseRoomIfEmpty();
    } finally {
      if (mounted && Navigator.of(context).canPop()) {
        Navigator.of(context).pop();
      }
    }
  }

  Future<void> _stopCallPublish() async {
    // إذا لم يكن هناك أي مشارك آخر داخل الحلقة، إغلاق المكالمة يغلق الحلقة تلقائياً ويخرج بنظافة
    if (_remoteUsers.isEmpty && widget.classRoomId != null) {
      await _leaveRoomGracefully();
      return;
    }
    if (_isRecording) {
      await _stopMixedAudioRecording();
      if (widget.classRoomId != null && _pendingRecordingPath != null) {
        await _uploadRecordingToServer(keepOpen: true);
      }
    }
    try {
      await ZegoExpressEngine.instance.stopPreview();
      if (_isPublishing) {
        final streamId = 'stream_${widget.roomId}_$_zegoUserId';
        if (_activeCdnUrls.isNotEmpty) {
          await _clearCdnRelays(streamId);
        }
        await ZegoExpressEngine.instance.stopPublishingStream();
        _isPublishing = false;
      }
    } catch (_) {}
    if (mounted) {
      setState(() {
        _localVideoWidget = null;
        _localViewID = null;
        _isCallActive = false;
        _isCallStarted = false;
        _isScreenSharing = false;
        _isPipMode = false;
      });
    }
  }

  Future<void> _destroyZego() async {
    // احتياطي: عند تدمير الشاشة دون وجود أي متصل آخر في الحلقة، أُغلقها تلقائياً على السيرفر
    if (!_hasEndedClass &&
        _remoteUsers.isEmpty &&
        widget.classRoomId != null) {
      _hasEndedClass = true;
      try {
        _apiClient
            .endClass(
              widget.classRoomId!,
              autoCloseEmpty: true,
              liveCount: 0,
            )
            .then((_) {}, onError: (_) {});
      } catch (_) {}
    }
    try {
      ZegoExpressEngine.onRoomStateUpdate = null;
      ZegoExpressEngine.onRoomStreamUpdate = null;
      ZegoExpressEngine.onRoomUserUpdate = null;
      ZegoExpressEngine.onIMRecvBroadcastMessage = null;
      ZegoExpressEngine.onRemoteCameraStateUpdate = null;
      ZegoExpressEngine.onCapturedSoundLevelUpdate = null;
      ZegoExpressEngine.onMixedAudioData = null;
      try {
        await ZegoExpressEngine.instance.stopSoundLevelMonitor();
      } catch (_) {}
      if (_audioRecorder.isRecording) {
        final orphan = await _audioRecorder.stopRecording();
        await _audioRecorder.deleteLocalFile(orphan);
      } else {
        await _audioRecorder.deleteLocalFile(_pendingRecordingPath);
      }
      await ZegoExpressEngine.instance.stopPreview();
      if (_isPublishing) {
        await ZegoExpressEngine.instance.stopPublishingStream();
      }
      await ZegoExpressEngine.instance.logoutRoom(widget.roomId);
      await ZegoExpressEngine.destroyEngine();
    } catch (_) {}
  }

  String _formatCallTimer(int seconds) {
    final m = (seconds ~/ 60).toString().padLeft(2, '0');
    final s = (seconds % 60).toString().padLeft(2, '0');
    return '$m:$s';
  }

  // إرسال رسالة في الشات (عبر السيرفر + ZEGOCLOUD فوراً بعد الفحص الرقابي)
  Future<void> _sendMessage() async {
    final text = _messageController.text.trim();
    if (text.isEmpty) return;

    final allowed = await ModerationService.instance.allowOutgoingChatOrAlertAdmin(
      context,
      text: text,
      contentType: 'room_chat',
      contentId: '${widget.classRoomId ?? widget.roomId}',
      contextLabel: 'شات حلقة: ${widget.circleTitle}',
    );
    if (!allowed) {
      _messageController.clear();
      return;
    }

    final now = TimeOfDay.now();
    final timeStr = '${now.hour.toString().padLeft(2, '0')}:${now.minute.toString().padLeft(2, '0')}';

    setState(() {
      _messages.add({
        'sender': _currentUserName,
        'role': 'me',
        'message': text,
        'time': timeStr,
        'isMe': true,
      });
      _messageController.clear();
    });
    _scrollToBottom();

    // إرسال فوري عبر ZEGOCLOUD للطرف الآخر داخل الغرفة
    try {
      final bRes = await ZegoExpressEngine.instance.sendBroadcastMessage(widget.roomId, text);
      if (bRes.errorCode != 0 && widget.classRoomId == null && mounted) {
        AppFeedback.showError(context, 'بث الرسالة عبر Zego', 'كود الخطأ: ${bRes.errorCode}');
      }
    } catch (e) {
      if (widget.classRoomId == null && mounted) {
        AppFeedback.showError(context, 'إرسال الرسالة الفورية', e);
      }
    }

    // حفظ وإرسال الرسالة عبر السيرفر
    if (widget.classRoomId != null) {
      try {
        await _apiClient.sendClassMessage(widget.classRoomId!, text);
        await _loadServerMessages();
      } catch (e) {
        if (mounted) {
          AppFeedback.showError(context, 'حفظ وإرسال الرسالة للسيرفر', e);
        }
      }
    } else if (mounted) {
      AppFeedback.showError(context, 'مزامنة الرسالة', 'لا يوجد معرف حلقة على السيرفر لهذه الغرفة');
    }
  }

  // إرفاق صورة أو ملف شرح ورفعه للسيرفر ليظهر لكل المشاركين
  Future<void> _pickChatAttachment() async {
    try {
      final res = await FilePicker.platform.pickFiles(
        type: FileType.custom,
        allowedExtensions: ['png', 'jpg', 'jpeg', 'webp', 'pdf'],
      );
      if (res == null || res.files.isEmpty) return;
      final picked = res.files.first;
      final path = picked.path;
      final name = picked.name;
      final isImage = RegExp(r'\.(png|jpe?g|webp)$', caseSensitive: false).hasMatch(name);

      if (widget.classRoomId != null && path != null && isImage) {
        AppFeedback.showSuccess(context, 'جاري رفع مرفق الشرح "$name"...');
        await _apiClient.sendClassAttachment(
          widget.classRoomId!,
          filePath: path,
          message: '📎 مرفق شرح: $name',
        );
        await _loadServerMessages();
        if (mounted) AppFeedback.showSuccess(context, 'تم إرسال المرفق للجميع ✅');
      } else {
        final msgText = '📎 مرفق شرح: $name';
        try {
          await ZegoExpressEngine.instance.sendBroadcastMessage(widget.roomId, msgText);
        } catch (_) {}
        if (widget.classRoomId != null) {
          await _apiClient.sendClassMessage(widget.classRoomId!, msgText);
          await _loadServerMessages();
        }
        if (mounted && !isImage) {
          AppFeedback.showSuccess(context, 'تم إرسال إشعار الملف في الشات (السيرفر يدعم عرض الصور مباشرة)');
        }
      }
    } catch (e) {
      if (mounted) {
        AppFeedback.showError(context, 'إرسال المرفق', e);
      }
    }
  }

  // مشاركة رابط الحلقة (مطابق للصورة 13)
  void _shareChapter() {
    final link = DeepLinkService.getCircleShareLink(
      widget.classRoomId ?? 110,
      circleTitle: widget.circleTitle,
    );

    showModalBottomSheet(
      context: context,
      backgroundColor: Colors.transparent,
      builder: (ctx) => Container(
        padding: const EdgeInsets.all(20),
        decoration: const BoxDecoration(
          color: Color(0xFF262A2E), // الخلفية الداكنة من الصورة 13
          borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
        ),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                GestureDetector(
                  onTap: () => Navigator.pop(ctx),
                  child: const Text('إلغاء', style: TextStyle(color: Colors.blueAccent, fontSize: 16)),
                ),
                const Text('مشاركة النص', style: TextStyle(color: Colors.white, fontSize: 18, fontWeight: FontWeight.bold)),
                const SizedBox(width: 40),
              ],
            ),
            const SizedBox(height: 18),

            // Share Text Box with Copy Icon
            Container(
              padding: const EdgeInsets.all(14),
              decoration: BoxDecoration(
                color: const Color(0xFF1B1D20),
                borderRadius: BorderRadius.circular(16),
              ),
              child: Row(
                children: [
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text('حلقة: ${widget.circleTitle}',
                            style: const TextStyle(color: Colors.white, fontWeight: FontWeight.bold, fontSize: 14)),
                        Text('الشيخ: $_displaySheikhName',
                            style: const TextStyle(color: Colors.grey, fontSize: 12)),
                        Text(link, style: const TextStyle(color: Colors.blue, fontSize: 11)),
                      ],
                    ),
                  ),
                  IconButton(
                    icon: const Icon(Icons.copy_rounded, color: Colors.blueAccent),
                    onPressed: () {
                      Clipboard.setData(ClipboardData(text: 'حلقة: ${widget.circleTitle}\n$link'));
                      Navigator.pop(ctx);
                      ScaffoldMessenger.of(context).showSnackBar(
                        const SnackBar(content: Text('تم نسخ الرابط بنجاح!')),
                      );
                    },
                  ),
                ],
              ),
            ),
            const SizedBox(height: 20),
          ],
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return PopScope(
      canPop: false,
      onPopInvokedWithResult: (didPop, _) {
        if (didPop) return;
        if (_strictExamMode && !widget.isSheikh) {
          AppFeedback.showError(
            context,
            'وضع التسميع المشدد 🔒',
            'لا يمكن الخروج من الغرفة أثناء التسميع المشدد إلا بعد إنهاء الشيخ للوضع',
          );
          return;
        }
        _leaveRoomGracefully();
      },
      child: Directionality(
        textDirection: TextDirection.rtl,
        child: Scaffold(
        backgroundColor: const Color(0xFFFCFBE8), // الخلفية الكريمية الرسمية
        body: SafeArea(
        child: Stack(
          children: [
            // 1. الواجهة الأساسية: شاشة انتظار وشات الحلقة (من الصور 4، 11، 12)
            Column(
              children: [
                // Top Header (السهم، اسم الحلقة، المشرف، أزرار المشاركة والاتصال)
                _buildChapterHeader(),

                // Chapter Duration Card
                _buildDurationCard(),

                if (widget.isSheikh && _activeEvalStudentId != null && (!_isCallActive || _isPipMode))
                  Padding(
                    padding: const EdgeInsets.fromLTRB(16, 8, 16, 0),
                    child: _buildLiveStudentEvaluationOverlay(darkTheme: false),
                  ),

                // Live Stream Banner when remote participant is broadcasting
                if (_remoteStreams.isNotEmpty && !_isCallActive)
                  Container(
                    margin: const EdgeInsets.fromLTRB(16, 8, 16, 0),
                    padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
                    decoration: BoxDecoration(
                      color: const Color(0xFF00875A),
                      borderRadius: BorderRadius.circular(14),
                    ),
                    child: Row(
                      children: [
                        const Icon(Icons.sensors_rounded, color: Colors.white, size: 20),
                        const SizedBox(width: 8),
                        const Expanded(
                          child: Text(
                            'يوجد بث مباشر نشط الآن — اضغط للانضمام',
                            style: TextStyle(
                              fontFamily: 'Dubai',
                              color: Colors.white,
                              fontWeight: FontWeight.bold,
                              fontSize: 12,
                            ),
                          ),
                        ),
                        TextButton(
                          style: TextButton.styleFrom(
                            backgroundColor: Colors.white,
                            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 4),
                            minimumSize: Size.zero,
                            tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                            shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
                          ),
                          onPressed: () => _startCallPublish(video: true),
                          child: const Text(
                            'انضمام',
                            style: TextStyle(
                              fontFamily: 'Dubai',
                              color: Color(0xFF00875A),
                              fontWeight: FontWeight.bold,
                              fontSize: 12,
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),

                const SizedBox(height: 8),

                // Chat Messages Feed
                Expanded(
                  child: Container(
                    width: double.infinity,
                    color: Colors.white,
                    child: _messages.isEmpty
                        ? Center(
                            child: Text(
                              'لا توجد رسائل بعد — ابدأ المحادثة مع المشاركين',
                              style: TextStyle(
                                fontFamily: 'Dubai',
                                fontSize: 13,
                                color: Colors.grey.shade500,
                              ),
                            ),
                          )
                        : ListView.builder(
                            controller: _chatScrollController,
                            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
                            itemCount: _messages.length,
                            itemBuilder: (context, index) {
                              final msg = _messages[index];
                              final isMe = msg['isMe'] == true;
                              return Align(
                                alignment: isMe ? Alignment.centerLeft : Alignment.centerRight,
                                child: Container(
                                  margin: const EdgeInsets.only(bottom: 10),
                                  padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
                                  decoration: BoxDecoration(
                                    color: isMe ? const Color(0xFFE8F5E9) : const Color(0xFFF5F5F5),
                                    borderRadius: BorderRadius.circular(14),
                                    border: Border.all(
                                      color: isMe ? const Color(0xFFC8E6C9) : Colors.grey.shade200,
                                    ),
                                  ),
                                  child: Column(
                                    crossAxisAlignment: isMe ? CrossAxisAlignment.start : CrossAxisAlignment.end,
                                    children: [
                                      Text(
                                        msg['sender'] ?? '',
                                        style: TextStyle(
                                          fontFamily: 'Dubai',
                                          fontSize: 11,
                                          fontWeight: FontWeight.bold,
                                          color: isMe ? const Color(0xFF00875A) : Colors.black87,
                                        ),
                                      ),
                                      const SizedBox(height: 4),
                                      if ((msg['image_url'] ?? '').toString().isNotEmpty) ...[
                                        ClipRRect(
                                          borderRadius: BorderRadius.circular(10),
                                          child: Image.network(
                                            msg['image_url'].toString(),
                                            width: 200,
                                            fit: BoxFit.cover,
                                            errorBuilder: (_, __, ___) => const SizedBox.shrink(),
                                          ),
                                        ),
                                        const SizedBox(height: 6),
                                      ],
                                      Text(
                                        msg['message'] ?? '',
                                        style: const TextStyle(fontFamily: 'Dubai', fontSize: 13, color: Colors.black87),
                                      ),
                                      const SizedBox(height: 2),
                                      Text(
                                        msg['time'] ?? '',
                                        style: TextStyle(fontSize: 10, color: Colors.grey.shade500),
                                      ),
                                    ],
                                  ),
                                ),
                              );
                            },
                          ),
                  ),
                ),

                // Bottom Chat Input Bar (من الصورة 4 و 11)
                _buildChatInputBar(),
              ],
            ),

            // إبقاء عناصر بث الطرف الآخر حيّة في الـ DOM خارج وضع المكالمة الكاملة ليعمل الصوت وتُجهّز الكاميرا فوراً
            if (_remoteStreams.isNotEmpty &&
                (!_isCallActive || !_isCallStarted || _isPipMode || _isScreenSharing))
              Positioned(
                left: 0,
                top: 0,
                width: 2,
                height: 2,
                child: Opacity(
                  opacity: 0.01,
                  child: IgnorePointer(
                    child: Stack(children: _remoteStreams.values.toList()),
                  ),
                ),
              ),

            // 2. شاشة المكالمة الحية / المعاينة (من الصور 5، 6، 8، 14)
            if (_isCallActive && !_isPipMode)
              Positioned.fill(
                child: _isCallStarted ? _buildActiveCallView() : _buildCallPreviewView(),
              ),

            // 4. النافذة العائمة (موقوفة عند تفعيل الوضع المشدد)
            if (_isCallActive && _isPipMode && (!(_strictExamMode && !widget.isSheikh)))
              Positioned(
                left: _pipPosition.dx,
                top: _pipPosition.dy,
                child: GestureDetector(
                  onPanUpdate: (details) {
                    setState(() {
                      _pipPosition += details.delta;
                    });
                  },
                  onTap: () {
                    setState(() => _isPipMode = false); // تكبير المكالمة
                  },
                  child: Container(
                    width: 130,
                    height: 180,
                    decoration: BoxDecoration(
                      color: Colors.black,
                      borderRadius: BorderRadius.circular(16),
                      border: Border.all(color: Colors.white, width: 2),
                      boxShadow: [
                        BoxShadow(
                          color: Colors.black.withOpacity(0.3),
                          blurRadius: 10,
                          offset: const Offset(0, 4),
                        ),
                      ],
                    ),
                    child: Stack(
                      children: [
                        // Cam View / Avatar
                        Center(
                          child: Icon(
                            _isVoiceOnly ? Icons.mic_rounded : Icons.person_rounded,
                            color: Colors.white70,
                            size: 40,
                          ),
                        ),
                        // Close Pip
                        Positioned(
                          top: 4,
                          right: 4,
                          child: GestureDetector(
                            onTap: () => setState(() => _isPipMode = false),
                            child: Container(
                              padding: const EdgeInsets.all(4),
                              decoration: const BoxDecoration(
                                color: Colors.black54,
                                shape: BoxShape.circle,
                              ),
                              child: const Icon(Icons.close, color: Colors.white, size: 14),
                            ),
                          ),
                        ),
                        // Timer
                        Positioned(
                          top: 6,
                          left: 6,
                          child: Text(
                            _formatCallTimer(_callSeconds),
                            style: const TextStyle(color: Colors.white, fontSize: 10, fontWeight: FontWeight.bold),
                          ),
                        ),
                        // Label
                        Positioned(
                          bottom: 6,
                          left: 6,
                          right: 6,
                          child: Text(
                            _currentUserName,
                            textAlign: TextAlign.center,
                            style: const TextStyle(color: Colors.white, fontSize: 9, fontWeight: FontWeight.bold),
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
          ],
        ),
      ),
      ),
    ),
    );
  }

  // ── Header منظم في سطرين: اسم الحلقة بالعرض الكامل فوق، ثم الرموز والمشتركين تحت ──
  Widget _buildChapterHeader() {
    return Padding(
      padding: const EdgeInsets.fromLTRB(16.0, 10.0, 16.0, 8.0),
      child: Column(
        children: [
          // السطر الأول: زر الرجوع + اسم الحلقة والشيخ بالعرض الكامل + الصورة
          Row(
            children: [
              GestureDetector(
                onTap: _leaveRoomGracefully,
                child: Container(
                  width: 38,
                  height: 38,
                  decoration: const BoxDecoration(
                    color: Colors.white,
                    shape: BoxShape.circle,
                  ),
                  child: const Icon(Icons.arrow_forward_ios_rounded, color: Color(0xFF00875A), size: 18),
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      widget.circleTitle,
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                        fontFamily: 'Dubai',
                        fontSize: 16,
                        fontWeight: FontWeight.bold,
                        color: Color(0xFF191919),
                        height: 1.25,
                      ),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      _displaySheikhName,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(fontFamily: 'Dubai', fontSize: 12, color: Colors.grey),
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 10),
              Container(
                width: 44,
                height: 44,
                decoration: const BoxDecoration(
                  color: Color(0xFFE0E0E0),
                  shape: BoxShape.circle,
                ),
                child: const Center(
                  child: Icon(Icons.person, color: Colors.grey, size: 26),
                ),
              ),
            ],
          ),
          const SizedBox(height: 10),

          // السطر الثاني: شارة المشتركين (قابلة للضغط لعرض قائمة الطلاب) + أزرار المشاركة والتقييم والاتصال
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Flexible(
                child: GestureDetector(
                  onTap: _showParticipantsAndEvaluateSheet,
                  child: Container(
                    padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                    decoration: BoxDecoration(
                      color: const Color(0xFFF1F8F5),
                      borderRadius: BorderRadius.circular(14),
                      border: Border.all(color: const Color(0xFF00875A)),
                    ),
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        if (_isRecording) ...[
                          Container(
                            padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                            decoration: BoxDecoration(
                              color: Colors.red.shade700,
                              borderRadius: BorderRadius.circular(8),
                            ),
                            child: Row(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                const Icon(Icons.fiber_manual_record, color: Colors.white, size: 8),
                                const SizedBox(width: 3),
                                Text(
                                  'REC ${_formatCallTimer(_recordedSeconds)}',
                                  style: const TextStyle(color: Colors.white, fontSize: 10, fontWeight: FontWeight.bold),
                                ),
                              ],
                            ),
                          ),
                          const SizedBox(width: 6),
                        ],
                        const Icon(Icons.people_alt_outlined, color: Color(0xFF00875A), size: 15),
                        const SizedBox(width: 4),
                        Flexible(
                          child: Text(
                            'المشتركين $_subscribersCount / $_capacity',
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: const TextStyle(
                              fontFamily: 'Dubai',
                              fontSize: 11.5,
                              color: Color(0xFF00875A),
                              fontWeight: FontWeight.bold,
                            ),
                          ),
                        ),
                        const SizedBox(width: 2),
                        const Icon(Icons.keyboard_arrow_down_rounded, color: Color(0xFF00875A), size: 16),
                      ],
                    ),
                  ),
                ),
              ),
              const SizedBox(width: 6),
              Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  if (widget.isSheikh) ...[
                    _buildCircularTopAction(
                      icon: Icons.fact_check_outlined,
                      color: const Color(0xFF00875A),
                      onTap: _showParticipantsAndEvaluateSheet,
                    ),
                    const SizedBox(width: 6),
                    _buildCircularTopAction(
                      icon: Icons.menu_book_rounded,
                      color: _allowStudentsMushaf ? const Color(0xFF00875A) : Colors.deepOrange,
                      onTap: _openRoomMushaf,
                    ),
                    const SizedBox(width: 6),
                  ] else ...[
                    _buildCircularTopAction(
                      icon: Icons.back_hand_rounded,
                      color: _isHandRaised ? Colors.amber.shade800 : const Color(0xFF191919),
                      onTap: _toggleHandRaise,
                    ),
                    const SizedBox(width: 6),
                  ],
                  _buildCircularTopAction(
                    icon: Icons.share_outlined,
                    color: const Color(0xFF00875A),
                    onTap: _shareChapter,
                  ),
                  if (widget.isSheikh) ...[
                    const SizedBox(width: 6),
                    _buildCircularTopAction(
                      icon: Icons.cast_connected_rounded,
                      color: _activeCdnUrls.isNotEmpty ? const Color(0xFF00875A) : const Color(0xFF191919),
                      onTap: _showRtmpRelaySheet,
                    ),
                  ],
                  if (_canCloseCircle) ...[
                    const SizedBox(width: 6),
                    _buildCircularTopAction(
                      icon: Icons.power_settings_new,
                      color: Colors.red.shade700,
                      onTap: _endSessionPrompt,
                    ),
                  ],
                  const SizedBox(width: 6),
                  _buildCircularTopAction(
                    icon: Icons.call_outlined,
                    color: const Color(0xFF191919),
                    onTap: () => _startCallPublish(video: false),
                  ),
                  const SizedBox(width: 6),
                  _buildCircularTopAction(
                    icon: Icons.videocam_outlined,
                    color: const Color(0xFF191919),
                    onTap: () async {
                      setState(() {
                        _isCallActive = true;
                        _isVoiceOnly = false;
                        _isCameraOn = true;
                        _isCallStarted = false;
                        _localVideoWidget = null;
                        _localViewID = null;
                      });
                      try {
                        await ZegoExpressEngine.instance.enableCamera(true);
                        await ZegoExpressEngine.instance.createCanvasView((viewID) {
                          _localViewID = viewID;
                          final canvas = ZegoCanvas(viewID, viewMode: ZegoViewMode.AspectFill);
                          ZegoExpressEngine.instance.startPreview(canvas: canvas);
                        }).then((widgetView) {
                          if (mounted && widgetView != null) {
                            setState(() => _localVideoWidget = widgetView);
                          }
                        });
                      } catch (_) {}
                    },
                  ),
                ],
              ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _buildCircularTopAction({
    required IconData icon,
    required Color color,
    required VoidCallback onTap,
  }) {
    return GestureDetector(
      onTap: onTap,
      child: Container(
        width: 34,
        height: 34,
        decoration: BoxDecoration(
          color: Colors.white,
          shape: BoxShape.circle,
          border: Border.all(color: Colors.grey.shade300),
        ),
        child: Center(
          child: Icon(icon, color: color, size: 18),
        ),
      ),
    );
  }

  // ── بطاقة مدة الحلقة + شريط التشخيص الواضح لحالة الاتصال ──
  Widget _buildDurationCard() {
    return Column(
      children: [
        Container(
          margin: const EdgeInsets.symmetric(horizontal: 16),
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
          decoration: BoxDecoration(
            color: Colors.white,
            borderRadius: BorderRadius.circular(16),
            border: Border.all(color: Colors.grey.shade300),
          ),
          child: Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 6),
                decoration: BoxDecoration(
                  color: const Color(0xFFE8F5E9),
                  borderRadius: BorderRadius.circular(12),
                  border: Border.all(color: const Color(0xFF00875A)),
                ),
                child: Text(
                  _formatCallTimer(_chapterMinutes * 60 + 25),
                  style: const TextStyle(
                    fontFamily: 'Dubai',
                    fontSize: 16,
                    fontWeight: FontWeight.bold,
                    color: Color(0xFF00875A),
                  ),
                ),
              ),
              const Row(
                children: [
                  Text(
                    'مدة الحلقة',
                    style: TextStyle(
                      fontFamily: 'Dubai',
                      fontSize: 15,
                      fontWeight: FontWeight.bold,
                      color: Color(0xFF191919),
                    ),
                  ),
                  SizedBox(width: 8),
                  Icon(Icons.access_time_rounded, color: Color(0xFF191919), size: 22),
                ],
              ),
            ],
          ),
        ),
        Padding(
          padding: const EdgeInsets.fromLTRB(18, 6, 18, 0),
          child: Row(
            children: [
              Icon(
                _roomDiagnosticIsError ? Icons.error_outline : Icons.wifi_tethering_rounded,
                size: 14,
                color: _roomDiagnosticIsError ? Colors.red.shade700 : const Color(0xFF00875A),
              ),
              const SizedBox(width: 6),
              Expanded(
                child: Text(
                  _roomDiagnosticStatus,
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    fontFamily: 'Dubai',
                    fontSize: 11,
                    color: _roomDiagnosticIsError ? Colors.red.shade700 : const Color(0xFF00875A),
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ),
              if (_isSilentSupervisor)
                Container(
                  margin: const EdgeInsets.only(right: 6),
                  padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                  decoration: BoxDecoration(
                    color: const Color(0xFF103525),
                    borderRadius: BorderRadius.circular(12),
                  ),
                  child: const Text(
                    'وضع الإشراف (مستمع صامت)',
                    style: TextStyle(fontFamily: 'Dubai', fontSize: 10, color: Colors.white, fontWeight: FontWeight.bold),
                  ),
                )
              else if (_queueCurrentSpeakerName != null || (_currentUserId != null && _queueWaitingUserIds.contains(_currentUserId)))
                Container(
                  margin: const EdgeInsets.only(right: 6),
                  padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                  decoration: BoxDecoration(
                    color: Colors.amber.shade100,
                    borderRadius: BorderRadius.circular(12),
                    border: Border.all(color: Colors.amber.shade600),
                  ),
                  child: Text(
                    (_currentUserId != null && _queueWaitingUserIds.contains(_currentUserId))
                        ? 'دورك في الطابور: #${_queueWaitingUserIds.indexOf(_currentUserId!) + 1}'
                        : 'يُسمّع الآن: ${_queueCurrentSpeakerName ?? ''}',
                    style: const TextStyle(fontFamily: 'Dubai', fontSize: 10, color: Color(0xFF78350F), fontWeight: FontWeight.bold),
                  ),
                ),
            ],
          ),
        ),
      ],
    );
  }

  // ── شريط الإدخال في الشات من الصورة 4 ──
  Widget _buildChatInputBar() {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
      color: Colors.white,
      child: Row(
        children: [
          // Send Button
          GestureDetector(
            onTap: _sendMessage,
            child: Container(
              width: 44,
              height: 44,
              decoration: const BoxDecoration(
                color: Color(0xFF00875A),
                shape: BoxShape.circle,
              ),
              child: const Center(
                child: Icon(Icons.send_rounded, color: Colors.white, size: 20),
              ),
            ),
          ),
          const SizedBox(width: 10),

          // Text Field with attachment & emoji inside
          Expanded(
            child: Container(
              decoration: BoxDecoration(
                color: const Color(0xFFF7F7F7),
                borderRadius: BorderRadius.circular(24),
                border: Border.all(color: Colors.grey.shade300),
              ),
              child: Row(
                children: [
                  const SizedBox(width: 12),
                  // Emoji icon
                  GestureDetector(
                    onTap: () {
                      _messageController.text += '🌸 ';
                    },
                    child: const Icon(Icons.emoji_emotions_outlined, color: Colors.grey, size: 22),
                  ),
                  const SizedBox(width: 8),

                  // Attachment Paperclip (فتح لاختيار الصور والملفات من الصورة 10)
                  GestureDetector(
                    onTap: _pickChatAttachment,
                    child: const Icon(Icons.attach_file_rounded, color: Colors.grey, size: 22),
                  ),
                  const SizedBox(width: 8),

                  Expanded(
                    child: TextField(
                      controller: _messageController,
                      textAlign: TextAlign.right,
                      style: const TextStyle(fontFamily: 'Dubai', fontSize: 13),
                      decoration: const InputDecoration(
                        hintText: 'اكتب رسالتك...',
                        hintStyle: TextStyle(color: Colors.grey, fontSize: 13, fontFamily: 'Dubai'),
                        filled: false,
                        isDense: true,
                        border: InputBorder.none,
                        enabledBorder: InputBorder.none,
                        focusedBorder: InputBorder.none,
                        disabledBorder: InputBorder.none,
                        errorBorder: InputBorder.none,
                        contentPadding: EdgeInsets.symmetric(vertical: 10),
                      ),
                      onSubmitted: (_) => _sendMessage(),
                    ),
                  ),
                  const SizedBox(width: 12),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }

  // ── معاينة الكاميرا وزر Start البنفسجي من الصورة 5 ──
  Widget _buildCallPreviewView() {
    return Container(
      color: Colors.black87,
      child: Stack(
        fit: StackFit.expand,
        children: [
          // Real Camera Preview if on & ready, otherwise standby card
          if (_isCameraOn && _localVideoWidget != null)
            _localVideoWidget!
          else
            Center(
              child: Column(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  CircleAvatar(
                    radius: 46,
                    backgroundColor: const Color(0xFF00875A).withOpacity(0.2),
                    child: const Icon(Icons.person, size: 50, color: Color(0xFF00875A)),
                  ),
                  const SizedBox(height: 12),
                  Text(
                    widget.circleTitle,
                    style: const TextStyle(color: Colors.white, fontSize: 18, fontWeight: FontWeight.bold, fontFamily: 'Dubai'),
                    textAlign: TextAlign.center,
                  ),
                  const SizedBox(height: 6),
                  const Text('الكاميرا مغلقة مؤقتاً', style: TextStyle(color: Colors.white54, fontSize: 12, fontFamily: 'Dubai')),
                ],
              ),
            ),

          // Top Header
          Positioned(
            top: 20,
            left: 16,
            right: 16,
            child: Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                GestureDetector(
                  onTap: _stopCallPublish,
                  child: Container(
                    padding: const EdgeInsets.all(8),
                    decoration: const BoxDecoration(color: Colors.black45, shape: BoxShape.circle),
                    child: const Icon(Icons.close, color: Colors.white, size: 20),
                  ),
                ),
                Expanded(
                  child: Text(
                    widget.circleTitle,
                    style: const TextStyle(color: Colors.white, fontSize: 15, fontWeight: FontWeight.bold, fontFamily: 'Dubai'),
                    textAlign: TextAlign.center,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                  ),
                ),
                GestureDetector(
                  onTap: () async {
                    setState(() => _useFrontCamera = !_useFrontCamera);
                    try {
                      await ZegoExpressEngine.instance.useFrontCamera(_useFrontCamera);
                    } catch (_) {}
                  },
                  child: Container(
                    padding: const EdgeInsets.all(8),
                    decoration: const BoxDecoration(color: Colors.black45, shape: BoxShape.circle),
                    child: const Icon(Icons.cameraswitch_outlined, color: Colors.white, size: 20),
                  ),
                ),
              ],
            ),
          ),

          // Purple Start Button (من الصورة 5)
          Positioned(
            bottom: 40,
            left: 40,
            right: 40,
            child: Column(
              children: [
                SizedBox(
                  width: 200,
                  height: 50,
                  child: ElevatedButton(
                    style: ElevatedButton.styleFrom(
                      backgroundColor: const Color(0xFF7C4DFF), // البنفسجي المطابق للصورة 5
                      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(25)),
                      elevation: 4,
                    ),
                    onPressed: () {
                      // بدء الحلقة بالصوت فقط افتراضياً (ويمكن تفعيل الكاميرا 360p من شريط التحكم)
                      _startCallPublish(video: false);
                    },
                    child: const Text(
                      'بدء صوتي 🎙️',
                      style: TextStyle(fontSize: 18, fontWeight: FontWeight.bold, color: Colors.white),
                    ),
                  ),
                ),
                const SizedBox(height: 12),
                Container(
                  padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 4),
                  decoration: BoxDecoration(
                    color: Colors.black54,
                    borderRadius: BorderRadius.circular(16),
                  ),
                  child: Text(
                    _currentUserName,
                    style: const TextStyle(color: Colors.white, fontSize: 12),
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  // ── واجهة المكالمة الحية النشطة من الصور 6 و 8 و 14 ──
  Widget _buildActiveCallView() {
    return Container(
      color: const Color(0xFF1E2024),
      child: Column(
        children: [
          // Video Area
          Expanded(
            child: Stack(
              children: [
                // Main Content (Video or Screen Share or Voice Avatar)
                if (_isScreenSharing)
                  // مشاركة الشاشة من الصورة 8
                  Container(
                    color: const Color(0xFF2B2E33),
                    child: Center(
                      child: Column(
                        mainAxisAlignment: MainAxisAlignment.center,
                        children: [
                          const Text(
                            'أنت تشارك الشاشة الآن',
                            style: TextStyle(color: Colors.white, fontSize: 18, fontWeight: FontWeight.bold),
                          ),
                          const SizedBox(height: 16),
                          OutlinedButton(
                            style: OutlinedButton.styleFrom(
                              side: const BorderSide(color: Colors.redAccent, width: 2),
                              padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 12),
                              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
                            ),
                            onPressed: () {
                              setState(() => _isScreenSharing = false);
                            },
                            child: const Text(
                              'إيقاف المشاركة',
                              style: TextStyle(color: Colors.redAccent, fontWeight: FontWeight.bold),
                            ),
                          ),
                        ],
                      ),
                    ),
                  )
                else if (_isVoiceOnly &&
                    !_remoteStreams.keys.any((id) => _remoteCameraOn[id] != false))
                  // مكالمة صوتية مع عرض اسم الطرف المتصل + إبقاء عناصر البث حيّة في الـ DOM ليعمل الصوت على المتصفح/الكمبيوتر
                  Stack(
                    children: [
                      if (_remoteStreams.isNotEmpty)
                        Positioned(
                          left: 0,
                          top: 0,
                          width: 2,
                          height: 2,
                          child: Opacity(
                            opacity: 0.01,
                            child: IgnorePointer(
                              child: Stack(
                                children: _remoteStreams.values.toList(),
                              ),
                            ),
                          ),
                        ),
                      Center(
                        child: Column(
                          mainAxisAlignment: MainAxisAlignment.center,
                          children: [
                            Container(
                              width: 120,
                              height: 120,
                              decoration: const BoxDecoration(
                                color: Color(0xFF00875A),
                                shape: BoxShape.circle,
                              ),
                              child: Center(
                                child: Text(
                                  _currentUserName.isNotEmpty ? String.fromCharCode(_currentUserName.runes.first) : 'إ',
                                  style: const TextStyle(fontSize: 48, fontWeight: FontWeight.bold, color: Colors.white),
                                ),
                              ),
                            ),
                            const SizedBox(height: 16),
                            Text(
                              _remoteUsers.isNotEmpty
                                  ? 'متصل صوتياً مع: ${_remoteUsers.values.join("، ")}'
                                  : 'المكالمة الصوتية نشطة — في انتظار الطرف الآخر...',
                              style: const TextStyle(color: Colors.white70, fontSize: 13, fontFamily: 'Dubai'),
                              textAlign: TextAlign.center,
                            ),
                          ],
                        ),
                      ),
                    ],
                  )
                else
                  // Video Stream View: Remote video primary + Local camera preview PiP
                  Builder(
                    builder: (_) {
                      final activeRemoteVideos = _remoteStreams.entries
                          .where((e) => _remoteCameraOn[e.key] != false)
                          .map((e) => e.value)
                          .toList();
                      final audioOnlyRemoteStreams = _remoteStreams.entries
                          .where((e) => _remoteCameraOn[e.key] == false)
                          .map((e) => e.value)
                          .toList();
                      return Container(
                        color: const Color(0xFF1B1D21),
                        child: Stack(
                          fit: StackFit.expand,
                          children: [
                            // إبقاء تيارات الصوت (الكاميرا مغلقة) مركّبة في الـ DOM ليعمل الصوت على اللاب
                            if (audioOnlyRemoteStreams.isNotEmpty)
                              Positioned(
                                left: 0,
                                top: 0,
                                width: 2,
                                height: 2,
                                child: Opacity(
                                  opacity: 0.01,
                                  child: IgnorePointer(
                                    child: Stack(children: audioOnlyRemoteStreams),
                                  ),
                                ),
                              ),
                            if (activeRemoteVideos.isNotEmpty)
                              activeRemoteVideos.length == 1
                                  ? Positioned.fill(child: activeRemoteVideos.first)
                                  : Positioned.fill(
                                      child: GridView.count(
                                        crossAxisCount: 2,
                                        children: activeRemoteVideos,
                                      ),
                                    )
                            else if (_isCameraOn && _localVideoWidget != null)
                              _localVideoWidget!
                            else
                              Center(
                                child: Column(
                                  mainAxisAlignment: MainAxisAlignment.center,
                                  children: [
                                    CircleAvatar(
                                      radius: 46,
                                      backgroundColor: const Color(0xFF00875A).withOpacity(0.2),
                                      child: Icon(
                                        widget.isSheikh ? Icons.school_rounded : Icons.person_rounded,
                                        size: 48,
                                        color: const Color(0xFF00875A),
                                      ),
                                    ),
                                    const SizedBox(height: 12),
                                    Text(
                                      widget.circleTitle,
                                      style: const TextStyle(color: Colors.white70, fontSize: 16, fontFamily: 'Dubai', fontWeight: FontWeight.bold),
                                      textAlign: TextAlign.center,
                                    ),
                                    const SizedBox(height: 4),
                                    const Text('الكاميرا مغلقة (البث الصوتي نشط)', style: TextStyle(color: Colors.white38, fontSize: 12, fontFamily: 'Dubai')),
                                  ],
                                ),
                              ),

                            // Local Camera Preview thumbnail when viewing Remote Video
                            if (activeRemoteVideos.isNotEmpty && _isCameraOn && _localVideoWidget != null)
                              Positioned(
                                top: 66,
                                right: 16,
                                child: Container(
                                  width: 100,
                                  height: 140,
                                  decoration: BoxDecoration(
                                    borderRadius: BorderRadius.circular(12),
                                    border: Border.all(color: Colors.white, width: 2),
                                    boxShadow: const [BoxShadow(color: Colors.black54, blurRadius: 8)],
                                  ),
                                  clipBehavior: Clip.antiAlias,
                                  child: _localVideoWidget!,
                                ),
                              ),
                            // Live Audio Voice Wave Indicator
                            if (!_isMicMuted && _soundLevel > 3)
                              Positioned(
                                bottom: 16,
                                right: 16,
                                child: Container(
                                  padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                                  decoration: BoxDecoration(
                                    color: const Color(0xFF00875A).withOpacity(0.9),
                                    borderRadius: BorderRadius.circular(12),
                                  ),
                                  child: const Row(
                                    mainAxisSize: MainAxisSize.min,
                                    children: [
                                      Icon(Icons.graphic_eq_rounded, color: Colors.white, size: 16),
                                      SizedBox(width: 4),
                                      Text(
                                        'الصوت متصل 🎙️',
                                        style: TextStyle(color: Colors.white, fontSize: 11, fontWeight: FontWeight.bold, fontFamily: 'Dubai'),
                                      ),
                                    ],
                                  ),
                                ),
                              ),
                          ],
                        ),
                      );
                    },
                  ),

                // Top Controls Overlay (من الصورة 6)
                Positioned(
                  top: 16,
                  left: 16,
                  right: 16,
                  child: Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      // أزرار المشاركة والتحكم السريع (الشيخ: قفل المصحف + الوضع المشدد | الطالب: شارة المراقبة)
                      Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          GestureDetector(
                            onTap: _shareChapter,
                            child: Container(
                              padding: const EdgeInsets.all(6),
                              decoration: BoxDecoration(
                                color: Colors.black45,
                                borderRadius: BorderRadius.circular(8),
                              ),
                              child: const Icon(Icons.share_outlined, color: Colors.white, size: 18),
                            ),
                          ),
                          if (widget.isSheikh) ...[
                            const SizedBox(width: 6),
                            GestureDetector(
                              onTap: () => _toggleStudentsMushaf(),
                              child: Container(
                                padding: const EdgeInsets.all(6),
                                decoration: BoxDecoration(
                                  color: _allowStudentsMushaf ? const Color(0xFF00875A) : Colors.black54,
                                  borderRadius: BorderRadius.circular(8),
                                  border: Border.all(
                                    color: _allowStudentsMushaf ? Colors.white70 : Colors.orange,
                                  ),
                                ),
                                child: Icon(
                                  _allowStudentsMushaf ? Icons.menu_book_rounded : Icons.lock_outline,
                                  color: Colors.white,
                                  size: 18,
                                ),
                              ),
                            ),
                            const SizedBox(width: 6),
                            GestureDetector(
                              onTap: () => _toggleStrictMode(),
                              child: Container(
                                padding: const EdgeInsets.all(6),
                                decoration: BoxDecoration(
                                  color: _strictExamMode ? Colors.red.shade700 : Colors.black54,
                                  borderRadius: BorderRadius.circular(8),
                                  border: Border.all(color: Colors.white24),
                                ),
                                child: const Icon(Icons.security_rounded, color: Colors.white, size: 18),
                              ),
                            ),
                          ] else if (_strictExamMode) ...[
                            const SizedBox(width: 6),
                            Container(
                              padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                              decoration: BoxDecoration(
                                color: Colors.red.shade700.withOpacity(0.9),
                                borderRadius: BorderRadius.circular(8),
                              ),
                              child: const Text(
                                '🔒 مراقبة مشددة',
                                style: TextStyle(
                                  fontFamily: 'Dubai',
                                  color: Colors.white,
                                  fontSize: 10,
                                  fontWeight: FontWeight.bold,
                                ),
                              ),
                            ),
                          ],
                        ],
                      ),

                      // Timer & Recording Indicator
                      Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          if (_isRecording)
                            Container(
                              margin: const EdgeInsets.only(left: 6),
                              padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                              decoration: BoxDecoration(
                                color: Colors.red.shade700,
                                borderRadius: BorderRadius.circular(10),
                              ),
                              child: Row(
                                mainAxisSize: MainAxisSize.min,
                                children: [
                                  const Icon(Icons.fiber_manual_record, color: Colors.white, size: 8),
                                  const SizedBox(width: 4),
                                  Text(
                                    'REC ${_formatCallTimer(_recordedSeconds)}',
                                    style: const TextStyle(color: Colors.white, fontSize: 10, fontWeight: FontWeight.bold),
                                  ),
                                ],
                              ),
                            ),
                          Text(
                            _formatCallTimer(_callSeconds),
                            style: const TextStyle(color: Colors.white, fontSize: 14, fontWeight: FontWeight.bold),
                          ),
                        ],
                      ),

                      // Attendees Pill (تفتح قائمة المشتركين والتقييم) + End Call X
                      Row(
                        children: [
                          GestureDetector(
                            onTap: _showParticipantsAndEvaluateSheet,
                            child: Container(
                              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
                              decoration: BoxDecoration(
                                color: Colors.black54,
                                borderRadius: BorderRadius.circular(16),
                                border: Border.all(color: Colors.white24),
                              ),
                              child: Row(
                                children: [
                                  Text(
                                    'المشتركين $_subscribersCount • متصل ${1 + _remoteUsers.length}',
                                    style: const TextStyle(
                                      fontFamily: 'Dubai',
                                      color: Colors.white,
                                      fontWeight: FontWeight.bold,
                                      fontSize: 11,
                                    ),
                                  ),
                                  const SizedBox(width: 4),
                                  const Icon(Icons.people_alt_outlined, color: Color(0xFF00C48C), size: 14),
                                ],
                              ),
                            ),
                          ),
                          const SizedBox(width: 8),

                          // End Call X Button
                          GestureDetector(
                            onTap: _stopCallPublish,
                            child: Container(
                              padding: const EdgeInsets.all(6),
                              decoration: const BoxDecoration(
                                color: Colors.black54,
                                shape: BoxShape.circle,
                              ),
                              child: const Icon(Icons.close, color: Colors.white, size: 18),
                            ),
                          ),
                        ],
                      ),
                    ],
                  ),
                ),

                // لوحة التقييم الحي فوق الفيديو (للشيخ عند اختيار طالب) أو زر اختيار الطالب للتسميع
                if (widget.isSheikh && _activeEvalStudentId != null)
                  Positioned(
                    bottom: 10,
                    left: 10,
                    right: 10,
                    child: _buildLiveStudentEvaluationOverlay(darkTheme: true),
                  )
                else ...[
                  // User Badge (bottom left of video)
                  Positioned(
                    bottom: 12,
                    left: 16,
                    child: Container(
                      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 4),
                      decoration: BoxDecoration(
                        color: Colors.black54,
                        borderRadius: BorderRadius.circular(14),
                      ),
                      child: Text(_currentUserName, style: const TextStyle(color: Colors.white, fontSize: 11)),
                    ),
                  ),
                  Positioned(
                    bottom: 10,
                    right: 14,
                    child: ElevatedButton.icon(
                      style: ElevatedButton.styleFrom(
                        backgroundColor: _canOrganizeRoom
                            ? const Color(0xFF00875A)
                            : Colors.black87,
                        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
                        minimumSize: Size.zero,
                        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
                      ),
                      onPressed: _showParticipantsAndEvaluateSheet,
                      icon: Icon(
                        widget.isSheikh
                            ? Icons.fact_check_outlined
                            : (_canOrganizeRoom ? Icons.admin_panel_settings_outlined : Icons.groups_rounded),
                        size: 16,
                        color: Colors.white,
                      ),
                      label: Text(
                        widget.isSheikh
                            ? 'تقييم طالب (${_studentEvaluations.length})'
                            : (_canOrganizeRoom
                                ? 'تنظيم الحلقة (${1 + _remoteUsers.length})'
                                : 'المشاركون / إبلاغ (${1 + _remoteUsers.length})'),
                        style: const TextStyle(
                          fontFamily: 'Dubai',
                          fontSize: 12,
                          fontWeight: FontWeight.bold,
                          color: Colors.white,
                        ),
                      ),
                    ),
                  ),
                ],
              ],
            ),
          ),

          // Bottom Action Controls Bar (محجّم للطالب، وكامل الصلاحيات للشيخ)
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
            color: const Color(0xFF131518),
            child: Row(
              mainAxisAlignment: MainAxisAlignment.spaceAround,
              children: [
                // 1. Chat toggle (مقيد في الوضع المشدد للطالب)
                _buildCallBottomAction(
                  icon: Icons.chat_bubble_outline_rounded,
                  isActive: false,
                  onTap: () {
                    if (_strictExamMode && !widget.isSheikh) {
                      AppFeedback.showError(
                        context,
                        'الوضع المشدد 🔒',
                        'لا يمكن تصغير الفيديو أثناء التسميع المشدد',
                      );
                      return;
                    }
                    setState(() => _isPipMode = true);
                  },
                ),

                // 2. Mic toggle
                _buildCallBottomAction(
                  icon: _isMicMuted ? Icons.mic_off_rounded : Icons.mic_rounded,
                  isActive: !_isMicMuted,
                  activeColor: const Color(0xFF00875A),
                  onTap: () async {
                    final nextMuted = !_isMicMuted;
                    if (!nextMuted && !kIsWeb) {
                      var micStatus = await Permission.microphone.status;
                      if (!micStatus.isGranted) {
                        micStatus = await Permission.microphone.request();
                      }
                      if (!micStatus.isGranted) {
                        if (mounted) {
                          AppFeedback.showError(
                            context,
                            'إذن الميكروفون',
                            'يرجى تفعيل إذن الميكروفون من إعدادات الهاتف',
                          );
                        }
                        return;
                      }
                      try {
                        await ZegoExpressEngine.instance.enableAudioCaptureDevice(true);
                      } catch (_) {}
                    }
                    if (mounted) setState(() => _isMicMuted = nextMuted);
                    try {
                      await ZegoExpressEngine.instance.muteMicrophone(nextMuted);
                      await ZegoExpressEngine.instance.mutePublishStreamAudio(nextMuted);
                    } catch (_) {}
                  },
                ),

                // 3. Camera toggle (ينبه الشيخ إذا أغلق الطالب الكاميرا في الوضع المشدد أو أثناء دوره، ويحترم قفل الكاميرا من المشرف/الشيخ/الأدمن)
                _buildCallBottomAction(
                  icon: _isCameraOn ? Icons.videocam_rounded : Icons.videocam_off_rounded,
                  isActive: _isCameraOn && !_isVoiceOnly,
                  activeColor: const Color(0xFF00875A),
                  onTap: () async {
                    if (!_isCameraOn && !_canOpenCameraNow) {
                      final isEn = Localizations.maybeLocaleOf(context)?.languageCode == 'en';
                      AppFeedback.showError(
                        context,
                        isEn ? 'Camera Locked' : 'الكاميرا مغلقة',
                        isEn
                            ? '📷 Camera is locked by default — it can only be enabled with Sheikh or Supervisor permission.'
                            : '📷 الكاميرا مغلقة افتراضياً — لا يمكن فتحها إلا بإذن الشيخ أو المشرف.',
                      );
                      return;
                    }
                    setState(() {
                      _isVoiceOnly = false;
                      _isCameraOn = !_isCameraOn;
                    });
                    if (!widget.isSheikh && !_isCameraOn && (_strictExamMode || _isStudentMicApproved)) {
                      _sendRoomCommand({
                        'cmd': 'student_camera_off',
                        'user_id': _currentUserId,
                        'name': _currentUserName,
                      });
                    }
                    try {
                      if (kIsWeb && _isPublishing) {
                        try {
                          await ZegoExpressEngine.instance.stopPublishingStream();
                          _isPublishing = false;
                        } catch (_) {}
                      }
                      await ZegoExpressEngine.instance.enableCamera(_isCameraOn);
                      if (_isCameraOn) {
                        if (_localVideoWidget == null) {
                          await ZegoExpressEngine.instance.createCanvasView((viewID) async {
                            _localViewID = viewID;
                            final canvas = ZegoCanvas(viewID, viewMode: ZegoViewMode.AspectFill);
                            await ZegoExpressEngine.instance.startPreview(canvas: canvas);
                            if (kIsWeb && !_isPublishing && mounted && !_isDisposed) {
                              final streamId = 'stream_${widget.roomId}_$_zegoUserId';
                              await ZegoExpressEngine.instance.startPublishingStream(streamId);
                              _isPublishing = true;
                            }
                          }).then((widgetView) {
                            if (mounted && widgetView != null) {
                              setState(() => _localVideoWidget = widgetView);
                            }
                          });
                        } else if (_localViewID != null) {
                          final canvas = ZegoCanvas(_localViewID!, viewMode: ZegoViewMode.AspectFill);
                          await ZegoExpressEngine.instance.startPreview(canvas: canvas);
                          if (kIsWeb && !_isPublishing) {
                            final streamId = 'stream_${widget.roomId}_$_zegoUserId';
                            await ZegoExpressEngine.instance.startPublishingStream(streamId);
                            _isPublishing = true;
                          }
                        }
                      } else {
                        await ZegoExpressEngine.instance.stopPreview();
                        if (kIsWeb && !_isPublishing) {
                          final streamId = 'stream_${widget.roomId}_$_zegoUserId';
                          await ZegoExpressEngine.instance.startPublishingStream(streamId);
                          _isPublishing = true;
                        }
                      }
                    } catch (_) {}
                  },
                ),

                // 4. Quran / Mushaf Uthmani (114 سورة - يتحكم الشيخ أو منظم حلقة المراجعة في فتحه ومشاركته)
                if (_canOrganizeRoom || (_allowStudentsMushaf && !_strictExamMode))
                  _buildCallBottomAction(
                    icon: Icons.menu_book_rounded,
                    isActive: _canOrganizeRoom && _allowStudentsMushaf,
                    activeColor: const Color(0xFF00875A),
                    onTap: _openRoomMushaf,
                  )
                else
                  _buildCallBottomAction(
                    icon: Icons.lock_outline_rounded,
                    isActive: false,
                    onTap: _openRoomMushaf,
                  ),

                // 5. Hand Raise ✋ (للطالب لطلب الدور للتسميع)
                if (!_canOrganizeRoom)
                  _buildCallBottomAction(
                    icon: Icons.back_hand_rounded,
                    isActive: _isHandRaised,
                    activeColor: Colors.amber.shade800,
                    onTap: _toggleHandRaise,
                  ),

                // 6-8. أدوات الشيخ الحصرية: مشاركة الشاشة، PiP، والتسجيل
                if (widget.isSheikh) ...[
                  _buildCallBottomAction(
                    icon: Icons.desktop_windows_outlined,
                    isActive: _isScreenSharing,
                    activeColor: Colors.blueAccent,
                    onTap: () {
                      setState(() => _isScreenSharing = !_isScreenSharing);
                    },
                  ),
                  _buildCallBottomAction(
                    icon: Icons.picture_in_picture_alt_outlined,
                    isActive: false,
                    onTap: () {
                      setState(() => _isPipMode = true);
                    },
                  ),
                  _buildCallBottomAction(
                    icon: _isRecording ? Icons.stop_circle_rounded : Icons.fiber_manual_record_rounded,
                    isActive: _isRecording,
                    activeColor: Colors.redAccent,
                    onTap: _toggleRecording,
                  ),
                ],
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildCallBottomAction({
    required IconData icon,
    required bool isActive,
    Color activeColor = const Color(0xFF00875A),
    required VoidCallback onTap,
  }) {
    return GestureDetector(
      onTap: onTap,
      child: Container(
        width: 44,
        height: 44,
        decoration: BoxDecoration(
          color: isActive ? Colors.white : Colors.white.withOpacity(0.12),
          shape: BoxShape.circle,
        ),
        child: Center(
          child: Icon(
            icon,
            color: isActive ? activeColor : Colors.white,
            size: 22,
          ),
        ),
      ),
    );
  }
}
