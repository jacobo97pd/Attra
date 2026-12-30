import 'package:attra/src/features/calls/call_panel.dart';
import 'package:attra/src/features/calls/call_service.dart';
import 'package:attra/src/features/match/data/match_service.dart';
import 'package:attra/src/features/profile/domain/profile_summary.dart';
import 'package:attra/src/theme/app_theme.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

class _Pilot extends Fake implements CallService, MatchService {
  @override
  bool get local => false;
  @override
  bool get pilot => true;
  bool paired = false;
  @override
  Future<CallView> send(String id, String action, int version,
      {int at = 0, bool video = false, bool peer = false}) async {
    expect(action, 'read');
    expect(peer, isFalse);
    return CallView({
      'paired': paired,
      'until':
          DateTime.now().add(const Duration(hours: 1)).millisecondsSinceEpoch
    });
  }
}

void main() {
  for (final size in [const Size(375, 640), const Size(402, 772)]) {
    testWidgets('Emparejamiento sin cuenta, Safari a $size', (t) async {
      final service = _Pilot();
      t.view.devicePixelRatio = 1;
      t.view.physicalSize = size;
      addTearDown(t.view.resetPhysicalSize);
      addTearDown(t.view.resetDevicePixelRatio);
      await t.pumpWidget(MaterialApp(
          theme: AppTheme.dark,
          home: CallPanel(
              id: 'pilot',
              uid: '1',
              service: service,
              matches: service,
              other: const ProfileSummary(
                  uid: '2', displayName: 'iPhone 2', photoUrl: ''))));
      await t.pump();
      expect(find.textContaining('Escanea el QR'), findsOneWidget);
      expect(find.text('Enviar propuesta'), findsNothing);
      expect(t.takeException(), isNull);
      service.paired = true;
      await t.pump(const Duration(seconds: 3));
      await t.pump();
      expect(find.textContaining('emparejados'), findsOneWidget);
      expect(find.text('Vídeo'), findsOneWidget);
      expect(find.text('Enviar propuesta'), findsOneWidget);
      expect(find.textContaining('Simular respuesta'), findsNothing);
      expect(t.takeException(), isNull);
      await t.pumpWidget(const SizedBox());
    });
  }
}
