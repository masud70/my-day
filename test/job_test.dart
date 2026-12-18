import 'package:flutter_test/flutter_test.dart';
import 'package:my_day/state/job.dart';

void main() {
  test('a job that returns at once is not left running', () async {
    final job = Job();
    await job.run(() async {}); // e.g. no place yet, so nothing to fetch
    expect(job.busy, isFalse);

    var ran = false;
    await job.run(() async => ran = true);
    expect(ran, isTrue, reason: 'the next run must not be skipped');
  });

  test('calls while it runs share one run', () async {
    final job = Job();
    var runs = 0;
    Future<void> body() async {
      runs++;
      await Future<void>.delayed(const Duration(milliseconds: 10));
    }

    await Future.wait([job.run(body), job.run(body)]);
    expect(runs, 1);
    expect(job.busy, isFalse);
  });

  test('a failing job is not left running and reports done', () async {
    var done = 0;
    final job = Job(onDone: () => done++);
    await job.run(() async => throw Exception('offline'));
    expect(job.busy, isFalse);
    expect(done, 1);
  });
}
