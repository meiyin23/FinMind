/// A small, explicit spacing scale (4px base unit) used in place of ad hoc
/// magic-number padding/gaps, so rhythm stays consistent across screens.
class Spacing {
  static const xs = 4.0;
  static const sm = 8.0;
  static const md = 12.0;
  static const lg = 16.0;
  static const xl = 20.0;
  static const xxl = 24.0;
  static const xxxl = 32.0;
}

/// A small, explicit corner-radius scale, mirroring [Spacing]'s role for
/// border radii.
class Corners {
  static const sm = 12.0;
  static const md = 14.0;
  static const lg = 16.0;
  static const xl = 20.0;
}
