import 'dart:typed_data';

import 'package:flutter/material.dart';

class AvatarPicker extends StatelessWidget {
  const AvatarPicker({
    super.key,
    required this.bytes,
    required this.onPick,
    this.enabled = true,
  });

  final Uint8List? bytes;
  final VoidCallback onPick;
  final bool enabled;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final hasPhoto = bytes != null;

    return Column(
      children: [
        GestureDetector(
          onTap: enabled ? onPick : null,
          child: Container(
            width: 112,
            height: 112,
            decoration: BoxDecoration(
              shape: BoxShape.circle,
              color: theme.colorScheme.surface,
              border: Border.all(
                color: hasPhoto
                    ? theme.colorScheme.primary
                    : theme.colorScheme.onSurface.withOpacity(0.2),
                width: 2,
              ),
            ),
            clipBehavior: Clip.antiAlias,
            child: hasPhoto
                ? Image.memory(bytes!, fit: BoxFit.cover)
                : Icon(
                    Icons.add_a_photo_outlined,
                    size: 32,
                    color: theme.colorScheme.onSurface.withOpacity(0.6),
                  ),
          ),
        ),
        const SizedBox(height: 10),
        TextButton(
          onPressed: enabled ? onPick : null,
          child: Text(hasPhoto ? 'Change photo' : 'Add profile photo'),
        ),
        Text(
          'A profile photo is required.',
          style: theme.textTheme.bodySmall?.copyWith(
            color: theme.colorScheme.onSurface.withOpacity(0.65),
          ),
        ),
      ],
    );
  }
}
