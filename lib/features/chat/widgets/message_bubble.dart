import 'dart:async';

import 'package:audioplayers/audioplayers.dart';
import 'package:flutter/material.dart';

import '../../../core/theme/app_theme.dart';
import '../../../core/theme/lovehub_themes.dart';
import '../../../core/theme/theme_controller.dart';
import '../../../core/widgets/lovehub_widgets.dart';
import '../../../core/widgets/media_viewer_screen.dart';
import '../utils/chat_repository.dart';
import '../utils/chat_time.dart';

class MessageBubble extends StatefulWidget {
  const MessageBubble({
    super.key,
    required this.message,
    required this.isMine,
    required this.senderName,
    this.senderAvatarUrl = '',
  });

  final ChatMessage message;
  final bool isMine;
  final String senderName;
  final String senderAvatarUrl;

  @override
  State<MessageBubble> createState() => _MessageBubbleState();
}

class _MessageBubbleState extends State<MessageBubble> {
  AudioPlayer? _player;
  StreamSubscription<void>? _completeSub;
  bool _voiceLoading = false;
  bool _voicePlaying = false;
  String? _voiceError;

  ChatMessage get message => widget.message;

  @override
  void dispose() {
    _completeSub?.cancel();
    _player?.stop();
    _player?.dispose();
    super.dispose();
  }

  Future<void> _toggleVoice() async {
    final url = (message.mediaUrl ?? '').trim();
    if (url.isEmpty || _voiceLoading) return;
    setState(() {
      _voiceError = null;
      _voiceLoading = true;
    });
    try {
      final player = _player ??= AudioPlayer();
      if (_voicePlaying) {
        await player.stop();
        if (!mounted) return;
        setState(() {
          _voicePlaying = false;
          _voiceLoading = false;
        });
        return;
      }
      _completeSub?.cancel();
      _completeSub = player.onPlayerComplete.listen((_) {
        if (!mounted) return;
        setState(() {
          _voicePlaying = false;
          _voiceLoading = false;
        });
      });
      await player.stop();
      await player.play(UrlSource(url));
      if (!mounted) return;
      setState(() {
        _voicePlaying = true;
        _voiceLoading = false;
      });
    } catch (_) {
      if (!mounted) return;
      setState(() {
        _voicePlaying = false;
        _voiceLoading = false;
        _voiceError = 'Voice message could not play.';
      });
    }
  }

  Future<void> _openImage() async {
    final url = (message.mediaUrl ?? '').trim();
    if (url.isEmpty) return;
    await openMediaViewer(
      context,
      imageUrl: url,
      title: widget.senderName,
    );
  }

  String _formatDuration() {
    final raw = message.mediaDurationMs ?? 0;
    final seconds = (raw / 1000).ceil().clamp(0, 5999);
    final minutes = seconds ~/ 60;
    final rest = seconds % 60;
    return '$minutes:${rest.toString().padLeft(2, '0')}';
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final isMine = widget.isMine;
    final isRead = message.readAt != null;
    final icons = ThemeController.instance.theme.icons;
    final bubbleRadius = BorderRadius.only(
      topLeft: const Radius.circular(18),
      topRight: const Radius.circular(18),
      bottomLeft: Radius.circular(isMine ? 18 : 5),
      bottomRight: Radius.circular(isMine ? 5 : 18),
    );

    final sentBorderColor = AppColors.primaryLight;
    final readBorderColor = AppColors.success;
    final bubble = Container(
      constraints: BoxConstraints(
        maxWidth: MediaQuery.of(context).size.width * 0.70,
      ),
      padding: EdgeInsets.fromLTRB(
        12,
        message.hasMedia ? 8 : 9,
        message.hasMedia ? 8 : 12,
        6,
      ),
      decoration: BoxDecoration(
        color: isMine
            ? Colors.transparent
            : AppColors.surfaceHigh.withOpacity(0.92),
        borderRadius: bubbleRadius,
        border: Border.all(
          color: isMine
              ? (isRead ? readBorderColor : sentBorderColor)
              : AppColors.border.withOpacity(0.9),
          width: isMine ? (isRead ? 1.7 : 1.3) : 1,
        ),
        boxShadow: [
          if (!isMine)
            BoxShadow(
              color: Colors.black.withOpacity(0.20),
              blurRadius: 10,
              offset: const Offset(0, 4),
            ),
        ],
      ),
      child: Column(
        crossAxisAlignment:
            isMine ? CrossAxisAlignment.end : CrossAxisAlignment.start,
        children: [
          _buildContent(theme, icons),
          const SizedBox(height: 3),
          Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(
                chatClock(message.createdAt),
                style: theme.textTheme.labelSmall?.copyWith(
                  color: isMine
                      ? AppColors.textMuted
                      : AppColors.textSecondary.withOpacity(0.72),
                  fontSize: 9.5,
                ),
              ),
              if (isMine) ...[
                const SizedBox(width: 5),
                Icon(
                  isRead ? icons.checkAll : icons.check,
                  size: 14,
                  color: isRead ? readBorderColor : sentBorderColor,
                ),
                const SizedBox(width: 3),
                Text(
                  isRead ? 'Read' : 'Sent',
                  style: theme.textTheme.labelSmall?.copyWith(
                    color: isRead ? readBorderColor : sentBorderColor,
                    fontSize: 9.5,
                    fontWeight: isRead ? FontWeight.w700 : FontWeight.w500,
                  ),
                ),
              ],
            ],
          ),
        ],
      ),
    );

    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 4),
      child: Row(
        mainAxisAlignment:
            isMine ? MainAxisAlignment.end : MainAxisAlignment.start,
        crossAxisAlignment: CrossAxisAlignment.end,
        children: [
          if (!isMine) ...[
            AvatarCircle(
              name: widget.senderName,
              imageUrl: widget.senderAvatarUrl,
              radius: 13,
              showRing: false,
            ),
            const SizedBox(width: 7),
          ],
          Flexible(
            child: Column(
              crossAxisAlignment:
                  isMine ? CrossAxisAlignment.end : CrossAxisAlignment.start,
              children: [
                Padding(
                  padding: const EdgeInsets.only(left: 3, right: 3, bottom: 3),
                  child: Text(
                    widget.isMine
                        ? '${widget.senderName} (You)'
                        : widget.senderName,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: theme.textTheme.labelSmall?.copyWith(
                      color: AppColors.textMuted,
                      fontSize: 9.5,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                ),
                bubble,
              ],
            ),
          ),
          if (isMine) ...[
            const SizedBox(width: 7),
            AvatarCircle(
              name: widget.senderName,
              imageUrl: widget.senderAvatarUrl,
              radius: 13,
              showRing: false,
            ),
          ],
        ],
      ),
    );
  }

  Widget _buildContent(ThemeData theme, LoveHubIcons icons) {
    final placeholderBody = message.body.trim();
    final isPlaceholderForImage =
        message.isImage && (placeholderBody.isEmpty || placeholderBody == '[Photo]');
    final isPlaceholderForVoice = message.isVoice &&
        (placeholderBody.isEmpty || placeholderBody == '[Voice message]');

    final children = <Widget>[];
    if (message.isImage) {
      children.add(_buildImageContent());
      if (!isPlaceholderForImage) {
        children.add(const SizedBox(height: 6));
        children.add(_buildText(theme));
      }
    } else if (message.isVoice) {
      children.add(_buildVoiceContent(theme, icons));
      if (!isPlaceholderForVoice) {
        children.add(const SizedBox(height: 6));
        children.add(_buildText(theme));
      }
    } else {
      children.add(_buildText(theme));
    }
    return Column(
      crossAxisAlignment:
          widget.isMine ? CrossAxisAlignment.end : CrossAxisAlignment.start,
      children: children,
    );
  }

  Widget _buildText(ThemeData theme) {
    return Text(
      message.body,
      style: theme.textTheme.bodyMedium?.copyWith(
        color: widget.isMine ? AppColors.textPrimary : AppColors.textPrimary,
        fontSize: 13.2,
        height: 1.38,
      ),
    );
  }

  Widget _buildImageContent() {
    final url = (message.mediaUrl ?? '').trim();
    if (url.isEmpty) {
      return _mediaUnavailable('Photo unavailable');
    }
    return GestureDetector(
      onTap: _openImage,
      child: ClipRRect(
        borderRadius: BorderRadius.circular(12),
        child: ConstrainedBox(
          constraints: const BoxConstraints(
            maxWidth: 218,
            minWidth: 150,
            maxHeight: 240,
          ),
          child: Image.network(
            url,
            fit: BoxFit.cover,
            loadingBuilder: (context, child, progress) {
              if (progress == null) return child;
              return Container(
                width: 200,
                height: 150,
                alignment: Alignment.center,
                color: AppColors.surface,
                child: const SizedBox(
                  width: 22,
                  height: 22,
                  child: CircularProgressIndicator(strokeWidth: 2),
                ),
              );
            },
            errorBuilder: (_, __, ___) => _mediaUnavailable('Photo unavailable'),
          ),
        ),
      ),
    );
  }

  Widget _buildVoiceContent(ThemeData theme, LoveHubIcons icons) {
    final url = (message.mediaUrl ?? '').trim();
    if (url.isEmpty) {
      return _mediaUnavailable('Voice message unavailable');
    }
    final activeColor =
        widget.isMine ? AppColors.primaryLight : AppColors.accent;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            GestureDetector(
              onTap: _toggleVoice,
              child: Container(
                width: 34,
                height: 34,
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  color: activeColor.withOpacity(0.14),
                  border: Border.all(color: activeColor.withOpacity(0.55)),
                ),
                alignment: Alignment.center,
                child: _voiceLoading
                    ? const SizedBox(
                        width: 16,
                        height: 16,
                        child: CircularProgressIndicator(strokeWidth: 2),
                      )
                    : Icon(
                        _voicePlaying
                            ? Icons.stop_rounded
                            : icons.play,
                        size: 19,
                        color: activeColor,
                      ),
              ),
            ),
            const SizedBox(width: 9),
            Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: [
                Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Icon(
                      icons.mic,
                      size: 14,
                      color: activeColor,
                    ),
                    const SizedBox(width: 4),
                    Text(
                      _voicePlaying ? 'Playing…' : 'Voice message',
                      style: theme.textTheme.labelMedium?.copyWith(
                        color: AppColors.textPrimary,
                        fontSize: 11.5,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 3),
                Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    for (var i = 0; i < 12; i++)
                      Container(
                        width: 2.5,
                        height: 5 + ((i * 7) % 11).toDouble(),
                        margin: const EdgeInsets.only(right: 2.5),
                        decoration: BoxDecoration(
                          color: activeColor.withOpacity(
                            _voicePlaying ? 0.85 : 0.35,
                          ),
                          borderRadius: BorderRadius.circular(2),
                        ),
                      ),
                  ],
                ),
              ],
            ),
            const SizedBox(width: 9),
            Text(
              _formatDuration(),
              style: theme.textTheme.labelSmall?.copyWith(
                color: AppColors.textMuted,
                fontSize: 10.5,
                fontWeight: FontWeight.w600,
              ),
            ),
          ],
        ),
        if (_voiceError != null) ...[
          const SizedBox(height: 4),
          Text(
            _voiceError!,
            style: theme.textTheme.labelSmall?.copyWith(
              color: AppColors.error,
              fontSize: 10,
            ),
          ),
        ],
      ],
    );
  }

  Widget _mediaUnavailable(String label) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
      decoration: BoxDecoration(
        color: AppColors.surface,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: AppColors.border),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(
            Icons.broken_image_outlined,
            size: 16,
            color: AppColors.textMuted,
          ),
          const SizedBox(width: 6),
          Text(
            label,
            style: const TextStyle(
              color: Color(0xFF9D8A91),
              fontSize: 11.5,
            ),
          ),
        ],
      ),
    );
  }
}
