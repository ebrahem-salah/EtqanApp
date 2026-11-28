class ReviewDivisionItem {
  final int number;
  final int categoryId;
  final String badge;
  final String title;
  final String subtitle;
  final String autoCircleTitle;

  const ReviewDivisionItem({
    required this.number,
    required this.categoryId,
    required this.badge,
    required this.title,
    required this.subtitle,
    required this.autoCircleTitle,
  });
}

/// خريطة الربط الدقيقة بين أسماء الأقسام في التطبيق ومعرفات التصنيف الحقيقية على الخادم (Laravel API)
class CategoryMapping {
  /// الأجزاء الثلاثون تحت قسم المراجعة (#24)
  static const List<ReviewDivisionItem> thirtyJuzParts = [
    ReviewDivisionItem(number: 1, categoryId: 166, badge: '1', title: 'الجزء الأول', subtitle: 'من الفاتحة إلى البقرة (141) — الم', autoCircleTitle: 'مراجعة الجزء الأول'),
    ReviewDivisionItem(number: 2, categoryId: 167, badge: '2', title: 'الجزء الثاني', subtitle: 'البقرة (142 - 252) — سيقول', autoCircleTitle: 'مراجعة الجزء الثاني'),
    ReviewDivisionItem(number: 3, categoryId: 168, badge: '3', title: 'الجزء الثالث', subtitle: 'البقرة (253) إلى آل عمران (92) — تلك الرسل', autoCircleTitle: 'مراجعة الجزء الثالث'),
    ReviewDivisionItem(number: 4, categoryId: 169, badge: '4', title: 'الجزء الرابع', subtitle: 'آل عمران (93) إلى النساء (23) — لن تنالوا', autoCircleTitle: 'مراجعة الجزء الرابع'),
    ReviewDivisionItem(number: 5, categoryId: 170, badge: '5', title: 'الجزء الخامس', subtitle: 'النساء (24 - 147) — والمحصنات', autoCircleTitle: 'مراجعة الجزء الخامس'),
    ReviewDivisionItem(number: 6, categoryId: 171, badge: '6', title: 'الجزء السادس', subtitle: 'النساء (148) إلى المائدة (81) — لا يحب الله', autoCircleTitle: 'مراجعة الجزء السادس'),
    ReviewDivisionItem(number: 7, categoryId: 172, badge: '7', title: 'الجزء السابع', subtitle: 'المائدة (82) إلى الأنعام (110) — وإذا سمعوا', autoCircleTitle: 'مراجعة الجزء السابع'),
    ReviewDivisionItem(number: 8, categoryId: 173, badge: '8', title: 'الجزء الثامن', subtitle: 'الأنعام (111) إلى الأعراف (87) — ولو أننا', autoCircleTitle: 'مراجعة الجزء الثامن'),
    ReviewDivisionItem(number: 9, categoryId: 174, badge: '9', title: 'الجزء التاسع', subtitle: 'الأعراف (88) إلى الأنفال (40) — قال الملأ', autoCircleTitle: 'مراجعة الجزء التاسع'),
    ReviewDivisionItem(number: 10, categoryId: 175, badge: '10', title: 'الجزء العاشر', subtitle: 'الأنفال (41) إلى التوبة (92) — واعلموا', autoCircleTitle: 'مراجعة الجزء العاشر'),
    ReviewDivisionItem(number: 11, categoryId: 176, badge: '11', title: 'الجزء الحادي عشر', subtitle: 'التوبة (93) إلى هود (5) — يعتذرون', autoCircleTitle: 'مراجعة الجزء الحادي عشر'),
    ReviewDivisionItem(number: 12, categoryId: 177, badge: '12', title: 'الجزء الثاني عشر', subtitle: 'هود (6) إلى يوسف (52) — وما من دابة', autoCircleTitle: 'مراجعة الجزء الثاني عشر'),
    ReviewDivisionItem(number: 13, categoryId: 178, badge: '13', title: 'الجزء الثالث عشر', subtitle: 'يوسف (53) إلى نهاية إبراهيم — وما أبرئ', autoCircleTitle: 'مراجعة الجزء الثالث عشر'),
    ReviewDivisionItem(number: 14, categoryId: 179, badge: '14', title: 'الجزء الرابع عشر', subtitle: 'من الحجر إلى نهاية النحل — ربما', autoCircleTitle: 'مراجعة الجزء الرابع عشر'),
    ReviewDivisionItem(number: 15, categoryId: 180, badge: '15', title: 'الجزء الخامس عشر', subtitle: 'الإسراء إلى الكهف (74) — سبحان الذي', autoCircleTitle: 'مراجعة الجزء الخامس عشر'),
    ReviewDivisionItem(number: 16, categoryId: 181, badge: '16', title: 'الجزء السادس عشر', subtitle: 'الكهف (75) إلى نهاية طه — قال ألم', autoCircleTitle: 'مراجعة الجزء السادس عشر'),
    ReviewDivisionItem(number: 17, categoryId: 182, badge: '17', title: 'الجزء السابع عشر', subtitle: 'من الأنبياء إلى نهاية الحج — اقترب', autoCircleTitle: 'مراجعة الجزء السابع عشر'),
    ReviewDivisionItem(number: 18, categoryId: 183, badge: '18', title: 'الجزء الثامن عشر', subtitle: 'المؤمنون إلى الفرقان (20) — قد أفلح', autoCircleTitle: 'مراجعة الجزء الثامن عشر'),
    ReviewDivisionItem(number: 19, categoryId: 184, badge: '19', title: 'الجزء التاسع عشر', subtitle: 'الفرقان (21) إلى النمل (55) — وقال الذين', autoCircleTitle: 'مراجعة الجزء التاسع عشر'),
    ReviewDivisionItem(number: 20, categoryId: 185, badge: '20', title: 'الجزء العشرون', subtitle: 'النمل (56) إلى العنكبوت (45) — أمن خلق', autoCircleTitle: 'مراجعة الجزء العشرون'),
    ReviewDivisionItem(number: 21, categoryId: 186, badge: '21', title: 'الجزء الحادي والعشرون', subtitle: 'العنكبوت (46) إلى الأحزاب (30) — اتل ما أوحي', autoCircleTitle: 'مراجعة الجزء الحادي والعشرون'),
    ReviewDivisionItem(number: 22, categoryId: 187, badge: '22', title: 'الجزء الثاني والعشرون', subtitle: 'الأحزاب (31) إلى يس (27) — ومن يقنت', autoCircleTitle: 'مراجعة الجزء الثاني والعشرون'),
    ReviewDivisionItem(number: 23, categoryId: 188, badge: '23', title: 'الجزء الثالث والعشرون', subtitle: 'يس (28) إلى الزمر (31) — وما لي', autoCircleTitle: 'مراجعة الجزء الثالث والعشرون'),
    ReviewDivisionItem(number: 24, categoryId: 189, badge: '24', title: 'الجزء الرابع والعشرون', subtitle: 'الزمر (32) إلى فصلت (46) — فمن أظلم', autoCircleTitle: 'مراجعة الجزء الرابع والعشرون'),
    ReviewDivisionItem(number: 25, categoryId: 190, badge: '25', title: 'الجزء الخامس والعشرون', subtitle: 'فصلت (47) إلى نهاية الجاثية — إليه يرد', autoCircleTitle: 'مراجعة الجزء الخامس والعشرون'),
    ReviewDivisionItem(number: 26, categoryId: 191, badge: '26', title: 'الجزء السادس والعشرون', subtitle: 'الأحقاف إلى الذاريات (30) — حم', autoCircleTitle: 'مراجعة الجزء السادس والعشرون'),
    ReviewDivisionItem(number: 27, categoryId: 192, badge: '27', title: 'الجزء السابع والعشرون', subtitle: 'الذاريات (31) إلى نهاية الحديد — قال فما خطبكم', autoCircleTitle: 'مراجعة الجزء السابع والعشرون'),
    ReviewDivisionItem(number: 28, categoryId: 193, badge: '28', title: 'الجزء الثامن والعشرون', subtitle: 'المجادلة إلى نهاية التحريم — قد سمع', autoCircleTitle: 'مراجعة الجزء الثامن والعشرون'),
    ReviewDivisionItem(number: 29, categoryId: 194, badge: '29', title: 'الجزء التاسع والعشرون', subtitle: 'الملك إلى نهاية المرسلات — تبارك', autoCircleTitle: 'مراجعة الجزء التاسع والعشرون'),
    ReviewDivisionItem(number: 30, categoryId: 195, badge: '30', title: 'الجزء الثلاثون', subtitle: 'من النبأ إلى نهاية الناس — عم', autoCircleTitle: 'مراجعة الجزء الثلاثون'),
  ];

  /// أحزاب الصحابة السبعة تحت قسم فمي بشوق (#117)
  static const List<ReviewDivisionItem> famiBishawqParts = [
    ReviewDivisionItem(number: 1, categoryId: 196, badge: 'ف', title: 'الحزب الأول (ف)', subtitle: 'من سورة الفاتحة إلى نهاية سورة النساء', autoCircleTitle: 'فمي بشوق (ف): من الفاتحة إلى النساء'),
    ReviewDivisionItem(number: 2, categoryId: 197, badge: 'م', title: 'الحزب الثاني (م)', subtitle: 'من سورة المائدة إلى نهاية سورة التوبة', autoCircleTitle: 'فمي بشوق (م): من المائدة إلى التوبة'),
    ReviewDivisionItem(number: 3, categoryId: 198, badge: 'ي', title: 'الحزب الثالث (ي)', subtitle: 'من سورة يونس إلى نهاية سورة النحل', autoCircleTitle: 'فمي بشوق (ي): من يونس إلى النحل'),
    ReviewDivisionItem(number: 4, categoryId: 199, badge: 'ب', title: 'الحزب الرابع (ب)', subtitle: 'من سورة الإسراء إلى نهاية سورة الفرقان', autoCircleTitle: 'فمي بشوق (ب): من الإسراء إلى الفرقان'),
    ReviewDivisionItem(number: 5, categoryId: 200, badge: 'ش', title: 'الحزب الخامس (ش)', subtitle: 'من سورة الشعراء إلى نهاية سورة يس', autoCircleTitle: 'فمي بشوق (ش): من الشعراء إلى يس'),
    ReviewDivisionItem(number: 6, categoryId: 201, badge: 'و', title: 'الحزب السادس (و)', subtitle: 'من سورة الصافات إلى نهاية سورة الحجرات', autoCircleTitle: 'فمي بشوق (و): من الصافات إلى الحجرات'),
    ReviewDivisionItem(number: 7, categoryId: 202, badge: 'ق', title: 'الحزب السابع (ق)', subtitle: 'من سورة ق إلى نهاية سورة الناس', autoCircleTitle: 'فمي بشوق (ق): من ق إلى الناس'),
  ];

  /// الخريطة الهرمية: القسم الرئيسي -> { القسم الفرعي : server_category_id }
  static const Map<String, Map<String, int>> subCategoryIds = {
    'تعليم الحروف والقاعدة النورانية': {
      'المستوى الأول': 6,
      'المستوى الأول: الحروف المفردة': 6,
      'المستوى الأول (الحروف المفردة)': 6,
      'المستوى الثاني': 7,
      'المستوى الثاني: الحروف المركبة': 7,
      'المستوى الثاني (الحروف المركبة)': 7,
      'المستوى الثاني (المركبة والمدود)': 7,
      'المستوى الثالث': 8,
      'المستوى الثالث: أحكام التجويد': 8,
      'المستوى الثالث (أحكام التجويد)': 8,
    },
    'القرآن الكريم': {
      'الحفظ (الصغار)': 22,
      'الصغار': 22,
      'الحفظ (الكبار)': 23,
      'الكبار': 23,
      'المراجعة (فمي بشوق)': 117,
      'فمي بشوق': 117,
      'الحزب الأول (ف)': 196,
      'الحزب الأول (ف): من الفاتحة إلى النساء': 196,
      'الحزب الثاني (م)': 197,
      'الحزب الثاني (م): من المائدة إلى التوبة': 197,
      'الحزب الثالث (ي)': 198,
      'الحزب الثالث (ي): من يونس إلى النحل': 198,
      'الحزب الرابع (ب)': 199,
      'الحزب الرابع (ب): من الإسراء إلى الفرقان': 199,
      'الحزب الخامس (ش)': 200,
      'الحزب الخامس (ش): من الشعراء إلى يس': 200,
      'الحزب السادس (و)': 201,
      'الحزب السادس (و): من الصافات إلى الحجرات': 201,
      'الحزب السابع (ق)': 202,
      'الحزب السابع (ق): من ق إلى الناس': 202,
      'المراجعة (ثلاثون جزء)': 24,
      'المراجعة (30 جزء)': 24,
      'المراجعة': 24,
      'الجزء الأول': 166,
      'الجزء الثاني': 167,
      'الجزء الثالث': 168,
      'الجزء الرابع': 169,
      'الجزء الخامس': 170,
      'الجزء السادس': 171,
      'الجزء السابع': 172,
      'الجزء الثامن': 173,
      'الجزء التاسع': 174,
      'الجزء العاشر': 175,
      'الجزء الحادي عشر': 176,
      'الجزء الثاني عشر': 177,
      'الجزء الثالث عشر': 178,
      'الجزء الرابع عشر': 179,
      'الجزء الخامس عشر': 180,
      'الجزء السادس عشر': 181,
      'الجزء السابع عشر': 182,
      'الجزء الثامن عشر': 183,
      'الجزء التاسع عشر': 184,
      'الجزء العشرون': 185,
      'الجزء الحادي والعشرون': 186,
      'الجزء الثاني والعشرون': 187,
      'الجزء الثالث والعشرون': 188,
      'الجزء الرابع والعشرون': 189,
      'الجزء الخامس والعشرون': 190,
      'الجزء السادس والعشرون': 191,
      'الجزء السابع والعشرون': 192,
      'الجزء الثامن والعشرون': 193,
      'الجزء التاسع والعشرون': 194,
      'الجزء الثلاثون': 195,
      'التجويد': 118,
      'التجويد ومخارج الحروف': 118,
      'المدارسة': 119,
      'المدارسة والتدبر': 119,
      'المقرأة': 120,
      'المقرأة الجماعية': 120,
      'علوم القرآن': 121,
      'القراءات العشر': 122,
      'المقامات الصوتية': 123,
      'التفسير': 124,
      'التفسير القرآني': 124,
      'القراءة بالإسناد': 125,
      'القراءة بالإسناد المتصل': 125,
    },
    'مقرأة إهداء الثواب': {
      'رجال': 126,
      'نساء': 127,
      'ختمة إهداء الوالدين': 3,
      'ختمة إهداء ثواب للوالدين': 3,
      'ختمة إهداء المتوفين': 3,
      'ختمة المتوفين': 3,
      'ختمة إهداء ثواب لمتوفى': 3,
      'ختمة إهداء عامة': 3,
      'ختمة عامة': 3,
      'مقرأة عامة لإهداء الثواب': 3,
      'إهداء المرضى وتفريج الكرب': 3,
      'إهداء المرضى': 3,
      'ختمة إهداء ثواب لمريض': 3,
    },
    'السنة النبوية': {
      'الحفظ (الصغار)': 129,
      'الصغار': 129,
      'الحفظ (الكبار)': 130,
      'الكبار': 130,
      'علوم الحديث': 131,
      'علوم الحديث ومصطلحه': 131,
      'شروح الأحاديث': 132,
      'شروح الأحاديث النبوية': 132,
      'الإقراء لكتب السنة': 133,
      'الإقراء لكتب السنة المعتمدة': 133,
      'القراءة بالإسناد': 134,
      'القراءة بالإسناد المتصل': 134,
    },
    'علوم أخرى': {
      'الفقه': 137,
      'الفقه الإسلامي': 137,
      'الفقه الإسلامي الميسر': 137,
      'السيرة': 138,
      'السيرة النبوية': 138,
      'السيرة النبوية والتاريخ': 138,
      'العقيدة': 139,
      'العقيدة الإسلامية': 139,
      'العقيدة الإسلامية الصافية': 139,
      'الرقائق': 140,
      'الرقائق والتزكية': 140,
      'الرقائق والتزكية الإيمانية': 140,
    },
    'الفتاوى': {
      'فتاوى دار الإفتاء الإلكترونية': 142,
      'فتاوى مباشرة': 143,
      'جلسات الفتاوى المباشرة': 143,
      'فتاوى مؤرشفة': 144,
      'الفتاوى المؤرشفة والبحث': 144,
    },
    'الرقية الشرعية': {
      'رقية مباشرة': 146,
      'جلسات رقية شرعية مباشرة': 146,
      'الراقي د. محمد كمال بو حسين': 147,
      'الراقي د. أحمد عبد المنعم': 148,
      'أذكار الصباح والمساء والتحصين': 145,
      'أذكار وتحصينات': 145,
      'جلسة رقية خاصة': 146,
    },
    'الطفل المسلم': {
      'قصص': 151,
      'قصص الأنبياء للصغار': 151,
      'آداب': 152,
      'آداب وأخلاق إسلامية': 152,
      'آداب وأخلاق الطفل المسلم': 152,
      'أحاديث وأذكار': 153,
      'أحاديث وأذكار الطفل': 153,
      'أحاديث وأذكار الطفل اليومية': 153,
    },
    'المرأة المسلمة': {
      'أحكام': 155,
      'أحكام فقهية خاصة بالمرأة': 155,
      'آداب': 156,
      'آداب وسير أمهات المؤمنين': 156,
      'أعمال منزلية': 157,
      'أعمال وبركات البيت المسلم': 157,
    },
  };

  /// معرفات الأقسام الرئيسية
  static const Map<String, int> mainCategoryIds = {
    'تعليم الحروف والقاعدة النورانية': 1,
    'القرآن الكريم': 2,
    'مقرأة إهداء الثواب': 3,
    'السنة النبوية': 4,
    'علوم أخرى': 17,
    'الفتاوى': 141,
    'الرقية الشرعية': 145,
    'الطفل المسلم': 150,
    'المرأة المسلمة': 154,
    'قسم الفقه': 158,
    'قسم الابتهال': 162,
  };

  /// إرجاع معرف التصنيف الحقيقي للخادم بناءً على القسم الرئيسي والفرعي
  static int resolveCategoryId(String mainSection, [String? subSection]) {
    if (subSection != null && subCategoryIds[mainSection] != null) {
      final exact = subCategoryIds[mainSection]![subSection];
      if (exact != null) return exact;

      // بحث جزئي مرن
      for (final entry in subCategoryIds[mainSection]!.entries) {
        if (subSection.contains(entry.key) || entry.key.contains(subSection)) {
          return entry.value;
        }
      }
    }
    return mainCategoryIds[mainSection] ?? 2;
  }

  /// إرجاع قائمة المعرفات المقبولة لقسم فرعي معين (شاملاً القسم الأب عند الحاجة)
  static Set<int> acceptedIdsFor(String mainSection, String subSection) {
    if (subSection == 'المراجعة (ثلاثون جزء)' || subSection == 'المراجعة (30 جزء)') {
      return {24, ...thirtyJuzParts.map((p) => p.categoryId)};
    }
    if (subSection == 'المراجعة (فمي بشوق)' || subSection == 'فمي بشوق') {
      return {117, ...famiBishawqParts.map((p) => p.categoryId)};
    }
    final id = resolveCategoryId(mainSection, subSection);
    return {id};
  }

  /// التحقق هل الحلقة القادمة من السيرفر تنتمي إلى القسم الرئيسي/الفرعي المحدد
  static bool matchesClass(
    Map<String, dynamic> cls, {
    required String mainSection,
    required String subSection,
  }) {
    final accepted = acceptedIdsFor(mainSection, subSection);
    final catObj = cls['category'];
    final clsCatId = cls['category_id'] is int
        ? cls['category_id'] as int
        : int.tryParse('${cls['category_id'] ?? catObj?['id'] ?? ''}');
    final parentId = int.tryParse('${catObj?['parent_id'] ?? ''}');

    if (clsCatId != null && accepted.contains(clsCatId)) {
      return true;
    }
    if (subSection == 'المراجعة (ثلاثون جزء)' || subSection == 'المراجعة (30 جزء)') {
      if (parentId == 24 && clsCatId != 117) return true;
    }
    if (subSection == 'المراجعة (فمي بشوق)' || subSection == 'فمي بشوق') {
      if (parentId == 117) return true;
    }

    final clsCatName = catObj?['name']?.toString().trim() ?? '';
    if (clsCatName.isNotEmpty) {
      if (clsCatName == subSection ||
          subSection.contains(clsCatName) ||
          clsCatName.contains(subSection)) {
        // تحقق من عدم الخلط بين حفظ الصغار في القرآن وحفظ الصغار في السنة النبوية
        if (parentId == 128 && mainSection != 'السنة النبوية') return false;
        if (parentId == 21 && mainSection != 'القرآن الكريم') return false;
        return true;
      }
    }

    return false;
  }
}
