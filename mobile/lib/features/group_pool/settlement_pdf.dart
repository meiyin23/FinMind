import 'dart:typed_data';

import 'package:pdf/pdf.dart';
import 'package:pdf/widgets.dart' as pw;

import '../../core/avatar_colors.dart';
import '../../core/currency.dart';
import 'group_pool_repository.dart';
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
  required List<GroupExpenseModel> expenses,
  required List<ExpenseSplitModel> splits,
}) async {
  final doc = pw.Document();
  final symbol = currencySymbol(group.currency);

  String nameFor(String uid) {
    for (final m in members) {
      if (m.uid == uid) return m.displayName;
    }
    return 'Someone';
  }

  final sortedExpenses = List<GroupExpenseModel>.from(expenses)
    ..sort((a, b) => a.date.compareTo(b.date));

  List<ExpenseSplitModel> splitsFor(String expenseId) =>
      splits.where((s) => s.expenseId == expenseId).toList();

  final paidByTotals = <String, double>{};
  final owedTotals = <String, double>{};
  for (final e in expenses) {
    paidByTotals[e.paidByUid] = (paidByTotals[e.paidByUid] ?? 0) + e.amount;
  }
  for (final s in splits) {
    owedTotals[s.memberUid] = (owedTotals[s.memberUid] ?? 0) + s.amount;
  }
  final settledTotals = <String, double>{};
  for (final s in paid) {
    settledTotals[s.fromUid] = (settledTotals[s.fromUid] ?? 0) + s.amount;
    settledTotals[s.toUid] = (settledTotals[s.toUid] ?? 0) - s.amount;
  }
  final netBalances = computeNetGroupBalances(expenses, splits, paid);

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
          'Settle Up - ${group.name}',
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
        pw.SizedBox(height: 24),
        pw.Text(
          'Balance Summary',
          style: pw.TextStyle(fontSize: 14, fontWeight: pw.FontWeight.bold),
        ),
        pw.SizedBox(height: 4),
        pw.Text(
          'Net balance = total paid - total share of expenses + net settlements '
          'already paid. A positive net balance means that member is owed '
          'money; a negative one means they still owe money. The outstanding '
          'transfers above are the smallest set of payments that clears every '
          'net balance to zero.',
          style: const pw.TextStyle(fontSize: 9, color: PdfColors.grey600),
        ),
        pw.SizedBox(height: 8),
        pw.Table(
          border: pw.TableBorder.all(color: PdfColors.grey300),
          columnWidths: const {
            0: pw.FlexColumnWidth(2),
            1: pw.FlexColumnWidth(1.4),
            2: pw.FlexColumnWidth(1.4),
            3: pw.FlexColumnWidth(1.4),
            4: pw.FlexColumnWidth(1.4),
          },
          children: [
            pw.TableRow(
              decoration: const pw.BoxDecoration(color: PdfColors.grey200),
              children: [
                _headerCell('Member'),
                _headerCell('Paid'),
                _headerCell('Share of expenses'),
                _headerCell('Settled so far'),
                _headerCell('Net balance'),
              ],
            ),
            for (final m in members)
              pw.TableRow(
                children: [
                  _cell(personChip(m.uid)),
                  _cell(
                    pw.Text(
                      '$symbol ${(paidByTotals[m.uid] ?? 0).toStringAsFixed(2)}',
                    ),
                  ),
                  _cell(
                    pw.Text(
                      '$symbol ${(owedTotals[m.uid] ?? 0).toStringAsFixed(2)}',
                    ),
                  ),
                  _cell(
                    pw.Text(
                      '$symbol ${(settledTotals[m.uid] ?? 0).toStringAsFixed(2)}',
                    ),
                  ),
                  _cell(
                    pw.Text(
                      '$symbol ${(netBalances[m.uid] ?? 0).toStringAsFixed(2)}',
                      style: pw.TextStyle(fontWeight: pw.FontWeight.bold),
                    ),
                  ),
                ],
              ),
          ],
        ),
        pw.SizedBox(height: 24),
        pw.Text(
          'All transactions',
          style: pw.TextStyle(fontSize: 14, fontWeight: pw.FontWeight.bold),
        ),
        pw.SizedBox(height: 8),
        if (sortedExpenses.isEmpty)
          pw.Text('No expenses recorded.')
        else
          pw.Column(
            crossAxisAlignment: pw.CrossAxisAlignment.start,
            children: [
              for (final e in sortedExpenses)
                pw.Container(
                  margin: const pw.EdgeInsets.only(bottom: 10),
                  padding: const pw.EdgeInsets.all(10),
                  decoration: pw.BoxDecoration(
                    border: pw.Border.all(color: PdfColors.grey300),
                    borderRadius: pw.BorderRadius.circular(6),
                  ),
                  child: pw.Column(
                    crossAxisAlignment: pw.CrossAxisAlignment.start,
                    children: [
                      pw.Row(
                        crossAxisAlignment: pw.CrossAxisAlignment.start,
                        children: [
                          pw.Expanded(
                            child: pw.Column(
                              crossAxisAlignment: pw.CrossAxisAlignment.start,
                              children: [
                                pw.Text(
                                  e.description.isEmpty
                                      ? '(no description)'
                                      : e.description,
                                  style: pw.TextStyle(
                                    fontWeight: pw.FontWeight.bold,
                                  ),
                                ),
                                pw.SizedBox(height: 2),
                                pw.Text(
                                  e.date.toString().split(' ').first,
                                  style: const pw.TextStyle(
                                    fontSize: 9,
                                    color: PdfColors.grey600,
                                  ),
                                ),
                              ],
                            ),
                          ),
                          pw.Text(
                            '$symbol ${e.amount.toStringAsFixed(2)}',
                            style: pw.TextStyle(fontWeight: pw.FontWeight.bold),
                          ),
                        ],
                      ),
                      pw.SizedBox(height: 6),
                      pw.Row(
                        children: [
                          pw.Text(
                            'Paid by  ',
                            style: const pw.TextStyle(
                              fontSize: 9,
                              color: PdfColors.grey600,
                            ),
                          ),
                          personChip(e.paidByUid),
                        ],
                      ),
                      pw.SizedBox(height: 6),
                      pw.Text(
                        'Split',
                        style: const pw.TextStyle(
                          fontSize: 9,
                          color: PdfColors.grey600,
                        ),
                      ),
                      for (final s in splitsFor(e.id))
                        pw.Padding(
                          padding: const pw.EdgeInsets.only(top: 3),
                          child: pw.Row(
                            mainAxisAlignment:
                                pw.MainAxisAlignment.spaceBetween,
                            children: [
                              personChip(s.memberUid),
                              pw.Text(
                                '$symbol ${s.amount.toStringAsFixed(2)}',
                              ),
                            ],
                          ),
                        ),
                    ],
                  ),
                ),
            ],
          ),
      ],
    ),
  );

  return doc.save();
}
