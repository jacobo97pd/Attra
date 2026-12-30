import 'package:flutter/material.dart';

import 'attra_image.dart';

const violet = Color(0xFFB39FFF);
const night = Color(0xFF0D0C13);

class VioletTitle extends StatelessWidget {
  const VioletTitle(this.text, {super.key, this.size = 37, this.white = false});
  final String text;
  final double size;
  final bool white;

  @override
  Widget build(BuildContext context) => FittedBox(
        fit: BoxFit.scaleDown,
        alignment: Alignment.centerLeft,
        child: Text.rich(
            TextSpan(text: text, children: [
              if (!text.endsWith('?') &&
                  !text.endsWith('!') &&
                  !text.endsWith('.'))
                const TextSpan(text: '.', style: TextStyle(color: violet)),
            ]),
            semanticsLabel: text,
            maxLines: 1,
            style: TextStyle(
              fontSize: size,
              height: 1.15,
              letterSpacing: -1.5,
              fontWeight: FontWeight.w900,
              color: white ? Colors.white : null,
            )),
      );
}

class VioletCircle extends StatelessWidget {
  const VioletCircle(this.icon, this.label, this.action,
      {super.key, this.selected = false, this.size = 48});
  final IconData icon;
  final String label;
  final VoidCallback? action;
  final bool selected;
  final double size;

  @override
  Widget build(BuildContext context) => SizedBox.square(
        dimension: size,
        child: IconButton(
          tooltip: label,
          onPressed: action,
          style: IconButton.styleFrom(
            shape: const CircleBorder(side: BorderSide(color: Colors.white24)),
            foregroundColor: selected ? night : Colors.white,
            disabledForegroundColor: Colors.white54,
            disabledBackgroundColor: const Color(0x70242231),
            backgroundColor: selected ? violet : const Color(0xAA292733),
          ),
          icon: Icon(icon, size: size * .5),
        ),
      );
}

ButtonStyle violetButton() => FilledButton.styleFrom(
      backgroundColor: violet,
      foregroundColor: night,
      minimumSize: const Size(0, 56),
      padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 13),
      textStyle: const TextStyle(
          fontSize: 18, fontWeight: FontWeight.w800, height: 1.15),
      shape: const StadiumBorder(),
    );

class VioletPhoto extends StatelessWidget {
  const VioletPhoto(this.url, this.name, {super.key});
  final String? url;
  final String name;

  @override
  Widget build(BuildContext context) => Stack(fit: StackFit.expand, children: [
        AttraImage(
            url: url,
            fallbackInitial: name,
            alignment: const Alignment(0, -.60)),
        const DecoratedBox(
            decoration: BoxDecoration(
                gradient: LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          stops: [0, .28, .50, .78, 1],
          colors: [
            Color(0x8B000008),
            Colors.transparent,
            Colors.transparent,
            Color(0x87080711),
            Color(0xFA09080D)
          ],
        ))),
      ]);
}

class VioletName extends StatelessWidget {
  const VioletName(this.name, this.age, {super.key, this.verified = false});
  final String name;
  final int? age;
  final bool verified;
  @override
  Widget build(BuildContext context) => Row(children: [
        Flexible(
            child: Text.rich(
                TextSpan(text: name, children: [
                  if (age != null)
                    TextSpan(
                        text: ', $age',
                        style: const TextStyle(fontWeight: FontWeight.w300)),
                ]),
                style: const TextStyle(
                    color: Colors.white,
                    fontSize: 34,
                    letterSpacing: -.9,
                    height: 1.2,
                    fontWeight: FontWeight.w900),
                maxLines: 1,
                overflow: TextOverflow.ellipsis)),
        if (verified)
          const Padding(
              padding: EdgeInsets.only(left: 6),
              child: Icon(Icons.verified_rounded,
                  color: violet, semanticLabel: 'Perfil verificado')),
      ]);
}

class VioletDock extends StatelessWidget {
  const VioletDock(
      {super.key,
      required this.destinations,
      required this.selectedIndex,
      required this.onDestinationSelected});
  final List<NavigationDestination> destinations;
  final int selectedIndex;
  final ValueChanged<int> onDestinationSelected;
  @override
  Widget build(BuildContext context) => SafeArea(
        top: false,
        minimum: const EdgeInsets.fromLTRB(21, 8, 21, 10),
        child: Container(
          padding: const EdgeInsets.symmetric(vertical: 7),
          decoration: BoxDecoration(
              gradient: const LinearGradient(
                  begin: Alignment.topLeft,
                  end: Alignment.bottomRight,
                  colors: [Color(0xFF2A2933), Color(0xFF1F1E27)]),
              borderRadius: BorderRadius.circular(60),
              border: Border.all(color: Colors.white24)),
          child: Row(children: [
            for (int i = 0; i < destinations.length; i++)
              Expanded(
                  child: Center(
                      heightFactor: 1,
                      child: Semantics(
                        selected: selectedIndex == i,
                        child: IconButton(
                          key: ValueKey<String>('violet-tab-$i'),
                          tooltip: destinations[i].label,
                          style: IconButton.styleFrom(
                            shape: const CircleBorder(),
                            minimumSize: const Size.square(48),
                            backgroundColor: selectedIndex == i
                                ? violet
                                : Colors.transparent,
                            foregroundColor:
                                selectedIndex == i ? night : Colors.white,
                          ),
                          onPressed: () => onDestinationSelected(i),
                          iconSize: 27,
                          icon: selectedIndex == i
                              ? destinations[i].selectedIcon ??
                                  destinations[i].icon
                              : destinations[i].icon,
                        ),
                      ))),
          ]),
        ),
      );
}

class VioletMatch extends StatelessWidget {
  const VioletMatch({
    super.key,
    required this.name,
    required this.me,
    required this.them,
    required this.reason,
    required this.close,
    this.propose,
    // Compatibilidad de construcción. No se invocan acciones de mensajería.
    VoidCallback? write,
    VoidCallback? voice,
  });

  final String name;
  final String? me;
  final String? them;
  final String reason;
  final VoidCallback close;
  final VoidCallback? propose;

  @override
  Widget build(BuildContext context) => Scaffold(
        backgroundColor: night,
        body: Stack(fit: StackFit.expand, children: [
          FractionallySizedBox(
            alignment: Alignment.topCenter,
            heightFactor: .69,
            child: Stack(fit: StackFit.expand, children: [
              for (final left in [true, false])
                ClipPath(
                    clipper: _SplitClipper(left),
                    child: Align(
                      alignment:
                          left ? Alignment.centerLeft : Alignment.centerRight,
                      child: FractionallySizedBox(
                          widthFactor: .64,
                          heightFactor: 1,
                          child: AttraImage(
                              url: left ? me : them,
                              alignment: const Alignment(0, -.46),
                              fallbackInitial: left ? 'Tú' : name)),
                    )),
              const IgnorePointer(child: CustomPaint(painter: _Seam())),
              const DecoratedBox(
                  decoration: BoxDecoration(
                      gradient: LinearGradient(
                begin: Alignment.topCenter,
                end: Alignment.bottomCenter,
                stops: [0, .28, .66, 1],
                colors: [
                  Colors.black54,
                  Colors.transparent,
                  Colors.transparent,
                  night
                ],
              ))),
              const Align(
                  alignment: Alignment(-.12, .33),
                  child: CircleAvatar(
                      radius: 24,
                      backgroundColor: violet,
                      child: Icon(Icons.favorite_rounded,
                          color: night, size: 26))),
            ]),
          ),
          SafeArea(
              child: Column(children: [
            Padding(
                padding: const EdgeInsets.fromLTRB(14, 6, 14, 0),
                child: Stack(alignment: Alignment.center, children: [
                  const VioletTitle('attra', white: true, size: 40),
                  Align(
                      alignment: Alignment.centerRight,
                      child: VioletCircle(Icons.close, 'Cerrar', close)),
                ])),
            const Spacer(),
            Flexible(
                flex: 2,
                child: Align(
                    alignment: Alignment.bottomCenter,
                    child: SingleChildScrollView(
                        child: Container(
                      constraints: const BoxConstraints(maxWidth: 540),
                      padding: const EdgeInsets.fromLTRB(20, 54, 20, 10),
                      decoration: const BoxDecoration(
                          gradient: LinearGradient(
                              begin: Alignment.topCenter,
                              end: Alignment.bottomCenter,
                              stops: [
                            0,
                            .3,
                            1
                          ],
                              colors: [
                            Colors.transparent,
                            Color(0xD60D0C13),
                            night
                          ])),
                      child: Column(children: [
                        const VioletTitle('Es un match', size: 58, white: true),
                        Text('$name y tú os gustáis',
                            textAlign: TextAlign.center,
                            style: const TextStyle(
                                fontSize: 22,
                                color: Colors.white70,
                                height: 1.28)),
                        if (reason.isNotEmpty)
                          Padding(
                              padding: const EdgeInsets.only(top: 10),
                              child: Text(reason,
                                  maxLines: 2,
                                  overflow: TextOverflow.ellipsis,
                                  textAlign: TextAlign.center,
                                  style: const TextStyle(
                                      color: violet,
                                      fontSize: 15,
                                      fontWeight: FontWeight.w600))),
                        if (propose != null) ...[
                          const SizedBox(height: 24),
                          const Text('Voz o vídeo · 3 minutos',
                              textAlign: TextAlign.center,
                              style: TextStyle(
                                  color: Colors.white70, fontSize: 15)),
                          const SizedBox(height: 12),
                          SizedBox(
                              width: double.infinity,
                              child: FilledButton.icon(
                                  key: const ValueKey('match-propose-call'),
                                  style: violetButton(),
                                  onPressed: propose,
                                  icon: const Icon(Icons.phone_outlined,
                                      size: 24),
                                  label: const Text('Proponer llamada',
                                      textAlign: TextAlign.center))),
                        ],
                        const SizedBox(height: 8),
                        TextButton(
                            onPressed: close,
                            child: const Text('Seguir descubriendo',
                                textAlign: TextAlign.center,
                                style: TextStyle(
                                    fontSize: 16, color: Colors.white))),
                      ]),
                    )))),
          ])),
        ]),
      );
}

class _SplitClipper extends CustomClipper<Path> {
  const _SplitClipper(this.left);
  final bool left;
  @override
  Path getClip(Size size) {
    final edge = left ? 0.0 : size.width;
    return Path()
      ..moveTo(edge, 0)
      ..lineTo(size.width * .58, 0)
      ..lineTo(size.width * .37, size.height)
      ..lineTo(edge, size.height)
      ..close();
  }

  @override
  bool shouldReclip(_SplitClipper oldClipper) => left != oldClipper.left;
}

class _Seam extends CustomPainter {
  const _Seam();
  @override
  void paint(Canvas canvas, Size size) => canvas.drawLine(
      Offset(size.width * .58, 0),
      Offset(size.width * .37, size.height),
      Paint()
        ..color = violet
        ..strokeWidth = 1.6);
  @override
  bool shouldRepaint(_Seam oldDelegate) => false;
}

// Solo la vista de iPhone en el navegador necesita reservar espacio artificial.
Widget violetViewport(BuildContext context, Widget child) {
  if (Uri.base.queryParameters['marco'] != '1') return child;
  final mq = MediaQuery.of(context);
  const inset = EdgeInsets.only(top: 54, bottom: 29);
  return MediaQuery(
    data: mq.copyWith(
        viewPadding: inset,
        padding: inset.copyWith(
            bottom: mq.viewInsets.bottom > 0 ? 0 : inset.bottom)),
    child: Theme(
        data: Theme.of(context).copyWith(platform: TargetPlatform.iOS),
        child: child),
  );
}
