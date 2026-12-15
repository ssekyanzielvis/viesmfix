import 'package:flutter/material.dart';
import 'package:url_launcher/url_launcher.dart';
import '../../../../services/api/multimedia_api_service.dart';
import '../models/multimedia_item_model.dart';

/// In-App Digital Reader (Part 13) for public-domain books, historical
/// publications, and educational texts.
/// Features sentence-aware dynamic reflowable pagination, Table of Contents
/// chapter quick-jump, gesture swiping, and typography customization.
class DigitalBookReaderScreen extends StatefulWidget {
  final MultimediaItem item;

  const DigitalBookReaderScreen({
    super.key,
    required this.item,
  });

  @override
  State<DigitalBookReaderScreen> createState() =>
      _DigitalBookReaderScreenState();
}

class _DigitalBookReaderScreenState extends State<DigitalBookReaderScreen> {
  final MultimediaApiService _service = MultimediaApiService();

  bool _isLoading = true;
  String _rawBookText = '';
  List<String> _pages = [''];
  int _currentPage = 1;
  double _fontSize = 17.0;
  String _themeMode = 'dark'; // 'light' | 'sepia' | 'dark'
  String _searchQuery = '';
  List<int> _matchingPages = [];
  List<Map<String, dynamic>> _bookmarks = [];
  bool _isFavorite = false;

  @override
  void initState() {
    super.initState();
    _loadBook();
  }

  /// Calculates characters per page budget inversely proportional to typography.
  int _charBudgetForFontSize(double fontSize) {
    return ((22.0 / fontSize) * 700).round().clamp(420, 1250);
  }

  /// Splits full unabridged or structured book text cleanly along paragraph
  /// and sentence boundaries into readable pages.
  List<String> _paginate(String text, double fontSize) {
    final clean = text.trim();
    if (clean.isEmpty) return ['No readable content available for this edition.'];

    final budget = _charBudgetForFontSize(fontSize);
    final normalized = clean.replaceAll('\r\n', '\n').replaceAll('\r', '\n');
    final paragraphs = normalized.split(RegExp(r'\n\s*\n'));

    final pages = <String>[];
    var currentChunk = StringBuffer();

    for (var para in paragraphs) {
      para = para.trim();
      if (para.isEmpty) continue;

      if (currentChunk.length + para.length > budget) {
        if (currentChunk.isNotEmpty) {
          pages.add(currentChunk.toString().trim());
          currentChunk.clear();
        }

        // If an individual paragraph exceeds budget, break by sentences
        if (para.length > budget) {
          final sentenceRegex = RegExp(r'[^.!?\n]+[.!?\n]+|\s*[^.!?\n]+$');
          final sentences = sentenceRegex
              .allMatches(para)
              .map((m) => m.group(0)!.trim())
              .where((s) => s.isNotEmpty)
              .toList();

          for (final sentence in sentences) {
            if (currentChunk.length + sentence.length > budget &&
                currentChunk.isNotEmpty) {
              pages.add(currentChunk.toString().trim());
              currentChunk.clear();
            }

            if (sentence.length > budget) {
              final words = sentence.split(' ');
              for (final word in words) {
                if (currentChunk.length + word.length + 1 > budget &&
                    currentChunk.isNotEmpty) {
                  pages.add(currentChunk.toString().trim());
                  currentChunk.clear();
                }
                if (currentChunk.isNotEmpty) currentChunk.write(' ');
                currentChunk.write(word);
              }
            } else {
              if (currentChunk.isNotEmpty) currentChunk.write(' ');
              currentChunk.write(sentence);
            }
          }
          if (currentChunk.isNotEmpty) {
            pages.add(currentChunk.toString().trim());
            currentChunk.clear();
          }
          continue;
        }
      }

      if (currentChunk.isNotEmpty) {
        currentChunk.writeln();
        currentChunk.writeln();
      }
      currentChunk.write(para);
    }

    if (currentChunk.isNotEmpty) {
      pages.add(currentChunk.toString().trim());
    }

    return pages.isEmpty ? [clean] : pages;
  }

  Future<void> _loadBook() async {
    setState(() => _isLoading = true);

    final fav = await _service.isFavorite(widget.item.externalId);
    final saved = await _service.getItemProgress(widget.item.externalId);
    final rawText = await _service.fetchDigitalBookText(widget.item);

    double loadedFontSize = 17.0;
    String loadedTheme = 'dark';
    int savedPage = 1;
    List<Map<String, dynamic>> loadedBookmarks = [];

    if (saved != null) {
      savedPage = (saved['current_page'] as num?)?.toInt() ?? 1;
      loadedFontSize =
          ((saved['reader_font_size'] as num?)?.toDouble() ?? 17.0)
              .clamp(13.0, 26.0);
      loadedTheme = (saved['reader_theme'] ?? 'dark').toString();
      if (saved['bookmarks'] is List) {
        loadedBookmarks = (saved['bookmarks'] as List)
            .whereType<Map>()
            .map((e) => Map<String, dynamic>.from(e))
            .toList();
      }
    }

    final pages = _paginate(rawText, loadedFontSize);
    final startPage = savedPage.clamp(1, pages.length);

    if (!mounted) return;
    setState(() {
      _rawBookText = rawText;
      _fontSize = loadedFontSize;
      _themeMode = loadedTheme;
      _bookmarks = loadedBookmarks;
      _isFavorite = fav;
      _pages = pages;
      _currentPage = startPage;
      _isLoading = false;
    });
    _saveReaderState();
  }

  void _repaginate({bool keepRelativeProgress = true}) {
    if (_rawBookText.isEmpty) return;
    final oldTotal = _pages.isNotEmpty ? _pages.length : 1;
    final progressRatio = (_currentPage - 1) / oldTotal;
    final newPages = _paginate(_rawBookText, _fontSize);

    int newCurrent = _currentPage;
    if (keepRelativeProgress) {
      newCurrent = ((progressRatio * newPages.length).round() + 1)
          .clamp(1, newPages.length);
    } else {
      newCurrent = _currentPage.clamp(1, newPages.length);
    }

    setState(() {
      _pages = newPages;
      _currentPage = newCurrent;
    });
    _saveReaderState();
  }

  Future<void> _saveReaderState() async {
    await _service.saveProgress(
      item: widget.item,
      currentPage: _currentPage,
      totalPages: _pages.length,
      readerTheme: _themeMode,
      readerFontSize: _fontSize,
      bookmarks: _bookmarks,
      completed: _currentPage >= _pages.length,
    );
  }

  void _goToNextPage() {
    if (_currentPage < _pages.length) {
      setState(() => _currentPage++);
      _saveReaderState();
    }
  }

  void _goToPrevPage() {
    if (_currentPage > 1) {
      setState(() => _currentPage--);
      _saveReaderState();
    }
  }

  void _runInDocumentSearch(String q) {
    final trimmed = q.trim().toLowerCase();
    if (trimmed.isEmpty) {
      setState(() {
        _searchQuery = '';
        _matchingPages = [];
      });
      return;
    }
    final matches = <int>[];
    for (var i = 0; i < _pages.length; i++) {
      if (_pages[i].toLowerCase().contains(trimmed)) {
        matches.add(i + 1);
      }
    }
    setState(() {
      _searchQuery = trimmed;
      _matchingPages = matches;
      if (matches.isNotEmpty) {
        _currentPage = matches.first;
      }
    });
  }

  Future<void> _togglePageBookmark() async {
    final exists = _bookmarks.any((b) => b['page'] == _currentPage);
    setState(() {
      if (exists) {
        _bookmarks.removeWhere((b) => b['page'] == _currentPage);
      } else {
        _bookmarks.add({
          'page': _currentPage,
          'label': 'Page $_currentPage of ${_pages.length}',
        });
      }
    });
    await _saveReaderState();
  }

  List<Map<String, dynamic>> _extractChapters() {
    final chapters = <Map<String, dynamic>>[];
    final headingRegex = RegExp(
      r'^(CHAPTER\s+[0-9IVXLCDM]+[^\n]*|BOOK\s+[0-9IVXLCDM]+[^\n]*|PART\s+[0-9IVXLCDM]+[^\n]*|SECTION\s+[0-9IVXLCDM]+[^\n]*|ARCHIVAL\s+PREFACE|APPENDIX[^\n]*)',
      caseSensitive: false,
      multiLine: true,
    );

    for (int i = 0; i < _pages.length; i++) {
      final matches = headingRegex.allMatches(_pages[i]);
      for (final m in matches) {
        final heading = m.group(0)?.trim() ?? '';
        if (heading.isNotEmpty && !chapters.any((c) => c['title'] == heading)) {
          chapters.add({
            'page': i + 1,
            'title': heading,
          });
        }
      }
    }
    return chapters;
  }

  Color get _bgColor {
    switch (_themeMode) {
      case 'light':
        return const Color(0xFFFAF9F5);
      case 'sepia':
        return const Color(0xFFF4ECD8);
      default:
        return const Color(0xFF0E101A);
    }
  }

  Color get _textColor {
    switch (_themeMode) {
      case 'light':
        return const Color(0xFF1E2028);
      case 'sepia':
        return const Color(0xFF3E2F1C);
      default:
        return const Color(0xFFE6E8F0);
    }
  }

  @override
  void dispose() {
    _saveReaderState();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final isBookmarked = _bookmarks.any((b) => b['page'] == _currentPage);
    final progressPct = _pages.isNotEmpty
        ? ((_currentPage / _pages.length) * 100).toStringAsFixed(0)
        : '0';

    return Scaffold(
      backgroundColor: _bgColor,
      appBar: AppBar(
        backgroundColor: _bgColor,
        foregroundColor: _textColor,
        elevation: 0,
        title: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              widget.item.title,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(
                color: _textColor,
                fontSize: 15,
                fontWeight: FontWeight.w800,
              ),
            ),
            Text(
              'Page $_currentPage of ${_pages.length} ($progressPct%) • ${_fontSize.round()}pt',
              style: TextStyle(
                color: _textColor.withValues(alpha: 0.65),
                fontSize: 11.5,
              ),
            ),
          ],
        ),
        actions: [
          IconButton(
            tooltip: 'Table of Contents & Chapters',
            onPressed: _showTableOfContentsSheet,
            icon: const Icon(Icons.menu_book_rounded),
          ),
          IconButton(
            tooltip: 'Search in Document',
            onPressed: _showSearchModal,
            icon: const Icon(Icons.search_rounded),
          ),
          IconButton(
            tooltip: 'Bookmark Page',
            onPressed: _togglePageBookmark,
            icon: Icon(
              isBookmarked
                  ? Icons.bookmark_rounded
                  : Icons.bookmark_border_rounded,
              color: isBookmarked ? const Color(0xFFD97706) : _textColor,
            ),
          ),
          IconButton(
            tooltip: 'Typography & Appearance',
            onPressed: _showReaderSettingsSheet,
            icon: const Icon(Icons.text_fields_rounded),
          ),
          IconButton(
            tooltip: 'Favorite Book',
            onPressed: () async {
              final next = await _service.toggleFavorite(widget.item);
              if (mounted) setState(() => _isFavorite = next);
            },
            icon: Icon(
              _isFavorite ? Icons.favorite_rounded : Icons.favorite_border_rounded,
              color: _isFavorite ? Colors.redAccent : _textColor,
            ),
          ),
        ],
      ),
      body: _isLoading
          ? Center(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  const CircularProgressIndicator(color: Color(0xFFD97706)),
                  const SizedBox(height: 16),
                  Text(
                    'Loading digital edition from Archive...',
                    style: TextStyle(color: _textColor.withValues(alpha: 0.7)),
                  ),
                ],
              ),
            )
          : Column(
              children: [
                // Controlled Digital Lending Notice (Part 13.4 & Part 22.3)
                if (widget.item.borrowingRestricted)
                  Container(
                    margin: const EdgeInsets.fromLTRB(16, 8, 16, 4),
                    padding: const EdgeInsets.all(12),
                    decoration: BoxDecoration(
                      color: Colors.amber.withValues(alpha: 0.16),
                      borderRadius: BorderRadius.circular(12),
                      border: Border.all(color: Colors.amber),
                    ),
                    child: Row(
                      children: [
                        const Icon(Icons.lock_clock_rounded, color: Colors.amber),
                        const SizedBox(width: 10),
                        const Expanded(
                          child: Text(
                            'Controlled Digital Lending applies to this edition. Borrow directly on Archive.org.',
                            style: TextStyle(fontSize: 12.5, fontWeight: FontWeight.w600),
                          ),
                        ),
                        TextButton(
                          onPressed: () => launchUrl(
                            Uri.parse(
                              'https://archive.org/details/${widget.item.externalId}',
                            ),
                            mode: LaunchMode.externalApplication,
                          ),
                          child: const Text('Borrow'),
                        ),
                      ],
                    ),
                  ),

                // Active Search Match Banner
                if (_searchQuery.isNotEmpty)
                  Container(
                    padding:
                        const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
                    color: const Color(0xFFD97706).withValues(alpha: 0.18),
                    child: Row(
                      children: [
                        Expanded(
                          child: Text(
                            'Search "$_searchQuery": ${_matchingPages.length} matching page(s)',
                            style: TextStyle(
                              color: _textColor,
                              fontSize: 12.5,
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                        ),
                        TextButton(
                          onPressed: () => _runInDocumentSearch(''),
                          child: const Text('Clear'),
                        ),
                      ],
                    ),
                  ),

                // Main Page Content with horizontal swipe gesture
                Expanded(
                  child: GestureDetector(
                    behavior: HitTestBehavior.opaque,
                    onHorizontalDragEnd: (details) {
                      if (details.primaryVelocity != null) {
                        if (details.primaryVelocity! < -180) {
                          _goToNextPage();
                        } else if (details.primaryVelocity! > 180) {
                          _goToPrevPage();
                        }
                      }
                    },
                    child: SingleChildScrollView(
                      padding: const EdgeInsets.fromLTRB(24, 18, 24, 28),
                      child: SelectableText(
                        _pages[(_currentPage - 1).clamp(0, _pages.length - 1)],
                        style: TextStyle(
                          color: _textColor,
                          fontSize: _fontSize,
                          height: 1.65,
                          fontFamily: 'Georgia',
                        ),
                      ),
                    ),
                  ),
                ),

                // Bottom Page Navigation Bar
                Container(
                  padding:
                      const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
                  decoration: BoxDecoration(
                    color: _bgColor,
                    border: Border(
                      top: BorderSide(
                        color: _textColor.withValues(alpha: 0.12),
                      ),
                    ),
                  ),
                  child: Row(
                    children: [
                      IconButton(
                        tooltip: 'Previous Page',
                        onPressed: _currentPage > 1 ? _goToPrevPage : null,
                        icon: Icon(
                          Icons.chevron_left_rounded,
                          color: _textColor,
                        ),
                      ),
                      Expanded(
                        child: Slider(
                          activeColor: const Color(0xFFD97706),
                          value: _currentPage.toDouble(),
                          min: 1,
                          max: _pages.length > 1 ? _pages.length.toDouble() : 1,
                          divisions: _pages.length > 1 ? _pages.length - 1 : 1,
                          label: 'Page $_currentPage of ${_pages.length}',
                          onChanged: (v) {
                            setState(() => _currentPage = v.round());
                            _saveReaderState();
                          },
                        ),
                      ),
                      IconButton(
                        tooltip: 'Next Page',
                        onPressed: _currentPage < _pages.length ? _goToNextPage : null,
                        icon: Icon(
                          Icons.chevron_right_rounded,
                          color: _textColor,
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
    );
  }

  void _showTableOfContentsSheet() {
    final chapters = _extractChapters();

    showModalBottomSheet<void>(
      context: context,
      backgroundColor: const Color(0xFF171926),
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
      ),
      builder: (ctx) => Padding(
        padding: const EdgeInsets.all(20),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                const Icon(Icons.menu_book_rounded, color: Color(0xFFD97706), size: 22),
                const SizedBox(width: 10),
                const Text(
                  'Table of Contents & Chapters',
                  style: TextStyle(
                    color: Colors.white,
                    fontSize: 16,
                    fontWeight: FontWeight.w800,
                  ),
                ),
                const Spacer(),
                Text(
                  '${chapters.length} Section(s)',
                  style: const TextStyle(color: Colors.white54, fontSize: 12),
                ),
              ],
            ),
            const SizedBox(height: 14),
            if (chapters.isEmpty)
              Padding(
                padding: const EdgeInsets.symmetric(vertical: 24),
                child: Center(
                  child: Text(
                    'Reading Edition (${_pages.length} Pages)',
                    style: const TextStyle(color: Colors.white70),
                  ),
                ),
              )
            else
              Flexible(
                child: ListView.separated(
                  shrinkWrap: true,
                  itemCount: chapters.length,
                  separatorBuilder: (_, _) => const Divider(color: Colors.white12, height: 1),
                  itemBuilder: (_, idx) {
                    final ch = chapters[idx];
                    final pg = ch['page'] as int;
                    final isCurrent = _currentPage >= pg &&
                        (idx == chapters.length - 1 || _currentPage < (chapters[idx + 1]['page'] as int));

                    return ListTile(
                      contentPadding: const EdgeInsets.symmetric(horizontal: 4, vertical: 2),
                      leading: CircleAvatar(
                        radius: 14,
                        backgroundColor: isCurrent ? const Color(0xFFD97706) : const Color(0xFF24283B),
                        child: Text(
                          '$pg',
                          style: const TextStyle(color: Colors.white, fontSize: 11, fontWeight: FontWeight.bold),
                        ),
                      ),
                      title: Text(
                        ch['title'].toString(),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          color: isCurrent ? const Color(0xFFD97706) : Colors.white,
                          fontWeight: isCurrent ? FontWeight.w800 : FontWeight.w600,
                          fontSize: 13,
                        ),
                      ),
                      trailing: const Icon(Icons.arrow_forward_ios_rounded, size: 13, color: Colors.white38),
                      onTap: () {
                        Navigator.pop(ctx);
                        setState(() => _currentPage = pg);
                        _saveReaderState();
                      },
                    );
                  },
                ),
              ),
          ],
        ),
      ),
    );
  }

  void _showSearchModal() {
    final ctrl = TextEditingController(text: _searchQuery);
    showDialog<void>(
      context: context,
      builder: (ctx) => AlertDialog(
        backgroundColor: const Color(0xFF181A28),
        title: const Text(
          'Search in Book',
          style: TextStyle(color: Colors.white),
        ),
        content: TextField(
          controller: ctrl,
          autofocus: true,
          style: const TextStyle(color: Colors.white),
          decoration: const InputDecoration(
            hintText: 'Enter keyword or phrase...',
            hintStyle: TextStyle(color: Colors.white54),
          ),
          onSubmitted: (val) {
            Navigator.pop(ctx);
            _runInDocumentSearch(val);
          },
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx),
            child: const Text('Cancel'),
          ),
          ElevatedButton(
            onPressed: () {
              Navigator.pop(ctx);
              _runInDocumentSearch(ctrl.text);
            },
            child: const Text('Find'),
          ),
        ],
      ),
    );
  }

  void _showReaderSettingsSheet() {
    showModalBottomSheet<void>(
      context: context,
      backgroundColor: const Color(0xFF171926),
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
      ),
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setModalState) => Padding(
          padding: const EdgeInsets.all(20),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const Text(
                'Reading Appearance & Typography',
                style: TextStyle(
                  color: Colors.white,
                  fontSize: 16,
                  fontWeight: FontWeight.w800,
                ),
              ),
              const SizedBox(height: 16),
              Row(
                children: [
                  IconButton(
                    icon: const Icon(Icons.text_decrease_rounded, color: Colors.white70),
                    onPressed: _fontSize > 13.0
                        ? () {
                            final next = (_fontSize - 1.5).clamp(13.0, 26.0);
                            setModalState(() => _fontSize = next);
                            _fontSize = next;
                            _repaginate(keepRelativeProgress: true);
                          }
                        : null,
                  ),
                  Expanded(
                    child: Slider(
                      value: _fontSize,
                      min: 13.0,
                      max: 26.0,
                      activeColor: const Color(0xFFD97706),
                      onChanged: (v) {
                        setModalState(() => _fontSize = v);
                        _fontSize = v;
                        _repaginate(keepRelativeProgress: true);
                      },
                    ),
                  ),
                  IconButton(
                    icon: const Icon(Icons.text_increase_rounded, color: Colors.white70),
                    onPressed: _fontSize < 26.0
                        ? () {
                            final next = (_fontSize + 1.5).clamp(13.0, 26.0);
                            setModalState(() => _fontSize = next);
                            _fontSize = next;
                            _repaginate(keepRelativeProgress: true);
                          }
                        : null,
                  ),
                  Text(
                    '${_fontSize.round()} pt',
                    style: const TextStyle(color: Colors.white, fontWeight: FontWeight.bold),
                  ),
                ],
              ),
              const SizedBox(height: 12),
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceEvenly,
                children: [
                  _themeChip('light', 'Light', const Color(0xFFFAF9F5), Colors.black87, setModalState),
                  _themeChip('sepia', 'Sepia', const Color(0xFFF4ECD8), const Color(0xFF3E2F1C), setModalState),
                  _themeChip('dark', 'Night', const Color(0xFF0E101A), Colors.white, setModalState),
                ],
              ),
              if (_bookmarks.isNotEmpty) ...[
                const SizedBox(height: 18),
                const Text(
                  'Bookmarked Pages',
                  style: TextStyle(
                    color: Colors.white70,
                    fontWeight: FontWeight.w700,
                  ),
                ),
                const SizedBox(height: 8),
                Wrap(
                  spacing: 8,
                  children: _bookmarks.map((bm) {
                    final pg = (bm['page'] as num?)?.toInt() ?? 1;
                    return ActionChip(
                      backgroundColor: const Color(0xFF24283B),
                      label: Text(
                        'Page $pg',
                        style: const TextStyle(color: Colors.white),
                      ),
                      onPressed: () {
                        Navigator.pop(ctx);
                        setState(() => _currentPage = pg.clamp(1, _pages.length));
                      },
                    );
                  }).toList(),
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }

  Widget _themeChip(
    String mode,
    String label,
    Color bg,
    Color fg,
    StateSetter setModalState,
  ) {
    final selected = _themeMode == mode;
    return GestureDetector(
      onTap: () {
        setModalState(() => _themeMode = mode);
        setState(() => _themeMode = mode);
        _saveReaderState();
      },
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 10),
        decoration: BoxDecoration(
          color: bg,
          borderRadius: BorderRadius.circular(12),
          border: Border.all(
            color: selected ? const Color(0xFFD97706) : Colors.white24,
            width: selected ? 2.5 : 1,
          ),
        ),
        child: Text(
          label,
          style: TextStyle(color: fg, fontWeight: FontWeight.w700),
        ),
      ),
    );
  }
}
