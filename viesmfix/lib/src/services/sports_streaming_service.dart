import 'dart:async';
import 'package:flutter/foundation.dart';
import 'api/backend_api_service.dart';

enum StreamType { live, vod, highlight }
enum CastState { disconnected, connecting, connected }

class SportsStreamingService extends ChangeNotifier {
  final BackendApiService _api = BackendApiService.instance;
  
  // Core State
  final String streamId;
  final StreamType type;
  
  CastState _castState = CastState.disconnected;
  String? _connectedDevice;
  
  // DVR State
  bool _isAtLiveEdge = true;
  int _dvrOffsetSeconds = 0; // Negative offset from live edge
  int _lastSavedPosition = 0;
  
  Timer? _heartbeatTimer;

  SportsStreamingService({
    required this.streamId,
    required this.type,
  }) {
    if (type != StreamType.highlight) {
      _startHeartbeat();
    }
  }

  // Getters
  CastState get castState => _castState;
  String? get connectedDevice => _connectedDevice;
  bool get isAtLiveEdge => _isAtLiveEdge;
  int get dvrOffsetSeconds => _dvrOffsetSeconds;
  
  void _startHeartbeat() {
    _heartbeatTimer = Timer.periodic(const Duration(seconds: 30), (_) {
      if (type == StreamType.live) {
        _api.registerLiveStreamViewer(streamId);
      } else if (type == StreamType.vod) {
        // Save progress for VOD matches
        _api.savePlaybackProgress(int.tryParse(streamId) ?? 0, _lastSavedPosition, 0);
      }
    });
  }

  void updatePlayhead(int positionSeconds, int durationSeconds) {
    _lastSavedPosition = positionSeconds;
    
    if (type == StreamType.live) {
      // If within 15 seconds of the actual end of the buffer, we consider it "Live"
      final offset = positionSeconds - durationSeconds;
      _dvrOffsetSeconds = offset;
      
      final atLive = offset > -15;
      if (atLive != _isAtLiveEdge) {
        _isAtLiveEdge = atLive;
        notifyListeners();
      }
    }
  }

  // Chromecast Mocking
  void initiateCast(String deviceName) {
    _castState = CastState.connecting;
    notifyListeners();
    
    Future.delayed(const Duration(seconds: 2), () {
      _castState = CastState.connected;
      _connectedDevice = deviceName;
      notifyListeners();
    });
  }

  void stopCast() {
    _castState = CastState.disconnected;
    _connectedDevice = null;
    notifyListeners();
  }

  @override
  void dispose() {
    _heartbeatTimer?.cancel();
    super.dispose();
  }
}
