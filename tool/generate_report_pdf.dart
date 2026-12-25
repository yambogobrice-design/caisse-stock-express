// Génère le rapport de tests PDF (docs/RAPPORT_TESTS.pdf) :
// page de garde 2iE (YAMBOGO Brice et BAKO Hakira), sommaire paginé,
// figures, tableaux et annexes.
//
// Utilisation : dart run tool/generate_report_pdf.dart
import 'dart:io';
import 'dart:typed_data';

import 'package:pdf/pdf.dart';
import 'package:pdf/widgets.dart' as pw;

// Palette sobre, inspirée de l'identité de l'application.
const _green = PdfColor.fromInt(0xFF14532D);
const _greenDark = PdfColor.fromInt(0xFF0B3B1E);
const _greenSoft = PdfColor.fromInt(0xFFE4F1E8);
const _orange = PdfColor.fromInt(0xFFC2410C);
const _orangeSoft = PdfColor.fromInt(0xFFFFF4EB);
const _ink = PdfColor.fromInt(0xFF1F2A24);
const _muted = PdfColor.fromInt(0xFF5F6F66);
const _surface = PdfColor.fromInt(0xFFF5F8F6);
const _border = PdfColor.fromInt(0xFFD8E2DB);

const _institution = "Institut International de l'Eau et de l'Assainissement";
const _acronym = '2iE';
const _project = 'Caisse & Stock Express';
const _subtitle =
    'Application mobile Flutter de gestion commerciale offline-first';
const _authors = 'YAMBOGO Brice  •  BAKO Hakira';

class _Section {
  final String key;
  final String title;
  final String label;
  const _Section(this.key, this.label, this.title);
}

const _sections = <_Section>[
  _Section('1', '1', 'Introduction'),
  _Section('2', '2', 'Présentation de l’application testée'),
  _Section('3', '3', 'Environnement et démarche de test'),
  _Section('4', '4', 'Résultats des tests automatisés'),
  _Section('5', '5', 'Test d’intégration de bout en bout'),
  _Section('6', '6', 'Recette manuelle'),
  _Section('7', '7', 'Compatibilité et appareils'),
  _Section('8', '8', 'Limites et perspectives'),
  _Section('9', '9', 'Conclusion'),
  _Section('A', 'Annexe A', 'Commandes de reproduction'),
  _Section('B', 'Annexe B', 'Glossaire'),
];

Future<ByteData> _loadFont(String asset) async {
  final bytes = await File(asset).readAsBytes();
  return bytes.buffer.asByteData();
}

Future<void> main() async {
  final fonts = _Fonts(
    regular: pw.Font.ttf(await _loadFont('assets/fonts/Poppins-Regular.ttf')),
    semibold:
        pw.Font.ttf(await _loadFont('assets/fonts/Poppins-SemiBold.ttf')),
    bold: pw.Font.ttf(await _loadFont('assets/fonts/Poppins-Bold.ttf')),
  );

  final tempDir = Directory.systemTemp.createTempSync('rapport_2ie_');
  final pass1 = File('${tempDir.path}/pass1.pdf');
  try {
    // Passe 1 : sans pagination dans le sommaire, pour localiser les chapitres.
    final firstDoc = _Report(fonts).build(const {});
    await pass1.writeAsBytes(await firstDoc.save(), flush: true);
    final tocPages = await _locateSections(pass1);

    // Passe 2 : sommaire paginé.
    final finalDoc = _Report(fonts).build(tocPages);
    final out = File('docs/RAPPORT_TESTS.pdf');
    await out.parent.create(recursive: true);
    await out.writeAsBytes(await finalDoc.save(), flush: true);
    stdout.writeln(
      'PDF généré : ${out.path} (${await out.length()} octets, '
      '${tocPages.length} sections localisées)',
    );
  } finally {
    if (tempDir.existsSync()) tempDir.deleteSync(recursive: true);
  }
}

/// Repère la page de départ de chaque chapitre dans le PDF de la passe 1.
Future<Map<String, int>> _locateSections(File pdf) async {
  final result = await Process.run('pdftotext', ['-layout', pdf.path, '-']);
  if (result.exitCode != 0) return const {};
  final pages = (result.stdout as String).split('\f');
  final pagesByKey = <String, int>{};
  for (final section in _sections) {
    final isAnnex = section.label.startsWith('Annexe');
    final needle = _normalize(isAnnex
        ? '${section.label} — ${section.title}'
        : '${section.label}. ${section.title}');
    // On ignore la couverture (page 1) et le sommaire (page 2).
    for (var i = 2; i < pages.length; i++) {
      if (_normalize(pages[i]).contains(needle)) {
        pagesByKey[section.key] = i + 1;
        break;
      }
    }
  }
  return pagesByKey;
}

String _normalize(String value) =>
    value.replaceAll(RegExp(r'\s+'), ' ').replaceAll('’', "'").trim();

class _Fonts {
  final pw.Font regular;
  final pw.Font semibold;
  final pw.Font bold;

  const _Fonts({
    required this.regular,
    required this.semibold,
    required this.bold,
  });
}

class _Report {
  final _Fonts _f;

  _Report(this._f);

  pw.ThemeData get _theme => pw.ThemeData.withFont(
        base: _f.regular,
        bold: _f.bold,
        italic: _f.regular,
        boldItalic: _f.bold,
        fontFallback: [_f.regular, _f.semibold, _f.bold],
      );

  pw.Document build(Map<String, int> tocPages) {
    final doc = pw.Document(
      title: 'Rapport de tests — $_project (2iE)',
      author: 'YAMBOGO Brice et BAKO Hakira',
      subject: 'Rapport de tests — $_project',
      creator: _project,
    );

    doc.addPage(
      pw.Page(
        pageFormat: PdfPageFormat.a4,
        theme: _theme,
        margin: pw.EdgeInsets.zero,
        build: (context) => _cover(),
      ),
    );

    doc.addPage(
      pw.MultiPage(
        pageFormat: PdfPageFormat.a4,
        theme: _theme,
        margin: const pw.EdgeInsets.fromLTRB(46, 38, 46, 46),
        header: (context) => _header(context),
        footer: (context) => _footer(context),
        build: (context) => [
          _tocBlock(tocPages),
          pw.NewPage(),
          ..._chapter1(),
          ..._chapter2(),
          ..._chapter3(),
          ..._chapter4(),
          ..._chapter5(),
          ..._chapter6(),
          ..._chapter7(),
          ..._chapter8(),
          ..._chapter9(),
          pw.NewPage(),
          ..._annexes(),
        ],
      ),
    );

    return doc;
  }

  // -------------------------------------------------------------------------
  // Styles de base
  // -------------------------------------------------------------------------

  pw.TextStyle _style({
    double size = 9.6,
    PdfColor color = _ink,
    pw.FontWeight weight = pw.FontWeight.normal,
    bool semibold = false,
    bool bold = false,
    double? lineSpacing,
    double? letterSpacing,
  }) {
    final font = bold
        ? _f.bold
        : semibold
            ? _f.semibold
            : _f.regular;
    return pw.TextStyle(
      font: font,
      fontSize: size,
      color: color,
      fontWeight: weight,
      lineSpacing: lineSpacing ?? 2.6,
      letterSpacing: letterSpacing,
    );
  }

  // -------------------------------------------------------------------------
  // Couverture
  // -------------------------------------------------------------------------

  pw.Widget _cover() {
    return pw.Column(
      crossAxisAlignment: pw.CrossAxisAlignment.stretch,
      children: [
        pw.Container(height: 9, color: _green),
        pw.Container(height: 3, color: _orange),
        pw.Expanded(
          child: pw.Padding(
            padding: const pw.EdgeInsets.fromLTRB(58, 42, 58, 28),
            child: pw.Column(
              crossAxisAlignment: pw.CrossAxisAlignment.center,
              children: [
                pw.Container(
                  width: 62,
                  height: 62,
                  alignment: pw.Alignment.center,
                  decoration: pw.BoxDecoration(
                    color: _green,
                    borderRadius: pw.BorderRadius.circular(14),
                  ),
                  child: pw.Text(
                    _acronym,
                    style: pw.TextStyle(
                      font: _f.bold,
                      fontSize: 21,
                      color: PdfColors.white,
                    ),
                  ),
                ),
                pw.SizedBox(height: 14),
                pw.Text(
                  _institution.toUpperCase(),
                  textAlign: pw.TextAlign.center,
                  style: _style(
                    size: 11.5,
                    color: _green,
                    bold: true,
                    letterSpacing: 1.1,
                    lineSpacing: 1.5,
                  ),
                ),
                pw.SizedBox(height: 30),
                pw.Container(width: 48, height: 2.5, color: _orange),
                pw.SizedBox(height: 26),
                pw.Text(
                  'RAPPORT DE TESTS',
                  style: _style(
                    size: 10.5,
                    color: _orange,
                    bold: true,
                    letterSpacing: 2.6,
                  ),
                ),
                pw.SizedBox(height: 12),
                pw.Text(
                  _project,
                  textAlign: pw.TextAlign.center,
                  style: _style(
                    size: 29,
                    color: _green,
                    bold: true,
                    lineSpacing: 1.2,
                  ),
                ),
                pw.SizedBox(height: 9),
                pw.Text(
                  _subtitle,
                  textAlign: pw.TextAlign.center,
                  style: _style(size: 12, color: _muted, lineSpacing: 2),
                ),
                pw.SizedBox(height: 12),
                pw.Text(
                  'Flutter  •  Dart  •  Drift / SQLite  •  Supabase  •  Gemma 4 E2B',
                  style: _style(size: 8.6, color: _muted, letterSpacing: 0.4),
                ),
                pw.SizedBox(height: 46),
                pw.Text(
                  'Présenté par',
                  style: _style(
                    size: 8.8,
                    color: _muted,
                    letterSpacing: 1.4,
                  ),
                ),
                pw.SizedBox(height: 7),
                pw.Text(
                  _authors,
                  style: _style(size: 15.5, color: _ink, semibold: true),
                ),
                pw.SizedBox(height: 34),
                _coverMeta(),
                pw.Spacer(),
                pw.Container(width: 110, height: 0.8, color: _border),
                pw.SizedBox(height: 9),
                pw.Text(
                  'Décembre 2026',
                  style: _style(
                    size: 9.2,
                    color: _muted,
                    letterSpacing: 1.4,
                  ),
                ),
              ],
            ),
          ),
        ),
        pw.Container(height: 4, color: _orange),
        pw.Container(height: 9, color: _green),
      ],
    );
  }

  pw.Widget _coverMeta() {
    return pw.Container(
      width: 372,
      padding: const pw.EdgeInsets.symmetric(horizontal: 20, vertical: 6),
      decoration: pw.BoxDecoration(
        color: _surface,
        borderRadius: pw.BorderRadius.circular(8),
        border: pw.Border.all(color: _border, width: 0.8),
      ),
      child: pw.Column(
        children: [
          _coverMetaRow('Module', 'Développement mobile (Flutter / Dart)'),
          _coverMetaRow('Année académique', '2026 – 2027'),
          _coverMetaRow('Date de remise', '25 décembre 2026'),
          _coverMetaRow('Version du document', '1.0'),
        ],
      ),
    );
  }

  pw.Widget _coverMetaRow(String label, String value, {bool last = false}) {
    return pw.Container(
      padding: const pw.EdgeInsets.symmetric(vertical: 5),
      decoration: last
          ? null
          : const pw.BoxDecoration(
              border: pw.Border(
                bottom: pw.BorderSide(color: _border, width: 0.6),
              ),
            ),
      child: pw.Row(
        children: [
          pw.SizedBox(
            width: 130,
            child: pw.Text(
              label,
              style: _style(size: 8.6, color: _muted, lineSpacing: 1),
            ),
          ),
          pw.Expanded(
            child: pw.Text(
              value,
              textAlign: pw.TextAlign.right,
              style: _style(size: 9, color: _ink, semibold: true, lineSpacing: 1),
            ),
          ),
        ],
      ),
    );
  }

  // -------------------------------------------------------------------------
  // En-tête / pied de page
  // -------------------------------------------------------------------------

  pw.Widget _header(pw.Context context) {
    if (context.pageNumber <= 2) return pw.SizedBox();
    return pw.Container(
      margin: const pw.EdgeInsets.only(bottom: 16),
      padding: const pw.EdgeInsets.only(bottom: 6),
      decoration: const pw.BoxDecoration(
        border: pw.Border(bottom: pw.BorderSide(color: _border, width: 0.8)),
      ),
      child: pw.Row(
        mainAxisAlignment: pw.MainAxisAlignment.spaceBetween,
        children: [
          pw.Text(
            '$_project — Rapport de tests',
            style: _style(size: 8, color: _green, semibold: true),
          ),
          pw.Text(
            '2iE  •  Année académique 2026 – 2027',
            style: _style(size: 8, color: _muted),
          ),
        ],
      ),
    );
  }

  pw.Widget _footer(pw.Context context) {
    if (context.pageNumber == 1) return pw.SizedBox();
    return pw.Container(
      margin: const pw.EdgeInsets.only(top: 14),
      padding: const pw.EdgeInsets.only(top: 6),
      decoration: const pw.BoxDecoration(
        border: pw.Border(top: pw.BorderSide(color: _border, width: 0.8)),
      ),
      child: pw.Row(
        mainAxisAlignment: pw.MainAxisAlignment.spaceBetween,
        children: [
          pw.Text(
            'Institut International de l’Eau et de l’Assainissement (2iE)',
            style: _style(size: 7.6, color: _muted, lineSpacing: 1),
          ),
          pw.Text(
            '${context.pageNumber}',
            style: _style(size: 8.4, color: _green, semibold: true, lineSpacing: 1),
          ),
        ],
      ),
    );
  }

  // -------------------------------------------------------------------------
  // Sommaire
  // -------------------------------------------------------------------------

  pw.Widget _tocBlock(Map<String, int> tocPages) {
    return pw.Column(
      crossAxisAlignment: pw.CrossAxisAlignment.stretch,
      children: [
        pw.SizedBox(height: 10),
        pw.Text(
          'Sommaire',
          style: _style(size: 22, color: _green, bold: true, lineSpacing: 1),
        ),
        pw.SizedBox(height: 6),
        pw.Container(width: 36, height: 2.5, color: _orange),
        pw.SizedBox(height: 22),
        for (final section in _sections)
          _tocRow(
            section,
            tocPages[section.key],
          ),
        pw.SizedBox(height: 30),
        pw.Container(
          padding: const pw.EdgeInsets.all(14),
          decoration: pw.BoxDecoration(
            color: _surface,
            borderRadius: pw.BorderRadius.circular(8),
            border: pw.Border.all(color: _border, width: 0.8),
          ),
          child: pw.Column(
            crossAxisAlignment: pw.CrossAxisAlignment.start,
            children: [
              pw.Text(
                'Résumé',
                style: _style(size: 10.5, color: _green, bold: true, lineSpacing: 1.4),
              ),
              pw.SizedBox(height: 6),
              pw.Text(
                'Caisse & Stock Express est une application Android Flutter conçue pour les '
                'petits commerçants : encaissement, stock, dépenses, crédits, tontines et '
                'rapports, avec un fonctionnement hors ligne complet et une synchronisation '
                'ponctuelle vers Supabase. Ce rapport décrit la démarche de vérification et '
                'présente les résultats de 68 tests automatisés, d’un test d’intégration sur '
                'émulateur et de dix scénarios de recette manuelle. L’ensemble des tests '
                's’exécute avec succès ; deux validations restent à conduire sur matériel réel : '
                'un téléphone Android arm64 pour l’assistant local Gemma 4 E2B et un projet '
                'Supabase effectivement déployé.',
                textAlign: pw.TextAlign.justify,
                style: _style(size: 9.2, lineSpacing: 2.8),
              ),
            ],
          ),
        ),
      ],
    );
  }

  pw.Widget _tocRow(_Section section, int? page) {
    final isAnnex = section.key == 'A' || section.key == 'B';
    return pw.Padding(
      padding: pw.EdgeInsets.only(top: isAnnex ? 12 : 5.5, bottom: 3),
      child: pw.Row(
        crossAxisAlignment: pw.CrossAxisAlignment.end,
        children: [
          pw.SizedBox(
            width: 52,
            child: pw.Text(
              section.label,
              style: _style(
                size: 9.5,
                color: _orange,
                semibold: true,
                lineSpacing: 1,
              ),
            ),
          ),
          pw.Text(
            section.title,
            style: _style(
              size: 10,
              color: _ink,
              semibold: !isAnnex,
              lineSpacing: 1,
            ),
          ),
          pw.Expanded(
            child: pw.Padding(
              padding: const pw.EdgeInsets.symmetric(horizontal: 6),
              child: pw.Divider(height: 9, thickness: 0.6, color: _border),
            ),
          ),
          pw.Text(
            page == null ? '—' : '$page',
            style: _style(size: 10, color: _green, semibold: true, lineSpacing: 1),
          ),
        ],
      ),
    );
  }

  // -------------------------------------------------------------------------
  // Éléments de contenu
  // -------------------------------------------------------------------------

  pw.Widget _h1(String label, String title) {
    return pw.Padding(
      padding: const pw.EdgeInsets.only(top: 6, bottom: 9),
      child: pw.Column(
        crossAxisAlignment: pw.CrossAxisAlignment.start,
        children: [
          pw.Row(
            crossAxisAlignment: pw.CrossAxisAlignment.center,
            children: [
              pw.Text(
                label.startsWith('Annexe') ? '$label —' : '$label.',
                style: _style(size: 15, color: _orange, bold: true, lineSpacing: 1),
              ),
              pw.SizedBox(width: 7),
              pw.Text(
                title,
                style: _style(size: 14.5, color: _green, bold: true, lineSpacing: 1),
              ),
            ],
          ),
          pw.SizedBox(height: 5),
          pw.Container(width: 34, height: 2, color: _green),
        ],
      ),
    );
  }

  pw.Widget _h2(String title) {
    return pw.Padding(
      padding: const pw.EdgeInsets.only(top: 12, bottom: 5),
      child: pw.Text(
        title,
        style: _style(size: 10.6, color: _greenDark, bold: true, lineSpacing: 1.3),
      ),
    );
  }

  pw.Widget _p(String text, {double size = 9.5, double bottom = 5}) {
    return pw.Padding(
      padding: pw.EdgeInsets.only(bottom: bottom),
      child: pw.Text(
        text,
        textAlign: pw.TextAlign.justify,
        style: _style(size: size, lineSpacing: 2.9),
      ),
    );
  }

  pw.Widget _bullets(List<String> items, {double size = 9.3}) {
    return pw.Padding(
      padding: const pw.EdgeInsets.only(bottom: 4),
      child: pw.Column(
        crossAxisAlignment: pw.CrossAxisAlignment.stretch,
        children: [
          for (final item in items)
            pw.Padding(
              padding: const pw.EdgeInsets.only(bottom: 4),
              child: pw.Row(
                crossAxisAlignment: pw.CrossAxisAlignment.start,
                children: [
                  pw.Container(
                    margin: const pw.EdgeInsets.only(top: 4.5, right: 8),
                    width: 3.6,
                    height: 3.6,
                    color: _orange,
                  ),
                  pw.Expanded(
                    child: pw.Text(
                      item,
                      textAlign: pw.TextAlign.justify,
                      style: _style(size: size, lineSpacing: 2.7),
                    ),
                  ),
                ],
              ),
            ),
        ],
      ),
    );
  }

  pw.Widget _callout(String title, String text) {
    return pw.Container(
      margin: const pw.EdgeInsets.only(top: 4, bottom: 12),
      padding: const pw.EdgeInsets.fromLTRB(12, 10, 12, 10),
      decoration: pw.BoxDecoration(
        color: _orangeSoft,
        border: const pw.Border(
          left: pw.BorderSide(color: _orange, width: 3),
        ),
      ),
      child: pw.Column(
        crossAxisAlignment: pw.CrossAxisAlignment.start,
        children: [
          if (title.isNotEmpty) ...[
            pw.Text(
              title,
              style: _style(size: 9.2, color: _orange, bold: true, lineSpacing: 1.3),
            ),
            pw.SizedBox(height: 3),
          ],
          pw.Text(
            text,
            textAlign: pw.TextAlign.justify,
            style: _style(size: 9.2, lineSpacing: 2.7),
          ),
        ],
      ),
    );
  }

  pw.Widget _caption(String text) {
    return pw.Padding(
      padding: const pw.EdgeInsets.only(top: 5, bottom: 12),
      child: pw.Text(
        text,
        textAlign: pw.TextAlign.center,
        style: _style(size: 8.1, color: _muted, lineSpacing: 1.5),
      ),
    );
  }

  pw.Widget _tableCaption(String text) {
    return pw.Padding(
      padding: const pw.EdgeInsets.only(top: 6, bottom: 4),
      child: pw.Text(
        text,
        style: _style(size: 8.3, color: _muted, semibold: true, lineSpacing: 1.5),
      ),
    );
  }

  pw.Widget _table({
    required List<String> headers,
    required List<double> widths,
    required List<List<String>> rows,
    double fontSize = 8.1,
    bool boldFirstColumn = false,
  }) {
    pw.Widget cell(
      String text, {
      required bool header,
      required bool alt,
      required bool first,
    }) {
      return pw.Padding(
        padding: const pw.EdgeInsets.symmetric(horizontal: 5.5, vertical: 4.2),
        child: pw.Text(
          text,
          style: _style(
            size: header ? fontSize + 0.2 : fontSize,
            color: header ? _greenDark : _ink,
            bold: header || (first && boldFirstColumn),
            semibold: header || (first && boldFirstColumn),
            lineSpacing: 1.9,
          ),
        ),
      );
    }

    return pw.Table(
      border: pw.TableBorder.all(color: _border, width: 0.6),
      columnWidths: {
        for (var i = 0; i < widths.length; i++) i: pw.FlexColumnWidth(widths[i]),
      },
      children: [
        pw.TableRow(
          decoration: const pw.BoxDecoration(color: _greenSoft),
          children: [
            for (final header in headers)
              cell(header, header: true, alt: false, first: false),
          ],
        ),
        for (var r = 0; r < rows.length; r++)
          pw.TableRow(
            decoration: pw.BoxDecoration(
              color: r.isOdd ? _surface : PdfColors.white,
            ),
            children: [
              for (var c = 0; c < rows[r].length; c++)
                cell(
                  rows[r][c],
                  header: false,
                  alt: r.isOdd,
                  first: c == 0,
                ),
            ],
          ),
      ],
    );
  }

  // -------------------------------------------------------------------------
  // Figures
  // -------------------------------------------------------------------------

  pw.Widget _pyramidFigure() {
    pw.Widget tier(
      String title,
      String detail,
      double width,
      PdfColor background,
      PdfColor foreground,
      PdfColor borderColor,
    ) {
      return pw.Container(
        width: width,
        padding: const pw.EdgeInsets.symmetric(horizontal: 12, vertical: 8),
        decoration: pw.BoxDecoration(
          color: background,
          borderRadius: pw.BorderRadius.circular(6),
          border: pw.Border.all(color: borderColor, width: 0.7),
        ),
        child: pw.Row(
          children: [
            pw.Text(
              title,
              style: _style(size: 9, color: foreground, bold: true, lineSpacing: 1.3),
            ),
            pw.SizedBox(width: 8),
            pw.Expanded(
              child: pw.Text(
                detail,
                textAlign: pw.TextAlign.right,
                style: _style(size: 8, color: foreground, lineSpacing: 1.3),
              ),
            ),
          ],
        ),
      );
    }

    return pw.Column(
      children: [
        pw.SizedBox(height: 4),
        tier(
          'Intégration',
          '1 parcours complet sur émulateur',
          290,
          _green,
          PdfColors.white,
          _green,
        ),
        pw.SizedBox(height: 6),
        tier(
          'Widgets',
          '12 tests d’interface et de préremplissage',
          395,
          _greenSoft,
          _greenDark,
          _border,
        ),
        pw.SizedBox(height: 6),
        tier(
          'Unitaires',
          '56 tests de logique métier, synchronisation, exports et IA',
          500,
          _surface,
          _ink,
          _border,
        ),
        _caption('Figure 1 — Pyramide de la stratégie de test'),
      ],
    );
  }

  pw.Widget _barsFigure() {
    final data = <(String, int)>[
      ('quick_entry_test.dart', 22),
      ('business_flow_test.dart', 12),
      ('sync_engine_test.dart', 10),
      ('quick_entry_widget_test.dart', 8),
      ('core_unit_test.dart', 6),
      ('domain_calculators_test.dart', 5),
      ('app_widget_test.dart', 4),
      ('export_service_test.dart', 1),
    ];
    const maxBar = 270.0;
    const maxValue = 22;
    return pw.Column(
      children: [
        pw.SizedBox(height: 4),
        for (final entry in data)
          pw.Padding(
            padding: const pw.EdgeInsets.symmetric(vertical: 3),
            child: pw.Row(
              children: [
                pw.SizedBox(
                  width: 185,
                  child: pw.Text(
                    entry.$1,
                    style: _style(size: 8.2, color: _ink, lineSpacing: 1),
                  ),
                ),
                pw.Container(
                  width: maxBar * entry.$2 / maxValue,
                  height: 8.5,
                  decoration: pw.BoxDecoration(
                    color: entry.$2 >= 10 ? _green : const PdfColor.fromInt(0xFF5B8F72),
                    borderRadius: pw.BorderRadius.circular(1.5),
                  ),
                ),
                pw.SizedBox(width: 8),
                pw.Text(
                  '${entry.$2}',
                  style: _style(size: 8.4, color: _green, bold: true, lineSpacing: 1),
                ),
              ],
            ),
          ),
        _caption(
          'Figure 2 — Répartition des 68 tests automatisés par fichier de test',
        ),
      ],
    );
  }

  // -------------------------------------------------------------------------
  // Chapitres
  // -------------------------------------------------------------------------

  List<pw.Widget> _chapter1() {
    return [
      _h1('1', 'Introduction'),
      _p(
        'Caisse & Stock Express est une application mobile Android développée avec Flutter '
        'pour les commerçants de proximité : boutiques, supérettes et vendeurs indépendants. '
        'Elle réunit dans un même outil la caisse, le catalogue produits, le stock, les '
        'dépenses et budgets, les clients et crédits, les tontines ainsi que les rapports '
        'd’activité exportables en PDF et CSV. Le terrain visé impose deux contraintes '
        'structurantes : un fonctionnement intégral hors ligne et des montants exprimés en '
        'francs CFA.',
      ),
      _p(
        'La particularité de l’application réside dans sa capacité à écrire immédiatement sur '
        'l’appareil puis à synchroniser les données vers Supabase dès qu’une connexion est '
        'disponible, sans jamais perdre une opération. Elle propose en complément une saisie '
        'intelligente locale, fondée sur le modèle Gemma 4 E2B embarqué à la demande, qui '
        'transforme une phrase en formulaire prérempli.',
      ),
      _p(
        'Ce document constitue le rapport de tests du projet. Il précise l’environnement et '
        'la démarche retenus, présente les résultats détaillés des tests automatisés et du '
        'test d’intégration, rend compte de la recette manuelle, puis expose les limites '
        'observées et les perspectives d’évolution.',
      ),
    ];
  }

  List<pw.Widget> _chapter2() {
    return [
      _h1('2', 'Présentation de l’application testée'),
      _p(
        'L’application est organisée selon une architecture feature-first inspirée de la '
        'Clean Architecture : chaque domaine (caisse, stock, ventes, dépenses, clients, '
        'tontines, rapports, synchronisation, assistant local) sépare le domaine, les accès '
        'aux données et la présentation. Riverpod assure l’injection de dépendances et la '
        'gestion d’état, GoRouter la navigation, Drift/SQLite la persistance locale et '
        'Supabase (Auth, PostgREST et RPC) la synchronisation sécurisée par RLS.',
      ),
      _h2('2.1 Périmètre fonctionnel vérifié'),
      _bullets([
        'Gestion des produits, catégories et mouvements de stock, avec refus des sorties '
            'supérieures au stock disponible.',
        'Caisse tactile : remises par ligne et globale, paiements en espèces, Mobile Money, '
            'mixtes ou à crédit, reçu PDF et annulation contrôlée.',
        'Dépenses, recettes diverses et budgets, avec distinction stricte entre chiffre '
            'd’affaires, encaissements et bénéfice.',
        'Clients, dettes et remboursements partiels ; tontines avec membres, cotisations et '
            'distributions plafonnées à la caisse disponible.',
        'Rapports PDF et CSV, synchronisation offline-first idempotente et saisie '
            'intelligente locale (Gemma 4 E2B, optionnelle).',
      ]),
      _h2('2.2 Démarche de test'),
      _p(
        'La stratégie suit une pyramide de tests : la base vérifie les règles métier pures '
        'et les dépôts sur une base SQLite en mémoire ; l’étage intermédiaire contrôle les '
        'écrans et les formulaires ; le sommet valide un parcours réel complet sur '
        'émulateur. Les cas difficiles à provoquer sur un appareil (conflits de '
        'synchronisation, coupures réseau, téléchargement de modèle, réponses invalides de '
        'l’IA) sont reproduits grâce à des backends simulés.',
      ),
      _pyramidFigure(),
    ];
  }

  List<pw.Widget> _chapter3() {
    return [
      _h1('3', 'Environnement et démarche de test'),
      _p(
        'Les vérifications ont été conduites sur la machine de développement de l’équipe, '
        'avec un émulateur Android Studio récent. Le tableau ci-dessous récapitule '
        'l’environnement utilisé.',
      ),
      _tableCaption('Tableau 1 — Environnement de test'),
      _table(
        headers: ['Élément', 'Configuration utilisée', 'Rôle dans la vérification'],
        widths: [1.35, 2.35, 2.3],
        boldFirstColumn: true,
        rows: [
          [
            'Framework',
            'Flutter 3.50.x (canal stable), Dart 3.14.x',
            'Compilation, analyse statique et exécution des tests',
          ],
          [
            'Analyse statique',
            'flutter analyze, jeu de règles flutter_lints 6',
            'Détection des erreurs de type, imports et mauvaises pratiques',
          ],
          [
            'Tests',
            'flutter_test, integration_test',
            'Tests unitaires, tests de widgets et test d’intégration',
          ],
          [
            'Appareil',
            'Émulateur Android Studio sdk_gphone64_x86_64, API 37 (Android 16)',
            'Parcours d’intégration et vérifications manuelles',
          ],
          [
            'Base de test',
            'SQLite en mémoire (Drift, NativeDatabase.memory)',
            'Isolation des tests, rapidité et reproductibilité',
          ],
          [
            'Backends simulés',
            'FakeSyncBackend, FakeAssistantBackend',
            'Conflits, backoff réseau, appareil non compatible, réponses IA invalides',
          ],
          [
            'Compilation',
            'Android SDK 36/37, NDK 28.x, CMake 3.22.1, JDK 17+',
            'Génération de l’APK debug et intégration du moteur natif LiteRT-LM',
          ],
        ],
      ),
      _p(
        'Chaque évolution significative a été validée par une analyse statique complète, '
        'l’exécution de la suite de tests et la reconstruction de l’APK. Les tests '
        'manuels complètent les tests automatisés sur les points d’ergonomie et de '
        'comportement système (thème, réseau, appareil incompatible).',
        size: 9.2,
      ),
    ];
  }

  List<pw.Widget> _chapter4() {
    return [
      _h1('4', 'Résultats des tests automatisés'),
      _h2('4.1 Synthèse des vérifications'),
      _callout(
        'Résultat global',
        'Les 68 tests automatisés et le test d’intégration sur émulateur ont été exécutés '
        'avec succès. L’analyse statique ne relève aucune anomalie et l’APK de débogage '
        'est généré sans erreur.',
      ),
      _tableCaption('Tableau 2 — Synthèse des commandes de vérification'),
      _table(
        headers: ['Vérification', 'Objet', 'Résultat'],
        widths: [2.0, 2.1, 1.9],
        boldFirstColumn: true,
        rows: [
          [
            'flutter analyze',
            'Analyse statique du code Dart',
            'Aucun problème relevé',
          ],
          [
            'flutter test',
            '68 tests unitaires et tests de widgets',
            '68 réussis, 0 échec',
          ],
          [
            'flutter test integration_test/app_test.dart',
            'Parcours complet sur émulateur Android',
            '1 réussi (environ 21 s)',
          ],
          [
            'flutter build apk --debug',
            'Compilation de l’application Android',
            'APK généré avec succès',
          ],
        ],
      ),
      _h2('4.2 Répartition et périmètre des suites de tests'),
      _p(
        'Les 68 tests automatisés se répartissent entre huit fichiers couvrant la logique '
        'métier, la persistance, la synchronisation, les exports, l’assistant local et '
        'l’interface.',
      ),
      _barsFigure(),
      _tableCaption('Tableau 3 — Détail des suites de tests automatisés'),
      _table(
        headers: ['Suite de tests', 'Nb', 'Principaux points couverts'],
        widths: [2.0, 0.4, 3.6],
        boldFirstColumn: true,
        rows: [
          [
            'quick_entry_test.dart',
            '22',
            'Schéma JSON conforme au dialecte flutter_edge_ai, prompt, parsing des '
                'réponses du modèle (dépense, recette, stock, vente, erreurs), '
                'rapprochement flou (accents, pluriels, fautes, ambiguïté) et résolution '
                'contre le catalogue local',
          ],
          [
            'business_flow_test.dart',
            '12',
            'Produits et inventaire, stock initial et mouvements, refus de stock '
                'insuffisant, ventes comptant, mixtes et à crédit, remboursements, '
                'annulation, sessions de caisse, dépenses, budgets, recettes, tontines '
                'et authentification locale',
          ],
          [
            'sync_engine_test.dart',
            '10',
            'File d’attente locale, envoi idempotent, fonctionnement hors ligne, backoff '
                'exponentiel 5/10/20 s, erreur définitive et relance, conflit résolu en '
                'faveur du serveur, récupération incrémentale, reprise après interruption '
                'et mode local',
          ],
          [
            'quick_entry_widget_test.dart',
            '8',
            'Saisie intelligente avec backend simulé : appareil non compatible, '
                'téléchargement et suppression du modèle, formulaires de dépense, recette '
                'et stock préremplis puis enregistrés, vente à crédit préremplie jusqu’à '
                'validation en caisse, phrase incomprise et client inconnu',
          ],
          [
            'core_unit_test.dart',
            '6',
            'Formatage des montants en FCFA, dates, périodes (jour, semaine, mois), '
                'validateurs de saisie et constantes métier',
          ],
          [
            'domain_calculators_test.dart',
            '5',
            'Distinction entre chiffre d’affaires, encaissements et bénéfice, calcul du '
                'coût des marchandises vendues et de la marge, échéances de tontines '
                '(quotidienne, hebdomadaire, mensuelle, borne de fin)',
          ],
          [
            'app_widget_test.dart',
            '4',
            'Parcours d’inscription et d’onboarding, navigation principale, création '
                'd’un produit par formulaire, vente comptant depuis la caisse et '
                'déconnexion avec confirmation',
          ],
          [
            'export_service_test.dart',
            '1',
            'Génération réelle des PDF (reçu et rapport) et du CSV avec BOM UTF-8, '
                'séparateur point-virgule, accents et montants exacts',
          ],
        ],
      ),
      _h2('4.3 Points critiques validés'),
      _p(
        'Règles financières. Les tests vérifient que le chiffre d’affaires ne correspond '
        'ni aux encaissements ni au bénéfice : seules les ventes terminées entrent dans '
        'le chiffre d’affaires, le coût des marchandises vendues est figé au moment de '
        'la vente et le bénéfice net intègre les recettes diverses et les dépenses.',
        size: 9.2,
      ),
      _p(
        'Intégrité du stock et des crédits. Une vente ne peut jamais dépasser le stock '
        'disponible, sauf paramétrage explicite de la boutique ; l’annulation d’une vente '
        'comptant restaure le stock et sort les espèces de la caisse ; une vente à crédit '
        'déjà remboursée, même partiellement, ne peut plus être annulée. Les '
        'remboursements excédant le restant dû sont refusés.',
        size: 9.2,
      ),
      _p(
        'Synchronisation. Les tests simulent les pannes réseau, les conflits d’écriture et '
        'les interruptions brutales : les opérations en attente ne sont jamais supprimées '
        'avant confirmation du serveur, les tentatives suivent un backoff exponentiel '
        'plafonné et chaque conflit conserve la version serveur avec un historique local.',
        size: 9.2,
      ),
      _p(
        'Assistant local. Le schéma de réponse est validé dans le dialecte supporté par '
        'le moteur, les réponses hors schéma ou incomplètes sont rejetées avec un message '
        'compréhensible et aucun brouillon n’est enregistré sans validation de '
        'l’utilisateur.',
        size: 9.2,
      ),
    ];
  }

  List<pw.Widget> _chapter5() {
    return [
      _h1('5', 'Test d’intégration de bout en bout'),
      _p(
        'Le test d’intégration est exécuté sur l’émulateur Android (emulator-5554, API 37). '
        'La commande flutter test integration_test/app_test.dart reconstruit l’APK de '
        'débogage, l’installe puis pilote l’application réelle avec une base SQLite en '
        'mémoire. Le scénario déroulé est le suivant :',
      ),
      _bullets([
        'Création d’un compte local puis d’une boutique depuis l’écran d’onboarding.',
        'Ajout d’un produit « Café moulu » par le formulaire, avec un stock initial de 5.',
        'Ajout de deux unités au panier depuis la grille de la caisse, encaissement en '
            'espèces et validation de la vente.',
        'Contrôle du message de confirmation et du numéro de reçu, puis vérification en '
            'base : une vente de 1 600 FCFA payée en espèces et un stock ramené à 3.',
      ]),
      _callout(
        'Constat',
        'Le test d’intégration réussit en environ 21 secondes, installation comprise. '
        'L’application démarre et reste pleinement fonctionnelle sur l’architecture '
        'x86_64 de l’émulateur ; seule la saisie intelligente y affiche son écran '
        'd’indisponibilité, le moteur LiteRT-LM n’étant fourni que pour les appareils '
        'arm64 (comportement attendu et testé).',
      ),
    ];
  }

  List<pw.Widget> _chapter6() {
    return [
      _h1('6', 'Recette manuelle'),
      _p(
        'Dix scénarios de recette ont été définis pour couvrir les parcours principaux et '
        'les cas limites. Le tableau ci-dessous consigne le résultat attendu et le constat '
        'effectué.',
      ),
      _tableCaption('Tableau 4 — Scénarios de recette manuelle'),
      _table(
        headers: ['Réf.', 'Scénario', 'Résultat attendu', 'Constat'],
        widths: [0.45, 1.9, 2.05, 1.6],
        fontSize: 7.8,
        rows: [
          [
            'M1',
            'Installer l’APK et lancer l’application sur l’émulateur',
            'Écran de connexion, mode local, aucune erreur',
            'Conforme (émulateur API 37)',
          ],
          [
            'M2',
            'Créer un compte, une boutique et un produit avec un stock initial de 10',
            'Produit affiché avec « Stock : 10 », mouvement d’entrée créé',
            'Conforme',
          ],
          [
            'M3',
            'Vendre deux unités en espèces depuis la caisse',
            'Reçu séquentiel, stock ramené à 8, vente visible dans l’historique',
            'Conforme (couvert par le test d’intégration)',
          ],
          [
            'M4',
            'Vente à crédit avec un client puis remboursement partiel',
            'Dette créée, restant dû diminué, statut soldé à zéro',
            'Conforme (tests métier)',
          ],
          [
            'M5',
            'Couper le réseau puis enregistrer une vente',
            'Vente enregistrée localement, aucune perte, indicateur hors ligne',
            'Conforme (couvert par les tests hors ligne)',
          ],
          [
            'M6',
            'Supprimer une dépense ou un produit',
            'Confirmation demandée, élément masqué, suppression logique conservée',
            'Conforme',
          ],
          [
            'M7',
            'Exporter un rapport PDF et CSV',
            'Fichiers générés et partageables, accents et montants corrects',
            'Conforme (test d’export)',
          ],
          [
            'M8',
            'Ouvrir la saisie rapide sur l’émulateur x86_64',
            'Écran d’indisponibilité expliqué, reste de l’application fonctionnel',
            'Conforme',
          ],
          [
            'M9',
            'Activer le thème sombre dans les paramètres puis redémarrer',
            'Interface sombre et préférence conservée',
            'Implémenté ; contrôle visuel à finaliser sur appareil',
          ],
          [
            'M10',
            'Sur un téléphone arm64 : télécharger Gemma 4 E2B puis analyser les phrases d’exemple',
            'Téléchargement avec progression et formulaires préremplis corrects',
            'À réaliser sur téléphone physique',
          ],
        ],
      ),
    ];
  }

  List<pw.Widget> _chapter7() {
    return [
      _h1('7', 'Compatibilité et appareils'),
      _p(
        'L’application cible Android 11 et versions ultérieures (niveau d’API 30 minimum, '
        'requis par le moteur LiteRT-LM de l’assistant local). Les vérifications réalisées '
        'à ce stade sont synthétisées ci-dessous.',
      ),
      _tableCaption('Tableau 5 — Appareils et versions testés'),
      _table(
        headers: ['Environnement', 'Système', 'Constats'],
        widths: [1.9, 1.1, 3.0],
        boldFirstColumn: true,
        rows: [
          [
            'Émulateur Android Studio sdk_gphone64_x86_64 (emulator-5554)',
            'Android 16 — API 37',
            'Parcours d’intégration complet et vérifications manuelles ; assistant local '
                'indisponible sur x86_64 (attendu)',
          ],
          [
            'Téléphone Android arm64 physique (8 Go de RAM conseillés)',
            'Android 11 ou ultérieur',
            'À compléter par l’équipe : parcours complet et saisie intelligente réelle '
                'avec le modèle Gemma 4 E2B',
          ],
        ],
      ),
      _p(
        'L’interface s’adapte à la largeur disponible : barre de navigation inférieure sur '
        'téléphone, rail latéral à partir de 900 pixels, contenus centrés sur les grands '
        'écrans. Aucun débordement n’a été observé lors des tests de widgets sur une '
        'fenêtre de 430 × 932 pixels.',
        size: 9.2,
      ),
    ];
  }

  List<pw.Widget> _chapter8() {
    return [
      _h1('8', 'Limites et perspectives'),
      _p(
        'Les vérifications menées permettent d’être confiant sur le comportement de '
        'l’application, mais deux validations restent ouvertes à la date de rédaction de '
        'ce rapport :',
      ),
      _bullets([
        'Assistant local Gemma 4 E2B : le pipeline complet (téléchargement, analyse, '
            'préremplissage, enregistrement, suppression) est validé avec un backend '
            'simulé et l’APK intégrant le moteur natif compile. L’exécution réelle du '
            'modèle, la qualité d’extraction en français et les temps de réponse restent '
            'à mesurer sur un téléphone Android arm64 disposant d’au moins 8 Go de RAM.',
        'Mode synchronisé Supabase : les migrations SQL, la politique RLS et la fonction '
            'RPC ont été validées statiquement et le moteur de synchronisation est couvert '
            'avec un backend simulé. Un essai sur un projet Supabase réel (application des '
            'migrations puis synchronisation entre deux appareils) reste à conduire.',
        'Numérotation des reçus : la séquence est locale à chaque appareil ; deux '
            'appareils vendant le même jour hors ligne peuvent produire le même numéro.',
        'Photos produits : les images sont conservées sur l’appareil et ne sont pas '
            'téléversées vers Supabase Storage.',
      ]),
      _p(
        'Perspectives : ajout d’une dictée vocale hors ligne, lecture de reçus '
        'fournisseurs par photo grâce aux capacités multimodales du modèle, gestion des '
        'membres de boutique depuis l’interface et miroir du modèle sur un stockage '
        'dédié pour la production.',
        size: 9.2,
      ),
    ];
  }

  List<pw.Widget> _chapter9() {
    return [
      _h1('9', 'Conclusion'),
      _p(
        'Les vérifications présentées dans ce rapport montrent que l’application Caisse & '
        'Stock Express satisfait les exigences fonctionnelles et techniques fixées : '
        'l’analyse statique ne relève aucun problème, les 68 tests automatisés et le test '
        'd’intégration sur émulateur réussissent, et l’APK de débogage se construit '
        'correctement.',
      ),
      _p(
        'Les règles métier sensibles — distinction entre chiffre d’affaires, encaissements '
        'et bénéfice, intégrité du stock, gestion des crédits et des tontines — sont '
        'couvertes par des tests dédiés. La synchronisation offline-first, la génération '
        'des documents PDF et CSV ainsi que la saisie intelligente locale sont également '
        'vérifiées, y compris dans leurs cas d’échec. Les deux validations restantes, sur '
        'téléphone arm64 réel et sur un projet Supabase déployé, sont clairement '
        'identifiées et pourront être menées lors de la démonstration finale.',
      ),
    ];
  }

  // -------------------------------------------------------------------------
  // Annexes
  // -------------------------------------------------------------------------

  List<pw.Widget> _annexes() {
    return [
      _h1('Annexe A', 'Commandes de reproduction'),
      _p(
        'Les commandes suivantes, exécutées à la racine du projet, permettent de '
        'reproduire l’ensemble des vérifications décrites dans ce rapport.',
        size: 9.2,
      ),
      pw.Container(
        margin: const pw.EdgeInsets.only(top: 2, bottom: 10),
        padding: const pw.EdgeInsets.fromLTRB(14, 10, 14, 10),
        decoration: pw.BoxDecoration(
          color: _surface,
          border: const pw.Border(
            left: pw.BorderSide(color: _green, width: 3),
          ),
        ),
        child: pw.Column(
          crossAxisAlignment: pw.CrossAxisAlignment.start,
          children: [
            for (final cmd in [
              'flutter pub get',
              'flutter analyze',
              'flutter test',
              'flutter test integration_test/app_test.dart',
              'flutter build apk --debug',
              'dart run tool/generate_report_pdf.dart',
            ])
              pw.Padding(
                padding: const pw.EdgeInsets.symmetric(vertical: 2),
                child: pw.Text(
                  '\$  $cmd',
                  style: _style(size: 8.8, color: _ink, lineSpacing: 1),
                ),
              ),
          ],
        ),
      ),
      _h1('Annexe B', 'Glossaire'),
      _table(
        headers: ['Terme', 'Définition'],
        widths: [1.15, 4.85],
        boldFirstColumn: true,
        rows: [
          [
            'Offline-first',
            'Approche dans laquelle l’application écrit d’abord en local et synchronise '
                'ensuite avec le serveur dès que le réseau est disponible.',
          ],
          [
            'Outbox',
            'File locale des opérations en attente d’envoi (table sync_queue), vidée '
                'uniquement après confirmation du serveur.',
          ],
          [
            'LWW',
            'Last-Write-Wins : en cas de conflit, la version dont l’horodatage de mise à '
                'jour est le plus récent est conservée.',
          ],
          [
            'RLS',
            'Row Level Security : politiques PostgreSQL restreignant chaque ligne aux '
                'utilisateurs et boutiques autorisés.',
          ],
          [
            'RPC',
            'Remote Procedure Call Supabase ; ici sync_push_record assure l’envoi '
                'idempotent d’un enregistrement.',
          ],
          [
            'POS',
            'Point of Sale : écran de caisse permettant de composer un panier et '
                'd’encaisser une vente.',
          ],
          [
            'LiteRT-LM',
            'Moteur d’inférence local de Google exécutant le modèle Gemma 4 E2B sur '
                'l’appareil, sans envoi de données.',
          ],
        ],
      ),
      pw.SizedBox(height: 18),
      pw.Container(height: 0.8, color: _border),
      pw.SizedBox(height: 8),
      pw.Text(
        'Rapport de tests — Caisse & Stock Express  •  YAMBOGO Brice et BAKO Hakira  •  '
        'Institut International de l’Eau et de l’Assainissement (2iE)  •  Décembre 2026',
        textAlign: pw.TextAlign.center,
        style: _style(size: 7.8, color: _muted, lineSpacing: 1.6),
      ),
    ];
  }
}
