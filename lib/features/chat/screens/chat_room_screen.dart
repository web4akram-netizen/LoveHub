import 'dart:async';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:image_picker/image_picker.dart';
import 'package:path_provider/path_provider.dart';
import 'package:record/record.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../../../core/theme/app_theme.dart';
import '../../../core/theme/theme_controller.dart';
import '../../../core/widgets/lovehub_widgets.dart';
import '../../connections/utils/connection_repository.dart';
import '../../profile/screens/user_profile_screen.dart';
import '../../profile/utils/profile_repository.dart';
import '../utils/chat_read_store.dart';
import '../utils/chat_repository.dart';
import '../widgets/chat_skeletons.dart';
import '../widgets/message_bubble.dart';

enum _LockReason { replyGate }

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
  final _connectionRepo = ConnectionRepository();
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
  bool _markingRead = false;
  ConnectionStatus _connectionStatus = ConnectionStatus.none;
  bool _connectionBusy = false;
  Timer? _poll;
  String _myName = 'You';
  String _myAvatarUrl = '';
  bool _mediaSending = false;
  final _imagePicker = ImagePicker();
  AudioRecorder? _recorder;
  bool _recording = false;
  bool _recordBusy = false;
  DateTime? _recordStartedAt;
  Timer? _recordTimer;
  Duration _recordElapsed = Duration.zero;
  String? _recordPath;
  static const int _maxRecordSeconds = 120;

  @override
  void initState() {
    super.initState();
    _meId = Supabase.instance.client.auth.currentUser?.id;
    _conversationId = widget.conversationId;
    _bootstrap();
    unawaited(_loadMyProfile());
    // Polling every 5s: schema.sql does not enable realtime for chat tables.
    _poll = Timer.periodic(
      const Duration(seconds: 5),
      (_) => _refresh(silent: true),
    );
  }

  @override
  void dispose() {
    _poll?.cancel();
    _recordTimer?.cancel();
    final recorder = _recorder;
    _recorder = null;
    if (recorder != null) {
      unawaited(recorder.cancel());
      unawaited(recorder.dispose());
    }
    _inputController.dispose();
    _scrollController.dispose();
    super.dispose();
  }

  Future<void> _loadMyProfile() async {
    try {
      final profile = await ProfileRepository().loadMyProfile();
      if (!mounted) return;
      setState(() {
        _myName = profile.displayName;
        _myAvatarUrl = profile.avatarUrl;
      });
    } catch (_) {
      // Avatar/name fall back to generic sender label.
    }
  }

  Future<ConnectionStatus> _safeLoadConnectionStatus() async {
    try {
      return await _connectionRepo.loadStatus(widget.otherUserId);
    } catch (_) {
      return ConnectionStatus.none;
    }
  }

  Future<void> _bootstrap() async {
    try {
      final status = await _safeLoadConnectionStatus();
      if (!mounted) return;
      setState(() => _connectionStatus = status);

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
    if (convId == null) {
      final status = await _safeLoadConnectionStatus();
      if (!mounted) return;
      setState(() => _connectionStatus = status);
      return;
    }
    if (_refreshing) return;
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
        _safeLoadConnectionStatus(),
      ]);
      if (!mounted) return;

      final messages = results[0] as List<ChatMessage>;
      final state = results[1] as ConversationState?;
      final connectionStatus = results[2] as ConnectionStatus;
      final connected = connectionStatus == ConnectionStatus.accepted;
      final lastSenderIsMe = state?.lastSenderId == _meId;
      final streak = state?.unrepliedStreak ?? 0;
      final gateLocked = !connected &&
          lastSenderIsMe &&
          streak >= ChatRepository.replyGateLimit;

      setState(() {
        _messages = messages;
        _loading = false;
        _loadError = null;
        _connectionStatus = connectionStatus;
        _lastSenderIsMe = lastSenderIsMe;
        _unrepliedStreak = streak;
        if (gateLocked) {
          _lock = _LockReason.replyGate;
        } else if (_lock == _LockReason.replyGate) {
          // Someone replied, connection accepted, or state reset -> unlock.
          _lock = null;
        }
      });

      _scrollToBottom();
      if (_meId != null) {
        unawaited(_markIncomingRead(convId, messages));
      }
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

  Future<void> _markIncomingRead(
    String convId,
    List<ChatMessage> messages,
  ) async {
    if (_markingRead) return;
    final hasIncomingUnread = messages.any(
      (message) => message.senderId != _meId && message.readAt == null,
    );
    if (!hasIncomingUnread) return;
    _markingRead = true;
    try {
      final readAt = DateTime.now();
      await _readStore.markRead(convId);
      final updated = await _repo.markConversationRead(convId);
      if (!mounted || updated <= 0) return;
      setState(() {
        _messages = [
          for (final message in _messages)
            if (message.senderId != _meId && message.readAt == null)
              message.copyWith(readAt: readAt)
            else
              message,
        ];
      });
    } catch (_) {
      // Best-effort: the next poll retries marking incoming messages read.
    } finally {
      _markingRead = false;
    }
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
    if (!mounted) return;
    if (blocked == true) {
      Navigator.of(context).pop();
    } else {
      await _refresh(silent: true);
    }
  }

  void _showSnack(String message) {
    if (!mounted) return;
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(SnackBar(content: Text(message)));
  }

  Future<void> _applyActionStatus(ConnectionActionResult result) async {
    final status = await _connectionRepo.resolveStatusAfterAction(
      widget.otherUserId,
      result,
    );
    if (!mounted) return;
    setState(() => _connectionStatus = status);
  }

  Future<void> _connectFromChat() async {
    if (_connectionBusy) return;
    setState(() => _connectionBusy = true);
    try {
      final result = await _connectionRepo.sendRequest(widget.otherUserId);
      if (!mounted) return;
      if (result.ok) {
        await _applyActionStatus(result);
        if (!mounted) return;
        final status = _connectionStatus;
        if (status == ConnectionStatus.accepted) {
          _showSnack('You are already connected with ${widget.otherUserName}.');
        } else if (status == ConnectionStatus.pendingReceived) {
          _showSnack('${widget.otherUserName} sent you a connection request.');
        } else {
          _showSnack('Connection request sent to ${widget.otherUserName}.');
        }
        await _refresh(silent: true);
      } else {
        _showSnack(connectionErrorMessage(result));
      }
    } catch (_) {
      if (mounted) {
        _showSnack('Could not send connection request. Please retry.');
      }
    } finally {
      if (mounted) setState(() => _connectionBusy = false);
    }
  }

  Future<void> _respondConnection(bool accept) async {
    if (_connectionBusy) return;
    setState(() => _connectionBusy = true);
    try {
      final result = await _connectionRepo.respond(
        senderId: widget.otherUserId,
        accept: accept,
      );
      if (!mounted) return;
      if (result.ok) {
        await _applyActionStatus(result);
        if (!mounted) return;
        _showSnack(
          accept
              ? 'Connected with ${widget.otherUserName}.'
              : 'Request from ${widget.otherUserName} declined.',
        );
        await _refresh(silent: true);
      } else {
        _showSnack(connectionErrorMessage(result));
      }
    } catch (_) {
      if (mounted) _showSnack('Could not update request. Please retry.');
    } finally {
      if (mounted) setState(() => _connectionBusy = false);
    }
  }

  Future<void> _disconnectConnection() async {
    if (_connectionBusy) return;
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text('Disconnect from ${widget.otherUserName}?'),
        content: const Text(
          'Your connection will end and the 5-message reply limit will apply '
          'again. You can send a new connection request later.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: const Text('Cancel'),
          ),
          FilledButton(
            style: FilledButton.styleFrom(
              backgroundColor: Theme.of(ctx).colorScheme.error,
              foregroundColor: Theme.of(ctx).colorScheme.onError,
            ),
            onPressed: () => Navigator.pop(ctx, true),
            child: const Text('Disconnect'),
          ),
        ],
      ),
    );
    if (confirmed != true || !mounted || _connectionBusy) return;
    setState(() => _connectionBusy = true);
    try {
      final result = await _connectionRepo.disconnect(widget.otherUserId);
      if (!mounted) return;
      if (result.ok) {
        final nextStatus = await _connectionRepo.resolveStatusAfterAction(
          widget.otherUserId,
          result,
        );
        if (!mounted) return;
        setState(() {
          _connectionStatus = nextStatus == ConnectionStatus.none
              ? ConnectionStatus.disconnected
              : nextStatus;
          _lock = null;
        });
        await _refresh(silent: true);
        if (!mounted) return;
        _showSnack(
          'Disconnected from ${widget.otherUserName}. 5-message reply limit applies again.',
        );
      } else {
        _showSnack(connectionErrorMessage(result));
      }
    } catch (_) {
      if (mounted) _showSnack('Could not disconnect. Please retry.');
    } finally {
      if (mounted) setState(() => _connectionBusy = false);
    }
  }

  void _openConnectionSheet() {
    showModalBottomSheet<void>(
      context: context,
      showDragHandle: true,
      backgroundColor: AppColors.surface,
      builder: (sheetContext) {
        return StatefulBuilder(
          builder: (context, setSheetState) {
            final status = _connectionStatus;
            final busy = _connectionBusy;
            Future<void> run(Future<void> Function() action) async {
              await action();
              if (!sheetContext.mounted) return;
              setSheetState(() {});
              if (_connectionStatus == ConnectionStatus.accepted ||
                  status != _connectionStatus) {
                if (sheetContext.mounted) Navigator.of(sheetContext).pop();
              }
            }

            final theme = Theme.of(context);
            return SafeArea(
              top: false,
              child: Padding(
                padding: const EdgeInsets.fromLTRB(20, 4, 20, 22),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Row(
                      children: [
                        AvatarCircle(
                          name: widget.otherUserName,
                          imageUrl: widget.otherUserAvatarUrl,
                          radius: 22,
                          showRing: false,
                        ),
                        const SizedBox(width: 12),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                widget.otherUserName,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: theme.textTheme.titleMedium?.copyWith(
                                  fontWeight: FontWeight.w800,
                                ),
                              ),
                              const SizedBox(height: 2),
                              Text(
                                _connectionStatusText(status),
                                style: theme.textTheme.bodySmall?.copyWith(
                                  color: _connectionStatusColor(status),
                                  fontWeight: FontWeight.w600,
                                ),
                              ),
                            ],
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 16),
                    if (status == ConnectionStatus.accepted) ...[
                      Container(
                        padding: const EdgeInsets.all(13),
                        decoration: BoxDecoration(
                          color: AppColors.success.withOpacity(0.09),
                          borderRadius: BorderRadius.circular(14),
                          border: Border.all(
                            color: AppColors.success.withOpacity(0.35),
                          ),
                        ),
                        child: Row(
                          children: [
                            Icon(
                              Icons.favorite_rounded,
                              size: 18,
                              color: AppColors.success,
                            ),
                            const SizedBox(width: 9),
                            Expanded(
                              child: Text(
                                'You are connected. You can message freely.',
                                style: theme.textTheme.bodySmall?.copyWith(
                                  color: AppColors.textSecondary,
                                  fontSize: 12.5,
                                ),
                              ),
                            ),
                          ],
                        ),
                      ),
                      const SizedBox(height: 12),
                      OutlinedButton.icon(
                        onPressed: busy
                            ? null
                            : () => unawaited(
                                  _disconnectConnection().then((_) {
                                    if (sheetContext.mounted) {
                                      setSheetState(() {});
                                    }
                                  }),
                                ),
                        style: OutlinedButton.styleFrom(
                          foregroundColor: AppColors.error,
                          side: BorderSide(
                            color: AppColors.error.withOpacity(0.5),
                          ),
                          minimumSize: const Size.fromHeight(46),
                        ),
                        icon: const Icon(Icons.link_off_rounded, size: 18),
                        label: const Text('Disconnect'),
                      ),
                    ] else if (status == ConnectionStatus.pendingSent) ...[
                      Container(
                        padding: const EdgeInsets.all(13),
                        decoration: BoxDecoration(
                          color: AppColors.warning.withOpacity(0.09),
                          borderRadius: BorderRadius.circular(14),
                          border: Border.all(
                            color: AppColors.warning.withOpacity(0.35),
                          ),
                        ),
                        child: Row(
                          children: [
                            Icon(
                              Icons.schedule_rounded,
                              size: 18,
                              color: AppColors.warning,
                            ),
                            const SizedBox(width: 9),
                            Expanded(
                              child: Text(
                                'Connection request sent. Waiting for '
                                '${widget.otherUserName} to accept.',
                                style: theme.textTheme.bodySmall?.copyWith(
                                  color: AppColors.textSecondary,
                                  fontSize: 12.5,
                                ),
                              ),
                            ),
                          ],
                        ),
                      ),
                    ] else if (status == ConnectionStatus.pendingReceived) ...[
                      Text(
                        '${widget.otherUserName} wants to connect with you.',
                        style: theme.textTheme.bodySmall?.copyWith(
                          color: AppColors.textSecondary,
                        ),
                      ),
                      const SizedBox(height: 12),
                      Row(
                        children: [
                          Expanded(
                            child: GradientButton(
                              label: 'Accept',
                              icon: Icons.check_rounded,
                              loading: busy,
                              onPressed: busy
                                  ? null
                                  : () => unawaited(
                                        run(() => _respondConnection(true)),
                                      ),
                            ),
                          ),
                          const SizedBox(width: 10),
                          Expanded(
                            child: OutlinedButton(
                              onPressed: busy
                                  ? null
                                  : () => unawaited(
                                        run(() => _respondConnection(false)),
                                      ),
                              style: OutlinedButton.styleFrom(
                                minimumSize: const Size.fromHeight(48),
                              ),
                              child: const Text('Decline'),
                            ),
                          ),
                        ],
                      ),
                    ] else ...[
                      Text(
                        'Connect with ${widget.otherUserName} to remove the '
                        'reply limit and keep messaging freely.',
                        style: theme.textTheme.bodySmall?.copyWith(
                          color: AppColors.textSecondary,
                        ),
                      ),
                      const SizedBox(height: 12),
                      GradientButton(
                        label: 'Connect',
                        icon: Icons.person_add_rounded,
                        loading: busy,
                        onPressed: busy
                            ? null
                            : () => unawaited(run(_connectFromChat)),
                      ),
                    ],
                  ],
                ),
              ),
            );
          },
        );
      },
    );
  }

  String _connectionStatusText(ConnectionStatus status) {
    switch (status) {
      case ConnectionStatus.accepted:
        return 'Connected friend';
      case ConnectionStatus.pendingSent:
        return 'Request pending';
      case ConnectionStatus.pendingReceived:
        return 'Wants to connect';
      case ConnectionStatus.none:
      case ConnectionStatus.declined:
      case ConnectionStatus.disconnected:
        return 'Not connected yet';
    }
  }

  Color _connectionStatusColor(ConnectionStatus status) {
    switch (status) {
      case ConnectionStatus.accepted:
        return AppColors.success;
      case ConnectionStatus.pendingSent:
        return AppColors.warning;
      case ConnectionStatus.pendingReceived:
        return AppColors.accent;
      case ConnectionStatus.none:
      case ConnectionStatus.declined:
      case ConnectionStatus.disconnected:
        return AppColors.textMuted;
    }
  }

  bool get _canSendNow =>
      !_sending &&
      !_mediaSending &&
      (_lock == null || _connectionStatus == ConnectionStatus.accepted);

  Future<void> _handleSendResult(SendMessageResult result) async {
    if (!mounted) return;
    if (result.ok) {
      _conversationId = result.conversationId ?? _conversationId;
      setState(() {
        _lock = null;
        _sendError = null;
      });
      await _refresh(silent: true);
    } else if (result.isReplyGateLocked) {
      setState(() => _lock = _LockReason.replyGate);
      await _refresh(silent: true);
    } else if (result.isBlocked) {
      setState(() => _sendError = 'You cannot message this user.');
    } else if (result.error == 'SELF_MESSAGE') {
      setState(() => _sendError = 'You cannot message yourself.');
    } else if (result.error == 'UNAUTHENTICATED') {
      setState(() => _sendError = 'Session expired. Please log in again.');
    } else if (result.error == 'ACCOUNT_SUSPENDED') {
      setState(() => _sendError = 'This account cannot send messages right now.');
    } else {
      setState(() => _sendError = 'Message could not be sent.');
    }
  }

  Future<void> _send() async {
    final text = _inputController.text.trim();
    if (text.isEmpty || !_canSendNow) return;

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
      if (result.ok) _inputController.clear();
      await _handleSendResult(result);
    } catch (_) {
      if (!mounted) return;
      setState(() => _sendError = 'Message could not be sent. Please retry.');
    } finally {
      if (mounted) setState(() => _sending = false);
    }
  }

  Future<void> _pickAndSendImage() async {
    if (!_canSendNow) return;
    FocusScope.of(context).unfocus();
    XFile? file;
    try {
      file = await _imagePicker.pickImage(
        source: ImageSource.gallery,
        maxWidth: 1440,
        maxHeight: 1440,
        imageQuality: 84,
      );
    } catch (_) {
      _showSnack('Could not open photo picker.');
      return;
    }
    if (file == null || !mounted) return;
    await _sendImageFile(file);
  }

  Future<void> _sendImageFile(XFile file) async {
    if (!mounted) return;
    setState(() {
      _mediaSending = true;
      _sendError = null;
    });
    try {
      final bytes = await file.readAsBytes();
      final ext = file.name.contains('.')
          ? file.name.split('.').last.toLowerCase()
          : 'jpg';
      final url = await _repo.uploadChatMedia(
        bytes: bytes,
        extension: ext,
        isVoice: false,
      );
      final result = await _repo.sendMediaMessage(
        recipientId: widget.otherUserId,
        body: '',
        messageType: 'image',
        mediaUrl: url,
      );
      if (!mounted) return;
      await _handleSendResult(result);
    } catch (_) {
      if (!mounted) return;
      setState(() => _sendError = 'Photo could not be sent. Please retry.');
    } finally {
      if (mounted) setState(() => _mediaSending = false);
    }
  }

  Future<void> _toggleRecording() async {
    if (_recordBusy || _sending || _mediaSending) return;
    if (_recording) {
      await _stopRecordingAndSend();
      return;
    }
    if (!_canSendNow) return;
    FocusScope.of(context).unfocus();
    setState(() {
      _recordBusy = true;
      _sendError = null;
    });
    try {
      final recorder = _recorder ??= AudioRecorder();
      final hasPermission = await recorder.hasPermission();
      if (!hasPermission) {
        if (mounted) _showSnack('Microphone permission is needed for voice messages.');
        return;
      }
      final dir = await getTemporaryDirectory();
      final path =
          '${dir.path}/lovehub_voice_${DateTime.now().millisecondsSinceEpoch}.m4a';
      await recorder.start(
        const RecordConfig(
          encoder: AudioEncoder.aacLc,
          bitRate: 64000,
          sampleRate: 44100,
          numChannels: 1,
        ),
        path: path,
      );
      if (!mounted) return;
      setState(() {
        _recording = true;
        _recordPath = path;
        _recordStartedAt = DateTime.now();
        _recordElapsed = Duration.zero;
      });
      _recordTimer?.cancel();
      _recordTimer = Timer.periodic(const Duration(milliseconds: 250), (_) {
        if (!mounted || !_recording) return;
        final elapsed = DateTime.now().difference(
          _recordStartedAt ?? DateTime.now(),
        );
        setState(() => _recordElapsed = elapsed);
        if (elapsed.inSeconds >= _maxRecordSeconds) {
          unawaited(_stopRecordingAndSend());
        }
      });
    } catch (_) {
      if (mounted) _showSnack('Could not start recording. Please retry.');
    } finally {
      if (mounted) setState(() => _recordBusy = false);
    }
  }

  Future<void> _cancelRecording() async {
    _recordTimer?.cancel();
    final recorder = _recorder;
    final path = _recordPath;
    if (mounted) {
      setState(() {
        _recording = false;
        _recordPath = null;
        _recordElapsed = Duration.zero;
        _recordStartedAt = null;
      });
    }
    try {
      if (recorder != null) await recorder.cancel();
      if (path != null) {
        final file = File(path);
        if (await file.exists()) await file.delete();
      }
    } catch (_) {
      // Recording cleanup is best-effort.
    }
  }

  Future<void> _stopRecordingAndSend() async {
    if (!_recording || _recordBusy) return;
    _recordTimer?.cancel();
    final recorder = _recorder;
    final path = _recordPath;
    final elapsed = _recordElapsed;
    final elapsedMs = elapsed.inMilliseconds < 700
        ? 700
        : elapsed.inMilliseconds;
    if (mounted) {
      setState(() {
        _recording = false;
        _recordBusy = true;
        _recordPath = null;
        _recordStartedAt = null;
      });
    }
    try {
      final stoppedPath = recorder == null ? null : await recorder.stop();
      final filePath = stoppedPath ?? path;
      if (filePath == null) {
        if (mounted) _showSnack('Recording was too short. Please retry.');
        return;
      }
      final file = File(filePath);
      if (!await file.exists()) {
        if (mounted) _showSnack('Recording was too short. Please retry.');
        return;
      }
      final bytes = await file.readAsBytes();
      if (!mounted) return;
      setState(() => _mediaSending = true);
      final url = await _repo.uploadChatMedia(
        bytes: bytes,
        extension: 'm4a',
        isVoice: true,
      );
      final result = await _repo.sendMediaMessage(
        recipientId: widget.otherUserId,
        body: '',
        messageType: 'voice',
        mediaUrl: url,
        mediaDurationMs: elapsedMs,
      );
      if (!mounted) return;
      await _handleSendResult(result);
      try {
        await file.delete();
      } catch (_) {
        // Temporary file cleanup is best-effort.
      }
    } catch (_) {
      if (!mounted) return;
      setState(() => _sendError = 'Voice message could not be sent. Please retry.');
    } finally {
      if (mounted) {
        setState(() {
          _recordBusy = false;
          _mediaSending = false;
          _recordElapsed = Duration.zero;
          _recordStartedAt = null;
        });
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final chatBackground = ThemeController.instance.theme.chatBackground;

    return Scaffold(
      backgroundColor: AppColors.background,
      body: LoveHubBackground(
        child: Stack(
          fit: StackFit.expand,
          children: [
            Positioned.fill(
              child: IgnorePointer(
                child: DecoratedBox(
                  decoration: BoxDecoration(
                    image: DecorationImage(
                      image: AssetImage(chatBackground),
                      fit: BoxFit.cover,
                      colorFilter: ColorFilter.mode(
                        AppColors.background.withOpacity(0.38),
                        BlendMode.srcOver,
                      ),
                    ),
                  ),
                ),
              ),
            ),
            SafeArea(
              bottom: false,
              child: Column(
                children: [
                  _buildHeader(theme),
                  Expanded(child: _buildMessages(theme)),
                  _buildBottom(theme),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildHeader(ThemeData theme) {
    return Container(
      padding: const EdgeInsets.fromLTRB(4, 8, 12, 9),
      decoration: BoxDecoration(
        color: AppColors.background.withOpacity(0.35),
        border: Border(
          bottom: BorderSide(color: AppColors.borderSoft.withOpacity(0.9)),
        ),
      ),
      child: Row(
        children: [
          HeaderIconButton(
            icon: Icons.arrow_back_ios_new_rounded,
            onTap: () => Navigator.of(context).maybePop(),
            tooltip: 'Back',
          ),
          const SizedBox(width: 2),
          Expanded(
            child: InkWell(
              onTap: _openProfile,
              borderRadius: BorderRadius.circular(16),
              child: Padding(
                padding: const EdgeInsets.symmetric(
                  horizontal: 6,
                  vertical: 3,
                ),
                child: Row(
                  children: [
                    AvatarCircle(
                      name: widget.otherUserName,
                      imageUrl: widget.otherUserAvatarUrl,
                      radius: 20,
                      showRing: false,
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            widget.otherUserName,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: theme.textTheme.titleSmall?.copyWith(
                              fontSize: 15.5,
                              fontWeight: FontWeight.w700,
                              letterSpacing: -0.1,
                            ),
                          ),
                          const SizedBox(height: 1),
                          Text(
                            'Tap to view profile',
                            style: theme.textTheme.labelSmall?.copyWith(
                              color: AppColors.textMuted,
                              fontSize: 10.5,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
          const SizedBox(width: 6),
          _ConnectionCornerButton(
            status: _connectionStatus,
            busy: _connectionBusy,
            onTap: _openConnectionSheet,
          ),
        ],
      ),
    );
  }

  Widget _buildMessages(ThemeData theme) {
    if (_loading) {
      return const ChatMessagesSkeleton();
    }

    if (_loadError != null && _messages.isEmpty) {
      return Center(
        child: EmptyState(
          icon: Icons.cloud_off_rounded,
          title: 'Could not load chat',
          message: _loadError!,
          actionLabel: 'Retry',
          onAction: _refresh,
        ),
      );
    }

    if (_messages.isEmpty) {
      return Center(
        child: SingleChildScrollView(
          padding: const EdgeInsets.all(28),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Container(
                width: 84,
                height: 84,
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  gradient: AppGradients.cardElevated,
                  border: Border.all(
                    color: AppColors.primary.withOpacity(0.3),
                  ),
                  boxShadow: [
                    BoxShadow(
                      color: AppColors.primary.withOpacity(0.16),
                      blurRadius: 26,
                      spreadRadius: -4,
                    ),
                  ],
                ),
                child:       Icon(
                  Icons.waving_hand_rounded,
                  size: 36,
                  color: AppColors.accent,
                ),
              ),
              const SizedBox(height: 18),
              Text(
                'Say hello to ${widget.otherUserName}',
                textAlign: TextAlign.center,
                style: theme.textTheme.titleMedium?.copyWith(
                  fontWeight: FontWeight.w700,
                ),
              ),
              const SizedBox(height: 8),
              Text(
                _connectionStatus == ConnectionStatus.accepted
                    ? 'You are connected. Start the conversation whenever you like.'
                    : 'You can send up to ${ChatRepository.replyGateLimit} messages '
                        'before they reply. Once they reply, you can send '
                        '${ChatRepository.replyGateLimit} more.',
                textAlign: TextAlign.center,
                style: theme.textTheme.bodySmall?.copyWith(
                  color: AppColors.textSecondary.withOpacity(0.8),
                  fontSize: 12.5,
                  height: 1.45,
                ),
              ),
            ],
          ),
        ),
      );
    }

    return ListView.builder(
      controller: _scrollController,
      padding: const EdgeInsets.fromLTRB(16, 14, 16, 12),
      itemCount: _messages.length,
      itemBuilder: (context, index) {
        final message = _messages[index];
        final isMine = message.senderId == _meId;
        return MessageBubble(
          key: ValueKey(message.id),
          message: message,
          isMine: isMine,
          senderName: isMine ? _myName : widget.otherUserName,
          senderAvatarUrl:
              isMine ? _myAvatarUrl : widget.otherUserAvatarUrl,
        );
      },
    );
  }

  Widget _buildBottom(ThemeData theme) {
    final lock = _connectionStatus == ConnectionStatus.accepted ? null : _lock;

    if (lock != null) {
      const limit = ChatRepository.replyGateLimit;
      final message = 'You reached $limit unreplied messages. '
          'You can continue once ${widget.otherUserName} replies.';

      return SafeArea(
        top: false,
        child: Container(
          margin: const EdgeInsets.fromLTRB(16, 10, 16, 14),
          padding: const EdgeInsets.all(15),
          decoration: BoxDecoration(
            gradient: AppGradients.cardElevated,
            borderRadius: BorderRadius.circular(20),
            border: Border.all(
              color: AppColors.primary.withOpacity(0.38),
            ),
            boxShadow: [
              BoxShadow(
                color: AppColors.primary.withOpacity(0.16),
                blurRadius: 22,
                offset: const Offset(0, 8),
                spreadRadius: -4,
              ),
            ],
          ),
          child: Row(
            children: [
              Container(
                width: 44,
                height: 44,
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  color: AppColors.primary.withOpacity(0.14),
                  border: Border.all(
                    color: AppColors.primary.withOpacity(0.35),
                  ),
                ),
                child:       Icon(
                  Icons.lock_rounded,
                  size: 21,
                  color: AppColors.primaryLight,
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                              Icon(
                          Icons.hourglass_bottom_rounded,
                          size: 15,
                          color: AppColors.warning,
                        ),
                        const SizedBox(width: 5),
                        Expanded(
                          child: Text(
                            'Waiting for reply • $limit/$limit sent',
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: theme.textTheme.titleSmall?.copyWith(
                              fontWeight: FontWeight.w700,
                              fontSize: 13.5,
                              color: AppColors.warning,
                            ),
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 5),
                    Text(
                      message,
                      style: theme.textTheme.bodySmall?.copyWith(
                        color: AppColors.textSecondary.withOpacity(0.85),
                        fontSize: 12,
                        height: 1.4,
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
          if (_connectionStatus != ConnectionStatus.accepted &&
              _lastSenderIsMe &&
              _unrepliedStreak > 0)
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 8, 16, 0),
              child: Container(
                padding: const EdgeInsets.symmetric(
                  horizontal: 12,
                  vertical: 6,
                ),
                decoration: BoxDecoration(
                  color: AppColors.warning.withOpacity(0.10),
                  borderRadius: BorderRadius.circular(AppRadius.pill),
                  border: Border.all(
                    color: AppColors.warning.withOpacity(0.25),
                  ),
                ),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                          Icon(
                      Icons.hourglass_bottom_rounded,
                      size: 13,
                      color: AppColors.warning,
                    ),
                    const SizedBox(width: 5),
                    Flexible(
                      child: Text(
                        'Waiting for reply • $_unrepliedStreak/'
                        '${ChatRepository.replyGateLimit} sent',
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: theme.textTheme.labelSmall?.copyWith(
                          color: AppColors.warning,
                          fontWeight: FontWeight.w600,
                          fontSize: 11,
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ),
          if (_sendError != null)
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 8, 16, 0),
              child: Text(
                _sendError!,
                textAlign: TextAlign.center,
                style: theme.textTheme.bodySmall?.copyWith(
                  color: AppColors.error,
                  fontWeight: FontWeight.w500,
                ),
              ),
            ),
          if (_recording)
            _buildRecordingBar(theme)
          else
            Padding(
              padding: const EdgeInsets.fromLTRB(10, 8, 10, 10),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.end,
                children: [
                  _InputIconButton(
                    tooltip: 'Send photo',
                    icon: ThemeController.instance.theme.icons.image,
                    busy: _mediaSending,
                    onTap: _canSendNow ? _pickAndSendImage : null,
                  ),
                  const SizedBox(width: 6),
                  Expanded(
                    child: Container(
                      decoration: BoxDecoration(
                        color: AppColors.surfaceHigh.withOpacity(0.92),
                        borderRadius: BorderRadius.circular(24),
                        border: Border.all(color: AppColors.border),
                      ),
                      child: TextField(
                        controller: _inputController,
                        minLines: 1,
                        maxLines: 4,
                        textCapitalization: TextCapitalization.sentences,
                        textInputAction: TextInputAction.send,
                        onSubmitted: (_) => _sending ? null : _send(),
                        style: theme.textTheme.bodyMedium?.copyWith(
                          fontSize: 14,
                        ),
                        decoration: InputDecoration(
                          hintText: 'Message ${widget.otherUserName}',
                          hintStyle: theme.textTheme.bodyMedium?.copyWith(
                            color: AppColors.textMuted.withOpacity(0.85),
                            fontSize: 13.5,
                          ),
                          filled: false,
                          border: InputBorder.none,
                          enabledBorder: InputBorder.none,
                          focusedBorder: InputBorder.none,
                          contentPadding: const EdgeInsets.symmetric(
                            horizontal: 14,
                            vertical: 12,
                          ),
                        ),
                      ),
                    ),
                  ),
                  const SizedBox(width: 6),
                  _InputIconButton(
                    tooltip: 'Record voice message',
                    icon: ThemeController.instance.theme.icons.mic,
                    busy: _recordBusy,
                    onTap: _canSendNow || _recording ? _toggleRecording : null,
                  ),
                  const SizedBox(width: 6),
                  GestureDetector(
                    onTap: _sending ? null : _send,
                    child: Container(
                      width: 44,
                      height: 44,
                      decoration: BoxDecoration(
                        gradient: AppGradients.primaryButton,
                        shape: BoxShape.circle,
                        boxShadow: [
                          BoxShadow(
                            color: AppColors.primary.withOpacity(0.4),
                            blurRadius: 16,
                            offset: const Offset(0, 6),
                            spreadRadius: -3,
                          ),
                        ],
                      ),
                      child: Center(
                        child: _sending
                            ? const SizedBox(
                                width: 20,
                                height: 20,
                                child: CircularProgressIndicator(
                                  strokeWidth: 2.2,
                                  valueColor: AlwaysStoppedAnimation<Color>(
                                    Colors.white,
                                  ),
                                ),
                              )
                            : Icon(
                                ThemeController.instance.theme.icons.send,
                                size: 20,
                                color: Colors.white,
                              ),
                      ),
                    ),
                  ),
                ],
              ),
            ),
        ],
      ),
    );
  }

  Widget _buildRecordingBar(ThemeData theme) {
    final seconds = _recordElapsed.inSeconds;
    final minutesText = '${seconds ~/ 60}:'
        '${(seconds % 60).toString().padLeft(2, '0')}';
    return Padding(
      padding: const EdgeInsets.fromLTRB(12, 8, 12, 12),
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 9),
        decoration: BoxDecoration(
          color: AppColors.surfaceHigh.withOpacity(0.95),
          borderRadius: BorderRadius.circular(22),
          border: Border.all(color: AppColors.error.withOpacity(0.45)),
        ),
        child: Row(
          children: [
            Container(
              width: 10,
              height: 10,
              decoration: BoxDecoration(
                color: AppColors.error,
                shape: BoxShape.circle,
              ),
            ),
            const SizedBox(width: 8),
            Expanded(
              child: Text(
                'Recording $minutesText',
                style: theme.textTheme.labelMedium?.copyWith(
                  color: AppColors.textPrimary,
                  fontWeight: FontWeight.w700,
                ),
              ),
            ),
            TextButton(
              onPressed: _recordBusy ? null : _cancelRecording,
              style: TextButton.styleFrom(
                foregroundColor: AppColors.textMuted,
                padding: const EdgeInsets.symmetric(horizontal: 10),
              ),
              child: const Text('Cancel'),
            ),
            const SizedBox(width: 4),
            GestureDetector(
              onTap: _recordBusy ? null : _stopRecordingAndSend,
              child: Container(
                width: 40,
                height: 40,
                decoration: BoxDecoration(
                  gradient: AppGradients.primaryButton,
                  shape: BoxShape.circle,
                ),
                child: _recordBusy
                    ? const Padding(
                        padding: EdgeInsets.all(11),
                        child: CircularProgressIndicator(
                          strokeWidth: 2,
                          color: Colors.white,
                        ),
                      )
                    : const Icon(
                        Icons.stop_rounded,
                        color: Colors.white,
                        size: 21,
                      ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _InputIconButton extends StatelessWidget {
  const _InputIconButton({
    required this.icon,
    required this.onTap,
    required this.tooltip,
    this.busy = false,
  });

  final IconData icon;
  final VoidCallback? onTap;
  final String tooltip;
  final bool busy;

  @override
  Widget build(BuildContext context) {
    final enabled = onTap != null && !busy;
    final color = enabled ? AppColors.primaryLight : AppColors.textMuted;
    return Tooltip(
      message: tooltip,
      child: GestureDetector(
        onTap: enabled ? onTap : null,
        child: Container(
          width: 42,
          height: 42,
          decoration: BoxDecoration(
            color: AppColors.surfaceHigh.withOpacity(0.92),
            shape: BoxShape.circle,
            border: Border.all(color: AppColors.border),
          ),
          alignment: Alignment.center,
          child: busy
              ? const SizedBox(
                  width: 17,
                  height: 17,
                  child: CircularProgressIndicator(strokeWidth: 2),
                )
              : Icon(icon, size: 19, color: color),
        ),
      ),
    );
  }
}

class _ConnectionCornerButton extends StatelessWidget {
  const _ConnectionCornerButton({
    required this.status,
    required this.busy,
    required this.onTap,
  });

  final ConnectionStatus status;
  final bool busy;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final isFriend = status == ConnectionStatus.accepted;
    final color = isFriend
        ? AppColors.success
        : status == ConnectionStatus.pendingReceived
            ? AppColors.accent
            : status == ConnectionStatus.pendingSent
                ? AppColors.warning
                : AppColors.primaryLight;
    final label = isFriend
        ? 'Friend'
        : status == ConnectionStatus.pendingSent
            ? 'Pending'
            : status == ConnectionStatus.pendingReceived
                ? 'Respond'
                : 'Connect';
    final icon = isFriend
        ? Icons.favorite_rounded
        : status == ConnectionStatus.pendingSent
            ? Icons.schedule_rounded
            : status == ConnectionStatus.pendingReceived
                ? Icons.person_add_alt_1_rounded
                : Icons.person_add_rounded;
    return Tooltip(
      message: isFriend ? 'Connected friend' : 'Connection status',
      child: GestureDetector(
        onTap: busy ? null : onTap,
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 6),
          decoration: BoxDecoration(
            color: isFriend
                ? color.withOpacity(0.14)
                : AppColors.surfaceHigh.withOpacity(0.88),
            borderRadius: BorderRadius.circular(AppRadius.pill),
            border: Border.all(
              color: color.withOpacity(isFriend ? 0.55 : 0.45),
              width: isFriend ? 1.3 : 1,
            ),
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              if (busy)
                SizedBox(
                  width: 12,
                  height: 12,
                  child: CircularProgressIndicator(
                    strokeWidth: 1.8,
                    color: color,
                  ),
                )
              else
                Icon(icon, size: 13, color: color),
              if (label.isNotEmpty) ...[
                const SizedBox(width: 4),
                Text(
                  label,
                  style: TextStyle(
                    color: color,
                    fontSize: 10.5,
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }
}
