/// Minimal RFC-4180-style CSV helpers.
String csvEscape(Object? value) {
  final text = value?.toString() ?? '';
  if (text.contains(',') ||
      text.contains('"') ||
      text.contains('\n') ||
      text.contains('\r')) {
    return '"${text.replaceAll('"', '""')}"';
  }
  return text;
}

/// Joins a row of values into one CSV line using CRLF per the spec.
String csvRow(Iterable<Object?> values) =>
    values.map(csvEscape).join(',');
