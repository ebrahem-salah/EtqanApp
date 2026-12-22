import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';
import '../../core/constants/app_colors.dart';
import '../../core/network/api_client.dart';
import '../../core/services/user_chapters_service.dart';
import '../../models/user_model.dart';
import '../../providers/auth_provider.dart';
import '../../providers/language_provider.dart';
import '../call/live_recitation_room.dart';
import '../sections/sections_hub_screen.dart';
import '../sections/01_library/library_hub_screen.dart';
import '../sections/02_nourania/nourania_hub_screen.dart';
import '../sections/03_quran/quran_hub_screen.dart';
import '../sections/04_ihdaa_thawab/ihdaa_thawab_screen.dart';
import '../sections/05_sunnah/sunnah_hub_screen.dart';
import '../sections/06_courses/courses_hub_screen.dart';
import '../sections/07_other_sciences/other_sciences_screen.dart';
import '../sections/08_fatwas/fatwas_hub_screen.dart';
import '../sections/09_ruqyah/ruqyah_hub_screen.dart';
import '../sections/10_competitions/competitions_expanded_screen.dart';
import '../sections/11_certificates/certificates_hub_screen.dart';
import '../sections/12_radios/radios_expanded_screen.dart';
import '../sections/13_muslim_child/muslim_child_screen.dart';
import '../sections/14_muslim_woman/muslim_woman_screen.dart';
import '../sections/15_imams/imams_hub_screen.dart';
import '../sections/16_volunteers/volunteers_expanded_screen.dart';
import '../my_chapters/my_chapters_screen.dart';
import '../chat/direct_chats_list_screen.dart';
import '../quran_tools/khatmah_azkar_screen.dart';
import '../student/student_placement_screen.dart';
import 'add_chapter_screen.dart';
import 'section_circles_screen.dart';
import 'review_parts_screen.dart';
import '../../core/constants/category_mapping.dart';
import '../../core/utils/age_stage_helper.dart';
import '../../core/utils/app_feedback.dart';

class ChaptersScreen extends StatefulWidget {
  final int refreshTick;
  const ChaptersScreen({super.key, this.refreshTick = 0});

  @override
  State<ChaptersScreen> createState() => _ChaptersScreenState();
}

class _ChaptersScreenState extends State<ChaptersScreen> {
  int _selectedCategoryIndex = 0;
  int? _openedCategoryIndex;
  String _searchQuery = '';
  final TextEditingController _searchController = TextEditingController();
  final ApiClient _apiClient = ApiClient();
  Map<String, dynamic>? _primarySheikh;
  bool _placementLoaded = false;
  bool _placementPrompted = false;
  int _unreadChatsCount = 0;
  final List<Map<String, dynamic>> _liveClasses = [];

  // الأقسام الافتراضية (تُحدّث وتُرتّب تلقائياً من السيرفر حسب الداش بورد)
  static final List<Map<String, dynamic>> _defaultSectionsConfig = [
    {
      'title': 'المكتبة الإلكترونية',
      'icon': '📚',
      'subs': [
        {'title': 'قسم المصاحف', 'icon': '📖', 'desc': 'تصفح المصاحف المعتمدة والتلاوات المرتلة'},
        {'title': 'كتب التفسير', 'icon': '📜', 'desc': 'تفسير ابن كثير، الطبري، والسعدي'},
        {'title': 'كتب الحديث', 'icon': '🕌', 'desc': 'صحيح البخاري، مسلم، والسنن الأربعة'},
        {'title': 'أحكام التجويد', 'icon': '🎙️', 'desc': 'متون الجزرية، تحفة الأطفال والشروح'},
        {'title': 'علوم أخرى', 'icon': '✨', 'desc': 'أصول الفقه، السيرة، والتزكية الإسلامية'},
      ],
      'hubBuilder': (BuildContext ctx) => const LibraryHubScreen(),
    },
    {
      'title': 'تعليم الحروف والقاعدة النورانية',
      'icon': '🔤',
      'subs': [
        {'title': 'المستوى الأول: الحروف المفردة', 'icon': '1️⃣', 'desc': 'مخارج الحروف وصورها المفردة ونطقها'},
        {'title': 'المستوى الثاني: الحروف المركبة', 'icon': '2️⃣', 'desc': 'تركيب الحروف والمدود الطبيعية والحركات'},
        {'title': 'المستوى الثالث: أحكام التجويد', 'icon': '3️⃣', 'desc': 'الغنن، القلقلة، والإتقان العملي للتلاوة'},
        {'title': 'لوحة الحروف التفاعلية (28 حرفاً)', 'icon': '🔊', 'desc': 'استماع ونطق صحيح مباشر لكل حرف'},
      ],
      'hubBuilder': (BuildContext ctx) => const NouraniaHubScreen(),
    },
    {
      'title': 'القرآن الكريم',
      'icon': '📖',
      'subs': [
        {'title': 'الحفظ (الصغار)', 'icon': '👦', 'desc': 'تحفيظ متدرج للناشئة والأشبال مع المتابعة'},
        {'title': 'الحفظ (الكبار)', 'icon': '👨', 'desc': 'مسارات الحفظ المتقن والخطط المرنة للكبار'},
        {'title': 'المراجعة (ثلاثون جزء)', 'icon': '🔁', 'desc': 'تثبيت الـ 30 جزءاً بدخول وتشغيل فوري بضغطة واحدة'},
        {'title': 'المراجعة (فمي بشوق)', 'icon': '🌟', 'desc': '7 أحزاب: من الفاتحة إلى الناس بتحزيب الصحابة وتشغيل فوري'},
        {'title': 'التجويد ومخارج الحروف', 'icon': '🎙️', 'desc': 'ضبط الأحكام والتطبيق العملي الدقيق'},
        {'title': 'المدارسة والتدبر', 'icon': '💡', 'desc': 'مدارسة آيات الكتاب وفهم مقاصدها'},
        {'title': 'المقرأة الجماعية', 'icon': '👥', 'desc': 'تصحيح جماعي مباشر مع كبار الشيوخ'},
        {'title': 'علوم القرآن', 'icon': '📜', 'desc': 'الناسخ والمنسوخ وأسباب النزول والمكي والمدني'},
        {'title': 'القراءات العشر', 'icon': '✨', 'desc': 'القراءات الصغرى والكبرى ورواياتها'},
        {'title': 'المقامات الصوتية', 'icon': '🎵', 'desc': 'تحسين الصوت وتوظيف المقامات للخشوع'},
        {'title': 'التفسير القرآني', 'icon': '📚', 'desc': 'بيان معاني الآيات وغريب القرآن الكريم'},
        {'title': 'القراءة بالإسناد المتصل', 'icon': '🎖️', 'desc': 'ختمات الإجازة بالسند المتصل إلى النبي ﷺ'},
      ],
      'hubBuilder': (BuildContext ctx) => const QuranHubScreen(),
    },
    {
      'title': 'مقرأة إهداء الثواب',
      'icon': '🤲',
      'subs': [
        {'title': 'ختمة إهداء الوالدين', 'icon': '🤍', 'desc': 'حلقات إهداء ثواب التلاوة للوالدين براً ووفاءً'},
        {'title': 'ختمة إهداء المتوفين', 'icon': '🕊️', 'desc': 'جلسات ختم القرآن وإهداء أجرها لأموات المسلمين'},
        {'title': 'ختمة إهداء عامة', 'icon': '🌸', 'desc': 'قراءات تطوعية محتسبة الأجر عن الأمة'},
        {'title': 'إهداء المرضى وتفريج الكرب', 'icon': '🌿', 'desc': 'تلاوات استشفاء ودعاء بالشفاء العاجل'},
      ],
      'hubBuilder': (BuildContext ctx) => const IhdaaThawabScreen(),
    },
    {
      'title': 'السنة النبوية',
      'icon': '📜',
      'subs': [
        {'title': 'الحفظ (الصغار)', 'icon': '👦', 'desc': 'الأربعون النووية وقصار الأحاديث الشريفة'},
        {'title': 'الحفظ (الكبار)', 'icon': '👨', 'desc': 'رياض الصالحين وعمدة الأحكام والسنن'},
        {'title': 'علوم الحديث ومصطلحه', 'icon': '🔍', 'desc': 'دراسة السند والمتن والجرح والتعديل'},
        {'title': 'شروح الأحاديث النبوية', 'icon': '💡', 'desc': 'فتح الباري وشرح النووي على مسلم'},
        {'title': 'الإقراء لكتب السنة المعتمدة', 'icon': '📖', 'desc': 'مجالس السماع والإقراء لكتب الصحاح'},
        {'title': 'القراءة بالإسناد المتصل', 'icon': '🎖️', 'desc': 'مجالس الإسناد المتصل برواية الحديث الشريف'},
      ],
      'hubBuilder': (BuildContext ctx) => const SunnahHubScreen(),
    },
    {
      'title': 'الدورات العلمية',
      'icon': '🎓',
      'subs': [
        {'title': 'الدورات العلمية العامة', 'icon': '🌐', 'desc': 'محاضرات مفتوحة في العقيدة، التفسير، والفقه'},
        {'title': 'الدورات العلمية الخاصة', 'icon': '🔒', 'desc': 'دبلومات تأهيلية مكثفة واختبارات معتمدة'},
      ],
      'hubBuilder': (BuildContext ctx) => const CoursesHubScreen(),
    },
    {
      'title': 'علوم أخرى',
      'icon': '✨',
      'subs': [
        {'title': 'الفقه الإسلامي الميسر', 'icon': '⚖️', 'desc': 'فقه العبادات والمعاملات وفق المذاهب المعتبرة'},
        {'title': 'السيرة النبوية والتاريخ', 'icon': '🌙', 'desc': 'أيام النبوة والمغازي والدروس والعبر'},
        {'title': 'العقيدة الإسلامية الصافية', 'icon': '🛡️', 'desc': 'شروح العقيدة الواسطية وأصول الإيمان'},
        {'title': 'الرقائق والتزكية الإيمانية', 'icon': '💧', 'desc': 'أعمال القلوب، الخشوع، وتهذيب النفس'},
      ],
      'hubBuilder': (BuildContext ctx) => const OtherSciencesScreen(),
    },
    {
      'title': 'الفتاوى',
      'icon': '⚖️',
      'subs': [
        {'title': 'فتاوى دار الإفتاء الإلكترونية', 'icon': '🏛️', 'desc': 'فتاوى رسمية وموثقة في النوازل المعاصرة'},
        {'title': 'جلسات الفتاوى المباشرة', 'icon': '🎙️', 'desc': 'طرح الأسئلة وتلقي الإجابة فورياً من المفتين'},
        {'title': 'الفتاوى المؤرشفة والبحث', 'icon': '🗂️', 'desc': 'مكتبة فتاوى مصنفة حسب الأبواب الفقهية'},
      ],
      'hubBuilder': (BuildContext ctx) => const FatwasHubScreen(),
    },
    {
      'title': 'الرقية الشرعية',
      'icon': '🛡️',
      'subs': [
        {'title': 'جلسات رقية شرعية مباشرة', 'icon': '🔴', 'desc': 'بث حي لجلسات الرقية مع كبار الرقاة الثقات'},
        {'title': 'الراقي د. محمد كمال بو حسين', 'icon': '👨‍⚕️', 'desc': 'حلقات متخصصة وبرامج علاجية بالقرآن والسنة'},
        {'title': 'الراقي د. أحمد عبد المنعم', 'icon': '👨‍⚕️', 'desc': 'إرشادات الرقية والتحصينات النبوية المعتمدة'},
        {'title': 'أذكار الصباح والمساء والتحصين', 'icon': '🤲', 'desc': 'تحصينات يومية صوتية وتوجيهات شرعية'},
      ],
      'hubBuilder': (BuildContext ctx) => const RuqyahHubScreen(),
    },
    {
      'title': 'المسابقات الدينية',
      'icon': '🏆',
      'subs': [
        {'title': 'مسابقات القرآن الكريم أونلاين', 'icon': '💻', 'desc': 'اختبارات إلكترونية تفاعلية بجوائز فورية'},
        {'title': 'مسابقات القرآن الكريم أوفلاين', 'icon': '🕌', 'desc': 'مسابقات حضورية ومحافل سنوية معتمدة'},
        {'title': 'مسابقات السنة النبوية أونلاين', 'icon': '📜', 'desc': 'اختبارات حفظ المتون وشروح الأحاديث'},
        {'title': 'مسابقات السنة النبوية أوفلاين', 'icon': '🏅', 'desc': 'أولمبياد الحديث الشريف الحضوري'},
      ],
      'hubBuilder': (BuildContext ctx) => const CompetitionsExpandedScreen(),
    },
    {
      'title': 'الشهادات والإجازات',
      'icon': '🎖️',
      'subs': [
        {'title': 'إجازات القرآن الكريم المعتمدة', 'icon': '📜', 'desc': 'إسناد متصل مصدق وموثق لكافة القراءات'},
        {'title': 'شهادات الدورات العلمية', 'icon': '🎓', 'desc': 'شهادات اجتياز الدبلومات والمقررات'},
        {'title': 'إجازات السنة النبوية والأسانيد', 'icon': '✒️', 'desc': 'أسانيد سماع وإقراء الصحاح والسنن'},
      ],
      'hubBuilder': (BuildContext ctx) => const CertificatesHubScreen(),
    },
    {
      'title': 'الإذاعات الإسلامية',
      'icon': '📻',
      'subs': [
        {'title': 'إذاعة القرآن الكريم من القاهرة', 'icon': '🇪🇬', 'desc': 'تلاوات نادرة وبرامج التفسير والحديث'},
        {'title': 'إذاعة القرآن الكريم من مكة', 'icon': '🇸🇦', 'desc': 'صلوات وتلاوات الحرمين الشريفين مباشرة'},
        {'title': 'إذاعة القرآن الكريم من الرياض', 'icon': '🇸🇦', 'desc': 'قراءات خاشعة وبرامج تفاسير مستمرة'},
        {'title': 'إذاعات مشاهير القراء (المنشاوي، عبد الباسط، الحصري)', 'icon': '🎙️', 'desc': 'تلاوات متصلة للمصاحف المرتلة والمجودة'},
      ],
      'hubBuilder': (BuildContext ctx) => const RadiosExpandedScreen(),
    },
    {
      'title': 'الطفل المسلم',
      'icon': '👶',
      'subs': [
        {'title': 'قصص الأنبياء للصغار', 'icon': '📖', 'desc': 'قصص تفاعلية مشوقة بأسلوب تربوي مبسط'},
        {'title': 'آداب وأخلاق الطفل المسلم', 'icon': '🌱', 'desc': 'البر، الصدق، الأمانة، وآداب الطعام والمسجد'},
        {'title': 'أحاديث وأذكار الطفل اليومية', 'icon': '⭐', 'desc': 'حفظ الأذكار اليومية بالأناشيد الهادفة'},
      ],
      'hubBuilder': (BuildContext ctx) => const MuslimChildScreen(),
    },
    {
      'title': 'المرأة المسلمة',
      'icon': '🧕',
      'subs': [
        {'title': 'أحكام فقهية خاصة بالمرأة', 'icon': '⚖️', 'desc': 'أحكام الطهارة، الصلاة، الحج، والأسرة وتربية الأبناء'},
        {'title': 'آداب وسير أمهات المؤمنين', 'icon': '🌸', 'desc': 'خديجة، عائشة، والصحابيات القدوة الصالحة'},
        {'title': 'أعمال وبركات البيت المسلم', 'icon': '🏡', 'desc': 'تربية الأبناء، التكافل، والبركة في الرزق'},
      ],
      'hubBuilder': (BuildContext ctx) => const MuslimWomanScreen(),
    },
    {
      'title': 'الأئمة والمؤذنون',
      'icon': '🕌',
      'subs': [
        {'title': 'إمام يبحث عن عمل في الإمامة', 'icon': '📖', 'desc': 'استعراض سير القراء والأئمة للتعيين بالمساجد'},
        {'title': 'مؤذن يبحث عن عمل في الأذان', 'icon': '📢', 'desc': 'ملفات المؤذنين بأصواتهم الندية وتزكياتهم'},
        {'title': 'وظائف وإعلانات المساجد', 'icon': '🏛️', 'desc': 'مساجد ومراكز تطلب أئمة ومؤذنين بالرعاية'},
      ],
      'hubBuilder': (BuildContext ctx) => const ImamsHubScreen(),
    },
    {
      'title': 'المتطوعون في المنصة',
      'icon': '🤝',
      'subs': [
        {'title': 'متطوع في مجال الدعوة والإقراء', 'icon': '🕊️', 'desc': 'تقديم حصص تسميع وتدريس لوجه الله واحتساب الأجر'},
        {'title': 'متطوع في المجال الفني والتقني', 'icon': '💻', 'desc': 'المساهمة في البرمجة، التصميم، والإنتاج التقني'},
        {'title': 'بوابة تسجيل متطوع جديد', 'icon': '📝', 'desc': 'الانضمام لكوادر التطوع الرسمية بمنصة إتقان'},
      ],
      'hubBuilder': (BuildContext ctx) => const VolunteersExpandedScreen(),
    },
  ];

  late List<Map<String, dynamic>> _sectionsConfig = List<Map<String, dynamic>>.from(_defaultSectionsConfig);
  bool _isListView = false;

  Future<void> _loadViewMode() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final saved = prefs.getBool('etqan_categories_list_view');
      if (saved != null && mounted) {
        setState(() => _isListView = saved);
      }
    } catch (_) {}
  }

  Future<void> _setViewMode(bool listView) async {
    setState(() => _isListView = listView);
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setBool('etqan_categories_list_view', listView);
    } catch (_) {}
  }

  @override
  void initState() {
    super.initState();
    _loadViewMode();
    _loadServerCategories();
    _loadLiveClasses();
    _loadPlacementStatus();
    _loadUnreadChatsCount();
    UserChaptersService.instance.init();
    UserChaptersService.instance.changeNotifier.addListener(_onChaptersChanged);
  }

  Future<void> _loadPlacementStatus() async {
    final authUser = Provider.of<AuthProvider>(context, listen: false).currentUser;
    final bool isStudentOrParent =
        authUser != null && (authUser.role == UserRole.student || authUser.role == UserRole.parent);
    if (!isStudentOrParent) {
      if (mounted) {
        setState(() {
          _primarySheikh = null;
          _placementLoaded = false;
        });
      }
      return;
    }
    try {
      final res = await _apiClient.getStudentPlacementStatus();
      if (res.statusCode == 200 && res.data?['data'] is Map && mounted) {
        final d = res.data['data'] as Map;
        setState(() {
          _primarySheikh = d['primary_sheikh'] is Map
              ? Map<String, dynamic>.from(d['primary_sheikh'] as Map)
              : null;
          _placementLoaded = true;
        });
        if (_primarySheikh == null && !_placementPrompted) {
          _placementPrompted = true;
          WidgetsBinding.instance.addPostFrameCallback((_) async {
            if (!mounted) return;
            final updated = await Navigator.of(context).push<bool>(
              MaterialPageRoute(builder: (_) => const StudentPlacementScreen()),
            );
            if (updated == true && mounted) {
              _loadPlacementStatus();
              _loadLiveClasses();
            }
          });
        }
      }
    } catch (_) {
      if (mounted) setState(() => _placementLoaded = true);
    }
  }

  Future<void> _loadUnreadChatsCount() async {
    final auth = Provider.of<AuthProvider>(context, listen: false);
    if (!auth.isAuthenticated) return;
    try {
      final res = await _apiClient.getDirectChatThreads();
      if (res.statusCode == 200 && res.data?['data'] is List && mounted) {
        int total = 0;
        for (final t in (res.data['data'] as List)) {
          if (t is Map) {
            total += int.tryParse('${t['unread_count'] ?? 0}') ?? 0;
          }
        }
        setState(() => _unreadChatsCount = total);
      }
    } catch (_) {}
  }

  @override
  void didUpdateWidget(covariant ChaptersScreen oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.refreshTick != oldWidget.refreshTick) {
      _loadServerCategories();
      _loadLiveClasses();
    }
  }

  Future<void> _loadServerCategories() async {
    try {
      final res = await _apiClient.getCategories();
      if (res.statusCode == 200 && res.data != null && res.data['data'] is List) {
        final List rawList = res.data['data'];
        if (rawList.isEmpty) return;

        final String? prevTitle = _selectedCategoryIndex < _sectionsConfig.length
            ? _sectionsConfig[_selectedCategoryIndex]['title']?.toString()
            : null;

        final List<Map<String, dynamic>> built = [];
        final Set<String> seenTitles = {};

        for (final raw in rawList) {
          if (raw is! Map) continue;
          final title = (raw['name_ar'] ?? raw['name'] ?? '').toString().trim();
          if (title.isEmpty) continue;
          seenTitles.add(title);

          // Match default section to preserve icon and specialized hubBuilder
          Map<String, dynamic>? matchedDefault;
          for (final d in _defaultSectionsConfig) {
            if (d['title'] == title ||
                title.contains(d['title'].toString()) ||
                d['title'].toString().contains(title)) {
              matchedDefault = d;
              break;
            }
          }

          final List rawSubs = raw['subcategories'] is List ? raw['subcategories'] : [];
          final List defaultSubs = (matchedDefault?['subs'] as List?) ?? [];
          final List<Map<String, dynamic>> subs = [];

          for (final subRaw in rawSubs) {
            if (subRaw is! Map) continue;
            final subTitle = (subRaw['name_ar'] ?? subRaw['name'] ?? '').toString().trim();
            if (subTitle.isEmpty) continue;

            Map<String, dynamic>? matchedSub;
            for (final ds in defaultSubs) {
              if (ds['title'] == subTitle ||
                  subTitle.contains(ds['title'].toString()) ||
                  ds['title'].toString().contains(subTitle)) {
                matchedSub = Map<String, dynamic>.from(ds as Map);
                break;
              }
            }
            subs.add({
              'id': subRaw['id'],
              'title': subTitle,
              'icon': matchedSub?['icon'] ?? '📖',
              'desc': matchedSub?['desc'] ?? 'حلقات ومجالس $subTitle',
            });
          }

          if (subs.isEmpty && defaultSubs.isNotEmpty) {
            subs.addAll(defaultSubs.map((e) => Map<String, dynamic>.from(e as Map)));
          } else if (subs.isEmpty) {
            subs.add({'title': 'عام', 'icon': '📖', 'desc': 'حلقات القسم المباشرة'});
          }

          built.add({
            'id': raw['id'],
            'title': title,
            'icon': matchedDefault?['icon'] ?? '📚',
            'subs': subs,
            if (matchedDefault?['hubBuilder'] != null) 'hubBuilder': matchedDefault!['hubBuilder'],
          });
        }

        // Keep local tool hubs that aren't in the server categories table
        for (final d in _defaultSectionsConfig) {
          final dt = d['title'].toString();
          if (!seenTitles.contains(dt) && d['hubBuilder'] != null) {
            const toolNames = {
              'المكتبة الإلكترونية',
              'المسابقات الدينية',
              'الشهادات والإجازات',
              'الإذاعات الإسلامية',
              'الأئمة والمؤذنون',
              'المتطوعون في المنصة',
            };
            if (toolNames.contains(dt)) {
              built.add(d);
            }
          }
        }

        if (built.isNotEmpty && mounted) {
          setState(() {
            _sectionsConfig = built;
            if (prevTitle != null) {
              final idx = _sectionsConfig.indexWhere((s) => s['title'] == prevTitle);
              _selectedCategoryIndex = idx >= 0 ? idx : 0;
            } else {
              _selectedCategoryIndex = 0;
            }
          });
        }
      }
    } catch (_) {}
  }

  @override
  void dispose() {
    _searchController.dispose();
    UserChaptersService.instance.changeNotifier.removeListener(_onChaptersChanged);
    super.dispose();
  }

  void _onChaptersChanged() {
    if (mounted) setState(() {});
  }

  Future<void> _loadLiveClasses() async {
    try {
      final resClass = await _apiClient.getClasses();
      if (resClass.statusCode == 200 && resClass.data != null) {
        final List items = resClass.data['data'] ?? [];
        if (items.isNotEmpty && mounted) {
          setState(() {
            _liveClasses.clear();
            _liveClasses.addAll(items.map((i) => Map<String, dynamic>.from(i)));
          });
        }
      }
    } catch (e) {
      if (mounted) {
        AppFeedback.showError(context, 'جلب الحلقات من السيرفر', e);
      }
    }
  }

  void _openRoom(String roomTitle) {
    Navigator.of(context).push(
      MaterialPageRoute(
        builder: (_) => LiveRecitationRoom(
          roomId: 'room_${DateTime.now().millisecondsSinceEpoch % 10000}',
          circleTitle: roomTitle,
          isSheikh: false,
        ),
      ),
    );
  }

  /// فتح شاشة القسم الفرعي (شاشة حلقات القسم الفرعي الحقيقية أو شاشة الأداة المتخصصة)
  void _openSubSectionHub(Map<String, dynamic> section, String subTitle) {
    final sectionTitle = section['title'] as String;
    final toolSections = {
      'المكتبة الإلكترونية',
      'المسابقات الدينية',
      'الشهادات والإجازات',
      'الإذاعات الإسلامية',
      'الأئمة والمؤذنون',
      'المتطوعون في المنصة',
    };

    if (toolSections.contains(sectionTitle) ||
        subTitle.contains('لوحة الحروف التفاعلية')) {
      final hubBuilder = section['hubBuilder'];
      if (hubBuilder != null) {
        Navigator.of(context).push(
          MaterialPageRoute(builder: hubBuilder),
        );
        return;
      }
    }

    if (subTitle.contains('فمي بشوق')) {
      Navigator.of(context)
          .push(
            MaterialPageRoute(
              builder: (_) => const ReviewPartsScreen(mode: ReviewDivisionMode.famiBishawq),
            ),
          )
          .then((_) => _loadLiveClasses());
      return;
    }

    if (subTitle == 'المراجعة' ||
        subTitle.contains('ثلاثون جزء') ||
        subTitle.contains('30 جزء')) {
      Navigator.of(context)
          .push(
            MaterialPageRoute(
              builder: (_) => const ReviewPartsScreen(mode: ReviewDivisionMode.thirtyJuz),
            ),
          )
          .then((_) => _loadLiveClasses());
      return;
    }

    Navigator.of(context)
        .push(
          MaterialPageRoute(
            builder: (_) => SectionCirclesScreen(
              mainSection: sectionTitle,
              subSection: subTitle,
            ),
          ),
        )
        .then((_) => _loadLiveClasses());
  }

  @override
  Widget build(BuildContext context) {
    const primaryGreen = Color(0xFF08623C);
    const warmPaper = Color(0xFFFBFAF5);
    const mintBg = Color(0xFFE9F4ED);
    const inkColor = Color(0xFF182921);
    const mutedColor = Color(0xFF53665C);
    const lineBorder = Color(0xFFCCD9D0);

    final currentUser = Provider.of<AuthProvider>(context).currentUser;
    final bool isChild = currentUser?.isChild == true;
    const childAllowedTitles = {
      'القرآن الكريم',
      'الطفل المسلم',
      'تعليم الحروف والقاعدة النورانية',
      'المسابقات',
      'السنة النبوية',
      'المكتبة الإلكترونية',
    };

    final filtered = _sectionsConfig.asMap().entries.where((entry) {
      final titleRaw = (entry.value['title'] ?? '').toString();
      if (isChild && !childAllowedTitles.any((allowed) => titleRaw.contains(allowed))) {
        return false;
      }
      if (_searchQuery.trim().isEmpty) return true;
      final q = _searchQuery.trim().toLowerCase();
      final title = titleRaw.toLowerCase();
      final subs = (entry.value['subs'] as List?) ?? [];
      final subMatch = subs.any((s) => (s['title'] ?? '').toString().toLowerCase().contains(q));
      return title.contains(q) || subMatch;
    }).toList();

    final openedSection = (_openedCategoryIndex != null && _openedCategoryIndex! < _sectionsConfig.length)
        ? _sectionsConfig[_openedCategoryIndex!]
        : null;

    final lang = Provider.of<LanguageProvider>(context);
    return Directionality(
      textDirection: lang.isArabic ? TextDirection.rtl : TextDirection.ltr,
      child: Scaffold(
        backgroundColor: warmPaper,
        appBar: AppBar(
          backgroundColor: warmPaper,
          elevation: 0,
          scrolledUnderElevation: 0.5,
          title: Text(
            openedSection != null ? openedSection['title'].toString() : lang.tr('الأقسام والحلقات', 'Sections & Circles'),
            style: const TextStyle(
              color: inkColor,
              fontWeight: FontWeight.bold,
              fontSize: 19,
              fontFamily: 'Dubai',
            ),
          ),
          centerTitle: false,
          leading: openedSection != null
              ? IconButton(
                  icon: const Icon(Icons.arrow_back_ios_new_rounded, color: primaryGreen),
                  onPressed: () => setState(() => _openedCategoryIndex = null),
                )
              : null,
          actions: [
            if (openedSection != null)
              TextButton(
                onPressed: () => setState(() => _openedCategoryIndex = null),
                child: Text(
                  lang.tr('كل الأقسام', 'All Sections'),
                  style: const TextStyle(fontFamily: 'Dubai', color: primaryGreen, fontWeight: FontWeight.bold, fontSize: 13),
                ),
              )
            else if (!isChild &&
                currentUser?.role != UserRole.student &&
                currentUser?.isPendingApproval != true)
              Padding(
                padding: const EdgeInsets.only(left: 12.0),
                child: TextButton.icon(
                  style: TextButton.styleFrom(
                    foregroundColor: primaryGreen,
                    backgroundColor: mintBg,
                    shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
                    padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
                  ),
                  onPressed: () {
                    Navigator.of(context).push(
                      MaterialPageRoute(builder: (_) => const AddChapterScreen()),
                    ).then((_) => _loadLiveClasses());
                  },
                  icon: const Icon(Icons.add_circle_outline_rounded, size: 17),
                  label: Text(
                    lang.tr('إنشاء حلقة', 'New Circle'),
                    style: const TextStyle(fontFamily: 'Dubai', fontSize: 12.5, fontWeight: FontWeight.bold),
                  ),
                ),
              ),
          ],
        ),
        body: openedSection != null
            ? _buildSectionDetails(openedSection)
            : RefreshIndicator(
                color: primaryGreen,
                onRefresh: () async {
                  await _loadServerCategories();
                  await _loadLiveClasses();
                },
                child: ListView(
                  padding: const EdgeInsets.fromLTRB(16, 6, 16, 28),
                  children: [
                    // 0. بطاقة الشيخ الأساسي / تحديد المستوى (للطالب وولي الأمر فقط)
                    if (_placementLoaded &&
                        (Provider.of<AuthProvider>(context).currentUser?.role == UserRole.student ||
                            Provider.of<AuthProvider>(context).currentUser?.role == UserRole.parent))
                      Container(
                        margin: const EdgeInsets.only(bottom: 14),
                        padding: const EdgeInsets.all(14),
                        decoration: BoxDecoration(
                          color: _primarySheikh != null ? mintBg : Colors.white,
                          borderRadius: BorderRadius.circular(16),
                          border: Border.all(
                            color: _primarySheikh != null ? primaryGreen : const Color(0xFFD6E4DA),
                          ),
                        ),
                        child: Row(
                          children: [
                            Container(
                              width: 42,
                              height: 42,
                              decoration: BoxDecoration(
                                color: _primarySheikh != null ? primaryGreen : mintBg,
                                borderRadius: BorderRadius.circular(12),
                              ),
                              child: Icon(
                                _primarySheikh != null ? Icons.verified_user_rounded : Icons.quiz_outlined,
                                color: _primarySheikh != null ? Colors.white : primaryGreen,
                              ),
                            ),
                            const SizedBox(width: 12),
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text(
                                    _primarySheikh != null
                                        ? '${lang.tr('شيخك الأساسي:', 'Primary Sheikh:')} ${_primarySheikh!['name']}'
                                        : lang.tr('حدد مستواك واختر شيخك الأساسي', 'Set your level & choose your sheikh'),
                                    style: const TextStyle(
                                      fontFamily: 'Dubai',
                                      fontSize: 13.5,
                                      fontWeight: FontWeight.bold,
                                      color: inkColor,
                                    ),
                                  ),
                                  Text(
                                    _primarySheikh != null
                                        ? '${_primarySheikh!['institution_name'] ?? lang.tr('مؤسسة إتقان الرئيسية', 'Etqan Main Institution')} • ${_primarySheikh!['specialization'] ?? ''}'
                                        : lang.tr('أجب عن 3 أسئلة سريعة لنرشح لك الشيخ الأنسب لحفظك', 'Answer 3 quick questions to match your sheikh'),
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                    style: const TextStyle(
                                      fontFamily: 'Dubai',
                                      fontSize: 11.5,
                                      color: mutedColor,
                                    ),
                                  ),
                                ],
                              ),
                            ),
                            const SizedBox(width: 8),
                            ElevatedButton(
                              style: ElevatedButton.styleFrom(
                                backgroundColor: primaryGreen,
                                padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
                                minimumSize: Size.zero,
                                shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
                              ),
                              onPressed: () async {
                                final updated = await Navigator.of(context).push<bool>(
                                  MaterialPageRoute(builder: (_) => const StudentPlacementScreen()),
                                );
                                if (updated == true) _loadPlacementStatus();
                              },
                              child: Text(
                                _primarySheikh != null ? lang.tr('تغيير', 'Change') : lang.tr('ابدأ الآن', 'Start'),
                                style: const TextStyle(
                                  fontFamily: 'Dubai',
                                  color: Colors.white,
                                  fontSize: 12,
                                  fontWeight: FontWeight.bold,
                                ),
                              ),
                            ),
                          ],
                        ),
                      ),

                    // 0.5 وصول مباشر لحلقات المراجعة للجميع (30 جزء & فمي بشوق)
                    Row(
                      children: [
                        Expanded(
                          child: InkWell(
                            borderRadius: BorderRadius.circular(14),
                            onTap: () => Navigator.of(context).push(
                              MaterialPageRoute(
                                builder: (_) => const ReviewPartsScreen(mode: ReviewDivisionMode.thirtyJuz),
                              ),
                            ).then((_) => _loadLiveClasses()),
                            child: Container(
                              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 11),
                              decoration: BoxDecoration(
                                color: mintBg,
                                borderRadius: BorderRadius.circular(14),
                                border: Border.all(color: primaryGreen.withOpacity(0.35)),
                              ),
                              child: Row(
                                children: [
                                  const Icon(Icons.menu_book_rounded, color: primaryGreen, size: 20),
                                  const SizedBox(width: 8),
                                  Expanded(
                                    child: Column(
                                      crossAxisAlignment: CrossAxisAlignment.start,
                                      children: [
                                        Text(lang.tr('مراجعة 30 جزء', '30 Juz Review'), style: const TextStyle(fontFamily: 'Dubai', fontWeight: FontWeight.bold, fontSize: 13, color: inkColor)),
                                        Text(lang.tr('حلقة فورية مجانية', 'Free instant circle'), style: const TextStyle(fontFamily: 'Dubai', fontSize: 10.5, color: mutedColor)),
                                      ],
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          ),
                        ),
                        const SizedBox(width: 10),
                        Expanded(
                          child: InkWell(
                            borderRadius: BorderRadius.circular(14),
                            onTap: () => Navigator.of(context).push(
                              MaterialPageRoute(
                                builder: (_) => const ReviewPartsScreen(mode: ReviewDivisionMode.famiBishawq),
                              ),
                            ).then((_) => _loadLiveClasses()),
                            child: Container(
                              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 11),
                              decoration: BoxDecoration(
                                color: mintBg,
                                borderRadius: BorderRadius.circular(14),
                                border: Border.all(color: primaryGreen.withOpacity(0.35)),
                              ),
                              child: Row(
                                children: [
                                  const Icon(Icons.menu_book_rounded, color: primaryGreen, size: 20),
                                  const SizedBox(width: 8),
                                  Expanded(
                                    child: Column(
                                      crossAxisAlignment: CrossAxisAlignment.start,
                                      children: [
                                        Text(lang.tr('فمي بشوق (7 أجزاء)', 'Fami Bishawq (7)'), style: const TextStyle(fontFamily: 'Dubai', fontWeight: FontWeight.bold, fontSize: 13, color: inkColor)),
                                        Text(lang.tr('تحزيب أسبوعي مجاني', 'Free 7-day plan'), style: const TextStyle(fontFamily: 'Dubai', fontSize: 10.5, color: mutedColor)),
                                      ],
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 14),

                    // 1. وصول سريع (حلقاتي | الشيوخ | الأذان والقبلة)
                    Text(
                      lang.tr('وصول سريع', 'Quick Access'),
                      style: const TextStyle(
                        fontFamily: 'Dubai',
                        fontSize: 14.5,
                        fontWeight: FontWeight.bold,
                        color: inkColor,
                      ),
                    ),
                    const SizedBox(height: 8),
                    Row(
                      children: [
                        _buildQuickCard(
                          title: lang.tr('حلقاتي', 'My Circles'),
                          icon: Icons.play_circle_outline_rounded,
                          onTap: () => Navigator.of(context).push(
                            MaterialPageRoute(builder: (_) => const MyChaptersScreen()),
                          ),
                        ),
                        const SizedBox(width: 8),
                        _buildQuickCard(
                          title: lang.tr('المحادثات', 'Chats'),
                          icon: Icons.chat_bubble_outline_rounded,
                          badgeCount: _unreadChatsCount,
                          onTap: () => Navigator.of(context)
                              .push(MaterialPageRoute(builder: (_) => const DirectChatsListScreen()))
                              .then((_) => _loadUnreadChatsCount()),
                        ),
                        const SizedBox(width: 8),
                        _buildQuickCard(
                          title: lang.tr('الأذان والقبلة', 'Adhan & Qiblah'),
                          icon: Icons.explore_outlined,
                          onTap: () => Navigator.of(context).push(
                            MaterialPageRoute(builder: (_) => const KhatmahAzkarScreen()),
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 16),

                    // 2. البحث عن قسم
                    Container(
                      decoration: BoxDecoration(
                        color: Colors.white,
                        borderRadius: BorderRadius.circular(13),
                        border: Border.all(color: lineBorder),
                      ),
                      padding: const EdgeInsets.symmetric(horizontal: 12),
                      child: Row(
                        children: [
                          const Icon(Icons.search_rounded, color: primaryGreen, size: 20),
                          const SizedBox(width: 8),
                          Expanded(
                            child: TextField(
                              controller: _searchController,
                              onChanged: (v) => setState(() => _searchQuery = v),
                              decoration: InputDecoration(
                                hintText: lang.tr('ابحث عن قسم أو مسار...', 'Search section or track...'),
                                hintStyle: const TextStyle(fontFamily: 'Dubai', fontSize: 13.5, color: mutedColor),
                                filled: false,
                                isDense: true,
                                contentPadding: const EdgeInsets.symmetric(vertical: 12),
                                border: InputBorder.none,
                                enabledBorder: InputBorder.none,
                                focusedBorder: InputBorder.none,
                              ),
                            ),
                          ),
                          if (_searchQuery.isNotEmpty)
                            IconButton(
                              icon: const Icon(Icons.close_rounded, size: 18, color: mutedColor),
                              onPressed: () {
                                _searchController.clear();
                                setState(() => _searchQuery = '');
                              },
                            ),
                        ],
                      ),
                    ),
                    const SizedBox(height: 16),

                    // 3. شبكة / قائمة الأقسام الرئيسية مع زر تبديل طريقة العرض
                    Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Text(
                              lang.tr('الأقسام الرئيسية', 'Main Sections'),
                              style: const TextStyle(
                                fontFamily: 'Dubai',
                                fontSize: 14.5,
                                fontWeight: FontWeight.bold,
                                color: inkColor,
                              ),
                            ),
                            const SizedBox(width: 8),
                            Text(
                              '(${filtered.length})',
                              style: const TextStyle(fontFamily: 'Dubai', fontSize: 12, color: mutedColor),
                            ),
                          ],
                        ),
                        Container(
                          padding: const EdgeInsets.all(3),
                          decoration: BoxDecoration(
                            color: Colors.white,
                            borderRadius: BorderRadius.circular(10),
                            border: Border.all(color: const Color(0xFFD6E4DA)),
                          ),
                          child: Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              InkWell(
                                borderRadius: BorderRadius.circular(7),
                                onTap: () => _setViewMode(false),
                                child: Container(
                                  padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 5),
                                  decoration: BoxDecoration(
                                    color: !_isListView ? primaryGreen : Colors.transparent,
                                    borderRadius: BorderRadius.circular(7),
                                  ),
                                  child: Row(
                                    mainAxisSize: MainAxisSize.min,
                                    children: [
                                      Icon(Icons.grid_view_rounded, size: 15, color: !_isListView ? Colors.white : mutedColor),
                                      const SizedBox(width: 4),
                                      Text(
                                        lang.tr('مربعات', 'Grid'),
                                        style: TextStyle(
                                          fontFamily: 'Dubai',
                                          fontSize: 11.5,
                                          fontWeight: FontWeight.bold,
                                          color: !_isListView ? Colors.white : mutedColor,
                                        ),
                                      ),
                                    ],
                                  ),
                                ),
                              ),
                              const SizedBox(width: 2),
                              InkWell(
                                borderRadius: BorderRadius.circular(7),
                                onTap: () => _setViewMode(true),
                                child: Container(
                                  padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 5),
                                  decoration: BoxDecoration(
                                    color: _isListView ? primaryGreen : Colors.transparent,
                                    borderRadius: BorderRadius.circular(7),
                                  ),
                                  child: Row(
                                    mainAxisSize: MainAxisSize.min,
                                    children: [
                                      Icon(Icons.view_list_rounded, size: 16, color: _isListView ? Colors.white : mutedColor),
                                      const SizedBox(width: 4),
                                      Text(
                                        lang.tr('سطور', 'List'),
                                        style: TextStyle(
                                          fontFamily: 'Dubai',
                                          fontSize: 11.5,
                                          fontWeight: FontWeight.bold,
                                          color: _isListView ? Colors.white : mutedColor,
                                        ),
                                      ),
                                    ],
                                  ),
                                ),
                              ),
                            ],
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 10),
                    if (filtered.isEmpty)
                      Container(
                        padding: const EdgeInsets.all(24),
                        decoration: BoxDecoration(
                          color: Colors.white,
                          borderRadius: BorderRadius.circular(14),
                          border: Border.all(color: lineBorder),
                        ),
                        child: const Text(
                          'لا توجد أقسام مطابقة لبحثك.',
                          textAlign: TextAlign.center,
                          style: TextStyle(fontFamily: 'Dubai', color: mutedColor),
                        ),
                      )
                    else if (_isListView)
                      ListView.separated(
                        shrinkWrap: true,
                        physics: const NeverScrollableScrollPhysics(),
                        itemCount: filtered.length,
                        separatorBuilder: (_, __) => const SizedBox(height: 8),
                        itemBuilder: (ctx, i) {
                          final origIdx = filtered[i].key;
                          final sec = filtered[i].value;
                          final subsCount = (sec['subs'] as List?)?.length ?? 0;
                          final title = (sec['title'] ?? '').toString();
                          final iconText = (sec['icon'] ?? '📖').toString();

                          return InkWell(
                            borderRadius: BorderRadius.circular(14),
                            onTap: () => setState(() {
                              _selectedCategoryIndex = origIdx;
                              _openedCategoryIndex = origIdx;
                            }),
                            child: Container(
                              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 11),
                              decoration: BoxDecoration(
                                color: Colors.white,
                                borderRadius: BorderRadius.circular(14),
                                border: Border.all(color: const Color(0xFFD6E4DA)),
                                boxShadow: [
                                  BoxShadow(
                                    color: const Color(0xFF103525).withValues(alpha: 0.03),
                                    blurRadius: 6,
                                    offset: const Offset(0, 2),
                                  ),
                                ],
                              ),
                              child: Row(
                                children: [
                                  Container(
                                    width: 38,
                                    height: 38,
                                    decoration: BoxDecoration(
                                      color: mintBg,
                                      borderRadius: BorderRadius.circular(11),
                                    ),
                                    alignment: Alignment.center,
                                    child: Text(iconText, style: const TextStyle(fontSize: 19)),
                                  ),
                                  const SizedBox(width: 12),
                                  Expanded(
                                    child: Text(
                                      lang.translateSection(title),
                                      maxLines: 1,
                                      overflow: TextOverflow.ellipsis,
                                      style: const TextStyle(
                                        fontFamily: 'Dubai',
                                        fontSize: 14,
                                        fontWeight: FontWeight.bold,
                                        color: inkColor,
                                      ),
                                    ),
                                  ),
                                  Container(
                                    padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 3),
                                    decoration: BoxDecoration(
                                      color: const Color(0xFFF3F6F4),
                                      borderRadius: BorderRadius.circular(999),
                                    ),
                                    child: Text(
                                      '$subsCount ${lang.tr('فروع', 'tracks')}',
                                      style: const TextStyle(
                                        fontFamily: 'Dubai',
                                        fontSize: 11,
                                        fontWeight: FontWeight.bold,
                                        color: primaryGreen,
                                      ),
                                    ),
                                  ),
                                  const SizedBox(width: 8),
                                  const Icon(Icons.chevron_left_rounded, size: 20, color: mutedColor),
                                ],
                              ),
                            ),
                          );
                        },
                      )
                    else
                      LayoutBuilder(
                        builder: (ctx, constraints) {
                          final w = constraints.maxWidth;
                          final int cols = w >= 900 ? 4 : (w >= 620 ? 3 : 2);
                          final double cardHeight = w >= 900 ? 104 : (w >= 620 ? 102 : 98);
                          return GridView.builder(
                            shrinkWrap: true,
                            physics: const NeverScrollableScrollPhysics(),
                            itemCount: filtered.length,
                            gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
                              crossAxisCount: cols,
                              crossAxisSpacing: 10,
                              mainAxisSpacing: 10,
                              mainAxisExtent: cardHeight,
                            ),
                            itemBuilder: (ctx, i) {
                              final origIdx = filtered[i].key;
                              final sec = filtered[i].value;
                              final subsCount = (sec['subs'] as List?)?.length ?? 0;
                              final title = (sec['title'] ?? '').toString();
                              final iconText = (sec['icon'] ?? '📖').toString();

                              return InkWell(
                                borderRadius: BorderRadius.circular(14),
                                onTap: () => setState(() {
                                  _selectedCategoryIndex = origIdx;
                                  _openedCategoryIndex = origIdx;
                                }),
                                child: Container(
                                  padding: const EdgeInsets.all(11),
                                  decoration: BoxDecoration(
                                    color: Colors.white,
                                    borderRadius: BorderRadius.circular(14),
                                    border: Border.all(color: const Color(0xFFD6E4DA)),
                                    boxShadow: [
                                      BoxShadow(
                                        color: const Color(0xFF103525).withValues(alpha: 0.04),
                                        blurRadius: 8,
                                        offset: const Offset(0, 3),
                                      ),
                                    ],
                                  ),
                                  child: Column(
                                    crossAxisAlignment: CrossAxisAlignment.start,
                                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                                    children: [
                                      Row(
                                        mainAxisAlignment: MainAxisAlignment.spaceBetween,
                                        children: [
                                          Container(
                                            width: 34,
                                            height: 34,
                                            decoration: BoxDecoration(
                                              color: mintBg,
                                              borderRadius: BorderRadius.circular(10),
                                            ),
                                            alignment: Alignment.center,
                                            child: Text(iconText, style: const TextStyle(fontSize: 17)),
                                          ),
                                          Container(
                                            padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 2),
                                            decoration: BoxDecoration(
                                              color: const Color(0xFFF3F6F4),
                                              borderRadius: BorderRadius.circular(999),
                                            ),
                                            child: Text(
                                              '$subsCount ${lang.tr('فروع', 'tracks')}',
                                              style: const TextStyle(
                                                fontFamily: 'Dubai',
                                                fontSize: 10.5,
                                                fontWeight: FontWeight.bold,
                                                color: primaryGreen,
                                              ),
                                            ),
                                          ),
                                        ],
                                      ),
                                      Text(
                                        lang.translateSection(title),
                                        maxLines: 2,
                                        overflow: TextOverflow.ellipsis,
                                        style: const TextStyle(
                                          fontFamily: 'Dubai',
                                          fontSize: 13,
                                          fontWeight: FontWeight.bold,
                                          color: inkColor,
                                          height: 1.2,
                                        ),
                                      ),
                                    ],
                                  ),
                                ),
                              );
                            },
                          );
                        },
                      ),
                  ],
                ),
              ),
      ),
    );
  }

  Widget _buildQuickCard({
    required String title,
    required IconData icon,
    required VoidCallback onTap,
    int badgeCount = 0,
  }) {
    return Expanded(
      child: InkWell(
        borderRadius: BorderRadius.circular(14),
        onTap: onTap,
        child: Container(
          padding: const EdgeInsets.symmetric(vertical: 12, horizontal: 8),
          decoration: BoxDecoration(
            color: Colors.white,
            borderRadius: BorderRadius.circular(14),
            border: Border.all(color: const Color(0xFFD6E4DA)),
          ),
          child: Column(
            children: [
              Stack(
                clipBehavior: Clip.none,
                children: [
                  Container(
                    width: 36,
                    height: 36,
                    decoration: BoxDecoration(
                      color: const Color(0xFFE9F4ED),
                      borderRadius: BorderRadius.circular(10),
                    ),
                    child: Icon(icon, color: const Color(0xFF08623C), size: 20),
                  ),
                  if (badgeCount > 0)
                    Positioned(
                      top: -5,
                      left: -6,
                      child: Container(
                        padding: const EdgeInsets.symmetric(horizontal: 5, vertical: 1),
                        decoration: const BoxDecoration(
                          color: Colors.redAccent,
                          shape: BoxShape.rectangle,
                          borderRadius: BorderRadius.all(Radius.circular(10)),
                        ),
                        child: Text(
                          badgeCount > 99 ? '99+' : '$badgeCount',
                          style: const TextStyle(color: Colors.white, fontSize: 10, fontWeight: FontWeight.bold),
                        ),
                      ),
                    ),
                ],
              ),
              const SizedBox(height: 6),
              Text(
                title,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: const TextStyle(
                  fontFamily: 'Dubai',
                  fontSize: 12,
                  fontWeight: FontWeight.bold,
                  color: Color(0xFF182921),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildSectionDetails(Map<String, dynamic> section) {
    final currentUser = Provider.of<AuthProvider>(context).currentUser;
    final List subs = section['subs'] as List;
    final sectionTitle = section['title'] as String;

    // Filter user created chapters matching this section (إخفاء حلقات النساء عن الرجال)
    final userChapters = UserChaptersService.instance.ongoingChapters.where((c) {
      return (c['mainCategory'] ?? '') == sectionTitle &&
          AgeStageHelper.canUserViewClass(c, currentUser);
    }).toList();

    // Filter live server classes matching this main section or any of its subsections
    final mainCatId = CategoryMapping.mainCategoryIds[sectionTitle];
    final serverClasses = _liveClasses.where((c) {
      if (!AgeStageHelper.canUserViewClass(c, currentUser)) return false;
      final catObj = c['category'];
      final catName = catObj?['name']?.toString() ?? '';
      final catId = int.tryParse('${c['category_id'] ?? catObj?['id'] ?? ''}');
      final parentId = int.tryParse('${catObj?['parent_id'] ?? ''}');
      if (mainCatId != null && (catId == mainCatId || parentId == mainCatId)) {
        return true;
      }
      if (subs.any((s) => CategoryMapping.matchesClass(
            c,
            mainSection: sectionTitle,
            subSection: (s as Map<String, dynamic>)['title'] as String,
          ))) {
        return true;
      }
      return catName == sectionTitle || catName.contains(sectionTitle);
    }).toList();

    return RefreshIndicator(
      color: const Color(0xFF00875A),
      onRefresh: _loadLiveClasses,
      child: ListView(
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 12),
        children: [
          // الحلقات المباشرة والمنشأة على السيرفر (تظهر للطلاب وجميع المستخدمين)
          if (serverClasses.isNotEmpty) ...[
            Padding(
              padding: const EdgeInsets.only(bottom: 8.0),
              child: Row(
                children: [
                  const Icon(Icons.live_tv_rounded, color: Color(0xFF00875A), size: 16),
                  const SizedBox(width: 4),
                  Text(
                    'الحلقات المتاحة في هذا القسم (${serverClasses.length})',
                    style: const TextStyle(
                      fontFamily: 'Dubai',
                      fontSize: 12,
                      fontWeight: FontWeight.bold,
                      color: Color(0xFF00875A),
                    ),
                  ),
                ],
              ),
            ),
            ...serverClasses.map((cls) {
              final title = cls['name']?.toString() ?? 'حلقة تلاوة';
              final sheikhObj = cls['sheikh'] ?? cls['creator']?['user'] ?? cls['creator'];
              final rawSheikh = sheikhObj?['name']?.toString() ?? '';
              final sheikhName = (rawSheikh.isNotEmpty && !rawSheikh.contains('???')) ? rawSheikh : 'الشيخ المقرئ';
              final studentsCount = int.tryParse('${cls['students_count'] ?? 0}') ?? 0;
              final capacity = int.tryParse('${cls['capacity'] ?? cls['max_students'] ?? 30}') ?? 30;
              final startsAt = cls['starts_at']?.toString() ?? '';
              final classId = cls['id'] is int ? cls['id'] as int : int.tryParse('${cls['id']}');
              return GestureDetector(
                onTap: () {
                  Navigator.of(context).push(
                    MaterialPageRoute(
                      builder: (_) => LiveRecitationRoom(
                        roomId: 'room_srv_${cls['id']}',
                        circleTitle: title,
                        isSheikh: (Provider.of<AuthProvider>(context, listen: false).currentUser?.role ?? UserRole.student) != UserRole.student,
                        classRoomId: classId,
                        sheikhName: sheikhName,
                        subscribersCount: studentsCount,
                        capacity: capacity,
                      ),
                    ),
                  );
                },
                child: Container(
                  margin: const EdgeInsets.only(bottom: 10),
                  padding: const EdgeInsets.all(12),
                  decoration: BoxDecoration(
                    color: Colors.white,
                    borderRadius: BorderRadius.circular(12),
                    border: Border.all(color: const Color(0xFF00875A), width: 1.2),
                  ),
                  child: Row(
                    children: [
                      Container(
                        width: 4,
                        height: 38,
                        decoration: BoxDecoration(
                          color: const Color(0xFF00875A),
                          borderRadius: BorderRadius.circular(2),
                        ),
                      ),
                      const SizedBox(width: 12),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              title,
                              style: const TextStyle(
                                fontFamily: 'Dubai',
                                fontWeight: FontWeight.bold,
                                fontSize: 13,
                                color: Color(0xFF1E2822),
                              ),
                            ),
                            Text(
                              'الشيخ: $sheikhName • المشاركون: $studentsCount${startsAt.isNotEmpty ? ' • $startsAt' : ''}',
                              style: TextStyle(
                                fontFamily: 'Dubai',
                                fontSize: 11,
                                color: Colors.grey.shade700,
                              ),
                            ),
                          ],
                        ),
                      ),
                      const Icon(Icons.arrow_forward_ios_rounded, color: Color(0xFF00875A), size: 14),
                    ],
                  ),
                ),
              );
            }),
            const Divider(height: 20),
          ],
        // إذا كان هناك حلقات منشأة من قبل المستخدم في هذا القسم تظهر كبطاقات مباشرة
        if (userChapters.isNotEmpty) ...[
          Padding(
            padding: const EdgeInsets.only(bottom: 8.0),
            child: Row(
              children: [
                const Icon(Icons.stars_rounded, color: Color(0xFF00875A), size: 16),
                const SizedBox(width: 4),
                Text(
                  'حلقاتك النشطة في هذا القسم (${userChapters.length})',
                  style: const TextStyle(
                    fontFamily: 'Dubai',
                    fontSize: 12,
                    fontWeight: FontWeight.bold,
                    color: Color(0xFF00875A),
                  ),
                ),
              ],
            ),
          ),
          ...userChapters.map((ch) {
            return GestureDetector(
              onTap: () => _openRoom(ch['title']),
              child: Container(
                margin: const EdgeInsets.only(bottom: 10),
                padding: const EdgeInsets.all(12),
                decoration: BoxDecoration(
                  color: const Color(0xFFE8F5E9),
                  borderRadius: BorderRadius.circular(12),
                  border: Border.all(color: const Color(0xFF00875A), width: 1.2),
                ),
                child: Row(
                  children: [
                    Container(
                      width: 4,
                      height: 38,
                      decoration: BoxDecoration(
                        color: const Color(0xFF00875A),
                        borderRadius: BorderRadius.circular(2),
                      ),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            ch['title'],
                            style: const TextStyle(
                              fontFamily: 'Dubai',
                              fontWeight: FontWeight.bold,
                              fontSize: 13,
                              color: Color(0xFF1E2822),
                            ),
                          ),
                          Text(
                            'المشرف: ${ch['supervisor']} • المشتركون: ${ch['subscribers']}',
                            style: TextStyle(
                              fontFamily: 'Dubai',
                              fontSize: 11,
                              color: Colors.grey.shade700,
                            ),
                          ),
                        ],
                      ),
                    ),
                    const Icon(Icons.arrow_forward_ios_rounded, color: Color(0xFF00875A), size: 14),
                  ],
                ),
              ),
            );
          }),
          const Divider(height: 20),
        ],

        // قائمة الفروع الفرعية (كل قسم فرعي في صف كامل لوحده بدون صور وبدون كلمة دخول)
        ...subs.map((sub) {
          final subMap = sub as Map<String, dynamic>;
          final subTitle = subMap['title'] as String;
          final subIcon = subMap['icon'] as String;
          final subDesc = subMap['desc'] as String;

          return GestureDetector(
            onTap: () => _openSubSectionHub(section, subTitle),
            child: Container(
              margin: const EdgeInsets.only(bottom: 10),
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 12),
              decoration: BoxDecoration(
                color: Colors.white,
                borderRadius: BorderRadius.circular(12),
                border: Border.all(color: const Color(0xFFE8E8DC)),
                boxShadow: [
                  BoxShadow(
                    color: Colors.black.withOpacity(0.02),
                    blurRadius: 4,
                    offset: const Offset(0, 2),
                  ),
                ],
              ),
              child: Row(
                children: [
                  // عنوان القسم الفرعي ووصفه في صف مستقل بكامل العرض وبدون أي صور أو أيقونات مشتتة
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          subTitle,
                          style: const TextStyle(
                            fontFamily: 'Dubai',
                            fontWeight: FontWeight.bold,
                            fontSize: 13,
                            color: Color(0xFF1E2822),
                          ),
                        ),
                        const SizedBox(height: 2),
                        Text(
                          subDesc,
                          style: TextStyle(
                            fontFamily: 'Dubai',
                            fontSize: 11,
                            color: Colors.grey.shade600,
                            height: 1.25,
                          ),
                          maxLines: 2,
                          overflow: TextOverflow.ellipsis,
                        ),
                      ],
                    ),
                  ),

                  // سهم التنقل الأنيق بدلاً من زر الدخول
                  const SizedBox(width: 6),
                  const Icon(
                    Icons.arrow_forward_ios_rounded,
                    color: Color(0xFF00875A),
                    size: 14,
                  ),
                ],
              ),
            ),
          );
        }),
      ],
      ),
    );
  }
}
