class TextScaleOption {
  final String key;
  final String label;
  final double scale;
  const TextScaleOption(this.key, this.label, this.scale);
}

const textScaleOptions = [
  TextScaleOption('small', 'Small', 0.88),
  TextScaleOption('default', 'Default', 1.0),
  TextScaleOption('large', 'Large', 1.15),
  TextScaleOption('extraLarge', 'Extra large', 1.3),
];

double textScaleFromKey(String? key) {
  for (final o in textScaleOptions) {
    if (o.key == key) return o.scale;
  }
  return 1.0;
}

String textScaleLabelFromKey(String? key) {
  for (final o in textScaleOptions) {
    if (o.key == key) return o.label;
  }
  return 'Default';
}
