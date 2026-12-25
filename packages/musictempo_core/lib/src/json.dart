/// Checks the `version` field of a decoded document.
void checkVersion(Map<String, Object?> json) {
  if (json['version'] != 1) {
    throw FormatException('unsupported version: ${json['version']}');
  }
}

/// Reads a field of type [T], or throws [FormatException].
T field<T>(Map<String, Object?> json, String name) {
  final value = json[name];
  if (value is T) return value;
  throw FormatException('missing or invalid field "$name"');
}
