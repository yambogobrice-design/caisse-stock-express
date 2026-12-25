import 'dart:convert';
import 'dart:io';

import 'package:csv/csv.dart';
import 'package:flutter/services.dart' show rootBundle;
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';
import 'package:pdf/pdf.dart';
import 'package:pdf/widgets.dart' as pw;
import 'package:share_plus/share_plus.dart';

import '../../../core/utils/date_ranges.dart';
import '../../../core/utils/formatters.dart';
import '../../auth/domain/entities.dart';
import '../../customers/domain/entities.dart';
import '../../sales/domain/entities.dart';
import '../domain/entities.dart';

/// Génération de documents professionnels (reçus, rapports PDF, exports CSV)
/// et partage natif via la feuille de partage du système.
class ExportService {
  static const _regularAsset = 'assets/fonts/Poppins-Regular.ttf';
  static const _semiboldAsset = 'assets/fonts/Poppins-SemiBold.ttf';
  static const _boldAsset = 'assets/fonts/Poppins-Bold.ttf';

  static const _primary = PdfColor.fromInt(0xFF14532D);
  static const _primarySoft = PdfColor.fromInt(0xFFDCFCE7);
  static const _accent = PdfColor.fromInt(0xFFF97316);
  static const _grey = PdfColor.fromInt(0xFF5B6B62);
  static const _border = PdfColor.fromInt(0xFFE2E8E3);
  static const _danger = PdfColor.fromInt(0xFFDC2626);

  Future<pw.ThemeData> _theme() async {
    final regular = pw.Font.ttf(await rootBundle.load(_regularAsset));
    final semibold = pw.Font.ttf(await rootBundle.load(_semiboldAsset));
    final bold = pw.Font.ttf(await rootBundle.load(_boldAsset));
    return pw.ThemeData.withFont(
      base: regular,
      bold: bold,
      italic: regular,
      boldItalic: bold,
      fontFallback: [regular, semibold, bold],
    );
  }

  Future<Directory> _outputDir() async {
    final temp = await getTemporaryDirectory();
    final dir = Directory(p.join(temp.path, 'exports'));
    if (!await dir.exists()) await dir.create(recursive: true);
    return dir;
  }

  String _stamp(DateTime date) {
    final l = date.toLocal();
    String two(int v) => v.toString().padLeft(2, '0');
    return '${l.year}${two(l.month)}${two(l.day)}_${two(l.hour)}${two(l.minute)}${two(l.second)}';
  }

  String _slug(String input) {
    final cleaned = input
        .toLowerCase()
        .replaceAll(RegExp(r'[^a-z0-9]+'), '_')
        .replaceAll(RegExp(r'^_+|_+$'), '');
    return cleaned.isEmpty ? 'export' : cleaned;
  }

  // ---------------------------------------------------------------------------
  // Reçu de vente
  // ---------------------------------------------------------------------------

  Future<File> buildReceiptPdf({
    required SaleDetails details,
    required Shop shop,
    Customer? customer,
  }) async {
    final theme = await _theme();
    final doc = pw.Document(title: 'Reçu ${details.sale.receiptNumber}');
    final sale = details.sale;
    final isCancelled = sale.status == 'cancelled';

    doc.addPage(
      pw.MultiPage(
        pageFormat: PdfPageFormat.a4,
        theme: theme,
        margin: const pw.EdgeInsets.all(28),
        build: (context) => [
          pw.Container(
            padding: const pw.EdgeInsets.all(18),
            decoration: const pw.BoxDecoration(
              color: _primary,
              borderRadius: pw.BorderRadius.all(pw.Radius.circular(12)),
            ),
            child: pw.Row(
              crossAxisAlignment: pw.CrossAxisAlignment.start,
              children: [
                pw.Expanded(
                  child: pw.Column(
                    crossAxisAlignment: pw.CrossAxisAlignment.start,
                    children: [
                      pw.Text(
                        shop.name,
                        style: pw.TextStyle(
                          fontSize: 18,
                          fontWeight: pw.FontWeight.bold,
                          color: PdfColors.white,
                        ),
                      ),
                      if (shop.address != null)
                        pw.Text(shop.address!,
                            style: const pw.TextStyle(
                                fontSize: 9, color: PdfColors.grey200)),
                      if (shop.phone != null)
                        pw.Text(shop.phone!,
                            style: const pw.TextStyle(
                                fontSize: 9, color: PdfColors.grey200)),
                    ],
                  ),
                ),
                pw.Column(
                  crossAxisAlignment: pw.CrossAxisAlignment.end,
                  children: [
                    pw.Text(
                      'REÇU DE VENTE',
                      style: pw.TextStyle(
                        fontSize: 12,
                        fontWeight: pw.FontWeight.bold,
                        color: _accent,
                        letterSpacing: 1.2,
                      ),
                    ),
                    pw.SizedBox(height: 4),
                    pw.Text(
                      sale.receiptNumber,
                      style: pw.TextStyle(
                        fontSize: 11,
                        fontWeight: pw.FontWeight.bold,
                        color: PdfColors.white,
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ),
          pw.SizedBox(height: 16),
          if (isCancelled)
            pw.Container(
              width: double.infinity,
              margin: const pw.EdgeInsets.only(bottom: 12),
              padding: const pw.EdgeInsets.all(10),
              decoration: pw.BoxDecoration(
                color: const PdfColor.fromInt(0xFFFEE2E2),
                borderRadius: pw.BorderRadius.all(pw.Radius.circular(8)),
              ),
              child: pw.Text(
                'VENTE ANNULÉE',
                textAlign: pw.TextAlign.center,
                style: pw.TextStyle(
                  color: _danger,
                  fontWeight: pw.FontWeight.bold,
                  fontSize: 12,
                ),
              ),
            ),
          pw.Row(
            mainAxisAlignment: pw.MainAxisAlignment.spaceBetween,
            children: [
              pw.Column(
                crossAxisAlignment: pw.CrossAxisAlignment.start,
                children: [
                  pw.Text('Date',
                      style: const pw.TextStyle(fontSize: 8, color: _grey)),
                  pw.Text(formatDateTimeIso(sale.saleDate),
                      style: pw.TextStyle(
                          fontSize: 10, fontWeight: pw.FontWeight.bold)),
                ],
              ),
              pw.Column(
                crossAxisAlignment: pw.CrossAxisAlignment.end,
                children: [
                  pw.Text('Client',
                      style: const pw.TextStyle(fontSize: 8, color: _grey)),
                  pw.Text(customer?.name ?? 'Client de passage',
                      style: pw.TextStyle(
                          fontSize: 10, fontWeight: pw.FontWeight.bold)),
                  if (customer?.phone != null)
                    pw.Text(customer!.phone!,
                        style: const pw.TextStyle(fontSize: 9, color: _grey)),
                ],
              ),
            ],
          ),
          pw.SizedBox(height: 14),
          _itemsTable(details),
          pw.SizedBox(height: 14),
          pw.Row(
            crossAxisAlignment: pw.CrossAxisAlignment.start,
            children: [
              pw.Expanded(
                child: pw.Column(
                  crossAxisAlignment: pw.CrossAxisAlignment.start,
                  children: [
                    pw.Text('Paiements',
                        style: pw.TextStyle(
                            fontSize: 10,
                            fontWeight: pw.FontWeight.bold,
                            color: _primary)),
                    pw.SizedBox(height: 4),
                    if (details.payments.isEmpty)
                      pw.Text('Aucun encaissement immédiat (vente à crédit).',
                          style: const pw.TextStyle(fontSize: 9, color: _grey))
                    else
                      ...details.payments.map((payment) => pw.Padding(
                            padding: const pw.EdgeInsets.only(bottom: 2),
                            child: pw.Text(
                              '${_methodLabel(payment.method)} : ${formatMoney(payment.amount)}'
                              '${payment.reference == null ? '' : ' (réf. ${payment.reference})'}',
                              style: const pw.TextStyle(fontSize: 9),
                            ),
                          )),
                    if (isCancelled && sale.note != null) ...[
                      pw.SizedBox(height: 8),
                      pw.Text(sale.note!,
                          style: const pw.TextStyle(fontSize: 8, color: _grey)),
                    ],
                  ],
                ),
              ),
              pw.SizedBox(width: 24),
              pw.Container(
                width: 220,
                padding: const pw.EdgeInsets.all(12),
                decoration: pw.BoxDecoration(
                  color: const PdfColor.fromInt(0xFFF1F5F2),
                  borderRadius: pw.BorderRadius.all(pw.Radius.circular(10)),
                ),
                child: pw.Column(
                  children: [
                    _totalLine('Sous-total', formatMoney(sale.subtotal)),
                    _totalLine('Remise', '- ${formatMoney(sale.discount)}'),
                    pw.Divider(color: _border),
                    _totalLine('TOTAL', formatMoney(sale.total), bold: true),
                    _totalLine('Montant payé', formatMoney(sale.amountPaid)),
                    if (sale.changeGiven > 0)
                      _totalLine('Monnaie rendue', formatMoney(sale.changeGiven)),
                    if (sale.creditAmount > 0)
                      _totalLine(
                        'Reste à crédit',
                        formatMoney(sale.creditAmount),
                        color: _danger,
                        bold: true,
                      ),
                  ],
                ),
              ),
            ],
          ),
          pw.SizedBox(height: 24),
          pw.Center(
            child: pw.Text(
              'Merci de votre visite !',
              style: pw.TextStyle(
                  fontSize: 9, color: _grey, fontWeight: pw.FontWeight.bold),
            ),
          ),
        ],
      ),
    );

    final dir = await _outputDir();
    final file = File(p.join(
      dir.path,
      'recu_${_slug(sale.receiptNumber)}.pdf',
    ));
    await file.writeAsBytes(await doc.save(), flush: true);
    return file;
  }

  pw.Widget _itemsTable(SaleDetails details) {
    pw.Widget cell(String text,
        {bool bold = false, pw.TextAlign align = pw.TextAlign.left}) {
      return pw.Padding(
        padding: const pw.EdgeInsets.symmetric(horizontal: 8, vertical: 6),
        child: pw.Text(
          text,
          textAlign: align,
          style: pw.TextStyle(
            fontSize: 9,
            fontWeight: bold ? pw.FontWeight.bold : pw.FontWeight.normal,
          ),
        ),
      );
    }

    return pw.Table(
      border: pw.TableBorder.all(color: _border, width: 0.6),
      columnWidths: const {
        0: pw.FlexColumnWidth(4),
        1: pw.FlexColumnWidth(1),
        2: pw.FlexColumnWidth(2),
        3: pw.FlexColumnWidth(1.6),
        4: pw.FlexColumnWidth(2),
      },
      children: [
        pw.TableRow(
          decoration: const pw.BoxDecoration(color: _primarySoft),
          children: [
            cell('Désignation', bold: true),
            cell('Qté', bold: true, align: pw.TextAlign.right),
            cell('Prix unit.', bold: true, align: pw.TextAlign.right),
            cell('Remise', bold: true, align: pw.TextAlign.right),
            cell('Total', bold: true, align: pw.TextAlign.right),
          ],
        ),
        ...details.items.map(
          (item) => pw.TableRow(
            children: [
              cell(item.productName),
              cell('${item.quantity}', align: pw.TextAlign.right),
              cell(formatMoney(item.unitPrice), align: pw.TextAlign.right),
              cell(formatMoney(item.discount), align: pw.TextAlign.right),
              cell(formatMoney(item.lineTotal),
                  align: pw.TextAlign.right, bold: true),
            ],
          ),
        ),
      ],
    );
  }

  pw.Widget _totalLine(
    String label,
    String value, {
    bool bold = false,
    PdfColor? color,
  }) {
    return pw.Padding(
      padding: const pw.EdgeInsets.symmetric(vertical: 2),
      child: pw.Row(
        mainAxisAlignment: pw.MainAxisAlignment.spaceBetween,
        children: [
          pw.Text(label,
              style: pw.TextStyle(
                fontSize: bold ? 10 : 9,
                color: color ?? PdfColors.black,
                fontWeight: bold ? pw.FontWeight.bold : pw.FontWeight.normal,
              )),
          pw.Text(value,
              style: pw.TextStyle(
                fontSize: bold ? 10 : 9,
                color: color ?? PdfColors.black,
                fontWeight: bold ? pw.FontWeight.bold : pw.FontWeight.normal,
              )),
        ],
      ),
    );
  }

  // ---------------------------------------------------------------------------
  // Rapport financier PDF
  // ---------------------------------------------------------------------------

  Future<File> buildReportPdf(ReportBundle bundle) async {
    final theme = await _theme();
    final doc = pw.Document(title: 'Rapport ${bundle.shop.name}');
    final s = bundle.summary;
    final periodLabel = bundle.period.preset == PeriodPreset.custom
        ? '${formatDate(bundle.period.start)} au ${formatDate(bundle.period.end.subtract(const Duration(days: 1)))}'
        : '${bundle.period.label} (${formatDate(bundle.period.start)} - ${formatDate(bundle.period.end.subtract(const Duration(days: 1)))})';
    final stockValue = bundle.products.fold<int>(0, (sum, p) => sum + p.stockValue);
    final outCount = bundle.products.where((p) => p.stockQty <= 0).length;
    final lowCount = bundle.products
        .where((p) => p.stockQty > 0 && p.stockQty <= p.alertThreshold)
        .length;

    doc.addPage(
      pw.MultiPage(
        pageFormat: PdfPageFormat.a4,
        theme: theme,
        margin: const pw.EdgeInsets.all(28),
        footer: (context) => pw.Container(
          margin: const pw.EdgeInsets.only(top: 8),
          child: pw.Row(
            mainAxisAlignment: pw.MainAxisAlignment.spaceBetween,
            children: [
              pw.Text(
                '${bundle.shop.name} • Généré le ${formatDateTime(bundle.generatedAt)}',
                style: const pw.TextStyle(fontSize: 8, color: _grey),
              ),
              pw.Text(
                'Page ${context.pageNumber}/${context.pagesCount}',
                style: const pw.TextStyle(fontSize: 8, color: _grey),
              ),
            ],
          ),
        ),
        build: (context) => [
          pw.Container(
            padding: const pw.EdgeInsets.all(18),
            decoration: const pw.BoxDecoration(
              color: _primary,
              borderRadius: pw.BorderRadius.all(pw.Radius.circular(12)),
            ),
            child: pw.Row(
              mainAxisAlignment: pw.MainAxisAlignment.spaceBetween,
              crossAxisAlignment: pw.CrossAxisAlignment.start,
              children: [
                pw.Expanded(
                  child: pw.Column(
                    crossAxisAlignment: pw.CrossAxisAlignment.start,
                    children: [
                      pw.Text(bundle.shop.name,
                          style: pw.TextStyle(
                            fontSize: 18,
                            fontWeight: pw.FontWeight.bold,
                            color: PdfColors.white,
                          )),
                      pw.SizedBox(height: 2),
                      pw.Text('Rapport d’activité',
                          style: const pw.TextStyle(
                              fontSize: 11, color: _accent)),
                      pw.SizedBox(height: 4),
                      pw.Text(periodLabel,
                          style: const pw.TextStyle(
                              fontSize: 9, color: PdfColors.grey200)),
                    ],
                  ),
                ),
                pw.Column(
                  crossAxisAlignment: pw.CrossAxisAlignment.end,
                  children: [
                    pw.Text('CAISSE & STOCK',
                        style: pw.TextStyle(
                          fontSize: 10,
                          fontWeight: pw.FontWeight.bold,
                          color: PdfColors.white,
                          letterSpacing: 1,
                        )),
                    pw.Text('EXPRESS',
                        style: pw.TextStyle(
                          fontSize: 10,
                          fontWeight: pw.FontWeight.bold,
                          color: _accent,
                          letterSpacing: 1,
                        )),
                  ],
                ),
              ],
            ),
          ),
          pw.SizedBox(height: 16),
          _sectionTitle('Synthèse financière'),
          pw.Row(
            children: [
              _kpi('Chiffre d’affaires', formatMoney(s.revenue)),
              pw.SizedBox(width: 8),
              _kpi('Bénéfice net', formatMoney(s.netProfit),
                  highlight: s.netProfit >= 0 ? _primary : _danger),
              pw.SizedBox(width: 8),
              _kpi('Encaissements', formatMoney(s.totalCollected),
                  highlight: _accent),
            ],
          ),
          pw.SizedBox(height: 10),
          _keyValueTable([
            ['Chiffre d’affaires (ventes terminées)', formatMoney(s.revenue)],
            ['Coût des marchandises vendues', '- ${formatMoney(s.cogs)}'],
            ['Marge brute', formatMoney(s.grossMargin)],
            ['Recettes diverses', '+ ${formatMoney(s.otherIncome)}'],
            ['Dépenses', '- ${formatMoney(s.expenses)}'],
            ['Bénéfice net estimé', formatMoney(s.netProfit)],
            ['Ventes encaissées immédiatement', formatMoney(s.salesCollected)],
            ['Remboursements de crédits encaissés', formatMoney(s.debtsCollected)],
            ['Total encaissé (ventes + crédits + recettes)', formatMoney(s.totalCollected)],
            ['Crédits accordés sur la période', formatMoney(s.creditGranted)],
            ['Nombre de ventes', '${s.salesCount}'],
          ]),
          pw.SizedBox(height: 6),
          pw.Text(
            'Rappel : le chiffre d’affaires (facturation), les encaissements (flux réels) et le bénéfice (marge − charges) sont trois indicateurs distincts.',
            style: const pw.TextStyle(fontSize: 8, color: _grey),
          ),
          _sectionTitle('Mouvements de caisse (espèces)'),
          _keyValueTable([
            ['Ventes encaissées en espèces', formatMoney(bundle.cashFlow.salesCash)],
            ['Remboursements de crédits en espèces', formatMoney(bundle.cashFlow.debtRepaymentsCash)],
            ['Recettes diverses en espèces', formatMoney(bundle.cashFlow.otherIncomeCash)],
            ['Dépenses payées en espèces', '- ${formatMoney(bundle.cashFlow.expensesCash)}'],
            ['Monnaie rendue', '- ${formatMoney(bundle.cashFlow.saleChange)}'],
            ['Variation nette de caisse', formatMoney(bundle.cashFlow.net)],
          ]),
          pw.Text(
            'Les fonds des tontines sont suivis séparément et ne sont pas inclus dans la caisse commerciale.',
            style: const pw.TextStyle(fontSize: 8, color: _grey),
          ),
          _sectionTitle('Ventes (${bundle.salesDetails.length})'),
          if (bundle.salesDetails.isEmpty)
            _emptyLine('Aucune vente sur la période.')
          else
            _salesTable(bundle.salesDetails, limit: 80),
          _sectionTitle('Dépenses (${bundle.expenses.length})'),
          if (bundle.expenses.isEmpty)
            _emptyLine('Aucune dépense sur la période.')
          else
            _expensesTable(bundle),
          _sectionTitle('Recettes diverses (${bundle.incomes.length})'),
          if (bundle.incomes.isEmpty)
            _emptyLine('Aucune recette diverse sur la période.')
          else
            _incomesTable(bundle),
          _sectionTitle('Crédits clients en cours (${bundle.openDebts.length})'),
          if (bundle.openDebts.isEmpty)
            _emptyLine('Aucun crédit en cours.')
          else
            _debtsTable(bundle),
          _sectionTitle('Stock'),
          _keyValueTable([
            ['Produits actifs', '${bundle.products.length}'],
            ['Ruptures de stock', '$outCount'],
            ['Stocks faibles', '$lowCount'],
            ['Valeur du stock (prix d’achat)', formatMoney(stockValue)],
          ]),
          ...bundle.products
              .where((p) => p.stockQty <= p.alertThreshold)
              .take(15)
              .map((p) => pw.Padding(
                    padding: const pw.EdgeInsets.only(top: 4),
                    child: pw.Text(
                      '• ${p.name} : ${p.stockQty} en stock (seuil ${p.alertThreshold})',
                      style: const pw.TextStyle(fontSize: 8.5, color: _danger),
                    ),
                  )),
          _sectionTitle('Tontines (${bundle.tontines.length})'),
          if (bundle.tontines.isEmpty)
            _emptyLine('Aucune tontine enregistrée.')
          else
            ...bundle.tontines.map((report) => pw.Container(
                  margin: const pw.EdgeInsets.only(bottom: 8),
                  padding: const pw.EdgeInsets.all(10),
                  decoration: pw.BoxDecoration(
                    border: pw.Border.all(color: _border, width: 0.7),
                    borderRadius: pw.BorderRadius.all(pw.Radius.circular(8)),
                  ),
                  child: pw.Column(
                    crossAxisAlignment: pw.CrossAxisAlignment.start,
                    children: [
                      pw.Text(report.tontine.name,
                          style: pw.TextStyle(
                              fontSize: 10, fontWeight: pw.FontWeight.bold)),
                      pw.SizedBox(height: 4),
                      pw.Text(
                        'Collecté : ${formatMoney(report.stats.totalCollected)} • '
                        'Distribué : ${formatMoney(report.stats.totalDistributed)} • '
                        'Solde : ${formatMoney(report.stats.balance)}',
                        style: const pw.TextStyle(fontSize: 8.5),
                      ),
                      pw.Text(
                        'Membres : ${report.stats.membersCount} • '
                        'Attendu : ${formatMoney(report.stats.expectedTotal)} • '
                        'Retards : ${formatMoney(report.stats.lateTotal)} '
                        '(${report.stats.lateMembersCount} membre(s))',
                        style: const pw.TextStyle(fontSize: 8.5, color: _grey),
                      ),
                    ],
                  ),
                )),
          pw.SizedBox(height: 8),
          pw.Text(
            'Document généré automatiquement par Caisse & Stock Express. Les montants sont exprimés en FCFA.',
            style: const pw.TextStyle(fontSize: 8, color: _grey),
          ),
        ],
      ),
    );

    final dir = await _outputDir();
    final slug = _slug(bundle.shop.name);
    final file = File(p.join(
      dir.path,
      'rapport_${slug}_${_stamp(bundle.generatedAt)}.pdf',
    ));
    await file.writeAsBytes(await doc.save(), flush: true);
    return file;
  }

  pw.Widget _sectionTitle(String title) => pw.Padding(
        padding: const pw.EdgeInsets.only(top: 16, bottom: 6),
        child: pw.Column(
          crossAxisAlignment: pw.CrossAxisAlignment.start,
          children: [
            pw.Text(title,
                style: pw.TextStyle(
                  fontSize: 12,
                  fontWeight: pw.FontWeight.bold,
                  color: _primary,
                )),
            pw.SizedBox(height: 3),
            pw.Container(height: 1.5, width: 36, color: _accent),
          ],
        ),
      );

  pw.Widget _emptyLine(String text) => pw.Text(text,
      style: const pw.TextStyle(fontSize: 9, color: _grey));

  pw.Widget _kpi(String label, String value, {PdfColor? highlight}) {
    return pw.Expanded(
      child: pw.Container(
        padding: const pw.EdgeInsets.all(10),
        decoration: pw.BoxDecoration(
          color: const PdfColor.fromInt(0xFFF1F5F2),
          borderRadius: pw.BorderRadius.all(pw.Radius.circular(8)),
        ),
        child: pw.Column(
          crossAxisAlignment: pw.CrossAxisAlignment.start,
          children: [
            pw.Text(label,
                style: const pw.TextStyle(fontSize: 7.5, color: _grey)),
            pw.SizedBox(height: 3),
            pw.Text(value,
                style: pw.TextStyle(
                  fontSize: 12,
                  fontWeight: pw.FontWeight.bold,
                  color: highlight ?? PdfColors.black,
                )),
          ],
        ),
      ),
    );
  }

  pw.Widget _keyValueTable(List<List<String>> rows) {
    pw.Widget cell(String text, {bool bold = false, pw.TextAlign? align}) =>
        pw.Padding(
          padding: const pw.EdgeInsets.symmetric(horizontal: 8, vertical: 4),
          child: pw.Text(
            text,
            textAlign: align,
            style: pw.TextStyle(
              fontSize: 9,
              fontWeight: bold ? pw.FontWeight.bold : pw.FontWeight.normal,
            ),
          ),
        );
    return pw.Table(
      border: pw.TableBorder.all(color: _border, width: 0.6),
      columnWidths: const {
        0: pw.FlexColumnWidth(4),
        1: pw.FlexColumnWidth(2),
      },
      children: rows
          .map((row) => pw.TableRow(
                children: [
                  cell(row[0]),
                  cell(row[1],
                      bold: true, align: pw.TextAlign.right),
                ],
              ))
          .toList(),
    );
  }

  pw.TableRow _tableHeader(List<String> labels, List<int> flex) {
    return pw.TableRow(
      decoration: const pw.BoxDecoration(color: _primarySoft),
      children: [
        for (var i = 0; i < labels.length; i++)
          pw.Padding(
            padding: const pw.EdgeInsets.symmetric(horizontal: 6, vertical: 5),
            child: pw.Text(
              labels[i],
              textAlign: i == 0 ? pw.TextAlign.left : pw.TextAlign.right,
              style: pw.TextStyle(fontSize: 8, fontWeight: pw.FontWeight.bold),
            ),
          ),
      ],
    );
  }

  pw.Widget _salesTable(List<SaleDetails> sales, {int limit = 80}) {
    final shown = sales.take(limit).toList();
    pw.Widget cell(String text, {bool alignRight = false, PdfColor? color}) =>
        pw.Padding(
          padding: const pw.EdgeInsets.symmetric(horizontal: 6, vertical: 4),
          child: pw.Text(
            text,
            textAlign: alignRight ? pw.TextAlign.right : pw.TextAlign.left,
            style: pw.TextStyle(fontSize: 8, color: color ?? PdfColors.black),
          ),
        );
    return pw.Column(
      crossAxisAlignment: pw.CrossAxisAlignment.start,
      children: [
        pw.Table(
          border: pw.TableBorder.all(color: _border, width: 0.5),
          columnWidths: const {
            0: pw.FlexColumnWidth(2.2),
            1: pw.FlexColumnWidth(2.4),
            2: pw.FlexColumnWidth(1.6),
            3: pw.FlexColumnWidth(1.8),
            4: pw.FlexColumnWidth(2),
            5: pw.FlexColumnWidth(2),
          },
          children: [
            _tableHeader(
                ['Date', 'Reçu', 'Statut', 'Paiement', 'Total', 'Encaissé'], [2, 2, 1, 1, 2, 2]),
            ...shown.map((d) => pw.TableRow(
                  children: [
                    cell(formatDateIso(d.sale.saleDate)),
                    cell(d.sale.receiptNumber),
                    cell(d.sale.isCancelled ? 'Annulée' : 'Terminée',
                        color: d.sale.isCancelled ? _danger : _primary),
                    cell(_methodLabel(d.sale.paymentMethod)),
                    cell(formatMoney(d.sale.total), alignRight: true),
                    cell(formatMoney(d.sale.amountPaid), alignRight: true),
                  ],
                )),
          ],
        ),
        if (sales.length > limit)
          pw.Padding(
            padding: const pw.EdgeInsets.only(top: 4),
            child: pw.Text(
              '${sales.length - limit} vente(s) supplémentaire(s) non affichée(s) — voir l’export CSV.',
              style: const pw.TextStyle(fontSize: 8, color: _grey),
            ),
          ),
      ],
    );
  }

  pw.Widget _expensesTable(ReportBundle bundle) {
    pw.Widget cell(String text, {bool alignRight = false}) => pw.Padding(
          padding: const pw.EdgeInsets.symmetric(horizontal: 6, vertical: 4),
          child: pw.Text(
            text,
            textAlign: alignRight ? pw.TextAlign.right : pw.TextAlign.left,
            style: const pw.TextStyle(fontSize: 8),
          ),
        );
    return pw.Table(
      border: pw.TableBorder.all(color: _border, width: 0.5),
      columnWidths: const {
        0: pw.FlexColumnWidth(1.6),
        1: pw.FlexColumnWidth(3),
        2: pw.FlexColumnWidth(1.8),
        3: pw.FlexColumnWidth(1.8),
      },
      children: [
        _tableHeader(['Date', 'Libellé', 'Paiement', 'Montant'], [1, 3, 1, 1]),
        ...bundle.expenses.map((e) => pw.TableRow(children: [
              cell(formatDateIso(e.spentAt)),
              cell(e.label),
              cell(_methodLabel(e.method)),
              cell(formatMoney(e.amount), alignRight: true),
            ])),
      ],
    );
  }

  pw.Widget _incomesTable(ReportBundle bundle) {
    pw.Widget cell(String text, {bool alignRight = false}) => pw.Padding(
          padding: const pw.EdgeInsets.symmetric(horizontal: 6, vertical: 4),
          child: pw.Text(
            text,
            textAlign: alignRight ? pw.TextAlign.right : pw.TextAlign.left,
            style: const pw.TextStyle(fontSize: 8),
          ),
        );
    return pw.Table(
      border: pw.TableBorder.all(color: _border, width: 0.5),
      columnWidths: const {
        0: pw.FlexColumnWidth(1.6),
        1: pw.FlexColumnWidth(3),
        2: pw.FlexColumnWidth(1.8),
        3: pw.FlexColumnWidth(1.8),
      },
      children: [
        _tableHeader(['Date', 'Source', 'Paiement', 'Montant'], [1, 3, 1, 1]),
        ...bundle.incomes.map((i) => pw.TableRow(children: [
              cell(formatDateIso(i.receivedAt)),
              cell(i.category == null ? i.source : '${i.source} (${i.category})'),
              cell(_methodLabel(i.method)),
              cell(formatMoney(i.amount), alignRight: true),
            ])),
      ],
    );
  }

  pw.Widget _debtsTable(ReportBundle bundle) {
    final names = {for (final c in bundle.customers) c.id: c.name};
    pw.Widget cell(String text, {bool alignRight = false}) => pw.Padding(
          padding: const pw.EdgeInsets.symmetric(horizontal: 6, vertical: 4),
          child: pw.Text(
            text,
            textAlign: alignRight ? pw.TextAlign.right : pw.TextAlign.left,
            style: const pw.TextStyle(fontSize: 8),
          ),
        );
    return pw.Table(
      border: pw.TableBorder.all(color: _border, width: 0.5),
      columnWidths: const {
        0: pw.FlexColumnWidth(3),
        1: pw.FlexColumnWidth(2),
        2: pw.FlexColumnWidth(2),
        3: pw.FlexColumnWidth(2),
      },
      children: [
        _tableHeader(
            ['Client', 'Montant initial', 'Déjà remboursé', 'Restant dû'], [3, 2, 2, 2]),
        ...bundle.openDebts.map((d) => pw.TableRow(children: [
              cell(names[d.customerId] ?? 'Client supprimé'),
              cell(formatMoney(d.principal), alignRight: true),
              cell(formatMoney(d.paidAmount), alignRight: true),
              cell(formatMoney(d.remaining), alignRight: true),
            ])),
      ],
    );
  }

  String _methodLabel(String method) {
    switch (method) {
      case 'cash':
        return 'Espèces';
      case 'mobile_money':
        return 'Mobile Money';
      case 'bank':
        return 'Banque';
      case 'credit':
        return 'Crédit';
      case 'mixed':
        return 'Mixte';
      default:
        return method;
    }
  }

  // ---------------------------------------------------------------------------
  // Export CSV
  // ---------------------------------------------------------------------------

  Future<File> buildReportCsv(ReportBundle bundle) async {
    final rows = <List<dynamic>>[];
    final s = bundle.summary;
    final customers = {for (final c in bundle.customers) c.id: c.name};

    rows.add(['RAPPORT ACTIVITE - ${bundle.shop.name}']);
    rows.add(['Période', _periodText(bundle)]);
    rows.add(['Généré le', formatDateTime(bundle.generatedAt)]);
    rows.add([]);
    rows.add(['SYNTHESE FINANCIERE']);
    rows.add(['Indicateur', 'Montant (FCFA)']);
    rows.add(['Chiffre d\'affaires', s.revenue]);
    rows.add(['Coût des marchandises vendues', s.cogs]);
    rows.add(['Marge brute', s.grossMargin]);
    rows.add(['Recettes diverses', s.otherIncome]);
    rows.add(['Dépenses', s.expenses]);
    rows.add(['Bénéfice net', s.netProfit]);
    rows.add(['Ventes encaissées', s.salesCollected]);
    rows.add(['Remboursements crédits encaissés', s.debtsCollected]);
    rows.add(['Total encaissé', s.totalCollected]);
    rows.add(['Crédits accordés', s.creditGranted]);
    rows.add(['Nombre de ventes', s.salesCount]);
    rows.add([]);
    rows.add(['MOUVEMENTS DE CAISSE (ESPECES)']);
    rows.add(['Ventes espèces', bundle.cashFlow.salesCash]);
    rows.add(['Remboursements crédits espèces', bundle.cashFlow.debtRepaymentsCash]);
    rows.add(['Recettes diverses espèces', bundle.cashFlow.otherIncomeCash]);
    rows.add(['Dépenses espèces', bundle.cashFlow.expensesCash]);
    rows.add(['Monnaie rendue', bundle.cashFlow.saleChange]);
    rows.add(['Variation nette', bundle.cashFlow.net]);
    rows.add([]);
    rows.add(['VENTES']);
    rows.add([
      'Date', 'N° reçu', 'Statut', 'Client', 'Paiement', 'Sous-total',
      'Remise', 'Total', 'Encaissé', 'Monnaie rendue', 'Crédit',
    ]);
    for (final d in bundle.salesDetails) {
      rows.add([
        formatDateTimeIso(d.sale.saleDate),
        d.sale.receiptNumber,
        d.sale.isCancelled ? 'Annulée' : 'Terminée',
        d.sale.customerId == null ? '' : (customers[d.sale.customerId] ?? ''),
        _methodLabel(d.sale.paymentMethod),
        d.sale.subtotal,
        d.sale.discount,
        d.sale.total,
        d.sale.amountPaid,
        d.sale.changeGiven,
        d.sale.creditAmount,
      ]);
    }
    rows.add([]);
    rows.add(['DEPENSES']);
    rows.add(['Date', 'Libellé', 'Paiement', 'Montant']);
    for (final e in bundle.expenses) {
      rows.add([
        formatDateTimeIso(e.spentAt),
        e.label,
        _methodLabel(e.method),
        e.amount,
      ]);
    }
    rows.add([]);
    rows.add(['RECETTES DIVERSES']);
    rows.add(['Date', 'Source', 'Catégorie', 'Paiement', 'Montant', 'Note']);
    for (final i in bundle.incomes) {
      rows.add([
        formatDateTimeIso(i.receivedAt),
        i.source,
        i.category ?? '',
        _methodLabel(i.method),
        i.amount,
        i.note ?? '',
      ]);
    }
    rows.add([]);
    rows.add(['PRODUITS']);
    rows.add([
      'Nom', 'Référence', 'Prix achat', 'Prix vente', 'Stock', 'Seuil alerte',
      'Valeur stock', 'Archivé',
    ]);
    for (final product in bundle.products) {
      rows.add([
        product.name,
        product.reference ?? '',
        product.purchasePrice,
        product.salePrice,
        product.stockQty,
        product.alertThreshold,
        product.stockValue,
        product.archived ? 'Oui' : 'Non',
      ]);
    }
    rows.add([]);
    rows.add(['CREDITS EN COURS']);
    rows.add(['Client', 'Montant initial', 'Remboursé', 'Restant dû']);
    for (final d in bundle.openDebts) {
      rows.add([
        customers[d.customerId] ?? 'Client supprimé',
        d.principal,
        d.paidAmount,
        d.remaining,
      ]);
    }
    rows.add([]);
    rows.add(['TONTINES']);
    rows.add([
      'Nom', 'Fréquence', 'Statut', 'Collecté', 'Distribué', 'Solde',
      'Attendu', 'Retards', 'Membres', 'Membres en retard',
    ]);
    for (final t in bundle.tontines) {
      rows.add([
        t.tontine.name,
        t.tontine.frequency,
        t.tontine.status,
        t.stats.totalCollected,
        t.stats.totalDistributed,
        t.stats.balance,
        t.stats.expectedTotal,
        t.stats.lateTotal,
        t.stats.membersCount,
        t.stats.lateMembersCount,
      ]);
    }

    final csvText = ListToCsvConverter(fieldDelimiter: ';').convert(rows);
    final dir = await _outputDir();
    final file = File(p.join(
      dir.path,
      'rapport_${_slug(bundle.shop.name)}_${_stamp(bundle.generatedAt)}.csv',
    ));
    // BOM UTF-8 pour une ouverture correcte dans Excel.
    await file.writeAsBytes([0xEF, 0xBB, 0xBF, ...utf8.encode(csvText)], flush: true);
    return file;
  }

  String _periodText(ReportBundle bundle) {
    if (bundle.period.preset == PeriodPreset.custom) {
      return '${formatDate(bundle.period.start)} au ${formatDate(bundle.period.end.subtract(const Duration(days: 1)))}';
    }
    return bundle.period.label;
  }

  Future<void> shareFile(File file, {String? subject, String? text}) async {
    await SharePlus.instance.share(
      ShareParams(
        files: [XFile(file.path)],
        subject: subject,
        text: text,
      ),
    );
  }
}
