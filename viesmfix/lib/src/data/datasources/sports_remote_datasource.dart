import 'dart:convert';
import 'package:dio/dio.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import '../models/sport_event_model.dart';
import '../../core/constants/environment.dart';
import '../../services/api/backend_api_service.dart';

/// Remote data source for sports using FastAPI backend with Supabase L2 repository fallback.
/// Never exposes or uses SPORTS_API_KEY on the client.
class SportsRemoteDataSource {
  final Dio dio;
  final SupabaseClient supabase;

  final List<String> functionNames;

  SportsRemoteDataSource({
    required this.dio,
    required this.supabase,
    String? edgeFunctionUrl,
  }) : functionNames = [
         Environment.sportsFunctionName,
         'sports',
         'sports_api',
         'sports-api',
       ];

  Future<Map<String, dynamic>> _invoke(
    String subpath,
    Map<String, dynamic> body,
  ) async {
    final cleanParams = <String, dynamic>{};
    body.forEach((key, value) {
      if (value != null) cleanParams[key] = value;
    });

    final response = await dio
        .get(
          '${Environment.backendBaseUrl}/sports/$subpath',
          queryParameters: cleanParams,
          options: Options(
            sendTimeout: const Duration(seconds: 5),
            receiveTimeout: const Duration(seconds: 8),
            headers: {'Content-Type': 'application/json'},
          ),
        )
        .timeout(const Duration(seconds: 8));
    return response.data is Map<String, dynamic>
        ? response.data
        : jsonDecode(response.data.toString());
  }

  /// Read synchronized fixtures from Supabase `public.sports_fixtures` when local FastAPI is unreachable.
  Future<List<SportEventModel>> _fetchFromSupabaseRepository({
    String? statusCategory,
    int? leagueId,
    int? fixtureId,
    int limit = 40,
  }) async {
    try {
      final bRows = await supabase
          .from('sports_live_broadcasts')
          .select()
          .inFilter('status', ['live', 'scheduled']);
      final bMap = <int, Map<String, dynamic>>{};
      for (final b in (bRows as List)) {
        final bm = Map<String, dynamic>.from(b as Map);
        final fid = (bm['fixture_id'] as num?)?.toInt();
        if (fid != null) bMap[fid] = bm;
      }

      var query = supabase.from('sports_fixtures').select();
      if (fixtureId != null) {
        query = query.eq('fixture_id', fixtureId);
      }
      if (statusCategory != null && statusCategory.isNotEmpty) {
        query = query.eq('status_category', statusCategory);
      }
      if (leagueId != null) {
        query = query.eq('league_id', leagueId);
      }
      final rows = await query.order('kickoff_at', ascending: true).limit(limit);
      final rawList = List<Map<String, dynamic>>.from(
        (rows as List).map((e) => Map<String, dynamic>.from(e as Map)),
      ).where((r) {
        final fid = (r['fixture_id'] as num?)?.toInt() ?? 0;
        return fid != 900101 && fid != 9999001;
      }).toList();
      return rawList.map((r) => _adaptSupabaseRow(r, bMap)).toList();
    } catch (_) {
      return [];
    }
  }

  SportEventModel _adaptSupabaseRow(
    Map<String, dynamic> row,
    Map<int, Map<String, dynamic>> bMap,
  ) {
    final fid = (row['fixture_id'] as num?)?.toInt() ?? 0;
    final lid = (row['league_id'] as num?)?.toInt() ?? 1;
    final statusCat = (row['status_category'] ?? 'upcoming').toString();
    final statusShort = (row['status_short'] ?? 'NS').toString();
    final elapsed = (row['elapsed_minutes'] as num?)?.toInt();
    final timeStr = elapsed != null
        ? "$elapsed'"
        : (statusShort.isNotEmpty ? statusShort : null);
    final hGoals = (row['home_goals'] as num?)?.toInt() ?? 0;
    final aGoals = (row['away_goals'] as num?)?.toInt() ?? 0;

    final bcast = bMap[fid];
    final hasStream = bcast != null &&
        bcast['is_verified_playable'] == true &&
        (bcast['stream_url']?.toString().trim().isNotEmpty ?? false);
    final tier = bcast?['access_tier']?.toString() ?? 'free';

    final adapted = <String, dynamic>{
      'id': fid.toString(),
      'home_team': (row['home_team_name'] ?? 'Home Team').toString(),
      'away_team': (row['away_team_name'] ?? 'Away Team').toString(),
      'home_team_logo': row['home_team_logo']?.toString(),
      'away_team_logo': row['away_team_logo']?.toString(),
      'league': {
        'id': lid.toString(),
        'name': (row['league_name'] ?? 'Football League').toString(),
        'logo': row['league_logo']?.toString(),
        'country': row['league_country']?.toString(),
        'sport_type': 'football',
      },
      'sport_type': 'football',
      'start_time':
          (row['kickoff_at'] ?? DateTime.now().toUtc().toIso8601String())
              .toString(),
      'status': statusCat,
      'score': {
        'home_score': hGoals,
        'away_score': aGoals,
        'period': statusShort,
        'time': timeStr,
      },
      'venue': row['venue_name']?.toString(),
      'streaming_options': hasStream
          ? [
              {
                'id': 'vmf_broadcast_$fid',
                'provider': {
                  'id': 'viesmfix',
                  'name': 'ViesMFlix Live Sports',
                  'type': tier == 'free' ? 'free' : 'subscription',
                },
                'requires_subscription': tier != 'free',
                'web_link': bcast['stream_url']?.toString(),
                'type': 'live',
              },
            ]
          : const [],
    };
    return SportEventModel.fromJson(adapted);
  }

  /// Fetch live matches (FastAPI -> Supabase Sports Repository)
  Future<List<SportEventModel>> getLiveMatches({
    String? sportType,
    String? leagueId,
    String? region,
  }) async {
    try {
      final data = await _invoke('live', {
        'sport_type': sportType,
        'league_id': leagueId,
        'region': region,
      });

      final root = data['data'] is Map<String, dynamic> ? data['data'] : data;
      final status = (root['status'] ?? data['status'])?.toString();
      final rawEvents = (root['events'] ?? root['matches']) as List?;
      if (status == 'success' || status == 'ok' || rawEvents != null) {
        final list = rawEvents ?? const [];
        return list.map((json) => SportEventModel.fromJson(json)).toList();
      }
    } catch (_) {}

    final lid = leagueId != null ? int.tryParse(leagueId) : null;
    try {
      final res = await BackendApiService.instance.getSportsFixtures(
        leagueId: lid,
        live: true,
      );
      final events = (res['events'] ?? res['fixtures']) as List? ?? const [];
      if (events.isNotEmpty) {
        return events
            .whereType<Map>()
            .map((e) => SportEventModel.fromJson(Map<String, dynamic>.from(e)))
            .toList();
      }
    } catch (_) {}

    final supaLive = await _fetchFromSupabaseRepository(
      statusCategory: 'live',
      leagueId: lid,
    );
    if (supaLive.isNotEmpty) return supaLive;

    return _fetchFromSupabaseRepository(leagueId: lid, limit: 25);
  }

  /// Fetch upcoming matches (FastAPI -> Supabase Sports Repository)
  Future<List<SportEventModel>> getUpcomingMatches({
    String? sportType,
    String? leagueId,
    String? region,
    String? fromDate,
    String? toDate,
    int page = 1,
    int pageSize = 25,
  }) async {
    try {
      final data = await _invoke('upcoming', {
        'sport_type': sportType,
        'league_id': leagueId,
        'region': region,
        'from_date': fromDate,
        'to_date': toDate,
        'page': page,
        'page_size': pageSize,
      });

      final root = data['data'] is Map<String, dynamic> ? data['data'] : data;
      final status = (root['status'] ?? data['status'])?.toString();
      final rawEvents = (root['events'] ?? root['matches']) as List?;
      if (status == 'success' || status == 'ok' || rawEvents != null) {
        final list = rawEvents ?? const [];
        return list.map((json) => SportEventModel.fromJson(json)).toList();
      }
    } catch (_) {}

    final lid = leagueId != null ? int.tryParse(leagueId) : null;
    try {
      final res = await BackendApiService.instance.getSportsFixtures(
        leagueId: lid,
        date: fromDate,
      );
      final events = (res['events'] ?? res['fixtures']) as List? ?? const [];
      if (events.isNotEmpty) {
        return events
            .whereType<Map>()
            .map((e) => SportEventModel.fromJson(Map<String, dynamic>.from(e)))
            .toList();
      }
    } catch (_) {}

    return _fetchFromSupabaseRepository(
      leagueId: lid,
      limit: pageSize,
    );
  }

  /// Get match details
  Future<SportEventModel> getMatchDetails(String matchId) async {
    final cleanId = matchId.replaceFirst('sport_', '').trim();
    try {
      final data = await _invoke('match/$cleanId', {});
      final root = data['data'] is Map<String, dynamic> ? data['data'] : data;
      final status = (root['status'] ?? data['status'])?.toString();
      final ev = (root['event'] ?? root['match_centre'] ?? root['match']) as Map<String, dynamic>?;
      if (status == 'success' || status == 'ok' || ev != null) {
        return SportEventModel.fromJson(ev ?? root);
      }
    } catch (_) {}

    final fid = int.tryParse(cleanId);
    if (fid != null) {
      final supaRows = await _fetchFromSupabaseRepository(fixtureId: fid, limit: 1);
      if (supaRows.isNotEmpty) return supaRows.first;
    }

    final anyRows = await _fetchFromSupabaseRepository(limit: 1);
    if (anyRows.isNotEmpty) return anyRows.first;
    throw Exception('Match details temporarily unavailable');
  }

  /// Search matches
  Future<List<SportEventModel>> searchMatches({
    required String query,
    String? sportType,
    String? status,
    String? fromDate,
    String? toDate,
  }) async {
    try {
      final data = await _invoke('search', {
        'query': query,
        'sport_type': sportType,
        'status': status,
        'from_date': fromDate,
        'to_date': toDate,
      });
      final root = data['data'] is Map<String, dynamic> ? data['data'] : data;
      final respStatus = (root['status'] ?? data['status'])?.toString();
      final rawEvents = (root['events'] ?? root['matches']) as List?;
      if (respStatus == 'success' || respStatus == 'ok' || rawEvents != null) {
        final list = rawEvents ?? const [];
        return list.map((json) => SportEventModel.fromJson(json)).toList();
      }
    } catch (_) {}

    final all = await _fetchFromSupabaseRepository(limit: 60);
    final q = query.trim().toLowerCase();
    if (q.isEmpty) return all;
    return all
        .where(
          (e) =>
              e.homeTeam.toLowerCase().contains(q) ||
              e.awayTeam.toLowerCase().contains(q) ||
              e.league.name.toLowerCase().contains(q),
        )
        .toList();
  }

  /// Get leagues
  Future<List<LeagueModel>> getLeagues({
    String? sportType,
    String? country,
  }) async {
    try {
      final data = await _invoke('competitions', {
        'sport_type': sportType,
        'country': country,
      });
      final root = data['data'] is Map<String, dynamic> ? data['data'] : data;
      final status = (root['status'] ?? data['status'])?.toString();
      final rawLeagues = (root['competitions'] ?? root['leagues']) as List?;
      if (status == 'success' || status == 'ok' || rawLeagues != null) {
        final list = rawLeagues ?? const [];
        return list.map((json) => LeagueModel.fromJson(json)).toList();
      }
    } catch (_) {}

    try {
      final rows = await supabase
          .from('sports_competitions')
          .select()
          .neq('priority', 'disabled')
          .order('sort_order', ascending: true)
          .limit(30);
      return (rows as List).map((r) {
        final m = Map<String, dynamic>.from(r as Map);
        return LeagueModel(
          id: (m['league_id'] ?? '39').toString(),
          name: (m['name'] ?? 'Football').toString(),
          logo: m['logo_url']?.toString(),
          country: m['country_name']?.toString(),
          sportType: 'football',
        );
      }).toList();
    } catch (_) {
      return [];
    }
  }

  /// Get streaming providers
  Future<List<StreamingProviderModel>> getStreamingProviders({
    String? region,
  }) async {
    try {
      final data = await _invoke('providers', {'region': region});
      final root = data['data'] is Map<String, dynamic> ? data['data'] : data;
      final rawProviders = (root['providers'] ?? root['platforms']) as List?;
      if (rawProviders != null) {
        return rawProviders
            .map((json) => StreamingProviderModel.fromJson(json))
            .toList();
      }
    } catch (_) {}

    return [
      StreamingProviderModel(
        id: 'viesmfix',
        name: 'ViesMFlix Live Sports',
        type: 'subscription',
      ),
    ];
  }

  /// Get streaming options for a match (never fabricates unlinked streams)
  Future<List<StreamingOptionModel>> getStreamingOptions({
    required String matchId,
    String? region,
  }) async {
    final cleanId = matchId.replaceFirst('sport_', '').trim();
    try {
      final data = await _invoke('streaming/$cleanId', {'region': region});
      final root = data['data'] is Map<String, dynamic> ? data['data'] : data;
      final rawOptions = (root['options'] ?? root['streams']) as List?;
      if (rawOptions != null) {
        return rawOptions
            .map((json) => StreamingOptionModel.fromJson(json))
            .toList();
      }
    } catch (_) {}

    return const [];
  }

  Stream<SportEventModel> subscribeToMatchUpdates(String matchId) {
    final cleanId = int.tryParse(matchId.replaceFirst('sport_', '').trim()) ?? 0;
    final stream = supabase
        .from('sports_fixtures')
        .stream(primaryKey: ['fixture_id']);

    return stream.map((data) {
      final filtered = data.where((row) => row['fixture_id'] == cleanId).toList();
      if (filtered.isEmpty) throw Exception('Match not found');
      return _adaptSupabaseRow(filtered.first, const {});
    });
  }

  Stream<List<SportEventModel>> subscribeToLiveMatches({
    String? sportType,
    String? leagueId,
  }) {
    final stream = supabase
        .from('sports_fixtures')
        .stream(primaryKey: ['fixture_id']);

    return stream.map((data) {
      Iterable<Map<String, dynamic>> rows = data;
      rows = rows.where((row) => row['status_category'] == 'live');
      if (leagueId != null) {
        rows = rows.where((row) => row['league_id'].toString() == leagueId);
      }
      return rows.map((row) => _adaptSupabaseRow(row, const {})).toList();
    });
  }
}
