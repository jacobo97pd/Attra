// Cliente web dedicado al piloto. Nunca se inicia desde main.dart o la demo.
import 'dart:async';
import 'dart:convert';
import 'dart:math';
import 'package:cloud_functions/cloud_functions.dart';
import 'package:flutter/material.dart';
import 'package:http/http.dart' as http;
import 'package:web/web.dart' as web;
import 'l10n/app_localizations.dart';
import 'src/features/calls/call_panel.dart';
import 'src/features/calls/call_service.dart';
import 'src/features/match/data/match_service.dart';
import 'src/features/profile/domain/profile_summary.dart';
import 'src/theme/app_theme.dart';
import 'src/widgets/attra_mercury.dart';
import 'src/widgets/attra_violet.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  PilotCalls? calls;
  try {
    calls = PilotCalls.fromInvitation();
  } catch (_) {
    calls = null;
  }
  await Mercury.load();
  runApp(MaterialApp(
    title: 'Attra · Llamada privada',
    debugShowCheckedModeBanner: false,
    theme: AppTheme.dark.copyWith(platform: TargetPlatform.iOS),
    locale: const Locale('es'),
    localizationsDelegates: AppLocalizations.localizationsDelegates,
    supportedLocales: AppLocalizations.supportedLocales,
    home: Lobby(calls),
  ));
}

class PilotCalls extends CallService implements MatchService {
  PilotCalls(this.seat, this._device, this._pass);
  final String seat;
  final String _device;
  String? _pass;
  @override
  bool get pilot => true;
  String get other => seat == '1' ? '2' : '1';

  static PilotCalls? fromInvitation() {
    final w = web.window;
    if (!w.isSecureContext) return null;
    final storage = w.sessionStorage;
    final link = w.location.hash;
    final match = RegExp(r'^#([12])\.([a-f0-9]{64})$').firstMatch(link);
    if (link.isNotEmpty) w.history.replaceState(null, '', '/');
    if (match != null) {
      storage.setItem('slot', match[1]!);
      storage.setItem('invitation', match[2]!);
    }
    final slot = storage.getItem('slot');
    if (slot != '1' && slot != '2') return null;
    final rng = Random.secure();
    final device = storage.getItem('session') ??
        List.generate(
                32, (_) => rng.nextInt(256).toRadixString(16).padLeft(2, '0'))
            .join();
    storage.setItem('session', device);
    return PilotCalls(slot!, device, storage.getItem('invitation'));
  }

  Future<Json> _post(String action, [Json extra = const {}]) async {
    final result = await http
        .post(Uri.base.resolve('/api/llamada'),
            headers: {'Content-Type': 'application/json'},
            body: jsonEncode(
                {'seat': seat, 'action': action, 'device': _device, ...extra}))
        .timeout(const Duration(seconds: 15));
    final body = Json.from(jsonDecode(result.body) as Map);
    if (result.statusCode != 200) {
      throw FirebaseFunctionsException(
          message: 'Servicio privado de prueba',
          code: body['error'] as String? ?? 'unavailable');
    }
    return body;
  }

  Future<void> unlock() async {
    if (_pass != null) {
      await _post('claim', {'pass': _pass});
      _pass = null;
      web.window.sessionStorage.removeItem('invitation');
    } else {
      await _post('read');
    }
  }

  @override
  Future<CallView> send(String id, String action, int version,
      {int at = 0, bool video = false, bool peer = false}) async {
    if (peer) throw StateError('Solo puedes responder por ti.');
    return CallView(await _post(action, {
      'version': version,
      if (action == 'propose') ...{'at': at, 'video': video}
    }));
  }

  @override
  Future<RoomKey> credentials(String id, int version) async {
    final r = await _post('token', {'version': version});
    return (url: r['url'] as String, token: r['token'] as String);
  }

  @override
  Future<Map<String, CallView>> inbox() async =>
      {'pilot': await send('pilot', 'read', 0)};
  @override
  Future<void> blockUser(String blockedUid) async {
    await _post('block');
  }

  @override
  Future<void> unmatch(String matchId) async {
    await _post('unmatch');
  }

  @override
  Future<String> reportUser(
      {required String reportedUid,
      required String reason,
      String details = '',
      String? matchId,
      String? chatId,
      String? messageId,
      String? storyId}) async {
    await _post('report', {'reason': reason});
    return 'pilot';
  }

  @override
  dynamic noSuchMethod(Invocation invocation) =>
      throw UnsupportedError('Fuera de la prueba de llamadas');
}

class Lobby extends StatefulWidget {
  const Lobby(this.calls, {super.key});
  final PilotCalls? calls;
  @override
  State<Lobby> createState() => _LobbyState();
}

class _LobbyState extends State<Lobby> {
  String? error;
  bool requesting = false;
  Future<void> enter() async {
    final c = widget.calls;
    if (c == null || requesting) return;
    setState(() {
      requesting = true;
      error = null;
    });
    try {
      await c.unlock();
      if (!mounted) return;
      await Navigator.of(context).push(MaterialPageRoute<void>(
          builder: (_) => CallPanel(
                id: 'pilot',
                uid: c.seat,
                service: c,
                matches: c,
                other: ProfileSummary(
                    uid: c.other,
                    displayName: 'iPhone ${c.other}',
                    photoUrl: ''),
              )));
    } on FirebaseFunctionsException catch (e) {
      error = e.code == 'permission-denied'
          ? 'La invitación ha caducado, se ha cerrado o ya se usó en otro dispositivo.'
          : 'El servicio no está disponible. Revisa la conexión y vuelve a intentarlo.';
    } catch (_) {
      error =
          'No se ha podido abrir la prueba. Comprueba tu conexión e inténtalo de nuevo.';
    } finally {
      if (mounted) setState(() => requesting = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final c = widget.calls;
    return Scaffold(
        body: DecoratedBox(
            decoration: const BoxDecoration(
                gradient: LinearGradient(
                    begin: Alignment.topLeft,
                    end: Alignment.bottomRight,
                    colors: [
                  Color(0xFF322B53),
                  Color(0xFF12111F),
                  Color(0xFF0B0A10)
                ])),
            child: SafeArea(
                child: Center(
                    child: SingleChildScrollView(
                        padding: const EdgeInsets.all(24),
                        child: ConstrainedBox(
                            constraints: const BoxConstraints(maxWidth: 430),
                            child: Column(
                                crossAxisAlignment: CrossAxisAlignment.stretch,
                                children: [
                                  const VioletTitle('attra',
                                      size: 48, white: true),
                                  const SizedBox(height: 52),
                                  Align(
                                      alignment: Alignment.centerLeft,
                                      child: CircleAvatar(
                                          radius: 38,
                                          backgroundColor: violet,
                                          child: Icon(
                                              c == null
                                                  ? Icons.qr_code_rounded
                                                  : Icons
                                                      .phone_in_talk_outlined,
                                              size: 38,
                                              color: night))),
                                  const SizedBox(height: 22),
                                  VioletTitle(
                                      c == null
                                          ? 'Acceso privado'
                                          : 'iPhone ${c.seat}',
                                      size: 37,
                                      white: true),
                                  const SizedBox(height: 16),
                                  Text(
                                      c == null
                                          ? 'Escanea con la cámara de tu iPhone el QR que te corresponde. Ábrelo en Safari. Cada iPhone necesita su propio código.'
                                          : 'Conecta con el iPhone ${c.other} para probar una llamada de voz o vídeo. No necesitas una cuenta.',
                                      style: const TextStyle(
                                          color: Colors.white,
                                          fontSize: 19,
                                          height: 1.35)),
                                  const SizedBox(height: 18),
                                  if (c != null) ...[
                                    const Text(
                                        'Solo para adultos. Prueba real de tres minutos, sin grabación. Mantén esta pestaña abierta y usa auriculares si estáis cerca.',
                                        style: TextStyle(
                                            color: Colors.white70,
                                            fontSize: 16,
                                            height: 1.38)),
                                    const SizedBox(height: 26),
                                    if (error != null)
                                      Padding(
                                          padding:
                                              const EdgeInsets.only(bottom: 16),
                                          child: Text(error!,
                                              style: const TextStyle(
                                                  color: Color(0xFFFFB4B4)))),
                                    FilledButton.icon(
                                        style: violetButton(),
                                        onPressed: requesting ? null : enter,
                                        icon:
                                            const Icon(Icons.lock_open_rounded),
                                        label: Text(requesting
                                            ? 'Conectando…'
                                            : 'Emparejar este iPhone')),
                                    const SizedBox(height: 16),
                                    const Text(
                                        'La cámara y el micrófono seguirán apagados hasta que los dos entréis en la llamada.',
                                        textAlign: TextAlign.center,
                                        style:
                                            TextStyle(color: Colors.white70)),
                                  ]
                                ])))))));
  }
}
