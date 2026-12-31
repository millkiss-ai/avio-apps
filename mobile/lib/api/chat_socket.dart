import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:socket_io_client/socket_io_client.dart' as io;

import 'pulse_api.dart';

/// Live chat connection: authenticated Socket.IO connection that delivers new
/// messages, edits/deletes, reactions, typing indicators, read receipts and
/// online presence. It also keeps a local unread counter for the tab badge.
class ChatRealtime extends ChangeNotifier {
  ChatRealtime(this._api) {
    _api.addListener(_onApiChanged);
    if (_api.currentUser != null) ensureConnected();
  }

  final PulseApi _api;
  io.Socket? _socket;
  String? _token;
  bool _connecting = false;
  bool _connected = false;
  bool _disposed = false;
  String? _joinedConversationId;

  final _messages = StreamController<Map<String, dynamic>>.broadcast();
  final _messageUpdates = StreamController<Map<String, dynamic>>.broadcast();
  final _typing = StreamController<Map<String, dynamic>>.broadcast();
  final _reads = StreamController<Map<String, dynamic>>.broadcast();
  final _presence = StreamController<Map<String, dynamic>>.broadcast();
  final _conversationEvents = StreamController<Map<String, dynamic>>.broadcast();
  final _callIncoming = StreamController<Map<String, dynamic>>.broadcast();
  final _callAccepted = StreamController<Map<String, dynamic>>.broadcast();
  final _callEnded = StreamController<Map<String, dynamic>>.broadcast();
  final _callIce = StreamController<Map<String, dynamic>>.broadcast();
  final _liveGifts = StreamController<Map<String, dynamic>>.broadcast();
  final _liveViewers = StreamController<Map<String, dynamic>>.broadcast();
  final _liveEnded = StreamController<Map<String, dynamic>>.broadcast();
  final _notifications = StreamController<Map<String, dynamic>>.broadcast();
  final _walletUpdates = StreamController<Map<String, dynamic>>.broadcast();
  final _diamondUpdates = StreamController<Map<String, dynamic>>.broadcast();
  final _withdrawalUpdates = StreamController<Map<String, dynamic>>.broadcast();
  int? _latestCoinBalance;
  int? _latestDiamondBalance;

  /// Live rooms this client wants to stay joined to (rejoined on reconnect).
  final Set<String> _joinedLiveRooms = {};

  final Map<String, bool> _presenceByUser = {};
  final Map<String, String?> _lastSeenByUser = {};
  final Map<String, int> _unread = {};
  int _notificationUnread = 0;

  /// New message events: `{conversationId, message, conversation}`.
  Stream<Map<String, dynamic>> get messages => _messages.stream;

  /// Message updates (reactions, deletion): `{conversationId, message}`.
  Stream<Map<String, dynamic>> get messageUpdates => _messageUpdates.stream;

  /// Typing events: `{conversationId, userId, typing}`.
  Stream<Map<String, dynamic>> get typing => _typing.stream;

  /// Read receipts: `{conversationId, userId, lastReadAt}`.
  Stream<Map<String, dynamic>> get reads => _reads.stream;

  /// Presence updates: `{userId, isOnline, lastSeenAt}`.
  Stream<Map<String, dynamic>> get presence => _presence.stream;

  /// Request/accept/decline/remove events for conversations.
  Stream<Map<String, dynamic>> get conversationEvents => _conversationEvents.stream;

  /// Voice-call ringing event: `{call: {..., offer}, ringTimeoutMs}`.
  Stream<Map<String, dynamic>> get callIncoming => _callIncoming.stream;

  /// The callee answered: `{call, answer}`.
  Stream<Map<String, dynamic>> get callAccepted => _callAccepted.stream;

  /// A call ended, was rejected, cancelled or timed out: `{call, reason, status}`.
  Stream<Map<String, dynamic>> get callEnded => _callEnded.stream;

  /// Trickled ICE candidate from the other participant: `{callId, candidate}`.
  Stream<Map<String, dynamic>> get callIce => _callIce.stream;

  /// A gift was sent in a live room (only after coins moved):
  /// `{roomId, sendId, gift, sender, recipient, createdAt}`.
  Stream<Map<String, dynamic>> get liveGifts => _liveGifts.stream;

  /// Live room viewer count changed: `{roomId, viewerCount}`.
  Stream<Map<String, dynamic>> get liveViewers => _liveViewers.stream;

  /// A live room ended: `{roomId, endedAt}`.
  Stream<Map<String, dynamic>> get liveEnded => _liveEnded.stream;

  bool isLiveJoined(String roomId) => _joinedLiveRooms.contains(roomId);

  bool get connected => _connected;

  int get totalUnread => _unread.values.fold(0, (sum, value) => sum + value);

  /// New notification events: `{id, type, title, body, data, read, createdAt}`.
  Stream<Map<String, dynamic>> get notifications => _notifications.stream;

  /// Live coin balance updates pushed after paid chat messages, call minutes
  /// and gifts: `{balance}`. Always authoritative values from the server.
  Stream<Map<String, dynamic>> get walletUpdates => _walletUpdates.stream;

  /// Live diamond balance updates for women after paid interactions and
  /// withdrawal holds/refunds: `{balance}`.
  Stream<Map<String, dynamic>> get diamondUpdates => _diamondUpdates.stream;

  /// Status changes on the signed-in user's own withdrawal requests:
  /// `{withdrawal: {...}}`.
  Stream<Map<String, dynamic>> get withdrawalUpdates => _withdrawalUpdates.stream;

  int? get latestCoinBalance => _latestCoinBalance;
  int? get latestDiamondBalance => _latestDiamondBalance;

  int get notificationUnreadCount => _notificationUnread;

  Map<String, int> get unreadByConversation => Map.unmodifiable(_unread);

  bool? presenceOf(String userId) => _presenceByUser[userId];

  String? lastSeenOf(String userId) => _lastSeenByUser[userId];

  void _onApiChanged() {
    if (_disposed) return;
    if (_api.currentUser == null) {
      disconnect();
    } else {
      ensureConnected();
    }
  }

  Future<void> ensureConnected() async {
    if (_disposed || _api.currentUser == null) return;
    final token = await _api.readAccessToken();
    if (_disposed || token == null || token.isEmpty) return;
    if (_socket != null && _token == token && (_connected || _connecting)) return;
    _teardown();
    _token = token;
    _connecting = true;
    final socket = io.io(
      PulseApi.socketBaseUrl,
      io.OptionBuilder()
          .setTransports(['websocket'])
          .setAuth({'token': token})
          .enableForceNew()
          .enableReconnection()
          .setReconnectionAttempts(20)
          .setReconnectionDelay(1500)
          .setReconnectionDelayMax(10000)
          .setTimeout(10000)
          .build(),
    );
    _socket = socket;

    socket.onConnect((_) {
      if (_socket != socket) return;
      _connecting = false;
      _connected = true;
      final joined = _joinedConversationId;
      if (joined != null) socket.emit('chat:join', {'conversationId': joined});
      for (final roomId in _joinedLiveRooms) {
        socket.emit('live:join', {'roomId': roomId});
      }
      _notify();
    });
    socket.onDisconnect((_) {
      if (_socket != socket) return;
      _connected = false;
      _connecting = false;
      _notify();
    });
    socket.onConnectError((_) {
      if (_socket != socket) return;
      _connecting = false;
      _notify();
    });
    socket.onError((_) {
      if (_socket != socket) return;
      _connecting = false;
    });
    socket.on('chat:message', (data) {
      if (data is Map) _handleMessage(Map<String, dynamic>.from(data));
    });
    socket.on('chat:message:updated', (data) {
      if (data is Map) _emit(_messageUpdates, data);
    });
    socket.on('chat:typing', (data) {
      if (data is Map) _emit(_typing, data);
    });
    socket.on('chat:read', (data) {
      if (data is Map) _emit(_reads, data);
    });
    socket.on('chat:presence', (data) {
      if (data is! Map) return;
      final payload = Map<String, dynamic>.from(data);
      _applyPresence(payload);
      _emit(_presence, payload);
    });
    socket.on('chat:conversation', (data) {
      if (data is! Map) return;
      final payload = Map<String, dynamic>.from(data);
      _applyConversationEvent(payload);
      _emit(_conversationEvents, payload);
    });
    socket.on('call:incoming', (data) {
      if (data is Map) _emit(_callIncoming, data);
    });
    socket.on('call:accepted', (data) {
      if (data is Map) _emit(_callAccepted, data);
    });
    socket.on('call:ended', (data) {
      if (data is Map) _emit(_callEnded, data);
    });
    socket.on('call:ice', (data) {
      if (data is Map) _emit(_callIce, data);
    });
    socket.on('live:gift', (data) {
      if (data is Map) _emit(_liveGifts, data);
    });
    socket.on('live:viewers', (data) {
      if (data is Map) _emit(_liveViewers, data);
    });
    socket.on('live:ended', (data) {
      if (data is! Map) return;
      final payload = Map<String, dynamic>.from(data);
      final roomId = payload['roomId'] as String?;
      if (roomId != null) _joinedLiveRooms.remove(roomId);
      _emit(_liveEnded, payload);
    });
    socket.on('chat:conversation:removed', (data) {
      if (data is! Map) return;
      final payload = Map<String, dynamic>.from(data);
      final ids = payload['conversationIds'];
      var changed = false;
      if (ids is List) {
        for (final id in ids) {
          if (id is String && _unread.remove(id) != null) changed = true;
        }
      }
      _emit(_conversationEvents, payload);
      if (changed) _notify();
    });
    socket.on('notification:new', (data) {
      if (data is Map) {
        _notificationUnread++;
        _emit(_notifications, Map<String, dynamic>.from(data));
        _notify();
      }
    });
    socket.on('wallet:updated', (data) {
      if (data is! Map) return;
      final payload = Map<String, dynamic>.from(data);
      final balance = payload['balance'];
      if (balance is num) _latestCoinBalance = balance.toInt();
      _emit(_walletUpdates, payload);
      _notify();
    });
    socket.on('diamonds:updated', (data) {
      if (data is! Map) return;
      final payload = Map<String, dynamic>.from(data);
      final balance = payload['balance'];
      if (balance is num) _latestDiamondBalance = balance.toInt();
      _emit(_diamondUpdates, payload);
      _notify();
    });
    socket.on('withdrawal:updated', (data) {
      if (data is Map) _emit(_withdrawalUpdates, Map<String, dynamic>.from(data));
    });
    _notify();
  }

  void _emit(StreamController<Map<String, dynamic>> controller, Map data) {
    if (_disposed || controller.isClosed) return;
    controller.add(Map<String, dynamic>.from(data));
  }

  void _applyPresence(Map<String, dynamic> payload) {
    final userId = payload['userId'] as String?;
    if (userId == null) return;
    _presenceByUser[userId] = payload['isOnline'] == true;
    final seen = payload['lastSeenAt'] as String?;
    if (seen != null) _lastSeenByUser[userId] = seen;
  }

  void _applySummary(Map<String, dynamic> summary, {bool notify = false}) {
    final id = summary['id'] as String?;
    if (id == null) return;
    var changed = false;
    final unread = summary['unreadCount'] as int? ?? 0;
    if (unread > 0) {
      if (_unread[id] != unread) {
        _unread[id] = unread;
        changed = true;
      }
    } else if (_unread.remove(id) != null) {
      changed = true;
    }
    final other = summary['otherUser'];
    if (other is Map) {
      final otherId = other['id'] as String?;
      if (otherId != null) {
        // REST summaries are authoritative snapshots of presence.
        _presenceByUser[otherId] = other['isOnline'] == true;
        final seen = other['lastSeenAt'] as String?;
        if (seen != null) _lastSeenByUser[otherId] = seen;
      }
    }
    if (changed && notify) _notify();
  }

  void _handleMessage(Map<String, dynamic> payload) {
    final conversation = payload['conversation'];
    if (conversation is Map) {
      _applySummary(Map<String, dynamic>.from(conversation));
    }
    _emit(_messages, payload);
    _notify();
  }

  void _applyConversationEvent(Map<String, dynamic> payload) {
    final conversation = payload['conversation'];
    if (conversation is Map) {
      _applySummary(Map<String, dynamic>.from(conversation));
    } else if (payload['removed'] == true) {
      final id = payload['conversationId'] as String?;
      if (id != null) _unread.remove(id);
    }
  }

  /// Seeds unread badges and presence from a dashboard response.
  void seedDashboard(Map<String, dynamic> dashboard) {
    _unread.clear();
    for (final key in ['conversations', 'requests', 'sentRequests']) {
      final list = dashboard[key];
      if (list is List) {
        for (final item in list) {
          if (item is Map) _applySummary(Map<String, dynamic>.from(item));
        }
      }
    }
    _notify();
  }

  void setConversationRead(String conversationId) {
    if (_unread.remove(conversationId) != null) _notify();
  }

  void removeConversation(String conversationId) {
    if (_unread.remove(conversationId) != null) _notify();
  }

  /// Marks one notification as read locally (decrements the unread count).
  void markNotificationReadLocally() {
    if (_notificationUnread > 0) {
      _notificationUnread--;
      _notify();
    }
  }

  /// Seeds the unread notification count from a REST response.
  void seedNotificationCount(int count) {
    _notificationUnread = count;
    _notify();
  }

  /// Joins the conversation room (used for legacy relay events) and remembers
  /// it so a reconnect rejoins automatically.
  void joinConversation(String conversationId) {
    _joinedConversationId = conversationId;
    if (_connected) _socket?.emit('chat:join', {'conversationId': conversationId});
  }

  void leaveConversation(String conversationId) {
    if (_joinedConversationId == conversationId) _joinedConversationId = null;
    if (_connected) _socket?.emit('chat:leave', {'conversationId': conversationId});
  }

  /// Joins a live room's Socket.IO room so live:gift / live:viewers /
  /// live:ended arrive. Resolves with the server ack (`{ok, viewerCount}` or
  /// `{ok: false, error}`).
  Future<Map<String, dynamic>> joinLiveRoom(String roomId) async {
    if (_disposed || roomId.isEmpty) {
      return {'ok': false, 'error': 'Live room is required'};
    }
    final ready = await _awaitConnected();
    if (!ready) return {'ok': false, 'error': 'Could not connect to the live server. Check your connection.'};
    _joinedLiveRooms.add(roomId);
    final socket = _socket;
    if (socket == null) return {'ok': false, 'error': 'Live connection is not ready.'};
    final completer = Completer<Map<String, dynamic>>();
    Timer? timer;
    void finish(Map<String, dynamic> value) {
      if (completer.isCompleted) return;
      timer?.cancel();
      completer.complete(value);
    }

    socket.emitWithAck('live:join', {'roomId': roomId}, ack: (data) {
      if (data is Map) {
        finish(Map<String, dynamic>.from(data));
      } else {
        finish({'ok': true, 'roomId': roomId});
      }
    });
    timer = Timer(const Duration(seconds: 6), () {
      finish({'ok': false, 'error': 'Joining the live room timed out. Pull to refresh and try again.'});
    });
    final result = await completer.future;
    if (result['ok'] != true) _joinedLiveRooms.remove(roomId);
    return result;
  }

  void leaveLiveRoom(String roomId) {
    _joinedLiveRooms.remove(roomId);
    if (_connected) _socket?.emit('live:leave', {'roomId': roomId});
  }

  Future<bool> _awaitConnected([Duration timeout = const Duration(seconds: 6)]) async {
    if (_disposed) return false;
    if (_connected) return true;
    await ensureConnected();
    if (_connected) return true;
    final completer = Completer<bool>();
    void listener() {
      if (_connected && !completer.isCompleted) completer.complete(true);
    }

    addListener(listener);
    final timer = Timer(timeout, () {
      if (!completer.isCompleted) completer.complete(false);
    });
    final ok = await completer.future;
    timer.cancel();
    removeListener(listener);
    return ok;
  }

  void sendTyping(String conversationId, bool typing) {
    if (!_connected) return;
    _socket?.emit('chat:typing', {'conversationId': conversationId, 'typing': typing});
  }

  void disconnect() {
    _teardown();
    _presenceByUser.clear();
    _lastSeenByUser.clear();
    _unread.clear();
    _notificationUnread = 0;
    _joinedConversationId = null;
    _joinedLiveRooms.clear();
    _latestCoinBalance = null;
    _latestDiamondBalance = null;
    _notify();
  }

  void _teardown() {
    final socket = _socket;
    _socket = null;
    _connected = false;
    _connecting = false;
    _token = null;
    if (socket != null) {
      try {
        socket.dispose();
      } catch (_) {
        // Ignore teardown errors.
      }
    }
  }

  void _notify() {
    if (!_disposed) notifyListeners();
  }

  @override
  void dispose() {
    _disposed = true;
    _api.removeListener(_onApiChanged);
    _teardown();
    _messages.close();
    _messageUpdates.close();
    _typing.close();
    _reads.close();
    _presence.close();
    _conversationEvents.close();
    _callIncoming.close();
    _callAccepted.close();
    _callEnded.close();
    _callIce.close();
    _liveGifts.close();
    _liveViewers.close();
    _liveEnded.close();
    _notifications.close();
    _walletUpdates.close();
    _diamondUpdates.close();
    _withdrawalUpdates.close();
    super.dispose();
  }
}
