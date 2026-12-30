import 'package:cloud_functions/cloud_functions.dart';

typedef Json = Map<String, dynamic>;
typedef RoomKey = ({String url, String token});

class CallView {
  CallView(Json data)
      : phase = data['phase'] as String? ?? 'idle',
        version = data['version'] as int? ?? 0,
        at = data['at'] as int? ?? 0,
        endsAt = data['endsAt'] as int? ?? 0,
        now = data['now'] as int? ?? DateTime.now().millisecondsSinceEpoch,
        proposer = data['proposer'] as String? ?? '',
        video = data['video'] == true,
        ready = List<String>.from(data['ready'] ?? const []),
        paired = data['paired'] == true,
        until = data['until'] as int? ?? 0,
        voted = data['voted'] == true,
        extensions = List<String>.from(data['extensions'] ?? const []);
  final String phase, proposer;
  final int version, at, endsAt, now;
  final bool video, voted, paired;
  final int until;
  final List<String> ready, extensions;
  bool get canPropose => const {'idle', 'continued', 'offered'}.contains(phase);
}

abstract class CallService {
  bool get local => false;
  bool get pilot => false;
  Future<CallView> send(String id, String action, int version,
      {int at = 0, bool video = false, bool peer = false});
  Future<Map<String, CallView>> inbox();
  Future<RoomKey> credentials(String id, int version);
}

class FirebaseCalls extends CallService {
  Future<Json> _invoke(Json args) async {
    final callable = FirebaseFunctions.instanceFor(region: 'europe-west1')
        .httpsCallable('attraCall',
            options:
                HttpsCallableOptions(timeout: const Duration(seconds: 12)));
    return Json.from((await callable.call(args)).data as Map);
  }

  @override
  Future<CallView> send(String id, String action, int version,
      {int at = 0, bool video = false, bool peer = false}) async {
    if (peer) throw StateError('Solo puedes responder por ti.');
    return CallView(await _invoke({
      'matchId': id,
      'action': action,
      'version': version,
      if (action == 'propose') ...{'at': at, 'video': video}
    }));
  }

  @override
  Future<Map<String, CallView>> inbox() async {
    final r = await _invoke({'action': 'inbox'});
    return {
      for (final e in Json.from(r['calls'] as Map).entries)
        e.key: CallView(Json.from(e.value as Map))
    };
  }

  @override
  Future<RoomKey> credentials(String id, int version) async {
    final r =
        await _invoke({'matchId': id, 'action': 'token', 'version': version});
    return (url: r['url'] as String, token: r['token'] as String);
  }
}
