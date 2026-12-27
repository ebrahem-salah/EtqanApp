import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import '../../core/network/api_client.dart';
import '../../core/services/rtmp_relay_service.dart';
import '../../core/services/store_billing_service.dart';
import '../../core/utils/app_feedback.dart';
import '../../providers/language_provider.dart';

/// نافذة إدارة جميع قنوات البث المتزامن للشيخ (YouTube / Facebook / TikTok / Twitch / X / Instagram / RTMP)
class SheikhStreamChannelsSheet extends StatefulWidget {
  final Future<void> Function()? onChanged;

  const SheikhStreamChannelsSheet({super.key, this.onChanged});

  static Future<void> show(BuildContext context, {Future<void> Function()? onChanged}) {
    return showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (_) => SheikhStreamChannelsSheet(onChanged: onChanged),
    );
  }

  @override
  State<SheikhStreamChannelsSheet> createState() => _SheikhStreamChannelsSheetState();
}

class _SheikhStreamChannelsSheetState extends State<SheikhStreamChannelsSheet> {
  final ApiClient _apiClient = ApiClient();
  final StoreBillingService _billing = StoreBillingService.instance;
  bool _isLoading = true;
  bool _isSaving = false;
  bool _isSubscribing = false;
  List<SheikhStreamChannel> _channels = [];
  Map<String, dynamic> _entitlement = const {'has_access': false, 'max_channels': 5, 'price_usd': 10.0};
  String? _localizedPlanPrice;

  String _platform = 'youtube';
  final TextEditingController _labelCtrl = TextEditingController();
  final TextEditingController _rtmpCtrl = TextEditingController();
  final TextEditingController _keyCtrl = TextEditingController();

  static const List<Map<String, dynamic>> _platforms = [
    {'id': 'youtube', 'label_ar': 'يوتيوب (YouTube)', 'label_en': 'YouTube', 'icon': Icons.play_circle_fill_rounded, 'color': Color(0xFFFF0000), 'needsUrl': false},
    {'id': 'facebook', 'label_ar': 'فيسبوك (Facebook)', 'label_en': 'Facebook Live', 'icon': Icons.facebook_rounded, 'color': Color(0xFF1877F2), 'needsUrl': false},
    {'id': 'tiktok', 'label_ar': 'تيك توك (TikTok)', 'label_en': 'TikTok Live', 'icon': Icons.music_note_rounded, 'color': Color(0xFF111111), 'needsUrl': true},
    {'id': 'twitch', 'label_ar': 'تويتش (Twitch)', 'label_en': 'Twitch', 'icon': Icons.live_tv_rounded, 'color': Color(0xFF9146FF), 'needsUrl': false},
    {'id': 'x', 'label_ar': 'إكس / تويتر (X)', 'label_en': 'X / Twitter', 'icon': Icons.alternate_email_rounded, 'color': Color(0xFF222222), 'needsUrl': true},
    {'id': 'instagram', 'label_ar': 'إنستغرام (Instagram)', 'label_en': 'Instagram Live', 'icon': Icons.camera_alt_rounded, 'color': Color(0xFFE1306C), 'needsUrl': false},
    {'id': 'custom', 'label_ar': 'قناة RTMP مخصصة', 'label_en': 'Custom RTMP', 'icon': Icons.cast_connected_rounded, 'color': Color(0xFF00875A), 'needsUrl': true},
  ];

  @override
  void initState() {
    super.initState();
    _loadChannels();
  }

  @override
  void dispose() {
    _labelCtrl.dispose();
    _rtmpCtrl.dispose();
    _keyCtrl.dispose();
    super.dispose();
  }

  Map<String, dynamic> _metaFor(String platform) {
    return _platforms.firstWhere(
      (p) => p['id'] == platform,
      orElse: () => _platforms.last,
    );
  }

  Future<void> _loadChannels() async {
    setState(() => _isLoading = true);
    final results = await Future.wait([
      RtmpRelayService.fetchChannelsWithEntitlement(),
      _billing.queryLocalizedPrices(),
    ]);
    final map = results[0] as Map<String, dynamic>;
    final prices = results[1] as Map<String, String>;
    if (mounted) {
      setState(() {
        _channels = map['channels'] as List<SheikhStreamChannel>;
        _entitlement = map['entitlement'] as Map<String, dynamic>;
        _localizedPlanPrice = prices[StoreBillingService.sheikhMultiStreamPlanId];
        _isLoading = false;
      });
    }
  }

  Future<void> _subscribeMultiStream() async {
    if (_isSubscribing) return;
    final lang = Provider.of<LanguageProvider>(context, listen: false);
    setState(() => _isSubscribing = true);
    try {
      final res = await _billing.buyProduct(
        productId: StoreBillingService.sheikhMultiStreamPlanId,
        isSubscription: true,
      );
      if (!mounted) return;
      if (res.success) {
        AppFeedback.showSuccess(context, res.message);
        await _loadChannels();
        if (widget.onChanged != null) await widget.onChanged!();
      } else {
        AppFeedback.showError(context, lang.tr('تفعيل باقة البث المتعدد', 'Multi-Stream Plan'), res.message);
      }
    } finally {
      if (mounted) setState(() => _isSubscribing = false);
    }
  }

  Future<void> _addChannel() async {
    final lang = Provider.of<LanguageProvider>(context, listen: false);
    final label = _labelCtrl.text.trim().isNotEmpty
        ? _labelCtrl.text.trim()
        : (lang.isArabic ? _metaFor(_platform)['label_ar'] as String : _metaFor(_platform)['label_en'] as String);
    final rtmpUrl = _rtmpCtrl.text.trim();
    final streamKey = _keyCtrl.text.trim();

    final resolved = SheikhStreamChannel.resolveUrl(_platform, rtmpUrl, streamKey);
    if (resolved.isEmpty) {
      AppFeedback.showError(
        context,
        lang.tr('بيانات القناة ناقصة', 'Incomplete Channel Info'),
        _metaFor(_platform)['needsUrl'] == true
            ? lang.tr(
                'يرجى إدخال رابط الخادم (rtmp:// أو rtmps://) ومفتاح البث (Stream Key).',
                'Please enter the Server URL (rtmp:// or rtmps://) and Stream Key.',
              )
            : lang.tr(
                'يرجى إدخال مفتاح البث (Stream Key) أو رابط RTMP كامل.',
                'Please enter the Stream Key or a full RTMP URL.',
              ),
      );
      return;
    }

    setState(() => _isSaving = true);
    try {
      await _apiClient.addSheikhStreamChannel(
        platform: _platform,
        label: label,
        rtmpUrl: rtmpUrl,
        streamKey: streamKey,
        isEnabled: true,
      );
      _labelCtrl.clear();
      _rtmpCtrl.clear();
      _keyCtrl.clear();
      await _loadChannels();
      if (widget.onChanged != null) await widget.onChanged!();
      if (mounted) {
        AppFeedback.showSuccess(
          context,
          lang.tr('تمت إضافة قناة «$label» وحفظها على السيرفر ✅', 'Channel "$label" saved successfully ✅'),
        );
      }
    } catch (e) {
      if (mounted) AppFeedback.showError(context, lang.tr('إضافة قناة البث', 'Add Stream Channel'), e);
    } finally {
      if (mounted) setState(() => _isSaving = false);
    }
  }

  Future<void> _toggleChannel(SheikhStreamChannel ch, bool nextVal) async {
    final lang = Provider.of<LanguageProvider>(context, listen: false);
    try {
      await _apiClient.updateSheikhStreamChannel(ch.id, isEnabled: nextVal);
      await _loadChannels();
      if (widget.onChanged != null) await widget.onChanged!();
    } catch (e) {
      if (mounted) AppFeedback.showError(context, lang.tr('تحديث القناة', 'Update Channel'), e);
    }
  }

  Future<void> _deleteChannel(SheikhStreamChannel ch) async {
    final lang = Provider.of<LanguageProvider>(context, listen: false);
    try {
      await _apiClient.deleteSheikhStreamChannel(ch.id);
      await _loadChannels();
      if (widget.onChanged != null) await widget.onChanged!();
      if (mounted) {
        AppFeedback.showSuccess(
          context,
          lang.tr('تم حذف قناة «${ch.label}»', 'Channel "${ch.label}" removed'),
        );
      }
    } catch (e) {
      if (mounted) AppFeedback.showError(context, lang.tr('حذف القناة', 'Delete Channel'), e);
    }
  }

  @override
  Widget build(BuildContext context) {
    final lang = context.watch<LanguageProvider>();
    final isAr = lang.isArabic;
    final activeMeta = _metaFor(_platform);
    final bool needsServerUrl = activeMeta['needsUrl'] == true;
    final maxCh = _entitlement['max_channels'] ?? 5;
    final planPrice = _localizedPlanPrice ?? '\$${(double.tryParse('${_entitlement['price_usd'] ?? 10}') ?? 10).toStringAsFixed(0)}';

    return Directionality(
      textDirection: isAr ? TextDirection.rtl : TextDirection.ltr,
      child: Container(
        constraints: BoxConstraints(maxHeight: MediaQuery.of(context).size.height * 0.86),
        padding: EdgeInsets.fromLTRB(18, 12, 18, MediaQuery.of(context).viewInsets.bottom + 20),
        decoration: const BoxDecoration(
          color: Colors.white,
          borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
        ),
        child: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Center(
                child: Container(
                  width: 42,
                  height: 4,
                  decoration: BoxDecoration(color: Colors.grey.shade300, borderRadius: BorderRadius.circular(4)),
                ),
              ),
              const SizedBox(height: 12),
              Row(
                children: [
                  const Icon(Icons.cast_connected_rounded, color: Color(0xFF00875A), size: 24),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Text(
                      lang.tr('قنوات البث المباشر المتزامن 📡', 'Multi-Channel Live Streaming 📡'),
                      style: const TextStyle(fontFamily: 'Dubai', fontWeight: FontWeight.bold, fontSize: 17),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 4),
              Text(
                lang.tr(
                  'البث داخل تطبيق إتقان وإشعار متابعيك مجاني دائماً 100%. أما البث المتزامن على قنواتك الخارجية (يوتيوب، فيسبوك، تيك توك، تويتش...) فيدعم حتى $maxCh قنوات بجودة 360p.',
                  'Live streaming inside Etqan and notifying followers is always 100% free. Simultaneous external streaming (YouTube, Facebook, TikTok, Twitch...) supports up to $maxCh channels at 360p.',
                ),
                style: TextStyle(fontFamily: 'Dubai', fontSize: 12, color: Colors.grey.shade700, height: 1.4),
              ),
              const SizedBox(height: 12),

              if (!_isLoading) ...[
                if (_entitlement['has_access'] == true)
                  Container(
                    margin: const EdgeInsets.only(bottom: 12),
                    padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
                    decoration: BoxDecoration(
                      color: const Color(0xFFE8F5E9),
                      borderRadius: BorderRadius.circular(14),
                      border: Border.all(color: const Color(0xFF00875A).withValues(alpha: 0.45)),
                    ),
                    child: Row(
                      children: [
                        const Icon(Icons.verified_rounded, color: Color(0xFF00875A), size: 20),
                        const SizedBox(width: 8),
                        Expanded(
                          child: Text(
                            _entitlement['is_admin'] == true
                                ? lang.tr(
                                    '✅ البث المتعدد مفعّل لحساب الإدارة (حتى $maxCh قنوات خارجية)',
                                    '✅ Multi-Stream enabled for Admin (up to $maxCh external channels)',
                                  )
                                : (_entitlement['is_vip'] == true
                                    ? lang.tr(
                                        '⭐ البث المتعدد مفعّل مجاناً لحسابك (VIP من الإدارة)',
                                        '⭐ Multi-Stream enabled for free on your account (Admin VIP)',
                                      )
                                    : lang.tr(
                                        '✅ باقة البث المتعدد مفعّلة${_entitlement['expires_at'] != null ? ' حتى ${'${_entitlement['expires_at']}'.split('T').first}' : ''}',
                                        '✅ Multi-Stream Plan Active${_entitlement['expires_at'] != null ? ' until ${'${_entitlement['expires_at']}'.split('T').first}' : ''}',
                                      )),
                            style: const TextStyle(
                              fontFamily: 'Dubai',
                              fontSize: 12.5,
                              fontWeight: FontWeight.bold,
                              color: Color(0xFF064B2E),
                            ),
                          ),
                        ),
                      ],
                    ),
                  )
                else
                  Container(
                    margin: const EdgeInsets.only(bottom: 14),
                    padding: const EdgeInsets.all(14),
                    decoration: BoxDecoration(
                      gradient: const LinearGradient(
                        colors: [Color(0xFF064B2E), Color(0xFF00875A)],
                        begin: Alignment.topRight,
                        end: Alignment.bottomLeft,
                      ),
                      borderRadius: BorderRadius.circular(16),
                    ),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        Text(
                          lang.tr('📡 باقة البث المتعدد للشيوخ (Multi-Stream)', '📡 Sheikh Multi-Stream Plan'),
                          style: const TextStyle(fontFamily: 'Dubai', fontSize: 15, fontWeight: FontWeight.bold, color: Colors.white),
                        ),
                        const SizedBox(height: 4),
                        Text(
                          lang.tr(
                            'بُثّ حلقاتك في نفس اللحظة على يوتيوب وفيسبوك وتيك توك وتويتش (حتى $maxCh قنوات معاً) مقابل $planPrice / شهرياً عبر المتجر.',
                            'Stream simultaneously to YouTube, Facebook, TikTok & Twitch (up to $maxCh channels) for $planPrice / month via Store.',
                          ),
                          style: const TextStyle(fontFamily: 'Dubai', fontSize: 12, color: Colors.white70, height: 1.4),
                        ),
                        const SizedBox(height: 10),
                        SizedBox(
                          height: 44,
                          child: ElevatedButton.icon(
                            style: ElevatedButton.styleFrom(
                              backgroundColor: const Color(0xFFFFDF73),
                              foregroundColor: const Color(0xFF191919),
                              minimumSize: const Size(0, 44),
                              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                            ),
                            onPressed: _isSubscribing ? null : _subscribeMultiStream,
                            icon: _isSubscribing
                                ? const SizedBox(
                                    width: 16,
                                    height: 16,
                                    child: CircularProgressIndicator(strokeWidth: 2, color: Color(0xFF191919)),
                                  )
                                : const Icon(Icons.workspace_premium_rounded, size: 19),
                            label: Text(
                              lang.tr('اشترك الآن ($planPrice / شهرياً)', 'Subscribe Now ($planPrice / month)'),
                              style: const TextStyle(fontFamily: 'Dubai', fontWeight: FontWeight.bold, fontSize: 13.5),
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
              ],

              if (_isLoading)
                const Padding(
                  padding: EdgeInsets.symmetric(vertical: 16),
                  child: Center(child: CircularProgressIndicator(color: Color(0xFF00875A))),
                )
              else if (_channels.isEmpty)
                Container(
                  padding: const EdgeInsets.all(14),
                  decoration: BoxDecoration(
                    color: const Color(0xFFF6F9F7),
                    borderRadius: BorderRadius.circular(14),
                    border: Border.all(color: const Color(0xFFDCE8E0)),
                  ),
                  child: Text(
                    lang.tr(
                      'لم تُضف أي قناة خارجية بعد — أضف قناتك الأولى بالأسفل لتحفظ في حسابك وتعمل من أي جهاز.',
                      'No external channels added yet — add your first channel below to sync across all your devices.',
                    ),
                    textAlign: TextAlign.center,
                    style: const TextStyle(fontFamily: 'Dubai', fontSize: 12.5, color: Color(0xFF4F6358)),
                  ),
                )
              else
                ..._channels.map((ch) {
                  final m = _metaFor(ch.platform);
                  final Color pColor = m['color'] as Color;
                  final platName = isAr ? m['label_ar'] as String : m['label_en'] as String;
                  return Container(
                    margin: const EdgeInsets.only(bottom: 8),
                    padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
                    decoration: BoxDecoration(
                      color: ch.isEnabled ? const Color(0xFFEEF7F1) : const Color(0xFFF7F7F7),
                      borderRadius: BorderRadius.circular(14),
                      border: Border.all(
                        color: ch.isEnabled ? const Color(0xFF00875A).withValues(alpha: 0.45) : Colors.grey.shade300,
                      ),
                    ),
                    child: Row(
                      children: [
                        Container(
                          width: 36,
                          height: 36,
                          decoration: BoxDecoration(
                            color: pColor.withValues(alpha: 0.12),
                            borderRadius: BorderRadius.circular(10),
                          ),
                          child: Icon(m['icon'] as IconData, color: pColor, size: 20),
                        ),
                        const SizedBox(width: 10),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                ch.label,
                                style: const TextStyle(fontFamily: 'Dubai', fontWeight: FontWeight.bold, fontSize: 13.5),
                              ),
                              Text(
                                '$platName • ${ch.isEnabled ? lang.tr('مفعّل للبث', 'Enabled') : lang.tr('متوقف', 'Paused')}',
                                style: TextStyle(fontFamily: 'Dubai', fontSize: 11, color: Colors.grey.shade600),
                              ),
                            ],
                          ),
                        ),
                        Switch(
                          activeColor: const Color(0xFF00875A),
                          value: ch.isEnabled,
                          onChanged: (v) => _toggleChannel(ch, v),
                        ),
                        IconButton(
                          icon: Icon(Icons.delete_outline_rounded, color: Colors.red.shade600, size: 20),
                          tooltip: lang.tr('حذف القناة', 'Delete Channel'),
                          onPressed: () => _deleteChannel(ch),
                        ),
                      ],
                    ),
                  );
                }),

              const Divider(height: 24),
              Text(
                lang.tr('➕ إضافة قناة بث جديدة', '➕ Add New Stream Channel'),
                style: const TextStyle(fontFamily: 'Dubai', fontWeight: FontWeight.bold, fontSize: 14.5, color: Color(0xFF08623C)),
              ),
              const SizedBox(height: 10),

              DropdownButtonFormField<String>(
                value: _platform,
                decoration: InputDecoration(
                  labelText: lang.tr('المنصة', 'Platform'),
                  border: OutlineInputBorder(borderRadius: BorderRadius.circular(12)),
                  contentPadding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
                ),
                items: _platforms
                    .map((p) => DropdownMenuItem<String>(
                          value: p['id'] as String,
                          child: Row(
                            children: [
                              Icon(p['icon'] as IconData, color: p['color'] as Color, size: 18),
                              const SizedBox(width: 8),
                              Text(
                                (isAr ? p['label_ar'] : p['label_en']) as String,
                                style: const TextStyle(fontFamily: 'Dubai', fontSize: 13.5),
                              ),
                            ],
                          ),
                        ))
                    .toList(),
                onChanged: (v) {
                  if (v != null) setState(() => _platform = v);
                },
              ),
              const SizedBox(height: 10),

              TextField(
                controller: _labelCtrl,
                decoration: InputDecoration(
                  labelText: lang.tr('اسم القناة (مثلاً: قناة الشيخ الرسمية على يوتيوب)', 'Channel Name (e.g. Official YouTube Channel)'),
                  border: OutlineInputBorder(borderRadius: BorderRadius.circular(12)),
                ),
              ),
              const SizedBox(height: 10),

              if (needsServerUrl) ...[
                TextField(
                  controller: _rtmpCtrl,
                  textDirection: TextDirection.ltr,
                  decoration: InputDecoration(
                    labelText: lang.tr('رابط خادم البث (Server URL — يبدأ بـ rtmp:// أو rtmps://)', 'Server URL (starts with rtmp:// or rtmps://)'),
                    border: OutlineInputBorder(borderRadius: BorderRadius.circular(12)),
                  ),
                ),
                const SizedBox(height: 10),
              ],

              TextField(
                controller: _keyCtrl,
                textDirection: TextDirection.ltr,
                obscureText: true,
                decoration: InputDecoration(
                  labelText: needsServerUrl
                      ? lang.tr('مفتاح البث (Stream Key)', 'Stream Key')
                      : lang.tr('مفتاح البث (Stream Key أو رابط RTMP كامل)', 'Stream Key (or full RTMP URL)'),
                  border: OutlineInputBorder(borderRadius: BorderRadius.circular(12)),
                ),
              ),
              const SizedBox(height: 14),

              SizedBox(
                height: 46,
                child: ElevatedButton.icon(
                  style: ElevatedButton.styleFrom(
                    backgroundColor: const Color(0xFF00875A),
                    foregroundColor: Colors.white,
                    shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                  ),
                  onPressed: _isSaving ? null : _addChannel,
                  icon: _isSaving
                      ? const SizedBox(
                          width: 18,
                          height: 18,
                          child: CircularProgressIndicator(color: Colors.white, strokeWidth: 2),
                        )
                      : const Icon(Icons.add_rounded),
                  label: Text(
                    lang.tr('حفظ القناة وتفعيل البث المتزامن', 'Save Channel & Enable Multi-Stream'),
                    style: const TextStyle(fontFamily: 'Dubai', fontWeight: FontWeight.bold, fontSize: 14),
                  ),
                ),
              ),
              const SizedBox(height: 8),
              Text(
                lang.tr(
                  'ملاحظة: يتم تشفير مفاتيح البث على السيرفر، وتعمل قنواتك تلقائياً فور بدء البث.',
                  'Note: Stream keys are encrypted on the server and activate automatically when you go live.',
                ),
                textAlign: TextAlign.center,
                style: TextStyle(fontFamily: 'Dubai', fontSize: 11, color: Colors.grey.shade600),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
