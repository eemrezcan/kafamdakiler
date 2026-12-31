import 'dart:async';

import 'package:google_fonts/google_fonts.dart';

/// Every test takes the font from the app's assets, as the app does.
Future<void> testExecutable(FutureOr<void> Function() testMain) async {
  GoogleFonts.config.allowRuntimeFetching = false;
  await testMain();
}
