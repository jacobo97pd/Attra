// Exclusivo de main_iphone.dart. El portal real no ofrece acciones en nombre de otra persona.
import 'call_service.dart';

class LocalCalls extends CallService {
  LocalCalls({bool seed = false, DateTime Function()? clock})
      : _clock = clock ?? DateTime.now {
    if (seed) {
      _states['me_p5'] = {
        'phase': 'offered',
        'version': 1,
        'proposer': 'p5',
        'at': _now,
        'video': false
      };
      _states['me_p7'] = {
        'phase': 'accepted',
        'version': 1,
        'proposer': 'me',
        'at': _now + 3600000,
        'video': true
      };
    }
  }
  final DateTime Function() _clock;
  int _offset = 0;
  int get _now => _clock().millisecondsSinceEpoch + _offset;
  final Map<String, Json> _states = {};
  final Map<String, Map<String, bool>> _votes = {};
  @override
  bool get local => true;
  @override
  Future<RoomKey> credentials(String id, int version) =>
      throw UnsupportedError('Modo de prueba');

  @override
  Future<Map<String, CallView>> inbox() async {
    return {
      for (final id in _states.keys.toList()) id: await send(id, 'read', 0)
    };
  }

  @override
  Future<CallView> send(String id, String action, int version,
      {int at = 0, bool video = false, bool peer = false}) async {
    if (!id.startsWith('me_p')) throw StateError('Match de prueba no válido.');
    final who = peer ? id.substring(3) : 'me';
    var data = _states.putIfAbsent(id, () => {'version': 0, 'phase': 'idle'});
    final now = _now;
    void require(bool ok) {
      if (!ok) throw StateError('La propuesta ha cambiado.');
    }

    final votes = _votes.putIfAbsent(id, () => {});
    if (data['phase'] == 'active' && now >= (data['endsAt'] as int)) {
      data['phase'] = 'decision';
      data['endsAt'] = 0;
      data['extensions'] = <String>[];
      data['ready'] = <String>[];
    }
    if (['offered', 'accepted'].contains(data['phase']) &&
        now > (data['at'] as int) + 600000) {
      data = {'phase': 'idle', 'version': data['version']};
    }
    final view = CallView(data);
    if (action != 'read') require(version == view.version);
    switch (action) {
      case 'read':
        break;
      case 'propose':
        require(view.canPropose &&
            (view.phase != 'offered' || view.proposer != who) &&
            (at == 0 || at > now));
        votes.clear();
        data = {
          'phase': 'offered',
          'version': version + 1,
          'video': video,
          'proposer': who,
          'at': at == 0 ? now : at
        };
      case 'accept':
        require(view.phase == 'offered' && who != view.proposer);
        data['phase'] = 'accepted';
      case 'decline':
        require(view.phase == 'offered' && who != view.proposer);
        data = {'phase': 'idle', 'version': version};
      case 'cancel':
        require(view.phase == 'accepted' ||
            (view.phase == 'offered' && who == view.proposer));
        data = {'phase': 'idle', 'version': version};
      case 'advance':
        require(view.phase == 'accepted' && view.at > now);
        _offset += view.at - now;
      case 'join':
        require(view.phase == 'accepted' && view.at <= now);
        final ready = {if ((data['readyUntil'] ?? 0) > now) ...view.ready, who};
        data['ready'] = ready.toList();
        data['readyUntil'] = now + 90000;
        if (ready.length == 2) {
          data['phase'] = 'active';
          data['endsAt'] = now + 180000;
        }
      case 'extend':
        require(view.phase == 'active' && !view.extensions.contains(who));
        final ext = [...view.extensions, who];
        data['extensions'] = ext;
        if (ext.length == 2) {
          data['endsAt'] = view.endsAt + 180000;
          data['extensions'] = <String>[];
        }
      case 'leave':
        require(view.phase == 'active' || view.phase == 'decision');
        data['phase'] = 'decision';
        data['endsAt'] = 0;
        data['extensions'] = <String>[];
        data['ready'] = <String>[];
      case 'voteYes':
      case 'voteNo':
        require(view.phase == 'decision' && !votes.containsKey(who));
        votes[who] = action == 'voteYes';
        if (votes.length == 2) {
          data['phase'] = votes.values.every((v) => v) ? 'continued' : 'closed';
        }
      default:
        throw StateError('Acción no disponible');
    }
    if (data['phase'] == 'accepted' && (data['readyUntil'] ?? 0) <= now) {
      data['ready'] = <String>[];
    }
    _states[id] = data;
    return CallView({...data, 'voted': votes.containsKey('me'), 'now': _now});
  }
}
