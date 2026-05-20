class Validators {
  static String? required(String? value, {String message = 'Wajib diisi'}) {
    if (value == null || value.trim().isEmpty) return message;
    return null;
  }

  static String? email(String? value) {
    if (value == null || value.isEmpty) return 'Email wajib diisi';
    final regex = RegExp(r'^[^@\s]+@[^@\s]+\.[^@\s]+$');
    if (!regex.hasMatch(value)) return 'Format email tidak valid';
    return null;
  }

  static String? phone(String? value) {
    if (value == null || value.isEmpty) return 'No HP wajib diisi';
    final regex = RegExp(r'^(\+62|62|0)8[1-9][0-9]{6,11}$');
    if (!regex.hasMatch(value)) return 'Format no HP tidak valid';
    return null;
  }

  static String? minLength(String? value, int min) {
    if (value == null || value.length < min) {
      return 'Minimal $min karakter';
    }
    return null;
  }
}
