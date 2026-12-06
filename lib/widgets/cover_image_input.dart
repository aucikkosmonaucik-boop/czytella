import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:image_picker/image_picker.dart';
import 'package:provider/provider.dart';
import '../providers/czytella_provider.dart';
import '../services/api_service.dart';
import '../views/auth_dialog.dart';

/// Reusable cover image input supporting both manual URL entry and
/// uploading an image file from disk (PC/Web) or gallery/camera (Android).
class CoverImageInput extends StatefulWidget {
  final TextEditingController controller;
  final String labelText;
  final String? hintText;
  final IconData prefixIcon;
  final String? Function(String?)? validator;

  const CoverImageInput({
    super.key,
    required this.controller,
    this.labelText = 'Zdjęcie książki / link do okładki (URL, opcjonalnie)',
    this.hintText = 'https://... lub wgraj zdjęcie z dysku / aparatu',
    this.prefixIcon = Icons.add_a_photo_outlined,
    this.validator,
  });

  @override
  State<CoverImageInput> createState() => _CoverImageInputState();
}

class _CoverImageInputState extends State<CoverImageInput> {
  final ImagePicker _picker = ImagePicker();
  bool _isUploading = false;

  bool get _supportsCameraChoice =>
      !kIsWeb &&
      (defaultTargetPlatform == TargetPlatform.android ||
          defaultTargetPlatform == TargetPlatform.iOS);

  Future<ImageSource?> _chooseImageSource() async {
    if (!_supportsCameraChoice) {
      return ImageSource.gallery;
    }

    return showModalBottomSheet<ImageSource>(
      context: context,
      showDragHandle: true,
      builder: (sheetCtx) => SafeArea(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            ListTile(
              leading: const Icon(Icons.photo_library_outlined),
              title: const Text('Wybierz z galerii lub plików'),
              onTap: () => Navigator.pop(sheetCtx, ImageSource.gallery),
            ),
            ListTile(
              leading: const Icon(Icons.camera_alt_outlined),
              title: const Text('Zrób zdjęcie aparatem'),
              onTap: () => Navigator.pop(sheetCtx, ImageSource.camera),
            ),
            const SizedBox(height: 8),
          ],
        ),
      ),
    );
  }

  Future<void> _pickAndUploadImage() async {
    if (_isUploading) return;

    final provider = context.read<CzytellaProvider>();
    if (!provider.isAuthenticated || provider.currentUser == null) {
      final loggedIn = await AuthDialog.show(context);
      if (loggedIn != true || !mounted) return;
    }

    final userId = context.read<CzytellaProvider>().currentUser?.id;
    if (userId == null || userId.isEmpty) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Zaloguj się, aby dodać zdjęcie z urządzenia.'),
        ),
      );
      return;
    }

    final source = await _chooseImageSource();
    if (source == null || !mounted) return;

    try {
      final picked = await _picker.pickImage(
        source: source,
        maxWidth: 1200,
        maxHeight: 1200,
        imageQuality: 82,
      );
      if (picked == null || !mounted) return;

      setState(() => _isUploading = true);

      final bytes = await picked.readAsBytes();
      final result = await ApiService.uploadCoverImage(
        bytes: bytes,
        filename: picked.name.isNotEmpty ? picked.name : 'cover.jpg',
        userId: userId,
        mimeType: picked.mimeType,
      );

      if (!mounted) return;

      if (result['success'] == true && result['url'] is String) {
        widget.controller.text = result['url'] as String;
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text('Zdjęcie zostało przesłane i dodane do okładki.'),
            backgroundColor: const Color(0xFF0A0A0B),
          ),
        );
      } else {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(
              (result['error'] as String?) ??
                  'Nie udało się przesłać zdjęcia.',
            ),
            backgroundColor: Colors.red.shade700,
          ),
        );
      }
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text('Nie udało się odczytać zdjęcia: $e'),
          backgroundColor: Colors.red.shade700,
        ),
      );
    } finally {
      if (mounted) {
        setState(() => _isUploading = false);
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        TextFormField(
          controller: widget.controller,
          keyboardType: TextInputType.url,
          validator: widget.validator,
          decoration: InputDecoration(
            labelText: widget.labelText,
            hintText: widget.hintText,
            prefixIcon: Icon(widget.prefixIcon),
            border: const OutlineInputBorder(),
            suffixIcon: _isUploading
                ? const Padding(
                    padding: EdgeInsets.all(12),
                    child: SizedBox(
                      width: 20,
                      height: 20,
                      child: CircularProgressIndicator(strokeWidth: 2),
                    ),
                  )
                : IconButton(
                    tooltip: 'Dodaj zdjęcie z dysku / aparatu',
                    icon: const Icon(Icons.upload_file_outlined),
                    onPressed: _pickAndUploadImage,
                  ),
          ),
        ),
        const SizedBox(height: 6),
        Align(
          alignment: Alignment.centerLeft,
          child: TextButton.icon(
            onPressed: _isUploading ? null : _pickAndUploadImage,
            icon: Icon(
              _supportsCameraChoice
                  ? Icons.add_photo_alternate_outlined
                  : Icons.folder_open_outlined,
              size: 18,
            ),
            label: Text(
              _isUploading
                  ? 'Przesyłanie zdjęcia...'
                  : _supportsCameraChoice
                      ? 'Dodaj zdjęcie z telefonu lub aparatu'
                      : 'Wybierz zdjęcie z dysku (JPG, PNG, WEBP)',
            ),
            style: TextButton.styleFrom(
              padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
              visualDensity: VisualDensity.compact,
            ),
          ),
        ),
      ],
    );
  }
}
