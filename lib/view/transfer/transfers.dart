import 'dart:async';
import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:termiux/ssh/remote_ops.dart';
import 'package:termiux/ssh/ssh_connector.dart';

enum TransferStatus { running, done, failed, cancelled, died }

/// One server-to-server copy. The copy itself runs detached on the source
/// host; this record is what the app persists to re-attach later.
class TransferRecord extends ChangeNotifier {
  TransferRecord({
    required this.id,
    required this.srcHostId,
    required this.srcLabel,
    required this.dstHostId,
    required this.dstLabel,
    required this.dstAddress,
    required this.paths,
    required this.destPath,
    required this.job,
    required this.startedAt,
    this.status = TransferStatus.running,
    this.percent = 0,
    this.bytes = 0,
    this.rate = '',
    this.eta = '',
    this.message = '',
    this.cleanupOk = false,
  });

  factory TransferRecord.fromJson(Map<String, Object?> j) => TransferRecord(
    id: j['id']! as String,
    srcHostId: j['srcHostId']! as String,
    srcLabel: j['srcLabel']! as String,
    dstHostId: j['dstHostId']! as String,
    dstLabel: j['dstLabel']! as String,
    dstAddress: j['dstAddress']! as String,
    paths: [for (final p in j['paths']! as List<Object?>) p! as String],
    destPath: j['destPath']! as String,
    job: DetachedJob.fromJson(
      Map<String, Object?>.from(j['job']! as Map<Object?, Object?>),
    ),
    startedAt: DateTime.parse(j['startedAt']! as String),
    status: TransferStatus.values.firstWhere(
      (s) => s.name == j['status'],
      orElse: () => TransferStatus.running,
    ),
    percent: (j['percent'] as int?) ?? 0,
    bytes: (j['bytes'] as int?) ?? 0,
    rate: (j['rate'] as String?) ?? '',
    eta: (j['eta'] as String?) ?? '',
    message: (j['message'] as String?) ?? '',
    cleanupOk: (j['cleanupOk'] as bool?) ?? false,
  );

  final String id;
  final String srcHostId;
  final String srcLabel;
  final String dstHostId;
  final String dstLabel;

  /// Address of the destination as the source host reaches it.
  final String dstAddress;
  final List<String> paths;
  final String destPath;
  final DetachedJob job;
  final DateTime startedAt;
  TransferStatus status;
  int percent;
  int bytes;
  String rate;
  String eta;
  String message;
  bool cleanupOk;

  bool get isRunning => status == TransferStatus.running;

  /// One line of progress for a running copy; empty parts are left out.
  String get statusText {
    if (percent == 0 && rate.isEmpty) return 'Starting';
    return [
      '$percent%',
      if (rate.isNotEmpty) rate,
      if (eta.isNotEmpty) 'ETA $eta',
    ].join('  ·  ');
  }

  /// Everything a row paints; two equal values mean nothing visible changed.
  String get _signature =>
      '${status.index}|$percent|$bytes|$rate|$eta|$message|$cleanupOk';

  /// Tells this row's listeners that a field changed.
  void changed() => notifyListeners();

  Map<String, Object?> toJson() => {
    'id': id,
    'srcHostId': srcHostId,
    'srcLabel': srcLabel,
    'dstHostId': dstHostId,
    'dstLabel': dstLabel,
    'dstAddress': dstAddress,
    'paths': paths,
    'destPath': destPath,
    'job': job.toJson(),
    'startedAt': startedAt.toIso8601String(),
    'status': status.name,
    'percent': percent,
    'bytes': bytes,
    'rate': rate,
    'eta': eta,
    'message': message,
    'cleanupOk': cleanupOk,
  };
}

class _Watch {
  _Watch(this.source, this.destination);
  final SshRemoteOps source;
  final SshConnection? destination;
}

/// Transfers list: persisted records plus the polling of the ones whose source
/// connection is open. Killing the app never stops a copy; on the next start
/// the records come back as running and can be re-attached.
class TransfersController extends ChangeNotifier {
  TransfersController({
    this.pollInterval = const Duration(seconds: 3),
    this.saveDelay = const Duration(milliseconds: 500),
  });

  static final TransfersController instance = TransfersController();
  static const _key = 'termiux.transfers.v1';

  final Duration pollInterval;

  /// Changes made within this window are saved with one write.
  final Duration saveDelay;

  /// Finished records kept in the saved list (running ones are always kept).
  static const maxFinished = 200;
  final List<TransferRecord> records = [];
  final Map<String, _Watch> _watching = {};
  final Map<String, int> _failures = {};

  /// Bumped when the set of rows, or a row's running/finished state, changes.
  /// The list and the app bar listen to this; a poll that only moves a
  /// progress bar repaints that row alone.
  final ValueNotifier<int> structure = ValueNotifier<int>(0);
  Timer? _timer;
  bool _loaded = false;
  final Set<String> _inFlight = {};

  /// Failed polls in a row before a copy is un-watched.
  static const _maxFailures = 3;

  int get runningCount => records.where((r) => r.isRunning).length;

  void _structureChanged() {
    structure.value++;
    notifyListeners();
  }

  /// Runs [change] on [r] and publishes it: only a row whose painted fields
  /// differ afterwards notifies, and only a status change touches the list.
  void _publish(TransferRecord r, void Function() change) {
    final before = r._signature;
    final status = r.status;
    change();
    _settle(r, before, status);
  }

  void _settle(TransferRecord r, String before, TransferStatus status) {
    if (r._signature == before) return;
    r.changed();
    if (r.status != status) {
      _structureChanged();
    } else {
      notifyListeners();
    }
  }

  bool isWatched(TransferRecord r) => _watching.containsKey(r.id);

  Future<void> load() async {
    if (_loaded) return;
    _loaded = true;
    try {
      final prefs = await SharedPreferences.getInstance();
      final raw = prefs.getString(_key);
      if (raw == null) return;
      for (final j in jsonDecode(raw) as List<Object?>) {
        final r = TransferRecord.fromJson(
          Map<String, Object?>.from(j! as Map<Object?, Object?>),
        );
        if (!records.any((x) => x.id == r.id)) records.add(r);
      }
      _structureChanged();
    } on Object {
      // A damaged list is dropped; running copies are unaffected.
    }
  }

  Timer? _saveTimer;

  /// Schedules a save; calls within [saveDelay] share one write.
  Future<void> _save() async {
    _saveTimer ??= Timer(saveDelay, () {
      _saveTimer = null;
      unawaited(_writeNow());
    });
  }

  /// Saves now (also what [dispose] does with a pending save).
  Future<void> flushSave() async {
    if (_saveTimer == null) return;
    _saveTimer!.cancel();
    _saveTimer = null;
    await _writeNow();
  }

  Future<void> _writeNow() async {
    try {
      // Newest first: keep every running copy and the latest finished ones.
      var finished = 0;
      final keep = [
        for (final r in records)
          if (r.isRunning || ++finished <= maxFinished) r,
      ];
      final prefs = await SharedPreferences.getInstance();
      await prefs.setString(
        _key,
        jsonEncode([for (final r in keep) r.toJson()]),
      );
    } on Object {
      // Persistence is best effort.
    }
  }

  /// Adds a started copy and starts polling it.
  Future<TransferRecord> add(
    TransferRecord r, {
    required SshRemoteOps source,
    SshConnection? destination,
  }) async {
    await load();
    records.insert(0, r);
    _structureChanged();
    await _save();
    watch(r, source, destination: destination);
    return r;
  }

  /// Starts polling [r] over [source] (re-attach after a restart or a drop).
  void watch(
    TransferRecord r,
    SshRemoteOps source, {
    SshConnection? destination,
  }) {
    _watching[r.id] = _Watch(source, destination);
    _failures.remove(r.id);
    _timer ??= Timer.periodic(pollInterval, (_) => unawaited(pollOnce()));
    r.changed();
    notifyListeners();
    unawaited(_poll(r));
  }

  /// A poll that takes longer counts as a failed one.
  static const pollTimeout = Duration(seconds: 10);

  /// Polls every watched running transfer once.
  Future<void> pollOnce() async {
    // In parallel: one stalled host must not hold up the other copies.
    await Future.wait([
      for (final r in List.of(records))
        if (r.isRunning && _watching.containsKey(r.id)) _poll(r),
    ]);
    if (_watching.isEmpty) {
      _timer?.cancel();
      _timer = null;
    }
  }

  /// One poll at a time per copy: a slow exec must not stack up behind the timer.
  Future<void> _poll(TransferRecord r) async {
    if (!_inFlight.add(r.id)) return;
    try {
      await _pollNow(r);
    } finally {
      _inFlight.remove(r.id);
    }
  }

  Future<void> _pollNow(TransferRecord r) async {
    final w = _watching[r.id];
    if (w == null || !r.isRunning) return;
    final DetachedProgress p;
    try {
      p = await w.source.pollDetachedTransfer(r.job).timeout(pollTimeout);
    } on Object catch (e) {
      // One failed poll is a blip; after a few the connection is gone and the
      // copy keeps running until it is re-attached.
      final n = (_failures[r.id] ?? 0) + 1;
      if (n < _maxFailures) {
        _failures[r.id] = n;
        _publish(r, () => r.message = 'Connection unstable.');
      } else {
        _failures.remove(r.id);
        _watching.remove(r.id);
        _publish(
          r,
          () => r.message =
              'Connection lost ($e). The copy keeps running; re-attach.',
        );
        // Watched state flipped even when the text did not.
        r.changed();
      }
      return;
    }
    _failures.remove(r.id);
    final before = r._signature;
    final status = r.status;
    switch (p.status) {
      case DetachedStatus.running:
        r
          ..percent = p.percent
          ..bytes = p.bytes
          ..rate = p.rate
          ..eta = p.eta
          ..message = '';
      case DetachedStatus.finished:
        r
          ..percent = p.exitCode == 0 ? 100 : p.percent
          ..cleanupOk = p.cleanupOk
          ..status = p.exitCode == 0
              ? TransferStatus.done
              : p.exitCode == 143
              ? TransferStatus.cancelled
              : TransferStatus.failed
          ..message = p.exitCode == 0 || p.exitCode == 143
              ? ''
              : (p.tail.isEmpty ? 'Exited with ${p.exitCode}' : p.tail);
        await _finish(r, w);
      case DetachedStatus.died:
        r
          ..status = TransferStatus.died
          ..message =
              'The copy stopped without finishing (host restarted?). '
              'Retry resumes it.${p.tail.isEmpty ? '' : '\n${p.tail}'}';
        await _finish(r, w);
      case DetachedStatus.gone:
        r
          ..status = TransferStatus.died
          ..message = 'The transfer folder is gone from the source host.';
        _watching.remove(r.id);
    }
    if (!r.isRunning) await _save();
    _settle(r, before, status);
  }

  Future<void> _finish(TransferRecord r, _Watch w) async {
    _watching.remove(r.id);
    try {
      final ok = await w.source.finalizeDetachedTransfer(
        r.job,
        destination: r.cleanupOk ? null : w.destination,
      );
      // Without a destination session the key on the destination is untouched.
      if (w.destination != null) r.cleanupOk = r.cleanupOk || ok;
    } on Object {
      // The sweeper on the source removes the folder after a week.
    }
  }

  /// Kills the remote PID of [r]; the script cleans up and the next poll
  /// reports it as cancelled.
  Future<void> cancel(TransferRecord r) async {
    final w = _watching[r.id];
    if (w == null) {
      _publish(r, () => r.message = 'Not connected; re-attach first.');
      return;
    }
    await w.source.cancelDetachedTransfer(r.job);
    // The kill needs a moment before the script writes its status.
    await Future<void>.delayed(const Duration(milliseconds: 300));
    await _poll(r);
  }

  Future<void> remove(TransferRecord r) async {
    _watching.remove(r.id);
    records.remove(r);
    _structureChanged();
    await _save();
  }

  Future<void> clearFinished() async {
    records.removeWhere((r) => !r.isRunning);
    _structureChanged();
    await _save();
  }

  @override
  void dispose() {
    _timer?.cancel();
    if (_saveTimer != null) unawaited(flushSave());
    structure.dispose();
    super.dispose();
  }
}
