import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';

import 'core/theme/app_colors.dart';
import 'screens/home_shell.dart';

void main() {
  WidgetsFlutterBinding.ensureInitialized();
  runApp(const EldiruFlutterApp());
}

class EldiruFlutterApp extends StatelessWidget {
  final bool enableWebViews;
  final bool startAuthenticated;

  const EldiruFlutterApp({
    super.key,
    this.enableWebViews = true,
    this.startAuthenticated = false,
  });

  @override
  Widget build(BuildContext context) {
    final base = ThemeData(
      useMaterial3: true,
      colorScheme: ColorScheme.fromSeed(
        seedColor: AppColors.bluePrimary,
        primary: AppColors.blueTop,
        surface: AppColors.surface,
      ),
      scaffoldBackgroundColor: AppColors.bgCanvas,
    );

    return MaterialApp(
      title: 'EldiruKu AI',
      debugShowCheckedModeBanner: false,
      theme: base.copyWith(
        textTheme: GoogleFonts.plusJakartaSansTextTheme(base.textTheme),
      ),
      home: HomeShell(
        enableWebViews: enableWebViews,
        startAuthenticated: startAuthenticated,
      ),
    );
  }
}
