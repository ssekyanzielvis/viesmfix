import 'dart:io';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:image_picker/image_picker.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../../widgets/camera_capture_dialog.dart';

/// Avatar editor widget for profile image with cross-platform support (Mobile, Web, Desktop)
/// Supporting both file picker selection and live device camera capture.
class AvatarEditor extends ConsumerStatefulWidget {
  final String? currentAvatarUrl;
  final void Function(File)? onImageSelected;
  final void Function(Uint8List bytes, String fileName)? onBytesSelected;
  final double size;

  const AvatarEditor({
    super.key,
    this.currentAvatarUrl,
    this.onImageSelected,
    this.onBytesSelected,
    this.size = 120,
  });

  @override
  ConsumerState<AvatarEditor> createState() => _AvatarEditorState();
}

class _AvatarEditorState extends ConsumerState<AvatarEditor> {
  File? _selectedImage;
  Uint8List? _selectedImageBytes;
  final ImagePicker _picker = ImagePicker();
  bool _isLoading = false;

  /// Restored for hot-reload state resolution
  bool get _isCameraSupported =>
      !kIsWeb &&
      (defaultTargetPlatform == TargetPlatform.android ||
          defaultTargetPlatform == TargetPlatform.iOS);

  /// Direct gallery / file picker
  Future<void> _pickFromGallery() async {
    try {
      setState(() => _isLoading = true);

      final XFile? image = await _picker.pickImage(
        source: ImageSource.gallery,
        maxWidth: 512,
        maxHeight: 512,
        imageQuality: 85,
      );

      if (image != null) {
        await _applyPickedImage(image);
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Failed to pick image: $e')),
        );
      }
    } finally {
      if (mounted) {
        setState(() => _isLoading = false);
      }
    }
  }

  /// Opens the live device camera viewfinder dialog
  Future<void> _openCameraCapture() async {
    try {
      final XFile? image = await CameraCaptureDialog.show(context);
      if (image != null) {
        await _applyPickedImage(image);
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Camera error: $e')),
        );
      }
    }
  }

  Future<void> _applyPickedImage(XFile image) async {
    final bytes = await image.readAsBytes();
    File? file;
    if (!kIsWeb) {
      try {
        file = File(image.path);
      } catch (_) {}
    }

    setState(() {
      _selectedImageBytes = bytes;
      _selectedImage = file;
    });

    if (file != null) {
      widget.onImageSelected?.call(file);
    }
    widget.onBytesSelected?.call(bytes, image.name);
  }

  void _showImageSourceDialog() {
    showModalBottomSheet(
      context: context,
      builder: (context) => SafeArea(
        child: Wrap(
          children: [
            ListTile(
              leading: const Icon(Icons.photo_library),
              title: const Text('Choose from Gallery / Files'),
              onTap: () {
                Navigator.pop(context);
                _pickFromGallery();
              },
            ),
            ListTile(
              leading: const Icon(Icons.camera_alt),
              title: Text(_isCameraSupported
                  ? 'Take a Photo (Device Camera)'
                  : 'Take a Photo (Webcam / Camera)'),
              onTap: () {
                Navigator.pop(context);
                _openCameraCapture();
              },
            ),
            if (_selectedImageBytes != null ||
                _selectedImage != null ||
                (widget.currentAvatarUrl != null &&
                    widget.currentAvatarUrl!.isNotEmpty))
              ListTile(
                leading: const Icon(Icons.delete, color: Colors.red),
                title: const Text(
                  'Remove Photo',
                  style: TextStyle(color: Colors.red),
                ),
                onTap: () {
                  Navigator.pop(context);
                  setState(() {
                    _selectedImage = null;
                    _selectedImageBytes = null;
                  });
                },
              ),
          ],
        ),
      ),
    );
  }

  Widget _buildAvatar() {
    final colorScheme = Theme.of(context).colorScheme;

    ImageProvider? imageProvider;

    if (_selectedImageBytes != null) {
      imageProvider = MemoryImage(_selectedImageBytes!);
    } else if (_selectedImage != null && !kIsWeb) {
      imageProvider = FileImage(_selectedImage!);
    } else if (widget.currentAvatarUrl != null &&
        widget.currentAvatarUrl!.isNotEmpty) {
      imageProvider = NetworkImage(widget.currentAvatarUrl!);
    }

    return Container(
      width: widget.size,
      height: widget.size,
      decoration: BoxDecoration(
        shape: BoxShape.circle,
        color: colorScheme.surfaceContainerHighest,
        border: Border.all(
          color: colorScheme.outline.withValues(alpha: 0.2),
          width: 2,
        ),
      ),
      child: imageProvider != null
          ? ClipOval(
              child: Image(
                image: imageProvider,
                fit: BoxFit.cover,
                errorBuilder: (context, error, stackTrace) {
                  return _buildPlaceholder();
                },
              ),
            )
          : _buildPlaceholder(),
    );
  }

  Widget _buildPlaceholder() {
    final colorScheme = Theme.of(context).colorScheme;

    return Icon(
      Icons.person,
      size: widget.size * 0.5,
      color: colorScheme.onSurfaceVariant,
    );
  }

  @override
  Widget build(BuildContext context) {
    final colorScheme = Theme.of(context).colorScheme;

    return Stack(
      children: [
        // Avatar
        _isLoading
            ? Container(
                width: widget.size,
                height: widget.size,
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  color: colorScheme.surfaceContainerHighest,
                ),
                child: const Center(child: CircularProgressIndicator()),
              )
            : _buildAvatar(),

        // Edit button
        if (widget.onImageSelected != null || widget.onBytesSelected != null)
          Positioned(
            right: 0,
            bottom: 0,
            child: Material(
              color: colorScheme.primary,
              shape: const CircleBorder(),
              elevation: 2,
              child: InkWell(
                onTap: _isLoading ? null : _showImageSourceDialog,
                customBorder: const CircleBorder(),
                child: Container(
                  padding: const EdgeInsets.all(8),
                  child: Icon(
                    Icons.camera_alt,
                    size: 20,
                    color: colorScheme.onPrimary,
                  ),
                ),
              ),
            ),
          ),
      ],
    );
  }
}
