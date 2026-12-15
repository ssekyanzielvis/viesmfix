import 'package:dio/dio.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import '../core/constants/environment.dart';

/// Client for the ViesMFlix Entertainment Community & Moderation API (`/api/v1/community`).
class CommunityApiService {
  CommunityApiService._internal() {
    _dio = Dio(
      BaseOptions(
        baseUrl: Environment.backendBaseUrl,
        connectTimeout: Environment.apiConnectTimeout,
        receiveTimeout: Environment.apiReceiveTimeout,
        headers: {'Content-Type': 'application/json'},
      ),
    );
    _dio.interceptors.add(
      InterceptorsWrapper(
        onRequest: (options, handler) {
          final session = Supabase.instance.client.auth.currentSession;
          if (session != null) {
            options.headers['Authorization'] = 'Bearer ${session.accessToken}';
          }
          handler.next(options);
        },
      ),
    );
  }

  static CommunityApiService? _instance;
  static CommunityApiService get instance =>
      _instance ??= CommunityApiService._internal();

  late final Dio _dio;

  // ── Public Collections ──────────────────────────────────────────────────────

  Future<List<Map<String, dynamic>>> getCollections({
    String? category,
    String? search,
    String sort = 'popular',
  }) async {
    final res = await _dio.get(
      '/community/collections',
      queryParameters: {
        if (category != null && category != 'all') 'category': category,
        if (search != null && search.trim().isNotEmpty) 'search': search.trim(),
        'sort': sort,
      },
    );
    final list = (res.data is Map ? res.data['collections'] : null) as List? ?? [];
    return list.map((e) => Map<String, dynamic>.from(e as Map)).toList();
  }

  Future<Map<String, dynamic>> createCollection({
    required String title,
    required String description,
    String category = 'curated',
    bool isPublic = true,
  }) async {
    final res = await _dio.post(
      '/community/collections',
      data: {
        'title': title,
        'description': description,
        'category': category,
        'is_public': isPublic,
      },
    );
    return Map<String, dynamic>.from(res.data as Map);
  }

  // ── Movie & Series Discussions ──────────────────────────────────────────────

  Future<List<Map<String, dynamic>>> getDiscussions({
    int? contentId,
    String? contentType,
    String? search,
  }) async {
    final res = await _dio.get(
      '/community/discussions',
      queryParameters: {
        if (contentId != null) 'content_id': contentId,
        if (contentType != null && contentType != 'all') 'content_type': contentType,
        if (search != null && search.trim().isNotEmpty) 'search': search.trim(),
      },
    );
    final list = (res.data is Map ? res.data['discussions'] : null) as List? ?? [];
    return list.map((e) => Map<String, dynamic>.from(e as Map)).toList();
  }

  Future<Map<String, dynamic>> getDiscussionDetail(String discussionId) async {
    final res = await _dio.get('/community/discussions/$discussionId');
    return Map<String, dynamic>.from(res.data as Map);
  }

  Future<Map<String, dynamic>> createDiscussion({
    required String title,
    required String body,
    String contentType = 'movie',
    String? contentTitle,
    bool containsSpoilers = false,
  }) async {
    final res = await _dio.post(
      '/community/discussions',
      data: {
        'title': title,
        'body': body,
        'content_type': contentType,
        if (contentTitle != null && contentTitle.trim().isNotEmpty)
          'content_title': contentTitle.trim(),
        'contains_spoilers': containsSpoilers,
      },
    );
    return Map<String, dynamic>.from(res.data as Map);
  }

  Future<Map<String, dynamic>> replyToDiscussion({
    required String discussionId,
    required String body,
    bool containsSpoilers = false,
  }) async {
    final res = await _dio.post(
      '/community/discussions/$discussionId/replies',
      data: {
        'body': body,
        'contains_spoilers': containsSpoilers,
      },
    );
    return Map<String, dynamic>.from(res.data as Map);
  }

  // ── Community Recommendations ───────────────────────────────────────────────

  Future<List<Map<String, dynamic>>> getCommunityRecommendations({
    String? moodTag,
  }) async {
    final res = await _dio.get(
      '/community/recommendations',
      queryParameters: {
        if (moodTag != null && moodTag != 'all') 'mood_tag': moodTag,
      },
    );
    final list = (res.data is Map ? res.data['recommendations'] : null) as List? ?? [];
    return list.map((e) => Map<String, dynamic>.from(e as Map)).toList();
  }

  Future<Map<String, dynamic>> createRecommendation({
    String? sourceTitle,
    required int recommendedContentId,
    required String recommendedTitle,
    required String reason,
    String recommendedContentType = 'movie',
    String moodTag = 'must_watch',
  }) async {
    final res = await _dio.post(
      '/community/recommendations',
      data: {
        if (sourceTitle != null && sourceTitle.trim().isNotEmpty)
          'source_title': sourceTitle.trim(),
        'recommended_content_id': recommendedContentId,
        'recommended_content_type': recommendedContentType,
        'recommended_title': recommendedTitle.trim(),
        'reason': reason.trim(),
        'mood_tag': moodTag,
      },
    );
    return Map<String, dynamic>.from(res.data as Map);
  }

  // ── Public Profiles & Follow System ─────────────────────────────────────────

  Future<List<Map<String, dynamic>>> getMembers({String? search}) async {
    final res = await _dio.get(
      '/community/members',
      queryParameters: {
        if (search != null && search.trim().isNotEmpty) 'search': search.trim(),
      },
    );
    final list = (res.data is Map ? res.data['members'] : null) as List? ?? [];
    return list.map((e) => Map<String, dynamic>.from(e as Map)).toList();
  }

  Future<Map<String, dynamic>> getPublicProfile(String userId) async {
    final res = await _dio.get('/community/profiles/$userId');
    return Map<String, dynamic>.from(res.data as Map);
  }

  Future<bool> toggleFollow(String targetUserId, {required bool currentlyFollowing}) async {
    if (currentlyFollowing) {
      await _dio.delete('/community/follow/$targetUserId');
      return false;
    } else {
      await _dio.post('/community/follow/$targetUserId');
      return true;
    }
  }

  // ── Likes, Reactions & Moderation Safety ────────────────────────────────────

  Future<Map<String, dynamic>> toggleReaction({
    required String targetType,
    required String targetId,
    String reactionType = 'like',
  }) async {
    final res = await _dio.post(
      '/community/reactions',
      data: {
        'target_type': targetType,
        'target_id': targetId,
        'reaction_type': reactionType,
      },
    );
    return Map<String, dynamic>.from(res.data as Map);
  }

  Future<void> reportAbuse({
    required String targetType,
    required String targetId,
    String? targetUserId,
    required String category,
    String details = '',
  }) async {
    await _dio.post(
      '/community/report',
      data: {
        'target_type': targetType,
        'target_id': targetId,
        if (targetUserId != null) 'target_user_id': targetUserId,
        'category': category,
        'details': details,
      },
    );
  }

  Future<void> blockUser(String targetUserId) async {
    await _dio.post('/community/block/$targetUserId');
  }
}
