import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:google_mobile_ads/google_mobile_ads.dart';

/// Servicio de anuncios (AdMob). Inicializa el SDK y resuelve el ad unit id del
/// anuncio nativo según plataforma. En DEBUG usa los IDs de TEST de Google
/// (siempre rellenan, no generan ingresos ni riesgo de baneo). En release se
/// usan los reales (defínelos al publicar — ver constantes abajo).
///
/// Solo móvil: en web/desktop es no-op (AdMob no aplica).
class AdsService {
  AdsService._();
  static final AdsService instance = AdsService._();

  bool _initialized = false;
  bool get supported =>
      !kIsWeb &&
      nativeAdUnitId.isNotEmpty &&
      (defaultTargetPlatform == TargetPlatform.android ||
          defaultTargetPlatform == TargetPlatform.iOS);

  // --- IDs de TEST de Google (válidos en cualquier app, solo desarrollo) ---
  static const String _testNativeAndroid =
      'ca-app-pub-3940256099942544/2247696110';
  static const String _testNativeIos = 'ca-app-pub-3940256099942544/3986624511';

  // --- IDs REALES (rellénalos con los de tu cuenta AdMob al publicar) ---
  static const String _prodNativeAndroid =
      String.fromEnvironment('ADMOB_NATIVE_ANDROID');
  static const String _prodNativeIos =
      String.fromEnvironment('ADMOB_NATIVE_IOS');

  Future<void> init() async {
    if (_initialized || !supported) return;
    _initialized = true;
    try {
      await MobileAds.instance.initialize();
    } catch (e) {
      if (kDebugMode) debugPrint('[ads] init falló -> $e');
    }
  }

  /// Ad unit id del anuncio nativo. Test en debug. Sin ID real se desactiva en release.
  String get nativeAdUnitId {
    final bool android = !kIsWeb && Platform.isAndroid;
    if (kReleaseMode) {
      final String prod = android ? _prodNativeAndroid : _prodNativeIos;
      return RegExp(r'^ca-app-pub-[0-9]{16}/[0-9]{10}$').hasMatch(prod) &&
              !prod.startsWith('ca-app-pub-3940256099942544/')
          ? prod
          : '';
    }
    return android ? _testNativeAndroid : _testNativeIos;
  }
}
