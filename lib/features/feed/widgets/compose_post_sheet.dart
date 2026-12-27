import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:image_picker/image_picker.dart';

import '../../../core/theme/app_theme.dart';
import '../../../core/widgets/lovehub_widgets.dart';

class ComposeResult {
  const ComposeResult({
    required this.body,
    this.imageBytes,
    this.imageExtension,
    this.removeImage = false,
  });

  final String body;
  final Uint8List? imageBytes;
  final String? imageExtension;
  final bool removeImage;
}

class ComposePostSheet extends StatefulWidget {
  const ComposePostSheet({
    super.key,
    this.initialBody = '',
    this.initialImageUrl = '',
    this.isEditing = false,
  });

  final String initialBody;
  final String initialImageUrl;
  final bool isEditing;

  @override
  State<ComposePostSheet> createState() => _ComposePostSheetState();
}

class _ComposePostSheetState extends State<ComposePostSheet> {
  final _controller = TextEditingController();
  final _picker = ImagePicker();
  Uint8List? _imageBytes;
  String? _imageExtension;
  String? _existingImageUrl;
  bool _removeImage = false;
  bool _submitting = false;
  String? _error;

  @override
  void initState() {
    super.initState();
    _controller.text = widget.initialBody;
    if (widget.initialImageUrl.trim().isNotEmpty) {
      _existingImageUrl = widget.initialImageUrl.trim();
    }
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  Future<void> _pickImage() async {
    try {
      final file = await _picker.pickImage(
        source: ImageSource.gallery,
        maxWidth: 1440,
        maxHeight: 1440,
        imageQuality: 85,
      );
      if (file == null) return;
      final bytes = await file.readAsBytes();
      final ext = file.name.contains('.') ? file.name.split('.').last : 'jpg';
      if (!mounted) return;
      setState(() {
        _imageBytes = bytes;
        _imageExtension = ext;
        _removeImage = false;
        _error = null;
      });
    } catch (_) {
      if (!mounted) return;
      setState(() => _error = 'Could not open photo picker.');
    }
  }

  void _submit() {
    final body = _controller.text.trim();
    final hasExistingImage = !_removeImage && _existingImageUrl != null;
    if (body.isEmpty && _imageBytes == null && !hasExistingImage) {
      setState(() => _error = 'Write something or add a photo.');
      return;
    }
    setState(() {
      _submitting = true;
      _error = null;
    });
    Navigator.of(context).pop(
      ComposeResult(
        body: body,
        imageBytes: _imageBytes,
        imageExtension: _imageExtension,
        removeImage: widget.isEditing &&
            _imageBytes == null &&
            _removeImage &&
            widget.initialImageUrl.trim().isNotEmpty,
      ),
    );
  }

  void _clearImage() {
    if (_imageBytes != null) {
      setState(() {
        _imageBytes = null;
        _imageExtension = null;
      });
      return;
    }
    if (_existingImageUrl != null) {
      setState(() {
        _existingImageUrl = null;
        _removeImage = true;
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);

    return Padding(
      padding: EdgeInsets.only(
        left: 20,
        right: 20,
        top: 6,
        bottom: MediaQuery.of(context).viewInsets.bottom + 20,
      ),
      child: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              children: [
                const GlowHeartMark(size: 32),
                const SizedBox(width: 8),
                Text(
                  widget.isEditing ? 'Edit post' : 'Create post',
                  style: theme.textTheme.titleLarge?.copyWith(
                    fontSize: 19,
                    fontWeight: FontWeight.w800,
                  ),
                ),
              ],
            ),
            const SizedBox(height: 14),
            GlassCard(
              padding: const EdgeInsets.fromLTRB(14, 12, 14, 14),
              radius: 18,
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  TextField(
                    controller: _controller,
                    autofocus: true,
                    minLines: 3,
                    maxLines: 6,
                    maxLength: 500,
                    textCapitalization: TextCapitalization.sentences,
                    style: theme.textTheme.bodyMedium?.copyWith(
                      fontSize: 14.5,
                      height: 1.45,
                    ),
                    decoration: InputDecoration(
                      hintText:
                          'Share a thought, a moment, or something that made you smile…',
                      counterText: '',
                      filled: false,
                      border: InputBorder.none,
                      enabledBorder: InputBorder.none,
                      focusedBorder: InputBorder.none,
                      contentPadding: EdgeInsets.zero,
                    ),
                  ),
                  const SizedBox(height: 10),
                  if (_imageBytes != null ||
                      (!_removeImage && _existingImageUrl != null))
                    Padding(
                      padding: const EdgeInsets.only(bottom: 12),
                      child: Stack(
                        children: [
                          ClipRRect(
                            borderRadius: BorderRadius.circular(14),
                            child: _imageBytes != null
                                ? Image.memory(
                                    _imageBytes!,
                                    height: 190,
                                    width: double.infinity,
                                    fit: BoxFit.cover,
                                  )
                                : Image.network(
                                    _existingImageUrl!,
                                    height: 190,
                                    width: double.infinity,
                                    fit: BoxFit.cover,
                                    errorBuilder: (_, __, ___) => Container(
                                      height: 190,
                                      alignment: Alignment.center,
                                      color: AppColors.surfaceHigh,
                                      child: Icon(
                                        Icons.broken_image_outlined,
                                        color: AppColors.textMuted,
                                      ),
                                    ),
                                  ),
                          ),
                          Positioned(
                            top: 8,
                            right: 8,
                            child: GestureDetector(
                              onTap: _submitting ? null : _clearImage,
                              child: Container(
                                width: 30,
                                height: 30,
                                decoration: BoxDecoration(
                                  color: AppColors.background.withOpacity(0.78),
                                  shape: BoxShape.circle,
                                  border: Border.all(
                                    color: AppColors.border,
                                  ),
                                ),
                                child: const Icon(
                                  Icons.close_rounded,
                                  size: 17,
                                  color: Colors.white,
                                ),
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                  GestureDetector(
                    onTap: _submitting ? null : _pickImage,
                    child: Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 12,
                        vertical: 10,
                      ),
                      decoration: BoxDecoration(
                        color: AppColors.primary.withOpacity(0.08),
                        borderRadius: BorderRadius.circular(13),
                        border: Border.all(
                          color: AppColors.primary.withOpacity(0.26),
                        ),
                      ),
                      child: Row(
                        children: [
                                Icon(
                            Icons.add_photo_alternate_outlined,
                            size: 19,
                            color: AppColors.accent,
                          ),
                          const SizedBox(width: 8),
                          Expanded(
                            child: Text(
                              _imageBytes == null &&
                                      (_removeImage ||
                                          _existingImageUrl == null)
                                  ? 'Add a photo to your post'
                                  : 'Photo added — tap to replace',
                              style: theme.textTheme.labelMedium?.copyWith(
                                color: AppColors.accent,
                                fontSize: 12.5,
                                fontWeight: FontWeight.w600,
                              ),
                            ),
                          ),
                                Icon(
                            Icons.chevron_right_rounded,
                            size: 18,
                            color: AppColors.accent,
                          ),
                        ],
                      ),
                    ),
                  ),
                ],
              ),
            ),
            if (_error != null) ...[
              const SizedBox(height: 10),
              Text(
                _error!,
                style: theme.textTheme.bodySmall?.copyWith(
                  color: AppColors.error,
                  fontWeight: FontWeight.w500,
                ),
              ),
            ],
            const SizedBox(height: 16),
            Row(
              children: [
                Text(
                  widget.isEditing
                      ? 'Changes are visible to the community'
                      : 'Your post is visible to the community',
                  style: theme.textTheme.labelSmall?.copyWith(
                    color: AppColors.textMuted,
                  ),
                ),
                const Spacer(),
                GradientButton(
                  label: widget.isEditing ? 'Save' : 'Post',
                  icon: widget.isEditing
                      ? Icons.check_rounded
                      : Icons.send_rounded,
                  onPressed: _submitting ? null : _submit,
                  expand: false,
                  height: 44,
                  radius: 13,
                  padding: const EdgeInsets.symmetric(horizontal: 22),
                  fontSize: 14,
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}
