import 'package:flutter/material.dart';

/// EldiruKu AI × KasKu Atmospheric Royal Cobalt Design Tokens.
class AppColors {
  AppColors._();

  static const Color bgCanvas = Color(0xFFF9FAFC);
  static const Color surface = Color(0xFFFFFFFF);
  static const Color surfaceElevated = Color(0xFFF3F5F9);
  static const Color surfaceSoftBlue = Color(0xFFF4F8FE);

  static const Color blueTop = Color(0xFF2A5BC4);
  static const Color blueMid = Color(0xFF3E6FD4);
  static const Color bluePrimary = Color(0xFF437CEF);
  static const Color blueSky = Color(0xFF6B99F2);
  static const Color blueSoft = Color(0xFFEDF3FF);
  static const Color blueBorder = Color(0xFFC7DAFE);

  static const Color ink = Color(0xFF143352);
  static const Color inkDark = Color(0xFF0C2036);
  static const Color inkMuted = Color(0xFF677B92);
  static const Color inkTertiary = Color(0xFF8B95AC);

  static const Color okInk = Color(0xFF00A846);
  static const Color okBg = Color(0xFFEAF9F0);
  static const Color okBorder = Color(0xFFBBF7D0);

  static const Color errInk = Color(0xFFC6381E);
  static const Color errBg = Color(0xFFFEF2F0);
  static const Color errBorder = Color(0xFFFECACA);

  static const Color warnInk = Color(0xFFB45309);
  static const Color warnBg = Color(0xFFFFFBEB);
  static const Color warnBorder = Color(0xFFFDE68A);

  static const Color effortViolet = Color(0xFF7456F2);
  static const Color effortIndigo = Color(0xFF5B6CF0);

  static const LinearGradient atmosphericHeader = LinearGradient(
    begin: Alignment.topCenter,
    end: Alignment.bottomCenter,
    colors: [
      blueTop,
      blueMid,
      blueSky,
      bgCanvas,
    ],
    stops: [0.0, 0.42, 0.72, 1.0],
  );

  static const LinearGradient primaryButtonGradient = LinearGradient(
    begin: Alignment.topLeft,
    end: Alignment.bottomRight,
    colors: [
      blueTop,
      bluePrimary,
      Color(0xFF6596F8),
    ],
  );

  static List<BoxShadow> get copilotCardShadow => [
        BoxShadow(
          color: ink.withOpacity(0.06),
          blurRadius: 3,
          offset: const Offset(0, 1),
        ),
        BoxShadow(
          color: ink.withOpacity(0.07),
          blurRadius: 18,
          offset: const Offset(0, 8),
        ),
        BoxShadow(
          color: bluePrimary.withOpacity(0.09),
          blurRadius: 32,
          spreadRadius: -4,
          offset: const Offset(0, 14),
        ),
      ];
}
