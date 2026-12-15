import 'package:flutter/material.dart';
import '../../../../core/navigation/content_navigator.dart';
import '../../../../core/themes/colors.dart';
import '../../../../data/mappers/movie_mapper.dart';
import '../../../../domain/entities/movie_entity.dart';
import '../../../../services/api/backend_api_service.dart';
import '../../../widgets/movie_card.dart';

class ExploreScreen extends StatefulWidget {
  const ExploreScreen({super.key});

  @override
  State<ExploreScreen> createState() => _ExploreScreenState();
}

class _ExploreScreenState extends State<ExploreScreen> {
  final BackendApiService _api = BackendApiService.instance;
  final TextEditingController _queryCtrl = TextEditingController();
  final TextEditingController _actorCtrl = TextEditingController();
  final TextEditingController _directorCtrl = TextEditingController();
  final ScrollController _scrollCtrl = ScrollController();

  // Combinable filter state
  final Set<String> _selectedGenres = {};
  int? _yearFrom;
  int? _yearTo;
  String _country = 'ALL';
  String _language = 'ALL';
  double _minRating = 0.0;
  String _sortBy = 'popularity.desc';
  int? _minDuration;
  int? _maxDuration;
  String _contentType = 'all';

  List<MovieEntity> _results = [];
  bool _loading = true;
  bool _loadingMore = false;
  int _page = 1;
  bool _hasMore = true;

  static const Map<String, int> _genreMap = {
    'Action': 28,
    'Adventure': 12,
    'Animation': 16,
    'Comedy': 35,
    'Crime': 80,
    'Documentary': 99,
    'Drama': 18,
    'Family': 10751,
    'Fantasy': 14,
    'History': 36,
    'Horror': 27,
    'Mystery': 9648,
    'Romance': 10749,
    'Science Fiction': 878,
    'Thriller': 53,
    'War': 10752,
  };

  static const List<(String, String)> _countries = [
    ('ALL', 'All Countries'),
    ('KR', 'South Korea'),
    ('UG', 'Uganda'),
    ('NG', 'Nigeria'),
    ('US', 'United States'),
    ('GB', 'United Kingdom'),
    ('IN', 'India'),
    ('JP', 'Japan'),
    ('FR', 'France'),
    ('ZA', 'South Africa'),
    ('KE', 'Kenya'),
    ('ES', 'Spain'),
  ];

  static const List<(String, String)> _languages = [
    ('ALL', 'All Languages'),
    ('en', 'English'),
    ('ko', 'Korean'),
    ('lg', 'Luganda'),
    ('sw', 'Swahili'),
    ('fr', 'French'),
    ('hi', 'Hindi'),
    ('ja', 'Japanese'),
    ('es', 'Spanish'),
    ('ar', 'Arabic'),
  ];

  static const List<(String, String)> _contentTypes = [
    ('all', 'All'),
    ('movie', 'Movies'),
    ('tv', 'TV Series'),
    ('documentary', 'Documentaries'),
    ('animation', 'Animation'),
  ];

  static const List<(String, String)> _sortOptions = [
    ('popularity.desc', 'Most Popular'),
    ('vote_average.desc', 'Highest IMDb Rating'),
    ('release_date.desc', 'Newest Releases'),
    ('vote_count.desc', 'Most Voted'),
  ];

  @override
  void initState() {
    super.initState();
    _scrollCtrl.addListener(_onScroll);
    _runExplore(reset: true);
  }

  @override
  void dispose() {
    _queryCtrl.dispose();
    _actorCtrl.dispose();
    _directorCtrl.dispose();
    _scrollCtrl.dispose();
    super.dispose();
  }

  void _onScroll() {
    if (_scrollCtrl.position.pixels >=
            _scrollCtrl.position.maxScrollExtent - 400 &&
        !_loading &&
        !_loadingMore &&
        _hasMore) {
      _runExplore(reset: false);
    }
  }

  Future<void> _runExplore({required bool reset}) async {
    if (reset) {
      setState(() {
        _loading = true;
        _page = 1;
        _hasMore = true;
      });
    } else {
      setState(() => _loadingMore = true);
    }

    final targetPage = reset ? 1 : _page + 1;
    final genreIds = _selectedGenres
        .map((g) => _genreMap[g])
        .whereType<int>()
        .toList();

    try {
      final resp = await _api.exploreCatalog(
        genreNames: _selectedGenres.toList(),
        genreIds: genreIds,
        yearFrom: _yearFrom,
        yearTo: _yearTo,
        countryCode: _country,
        languageCode: _language,
        minRating: _minRating > 0 ? _minRating : null,
        sortBy: _sortBy,
        minDuration: _minDuration,
        maxDuration: _maxDuration,
        contentType: _contentType,
        actor: _actorCtrl.text.trim(),
        director: _directorCtrl.text.trim(),
        query: _queryCtrl.text.trim(),
        page: targetPage,
      );
      final mapped = MovieMapper.fromTMDBModelList(resp.results);
      if (!mounted) return;
      setState(() {
        if (reset) {
          _results = mapped;
        } else {
          final existing = _results.map((e) => e.id).toSet();
          _results = [
            ..._results,
            ...mapped.where((m) => !existing.contains(m.id)),
          ];
        }
        _page = targetPage;
        _hasMore = mapped.length >= 10 && targetPage < 10;
        _loading = false;
        _loadingMore = false;
      });
    } catch (_) {
      if (!mounted) return;
      setState(() {
        _loading = false;
        _loadingMore = false;
      });
    }
  }

  void _resetAllFilters() {
    setState(() {
      _selectedGenres.clear();
      _yearFrom = null;
      _yearTo = null;
      _country = 'ALL';
      _language = 'ALL';
      _minRating = 0.0;
      _sortBy = 'popularity.desc';
      _minDuration = null;
      _maxDuration = null;
      _contentType = 'all';
      _queryCtrl.clear();
      _actorCtrl.clear();
      _directorCtrl.clear();
    });
    _runExplore(reset: true);
  }

  void _applyPreset({
    List<String> genres = const [],
    int? yearFrom,
    int? yearTo,
    String country = 'ALL',
    String language = 'ALL',
    double minRating = 0.0,
    int? maxDuration,
    String contentType = 'all',
  }) {
    setState(() {
      _selectedGenres
        ..clear()
        ..addAll(genres);
      _yearFrom = yearFrom;
      _yearTo = yearTo;
      _country = country;
      _language = language;
      _minRating = minRating;
      _minDuration = null;
      _maxDuration = maxDuration;
      _contentType = contentType;
      _actorCtrl.clear();
      _directorCtrl.clear();
      _queryCtrl.clear();
    });
    _runExplore(reset: true);
  }

  int get _activeFilterCount {
    var count = _selectedGenres.length;
    if (_yearFrom != null || _yearTo != null) count++;
    if (_country != 'ALL') count++;
    if (_language != 'ALL') count++;
    if (_minRating > 0) count++;
    if (_minDuration != null || _maxDuration != null) count++;
    if (_contentType != 'all') count++;
    if (_actorCtrl.text.trim().isNotEmpty) count++;
    if (_directorCtrl.text.trim().isNotEmpty) count++;
    return count;
  }

  void _openFilterSheet() {
    final tmpGenres = Set<String>.from(_selectedGenres);
    int? tmpYearFrom = _yearFrom;
    int? tmpYearTo = _yearTo;
    String tmpCountry = _country;
    String tmpLang = _language;
    double tmpRating = _minRating;
    String tmpSort = _sortBy;
    int? tmpMinDur = _minDuration;
    int? tmpMaxDur = _maxDuration;
    String tmpType = _contentType;

    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: const Color(0xFF12101B),
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
      ),
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setSheetState) => DraggableScrollableSheet(
          initialChildSize: 0.88,
          maxChildSize: 0.95,
          minChildSize: 0.55,
          expand: false,
          builder: (_, scrollCtrl) => Column(
            children: [
              Padding(
                padding: const EdgeInsets.fromLTRB(20, 14, 12, 8),
                child: Row(
                  children: [
                    const Icon(Icons.tune_rounded, color: primaryPurpleLight),
                    const SizedBox(width: 10),
                    const Expanded(
                      child: Text(
                        'Combine Explore Filters',
                        style: TextStyle(
                          color: Colors.white,
                          fontSize: 18,
                          fontWeight: FontWeight.bold,
                        ),
                      ),
                    ),
                    TextButton(
                      onPressed: () {
                        setSheetState(() {
                          tmpGenres.clear();
                          tmpYearFrom = null;
                          tmpYearTo = null;
                          tmpCountry = 'ALL';
                          tmpLang = 'ALL';
                          tmpRating = 0.0;
                          tmpSort = 'popularity.desc';
                          tmpMinDur = null;
                          tmpMaxDur = null;
                          tmpType = 'all';
                          _actorCtrl.clear();
                          _directorCtrl.clear();
                        });
                      },
                      child: const Text('Reset', style: TextStyle(color: Colors.white70)),
                    ),
                  ],
                ),
              ),
              const Divider(color: Colors.white12, height: 1),
              Expanded(
                child: ListView(
                  controller: scrollCtrl,
                  padding: const EdgeInsets.all(20),
                  children: [
                    _sheetSectionTitle('Content Type'),
                    Wrap(
                      spacing: 8,
                      runSpacing: 8,
                      children: _contentTypes.map((ct) {
                        final selected = tmpType == ct.$1;
                        return ChoiceChip(
                          label: Text(ct.$2),
                          selected: selected,
                          selectedColor: primaryPurple,
                          onSelected: (_) => setSheetState(() => tmpType = ct.$1),
                        );
                      }).toList(),
                    ),
                    const SizedBox(height: 18),

                    _sheetSectionTitle('Genres (Combine Multiple)'),
                    Wrap(
                      spacing: 8,
                      runSpacing: 8,
                      children: _genreMap.keys.map((g) {
                        final selected = tmpGenres.contains(g);
                        return FilterChip(
                          label: Text(g, style: const TextStyle(fontSize: 12)),
                          selected: selected,
                          selectedColor: primaryPurple,
                          onSelected: (v) => setSheetState(() {
                            v ? tmpGenres.add(g) : tmpGenres.remove(g);
                          }),
                        );
                      }).toList(),
                    ),
                    const SizedBox(height: 18),

                    _sheetSectionTitle('Release Year Range'),
                    Wrap(
                      spacing: 8,
                      runSpacing: 8,
                      children: [
                        ChoiceChip(
                          label: const Text('Any'),
                          selected: tmpYearFrom == null && tmpYearTo == null,
                          selectedColor: primaryPurple,
                          onSelected: (_) => setSheetState(() {
                            tmpYearFrom = null;
                            tmpYearTo = null;
                          }),
                        ),
                        ChoiceChip(
                          label: const Text('2024–2026'),
                          selected: tmpYearFrom == 2024 && tmpYearTo == 2026,
                          selectedColor: primaryPurple,
                          onSelected: (_) => setSheetState(() {
                            tmpYearFrom = 2024;
                            tmpYearTo = 2026;
                          }),
                        ),
                        ChoiceChip(
                          label: const Text('2020–2023'),
                          selected: tmpYearFrom == 2020 && tmpYearTo == 2023,
                          selectedColor: primaryPurple,
                          onSelected: (_) => setSheetState(() {
                            tmpYearFrom = 2020;
                            tmpYearTo = 2023;
                          }),
                        ),
                        ChoiceChip(
                          label: const Text('2010–2019'),
                          selected: tmpYearFrom == 2010 && tmpYearTo == 2019,
                          selectedColor: primaryPurple,
                          onSelected: (_) => setSheetState(() {
                            tmpYearFrom = 2010;
                            tmpYearTo = 2019;
                          }),
                        ),
                        ChoiceChip(
                          label: const Text('Before 2010'),
                          selected: tmpYearFrom == 1950 && tmpYearTo == 2009,
                          selectedColor: primaryPurple,
                          onSelected: (_) => setSheetState(() {
                            tmpYearFrom = 1950;
                            tmpYearTo = 2009;
                          }),
                        ),
                      ],
                    ),
                    const SizedBox(height: 18),

                    Row(
                      children: [
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              _sheetSectionTitle('Country'),
                              DropdownButtonFormField<String>(
                                initialValue: tmpCountry,
                                dropdownColor: const Color(0xFF1B1928),
                                decoration: _inputDecoration(),
                                items: _countries
                                    .map((c) => DropdownMenuItem(value: c.$1, child: Text(c.$2)))
                                    .toList(),
                                onChanged: (v) {
                                  if (v != null) setSheetState(() => tmpCountry = v);
                                },
                              ),
                            ],
                          ),
                        ),
                        const SizedBox(width: 12),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              _sheetSectionTitle('Language'),
                              DropdownButtonFormField<String>(
                                initialValue: tmpLang,
                                dropdownColor: const Color(0xFF1B1928),
                                decoration: _inputDecoration(),
                                items: _languages
                                    .map((l) => DropdownMenuItem(value: l.$1, child: Text(l.$2)))
                                    .toList(),
                                onChanged: (v) {
                                  if (v != null) setSheetState(() => tmpLang = v);
                                },
                              ),
                            ],
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 18),

                    _sheetSectionTitle(
                      'Minimum IMDb Rating: ${tmpRating == 0 ? 'Any' : '${tmpRating.toStringAsFixed(1)}+'}',
                    ),
                    Slider(
                      value: tmpRating,
                      min: 0.0,
                      max: 9.0,
                      divisions: 18,
                      activeColor: accentGold,
                      label: tmpRating == 0 ? 'Any' : '${tmpRating.toStringAsFixed(1)}+',
                      onChanged: (v) => setSheetState(() => tmpRating = v),
                    ),
                    const SizedBox(height: 12),

                    _sheetSectionTitle('Duration'),
                    Wrap(
                      spacing: 8,
                      runSpacing: 8,
                      children: [
                        ChoiceChip(
                          label: const Text('Any Duration'),
                          selected: tmpMinDur == null && tmpMaxDur == null,
                          selectedColor: primaryPurple,
                          onSelected: (_) => setSheetState(() {
                            tmpMinDur = null;
                            tmpMaxDur = null;
                          }),
                        ),
                        ChoiceChip(
                          label: const Text('Under 90 min'),
                          selected: tmpMaxDur == 90,
                          selectedColor: primaryPurple,
                          onSelected: (_) => setSheetState(() {
                            tmpMinDur = null;
                            tmpMaxDur = 90;
                          }),
                        ),
                        ChoiceChip(
                          label: const Text('90–120 min'),
                          selected: tmpMinDur == 90 && tmpMaxDur == 120,
                          selectedColor: primaryPurple,
                          onSelected: (_) => setSheetState(() {
                            tmpMinDur = 90;
                            tmpMaxDur = 120;
                          }),
                        ),
                        ChoiceChip(
                          label: const Text('Epic (2h+)'),
                          selected: tmpMinDur == 120 && tmpMaxDur == null,
                          selectedColor: primaryPurple,
                          onSelected: (_) => setSheetState(() {
                            tmpMinDur = 120;
                            tmpMaxDur = null;
                          }),
                        ),
                      ],
                    ),
                    const SizedBox(height: 18),

                    _sheetSectionTitle('Sort By (Popularity / Rating / Date)'),
                    DropdownButtonFormField<String>(
                      initialValue: tmpSort,
                      dropdownColor: const Color(0xFF1B1928),
                      decoration: _inputDecoration(),
                      items: _sortOptions
                          .map((s) => DropdownMenuItem(value: s.$1, child: Text(s.$2)))
                          .toList(),
                      onChanged: (v) {
                        if (v != null) setSheetState(() => tmpSort = v);
                      },
                    ),
                    const SizedBox(height: 18),

                    _sheetSectionTitle('Actor & Director'),
                    TextField(
                      controller: _actorCtrl,
                      style: const TextStyle(color: Colors.white),
                      decoration: _inputDecoration(hint: 'Filter by Actor (e.g. Leonardo DiCaprio)'),
                    ),
                    const SizedBox(height: 10),
                    TextField(
                      controller: _directorCtrl,
                      style: const TextStyle(color: Colors.white),
                      decoration: _inputDecoration(hint: 'Filter by Director (e.g. Christopher Nolan)'),
                    ),
                    const SizedBox(height: 24),
                  ],
                ),
              ),
              Padding(
                padding: const EdgeInsets.fromLTRB(20, 8, 20, 20),
                child: SizedBox(
                  width: double.infinity,
                  child: ElevatedButton.icon(
                    style: ElevatedButton.styleFrom(
                      backgroundColor: primaryPurple,
                      padding: const EdgeInsets.symmetric(vertical: 15),
                      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
                    ),
                    icon: const Icon(Icons.explore_rounded, color: Colors.white),
                    label: const Text(
                      'Apply Combined Filters',
                      style: TextStyle(color: Colors.white, fontWeight: FontWeight.bold, fontSize: 15),
                    ),
                    onPressed: () {
                      setState(() {
                        _selectedGenres
                          ..clear()
                          ..addAll(tmpGenres);
                        _yearFrom = tmpYearFrom;
                        _yearTo = tmpYearTo;
                        _country = tmpCountry;
                        _language = tmpLang;
                        _minRating = tmpRating;
                        _sortBy = tmpSort;
                        _minDuration = tmpMinDur;
                        _maxDuration = tmpMaxDur;
                        _contentType = tmpType;
                      });
                      Navigator.pop(ctx);
                      _runExplore(reset: true);
                    },
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _sheetSectionTitle(String title) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 8),
      child: Text(
        title,
        style: const TextStyle(
          color: Colors.white70,
          fontSize: 12.5,
          fontWeight: FontWeight.bold,
          letterSpacing: 0.4,
        ),
      ),
    );
  }

  InputDecoration _inputDecoration({String? hint}) {
    return InputDecoration(
      hintText: hint,
      hintStyle: const TextStyle(color: Colors.white38, fontSize: 13),
      filled: true,
      fillColor: const Color(0xFF1B1928),
      contentPadding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
      border: OutlineInputBorder(
        borderRadius: BorderRadius.circular(12),
        borderSide: BorderSide.none,
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final screenW = MediaQuery.of(context).size.width;
    final crossAxisCount = screenW >= 1000 ? 5 : (screenW >= 700 ? 4 : 3);

    return Scaffold(
      backgroundColor: darkBackground,
      appBar: AppBar(
        backgroundColor: darkBackground,
        title: const Text('Explore Discovery', style: TextStyle(fontWeight: FontWeight.bold)),
        actions: [
          Stack(
            alignment: Alignment.center,
            children: [
              IconButton(
                tooltip: 'Combined Filters',
                icon: const Icon(Icons.tune_rounded),
                onPressed: _openFilterSheet,
              ),
              if (_activeFilterCount > 0)
                Positioned(
                  right: 6,
                  top: 8,
                  child: CircleAvatar(
                    radius: 8,
                    backgroundColor: primaryPurple,
                    child: Text(
                      '$_activeFilterCount',
                      style: const TextStyle(fontSize: 10, color: Colors.white, fontWeight: FontWeight.bold),
                    ),
                  ),
                ),
            ],
          ),
        ],
      ),
      body: Column(
        children: [
          // Search Bar + Filter Button
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 6, 16, 8),
            child: Row(
              children: [
                Expanded(
                  child: TextField(
                    controller: _queryCtrl,
                    style: const TextStyle(color: Colors.white),
                    textInputAction: TextInputAction.search,
                    onSubmitted: (_) => _runExplore(reset: true),
                    decoration: InputDecoration(
                      hintText: 'Title or keyword inside filtered results...',
                      hintStyle: const TextStyle(color: Colors.white38, fontSize: 13),
                      prefixIcon: const Icon(Icons.search, color: Colors.white54),
                      filled: true,
                      fillColor: darkSurface,
                      border: OutlineInputBorder(
                        borderRadius: BorderRadius.circular(14),
                        borderSide: BorderSide.none,
                      ),
                    ),
                  ),
                ),
                const SizedBox(width: 8),
                ElevatedButton.icon(
                  style: ElevatedButton.styleFrom(
                    backgroundColor: primaryPurple,
                    padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 14),
                    shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
                  ),
                  onPressed: _openFilterSheet,
                  icon: const Icon(Icons.filter_alt_rounded, color: Colors.white, size: 18),
                  label: const Text('Filters', style: TextStyle(color: Colors.white)),
                ),
              ],
            ),
          ),

          // Quick Combo Presets (including Action + 2024-2026 + Korean + 7+)
          SizedBox(
            height: 40,
            child: ListView(
              scrollDirection: Axis.horizontal,
              padding: const EdgeInsets.symmetric(horizontal: 16),
              children: [
                _presetPill(
                  'Action • 2024–2026 • Korean • 7+',
                  () => _applyPreset(
                    genres: const ['Action'],
                    yearFrom: 2024,
                    yearTo: 2026,
                    country: 'KR',
                    language: 'ko',
                    minRating: 7.0,
                    contentType: 'movie',
                  ),
                ),
                const SizedBox(width: 8),
                _presetPill(
                  'African Cinema',
                  () => _applyPreset(country: 'NG', minRating: 6.0, contentType: 'movie'),
                ),
                const SizedBox(width: 8),
                _presetPill(
                  'Top Documentaries (7.5+)',
                  () => _applyPreset(genres: const ['Documentary'], minRating: 7.5, contentType: 'documentary'),
                ),
                const SizedBox(width: 8),
                _presetPill(
                  'Under 90m Thrillers',
                  () => _applyPreset(genres: const ['Thriller'], maxDuration: 90, contentType: 'movie'),
                ),
                const SizedBox(width: 8),
                _presetPill(
                  'Popular TV Series (7.5+)',
                  () => _applyPreset(minRating: 7.5, contentType: 'tv'),
                ),
              ],
            ),
          ),

          // Active Filter Chips
          if (_activeFilterCount > 0)
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 8, 16, 4),
              child: Align(
                alignment: Alignment.centerLeft,
                child: Wrap(
                  spacing: 6,
                  runSpacing: 6,
                  children: [
                    for (final g in _selectedGenres)
                      _activeChip(g, () {
                        setState(() => _selectedGenres.remove(g));
                        _runExplore(reset: true);
                      }),
                    if (_yearFrom != null || _yearTo != null)
                      _activeChip('${_yearFrom ?? ''}–${_yearTo ?? ''}', () {
                        setState(() {
                          _yearFrom = null;
                          _yearTo = null;
                        });
                        _runExplore(reset: true);
                      }),
                    if (_country != 'ALL')
                      _activeChip('Country: $_country', () {
                        setState(() => _country = 'ALL');
                        _runExplore(reset: true);
                      }),
                    if (_language != 'ALL')
                      _activeChip('Lang: ${_language.toUpperCase()}', () {
                        setState(() => _language = 'ALL');
                        _runExplore(reset: true);
                      }),
                    if (_minRating > 0)
                      _activeChip('IMDb ${_minRating.toStringAsFixed(1)}+', () {
                        setState(() => _minRating = 0.0);
                        _runExplore(reset: true);
                      }),
                    if (_maxDuration != null || _minDuration != null)
                      _activeChip(
                        _maxDuration != null && _minDuration == null
                            ? '< ${_maxDuration}m'
                            : (_minDuration != null && _maxDuration == null
                                  ? '${_minDuration}m+'
                                  : '$_minDuration–${_maxDuration}m'),
                        () {
                          setState(() {
                            _minDuration = null;
                            _maxDuration = null;
                          });
                          _runExplore(reset: true);
                        },
                      ),
                    if (_contentType != 'all')
                      _activeChip('Type: $_contentType', () {
                        setState(() => _contentType = 'all');
                        _runExplore(reset: true);
                      }),
                    if (_actorCtrl.text.trim().isNotEmpty)
                      _activeChip('Actor: ${_actorCtrl.text.trim()}', () {
                        setState(() => _actorCtrl.clear());
                        _runExplore(reset: true);
                      }),
                    if (_directorCtrl.text.trim().isNotEmpty)
                      _activeChip('Director: ${_directorCtrl.text.trim()}', () {
                        setState(() => _directorCtrl.clear());
                        _runExplore(reset: true);
                      }),
                    ActionChip(
                      label: const Text('Clear All', style: TextStyle(fontSize: 11, color: Colors.redAccent)),
                      backgroundColor: Colors.red.withValues(alpha: 0.14),
                      onPressed: _resetAllFilters,
                    ),
                  ],
                ),
              ),
            ),

          const SizedBox(height: 6),
          Expanded(
            child: _loading
                ? const Center(child: CircularProgressIndicator(color: primaryPurple))
                : _results.isEmpty
                    ? Center(
                        child: Padding(
                          padding: const EdgeInsets.all(24),
                          child: Column(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              const Icon(Icons.movie_filter_outlined, size: 56, color: Colors.white38),
                              const SizedBox(height: 12),
                              const Text(
                                'No titles matched this exact filter combination.',
                                textAlign: TextAlign.center,
                                style: TextStyle(color: Colors.white70, fontSize: 15),
                              ),
                              const SizedBox(height: 12),
                              ElevatedButton(
                                style: ElevatedButton.styleFrom(backgroundColor: primaryPurple),
                                onPressed: _resetAllFilters,
                                child: const Text('Reset Filters', style: TextStyle(color: Colors.white)),
                              ),
                            ],
                          ),
                        ),
                      )
                    : GridView.builder(
                        controller: _scrollCtrl,
                        padding: const EdgeInsets.fromLTRB(16, 8, 16, 24),
                        gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
                          crossAxisCount: crossAxisCount,
                          childAspectRatio: 0.62,
                          crossAxisSpacing: 12,
                          mainAxisSpacing: 12,
                        ),
                        itemCount: _results.length + (_loadingMore ? 1 : 0),
                        itemBuilder: (context, index) {
                          if (index >= _results.length) {
                            return const Center(child: CircularProgressIndicator(color: primaryPurple));
                          }
                          final item = _results[index];
                          return MovieCard(
                            movie: item,
                            onTap: () => ContentNavigator.openEntity(context, item),
                          );
                        },
                      ),
          ),
        ],
      ),
    );
  }

  Widget _presetPill(String label, VoidCallback onTap) {
    return InkWell(
      borderRadius: BorderRadius.circular(20),
      onTap: onTap,
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
        decoration: BoxDecoration(
          color: primaryPurple.withValues(alpha: 0.16),
          borderRadius: BorderRadius.circular(20),
          border: Border.all(color: primaryPurple.withValues(alpha: 0.4)),
        ),
        child: Text(
          label,
          style: const TextStyle(color: Colors.white, fontSize: 12, fontWeight: FontWeight.w600),
        ),
      ),
    );
  }

  Widget _activeChip(String label, VoidCallback onDeleted) {
    return Chip(
      label: Text(label, style: const TextStyle(color: Colors.white, fontSize: 11.5)),
      backgroundColor: primaryPurple.withValues(alpha: 0.3),
      deleteIconColor: Colors.white70,
      visualDensity: VisualDensity.compact,
      onDeleted: onDeleted,
    );
  }
}
