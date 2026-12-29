import 'package:flutter/material.dart';

import '../../../widgets/attra_attraction.dart';
import '../../../widgets/attra_backgrounds.dart';

/// Pantalla de arranque: se ve mientras se resuelve la sesión.
///
/// Una gota se abre hasta ser la Λ y, mientras dura la espera, sus gotas
/// pequeñas dan vueltas. Al llegar desde el acceso continúa donde lo dejó el
/// código: las seis cifras ya se habían fundido en una sola gota.
class SplashScreen extends StatelessWidget {
  const SplashScreen({super.key});

  @override
  Widget build(BuildContext context) => Scaffold(
        body: AttraGradientBackground(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          child: Center(
            child: Semantics(
              label: 'Cargando. Conexiones que importan',
              liveRegion: true,
              child: const ExcludeSemantics(
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: <Widget>[
                    AttraAttraction(
                      scene: AttractionScene.brand,
                      waiting: true,
                      formsOnEntry: true,
                      height: 190,
                    ),
                    SizedBox(height: 18),
                    Text(
                      'Conexiones que importan',
                      textAlign: TextAlign.center,
                      style: TextStyle(
                        color: Colors.white,
                        fontSize: 15,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
      );
}
