import '../../chat/presentation/chats_screen.dart';
import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';

import '../../../theme/app_colors.dart';
import '../../../theme/attra_colors.dart';
import '../../../theme/app_spacing.dart';
import '../../../widgets/attra_mercury.dart';
import '../../../widgets/attra_badges.dart';
import '../../../widgets/attra_violet.dart';
import '../../chat/data/chat_service.dart';
import '../../profile/data/profile_summary_repository.dart';
import '../../profile/domain/profile_state.dart';
import '../../profile/domain/profile_summary.dart';
import '../../profile/presentation/profile_view_screen.dart';
import '../../spark/data/spark_service.dart';
import '../data/match_service.dart';
import '../domain/like.dart';
import '../domain/match_flow_result.dart';
import '../domain/user_match.dart';
import 'match_created_dialog.dart';
import '../../../widgets/attra_alive.dart';

/// Centro de conexiones con tres bandejas inequívocas:
///  - Recibidos: personas que han dado like al usuario.
///  - Enviados: likes del usuario que siguen pendientes de respuesta.
///  - Matches: conexiones mutuas para proponer una llamada.
///
/// Ver TODAS las personas que te han dado like es la ventaja nº1 de Attra Plus
/// ([canSeeAllLikes]): el paywall la vende, así que aquí se aplica de verdad.
/// Sin plan se muestra la primera como gancho y el resto difuminadas. El
/// porcentaje de compatibilidad sigue siendo una mejora Pro
/// ([showCompatibility]).
class LikesReceivedScreen extends StatefulWidget {
  final ChatsScreen? conversations;
  const LikesReceivedScreen({
    this.conversations,
    super.key,
    required this.currentUid,
    required this.matchService,
    required this.chatService,
    required this.summaries,
    this.showCompatibility = false,
    this.canSeeAllLikes = true,
    this.onUpgrade,
    this.currentUserInterests = const <String>[],
    this.onImproveProfile,
    this.loadProfile,
    this.sparkService,
    this.sparkEnabled = false,
    this.currentUserPhotoUrl,
  });

  final String currentUid;
  final MatchService matchService;
  final ChatService chatService;
  final ProfileSummaryRepository summaries;

  /// Solo la IA Pro muestra el % de compatibilidad en las tarjetas.
  final bool showCompatibility;

  /// Ventaja de Attra Plus. Sin ella, solo se revela el primer like.
  final bool canSeeAllLikes;

  /// Abre el paywall desde el muro de likes bloqueados.
  final VoidCallback? onUpgrade;

  /// Intereses del usuario actual (para estimar afinidad real).
  final List<String> currentUserInterests;

  final VoidCallback? onImproveProfile;

  /// Carga el perfil completo por uid para abrir el visor de solo lectura.
  final Future<SeedProfile?> Function(String uid)? loadProfile;

  /// Attra Spark (opcional). Si está habilitado, el diálogo de match ofrece
  /// "Jugar 5 minutos". Si no, se comporta igual que siempre.
  final SparkService? sparkService;
  final bool sparkEnabled;
  final String? currentUserPhotoUrl;

  @override
  State<LikesReceivedScreen> createState() => _LikesReceivedScreenState();
}

class _LikesReceivedScreenState extends State<LikesReceivedScreen>
    with SingleTickerProviderStateMixin {
  late final TabController _tabs = TabController(length: 3, vsync: this);
  StreamSubscription<List<Like>>? _receivedLikesSub;
  StreamSubscription<List<Like>>? _sentLikesSub;
  StreamSubscription<List<UserMatch>>? _matchesSub;
  List<Like>? _receivedLikes;
  List<Like>? _sentLikes;
  List<UserMatch>? _matches;
  Object? _receivedLikesError;
  Object? _sentLikesError;
  Object? _matchesError;

  @override
  void initState() {
    super.initState();
    _bindStreams();
  }

  @override
  void didUpdateWidget(covariant LikesReceivedScreen oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.currentUid != widget.currentUid ||
        oldWidget.matchService != widget.matchService) {
      _bindStreams(reset: true);
    }
  }

  void _bindStreams({bool reset = false}) {
    unawaited(_receivedLikesSub?.cancel() ?? Future<void>.value());
    unawaited(_sentLikesSub?.cancel() ?? Future<void>.value());
    unawaited(_matchesSub?.cancel() ?? Future<void>.value());
    if (reset && mounted) {
      setState(() {
        _receivedLikes = null;
        _sentLikes = null;
        _matches = null;
        _receivedLikesError = null;
        _sentLikesError = null;
        _matchesError = null;
      });
    } else {
      _receivedLikes = null;
      _sentLikes = null;
      _matches = null;
      _receivedLikesError = null;
      _sentLikesError = null;
      _matchesError = null;
    }
    _receivedLikesSub =
        widget.matchService.observeReceivedLikes(widget.currentUid).listen(
      (List<Like> likes) {
        if (!mounted) return;
        setState(() {
          _receivedLikes = likes;
          _receivedLikesError = null;
        });
      },
      onError: (Object error) {
        if (!mounted) return;
        setState(() => _receivedLikesError = error);
      },
    );
    _sentLikesSub =
        widget.matchService.observeSentLikes(widget.currentUid).listen(
      (List<Like> likes) {
        if (!mounted) return;
        setState(() {
          _sentLikes = likes;
          _sentLikesError = null;
        });
      },
      onError: (Object error) {
        if (!mounted) return;
        setState(() => _sentLikesError = error);
      },
    );
    _matchesSub = widget.matchService.observeMatches(widget.currentUid).listen(
      (List<UserMatch> matches) {
        if (!mounted) return;
        setState(() {
          // Solo matches vivos, también en el contador de la pestaña (ver
          // UserMatch.isOpen). El repositorio ya los filtra; se repite para no
          // depender de qué stream llegue.
          _matches = matches.where((UserMatch m) => m.isOpen).toList();
          _matchesError = null;
        });
      },
      onError: (Object error) {
        if (!mounted) return;
        setState(() => _matchesError = error);
      },
    );
  }

  @override
  void dispose() {
    unawaited(_receivedLikesSub?.cancel() ?? Future<void>.value());
    unawaited(_sentLikesSub?.cancel() ?? Future<void>.value());
    unawaited(_matchesSub?.cancel() ?? Future<void>.value());
    _tabs.dispose();
    super.dispose();
  }

  // El like recíproco retira la tarjeta de la lista antes de que termine el
  // Future. La navegación debe depender de la pantalla, no de esa tarjeta.
  Future<void> _respond(Like like) async {
    try {
      final MatchFlowResult result =
          await widget.matchService.sendLike(like.fromUid);
      if (!mounted) return;
      switch (result.outcome) {
        case MatchOutcome.matched:
          final ProfileSummary other =
              await widget.summaries.fetch(like.fromUid);
          if (!mounted) return;
          final String matchId = result.matchId ?? result.chatId ?? '';
          await showMatchCreatedDialog(
            context,
            name: other.displayName,
            photoUrl: other.photoUrl,
            hasAttra: like.type.isAttra,
            currentUserPhotoUrl: widget.currentUserPhotoUrl,
            sharedInterests: _sharedInterests(other.interests),
            onOpenChat: matchId.isEmpty || widget.conversations == null
                ? null
                : () => _proposeCall(context, matchId, other),
          );
          return;
        case MatchOutcome.liked:
          _showFeedback(context, 'Like enviado.');
          return;
        case MatchOutcome.alreadyLiked:
          _showFeedback(context, 'Ya habías enviado un like a esta persona.');
          return;
        case MatchOutcome.limitReached:
          _showFeedback(
              context, 'Has alcanzado el límite de likes de hoy (25).');
          return;
        case MatchOutcome.blocked:
          _showFeedback(context, 'No puedes interactuar con este perfil.');
          return;
        case MatchOutcome.insufficientAttras:
          _showFeedback(context, 'Ya usaste tu Super Like semanal');
          return;
        case MatchOutcome.error:
          _showFeedback(context, 'No se pudo enviar el like.');
          return;
      }
    } on MatchServiceException catch (e) {
      if (!mounted) return;
      _showFeedback(context, e.message);
    } on Exception {
      if (!mounted) return;
      _showFeedback(context, 'No se pudo enviar el like.');
    }
  }

  void _showFeedback(BuildContext context, String message) {
    if (!context.mounted) return;
    ScaffoldMessenger.of(context)
        .showSnackBar(SnackBar(content: Text(message)));
  }

  void _proposeCall(
      BuildContext context, String matchId, ProfileSummary other) {
    if (!mounted || !context.mounted || matchId.isEmpty) return;
    widget.conversations?.openThread(context, matchId, other);
  }

  /// Abre en solo lectura el perfil asociado a una conexión.
  Future<void> _openProfile(String uid) async {
    final Future<SeedProfile?> Function(String uid)? loader =
        widget.loadProfile;
    if (loader == null) return;
    final NavigatorState nav = Navigator.of(context);
    SeedProfile? profile;
    try {
      profile = await loader(uid);
    } catch (_) {
      profile = null;
    }
    if (!mounted) return;
    if (profile == null) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('No se pudo cargar el perfil.')),
      );
      return;
    }
    nav.push(MaterialPageRoute<void>(
      builder: (_) => ProfileViewScreen(
        profile: profile!,
        matchService: widget.matchService,
      ),
    ));
  }

  Future<void> _discard(BuildContext context, Like like) async {
    try {
      await widget.matchService.passProfile(like.fromUid);
      if (!context.mounted) return;
      _showFeedback(context, 'Like descartado.');
    } on MatchServiceException catch (error) {
      if (!context.mounted) return;
      _showFeedback(context, error.message);
    } on Exception {
      if (!context.mounted) return;
      _showFeedback(context, 'No se pudo descartar este like.');
    }
  }

  /// Intereses en común con el usuario actual (case-insensitive, máx. 6).
  List<String> _sharedInterests(List<String> other) {
    if (other.isEmpty || widget.currentUserInterests.isEmpty) {
      return const <String>[];
    }
    final Set<String> mine =
        widget.currentUserInterests.map((String s) => s.toLowerCase()).toSet();
    return other
        .where((String s) => mine.contains(s.toLowerCase()))
        .take(6)
        .toList(growable: false);
  }

  int? _sharedCount(ProfileSummary other) {
    final count = _sharedInterests(other.interests)
        .map((e) => e.toLowerCase())
        .toSet()
        .length;
    return count == 0 ? null : count;
  }

  SliverGridDelegateWithFixedCrossAxisCount _gridDelegateFor(double width) {
    final double scale = MediaQuery.textScalerOf(context).scale(17) / 17;
    final int columns = scale > 1.4 || width < 330 ? 1 : (width >= 620 ? 3 : 2);
    final double gap = width < 380 ? AppSpacing.sm : AppSpacing.md;
    final double tileWidth = (width - (columns - 1) * gap) / columns;
    return SliverGridDelegateWithFixedCrossAxisCount(
      crossAxisCount: columns,
      crossAxisSpacing: gap,
      mainAxisSpacing: gap,
      mainAxisExtent: tileWidth * .90 + 235 * scale,
    );
  }

  @override
  Widget build(BuildContext context) {
    return Column(
      children: <Widget>[
        _LikesTabBar(
          controller: _tabs,
          receivedCount: _receivedLikes?.length ?? 0,
          sentCount: _sentLikes?.length ?? 0,
          mutualCount: _matches?.length ?? 0,
        ),
        Expanded(
          child: TabBarView(
            controller: _tabs,
            children: <Widget>[
              _receivedTab(),
              _sentTab(),
              _mutualTab(),
            ],
          ),
        ),
      ],
    );
  }

  // ── Pestaña 1: likes recibidos ───────────────────────────────────────────
  Widget _receivedTab() {
    final Object? error = _receivedLikesError;
    if (error != null) {
      return _LikesLoadError(onRetry: () => _bindStreams(reset: true));
    }
    final List<Like>? currentLikes = _receivedLikes;
    if (currentLikes == null) {
      return const Center(child: AttraWaiting());
    }
    final List<Like> likes = currentLikes;
    if (likes.isEmpty) {
      return const _LikesEmpty(
        piece: MercuryPiece.corazon,
        title: 'Sin likes todavía',
        subtitle: 'Cuando alguien te dé like, aparecerá aquí en grande.',
      );
    }

    return CustomScrollView(
      slivers: <Widget>[
        SliverPadding(
            padding: const EdgeInsets.all(12),
            sliver: SliverToBoxAdapter(
                child: Center(
                    child: ConstrainedBox(
                        constraints: const BoxConstraints(maxWidth: 560),
                        child: ConstrainedBox(
                            constraints: const BoxConstraints(minHeight: 338),
                            child: _LikeGridCard(
                              like: likes.first,
                              summaries: widget.summaries,
                              showCompatibility: widget.showCompatibility,
                              compatibilityOf: (ProfileSummary s) =>
                                  _sharedCount(s),
                              onRespond: () => _respond(likes.first),
                              onDiscard: () => _discard(context, likes.first),
                              onTap: widget.loadProfile == null
                                  ? null
                                  : () => _openProfile(likes.first.fromUid),
                            )))))),
        SliverPadding(
          padding: const EdgeInsets.fromLTRB(
              AppSpacing.lg, 0, AppSpacing.lg, AppSpacing.lg),
          sliver: SliverLayoutBuilder(
            builder: (BuildContext context, SliverConstraints constraints) {
              return SliverGrid(
                gridDelegate: _gridDelegateFor(constraints.crossAxisExtent),
                delegate: SliverChildBuilderDelegate(
                  (BuildContext context, int i) {
                    final Like like = likes[i + 1];
                    // Ventaja Plus: sin plan solo se revela el primero.
                    final bool locked = !widget.canSeeAllLikes;
                    if (locked) {
                      return _LockedLikeCard(onUpgrade: widget.onUpgrade);
                    }
                    return _LikeGridCard(
                      like: like,
                      summaries: widget.summaries,
                      showCompatibility: widget.showCompatibility,
                      compatibilityOf: (ProfileSummary s) => _sharedCount(s),
                      onRespond: () => _respond(like),
                      onDiscard: () => _discard(context, like),
                      onTap: widget.loadProfile == null
                          ? null
                          : () => _openProfile(like.fromUid),
                    );
                  },
                  childCount: likes.length - 1,
                ),
              );
            },
          ),
        ),
        if (!widget.canSeeAllLikes && likes.length > 1)
          SliverPadding(
            padding: const EdgeInsets.fromLTRB(
                AppSpacing.lg, 0, AppSpacing.lg, AppSpacing.md),
            sliver: SliverToBoxAdapter(
              child: _UnlockLikesBanner(
                hiddenCount: likes.length - 1,
                onUpgrade: widget.onUpgrade,
              ),
            ),
          ),
        SliverPadding(
          padding: const EdgeInsets.fromLTRB(
              AppSpacing.lg, 0, AppSpacing.lg, AppSpacing.xl),
          sliver: SliverToBoxAdapter(
            child: _ImproveProfileBanner(onImprove: widget.onImproveProfile),
          ),
        ),
      ],
    );
  }

  // ── Pestaña 2: likes enviados pendientes ─────────────────────────────────
  Widget _sentTab() {
    final Object? error = _sentLikesError;
    if (error != null) {
      return _LikesLoadError(onRetry: () => _bindStreams(reset: true));
    }
    final List<Like>? currentLikes = _sentLikes;
    if (currentLikes == null) {
      return const Center(child: AttraWaiting());
    }
    final List<Like> likes = currentLikes;
    if (likes.isEmpty) {
      return const _LikesEmpty(
        piece: MercuryPiece.corazon,
        title: 'No tienes likes pendientes',
        subtitle:
            'Los perfiles a los que des like aparecerán aquí hasta que haya match.',
      );
    }

    return CustomScrollView(
      slivers: <Widget>[
        SliverPadding(
          padding: const EdgeInsets.fromLTRB(
              AppSpacing.lg, AppSpacing.md, AppSpacing.lg, AppSpacing.sm),
          sliver: SliverToBoxAdapter(
            child: Text(
              '${likes.length} ${likes.length == 1 ? "like enviado" : "likes enviados"} esperando respuesta',
              style: Theme.of(context).textTheme.titleMedium?.copyWith(
                    color: context.colors.textSecondary,
                  ),
            ),
          ),
        ),
        SliverPadding(
          padding: const EdgeInsets.fromLTRB(
              AppSpacing.lg, 0, AppSpacing.lg, AppSpacing.xl),
          sliver: SliverLayoutBuilder(
            builder: (BuildContext context, SliverConstraints constraints) {
              return SliverGrid(
                gridDelegate: _gridDelegateFor(constraints.crossAxisExtent),
                delegate: SliverChildBuilderDelegate(
                  (BuildContext context, int i) {
                    final Like like = likes[i];
                    return _SentLikeGridCard(
                      like: like,
                      summaries: widget.summaries,
                      onTap: widget.loadProfile == null
                          ? null
                          : () => _openProfile(like.toUid),
                    );
                  },
                  childCount: likes.length,
                ),
              );
            },
          ),
        ),
      ],
    );
  }

  // ── Pestaña 3: matches ────────────────────────────────────────────────────
  Widget _mutualTab() {
    final Object? error = _matchesError;
    if (error != null) {
      return _LikesLoadError(onRetry: () => _bindStreams(reset: true));
    }
    final List<UserMatch>? currentMatches = _matches;
    if (currentMatches == null) {
      return const Center(child: AttraWaiting());
    }
    final List<UserMatch> matches = currentMatches;
    if (matches.isEmpty) {
      return const _LikesEmpty(
        piece: MercuryPiece.atraccion,
        title: 'Aún no hay match',
        subtitle:
            'Cuando os gustéis, podréis acordar una llamada de voz o vídeo.',
      );
    }
    return CustomScrollView(
      slivers: <Widget>[
        SliverPadding(
          padding: const EdgeInsets.fromLTRB(
              AppSpacing.lg, AppSpacing.md, AppSpacing.lg, AppSpacing.lg),
          sliver: SliverLayoutBuilder(
            builder: (BuildContext context, SliverConstraints constraints) {
              return SliverGrid(
                gridDelegate: _gridDelegateFor(constraints.crossAxisExtent),
                delegate: SliverChildBuilderDelegate(
                  (BuildContext context, int i) {
                    final UserMatch m = matches[i];
                    final String otherUid = m.otherUid(widget.currentUid);
                    return _MatchGridCard(
                      uid: otherUid,
                      summaries: widget.summaries,
                      hasAttra: m.hasAttra,
                      showCompatibility: widget.showCompatibility,
                      compatibilityOf: (ProfileSummary s) => _sharedCount(s),
                      onTap: () async {
                        final ProfileSummary other =
                            await widget.summaries.fetch(otherUid);
                        if (!context.mounted) return;
                        _proposeCall(context, m.id, other);
                      },
                    );
                  },
                  childCount: matches.length,
                ),
              );
            },
          ),
        ),
      ],
    );
  }
}

/// Navegación inequívoca del centro de conexiones.
class _LikesTabBar extends StatelessWidget {
  const _LikesTabBar({
    required this.controller,
    required this.receivedCount,
    required this.sentCount,
    required this.mutualCount,
  });

  final TabController controller;
  final int receivedCount;
  final int sentCount;
  final int mutualCount;

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(
      builder: (BuildContext context, BoxConstraints constraints) {
        final bool compact = constraints.maxWidth < 380;
        final double textSize = MediaQuery.textScalerOf(context).scale(14);
        final scroll = constraints.maxWidth < textSize * 25;
        return TabBar(
          padding: const EdgeInsets.symmetric(horizontal: 12),
          controller: controller,
          isScrollable: scroll,
          tabAlignment: scroll ? TabAlignment.start : TabAlignment.fill,
          labelPadding: EdgeInsets.symmetric(horizontal: scroll ? 14 : 4),
          indicator: BoxDecoration(
              color: context.colors.accent,
              borderRadius: BorderRadius.circular(40)),
          indicatorSize: TabBarIndicatorSize.tab,
          labelColor: context.colors.onAccent,
          unselectedLabelColor: context.colors.textSecondary,
          labelStyle: TextStyle(
            fontWeight: FontWeight.w800,
            fontSize: compact ? 13 : 15,
          ),
          unselectedLabelStyle: TextStyle(
            fontWeight: FontWeight.w600,
            fontSize: compact ? 13 : 15,
          ),
          dividerColor: Colors.transparent,
          tabs: <Widget>[
            Tab(
              child: _TabTitle(
                label: 'Recibidos',
                count: receivedCount,
              ),
            ),
            Tab(
              child: _TabTitle(
                label: 'Enviados',
                count: sentCount,
              ),
            ),
            Tab(
              child: _TabTitle(
                label: 'Matches',
                count: mutualCount,
              ),
            ),
          ],
        );
      },
    );
  }
}

class _TabTitle extends StatelessWidget {
  const _TabTitle({required this.label, this.count = 0});

  final String label;
  final int count;

  @override
  Widget build(BuildContext context) {
    return Row(
      mainAxisAlignment: MainAxisAlignment.center,
      mainAxisSize: MainAxisSize.min,
      children: <Widget>[
        Flexible(
          child: Text(
            label,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
          ),
        ),
        if (count > 0) ...<Widget>[
          const SizedBox(width: 5),
          Container(
            constraints: const BoxConstraints(minWidth: 20, minHeight: 20),
            padding: const EdgeInsets.symmetric(horizontal: 5, vertical: 3),
            decoration: BoxDecoration(
              color: context.colors.accent,
              borderRadius: BorderRadius.circular(20),
            ),
            child: Text(
              '$count',
              textAlign: TextAlign.center,
              style: TextStyle(
                color: context.colors.onAccent,
                fontSize: 10.5,
                fontWeight: FontWeight.w800,
                height: 1,
              ),
            ),
          ),
        ],
      ],
    );
  }
}

/// Tarjeta grande de like (foto a sangre, estilo Hinge/Bumble).
class _LikeGridCard extends StatelessWidget {
  const _LikeGridCard({
    required this.like,
    required this.summaries,
    required this.onRespond,
    required this.onDiscard,
    required this.compatibilityOf,
    this.showCompatibility = false,
    this.onTap,
  });

  final Like like;
  final ProfileSummaryRepository summaries;
  final VoidCallback onRespond;
  final VoidCallback onDiscard;
  final int? Function(ProfileSummary) compatibilityOf;
  final bool showCompatibility;
  final VoidCallback? onTap;

  /// Etiqueta de qué hizo esta persona.
  ({IconData icon, String text, Color color}) _action(BuildContext context) {
    if (like.type.isAttra) {
      return (
        icon: Icons.star_rounded,
        text: 'Te envió un Super Like',
        color: AppColors.gold
      );
    }
    if (like.isStoryTarget) {
      return (
        icon: Icons.auto_stories_rounded,
        text: 'Le gustó tu story',
        color: context.colors.accent
      );
    }
    if (like.isPromptTarget) {
      return (
        icon: Icons.favorite_border_rounded,
        text: 'Le gusta tu respuesta',
        color: context.colors.accent
      );
    }
    if (like.isPhotoTarget) {
      return (
        icon: Icons.photo_rounded,
        text: 'Le gusta tu foto',
        color: context.colors.accent
      );
    }
    return (
      icon: Icons.favorite_rounded,
      text: 'Te dio like',
      color: context.colors.accent
    );
  }

  @override
  Widget build(BuildContext context) {
    final ({IconData icon, String text, Color color}) action = _action(context);
    final AttraBadgeKind? premiumBadge = like.type.isAttra
        ? null
        : like.senderIsPro
            ? AttraBadgeKind.pro
            : like.senderIsPlus
                ? AttraBadgeKind.plus
                : null;
    // En Recibidos la foto que le gustó es tuya. La portada identifica
    // siempre a quien envió el like y evita mostrar tu foto con su nombre.
    return FutureBuilder<ProfileSummary>(
      future: summaries.fetch(like.fromUid),
      initialData: summaries.peek(like.fromUid),
      builder: (BuildContext context, AsyncSnapshot<ProfileSummary> snap) {
        final ProfileSummary s = snap.data ?? ProfileSummary.unknown;
        final int? pct = showCompatibility ? compatibilityOf(s) : null;
        return _ProfileCardShell(
          photoUrl: s.photoUrl,
          name: s.displayName,
          verified: s.verified,
          age: s.age,
          headline: s.headline,
          location: s.location,
          compatibility: pct,
          topBadge: (action.icon, action.text, action.color),
          premiumBadge: premiumBadge,
          onTap: onTap,
          footer: _RespondFooter(onRespond: onRespond, onDiscard: onDiscard),
        );
      },
    );
  }
}

/// Like enviado que aún espera respuesta.
class _SentLikeGridCard extends StatelessWidget {
  const _SentLikeGridCard({
    required this.like,
    required this.summaries,
    this.onTap,
  });

  final Like like;
  final ProfileSummaryRepository summaries;
  final VoidCallback? onTap;

  ({IconData icon, String text, Color color}) _action(BuildContext context) {
    if (like.type.isAttra) {
      return (
        icon: Icons.star_rounded,
        text: 'Super Like enviado',
        color: AppColors.gold,
      );
    }
    if (like.isStoryTarget) {
      return (
        icon: Icons.auto_stories_rounded,
        text: 'Like a su story',
        color: context.colors.accent,
      );
    }
    if (like.isPromptTarget) {
      return (
        icon: Icons.favorite_border_rounded,
        text: 'Respuesta enviada',
        color: context.colors.accent,
      );
    }
    if (like.isPhotoTarget) {
      return (
        icon: Icons.photo_rounded,
        text: 'Like a su foto',
        color: context.colors.accent,
      );
    }
    return (
      icon: Icons.favorite_rounded,
      text: 'Like enviado',
      color: context.colors.accent,
    );
  }

  @override
  Widget build(BuildContext context) {
    final ({IconData icon, String text, Color color}) action = _action(context);
    final String? photoTargetUrl =
        like.isPhotoTarget ? like.targetPhotoUrlSnapshot : null;
    return FutureBuilder<ProfileSummary>(
      future: summaries.fetch(like.toUid),
      initialData: summaries.peek(like.toUid),
      builder: (BuildContext context, AsyncSnapshot<ProfileSummary> snap) {
        final ProfileSummary summary = snap.data ?? ProfileSummary.unknown;
        return _ProfileCardShell(
          photoUrl: photoTargetUrl ?? summary.photoUrl,
          name: summary.displayName,
          verified: summary.verified,
          age: summary.age,
          headline: summary.headline,
          location: summary.location,
          compatibility: null,
          topBadge: (action.icon, action.text, action.color),
          premiumBadge: null,
          onTap: onTap,
          footer: const _PendingFooter(),
        );
      },
    );
  }
}

/// Tarjeta de match mutuo con acceso a la propuesta de llamada.
class _MatchGridCard extends StatelessWidget {
  const _MatchGridCard({
    required this.uid,
    required this.summaries,
    required this.hasAttra,
    required this.compatibilityOf,
    required this.onTap,
    this.showCompatibility = false,
  });

  final String uid;
  final ProfileSummaryRepository summaries;
  final bool hasAttra;
  final int? Function(ProfileSummary) compatibilityOf;
  final VoidCallback onTap;
  final bool showCompatibility;

  @override
  Widget build(BuildContext context) {
    return FutureBuilder<ProfileSummary>(
      future: summaries.fetch(uid),
      initialData: summaries.peek(uid),
      builder: (BuildContext context, AsyncSnapshot<ProfileSummary> snap) {
        final ProfileSummary s = snap.data ?? ProfileSummary.unknown;
        final int? pct = showCompatibility ? compatibilityOf(s) : null;
        return _ProfileCardShell(
          photoUrl: s.photoUrl,
          name: s.displayName,
          verified: s.verified,
          age: s.age,
          headline: s.headline,
          location: s.location,
          compatibility: pct,
          topBadge: hasAttra
              ? (Icons.star_rounded, 'Match con Super Like', AppColors.gold)
              : (Icons.favorite_rounded, 'Es match', context.colors.accent),
          premiumBadge: null,
          onTap: onTap,
          footer: const _CallFooter(),
        );
      },
    );
  }
}

/// Carcasa visual compartida por las tarjetas de conexiones.
class _ProfileCardShell extends StatelessWidget {
  const _ProfileCardShell({
    required this.photoUrl,
    required this.name,
    required this.verified,
    required this.age,
    required this.headline,
    required this.location,
    required this.compatibility,
    required this.topBadge,
    required this.premiumBadge,
    required this.footer,
    required this.onTap,
  });

  final String photoUrl;
  final String name;
  final bool verified;
  final int? age;
  final String headline;
  final String location;
  final int? compatibility;

  final (IconData, String, Color) topBadge;
  final AttraBadgeKind? premiumBadge;
  final Widget footer;
  final VoidCallback? onTap;

  String _compactBadgeText(String text) {
    final String raw = text.toLowerCase();
    if (raw.contains('pregunta') || raw.contains('respuesta')) {
      return 'Pregunta';
    }
    if (raw.contains('foto')) return 'Foto';
    if (raw.contains('story')) return 'Story';
    if (raw.contains('super like')) return 'Super Like';
    if (raw.contains('match')) return 'Match';
    if (raw.contains('like')) return 'Like';
    return text;
  }

  @override
  Widget build(BuildContext context) {
    final TextTheme text = Theme.of(context).textTheme;
    final String nameLine = age != null ? '$name, $age' : name;
    final bool compactBadges = MediaQuery.sizeOf(context).width < 700;
    final String badgeText =
        compactBadges ? _compactBadgeText(topBadge.$2) : topBadge.$2;
    return Material(
      color: context.colors.surface,
      borderRadius: BorderRadius.circular(24),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
          onTap: onTap,
          child: Stack(
            fit: StackFit.passthrough,
            children: [
              Positioned.fill(child: VioletPhoto(photoUrl, name)),
              Column(mainAxisAlignment: MainAxisAlignment.end, children: [
                const SizedBox(height: 76),
                Container(
                    width: double.infinity,
                    padding: const EdgeInsets.fromLTRB(12, 32, 12, 12),
                    decoration: const BoxDecoration(
                        gradient: LinearGradient(
                      begin: Alignment.topCenter,
                      end: Alignment.bottomCenter,
                      colors: [
                        Colors.transparent,
                        Color(0xAA0D0C13),
                        Color(0xE80D0C13)
                      ],
                      stops: [0, .57, 1],
                    )),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      mainAxisSize: MainAxisSize.min,
                      children: <Widget>[
                        Wrap(spacing: 6, runSpacing: 6, children: <Widget>[
                          AttraLabel(
                              label: badgeText,
                              icon: topBadge.$1,
                              compact: true),
                          if (premiumBadge != null)
                            AttraPremiumBadge(premiumBadge!, compact: true),
                          if (compatibility != null)
                            _CompatibilityChip(
                                pct: compatibility!, compact: compactBadges),
                        ]),
                        const SizedBox(height: 12),
                        Row(children: <Widget>[
                          Flexible(
                              child: LayoutBuilder(
                                  builder: (context, box) => Text(nameLine,
                                      maxLines: 2,
                                      overflow: TextOverflow.ellipsis,
                                      style: text.titleMedium?.copyWith(
                                          color: Colors.white,
                                          fontSize:
                                              box.maxWidth >= 240 ? 29 : 21,
                                          height: 1.15,
                                          letterSpacing: -.55,
                                          fontWeight: FontWeight.w900)))),
                          if (verified) ...<Widget>[
                            const SizedBox(width: 5),
                            const Icon(Icons.verified_rounded,
                                semanticLabel: 'Perfil verificado',
                                size: 19,
                                color: violet)
                          ],
                        ]),
                        if (headline.isNotEmpty) ...<Widget>[
                          const SizedBox(height: 4),
                          Text(headline,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: text.bodySmall
                                  ?.copyWith(color: Colors.white)),
                        ],
                        if (location.isNotEmpty) ...<Widget>[
                          const SizedBox(height: 4),
                          Text(location,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: text.bodySmall
                                  ?.copyWith(color: Colors.white)),
                        ],
                        const SizedBox(height: 12),
                        footer,
                      ],
                    )),
              ]),
            ],
          )),
    );
  }
}

/// Número de intereses compartidos.
class _CompatibilityChip extends StatelessWidget {
  const _CompatibilityChip({required this.pct, this.compact = false});

  final int pct;
  final bool compact;

  @override
  Widget build(BuildContext context) {
    return AttraLabel(
      label: '$pct en común',
      compact: compact,
    );
  }
}

/// Footer de un like recibido: responder o descartar.
class _RespondFooter extends StatelessWidget {
  const _RespondFooter({required this.onRespond, required this.onDiscard});

  final VoidCallback onRespond;
  final VoidCallback onDiscard;

  @override
  Widget build(BuildContext context) {
    return Row(
      children: <Widget>[
        Expanded(
          child: Material(
            color: Colors.transparent,
            borderRadius: BorderRadius.circular(AppSpacing.radiusPill),
            child: InkWell(
              onTap: onRespond,
              borderRadius: BorderRadius.circular(AppSpacing.radiusPill),
              child: Container(
                constraints: const BoxConstraints(minHeight: 48),
                padding: const EdgeInsets.symmetric(vertical: 9),
                decoration: BoxDecoration(
                  color: violet,
                  borderRadius: BorderRadius.circular(AppSpacing.radiusPill),
                ),
                child: const Row(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: <Widget>[
                    Icon(Icons.favorite_rounded, size: 15, color: night),
                    SizedBox(width: 6),
                    Flexible(
                      child: Text('Responder',
                          textAlign: TextAlign.center,
                          style: TextStyle(
                              color: night,
                              fontSize: 12.5,
                              fontWeight: FontWeight.w700)),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
        const SizedBox(width: 8),
        IconButton(
          tooltip: 'Descartar like',
          onPressed: onDiscard,
          constraints: const BoxConstraints(minWidth: 48, minHeight: 48),
          style: IconButton.styleFrom(
            backgroundColor: context.colors.surfaceHigh,
            foregroundColor: context.colors.textPrimary,
          ),
          icon: const Icon(Icons.close_rounded, size: 18),
        ),
      ],
    );
  }
}

/// Estado no accionable de un like enviado.
class _PendingFooter extends StatelessWidget {
  const _PendingFooter();

  @override
  Widget build(BuildContext context) {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.symmetric(vertical: 9),
      decoration: BoxDecoration(
        color: context.colors.surfaceHigh,
        borderRadius: BorderRadius.circular(AppSpacing.radiusPill),
        border: Border.all(color: context.colors.surfaceLine),
      ),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.center,
        children: <Widget>[
          Icon(Icons.schedule_rounded,
              size: 14, color: context.colors.textSecondary),
          const SizedBox(width: 6),
          Text(
            'Esperando respuesta',
            style: TextStyle(
              color: context.colors.textSecondary,
              fontSize: 12.5,
              fontWeight: FontWeight.w700,
            ),
          ),
        ],
      ),
    );
  }
}

/// El tap abre la propuesta de llamada, nunca conecta de inmediato.
class _CallFooter extends StatelessWidget {
  const _CallFooter();

  @override
  Widget build(BuildContext context) => Container(
        constraints: const BoxConstraints(minHeight: 48),
        padding: const EdgeInsets.symmetric(vertical: 9, horizontal: 8),
        decoration:
            const ShapeDecoration(color: violet, shape: StadiumBorder()),
        child:
            const Row(mainAxisAlignment: MainAxisAlignment.center, children: [
          Icon(Icons.phone_outlined, size: 18, color: night),
          SizedBox(width: 6),
          Flexible(
              child: Text('Proponer llamada',
                  textAlign: TextAlign.center,
                  style: TextStyle(
                      color: night,
                      fontSize: 14,
                      fontWeight: FontWeight.w800))),
        ]),
      );
}

/// Banner inferior "Aumenta tus posibilidades".
class _ImproveProfileBanner extends StatelessWidget {
  const _ImproveProfileBanner({required this.onImprove});

  final VoidCallback? onImprove;

  @override
  Widget build(BuildContext context) {
    final ThemeData theme = Theme.of(context);
    return Container(
      padding: const EdgeInsets.all(18),
      decoration: BoxDecoration(
        color: context.colors.surface,
        borderRadius: BorderRadius.circular(AppSpacing.radiusLg),
      ),
      child: Row(
        children: <Widget>[
          Container(
            width: 48,
            height: 48,
            decoration: BoxDecoration(
              shape: BoxShape.circle,
              color: context.colors.accent.withValues(alpha: 0.14),
            ),
            child: Icon(Icons.photo_library_rounded,
                color: context.colors.accent, size: 22),
          ),
          const SizedBox(width: 14),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: <Widget>[
                Text('Aumenta tus posibilidades',
                    style: theme.textTheme.titleSmall?.copyWith(
                        color: context.colors.textPrimary,
                        fontWeight: FontWeight.w800)),
                const SizedBox(height: 3),
                Text(
                  'Completa tu perfil y sube más fotos para recibir más likes cada día.',
                  style: theme.textTheme.bodySmall?.copyWith(
                      color: context.colors.textSecondary, height: 1.3),
                ),
              ],
            ),
          ),
          const SizedBox(width: 10),
          OutlinedButton(
            onPressed: onImprove,
            style: OutlinedButton.styleFrom(
              foregroundColor: context.colors.accent,
              side: BorderSide(
                  color: context.colors.accent.withValues(alpha: 0.6)),
              shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(AppSpacing.radiusPill)),
            ),
            child: const Text('Mejorar'),
          ),
        ],
      ),
    );
  }
}

/// Tarjeta de un like que existe pero no se revela sin Attra Plus. No carga el
/// perfil ni la foto: lo bloqueado no llega siquiera al dispositivo.
class _LockedLikeCard extends StatelessWidget {
  const _LockedLikeCard({required this.onUpgrade});

  final VoidCallback? onUpgrade;

  @override
  Widget build(BuildContext context) {
    return Semantics(
      button: onUpgrade != null,
      label: 'Like bloqueado. Hazte Plus para verlo.',
      // Material propio: la tarjeta vive dentro de un SliverGrid que no
      // garantiza un ancestro Material para el InkWell.
      child: Material(
        color: Colors.transparent,
        child: InkWell(
          key: const ValueKey<String>('locked-like-card'),
          onTap: onUpgrade,
          borderRadius: BorderRadius.circular(AppSpacing.radiusLg),
          child: Container(
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(AppSpacing.radiusLg),
              border: Border.all(color: context.colors.surfaceLine),
              color: context.colors.surfaceHigh,
            ),
            child: Center(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: <Widget>[
                  Icon(Icons.favorite_rounded,
                      size: 30, color: context.colors.accent),
                  const SizedBox(height: 8),
                  Icon(Icons.lock_outline_rounded,
                      size: 18, color: context.colors.textSecondary),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// Muro de conversión: dice CUÁNTOS likes hay ocultos (dato real, no promesa
/// vaga) y lleva al paywall.
class _UnlockLikesBanner extends StatelessWidget {
  const _UnlockLikesBanner(
      {required this.hiddenCount, required this.onUpgrade});

  final int hiddenCount;
  final VoidCallback? onUpgrade;

  @override
  Widget build(BuildContext context) {
    final ThemeData theme = Theme.of(context);
    final String people = hiddenCount == 1 ? 'persona más' : 'personas más';
    return Container(
      key: const ValueKey<String>('unlock-likes-banner'),
      padding: const EdgeInsets.all(AppSpacing.lg),
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(AppSpacing.radiusLg),
        border: Border.all(color: AppColors.gold.withValues(alpha: 0.45)),
        color: context.colors.surfaceHigh,
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: <Widget>[
          Row(
            children: <Widget>[
              const Icon(Icons.lock_open_rounded,
                  color: AppColors.gold, size: 20),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  '$hiddenCount $people te han dado like',
                  style: theme.textTheme.titleSmall,
                ),
              ),
            ],
          ),
          const SizedBox(height: 6),
          Text(
            'Con Attra Plus ves quiénes son y puedes responderles.',
            style: theme.textTheme.bodySmall,
          ),
          if (onUpgrade != null) ...<Widget>[
            const SizedBox(height: AppSpacing.md),
            SizedBox(
              width: double.infinity,
              child: FilledButton(
                key: const ValueKey<String>('unlock-likes-cta'),
                onPressed: onUpgrade,
                child: const Text('Ver quién me ha dado like'),
              ),
            ),
          ],
        ],
      ),
    );
  }
}

class _LikesEmpty extends StatelessWidget {
  const _LikesEmpty({
    required this.piece,
    required this.title,
    required this.subtitle,
  });

  final MercuryPiece piece;
  final String title;
  final String subtitle;

  @override
  Widget build(BuildContext context) {
    final ThemeData theme = Theme.of(context);
    return Center(
      child: SingleChildScrollView(
        padding: const EdgeInsets.all(32),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: <Widget>[
            MercuryArrival(child: MercuryImage(piece, size: 176)),
            const SizedBox(height: 16),
            Text(title,
                textAlign: TextAlign.center,
                style: theme.textTheme.titleLarge
                    ?.copyWith(color: context.colors.textPrimary)),
            const SizedBox(height: 8),
            Text(subtitle,
                textAlign: TextAlign.center,
                style: theme.textTheme.bodyMedium
                    ?.copyWith(color: context.colors.textSecondary)),
          ],
        ),
      ),
    );
  }
}

class _LikesLoadError extends StatelessWidget {
  const _LikesLoadError({required this.onRetry});

  final VoidCallback onRetry;

  @override
  Widget build(BuildContext context) {
    final ThemeData theme = Theme.of(context);
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(AppSpacing.xl),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: <Widget>[
            Icon(Icons.error_outline_rounded,
                size: 48, color: context.colors.accent),
            const SizedBox(height: 12),
            Text(
              'No se pudieron cargar los likes',
              textAlign: TextAlign.center,
              style: theme.textTheme.titleMedium
                  ?.copyWith(color: context.colors.textPrimary),
            ),
            const SizedBox(height: 8),
            Text(
              'Reintenta en unos segundos.',
              textAlign: TextAlign.center,
              style: theme.textTheme.bodyMedium
                  ?.copyWith(color: context.colors.textSecondary),
            ),
            const SizedBox(height: 16),
            FilledButton.icon(
              onPressed: onRetry,
              icon: const Icon(Icons.refresh_rounded),
              label: const Text('Reintentar'),
            ),
          ],
        ),
      ),
    );
  }
}
