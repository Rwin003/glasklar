/// Spacing and corner radius design tokens for consistent layout rhythm.
abstract final class AppSpacing {
  static const double xs = 4;
  static const double sm = 8;
  static const double md = 12;
  static const double lg = 16;
  static const double xl = 24;
  static const double xxl = 32;

  /// Default horizontal screen margin.
  static const double screenPadding = 20;

  /// Bottom clearance so scrollable content never sits behind the floating nav bar.
  static const double floatingNavClearance = 108;

  // Border radii
  static const double chipRadius = 12;
  static const double listCardRadius = 20;
  static const double cardRadius = 22;
  static const double navRadius = 24;
  static const double sheetRadius = 24;
}
