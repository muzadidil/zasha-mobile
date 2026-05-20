import 'package:intl/intl.dart';

class Formatters {
  static final _rupiah = NumberFormat.currency(
    locale: 'id_ID',
    symbol: 'Rp ',
    decimalDigits: 0,
  );

  static String rupiah(num value) => _rupiah.format(value);

  static String dateTime(DateTime dt) =>
      DateFormat('dd MMM yyyy HH:mm', 'id_ID').format(dt);
}
