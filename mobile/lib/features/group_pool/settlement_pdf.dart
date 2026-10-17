import 'dart:typed_data';

import 'package:pdf/pdf.dart';
import 'package:pdf/widgets.dart' as pw;

import '../../core/avatar_colors.dart';
import '../../core/currency.dart';
import 'models.dart';
import 'settlement.dart';

PdfColor _pdfColorFor(String uid) =>
    PdfColor.fromInt(avatarColorFor(uid).toARGB32());

pw.Widget _headerCell(String text) => pw.Padding(
  padding: const pw.EdgeInsets.all(8),
  child: pw.Text(text, style: pw.TextStyle(fontWeight: pw.FontWeight.bold)),
);

pw.Widget _cell(pw.Widget child) =>
    pw.Padding(padding: const pw.EdgeInsets.all(8), child: child);

Future<Uint8List> buildSettlementPdf({
  required GroupModel group,
  required List<GroupMemberModel> members,
  required List<SettlementTransfer> transfers,
  required List<SettlementTransactionModel> paid,
}) async {
  final doc = pw.Document();
  final symbol = currencySymbol(group.currency);

  String nameFor(String uid) {
    for (final m in members) {
      if (m.uid == uid) return m.displayName;
    }
    return 'Someone';
  }

  pw.Widget personChip(String uid) {
    return pw.Row(
      mainAxisSize: pw.MainAxisSize.min,
      children: [
        pw.Container(
          width: 10,
          height: 10,
          decoration: pw.BoxDecoration(
            color: _pdfColorFor(uid),
            shape: pw.BoxShape.circle,
          ),
        ),
        pw.SizedBox(width: 6),
        pw.Text(nameFor(uid)),
      ],
    );
  }

  pw.Widget transferTable(List<List<pw.Widget>> rows) {
    return pw.Table(
      border: pw.TableBorder.all(color: PdfColors.grey300),
      columnWidths: const {
        0: pw.FlexColumnWidth(2),
        1: pw.FlexColumnWidth(2),
        2: pw.FlexColumnWidth(1.2),
      },
      children: [
        pw.TableRow(
          decoration: const pw.BoxDecoration(color: PdfColors.grey200),
          children: [
            _headerCell('From'),
            _headerCell('To'),
            _headerCell('Amount'),
          ],
        ),
        for (final row in rows) pw.TableRow(children: row),
      ],
    );
  }

  doc.addPage(
    pw.MultiPage(
      pageFormat: PdfPageFormat.a4,
      build: (context) => [
        pw.Text(
          'Settle Up — ${group.name}',
          style: pw.TextStyle(fontSize: 20, fontWeight: pw.FontWeight.bold),
        ),
        pw.SizedBox(height: 4),
        pw.Text(
          'Generated ${DateTime.now().toString().split('.').first}',
          style: const pw.TextStyle(fontSize: 10, color: PdfColors.grey600),
        ),
        pw.SizedBox(height: 20),
        pw.Text(
          'Outstanding transfers',
          style: pw.TextStyle(fontSize: 14, fontWeight: pw.FontWeight.bold),
        ),
        pw.SizedBox(height: 8),
        if (transfers.isEmpty)
          pw.Text('Everyone is settled up.')
        else
          transferTable([
            for (final t in transfers)
              [
                _cell(personChip(t.fromUid)),
                _cell(personChip(t.toUid)),
                _cell(pw.Text('$symbol ${t.amount.toStringAsFixed(2)}')),
              ],
          ]),
        if (paid.isNotEmpty) ...[
          pw.SizedBox(height: 24),
          pw.Text(
            'Settled',
            style: pw.TextStyle(fontSize: 14, fontWeight: pw.FontWeight.bold),
          ),
          pw.SizedBox(height: 8),
          transferTable([
            for (final s in paid)
              [
                _cell(personChip(s.fromUid)),
                _cell(personChip(s.toUid)),
                _cell(pw.Text('$symbol ${s.amount.toStringAsFixed(2)}')),
              ],
          ]),
        ],
      ],
    ),
  );

  return doc.save();
}
