import 'package:flutter/services.dart' show rootBundle;
import 'package:intl/intl.dart';
import 'package:pdf/pdf.dart';
import 'package:pdf/widgets.dart' as pw;
import 'package:printing/printing.dart';

import '../domain/bidding_order.dart';

/// Nota PDF sisi PELANGGAN — layout identik dengan nota mitra
/// (`zasha-mitra/.../jastip_nota_pdf_builder.dart`): kertas thermal 58mm,
/// kop 1 baris, titik dua sub-detail sejajar, footer promosi ekosistem.
///
/// Dua sumber rincian:
///  - Order jastip katalog → `jastip_items` (backend kirim via key rincian,
///    lihat BiddingOrder.fromJson: `json['rincian'] ?? json['jastip_items']`)
///  - Order jasa umum → tabel rincian pelanggan [{keterangan, nominal}]

const _navy = PdfColor.fromInt(0xFF1F2F65);
const _gold = PdfColor.fromInt(0xFFC9A227);
const _slate600 = PdfColor.fromInt(0xFF475569);
const _slate200 = PdfColor.fromInt(0xFFE2E8F0);

const _alamatZasha =
    'Jl. Seokarno Hatta, Dusun. Krajan, Desa Karangsono, Bangsalsari';

final _notaFormat = PdfPageFormat(
  58 * PdfPageFormat.mm,
  double.infinity,
  marginAll: 3 * PdfPageFormat.mm,
);

String _rupiah(num v) =>
    'Rp ${NumberFormat.decimalPattern('id_ID').format(v.round())}';

class _SubRow {
  final String label;
  final String value;
  const _SubRow(this.label, this.value);
}

class _ItemRow {
  final String nama;
  final String qtyLabel;
  final int subtotal;
  final List<_SubRow> subs;
  const _ItemRow({
    required this.nama,
    this.qtyLabel = '',
    required this.subtotal,
    this.subs = const [],
  });
}

class _TotalRow {
  final String label;
  final int nominal;
  final bool bold;
  const _TotalRow(this.label, this.nominal, {this.bold = false});
}

/// Generate & bagikan nota PDF untuk order pelanggan (jastip maupun jasa).
Future<void> exportPelangganNotaPdf({
  required BiddingOrder order,
  String pelangganNama = '',
}) async {
  pw.MemoryImage? logo;
  try {
    final bytes = await rootBundle.load('assets/images/zs-mark.png');
    logo = pw.MemoryImage(bytes.buffer.asUint8List());
  } catch (_) {
    logo = null;
  }

  final doc = _buildDocument(order, pelangganNama, logo);
  final bytes = await doc.save();
  final kode = order.id > 0 ? '${order.id}' : order.uuid;
  await Printing.sharePdf(bytes: bytes, filename: 'nota_zasha_$kode.pdf');
}

pw.Document _buildDocument(
  BiddingOrder order,
  String pelangganNama,
  pw.MemoryImage? logo,
) {
  final items = <_ItemRow>[];
  var totalItems = 0;
  var adaJastipItems = false;

  final rincian = order.rincian;
  if (rincian is List) {
    for (final raw in rincian) {
      if (raw is! Map) continue;
      final item = raw.cast<String, dynamic>();

      if (item.containsKey('qty') || item.containsKey('varians')) {
        // Bentuk jastip_items: {nama, qty, subtotal, varians[]}
        adaJastipItems = true;
        final subtotal = _asInt(item['subtotal']);
        totalItems += subtotal;
        items.add(_ItemRow(
          nama: (item['nama'] ?? 'Produk').toString(),
          qtyLabel: 'x${_asInt(item['qty'])}',
          subtotal: subtotal,
          subs: [
            if (item['varians'] is List)
              for (final v in (item['varians'] as List).whereType<Map>())
                _SubRow(
                  (v['nama_group'] ?? '').toString(),
                  _varianLabel(v.cast<String, dynamic>()),
                ),
          ],
        ));
      } else {
        // Bentuk rincian jasa: {keterangan, nominal}
        final ket = (item['keterangan'] ?? '').toString().trim();
        final nominal = _asInt(item['nominal']);
        if (ket.isEmpty && nominal == 0) continue;
        totalItems += nominal;
        items.add(_ItemRow(nama: ket.isEmpty ? '—' : ket, subtotal: nominal));
      }
    }
  }

  if (items.isEmpty) {
    final desc =
        (order.title ?? order.deskripsi ?? order.kategori.nama).trim();
    items.add(_ItemRow(
      nama: desc.isEmpty ? order.kategori.nama : desc,
      subtotal: 0,
    ));
  }

  final biaya = order.hargaSepakat ?? order.hargaAjuan;
  final biayaLabel = adaJastipItems
      ? (order.hargaSepakat != null ? 'Ongkir' : 'Est. Ongkir')
      : (order.hargaSepakat != null ? 'Biaya Jasa' : 'Harga Ajuan');
  final totals = <_TotalRow>[
    if (totalItems > 0)
      _TotalRow(adaJastipItems ? 'Total Produk' : 'Total Rincian', totalItems),
    _TotalRow(biayaLabel, biaya),
    _TotalRow('Grand Total', totalItems + biaya, bold: true),
  ];

  final tanggal = order.createdAt != null
      ? DateFormat('d MMM yyyy, HH:mm', 'id_ID').format(order.createdAt!)
      : '-';
  final judul = adaJastipItems ? 'NOTA PESANAN JASTIP' : 'NOTA PESANAN';
  final orderKode = order.id > 0 ? '${order.id}' : order.uuid;
  final tokoMitra = order.jastipToko?.nama ?? order.zasha?.nama ?? '';

  final doc = pw.Document();
  doc.addPage(
    pw.Page(
      pageFormat: _notaFormat,
      build: (context) => pw.Column(
        crossAxisAlignment: pw.CrossAxisAlignment.stretch,
        children: [
          _header(logo, judul, orderKode, tanggal),
          pw.SizedBox(height: 6),
          pw.Divider(color: _gold, thickness: 1),
          pw.SizedBox(height: 6),
          _itemTable(items),
          pw.SizedBox(height: 4),
          pw.Divider(color: _slate200, thickness: 0.75),
          pw.SizedBox(height: 4),
          for (final t in totals) ...[
            if (t.bold) ...[
              pw.Divider(color: _slate200, thickness: 0.75),
              pw.SizedBox(height: 4),
            ],
            _totalRow(t.label, _rupiah(t.nominal), bold: t.bold),
            pw.SizedBox(height: t.bold ? 4 : 2),
          ],
          pw.SizedBox(height: 6),
          pw.Divider(color: _slate200, thickness: 0.75),
          pw.SizedBox(height: 6),
          _footerRow('Pelanggan', pelangganNama.isEmpty ? '-' : pelangganNama),
          _footerRow(
              'Alamat', order.alamat.trim().isEmpty ? '-' : order.alamat),
          if (order.jadwalMulai != null)
            _footerRow('Jadwal acara', _formatJadwal(order.jadwalMulai!)),
          _footerRow('Toko/mitra', tokoMitra.isEmpty ? '-' : tokoMitra),
          pw.SizedBox(height: 8),
          pw.Divider(color: _slate200, thickness: 0.75),
          pw.SizedBox(height: 5),
          _footerPromo(),
        ],
      ),
    ),
  );
  return doc;
}

String _varianLabel(Map<String, dynamic> v) {
  final nama = (v['nama_varian'] ?? '').toString();
  final subopsi = (v['subopsi'] ?? '').toString().trim();
  final tambah = _asInt(v['tambah_harga']);
  final label = subopsi.isEmpty ? nama : '$nama ($subopsi)';
  return tambah > 0 ? '$label (+${_rupiah(tambah)})' : label;
}

int _asInt(dynamic v) {
  if (v == null) return 0;
  if (v is num) return v.toInt();
  return int.tryParse(v.toString()) ?? 0;
}

// Nama bulan hand-rolled — DateFormat 'id_ID' butuh initializeDateFormatting
// yang tidak pernah dipanggil app; aman tanpa dependensi locale data.
const List<String> _bulanSingkatId = [
  'Jan', 'Feb', 'Mar', 'Apr', 'Mei', 'Jun',
  'Jul', 'Agu', 'Sep', 'Okt', 'Nov', 'Des',
];

String _formatJadwal(DateTime d) {
  final jam = '${d.hour.toString().padLeft(2, '0')}'
      ':${d.minute.toString().padLeft(2, '0')}';
  return '${d.day} ${_bulanSingkatId[d.month - 1]} ${d.year}, $jam';
}

// ── Bagian layout (mirror builder mitra) ────────────────────────────────

pw.Widget _header(
    pw.MemoryImage? logo, String judul, String kode, String tanggal) {
  return pw.Column(
    crossAxisAlignment: pw.CrossAxisAlignment.center,
    children: [
      if (logo != null) ...[
        pw.Image(logo, width: 14 * PdfPageFormat.mm),
        pw.SizedBox(height: 4),
      ],
      pw.FittedBox(
        fit: pw.BoxFit.scaleDown,
        child: pw.Text(
          _alamatZasha,
          maxLines: 1,
          style: const pw.TextStyle(fontSize: 6, color: _slate600),
        ),
      ),
      pw.SizedBox(height: 5),
      pw.Text(
        judul,
        style: pw.TextStyle(
          fontSize: 8.5,
          fontWeight: pw.FontWeight.bold,
          color: _navy,
        ),
      ),
      pw.SizedBox(height: 2),
      // Cop nota — ID + tanggal SATU baris hemat ruang.
      // Pemisah pakai '|' ASCII — glyph '•'/'·' TIDAK ada di font bawaan
      // PDF (Helvetica base-14), render jadi kotak rusak di nota.
      pw.FittedBox(
        fit: pw.BoxFit.scaleDown,
        child: pw.Text(
          'ID Order: $kode | $tanggal',
          maxLines: 1,
          style: const pw.TextStyle(fontSize: 6.5, color: _slate600),
        ),
      ),
    ],
  );
}

pw.Widget _itemTable(List<_ItemRow> items) {
  return pw.Table(
    columnWidths: const {
      0: pw.FlexColumnWidth(5),
      1: pw.FlexColumnWidth(1.6),
      2: pw.FlexColumnWidth(2.6),
    },
    border: const pw.TableBorder(
      horizontalInside: pw.BorderSide(color: _slate200, width: 0.5),
    ),
    defaultVerticalAlignment: pw.TableCellVerticalAlignment.top,
    children: [
      pw.TableRow(
        children: [
          _cell('Item', bold: true, header: true),
          _cell('Qty', bold: true, header: true, align: pw.TextAlign.center),
          _cell('Subtotal',
              bold: true, header: true, align: pw.TextAlign.right),
        ],
      ),
      for (final item in items)
        pw.TableRow(
          children: [
            pw.Padding(
              padding: const pw.EdgeInsets.symmetric(vertical: 3),
              child: pw.Column(
                crossAxisAlignment: pw.CrossAxisAlignment.start,
                children: [
                  pw.Text(
                    item.nama,
                    style: pw.TextStyle(
                        fontSize: 7.5, fontWeight: pw.FontWeight.bold),
                  ),
                  if (item.subs.isNotEmpty)
                    pw.Padding(
                      padding: const pw.EdgeInsets.only(top: 1),
                      child: _subTable(item.subs),
                    ),
                ],
              ),
            ),
            _cell(item.qtyLabel, align: pw.TextAlign.center),
            _cell(_rupiah(item.subtotal), align: pw.TextAlign.right),
          ],
        ),
    ],
  );
}

/// Kolom label fixed-width supaya titik dua ":" sejajar lurus ke bawah.
pw.Widget _subTable(List<_SubRow> subs) {
  return pw.Table(
    columnWidths: const {
      0: pw.FixedColumnWidth(13 * PdfPageFormat.mm),
      1: pw.FixedColumnWidth(2.2 * PdfPageFormat.mm),
      2: pw.FlexColumnWidth(),
    },
    defaultVerticalAlignment: pw.TableCellVerticalAlignment.top,
    children: [
      for (final s in subs)
        pw.TableRow(
          children: [
            pw.Text(s.label,
                style: const pw.TextStyle(fontSize: 6.5, color: _slate600)),
            pw.Text(':',
                style: const pw.TextStyle(fontSize: 6.5, color: _slate600)),
            pw.Text(s.value,
                style: const pw.TextStyle(fontSize: 6.5, color: _slate600)),
          ],
        ),
    ],
  );
}

pw.Widget _cell(
  String text, {
  bool bold = false,
  bool header = false,
  pw.TextAlign align = pw.TextAlign.left,
}) {
  return pw.Padding(
    padding: const pw.EdgeInsets.symmetric(vertical: 3),
    child: pw.Text(
      text,
      textAlign: align,
      style: pw.TextStyle(
        fontSize: header ? 7 : 7.5,
        fontWeight: bold ? pw.FontWeight.bold : pw.FontWeight.normal,
        color: header ? _navy : PdfColors.black,
      ),
    ),
  );
}

pw.Widget _totalRow(String label, String value, {bool bold = false}) {
  return pw.Row(
    mainAxisAlignment: pw.MainAxisAlignment.spaceBetween,
    children: [
      pw.Text(label,
          style: pw.TextStyle(
            fontSize: bold ? 8.5 : 7.5,
            color: _slate600,
            fontWeight: bold ? pw.FontWeight.bold : pw.FontWeight.normal,
          )),
      pw.Text(value,
          style: pw.TextStyle(
            fontSize: bold ? 9 : 7.5,
            fontWeight: pw.FontWeight.bold,
            color: bold ? _navy : PdfColors.black,
          )),
    ],
  );
}

pw.Widget _footerRow(String label, String value) {
  return pw.Padding(
    padding: const pw.EdgeInsets.only(bottom: 4),
    child: pw.Column(
      crossAxisAlignment: pw.CrossAxisAlignment.start,
      children: [
        pw.Text(label,
            style: pw.TextStyle(
              fontSize: 6.5,
              color: _slate600,
              fontWeight: pw.FontWeight.bold,
            )),
        pw.Text(value, style: const pw.TextStyle(fontSize: 7.5)),
      ],
    ),
  );
}

/// Footer promosi ekosistem Zasha — font kecil (6pt) + tiap nilai dikunci
/// 1 baris (FittedBox scaleDown) supaya TIDAK pernah wrap/bertumpuk di
/// kertas 58mm. cs.zasha.online sengaja DIHAPUS (permintaan Muzadidil,
/// 23 Juli 2026) — 3 link saja. Mirror builder nota mitra.
pw.Widget _footerPromo() {
  const links = [
    _SubRow('Web Pelanggan', 'zasha.online'),
    _SubRow('Web Mitra', 'mitra.zasha.online'),
    _SubRow('Blog Info', 'blog.zasha.online'),
  ];
  return pw.Column(
    crossAxisAlignment: pw.CrossAxisAlignment.stretch,
    children: [
      pw.Table(
        columnWidths: const {
          0: pw.FixedColumnWidth(15 * PdfPageFormat.mm),
          1: pw.FixedColumnWidth(2 * PdfPageFormat.mm),
          2: pw.FlexColumnWidth(),
        },
        defaultVerticalAlignment: pw.TableCellVerticalAlignment.middle,
        children: [
          for (final l in links)
            pw.TableRow(
              children: [
                pw.Padding(
                  padding: const pw.EdgeInsets.only(bottom: 2),
                  child: pw.Text(l.label,
                      maxLines: 1,
                      style:
                          const pw.TextStyle(fontSize: 6, color: _slate600)),
                ),
                pw.Text(':',
                    style: const pw.TextStyle(fontSize: 6, color: _slate600)),
                pw.Align(
                  alignment: pw.Alignment.centerLeft,
                  child: pw.FittedBox(
                    fit: pw.BoxFit.scaleDown,
                    child: pw.Text(l.value,
                        maxLines: 1,
                        style: pw.TextStyle(
                          fontSize: 6,
                          color: _navy,
                          fontWeight: pw.FontWeight.bold,
                        )),
                  ),
                ),
              ],
            ),
        ],
      ),
      pw.SizedBox(height: 4),
      pw.Center(
        child: pw.FittedBox(
          fit: pw.BoxFit.scaleDown,
          child: pw.Text(
            'Terima kasih sudah pesan lewat Zasha.online',
            maxLines: 1,
            style: const pw.TextStyle(fontSize: 6.5, color: _slate600),
          ),
        ),
      ),
    ],
  );
}
