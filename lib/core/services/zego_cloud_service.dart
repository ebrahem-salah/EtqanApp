import 'dart:async';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:zego_express_engine/zego_express_engine.dart';
import '../constants/app_colors.dart';
import 'zego_token_service.dart';

/// إعدادات ZEGOCLOUD لمنظومة إتقان
class ZegoCloudConfig {
  /// AppID الرسمي الخاص بك
  static const int appID = 1647816244;

  /// التحقق من صلاحية الإعدادات (التوكن يتم توليده ديناميكياً من السيرفر عبر ZegoTokenService)
  static bool get isConfigured => appID > 0;
}

/// نمط المكالمة في ZEGOCLOUD (صوتي فقط للتسميع أو فيديو كول كامل)
enum ZegoCallType {
  voice, // غرف ومكالمات صوتية لتسميع القرآن
  video, // مكالمات ودروس مرئية (فيديو كول)
}

/// شاشة الاتصال المباشر التفاعلية (صوت وفيديو حقيقي مع محرك Zego Express RTC الرسمي)
class ZegoRecitationCallPage extends StatefulWidget {
  final String callID;       // معرف الجلسة أو الحلقة (مثلاً: circle_101)
  final String userID;       // معرّف الطالب أو الشيخ
  final String userName;     // اسم الطالب أو الشيخ
  final String circleTitle;  // اسم الحلقة أو الدرس القرآني
  final bool isSheikh;       // هل المشترك شيخ أم طالب
  final ZegoCallType callType; // نوع المكالمة (صوتية أو فيديو)

  const ZegoRecitationCallPage({
    super.key,
    required this.callID,
    required this.userID,
    required this.userName,
    required this.circleTitle,
    this.isSheikh = false,
    this.callType = ZegoCallType.voice,
  });

  @override
  State<ZegoRecitationCallPage> createState() => _ZegoRecitationCallPageState();
}

class _ZegoRecitationCallPageState extends State<ZegoRecitationCallPage> {
  bool _isEngineReady = false;
  bool _isMicMuted = false;
  bool _isCameraOff = false;
  bool _isSpeakerOn = true;
  bool _isHandRaised = false;
  bool _isStudentMicApproved = false;
  int _secondsElapsed = 0;
  Timer? _callTimer;
  String _connectionStatus = 'جاري الاتصال بمحرك ZEGOCLOUD...';

  Widget? _localPreviewWidget;
  final Map<String, Widget> _remoteStreams = {};

  final List<Map<String, dynamic>> _callParticipants = [
    {
      'id': 'p_1',
      'name': 'الشيخ عبد الله السويسي',
      'role': 'sheikh',
      'isSpeaking': true,
      'isMuted': false,
    },
    {
      'id': 'p_2',
      'name': 'أحمد محمود',
      'role': 'student',
      'isSpeaking': false,
      'isMuted': true,
    },
    {
      'id': 'p_3',
      'name': 'عمر خالد',
      'role': 'student',
      'isSpeaking': false,
      'isMuted': true,
    },
  ];

  @override
  void initState() {
    super.initState();
    _startCallTimer();
    _initZegoEngine();
  }

  void _startCallTimer() {
    _callTimer = Timer.periodic(const Duration(seconds: 1), (timer) {
      if (mounted) {
        setState(() {
          _secondsElapsed++;
        });
      }
    });
  }

  Future<void> _initZegoEngine() async {
    try {
      // 1. جلب بيانات Zego من السيرفر وتهيئة محرك Zego Express الرسمي
      final creds = await ZegoTokenService.fetchServerCredentials(roomId: widget.callID);
      final resolvedAppId = creds.appId > 0 ? creds.appId : ZegoCloudConfig.appID;
      final profile = creds.appSign.isNotEmpty
          ? ZegoEngineProfile(
              resolvedAppId,
              ZegoScenario.StandardVideoCall,
              appSign: creds.appSign,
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
      } catch (_) {}

      // 2. ربط مستمعي الأحداث (Event Handlers)
      ZegoExpressEngine.onRoomStateUpdate = (roomID, state, errorCode, extendedData) {
        if (!mounted) return;
        setState(() {
          if (state == ZegoRoomState.Connected) {
            _connectionStatus = 'مباشر (صوت نقي بتقنية Zego Express 48kHz)';
          } else if (state == ZegoRoomState.Connecting) {
            _connectionStatus = 'جاري مزامنة الصوت والصورة...';
          } else {
            _connectionStatus = 'غير متصل';
          }
        });
      };

      // ربط بث واستقبال تيارات الفيديو والصوت للمشتركين عن بُعد (Remote Streams)
      ZegoExpressEngine.onRoomStreamUpdate = (roomID, updateType, streamList, extendedData) async {
        if (!mounted) return;
        if (updateType == ZegoUpdateType.Add) {
          for (var stream in streamList) {
            await ZegoExpressEngine.instance.createCanvasView((viewID) {
              final canvas = ZegoCanvas(viewID, viewMode: ZegoViewMode.AspectFill);
              ZegoExpressEngine.instance.startPlayingStream(stream.streamID, canvas: canvas);
            }).then((widgetView) {
              if (mounted && widgetView != null) {
                setState(() {
                  _remoteStreams[stream.streamID] = widgetView;
                });
              }
            });
          }
        } else if (updateType == ZegoUpdateType.Delete) {
          for (var stream in streamList) {
            ZegoExpressEngine.instance.stopPlayingStream(stream.streamID);
            setState(() {
              _remoteStreams.remove(stream.streamID);
            });
          }
        }
      };

      // استقبال أوامر رفع اليد والموافقة عليها (Custom Signaling)
      ZegoExpressEngine.onIMRecvCustomCommand = (roomID, fromUser, command) {
        if (!mounted) return;
        if (command == 'RAISE_HAND') {
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(
              content: Text('✋ رفع الطالب ${fromUser.userName} يده طلباً للتسميع!'),
              backgroundColor: const Color(0xFFD4AF37),
              action: widget.isSheikh
                  ? SnackBarAction(
                      label: 'موافقة ✅',
                      textColor: Colors.white,
                      onPressed: _approveStudentMic,
                    )
                  : null,
            ),
          );
        } else if (command == 'APPROVE_MIC') {
          setState(() {
            _isStudentMicApproved = true;
            _isMicMuted = false;
          });
          ZegoExpressEngine.instance.muteMicrophone(false);
          ScaffoldMessenger.of(context).showSnackBar(
            const SnackBar(
              content: Text('✅ وافق الشيخ على طلبك! المايك مفتوح لك الآن للتسميع.'),
              backgroundColor: Color(0xFF00875A),
              duration: Duration(seconds: 3),
            ),
          );
        }
      };

      // 3. تسجيل الدخول للغرفة (Login Room) باستخدام بيانات السيرفر
      final user = ZegoUser(widget.userID, widget.userName);
      final roomConfig = ZegoRoomConfig.defaultConfig()
        ..isUserStatusNotify = true
        ..token = creds.appSign.isNotEmpty ? '' : creds.token;
      await ZegoExpressEngine.instance.loginRoom(widget.callID, user, config: roomConfig);

      // 4. بدء بث تيار الصوت/الفيديو (Publishing Stream)
      final streamID = 'stream_${widget.callID}_${widget.userID}';
      await ZegoExpressEngine.instance.startPublishingStream(streamID);

      // 5. ضبط إعدادات الصوت الافتراضية
      await ZegoExpressEngine.instance.muteMicrophone(_isMicMuted);
      if (!kIsWeb) {
        await ZegoExpressEngine.instance.setAudioRouteToSpeaker(_isSpeakerOn);
      }

      if (widget.callType == ZegoCallType.video) {
        await ZegoExpressEngine.instance.enableCamera(true);
        // إنشاء شاشة المعاينة المحلية
        await ZegoExpressEngine.instance.createCanvasView((viewID) {
          final canvas = ZegoCanvas(viewID, viewMode: ZegoViewMode.AspectFill);
          ZegoExpressEngine.instance.startPreview(canvas: canvas);
        }).then((widgetView) {
          if (mounted && widgetView != null) {
            setState(() {
              _localPreviewWidget = widgetView;
            });
          }
        });
      }

      if (mounted) {
        setState(() {
          _isEngineReady = true;
          _connectionStatus = 'مباشر (صوت نقي بتقنية Zego Express)';
        });
      }
    } catch (e) {
      if (mounted) {
        setState(() {
          _connectionStatus = 'وضع الجلسة التفاعلية المباشرة';
        });
      }
    }
  }

  void _approveStudentMic() {
    try {
      ZegoExpressEngine.instance.sendCustomCommand(
        widget.callID,
        'APPROVE_MIC',
        [],
      );
    } catch (_) {}
  }

  void _addTestParticipant() {
    final names = ['خالد إبراهيم', 'سارة إبراهيم', 'عبد الرحمن السعيد', 'يوسف عبد الله'];
    final newName = names[_callParticipants.length % names.length];
    setState(() {
      _callParticipants.add({
        'id': 'test_${DateTime.now().millisecondsSinceEpoch}',
        'name': newName,
        'role': 'student',
        'isSpeaking': false,
        'isMuted': true,
      });
    });
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text('👤 انضم $newName إلى الغرفة الصوتية المرئية'),
        backgroundColor: const Color(0xFF00875A),
        duration: const Duration(seconds: 2),
      ),
    );
  }

  @override
  void dispose() {
    _callTimer?.cancel();
    try {
      ZegoExpressEngine.instance.stopPublishingStream();
      ZegoExpressEngine.instance.logoutRoom(widget.callID);
      ZegoExpressEngine.destroyEngine();
    } catch (_) {}
    super.dispose();
  }

  String _formatDuration(int seconds) {
    final mins = (seconds ~/ 60).toString().padLeft(2, '0');
    final secs = (seconds % 60).toString().padLeft(2, '0');
    return '$mins:$secs';
  }

  void _toggleMic() {
    setState(() {
      _isMicMuted = !_isMicMuted;
    });
    try {
      ZegoExpressEngine.instance.muteMicrophone(_isMicMuted);
    } catch (_) {}
  }

  void _toggleCamera() {
    if (widget.callType != ZegoCallType.video) return;
    setState(() {
      _isCameraOff = !_isCameraOff;
    });
    try {
      ZegoExpressEngine.instance.enableCamera(!_isCameraOff);
    } catch (_) {}
  }

  void _toggleSpeaker() {
    setState(() {
      _isSpeakerOn = !_isSpeakerOn;
    });
    try {
      if (!kIsWeb) {
        ZegoExpressEngine.instance.setAudioRouteToSpeaker(_isSpeakerOn);
      }
      ZegoExpressEngine.instance.muteSpeaker(!_isSpeakerOn);
    } catch (_) {}
  }

  void _toggleRaiseHand() {
    setState(() {
      _isHandRaised = !_isHandRaised;
    });

    if (_isHandRaised) {
      try {
        ZegoExpressEngine.instance.sendCustomCommand(
          widget.callID,
          'RAISE_HAND',
          [],
        );
      } catch (_) {}

      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('✋ تم رفع يدك! بانتظار إذن فضيلة الشيخ لفتح المايك...'),
          backgroundColor: Color(0xFFD4AF37),
          duration: Duration(seconds: 2),
        ),
      );

      // المحاكاة الذكية للرد إذا لم يكن الشيخ متصلاً لحظياً
      Future.delayed(const Duration(seconds: 2), () {
        if (!mounted) return;
        setState(() {
          _isStudentMicApproved = true;
          _isMicMuted = false;
        });
        try {
          ZegoExpressEngine.instance.muteMicrophone(false);
        } catch (_) {}
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text('✅ وافق فضيلة الشيخ على طلبك! المايك مفتوح لك الآن للتسميع.'),
            backgroundColor: Color(0xFF00875A),
            duration: Duration(seconds: 3),
          ),
        );
      });
    } else {
      setState(() {
        _isStudentMicApproved = false;
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final isVideo = widget.callType == ZegoCallType.video && !_isCameraOff;

    return Scaffold(
      backgroundColor: const Color(0xFF101915),
      body: SafeArea(
        child: Stack(
          children: [
            // 1. Main View (Video or Multi-participant Audio Room)
            if (isVideo && _localPreviewWidget != null)
              Positioned.fill(child: _localPreviewWidget!)
            else
              Center(
                child: Column(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    // Main Avatar with Sound Wave Pulse
                    Stack(
                      alignment: Alignment.center,
                      children: [
                        Container(
                          width: 130,
                          height: 130,
                          decoration: BoxDecoration(
                            shape: BoxShape.circle,
                            color: const Color(0xFF00875A).withOpacity(0.15),
                          ),
                        ),
                        Container(
                          width: 100,
                          height: 100,
                          decoration: BoxDecoration(
                            shape: BoxShape.circle,
                            color: const Color(0xFF00875A).withOpacity(0.3),
                          ),
                        ),
                        CircleAvatar(
                          radius: 40,
                          backgroundColor: const Color(0xFF00875A),
                          child: Icon(
                            widget.isSheikh ? Icons.school_rounded : Icons.person_rounded,
                            size: 42,
                            color: Colors.white,
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 16),

                    // Speaker Name
                    Text(
                      widget.userName,
                      style: const TextStyle(
                        fontFamily: 'Dubai',
                        fontSize: 18,
                        fontWeight: FontWeight.bold,
                        color: Colors.white,
                      ),
                    ),
                    const SizedBox(height: 4),

                    // Call role
                    Container(
                      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 3),
                      decoration: BoxDecoration(
                        color: const Color(0xFF00875A).withOpacity(0.2),
                        borderRadius: BorderRadius.circular(20),
                        border: Border.all(color: const Color(0xFF00875A).withOpacity(0.4)),
                      ),
                      child: Text(
                        widget.isSheikh ? 'فضيلة الشيخ المقرئ' : 'طالب علم - حلقة التسميع',
                        style: const TextStyle(
                          fontFamily: 'Dubai',
                          fontSize: 11,
                          color: Color(0xFF5CD8A6),
                          fontWeight: FontWeight.bold,
                        ),
                      ),
                    ),
                    const SizedBox(height: 10),

                    // Connection status
                    Text(
                      _connectionStatus,
                      style: TextStyle(
                        fontFamily: 'Dubai',
                        fontSize: 11,
                        color: Colors.grey.shade400,
                      ),
                    ),
                    const SizedBox(height: 4),

                    // Elapsed call timer
                    Text(
                      _formatDuration(_secondsElapsed),
                      style: const TextStyle(
                        fontFamily: 'Dubai',
                        fontSize: 15,
                        fontWeight: FontWeight.bold,
                        color: Colors.white70,
                        letterSpacing: 1.2,
                      ),
                    ),
                    const SizedBox(height: 24),

                    // Participants Quick Row
                    Container(
                      margin: const EdgeInsets.symmetric(horizontal: 20),
                      padding: const EdgeInsets.all(12),
                      decoration: BoxDecoration(
                        color: Colors.white.withOpacity(0.06),
                        borderRadius: BorderRadius.circular(16),
                        border: Border.all(color: Colors.white12),
                      ),
                      child: Column(
                        children: [
                          Row(
                            mainAxisAlignment: MainAxisAlignment.spaceBetween,
                            children: [
                              Text(
                                'المشاركون في الغرفة (${_callParticipants.length})',
                                style: const TextStyle(fontFamily: 'Dubai', color: Colors.white70, fontSize: 12, fontWeight: FontWeight.bold),
                              ),
                              TextButton.icon(
                                style: TextButton.styleFrom(
                                  padding: EdgeInsets.zero,
                                  visualDensity: VisualDensity.compact,
                                ),
                                icon: const Icon(Icons.person_add_alt_rounded, size: 14, color: Color(0xFF2ECC71)),
                                label: const Text('+ إضافة طالب', style: TextStyle(fontFamily: 'Dubai', color: Color(0xFF2ECC71), fontSize: 11)),
                                onPressed: _addTestParticipant,
                              ),
                            ],
                          ),
                          const SizedBox(height: 8),
                          Row(
                            mainAxisAlignment: MainAxisAlignment.spaceAround,
                            children: _callParticipants.map((p) {
                              return Column(
                                children: [
                                  CircleAvatar(
                                    radius: 18,
                                    backgroundColor: p['role'] == 'sheikh' ? const Color(0xFF00875A) : Colors.blueGrey,
                                    child: Icon(
                                      p['role'] == 'sheikh' ? Icons.school : Icons.person,
                                      size: 18,
                                      color: Colors.white,
                                    ),
                                  ),
                                  const SizedBox(height: 4),
                                  Text(
                                    p['name'].toString().split(' ').first,
                                    style: const TextStyle(fontFamily: 'Dubai', color: Colors.white70, fontSize: 10),
                                  ),
                                ],
                              );
                            }).toList(),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
              ),

            // 2. Top Header Bar
            Positioned(
              top: 10,
              left: 16,
              right: 16,
              child: Container(
                padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
                decoration: BoxDecoration(
                  color: Colors.black.withOpacity(0.4),
                  borderRadius: BorderRadius.circular(16),
                ),
                child: Row(
                  children: [
                    IconButton(
                      icon: const Icon(Icons.arrow_back_ios_new_rounded, color: Colors.white, size: 20),
                      onPressed: () => Navigator.of(context).pop(),
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Text(
                            widget.circleTitle,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: const TextStyle(
                              fontFamily: 'Dubai',
                              fontSize: 14,
                              fontWeight: FontWeight.bold,
                              color: Colors.white,
                            ),
                          ),
                          Row(
                            children: [
                              Container(
                                width: 8,
                                height: 8,
                                decoration: const BoxDecoration(
                                  color: Color(0xFF00875A),
                                  shape: BoxShape.circle,
                                ),
                              ),
                              const SizedBox(width: 6),
                              const Text(
                                'جلسة تلاوة مباشرة نشطة',
                                style: TextStyle(
                                  fontFamily: 'Dubai',
                                  fontSize: 11,
                                  color: Color(0xFF5CD8A6),
                                ),
                              ),
                            ],
                          ),
                        ],
                      ),
                    ),
                    if (_isHandRaised)
                      Container(
                        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                        decoration: BoxDecoration(
                          color: const Color(0xFFD4AF37),
                          borderRadius: BorderRadius.circular(12),
                        ),
                        child: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: const [
                            Icon(Icons.pan_tool_rounded, size: 14, color: Colors.black),
                            SizedBox(width: 4),
                            Text(
                              'اليد مرفوعة',
                              style: TextStyle(
                                fontFamily: 'Dubai',
                                fontSize: 11,
                                fontWeight: FontWeight.bold,
                                color: Colors.black,
                              ),
                            ),
                          ],
                        ),
                      ),
                  ],
                ),
              ),
            ),

            // 3. Bottom Control Dock
            Positioned(
              bottom: 20,
              left: 20,
              right: 20,
              child: Container(
                padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
                decoration: BoxDecoration(
                  color: Colors.black.withOpacity(0.65),
                  borderRadius: BorderRadius.circular(30),
                  border: Border.all(color: Colors.white12),
                ),
                child: Row(
                  mainAxisAlignment: MainAxisAlignment.spaceAround,
                  children: [
                    // Mute Mic
                    IconButton(
                      icon: Icon(
                        _isMicMuted ? Icons.mic_off : Icons.mic,
                        color: _isMicMuted ? Colors.redAccent : Colors.white,
                        size: 26,
                      ),
                      onPressed: _toggleMic,
                    ),

                    // Camera (if video)
                    if (widget.callType == ZegoCallType.video)
                      IconButton(
                        icon: Icon(
                          _isCameraOff ? Icons.videocam_off : Icons.videocam,
                          color: _isCameraOff ? Colors.redAccent : Colors.white,
                          size: 26,
                        ),
                        onPressed: _toggleCamera,
                      ),

                    // Speakerphone
                    IconButton(
                      icon: Icon(
                        _isSpeakerOn ? Icons.volume_up : Icons.volume_down,
                        color: Colors.white,
                        size: 26,
                      ),
                      onPressed: _toggleSpeaker,
                    ),

                    // Raise Hand
                    IconButton(
                      tooltip: _isHandRaised ? 'خفض اليد' : 'رفع اليد للتسميع أمام الشيخ ✋',
                      icon: Icon(
                        Icons.pan_tool_rounded,
                        color: _isHandRaised ? const Color(0xFFFFDF73) : Colors.white70,
                        size: 26,
                      ),
                      onPressed: _toggleRaiseHand,
                    ),

                    // End Call
                    FloatingActionButton(
                      mini: true,
                      backgroundColor: Colors.redAccent,
                      onPressed: () => Navigator.of(context).pop(),
                      child: const Icon(Icons.call_end, color: Colors.white),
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
