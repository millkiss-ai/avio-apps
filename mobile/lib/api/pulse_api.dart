import 'package:dio/dio.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// True when [value] looks like a deliverable email address.
bool isEmailAddress(String value) {
  final email = value.trim();
  return email.length <= 254 && RegExp(r'^[^\s@]+@[^\s@]+\.[^\s@]+$').hasMatch(email);
}

/// Server-provided cooldown when the API throttles verification resends.
int? pulseRetryAfterSeconds(Object error) {
  if (error is! DioException) return null;
  final data = error.response?.data;
  if (data is Map && data['retryAfterSeconds'] is num) {
    return (data['retryAfterSeconds'] as num).toInt();
  }
  return null;
}

class PulseApi extends ChangeNotifier {
  static String get _baseUrl {
    const configuredUrl = String.fromEnvironment('API_BASE_URL');
    if (configuredUrl.isNotEmpty) return configuredUrl;
    if (kIsWeb) {
      // When opened from another device on the same Wi-Fi (e.g. a phone),
      // use the host the page was loaded from instead of localhost.
      final host = Uri.base.host;
      if (host.isNotEmpty && host != 'localhost' && host != '127.0.0.1') {
        return 'http://$host:3000/api';
      }
      return 'http://localhost:3000/api';
    }
    return 'http://10.0.2.2:3000/api';
  }

  /// Socket.IO origin (the API base URL without the trailing `/api`).
  static String get socketBaseUrl => _baseUrl.replaceFirst(RegExp(r'/api/?$'), '');

  /// Reads the stored access token (used by the realtime socket handshake).
  Future<String?> readAccessToken() => _storage.read('accessToken');

  final Dio dio = Dio(BaseOptions(
    baseUrl: _baseUrl,
  ));
  final _PulseTokenStore _storage = const _PulseTokenStore();
  Map<String, dynamic>? currentUser;

  PulseApi() {
    dio.interceptors.add(InterceptorsWrapper(
      onRequest: (options, handler) async {
        final token = await _storage.read('accessToken');
        if (token != null) options.headers['Authorization'] = 'Bearer $token';
        handler.next(options);
      },
      onError: (error, handler) async {
        if (error.response?.statusCode == 401) {
          await logout();
        }
        handler.next(error);
      },
    ));
  }

  Future<void> restoreSession() async {
    final token = await _storage.read('accessToken');
    if (token == null) return;
    final response = await dio.get('/auth/me');
    currentUser = response.data as Map<String, dynamic>;
    notifyListeners();
  }

  /// Creates an unverified account. The API emails a six-digit code and
  /// returns `{requiresEmailVerification, email, expiresInSeconds,
  /// resendAfterSeconds}` instead of a session; call [verifyEmail] to finish.
  Future<Map<String, dynamic>> register(Map<String, dynamic> data) async {
    final response = await dio.post('/auth/register', data: data);
    return Map<String, dynamic>.from(response.data as Map);
  }

  /// Verifies the emailed six-digit code and stores the returned session.
  Future<void> verifyEmail(String email, String code) async {
    final response = await dio.post('/auth/verify-email', data: {
      'email': email,
      'code': code,
    });
    await _saveSession(Map<String, dynamic>.from(response.data as Map));
  }

  /// Re-sends the verification code to an unverified email address.
  Future<Map<String, dynamic>> resendVerificationCode(String email) async {
    final response = await dio.post('/auth/resend-verification', data: {
      'email': email,
    });
    return Map<String, dynamic>.from(response.data as Map);
  }

  /// Requests a six-digit password reset code for [email]. The API returns the
  /// same generic response whether or not an account uses the address.
  Future<Map<String, dynamic>> forgotPassword(String email) async {
    final response = await dio.post('/auth/forgot-password', data: {
      'email': email,
    });
    return Map<String, dynamic>.from(response.data as Map);
  }

  /// Completes password recovery with the emailed code and a new password.
  /// No session is created; the user signs in with the new password.
  Future<void> resetPassword({
    required String email,
    required String code,
    required String newPassword,
    String? confirmPassword,
  }) async {
    await dio.post('/auth/reset-password', data: {
      'email': email,
      'code': code,
      'newPassword': newPassword,
      if (confirmPassword != null) 'confirmPassword': confirmPassword,
    });
  }

  Future<void> login(String identifier, String password) async {
    final response = await dio.post('/auth/login', data: {
      'identifier': identifier,
      'password': password,
    });
    await _saveSession(response.data);
  }

  void updateProfileLocally(Map<String, dynamic> profileUpdates) {
    if (currentUser == null) return;
    final profile = Map<String, dynamic>.from(
      currentUser!['profile'] as Map<String, dynamic>? ?? const {},
    );
    profile.addAll(profileUpdates);
    currentUser = Map<String, dynamic>.from(currentUser!)..['profile'] = profile;
    notifyListeners();
  }

  Future<void> updateProfileOnServer(Map<String, dynamic> profileUpdates) async {
    await dio.post('/users/me/profile', data: profileUpdates);
  }

  Future<void> logout() async {
    await _storage.deleteAll();
    currentUser = null;
    notifyListeners();
  }

  Future<void> _saveSession(Map<String, dynamic> data) async {
    await _storage.write('accessToken', data['accessToken'] as String);
    await _storage.write('refreshToken', data['refreshToken'] as String);
    await restoreSession();
  }

  Future<List<dynamic>> getDiscover([
    String? search,
    String sort = 'recommended',
    String? country,
    int? ageMin,
    int? ageMax,
    bool onlineOnly = false,
  ]) async {
    final response = await dio.get('/discover', queryParameters: {
      if (search != null) 'search': search,
      'take': 500,
      'skip': 0,
      'sort': sort,
      if (country != null) 'country': country,
      if (ageMin != null) 'ageMin': ageMin,
      if (ageMax != null) 'ageMax': ageMax,
      'online': onlineOnly ? 'true' : 'false',
    });
    return response.data as List<dynamic>;
  }

  Future<List<dynamic>> getFeed() async {
    final response = await dio.get('/feed');
    return response.data as List<dynamic>;
  }

  Future<void> createPost(String text) async {
    await dio.post('/posts', data: {'text': text});
  }

  Future<void> follow(String userId) async {
    await dio.post('/users/$userId/follow');
  }

  // --- Live chat & messaging (Module 5, Pages 19-23) ---

  Map<String, dynamic>? _chatOptionsCache;

  /// Languages, sticker packs, reaction emojis, report reasons and limits.
  /// Cached per session because the catalog is static.
  Future<Map<String, dynamic>> getChatOptions({bool refresh = false}) async {
    final cached = _chatOptionsCache;
    if (!refresh && cached != null) return cached;
    final response = await dio.get('/chat/options');
    final data = Map<String, dynamic>.from(response.data as Map);
    _chatOptionsCache = data;
    return data;
  }

  /// Conversations, requests, online contacts, counts and search (Page 19).
  Future<Map<String, dynamic>> getChatDashboard({String? q}) async {
    final query = q?.trim() ?? '';
    final response = await dio.get('/chat/dashboard', queryParameters: {
      if (query.isNotEmpty) 'q': query,
    });
    return Map<String, dynamic>.from(response.data as Map);
  }

  /// Incoming and outgoing message requests (Page 21).
  Future<Map<String, dynamic>> getChatRequests() async {
    final response = await dio.get('/chat/requests');
    return Map<String, dynamic>.from(response.data as Map);
  }

  /// Starts (or reopens) a 1:1 chat. New chats begin as message requests.
  /// Returns the conversation summary used by [ChatThreadScreen].
  Future<Map<String, dynamic>> startConversation(String userId) async {
    final response = await dio.post('/chat/conversations/with/$userId');
    final data = Map<String, dynamic>.from(response.data as Map);
    final conversation = data['conversation'];
    if (conversation is Map) return Map<String, dynamic>.from(conversation);
    return data;
  }

  /// Full messages payload for a conversation (Page 20).
  Future<Map<String, dynamic>> getChatMessages(String conversationId) async {
    final response = await dio.get('/chat/conversations/$conversationId/messages');
    return Map<String, dynamic>.from(response.data as Map);
  }

  /// Sends any message type: `{text, type, mediaUrl, mediaName, durationMs,
  /// stickerId, replyToId}`.
  Future<Map<String, dynamic>> sendChatMessage(
    String conversationId,
    Map<String, dynamic> data,
  ) async {
    final response = await dio.post(
      '/chat/conversations/$conversationId/messages',
      data: data,
    );
    return Map<String, dynamic>.from(response.data as Map);
  }

  Future<Map<String, dynamic>> markChatRead(String conversationId) async {
    final response = await dio.post('/chat/conversations/$conversationId/read');
    return Map<String, dynamic>.from(response.data as Map);
  }

  /// REST typing fallback when the realtime socket isn't connected.
  Future<void> sendChatTyping(String conversationId, bool typing) async {
    await dio.post(
      '/chat/conversations/$conversationId/typing',
      data: {'typing': typing},
    );
  }

  /// Conversation details for Page 22: profile, mute state, media counts.
  Future<Map<String, dynamic>> getConversationInfo(String conversationId) async {
    final response = await dio.get('/chat/conversations/$conversationId/info');
    return Map<String, dynamic>.from(response.data as Map);
  }

  /// Searches messages in one conversation (Page 22).
  Future<Map<String, dynamic>> searchConversationMessages(
    String conversationId,
    String query,
  ) async {
    final response = await dio.get(
      '/chat/conversations/$conversationId/messages/search',
      queryParameters: {'q': query},
    );
    return Map<String, dynamic>.from(response.data as Map);
  }

  /// Shared photos, videos, voice messages and files in a conversation.
  Future<Map<String, dynamic>> getConversationMedia(String conversationId) async {
    final response = await dio.get('/chat/conversations/$conversationId/media');
    return Map<String, dynamic>.from(response.data as Map);
  }

  Future<Map<String, dynamic>> updateConversationSettings(
    String conversationId, {
    bool? muted,
  }) async {
    final response = await dio.patch(
      '/chat/conversations/$conversationId/settings',
      data: {if (muted != null) 'muted': muted},
    );
    return Map<String, dynamic>.from(response.data as Map);
  }

  Future<Map<String, dynamic>> deleteConversation(String conversationId) async {
    final response = await dio.delete('/chat/conversations/$conversationId');
    return Map<String, dynamic>.from(response.data as Map);
  }

  Future<Map<String, dynamic>> acceptChatRequest(String conversationId) async {
    final response = await dio.post('/chat/conversations/$conversationId/request/accept');
    return Map<String, dynamic>.from(response.data as Map);
  }

  Future<Map<String, dynamic>> declineChatRequest(String conversationId) async {
    final response = await dio.post('/chat/conversations/$conversationId/request/decline');
    return Map<String, dynamic>.from(response.data as Map);
  }

  Future<Map<String, dynamic>> blockConversationUser(String conversationId) async {
    final response = await dio.post('/chat/conversations/$conversationId/block');
    return Map<String, dynamic>.from(response.data as Map);
  }

  Future<Map<String, dynamic>> reportConversationUser(
    String conversationId, {
    required String reason,
    String? details,
    String? messageId,
    bool block = false,
  }) async {
    final response = await dio.post(
      '/chat/conversations/$conversationId/report',
      data: {
        'reason': reason,
        if (details != null && details.trim().isNotEmpty) 'details': details.trim(),
        if (messageId != null) 'messageId': messageId,
        'block': block,
      },
    );
    return Map<String, dynamic>.from(response.data as Map);
  }

  /// Adds, swaps or removes the signed-in user's reaction (toggles emoji).
  Future<Map<String, dynamic>> toggleChatReaction(
    String messageId,
    String emoji,
  ) async {
    final response = await dio.post(
      '/chat/messages/$messageId/reactions',
      data: {'emoji': emoji},
    );
    return Map<String, dynamic>.from(response.data as Map);
  }

  /// [scope] is `everyone` (own messages, tombstone) or `me` (hide for self).
  Future<Map<String, dynamic>> deleteChatMessage(
    String messageId, {
    String scope = 'everyone',
  }) async {
    final response = await dio.delete(
      '/chat/messages/$messageId',
      queryParameters: {'scope': scope},
    );
    return Map<String, dynamic>.from(response.data as Map);
  }

  /// On-demand translation for a single message (Page 23).
  Future<Map<String, dynamic>> translateChatMessage(
    String messageId, {
    String? targetLanguage,
  }) async {
    final response = await dio.post(
      '/chat/messages/$messageId/translate',
      data: {if (targetLanguage != null) 'targetLanguage': targetLanguage},
    );
    return Map<String, dynamic>.from(response.data as Map);
  }

  Future<Map<String, dynamic>> getTranslationSettings() async {
    final response = await dio.get('/chat/translation/settings');
    return Map<String, dynamic>.from(response.data as Map);
  }

  Future<Map<String, dynamic>> updateTranslationSettings({
    String? preferredLanguage,
    bool? translationEnabled,
    bool? translateOutgoing,
  }) async {
    final response = await dio.patch('/chat/translation/settings', data: {
      if (preferredLanguage != null) 'preferredLanguage': preferredLanguage,
      if (translationEnabled != null) 'translationEnabled': translationEnabled,
      if (translateOutgoing != null) 'translateOutgoing': translateOutgoing,
    });
    return Map<String, dynamic>.from(response.data as Map);
  }

  // --- Voice & Video Calling (Modules 6-7, Pages 24-29) ---

  Map<String, dynamic>? _callOptionsCache;

  /// ICE servers, ring timeout, call filters and supported call kinds.
  Future<Map<String, dynamic>> getCallOptions({bool refresh = false}) async {
    final cached = _callOptionsCache;
    if (!refresh && cached != null) return cached;
    final response = await dio.get('/calls/options');
    final data = Map<String, dynamic>.from(response.data as Map);
    _callOptionsCache = data;
    return data;
  }

  /// Call history (Pages 26 & 29): filter = all/missed/incoming/outgoing,
  /// kind = voice (default, Page 26) or video (Page 29).
  Future<Map<String, dynamic>> getCallHistory({
    String filter = 'all',
    String kind = 'voice',
  }) async {
    final response = await dio.get('/calls/history', queryParameters: {
      if (filter.isNotEmpty) 'filter': filter,
      if (kind.isNotEmpty) 'kind': kind,
    });
    return Map<String, dynamic>.from(response.data as Map);
  }

  /// Rings [calleeId] with a WebRTC SDP [offer]: `kind` VOICE (Page 24) or VIDEO (Page 27).
  Future<Map<String, dynamic>> startCall({
    required String calleeId,
    required Map<String, String> offer,
    String kind = 'VOICE',
  }) async {
    final response = await dio.post('/calls', data: {
      'calleeId': calleeId,
      'kind': kind,
      'offer': offer,
    });
    return Map<String, dynamic>.from(response.data as Map);
  }

  /// Accepts an incoming call with a WebRTC SDP [answer] (Pages 25 & 28).
  Future<Map<String, dynamic>> acceptCall(
    String callId, {
    required Map<String, String> answer,
  }) async {
    final response = await dio.post('/calls/$callId/accept', data: {
      'answer': answer,
    });
    return Map<String, dynamic>.from(response.data as Map);
  }

  /// Declines a ringing incoming voice or video call (Pages 25 & 28).
  Future<Map<String, dynamic>> rejectCall(String callId) async {
    final response = await dio.post('/calls/$callId/reject');
    return Map<String, dynamic>.from(response.data as Map);
  }

  /// Cancels a ringing call or ends an ongoing call (Pages 24 & 27).
  Future<Map<String, dynamic>> endCall(String callId) async {
    final response = await dio.post('/calls/$callId/end');
    return Map<String, dynamic>.from(response.data as Map);
  }

  /// Relays one trickled ICE candidate to the other participant.
  Future<void> sendCallIceCandidate(
    String callId,
    Map<String, dynamic> candidate,
  ) async {
    await dio.post('/calls/$callId/ice', data: {'candidate': candidate});
  }

  // --- Discovery & Matching (Module 3) ---

  Future<Map<String, dynamic>> getDiscoveryOptions() async {
    final response = await dio.get('/discovery/options');
    return Map<String, dynamic>.from(response.data as Map);
  }

  /// Returns `{scope, total, items}` for one of the discovery scopes:
  /// recommended, global, nearby, popular, new.
  Future<Map<String, dynamic>> discoveryPeople({
    String scope = 'recommended',
    String? search,
    String? username,
    String? gender,
    int? age,
    int? ageMin,
    int? ageMax,
    String? country,
    String? city,
    List<String>? interests,
    int? minRank,
    int? maxDistanceKm,
    bool onlineOnly = false,
    String? intent,
    int take = 50,
    int skip = 0,
  }) async {
    final response = await dio.get('/discovery/people', queryParameters: {
      'scope': scope,
      ..._discoveryParams(
        search: search,
        username: username,
        gender: gender,
        age: age,
        ageMin: ageMin,
        ageMax: ageMax,
        country: country,
        city: city,
        interests: interests,
        minRank: minRank,
        maxDistanceKm: maxDistanceKm,
        onlineOnly: onlineOnly,
        intent: intent,
        take: take,
        skip: skip,
      ),
    });
    return Map<String, dynamic>.from(response.data as Map);
  }

  /// Returns `{user, message}`: a random available match or `user: null`.
  Future<Map<String, dynamic>> quickMatch({
    String? gender,
    int? ageMin,
    int? ageMax,
    String? country,
    String? city,
    String? intent,
    int? minRank,
    bool onlineOnly = false,
    List<String> exclude = const [],
  }) async {
    final response = await dio.get('/discovery/quick-match', queryParameters: {
      ..._discoveryParams(
        gender: gender,
        ageMin: ageMin,
        ageMax: ageMax,
        country: country,
        city: city,
        intent: intent,
        minRank: minRank,
        onlineOnly: onlineOnly,
        exclude: exclude,
      ),
    });
    return Map<String, dynamic>.from(response.data as Map);
  }

  /// Search users by username, country, city, age, gender or interests.
  Future<Map<String, dynamic>> searchUsers({
    String? username,
    String? country,
    String? city,
    int? age,
    String? gender,
    List<String>? interests,
  }) async {
    final response = await dio.get('/discovery/search', queryParameters: {
      ..._discoveryParams(
        username: username,
        country: country,
        city: city,
        age: age,
        gender: gender,
        interests: interests,
      ),
    });
    return Map<String, dynamic>.from(response.data as Map);
  }

  Future<void> touchActivity() async {
    await dio.post('/discovery/activity');
  }

  Map<String, dynamic> _discoveryParams({
    String? search,
    String? username,
    String? gender,
    int? age,
    int? ageMin,
    int? ageMax,
    String? country,
    String? city,
    List<String>? interests,
    int? minRank,
    int? maxDistanceKm,
    bool onlineOnly = false,
    String? intent,
    int? take,
    int? skip,
    List<String>? exclude,
  }) {
    return {
      if (search != null && search.isNotEmpty) 'search': search,
      if (username != null && username.isNotEmpty) 'username': username,
      if (gender != null && gender.isNotEmpty) 'gender': gender,
      if (age != null) 'age': age,
      if (ageMin != null) 'ageMin': ageMin,
      if (ageMax != null) 'ageMax': ageMax,
      if (country != null && country.isNotEmpty) 'country': country,
      if (city != null && city.isNotEmpty) 'city': city,
      if (interests != null && interests.isNotEmpty) 'interests': interests.join(','),
      if (minRank != null) 'minRank': minRank,
      if (maxDistanceKm != null) 'maxDistanceKm': maxDistanceKm,
      if (onlineOnly) 'onlineOnly': 'true',
      if (intent != null && intent.isNotEmpty) 'intent': intent,
      if (take != null) 'take': take,
      if (skip != null && skip > 0) 'skip': skip,
      if (exclude != null && exclude.isNotEmpty) 'exclude': exclude.join(','),
    };
  }

  // --- User profiles (Module 4) ---

  /// Re-fetches `/auth/me` so [currentUser] reflects profile edits.
  Future<void> refreshSession() => restoreSession();

  Future<void> unfollowUser(String userId) async {
    await dio.delete('/users/$userId/follow');
  }

  Future<Map<String, dynamic>> getProfileOptions() async {
    final response = await dio.get('/profile/options');
    return Map<String, dynamic>.from(response.data as Map);
  }

  /// The signed-in user's full profile with stats and gallery (Page 15).
  Future<Map<String, dynamic>> getMyProfile() async {
    final response = await dio.get('/profile/me');
    return Map<String, dynamic>.from(response.data as Map);
  }

  /// Another user's profile. Records a profile view on the server.
  Future<Map<String, dynamic>> getUserProfile(String username) async {
    final response = await dio.get('/profile/users/${Uri.encodeComponent(username)}');
    return Map<String, dynamic>.from(response.data as Map);
  }

  /// Updates only the fields present in [changes] (Page 17).
  Future<Map<String, dynamic>> updateMyProfile(Map<String, dynamic> changes) async {
    final response = await dio.patch('/profile/me', data: changes);
    return Map<String, dynamic>.from(response.data as Map);
  }

  /// Relationship status, intentions and their public visibility (Page 18).
  Future<Map<String, dynamic>> updateRelationship(Map<String, dynamic> changes) async {
    final response = await dio.post('/profile/me/relationship', data: changes);
    return Map<String, dynamic>.from(response.data as Map);
  }

  /// Own gallery: `{items, visibility, avatarUrl, coverUrl, limits}` (Page 16).
  Future<Map<String, dynamic>> getGallery() async {
    final response = await dio.get('/profile/me/gallery');
    return Map<String, dynamic>.from(response.data as Map);
  }

  Future<Map<String, dynamic>> addGalleryItem({
    required String type,
    required String dataUrl,
  }) async {
    final response = await dio.post(
      '/profile/me/gallery',
      data: {'type': type, 'dataUrl': dataUrl},
    );
    return Map<String, dynamic>.from(response.data as Map);
  }

  Future<Map<String, dynamic>> deleteGalleryItem(String itemId) async {
    final response = await dio.delete('/profile/me/gallery/$itemId');
    return Map<String, dynamic>.from(response.data as Map);
  }

  Future<Map<String, dynamic>> reorderGallery(List<String> ids) async {
    final response = await dio.patch('/profile/me/gallery/reorder', data: {'ids': ids});
    return Map<String, dynamic>.from(response.data as Map);
  }

  Future<Map<String, dynamic>> setGalleryAvatar(String itemId) async {
    final response = await dio.post('/profile/me/gallery/$itemId/avatar');
    return Map<String, dynamic>.from(response.data as Map);
  }

  Future<Map<String, dynamic>> setGalleryCover(String itemId) async {
    final response = await dio.post('/profile/me/gallery/$itemId/cover');
    return Map<String, dynamic>.from(response.data as Map);
  }

  Future<Map<String, dynamic>> setGalleryPrivacy(String visibility) async {
    final response = await dio.patch(
      '/profile/me/gallery/privacy',
      data: {'visibility': visibility},
    );
    return Map<String, dynamic>.from(response.data as Map);
  }

  // --- Social Community (Module 8, Pages 30-34) ---

  Map<String, dynamic>? _socialOptionsCache;

  /// Audiences, feed scopes, report reasons and upload limits (Pages 30-33).
  Future<Map<String, dynamic>> getSocialOptions({bool refresh = false}) async {
    final cached = _socialOptionsCache;
    if (!refresh && cached != null) return cached;
    final response = await dio.get('/social/options');
    final data = Map<String, dynamic>.from(response.data as Map);
    _socialOptionsCache = data;
    return data;
  }

  /// Page 30 timeline. [scope] is recommended, following, new or trending;
  /// [tag] filters posts by hashtag (with or without a leading `#`).
  /// Returns `{scope, tag, total, hasMore, items}`.
  Future<Map<String, dynamic>> getSocialFeed({
    String scope = 'recommended',
    String? tag,
    int take = 20,
    int skip = 0,
  }) async {
    final cleanTag = (tag ?? '').trim().replaceFirst(RegExp(r'^#+'), '').toLowerCase();
    final response = await dio.get('/social/feed', queryParameters: {
      'scope': scope,
      if (cleanTag.isNotEmpty) 'tag': cleanTag,
      'take': take,
      if (skip > 0) 'skip': skip,
    });
    return Map<String, dynamic>.from(response.data as Map);
  }

  /// Page 31: publishes a post with text, base64 media, hashtags and audience.
  Future<Map<String, dynamic>> createSocialPost({
    String text = '',
    List<Map<String, dynamic>> media = const [],
    List<String> hashtags = const [],
    String audience = 'PUBLIC',
  }) async {
    final response = await dio.post('/social/posts', data: {
      'text': text,
      'media': media,
      'hashtags': hashtags,
      'audience': audience,
    });
    return Map<String, dynamic>.from(response.data as Map);
  }

  /// Page 32: one post with fresh counts and viewer like/save state.
  Future<Map<String, dynamic>> getPost(String postId) async {
    final response = await dio.get('/social/posts/$postId');
    return Map<String, dynamic>.from(response.data as Map);
  }

  /// Likes ([liked] true) or unlikes a post; returns `{liked, likeCount}`.
  Future<Map<String, dynamic>> setPostLiked(String postId, bool liked) async {
    final response = liked
        ? await dio.post('/social/posts/$postId/like')
        : await dio.delete('/social/posts/$postId/like');
    return Map<String, dynamic>.from(response.data as Map);
  }

  /// Saves ([saved] true) or removes a post; returns `{saved, saveCount}`.
  Future<Map<String, dynamic>> setPostSaved(String postId, bool saved) async {
    final response = saved
        ? await dio.post('/social/posts/$postId/save')
        : await dio.delete('/social/posts/$postId/save');
    return Map<String, dynamic>.from(response.data as Map);
  }

  /// Saved posts for the signed-in user, newest save first.
  Future<Map<String, dynamic>> getSavedPosts({int take = 20, int skip = 0}) async {
    final response = await dio.get('/social/posts/saved', queryParameters: {
      'take': take,
      if (skip > 0) 'skip': skip,
    });
    return Map<String, dynamic>.from(response.data as Map);
  }

  /// Records a real share and returns `{shareCount, shareText}` for the clipboard.
  Future<Map<String, dynamic>> sharePost(String postId) async {
    final response = await dio.post('/social/posts/$postId/share');
    return Map<String, dynamic>.from(response.data as Map);
  }

  /// Reports a post for moderation; returns `{reported, reportId, status}`.
  Future<Map<String, dynamic>> reportPost(
    String postId, {
    required String reason,
    String? details,
  }) async {
    final trimmed = details?.trim() ?? '';
    final response = await dio.post('/social/posts/$postId/report', data: {
      'reason': reason,
      if (trimmed.isNotEmpty) 'details': trimmed,
    });
    return Map<String, dynamic>.from(response.data as Map);
  }

  /// Page 33: top-level comment threads (each with nested `replies`).
  Future<Map<String, dynamic>> getComments(
    String postId, {
    int take = 20,
    int skip = 0,
  }) async {
    final response = await dio.get(
      '/social/posts/$postId/comments',
      queryParameters: {'take': take, if (skip > 0) 'skip': skip},
    );
    return Map<String, dynamic>.from(response.data as Map);
  }

  /// Adds a comment, or a reply when [parentId] is supplied.
  Future<Map<String, dynamic>> addComment(
    String postId,
    String text, {
    String? parentId,
  }) async {
    final response = await dio.post('/social/posts/$postId/comments', data: {
      'text': text,
      if (parentId != null && parentId.isNotEmpty) 'parentId': parentId,
    });
    return Map<String, dynamic>.from(response.data as Map);
  }

  /// Likes ([liked] true) or unlikes a comment; returns `{liked, likeCount}`.
  Future<Map<String, dynamic>> setCommentLiked(String commentId, bool liked) async {
    final response = liked
        ? await dio.post('/social/comments/$commentId/like')
        : await dio.delete('/social/comments/$commentId/like');
    return Map<String, dynamic>.from(response.data as Map);
  }

  /// Deletes one of the signed-in user's own comments.
  Future<Map<String, dynamic>> deleteComment(String commentId) async {
    final response = await dio.delete('/social/comments/$commentId');
    return Map<String, dynamic>.from(response.data as Map);
  }

  /// Page 34: followers of [userId] (a user id or `me`).
  Future<Map<String, dynamic>> getFollowers(
    String userId, {
    String? q,
    int take = 30,
    int skip = 0,
  }) {
    return _followList('followers', userId, q: q, take: take, skip: skip);
  }

  /// Page 34: accounts that [userId] follows (a user id or `me`).
  Future<Map<String, dynamic>> getFollowing(
    String userId, {
    String? q,
    int take = 30,
    int skip = 0,
  }) {
    return _followList('following', userId, q: q, take: take, skip: skip);
  }

  Future<Map<String, dynamic>> _followList(
    String list,
    String userId, {
    String? q,
    required int take,
    required int skip,
  }) async {
    final query = q?.trim() ?? '';
    final response = await dio.get(
      '/social/users/${Uri.encodeComponent(userId)}/$list',
      queryParameters: {
        'take': take,
        if (skip > 0) 'skip': skip,
        if (query.isNotEmpty) 'q': query,
      },
    );
    return Map<String, dynamic>.from(response.data as Map);
  }

  /// Follows or unfollows [userId]; returns `{following, followersCount}`.
  Future<Map<String, dynamic>> setFollowing(String userId, bool following) async {
    final response = following
        ? await dio.post('/social/users/$userId/follow')
        : await dio.delete('/social/users/$userId/follow');
    return Map<String, dynamic>.from(response.data as Map);
  }

  /// Removes someone from the signed-in user's (or [userId]'s own) followers.
  Future<Map<String, dynamic>> removeFollower(
    String followerId, {
    String userId = 'me',
  }) async {
    final response = await dio.delete('/social/users/$userId/followers/$followerId');
    return Map<String, dynamic>.from(response.data as Map);
  }
  // Gifts (Module 9)
  /// Fetches the TikTok LIVE gift catalogue. [query] searches names,
  /// categories and descriptions server-side; [category] filters by category id.
  Future<Map<String, dynamic>> getGiftCatalog({String? category, String? query}) async {
    final q = query?.trim() ?? '';
    final response = await dio.get('/gifts/catalog', queryParameters: {
      if (category != null && category.isNotEmpty && category != 'all') 'category': category,
      if (q.isNotEmpty) 'q': q,
    });
    return Map<String, dynamic>.from(response.data as Map);
  }

  Future<Map<String, dynamic>> getGiftBalance() async {
    final response = await dio.get('/gifts/balance');
    return Map<String, dynamic>.from(response.data as Map);
  }

  Future<Map<String, dynamic>> sendGift({
    required String recipientId,
    required String giftCode,
    String? liveRoomId,
  }) async {
    final response = await dio.post('/gifts/send', data: {
      'recipientId': recipientId,
      'giftCode': giftCode,
      if (liveRoomId != null && liveRoomId.isNotEmpty) 'liveRoomId': liveRoomId,
    });
    return Map<String, dynamic>.from(response.data as Map);
  }

  Future<Map<String, dynamic>> getReceivedGifts({int take = 30, int skip = 0}) async {
    final response = await dio.get('/gifts/received', queryParameters: {'take': take, 'skip': skip});
    return Map<String, dynamic>.from(response.data as Map);
  }

  Future<Map<String, dynamic>> getGiftHistory({String type = 'all', int take = 30, int skip = 0}) async {
    final response = await dio.get('/gifts/history', queryParameters: {'type': type, 'take': take, 'skip': skip});
    return Map<String, dynamic>.from(response.data as Map);
  }

  Future<Map<String, dynamic>> getWalletTransactions({String type = 'ALL', int take = 30, int skip = 0}) async {
    final response = await dio.get('/wallet/transactions', queryParameters: {'type': type, 'take': take, 'skip': skip});
    return Map<String, dynamic>.from(response.data as Map);
  }

  // --- Coins & Wallet (Module 10, Pages 39-42) ---

  /// Page 39: coin balance, claimable daily/weekly rewards and recent transactions.
  Future<Map<String, dynamic>> getWalletDashboard() async {
    final response = await dio.get('/wallet/dashboard');
    return Map<String, dynamic>.from(response.data as Map);
  }

  /// Page 40/42 combined payload: balance, coin packages and payment-method status.
  Future<Map<String, dynamic>> getWalletStore() async {
    final response = await dio.get('/wallet/store');
    return Map<String, dynamic>.from(response.data as Map);
  }

  /// Server-priced coin packages (Starter, Standard, Premium, VIP).
  Future<Map<String, dynamic>> getCoinPackages() async {
    final response = await dio.get('/wallet/packages');
    return Map<String, dynamic>.from(response.data as Map);
  }

  /// Page 42: Google Play Billing, Apple In-App Purchase and web checkout readiness.
  Future<Map<String, dynamic>> getPaymentMethods() async {
    final response = await dio.get('/wallet/payment-methods');
    return Map<String, dynamic>.from(response.data as Map);
  }

  /// Claims a real ledger-backed daily or weekly coin reward.
  Future<Map<String, dynamic>> claimWalletReward(String rewardId) async {
    final response = await dio.post('/wallet/rewards/${Uri.encodeComponent(rewardId)}/claim');
    return Map<String, dynamic>.from(response.data as Map);
  }

  /// Starts a purchase. WEB_GATEWAY returns a real Stripe Checkout URL.
  Future<Map<String, dynamic>> createCoinPurchase({
    required String packageId,
    String provider = 'WEB_GATEWAY',
  }) async {
    final response = await dio.post('/wallet/purchases', data: {
      'packageId': packageId,
      'provider': provider,
    });
    return Map<String, dynamic>.from(response.data as Map);
  }

  /// Sends a Google Play purchase token to the server for verification + consumption.
  Future<Map<String, dynamic>> completeGooglePlayPurchase({
    required String packageId,
    required String purchaseToken,
    String? productId,
  }) async {
    final response = await dio.post('/wallet/purchases/google-play', data: {
      'packageId': packageId,
      'purchaseToken': purchaseToken,
      if (productId != null && productId.trim().isNotEmpty) 'productId': productId.trim(),
    });
    return Map<String, dynamic>.from(response.data as Map);
  }

  /// Sends the App Store transaction id / JWS receipt for server verification.
  Future<Map<String, dynamic>> completeAppStorePurchase({
    required String packageId,
    String transactionId = '',
    String receipt = '',
  }) async {
    final response = await dio.post('/wallet/purchases/app-store', data: {
      'packageId': packageId,
      'transactionId': transactionId,
      'receipt': receipt,
    });
    return Map<String, dynamic>.from(response.data as Map);
  }

  /// Polls one purchase's payment status by id or reference.
  Future<Map<String, dynamic>> getCoinPurchase(String idOrReference) async {
    final response = await dio.get('/wallet/purchases/${Uri.encodeComponent(idOrReference)}');
    return Map<String, dynamic>.from(response.data as Map);
  }

  // --- Coin & Diamond Economy (rates, diamonds, KYC, withdrawals, admin) ---

  /// Live economy rates and whether the signed-in viewer can earn/withdraw.
  Future<Map<String, dynamic>> getEconomyRates() async {
    final response = await dio.get('/economy/rates');
    return Map<String, dynamic>.from(response.data as Map);
  }

  /// Diamond balance, USD conversion, eligibility, KYC state and recent activity.
  Future<Map<String, dynamic>> getDiamondDashboard() async {
    final response = await dio.get('/economy/diamonds');
    return Map<String, dynamic>.from(response.data as Map);
  }

  /// Paged diamond ledger (earnings, gifts, withdrawal holds and refunds).
  Future<Map<String, dynamic>> getDiamondTransactions({
    String type = 'ALL',
    int take = 30,
    int skip = 0,
  }) async {
    final response = await dio.get('/economy/diamonds/transactions', queryParameters: {
      'type': type,
      'take': take,
      'skip': skip,
    });
    return Map<String, dynamic>.from(response.data as Map);
  }

  /// Current user's KYC submission (masked ID number).
  Future<Map<String, dynamic>> getKyc() async {
    final response = await dio.get('/economy/kyc');
    return Map<String, dynamic>.from(response.data as Map);
  }

  /// Submits or resubmits identity verification for diamond withdrawals.
  Future<Map<String, dynamic>> submitKyc({
    required String legalName,
    required String idType,
    required String idNumber,
    String? country,
    String? phone,
  }) async {
    final response = await dio.post('/economy/kyc', data: {
      'legalName': legalName,
      'idType': idType,
      'idNumber': idNumber,
      if (country != null && country.trim().isNotEmpty) 'country': country.trim(),
      if (phone != null && phone.trim().isNotEmpty) 'phone': phone.trim(),
    });
    return Map<String, dynamic>.from(response.data as Map);
  }

  /// Current user's paged withdrawal requests.
  Future<Map<String, dynamic>> getMyWithdrawals({int take = 20, int skip = 0}) async {
    final response = await dio.get('/economy/withdrawals', queryParameters: {'take': take, 'skip': skip});
    return Map<String, dynamic>.from(response.data as Map);
  }

  /// Requests a diamond withdrawal. [idempotencyKey] must stay the same when
  /// retrying the same request so it is never reserved twice.
  Future<Map<String, dynamic>> submitWithdrawal({
    required String idempotencyKey,
    required String method,
    required String accountName,
    required String accountNumber,
    int? diamonds,
    String? bankName,
    String? note,
  }) async {
    final response = await dio.post('/economy/withdrawals', data: {
      'idempotencyKey': idempotencyKey,
      'method': method,
      'accountName': accountName,
      'accountNumber': accountNumber,
      if (diamonds != null) 'diamonds': diamonds,
      if (bankName != null && bankName.trim().isNotEmpty) 'bankName': bankName.trim(),
      if (note != null && note.trim().isNotEmpty) 'note': note.trim(),
    });
    return Map<String, dynamic>.from(response.data as Map);
  }

  /// Cancels a PENDING withdrawal and returns its diamonds to the balance.
  Future<Map<String, dynamic>> cancelWithdrawal(String withdrawalId) async {
    final response = await dio.post('/economy/withdrawals/${Uri.encodeComponent(withdrawalId)}/cancel');
    return Map<String, dynamic>.from(response.data as Map);
  }

  // --- Economy admin dashboard ---

  Future<Map<String, dynamic>> adminOverview() async {
    final response = await dio.get('/admin/overview');
    return Map<String, dynamic>.from(response.data as Map);
  }

  Future<Map<String, dynamic>> adminGetSettings() async {
    final response = await dio.get('/admin/settings');
    return Map<String, dynamic>.from(response.data as Map);
  }

  Future<Map<String, dynamic>> adminUpdateSettings(Map<String, dynamic> changes) async {
    final response = await dio.patch('/admin/settings', data: changes);
    return Map<String, dynamic>.from(response.data as Map);
  }

  Future<Map<String, dynamic>> adminListPackages() async {
    final response = await dio.get('/admin/packages');
    return Map<String, dynamic>.from(response.data as Map);
  }

  Future<Map<String, dynamic>> adminCreatePackage(Map<String, dynamic> package) async {
    final response = await dio.post('/admin/packages', data: package);
    return Map<String, dynamic>.from(response.data as Map);
  }

  Future<Map<String, dynamic>> adminUpdatePackage(String id, Map<String, dynamic> changes) async {
    final response = await dio.patch('/admin/packages/${Uri.encodeComponent(id)}', data: changes);
    return Map<String, dynamic>.from(response.data as Map);
  }

  Future<Map<String, dynamic>> adminDeactivatePackage(String id) async {
    final response = await dio.delete('/admin/packages/${Uri.encodeComponent(id)}');
    return Map<String, dynamic>.from(response.data as Map);
  }

  Future<Map<String, dynamic>> adminListWithdrawals({
    String status = 'ALL',
    String search = '',
    int take = 30,
    int skip = 0,
  }) async {
    final response = await dio.get('/admin/withdrawals', queryParameters: {
      'status': status,
      if (search.trim().isNotEmpty) 'search': search.trim(),
      'take': take,
      'skip': skip,
    });
    return Map<String, dynamic>.from(response.data as Map);
  }

  Future<Map<String, dynamic>> adminApproveWithdrawal(String id, {String? adminNote}) async {
    final response = await dio.post('/admin/withdrawals/${Uri.encodeComponent(id)}/approve', data: {
      if (adminNote != null && adminNote.trim().isNotEmpty) 'adminNote': adminNote.trim(),
    });
    return Map<String, dynamic>.from(response.data as Map);
  }

  Future<Map<String, dynamic>> adminMarkWithdrawalPaid(
    String id, {
    required String payoutReference,
    String? adminNote,
  }) async {
    final response = await dio.post('/admin/withdrawals/${Uri.encodeComponent(id)}/paid', data: {
      'payoutReference': payoutReference.trim(),
      if (adminNote != null && adminNote.trim().isNotEmpty) 'adminNote': adminNote.trim(),
    });
    return Map<String, dynamic>.from(response.data as Map);
  }

  Future<Map<String, dynamic>> adminRejectWithdrawal(String id, {required String adminNote}) async {
    final response = await dio.post('/admin/withdrawals/${Uri.encodeComponent(id)}/reject', data: {
      'adminNote': adminNote.trim(),
    });
    return Map<String, dynamic>.from(response.data as Map);
  }

  Future<Map<String, dynamic>> adminListKyc({String status = 'ALL', int take = 30, int skip = 0}) async {
    final response = await dio.get('/admin/kyc', queryParameters: {
      'status': status,
      'take': take,
      'skip': skip,
    });
    return Map<String, dynamic>.from(response.data as Map);
  }

  Future<Map<String, dynamic>> adminReviewKyc(
    String kycId, {
    required String status,
    String? note,
  }) async {
    final response = await dio.post('/admin/kyc/${Uri.encodeComponent(kycId)}/review', data: {
      'status': status,
      if (note != null && note.trim().isNotEmpty) 'note': note.trim(),
    });
    return Map<String, dynamic>.from(response.data as Map);
  }

  Future<Map<String, dynamic>> adminUsers({
    String q = '',
    String role = '',
    String status = '',
    int take = 25,
  }) async {
    final response = await dio.get('/admin/users', queryParameters: {
      if (q.trim().isNotEmpty) 'q': q.trim(),
      if (role.trim().isNotEmpty) 'role': role.trim(),
      if (status.trim().isNotEmpty) 'status': status.trim(),
      'take': take,
    });
    return Map<String, dynamic>.from(response.data as Map);
  }

  Future<Map<String, dynamic>> adminUserDetail(String userId) async {
    final response = await dio.get('/admin/users/${Uri.encodeComponent(userId)}');
    return Map<String, dynamic>.from(response.data as Map);
  }

  Future<Map<String, dynamic>> adminAdjustUserBalance(
    String userId, {
    required String currency,
    required int amount,
    required String reason,
  }) async {
    final response = await dio.post('/admin/users/${Uri.encodeComponent(userId)}/adjust', data: {
      'currency': currency,
      'amount': amount,
      'reason': reason.trim(),
    });
    return Map<String, dynamic>.from(response.data as Map);
  }

  Future<Map<String, dynamic>> adminUpdateUserStatus(
    String userId, {
    required String status,
    String? reason,
  }) async {
    final response = await dio.patch('/admin/users/${Uri.encodeComponent(userId)}/status', data: {
      'status': status,
      if (reason != null && reason.trim().isNotEmpty) 'reason': reason.trim(),
    });
    return Map<String, dynamic>.from(response.data as Map);
  }

  Future<Map<String, dynamic>> adminUpdateUserRole(String userId, {required String role}) async {
    final response = await dio.patch('/admin/users/${Uri.encodeComponent(userId)}/role', data: {'role': role});
    return Map<String, dynamic>.from(response.data as Map);
  }

  Future<Map<String, dynamic>> adminListReports({String status = 'OPEN', int take = 30, int skip = 0}) async {
    final response = await dio.get('/admin/reports', queryParameters: {
      'status': status,
      'take': take,
      'skip': skip,
    });
    return Map<String, dynamic>.from(response.data as Map);
  }

  Future<Map<String, dynamic>> adminResolveReport(String reportId, {required String action, String? note}) async {
    final response = await dio.post('/admin/reports/${Uri.encodeComponent(reportId)}/resolve', data: {
      'action': action,
      if (note != null && note.trim().isNotEmpty) 'note': note.trim(),
    });
    return Map<String, dynamic>.from(response.data as Map);
  }

  Future<Map<String, dynamic>> adminListSupportTickets({
    String status = 'ALL',
    int take = 30,
    int skip = 0,
  }) async {
    final response = await dio.get('/admin/support-tickets', queryParameters: {
      'status': status,
      'take': take,
      'skip': skip,
    });
    return Map<String, dynamic>.from(response.data as Map);
  }

  Future<Map<String, dynamic>> adminUpdateSupportTicket(String ticketId, {required String status}) async {
    final response = await dio.patch('/admin/support-tickets/${Uri.encodeComponent(ticketId)}', data: {'status': status});
    return Map<String, dynamic>.from(response.data as Map);
  }

  Future<Map<String, dynamic>> adminListTransactions({
    String currency = 'COINS',
    String type = 'ALL',
    String q = '',
    int take = 30,
    int skip = 0,
  }) async {
    final response = await dio.get('/admin/transactions', queryParameters: {
      'currency': currency,
      'type': type,
      if (q.trim().isNotEmpty) 'q': q.trim(),
      'take': take,
      'skip': skip,
    });
    return Map<String, dynamic>.from(response.data as Map);
  }

  Future<Map<String, dynamic>> adminListPurchases({String status = 'ALL', int take = 30, int skip = 0}) async {
    final response = await dio.get('/admin/purchases', queryParameters: {
      'status': status,
      'take': take,
      'skip': skip,
    });
    return Map<String, dynamic>.from(response.data as Map);
  }

  Future<Map<String, dynamic>> adminAnalytics({int days = 14}) async {
    final response = await dio.get('/admin/analytics', queryParameters: {'days': days});
    return Map<String, dynamic>.from(response.data as Map);
  }

  Future<Map<String, dynamic>> adminBroadcastNotification({
    required String title,
    String body = '',
    String audience = 'ALL',
  }) async {
    final response = await dio.post('/admin/notifications/broadcast', data: {
      'title': title.trim(),
      if (body.trim().isNotEmpty) 'body': body.trim(),
      'audience': audience,
    });
    return Map<String, dynamic>.from(response.data as Map);
  }

  Future<Map<String, dynamic>> adminAuditLogs({int take = 40}) async {
    final response = await dio.get('/admin/audit', queryParameters: {'take': take});
    return Map<String, dynamic>.from(response.data as Map);
  }

  // --- VIP Membership (Module 11, Pages 43-45) ---

  /// Page 43: Basic, Silver, Gold and Premium plans with the current plan.
  Future<Map<String, dynamic>> getVipPlans() async {
    final response = await dio.get('/vip/plans');
    return Map<String, dynamic>.from(response.data as Map);
  }

  /// Page 44: VIP benefits and which plans include each one.
  Future<Map<String, dynamic>> getVipBenefits() async {
    final response = await dio.get('/vip/benefits');
    return Map<String, dynamic>.from(response.data as Map);
  }

  /// Page 45: current plan, expiry, renewal date, upgrades, cancel and history.
  Future<Map<String, dynamic>> getVipSubscription() async {
    final response = await dio.get('/vip/subscription');
    return Map<String, dynamic>.from(response.data as Map);
  }

  /// Paged VIP payment history.
  Future<Map<String, dynamic>> getVipPayments({int take = 20, int skip = 0}) async {
    final response = await dio.get('/vip/payments', queryParameters: {'take': take, 'skip': skip});
    return Map<String, dynamic>.from(response.data as Map);
  }

  /// Polls one VIP payment by id or reference after Stripe Checkout.
  Future<Map<String, dynamic>> getVipPayment(String idOrReference) async {
    final response = await dio.get('/vip/payments/${Uri.encodeComponent(idOrReference)}');
    return Map<String, dynamic>.from(response.data as Map);
  }

  /// Starts a paid VIP plan through real Stripe Checkout (server returns 503
  /// when Stripe is not configured — never fakes success).
  Future<Map<String, dynamic>> subscribeVip(String planId) async {
    final response = await dio.post('/vip/subscribe', data: {
      'planId': planId,
      'provider': 'WEB_GATEWAY',
    });
    return Map<String, dynamic>.from(response.data as Map);
  }

  /// Upgrades an active paid VIP membership to a higher plan via Stripe Checkout.
  Future<Map<String, dynamic>> upgradeVip(String planId) async {
    final response = await dio.post('/vip/upgrade', data: {
      'planId': planId,
      'provider': 'WEB_GATEWAY',
    });
    return Map<String, dynamic>.from(response.data as Map);
  }

  /// Cancels a paid membership at period end (keeps access until expiry).
  Future<Map<String, dynamic>> cancelVip() async {
    final response = await dio.post('/vip/cancel');
    return Map<String, dynamic>.from(response.data as Map);
  }

  // --- Rankings & Leaderboards (Module 12, Pages 46-48) ---

  /// Page 46: Top users, popular users, top gift receivers, most active and VIP members.
  Future<Map<String, dynamic>> getRankingDashboard({int limit = 5}) async {
    final response = await dio.get('/rankings/dashboard', queryParameters: {'limit': limit});
    return Map<String, dynamic>.from(response.data as Map);
  }

  /// Page 47: Current rank, XP breakdown, history, achievement badges and next rank requirements.
  Future<Map<String, dynamic>> getMyRanking() async {
    final response = await dio.get('/rankings/me');
    return Map<String, dynamic>.from(response.data as Map);
  }

  /// Page 47: Another user's ranking details.
  Future<Map<String, dynamic>> getUserRanking(String username) async {
    final response = await dio.get('/rankings/users/${Uri.encodeComponent(username)}');
    return Map<String, dynamic>.from(response.data as Map);
  }

  /// Page 48: Daily, weekly, monthly, global and country leaderboards.
  Future<Map<String, dynamic>> getLeaderboard({
    String period = 'global',
    String category = 'top',
    String? country,
    int take = 30,
    int skip = 0,
  }) async {
    final response = await dio.get('/rankings/leaderboards', queryParameters: {
      'period': period,
      'category': category,
      if (country != null && country.trim().isNotEmpty) 'country': country.trim(),
      'take': take,
      if (skip > 0) 'skip': skip,
    });
    return Map<String, dynamic>.from(response.data as Map);
  }

  // LIVE rooms (Module 10)
  Future<Map<String, dynamic>> getLiveRooms({String status = 'live'}) async {
    final response = await dio.get('/live/rooms', queryParameters: {'status': status});
    return Map<String, dynamic>.from(response.data as Map);
  }

  Future<Map<String, dynamic>> createLiveRoom({required String title, required String category}) async {
    final response = await dio.post('/live/rooms', data: {'title': title, 'category': category});
    return Map<String, dynamic>.from(response.data as Map);
  }

  Future<Map<String, dynamic>> getLiveRoom(String roomId) async {
    final response = await dio.get('/live/rooms/$roomId');
    return Map<String, dynamic>.from(response.data as Map);
  }

  Future<Map<String, dynamic>> endLiveRoom(String roomId) async {
    final response = await dio.post('/live/rooms/$roomId/end');
    return Map<String, dynamic>.from(response.data as Map);
  }

  // --- Notifications (Module 13, Pages 49-50) ---

  /// Notification centre feed: `{items, total, unreadCount, hasMore}`.
  Future<Map<String, dynamic>> getNotifications({
    int take = 20,
    int skip = 0,
    bool unreadOnly = false,
  }) async {
    final response = await dio.get('/notifications', queryParameters: {
      'take': take,
      if (skip > 0) 'skip': skip,
      if (unreadOnly) 'unreadOnly': 'true',
    });
    return Map<String, dynamic>.from(response.data as Map);
  }

  /// Marks one notification as read; returns the updated row.
  Future<Map<String, dynamic>> markNotificationRead(String notificationId) async {
    final response = await dio.patch('/notifications/$notificationId/read');
    return Map<String, dynamic>.from(response.data as Map);
  }

  /// Marks all of the signed-in user's unread notifications as read.
  Future<Map<String, dynamic>> markAllNotificationsRead() async {
    final response = await dio.patch('/notifications/read-all');
    return Map<String, dynamic>.from(response.data as Map);
  }

  /// Deletes one notification.
  Future<Map<String, dynamic>> deleteNotification(String notificationId) async {
    final response = await dio.delete('/notifications/$notificationId');
    return Map<String, dynamic>.from(response.data as Map);
  }

  /// Current notification settings: `{messages, calls, matches, social, promotional}`.
  Future<Map<String, dynamic>> getNotificationSettings() async {
    final response = await dio.get('/notifications/settings');
    return Map<String, dynamic>.from(response.data as Map);
  }

  /// Updates notification settings. Pass only the keys to change.
  Future<Map<String, dynamic>> updateNotificationSettings({
    bool? messages,
    bool? calls,
    bool? matches,
    bool? social,
    bool? promotional,
  }) async {
    final response = await dio.patch('/notifications/settings', data: {
      if (messages != null) 'messages': messages,
      if (calls != null) 'calls': calls,
      if (matches != null) 'matches': matches,
      if (social != null) 'social': social,
      if (promotional != null) 'promotional': promotional,
    });
    return Map<String, dynamic>.from(response.data as Map);
  }

  // --- Privacy & Security (Module 14, Pages 51-54) ---

  Future<Map<String, dynamic>> getPrivacySettings() async {
    final response = await dio.get('/privacy/settings');
    return Map<String, dynamic>.from(response.data as Map);
  }

  Future<Map<String, dynamic>> updatePrivacySettings(Map<String, dynamic> changes) async {
    final response = await dio.patch('/privacy/settings', data: changes);
    return Map<String, dynamic>.from(response.data as Map);
  }

  Future<Map<String, dynamic>> getBlockedUsers({int take = 20, int skip = 0}) async {
    final response = await dio.get('/privacy/blocked', queryParameters: {'take': take, 'skip': skip});
    return Map<String, dynamic>.from(response.data as Map);
  }

  Future<Map<String, dynamic>> blockUser(String userId) async {
    final response = await dio.post('/privacy/block/$userId');
    return Map<String, dynamic>.from(response.data as Map);
  }

  Future<Map<String, dynamic>> unblockUser(String userId) async {
    final response = await dio.delete('/privacy/block/$userId');
    return Map<String, dynamic>.from(response.data as Map);
  }

  Future<Map<String, dynamic>> reportUser({
    required String reportedUserId,
    required String reason,
    String? details,
    String? postId,
    String? conversationId,
    String? messageId,
  }) async {
    final response = await dio.post('/privacy/report', data: {
      'reportedUserId': reportedUserId,
      'reason': reason,
      if (details != null && details.trim().isNotEmpty) 'details': details.trim(),
      if (postId != null) 'postId': postId,
      if (conversationId != null) 'conversationId': conversationId,
      if (messageId != null) 'messageId': messageId,
    });
    return Map<String, dynamic>.from(response.data as Map);
  }

  Future<Map<String, dynamic>> changePassword({
    required String currentPassword,
    required String newPassword,
  }) async {
    final response = await dio.post('/privacy/change-password', data: {
      'currentPassword': currentPassword,
      'newPassword': newPassword,
    });
    return Map<String, dynamic>.from(response.data as Map);
  }

  Future<Map<String, dynamic>> getActiveSessions() async {
    final response = await dio.get('/privacy/sessions');
    return Map<String, dynamic>.from(response.data as Map);
  }

  Future<Map<String, dynamic>> revokeSession(String sessionId) async {
    final response = await dio.delete('/privacy/sessions/$sessionId');
    return Map<String, dynamic>.from(response.data as Map);
  }

  Future<Map<String, dynamic>> revokeOtherSessions({String? currentSessionId}) async {
    final response = await dio.post('/privacy/sessions/revoke-others', data: {
      if (currentSessionId != null) 'currentSessionId': currentSessionId,
    });
    return Map<String, dynamic>.from(response.data as Map);
  }

  Future<Map<String, dynamic>> toggleTwoFactor(bool enabled) async {
    final response = await dio.patch('/privacy/two-factor', data: {'enabled': enabled});
    return Map<String, dynamic>.from(response.data as Map);
  }

  Future<Map<String, dynamic>> verifyPhone(String phone, String code) async {
    final response = await dio.post('/privacy/verify-phone', data: {'phone': phone, 'code': code});
    return Map<String, dynamic>.from(response.data as Map);
  }

  // --- Settings (Module 15, Pages 55-57) ---

  Future<Map<String, dynamic>> getSupportedLanguages() async {
    final response = await dio.get('/settings/languages');
    return Map<String, dynamic>.from(response.data as Map);
  }

  Future<Map<String, dynamic>> getLanguage() async {
    final response = await dio.get('/settings/language');
    return Map<String, dynamic>.from(response.data as Map);
  }

  Future<Map<String, dynamic>> setLanguage(String language) async {
    final response = await dio.post('/settings/language', data: {'language': language});
    return Map<String, dynamic>.from(response.data as Map);
  }

  Future<Map<String, dynamic>> createSupportTicket({
    required String type,
    required String subject,
    required String message,
  }) async {
    final response = await dio.post('/settings/support', data: {
      'type': type,
      'subject': subject,
      'message': message,
    });
    return Map<String, dynamic>.from(response.data as Map);
  }

  Future<Map<String, dynamic>> getSupportTickets() async {
    final response = await dio.get('/settings/support');
    return Map<String, dynamic>.from(response.data as Map);
  }

  Future<Map<String, dynamic>> getAppInfo() async {
    final response = await dio.get('/settings/app-info');
    return Map<String, dynamic>.from(response.data as Map);
  }
}

/// Pulls a readable message out of an API error for snackbars and inline banners.
String pulseErrorMessage(Object error, {String fallback = 'Something went wrong. Please try again.'}) {
  if (error is DioException) {
    final data = error.response?.data;
    if (data is Map && data['message'] != null) {
      final message = data['message'];
      if (message is String && message.trim().isNotEmpty) return message;
      if (message is List) return message.join('\n');
    }
    if (error.type == DioExceptionType.connectionError ||
        error.type == DioExceptionType.connectionTimeout ||
        error.type == DioExceptionType.receiveTimeout ||
        error.type == DioExceptionType.sendTimeout) {
      return 'Could not reach Pulse. Check your connection and try again.';
    }
  }
  return fallback;
}

/// Stores session tokens securely on mobile devices. On web, flutter_secure_storage
/// needs Web Crypto (HTTPS/localhost only), so plain HTTP LAN testing would fail
/// to persist the session. SharedPreferences (localStorage) keeps LAN web usable;
/// serve over HTTPS for any shared or production web deployment.
class _PulseTokenStore {
  const _PulseTokenStore();

  static const FlutterSecureStorage _secure = FlutterSecureStorage();
  static const List<String> _webKeys = ['accessToken', 'refreshToken'];

  Future<String?> read(String key) async {
    if (kIsWeb) return (await SharedPreferences.getInstance()).getString(key);
    return _secure.read(key: key);
  }

  Future<void> write(String key, String value) async {
    if (kIsWeb) {
      await (await SharedPreferences.getInstance()).setString(key, value);
      return;
    }
    await _secure.write(key: key, value: value);
  }

  Future<void> deleteAll() async {
    if (kIsWeb) {
      final prefs = await SharedPreferences.getInstance();
      for (final key in _webKeys) {
        await prefs.remove(key);
      }
      return;
    }
    await _secure.deleteAll();
  }
}
