import 'dart:async';
import 'dart:convert';
import 'package:flutter/material.dart';
import 'package:shared_preferences/shared_preferences.dart';
import '../../core/constants/app_colors.dart';
import '../../core/network/api_client.dart';
import '../../core/services/moderation_service.dart';
import '../../core/utils/app_feedback.dart';

class ChatConversationScreen extends StatefulWidget {
  final int? peerUserId;
  final bool isSupportChat;
  final String userName;
  final String userAvatar;

  const ChatConversationScreen({
    super.key,
    this.peerUserId,
    this.isSupportChat = false,
    required this.userName,
    this.userAvatar = '',
  });

  @override
  State<ChatConversationScreen> createState() => _ChatConversationScreenState();
}

class _ChatConversationScreenState extends State<ChatConversationScreen> {
  final ApiClient _apiClient = ApiClient();
  final TextEditingController _messageController = TextEditingController();
  final ScrollController _scrollController = ScrollController();
  final List<Map<String, dynamic>> _messages = [];
  bool _isLoading = true;
  bool _isSending = false;
  int? _resolvedPeerId;
  String? _displayPeerName;
  Timer? _pollTimer;

  @override
  void initState() {
    super.initState();
    _resolvedPeerId = widget.peerUserId;
    _displayPeerName = widget.userName;
    _loadMessages();
    _pollTimer = Timer.periodic(const Duration(seconds: 5), (_) {
      if (mounted && _resolvedPeerId != null) {
        _loadMessages(silent: true);
      }
    });
  }

  @override
  void dispose() {
    _pollTimer?.cancel();
    _messageController.dispose();
    _scrollController.dispose();
    super.dispose();
  }

  String get _storageKey => 'chat_cache_v3_${_resolvedPeerId ?? widget.userName.replaceAll(' ', '_')}';

  Future<void> _loadMessages({bool silent = false}) async {
    if (!silent && _messages.isEmpty) {
      try {
        final prefs = await SharedPreferences.getInstance();
        final cachedJson = prefs.getString(_storageKey);
        if (cachedJson != null) {
          final List decoded = jsonDecode(cachedJson);
          _messages.addAll(decoded.map((m) => Map<String, dynamic>.from(m as Map)));
        }
      } catch (_) {}
    }

    try {
      final res = widget.isSupportChat && _resolvedPeerId == null
          ? await _apiClient.getSupportChat()
          : (_resolvedPeerId != null
              ? await _apiClient.getDirectChatMessages(_resolvedPeerId!)
              : null);

      if (res != null && res.statusCode == 200 && res.data != null) {
        final data = res.data['data'] ?? {};
        final peer = data['peer'];
        if (peer is Map) {
          _resolvedPeerId = int.tryParse('${peer['id'] ?? _resolvedPeerId ?? ''}');
          if ((peer['name'] ?? '').toString().isNotEmpty) {
            _displayPeerName = peer['name'].toString();
          }
        }
        final List rawMsgs = data['messages'] is List ? data['messages'] : [];
        final parsed = rawMsgs.map<Map<String, dynamic>>((m) {
          return {
            'id': m['id'],
            'text': (m['text'] ?? m['message'] ?? '').toString(),
            'isMe': m['is_me'] == true,
            'time': (m['time'] ?? '').toString(),
            'isRead': m['is_read'] == true,
          };
        }).toList();

        final bool changed = parsed.length != _messages.length ||
            (parsed.isNotEmpty && _messages.isNotEmpty && parsed.last['id'] != _messages.last['id']);
        _messages
          ..clear()
          ..addAll(parsed);
        await _saveMessages();
        if (changed && mounted) _scrollToBottom();
      }
    } catch (e) {
      if (!silent && mounted) {
        AppFeedback.showError(context, 'تحميل الرسائل', e);
      }
    }

    if (mounted) {
      setState(() => _isLoading = false);
      if (!silent) _scrollToBottom();
    }
  }

  Future<void> _saveMessages() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setString(_storageKey, jsonEncode(_messages));
    } catch (_) {}
  }

  void _scrollToBottom() {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (_scrollController.hasClients) {
        _scrollController.animateTo(
          _scrollController.position.maxScrollExtent,
          duration: const Duration(milliseconds: 250),
          curve: Curves.easeOut,
        );
      }
    });
  }

  Future<void> _sendMessage([String? quickText]) async {
    final text = (quickText ?? _messageController.text).trim();
    if (text.isEmpty || _isSending) return;

    final allowed = await ModerationService.instance.allowOutgoingChatOrAlertAdmin(
      context,
      text: text,
      contentType: 'direct_chat',
      contentId: '${_resolvedPeerId ?? widget.peerUserId ?? widget.userName}',
      contextLabel: 'محادثة مع ${_displayPeerName ?? widget.userName}',
    );
    if (!allowed) {
      if (quickText == null) _messageController.clear();
      return;
    }

    if (_resolvedPeerId == null) {
      await _loadMessages(silent: true);
    }
    if (_resolvedPeerId == null) {
      if (mounted) {
        AppFeedback.showError(context, 'إرسال الرسالة', 'تعذر تحديد حساب المستلم على السيرفر');
      }
      return;
    }

    setState(() => _isSending = true);
    if (quickText == null) _messageController.clear();

    try {
      final res = await _apiClient.sendDirectChatMessage(_resolvedPeerId!, text);
      if (res.statusCode != null && res.statusCode! >= 200 && res.statusCode! < 300) {
        final d = res.data?['data'];
        if (d is Map) {
          _messages.add({
            'id': d['id'],
            'text': (d['text'] ?? text).toString(),
            'isMe': true,
            'time': (d['time'] ?? '').toString(),
            'isRead': d['is_read'] == true,
          });
        }
        await _saveMessages();
        if (mounted) {
          setState(() {});
          _scrollToBottom();
        }
      }
    } catch (e) {
      if (mounted) {
        AppFeedback.showError(context, 'إرسال الرسالة', e);
      }
    } finally {
      if (mounted) setState(() => _isSending = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Directionality(
      textDirection: TextDirection.rtl,
      child: Scaffold(
        backgroundColor: const Color(0xFFFBFBF4),
        appBar: AppBar(
          backgroundColor: const Color(0xFFFCFBE8),
          elevation: 0.5,
          centerTitle: false,
          automaticallyImplyLeading: false,
          leading: IconButton(
            icon: const Icon(Icons.arrow_back_ios_new_rounded, color: Color(0xFF00875A), size: 20),
            onPressed: () => Navigator.pop(context),
          ),
          title: Row(
            children: [
              Builder(
                builder: (_) {
                  final av = widget.userAvatar.trim();
                  final hasHttp = av.startsWith('http://') || av.startsWith('https://');
                  final display = (_displayPeerName ?? widget.userName).trim();
                  final initial = display.isNotEmpty
                      ? String.fromCharCode(display.runes.first).toUpperCase()
                      : 'إ';
                  return CircleAvatar(
                    radius: 18,
                    backgroundColor: const Color(0xFF00875A).withOpacity(0.15),
                    backgroundImage: hasHttp ? NetworkImage(av) : null,
                    child: hasHttp
                        ? null
                        : Text(
                            initial,
                            style: const TextStyle(
                              fontFamily: 'Dubai',
                              fontWeight: FontWeight.bold,
                              color: Color(0xFF00875A),
                            ),
                          ),
                  );
                },
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Text(
                      _displayPeerName ?? widget.userName,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                        color: Color(0xFF1E2822),
                        fontWeight: FontWeight.bold,
                        fontSize: 15,
                        fontFamily: 'Dubai',
                      ),
                    ),
                    const Row(
                      children: [
                        Icon(Icons.forum_outlined, size: 12, color: Color(0xFF00875A)),
                        SizedBox(width: 4),
                        Text(
                          'المراسلات',
                          style: TextStyle(
                            color: Color(0xFF00875A),
                            fontSize: 11,
                            fontFamily: 'Dubai',
                            fontWeight: FontWeight.w500,
                          ),
                        ),
                      ],
                    ),
                  ],
                ),
              ),
            ],
          ),
          actions: [
            if (!widget.isSupportChat)
              PopupMenuButton<String>(
                icon: const Icon(Icons.more_vert_rounded, color: Color(0xFF1E2822)),
                onSelected: (value) {
                  final peerId = _resolvedPeerId ?? widget.peerUserId;
                  ModerationService.instance.showReportOrBlockSheet(
                    context,
                    contentType: 'chat',
                    contentId: '${peerId ?? widget.userName}',
                    targetUserId: peerId,
                    targetUserName: _displayPeerName ?? widget.userName,
                    initialBlockMode: value == 'block',
                    onBlocked: () {
                      if (mounted) Navigator.of(context).pop();
                    },
                  );
                },
                itemBuilder: (_) => [
                  const PopupMenuItem(
                    value: 'report',
                    child: Row(
                      children: [
                        Icon(Icons.flag_outlined, size: 18, color: Color(0xFF00875A)),
                        SizedBox(width: 8),
                        Text('إبلاغ عن إساءة', style: TextStyle(fontFamily: 'Dubai')),
                      ],
                    ),
                  ),
                  const PopupMenuItem(
                    value: 'block',
                    child: Row(
                      children: [
                        Icon(Icons.block_rounded, size: 18, color: Colors.red),
                        SizedBox(width: 8),
                        Text('حظر المستخدم', style: TextStyle(fontFamily: 'Dubai', color: Colors.red)),
                      ],
                    ),
                  ),
                ],
              ),
          ],
        ),
      body: _isLoading
          ? const Center(child: CircularProgressIndicator(color: Color(0xFF00875A)))
          : Column(
              children: [
                // Messages List
                Expanded(
                  child: _messages.isEmpty
                      ? Center(
                          child: Padding(
                            padding: const EdgeInsets.all(24.0),
                            child: Column(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                Icon(Icons.chat_bubble_outline_rounded, size: 48, color: Colors.grey.shade400),
                                const SizedBox(height: 10),
                                Text(
                                  'لا توجد رسائل مع ${widget.userName} بعد',
                                  textAlign: TextAlign.center,
                                  style: TextStyle(
                                    fontFamily: 'Dubai',
                                    fontSize: 14,
                                    fontWeight: FontWeight.bold,
                                    color: Colors.grey.shade600,
                                  ),
                                ),
                              ],
                            ),
                          ),
                        )
                      : ListView.builder(
                          controller: _scrollController,
                          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
                          itemCount: _messages.length,
                          itemBuilder: (context, index) {
                      final msg = _messages[index];
                      final isMe = msg['isMe'] == true;
                      return Align(
                        alignment: isMe ? Alignment.centerRight : Alignment.centerLeft,
                        child: Container(
                          margin: const EdgeInsets.only(bottom: 12),
                          constraints: BoxConstraints(
                            maxWidth: MediaQuery.of(context).size.width * 0.78,
                          ),
                          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
                          decoration: BoxDecoration(
                            color: isMe ? const Color(0xFF00875A) : Colors.white,
                            borderRadius: BorderRadius.only(
                              topLeft: const Radius.circular(16),
                              topRight: const Radius.circular(16),
                              bottomLeft: Radius.circular(isMe ? 16 : 4),
                              bottomRight: Radius.circular(isMe ? 4 : 16),
                            ),
                            boxShadow: [
                              BoxShadow(
                                color: Colors.black.withOpacity(0.04),
                                blurRadius: 4,
                                offset: const Offset(0, 2),
                              ),
                            ],
                          ),
                          child: Column(
                            crossAxisAlignment: isMe ? CrossAxisAlignment.end : CrossAxisAlignment.start,
                            children: [
                              Text(
                                msg['text'] ?? '',
                                style: TextStyle(
                                  color: isMe ? Colors.white : const Color(0xFF1E2822),
                                  fontSize: 14,
                                  fontFamily: 'Dubai',
                                  height: 1.5,
                                ),
                              ),
                              const SizedBox(height: 4),
                              Row(
                                mainAxisSize: MainAxisSize.min,
                                children: [
                                  Text(
                                    msg['time'] ?? '',
                                    style: TextStyle(
                                      color: isMe ? Colors.white70 : Colors.grey.shade500,
                                      fontSize: 10,
                                      fontFamily: 'Dubai',
                                    ),
                                  ),
                                  if (isMe) ...[
                                    const SizedBox(width: 4),
                                    const Icon(Icons.done_all, color: Colors.white70, size: 14),
                                  ],
                                ],
                              ),
                            ],
                          ),
                        ),
                      );
                    },
                  ),
                ),

                // Bottom Input Bar
                Container(
                  padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
                  decoration: BoxDecoration(
                    color: Colors.white,
                    boxShadow: [
                      BoxShadow(
                        color: Colors.black.withOpacity(0.05),
                        blurRadius: 4,
                        offset: const Offset(0, -2),
                      ),
                    ],
                  ),
                  child: SafeArea(
                    child: Row(
                      children: [
                        // Green Circular Send Button
                        GestureDetector(
                          onTap: () => _sendMessage(),
                          child: Container(
                            width: 44,
                            height: 44,
                            decoration: const BoxDecoration(
                              color: Color(0xFF00875A),
                              shape: BoxShape.circle,
                            ),
                            alignment: Alignment.center,
                            child: const Icon(Icons.send_rounded, color: Colors.white, size: 22),
                          ),
                        ),
                        const SizedBox(width: 10),

                        // Rounded Input Field
                        Expanded(
                          child: Container(
                            padding: const EdgeInsets.symmetric(horizontal: 12),
                            decoration: BoxDecoration(
                              color: const Color(0xFFF9F9F9),
                              borderRadius: BorderRadius.circular(30),
                              border: Border.all(color: Colors.grey.shade300, width: 1.2),
                            ),
                            child: TextField(
                              controller: _messageController,
                              textAlign: TextAlign.right,
                              decoration: const InputDecoration(
                                hintText: '...اكتب رسالتك هنا',
                                hintStyle: TextStyle(color: Colors.grey, fontSize: 13, fontFamily: 'Dubai'),
                                filled: false,
                                isDense: true,
                                border: InputBorder.none,
                                enabledBorder: InputBorder.none,
                                focusedBorder: InputBorder.none,
                                contentPadding: EdgeInsets.symmetric(horizontal: 6, vertical: 10),
                              ),
                              onSubmitted: (_) => _sendMessage(),
                            ),
                          ),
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
