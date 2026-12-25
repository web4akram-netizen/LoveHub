import 'dart:async';

import 'package:flutter/material.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../../profile/screens/user_profile_screen.dart';
import '../utils/chat_repository.dart';
import '../utils/chat_read_store.dart';
import '../widgets/message_bubble.dart';

enum _LockReason { replyGate, dailyLimit }

class ChatRoomScreen extends StatefulWidget {
  const ChatRoomScreen({
    super.key,
    required this.otherUserId,
    required this.otherUserName,
    this.otherUserAvatarUrl = '',
    this.conversationId,
  });

  final String otherUserId;
  final String otherUserName;
  final String otherUserAvatarUrl;
  final String? conversationId;

  @override
  State<ChatRoomScreen> createState() => _ChatRoomScreenState();
}

class _ChatRoomScreenState extends State<ChatRoomScreen> {
  final _repo = ChatRepository();
  final _readStore = ChatReadStore();
  final _inputController = TextEditingController();
  final _scrollController = ScrollController();

  String? _conversationId;
  String? _meId;
  List<ChatMessage> _messages = const [];
  bool _loading = true;
  bool _sending = false;
  bool _refreshing = false;
  String? _loadError;
  String? _sendError;
  _LockReason? _lock;
  bool _lastSenderIsMe = false;
  int _unrepliedStreak = 0;
  String? _lastMarkedMessageId;
  Timer? _poll;

  @override
  void initState() {
    super.initState();
    _meId = Supabase.instance.client.auth.currentUser?.id;
    _conversationId = widget.conversationId;
    _bootstrap();
    // Polling every 5s: schema.sql does not enable realtime for chat tables.
    _poll = Timer.periodic(
      const Duration(seconds: 5),
      (_) => _refresh(silent: true),
    );
  }

  @override
  void dispose() {
    _poll?.cancel();
    _inputController.dispose();
    _scrollController.dispose();
    super.dispose();
  }

  Future<void> _bootstrap() async {
    try {
      var convId = _conversationId;
      convId ??= await _repo.findConversationId(widget.otherUserId);
      if (!mounted) return;
      if (convId == null) {
        setState(() => _loading = false);
        return;
      }
      _conversationId = convId;
      await _refresh();
    } catch (_) {
      if (!mounted) return;
      setState(() {
        _loading = false;
        _loadError = 'Could not load this chat.';
      });
    }
  }

  Future<void> _refresh({bool silent = false}) async {
    final convId = _conversationId;
    if (convId == null || _refreshing) return;
    _refreshing = true;
    if (!silent) {
      setState(() {
        _loading = _messages.isEmpty;
        _loadError = null;
      });
    }
    try {
      final results = await Future.wait<dynamic>([
        _repo.loadMessages(convId),
        _repo.loadConversationState(convId),
      ]);
      if (!mounted) return;

      final messages = results[0] as List<ChatMessage>;
      final state = results[1] as ConversationState?;
      final lastSenderIsMe = state?.lastSenderId == _meId;
      final streak = state?.unrepliedStreak ?? 0;
      final gateLocked =
          lastSenderIsMe && streak >= ChatRepository.replyGateLimit;

      setState(() {
        _messages = messages;
        _loading = false;
        _loadError = null;
        _lastSenderIsMe = lastSenderIsMe;
        _unrepliedStreak = streak;
        if (gateLocked) {
          _lock = _LockReason.replyGate;
        } else if (_lock == _LockReason.replyGate) {
          // Someone replied (or state reset) -> unlock.
          _lock = null;
        }
      });

      _markReadIfNeeded(convId);
      _scrollToBottom();
    } catch (_) {
      if (!mounted) return;
      if (!silent) {
        setState(() {
          _loading = false;
          _loadError = 'Could not load messages.';
        });
      }
    } finally {
      _refreshing = false;
    }
  }

  Future<void> _markReadIfNeeded(String convId) async {
    if (_messages.isEmpty) return;
    final lastId = _messages.last.id;
    if (lastId == _lastMarkedMessageId) return;
    _lastMarkedMessageId = lastId;
    await _readStore.markRead(convId);
  }

  void _scrollToBottom() {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted || !_scrollController.hasClients) return;
      _scrollController.jumpTo(_scrollController.position.maxScrollExtent);
    });
  }

  Future<void> _openProfile() async {
    final blocked = await Navigator.of(context).push<bool>(
      MaterialPageRoute(
        builder: (_) => UserProfileScreen(
          userId: widget.otherUserId,
          initialName: widget.otherUserName,
          initialAvatarUrl: widget.otherUserAvatarUrl,
        ),
      ),
    );
    if (blocked == true && mounted) Navigator.of(context).pop();
  }

  Future<void> _send() async {
    final text = _inputController.text.trim();
    if (text.isEmpty || _sending || _lock != null) return;

    FocusScope.of(context).unfocus();
    setState(() {
      _sending = true;
      _sendError = null;
    });

    try {
      final result = await _repo.sendMessage(
        recipientId: widget.otherUserId,
        body: text,
      );
      if (!mounted) return;

      if (result.ok) {
        _inputController.clear();
        _conversationId = result.conversationId ?? _conversationId;
        setState(() => _lock = null);
        await _refresh(silent: true);
      } else if (result.isReplyGateLocked) {
        setState(() => _lock = _LockReason.replyGate);
      } else if (result.isDailyLimitReached) {
        setState(() => _lock = _LockReason.dailyLimit);
      } else if (result.isBlocked) {
        setState(() => _sendError = 'You cannot message this user.');
      } else if (result.error == 'SELF_MESSAGE') {
        setState(() => _sendError = 'You cannot message yourself.');
      } else if (result.error == 'UNAUTHENTICATED') {
        setState(() => _sendError = 'Session expired. Please log in again.');
      } else {
        setState(() => _sendError = 'Message could not be sent.');
      }
    } catch (_) {
      if (!mounted) return;
      setState(() => _sendError = 'Message could not be sent. Please retry.');
    } finally {
      if (mounted) setState(() => _sending = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final hasAvatar = widget.otherUserAvatarUrl.isNotEmpty;

    return Scaffold(
      appBar: AppBar(
        titleSpacing: 0,
        title: InkWell(
          onTap: _openProfile,
          borderRadius: BorderRadius.circular(999),
          child: Row(
            children: [
              CircleAvatar(
                radius: 18,
                backgroundColor: theme.colorScheme.surface,
                backgroundImage:
                    hasAvatar ? NetworkImage(widget.otherUserAvatarUrl) : null,
                child: hasAvatar
                    ? null
                    : Text(
                        widget.otherUserName.isEmpty
                            ? '?'
                            : widget.otherUserName.characters.first
                                .toUpperCase(),
                        style: theme.textTheme.labelLarge,
                      ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Text(
                  widget.otherUserName,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                ),
              ),
            ],
          ),
        ),
      ),
      body: Column(
        children: [
          Expanded(child: _buildMessages(theme)),
          _buildBottom(theme),
        ],
      ),
    );
  }

  Widget _buildMessages(ThemeData theme) {
    if (_loading) {
      return const Center(child: CircularProgressIndicator());
    }

    if (_loadError != null && _messages.isEmpty) {
      return Center(
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(_loadError!, textAlign: TextAlign.center),
              const SizedBox(height: 16),
              FilledButton(onPressed: _refresh, child: const Text('Retry')),
            ],
          ),
        ),
      );
    }

    if (_messages.isEmpty) {
      return Center(
        child: Padding(
          padding: const EdgeInsets.all(32),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(
                Icons.waving_hand_outlined,
                size: 48,
                color: theme.colorScheme.onSurface.withOpacity(0.4),
              ),
              const SizedBox(height: 16),
              Text(
                'Say hello to ${widget.otherUserName}',
                textAlign: TextAlign.center,
                style: theme.textTheme.titleMedium,
              ),
              const SizedBox(height: 8),
              Text(
                'You can send up to ${ChatRepository.replyGateLimit} messages '
                'before they reply. New chats: 5 per day.',
                textAlign: TextAlign.center,
                style: theme.textTheme.bodySmall?.copyWith(
                  color: theme.colorScheme.onSurface.withOpacity(0.7),
                ),
              ),
            ],
          ),
        ),
      );
    }

    return ListView.builder(
      controller: _scrollController,
      padding: const EdgeInsets.fromLTRB(16, 12, 16, 12),
      itemCount: _messages.length,
      itemBuilder: (context, index) {
        final message = _messages[index];
        return MessageBubble(
          message: message,
          isMine: message.senderId == _meId,
        );
      },
    );
  }

  Widget _buildBottom(ThemeData theme) {
    final lock = _lock;

    if (lock != null) {
      final title = lock == _LockReason.replyGate
          ? 'Waiting for a reply'
          : 'Daily DM limit reached';
      final message = lock == _LockReason.replyGate
          ? 'You reached ${ChatRepository.replyGateLimit} unreplied messages. '
              'You can continue once ${widget.otherUserName} replies.'
          : 'You used all 5 new DMs for today. Try again tomorrow.';

      return SafeArea(
        top: false,
        child: Container(
          margin: const EdgeInsets.all(16),
          padding: const EdgeInsets.all(16),
          decoration: BoxDecoration(
            color: theme.colorScheme.surface,
            borderRadius: BorderRadius.circular(16),
            border: Border.all(
              color: theme.colorScheme.primary.withOpacity(0.4),
            ),
          ),
          child: Row(
            children: [
              Icon(Icons.lock_outline, color: theme.colorScheme.primary),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      title,
                      style: theme.textTheme.titleSmall?.copyWith(
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                    const SizedBox(height: 4),
                    Text(
                      message,
                      style: theme.textTheme.bodySmall?.copyWith(
                        color: theme.colorScheme.onSurface.withOpacity(0.75),
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
      );
    }

    return SafeArea(
      top: false,
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          if (_lastSenderIsMe && _unrepliedStreak > 0)
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 8, 16, 0),
              child: Text(
                'Waiting for reply • $_unrepliedStreak/'
                '${ChatRepository.replyGateLimit} messages sent',
                style: theme.textTheme.labelSmall?.copyWith(
                  color: theme.colorScheme.onSurface.withOpacity(0.65),
                ),
              ),
            ),
          if (_sendError != null)
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 8, 16, 0),
              child: Text(
                _sendError!,
                style: theme.textTheme.bodySmall?.copyWith(
                  color: theme.colorScheme.error,
                ),
              ),
            ),
          Padding(
            padding: const EdgeInsets.all(12),
            child: Row(
              children: [
                Expanded(
                  child: TextField(
                    controller: _inputController,
                    minLines: 1,
                    maxLines: 4,
                    textCapitalization: TextCapitalization.sentences,
                    textInputAction: TextInputAction.send,
                    onSubmitted: (_) => _sending ? null : _send(),
                    decoration: InputDecoration(
                      hintText: 'Message ${widget.otherUserName}',
                    ),
                  ),
                ),
                const SizedBox(width: 8),
                IconButton.filled(
                  onPressed: _sending ? null : _send,
                  tooltip: 'Send',
                  icon: _sending
                      ? const SizedBox(
                          width: 20,
                          height: 20,
                          child: CircularProgressIndicator(strokeWidth: 2),
                        )
                      : const Icon(Icons.send_rounded),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}
