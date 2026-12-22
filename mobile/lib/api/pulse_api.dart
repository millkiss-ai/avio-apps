import 'package:dio/dio.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';

class PulseApi extends ChangeNotifier {
  static String get _baseUrl {
    const configuredUrl = String.fromEnvironment('API_BASE_URL');
    if (configuredUrl.isNotEmpty) return configuredUrl;
    return kIsWeb ? 'http://localhost:3000/api' : 'http://10.0.2.2:3000/api';
  }

  final Dio dio = Dio(BaseOptions(
    baseUrl: _baseUrl,
  ));
  final FlutterSecureStorage _storage = const FlutterSecureStorage();
  Map<String, dynamic>? currentUser;

  PulseApi() {
    dio.interceptors.add(InterceptorsWrapper(
      onRequest: (options, handler) async {
        final token = await _storage.read(key: 'accessToken');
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
    final token = await _storage.read(key: 'accessToken');
    if (token == null) return;
    final response = await dio.get('/auth/me');
    currentUser = response.data as Map<String, dynamic>;
    notifyListeners();
  }

  Future<void> register(Map<String, dynamic> data) async {
    final response = await dio.post('/auth/register', data: data);
    await _saveSession(response.data);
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
    await _storage.write(key: 'accessToken', value: data['accessToken']);
    await _storage.write(key: 'refreshToken', value: data['refreshToken']);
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

  Future<List<dynamic>> getConversations() async {
    final response = await dio.get('/conversations');
    return response.data as List<dynamic>;
  }

  Future<Map<String, dynamic>> startConversation(String userId) async {
    final response = await dio.post('/conversations/with/$userId');
    return response.data as Map<String, dynamic>;
  }

  Future<List<dynamic>> getMessages(String conversationId) async {
    final response = await dio.get('/conversations/$conversationId/messages');
    return response.data as List<dynamic>;
  }

  Future<Map<String, dynamic>> sendConversationMessage(
    String conversationId,
    String text,
  ) async {
    final response = await dio.post(
      '/conversations/$conversationId/messages',
      data: {'text': text},
    );
    return response.data as Map<String, dynamic>;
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
