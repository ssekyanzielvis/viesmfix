import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../../../core/navigation/content_navigator.dart';
import '../../../providers/movie_providers.dart';
import '../../../widgets/movie_card.dart';
import '../../explore/screens/explore_screen.dart';
import '../../movie_dna/screens/movie_dna_screen.dart';

class SearchScreen extends ConsumerStatefulWidget {
  const SearchScreen({super.key});

  @override
  ConsumerState<SearchScreen> createState() => _SearchScreenState();
}

class _SearchScreenState extends ConsumerState<SearchScreen> {
  final TextEditingController _searchController = TextEditingController();

  @override
  void dispose() {
    _searchController.dispose();
    super.dispose();
  }

  void _showFiltersBottomSheet() {
    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: const Color(0xFF1E1E2A),
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
      ),
      builder: (context) => const _AdvancedFiltersSheet(),
    );
  }

  @override
  Widget build(BuildContext context) {
    final searchResults = ref.watch(searchResultsProvider);
    final currentFilters = ref.watch(searchFiltersProvider);
    final bool hasFilters = currentFilters.isNotEmpty;

    return Scaffold(
      appBar: AppBar(
        title: TextField(
          controller: _searchController,
          autofocus: false,
          decoration: InputDecoration(
            hintText: 'Search movies, actors, tags (optional)...',
            prefixIcon: const Icon(Icons.search, size: 20),
            border: InputBorder.none,
            suffixIcon: _searchController.text.isNotEmpty
                ? IconButton(
                    icon: const Icon(Icons.clear),
                    onPressed: () {
                      _searchController.clear();
                      ref.read(searchQueryProvider.notifier).state = '';
                      setState(() {});
                    },
                  )
                : null,
          ),
          onChanged: (value) {
            setState(() {});
            // Debounce search
            Future.delayed(const Duration(milliseconds: 400), () {
              if (mounted && value == _searchController.text) {
                ref.read(searchQueryProvider.notifier).state = value;
              }
            });
          },
        ),
        actions: [
          IconButton(
            icon: const Icon(Icons.explore_rounded, color: Color(0xFF34D399)),
            tooltip: 'Multi-Filter Explore (Genre + Year + Country + Rating)',
            onPressed: () {
              Navigator.of(context).push(
                MaterialPageRoute(
                  builder: (_) => const ExploreScreen(),
                ),
              );
            },
          ),
          IconButton(
            icon: const Icon(Icons.auto_awesome, color: Color(0xFF818CF8)),
            tooltip: 'Vies AI Smart Search & Forgotten Movie Finder',
            onPressed: () {
              final q = _searchController.text.trim();
              Navigator.of(context).push(
                MaterialPageRoute(
                  builder: (_) => MovieDNAScreen(
                    initialTab: 2,
                    initialDiscoverTool: 'smart_search',
                    initialQuery: q.isEmpty ? null : q,
                  ),
                ),
              );
            },
          ),
          Stack(
            alignment: Alignment.center,
            children: [
              IconButton(
                icon: const Icon(Icons.tune),
                tooltip: 'Advanced Filters',
                onPressed: _showFiltersBottomSheet,
              ),
              if (hasFilters)
                Positioned(
                  right: 8,
                  top: 8,
                  child: Container(
                    padding: const EdgeInsets.all(4),
                    decoration: const BoxDecoration(
                      color: Color(0xFFF43F5E),
                      shape: BoxShape.circle,
                    ),
                    child: Text(
                      currentFilters.length.toString(),
                      style: const TextStyle(
                        color: Colors.white,
                        fontSize: 10,
                        fontWeight: FontWeight.bold,
                      ),
                    ),
                  ),
                ),
            ],
          ),
        ],
      ),
      body: searchResults.when(
        data: (movies) {
          if (movies.isEmpty) {
            return Center(
              child: Column(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  Icon(
                    Icons.movie_outlined,
                    size: 64,
                    color: Theme.of(context).colorScheme.onSurfaceVariant,
                  ),
                  const SizedBox(height: 16),
                  Text(
                    'No movies found',
                    style: Theme.of(context).textTheme.titleMedium,
                  ),
                  const SizedBox(height: 12),
                  ElevatedButton.icon(
                    onPressed: () {
                      _searchController.clear();
                      ref.read(searchQueryProvider.notifier).state = '';
                      ref.read(searchFiltersProvider.notifier).state = {};
                      ref.invalidate(searchResultsProvider);
                    },
                    icon: const Icon(Icons.refresh),
                    label: const Text('Show All Movies'),
                  ),
                ],
              ),
            );
          }

          return LayoutBuilder(
            builder: (context, constraints) {
              final width = constraints.maxWidth;
              int crossAxisCount = 2;
              if (width >= 1200) {
                crossAxisCount = 6;
              } else if (width >= 900) {
                crossAxisCount = 5;
              } else if (width >= 650) {
                crossAxisCount = 4;
              } else if (width >= 450) {
                crossAxisCount = 3;
              }

              return GridView.builder(
                padding: const EdgeInsets.all(16),
                gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
                  crossAxisCount: crossAxisCount,
                  childAspectRatio: 0.67,
                  crossAxisSpacing: 14,
                  mainAxisSpacing: 14,
                ),
                itemCount: movies.length,
                itemBuilder: (context, index) {
                  final movie = movies[index];
                  return MovieCard(
                    movie: movie,
                    onTap: () => ContentNavigator.openEntity(context, movie),
                  );
                },
              );
            },
          );
        },
        loading: () => const Center(child: CircularProgressIndicator()),
        error: (error, stack) => Center(
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              const Icon(Icons.error_outline, size: 48, color: Colors.red),
              const SizedBox(height: 16),
              Text(
                'Error searching movies',
                style: Theme.of(context).textTheme.titleMedium,
              ),
              const SizedBox(height: 8),
              Text(
                error.toString(),
                style: Theme.of(context).textTheme.bodySmall,
                textAlign: TextAlign.center,
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _AdvancedFiltersSheet extends ConsumerStatefulWidget {
  const _AdvancedFiltersSheet();

  @override
  ConsumerState<_AdvancedFiltersSheet> createState() => _AdvancedFiltersSheetState();
}

class _AdvancedFiltersSheetState extends ConsumerState<_AdvancedFiltersSheet> {
  final Map<String, dynamic> _localFilters = {};

  final _actorCtrl = TextEditingController();
  final _directorCtrl = TextEditingController();
  final _genreCtrl = TextEditingController();
  final _yearCtrl = TextEditingController();
  final _countryCtrl = TextEditingController();
  final _studioCtrl = TextEditingController();

  double _minRating = 0.0;
  double _minDuration = 0.0;

  String _sortValue = 'popularity';
  String? _ageRatingValue;
  String? _subTypeValue;

  @override
  void initState() {
    super.initState();
    final current = ref.read(searchFiltersProvider);
    _localFilters.addAll(current);

    _actorCtrl.text = _localFilters['actor'] ?? '';
    _directorCtrl.text = _localFilters['director'] ?? '';
    _genreCtrl.text = _localFilters['genre'] ?? '';
    _yearCtrl.text = _localFilters['release_year']?.toString() ?? '';
    _countryCtrl.text = _localFilters['country'] ?? '';
    _studioCtrl.text = _localFilters['studio'] ?? '';
    
    _minRating = (_localFilters['min_rating'] as num?)?.toDouble() ?? 0.0;
    _minDuration = (_localFilters['duration_min'] as num?)?.toDouble() ?? 0.0;

    _sortValue = _localFilters['sort_by'] ?? 'popularity';
    _ageRatingValue = _localFilters['age_rating'];
    _subTypeValue = _localFilters['subscription_type'];
  }

  void _applyFilters() {
    if (_actorCtrl.text.isNotEmpty) {
      _localFilters['actor'] = _actorCtrl.text;
    } else {
      _localFilters.remove('actor');
    }

    if (_directorCtrl.text.isNotEmpty) {
      _localFilters['director'] = _directorCtrl.text;
    } else {
      _localFilters.remove('director');
    }

    if (_genreCtrl.text.isNotEmpty) {
      _localFilters['genre'] = _genreCtrl.text;
    } else {
      _localFilters.remove('genre');
    }

    if (_yearCtrl.text.isNotEmpty) {
      _localFilters['release_year'] = int.tryParse(_yearCtrl.text);
    } else {
      _localFilters.remove('release_year');
    }

    if (_countryCtrl.text.isNotEmpty) {
      _localFilters['country'] = _countryCtrl.text;
    } else {
      _localFilters.remove('country');
    }

    if (_studioCtrl.text.isNotEmpty) {
      _localFilters['studio'] = _studioCtrl.text;
    } else {
      _localFilters.remove('studio');
    }

    if (_minRating > 0) {
      _localFilters['min_rating'] = _minRating;
    } else {
      _localFilters.remove('min_rating');
    }

    if (_minDuration > 0) {
      _localFilters['duration_min'] = _minDuration.toInt();
    } else {
      _localFilters.remove('duration_min');
    }

    _localFilters['sort_by'] = _sortValue;
    
    if (_ageRatingValue != null && _ageRatingValue!.isNotEmpty) {
      _localFilters['age_rating'] = _ageRatingValue;
    } else {
      _localFilters.remove('age_rating');
    }

    if (_subTypeValue != null && _subTypeValue!.isNotEmpty) {
      _localFilters['subscription_type'] = _subTypeValue;
    } else {
      _localFilters.remove('subscription_type');
    }

    ref.read(searchFiltersProvider.notifier).state = Map.from(_localFilters);
    Navigator.pop(context);
  }

  void _clearFilters() {
    ref.read(searchFiltersProvider.notifier).state = {};
    Navigator.pop(context);
  }

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: EdgeInsets.only(
        bottom: MediaQuery.of(context).viewInsets.bottom,
        left: 24,
        right: 24,
        top: 24,
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              const Text('Advanced Filters', style: TextStyle(fontSize: 20, fontWeight: FontWeight.bold, color: Colors.white)),
              IconButton(icon: const Icon(Icons.close), onPressed: () => Navigator.pop(context)),
            ],
          ),
          const SizedBox(height: 16),
          
          Flexible(
            child: SingleChildScrollView(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  DropdownButtonFormField<String>(
                    decoration: const InputDecoration(labelText: 'Sort By'),
                    dropdownColor: const Color(0xFF1E1E2A),
                    initialValue: _sortValue,
                    items: const [
                      DropdownMenuItem(value: 'popularity', child: Text('Popularity')),
                      DropdownMenuItem(value: 'trending', child: Text('Trending')),
                      DropdownMenuItem(value: 'latest', child: Text('Latest (Release Date)')),
                      DropdownMenuItem(value: 'highest_rated', child: Text('Highest Rated')),
                      DropdownMenuItem(value: 'most_viewed', child: Text('Most Viewed')),
                      DropdownMenuItem(value: 'recently_added', child: Text('Recently Added')),
                    ],
                    onChanged: (val) {
                      if (val != null) setState(() => _sortValue = val);
                    },
                  ),
                  const SizedBox(height: 12),
                  Row(
                    children: [
                      Expanded(
                        child: DropdownButtonFormField<String?>(
                          decoration: const InputDecoration(labelText: 'Age Rating'),
                          dropdownColor: const Color(0xFF1E1E2A),
                          initialValue: _ageRatingValue,
                          items: const [
                            DropdownMenuItem(value: null, child: Text('Any')),
                            DropdownMenuItem(value: 'G', child: Text('G (General)')),
                            DropdownMenuItem(value: 'PG', child: Text('PG')),
                            DropdownMenuItem(value: 'PG-13', child: Text('PG-13')),
                            DropdownMenuItem(value: 'R', child: Text('R (Restricted)')),
                            DropdownMenuItem(value: 'NC-17', child: Text('NC-17')),
                          ],
                          onChanged: (val) => setState(() => _ageRatingValue = val),
                        ),
                      ),
                      const SizedBox(width: 12),
                      Expanded(
                        child: DropdownButtonFormField<String?>(
                          decoration: const InputDecoration(labelText: 'Subscription'),
                          dropdownColor: const Color(0xFF1E1E2A),
                          initialValue: _subTypeValue,
                          items: const [
                            DropdownMenuItem(value: null, child: Text('Any')),
                            DropdownMenuItem(value: 'free', child: Text('Free')),
                            DropdownMenuItem(value: 'premium', child: Text('Premium')),
                            DropdownMenuItem(value: 'purchased', child: Text('Purchased')),
                          ],
                          onChanged: (val) => setState(() => _subTypeValue = val),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 12),
                  TextField(
                    controller: _genreCtrl,
                    decoration: const InputDecoration(labelText: 'Genre (e.g., Action, Comedy)'),
                  ),
                  const SizedBox(height: 12),
                  TextField(
                    controller: _actorCtrl,
                    decoration: const InputDecoration(labelText: 'Actor Name'),
                  ),
                  const SizedBox(height: 12),
                  TextField(
                    controller: _directorCtrl,
                    decoration: const InputDecoration(labelText: 'Director Name'),
                  ),
                  const SizedBox(height: 12),
                  Row(
                    children: [
                      Expanded(
                        child: TextField(
                          controller: _yearCtrl,
                          keyboardType: TextInputType.number,
                          decoration: const InputDecoration(labelText: 'Release Year'),
                        ),
                      ),
                      const SizedBox(width: 12),
                      Expanded(
                        child: TextField(
                          controller: _countryCtrl,
                          decoration: const InputDecoration(labelText: 'Country'),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 12),
                  TextField(
                    controller: _studioCtrl,
                    decoration: const InputDecoration(labelText: 'Studio / Network'),
                  ),
                  const SizedBox(height: 24),
                  
                  Text('Minimum Rating: ${_minRating.toStringAsFixed(1)}', style: const TextStyle(color: Colors.white70)),
                  Slider(
                    value: _minRating,
                    min: 0,
                    max: 10,
                    divisions: 20,
                    activeColor: const Color(0xFFF43F5E),
                    onChanged: (val) => setState(() => _minRating = val),
                  ),

                  Text('Minimum Duration: ${_minDuration.toInt()} mins', style: const TextStyle(color: Colors.white70)),
                  Slider(
                    value: _minDuration,
                    min: 0,
                    max: 240,
                    divisions: 24,
                    activeColor: const Color(0xFFF43F5E),
                    onChanged: (val) => setState(() => _minDuration = val),
                  ),
                ],
              ),
            ),
          ),

          const SizedBox(height: 24),
          Row(
            children: [
              Expanded(
                child: OutlinedButton(
                  onPressed: _clearFilters,
                  child: const Text('Clear'),
                ),
              ),
              const SizedBox(width: 16),
              Expanded(
                child: ElevatedButton(
                  style: ElevatedButton.styleFrom(backgroundColor: const Color(0xFFF43F5E)),
                  onPressed: _applyFilters,
                  child: const Text('Apply'),
                ),
              ),
            ],
          ),
          const SizedBox(height: 24),
        ],
      ),
    );
  }
}
