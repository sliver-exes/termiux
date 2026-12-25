import 'dart:async';
import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:termiux/ssh/remote_ops.dart';
import 'package:termiux/view/transfer/transfers.dart';

import 'support/ui2_support.dart';

/// Polls fail [failures] times, then report 40%; each poll waits for [gate].
class _Flaky extends Ui2Connection {
  _Flaky(this.failures) : super(ChmodSftp());
  int failures;
  int polls = 0;
  int active = 0;
  int maxActive = 0;
  Completer<void>? gate;

  @override
  Future<DetachedProgress> pollDetachedTransfer(DetachedJob job) async {
    polls++;
    active++;
    if (active > maxActive) maxActive = active;
    try {
      await gate?.future;
      if (failures > 0) {
        failures--;
        throw StateError('timed out');
      }
      return const DetachedProgress(status: DetachedStatus.running, percent: 40);
    } finally {
      active--;
    }
  }
}

TransferRecord _record() => TransferRecord(
  id: '1',
  srcHostId: 's',
  srcLabel: 'a',
  dstHostId: 'd',
  dstLabel: 'b',
  dstAddress: '10.0.0.2',
  paths: const ['/x'],
  destPath: '/z',
  job: const DetachedJob(tool: 'rsync', tmp: '/tmp/termiux-p', marker: 'm', pid: 5),
  startedAt: DateTime(2026),
);

void main() {
  setUp(() => SharedPreferences.setMockInitialValues({}));

  test('statusText says Starting and leaves out empty rate and ETA', () {
    final r = _record();
    expect(r.statusText, 'Starting');
    r.percent = 12;
    expect(r.statusText, '12%');
    r.rate = '3 MB/s';
    expect(r.statusText, '12%  ·  3 MB/s');
    r.eta = '0:10';
    expect(r.statusText, '12%  ·  3 MB/s  ·  ETA 0:10');
  });

  test('one failed poll keeps the watch, three in a row drop it', () async {
    final c = TransfersController(pollInterval: const Duration(hours: 1));
    final conn = _Flaky(3);
    final r = _record();
    c.records.add(r);
    c.watch(r, conn);
    await Future<void>.delayed(Duration.zero);
    expect(c.isWatched(r), isTrue);
    expect(r.message, 'Connection unstable.');
    await c.pollOnce();
    expect(c.isWatched(r), isTrue);
    await c.pollOnce();
    expect(c.isWatched(r), isFalse);
    expect(r.message, contains('re-attach'));
    c.dispose();
  });

  test('a success resets the failure count', () async {
    final c = TransfersController(pollInterval: const Duration(hours: 1));
    final conn = _Flaky(2);
    final r = _record();
    c.records.add(r);
    c.watch(r, conn);
    await Future<void>.delayed(Duration.zero);
    await c.pollOnce();
    await c.pollOnce();
    expect(c.isWatched(r), isTrue);
    expect(r.message, isEmpty);
    expect(r.percent, 40);
    c.dispose();
  });

  test('a poll that changes nothing notifies neither the row nor the list',
      () async {
    final c = TransfersController(pollInterval: const Duration(hours: 1));
    final conn = _Flaky(0);
    final r = _record();
    c.records.add(r);
    c.watch(r, conn);
    await Future<void>.delayed(Duration.zero);
    expect(r.percent, 40);
    var rowNotes = 0;
    var listNotes = 0;
    final structure = c.structure.value;
    r.addListener(() => rowNotes++);
    c.addListener(() => listNotes++);
    await c.pollOnce();
    expect(rowNotes, 0);
    expect(listNotes, 0);
    expect(c.structure.value, structure);
    c.dispose();
  });

  test('a progress change repaints the row, only a status change the list',
      () async {
    final c = TransfersController(pollInterval: const Duration(hours: 1));
    final conn = _Flaky(0);
    final r = _record();
    c.records.add(r);
    c.watch(r, conn);
    await Future<void>.delayed(Duration.zero);
    final structure = c.structure.value;
    var rowNotes = 0;
    r.addListener(() => rowNotes++);
    conn.failures = 1;
    await c.pollOnce();
    expect(rowNotes, 1, reason: 'message changed to unstable');
    expect(c.structure.value, structure);
    await c.remove(r);
    expect(c.structure.value, structure + 1);
    c.dispose();
  });

  test('polls of one copy never overlap', () async {
    final c = TransfersController(pollInterval: const Duration(hours: 1));
    final conn = _Flaky(0)..gate = Completer<void>();
    final r = _record();
    c.records.add(r);
    c.watch(r, conn);
    final a = c.pollOnce();
    final b = c.pollOnce();
    conn.gate!.complete();
    await Future.wait([a, b]);
    await Future<void>.delayed(const Duration(milliseconds: 50));
    expect(conn.maxActive, 1);
    c.dispose();
  });

  test('cancel on an unwatched copy says to re-attach', () async {
    final c = TransfersController(pollInterval: const Duration(hours: 1));
    final r = _record();
    c.records.add(r);
    await c.cancel(r);
    expect(r.message, contains('re-attach'));
    c.dispose();
  });

  test('saves are debounced and keep only the last 200 finished records', () async {
    final c = TransfersController(
      pollInterval: const Duration(hours: 1),
      saveDelay: const Duration(hours: 1),
    );
    await c.load();
    TransferRecord make(String id, String status) => TransferRecord.fromJson({
      ..._record().toJson(),
      'id': id,
      'status': status,
    });
    final extra = make('extra', 'done');
    c.records
      ..addAll([for (var i = 0; i < 205; i++) make('f$i', 'done')])
      ..add(make('run', 'running'))
      ..add(extra);
    await c.remove(extra);
    final prefs = await SharedPreferences.getInstance();
    expect(prefs.getString('termiux.transfers.v1'), isNull);
    await c.flushSave();
    final saved = jsonDecode(prefs.getString('termiux.transfers.v1')!) as List;
    expect(saved, hasLength(201));
    expect(saved.where((j) => (j as Map)['status'] == 'running'), hasLength(1));
    c.dispose();
  });
}
