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

  final Map<String, bool> _presenceByUser = {};
  final Map<String, String?> _lastSeenByUser = {};
  final Map<String, int> _unread = {};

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

  bool get connected => _connected;

  int get totalUnread => _unread.values.fold(0, (sum, value) => sum + value);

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

  void sendTyping(String conversationId, bool typing) {
    if (!_connected) return;
    _socket?.emit('chat:typing', {'conversationId': conversationId, 'typing': typing});
  }

  void disconnect() {
    _teardown();
    _presenceByUser.clear();
    _lastSeenByUser.clear();
    _unread.clear();
    _joinedConversationId = null;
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
    super.dispose();
  }
}
