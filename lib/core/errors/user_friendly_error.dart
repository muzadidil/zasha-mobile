import 'package:dio/dio.dart';
import 'package:flutter/foundation.dart';
import '../api/api_client.dart';
import 'api_exception.dart';

/// Map any caught error to a string safe to display in UI.
///
/// Tujuan: cegah stack trace mentah (TypeError, FormatException,
/// NoSuchMethodError, dst) bocor ke SnackBar / AlertDialog / error widget.
///
/// Aturan:
///  - [ApiException] → `e.message` apa adanya. Backend sudah kirim pesan
///    user-friendly via Laravel validator atau domain exception
///    (BiddingException, OrderException, dll), sudah disetujui untuk UI.
///  - [DioException] → [ApiClient.humanDioMessage] — distinguish timeout
///    vs 5xx vs connection error, semua sudah bahasa user.
///  - Lainnya → fallback "Terjadi masalah, silakan hubungi admin." Stack
///    trace tetap di-log via [debugPrint] supaya dev bisa investigate di
///    console, tapi UI tidak expose internals.
String userFriendlyError(Object e) {
  if (e is ApiException) return e.message;
  if (e is DioException) return ApiClient.humanDioMessage(e);
  debugPrint('Unhandled error: $e');
  return 'Terjadi masalah, silakan hubungi admin.';
}
