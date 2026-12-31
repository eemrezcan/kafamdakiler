import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:kafamdakiler/config/app_theme.dart';

void main() {
  testWidgets('every weight of the theme is in the app, nothing is fetched', (tester) async {
    await tester.runAsync(() async {
      AppTheme.light;
      AppTheme.dark;
      for (final w in [FontWeight.w400, FontWeight.w500, FontWeight.w600, FontWeight.w700]) {
        GoogleFonts.inter(fontWeight: w);
      }
      // Throws when a weight has no file in assets/google_fonts.
      await GoogleFonts.pendingFonts();
    });
  });
}
