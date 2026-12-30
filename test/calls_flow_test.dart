import 'package:attra/src/features/calls/local_calls.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  const id = 'me_p0';
  late DateTime time;
  late LocalCalls api;
  setUp(() {
    time = DateTime(2026, 12, 30, 18);
    api = LocalCalls(clock: () => time);
  });

  test('Dos consentimientos y dos entradas, sin acceso a medios en la prueba',
      () async {
    final p = await api.send(id, 'propose', 0, video: true);
    expect(p.phase, 'offered');
    expect(p.video, isTrue);
    await expectLater(api.send(id, 'accept', 1), throwsStateError);
    await expectLater(api.send(id, 'join', 1, peer: true), throwsStateError);
    expect(() => api.credentials(id, 1), throwsUnsupportedError);
    await api.send(id, 'accept', 1, peer: true);
    final first = await api.send(id, 'join', 1);
    expect(first.phase, 'accepted');
    final active = await api.send(id, 'join', 1, peer: true);
    expect(active.endsAt - active.now, 180000);
    final one = await api.send(id, 'extend', 1);
    expect(one.endsAt, active.endsAt);
    await expectLater(api.send(id, 'extend', 1), throwsStateError);
    final both = await api.send(id, 'extend', 1, peer: true);
    expect(both.endsAt, active.endsAt + 180000);
    time = time.add(const Duration(minutes: 6));
    expect((await api.send(id, 'read', 1)).phase, 'decision');
    await expectLater(api.send(id, 'extend', 1), throwsStateError);
    expect((await api.send(id, 'voteNo', 1, peer: true)).voted, isFalse);
    expect((await api.send(id, 'read', 1)).phase, 'decision');
    expect((await api.send(id, 'voteYes', 1)).phase, 'closed');
    await expectLater(api.send(id, 'propose', 1), throwsStateError);
  });

  test('Una contrapropuesta invalida la aceptación anterior y respeta la hora',
      () async {
    await api.send(id, 'propose', 0);
    final later = time.add(const Duration(hours: 2)).millisecondsSinceEpoch;
    final changed =
        await api.send(id, 'propose', 1, video: true, peer: true, at: later);
    expect(changed.version, 2);
    await expectLater(api.send(id, 'accept', 1), throwsStateError);
    await api.send(id, 'accept', 2);
    await expectLater(api.send(id, 'join', 2), throwsStateError);
    time = time.add(const Duration(hours: 2));
    await api.send(id, 'join', 2);
    time = time.add(const Duration(seconds: 91));
    final ready = await api.send(id, 'join', 2, peer: true);
    expect(ready.phase, 'accepted');
    expect(ready.ready, ['p0']);
    expect((await api.send(id, 'cancel', 2)).phase, 'idle');
  });

  test('Rechazar y dejar pasar la cita impiden entrar', () async {
    await api.send(id, 'propose', 0);
    expect((await api.send(id, 'decline', 1, peer: true)).phase, 'idle');
    await api.send(id, 'propose', 1);
    await api.send(id, 'accept', 2, peer: true);
    time = time.add(const Duration(minutes: 11));
    expect((await api.send(id, 'read', 2)).phase, 'idle');
    await expectLater(api.send(id, 'join', 2), throwsStateError);
  });
}
