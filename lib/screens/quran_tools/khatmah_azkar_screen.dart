import 'dart:convert';
import 'dart:math' as math;
import 'package:audioplayers/audioplayers.dart';
import 'package:dio/dio.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_compass/flutter_compass.dart';
import 'package:geolocator/geolocator.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';
import '../../core/constants/app_colors.dart';
import '../../core/network/api_client.dart';
import '../../core/services/notification_service.dart';
import '../../core/utils/app_feedback.dart';
import '../../providers/auth_provider.dart';
import '../call/widgets/room_mushaf_sheet.dart';

class KhatmahAzkarScreen extends StatefulWidget {
  final int initialTab;
  const KhatmahAzkarScreen({super.key, this.initialTab = 0});

  @override
  State<KhatmahAzkarScreen> createState() => _KhatmahAzkarScreenState();
}

class _KhatmahAzkarScreenState extends State<KhatmahAzkarScreen> with SingleTickerProviderStateMixin {
  final ApiClient _apiClient = ApiClient();
  late TabController _tabController;

  // Server-backed Daily Memorization Plan & Khatmah State
  bool _isLoadingPlan = true;
  bool _isSavingWird = false;
  String _planTitle = 'خطة حفظ ومراجعة القرآن الكريم';
  int _dailyNewPages = 2;
  int _dailyReviewPages = 5;
  int _currentKhatmahPage = 1;
  int _totalPages = 604;
  int _streakDays = 0;
  int _completedDaysTotal = 0;
  bool _isTodayWirdCompleted = false;
  List<Map<String, dynamic>> _recentLogs = [];

  // Prayer Times by Country / GPS + User Customization
  bool _isLoadingPrayers = false;
  bool _isLocatingGps = false;
  bool _hasExactGps = false;
  bool _autoAdhanEnabled = true;
  bool _adhanNotifGranted = false;
  bool _wasAlignedToQibla = false;
  double? _smoothedHeading;
  String _prayerCityLabel = 'القاهرة / مصر 🇪🇬';
  String _adhanCountry = 'Egypt';
  String _adhanCity = 'Cairo';
  double? _cityLat;
  double? _cityLng;
  int _adhanMethod = 5; // 4: Umm Al-Qura, 5: Egyptian, 3: MWL, 2: ISNA, 1: Karachi, 13: Diyanet
  Map<String, int> _prayerOffsets = {
    'الفجر': 0,
    'الشروق': 0,
    'الظهر': 0,
    'العصر': 0,
    'المغرب': 0,
    'العشاء': 0,
  };
  List<Map<String, dynamic>> _prayersList = [
    {'name': 'الفجر', 'time': '04:52 AM', 'passed': false},
    {'name': 'الشروق', 'time': '06:18 AM', 'passed': false},
    {'name': 'الظهر', 'time': '12:15 PM', 'passed': false},
    {'name': 'العصر', 'time': '03:30 PM', 'passed': false, 'next': true},
    {'name': 'المغرب', 'time': '05:45 PM', 'passed': false},
    {'name': 'العشاء', 'time': '07:15 PM', 'passed': false},
  ];
  String _nextPrayerTitle = 'صلاة العصر (03:30 PM)';
  String _nextPrayerRemaining = 'حسب التوقيت المحلي';

  // Tasbeeh State
  int _tasbeehCount = 33;
  int _tasbeehTotal = 132;
  String _selectedZikr = 'سُبْحَانَ اللَّهِ وَبِحَمْدِهِ';
  final AudioPlayer _adhanPlayer = AudioPlayer();
  bool _isPlayingAdhan = false;

  final List<String> _zikrOptions = [
    'سُبْحَانَ اللَّهِ وَبِحَمْدِهِ',
    'سُبْحَانَ اللَّهِ الْعَظِيمِ',
    'الْحَمْدُ لِلَّهِ رَبِّ الْعَالَمِينَ',
    'اللَّهُ أَكْبَرُ كَبِيراً',
    'لاَ إِلَهَ إِلاَّ اللَّهُ وَحْدَهُ لاَ شَرِيكَ لَهُ',
    'لاَ حَوْلَ وَلاَ قُوَّةَ إِلاَّ بِاللَّهِ',
    'أَسْتَغْفِرُ اللَّهَ الْعَظِيمَ وَأَتُوبُ إِلَيْهِ',
    'اللَّهُمَّ صَلِّ وَسَلِّمْ عَلَى نَبِيِّنَا مُحَمَّدٍ',
    'حَسْبُنَا اللَّهُ وَنِعْمَ الْوَكِيلُ',
    'سُبْحَانَ اللَّهِ، وَالْحَمْدُ لِلَّهِ، وَلاَ إِلَهَ إِلاَّ اللَّهُ، وَاللَّهُ أَكْبَرُ',
  ];

  // Categorized Azkar (نصوص كاملة غير منقوصة)
  final List<Map<String, dynamic>> _azkarCategories = [
    {
      'id': 'morning_evening',
      'title': 'أذكار الصباح والمساء',
      'subtitle': 'آية الكرسي، المعوذات، سيد الاستغفار، وأذكار التحصين الكاملة',
      'icon': Icons.wb_sunny_rounded,
      'color': const Color(0xFF00875A),
      'items': [
        {
          'title': 'آية الكرسي',
          'text': 'اللَّهُ لاَ إِلَهَ إِلاَّ هُوَ الْحَيُّ الْقَيُّومُ لاَ تَأْخُذُهُ سِنَةٌ وَلاَ نَوْمٌ لَهُ مَا فِي السَّمَاوَاتِ وَمَا فِي الأَرْضِ مَنْ ذَا الَّذِي يَشْفَعُ عِنْدَهُ إِلاَّ بِإِذْنِهِ يَعْلَمُ مَا بَيْنَ أَيْدِيهِمْ وَمَا خَلْفَهُمْ وَلاَ يُحِيطُونَ بِشَيْءٍ مِنْ عِلْمِهِ إِلاَّ بِمَا شَاءَ وَسِعَ كُرْسِيُّهُ السَّمَاوَاتِ وَالأَرْضَ وَلاَ يَئُودُهُ حِفْظُهُمَا وَهُوَ الْعَلِيُّ الْعَظِيمُ',
          'virtue': 'من قرأها حين يصبح أجير من الجن حتى يمسي، ومن قرأها حين يمسي أجير حتى يصبح',
          'targetCount': 1,
          'currentCount': 0,
        },
        {
          'title': 'سورة الإخلاص',
          'text': 'قُلْ هُوَ اللَّهُ أَحَدٌ ۝ اللَّهُ الصَّمَدُ ۝ لَمْ يَلِدْ وَلَمْ يُولَدْ ۝ وَلَمْ يَكُنْ لَهُ كُفُوًا أَحَدٌ',
          'virtue': 'من قرأها ثلاث مرات حين يصبح وحين يمسي كفته من كل شيء',
          'targetCount': 3,
          'currentCount': 0,
        },
        {
          'title': 'سورة الفلق',
          'text': 'قُلْ أَعُوذُ بِرَبِّ الْفَلَقِ ۝ مِنْ شَرِّ مَا خَلَقَ ۝ وَمِنْ شَرِّ غَاسِقٍ إِذَا وَقَبَ ۝ وَمِنْ شَرِّ النَّفَّاثَاتِ فِي الْعُقَدِ ۝ وَمِنْ شَرِّ حَاسِدٍ إِذَا حَسَدَ',
          'virtue': 'تُقرأ ثلاث مرات صباحاً ومساءً للحفظ من كل شر وحسد',
          'targetCount': 3,
          'currentCount': 0,
        },
        {
          'title': 'سورة الناس',
          'text': 'قُلْ أَعُوذُ بِرَبِّ النَّاسِ ۝ مَلِكِ النَّاسِ ۝ إِلَهِ النَّاسِ ۝ مِنْ شَرِّ الْوَسْوَاسِ الْخَنَّاسِ ۝ الَّذِي يُوَسْوِسُ فِي صُدُورِ النَّاسِ ۝ مِنَ الْجِنَّةِ وَالنَّاسِ',
          'virtue': 'تُقرأ ثلاث مرات صباحاً ومساءً للتحصين من الوسواس',
          'targetCount': 3,
          'currentCount': 0,
        },
        {
          'title': 'سيد الاستغفار',
          'text': 'اللَّهُمَّ أَنْتَ رَبِّي لاَ إِلَهَ إِلاَّ أَنْتَ، خَلَقْتَنِي وَأَنَا عَبْدُكَ، وَأَنَا عَلَى عَهْدِكَ وَوَعْدِكَ مَا اسْتَطَعْتُ، أَعُوذُ بِكَ مِنْ شَرِّ مَا صَنَعْتُ، أَبُوءُ لَكَ بِنِعْمَتِكَ عَلَيَّ، وَأَبُوءُ بِذَنْبِي فَاغْفِرْ لِي فَإِنَّهُ لاَ يَغْفِرُ الذُّنُوبَ إِلاَّ أَنْتَ',
          'virtue': 'من قالها موقناً بها فمات من يومه أو ليلته دخل الجنة',
          'targetCount': 1,
          'currentCount': 0,
        },
        {
          'title': 'أصبحنا وأصبح الملك لله (أو أمسينا)',
          'text': 'أَصْبَحْنَا وَأَصْبَحَ الْمُلْكُ لِلَّهِ، وَالْحَمْدُ لِلَّهِ، لاَ إِلَهَ إِلاَّ اللَّهُ وَحْدَهُ لاَ شَرِيكَ لَهُ، لَهُ الْمُلْكُ وَلَهُ الْحَمْدُ وَهُوَ عَلَى كُلِّ شَيْءٍ قَدِيرٌ، رَبِّ أَسْأَلُكَ خَيْرَ مَا فِي هَذَا الْيَوْمِ وَخَيْرَ مَا بَعْدَهُ، وَأَعُوذُ بِكَ مِنْ شَرِّ مَا فِي هَذَا الْيَوْمِ وَشَرِّ مَا بَعْدَهُ، رَبِّ أَعُوذُ بِكَ مِنَ الْكَسَلِ وَسُوءِ الْكِبَرِ، رَبِّ أَعُوذُ بِكَ مِنْ عَذَابٍ فِي النَّارِ وَعَذَابٍ فِي الْقَبْرِ',
          'virtue': 'من أذكار الصباح والمساء الثابتة عن النبي ﷺ',
          'targetCount': 1,
          'currentCount': 0,
        },
        {
          'title': 'اللهم بك أصبحنا وبك أمسينا',
          'text': 'اللَّهُمَّ بِكَ أَصْبَحْنَا، وَبِكَ أَمْسَيْنَا، وَبِكَ نَحْيَا، وَبِكَ نَمُوتُ، وَإِلَيْكَ النُّشُورُ (وفي المساء: وَإِلَيْكَ الْمَصِيرُ)',
          'virtue': 'تجديد التوكل على الله في أول النهار وآخره',
          'targetCount': 1,
          'currentCount': 0,
        },
        {
          'title': 'رضيت بالله رباً',
          'text': 'رَضِيتُ بِاللَّهِ رَبَّاً، وَبِالإِسْلاَمِ دِيناً، وَبِمُحَمَّدٍ صَلَّى اللَّهُ عَلَيْهِ وَسَلَّمَ نَبِيّاً',
          'virtue': 'كان حقاً على الله أن يرضيه يوم القيامة',
          'targetCount': 3,
          'currentCount': 0,
        },
        {
          'title': 'اللهم عافني في بدني',
          'text': 'اللَّهُمَّ عَافِنِي فِي بَدَنِي، اللَّهُمَّ عَافِنِي فِي سَمْعِي، اللَّهُمَّ عَافِنِي فِي بَصَرِي، لاَ إِلَهَ إِلاَّ أَنْتَ. اللَّهُمَّ إِنِّي أَعُوذُ بِكَ مِنَ الْكُفْرِ وَالْفَقْرِ، وَأَعُوذُ بِكَ مِنْ عَذَابِ الْقَبْرِ، لاَ إِلَهَ إِلاَّ أَنْتَ',
          'virtue': 'سؤال الله العافية في الجسد والدين والدنيا',
          'targetCount': 3,
          'currentCount': 0,
        },
        {
          'title': 'بسم الله الذي لا يضر مع اسمه شيء',
          'text': 'بِسْمِ اللَّهِ الَّذِي لاَ يَضُرُّ مَعَ اسْمِهِ شَيْءٌ فِي الأَرْضِ وَلاَ فِي السَّمَاءِ وَهُوَ السَّمِيعُ الْعَلِيمُ',
          'virtue': 'لم يضره شيء في يومه أو ليلته',
          'targetCount': 3,
          'currentCount': 0,
        },
        {
          'title': 'حسبي الله لا إله إلا هو',
          'text': 'حَسْبِيَ اللَّهُ لاَ إِلَهَ إِلاَّ هُوَ عَلَيْهِ تَوَكَّلْتُ وَهُوَ رَبُّ الْعَرْشِ الْعَظِيمِ',
          'virtue': 'كفاه الله ما أهمه من أمر الدنيا والآخرة',
          'targetCount': 7,
          'currentCount': 0,
        },
        {
          'title': 'يا حي يا قيوم برحمتك أستغيث',
          'text': 'يَا حَيُّ يَا قَيُّومُ بِرَحْمَتِكَ أَسْتَغِيثُ أَصْلِحْ لِي شَأْنِي كُلَّهُ وَلاَ تَكِلْنِي إِلَى نَفْسِي طَرْفَةَ عَيْنٍ',
          'virtue': 'دعاء جامع لصلاح الشأن كله',
          'targetCount': 1,
          'currentCount': 0,
        },
      ],
    },
    {
      'id': 'after_prayer',
      'title': 'الأذكار بعد الصلاة',
      'subtitle': 'الاستغفار، اللهم أنت السلام، التهليل، التسبيح، وآية الكرسي',
      'icon': Icons.mosque_rounded,
      'color': const Color(0xFFB78103),
      'items': [
        {
          'title': 'الاستغفار والسلام',
          'text': 'أَسْتَغْفِرُ اللَّهَ، أَسْتَغْفِرُ اللَّهَ، أَسْتَغْفِرُ اللَّهَ. اللَّهُمَّ أَنْتَ السَّلاَمُ وَمِنْكَ السَّلاَمُ، تَبَارَكْتَ يَا ذَا الْجَلاَلِ وَالإِكْرَامِ',
          'virtue': 'أول ما يقال عند الانصراف من الصلاة المكتوبة',
          'targetCount': 1,
          'currentCount': 0,
        },
        {
          'title': 'لا إله إلا الله وحده لا شريك له',
          'text': 'لاَ إِلَهَ إِلاَّ اللَّهُ وَحْدَهُ لاَ شَرِيكَ لَهُ، لَهُ الْمُلْكُ وَلَهُ الْحَمْدُ وَهُوَ عَلَى كُلِّ شَيْءٍ قَدِيرٌ، اللَّهُمَّ لاَ مَانِعَ لِمَا أَعْطَيْتَ، وَلاَ مُعْطِيَ لِمَا مَنَعْتَ، وَلاَ يَنْفَعُ ذَا الْجَدِّ مِنْكَ الْجَدُّ',
          'virtue': 'كان النبي ﷺ يقولها دبر كل صلاة مكتوبة',
          'targetCount': 1,
          'currentCount': 0,
        },
        {
          'title': 'التسبيح والتحميد والتكبير',
          'text': 'سُبْحَانَ اللَّهِ (33 مرة)، وَالْحَمْدُ لِلَّهِ (33 مرة)، وَاللَّهُ أَكْبَرُ (33 مرة)، وَتَمَامُ الْمِائَةِ: لاَ إِلَهَ إِلاَّ اللَّهُ وَحْدَهُ لاَ شَرِيكَ لَهُ، لَهُ الْمُلْكُ وَلَهُ الْحَمْدُ وَهُوَ عَلَى كُلِّ شَيْءٍ قَدِيرٌ',
          'virtue': 'غُفرت خطاياه وإن كانت مثل زبد البحر',
          'targetCount': 33,
          'currentCount': 0,
        },
        {
          'title': 'آية الكرسي',
          'text': 'اللَّهُ لاَ إِلَهَ إِلاَّ هُوَ الْحَيُّ الْقَيُّومُ لاَ تَأْخُذُهُ سِنَةٌ وَلاَ نَوْمٌ لَهُ مَا فِي السَّمَاوَاتِ وَمَا فِي الأَرْضِ مَنْ ذَا الَّذِي يَشْفَعُ عِنْدَهُ إِلاَّ بِإِذْنِهِ يَعْلَمُ مَا بَيْنَ أَيْدِيهِمْ وَمَا خَلْفَهُمْ وَلاَ يُحِيطُونَ بِشَيْءٍ مِنْ عِلْمِهِ إِلاَّ بِمَا شَاءَ وَسِعَ كُرْسِيُّهُ السَّمَاوَاتِ وَالأَرْضَ وَلاَ يَئُودُهُ حِفْظُهُمَا وَهُوَ الْعَلِيُّ الْعَظِيمُ',
          'virtue': 'من قرأها دبر كل صلاة مكتوبة لم يمنعه من دخول الجنة إلا أن يموت',
          'targetCount': 1,
          'currentCount': 0,
        },
        {
          'title': 'المعوذات بعد الصلاة',
          'text': 'قراءة سورة الإخلاص، وسورة الفلق، وسورة الناس مرة واحدة بعد كل صلاة (وثلاث مرات بعد الفجر والمغرب)',
          'virtue': 'أمر النبي ﷺ بقراءتها دبر كل صلاة',
          'targetCount': 1,
          'currentCount': 0,
        },
        {
          'title': 'اللهم أعني على ذكرك',
          'text': 'اللَّهُمَّ أَعِنِّي عَلَى ذِكْرِكَ، وَشُكْرِكَ، وَحُسْنِ عِبَادَتِكَ',
          'virtue': 'وصية النبي ﷺ لمعاذ بن جبل دبر كل صلاة',
          'targetCount': 1,
          'currentCount': 0,
        },
        {
          'title': 'اللهم إني أسألك علماً نافعاً (بعد الفجر)',
          'text': 'اللَّهُمَّ إِنِّي أَسْأَلُكَ عِلْماً نَافِعاً، وَرِزْقاً طَيِّباً، وَعَمَلاً مُتَقَبَّلاً',
          'virtue': 'يقال بعد السلام من صلاة الفجر',
          'targetCount': 1,
          'currentCount': 0,
        },
      ],
    },
    {
      'id': 'other_azkar',
      'title': 'باقي الأذكار اليومية',
      'subtitle': 'أذكار النوم، الاستيقاظ، المنزل، المسجد، الركوب، وتفريج الكرب',
      'icon': Icons.menu_book_rounded,
      'color': const Color(0xFF1565C0),
      'items': [
        {
          'title': 'دعاء الخروج من المنزل',
          'text': 'بِسْمِ اللَّهِ، تَوَكَّلْتُ عَلَى اللَّهِ، وَلاَ حَوْلَ وَلاَ قُوَّةَ إِلاَّ بِاللَّهِ',
          'virtue': 'يقال له: هُديت وكُفيت ووُقيت وتنحى عنه الشيطان',
          'targetCount': 1,
          'currentCount': 0,
        },
        {
          'title': 'دعاء دخول المنزل',
          'text': 'بِسْمِ اللَّهِ وَلَجْنَا، وَبِسْمِ اللَّهِ خَرَجْنَا، وَعَلَى اللَّهِ رَبِّنَا تَوَكَّلْنَا، ثُمَّ يُسَلِّمُ عَلَى أَهْلِهِ',
          'virtue': 'بركة وأمان لأهل البيت وطرد للشيطان',
          'targetCount': 1,
          'currentCount': 0,
        },
        {
          'title': 'دعاء دخول المسجد',
          'text': 'أَعُوذُ بِاللَّهِ الْعَظِيمِ، وَبِوَجْهِهِ الْكَرِيمِ، وَسُلْطَانِهِ الْقَدِيمِ، مِنَ الشَّيْطَانِ الرَّجِيمِ. بِسْمِ اللَّهِ، وَالصَّلاَةُ وَالسَّلاَمُ عَلَى رَسُولِ اللَّهِ، اللَّهُمَّ افْتَحْ لِي أَبْوَابَ رَحْمَتِكَ',
          'virtue': 'من السنة عند دخول المسجد بالرجل اليمنى',
          'targetCount': 1,
          'currentCount': 0,
        },
        {
          'title': 'دعاء الخروج من المسجد',
          'text': 'بِسْمِ اللَّهِ وَالصَّلاَةُ وَالسَّلاَمُ عَلَى رَسُولِ اللَّهِ، اللَّهُمَّ إِنِّي أَسْأَلُكَ مِنْ فَضْلِكَ، اللَّهُمَّ اعْصِمْنِي مِنَ الشَّيْطَانِ الرَّجِيمِ',
          'virtue': 'من السنة عند الخروج من المسجد بالرجل اليسرى',
          'targetCount': 1,
          'currentCount': 0,
        },
        {
          'title': 'دعاء النوم',
          'text': 'بِاسْمِكَ اللَّهُمَّ أَمُوتُ وَأَحْيَا. اللَّهُمَّ قِنِي عَذَابَكَ يَوْمَ تَبْعَثُ عِبَادَكَ',
          'virtue': 'من أذكار النوم المأثورة عن النبي ﷺ',
          'targetCount': 1,
          'currentCount': 0,
        },
        {
          'title': 'دعاء الاستيقاظ من النوم',
          'text': 'الْحَمْدُ لِلَّهِ الَّذِي أَحْيَانَا بَعْدَ مَا أَمَاتَنَا وَإِلَيْهِ النُّشُورُ',
          'virtue': 'شكر الله على نعمة الحياة والبعث الجديد',
          'targetCount': 1,
          'currentCount': 0,
        },
        {
          'title': 'دعاء الركوب والسفر',
          'text': 'سُبْحَانَ الَّذِي سَخَّرَ لَنَا هَذَا وَمَا كُنَّا لَهُ مُقْرِنِينَ وَإِنَّا إِلَى رَبِّنَا لَمُنْقَلِبُونَ',
          'virtue': 'تُقال عند ركوب السيارة أو وسيلة السفر',
          'targetCount': 1,
          'currentCount': 0,
        },
        {
          'title': 'دعاء الكرب والهم',
          'text': 'لاَ إِلَهَ إِلاَّ اللَّهُ الْعَظِيمُ الْحَلِيمُ، لاَ إِلَهَ إِلاَّ اللَّهُ رَبُّ الْعَرْشِ الْعَظِيمِ، لاَ إِلَهَ إِلاَّ اللَّهُ رَبُّ السَّمَاوَاتِ وَرَبُّ الأَرْضِ وَرَبُّ الْعَرْشِ الْكَرِيمِ',
          'virtue': 'دعاء النبي ﷺ عند الكرب والشدة',
          'targetCount': 1,
          'currentCount': 0,
        },
        {
          'title': 'دعاء يونس عليه السلام',
          'text': 'لاَ إِلَهَ إِلاَّ أَنْتَ سُبْحَانَكَ إِنِّي كُنْتُ مِنَ الظَّالِمِينَ',
          'virtue': 'لم يدعُ بها مسلم في شيء قط إلا استجاب الله له',
          'targetCount': 3,
          'currentCount': 0,
        },
        {
          'title': 'الصلاة الإبراهيمية',
          'text': 'اللَّهُمَّ صَلِّ عَلَى مُحَمَّدٍ وَعَلَى آلِ مُحَمَّدٍ كَمَا صَلَّيْتَ عَلَى إِبْرَاهِيمَ وَعَلَى آلِ إِبْرَاهِيمَ إِنَّكَ حَمِيدٌ مَجِيدٌ، اللَّهُمَّ بَارِكْ عَلَى مُحَمَّدٍ وَعَلَى آلِ مُحَمَّدٍ كَمَا بَارَكْتَ عَلَى إِبْرَاهِيمَ وَعَلَى آلِ إِبْرَاهِيمَ إِنَّكَ حَمِيدٌ مَجِيدٌ',
          'virtue': 'من صلى عليَّ صلاة صلى الله عليه بها عشراً',
          'targetCount': 10,
          'currentCount': 0,
        },
      ],
    },
  ];

  @override
  void initState() {
    super.initState();
    _tabController = TabController(
      length: 3,
      vsync: this,
      initialIndex: widget.initialTab.clamp(0, 2),
    );
    _tabController.addListener(() {
      if (!_tabController.indexIsChanging && _tabController.index == 2 && !_hasExactGps && !_isLocatingGps) {
        _requestGpsLocation(userInitiated: false);
      }
    });
    _adhanPlayer.onPlayerComplete.listen((_) {
      if (mounted) setState(() => _isPlayingAdhan = false);
    });
    _loadStudyPlan();
    _initAdhanAndLocation();
  }

  Future<void> _initAdhanAndLocation() async {
    final prefs = await SharedPreferences.getInstance();
    final savedGpsLat = prefs.getDouble('etqan_gps_lat');
    final savedGpsLng = prefs.getDouble('etqan_gps_lng');
    final autoEnabled = prefs.getBool('etqan_auto_adhan_enabled') ?? true;
    if (savedGpsLat != null && savedGpsLng != null) {
      _cityLat = savedGpsLat;
      _cityLng = savedGpsLng;
      _hasExactGps = true;
    }
    _autoAdhanEnabled = autoEnabled;
    await _loadPrayerTimesByCountry();
    if (!kIsWeb) {
      final perms = await NotificationService().requestAdhanPermissions();
      if (mounted) {
        setState(() => _adhanNotifGranted = perms.notificationsGranted);
      }
      if (_autoAdhanEnabled && perms.notificationsGranted) {
        await NotificationService().scheduleDailyAdhanNotifications(
          _prayersList,
          cityLabel: _prayerCityLabel,
          enabled: true,
        );
      }
    }
    if (widget.initialTab == 2 || !_hasExactGps) {
      await _requestGpsLocation(userInitiated: false);
    }
  }

  Future<void> _requestGpsLocation({required bool userInitiated}) async {
    if (_isLocatingGps) return;
    if (mounted) setState(() => _isLocatingGps = true);
    try {
      final serviceEnabled = await Geolocator.isLocationServiceEnabled();
      if (!serviceEnabled) {
        if (userInitiated && mounted) {
          AppFeedback.showError(
            context,
            'خدمة الموقع (GPS)',
            'يرجى تفعيل خدمة الموقع (GPS) في جهازك لتحديد اتجاه القبلة بدقة.',
          );
          if (!kIsWeb) await Geolocator.openLocationSettings();
        }
        return;
      }

      LocationPermission permission = await Geolocator.checkPermission();
      if (permission == LocationPermission.denied) {
        permission = await Geolocator.requestPermission();
      }
      if (permission == LocationPermission.deniedForever) {
        if (userInitiated && mounted) {
          AppFeedback.showError(
            context,
            'إذن الموقع مرفوض',
            'يرجى السماح للتطبيق بإذن الموقع من إعدادات الجهاز لحساب اتجاه القبلة بدقة.',
          );
          if (!kIsWeb) await Geolocator.openAppSettings();
        }
        return;
      }
      if (permission != LocationPermission.whileInUse && permission != LocationPermission.always) {
        return;
      }

      Position? pos;
      try {
        pos = await Geolocator.getCurrentPosition(
          locationSettings: const LocationSettings(
            accuracy: LocationAccuracy.high,
            timeLimit: Duration(seconds: 12),
          ),
        );
      } catch (_) {
        if (!kIsWeb) {
          pos = await Geolocator.getLastKnownPosition();
        }
      }
      if (pos == null) return;

      final prefs = await SharedPreferences.getInstance();
      await prefs.setDouble('etqan_gps_lat', pos.latitude);
      await prefs.setDouble('etqan_gps_lng', pos.longitude);
      await prefs.setDouble('etqan_adhan_lat', pos.latitude);
      await prefs.setDouble('etqan_adhan_lng', pos.longitude);

      // اختيار طريقة الحساب المناسبة تلقائياً إن لم يحددها المستخدم مسبقاً
      if (!prefs.containsKey('etqan_adhan_method')) {
        if (pos.latitude >= 22.0 && pos.latitude <= 32.0 && pos.longitude >= 24.5 && pos.longitude <= 37.0) {
          _adhanMethod = 5; // الهيئة المصرية العامة للمساحة
          _adhanCountry = 'Egypt';
          _adhanCity = 'موقعك الحالي (مصر)';
          _prayerCityLabel = 'موقعك الدقيق GPS — مصر 🇪🇬';
        } else if (pos.latitude >= 16.0 && pos.latitude <= 32.5 && pos.longitude >= 34.5 && pos.longitude <= 56.0) {
          _adhanMethod = 4; // أم القرى
          _prayerCityLabel = 'موقعك الدقيق GPS (${pos.latitude.toStringAsFixed(2)}°, ${pos.longitude.toStringAsFixed(2)}°)';
        } else {
          _adhanMethod = 3; // رابطة العالم الإسلامي
          _prayerCityLabel = 'موقعك الدقيق GPS (${pos.latitude.toStringAsFixed(2)}°, ${pos.longitude.toStringAsFixed(2)}°)';
        }
      } else {
        _prayerCityLabel = 'موقعك الدقيق GPS (${pos.latitude.toStringAsFixed(2)}°, ${pos.longitude.toStringAsFixed(2)}°)';
      }

      if (mounted) {
        setState(() {
          _cityLat = pos!.latitude;
          _cityLng = pos.longitude;
          _hasExactGps = true;
        });
      }
      await _loadPrayerTimesByCountry();
      if (userInitiated && mounted) {
        AppFeedback.showSuccess(context, '📍 تم تحديد موقعك بدقة وتحديث اتجاه القبلة ومواقيت الأذان');
      }
    } catch (e) {
      if (userInitiated && mounted) {
        AppFeedback.showError(context, 'تحديد الموقع GPS', e);
      }
    } finally {
      if (mounted) setState(() => _isLocatingGps = false);
    }
  }

  ({String city, String country, String label}) _resolveCityCountry(String? phone) {
    final p = (phone ?? '').trim();
    if (p.startsWith('+20')) return (city: 'Cairo', country: 'Egypt', label: 'القاهرة / مصر 🇪🇬');
    if (p.startsWith('+971')) return (city: 'Dubai', country: 'United Arab Emirates', label: 'دبي / الإمارات 🇦🇪');
    if (p.startsWith('+965')) return (city: 'Kuwait City', country: 'Kuwait', label: 'الكويت 🇰🇼');
    if (p.startsWith('+974')) return (city: 'Doha', country: 'Qatar', label: 'الدوحة / قطر 🇶🇦');
    if (p.startsWith('+973')) return (city: 'Manama', country: 'Bahrain', label: 'المنامة / البحرين 🇧🇭');
    if (p.startsWith('+968')) return (city: 'Muscat', country: 'Oman', label: 'مسقط / عُمان 🇴🇲');
    if (p.startsWith('+962')) return (city: 'Amman', country: 'Jordan', label: 'عمّان / الأردن 🇯🇴');
    if (p.startsWith('+212')) return (city: 'Rabat', country: 'Morocco', label: 'الرباط / المغرب 🇲🇦');
    if (p.startsWith('+213')) return (city: 'Algiers', country: 'Algeria', label: 'الجزائر 🇩🇿');
    if (p.startsWith('+216')) return (city: 'Tunis', country: 'Tunisia', label: 'تونس 🇹🇳');
    return (city: 'Cairo', country: 'Egypt', label: 'القاهرة / مصر 🇪🇬');
  }

  String _formatMinutes12Hour(int totalMinutes) {
    final norm = ((totalMinutes % 1440) + 1440) % 1440;
    final h = norm ~/ 60;
    final m = (norm % 60).toString().padLeft(2, '0');
    final suffix = h >= 12 ? 'PM' : 'AM';
    final h12 = h == 0 ? 12 : (h > 12 ? h - 12 : h);
    return '${h12.toString().padLeft(2, '0')}:$m $suffix';
  }

  Future<void> _loadPrayerTimesByCountry() async {
    setState(() => _isLoadingPrayers = true);
    try {
      final prefs = await SharedPreferences.getInstance();
      final savedCountry = prefs.getString('etqan_adhan_country');
      final savedCity = prefs.getString('etqan_adhan_city');
      final savedMethod = prefs.getInt('etqan_adhan_method');
      final savedOffsetsJson = prefs.getString('etqan_adhan_offsets');

      if (savedCountry != null && savedCountry.isNotEmpty) {
        _adhanCountry = savedCountry;
        _adhanCity = savedCity ?? _adhanCity;
        _adhanMethod = savedMethod ?? _adhanMethod;
        _prayerCityLabel = '$_adhanCity / $_adhanCountry';
      } else {
        final user = Provider.of<AuthProvider>(context, listen: false).currentUser;
        final loc = _resolveCityCountry(user?.phone);
        _adhanCountry = loc.country;
        _adhanCity = loc.city;
        _prayerCityLabel = loc.label;
      }

      if (savedOffsetsJson != null && savedOffsetsJson.isNotEmpty) {
        final decoded = jsonDecode(savedOffsetsJson);
        if (decoded is Map) {
          decoded.forEach((k, v) {
            final parsedVal = int.tryParse('$v');
            if (parsedVal != null && _prayerOffsets.containsKey(k.toString())) {
              _prayerOffsets[k.toString()] = parsedVal;
            }
          });
        }
      }

      final dioClient = Dio(BaseOptions(
        connectTimeout: const Duration(seconds: 10),
        receiveTimeout: const Duration(seconds: 10),
      ));
      final Response res;
      if (_hasExactGps && _cityLat != null && _cityLng != null && savedCountry == null) {
        res = await dioClient.get(
          'https://api.aladhan.com/v1/timings',
          queryParameters: {
            'latitude': _cityLat,
            'longitude': _cityLng,
            'method': _adhanMethod,
          },
        );
      } else {
        res = await dioClient.get(
          'https://api.aladhan.com/v1/timingsByCity',
          queryParameters: {'city': _adhanCity, 'country': _adhanCountry, 'method': _adhanMethod},
        );
      }
      final meta = res.data?['data']?['meta'];
      if (meta is Map && !_hasExactGps) {
        final lat = double.tryParse('${meta['latitude'] ?? ''}');
        final lng = double.tryParse('${meta['longitude'] ?? ''}');
        if (lat != null && lng != null) {
          _cityLat = lat;
          _cityLng = lng;
          await prefs.setDouble('etqan_adhan_lat', lat);
          await prefs.setDouble('etqan_adhan_lng', lng);
        }
      }
      final timings = res.data?['data']?['timings'];
      if (timings is Map && mounted) {
        final now = DateTime.now();
        final nowMin = now.hour * 60 + now.minute;
        final rawList = [
          ('الفجر', timings['Fajr']?.toString() ?? '04:50'),
          ('الشروق', timings['Sunrise']?.toString() ?? '06:15'),
          ('الظهر', timings['Dhuhr']?.toString() ?? '12:15'),
          ('العصر', timings['Asr']?.toString() ?? '15:30'),
          ('المغرب', timings['Maghrib']?.toString() ?? '17:45'),
          ('العشاء', timings['Isha']?.toString() ?? '19:15'),
        ];
        bool foundNext = false;
        final parsed = <Map<String, dynamic>>[];
        for (final item in rawList) {
          final p = item.$2.split(' ').first.split(':');
          final baseMin = (int.tryParse(p[0]) ?? 0) * 60 + (int.tryParse(p.length > 1 ? p[1] : '0') ?? 0);
          final offset = _prayerOffsets[item.$1] ?? 0;
          final adjustedMin = baseMin + offset;
          final formatted = _formatMinutes12Hour(adjustedMin);
          final isPassed = adjustedMin <= nowMin;
          final isNext = !isPassed && !foundNext;
          if (isNext) {
            foundNext = true;
            final diff = adjustedMin - nowMin;
            final dh = diff ~/ 60;
            final dm = diff % 60;
            _nextPrayerTitle = 'صلاة ${item.$1} ($formatted)';
            _nextPrayerRemaining = 'متبقي: ${dh.toString().padLeft(2, '0')} ساعة و ${dm.toString().padLeft(2, '0')} دقيقة';
          }
          parsed.add({
            'name': item.$1,
            'time': formatted,
            'minutes': adjustedMin,
            'passed': isPassed,
            'next': isNext,
          });
        }
        if (!foundNext && parsed.isNotEmpty) {
          parsed[0]['next'] = true;
          _nextPrayerTitle = 'صلاة ${parsed[0]['name']} (${parsed[0]['time']})';
          _nextPrayerRemaining = 'صلاة الفجر القادمة';
        }
        setState(() => _prayersList = parsed);
        if (!kIsWeb && _autoAdhanEnabled) {
          await NotificationService().scheduleDailyAdhanNotifications(
            parsed,
            cityLabel: _prayerCityLabel,
            enabled: true,
          );
        }
      }
    } catch (_) {
    } finally {
      if (mounted) setState(() => _isLoadingPrayers = false);
    }
  }

  Future<void> _showAdhanSettingsSheet() async {
    const countries = [
      ('Saudi Arabia', 'السعودية 🇸🇦', 'Riyadh'),
      ('Egypt', 'مصر 🇪🇬', 'Cairo'),
      ('United Arab Emirates', 'الإمارات 🇦🇪', 'Dubai'),
      ('Kuwait', 'الكويت 🇰🇼', 'Kuwait City'),
      ('Qatar', 'قطر 🇶🇦', 'Doha'),
      ('Bahrain', 'البحرين 🇧🇭', 'Manama'),
      ('Oman', 'عُمان 🇴🇲', 'Muscat'),
      ('Jordan', 'الأردن 🇯🇴', 'Amman'),
      ('Morocco', 'المغرب 🇲🇦', 'Rabat'),
      ('Algeria', 'الجزائر 🇩🇿', 'Algiers'),
      ('Tunisia', 'تونس 🇹🇳', 'Tunis'),
      ('Iraq', 'العراق 🇮🇶', 'Baghdad'),
      ('Yemen', 'اليمن 🇾🇪', 'Sanaa'),
      ('Turkey', 'تركيا 🇹🇷', 'Istanbul'),
    ];
    const methods = [
      (4, 'أم القرى — مكة المكرمة'),
      (5, 'الهيئة المصرية العامة للمساحة'),
      (3, 'رابطة العالم الإسلامي'),
      (2, 'الجمعية الإسلامية لأمريكا الشمالية (ISNA)'),
      (1, 'جامعة العلوم الإسلامية بكراتشي'),
      (13, 'رئاسة الشؤون الدينية التركية (Diyanet)'),
    ];

    const customCountryKey = '__CUSTOM__';
    final bool isPreset = countries.any((c) => c.$1 == _adhanCountry);
    String tempCountry = isPreset ? _adhanCountry : customCountryKey;
    final countryCtrl = TextEditingController(text: isPreset ? '' : _adhanCountry);
    final cityCtrl = TextEditingController(text: _adhanCity);
    int tempMethod = methods.any((m) => m.$1 == _adhanMethod) ? _adhanMethod : 4;
    final tempOffsets = Map<String, int>.from(_prayerOffsets);

    await showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
      ),
      builder: (ctx) => StatefulBuilder(
        builder: (context, setSheetState) => Padding(
          padding: EdgeInsets.fromLTRB(
            20,
            20,
            20,
            MediaQuery.of(ctx).viewInsets.bottom + 20,
          ),
          child: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                const Row(
                  children: [
                    Icon(Icons.tune_rounded, color: Color(0xFF00875A)),
                    SizedBox(width: 8),
                    Text(
                      'إعدادات المؤذن ومواقيت الصلاة',
                      style: TextStyle(fontFamily: 'Dubai', fontWeight: FontWeight.bold, fontSize: 16),
                    ),
                  ],
                ),
                const SizedBox(height: 14),
                DropdownButtonFormField<String>(
                  value: tempCountry,
                  decoration: InputDecoration(
                    labelText: 'البلد',
                    border: OutlineInputBorder(borderRadius: BorderRadius.circular(12)),
                  ),
                  items: [
                    ...countries.map((c) => DropdownMenuItem(value: c.$1, child: Text(c.$2, style: const TextStyle(fontFamily: 'Dubai')))),
                    const DropdownMenuItem(
                      value: '__CUSTOM__',
                      child: Text('🌍 بلد آخر (كتابة يدوية)', style: TextStyle(fontFamily: 'Dubai', fontWeight: FontWeight.bold)),
                    ),
                  ],
                  onChanged: (val) {
                    if (val == null) return;
                    if (val == '__CUSTOM__') {
                      setSheetState(() {
                        tempCountry = '__CUSTOM__';
                      });
                      return;
                    }
                    final match = countries.firstWhere((c) => c.$1 == val);
                    setSheetState(() {
                      tempCountry = val;
                      cityCtrl.text = match.$3;
                    });
                  },
                ),
                if (tempCountry == '__CUSTOM__') ...[
                  const SizedBox(height: 10),
                  TextField(
                    controller: countryCtrl,
                    decoration: InputDecoration(
                      labelText: 'اكتب اسم البلد يدوياً (مثل France, Germany, Malaysia)',
                      border: OutlineInputBorder(borderRadius: BorderRadius.circular(12)),
                    ),
                  ),
                ],
                const SizedBox(height: 10),
                TextField(
                  controller: cityCtrl,
                  decoration: InputDecoration(
                    labelText: 'المدينة (بالإنجليزية أو الاسم الرسمي مثل Cairo, Riyadh, Mecca)',
                    border: OutlineInputBorder(borderRadius: BorderRadius.circular(12)),
                  ),
                ),
                const SizedBox(height: 10),
                DropdownButtonFormField<int>(
                  value: tempMethod,
                  isExpanded: true,
                  decoration: InputDecoration(
                    labelText: 'طريقة الحساب',
                    border: OutlineInputBorder(borderRadius: BorderRadius.circular(12)),
                  ),
                  items: methods
                      .map((m) => DropdownMenuItem(value: m.$1, child: Text(m.$2, overflow: TextOverflow.ellipsis, style: const TextStyle(fontFamily: 'Dubai', fontSize: 13))))
                      .toList(),
                  onChanged: (val) {
                    if (val != null) setSheetState(() => tempMethod = val);
                  },
                ),
                const SizedBox(height: 14),
                const Text(
                  'تعديل يدوي لمواقيت الأذان (بالدقائق ±):',
                  style: TextStyle(fontFamily: 'Dubai', fontWeight: FontWeight.bold, fontSize: 13),
                ),
                const SizedBox(height: 8),
                ...tempOffsets.keys.map((prayerName) {
                  final val = tempOffsets[prayerName] ?? 0;
                  return Padding(
                    padding: const EdgeInsets.only(bottom: 6),
                    child: Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        Text(prayerName, style: const TextStyle(fontFamily: 'Dubai', fontWeight: FontWeight.bold, fontSize: 13)),
                        Row(
                          children: [
                            IconButton(
                              visualDensity: VisualDensity.compact,
                              icon: const Icon(Icons.remove_circle_outline, color: Color(0xFF00875A)),
                              onPressed: () => setSheetState(() {
                                tempOffsets[prayerName] = (val - 1).clamp(-60, 60);
                              }),
                            ),
                            SizedBox(
                              width: 52,
                              child: Text(
                                '${val > 0 ? '+' : ''}$val د',
                                textAlign: TextAlign.center,
                                style: const TextStyle(fontFamily: 'Dubai', fontWeight: FontWeight.bold, fontSize: 12),
                              ),
                            ),
                            IconButton(
                              visualDensity: VisualDensity.compact,
                              icon: const Icon(Icons.add_circle_outline, color: Color(0xFF00875A)),
                              onPressed: () => setSheetState(() {
                                tempOffsets[prayerName] = (val + 1).clamp(-60, 60);
                              }),
                            ),
                          ],
                        ),
                      ],
                    ),
                  );
                }),
                const SizedBox(height: 12),
                ElevatedButton(
                  style: ElevatedButton.styleFrom(
                    backgroundColor: const Color(0xFF00875A),
                    padding: const EdgeInsets.symmetric(vertical: 14),
                    shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                  ),
                  onPressed: () async {
                    final prefs = await SharedPreferences.getInstance();
                    final chosenCountry = tempCountry == '__CUSTOM__'
                        ? (countryCtrl.text.trim().isEmpty ? 'Saudi Arabia' : countryCtrl.text.trim())
                        : tempCountry;
                    final chosenCity = cityCtrl.text.trim().isEmpty ? 'Riyadh' : cityCtrl.text.trim();
                    await prefs.setString('etqan_adhan_country', chosenCountry);
                    await prefs.setString('etqan_adhan_city', chosenCity);
                    await prefs.setInt('etqan_adhan_method', tempMethod);
                    await prefs.setString('etqan_adhan_offsets', jsonEncode(tempOffsets));
                    if (mounted) {
                      setState(() {
                        _adhanCountry = chosenCountry;
                        _adhanCity = chosenCity;
                        _prayerCityLabel = '$chosenCity / $chosenCountry';
                        _adhanMethod = tempMethod;
                        _prayerOffsets = tempOffsets;
                      });
                    }
                    if (ctx.mounted) Navigator.pop(ctx);
                    await _loadPrayerTimesByCountry();
                  },
                  child: const Text('حفظ وتحديث المواقيت', style: TextStyle(fontFamily: 'Dubai', fontWeight: FontWeight.bold, color: Colors.white)),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Future<void> _loadStudyPlan() async {
    setState(() => _isLoadingPlan = true);
    try {
      final res = await _apiClient.getMyStudyPlan();
      if (res.statusCode == 200 && res.data?['data'] is Map) {
        _applyPlanPayload(Map<String, dynamic>.from(res.data['data'] as Map));
      }
    } catch (_) {}
    if (mounted) setState(() => _isLoadingPlan = false);
  }

  String _sanitizeArabicText(String raw, {String fallback = 'خطة حفظ ومراجعة القرآن الكريم'}) {
    final trimmed = raw.trim();
    if (trimmed.isEmpty) return fallback;
    if (trimmed.contains('Ø') || trimmed.contains('Ù')) {
      try {
        final decoded = utf8.decode(latin1.encode(trimmed), allowMalformed: true).trim();
        if (decoded.isNotEmpty && !decoded.contains('Ø') && !decoded.contains('Ù') && !decoded.contains('')) {
          return decoded;
        }
      } catch (_) {}
      return fallback;
    }
    return trimmed;
  }

  void _applyPlanPayload(Map<String, dynamic> d) {
    _planTitle = _sanitizeArabicText((d['title'] ?? _planTitle).toString());
    _dailyNewPages = int.tryParse('${d['daily_new_pages'] ?? _dailyNewPages}') ?? _dailyNewPages;
    _dailyReviewPages = int.tryParse('${d['daily_review_pages'] ?? _dailyReviewPages}') ?? _dailyReviewPages;
    _currentKhatmahPage = int.tryParse('${d['current_page'] ?? _currentKhatmahPage}') ?? _currentKhatmahPage;
    _totalPages = int.tryParse('${d['total_pages'] ?? 604}') ?? 604;
    _streakDays = int.tryParse('${d['streak_days'] ?? 0}') ?? 0;
    _completedDaysTotal = int.tryParse('${d['completed_days_total'] ?? 0}') ?? 0;
    _isTodayWirdCompleted = d['is_today_completed'] == true;
    final List logs = d['recent_logs'] is List ? d['recent_logs'] : [];
    _recentLogs = logs.map((e) => Map<String, dynamic>.from(e as Map)).toList();
  }

  Future<void> _openEditPlanDialog() async {
    final titleCtrl = TextEditingController(text: _planTitle);
    final newCtrl = TextEditingController(text: '$_dailyNewPages');
    final revCtrl = TextEditingController(text: '$_dailyReviewPages');
    final pageCtrl = TextEditingController(text: '$_currentKhatmahPage');
    bool saving = false;

    await showDialog<void>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setDlg) => AlertDialog(
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
          title: const Text('تخصيص خطة الحفظ والمراجعة 📖', style: TextStyle(fontFamily: 'Dubai', fontWeight: FontWeight.bold, fontSize: 16)),
          content: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                TextField(controller: titleCtrl, decoration: const InputDecoration(labelText: 'اسم الخطة', border: OutlineInputBorder())),
                const SizedBox(height: 10),
                TextField(controller: newCtrl, keyboardType: TextInputType.number, decoration: const InputDecoration(labelText: 'عدد صفحات الحفظ اليومي', border: OutlineInputBorder())),
                const SizedBox(height: 10),
                TextField(controller: revCtrl, keyboardType: TextInputType.number, decoration: const InputDecoration(labelText: 'عدد صفحات المراجعة اليومية', border: OutlineInputBorder())),
                const SizedBox(height: 10),
                TextField(controller: pageCtrl, keyboardType: TextInputType.number, decoration: const InputDecoration(labelText: 'الصفحة الحالية في المصحف (1 - 604)', border: OutlineInputBorder())),
              ],
            ),
          ),
          actions: [
            TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('إلغاء')),
            ElevatedButton(
              style: ElevatedButton.styleFrom(backgroundColor: AppColors.primary, foregroundColor: Colors.white),
              onPressed: saving
                  ? null
                  : () async {
                      setDlg(() => saving = true);
                      try {
                        final res = await _apiClient.saveStudyPlan({
                          'title': titleCtrl.text.trim(),
                          'daily_new_pages': int.tryParse(newCtrl.text.trim()) ?? _dailyNewPages,
                          'daily_review_pages': int.tryParse(revCtrl.text.trim()) ?? _dailyReviewPages,
                          'current_page': int.tryParse(pageCtrl.text.trim()) ?? _currentKhatmahPage,
                        });
                        if (res.statusCode == 200 && res.data?['data'] is Map && mounted) {
                          setState(() => _applyPlanPayload(Map<String, dynamic>.from(res.data['data'] as Map)));
                        }
                        if (ctx.mounted) Navigator.pop(ctx);
                        if (mounted) AppFeedback.showSuccess(context, 'تم تحديث خطتك وحفظها على السيرفر ✅');
                      } catch (e) {
                        setDlg(() => saving = false);
                        if (mounted) AppFeedback.showError(context, 'حفظ الخطة', e);
                      }
                    },
              child: Text(saving ? 'جاري الحفظ...' : 'حفظ الخطة'),
            ),
          ],
        ),
      ),
    );
  }

  Future<void> _completeTodayWird() async {
    if (_isSavingWird) return;
    setState(() => _isSavingWird = true);
    try {
      final res = await _apiClient.logDailyWird({
        'pages_memorized': _dailyNewPages,
        'pages_reviewed': _dailyReviewPages,
      });
      if (res.statusCode == 200 && res.data?['data'] is Map && mounted) {
        setState(() => _applyPlanPayload(Map<String, dynamic>.from(res.data['data'] as Map)));
        AppFeedback.showSuccess(context, '🎉 هنيئاً لك! تم توثيق إنجاز ورد اليوم وإشعار ولي الأمر.');
      }
    } catch (e) {
      if (mounted) AppFeedback.showError(context, 'تسجيل ورد اليوم', e);
    } finally {
      if (mounted) setState(() => _isSavingWird = false);
    }
  }

  @override
  void dispose() {
    _adhanPlayer.dispose();
    _tabController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: const Color(0xFFFCFBE8),
      appBar: AppBar(
        backgroundColor: AppColors.primary,
        elevation: 0,
        title: const Text(
          'الورد اليومي والأذكار والقبلة',
          style: TextStyle(fontFamily: 'Dubai', fontWeight: FontWeight.bold, fontSize: 18),
        ),
        centerTitle: true,
        bottom: TabBar(
          controller: _tabController,
          indicatorColor: AppColors.gold,
          indicatorWeight: 3,
          labelColor: Colors.white,
          unselectedLabelColor: Colors.white70,
          labelStyle: const TextStyle(fontFamily: 'Dubai', fontWeight: FontWeight.bold, fontSize: 13),
          tabs: const [
            Tab(icon: Icon(Icons.menu_book, size: 20), text: 'ختمة القرآن'),
            Tab(icon: Icon(Icons.fingerprint, size: 20), text: 'الأذكار والسبحة'),
            Tab(icon: Icon(Icons.explore, size: 20), text: 'الصلاة والقبلة'),
          ],
        ),
      ),
      body: SafeArea(
        top: false,
        bottom: true,
        child: TabBarView(
          controller: _tabController,
          children: [
            _buildKhatmahTab(),
            _buildTasbeehTab(),
            _buildPrayerQiblaTab(),
          ],
        ),
      ),
    );
  }

  // 1. TAB: الورد والختمة وخطة الحفظ اليومية (متزامنة مع السيرفر)
  Widget _buildKhatmahTab() {
    final progress = (_currentKhatmahPage / _totalPages).clamp(0.0, 1.0);
    final currentJuz = (_currentKhatmahPage / 20).ceil().clamp(1, 30);
    final endPage = (_currentKhatmahPage + _dailyNewPages - 1).clamp(1, 604);

    if (_isLoadingPlan) {
      return const Center(child: CircularProgressIndicator(color: AppColors.primary));
    }

    return RefreshIndicator(
      onRefresh: _loadStudyPlan,
      color: AppColors.primary,
      child: SingleChildScrollView(
        physics: const AlwaysScrollableScrollPhysics(),
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            // Streaks Banner
            Container(
              padding: const EdgeInsets.all(16),
              decoration: BoxDecoration(
                gradient: const LinearGradient(
                  colors: [Color(0xFFB78103), Color(0xFFD4AF37)],
                ),
                borderRadius: BorderRadius.circular(16),
                boxShadow: [
                  BoxShadow(
                    color: const Color(0xFFB78103).withOpacity(0.3),
                    blurRadius: 10,
                    offset: const Offset(0, 4),
                  ),
                ],
              ),
              child: Row(
                children: [
                  Container(
                    width: 48,
                    height: 48,
                    decoration: BoxDecoration(
                      color: Colors.white.withOpacity(0.9),
                      shape: BoxShape.circle,
                    ),
                    child: const Icon(Icons.auto_stories_rounded, color: Color(0xFF00875A), size: 28),
                  ),
                  const SizedBox(width: 14),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          'سلسلة التزام متصلة: $_streakDays يوماً! (الإجمالي: $_completedDaysTotal يوم)',
                          style: const TextStyle(
                            fontFamily: 'Dubai',
                            fontSize: 15,
                            fontWeight: FontWeight.bold,
                            color: Color(0xFF191919),
                          ),
                        ),
                        const Text(
                          'أحب الأعمال إلى الله أدومها وإن قل. واصل وردك اليومي.',
                          style: TextStyle(fontFamily: 'Dubai', fontSize: 11, color: Color(0xFF2C2C2C)),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 12),

            // Direct Mushaf Reader Button
            ElevatedButton.icon(
              style: ElevatedButton.styleFrom(
                backgroundColor: AppColors.primary,
                foregroundColor: Colors.white,
                padding: const EdgeInsets.symmetric(vertical: 14),
                shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
              ),
              onPressed: () {
                showModalBottomSheet(
                  context: context,
                  isScrollControlled: true,
                  constraints: const BoxConstraints(maxWidth: double.infinity),
                  backgroundColor: Colors.transparent,
                  builder: (_) => SizedBox(
                    width: double.infinity,
                    height: MediaQuery.of(context).size.height * 0.96,
                    child: RoomMushafSheet(
                      initialSurah: 1,
                      isSheikh: false,
                      initialAllowedForStudents: true,
                      onSurahChanged: (_) {},
                      onToggleAllowForStudents: (_) {},
                    ),
                  ),
                );
              },
              icon: const Icon(Icons.menu_book_rounded, size: 22),
              label: const Text(
                'فتح المصحف الشريف للقراءة 📖',
                style: TextStyle(fontFamily: 'Dubai', fontSize: 15, fontWeight: FontWeight.bold),
              ),
            ),
            const SizedBox(height: 14),

            // Khatmah Progress Card
            Container(
              padding: const EdgeInsets.all(18),
              decoration: BoxDecoration(
                color: Colors.white,
                borderRadius: BorderRadius.circular(18),
                border: Border.all(color: const Color(0xFFE2E0C8)),
                boxShadow: [
                  BoxShadow(color: Colors.black.withOpacity(0.03), blurRadius: 8),
                ],
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      Expanded(
                        child: Text(
                          _planTitle,
                          style: const TextStyle(
                            fontFamily: 'Dubai',
                            fontSize: 15,
                            fontWeight: FontWeight.bold,
                            color: Color(0xFF191919),
                          ),
                        ),
                      ),
                      TextButton.icon(
                        onPressed: _openEditPlanDialog,
                        icon: const Icon(Icons.edit_outlined, size: 16),
                        label: const Text('تعديل الخطة', style: TextStyle(fontFamily: 'Dubai', fontSize: 12, fontWeight: FontWeight.bold)),
                      ),
                      Text(
                        '${(progress * 100).toStringAsFixed(1)}%',
                        style: const TextStyle(
                          fontFamily: 'Dubai',
                          fontSize: 15,
                          fontWeight: FontWeight.bold,
                          color: AppColors.primary,
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 8),
                  ClipRRect(
                    borderRadius: BorderRadius.circular(8),
                    child: LinearProgressIndicator(
                      value: progress,
                      minHeight: 10,
                      backgroundColor: const Color(0xFFE5E5D5),
                      valueColor: const AlwaysStoppedAnimation<Color>(AppColors.primary),
                    ),
                  ),
                  const SizedBox(height: 12),
                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      Text(
                        'أنت في الجزء $currentJuz من 30',
                        style: const TextStyle(fontFamily: 'Dubai', fontSize: 12, color: Colors.grey),
                      ),
                      Text(
                        'صفحة $_currentKhatmahPage من $_totalPages',
                        style: const TextStyle(fontFamily: 'Dubai', fontSize: 12, fontWeight: FontWeight.bold, color: AppColors.primary),
                      ),
                    ],
                  ),
                ],
              ),
            ),
            const SizedBox(height: 16),

            // Today's Wird Target Card
            Container(
              padding: const EdgeInsets.all(18),
              decoration: BoxDecoration(
                color: _isTodayWirdCompleted ? const Color(0xFFEEF7F1) : Colors.white,
                borderRadius: BorderRadius.circular(18),
                border: Border.all(
                  color: _isTodayWirdCompleted ? AppColors.primary : const Color(0xFFE2E0C8),
                ),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      const Row(
                        children: [
                          Icon(Icons.today, color: AppColors.primary, size: 22),
                          SizedBox(width: 8),
                          Text(
                            'ورد اليوم المحدد:',
                            style: TextStyle(fontFamily: 'Dubai', fontSize: 15, fontWeight: FontWeight.bold),
                          ),
                        ],
                      ),
                      Container(
                        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 3),
                        decoration: BoxDecoration(
                          color: _isTodayWirdCompleted ? AppColors.primary : Colors.grey.shade200,
                          borderRadius: BorderRadius.circular(12),
                        ),
                        child: Text(
                          _isTodayWirdCompleted ? 'مكتمل ✓' : 'قيد الإنجاز',
                          style: TextStyle(
                            fontFamily: 'Dubai',
                            fontSize: 11,
                            fontWeight: FontWeight.bold,
                            color: _isTodayWirdCompleted ? Colors.white : Colors.black87,
                          ),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 10),
                  Text(
                    'الحفظ الجديد: $_dailyNewPages صفحات (من ص $_currentKhatmahPage إلى ص $endPage)',
                    style: const TextStyle(fontFamily: 'Dubai', fontSize: 14.5, fontWeight: FontWeight.bold, color: Color(0xFF191919)),
                  ),
                  Text(
                    'ورد المراجعة اليومي: $_dailyReviewPages صفحات من المحفوظ السابق',
                    style: const TextStyle(fontFamily: 'Dubai', fontSize: 12.5, color: Colors.grey),
                  ),
                  const SizedBox(height: 16),
                  ElevatedButton.icon(
                    style: ElevatedButton.styleFrom(
                      backgroundColor: _isTodayWirdCompleted ? Colors.teal : AppColors.primary,
                      padding: const EdgeInsets.symmetric(vertical: 12),
                      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                    ),
                    icon: Icon(_isTodayWirdCompleted ? Icons.check_circle : Icons.done_all, color: Colors.white),
                    label: Text(
                      _isSavingWird
                          ? 'جاري التوثيق...'
                          : (_isTodayWirdCompleted ? 'تم توثيق ورد اليوم بنجاح ✓' : 'تأكيد إتمام ورد اليوم والحفظ'),
                      style: const TextStyle(fontFamily: 'Dubai', fontSize: 14, fontWeight: FontWeight.bold, color: Colors.white),
                    ),
                    onPressed: _isSavingWird ? null : _completeTodayWird,
                  ),
                ],
              ),
            ),

            if (_recentLogs.isNotEmpty) ...[
              const SizedBox(height: 16),
              const Text('آخر أيام الإنجاز المسجلة:', style: TextStyle(fontFamily: 'Dubai', fontWeight: FontWeight.bold, fontSize: 14)),
              const SizedBox(height: 8),
              ..._recentLogs.take(5).map((log) => Card(
                    margin: const EdgeInsets.only(bottom: 8),
                    shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                    child: ListTile(
                      dense: true,
                      leading: const Icon(Icons.check_circle_rounded, color: AppColors.primary),
                      title: Text(
                        'التاريخ: ${log['log_date']}',
                        style: const TextStyle(fontFamily: 'Dubai', fontWeight: FontWeight.bold, fontSize: 13),
                      ),
                      subtitle: Text(
                        'حفظ ${log['pages_memorized']} ص • مراجعة ${log['pages_reviewed']} ص',
                        style: const TextStyle(fontFamily: 'Dubai', fontSize: 12),
                      ),
                    ),
                  )),
            ],
          ],
        ),
      ),
    );
  }

  // 2. TAB: الأذكار والسبحة
  Widget _buildTasbeehTab() {
    return SingleChildScrollView(
      padding: const EdgeInsets.all(16),
      child: Column(
        children: [
          // Smart Tasbeeh Dial
          Container(
            padding: const EdgeInsets.all(20),
            decoration: BoxDecoration(
              gradient: const LinearGradient(
                colors: [Color(0xFF00875A), Color(0xFF005F3F)],
                begin: Alignment.topCenter,
                end: Alignment.bottomCenter,
              ),
              borderRadius: BorderRadius.circular(24),
              boxShadow: [
                BoxShadow(color: AppColors.primary.withOpacity(0.3), blurRadius: 14, offset: const Offset(0, 6)),
              ],
            ),
            child: Column(
              children: [
                // Dropdown of Zikr
                Container(
                  padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 4),
                  decoration: BoxDecoration(
                    color: Colors.white.withOpacity(0.15),
                    borderRadius: BorderRadius.circular(12),
                  ),
                  child: DropdownButtonHideUnderline(
                    child: DropdownButton<String>(
                      value: _selectedZikr,
                      dropdownColor: const Color(0xFF005F3F),
                      icon: const Icon(Icons.keyboard_arrow_down, color: AppColors.gold),
                      isExpanded: true,
                      style: const TextStyle(fontFamily: 'Dubai', color: Colors.white, fontSize: 13, fontWeight: FontWeight.bold),
                      items: _zikrOptions.map((z) {
                        return DropdownMenuItem(value: z, child: Text(z, textAlign: TextAlign.right));
                      }).toList(),
                      onChanged: (val) {
                        if (val != null) {
                          setState(() {
                            _selectedZikr = val;
                            _tasbeehCount = 0;
                          });
                        }
                      },
                    ),
                  ),
                ),
                const SizedBox(height: 24),

                // Tasbeeh Counter Circle Button
                GestureDetector(
                  onTap: () {
                    setState(() {
                      _tasbeehCount++;
                      _tasbeehTotal++;
                    });
                  },
                  child: Container(
                    width: 140,
                    height: 140,
                    decoration: BoxDecoration(
                      color: Colors.white,
                      shape: BoxShape.circle,
                      boxShadow: [
                        BoxShadow(
                          color: Colors.black.withOpacity(0.2),
                          blurRadius: 12,
                          offset: const Offset(0, 4),
                        ),
                      ],
                      border: Border.all(color: AppColors.gold, width: 4),
                    ),
                    child: Center(
                      child: Column(
                        mainAxisAlignment: MainAxisAlignment.center,
                        children: [
                          Text(
                            '$_tasbeehCount',
                            style: const TextStyle(
                              fontSize: 44,
                              fontWeight: FontWeight.bold,
                              color: AppColors.primary,
                            ),
                          ),
                          const Text(
                            'المس للتسبيح',
                            style: TextStyle(fontFamily: 'Dubai', fontSize: 11, color: Colors.grey),
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
                const SizedBox(height: 20),

                // Reset & Total Info
                Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    Text(
                      'إجمالي تسبيحات اليوم: $_tasbeehTotal',
                      style: const TextStyle(fontFamily: 'Dubai', color: Colors.white, fontSize: 13),
                    ),
                    TextButton.icon(
                      style: TextButton.styleFrom(foregroundColor: AppColors.gold),
                      icon: const Icon(Icons.refresh, size: 16),
                      label: const Text('تصفير', style: TextStyle(fontFamily: 'Dubai', fontWeight: FontWeight.bold)),
                      onPressed: () {
                        setState(() {
                          _tasbeehCount = 0;
                        });
                      },
                    ),
                  ],
                ),
              ],
            ),
          ),
          const SizedBox(height: 20),

          // Azkar Categories Header
          const Align(
            alignment: Alignment.centerRight,
            child: Text(
              'أقسام الأذكار المأثورة (اضغط لفتح القسم):',
              style: TextStyle(fontFamily: 'Dubai', fontSize: 15, fontWeight: FontWeight.bold, color: Color(0xFF191919)),
            ),
          ),
          const SizedBox(height: 10),

          // 3 Separate Category Cards
          ..._azkarCategories.map((cat) {
            final Color catColor = cat['color'] as Color;
            final List items = cat['items'] as List;
            return Container(
              margin: const EdgeInsets.only(bottom: 10),
              decoration: BoxDecoration(
                color: Colors.white,
                borderRadius: BorderRadius.circular(14),
                border: Border.all(color: catColor.withValues(alpha: 0.3)),
              ),
              child: ListTile(
                contentPadding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
                leading: CircleAvatar(
                  backgroundColor: catColor.withValues(alpha: 0.12),
                  child: Icon(cat['icon'] as IconData, color: catColor),
                ),
                title: Text(
                  cat['title'] as String,
                  style: TextStyle(fontFamily: 'Dubai', fontWeight: FontWeight.bold, fontSize: 15, color: catColor),
                ),
                subtitle: Text(
                  '${cat['subtitle']} (${items.length} أذكار)',
                  style: const TextStyle(fontFamily: 'Dubai', fontSize: 11.5, color: Colors.black54),
                ),
                trailing: Icon(Icons.arrow_forward_ios_rounded, size: 16, color: catColor),
                onTap: () => _openAzkarCategorySheet(cat),
              ),
            );
          }),
        ],
      ),
    );
  }

  void _openAzkarCategorySheet(Map<String, dynamic> cat) {
    final List<Map<String, dynamic>> items = (cat['items'] as List)
        .map((e) => Map<String, dynamic>.from(e as Map))
        .toList();
    final Color catColor = cat['color'] as Color;

    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: const Color(0xFFFCFBE8),
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(22)),
      ),
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setSheet) => DraggableScrollableSheet(
          initialChildSize: 0.85,
          minChildSize: 0.5,
          maxChildSize: 0.95,
          expand: false,
          builder: (_, scrollCtrl) => Directionality(
            textDirection: TextDirection.rtl,
            child: Column(
              children: [
                const SizedBox(height: 10),
                Container(width: 44, height: 4, decoration: BoxDecoration(color: Colors.grey.shade400, borderRadius: BorderRadius.circular(4))),
                Padding(
                  padding: const EdgeInsets.all(16),
                  child: Text(
                    cat['title'] as String,
                    style: TextStyle(fontFamily: 'Dubai', fontSize: 18, fontWeight: FontWeight.bold, color: catColor),
                  ),
                ),
                Expanded(
                  child: ListView.builder(
                    controller: scrollCtrl,
                    padding: const EdgeInsets.symmetric(horizontal: 16),
                    itemCount: items.length,
                    itemBuilder: (_, idx) {
                      final zk = items[idx];
                      final int cur = (zk['currentCount'] as int?) ?? 0;
                      final int target = (zk['targetCount'] as int?) ?? 1;
                      final bool isDone = cur >= target;
                      return GestureDetector(
                        onTap: () {
                          if (!isDone) {
                            setSheet(() => zk['currentCount'] = cur + 1);
                          }
                        },
                        child: Container(
                          margin: const EdgeInsets.only(bottom: 12),
                          padding: const EdgeInsets.all(14),
                          decoration: BoxDecoration(
                            color: Colors.white,
                            borderRadius: BorderRadius.circular(14),
                            border: Border.all(color: isDone ? catColor : const Color(0xFFE2E0C8), width: isDone ? 1.5 : 1),
                          ),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Row(
                                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                                children: [
                                  Expanded(
                                    child: Text(
                                      zk['title'] as String,
                                      style: TextStyle(fontFamily: 'Dubai', fontWeight: FontWeight.bold, fontSize: 14.5, color: catColor),
                                    ),
                                  ),
                                  Container(
                                    padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 3),
                                    decoration: BoxDecoration(
                                      color: isDone ? catColor : Colors.grey.shade200,
                                      borderRadius: BorderRadius.circular(8),
                                    ),
                                    child: Text(
                                      '$cur / $target',
                                      style: TextStyle(
                                        fontFamily: 'Dubai',
                                        fontWeight: FontWeight.bold,
                                        fontSize: 12,
                                        color: isDone ? Colors.white : Colors.black87,
                                      ),
                                    ),
                                  ),
                                ],
                              ),
                              const SizedBox(height: 8),
                              Text(
                                zk['text'] as String,
                                style: const TextStyle(fontFamily: 'Dubai', fontSize: 14, height: 1.8, color: Color(0xFF1E2822)),
                              ),
                              const SizedBox(height: 6),
                              Text(
                                '✨ الفضل: ${zk['virtue']}',
                                style: const TextStyle(fontFamily: 'Dubai', fontSize: 11.5, color: Color(0xFFB78103)),
                              ),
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
        ),
      ),
    );
  }

  // 3. TAB: الصلاة والقبلة
  Widget _buildPrayerQiblaTab() {
    final prayers = _prayersList;

    return SingleChildScrollView(
      padding: const EdgeInsets.all(16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          // Next Prayer Card
          Container(
            padding: const EdgeInsets.all(20),
            decoration: BoxDecoration(
              gradient: const LinearGradient(
                colors: [Color(0xFF00875A), Color(0xFF004D33)],
              ),
              borderRadius: BorderRadius.circular(20),
              boxShadow: [
                BoxShadow(color: AppColors.primary.withOpacity(0.3), blurRadius: 12),
              ],
            ),
            child: Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text('الموقع: $_prayerCityLabel', style: const TextStyle(fontFamily: 'Dubai', color: Colors.white70, fontSize: 11.5)),
                      const SizedBox(height: 2),
                      Text(_nextPrayerTitle, style: const TextStyle(fontFamily: 'Dubai', fontSize: 18, fontWeight: FontWeight.bold, color: Colors.white)),
                      const SizedBox(height: 4),
                      Text(
                        _isLoadingPrayers ? 'جاري تحديث المواقيت...' : _nextPrayerRemaining,
                        style: const TextStyle(fontFamily: 'Dubai', fontSize: 12, color: AppColors.gold, fontWeight: FontWeight.bold),
                      ),
                    ],
                  ),
                ),
                const Icon(Icons.mosque, color: Colors.white, size: 48),
              ],
            ),
          ),
          const SizedBox(height: 10),
          OutlinedButton.icon(
            style: OutlinedButton.styleFrom(
              foregroundColor: const Color(0xFF00875A),
              side: const BorderSide(color: Color(0xFF00875A)),
              padding: const EdgeInsets.symmetric(vertical: 11),
              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
            ),
            onPressed: _showAdhanSettingsSheet,
            icon: const Icon(Icons.tune_rounded, size: 18),
            label: const Text(
              'إعدادات المؤذن (البلد، المدينة، طريقة الحساب، وتعديل المواقيت)',
              style: TextStyle(fontFamily: 'Dubai', fontWeight: FontWeight.bold, fontSize: 12),
            ),
          ),
          const SizedBox(height: 14),

          // Prayer Times Grid
          Container(
            padding: const EdgeInsets.all(14),
            decoration: BoxDecoration(
              color: Colors.white,
              borderRadius: BorderRadius.circular(16),
              border: Border.all(color: const Color(0xFFE2E0C8)),
            ),
            child: Column(
              children: prayers.map((p) {
                final isNext = p['next'] == true;
                return Container(
                  padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
                  margin: const EdgeInsets.only(bottom: 6),
                  decoration: BoxDecoration(
                    color: isNext ? const Color(0xFFEEF6F1) : Colors.transparent,
                    borderRadius: BorderRadius.circular(10),
                  ),
                  child: Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      Row(
                        children: [
                          Icon(
                            isNext ? Icons.notifications_active : Icons.access_time,
                            size: 18,
                            color: isNext ? AppColors.primary : Colors.grey,
                          ),
                          const SizedBox(width: 10),
                          Text(
                            p['name'] as String,
                            style: TextStyle(
                              fontFamily: 'Dubai',
                              fontWeight: isNext ? FontWeight.bold : FontWeight.w500,
                              fontSize: 14,
                              color: isNext ? AppColors.primary : Colors.black87,
                            ),
                          ),
                        ],
                      ),
                      Text(
                        p['time'] as String,
                        style: TextStyle(
                          fontFamily: 'Dubai',
                          fontWeight: FontWeight.bold,
                          fontSize: 14,
                          color: isNext ? AppColors.primary : Colors.black87,
                        ),
                      ),
                    ],
                  ),
                );
              }).toList(),
            ),
          ),
          const SizedBox(height: 16),

          // Qibla Compass Card + Automatic Adhan Permissions & Audio Player
          Container(
            padding: const EdgeInsets.all(18),
            decoration: BoxDecoration(
              color: Colors.white,
              borderRadius: BorderRadius.circular(20),
              border: Border.all(color: const Color(0xFFE2E0C8)),
            ),
            child: Builder(
              builder: (_) {
                final double qiblaDeg = _computeQiblaDegrees(_adhanCity);
                return Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    // 1. بطاقة إذن وجدولة صوت الأذان التلقائي في مواقيت الصلاة
                    Container(
                      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
                      decoration: BoxDecoration(
                        color: const Color(0xFFF3F8F5),
                        borderRadius: BorderRadius.circular(14),
                        border: Border.all(color: const Color(0xFFC8E6C9)),
                      ),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          SwitchListTile(
                            contentPadding: EdgeInsets.zero,
                            dense: true,
                            activeColor: AppColors.primary,
                            title: const Text(
                              '🔊 تشغيل صوت الأذان تلقائياً في مواقيت الصلاة',
                              style: TextStyle(fontFamily: 'Dubai', fontWeight: FontWeight.bold, fontSize: 13.5),
                            ),
                            subtitle: Text(
                              kIsWeb
                                  ? 'التنبيه الصوتي التلقائي في الخلفية يعمل عبر تطبيق الأندرويد والآيفون'
                                  : (_autoAdhanEnabled && _adhanNotifGranted
                                      ? '✓ إذن الإشعارات وصوت الأذان مفعّل للصلوات الخمس يومياً'
                                      : 'اضغط لتفعيل إذن الإشعارات والمنبه الصوتي للأذان'),
                              style: TextStyle(
                                fontFamily: 'Dubai',
                                fontSize: 11.5,
                                color: (_autoAdhanEnabled && _adhanNotifGranted)
                                    ? const Color(0xFF00695C)
                                    : Colors.orange.shade900,
                              ),
                            ),
                            value: _autoAdhanEnabled,
                            onChanged: (val) async {
                              final prefs = await SharedPreferences.getInstance();
                              if (val) {
                                final perms = await NotificationService().requestAdhanPermissions();
                                if (!perms.notificationsGranted) {
                                  if (mounted) {
                                    AppFeedback.showError(
                                      context,
                                      'إذن صوت الأذان',
                                      'يرجى السماح بإذن الإشعارات من إعدادات الهاتف ليصدر صوت الأذان في وقته.',
                                    );
                                  }
                                  return;
                                }
                                await prefs.setBool('etqan_auto_adhan_enabled', true);
                                final count = await NotificationService().scheduleDailyAdhanNotifications(
                                  _prayersList,
                                  cityLabel: _prayerCityLabel,
                                  enabled: true,
                                );
                                if (mounted) {
                                  setState(() {
                                    _autoAdhanEnabled = true;
                                    _adhanNotifGranted = true;
                                  });
                                  AppFeedback.showSuccess(
                                    context,
                                    '🕌 تم تفعيل وجدولة صوت الأذان لـ $count صلوات يومياً بنجاح',
                                  );
                                }
                              } else {
                                await prefs.setBool('etqan_auto_adhan_enabled', false);
                                await NotificationService().scheduleDailyAdhanNotifications(
                                  _prayersList,
                                  cityLabel: _prayerCityLabel,
                                  enabled: false,
                                );
                                if (mounted) {
                                  setState(() => _autoAdhanEnabled = false);
                                }
                              }
                            },
                          ),
                          const SizedBox(height: 6),
                          SizedBox(
                            width: double.infinity,
                            child: ElevatedButton.icon(
                              style: ElevatedButton.styleFrom(
                                backgroundColor: _isPlayingAdhan ? Colors.redAccent : AppColors.primary,
                                foregroundColor: Colors.white,
                                shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                              ),
                              onPressed: _toggleAdhanSound,
                              icon: Icon(_isPlayingAdhan ? Icons.stop_rounded : Icons.volume_up_rounded),
                              label: Text(
                                _isPlayingAdhan ? 'إيقاف صوت الأذان' : 'تجربة صوت الأذان الآن 🔊',
                                style: const TextStyle(fontFamily: 'Dubai', fontWeight: FontWeight.bold),
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(height: 16),

                    // 2. بطاقة إذن الموقع الجغرافي (GPS) لضبط زاوية القبلة الحقيقية
                    Container(
                      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
                      decoration: BoxDecoration(
                        color: _hasExactGps ? const Color(0xFFE8F5E9) : const Color(0xFFFFF8E1),
                        borderRadius: BorderRadius.circular(12),
                        border: Border.all(
                          color: _hasExactGps ? const Color(0xFF81C784) : const Color(0xFFFFD54F),
                        ),
                      ),
                      child: Row(
                        children: [
                          Icon(
                            _hasExactGps ? Icons.my_location_rounded : Icons.location_searching_rounded,
                            color: _hasExactGps ? const Color(0xFF00875A) : Colors.orange.shade800,
                            size: 20,
                          ),
                          const SizedBox(width: 8),
                          Expanded(
                            child: Text(
                              _hasExactGps && _cityLat != null && _cityLng != null
                                  ? 'موقعك الدقيق مفعل (${_cityLat!.toStringAsFixed(3)}°, ${_cityLng!.toStringAsFixed(3)}°)'
                                  : 'فعّل إذن الموقع (GPS) لحساب زاوية القبلة الدقيقة لمكانك الحالي',
                              style: TextStyle(
                                fontFamily: 'Dubai',
                                fontSize: 11.8,
                                fontWeight: FontWeight.bold,
                                color: _hasExactGps ? const Color(0xFF1B5E20) : const Color(0xFF795548),
                              ),
                            ),
                          ),
                          TextButton.icon(
                            style: TextButton.styleFrom(
                              foregroundColor: const Color(0xFF00875A),
                              padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                            ),
                            onPressed: _isLocatingGps ? null : () => _requestGpsLocation(userInitiated: true),
                            icon: _isLocatingGps
                                ? const SizedBox(
                                    width: 14,
                                    height: 14,
                                    child: CircularProgressIndicator(strokeWidth: 2, color: Color(0xFF00875A)),
                                  )
                                : const Icon(Icons.gps_fixed_rounded, size: 16),
                            label: Text(
                              _hasExactGps ? 'تحديث' : 'تحديد موقعي',
                              style: const TextStyle(fontFamily: 'Dubai', fontWeight: FontWeight.bold, fontSize: 12),
                            ),
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(height: 14),

                    Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        const Text('بوصلة اتجاه القبلة:', style: TextStyle(fontFamily: 'Dubai', fontWeight: FontWeight.bold, fontSize: 15)),
                        Text(
                          '${qiblaDeg.toStringAsFixed(1)}° من الشمال',
                          style: const TextStyle(fontFamily: 'Dubai', fontSize: 12.5, color: AppColors.primary, fontWeight: FontWeight.bold),
                        ),
                      ],
                    ),
                    const SizedBox(height: 14),
                    StreamBuilder<CompassEvent>(
                      stream: kIsWeb ? null : FlutterCompass.events,
                      builder: (context, snapshot) {
                        final double? rawHeading = snapshot.data?.heading;
                        double? trueHeading;
                        if (rawHeading != null && !rawHeading.isNaN) {
                          final normMag = ((rawHeading % 360) + 360) % 360;
                          final decl = _estimateMagneticDeclination();
                          final candidate = (normMag + decl + 360) % 360;
                          if (_smoothedHeading == null) {
                            _smoothedHeading = candidate;
                          } else {
                            // Circular low-pass filter to eliminate sensor jitter
                            final prevRad = _smoothedHeading! * math.pi / 180;
                            final curRad = candidate * math.pi / 180;
                            final sinAvg = 0.72 * math.sin(prevRad) + 0.28 * math.sin(curRad);
                            final cosAvg = 0.72 * math.cos(prevRad) + 0.28 * math.cos(curRad);
                            _smoothedHeading = (math.atan2(sinAvg, cosAvg) * 180 / math.pi + 360) % 360;
                          }
                          trueHeading = _smoothedHeading;
                        }

                        final double? deltaDeg = trueHeading != null
                            ? (((qiblaDeg - trueHeading + 540) % 360) - 180)
                            : null;
                        final bool isAligned = deltaDeg != null && deltaDeg.abs() <= 6.0;
                        if (isAligned && !_wasAlignedToQibla) {
                          _wasAlignedToQibla = true;
                          HapticFeedback.selectionClick();
                        } else if (!isAligned && _wasAlignedToQibla) {
                          _wasAlignedToQibla = false;
                        }

                        final double dialAngle = trueHeading != null ? (-trueHeading * math.pi / 180) : 0.0;
                        final double qiblaAngle = ((trueHeading != null ? (qiblaDeg - trueHeading) : qiblaDeg) * math.pi / 180);

                        return Column(
                          children: [
                            Center(
                              child: AnimatedContainer(
                                duration: const Duration(milliseconds: 220),
                                width: 195,
                                height: 195,
                                decoration: BoxDecoration(
                                  shape: BoxShape.circle,
                                  border: Border.all(
                                    color: isAligned ? const Color(0xFF00A86B) : AppColors.gold,
                                    width: isAligned ? 4.5 : 3,
                                  ),
                                  color: isAligned ? const Color(0xFFE8F8F0) : const Color(0xFFFAF9EE),
                                  boxShadow: isAligned
                                      ? [
                                          BoxShadow(
                                            color: const Color(0xFF00875A).withValues(alpha: 0.28),
                                            blurRadius: 18,
                                            spreadRadius: 2,
                                          ),
                                        ]
                                      : null,
                                ),
                                child: Directionality(
                                  textDirection: TextDirection.ltr,
                                  child: Stack(
                                    alignment: Alignment.center,
                                    children: [
                                      // مؤشر أعلى الهاتف الثابت
                                      Positioned(
                                        top: 2,
                                        child: Icon(
                                          Icons.arrow_drop_down_rounded,
                                          color: isAligned ? const Color(0xFF00875A) : Colors.redAccent,
                                          size: 26,
                                        ),
                                      ),
                                      // قرص الجهات الأصلية (ش = 0°، ق = 90° يمين، ج = 180°، غ = 270° يسار)
                                      Transform.rotate(
                                        angle: dialAngle,
                                        child: const SizedBox(
                                          width: 178,
                                          height: 178,
                                          child: Stack(
                                            alignment: Alignment.center,
                                            children: [
                                              Positioned(top: 10, child: Text('ش', style: TextStyle(fontSize: 13, fontWeight: FontWeight.bold, color: Colors.redAccent))),
                                              Positioned(bottom: 10, child: Text('ج', style: TextStyle(fontSize: 12, fontWeight: FontWeight.bold, color: Colors.black54))),
                                              Positioned(left: 10, child: Text('غ', style: TextStyle(fontSize: 12, fontWeight: FontWeight.bold, color: Colors.black54))),
                                              Positioned(right: 10, child: Text('ق', style: TextStyle(fontSize: 12, fontWeight: FontWeight.bold, color: Colors.black54))),
                                            ],
                                          ),
                                        ),
                                      ),
                                      // إبرة القبلة تشير مباشرة نحو الكعبة المشرفة
                                      Transform.rotate(
                                        angle: qiblaAngle,
                                        child: SizedBox(
                                          width: 150,
                                          height: 150,
                                          child: Column(
                                            mainAxisAlignment: MainAxisAlignment.start,
                                            children: [
                                              const SizedBox(height: 10),
                                              const Text('🕋', style: TextStyle(fontSize: 22)),
                                              Icon(
                                                Icons.north_rounded,
                                                color: isAligned ? const Color(0xFF00875A) : const Color(0xFFB78103),
                                                size: 38,
                                              ),
                                            ],
                                          ),
                                        ),
                                      ),
                                      Container(
                                        width: 12,
                                        height: 12,
                                        decoration: BoxDecoration(
                                          shape: BoxShape.circle,
                                          color: isAligned ? const Color(0xFF00875A) : AppColors.gold,
                                        ),
                                      ),
                                    ],
                                  ),
                                ),
                              ),
                            ),
                            const SizedBox(height: 12),
                            if (trueHeading == null)
                              Text(
                                kIsWeb
                                    ? 'ℹ️ المتصفح على الكمبيوتر لا يحتوي على بوصلة مغناطيسية — افتح التطبيق على الموبايل لتوجيه البوصلة حياً (زاوية القبلة لموقعك: ${qiblaDeg.toStringAsFixed(1)}° من الشمال).'
                                    : 'ℹ️ ضع الهاتف بشكل مستوٍ بعيداً عن المعادن وحرّكه على شكل رقم (8) لمعايرة البوصلة — زاوية القبلة لموقعك: ${qiblaDeg.toStringAsFixed(1)}°.',
                                textAlign: TextAlign.center,
                                style: const TextStyle(fontFamily: 'Dubai', fontSize: 12, color: Colors.black54),
                              )
                            else if (isAligned)
                              Container(
                                padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 6),
                                decoration: BoxDecoration(
                                  color: const Color(0xFFE8F5E9),
                                  borderRadius: BorderRadius.circular(12),
                                ),
                                child: const Text(
                                  '🕋 ممتاز! هاتفك متجه الآن نحو القبلة الصحيحة',
                                  textAlign: TextAlign.center,
                                  style: TextStyle(
                                    fontFamily: 'Dubai',
                                    fontSize: 13,
                                    fontWeight: FontWeight.bold,
                                    color: Color(0xFF00875A),
                                  ),
                                ),
                              )
                            else
                              Text(
                                deltaDeg! > 0
                                    ? '↪️ أدر هاتفك إلى اليمين بمقدار ${deltaDeg.abs().toStringAsFixed(0)}° حتى تشير الكعبة للأعلى'
                                    : '↩️ أدر هاتفك إلى اليسار بمقدار ${deltaDeg.abs().toStringAsFixed(0)}° حتى تشير الكعبة للأعلى',
                                textAlign: TextAlign.center,
                                style: const TextStyle(
                                  fontFamily: 'Dubai',
                                  fontSize: 12.5,
                                  fontWeight: FontWeight.bold,
                                  color: Color(0xFF37474F),
                                ),
                              ),
                          ],
                        );
                      },
                    ),
                  ],
                );
              },
            ),
          ),
        ],
      ),
    );
  }

  Future<void> _toggleAdhanSound() async {
    if (_isPlayingAdhan) {
      await _adhanPlayer.stop();
      if (mounted) setState(() => _isPlayingAdhan = false);
      return;
    }
    try {
      await NotificationService().requestAdhanPermissions();
      await _adhanPlayer.play(AssetSource('audio/adhan_sound.mp3'));
      if (mounted) setState(() => _isPlayingAdhan = true);
      await NotificationService().showInstantNotification(
        id: 991,
        title: 'أذان الصلاة 🕌',
        body: 'حان الآن موعد الأذان حسب توقيت $_prayerCityLabel',
      );
    } catch (_) {
      try {
        await _adhanPlayer.play(UrlSource('https://www.islamcan.com/audio/adhan/azan1.mp3'));
        if (mounted) setState(() => _isPlayingAdhan = true);
      } catch (e) {
        if (mounted) AppFeedback.showError(context, 'تشغيل الأذان', e);
      }
    }
  }

  /// تعويض الانحراف المغناطيسي التقريبي بين الشمال المغناطيسي والشمال الجغرافي الحقيقي
  double _estimateMagneticDeclination() {
    final lat = _cityLat ?? 30.0444;
    final lng = _cityLng ?? 31.2357;
    if (lat >= 15.0 && lat <= 38.0 && lng >= 24.0 && lng <= 58.0) {
      return 4.6; // مصر والشام والجزيرة العربية (~+4.5° إلى +5° شرقاً)
    }
    if (lat >= 28.0 && lat <= 38.0 && lng >= -10.0 && lng < 24.0) {
      return 1.8; // المغرب العربي
    }
    return 0.0;
  }

  double _computeQiblaDegrees(String city) {
    const coords = <String, List<double>>{
      'Cairo': [30.0444, 31.2357],
      'Suez': [29.9668, 32.5498],
      'Alexandria': [31.2001, 29.9187],
      'Riyadh': [24.7136, 46.6753],
      'Mecca': [21.422487, 39.826206],
      'Medina': [24.4672, 39.6111],
      'Jeddah': [21.5433, 39.1728],
      'Dubai': [25.2048, 55.2708],
      'Kuwait City': [29.3759, 47.9774],
      'Doha': [25.2854, 51.5310],
      'Manama': [26.2285, 50.5860],
      'Muscat': [23.5880, 58.3829],
      'Amman': [31.9454, 35.9284],
      'Rabat': [34.0209, -6.8416],
      'Algiers': [36.7538, 3.0588],
      'Tunis': [36.8065, 10.1815],
      'Baghdad': [33.3152, 44.3661],
      'Sanaa': [15.3694, 44.1910],
      'Casablanca': [33.5731, -7.5898],
      'Istanbul': [41.0082, 28.9784],
      'London': [51.5072, -0.1276],
      'New York': [40.7128, -74.0060],
    };
    final c = (_cityLat != null && _cityLng != null)
        ? [_cityLat!, _cityLng!]
        : (coords[city] ?? [30.0444, 31.2357]);
    final lat1 = c[0] * math.pi / 180;
    final lon1 = c[1] * math.pi / 180;
    // إحداثيات الكعبة المشرفة الدقيقة
    const lat2 = 21.422487 * math.pi / 180;
    const lon2 = 39.826206 * math.pi / 180;
    final dLon = lon2 - lon1;
    final y = math.sin(dLon) * math.cos(lat2);
    final x = math.cos(lat1) * math.sin(lat2) - math.sin(lat1) * math.cos(lat2) * math.cos(dLon);
    final deg = (math.atan2(y, x) * 180 / math.pi + 360) % 360;
    return deg;
  }
}
