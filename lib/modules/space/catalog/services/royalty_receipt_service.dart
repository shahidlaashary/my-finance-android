import 'dart:typed_data';

import 'package:pdf/pdf.dart';
import 'package:pdf/widgets.dart' as pw;
import 'package:printing/printing.dart';

class RoyaltyReceiptService {
  const RoyaltyReceiptService._();

  static Future<Uint8List> buildPdf(Map<String, Object?> payment) async {
    final doc = pw.Document();
    final currency = (payment['currency_code'] ?? '').toString();
    final amount = (payment['amount'] as num?)?.toDouble() ?? 0;
    final paidBefore = (payment['paid_before'] as num?)?.toDouble() ?? 0;
    final total = (payment['total_payable'] as num?)?.toDouble() ?? 0;
    final remaining = (payment['remaining_after'] as num?)?.toDouble() ?? 0;
    final recipientType = (payment['recipient_type'] ?? '').toString().replaceAll('_', ' ');
    doc.addPage(pw.Page(
      pageFormat: PdfPageFormat.a4,
      margin: const pw.EdgeInsets.all(38),
      build: (context) => pw.Column(
        crossAxisAlignment: pw.CrossAxisAlignment.start,
        children: [
          pw.Text('MY FINANCE', style: pw.TextStyle(fontSize: 10, fontWeight: pw.FontWeight.bold)),
          pw.SizedBox(height: 5),
          pw.Text('ROYALTY PAYMENT RECEIPT',
              style: pw.TextStyle(fontSize: 20, fontWeight: pw.FontWeight.bold)),
          pw.SizedBox(height: 8),
          pw.Text('Receipt No: ${payment['receipt_number'] ?? ''}'),
          pw.Text('Payment Date: ${payment['payment_date'] ?? ''}'),
          pw.Divider(height: 28),
          pw.Text('PAID TO', style: pw.TextStyle(fontWeight: pw.FontWeight.bold, fontSize: 10)),
          pw.Text((payment['recipient_name'] ?? '').toString(),
              style: pw.TextStyle(fontSize: 16, fontWeight: pw.FontWeight.bold)),
          pw.Text(recipientType.toUpperCase()),
          pw.SizedBox(height: 14),
          pw.Text('Related Release / Track',
              style: pw.TextStyle(fontWeight: pw.FontWeight.bold, fontSize: 10)),
          pw.Text((payment['asset_name'] ?? '').toString()),
          pw.SizedBox(height: 20),
          _line('Total payable', '$currency ${total.toStringAsFixed(2)}'),
          _line('Previous payments', '$currency ${paidBefore.toStringAsFixed(2)}'),
          _line('This payment', '$currency ${amount.toStringAsFixed(2)}'),
          _line('Remaining balance', '$currency ${remaining.toStringAsFixed(2)}'),
          _line('Payment reference', (payment['reference'] ?? '—').toString()),
          _line('Payment wallet', (payment['wallet_name'] ?? '—').toString()),
          pw.Spacer(),
          pw.Divider(),
          pw.SizedBox(height: 24),
          pw.Row(children: [
            pw.Expanded(child: pw.Text('Authorized Signature')),
            pw.Expanded(child: pw.Align(alignment: pw.Alignment.centerRight, child: pw.Text('________________________'))),
          ]),
          pw.SizedBox(height: 18),
          pw.Center(child: pw.Text('This receipt confirms the royalty payment recorded above.',
              style: const pw.TextStyle(fontSize: 9))),
        ],
      ),
    ));
    return doc.save();
  }

  static Future<void> share(Map<String, Object?> payment) async {
    await Printing.sharePdf(
      bytes: await buildPdf(payment),
      filename: 'royalty_receipt_${payment['receipt_number'] ?? 'payment'}.pdf',
    );
  }

  static pw.Widget _line(String label, String value) => pw.Padding(
    padding: const pw.EdgeInsets.symmetric(vertical: 5),
    child: pw.Row(children: [
      pw.Expanded(child: pw.Text(label)),
      pw.Text(value, style: pw.TextStyle(fontWeight: pw.FontWeight.bold)),
    ]),
  );
}
