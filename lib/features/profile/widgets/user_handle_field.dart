import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../../core/theme/app_theme.dart';
import '../utils/user_handle.dart';

enum HandleFieldStatus { idle, checking, available, taken, invalid, error }

/// Reusable User ID (`@handle`) input with debounced server availability check,
/// live validation feedback and an optional copy button.
class UserHandleField extends StatefulWidget {
  const UserHandleField({
    super.key,
    required this.controller,
    required this.enabled,
    required this.checkAvailability,
    this.initialHandle = '',
    this.showCopyButton = false,
  });

  final TextEditingController controller;
  final bool enabled;
  final Future<HandleCheckResult> Function(String handle) checkAvailability;
  final String initialHandle;
  final bool showCopyButton;

  @override
  State<UserHandleField> createState() => _UserHandleFieldState();
}

class _UserHandleFieldState extends State<UserHandleField> {
  Timer? _debounce;
  int _checkToken = 0;
  HandleFieldStatus _status = HandleFieldStatus.idle;
  String? _statusMessage;
  late String _initialNormalized;

  @override
  void initState() {
    super.initState();
    _initialNormalized = normalizeUserHandle(widget.initialHandle);
  }

  @override
  void dispose() {
    _debounce?.cancel();
    super.dispose();
  }

  void _setStatus(HandleFieldStatus status, String? message) {
    if (!mounted) return;
    setState(() {
      _status = status;
      _statusMessage = message;
    });
  }

  void _onChanged(String raw) {
    _debounce?.cancel();
    final token = ++_checkToken;
    final normalized = normalizeUserHandle(raw);
    final validation = validateUserHandle(normalized);
    if (normalized.isEmpty) {
      _setStatus(HandleFieldStatus.idle, null);
      return;
    }
    if (validation != null) {
      _setStatus(HandleFieldStatus.invalid, validation);
      return;
    }
    if (normalized == _initialNormalized && _initialNormalized.isNotEmpty) {
      _setStatus(HandleFieldStatus.idle, null);
      return;
    }
    _setStatus(HandleFieldStatus.checking, 'Checking availability…');
    _debounce = Timer(const Duration(milliseconds: 450), () async {
      try {
        final result = await widget.checkAvailability(normalized);
        if (!mounted || token != _checkToken) return;
        if (result.available) {
          _setStatus(
            HandleFieldStatus.available,
            '@${result.normalized} is available.',
          );
        } else if (result.isTaken) {
          _setStatus(
            HandleFieldStatus.taken,
            'That User ID is already taken.',
          );
        } else if (result.isInvalid) {
          _setStatus(
            HandleFieldStatus.invalid,
            'Use 3–24 lowercase letters, numbers, dots or underscores.',
          );
        } else {
          _setStatus(
            HandleFieldStatus.error,
            'Could not check availability. Please try again.',
          );
        }
      } catch (_) {
        if (!mounted || token != _checkToken) return;
        _setStatus(
          HandleFieldStatus.error,
          'Could not check availability. Please try again.',
        );
      }
    });
  }

  Future<void> _copyHandle() async {
    final handle = formatUserHandle(widget.controller.text);
    if (handle.isEmpty) return;
    await Clipboard.setData(ClipboardData(text: handle));
    if (!mounted) return;
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(const SnackBar(content: Text('User ID copied.')));
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final message = _statusMessage ??
        'Use 3–24 characters: lowercase letters, numbers, dots or underscores.';
    final statusColor = switch (_status) {
      HandleFieldStatus.available => AppColors.success,
      HandleFieldStatus.taken ||
      HandleFieldStatus.invalid ||
      HandleFieldStatus.error =>
        AppColors.error,
      _ => AppColors.textMuted,
    };
    final statusIcon = switch (_status) {
      HandleFieldStatus.available =>
        const Icon(Icons.check_circle_rounded, size: 13),
      HandleFieldStatus.taken ||
      HandleFieldStatus.invalid ||
      HandleFieldStatus.error =>
        const Icon(Icons.error_outline_rounded, size: 13),
      HandleFieldStatus.checking => const SizedBox(
          width: 11,
          height: 11,
          child: CircularProgressIndicator(strokeWidth: 1.6),
        ),
      HandleFieldStatus.idle => null,
    };

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        TextFormField(
          controller: widget.controller,
          enabled: widget.enabled,
          maxLength: 24,
          textInputAction: TextInputAction.next,
          autocorrect: false,
          enableSuggestions: false,
          inputFormatters: [_HandleInputFormatter()],
          style: theme.textTheme.bodyMedium?.copyWith(fontSize: 14),
          decoration: InputDecoration(
            prefixText: '@',
            hintText: 'your.handle',
            counterText: '',
            contentPadding: const EdgeInsets.symmetric(
              horizontal: 14,
              vertical: 13,
            ),
            suffixIcon: widget.showCopyButton
                ? ValueListenableBuilder<TextEditingValue>(
                    valueListenable: widget.controller,
                    builder: (context, value, _) {
                      final hasHandle =
                          normalizeUserHandle(value.text).isNotEmpty;
                      return IconButton(
                        onPressed: hasHandle ? _copyHandle : null,
                        tooltip: 'Copy User ID',
                        icon: const Icon(Icons.copy_rounded, size: 17),
                      );
                    },
                  )
                : null,
          ),
          validator: validateUserHandle,
          onChanged: _onChanged,
        ),
        const SizedBox(height: 6),
        Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            if (statusIcon != null) ...[
              Padding(
                padding: const EdgeInsets.only(top: 1.5),
                child: IconTheme(
                  data: IconThemeData(color: statusColor),
                  child: statusIcon,
                ),
              ),
              const SizedBox(width: 5),
            ],
            Expanded(
              child: Text(
                message,
                style: theme.textTheme.labelSmall?.copyWith(
                  color: statusColor,
                  fontSize: 10.8,
                  height: 1.35,
                ),
              ),
            ),
          ],
        ),
      ],
    );
  }
}

class _HandleInputFormatter extends TextInputFormatter {
  @override
  TextEditingValue formatEditUpdate(
    TextEditingValue oldValue,
    TextEditingValue newValue,
  ) {
    final filtered =
        newValue.text.toLowerCase().replaceAll(RegExp(r'[^a-z0-9._]'), '');
    if (filtered == newValue.text) return newValue;
    return newValue.copyWith(
      text: filtered,
      selection: TextSelection.collapsed(offset: filtered.length),
      composing: TextRange.empty,
    );
  }
}
