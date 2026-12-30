import 'package:flutter/material.dart';

import '../domain/connection_samples.dart';

/// Solo compara información compartida por ambas personas.
class AiCompatibilityScreen extends StatelessWidget {
  const AiCompatibilityScreen({
    super.key,
    this.otherName,
    this.myInterests = const <String>[],
    this.theirInterests = const <String>[],
    this.myIntent = '',
    this.theirIntent = '',
  });

  final String? otherName;
  final List<String> myInterests;
  final List<String> theirInterests;
  final String myIntent;
  final String theirIntent;

  @override
  Widget build(BuildContext context) {
    final CompatibilityResult r = ConnectionSamples.compatibility(
      myInterests: myInterests,
      theirInterests: theirInterests,
      myIntent: myIntent,
      theirIntent: theirIntent,
    );
    final String who = (otherName ?? '').trim();

    return Scaffold(
      appBar: AppBar(title: const Text('En común')),
      body: ListView(padding: const EdgeInsets.all(20), children: [
        if (who.isNotEmpty)
          Text('Tú y $who', style: Theme.of(context).textTheme.headlineSmall),
        if (r.reasons.isEmpty)
          const Text(
              'Aún no hay coincidencias que mostrar. Puedes empezar por una pregunta sobre el perfil.'),
        for (final reason in r.reasons)
          ListTile(
              leading: const Icon(Icons.interests_outlined),
              title: Text(reason)),
      ]),
    );
  }
}
