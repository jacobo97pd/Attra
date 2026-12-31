import 'package:flutter/material.dart';

import '../../../theme/app_theme.dart';
import '../../../widgets/attra_states.dart';
import '../../../widgets/attra_violet.dart';
import '../../profile/domain/profile_state.dart';
import '../../profile/presentation/intro_media_view.dart';

/// Solo usa los datos públicos del perfil. Las preferencias viven fuera de la vista.
class VioletCover extends StatefulWidget {
  const VioletCover(
      {super.key,
      required this.person,
      this.shared = const [],
      required this.onLike,
      required this.onPass,
      required this.details,
      required this.onSafety,
      required this.onPrompt,
      required this.onExpand,
      this.onSuperLike,
      required this.header,
      this.distance = '',
      this.likedMe = false,
      this.busy = false});

  final SeedProfile person;
  final List<String> shared;
  final Widget header;
  final WidgetBuilder details;
  final VoidCallback onLike;
  final VoidCallback onSafety;
  final VoidCallback onPass;
  final VoidCallback onExpand;
  final VoidCallback? onSuperLike;
  final ValueChanged<PublicPrompt> onPrompt;
  final String distance;
  final bool likedMe;
  final bool busy;

  @override
  State<VioletCover> createState() => _VioletCoverState();
}

class _VioletCoverState extends State<VioletCover> {
  int index = 0;
  bool expanded = false;
  SeedProfile get p => widget.person;
  List<String> get photos =>
      <String>{p.primaryPhotoUrl, ...p.galleryUrls}.toList();
  String get place =>
      [p.city, widget.distance].where((s) => s.isNotEmpty).join(' · ');

  void toggle() {
    if (!expanded) widget.onExpand();
    setState(() => expanded = !expanded);
  }

  Future<void> _confirmSuperLike() async {
    final person = p;
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (dialog) => AlertDialog(
        icon: const Icon(Icons.star_rounded, color: violet, size: 40),
        title: const Text('Enviar un Super Like'),
        content: Text(
            'Tienes uno gratis a la semana. ¿Quieres usarlo con ${person.displayName}?'),
        actions: [
          TextButton(
              onPressed: () => Navigator.pop(dialog, false),
              child: const Text('Cancelar')),
          FilledButton(
            style: FilledButton.styleFrom(
                backgroundColor: violet, foregroundColor: Colors.black),
            onPressed: () => Navigator.pop(dialog, true),
            child: const Text('Enviar Super Like'),
          ),
        ],
      ),
    );
    if (confirmed == true && mounted && !widget.busy && p.id == person.id) {
      widget.onSuperLike?.call();
    }
  }

  Widget photo({bool full = false}) {
    final urls = photos;
    final i = index.clamp(0, urls.length - 1).toInt();
    return Stack(fit: StackFit.expand, children: [
      AnimatedSwitcher(
          duration: MediaQuery.disableAnimationsOf(context)
              ? Duration.zero
              : const Duration(milliseconds: 180),
          child: VioletPhoto(urls[i], p.displayName, key: ValueKey(urls[i]))),
      Positioned.fill(
          child: Row(children: [
        for (final step in [-1, 1])
          Expanded(
              child: Semantics(
            button: true,
            label: urls.length == 1
                ? 'Ver perfil'
                : (step < 0 ? 'Foto anterior' : 'Foto siguiente'),
            child: GestureDetector(
                behavior: HitTestBehavior.opaque,
                onTap: urls.length == 1
                    ? toggle
                    : () => setState(() => index = (i + step) % urls.length)),
          )),
      ])),
      if (full) Positioned(left: 0, right: 0, bottom: 32, child: dots()),
    ]);
  }

  Widget dots() => Semantics(
      liveRegion: true,
      label: 'Foto ${index + 1} de ${photos.length}',
      child: Row(
          mainAxisSize: MainAxisSize.min,
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            if (photos.length > 1)
              for (int i = 0; i < photos.length; i++)
                AnimatedContainer(
                    duration: MediaQuery.disableAnimationsOf(context)
                        ? Duration.zero
                        : const Duration(milliseconds: 170),
                    margin: const EdgeInsets.only(right: 8),
                    width: i == index ? 24 : 6,
                    height: 5,
                    decoration: BoxDecoration(
                        color: i == index ? Colors.white : Colors.white54,
                        borderRadius: BorderRadius.circular(4))),
          ]));

  Widget info() =>
      Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        if (widget.likedMe)
          Align(
            alignment: Alignment.centerLeft,
            child: Container(
              margin: const EdgeInsets.only(bottom: 3),
              padding: const EdgeInsets.symmetric(vertical: 5, horizontal: 10),
              decoration: BoxDecoration(
                color: const Color(0xd01c182a),
                border: Border.all(color: violet.withValues(alpha: .38)),
                borderRadius: BorderRadius.circular(40),
              ),
              child: const Row(mainAxisSize: MainAxisSize.min, children: [
                Icon(Icons.favorite_rounded, color: violet, size: 15),
                SizedBox(width: 6),
                Flexible(
                    child: Text('Le gustas',
                        style: TextStyle(
                            color: Color(0xffccbcff),
                            fontSize: 14,
                            fontWeight: FontWeight.w700))),
              ]),
            ),
          ),
        Row(children: [
          Expanded(
              child: VioletName(p.displayName, p.age, verified: p.verified)),
          if (!expanded)
            VioletCircle(Icons.keyboard_arrow_up, 'Ver perfil', toggle)
          else if (widget.onSuperLike != null)
            VioletCircle(Icons.star_outline_rounded, 'Super Like',
                widget.busy ? null : _confirmSuperLike),
        ]),
        Wrap(spacing: 14, runSpacing: 4, children: [
          if (place.isNotEmpty) label(Icons.location_on_outlined, place),
          if (expanded && p.jobTitle.isNotEmpty)
            label(Icons.work_outline, p.jobTitle),
        ]),
        if (p.bio.isNotEmpty && (!expanded || p.profilePrompts.isEmpty))
          Padding(
              padding: const EdgeInsets.only(top: 6),
              child: Text(p.bio,
                  style: const TextStyle(fontSize: 16, color: Colors.white),
                  maxLines: expanded ? 6 : 2,
                  overflow: TextOverflow.ellipsis)),
      ]);

  Widget label(IconData icon, String text) =>
      Row(mainAxisSize: MainAxisSize.min, children: [
        Icon(icon, size: 17, color: Colors.white),
        const SizedBox(width: 4),
        Flexible(
            child: Text(text,
                style: const TextStyle(fontSize: 15, color: Colors.white))),
      ]);

  Widget actions() => Row(children: [
        VioletCircle(Icons.close, 'Pasar', widget.busy ? null : widget.onPass,
            size: 58, key: const ValueKey<String>('feed-pass-profile-button')),
        const SizedBox(width: 10),
        if (expanded)
          Expanded(
              child: FilledButton.icon(
                  style: violetButton(),
                  onPressed: widget.busy ? null : widget.onLike,
                  icon: const Icon(Icons.favorite),
                  label: const Text('Me gusta', textAlign: TextAlign.center)))
        else ...[
          Expanded(
              child: p.introAudio != null && p.introAudio!.url.isNotEmpty
                  ? IntroAudioPlayer(
                      key: ValueKey(p.introAudio!.url),
                      audio: p.introAudio!,
                      compact: true)
                  : OutlinedButton(
                      style: OutlinedButton.styleFrom(
                          foregroundColor: Colors.white,
                          padding: const EdgeInsets.symmetric(
                              horizontal: 10, vertical: 12),
                          backgroundColor: const Color(0x9834323D),
                          shape: const StadiumBorder(),
                          minimumSize: const Size(0, 56),
                          side: const BorderSide(color: Colors.white38)),
                      onPressed: toggle,
                      child: const Text('Ver perfil',
                          textAlign: TextAlign.center,
                          style: TextStyle(
                              fontSize: 16, fontWeight: FontWeight.w700)))),
          const SizedBox(width: 10),
          VioletCircle(
              Icons.favorite, 'Me gusta', widget.busy ? null : widget.onLike,
              selected: true, size: 58),
        ],
      ]);

  Widget? _interestIcon(String interest) {
    final icon = switch (interest.toLowerCase().trim()) {
      'café' => Icons.local_cafe_outlined,
      'vinilos' => Icons.album_outlined,
      'fotografía' => Icons.photo_camera_outlined,
      'cine' => Icons.movie_outlined,
      'viajes' => Icons.flight_takeoff_rounded,
      'senderismo' => Icons.hiking_outlined,
      'conciertos' => Icons.music_note_outlined,
      'lectura' => Icons.menu_book_outlined,
      'gastronomía' => Icons.restaurant_outlined,
      _ => null,
    };
    return icon == null ? null : Icon(icon, size: 18, color: Colors.white);
  }

  Widget sheet(BuildContext context) => Scaffold(
        backgroundColor: night,
        body: Stack(children: [
          ListView(padding: EdgeInsets.zero, children: [
            SizedBox(
                height: MediaQuery.sizeOf(context).height * .5,
                child: photo(full: true)),
            Transform.translate(
                offset: const Offset(0, -22),
                child: Container(
                  decoration: const BoxDecoration(
                      color: night,
                      borderRadius:
                          BorderRadius.vertical(top: Radius.circular(30))),
                  padding:
                      const EdgeInsets.symmetric(horizontal: 20, vertical: 12),
                  child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        const Center(
                            child: SizedBox(
                                width: 34,
                                child: Divider(
                                    thickness: 4, color: Colors.white38))),
                        info(),
                        const SizedBox(height: 14),
                        Wrap(spacing: 7, runSpacing: 6, children: [
                          for (final interest in p.interests.take(5))
                            Chip(
                                avatar: _interestIcon(interest),
                                backgroundColor: night,
                                side: const BorderSide(color: Colors.white38),
                                shape: const StadiumBorder(),
                                label: Text(interest,
                                    style:
                                        const TextStyle(color: Colors.white))),
                        ]),
                        if (widget.shared.isNotEmpty)
                          Padding(
                              padding: const EdgeInsets.only(top: 10),
                              child: Text(
                                  'En común · ${widget.shared.join(" · ")}',
                                  style: const TextStyle(
                                      color: violet,
                                      fontSize: 15,
                                      fontWeight: FontWeight.w600))),
                        for (final prompt in p.profilePrompts) ...[
                          const Divider(height: 26, color: Colors.white30),
                          Text(prompt.question,
                              style: const TextStyle(
                                  fontWeight: FontWeight.w700,
                                  fontSize: 18,
                                  color: violet)),
                          const SizedBox(height: 8),
                          Text(prompt.answer,
                              style: const TextStyle(
                                  fontSize: 22,
                                  height: 1.25,
                                  color: Colors.white)),
                        ],
                        TextButton(
                            onPressed: () => Navigator.of(context).push(
                                MaterialPageRoute<void>(
                                    builder: widget.details)),
                            child: const Text('Ver todos los detalles y fotos',
                                style: TextStyle(color: violet))),
                      ]),
                )),
          ]),
          SafeArea(
              child: Padding(
                  padding: const EdgeInsets.all(14),
                  child: Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        VioletCircle(
                            Icons.keyboard_arrow_down, 'Volver', toggle),
                        VioletCircle(Icons.more_horiz, 'Reportar o bloquear',
                            widget.onSafety),
                      ]))),
        ]),
        bottomNavigationBar: SafeArea(
            top: false,
            child: Padding(
                padding: const EdgeInsets.fromLTRB(18, 8, 18, 14),
                child: actions())),
      );

  @override
  Widget build(BuildContext context) => expanded
      ? sheet(context)
      : Stack(fit: StackFit.expand, children: [
          photo(),
          LayoutBuilder(
              builder: (context, box) => Align(
                  alignment: Alignment.bottomCenter,
                  child: ConstrainedBox(
                      constraints: BoxConstraints(
                          maxHeight: (box.maxHeight -
                                  MediaQuery.paddingOf(context).top -
                                  96)
                              .clamp(0, box.maxHeight)
                              .toDouble()),
                      child: SingleChildScrollView(
                        padding: const EdgeInsets.fromLTRB(20, 0, 20, 12),
                        child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              dots(),
                              const SizedBox(height: 8),
                              info(),
                              const SizedBox(height: 18),
                              actions(),
                            ]),
                      )))),
          Positioned(left: 0, right: 0, top: 0, child: widget.header),
        ]);
}

/// La portada mientras llega: mismo encuadre, misma cabecera y los bloques donde
/// irán el nombre y los botones, para que al cargar no se mueva nada.
class VioletCoverSkeleton extends StatelessWidget {
  const VioletCoverSkeleton({super.key, required this.header});

  final Widget header;

  @override
  Widget build(BuildContext context) => Stack(fit: StackFit.expand, children: [
        Semantics(
          label: 'Cargando perfiles',
          liveRegion: true,
          child: ExcludeSemantics(
            // La portada es oscura también con el tema claro.
            child: Theme(
              data: AppTheme.dark,
              child: const Stack(fit: StackFit.expand, children: [
                AttraSkeleton(height: double.infinity, radius: 0),
                DecoratedBox(
                    decoration: BoxDecoration(
                        gradient: LinearGradient(
                            begin: Alignment.topCenter,
                            end: Alignment.bottomCenter,
                            stops: [
                      0,
                      .28,
                      .5,
                      1
                    ],
                            colors: [
                      Color(0x8B000008),
                      Colors.transparent,
                      Colors.transparent,
                      Color(0xFA09080D)
                    ]))),
                Align(
                  alignment: Alignment.bottomCenter,
                  child: Padding(
                    padding: EdgeInsets.fromLTRB(20, 0, 20, 12),
                    child: Column(
                        mainAxisSize: MainAxisSize.min,
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          AttraSkeleton(width: 190, height: 32, radius: 12),
                          SizedBox(height: 14),
                          AttraSkeleton(width: 130, height: 16),
                          SizedBox(height: 28),
                          Row(children: [
                            AttraSkeleton(width: 58, height: 58, radius: 29),
                            SizedBox(width: 10),
                            Expanded(
                                child: AttraSkeleton(height: 56, radius: 28)),
                            SizedBox(width: 10),
                            AttraSkeleton(width: 58, height: 58, radius: 29),
                          ]),
                        ]),
                  ),
                ),
              ]),
            ),
          ),
        ),
        Positioned(left: 0, right: 0, top: 0, child: header),
      ]);
}
