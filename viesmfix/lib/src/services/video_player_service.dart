import 'dart:async';
import 'dart:developer' as developer;
import 'package:flutter/foundation.dart';
import 'package:viesmfix/src/services/api/backend_api_service.dart';

/// Adaptive video player service for HLS/DASH streaming with advanced preferences.
class VideoPlayerService extends ChangeNotifier {
  // ── Core State ─────────────────────────────────────────────────────────────
  int _movieId = 0;
  String? _streamUrl;
  String? _drmLicenseUrl;
  bool _isPlaying = false;
  bool _isBuffering = false;
  bool _isInitialised = false;
  
  // ── Advanced Controls ──────────────────────────────────────────────────────
  bool _isLocked = false;
  bool _isPiP = false;
  bool _isRepeating = false;
  bool _isShuffling = false;

  int _positionSeconds = 0;
  int _durationSeconds = 0;
  String _currentQuality = 'auto';
  String? _errorMessage;

  // ── Player Preferences ─────────────────────────────────────────────────────
  double _volume = 1.0;
  bool _stereoMode = true;
  double _bassBoost = 0.0;
  double _treble = 0.0;
  String _equalizer = 'Flat';
  double _playbackSpeed = 1.0;
  String _audioLanguage = 'en';
  String _subtitleLanguage = 'off';
  String _subtitleSize = 'medium';
  String _subtitleColor = 'white';
  int _audioDelayMs = 0;

  // Progress reporting timer
  Timer? _progressTimer;
  Timer? _prefsSyncTimer;
  final BackendApiService _apiService = BackendApiService.instance;

  // ── Getters ────────────────────────────────────────────────────────────────
  int get movieId => _movieId;
  String? get streamUrl => _streamUrl;
  String? get drmLicenseUrl => _drmLicenseUrl;
  bool get isPlaying => _isPlaying;
  bool get isBuffering => _isBuffering;
  bool get isInitialised => _isInitialised;
  bool get isLocked => _isLocked;
  bool get isPiP => _isPiP;
  bool get isRepeating => _isRepeating;
  bool get isShuffling => _isShuffling;

  int get positionSeconds => _positionSeconds;
  int get durationSeconds => _durationSeconds;
  String get currentQuality => _currentQuality;
  String? get errorMessage => _errorMessage;

  // Pref getters
  double get volume => _volume;
  bool get stereoMode => _stereoMode;
  double get bassBoost => _bassBoost;
  double get treble => _treble;
  String get equalizer => _equalizer;
  double get playbackSpeed => _playbackSpeed;
  String get audioLanguage => _audioLanguage;
  String get subtitleLanguage => _subtitleLanguage;
  String get subtitleSize => _subtitleSize;
  String get subtitleColor => _subtitleColor;
  int get audioDelayMs => _audioDelayMs;

  double get progressPercent =>
      _durationSeconds > 0 ? _positionSeconds / _durationSeconds : 0.0;

  static const List<String> availableQualities = [
    'auto', '360p', '480p', '720p', '1080p', '4K'
  ];

  static const List<double> availableSpeeds = [0.5, 0.75, 1.0, 1.25, 1.5, 2.0];
  static const List<String> availableEqs = ['Flat', 'Cinema', 'Voice', 'Bass Boost'];
  static const List<String> availableSubSizes = ['small', 'medium', 'large'];
  static const List<String> availableSubColors = ['white', 'yellow', 'cyan'];

  VideoPlayerService();

  // ── Initialisation ─────────────────────────────────────────────────────────

  Future<void> initialise({
    required int movieId,
    required String streamUrl,
    String? drmLicenseUrl,
    int startAtSeconds = 0,
  }) async {
    try {
      _movieId = movieId;
      _streamUrl = streamUrl;
      _drmLicenseUrl = drmLicenseUrl;
      _positionSeconds = startAtSeconds;
      _isInitialised = true;
      _errorMessage = null;

      // Load user preferences from backend
      await _loadPreferences();

      developer.log(
        'Player initialised: $streamUrl (start=$startAtSeconds)',
        name: 'VideoPlayer',
      );

      // Continuous Background Progress Sync
      _progressTimer?.cancel();
      _progressTimer = Timer.periodic(
        const Duration(seconds: 15),
        (_) => _reportProgress(false),
      );

      notifyListeners();
    } catch (e) {
      _errorMessage = 'Failed to initialise player: $e';
      developer.log(_errorMessage!, name: 'VideoPlayer', level: 1000);
      notifyListeners();
    }
  }

  String _formatDuration(int totalSeconds) {
    final hours = totalSeconds ~/ 3600;
    final minutes = (totalSeconds % 3600) ~/ 60;
    final seconds = totalSeconds % 60;
    if (hours > 0) {
      return '$hours:${minutes.toString().padLeft(2, '0')}:${seconds.toString().padLeft(2, '0')}';
    }
    return '${minutes.toString().padLeft(2, '0')}:${seconds.toString().padLeft(2, '0')}';
  }

  String get positionFormatted => _formatDuration(_positionSeconds);
  String get durationFormatted => _formatDuration(_durationSeconds);

  // ── Preferences Sync ───────────────────────────────────────────────────────

  Future<void> _loadPreferences() async {
    final prefs = await _apiService.getPlayerPreferences();
    if (prefs.isNotEmpty) {
      _volume = (prefs['volume'] as num?)?.toDouble() ?? 1.0;
      _stereoMode = prefs['stereo_mode'] as bool? ?? true;
      _bassBoost = (prefs['bass_boost'] as num?)?.toDouble() ?? 0.0;
      _treble = (prefs['treble'] as num?)?.toDouble() ?? 0.0;
      _equalizer = prefs['equalizer'] as String? ?? 'Flat';
      _playbackSpeed = (prefs['playback_speed'] as num?)?.toDouble() ?? 1.0;
      _audioLanguage = prefs['audio_language'] as String? ?? 'en';
      _subtitleLanguage = prefs['subtitle_language'] as String? ?? 'off';
      _subtitleSize = prefs['subtitle_size'] as String? ?? 'medium';
      _subtitleColor = prefs['subtitle_color'] as String? ?? 'white';
      _audioDelayMs = prefs['audio_delay_ms'] as int? ?? 0;
    }
  }

  void _schedulePrefSync() {
    _prefsSyncTimer?.cancel();
    _prefsSyncTimer = Timer(const Duration(seconds: 2), () {
      _apiService.updatePlayerPreferences({
        'volume': _volume,
        'stereo_mode': _stereoMode,
        'bass_boost': _bassBoost,
        'treble': _treble,
        'equalizer': _equalizer,
        'playback_speed': _playbackSpeed,
        'audio_language': _audioLanguage,
        'subtitle_language': _subtitleLanguage,
        'subtitle_size': _subtitleSize,
        'subtitle_color': _subtitleColor,
        'audio_delay_ms': _audioDelayMs,
      });
      developer.log('Synced player preferences to backend', name: 'VideoPlayer');
    });
  }

  // ── Preferences Setters ────────────────────────────────────────────────────

  void updateAudioPreferences({
    double? volume,
    bool? stereoMode,
    double? bassBoost,
    double? treble,
    String? equalizer,
    int? audioDelayMs,
    String? audioLanguage,
  }) {
    if (volume != null) _volume = volume.clamp(0.0, 1.0);
    if (stereoMode != null) _stereoMode = stereoMode;
    if (bassBoost != null) _bassBoost = bassBoost.clamp(0.0, 1.0);
    if (treble != null) _treble = treble.clamp(0.0, 1.0);
    if (equalizer != null && availableEqs.contains(equalizer)) _equalizer = equalizer;
    if (audioDelayMs != null) _audioDelayMs = audioDelayMs.clamp(-500, 500);
    if (audioLanguage != null) _audioLanguage = audioLanguage;
    
    _schedulePrefSync();
    notifyListeners();
  }

  void updateSubtitlePreferences({
    String? language,
    String? size,
    String? color,
  }) {
    if (language != null) _subtitleLanguage = language;
    if (size != null && availableSubSizes.contains(size)) _subtitleSize = size;
    if (color != null && availableSubColors.contains(color)) _subtitleColor = color;
    
    _schedulePrefSync();
    notifyListeners();
  }

  void setPlaybackSpeed(double speed) {
    if (!availableSpeeds.contains(speed)) return;
    _playbackSpeed = speed;
    _schedulePrefSync();
    developer.log('⏱ Speed → ${speed}x', name: 'VideoPlayer');
    notifyListeners();
  }

  // ── Playback Controls ─────────────────────────────────────────────────────

  void play() {
    if (!_isInitialised) return;
    _isPlaying = true;
    _errorMessage = null;
    developer.log('▶ Play', name: 'VideoPlayer');
    notifyListeners();
  }

  void pause() {
    _isPlaying = false;
    developer.log('⏸ Pause', name: 'VideoPlayer');
    _reportProgress(false); // Sync immediately on pause
    notifyListeners();
  }

  void togglePlayPause() {
    _isPlaying ? pause() : play();
  }

  void stop() {
    _isPlaying = false;
    _isInitialised = false;
    _positionSeconds = 0;
    _reportProgress(true); // Sync as finished
    _progressTimer?.cancel();
    developer.log('⏹ Stop', name: 'VideoPlayer');
    notifyListeners();
  }

  void restart() {
    seekTo(0);
    play();
    developer.log('🔄 Restart', name: 'VideoPlayer');
  }

  void seekTo(int seconds) {
    if (!_isInitialised) return;
    _positionSeconds = seconds.clamp(0, _durationSeconds);
    developer.log('⏩ Seek to ${_positionSeconds}s', name: 'VideoPlayer');
    notifyListeners();
  }

  void seekRelative(int deltaSeconds) {
    seekTo(_positionSeconds + deltaSeconds);
  }

  // ── Advanced Controls ─────────────────────────────────────────────────────

  void toggleScreenLock() {
    _isLocked = !_isLocked;
    developer.log(_isLocked ? '🔒 Screen Locked' : '🔓 Screen Unlocked', name: 'VideoPlayer');
    notifyListeners();
  }

  void togglePiP() {
    _isPiP = !_isPiP;
    developer.log(_isPiP ? '🖥 PiP Active' : '🖥 PiP Inactive', name: 'VideoPlayer');
    notifyListeners();
  }

  void toggleRepeat() {
    _isRepeating = !_isRepeating;
    developer.log(_isRepeating ? '🔁 Repeat On' : '🔁 Repeat Off', name: 'VideoPlayer');
    notifyListeners();
  }

  void toggleShuffle() {
    _isShuffling = !_isShuffling;
    developer.log(_isShuffling ? '🔀 Shuffle On' : '🔀 Shuffle Off', name: 'VideoPlayer');
    notifyListeners();
  }

  void skipIntro() {
    seekRelative(85); // Arbitrary 85s skip for intro
    developer.log('🎬 Skip Intro', name: 'VideoPlayer');
  }

  void skipRecap() {
    seekRelative(45); // Arbitrary 45s skip for recap
    developer.log('🎞 Skip Recap', name: 'VideoPlayer');
  }

  void setQuality(String quality) {
    if (!availableQualities.contains(quality)) return;
    _currentQuality = quality;
    notifyListeners();
  }

  // ── Simulated position updates ────────────────────────────────────────────

  void updatePosition(int seconds) {
    _positionSeconds = seconds;
    notifyListeners();
  }

  void updateDuration(int seconds) {
    _durationSeconds = seconds;
    notifyListeners();
  }

  void updateBufferingState(bool buffering) {
    _isBuffering = buffering;
    notifyListeners();
  }

  // ── Progress Reporting ─────────────────────────────────────────────────────

  void _reportProgress(bool isFinished) {
    if (_movieId > 0 && _positionSeconds > 0) {
      _apiService.syncWatchProgress(_movieId, _positionSeconds, isFinished);
    }
  }

  // ── Cleanup ────────────────────────────────────────────────────────────────

  @override
  void dispose() {
    _reportProgress(false);
    _progressTimer?.cancel();
    _prefsSyncTimer?.cancel();
    super.dispose();
  }
}
