/// Format integer rupiah jadi "Rp 12.000" — dipakai widget-widget jastip
/// beranda (search bar, promo carousel, grid produk).
String formatRupiah(int v) {
  final s = v.toString();
  final buf = StringBuffer();
  for (int i = 0; i < s.length; i++) {
    final fromEnd = s.length - i;
    buf.write(s[i]);
    if (fromEnd > 1 && (fromEnd - 1) % 3 == 0) buf.write('.');
  }
  return 'Rp $buf';
}
