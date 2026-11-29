import 'dart:io';
import 'dart:typed_data';
import 'dart:ui' as ui;
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:pdf/pdf.dart';
import 'package:pdf/widgets.dart' as pw;
import 'package:provider/provider.dart';
import 'package:qr_flutter/qr_flutter.dart';
import '../../../core/constants/app_config.dart';
import '../../../core/network/api_client.dart';
import '../../../core/services/share_service.dart';
import '../../../core/utils/app_feedback.dart';
import '../../../models/user_model.dart';
import '../../../providers/auth_provider.dart';
import 'issue_certificate_dialog.dart';

class CertificatesHubScreen extends StatefulWidget {
  final int? targetStudentId;
  final String? targetStudentName;

  const CertificatesHubScreen({
    super.key,
    this.targetStudentId,
    this.targetStudentName,
  });

  @override
  State<CertificatesHubScreen> createState() => _CertificatesHubScreenState();
}

class _CertificatesHubScreenState extends State<CertificatesHubScreen>
    with SingleTickerProviderStateMixin {
  final ApiClient _apiClient = ApiClient();
  TabController? _tabController;

  bool _isLoading = true;
  bool _canIssue = false;
  List<Map<String, dynamic>> _received = [];
  List<Map<String, dynamic>> _issued = [];

  List<String> get _tabs => _canIssue && widget.targetStudentId == null
      ? const ['الشهادات المُصدرة', 'شهاداتي', 'إجازات القرآن', 'شهادات القرآن', 'شهادات السنة', 'القاعدة النورانية']
      : const ['الكل', 'إجازات القرآن', 'شهادات القرآن', 'شهادات السنة', 'القاعدة النورانية', 'الدورات'];

  @override
  void initState() {
    super.initState();
    final auth = Provider.of<AuthProvider>(context, listen: false);
    final role = auth.currentUser?.role ?? UserRole.student;
    _canIssue = role == UserRole.sheikh ||
        role == UserRole.supervisor ||
        role == UserRole.institution;
    _tabController = TabController(length: _tabs.length, vsync: this);
    _loadCertificates();
  }

  @override
  void dispose() {
    _tabController?.dispose();
    super.dispose();
  }

  Future<void> _loadCertificates() async {
    setState(() => _isLoading = true);
    try {
      if (widget.targetStudentId != null) {
        final res = await _apiClient.getStudentCertificates(widget.targetStudentId!);
        if (res.statusCode == 200 && res.data != null) {
          final List items = res.data['data'] ?? [];
          if (mounted) {
            setState(() {
              _received = items.map((e) => Map<String, dynamic>.from(e)).toList();
            });
          }
        }
      } else {
        final res = await _apiClient.getMyCertificates();
        if (res.statusCode == 200 && res.data != null) {
          final data = res.data['data'] ?? {};
          final List rec = data['received'] ?? [];
          final List iss = data['issued'] ?? [];
          final bool srvCanIssue = data['can_issue'] == true;
          if (!mounted) return;
          setState(() {
            _received = rec.map((e) => Map<String, dynamic>.from(e)).toList();
            _issued = iss.map((e) => Map<String, dynamic>.from(e)).toList();
            if (srvCanIssue != _canIssue) {
              _canIssue = srvCanIssue;
              _tabController?.dispose();
              _tabController = TabController(length: _tabs.length, vsync: this);
            }
          });
        }
      }
    } catch (e) {
      if (mounted) {
        AppFeedback.showError(context, 'تحميل الشهادات', e);
      }
    } finally {
      if (mounted) setState(() => _isLoading = false);
    }
  }

  Future<void> _openIssueDialog() async {
    final created = await IssueCertificateDialog.show(
      context,
      studentUserId: widget.targetStudentId,
      studentName: widget.targetStudentName,
    );
    if (created != null) {
      await _loadCertificates();
      if (mounted && created.isNotEmpty) {
        _showCertificateViewer(context, created);
      }
    }
  }

  Color _badgeColor(String category) {
    if (category.contains('إجازات')) return const Color(0xFFD4AF37);
    if (category.contains('السنة')) return const Color(0xFF1E88E5);
    if (category.contains('النورانية')) return const Color(0xFF8E24AA);
    return const Color(0xFF00875A);
  }

  void _showCertificateViewer(BuildContext context, Map<String, dynamic> cert) {
    final certNumber = (cert['cert_number'] ?? cert['certNumber'] ?? 'ETQ-CERT').toString();
    final verifyUrl = (cert['verify_url']?.toString().isNotEmpty == true)
        ? cert['verify_url'].toString()
        : AppConfig.verifyCertUrl(certNumber);
    final studentName = (cert['student_name'] ?? cert['studentName'] ?? 'طالب إتقان').toString();
    final title = (cert['title'] ?? 'شهادة إتقان').toString();
    final riwayah = (cert['riwayah'] ?? 'معتمدة من منصة إتقان').toString();
    final scoreLabel = (cert['score_label'] ?? cert['score'] ?? cert['grade'] ?? 'ممتاز').toString();
    final issuerName = (cert['issuer_name'] ?? cert['sheikh'] ?? 'الشيخ / المشرف').toString();
    final issuerRoleLabel = (cert['issuer_role_label'] ?? 'المجيز / المشرف').toString();
    final issuedAt = (cert['issued_at'] ?? cert['date'] ?? '').toString();
    final desc = cert['description']?.toString();

    final certBoundaryKey = GlobalKey();
    bool exporting = false;

    Future<Uint8List?> captureCertificatePng() async {
      final ctxBoundary = certBoundaryKey.currentContext;
      if (ctxBoundary == null) return null;
      final boundary = ctxBoundary.findRenderObject() as RenderRepaintBoundary?;
      if (boundary == null) return null;
      final img = await boundary.toImage(pixelRatio: 3.0);
      final byteData = await img.toByteData(format: ui.ImageByteFormat.png);
      return byteData?.buffer.asUint8List();
    }

    showDialog(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setDlg) => Dialog(
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
          insetPadding: const EdgeInsets.symmetric(horizontal: 14, vertical: 20),
          child: Container(
            padding: const EdgeInsets.all(18),
            child: SingleChildScrollView(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      Container(
                        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                        decoration: BoxDecoration(
                          color: const Color(0xFF00875A).withOpacity(0.1),
                          borderRadius: BorderRadius.circular(8),
                        ),
                        child: Row(
                          children: [
                            const Icon(Icons.verified_rounded, size: 14, color: Color(0xFF00875A)),
                            const SizedBox(width: 4),
                            Text(
                              certNumber,
                              style: const TextStyle(
                                fontFamily: 'Dubai',
                                fontSize: 11,
                                fontWeight: FontWeight.bold,
                                color: Color(0xFF00875A),
                              ),
                            ),
                          ],
                        ),
                      ),
                      IconButton(
                        icon: const Icon(Icons.close),
                        onPressed: () => Navigator.of(ctx).pop(),
                      ),
                    ],
                  ),
                  const SizedBox(height: 8),

                  RepaintBoundary(
                    key: certBoundaryKey,
                    child: Container(
                      padding: const EdgeInsets.all(18),
                      decoration: BoxDecoration(
                        color: const Color(0xFFFFFDE7),
                        borderRadius: BorderRadius.circular(16),
                        border: Border.all(color: const Color(0xFFD4AF37), width: 3),
                        boxShadow: [
                          BoxShadow(
                            color: Colors.black.withOpacity(0.06),
                            blurRadius: 10,
                            offset: const Offset(0, 4),
                          ),
                        ],
                      ),
                      child: Column(
                        children: [
                          Container(
                            padding: const EdgeInsets.all(8),
                            decoration: BoxDecoration(
                              color: const Color(0xFFD4AF37).withOpacity(0.2),
                              shape: BoxShape.circle,
                              border: Border.all(color: const Color(0xFFD4AF37), width: 2),
                            ),
                            child: const Icon(Icons.military_tech_rounded, size: 38, color: Color(0xFFD4AF37)),
                          ),
                          const SizedBox(height: 8),
                          const Text(
                            'بِسْمِ اللَّهِ الرَّحْمَٰنِ الرَّحِيمِ',
                            style: TextStyle(fontFamily: 'Dubai', fontSize: 13, fontWeight: FontWeight.bold),
                          ),
                          const SizedBox(height: 4),
                          const Text(
                            'شهادة إتقان وإجازة علمية معتمدة',
                            style: TextStyle(
                              fontFamily: 'Dubai',
                              fontSize: 16,
                              fontWeight: FontWeight.bold,
                              color: Color(0xFF00875A),
                            ),
                          ),
                          const Divider(color: Color(0xFFD4AF37), thickness: 1, indent: 30, endIndent: 30),
                          const SizedBox(height: 6),
                          const Text('تشهد منصة إتقان بأن الدارس المبارك:', style: TextStyle(fontFamily: 'Dubai', fontSize: 12)),
                          const SizedBox(height: 4),
                          Text(
                            studentName,
                            textAlign: TextAlign.center,
                            style: const TextStyle(
                              fontFamily: 'Dubai',
                              fontSize: 20,
                              fontWeight: FontWeight.bold,
                              color: Color(0xFF191919),
                            ),
                          ),
                          const SizedBox(height: 4),
                          const Text('قد استحق ونال بتقدير الله:', style: TextStyle(fontFamily: 'Dubai', fontSize: 12)),
                          const SizedBox(height: 4),
                          Text(
                            title,
                            textAlign: TextAlign.center,
                            style: const TextStyle(
                              fontFamily: 'Dubai',
                              fontSize: 14.5,
                              fontWeight: FontWeight.bold,
                              color: Color(0xFFB78103),
                            ),
                          ),
                          const SizedBox(height: 4),
                          Text(
                            riwayah,
                            textAlign: TextAlign.center,
                            style: TextStyle(fontFamily: 'Dubai', fontSize: 12, color: Colors.grey.shade700),
                          ),
                          if (desc != null && desc.trim().isNotEmpty) ...[
                            const SizedBox(height: 6),
                            Text(
                              desc,
                              textAlign: TextAlign.center,
                              style: TextStyle(fontFamily: 'Dubai', fontSize: 11.5, color: Colors.grey.shade800),
                            ),
                          ],
                          const SizedBox(height: 8),
                          Container(
                            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 2),
                            decoration: BoxDecoration(
                              color: const Color(0xFF00875A).withOpacity(0.1),
                              borderRadius: BorderRadius.circular(6),
                            ),
                            child: Text(
                              'التقدير: $scoreLabel',
                              style: const TextStyle(fontFamily: 'Dubai', fontSize: 11.5, fontWeight: FontWeight.bold, color: Color(0xFF00875A)),
                            ),
                          ),
                          const SizedBox(height: 12),
                          Row(
                            mainAxisAlignment: MainAxisAlignment.spaceBetween,
                            children: [
                              Expanded(
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Text('$issuerRoleLabel:', style: const TextStyle(fontFamily: 'Dubai', fontSize: 11, color: Colors.grey)),
                                    Text(issuerName, style: const TextStyle(fontFamily: 'Dubai', fontSize: 11.5, fontWeight: FontWeight.bold)),
                                  ],
                                ),
                              ),
                              Column(
                                crossAxisAlignment: CrossAxisAlignment.end,
                                children: [
                                  const Text('تاريخ الإصدار:', style: TextStyle(fontFamily: 'Dubai', fontSize: 11, color: Colors.grey)),
                                  Text(issuedAt, style: const TextStyle(fontFamily: 'Dubai', fontSize: 11.5, fontWeight: FontWeight.bold)),
                                ],
                              ),
                            ],
                          ),
                          const SizedBox(height: 14),

                          Container(
                            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
                            decoration: BoxDecoration(
                              color: Colors.white,
                              borderRadius: BorderRadius.circular(10),
                              border: Border.all(color: Colors.grey.shade300),
                            ),
                            child: Row(
                              children: [
                                ClipRRect(
                                  borderRadius: BorderRadius.circular(6),
                                  child: QrImageView(
                                    data: verifyUrl,
                                    version: QrVersions.auto,
                                    size: 64,
                                    backgroundColor: Colors.white,
                                    eyeStyle: const QrEyeStyle(eyeShape: QrEyeShape.square, color: Color(0xFF00875A)),
                                    dataModuleStyle: const QrDataModuleStyle(dataModuleShape: QrDataModuleShape.square, color: Color(0xFF191919)),
                                  ),
                                ),
                                const SizedBox(width: 10),
                                Expanded(
                                  child: Column(
                                    crossAxisAlignment: CrossAxisAlignment.start,
                                    children: [
                                      const Text(
                                        'امسح رمز QR للتحقق الرسمي',
                                        style: TextStyle(fontFamily: 'Dubai', fontSize: 11, fontWeight: FontWeight.bold, color: Color(0xFF00875A)),
                                      ),
                                      Text(
                                        'الرقم المرجعي: $certNumber',
                                        style: const TextStyle(fontFamily: 'Dubai', fontSize: 10.5, fontWeight: FontWeight.bold),
                                      ),
                                      Text(
                                        verifyUrl,
                                        maxLines: 2,
                                        overflow: TextOverflow.ellipsis,
                                        style: TextStyle(fontFamily: 'Dubai', fontSize: 9.5, color: Colors.grey.shade600),
                                      ),
                                    ],
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                  const SizedBox(height: 14),

                  Row(
                    children: [
                      Expanded(
                        child: ElevatedButton.icon(
                          style: ElevatedButton.styleFrom(
                            backgroundColor: const Color(0xFF00875A),
                            foregroundColor: Colors.white,
                            padding: const EdgeInsets.symmetric(vertical: 10),
                            shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
                          ),
                          onPressed: exporting
                              ? null
                              : () async {
                                  setDlg(() => exporting = true);
                                  try {
                                    final png = await captureCertificatePng();
                                    if (png == null) throw Exception('تعذر التقاط الشهادة');
                                    final doc = pw.Document();
                                    final pwImg = pw.MemoryImage(png);
                                    doc.addPage(
                                      pw.Page(
                                        pageFormat: PdfPageFormat.a4.landscape,
                                        margin: const pw.EdgeInsets.all(16),
                                        build: (_) => pw.Center(child: pw.Image(pwImg, fit: pw.BoxFit.contain)),
                                      ),
                                    );
                                    final pdfBytes = await doc.save();
                                    final safeName = certNumber.replaceAll(RegExp(r'[^A-Za-z0-9_-]'), '_');
                                    final outFile = File('${Directory.systemTemp.path}/Etqan_Cert_$safeName.pdf');
                                    await outFile.writeAsBytes(pdfBytes, flush: true);
                                    final shared = await ShareService.shareFile(
                                      filePath: outFile.path,
                                      mimeType: 'application/pdf',
                                      title: 'شهادة إتقان PDF - $studentName',
                                      text: 'شهادة $studentName من منصة إتقان • التحقق الرسمي: $verifyUrl',
                                    );
                                    if (!shared && mounted) {
                                      AppFeedback.showSuccess(context, 'تم حفظ ملف PDF: ${outFile.path}');
                                    }
                                  } catch (e) {
                                    if (mounted) AppFeedback.showError(context, 'تصدير الشهادة PDF', e);
                                  } finally {
                                    if (ctx.mounted) setDlg(() => exporting = false);
                                  }
                                },
                          icon: const Icon(Icons.picture_as_pdf_rounded, size: 17),
                          label: Text(
                            exporting ? 'جاري التجهيز...' : 'تصدير PDF',
                            style: const TextStyle(fontFamily: 'Dubai', fontWeight: FontWeight.bold, fontSize: 12),
                          ),
                        ),
                      ),
                      const SizedBox(width: 8),
                      Expanded(
                        child: OutlinedButton.icon(
                          style: OutlinedButton.styleFrom(
                            foregroundColor: const Color(0xFFB78103),
                            side: const BorderSide(color: Color(0xFFD4AF37)),
                            padding: const EdgeInsets.symmetric(vertical: 10),
                            shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
                          ),
                          onPressed: exporting
                              ? null
                              : () async {
                                  setDlg(() => exporting = true);
                                  try {
                                    final png = await captureCertificatePng();
                                    if (png == null) throw Exception('تعذر التقاط صورة الشهادة');
                                    final safeName = certNumber.replaceAll(RegExp(r'[^A-Za-z0-9_-]'), '_');
                                    final outFile = File('${Directory.systemTemp.path}/Etqan_Cert_$safeName.png');
                                    await outFile.writeAsBytes(png, flush: true);
                                    await ShareService.shareFile(
                                      filePath: outFile.path,
                                      mimeType: 'image/png',
                                      title: 'مشاركة صورة الشهادة',
                                      text: 'شهادة $studentName • التحقق: $verifyUrl',
                                    );
                                  } catch (e) {
                                    if (mounted) AppFeedback.showError(context, 'مشاركة الصورة', e);
                                  } finally {
                                    if (ctx.mounted) setDlg(() => exporting = false);
                                  }
                                },
                          icon: const Icon(Icons.image_rounded, size: 17),
                          label: const Text(
                            'صورة PNG',
                            style: TextStyle(fontFamily: 'Dubai', fontWeight: FontWeight.bold, fontSize: 12),
                          ),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 8),
                  Row(
                    children: [
                      Expanded(
                        child: TextButton.icon(
                          onPressed: () {
                            Clipboard.setData(ClipboardData(text: verifyUrl));
                            AppFeedback.showSuccess(context, 'تم نسخ رابط التحقق الرسمي للشهادة');
                          },
                          icon: const Icon(Icons.copy_rounded, size: 16),
                          label: const Text('نسخ الرابط', style: TextStyle(fontFamily: 'Dubai', fontSize: 12, fontWeight: FontWeight.bold)),
                        ),
                      ),
                      Expanded(
                        child: TextButton.icon(
                          onPressed: () => ShareService.openUrl(verifyUrl),
                          icon: const Icon(Icons.open_in_browser_rounded, size: 16),
                          label: const Text('فتح صفحة التحقق', style: TextStyle(fontFamily: 'Dubai', fontSize: 12, fontWeight: FontWeight.bold)),
                        ),
                      ),
                    ],
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }

  List<Map<String, dynamic>> _itemsForTab(String tab) {
    if (tab == 'الشهادات المُصدرة') return _issued;
    if (tab == 'شهاداتي' || tab == 'الكل') {
      return _received.isNotEmpty ? _received : (_canIssue ? _issued : _received);
    }
    final source = (_canIssue && widget.targetStudentId == null)
        ? [..._issued, ..._received]
        : _received;
    final seen = <dynamic>{};
    return source.where((c) {
      if (!seen.add(c['id'] ?? c['cert_number'])) return false;
      final t = (c['category_type'] ?? '').toString();
      return t == tab || t.contains(tab) || tab.contains(t);
    }).toList();
  }

  @override
  Widget build(BuildContext context) {
    final tabController = _tabController!;
    return Scaffold(
      backgroundColor: const Color(0xFFF8F9FA),
      appBar: AppBar(
        title: Text(
          widget.targetStudentName != null
              ? 'شهادات ${widget.targetStudentName}'
              : 'الشهادات والإجازات العلمية',
          style: const TextStyle(fontFamily: 'Dubai', fontWeight: FontWeight.bold, fontSize: 18),
        ),
        centerTitle: true,
        backgroundColor: const Color(0xFF00875A),
        foregroundColor: Colors.white,
        elevation: 0,
        actions: [
          IconButton(icon: const Icon(Icons.refresh_rounded), onPressed: _loadCertificates),
          if (_canIssue)
            IconButton(
              icon: const Icon(Icons.workspace_premium_rounded),
              tooltip: 'إصدار شهادة لطالب',
              onPressed: _openIssueDialog,
            ),
        ],
        bottom: TabBar(
          controller: tabController,
          isScrollable: true,
          indicatorColor: Colors.white,
          indicatorWeight: 3,
          labelColor: Colors.white,
          unselectedLabelColor: Colors.white70,
          labelStyle: const TextStyle(fontFamily: 'Dubai', fontWeight: FontWeight.bold, fontSize: 13),
          tabs: _tabs.map((c) {
            if (c == 'الشهادات المُصدرة') return Tab(text: '$c (${_issued.length})');
            if (c == 'شهاداتي') return Tab(text: '$c (${_received.length})');
            return Tab(text: c);
          }).toList(),
        ),
      ),
      floatingActionButton: _canIssue
          ? FloatingActionButton.extended(
              backgroundColor: const Color(0xFF00875A),
              foregroundColor: Colors.white,
              onPressed: _openIssueDialog,
              icon: const Icon(Icons.workspace_premium_rounded),
              label: const Text(
                'إصدار شهادة لطالب',
                style: TextStyle(fontFamily: 'Dubai', fontWeight: FontWeight.bold),
              ),
            )
          : null,
      body: _isLoading
          ? const Center(child: CircularProgressIndicator(color: Color(0xFF00875A)))
          : TabBarView(
              controller: tabController,
              children: _tabs.map((tab) {
                final list = _itemsForTab(tab);
                if (list.isEmpty) {
                  return RefreshIndicator(
                    onRefresh: _loadCertificates,
                    child: ListView(
                      physics: const AlwaysScrollableScrollPhysics(),
                      children: [
                        SizedBox(height: MediaQuery.of(context).size.height * 0.25),
                        const Icon(Icons.military_tech_outlined, size: 54, color: Colors.grey),
                        const SizedBox(height: 10),
                        Center(
                          child: Text(
                            _canIssue
                                ? 'لا توجد شهادات في "$tab" بعد — اضغط "إصدار شهادة لطالب"'
                                : 'لم تصدر لك شهادات في "$tab" بعد',
                            textAlign: TextAlign.center,
                            style: const TextStyle(fontFamily: 'Dubai', color: Colors.grey),
                          ),
                        ),
                      ],
                    ),
                  );
                }

                return RefreshIndicator(
                  onRefresh: _loadCertificates,
                  child: ListView.separated(
                    padding: const EdgeInsets.fromLTRB(16, 16, 16, 86),
                    itemCount: list.length,
                    separatorBuilder: (_, __) => const SizedBox(height: 12),
                    itemBuilder: (context, idx) {
                      final cert = list[idx];
                      final cat = (cert['category_type'] ?? 'شهادات القرآن').toString();
                      final Color col = _badgeColor(cat);
                      final String certNum = (cert['cert_number'] ?? '').toString();
                      final String stuName = (cert['student_name'] ?? '').toString();
                      final String issuerName = (cert['issuer_name'] ?? '').toString();

                      return Container(
                        decoration: BoxDecoration(
                          color: Colors.white,
                          borderRadius: BorderRadius.circular(16),
                          boxShadow: [
                            BoxShadow(
                              color: Colors.black.withOpacity(0.04),
                              blurRadius: 8,
                              offset: const Offset(0, 3),
                            ),
                          ],
                        ),
                        child: Material(
                          color: Colors.transparent,
                          child: InkWell(
                            borderRadius: BorderRadius.circular(16),
                            onTap: () => _showCertificateViewer(context, cert),
                            child: Padding(
                              padding: const EdgeInsets.all(16.0),
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Row(
                                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                                    children: [
                                      Container(
                                        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 3),
                                        decoration: BoxDecoration(
                                          color: col.withOpacity(0.12),
                                          borderRadius: BorderRadius.circular(8),
                                        ),
                                        child: Text(
                                          cat,
                                          style: TextStyle(
                                            fontFamily: 'Dubai',
                                            fontSize: 11,
                                            fontWeight: FontWeight.bold,
                                            color: col,
                                          ),
                                        ),
                                      ),
                                      Text(
                                        certNum,
                                        style: TextStyle(
                                          fontFamily: 'Dubai',
                                          fontSize: 11,
                                          color: Colors.grey.shade600,
                                          fontWeight: FontWeight.bold,
                                        ),
                                      ),
                                    ],
                                  ),
                                  const SizedBox(height: 10),
                                  Text(
                                    (cert['title'] ?? '').toString(),
                                    style: const TextStyle(
                                      fontFamily: 'Dubai',
                                      fontSize: 14.5,
                                      fontWeight: FontWeight.bold,
                                      color: Color(0xFF191919),
                                    ),
                                  ),
                                  const SizedBox(height: 4),
                                  Text(
                                    'الطالب: $stuName • ${cert['score_label'] ?? cert['grade'] ?? ''}',
                                    style: TextStyle(fontFamily: 'Dubai', fontSize: 12, color: Colors.grey.shade700),
                                  ),
                                  const SizedBox(height: 10),
                                  Row(
                                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                                    children: [
                                      Expanded(
                                        child: Row(
                                          children: [
                                            const Icon(Icons.person_outline, size: 14, color: Colors.grey),
                                            const SizedBox(width: 4),
                                            Flexible(
                                              child: Text(
                                                '${cert['issuer_role_label'] ?? ''}: $issuerName',
                                                overflow: TextOverflow.ellipsis,
                                                style: const TextStyle(fontFamily: 'Dubai', fontSize: 11.5, color: Colors.black87),
                                              ),
                                            ),
                                          ],
                                        ),
                                      ),
                                      Text(
                                        'عرض الوثيقة و QR',
                                        style: TextStyle(
                                          fontFamily: 'Dubai',
                                          fontSize: 11.5,
                                          fontWeight: FontWeight.bold,
                                          color: col,
                                        ),
                                      ),
                                    ],
                                  ),
                                ],
                              ),
                            ),
                          ),
                        ),
                      );
                    },
                  ),
                );
              }).toList(),
            ),
    );
  }
}
