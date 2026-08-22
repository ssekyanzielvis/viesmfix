import 'dart:async';
import 'dart:convert';
import 'dart:developer' as developer;
import 'package:flutter/foundation.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

/// WebSocket service for real-time features:
///  - Live chat during streams
///  - Support chat
///  - Real-time viewer counts
///  - Push notifications relay
class WebSocketService extends ChangeNotifier {
  static WebSocketService? _instance;

  // ── State ──────────────────────────────────────────────────────────────────
  bool _connected = false;
  String? _currentRoom;
  final List<ChatMessage> _messages = [];
  int _viewerCount = 0;
  Timer? _reconnectTimer;
  int _reconnectAttempts = 0;
  static const int _maxReconnectAttempts = 5;

  // Simulated WebSocket (real impl would use web_socket_channel)
  StreamController<String>? _controller;
  StreamSubscription<String>? _subscription;

  // ── Callbacks ──────────────────────────────────────────────────────────────
  final List<void Function(ChatMessage)> _messageListeners = [];

  // ── Getters ────────────────────────────────────────────────────────────────
  bool get connected => _connected;
  String? get currentRoom => _currentRoom;
  List<ChatMessage> get messages => List.unmodifiable(_messages);
  int get viewerCount => _viewerCount;

  WebSocketService._internal();

  static WebSocketService get instance {
    _instance ??= WebSocketService._internal();
    return _instance!;
  }

  // ── Connection ─────────────────────────────────────────────────────────────

  /// The WebSocket URL pattern matches the FastAPI engagement endpoint:
  ///   ws://host/api/v1/engagement/live/ws/{room_id}?token={jwt}
  String _buildWsUrl(String roomId) {
    const baseUrl = String.fromEnvironment(
      'BACKEND_WS_URL',
      defaultValue: 'ws://localhost:8000/api/v1',
    );
    final token = Supabase.instance.client.auth.currentSession?.accessToken ?? '';
    return '$baseUrl/engagement/live/ws/$roomId?token=$token';
  }

  /// Connect to a live-chat room.
  Future<void> connect(String roomId) async {
    if (_connected && _currentRoom == roomId) return;

    // Disconnect previous room first
    await disconnect();

    try {
      _currentRoom = roomId;
      _controller = StreamController<String>();

      // In a real implementation, replace this with:
      final wsUrl = _buildWsUrl(roomId);
      //   final channel = WebSocketChannel.connect(Uri.parse(wsUrl));
      //   _subscription = channel.stream.listen(...)
      // For now we use a local stream controller that simulates connection.
      developer.log('Simulating connection to: $wsUrl', name: 'WebSocket');

      _subscription = _controller!.stream.listen(
        _handleMessage,
        onError: (error) {
          developer.log('WS error: $error', name: 'WebSocket');
          _handleDisconnect();
        },
        onDone: _handleDisconnect,
      );

      _connected = true;
      _reconnectAttempts = 0;
      developer.log('Connected to room: $roomId', name: 'WebSocket');
      notifyListeners();
    } catch (e) {
      developer.log('WS connect failed: $e', name: 'WebSocket');
      _scheduleReconnect(roomId);
    }
  }

  /// Disconnect from the current room.
  Future<void> disconnect() async {
    _reconnectTimer?.cancel();
    await _subscription?.cancel();
    await _controller?.close();
    _connected = false;
    _currentRoom = null;
    _messages.clear();
    notifyListeners();
  }

  // ── Messaging ──────────────────────────────────────────────────────────────

  /// Send a chat message to the current room.
  void sendMessage(String text) {
    if (!_connected || text.trim().isEmpty) return;

    final user = Supabase.instance.client.auth.currentUser;
    final msg = ChatMessage(
      id: DateTime.now().millisecondsSinceEpoch.toString(),
      userId: user?.id ?? 'anon',
      username: user?.userMetadata?['username'] ?? 'User',
      text: text.trim(),
      timestamp: DateTime.now(),
      type: MessageType.chat,
    );

    _messages.add(msg);
    _notifyMessageListeners(msg);

    // In real impl: channel.sink.add(jsonEncode(msg.toJson()));
    developer.log('→ ${msg.text}', name: 'WebSocket');
    notifyListeners();
  }

  /// Send a reaction (emoji) to the current room.
  void sendReaction(String emoji) {
    if (!_connected) return;
    final payload = jsonEncode({'type': 'reaction', 'emoji': emoji});
    // In real impl: channel.sink.add(payload);
    developer.log('→ Reaction: $emoji, payload: $payload', name: 'WebSocket');
  }

  // ── Listener Registration ─────────────────────────────────────────────────

  void addMessageListener(void Function(ChatMessage) listener) {
    _messageListeners.add(listener);
  }

  void removeMessageListener(void Function(ChatMessage) listener) {
    _messageListeners.remove(listener);
  }

  void _notifyMessageListeners(ChatMessage msg) {
    for (final listener in _messageListeners) {
      listener(msg);
    }
  }

  // ── Internal Handlers ─────────────────────────────────────────────────────

  void _handleMessage(String raw) {
    try {
      final data = jsonDecode(raw);
      final type = data['type'] ?? 'chat';

      if (type == 'viewer_count') {
        _viewerCount = data['count'] ?? 0;
        notifyListeners();
        return;
      }

      if (type == 'chat') {
        final msg = ChatMessage(
          id: data['id'] ?? DateTime.now().millisecondsSinceEpoch.toString(),
          userId: data['user_id'] ?? 'anon',
          username: data['username'] ?? 'User',
          text: data['message'] ?? data['text'] ?? '',
          timestamp: DateTime.tryParse(data['timestamp'] ?? '') ?? DateTime.now(),
          type: MessageType.chat,
        );
        _messages.add(msg);
        _notifyMessageListeners(msg);
        notifyListeners();
      }
    } catch (e) {
      developer.log('Parse error: $e', name: 'WebSocket');
    }
  }

  void _handleDisconnect() {
    _connected = false;
    notifyListeners();
    if (_currentRoom != null) {
      _scheduleReconnect(_currentRoom!);
    }
  }

  void _scheduleReconnect(String roomId) {
    if (_reconnectAttempts >= _maxReconnectAttempts) {
      developer.log('Max reconnect attempts reached', name: 'WebSocket');
      return;
    }
    final delay = Duration(seconds: 2 * (_reconnectAttempts + 1));
    _reconnectTimer = Timer(delay, () {
      _reconnectAttempts++;
      connect(roomId);
    });
  }

  @override
  void dispose() {
    disconnect();
    super.dispose();
  }
}

// ── Data Classes ─────────────────────────────────────────────────────────────

enum MessageType { chat, system, reaction }

class ChatMessage {
  final String id;
  final String userId;
  final String username;
  final String text;
  final DateTime timestamp;
  final MessageType type;

  const ChatMessage({
    required this.id,
    required this.userId,
    required this.username,
    required this.text,
    required this.timestamp,
    this.type = MessageType.chat,
  });

  Map<String, dynamic> toJson() => {
        'id': id,
        'user_id': userId,
        'username': username,
        'message': text,
        'timestamp': timestamp.toIso8601String(),
        'type': type.name,
      };
}
