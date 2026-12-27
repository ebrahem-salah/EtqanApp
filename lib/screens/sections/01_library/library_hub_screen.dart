import 'package:flutter/material.dart';
import '../../../core/constants/app_colors.dart';
import '../../../core/network/api_client.dart';
import '../../library/book_reader_screen.dart';

class LibraryHubScreen extends StatefulWidget {
  final String? initialCategory;
  const LibraryHubScreen({super.key, this.initialCategory});

  @override
  State<LibraryHubScreen> createState() => _LibraryHubScreenState();
}

class _LibraryHubScreenState extends State<LibraryHubScreen> with SingleTickerProviderStateMixin {
  late TabController _tabController;
  final TextEditingController _searchController = TextEditingController();
  final ApiClient _apiClient = ApiClient();
  String _searchQuery = '';
  bool _isLoading = true;

  final List<String> _tabs = [
    'قسم المصاحف',
    'كتب التفسير',
    'كتب الحديث',
    'التجويد',
    'علوم أخرى',
  ];

  List<Map<String, dynamic>> _books = [];

  @override
  void initState() {
    super.initState();
    _tabController = TabController(length: _tabs.length, vsync: this);
    if (widget.initialCategory != null) {
      final idx = _tabs.indexOf(widget.initialCategory!);
      if (idx != -1) _tabController.index = idx;
    }
    _loadLiveBooks();
  }

  String _classifyHubCategory(String title) {
    final t = title.toLowerCase();
    if (t.contains('مصحف')) return 'قسم المصاحف';
    if (t.contains('تفسير') || t.contains('النبأ')) return 'كتب التفسير';
    if (t.contains('بخاري') ||
        t.contains('مسلم') ||
        t.contains('سنن') ||
        t.contains('ترمذي') ||
        t.contains('أربعين') ||
        t.contains('الاربعين') ||
        t.contains('لؤلؤ') ||
        t.contains('رياض')) {
      return 'كتب الحديث';
    }
    if (t.contains('تجويد') || t.contains('برهان') || t.contains('نورانية') || t.contains('جزرية') || t.contains('تحفة')) {
      return 'التجويد';
    }
    return 'علوم أخرى';
  }

  Future<void> _loadLiveBooks() async {
    setState(() => _isLoading = true);
    final List<Map<String, dynamic>> liveBooks = [];
    try {
      int page = 1;
      int lastPage = 1;
      do {
        final res = await _apiClient.getLibraryBooks(page: page);
        if (res.statusCode == 200 && res.data != null) {
          final List items = res.data['data'] ?? [];
          final meta = res.data['meta'];
          if (meta is Map && meta['last_page'] != null) {
            lastPage = int.tryParse('${meta['last_page']}') ?? 1;
          }
          for (final b in items) {
            final url = (b['url'] ?? '').toString().trim();
            if (url.contains('file-example_PDF')) continue;
            final title = (b['name_ar'] ?? b['name'] ?? 'كتاب إتقان').toString().trim();
            final pages = int.tryParse('${b['pages_count'] ?? 0}') ?? 0;
            final fileSize = (b['file_size'] ?? '').toString().trim();
            final cat = _classifyHubCategory(title);
            liveBooks.add({
              'id': b['id'],
              'title': title,
              'author': fileSize.isNotEmpty ? 'ملف PDF كامل • $fileSize' : 'بانتظار رفع ملف PDF من الإدارة',
              'category': cat,
              'pages': pages > 0 ? pages : 1,
              'url': url,
              'file_size': fileSize,
              'color': url.isNotEmpty ? const Color(0xFF00875A) : Colors.orange.shade700,
              'icon': cat == 'قسم المصاحف' ? '📖' : (cat == 'كتب الحديث' ? '🕌' : '📚'),
            });
          }
        } else {
          break;
        }
        page++;
      } while (page <= lastPage);

      liveBooks.sort((a, b) {
        final aHas = (a['url'] as String).isNotEmpty ? 0 : 1;
        final bHas = (b['url'] as String).isNotEmpty ? 0 : 1;
        return aHas.compareTo(bHas);
      });
    } catch (_) {}

    if (mounted) {
      setState(() {
        _books = [
          {
            'id': 101,
            'title': 'مصحف المدينة النبوية (برواية حفص)',
            'author': 'مجمع الملك فهد لطباعة المصحف الشريف',
            'category': 'قسم المصاحف',
            'pages': 604,
            'url': '',
            'file_size': '604 صفحة مصورة',
            'color': const Color(0xFF00875A),
            'icon': '📖',
          },
          ...liveBooks,
        ];
        _isLoading = false;
      });
    }
  }

  @override
  void dispose() {
    _tabController.dispose();
    _searchController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: const Color(0xFFF8F9FA),
      appBar: AppBar(
        title: const Text(
          'المكتبة الإلكترونية',
          style: TextStyle(fontFamily: 'Dubai', fontWeight: FontWeight.bold, fontSize: 18, color: Colors.white),
        ),
        centerTitle: true,
        backgroundColor: const Color(0xFF00875A),
        foregroundColor: Colors.white,
        iconTheme: const IconThemeData(color: Colors.white),
        elevation: 0,
        bottom: TabBar(
          controller: _tabController,
          isScrollable: true,
          indicatorColor: Colors.white,
          indicatorWeight: 3,
          labelColor: Colors.white,
          unselectedLabelColor: Colors.white70,
          labelStyle: const TextStyle(fontFamily: 'Dubai', fontWeight: FontWeight.bold, fontSize: 13),
          tabs: _tabs.map((t) => Tab(text: t)).toList(),
        ),
      ),
      body: Column(
        children: [
          // Search Bar
          Padding(
            padding: const EdgeInsets.all(14.0),
            child: TextField(
              controller: _searchController,
              onChanged: (val) => setState(() => _searchQuery = val.trim()),
              decoration: InputDecoration(
                hintText: 'ابحث في المصاحف، كتب التفسير، الحديث، التجويد...',
                hintStyle: TextStyle(fontFamily: 'Dubai', fontSize: 12, color: Colors.grey.shade500),
                prefixIcon: const Icon(Icons.search, color: Color(0xFF00875A)),
                suffixIcon: _searchQuery.isNotEmpty
                    ? IconButton(
                        icon: const Icon(Icons.clear, size: 18),
                        onPressed: () {
                          _searchController.clear();
                          setState(() => _searchQuery = '');
                        },
                      )
                    : null,
                filled: true,
                fillColor: Colors.white,
                contentPadding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
                border: OutlineInputBorder(borderRadius: BorderRadius.circular(14), borderSide: BorderSide(color: Colors.grey.shade300)),
                enabledBorder: OutlineInputBorder(borderRadius: BorderRadius.circular(14), borderSide: BorderSide(color: Colors.grey.shade200)),
              ),
            ),
          ),

          // Tabs Views
          Expanded(
            child: TabBarView(
              controller: _tabController,
              children: _tabs.map((category) {
                final filtered = _books.where((b) {
                  final matchCat = b['category'] == category;
                  if (_searchQuery.isEmpty) return matchCat;
                  final matchQuery = b['title'].toString().contains(_searchQuery) ||
                      b['author'].toString().contains(_searchQuery);
                  return matchCat && matchQuery;
                }).toList();

                if (_isLoading) {
                  return const Center(child: CircularProgressIndicator(color: Color(0xFF00875A)));
                }

                if (filtered.isEmpty) {
                  return Center(
                    child: Column(
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        Icon(Icons.menu_book_outlined, size: 48, color: Colors.grey.shade400),
                        const SizedBox(height: 10),
                        Text(
                          'لا توجد نتائج في $category',
                          style: TextStyle(fontFamily: 'Dubai', fontSize: 14, color: Colors.grey.shade600),
                        ),
                      ],
                    ),
                  );
                }

                return ListView.separated(
                  padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
                  itemCount: filtered.length,
                  separatorBuilder: (_, __) => const SizedBox(height: 12),
                  itemBuilder: (context, index) {
                    final book = filtered[index];
                    return _buildBookCard(book);
                  },
                );
              }).toList(),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildBookCard(Map<String, dynamic> book) {
    final Color color = book['color'] as Color;
    return Container(
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(16),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withOpacity(0.04),
            blurRadius: 10,
            offset: const Offset(0, 3),
          ),
        ],
      ),
      child: Material(
        color: Colors.transparent,
        child: InkWell(
          borderRadius: BorderRadius.circular(16),
          onTap: () {
            Navigator.of(context).push(
              MaterialPageRoute(
                builder: (_) => BookReaderScreen(book: book),
              ),
            );
          },
          child: Padding(
            padding: const EdgeInsets.all(14.0),
            child: Row(
              children: [
                // Book Icon Badge
                Container(
                  width: 58,
                  height: 76,
                  decoration: BoxDecoration(
                    color: color.withOpacity(0.12),
                    borderRadius: BorderRadius.circular(10),
                    border: Border.all(color: color.withOpacity(0.3)),
                  ),
                  child: Center(
                    child: Text(
                      book['icon'] ?? '📖',
                      style: const TextStyle(fontSize: 26),
                    ),
                  ),
                ),
                const SizedBox(width: 14),
                // Book Info
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        book['title'],
                        style: const TextStyle(
                          fontFamily: 'Dubai',
                          fontSize: 15,
                          fontWeight: FontWeight.bold,
                          color: Color(0xFF191919),
                        ),
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                      ),
                      const SizedBox(height: 4),
                      Text(
                        book['author'],
                        style: TextStyle(
                          fontFamily: 'Dubai',
                          fontSize: 12,
                          color: Colors.grey.shade600,
                        ),
                      ),
                      const SizedBox(height: 8),
                      Row(
                        children: [
                          Container(
                            padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
                            decoration: BoxDecoration(
                              color: color.withOpacity(0.1),
                              borderRadius: BorderRadius.circular(6),
                            ),
                            child: Text(
                              '${book['pages']} صفحة',
                              style: TextStyle(
                                fontFamily: 'Dubai',
                                fontSize: 11,
                                fontWeight: FontWeight.bold,
                                color: color,
                              ),
                            ),
                          ),
                          const Spacer(),
                          const Text(
                            'قراءة وتصفح',
                            style: TextStyle(
                              fontFamily: 'Dubai',
                              fontSize: 12,
                              fontWeight: FontWeight.bold,
                              color: Color(0xFF00875A),
                            ),
                          ),
                          const SizedBox(width: 4),
                          const Icon(Icons.arrow_forward_ios_rounded, size: 12, color: Color(0xFF00875A)),
                        ],
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
