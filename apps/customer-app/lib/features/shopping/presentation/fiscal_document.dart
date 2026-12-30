import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:intl/intl.dart' show Bidi;
import 'package:pdf/pdf.dart';
import 'package:pdf/widgets.dart' as pw;
import 'package:printing/printing.dart';
import 'package:white_cloud_customer/core/theme/app_theme.dart';
import 'package:white_cloud_customer/features/shopping/domain/shop_models.dart';
import 'package:white_cloud_customer/l10n/l10n.dart';

String _amount(int paise) => (paise / 100).toStringAsFixed(2);

Future<pw.Widget> _fiscalText(
  String value, {
  required double size,
  required double width,
}) async {
  if (value.runes.every((rune) => rune <= 0x7f)) {
    return pw.Text(value, style: pw.TextStyle(fontSize: size));
  }

  // Flutter's shaping and font fallback preserve scripts outside the PDF
  // standard font. ASCII fiscal amounts remain searchable vector text.
  const density = 3.0;
  final painter = TextPainter(
    text: TextSpan(
      text: value,
      style: TextStyle(
        fontFamily: CustomerType.body,
        fontWeight: FontWeight.w500,
        fontSize: size,
        color: Colors.black,
      ),
    ),
    textDirection: Bidi.detectRtlDirectionality(value)
        ? ui.TextDirection.rtl
        : ui.TextDirection.ltr,
  )..layout(maxWidth: width);
  final recorder = ui.PictureRecorder();
  final canvas = ui.Canvas(recorder)..scale(density);
  painter.paint(canvas, Offset.zero);
  final picture = recorder.endRecording();
  try {
    final raster = await picture.toImage(
      (painter.width * density).ceil(),
      (painter.height * density).ceil(),
    );
    try {
      final bytes = await raster.toByteData(format: ui.ImageByteFormat.png);
      if (bytes == null) {
        throw const FormatException('Could not encode fiscal document text');
      }
      return pw.Image(
        pw.MemoryImage(bytes.buffer.asUint8List()),
        width: painter.width,
        height: painter.height,
      );
    } finally {
      raster.dispose();
    }
  } finally {
    picture.dispose();
    painter.dispose();
  }
}

Future<Uint8List> fiscalPdf(Invoice invoice, {CreditDocument? credit}) async {
  final brand = await rootBundle.load(
    'packages/white_cloud_brand/derived/horizontal.png',
  );
  final doc = pw.Document(
    theme: pw.ThemeData.withFont(
      base: pw.Font.ttf(await rootBundle.load('assets/fonts/dmsans/500.ttf')),
      bold: pw.Font.ttf(await rootBundle.load('assets/fonts/dmsans/700.ttf')),
    ),
  );
  final rows = <List<String>>[];
  if (credit == null) {
    final items = [
      for (final line in invoice.lines) (line.name, line.quantity, line.tax),
      ('Delivery', 1, invoice.deliveryTax),
    ];
    for (final (name, count, tax) in items) {
      final taxable = tax.gross - tax.cgst - tax.sgst - tax.igst - tax.cess;
      rows.add([
        name,
        '$count',
        _amount(taxable),
        _amount(tax.cgst),
        _amount(tax.sgst),
        _amount(tax.igst),
        _amount(tax.cess),
        _amount(tax.gross),
      ]);
    }
  } else {
    for (final line in [...credit.lines, credit.delivery]) {
      rows.add([
        line.description,
        '${line.quantity}',
        _amount(line.taxable),
        _amount(line.cgst),
        _amount(line.sgst),
        _amount(line.igst),
        _amount(line.cess),
        _amount(line.taxable + line.cgst + line.sgst + line.igst + line.cess),
      ]);
    }
  }
  final number = credit?.note.number ?? invoice.number;
  final date = (credit?.note.issuedAt ?? invoice.issuedAt)
      .toLocal()
      .toIso8601String();
  final seller = await _fiscalText(
    '${invoice.seller}\n${invoice.billingAddress}\nGSTIN ${invoice.gstin}',
    size: 12,
    width: 470,
  );
  final delivery = await _fiscalText(
    'Ship to ${invoice.recipient}\n${invoice.deliveryAddress}\nPlace of supply ${invoice.placeOfSupply}',
    size: 12,
    width: 470,
  );
  final creditReason = credit == null
      ? null
      : await _fiscalText(credit.note.reason, size: 12, width: 470);
  final table = [
    for (final row in rows)
      [await _fiscalText(row.first, size: 9, width: 140), ...row.skip(1)],
  ];
  doc.addPage(
    pw.MultiPage(
      pageFormat: PdfPageFormat.a4,
      header: (_) =>
          pw.Image(pw.MemoryImage(brand.buffer.asUint8List()), width: 160),
      build: (_) => [
        pw.SizedBox(height: 16),
        pw.Text(
          '${credit == null ? "Invoice" : "Credit note"} $number',
          style: const pw.TextStyle(
            fontSize: 20,
            fontWeight: pw.FontWeight.bold,
          ),
        ),
        pw.Text('Issued $date'),
        pw.SizedBox(height: 12),
        seller,
        delivery,
        if (credit != null) ...[
          pw.Text('Original invoice ${credit.invoiceNumber}'),
          creditReason!,
        ],
        pw.SizedBox(height: 12),
        pw.TableHelper.fromTextArray(
          headers: [
            'Description',
            'Qty',
            'Taxable',
            'CGST',
            'SGST',
            'IGST',
            'Cess',
            'Gross',
          ],
          data: table,
          columnWidths:
              rows.any((row) => row.first.runes.any((rune) => rune > 0x7f))
              ? const {0: pw.FixedColumnWidth(150)}
              : null,
          headerStyle: const pw.TextStyle(
            fontWeight: pw.FontWeight.bold,
            fontSize: 9,
          ),
          cellStyle: const pw.TextStyle(fontSize: 9),
        ),
        pw.SizedBox(height: 12),
        pw.Text(
          '${credit == null ? "Total payable" : "Total credit"} INR ${_amount(credit?.note.amount ?? invoice.total)}',
          style: const pw.TextStyle(fontWeight: pw.FontWeight.bold),
        ),
      ],
    ),
  );
  return doc.save();
}

class FiscalActions extends StatelessWidget {
  const FiscalActions({required this.invoice, this.credit, super.key});
  final Invoice invoice;
  final CreditDocument? credit;

  Future<void> _run(BuildContext context, {required bool print}) async {
    try {
      final bytes = await fiscalPdf(invoice, credit: credit);
      final number = (credit?.note.number ?? invoice.number).replaceAll(
        RegExp(r'[^a-zA-Z0-9_-]'),
        '-',
      );
      if (print) {
        await Printing.layoutPdf(
          name: '$number.pdf',
          onLayout: (_) async => bytes,
        );
      } else {
        await Printing.sharePdf(bytes: bytes, filename: '$number.pdf');
      }
    } on Exception {
      if (context.mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text(context.l10n.documentUnavailable)),
        );
      }
    }
  }

  @override
  Widget build(BuildContext context) => Wrap(
    spacing: 8,
    children: [
      OutlinedButton.icon(
        icon: const Icon(Icons.print_outlined),
        onPressed: () => _run(context, print: true),
        label: Text(context.l10n.documentPrint),
      ),
      OutlinedButton.icon(
        icon: const Icon(Icons.ios_share),
        onPressed: () => _run(context, print: false),
        label: Text(context.l10n.documentSaveShare),
      ),
    ],
  );
}
