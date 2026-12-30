import 'dart:math' as math;

import 'package:country_code_picker/country_code_picker.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import '../../../widgets/attra_attraction.dart';
import '../../../widgets/attra_mercury.dart';
import '../../../widgets/attra_motion.dart';

import 'package:flutter/services.dart';
import 'package:sign_in_with_apple/sign_in_with_apple.dart';

import '../../../theme/app_spacing.dart';
import '../../../theme/app_colors.dart';
import '../../../widgets/legal_links_row.dart';
import '../../../widgets/attra_violet.dart';
import '../../../widgets/portrait_asset.dart';
import '../../../widgets/attra_alive.dart';

const Color _loginPaper = night;
const Color _loginSurface = Color(0xFF242331);
const Color _loginInk = AppColors.textPrimary;
const Color _loginMuted = AppColors.textSecondary;
const Color _loginLine = AppColors.surfaceLine;
const Color _loginInkSoft = AppColors.surfaceHigh;

class LoginScreen extends StatefulWidget {
  const LoginScreen({
    super.key,
    required this.onGooglePressed,
    required this.onApplePressed,
    required this.onSendPhoneCode,
    required this.onVerifyPhoneCode,
    required this.phoneCodeSent,
    this.onTermsAccepted,
    this.isLoading = false,
    this.errorMessage,
  });

  final VoidCallback onGooglePressed;
  final VoidCallback onApplePressed;

  /// Recibe el número completo con prefijo, por ejemplo `+34600111222`.
  final ValueChanged<String> onSendPhoneCode;
  final ValueChanged<String> onVerifyPhoneCode;
  final bool phoneCodeSent;

  /// Solo se notifica al iniciar un acceso tras aceptar explícitamente.
  final VoidCallback? onTermsAccepted;
  final bool isLoading;
  final String? errorMessage;

  @override
  State<LoginScreen> createState() => _LoginScreenState();
}

enum _LoginStage { methods, phone, code }

class _LoginScreenState extends State<LoginScreen> {
  late final TextEditingController _phoneController;
  late final TextEditingController _smsCodeController;
  late final FocusNode _phoneFocus;
  late final FocusNode _smsFocus;
  late _LoginStage _stage;

  String _dialCode = '+34';
  String _countryCode = 'ES';
  String? _validationMessage;

  /// Guideline 1.2: nadie puede registrarse ni iniciar sesion sin aceptar
  /// EXPLICITAMENTE las Condiciones de uso (EULA), que incluyen la tolerancia
  /// cero con el contenido ofensivo y los usuarios abusivos.
  bool _termsAccepted = false;
  bool _termsWarning = false;

  /// Cada aviso o fallo nuevo: la pieza de arriba reacciona a él.
  int _failures = 0;

  @override
  void initState() {
    super.initState();
    _phoneController = TextEditingController()..addListener(_onInputChanged);
    _smsCodeController = TextEditingController()..addListener(_onInputChanged);
    _phoneFocus = FocusNode()..addListener(_onInputChanged);
    _smsFocus = FocusNode();
    // Un formulario recreado no hereda la aceptación del formulario anterior.
    _stage = _LoginStage.methods;
  }

  @override
  void didUpdateWidget(covariant LoginScreen oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.errorMessage != null &&
        (oldWidget.isLoading || oldWidget.errorMessage == null) &&
        !widget.isLoading) {
      _failures++;
      HapticFeedback.mediumImpact();
      if (_stage == _LoginStage.code) {
        // Código rechazado: queda seleccionado, así el siguiente lo sustituye.
        WidgetsBinding.instance.addPostFrameCallback((_) {
          if (!mounted) return;
          _focusSms();
          _smsCodeController.selection = TextSelection(
              baseOffset: 0, extentOffset: _smsCodeController.text.length);
        });
      }
    }
    if (_termsAccepted && widget.phoneCodeSent && !oldWidget.phoneCodeSent) {
      setState(() {
        _stage = _LoginStage.code;
        _validationMessage = null;
      });
      WidgetsBinding.instance.addPostFrameCallback((_) => _focusSms());
    }
  }

  @override
  void dispose() {
    _phoneController
      ..removeListener(_onInputChanged)
      ..dispose();
    _smsCodeController
      ..removeListener(_onInputChanged)
      ..dispose();
    _phoneFocus
      ..removeListener(_onInputChanged)
      ..dispose();
    _smsFocus.dispose();
    super.dispose();
  }

  void _onInputChanged() {
    if (!mounted) return;
    setState(() => _validationMessage = null);
  }

  String get _fullPhoneNumber {
    final String digits = _phoneController.text
        .trim()
        .replaceAll(RegExp(r'\D'), '')
        .replaceFirst(RegExp(r'^0+'), '');
    return '$_dialCode$digits';
  }

  bool get _canSendPhone =>
      RegExp(r'^\+[1-9]\d{7,14}$').hasMatch(_fullPhoneNumber);

  bool get _canVerifyCode => _smsCodeController.text.trim().length >= 4;

  String get _phoneDestination {
    if (_phoneController.text.trim().isEmpty) {
      return 'al número que indicaste';
    }
    return 'a $_fullPhoneNumber';
  }

  void _focusPhone() {
    if (mounted) _phoneFocus.requestFocus();
  }

  void _focusSms() {
    if (mounted) _smsFocus.requestFocus();
  }

  /// Guideline 1.2: puerta de entrada. Si el usuario no ha aceptado el EULA no
  /// se ejecuta NINGUN metodo de acceso; se resalta la casilla en su lugar.
  void _guardTerms(VoidCallback action) {
    if (widget.isLoading) return;
    if (!_termsAccepted) {
      setState(() {
        _stage = _LoginStage.methods;
        _termsWarning = true;
        _failures++;
        _validationMessage = 'Para continuar, acepta las Condiciones de uso '
            'y el EULA, y lee la Política de privacidad.';
      });
      return;
    }
    widget.onTermsAccepted?.call();
    action();
  }

  void _toggleTerms(bool? value) {
    if (widget.isLoading) return;
    setState(() {
      _termsAccepted = value ?? false;
      if (_termsAccepted) {
        _termsWarning = false;
        _validationMessage = null;
      }
    });
  }

  void _openPhone() {
    if (widget.isLoading) return;
    setState(() {
      _stage = widget.phoneCodeSent ? _LoginStage.code : _LoginStage.phone;
      _validationMessage = null;
    });
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (_stage == _LoginStage.code) {
        _focusSms();
      } else {
        _focusPhone();
      }
    });
  }

  void _showMethods() {
    if (widget.isLoading) return;
    FocusScope.of(context).unfocus();
    setState(() {
      _stage = _LoginStage.methods;
      _validationMessage = null;
    });
  }

  void _editPhone() {
    if (widget.isLoading) return;
    setState(() {
      _stage = _LoginStage.phone;
      _validationMessage = null;
    });
    WidgetsBinding.instance.addPostFrameCallback((_) => _focusPhone());
  }

  void _sendCode() {
    if (widget.isLoading) return;
    if (!_canSendPhone) {
      setState(() {
        _validationMessage =
            'Introduce un número válido con su prefijo internacional.';
      });
      _phoneFocus.requestFocus();
      return;
    }
    FocusScope.of(context).unfocus();
    setState(() => _validationMessage = null);
    _guardTerms(() => widget.onSendPhoneCode(_fullPhoneNumber));
  }

  /// Con las seis cifras puestas no hace falta pulsar nada más.
  void _onCodeChanged(String code) {
    if (code.length == 6) _verifyCode();
  }

  void _verifyCode() {
    if (widget.isLoading) return;
    final String code = _smsCodeController.text.trim();
    if (code.length < 4) {
      setState(() {
        _validationMessage = 'Introduce el código completo del SMS.';
      });
      _smsFocus.requestFocus();
      return;
    }
    FocusScope.of(context).unfocus();
    setState(() => _validationMessage = null);
    _guardTerms(() => widget.onVerifyPhoneCode(code));
  }

  @override
  Widget build(BuildContext context) {
    final bool showApple =
        !kIsWeb && defaultTargetPlatform == TargetPlatform.iOS;
    final EdgeInsets safe = MediaQuery.paddingOf(context);

    return AnnotatedRegion<SystemUiOverlayStyle>(
      value: SystemUiOverlayStyle.light.copyWith(
        statusBarColor: Colors.transparent,
        systemNavigationBarColor: _loginPaper,
        systemNavigationBarIconBrightness: Brightness.light,
      ),
      child: Scaffold(
        backgroundColor: AppColors.black,
        resizeToAvoidBottomInset: true,
        body: _WelcomePhoto(
          child: LayoutBuilder(
            builder: (BuildContext context, BoxConstraints box) =>
                SingleChildScrollView(
              keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
              child: ConstrainedBox(
                constraints: BoxConstraints(minHeight: box.maxHeight),
                child: Column(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: <Widget>[
                    Padding(
                      padding: EdgeInsets.fromLTRB(20, safe.top + 6, 20, 12),
                      child: _buildScene(),
                    ),
                    _LoginSheet(
                      form: _stage != _LoginStage.methods,
                      wide: box.maxWidth > 520,
                      child: AnimatedSwitcher(
                        layoutBuilder: AttraMotion.switcherLayout,
                        duration: AttraMotion.durationOf(
                            context, const Duration(milliseconds: 240)),
                        switchInCurve: AttraMotion.enter,
                        switchOutCurve: const Interval(0.5, 1),
                        transitionBuilder:
                            (Widget child, Animation<double> animation) =>
                                FadeTransition(
                          opacity: animation,
                          child: SlideTransition(
                            position: Tween<Offset>(
                              begin: const Offset(0, 0.03),
                              end: Offset.zero,
                            ).animate(animation),
                            child: child,
                          ),
                        ),
                        child: switch (_stage) {
                          _LoginStage.methods => _buildMethods(showApple),
                          _LoginStage.phone => _buildPhoneEntry(),
                          _LoginStage.code => _buildCodeEntry(),
                        },
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildScene() {
    final int digits =
        _phoneController.text.replaceAll(RegExp(r'\D'), '').length;
    final (AttractionScene scene, double progress) = switch (_stage) {
      _LoginStage.methods => (
          AttractionScene.brand,
          _termsAccepted ? 1.0 : 0.0
        ),
      _LoginStage.phone => (
          AttractionScene.approach,
          math.min(1, digits / 9).toDouble()
        ),
      _LoginStage.code => (
          AttractionScene.gather,
          _smsCodeController.text.length / 6
        ),
    };
    return Row(children: [
      const Expanded(child: VioletTitle('attra', white: true, size: 44)),
      SizedBox(
          width: 56,
          child: AttraAttraction(
            scene: scene,
            progress: progress,
            waiting: widget.isLoading,
            failures: _failures,
            height: 44,
          )),
    ]);
  }

  Widget _buildMethods(bool showApple) {
    final ThemeData theme = Theme.of(context);
    return Column(
      key: const ValueKey<String>('login-methods'),
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: <Widget>[
        Text.rich(
          const TextSpan(
              text: 'Aquí no coleccionas matches.\nConoces personas',
              children: [TextSpan(text: '.', style: TextStyle(color: violet))]),
          style: theme.textTheme.displaySmall?.copyWith(
            shadows: const [Shadow(color: Colors.black87, blurRadius: 16)],
            color: Colors.white,
            fontSize: MediaQuery.sizeOf(context).width < 370 ? 26 : 30,
            height: 1.1,
            fontWeight: FontWeight.w900,
            letterSpacing: -1.35,
          ),
        ),
        const SizedBox(height: 18),
        // Guideline 1.2: la aceptacion del EULA se presenta ANTES de cualquier
        // metodo de registro/acceso y bloquea todos ellos hasta marcarla.
        _TermsGate(
          accepted: _termsAccepted,
          warning: _termsWarning,
          enabled: !widget.isLoading,
          onChanged: _toggleTerms,
        ),
        const SizedBox(height: 16),
        _AuthButton(
          key: const ValueKey<String>('login-phone-button'),
          label: 'Continuar con teléfono',
          leading: const Icon(Icons.phone_outlined, size: 21),
          style: _AuthButtonStyle.light,
          enabled: _termsAccepted,
          onPressed: widget.isLoading ? null : () => _guardTerms(_openPhone),
        ),
        if (showApple) ...<Widget>[
          const SizedBox(height: 10),
          Opacity(
            opacity: widget.isLoading ? 0.45 : (_termsAccepted ? 1 : 0.48),
            // Sin EULA aceptado interceptamos el toque para avisar en vez de
            // lanzar el flujo nativo de Apple.
            child: _termsAccepted
                ? IgnorePointer(
                    ignoring: widget.isLoading,
                    child: SignInWithAppleButton(
                      onPressed: () => _guardTerms(widget.onApplePressed),
                      style: SignInWithAppleButtonStyle.white,
                      height: 56,
                      borderRadius: const BorderRadius.all(
                        Radius.circular(AppSpacing.radiusLg),
                      ),
                      text: 'Continuar con Apple',
                    ),
                  )
                : GestureDetector(
                    key: const ValueKey<String>('login-apple-blocked'),
                    behavior: HitTestBehavior.opaque,
                    onTap: () => _guardTerms(widget.onApplePressed),
                    child: IgnorePointer(
                      child: SignInWithAppleButton(
                        onPressed: () => _guardTerms(widget.onApplePressed),
                        style: SignInWithAppleButtonStyle.white,
                        height: 56,
                        borderRadius: const BorderRadius.all(
                          Radius.circular(AppSpacing.radiusLg),
                        ),
                        text: 'Continuar con Apple',
                      ),
                    ),
                  ),
          ),
        ],
        const SizedBox(height: 10),
        _AuthButton(
          key: const ValueKey<String>('login-google-button'),
          label: widget.isLoading
              ? 'Conectando con Google…'
              : 'Continuar con Google',
          leading: const _GoogleMark(),
          style: _AuthButtonStyle.glass,
          loading: widget.isLoading,
          enabled: _termsAccepted,
          onPressed: widget.isLoading
              ? null
              : () => _guardTerms(widget.onGooglePressed),
        ),
        if (_visibleError != null) ...<Widget>[
          const SizedBox(height: 14),
          _LoginError(message: _visibleError!),
        ],
      ],
    );
  }

  Widget _buildPhoneEntry() {
    final ThemeData theme = Theme.of(context);
    return Column(
      key: const ValueKey<String>('login-phone'),
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: <Widget>[
        _LoginBackButton(onPressed: _showMethods),
        const SizedBox(height: 16),
        Text(
          '¿Cuál es tu número?',
          style: theme.textTheme.headlineLarge?.copyWith(
            color: _loginInk,
            fontWeight: FontWeight.w700,
            letterSpacing: -0.8,
          ),
        ),
        const SizedBox(height: 10),
        Text(
          'Te enviaremos un SMS para comprobar que eres tú. No lo '
          'mostraremos en tu perfil.',
          style: theme.textTheme.bodyLarge?.copyWith(
            color: _loginMuted,
            height: 1.45,
          ),
        ),
        const SizedBox(height: 26),
        _PhoneField(
          controller: _phoneController,
          focusNode: _phoneFocus,
          enabled: !widget.isLoading,
          countryCode: _countryCode,
          onCountryChanged: (CountryCode country) {
            setState(() {
              _dialCode = country.dialCode ?? _dialCode;
              _countryCode = country.code ?? _countryCode;
              _validationMessage = null;
            });
          },
          onSubmitted: (_) => _sendCode(),
        ),
        if (_visibleError != null) ...<Widget>[
          const SizedBox(height: 14),
          _LoginError(message: _visibleError!),
        ],
        const SizedBox(height: 18),
        _AuthButton(
          label: widget.isLoading ? 'Enviando código…' : 'Continuar',
          leading: const Icon(Icons.arrow_forward_rounded, size: 21),
          style: _AuthButtonStyle.dark,
          loading: widget.isLoading,
          onPressed: !widget.isLoading && _canSendPhone ? _sendCode : null,
        ),
      ],
    );
  }

  Widget _buildCodeEntry() {
    final ThemeData theme = Theme.of(context);
    return Column(
      key: const ValueKey<String>('login-code'),
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: <Widget>[
        _LoginBackButton(onPressed: _editPhone),
        const SizedBox(height: 16),
        Text(
          'Revisa tus mensajes',
          style: theme.textTheme.headlineLarge?.copyWith(
            color: _loginInk,
            fontWeight: FontWeight.w700,
            letterSpacing: -0.8,
          ),
        ),
        const SizedBox(height: 10),
        Text(
          'Introduce el código que hemos enviado $_phoneDestination.',
          style: theme.textTheme.bodyLarge?.copyWith(
            color: _loginMuted,
            height: 1.45,
          ),
        ),
        const SizedBox(height: 26),
        _SmsCodeField(
          controller: _smsCodeController,
          focusNode: _smsFocus,
          enabled: !widget.isLoading,
          onChanged: _onCodeChanged,
          onSubmitted: (_) => _verifyCode(),
        ),
        if (_visibleError != null) ...<Widget>[
          const SizedBox(height: 14),
          _LoginError(message: _visibleError!),
        ],
        const SizedBox(height: 18),
        _AuthButton(
          label: widget.isLoading ? 'Comprobando…' : 'Verificar código',
          leading: const Icon(Icons.check_rounded, size: 21),
          style: _AuthButtonStyle.dark,
          loading: widget.isLoading,
          onPressed: !widget.isLoading && _canVerifyCode ? _verifyCode : null,
        ),
        const SizedBox(height: 6),
        TextButton(
          onPressed: widget.isLoading || !_canSendPhone ? null : _sendCode,
          style: TextButton.styleFrom(
            foregroundColor: _loginInk,
            minimumSize: const Size.fromHeight(48),
          ),
          child: const Text(
            'No me ha llegado · Reenviar',
            style: TextStyle(fontWeight: FontWeight.w700),
          ),
        ),
      ],
    );
  }

  String? get _visibleError => _validationMessage ?? widget.errorMessage;
}

/// La hoja del formulario: pegada al borde inferior en el móvil y suelta en
/// pantallas anchas.
class _LoginSheet extends StatelessWidget {
  const _LoginSheet(
      {required this.child, required this.wide, required this.form});
  final bool form;

  final Widget child;
  final bool wide;

  @override
  Widget build(BuildContext context) {
    const Radius r = Radius.circular(30);
    final double safe = MediaQuery.paddingOf(context).bottom;
    return Container(
      width: double.infinity,
      constraints: BoxConstraints(maxWidth: wide ? 440 : double.infinity),
      margin: EdgeInsets.only(bottom: wide ? 28 : 0),
      padding: EdgeInsets.fromLTRB(22, 24, 22, 20 + (wide ? 0 : safe)),
      decoration: BoxDecoration(
        color: form ? const Color(0xF50D0C13) : null,
        gradient: form
            ? null
            : const LinearGradient(
                begin: Alignment.topCenter,
                end: Alignment.bottomCenter,
                colors: [
                  Color(0x000D0C13),
                  Color(0xAD0D0C13),
                  Color(0xF50D0C13)
                ],
                stops: [0, .34, 1],
              ),
        border: form ? Border.all(color: Colors.white12) : null,
        borderRadius: wide
            ? const BorderRadius.all(r)
            : const BorderRadius.vertical(top: r),
      ),
      child: _Resize(
        child: child,
      ),
    );
  }
}

/// Cambia de alto con suavidad. Con movimiento reducido no envuelve nada:
/// [AnimatedSize] no admite duración cero.
class _Resize extends StatelessWidget {
  const _Resize({required this.child});

  final Widget child;

  @override
  Widget build(BuildContext context) => MediaQuery.disableAnimationsOf(context)
      ? child
      : AnimatedSize(
          duration: const Duration(milliseconds: 280),
          curve: AttraMotion.enter,
          alignment: Alignment.topCenter,
          child: child,
        );
}

class _WelcomePhoto extends StatelessWidget {
  const _WelcomePhoto({required this.child});
  final Widget child;

  @override
  Widget build(BuildContext context) => Stack(fit: StackFit.expand, children: [
        const ColoredBox(color: Color(0xff24223D)),
        Image(
          image: kIsWeb
              ? const PortraitAsset('assets/images/welcome.jpg')
              : const AssetImage('assets/images/welcome.jpg') as ImageProvider,
          fit: BoxFit.cover,
          alignment: const Alignment(0, -.62),
          excludeFromSemantics: true,
          errorBuilder: (_, __, ___) => const SizedBox.shrink(),
        ),
        const DecoratedBox(
            decoration: BoxDecoration(
                gradient: LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          stops: [0, .23, .36, .57, .78, 1],
          colors: [
            Color(0x880E0D22),
            Colors.transparent,
            Colors.transparent,
            Color(0xC70D0C13),
            Color(0xFA0D0C13),
            night
          ],
        ))),
        child,
      ]);
}

class _LoginBackButton extends StatelessWidget {
  const _LoginBackButton({required this.onPressed});

  final VoidCallback? onPressed;

  @override
  Widget build(BuildContext context) {
    return Align(
      alignment: Alignment.centerLeft,
      child: IconButton(
        onPressed: onPressed,
        tooltip: 'Atrás',
        style: IconButton.styleFrom(
          foregroundColor: _loginInk,
          backgroundColor: _loginSurface,
          side: const BorderSide(color: _loginLine),
          minimumSize: const Size(48, 48),
        ),
        icon: const Icon(Icons.arrow_back_rounded),
      ),
    );
  }
}

/// Aceptacion OBLIGATORIA del EULA antes de registrarse o iniciar sesion
/// (App Store Guideline 1.2). Incluye la clausula de tolerancia cero y enlaces
/// FUNCIONALES a las Condiciones de uso y a la Politica de privacidad.
class _TermsGate extends StatelessWidget {
  const _TermsGate({
    required this.accepted,
    required this.warning,
    required this.enabled,
    required this.onChanged,
  });

  final bool accepted;
  final bool warning;
  final bool enabled;
  final ValueChanged<bool?> onChanged;

  @override
  Widget build(BuildContext context) {
    final Color border = warning
        ? const Color(0xFFFF6B81)
        : accepted
            ? violet
            : Colors.white24;

    return Container(
      key: const ValueKey<String>('login-terms-gate'),
      padding: const EdgeInsets.fromLTRB(14, 10, 14, 12),
      decoration: BoxDecoration(
        color: warning ? const Color(0xF336202A) : const Color(0xD3222129),
        borderRadius: BorderRadius.circular(AppSpacing.radiusLg),
        border: Border.all(color: border, width: warning ? 1.6 : 1),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: <Widget>[
          InkWell(
            key: const ValueKey<String>('login-terms-checkbox'),
            onTap: enabled ? () => onChanged(!accepted) : null,
            borderRadius: BorderRadius.circular(AppSpacing.radiusMd),
            child: Padding(
              padding: const EdgeInsets.symmetric(vertical: 2),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: <Widget>[
                  Semantics(
                    checked: accepted,
                    label: 'Acepto las Condiciones de uso y la Política de '
                        'privacidad',
                    child: Checkbox(
                      value: accepted,
                      onChanged: enabled ? onChanged : null,
                      visualDensity: VisualDensity.compact,
                      materialTapTargetSize: MaterialTapTargetSize.padded,
                      side: BorderSide(
                        color: Colors.white.withValues(alpha: 0.75),
                        width: 1.6,
                      ),
                      checkColor: AppColors.black,
                      fillColor: WidgetStateProperty.resolveWith<Color>(
                        (Set<WidgetState> states) =>
                            states.contains(WidgetState.selected)
                                ? violet
                                : Colors.transparent,
                      ),
                    ),
                  ),
                  const SizedBox(width: 10),
                  const Expanded(
                    child: Text(
                      'Tengo 18 años o más y acepto las Condiciones de uso '
                      'y el EULA, y he leído la Política de privacidad. Attra tiene '
                      'tolerancia cero con el contenido ofensivo y con los '
                      'usuarios abusivos.',
                      style: TextStyle(
                        color: Colors.white,
                        fontSize: 13,
                        height: 1.4,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
          const SizedBox(height: 2),
          const Padding(
            padding: EdgeInsets.only(left: 34),
            child: AttraLegalLinksRow(
              color: Colors.white,
              fontSize: 12,
              alignment: WrapAlignment.start,
            ),
          ),
        ],
      ),
    );
  }
}

enum _AuthButtonStyle { light, glass, dark }

class _AuthButton extends StatelessWidget {
  const _AuthButton({
    super.key,
    required this.label,
    required this.leading,
    required this.onPressed,
    this.style = _AuthButtonStyle.glass,
    this.loading = false,
    this.enabled = true,
  });

  final String label;
  final Widget leading;
  final VoidCallback? onPressed;
  final _AuthButtonStyle style;
  final bool loading;

  /// Cuando es false el boton se ve atenuado pero SIGUE siendo pulsable, para
  /// que el toque avise de que falta aceptar el EULA (Guideline 1.2).
  final bool enabled;

  @override
  Widget build(BuildContext context) {
    final bool active = onPressed != null && !loading;
    final (Color background, Color foreground) = switch (style) {
      _AuthButtonStyle.light => (violet, night),
      _AuthButtonStyle.glass => (const Color(0xD3292833), Colors.white),
      _AuthButtonStyle.dark => (violet, night),
    };
    // The EULA guard remains the callback owner; enabled only changes emphasis.
    return FilledButton(
      onPressed: active ? onPressed : null,
      style: FilledButton.styleFrom(
        shape: const StadiumBorder(),
        textStyle: const TextStyle(fontWeight: FontWeight.w800, fontSize: 17),
        side: style == _AuthButtonStyle.glass
            ? const BorderSide(color: Colors.white24)
            : null,
        backgroundColor: enabled || style == _AuthButtonStyle.glass
            ? background
            : const Color(0xFF9C90C9),
        foregroundColor: foreground,
        minimumSize: const Size(48, 56),
        padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 16),
      ),
      child: Row(mainAxisSize: MainAxisSize.min, children: <Widget>[
        if (loading)
          MediaQuery.disableAnimationsOf(context)
              ? const Icon(Icons.more_horiz, size: 20)
              : const SizedBox(width: 20, height: 20, child: AttraSpinner())
        else
          leading,
        const SizedBox(width: 12),
        Flexible(child: Text(label, textAlign: TextAlign.center)),
      ]),
    );
  }
}

class _GoogleMark extends StatelessWidget {
  const _GoogleMark();

  @override
  Widget build(BuildContext context) {
    return const SizedBox(
      width: 21,
      height: 21,
      child: CustomPaint(painter: _GoogleMarkPainter()),
    );
  }
}

class _GoogleMarkPainter extends CustomPainter {
  const _GoogleMarkPainter();

  @override
  void paint(Canvas canvas, Size size) {
    final Rect ring = Rect.fromLTWH(
      size.width * 0.12,
      size.height * 0.12,
      size.width * 0.76,
      size.height * 0.76,
    );
    final Paint paint = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = size.width * 0.17
      ..strokeCap = StrokeCap.butt;

    void arc(Color color, double startDegrees, double sweepDegrees) {
      paint.color = color;
      canvas.drawArc(
        ring,
        startDegrees * math.pi / 180,
        sweepDegrees * math.pi / 180,
        false,
        paint,
      );
    }

    arc(const Color(0xFF4285F4), -45, 92);
    arc(const Color(0xFF34A853), 47, 88);
    arc(const Color(0xFFFBBC05), 135, 56);
    arc(const Color(0xFFEA4335), 191, 124);

    paint
      ..color = const Color(0xFF4285F4)
      ..strokeWidth = size.width * 0.17
      ..strokeCap = StrokeCap.square;
    canvas.drawLine(
      Offset(size.width * 0.50, size.height * 0.50),
      Offset(size.width * 0.90, size.height * 0.50),
      paint,
    );
  }

  @override
  bool shouldRepaint(covariant _GoogleMarkPainter oldDelegate) => false;
}

class _PhoneField extends StatelessWidget {
  const _PhoneField({
    required this.controller,
    required this.focusNode,
    required this.countryCode,
    required this.onCountryChanged,
    required this.enabled,
    this.onSubmitted,
  });

  final TextEditingController controller;
  final FocusNode focusNode;
  final String countryCode;
  final ValueChanged<CountryCode> onCountryChanged;
  final bool enabled;
  final ValueChanged<String>? onSubmitted;

  @override
  Widget build(BuildContext context) {
    return Semantics(
      textField: true,
      label: 'Número de teléfono',
      child: Container(
        constraints: const BoxConstraints(minHeight: 60),
        decoration: BoxDecoration(
          color: _loginSurface,
          borderRadius: BorderRadius.circular(AppSpacing.radiusLg),
          border: Border.all(
            color: focusNode.hasFocus ? violet : _loginLine,
            width: focusNode.hasFocus ? 1.6 : 1,
          ),
        ),
        child: Row(
          children: <Widget>[
            CountryCodePicker(
              onChanged: onCountryChanged,
              initialSelection: countryCode,
              favorite: const <String>['+34', '+1', '+52', '+57', '+54'],
              showCountryOnly: false,
              showOnlyCountryWhenClosed: false,
              alignLeft: false,
              enabled: enabled,
              padding: EdgeInsets.zero,
              flagWidth: 24,
              textStyle: const TextStyle(
                color: _loginInk,
                fontSize: 14,
                fontWeight: FontWeight.w700,
              ),
              dialogBackgroundColor: _loginSurface,
              barrierColor: Colors.black.withValues(alpha: 0.55),
              closeIcon: const Icon(
                Icons.close_rounded,
                color: _loginMuted,
              ),
              boxDecoration: BoxDecoration(
                color: _loginSurface,
                borderRadius: BorderRadius.circular(AppSpacing.radiusLg),
                border: Border.all(color: _loginLine),
              ),
              dialogItemPadding:
                  const EdgeInsets.symmetric(horizontal: 20, vertical: 10),
              dialogTextStyle: const TextStyle(
                color: _loginInk,
                fontSize: 15,
                fontWeight: FontWeight.w500,
              ),
              searchStyle: const TextStyle(color: _loginInk),
              searchDecoration: InputDecoration(
                hintText: 'Buscar país',
                hintStyle: const TextStyle(color: _loginMuted),
                prefixIcon:
                    const Icon(Icons.search_rounded, color: _loginMuted),
                filled: true,
                fillColor: _loginPaper,
                enabledBorder: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(AppSpacing.radiusMd),
                  borderSide: const BorderSide(color: _loginLine),
                ),
                focusedBorder: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(AppSpacing.radiusMd),
                  borderSide: const BorderSide(
                    color: _loginInk,
                    width: 1.5,
                  ),
                ),
              ),
            ),
            Container(width: 1, height: 28, color: _loginLine),
            Expanded(
              child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: 14),
                child: TextField(
                  controller: controller,
                  focusNode: focusNode,
                  enabled: enabled,
                  keyboardType: TextInputType.phone,
                  textInputAction: TextInputAction.done,
                  autofillHints: const <String>[
                    AutofillHints.telephoneNumberNational,
                  ],
                  onSubmitted: onSubmitted,
                  inputFormatters: <TextInputFormatter>[
                    FilteringTextInputFormatter.allow(RegExp(r'[\d\s\-]')),
                    LengthLimitingTextInputFormatter(18),
                  ],
                  style: const TextStyle(
                    color: _loginInk,
                    fontSize: 17,
                    fontWeight: FontWeight.w600,
                  ),
                  decoration: const InputDecoration(
                    hintText: '600 111 222',
                    hintStyle: TextStyle(
                      color: _loginMuted,
                      fontSize: 16,
                      fontWeight: FontWeight.w400,
                    ),
                    border: InputBorder.none,
                    enabledBorder: InputBorder.none,
                    focusedBorder: InputBorder.none,
                    filled: false,
                    isDense: true,
                    contentPadding: EdgeInsets.zero,
                  ),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// Seis casillas y un solo campo de verdad encima (invisible), para que pegar y
/// el autorrelleno del SMS sigan funcionando. El metal avanza por debajo de las
/// cifras que ya están.
class _SmsCodeField extends StatelessWidget {
  const _SmsCodeField({
    required this.controller,
    required this.focusNode,
    required this.enabled,
    this.onChanged,
    this.onSubmitted,
  });

  static const int _length = 6;
  static const double _height = 58;
  static const double _gap = 6;

  final TextEditingController controller;
  final FocusNode focusNode;
  final bool enabled;
  final ValueChanged<String>? onChanged;
  final ValueChanged<String>? onSubmitted;

  @override
  Widget build(BuildContext context) => SizedBox(
        height: _height,
        child: LayoutBuilder(
          builder: (BuildContext context, BoxConstraints box) =>
              ListenableBuilder(
            listenable: Listenable.merge(<Listenable>[controller, focusNode]),
            builder: (BuildContext context, _) {
              final String code = controller.text;
              final double cell =
                  (box.maxWidth - _gap * (_length - 1)) / _length;
              final double filled =
                  code.isEmpty ? 0 : code.length * (cell + _gap) - _gap;
              return Stack(
                children: <Widget>[
                  Row(
                    spacing: _gap,
                    children: <Widget>[
                      for (int i = 0; i < _length; i++)
                        Expanded(child: _cell(i, code.length)),
                    ],
                  ),
                  TweenAnimationBuilder<double>(
                    tween: Tween<double>(end: filled),
                    duration: AttraMotion.durationOf(
                        context, const Duration(milliseconds: 110)),
                    curve: AttraMotion.enter,
                    builder: (BuildContext context, double width, _) =>
                        SizedBox(
                      width: width,
                      height: _height,
                      child: width < cell * 0.5
                          ? null
                          : const MercuryCapsule(child: SizedBox.expand()),
                    ),
                  ),
                  ExcludeSemantics(
                    child: Row(
                      spacing: _gap,
                      children: <Widget>[
                        for (int i = 0; i < _length; i++)
                          Expanded(
                            child: SizedBox(
                              height: _height,
                              child: i < code.length
                                  ? Center(
                                      child: Text(
                                        code[i],
                                        textScaler: TextScaler.noScaling,
                                        style: const TextStyle(
                                          color: AppColors.brandInk,
                                          fontSize: 26,
                                          fontWeight: FontWeight.w800,
                                        ),
                                      ),
                                    )
                                  : null,
                            ),
                          ),
                      ],
                    ),
                  ),
                  Positioned.fill(child: _input()),
                ],
              );
            },
          ),
        ),
      );

  Widget _cell(int index, int typed) {
    final bool next = focusNode.hasFocus && index == typed;
    return Container(
      height: _height,
      decoration: BoxDecoration(
        // Bajo el metal no asoma la casilla.
        color: index < typed ? Colors.transparent : _loginSurface,
        borderRadius: BorderRadius.circular(18),
        border: Border.all(
          color: index < typed
              ? Colors.transparent
              : next
                  ? _loginInk
                  : _loginLine,
          width: next ? 1.8 : 1,
        ),
      ),
    );
  }

  Widget _input() => Semantics(
        label: 'Código SMS',
        child: TextSelectionTheme(
          data:
              const TextSelectionThemeData(selectionColor: Colors.transparent),
          child: TextField(
            controller: controller,
            focusNode: focusNode,
            enabled: enabled,
            expands: true,
            maxLines: null,
            showCursor: false,
            keyboardType: TextInputType.number,
            textInputAction: TextInputAction.done,
            autofillHints: const <String>[AutofillHints.oneTimeCode],
            onChanged: onChanged,
            onSubmitted: onSubmitted,
            inputFormatters: <TextInputFormatter>[
              FilteringTextInputFormatter.digitsOnly,
              LengthLimitingTextInputFormatter(_length),
            ],
            selectionControls: _NoHandles(),
            style: const TextStyle(color: Colors.transparent, fontSize: 16),
            decoration: const InputDecoration(
              filled: false,
              border: InputBorder.none,
              enabledBorder: InputBorder.none,
              focusedBorder: InputBorder.none,
              disabledBorder: InputBorder.none,
              contentPadding: EdgeInsets.symmetric(horizontal: 14),
            ),
          ),
        ),
      );
}

/// El texto real es invisible: sus tiradores tampoco deben verse.
class _NoHandles extends MaterialTextSelectionControls {
  @override
  Size getHandleSize(double textLineHeight) => Size.zero;

  @override
  Widget buildHandle(BuildContext context, TextSelectionHandleType type,
          double textLineHeight,
          [VoidCallback? onTap]) =>
      const SizedBox.shrink();
}

class _LoginError extends StatelessWidget {
  const _LoginError({required this.message});

  final String message;

  @override
  Widget build(BuildContext context) {
    return Semantics(
      container: true,
      liveRegion: true,
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 11),
        decoration: BoxDecoration(
          color: _loginInkSoft,
          borderRadius: BorderRadius.circular(AppSpacing.radiusMd),
        ),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: <Widget>[
            const Icon(
              Icons.info_outline_rounded,
              color: _loginInk,
              size: 19,
            ),
            const SizedBox(width: 9),
            Expanded(
              child: Text(
                message,
                style: const TextStyle(
                  color: _loginInk,
                  fontSize: 13,
                  height: 1.35,
                  fontWeight: FontWeight.w600,
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
