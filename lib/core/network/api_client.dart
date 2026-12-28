import 'dart:io';
import 'package:dio/dio.dart';
import '../constants/app_config.dart';
import '../services/secure_token_storage.dart';

/// Etqan Production API Client
/// Connects to Laravel 12.5 Backend on VPS / Domain
class ApiClient {
  static String get baseUrl => AppConfig.apiBaseUrl;
  static String get serverStorageUrl => AppConfig.storageBaseUrl;
  
  late final Dio dio;

  ApiClient() {
    dio = Dio(
      BaseOptions(
        baseUrl: baseUrl,
        connectTimeout: const Duration(seconds: 15),
        receiveTimeout: const Duration(seconds: 15),
        headers: {
          'Accept': 'application/json',
          'Content-Type': 'application/json',
          'Accept-Language': 'ar',
        },
      ),
    );

    dio.interceptors.add(
      InterceptorsWrapper(
        onRequest: (options, handler) async {
          try {
            final token = await SecureTokenStorage.getToken();
            if (token != null && token.isNotEmpty) {
              options.headers['Authorization'] = 'Bearer $token';
            }
          } catch (_) {}
          return handler.next(options);
        },
        onError: (DioException error, handler) {
          // Global error handling and logging
          return handler.next(error);
        },
      ),
    );
  }

  // ================= 1. AUTHENTICATION =================
  
  /// Login via phone & country_code OR email
  Future<Response> login({
    String? countryCode,
    String? phone,
    String? email,
    required String password,
  }) async {
    final payload = <String, dynamic>{
      'password': password,
      if (email != null && email.trim().isNotEmpty) 'email': email.trim(),
      if (email == null || email.trim().isEmpty) ...{
        'country_code': countryCode ?? '+966',
        'phone': phone ?? '',
      },
    };
    final response = await dio.post('/login', data: payload);

    if (response.statusCode == 200 && response.data != null) {
      final token = response.data['data']?['token'];
      if (token != null) {
        await SecureTokenStorage.saveToken(token.toString());
      }
    }
    return response;
  }

  /// Register student / sheikh / institution (supports verification documents)
  Future<Response> register({
    required String userType, // 'student' | 'sheikh' | 'institution'
    required String name,
    required String countryCode,
    required String phone,
    required String email,
    required String password,
    String? gender,
    int? age,
    String? institutionType,
    String? institutionName,
    String? city,
    String? licenseNumber,
    String? qualification,
    File? idDocument,
    File? certificateDocument,
    File? proofDocument,
  }) async {
    final fields = <String, dynamic>{
      'user_type': userType,
      'name': name,
      'country_code': countryCode,
      'phone': phone,
      'email': email,
      'password': password,
      if (gender != null) 'gender': gender,
      if (age != null) 'age': age,
      if (institutionType != null && institutionType.isNotEmpty) 'institution_type': institutionType,
      if (institutionName != null && institutionName.isNotEmpty) 'institution_name': institutionName,
      if (city != null && city.isNotEmpty) 'city': city,
      if (licenseNumber != null && licenseNumber.isNotEmpty) 'license_number': licenseNumber,
      if (qualification != null && qualification.isNotEmpty) 'qualification': qualification,
    };

    final hasFiles = idDocument != null || certificateDocument != null || proofDocument != null;
    if (!hasFiles) {
      return await dio.post('/register', data: fields);
    }

    final formMap = <String, dynamic>{...fields};
    if (idDocument != null) {
      formMap['id_document'] = await MultipartFile.fromFile(
        idDocument.path,
        filename: idDocument.path.split(RegExp(r'[/\\]')).last,
      );
    }
    if (certificateDocument != null) {
      formMap['certificate_document'] = await MultipartFile.fromFile(
        certificateDocument.path,
        filename: certificateDocument.path.split(RegExp(r'[/\\]')).last,
      );
    }
    if (proofDocument != null) {
      formMap['proof_document'] = await MultipartFile.fromFile(
        proofDocument.path,
        filename: proofDocument.path.split(RegExp(r'[/\\]')).last,
      );
    }

    return await dio.post(
      '/register',
      data: FormData.fromMap(formMap),
      options: Options(sendTimeout: const Duration(minutes: 2)),
    );
  }

  /// User profile
  Future<Response> getProfile() async {
    return await dio.get('/profile');
  }

  /// Logout
  Future<Response> logout() async {
    final res = await dio.post('/auth/logout');
    await SecureTokenStorage.clearToken();
    return res;
  }

  // ================= 2. VIDEOS & REELS FEED =================

  /// Get public video reels
  Future<Response> getVideos({int page = 1}) async {
    return await dio.get('/videos', queryParameters: {'page': page});
  }

  /// Get single video details
  Future<Response> getVideoDetails(int videoId) async {
    return await dio.get('/videos/$videoId');
  }

  /// Get comments for a video
  Future<Response> getVideoComments(int videoId) async {
    return await dio.get('/videos/$videoId/comments');
  }

  /// Post a new comment on a video
  Future<Response> postVideoComment(int videoId, String comment) async {
    return await dio.post('/videos/$videoId/comments', data: {
      'text': comment,
      'comment': comment,
    });
  }

  /// Delete a comment on a video (owner or admin)
  Future<Response> deleteVideoComment(int videoId, int commentId) async {
    return await dio.delete('/videos/$videoId/comments/$commentId');
  }

  /// Like / Unlike a video comment
  Future<Response> toggleCommentLike(int videoId, int commentId) async {
    return await dio.post('/videos/$videoId/comments/$commentId/like');
  }

  /// Like / Unlike a video
  Future<Response> toggleLikeVideo(int videoId) async {
    return await dio.post('/videos/$videoId/like');
  }

  /// Upload / create new Reel video
  Future<Response> createVideo({
    required String description,
    String? videoUrl,
    dynamic videoFile,
  }) async {
    if (videoFile != null) {
      final formData = FormData.fromMap({
        'description': description,
        'video': videoFile,
      });
      return await dio.post('/videos', data: formData);
    }
    return await dio.post('/videos', data: {
      'description': description,
      if (videoUrl != null) 'video_url': videoUrl,
    });
  }

  /// Upload a local video file with real progress tracking (compressed to 720p)
  Future<Response> uploadVideoFile({
    required File file,
    required String description,
    void Function(int sent, int total)? onProgress,
  }) async {
    final formData = FormData.fromMap({
      'description': description,
      'video': await MultipartFile.fromFile(
        file.path,
        filename: file.path.split('/').last,
      ),
    });

    return await dio.post(
      '/videos',
      data: formData,
      onSendProgress: (sent, total) {
        if (onProgress != null && total > 0) onProgress(sent, total);
      },
      options: Options(
        // رفع الفيديوهات قد يأخذ وقتاً أطول — timeout 5 دقائق
        sendTimeout: const Duration(minutes: 5),
        receiveTimeout: const Duration(minutes: 2),
      ),
    );
  }

  // ================= 3. CATEGORIES & LEARNING LEVELS =================

  /// Get 124 Quran categories (Noorani, Quran Hifz, Ahda' Thawab, Sunnah/Fiqh)
  Future<Response> getCategories() async {
    return await dio.get('/categories');
  }

  // ================= 4. CLASSES & RECITATION CIRCLES =================

  /// List available classes / circles
  Future<Response> getClasses({int? categoryId, int page = 1, int? perPage}) async {
    return await dio.get('/classes', queryParameters: {
      if (categoryId != null) 'category_id': categoryId,
      'page': page,
      if (perPage != null) 'per_page': perPage,
    });
  }

  /// Create new recitation class / circle
  Future<Response> createClass({
    required String name,
    required int categoryId,
    int? subCategoryId,
    required String startTime,
    int maxStudents = 20,
    String type = 'free',
    double price = 0.0,
    bool isPrivate = false,
    bool requiresApproval = false,
    bool allowRecording = false,
    String? imageUrl,
    String? status,
    String? gender,
  }) async {
    final targetCatId = subCategoryId ?? categoryId;
    return await dio.post('/classes', data: {
      'name': name,
      'category_id': targetCatId,
      if (subCategoryId != null) 'sub_category_id': subCategoryId,
      'start_time': startTime,
      'starts_at': startTime,
      if (status != null) 'status': status,
      'capacity': maxStudents,
      'max_students': maxStudents,
      'type': type,
      'price': price,
      'is_paid': type == 'paid',
      'is_private': isPrivate,
      'requires_approval': requiresApproval,
      'allow_recording': allowRecording,
      if (imageUrl != null) 'image': imageUrl,
      if (gender != null) 'gender': gender,
    });
  }

  /// Toggle follow / friend
  Future<Response> toggleFriend(int userId) async {
    return await dio.post('/friends/toggle-follow', data: {
      'user_id': userId,
      'friend_id': userId,
    });
  }

  /// Get my friends list
  Future<Response> getMyFriends() async {
    return await dio.get('/friends/my-friends');
  }

  /// Delete class
  Future<Response> deleteClass(int classId) async {
    return await dio.delete('/classes/$classId');
  }

  /// Update user profile (gender can only be completed once on server when unset)
  Future<Response> updateProfile({
    String? name,
    String? email,
    String? phone,
    String? countryCode,
    String? avatar,
    String? gender,
    int? age,
  }) async {
    return await dio.post('/profile', data: {
      if (name != null) 'name': name,
      if (email != null) 'email': email,
      if (phone != null) 'phone': phone,
      if (countryCode != null) 'country_code': countryCode,
      if (avatar != null) 'avatar': avatar,
      if (gender != null) 'gender': gender,
      if (age != null) 'age': age,
    });
  }

  /// Upload avatar image file for Sheikh / Supervisor / Institution profiles
  Future<Response> uploadProfileAvatar(File file) async {
    final fileName = file.path.split(RegExp(r'[/\\]')).last;
    final formData = FormData.fromMap({
      'avatar': await MultipartFile.fromFile(file.path, filename: fileName),
    });
    return await dio.post('/profile', data: formData);
  }

  /// Change password
  Future<Response> changePassword({
    required String currentPassword,
    required String newPassword,
    required String confirmPassword,
  }) async {
    return await dio.post('/profile/change-password', data: {
      'current_password': currentPassword,
      'new_password': newPassword,
      'new_password_confirmation': confirmPassword,
    });
  }

  /// Delete account
  Future<Response> deleteAccount() async {
    return await dio.delete('/profile');
  }

  /// Get current authenticated user's uploaded videos
  Future<Response> getMyVideos() async {
    return await dio.get('/my-videos');
  }

  /// Delete one of the current user's uploaded videos on server
  Future<Response> deleteVideo(int videoId) async {
    return await dio.delete('/my-videos/$videoId');
  }

  /// Get user videos
  Future<Response> getUserVideos(int userId) async {
    return await dio.get('/users/$userId/videos');
  }

  /// Classes created by user
  Future<Response> getMyClasses() async {
    return await dio.get('/classes/my-classes');
  }

  /// Classes joined by user
  Future<Response> getMyJoinedClasses() async {
    return await dio.get('/classes/my-joined-classes');
  }

  /// Join a free class (or submit join request when requires_approval is enabled)
  Future<Response> joinClass(int classId) async {
    return await dio.post('/classes/$classId/join');
  }

  /// List pending student join requests for a circle (host / sheikh / supervisor / admin)
  Future<Response> getClassJoinRequests(int classId) async {
    return await dio.get('/classes/$classId/join-requests');
  }

  /// Approve or reject a student's join request ('approve' | 'reject')
  Future<Response> decideClassJoinRequest({
    required int classId,
    required int studentUserId,
    required String decision,
  }) async {
    return await dio.post(
      '/classes/$classId/join-requests/$studentUserId/decide',
      data: {'decision': decision},
    );
  }

  /// Atomic server-side paid class booking from authenticated user's wallet
  Future<Response> bookPaidClassWithWallet(int classId, {String? slot}) async {
    return await dio.post('/classes/$classId/book-wallet', data: {
      if (slot != null && slot.isNotEmpty) 'slot': slot,
    });
  }

  /// Leave a class
  Future<Response> leaveClass(int classId) async {
    return await dio.post('/classes/$classId/leave');
  }

  /// Get class group chat messages
  Future<Response> getClassMessages(int classId, {int page = 1}) async {
    return await dio.get('/classes/$classId/messages', queryParameters: {'page': page});
  }

  /// Send message inside class
  Future<Response> sendClassMessage(int classId, String text) async {
    return await dio.post('/classes/$classId/messages', data: {'message': text});
  }

  /// Upload image/sheet attachment inside class chat
  Future<Response> sendClassAttachment(
    int classId, {
    required String filePath,
    String message = 'مرفق شرح',
  }) async {
    final fileName = filePath.split(RegExp(r'[/\\]')).last;
    final formData = FormData.fromMap({
      'type': 'image',
      'message': message,
      'image': await MultipartFile.fromFile(filePath, filename: fileName),
    });
    return await dio.post('/classes/$classId/messages', data: formData);
  }

  /// Get recitation scoring & appreciations
  Future<Response> getClassAppreciations(int classId) async {
    return await dio.get('/classes/$classId/appreciations');
  }

  /// Get specific class details
  Future<Response> getClassDetails(int classId) async {
    return await dio.get('/classes/$classId');
  }

  /// End class / circle with optional recording URL
  Future<Response> endClass(
    int classId, {
    String? recordUrl,
    bool autoCloseEmpty = false,
    int? liveCount,
  }) async {
    return await dio.post('/classes/$classId/end', data: {
      if (recordUrl != null) 'record_url': recordUrl,
      if (autoCloseEmpty) 'auto_close_empty': true,
      if (liveCount != null) 'live_count': liveCount,
    });
  }

  /// Upload or save class recording
  Future<Response> saveClassRecording(
    int classId, {
    String? recordUrl,
    String? filePath,
    bool keepOpen = false,
    void Function(int sent, int total)? onProgress,
  }) async {
    if (filePath != null) {
      final fileName = filePath.split(RegExp(r'[/\\]')).last;
      final formData = FormData.fromMap({
        'recording': await MultipartFile.fromFile(filePath, filename: fileName),
        if (keepOpen) 'keep_open': 1,
      });
      return await dio.post(
        '/classes/$classId/recording',
        data: formData,
        onSendProgress: (sent, total) {
          if (onProgress != null && total > 0) onProgress(sent, total);
        },
        options: Options(
          sendTimeout: const Duration(minutes: 5),
          receiveTimeout: const Duration(minutes: 5),
        ),
      );
    } else {
      return await dio.post('/classes/$classId/recording', data: {
        if (recordUrl != null) 'record_url': recordUrl,
        if (keepOpen) 'keep_open': 1,
      });
    }
  }

  // ================= 5. GOLDEN COMPETITIONS =================

  /// List active competitions
  Future<Response> getCompetitions() async {
    return await dio.get('/competitions');
  }

  /// Create a new competition (Admin or Institution)
  Future<Response> createCompetition(Map<String, dynamic> data) async {
    return await dio.post('/competitions', data: data);
  }

  /// Update competition access & Store payment mode (Admin / Institution / Manager)
  Future<Response> updateCompetitionAccess({
    required int competitionId,
    required String accessType,
    double? price,
  }) async {
    return await dio.post('/competitions/$competitionId/access', data: {
      'access_type': accessType,
      if (price != null) 'price': price,
    });
  }

  /// Get competition participants and leaderboard
  Future<Response> getCompetitionParticipants(int competitionId) async {
    return await dio.get('/competitions/$competitionId/participants');
  }

  /// Join competition (student)
  Future<Response> joinCompetition(int competitionId) async {
    return await dio.post('/competitions/$competitionId/join');
  }

  /// Calculate competition rankings
  Future<Response> calculateCompetitionRankings(int competitionId) async {
    return await dio.post('/competitions/$competitionId/calculate-rankings');
  }

  /// Generate randomized Quran competition questions for student
  Future<Response> generateCompetitionQuestions({
    required int competitionId,
    required int studentId,
    int scopeJuz = 30,
    int questionCount = 10,
    int versesCount = 8,
    String lengthMetric = 'lines',
    bool regenerate = false,
    double? errorRate,
    double? hesitationRate,
    double? questionScore,
  }) async {
    return await dio.post('/competitions/$competitionId/generate-questions', data: {
      'student_id': studentId,
      'scope_juz': scopeJuz,
      'question_count': questionCount,
      'verses_count': versesCount,
      'length_metric': lengthMetric,
      'regenerate': regenerate,
      if (errorRate != null) 'error_rate': errorRate,
      if (hesitationRate != null) 'hesitation_rate': hesitationRate,
      if (questionScore != null) 'question_score': questionScore,
    });
  }

  /// Get generated questions for a student in a competition
  Future<Response> getStudentCompetitionQuestions({
    required int competitionId,
    required int studentId,
  }) async {
    return await dio.get('/competitions/$competitionId/student/$studentId/questions');
  }

  /// Persist competition deduction rules (judges/admins only)
  Future<Response> updateCompetitionRules({
    required int competitionId,
    required double errorRate,
    required double hesitationRate,
    required double questionScore,
  }) async {
    return await dio.post('/competitions/$competitionId/rules', data: {
      'error_rate': errorRate,
      'hesitation_rate': hesitationRate,
      'question_score': questionScore,
    });
  }

  /// End a competition (admin/sheikh/supervisor/institution)
  Future<Response> endCompetition(int competitionId) async {
    return await dio.post('/competitions/$competitionId/end');
  }

  /// Submit rubric evaluation with error & hesitation deductions
  Future<Response> submitCompetitionEvaluation({
    required int competitionId,
    required int studentId,
    required List<Map<String, dynamic>> evaluations,
    double? errorRate,
    double? hesitationRate,
    double? questionScore,
  }) async {
    return await dio.post('/competitions/$competitionId/submit-evaluation', data: {
      'student_id': studentId,
      'evaluations': evaluations,
      if (errorRate != null) 'error_rate': errorRate,
      if (hesitationRate != null) 'hesitation_rate': hesitationRate,
      if (questionScore != null) 'question_score': questionScore,
    });
  }

  // ================= 6. BROADCASTS & RADIOS =================

  /// Quran & Hadith 24/7 radio broadcasts
  Future<Response> getBroadcasts({int page = 1}) async {
    return await dio.get('/broadcasts', queryParameters: {'page': page});
  }

  /// Official Saudi Quran & Sunnah Live TV channels (auto-resolved by Laravel or overridden by Admin)
  Future<Response> getLiveTvChannels() async {
    return await dio.get('/live-channels');
  }

  /// Client-side fallback extractor if server live-channels endpoint is temporarily unreachable
  Future<String?> resolveYouTubeLiveIdFromHandle(String handle) async {
    try {
      final cleanHandle = handle.startsWith('@') ? handle : '@$handle';
      final res = await Dio(BaseOptions(
        connectTimeout: const Duration(seconds: 8),
        receiveTimeout: const Duration(seconds: 8),
        headers: {
          'User-Agent':
              'Mozilla/5.0 (Windows NT 10.0; Win64; x64) AppleWebKit/537.36 (KHTML, like Gecko) Chrome/124.0.0.0 Safari/537.36',
          'Cookie': 'SOCS=CAI',
          'Accept-Language': 'en-US,en;q=0.9',
        },
      )).get('https://www.youtube.com/$cleanHandle/live');
      final body = res.data?.toString() ?? '';
      final canonical = RegExp(
        r'<link rel="canonical" href="https://www\.youtube\.com/watch\?v=([A-Za-z0-9_-]{11})"',
      ).firstMatch(body);
      if (canonical != null) return canonical.group(1);
      final vid = RegExp(r'"videoId":"([A-Za-z0-9_-]{11})"').firstMatch(body);
      return vid?.group(1);
    } catch (_) {
      return null;
    }
  }

  // ================= 7. LIBRARY & MATERIALS =================

  /// Quranic books & educational documents
  Future<Response> getLibraryBooks({int page = 1}) async {
    return await dio.get('/library', queryParameters: {'page': page});
  }

  // ================= 8. SHEIKHS & SUPERVISORS =================

  /// List certified Sheikhs
  Future<Response> getSheikhs() async {
    return await dio.get('/sheikhs');
  }

  /// List Supervisors
  Future<Response> getSupervisors() async {
    return await dio.get('/supervisors');
  }

  /// Get Sheikhs of a Supervisor
  Future<Response> getSupervisorSheikhs(int supervisorId) async {
    return await dio.get('/supervisors/$supervisorId/sheikhs');
  }

  // ================= 8B. INSTITUTION MANAGEMENT =================

  /// Full Institution overview: stats, supervisors, sheikhs, students, classes
  Future<Response> getInstitutionDashboard() async {
    return await dio.get('/institution/dashboard');
  }

  /// Create Supervisor under logged-in Institution
  Future<Response> createSupervisor(Map<String, dynamic> data) async {
    return await dio.post('/supervisors', data: data);
  }

  /// Get Institution Sheikhs
  Future<Response> getInstitutionSheikhs() async {
    return await dio.get('/institution/sheikhs');
  }

  /// Create Sheikh under logged-in Institution
  Future<Response> createInstitutionSheikh(Map<String, dynamic> data) async {
    return await dio.post('/institution/sheikhs', data: data);
  }

  /// Assign Sheikh to a Supervisor (both user_ids)
  Future<Response> assignSheikhToSupervisor({
    required int supervisorId,
    required int sheikhId,
  }) async {
    return await dio.post('/supervisors/$supervisorId/assign-sheikh', data: {
      'sheikh_id': sheikhId,
    });
  }

  /// Create Student under logged-in Institution (optionally enroll in class_id)
  Future<Response> createInstitutionStudent(Map<String, dynamic> data) async {
    return await dio.post('/institution/students', data: data);
  }

  // ================= 9. NOTIFICATIONS, FAQS & SUPPORT =================

  /// System notifications
  Future<Response> getNotifications() async {
    return await dio.get('/notifications');
  }

  /// Frequently Asked Questions
  Future<Response> getFaqs() async {
    return await dio.get('/faqs');
  }

  /// Get volunteer types / categories
  Future<Response> getVolunteerTypes() async {
    return await dio.get('/volunteer-types');
  }

  /// Submit volunteer request
  Future<Response> submitVolunteerRequest(Map<String, dynamic> data) async {
    return await dio.post('/volunteer-requests', data: data);
  }

  /// Get student appreciations
  Future<Response> getStudentAppreciations(int userId) async {
    return await dio.get('/students/$userId/appreciations');
  }

  /// Send appreciation
  Future<Response> sendAppreciation(int classId, Map<String, dynamic> data) async {
    return await dio.post('/classes/$classId/appreciations', data: data);
  }

  // ================= 9B. STUDENT CERTIFICATES =================

  /// Get received & issued certificates for current user
  Future<Response> getMyCertificates() async {
    return await dio.get('/certificates/my');
  }

  /// Get certificates of a specific student user_id
  Future<Response> getStudentCertificates(int userId) async {
    return await dio.get('/students/$userId/certificates');
  }

  /// Get eligible students for Sheikh/Supervisor/Institution to issue certificate
  Future<Response> getEligibleCertificateStudents({String? query}) async {
    return await dio.get('/certificates/students', queryParameters: {
      if (query != null && query.trim().isNotEmpty) 'q': query.trim(),
    });
  }

  /// Issue a verified certificate to a student (Sheikh / Supervisor / Institution)
  Future<Response> issueCertificate(Map<String, dynamic> data) async {
    return await dio.post('/certificates/issue', data: data);
  }

  /// Revoke / delete a certificate
  Future<Response> deleteCertificate(int certId) async {
    return await dio.delete('/certificates/$certId');
  }

  // ================= 10B. OFFICIAL STORE BILLING (Google Play & Apple IAP) =================

  Future<Response> getBillingProducts() async {
    return await dio.get('/billing/products');
  }

  Future<Response> getBillingStatus() async {
    return await dio.get('/billing/status');
  }

  Future<Response> verifyStorePurchase({
    required String platform,
    required String productId,
    required String purchaseToken,
    String transactionId = '',
    int? classId,
  }) async {
    return await dio.post('/billing/verify-purchase', data: {
      'platform': platform,
      'product_id': productId,
      'purchase_token': purchaseToken,
      'receipt_data': purchaseToken,
      if (transactionId.isNotEmpty) 'transaction_id': transactionId,
      if (classId != null) 'class_id': classId,
    });
  }

  // ================= 10C. SHEIKH EARNINGS & MULTI-CHANNEL LIVE STREAMING =================

  /// Read-only Sheikh earnings ledger & summary (settled by Admin; Store-compliant)
  Future<Response> getSheikhEarnings() async {
    return await dio.get('/sheikh/earnings');
  }

  /// List Sheikh's saved multi-platform RTMP live streaming channels
  Future<Response> getSheikhStreamChannels() async {
    return await dio.get('/sheikh/stream-channels');
  }

  /// Add a new external RTMP broadcast channel (YouTube / Facebook / TikTok / Twitch / X / Instagram / Custom)
  Future<Response> addSheikhStreamChannel({
    required String platform,
    required String label,
    String? rtmpUrl,
    String? streamKey,
    bool isEnabled = true,
  }) async {
    return await dio.post('/sheikh/stream-channels', data: {
      'platform': platform,
      'label': label,
      if (rtmpUrl != null && rtmpUrl.trim().isNotEmpty) 'rtmp_url': rtmpUrl.trim(),
      if (streamKey != null && streamKey.trim().isNotEmpty) 'stream_key': streamKey.trim(),
      'is_enabled': isEnabled,
    });
  }

  /// Update / toggle an existing Sheikh stream channel
  Future<Response> updateSheikhStreamChannel(
    int channelId, {
    String? platform,
    String? label,
    String? rtmpUrl,
    String? streamKey,
    bool? isEnabled,
  }) async {
    return await dio.put('/sheikh/stream-channels/$channelId', data: {
      if (platform != null) 'platform': platform,
      if (label != null) 'label': label,
      if (rtmpUrl != null) 'rtmp_url': rtmpUrl,
      if (streamKey != null) 'stream_key': streamKey,
      if (isEnabled != null) 'is_enabled': isEnabled,
    });
  }

  /// Delete a Sheikh stream channel
  Future<Response> deleteSheikhStreamChannel(int channelId) async {
    return await dio.delete('/sheikh/stream-channels/$channelId');
  }

  /// Notify Sheikh's followers & enrolled students when live broadcast starts in Etqan
  Future<Response> notifyClassLive(int classId) async {
    return await dio.post('/classes/$classId/notify-live');
  }

  // ================= 10. WALLET & PAYMENTS (Official API) =================

  /// Get user's wallet balance and transactions from /my-wallet
  Future<Response> getMyWallet({int page = 1, int perPage = 20}) async {
    return await dio.get('/my-wallet', queryParameters: {
      'page': page,
      'per_page': perPage,
    });
  }

  /// Add balance to wallet (recharge)
  Future<Response> addWalletBalance({
    required int userId,
    required double amount,
    String? description,
    String? referenceNo,
  }) async {
    return await dio.post('/users/$userId/wallet/add', data: {
      'amount': amount,
      'description': description ?? 'شحن رصيد المحفظة',
      if (referenceNo != null) 'reference_no': referenceNo,
    });
  }

  /// Deduct balance from wallet (booking / paid session)
  Future<Response> deductWalletBalance({
    required int userId,
    required double amount,
    String? description,
  }) async {
    return await dio.post('/users/$userId/wallet/deduct', data: {
      'amount': amount,
      'description': description ?? 'خصم حجز جلسة مدفوعة',
    });
  }

  /// Get configured payment gateway details from Admin Settings
  Future<Response> getPaymentConfig() async {
    return await dio.get('/wallet/payment-config');
  }

  /// Submit verified gateway or transfer recharge request
  Future<Response> submitRechargeRequest(Map<String, dynamic> data) async {
    return await dio.post('/wallet/recharge-request', data: data);
  }

  /// Verify Google Play / Apple In-App Purchase receipt for wallet top-up pack
  Future<Response> verifyIapPurchase({
    required String platform,
    required String productId,
    required String transactionId,
    String receiptData = '',
  }) async {
    return await dio.post('/wallet/iap-verify', data: {
      'platform': platform,
      'product_id': productId,
      'transaction_id': transactionId,
      if (receiptData.isNotEmpty) 'receipt_data': receiptData,
    });
  }

  /// Get user's profit withdrawal requests & withdrawable balance
  Future<Response> getMyWithdrawals() async {
    return await dio.get('/wallet/withdrawals');
  }

  /// Submit a payout withdrawal request (Sheikh / Supervisor / Institution)
  Future<Response> requestWithdrawal(Map<String, dynamic> data) async {
    return await dio.post('/wallet/withdraw-request', data: data);
  }

  // ================= 11. DIRECT 1-TO-1 & SUPPORT CHATS =================

  Future<Response> getDirectChatThreads() async {
    return await dio.get('/direct-chats');
  }

  Future<Response> getSupportChat() async {
    return await dio.get('/direct-chats/support');
  }

  Future<Response> getDirectChatMessages(int peerId) async {
    return await dio.get('/direct-chats/$peerId');
  }

  Future<Response> sendDirectChatMessage(int peerId, String message) async {
    return await dio.post('/direct-chats/$peerId', data: {'message': message});
  }

  // ================= 12. REAL OTP, PASSWORD RESET & SOCIAL AUTH =================

  Future<Response> sendOtp({
    required String target,
    String countryCode = '+966',
    String channel = 'sms',
    String purpose = 'login',
  }) async {
    return await dio.post('/auth/send-otp', data: {
      'target': target,
      'country_code': countryCode,
      'channel': channel,
      'purpose': purpose,
    });
  }

  Future<Response> verifyOtpLogin({
    required String target,
    required String otp,
    String countryCode = '+966',
  }) async {
    return await dio.post('/auth/verify-otp', data: {
      'target': target,
      'country_code': countryCode,
      'otp': otp,
    });
  }

  Future<Response> verifyResetOtp({
    required String target,
    required String otp,
    String countryCode = '+966',
  }) async {
    return await dio.post('/auth/forgot-password/verify-otp', data: {
      'target': target,
      'country_code': countryCode,
      'otp': otp,
    });
  }

  Future<Response> resetPasswordWithOtp({
    required String target,
    required String otp,
    required String password,
    String countryCode = '+966',
  }) async {
    return await dio.post('/auth/forgot-password/reset', data: {
      'target': target,
      'country_code': countryCode,
      'otp': otp,
      'password': password,
    });
  }

  Future<Response> socialLogin({
    required String provider,
    required String idToken,
  }) async {
    return await dio.post('/auth/social-login', data: {
      'provider': provider,
      'id_token': idToken,
    });
  }

  // ================= 13. PARENT CHILDREN CLOUD SYNC & STUDY PLANS =================

  Future<Response> getParentChildren() async {
    return await dio.get('/parent/children');
  }

  Future<Response> addParentChild({required String code, String? name}) async {
    return await dio.post('/parent/children', data: {
      'code': code,
      if (name != null && name.trim().isNotEmpty) 'name': name.trim(),
    });
  }

  Future<Response> removeParentChild(int studentUserId) async {
    return await dio.delete('/parent/children/$studentUserId');
  }

  Future<Response> getChildWeeklyReport(int studentUserId) async {
    return await dio.get('/parent/children/$studentUserId/weekly-report');
  }

  Future<Response> getMyStudyPlan() async {
    return await dio.get('/study-plans/my');
  }

  Future<Response> saveStudyPlan(Map<String, dynamic> data) async {
    return await dio.post('/study-plans', data: data);
  }

  Future<Response> logDailyWird(Map<String, dynamic> data) async {
    return await dio.post('/study-plans/log', data: data);
  }

  Future<Response> getStudentStudyPlan(int userId) async {
    return await dio.get('/students/$userId/study-plan');
  }

  // ================= 14. PUSH NOTIFICATIONS & FCM =================

  Future<Response> registerFcmToken(String fcmToken) async {
    return await dio.post('/fcm-token', data: {'fcm_token': fcmToken});
  }

  Future<Response> getAppNotifications() async {
    return await dio.get('/app-notifications');
  }

  Future<Response> markAppNotificationRead(int id) async {
    return await dio.post('/app-notifications/$id/read');
  }

  Future<Response> deleteAppNotification(int id) async {
    return await dio.delete('/app-notifications/$id');
  }

  // ================= 15. ZEGOCLOUD SERVER TOKEN =================

  /// Request a short-lived ZEGOCLOUD room token generated on the server
  Future<Response> getZegoToken({
    required String roomId,
    int durationSeconds = 7200,
  }) async {
    return await dio.get('/zego-token', queryParameters: {
      'room_id': roomId,
      'duration': durationSeconds,
    });
  }

  // ================= 16. STUDENT PLACEMENT & PARENT CHILD ACCOUNTS =================

  Future<Response> getStudentPlacementStatus() async {
    return await dio.get('/student/placement-status');
  }

  Future<Response> matchSheikhsForStudent({
    String? memorizedJuz,
    int? institutionId,
  }) async {
    return await dio.get('/student/match-sheikhs', queryParameters: {
      if (memorizedJuz != null && memorizedJuz.isNotEmpty) 'memorized_juz': memorizedJuz,
      if (institutionId != null) 'institution_id': institutionId,
    });
  }

  Future<Response> selectPrimarySheikh({
    String? memorizedJuz,
    String? learningGoal,
    String? preferredTime,
    int? institutionId,
    int? primarySheikhId,
  }) async {
    return await dio.post('/student/select-sheikh', data: {
      if (memorizedJuz != null) 'memorized_juz': memorizedJuz,
      if (learningGoal != null) 'learning_goal': learningGoal,
      if (preferredTime != null) 'preferred_time': preferredTime,
      if (institutionId != null) 'institution_id': institutionId,
      if (primarySheikhId != null) 'primary_sheikh_id': primarySheikhId,
    });
  }

  Future<Response> createChildByParent({
    required String name,
    required int age,
    required String gender,
    int? institutionId,
    String memorizedJuz = 'beginner',
    String learningGoal = 'memorize',
  }) async {
    return await dio.post('/parent/children/create', data: {
      'name': name,
      'age': age,
      'gender': gender,
      if (institutionId != null) 'institution_id': institutionId,
      'memorized_juz': memorizedJuz,
      'learning_goal': learningGoal,
    });
  }

  Future<Response> switchChildAccount(int studentUserId) async {
    return await dio.post('/parent/children/$studentUserId/switch-token');
  }

  // ================= 17. UGC MODERATION & REPORTING =================

  Future<Response> submitModerationReport({
    required String contentType,
    required String contentId,
    required String reason,
    String details = '',
    String? flaggedText,
    String sourceType = 'user_report',
    int? targetUserId,
    bool blocked = false,
  }) async {
    return await dio.post('/moderation/report', data: {
      'content_type': contentType,
      'content_id': contentId,
      'reason': reason,
      'source_type': sourceType,
      if (details.isNotEmpty) 'details': details,
      if (flaggedText != null && flaggedText.isNotEmpty) 'flagged_text': flaggedText,
      if (targetUserId != null) 'target_user_id': targetUserId,
      'blocked': blocked,
    });
  }

  /// Kick disruptive participant from a live room (Sheikh / Admin / Supervisor / Room Creator)
  Future<Response> kickRoomMember({
    required int classId,
    required int targetUserId,
  }) async {
    return await dio.post('/classes/$classId/kick-member', data: {
      'target_user_id': targetUserId,
    });
  }
}
