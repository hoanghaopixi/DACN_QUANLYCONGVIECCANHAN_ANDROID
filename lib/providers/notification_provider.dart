import 'dart:async';
import 'package:flutter/foundation.dart';
import '../core/utils/api_error_parser.dart';
import '../data/models/notification_models.dart';
import '../data/models/share_models.dart';
import '../data/services/notification_service.dart';
import '../data/services/schedule_share_service.dart';

typedef _Inbox = ({List<NotificationModel> items, int unread});
typedef _InboxChange = ({Set<int> targetIds, bool bulk, bool delete});

class NotificationProvider extends ChangeNotifier {
  final NotificationService _notificationService = NotificationService();
  final ScheduleShareService _shareService = ScheduleShareService();

  bool _isLoading = false;
  String? _errorMessage;

  _Inbox _confirmed = (items: [], unread: 0);
  _Inbox? _optimistic;
  final _pending = <int, _InboxChange>{};
  int _latestFetchSeq = 0;
  int _mutationRevision = 0;
  int _invitationCountSeq = 0;
  bool _refreshCountAfterDelete = false;
  bool _needsRefreshAfterPending = false;

  List<ScheduleInvitationItem> _invitations = [];
  int _pendingInvitationCount = 0;
  bool _isLoadingInvitations = false;

  Timer? _pollTimer;
  int _sessionEpoch = 0;

  bool get isLoading => _isLoading;
  String? get errorMessage => _errorMessage;
  List<NotificationModel> get notifications => (_optimistic ?? _confirmed).items;
  int get unreadCount => (_optimistic ?? _confirmed).unread;
  List<ScheduleInvitationItem> get invitations => _invitations;
  int get pendingInvitationCount => _pendingInvitationCount;
  bool get isLoadingInvitations => _isLoadingInvitations;

  Future<void> fetchAll({bool evaluate = false, bool silent = false}) async {
    final epoch = _sessionEpoch;
    final fetchSeq = ++_latestFetchSeq;
    final inviteSeq = ++_invitationCountSeq;
    if (!silent) {
      _isLoading = true;
      _errorMessage = null;
      notifyListeners();
    }
    try {
      if (evaluate) {
        await _notificationService.evaluateNotifications();
        if (epoch != _sessionEpoch || fetchSeq != _latestFetchSeq) return;
      }
      // Chốt mốc ghi ngay trước khi tải để chỉ đồng bộ bù khi có thao tác ghi chen ngang.
      final writeRevisionBeforeGet = _mutationRevision;
      final results = await Future.wait([
        _notificationService.getNotifications(),
        _notificationService.getUnreadCount(),
        _shareService.getPendingInvitationCount(),
      ]);
      if (epoch != _sessionEpoch) return;
      if (inviteSeq == _invitationCountSeq) {
        _pendingInvitationCount = results[2] as int;
      }
      if (fetchSeq != _latestFetchSeq) {
        return;
      }
      if (writeRevisionBeforeGet == _mutationRevision) {
        _confirmed = (
          items: results[0] as List<NotificationModel>,
          unread: results[1] as int,
        );
        _needsRefreshAfterPending = false;
        _projectPending();
      } else if (_pending.isEmpty) {
        // Có thao tác đọc/xóa vừa hoàn tất trong lúc tải mới nhất: tải lại nhẹ 1 lần để đồng bộ.
        _needsRefreshAfterPending = false;
        unawaited(fetchAll(evaluate: false, silent: true));
      } else {
        _needsRefreshAfterPending = true;
      }
    } catch (e) {
      if (epoch == _sessionEpoch && fetchSeq == _latestFetchSeq && !silent) {
        _errorMessage = ApiErrorParser.parse(e);
      }
    } finally {
      if (epoch == _sessionEpoch) {
        if (fetchSeq == _latestFetchSeq) {
          _isLoading = false;
        }
        notifyListeners();
      }
    }
  }

  void startPolling() {
    _pollTimer?.cancel();
    _pollTimer = Timer.periodic(const Duration(seconds: 30), (_) async {
      final epoch = _sessionEpoch;
      final fetchSeq = _latestFetchSeq;
      final mutationRev = _mutationRevision;
      final inviteSeq = ++_invitationCountSeq;
      try {
        final results = await Future.wait([
          _notificationService.getUnreadCount(),
          _shareService.getPendingInvitationCount(),
        ]);
        if (epoch != _sessionEpoch) return;
        if (fetchSeq == _latestFetchSeq &&
            mutationRev == _mutationRevision &&
            _pending.isEmpty) {
          _confirmed = (items: _confirmed.items, unread: results[0]);
        }
        if (inviteSeq == _invitationCountSeq) {
          _pendingInvitationCount = results[1];
        }
        notifyListeners();
      } catch (_) {}
    });
  }

  void stopPolling() {
    _pollTimer?.cancel();
    _pollTimer = null;
  }

  // Read/delete only move items in one direction. Commit successes to the
  // targeted IDs on the current server snapshot without mutating later SSE arrivals.
  _Inbox _apply(_Inbox inbox, _InboxChange change) {
    if (change.targetIds.isEmpty) return inbox;
    final items = <NotificationModel>[];
    var unread = inbox.unread;
    var hasUntargeted = false;
    for (final item in inbox.items) {
      final id = item.id;
      if (id == null || !change.targetIds.contains(id)) {
        hasUntargeted = true;
        items.add(item);
        continue;
      }
      if (!item.isRead && unread > 0) unread--;
      if (!change.delete) {
        items.add(item.isRead ? item : item.copyWith(isRead: true));
      }
    }
    if (change.bulk && !hasUntargeted) {
      unread = 0;
    }
    return (items: items, unread: unread);
  }

  void _projectPending() {
    _optimistic = _pending.isEmpty
        ? null
        : _pending.values.fold<_Inbox>(_confirmed, _apply);
  }

  Future<void> _mutate(_InboxChange change, Future<void> Function() send) async {
    final epoch = _sessionEpoch;
    final revision = ++_mutationRevision;
    var reloadOnFailure = false;
    _pending[revision] = change;
    _projectPending();
    notifyListeners();
    try {
      await send();
      if (epoch != _sessionEpoch) return;
      _confirmed = _apply(_confirmed, change);
      if (change.delete && !change.bulk) _refreshCountAfterDelete = true;
    } catch (e) {
      if (epoch != _sessionEpoch) return;
      if (revision == _mutationRevision) {
        reloadOnFailure = !change.delete && !change.bulk;
        if (!reloadOnFailure) _errorMessage = ApiErrorParser.parse(e);
      }
    }
    _pending.remove(revision);
    final settled = ++_mutationRevision;
    final fetchSeqAtSettle = _latestFetchSeq;
    _projectPending();
    notifyListeners();

    if (epoch != _sessionEpoch || settled != _mutationRevision) return;
    if ((reloadOnFailure || _needsRefreshAfterPending) && _pending.isEmpty) {
      _needsRefreshAfterPending = false;
      _refreshCountAfterDelete = false;
      return fetchAll(silent: true);
    }
    if (!_refreshCountAfterDelete || _pending.isNotEmpty) return;
    _refreshCountAfterDelete = false;
    try {
      final count = await _notificationService.getUnreadCount();
      if (epoch != _sessionEpoch ||
          settled != _mutationRevision ||
          fetchSeqAtSettle != _latestFetchSeq) {
        return;
      }
      _confirmed = (items: _confirmed.items, unread: count);
      notifyListeners();
    } catch (_) {
      // The delete succeeded. Keep the local count until the next poll.
    }
  }

  Set<int> _snapshotVisibleIds() =>
      notifications.map((n) => n.id).whereType<int>().toSet();

  Future<void> markAsRead(int id) => _mutate(
        (targetIds: {id}, bulk: false, delete: false),
        () => _notificationService.markAsRead(id),
      );

  Future<void> markAllAsRead() => _mutate(
        (targetIds: _snapshotVisibleIds(), bulk: true, delete: false),
        _notificationService.markAllAsRead,
      );

  Future<void> deleteNotification(int id) => _mutate(
        (targetIds: {id}, bulk: false, delete: true),
        () => _notificationService.deleteNotification(id),
      );

  Future<void> clearAll() => _mutate(
        (targetIds: _snapshotVisibleIds(), bulk: true, delete: true),
        _notificationService.clearAll,
      );

  // Invitations
  Future<void> fetchInvitations({String? status}) async {
    final epoch = _sessionEpoch;
    final normalizedStatus = (status ?? '').trim().toUpperCase();
    final tracksPendingCount =
        normalizedStatus.isEmpty || normalizedStatus == 'PENDING';
    final inviteSeq = tracksPendingCount ? ++_invitationCountSeq : null;
    _isLoadingInvitations = true;
    notifyListeners();
    try {
      final fetched =
          await _shareService.getIncomingInvitations(status: status);
      if (epoch != _sessionEpoch) return;
      _invitations = fetched;
      if (tracksPendingCount && inviteSeq == _invitationCountSeq) {
        _pendingInvitationCount =
            _invitations.where((i) => i.status == 'PENDING').length;
      }
    } catch (e) {
      if (epoch == _sessionEpoch) {
        _errorMessage = ApiErrorParser.parse(e);
      }
    } finally {
      if (epoch == _sessionEpoch) {
        _isLoadingInvitations = false;
        notifyListeners();
      }
    }
  }

  Future<void> acceptInvitation(int shareId) async {
    final epoch = _sessionEpoch;
    await _shareService.acceptInvitation(shareId);
    if (epoch == _sessionEpoch) await fetchInvitations();
  }

  Future<void> declineInvitation(int shareId) async {
    final epoch = _sessionEpoch;
    await _shareService.declineInvitation(shareId);
    if (epoch == _sessionEpoch) await fetchInvitations();
  }

  void clearOnLogout() {
    _sessionEpoch++;
    _latestFetchSeq++;
    _mutationRevision++;
    _invitationCountSeq++;
    stopPolling();
    _isLoading = false;
    _isLoadingInvitations = false;
    _errorMessage = null;
    _confirmed = (items: [], unread: 0);
    _optimistic = null;
    _pending.clear();
    _refreshCountAfterDelete = false;
    _needsRefreshAfterPending = false;
    _invitations = [];
    _pendingInvitationCount = 0;
    notifyListeners();
  }

  @override
  void dispose() {
    _sessionEpoch++;
    stopPolling();
    super.dispose();
  }
}
