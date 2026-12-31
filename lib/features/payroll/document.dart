import 'package:flutter/services.dart';
import 'package:pdf/pdf.dart';
import 'package:pdf/widgets.dart' as pw;
import '../../shared/models/models.dart';
import '../../core/utils/time.dart';

Map<String, int> earnings(Slip s) => {
  'Gaji pokok': s.salary,
  'Tunjangan tetap': s.allowance,
  'Lembur (${durationLabel(s.overtimeMinutes)})': s.overtimePay,
  'Bonus': s.bonus,
};
Map<String, int> deductions(Slip s) => {
  'BPJS': s.bpjs,
  'Pajak': s.tax,
  'Terlambat (${s.lateCount} kali)': s.lateFee,
  'Alpha (${s.absent} hari)': s.absentFee,
  'Potongan lain': s.deduction,
};

Future<Uint8List> salaryPdf(Slip s) async {
  require(s.issued.isNotEmpty, 'Slip belum diterbitkan.');
  final normal = pw.Font.ttf(await rootBundle.load('assets/fonts/Manrope.ttf'));
  final bold = pw.Font.ttf(
    await rootBundle.load('assets/fonts/ManropeBold.ttf'),
  );
  final doc = pw.Document(
    theme: pw.ThemeData.withFont(base: normal, bold: bold),
    title: 'Slip gaji ${s.nik} ${s.period}',
    author: 'RHRIS',
    compress: true,
  );
  const navy = PdfColor.fromInt(0xff0f172a),
      teal = PdfColor.fromInt(0xff08766d);
  pw.Widget row(String left, String right, {bool strong = false}) => pw.Padding(
    padding: const pw.EdgeInsets.symmetric(vertical: 4),
    child: pw.Row(
      mainAxisAlignment: pw.MainAxisAlignment.spaceBetween,
      children: [
        for (final v in [left, right])
          pw.Flexible(
            child: pw.Text(
              v,
              style: pw.TextStyle(
                fontSize: strong ? 12 : 10,
                color: strong ? teal : navy,
                fontWeight: strong ? pw.FontWeight.bold : pw.FontWeight.normal,
              ),
            ),
          ),
      ],
    ),
  );
  doc.addPage(
    pw.MultiPage(
      pageFormat: PdfPageFormat.a4,
      margin: const pw.EdgeInsets.all(44),
      build: (_) => [
        pw.Text(
          'RHRIS',
          style: pw.TextStyle(
            color: teal,
            fontSize: 18,
            fontWeight: pw.FontWeight.bold,
          ),
        ),
        pw.SizedBox(height: 18),
        pw.Text(
          'Slip gaji',
          style: pw.TextStyle(
            fontSize: 28,
            fontWeight: pw.FontWeight.bold,
            color: navy,
          ),
        ),
        row(
          dateLabel('${s.period}-01', 'MMMM yyyy'),
          'Terbit ${dateLabel(day(wib(DateTime.parse(s.issued))))}',
        ),
        pw.Divider(),
        row(s.name, s.nik, strong: true),
        row(s.department, 'Shift default  /  ${s.shift}'),
        pw.SizedBox(height: 10),
        row(
          'Hadir ${s.attended} hari     Sakit ${s.sick} hari',
          'Terlambat ${s.lateMinutes} menit',
        ),
        pw.Divider(),
        row('Pendapatan', money(s.gross), strong: true),
        for (final e in earnings(s).entries) row(e.key, money(e.value)),
        pw.Divider(),
        row('Potongan', money(s.discounts), strong: true),
        for (final e in deductions(s).entries) row(e.key, money(e.value)),
        pw.Divider(),
        row('Gaji bersih', money(s.net), strong: true),
        pw.SizedBox(height: 30),
        pw.Text(
          'Dokumen pribadi  /  ${s.id}',
          style: const pw.TextStyle(fontSize: 9, color: PdfColors.grey700),
        ),
      ],
    ),
  );
  return doc.save();
}
