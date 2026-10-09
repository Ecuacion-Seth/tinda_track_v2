/// Centralized input validation helpers for forms.
class AppValidators {
  /// Ensures the field is non-empty and contains non-whitespace characters.
  static String? required(String? value, {String message = 'This field is required'}) {
    if (value == null || value.trim().isEmpty) {
      return message;
    }
    return null;
  }

  /// Ensures a valid positive number (> 0).
  static String? positiveNumber(String? value, {String message = 'Enter a valid positive number (>0)'}) {
    if (value == null || value.trim().isEmpty) {
      return 'Amount is required';
    }
    final num = double.tryParse(value.trim());
    if (num == null || num <= 0) {
      return message;
    }
    return null;
  }

  /// Ensures a non-negative number (>= 0).
  static String? nonNegativeNumber(String? value, {String message = 'Enter a valid non-negative number (>=0)'}) {
    if (value == null || value.trim().isEmpty) {
      return 'Value is required';
    }
    final num = double.tryParse(value.trim());
    if (num == null || num < 0) {
      return message;
    }
    return null;
  }

  /// Ensures a valid integer count (> 0).
  static String? positiveInteger(String? value, {String message = 'Enter a valid integer count (>0)'}) {
    if (value == null || value.trim().isEmpty) {
      return 'Count is required';
    }
    final num = int.tryParse(value.trim());
    if (num == null || num <= 0) {
      return message;
    }
    return null;
  }

  /// Ensures a valid integer count (>= 0).
  static String? nonNegativeInteger(String? value, {String message = 'Enter a valid count (>=0)'}) {
    if (value == null || value.trim().isEmpty) {
      return 'Count is required';
    }
    final num = int.tryParse(value.trim());
    if (num == null || num < 0) {
      return message;
    }
    return null;
  }

  /// Optional barcode validation: if present, must contain digits only, max 13 digits.
  static String? barcode(String? value) {
    if (value == null || value.trim().isEmpty) return null;
    final clean = value.trim();
    if (!RegExp(r'^\d+$').hasMatch(clean)) {
      return 'Barcode must contain digits only';
    }
    if (clean.length > 13) {
      return 'Barcode cannot exceed 13 digits';
    }
    return null;
  }

  /// Optional phone number validation (PH mobile 11 digits: 09XXXXXXXXX or +639XXXXXXXXX).
  static String? phone(String? value) {
    if (value == null || value.trim().isEmpty) return null;
    final clean = value.trim().replaceAll(RegExp(r'[\s-]'), '');
    if (!RegExp(r'^(09\d{9}|\+639\d{9})$').hasMatch(clean)) {
      return 'Enter valid PH mobile number (e.g. 09171234567)';
    }
    return null;
  }
}
