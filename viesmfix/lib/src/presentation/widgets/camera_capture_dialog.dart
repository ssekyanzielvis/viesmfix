import 'package:camera/camera.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';

/// Modal dialog that initializes the device camera with a live viewfinder,
/// allowing the user to take a photo, review it, and confirm.
class CameraCaptureDialog extends StatefulWidget {
  const CameraCaptureDialog({super.key});

  /// Helper to display the dialog and return the captured [XFile].
  static Future<XFile?> show(BuildContext context) {
    return showDialog<XFile>(
      context: context,
      barrierDismissible: false,
      builder: (context) => const CameraCaptureDialog(),
    );
  }

  @override
  State<CameraCaptureDialog> createState() => _CameraCaptureDialogState();
}

class _CameraCaptureDialogState extends State<CameraCaptureDialog> {
  List<CameraDescription> _cameras = [];
  CameraController? _controller;
  int _selectedCameraIndex = 0;
  bool _isInitializing = true;
  String? _errorMessage;
  XFile? _capturedImage;
  Uint8List? _capturedBytes;
  bool _isTakingPicture = false;

  @override
  void initState() {
    super.initState();
    _initCameras();
  }

  Future<void> _initCameras() async {
    try {
      final cameras = await availableCameras();
      if (!mounted) return;

      if (cameras.isEmpty) {
        setState(() {
          _isInitializing = false;
          _errorMessage = 'No camera found on this device.';
        });
        return;
      }

      _cameras = cameras;
      // Prefer front camera for avatars if available
      int initialIndex = 0;
      for (int i = 0; i < cameras.length; i++) {
        if (cameras[i].lensDirection == CameraLensDirection.front) {
          initialIndex = i;
          break;
        }
      }
      _selectedCameraIndex = initialIndex;
      await _startCamera(_cameras[_selectedCameraIndex]);
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _isInitializing = false;
        _errorMessage = 'Failed to access camera: $e';
      });
    }
  }

  Future<void> _startCamera(CameraDescription description) async {
    await _controller?.dispose();
    _controller = null;

    final controller = CameraController(
      description,
      ResolutionPreset.medium,
      enableAudio: false,
      imageFormatGroup: ImageFormatGroup.jpeg,
    );

    try {
      await controller.initialize();
      if (!mounted) return;
      setState(() {
        _controller = controller;
        _isInitializing = false;
        _errorMessage = null;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _isInitializing = false;
        _errorMessage = 'Error initializing camera: $e';
      });
    }
  }

  Future<void> _switchCamera() async {
    if (_cameras.length <= 1) return;
    setState(() => _isInitializing = true);
    _selectedCameraIndex = (_selectedCameraIndex + 1) % _cameras.length;
    await _startCamera(_cameras[_selectedCameraIndex]);
  }

  Future<void> _takePicture() async {
    if (_controller == null || !_controller!.value.isInitialized || _isTakingPicture) {
      return;
    }

    try {
      setState(() => _isTakingPicture = true);
      final file = await _controller!.takePicture();
      final bytes = await file.readAsBytes();
      if (!mounted) return;

      setState(() {
        _capturedImage = file;
        _capturedBytes = bytes;
        _isTakingPicture = false;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() => _isTakingPicture = false);
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Could not capture image: $e')),
      );
    }
  }

  void _retake() {
    setState(() {
      _capturedImage = null;
      _capturedBytes = null;
    });
  }

  @override
  void dispose() {
    _controller?.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colorScheme = theme.colorScheme;

    return Dialog(
      backgroundColor: Colors.black87,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(24)),
      insetPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 24),
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 480, maxHeight: 640),
        child: ClipRRect(
          borderRadius: BorderRadius.circular(24),
          child: Column(
            children: [
              // Header
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
                color: Colors.black.withValues(alpha: 0.6),
                child: Row(
                  children: [
                    const Icon(Icons.camera_alt, color: Colors.white, size: 20),
                    const SizedBox(width: 8),
                    Text(
                      _capturedImage != null ? 'Confirm Avatar' : 'Take Photo',
                      style: const TextStyle(
                        color: Colors.white,
                        fontWeight: FontWeight.bold,
                        fontSize: 16,
                      ),
                    ),
                    const Spacer(),
                    if (_cameras.length > 1 && _capturedImage == null)
                      IconButton(
                        icon: const Icon(Icons.flip_camera_ios, color: Colors.white),
                        tooltip: 'Switch Camera',
                        onPressed: _isInitializing ? null : _switchCamera,
                      ),
                    IconButton(
                      icon: const Icon(Icons.close, color: Colors.white),
                      onPressed: () => Navigator.of(context).pop(),
                    ),
                  ],
                ),
              ),

              // Viewfinder / Captured Preview Area
              Expanded(
                child: Container(
                  color: Colors.black,
                  child: Center(
                    child: _buildCameraBody(),
                  ),
                ),
              ),

              // Controls Footer
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 20),
                color: Colors.black.withValues(alpha: 0.6),
                child: _buildFooter(colorScheme),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildCameraBody() {
    if (_capturedBytes != null) {
      return Image.memory(
        _capturedBytes!,
        fit: BoxFit.contain,
      );
    }

    if (_isInitializing) {
      return const Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          CircularProgressIndicator(color: Colors.white),
          SizedBox(height: 16),
          Text(
            'Starting camera...',
            style: TextStyle(color: Colors.white70),
          ),
        ],
      );
    }

    if (_errorMessage != null) {
      return Padding(
        padding: const EdgeInsets.all(24),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const Icon(Icons.videocam_off_outlined, color: Colors.white54, size: 48),
            const SizedBox(height: 16),
            Text(
              _errorMessage!,
              textAlign: TextAlign.center,
              style: const TextStyle(color: Colors.white70),
            ),
          ],
        ),
      );
    }

    if (_controller != null && _controller!.value.isInitialized) {
      return ClipRect(
        child: OverflowBox(
          alignment: Alignment.center,
          child: FittedBox(
            fit: BoxFit.cover,
            child: SizedBox(
              width: _controller!.value.previewSize?.height ?? 300,
              height: _controller!.value.previewSize?.width ?? 400,
              child: CameraPreview(_controller!),
            ),
          ),
        ),
      );
    }

    return const SizedBox();
  }

  Widget _buildFooter(ColorScheme colorScheme) {
    if (_capturedImage != null) {
      return Row(
        mainAxisAlignment: MainAxisAlignment.spaceEvenly,
        children: [
          OutlinedButton.icon(
            onPressed: _retake,
            icon: const Icon(Icons.replay, color: Colors.white),
            label: const Text('Retake', style: TextStyle(color: Colors.white)),
            style: OutlinedButton.styleFrom(
              side: const BorderSide(color: Colors.white38),
              padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 12),
            ),
          ),
          ElevatedButton.icon(
            onPressed: () => Navigator.of(context).pop(_capturedImage),
            icon: const Icon(Icons.check, color: Colors.white),
            label: const Text('Use Photo', style: TextStyle(color: Colors.white)),
            style: ElevatedButton.styleFrom(
              backgroundColor: colorScheme.primary,
              padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 12),
            ),
          ),
        ],
      );
    }

    final canCapture = _controller != null &&
        _controller!.value.isInitialized &&
        !_isTakingPicture &&
        !_isInitializing;

    return Row(
      mainAxisAlignment: MainAxisAlignment.center,
      children: [
        GestureDetector(
          onTap: canCapture ? _takePicture : null,
          child: Container(
            width: 72,
            height: 72,
            decoration: BoxDecoration(
              shape: BoxShape.circle,
              border: Border.all(color: Colors.white, width: 4),
              color: canCapture ? Colors.white.withValues(alpha: 0.2) : Colors.white10,
            ),
            child: Center(
              child: _isTakingPicture
                  ? const SizedBox(
                      width: 28,
                      height: 28,
                      child: CircularProgressIndicator(color: Colors.white, strokeWidth: 3),
                    )
                  : Container(
                      width: 54,
                      height: 54,
                      decoration: BoxDecoration(
                        shape: BoxShape.circle,
                        color: canCapture ? Colors.white : Colors.white24,
                      ),
                    ),
            ),
          ),
        ),
      ],
    );
  }
}
