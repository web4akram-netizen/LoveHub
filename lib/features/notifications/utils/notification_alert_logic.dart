import 'notification_repository.dart';

const int maxPersistedNotificationIds = 120;

/// Result of trying to deliver one batch of fresh notification alerts.
class NotificationAlertBatchResult {
  const NotificationAlertBatchResult({
    required this.completed,
    required this.watermark,
    required this.storedIds,
    required this.deliveredItems,
    this.failedItemId,
  });

  final bool completed;
  final DateTime watermark;
  final List<String> storedIds;
  final List<AppNotification> deliveredItems;
  final String? failedItemId;
}

/// Baseline timestamp used on first run so historical unread notifications
/// never alert later as the tray snapshot changes.
DateTime initialNotificationWatermark(Iterable<AppNotification> items) {
  return nextNotificationWatermark(
    watermark: DateTime.fromMillisecondsSinceEpoch(0, isUtc: true),
    processedItems: items,
  );
}

/// Picks unread, unseen notifications strictly newer than [watermark], oldest
/// first. Ties are ordered by id to match the server pagination order.
List<AppNotification> selectFreshNotifications({
  required Iterable<AppNotification> items,
  required Set<String> seenIds,
  required DateTime watermark,
}) {
  final cutoff = watermark.toUtc();
  final fresh = <AppNotification>[];
  final added = <String>{};
  for (final item in items) {
    if (item.isRead || seenIds.contains(item.id)) continue;
    if (!item.createdAt.toUtc().isAfter(cutoff)) continue;
    if (!added.add(item.id)) continue;
    fresh.add(item);
  }
  fresh.sort((a, b) {
    final byTime = a.createdAt.toUtc().compareTo(b.createdAt.toUtc());
    if (byTime != 0) return byTime;
    return a.id.compareTo(b.id);
  });
  return fresh;
}

/// Returns the newest timestamp of [processedItems], never moving backwards
/// from [watermark]. Call this only after the matching alerts and seen IDs
/// have been persisted.
DateTime nextNotificationWatermark({
  required DateTime watermark,
  required Iterable<AppNotification> processedItems,
}) {
  var next = watermark.toUtc();
  for (final item in processedItems) {
    final created = item.createdAt.toUtc();
    if (created.isAfter(next)) next = created;
  }
  return next;
}

/// Merges newly persisted IDs in front of existing ones, removing duplicates
/// and keeping at most [maxIds] entries.
List<String> mergeNotificationIds({
  required Iterable<String> addedIds,
  required Iterable<String> existingIds,
  int maxIds = maxPersistedNotificationIds,
}) {
  final merged = <String>[];
  final seen = <String>{};
  for (final id in addedIds) {
    if (id.isNotEmpty && seen.add(id)) merged.add(id);
  }
  for (final id in existingIds) {
    if (id.isNotEmpty && seen.add(id)) merged.add(id);
  }
  if (merged.length > maxIds) {
    merged.removeRange(maxIds, merged.length);
  }
  return merged;
}

/// Shows each alert, persists its seen ID immediately, and advances the
/// watermark only after every alert and ID write in [fresh] succeeds.
///
/// If an alert or ID write fails, the watermark stays unchanged. Already
/// persisted IDs are skipped on retry, and an alert shown before a failed ID
/// write may be shown again rather than lost.
Future<NotificationAlertBatchResult> deliverNotificationBatch({
  required List<AppNotification> fresh,
  required DateTime watermark,
  required List<String> storedIds,
  required Future<bool> Function(AppNotification item) showAlert,
  required Future<bool> Function(List<String> ids) persistSeenIds,
  required Future<bool> Function(DateTime watermark) persistWatermark,
  int maxStoredIds = maxPersistedNotificationIds,
}) async {
  final currentWatermark = watermark.toUtc();
  final persisted = List<String>.from(storedIds);
  final delivered = <AppNotification>[];

  for (final item in fresh) {
    var alertShown = false;
    try {
      alertShown = await showAlert(item);
    } catch (_) {
      alertShown = false;
    }
    if (!alertShown) {
      return NotificationAlertBatchResult(
        completed: false,
        watermark: currentWatermark,
        storedIds: persisted,
        deliveredItems: delivered,
        failedItemId: item.id,
      );
    }

    final nextIds = mergeNotificationIds(
      addedIds: [item.id],
      existingIds: persisted,
      maxIds: maxStoredIds,
    );
    var idsSaved = false;
    try {
      idsSaved = await persistSeenIds(List<String>.unmodifiable(nextIds));
    } catch (_) {
      idsSaved = false;
    }
    if (!idsSaved) {
      return NotificationAlertBatchResult(
        completed: false,
        watermark: currentWatermark,
        storedIds: persisted,
        deliveredItems: delivered,
        failedItemId: item.id,
      );
    }

    persisted
      ..clear()
      ..addAll(nextIds);
    delivered.add(item);
  }

  final nextWatermark = nextNotificationWatermark(
    watermark: currentWatermark,
    processedItems: delivered,
  );
  if (nextWatermark.isAfter(currentWatermark)) {
    var watermarkSaved = false;
    try {
      watermarkSaved = await persistWatermark(nextWatermark);
    } catch (_) {
      watermarkSaved = false;
    }
    if (!watermarkSaved) {
      return NotificationAlertBatchResult(
        completed: false,
        watermark: currentWatermark,
        storedIds: persisted,
        deliveredItems: delivered,
      );
    }
  }

  return NotificationAlertBatchResult(
    completed: true,
    watermark: nextWatermark,
    storedIds: persisted,
    deliveredItems: delivered,
  );
}
