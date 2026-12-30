/// How the app looks and feels, as the student set it.
library;

enum Shade {
  phone('Like the phone'),
  light('Light'),
  dark('Dark');

  final String label;
  const Shade(this.label);
}

class Style {
  final Shade shade;

  /// Whether the phone answers a touch with a short tick.
  final bool hasTouch;

  const Style({this.shade = Shade.phone, this.hasTouch = true});

  factory Style.fromJson(Map<String, Object?> json) => Style(
    shade: Shade.values.asNameMap()[json['shade']] ?? Shade.phone,
    hasTouch: json['touch'] != false,
  );

  Map<String, Object?> toJson() => {'shade': shade.name, 'touch': hasTouch};

  Style copyWith({Shade? shade, bool? hasTouch}) =>
      Style(shade: shade ?? this.shade, hasTouch: hasTouch ?? this.hasTouch);
}
