// Génère le rapport de tests PDF (docs/RAPPORT_TESTS.pdf) avec la page de
// garde 2iE (auteurs : YAMBOGO Brice et BAKO Hakira).
//
// Utilisation : dart run tool/generate_report_pdf.dart
import 'dart:io';
import 'dart:typed_data';

import 'package:pdf/pdf.dart';
import 'package:pdf/widgets.dart' as pw;

const _primary = PdfColor.fromInt(0xFF14532D);
const _primaryDark = PdfColor.fromInt(0xFF0B3B1E);
const _primaryLight = PdfColor.fromInt(0xFFDCFCE7);
const _accent = PdfColor.fromInt(0xFFF97316);
const _accentSoft = PdfColor.fromInt(0xFFFFEDD5);
const _grey = PdfColor.fromInt(0xFF5B6B62);
const _text = PdfColor.fromInt(0xFF10231A);
const _surface = PdfColor.fromInt(0xFFF1F5F2);
const _border = PdfColor.fromInt(0xFFE2E8E3);
const _danger = PdfColor.fromInt(0xFFDC2626);

const _institution =
    "INSTITUT INTERNATIONAL DE L'EAU ET DE L'ASSAINISSEMENT (2iE)";
const _title = 'Rapport de tests';
const _project = 'Caisse & Stock Express';
const _subtitle =
    'Application mobile Flutter de gestion commerciale offline-first';
const _authors = 'YAMBOGO Brice et BAKO Hakira';

Future<ByteData> _font(String asset) async {
  final bytes = await File(asset).readAsBytes();
  return bytes.buffer.asByteData();
}

Future<void> main() async {
  final regular = pw.Font.ttf(await _font('assets/fonts/Poppins-Regular.ttf'));
  final semibold =
      pw.Font.ttf(await _font('assets/fonts/Poppins-SemiBold.ttf'));
  final bold = pw.Font.ttf(await _font('assets/fonts/Poppins-Bold.ttf'));

  final theme = pw.ThemeData.withFont(
    base: regular,
    bold: bold,
    italic: regular,
    boldItalic: bold,
    fontFallback: [regular, semibold, bold],
  );

  final doc = pw.Document(
    title: '$_title — $_project (2iE)',
    author: _authors,
    subject: 'Rapport de tests — $_project',
    creator: 'Caisse & Stock Express',
  );

  doc.addPage(
    pw.Page(
      pageFormat: PdfPageFormat.a4,
      theme: theme,
      margin: pw.EdgeInsets.zero,
      build: (context) => _coverPage(),
    ),
  );

  doc.addPage(
    pw.MultiPage(
      pageFormat: PdfPageFormat.a4,
      theme: theme,
      margin: const pw.EdgeInsets.fromLTRB(36, 34, 36, 42),
      header: (context) => _header(context),
      footer: (context) => _footer(context),
      build: (context) => [
        _sectionTitle('1. Présentation du projet'),
        _paragraph(
          'Caisse & Stock Express est une application mobile Flutter destinée aux '
          'petits commerçants : caisse (POS), gestion des produits et du stock, '
          'dépenses et budgets, clients et crédits, tontines, rapports PDF/CSV, '
          'synchronisation avec Supabase et saisie intelligente locale (Gemma 4 E2B). '
          'L\'application fonctionne hors ligne (SQLite/Drift) et synchronise les '
          'écritures dès que le réseau revient.',
        ),
        pw.SizedBox(height: 6),
        _paragraph(
          'Ce rapport présente la stratégie de test adoptée, les résultats des '
          'tests automatisés (unitaires, widgets, intégration), les scénarios '
          'manuels exécutés, les appareils utilisés et les limites connues.',
        ),
        _sectionTitle('2. Environnement et stratégie de test'),
        _bullets([
          'Flutter 3.50.x (canal stable) / Dart 3.14.x ; Android SDK 36/37 ; JDK 17+.',
          'Émulateur Android Studio sdk_gphone64_x86_64 (API 37, Android 16) ; '
              'téléphone Android arm64 physique prévu pour l\'IA locale.',
          'Pyramide de tests : logique métier et dépôts (unitaires) → écrans et '
              'interactions (widgets) → parcours complet sur appareil (intégration) '
              '→ vérifications manuelles documentées.',
          'Base SQLite en mémoire pour les tests ; backends simulés '
              '(FakeSyncBackend, FakeAssistantBackend) pour provoquer les cas rares : '
              'conflits, backoff, coupures réseau, appareil non compatible, réponses IA invalides.',
          'Analyse statique systématique (flutter analyze) et compilation APK de '
              'vérification à chaque étape.',
        ]),
        _sectionTitle('3. Synthèse des résultats'),
        _kpiRow(),
        pw.SizedBox(height: 10),
        _table(
          headers: ['Commande', 'Résultat attendu', 'Résultat obtenu'],
          widths: [2.2, 1.8, 2.6],
          rows: [
            [
              'flutter analyze',
              '0 problème',
              'No issues found! (0 problème)',
            ],
            [
              'flutter test',
              'Tous les tests réussis',
              '68 tests réussis (8 fichiers de test)',
            ],
            [
              'flutter test integration_test/app_test.dart',
              'Parcours complet réussi',
              '1 test réussi sur émulateur API 37 (≈ 21 s)',
            ],
            [
              'flutter build apk --debug',
              'APK généré',
              'OK — build/app/outputs/flutter-apk/app-debug.apk',
            ],
          ],
        ),
        _sectionTitle('4. Tests automatisés (68 tests)'),
        _table(
          headers: ['Fichier de test', 'Nb', 'Périmètre vérifié'],
          widths: [2.25, 0.4, 3.95],
          rows: [
            [
              'test/core_unit_test.dart',
              '6',
              'Formats FCFA (25 000 FCFA), dates, périodes (jour/semaine/mois), validateurs, constantes métier',
            ],
            [
              'test/domain_calculators_test.dart',
              '5',
              'CA ≠ encaissements ≠ bénéfice, COGS/marge, échéances de tontines (quotidien, hebdomadaire, mensuel, fin)',
            ],
            [
              'test/business_flow_test.dart',
              '12',
              'Produits/inventaire (stock initial, mouvement, refus de stock insuffisant), ventes comptant/mixte/crédit, remboursements, annulation, sessions de caisse, dépenses/budgets/recettes, tontines, auth locale',
            ],
            [
              'test/sync_engine_test.dart',
              '10',
              'Outbox, push idempotent, hors-ligne, backoff 5/10/20 s, erreur définitive + relance, conflit serveur gagnant, pull incrémental, reprise « syncing », mode local, cohérence payload',
            ],
            [
              'test/export_service_test.dart',
              '1',
              'Génération réelle de PDF (reçu, rapport) et CSV (BOM UTF-8, séparateur « ; », accents, montants)',
            ],
            [
              'test/quick_entry_test.dart',
              '22',
              'Schéma JSON valide dans le dialecte flutter_edge_ai, prompt, parsing des réponses du modèle (dépense, recette, stock, vente, erreurs), rapprochement flou (accents, pluriels, fautes, ambiguïté), résolution catalogue',
            ],
            [
              'test/quick_entry_widget_test.dart',
              '8',
              'Saisie intelligente avec backend simulé : appareil non compatible, téléchargement + progression + suppression, dépense/recette/stock préremplis et enregistrés, vente à crédit préremplie jusqu\'à validation en caisse, phrase incomprise, client inconnu',
            ],
            [
              'test/app_widget_test.dart',
              '4',
              'Inscription → onboarding → tableau de bord → navigation, création de produit via formulaire, vente comptant POS (panier, encaissement, stock), déconnexion',
            ],
          ],
        ),
        pw.SizedBox(height: 8),
        _paragraph(
          'Cas limites couverts par les tests : absence de réseau (file conservée, '
          'reprise automatique), erreurs serveur/RPC (backoff, statut failed, relance '
          'manuelle), conflits dernière-écriture-gagnante (push et pull), données '
          'vides, stock insuffisant, annulation impossible si le crédit a déjà été '
          'remboursé, appareil sans IA locale, réponse IA incomplète ou inexploitable, '
          'téléchargement annulé ou échoué.',
          size: 9.5,
        ),
        _sectionTitle('5. Test d\'intégration sur émulateur'),
        _paragraph(
          'Commande : flutter test integration_test/app_test.dart. L\'APK debug est '
          'reconstruit et installé sur l\'émulateur (emulator-5554, API 37), puis le '
          'parcours suivant est déroulé automatiquement :',
        ),
        _bullets([
          'Inscription locale d\'un compte puis création de la boutique (onboarding).',
          'Création d\'un produit « Café moulu » via le formulaire (stock initial 5).',
          'Vente comptant de 2 unités depuis la caisse : ajout au panier, encaissement '
              'en espèces, confirmation « Vente enregistrée » et reçu généré.',
          'Vérifications en base : 1 vente de 1 600 FCFA payée en espèces, stock décrémenté à 3.',
        ]),
        _paragraph(
          'Résultat : 1 test réussi (≈ 21 s, installation comprise). L\'application '
          'démarre et fonctionne sur architecture x86_64 ; la saisie intelligente y '
          'affiche son écran « indisponible » (comportement attendu, voir § 9).',
          size: 9.5,
        ),
        _sectionTitle('6. Tests manuels documentés'),
        _table(
          headers: ['#', 'Scénario', 'Résultat attendu', 'Obtenu'],
          widths: [0.35, 1.85, 2.15, 2.25],
          rows: [
            [
              'M1',
              'Installer l\'APK debug sur l\'émulateur et lancer l\'app',
              'Écran de connexion, mode local, aucune erreur',
              'Conforme (émulateur API 37)',
            ],
            [
              'M2',
              'Créer un compte, une boutique, un produit avec stock initial 10',
              'Produit visible avec « Stock : 10 », mouvement d\'entrée créé',
              'Conforme',
            ],
            [
              'M3',
              'Vendre 2 unités en espèces dans la caisse',
              'Reçu V-AAAAMMJJ-0001, stock 8, vente dans l\'historique',
              'Conforme (test d\'intégration)',
            ],
            [
              'M4',
              'Vente à crédit avec client puis remboursement partiel',
              'Dette créée, restant dû diminué, statut soldé à zéro',
              'Conforme (tests métier)',
            ],
            [
              'M5',
              'Couper le réseau (mode avion) puis vendre',
              'Vente enregistrée localement, aucune perte, chip « Hors ligne »',
              'Conforme (couvert par les tests automatisés hors-ligne)',
            ],
            [
              'M6',
              'Supprimer une dépense / un produit',
              'Confirmation demandée, élément masqué, suppression logique',
              'Conforme',
            ],
            [
              'M7',
              'Exporter un rapport PDF et CSV',
              'Fichiers générés et partageables, accents et montants corrects',
              'Conforme (test export)',
            ],
            [
              'M8',
              'Ouvrir « Saisie rapide » sur l\'émulateur x86_64',
              'Écran « Saisie intelligente indisponible », reste de l\'app fonctionnel',
              'Conforme',
            ],
            [
              'M9',
              'Basculer le thème sombre dans Paramètres',
              'Interface en thème sombre, préférence conservée au redémarrage',
              'Implémenté (analyse et tests verts) ; vérification visuelle à confirmer',
            ],
            [
              'M10',
              'Sur téléphone arm64 : télécharger Gemma 4 E2B (~2,6 Go) et analyser les 4 phrases d\'exemple',
              'Téléchargement avec progression, formulaires préremplis corrects, validation',
              'À réaliser sur téléphone physique (pas de téléphone arm64 dans l\'environnement de développement)',
            ],
          ],
        ),
        _sectionTitle('7. Appareils et versions d\'OS'),
        _table(
          headers: ['Appareil / environnement', 'Version Android', 'Résultat'],
          widths: [2.3, 1.3, 3.0],
          rows: [
            [
              'Émulateur Android Studio sdk_gphone64_x86_64 (emulator-5554)',
              'API 37 (Android 16)',
              'Parcours d\'intégration complet + vérifications manuelles ; IA locale indisponible (x86_64, attendu)',
            ],
            [
              'Téléphone Android arm64 physique (≥ 8 Go RAM, Android 11+)',
              'À renseigner',
              'À compléter par l\'équipe (installation APK, parcours complet, saisie intelligente réelle)',
            ],
          ],
        ),
        _sectionTitle('8. Limites connues et perspectives'),
        _bullets([
          'Le modèle Gemma 4 E2B réel n\'a pas pu être exécuté dans l\'environnement '
              'de développement (absence de téléphone arm64 physique) : le pipeline '
              'est validé avec un backend simulé et l\'APK avec le moteur natif '
              'LiteRT-LM compile. La qualité d\'extraction en conditions réelles reste '
              'à évaluer sur appareil.',
          'Le mode Supabase a été validé statiquement (parsing SQL, parité des colonnes '
              'Dart/SQL/RPC) et par les tests du moteur de synchronisation avec backend '
              'simulé ; un essai sur un projet Supabase réel (migrations + RLS) reste à faire.',
          'La numérotation des reçus est locale à chaque appareil et les photos produits '
              'ne sont pas téléversées vers Supabase Storage.',
          'Perspectives : dictée vocale hors ligne, lecture de reçus par photo (vision), '
              'invitation des membres de boutique dans l\'interface, miroir du modèle IA '
              'sur un CDN dédié.',
        ]),
        _sectionTitle('9. Conclusion'),
        _paragraph(
          'L\'ensemble des tests automatisés passe (68 tests unitaires et widgets, '
          '1 test d\'intégration sur émulateur), l\'analyse statique ne remonte aucun '
          'problème et l\'APK debug se construit. Les règles métier critiques '
          '(CA/encaissements/bénéfice, stock, crédits, tontines), la synchronisation '
          'offline-first et la saisie intelligente locale sont couvertes. Les deux '
          'validations restantes — téléphone arm64 réel pour Gemma 4 E2B et projet '
          'Supabase réel — sont identifiées et documentées.',
        ),
        _sectionTitle('Annexe — Commandes de reproduction'),
        pw.Container(
          width: double.infinity,
          padding: const pw.EdgeInsets.all(12),
          decoration: pw.BoxDecoration(
            color: _surface,
            borderRadius: pw.BorderRadius.circular(8),
            border: pw.Border.all(color: _border, width: 0.7),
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
                  padding: const pw.EdgeInsets.symmetric(vertical: 1.5),
                  child: pw.Text(
                    '\$ $cmd',
                    style: pw.TextStyle(
                      font: regular,
                      fontSize: 9,
                      color: _text,
                    ),
                  ),
                ),
            ],
          ),
        ),
      ],
    ),
  );

  final file = File('docs/RAPPORT_TESTS.pdf');
  await file.parent.create(recursive: true);
  await file.writeAsBytes(await doc.save(), flush: true);
  stdout.writeln('PDF généré : ${file.path} (${await file.length()} octets)');
}

pw.Widget _coverPage() {
  {
    {
      return pw.Column(
        crossAxisAlignment: pw.CrossAxisAlignment.stretch,
        children: [
          pw.Container(
            color: _primary,
            padding: const pw.EdgeInsets.fromLTRB(40, 34, 40, 30),
            child: pw.Column(
              crossAxisAlignment: pw.CrossAxisAlignment.start,
              children: [
                pw.Row(
                  crossAxisAlignment: pw.CrossAxisAlignment.center,
                  children: [
                    pw.Container(
                      width: 44,
                      height: 44,
                      alignment: pw.Alignment.center,
                      decoration: pw.BoxDecoration(
                        color: PdfColors.white,
                        borderRadius: pw.BorderRadius.circular(10),
                      ),
                      child: pw.Text(
                        '2iE',
                        style: pw.TextStyle(
                          fontSize: 15,
                          fontWeight: pw.FontWeight.bold,
                          color: _primary,
                        ),
                      ),
                    ),
                    pw.SizedBox(width: 12),
                    pw.Expanded(
                      child: pw.Text(
                        _institution,
                        style: pw.TextStyle(
                          fontSize: 11,
                          fontWeight: pw.FontWeight.bold,
                          color: PdfColors.white,
                          letterSpacing: 0.6,
                        ),
                      ),
                    ),
                  ],
                ),
                pw.SizedBox(height: 26),
                pw.Text(
                  'MODULE DÉVELOPPEMENT MOBILE • FLUTTER / DART',
                  style: pw.TextStyle(
                    fontSize: 9.5,
                    fontWeight: pw.FontWeight.bold,
                    color: _accent,
                    letterSpacing: 1.2,
                  ),
                ),
                pw.SizedBox(height: 8),
                pw.Text(
                  _title,
                  style: pw.TextStyle(
                    fontSize: 34,
                    fontWeight: pw.FontWeight.bold,
                    color: PdfColors.white,
                  ),
                ),
                pw.SizedBox(height: 6),
                pw.Text(
                  _project,
                  style: pw.TextStyle(
                    fontSize: 20,
                    fontWeight: pw.FontWeight.bold,
                    color: _primaryLight,
                  ),
                ),
                pw.SizedBox(height: 4),
                pw.Text(
                  _subtitle,
                  style: const pw.TextStyle(fontSize: 11, color: PdfColors.grey300),
                ),
              ],
            ),
          ),
          pw.Expanded(
            child: pw.Padding(
              padding: const pw.EdgeInsets.fromLTRB(40, 36, 40, 24),
              child: pw.Column(
                crossAxisAlignment: pw.CrossAxisAlignment.stretch,
                children: [
                  pw.Text(
                    'FICHE DU DOCUMENT',
                    style: pw.TextStyle(
                      fontSize: 9.5,
                      fontWeight: pw.FontWeight.bold,
                      color: _accent,
                      letterSpacing: 1.1,
                    ),
                  ),
                  pw.SizedBox(height: 10),
                  _coverInfo('Établissement', _institution),
                  _coverInfo('Auteurs (étudiants)', _authors),
                  _coverInfo('Module', 'Développement mobile (Flutter / Dart)'),
                  _coverInfo('Projet', '$_project — $_subtitle'),
                  _coverInfo(
                    'Technologies',
                    'Flutter 3.50, Dart 3.14, Riverpod, GoRouter, Drift/SQLite, '
                        'Supabase (Auth, PostgREST, RPC), Gemma 4 E2B (LiteRT-LM), '
                        'fl_chart, PDF/CSV',
                  ),
                  _coverInfo('Date', '25 décembre 2026'),
                  _coverInfo('Version', '1.0.0'),
                  pw.Spacer(),
                  pw.Container(
                    padding: const pw.EdgeInsets.all(12),
                    decoration: pw.BoxDecoration(
                      color: _accentSoft,
                      borderRadius: pw.BorderRadius.circular(10),
                    ),
                    child: pw.Text(
                      'Document de synthèse : stratégie de test, résultats des 68 tests '
                      'automatisés et du test d\'intégration, scénarios manuels, '
                      'appareils testés et limites connues. Détail complémentaire dans '
                      'docs/RAPPORT_TESTS.md, docs/DOSSIER_ARCHITECTURE.md et '
                      'docs/NOTICE_DEPLOIEMENT.md.',
                      style: pw.TextStyle(fontSize: 8.8, color: _text, lineSpacing: 2),
                    ),
                  ),
                  pw.SizedBox(height: 14),
                  pw.Center(
                    child: pw.Text(
                      'Caisse & Stock Express • Rapport de tests • 2iE • 2026',
                      style: const pw.TextStyle(fontSize: 8, color: _grey),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ],
      );
    }
  }
}

pw.Widget _coverInfo(String label, String value) {
  return pw.Container(
    padding: const pw.EdgeInsets.symmetric(vertical: 8),
    decoration: pw.BoxDecoration(
      border: pw.Border(bottom: pw.BorderSide(color: _border, width: 0.8)),
    ),
    child: pw.Row(
      crossAxisAlignment: pw.CrossAxisAlignment.start,
      children: [
        pw.SizedBox(
          width: 135,
          child: pw.Text(
            label,
            style: pw.TextStyle(
              fontSize: 9.5,
              fontWeight: pw.FontWeight.bold,
              color: _grey,
            ),
          ),
        ),
        pw.Expanded(
          child: pw.Text(
            value,
            style: pw.TextStyle(
              fontSize: 10,
              fontWeight: pw.FontWeight.bold,
              color: _text,
              lineSpacing: 2,
            ),
          ),
        ),
      ],
    ),
  );
}

pw.Widget _header(pw.Context context) {
  return pw.Container(
    margin: const pw.EdgeInsets.only(bottom: 14),
    padding: const pw.EdgeInsets.only(bottom: 6),
    decoration: const pw.BoxDecoration(
      border: pw.Border(bottom: pw.BorderSide(color: _border, width: 0.8)),
    ),
    child: pw.Row(
      mainAxisAlignment: pw.MainAxisAlignment.spaceBetween,
      children: [
        pw.Text(
          '2iE — $_project',
          style: pw.TextStyle(
            fontSize: 8.5,
            fontWeight: pw.FontWeight.bold,
            color: _primary,
          ),
        ),
        pw.Text(
          '$_title • $_authors',
          style: const pw.TextStyle(fontSize: 8, color: _grey),
        ),
      ],
    ),
  );
}

pw.Widget _footer(pw.Context context) {
  return pw.Container(
    margin: const pw.EdgeInsets.only(top: 12),
    padding: const pw.EdgeInsets.only(top: 6),
    decoration: const pw.BoxDecoration(
      border: pw.Border(top: pw.BorderSide(color: _border, width: 0.8)),
    ),
    child: pw.Row(
      mainAxisAlignment: pw.MainAxisAlignment.spaceBetween,
      children: [
        pw.Text(
          'Rapport de tests — Caisse & Stock Express',
          style: const pw.TextStyle(fontSize: 8, color: _grey),
        ),
        pw.Text(
          'Page ${context.pageNumber} / ${context.pagesCount}',
          style: const pw.TextStyle(fontSize: 8, color: _grey),
        ),
      ],
    ),
  );
}

pw.Widget _sectionTitle(String text) {
  return pw.Padding(
    padding: const pw.EdgeInsets.only(top: 14, bottom: 7),
    child: pw.Row(
      children: [
        pw.Container(width: 4, height: 15, color: _accent),
        pw.SizedBox(width: 8),
        pw.Text(
          text,
          style: pw.TextStyle(
            fontSize: 13,
            fontWeight: pw.FontWeight.bold,
            color: _primary,
          ),
        ),
      ],
    ),
  );
}

pw.Widget _paragraph(String text, {double size = 9.8}) {
  return pw.Padding(
    padding: const pw.EdgeInsets.only(bottom: 4),
    child: pw.Text(
      text,
      textAlign: pw.TextAlign.justify,
      style: pw.TextStyle(fontSize: size, color: _text, lineSpacing: 2.6),
    ),
  );
}

pw.Widget _bullets(List<String> items) {
  return pw.Column(
    crossAxisAlignment: pw.CrossAxisAlignment.stretch,
    children: [
      for (final item in items)
        pw.Padding(
          padding: const pw.EdgeInsets.only(bottom: 4),
          child: pw.Row(
            crossAxisAlignment: pw.CrossAxisAlignment.start,
            children: [
              pw.Container(
                margin: const pw.EdgeInsets.only(top: 4, right: 8),
                width: 4,
                height: 4,
                decoration: const pw.BoxDecoration(
                  color: _accent,
                  shape: pw.BoxShape.circle,
                ),
              ),
              pw.Expanded(
                child: pw.Text(
                  item,
                  style: pw.TextStyle(fontSize: 9.5, color: _text, lineSpacing: 2.4),
                ),
              ),
            ],
          ),
        ),
    ],
  );
}

pw.Widget _kpiRow() {
  final items = [
    ('68', 'tests unitaires\net widgets'),
    ('1', 'test d\'intégration\nsur émulateur'),
    ('0', 'problème\nflutter analyze'),
    ('21 s', 'durée du test\nd\'intégration'),
  ];
  return pw.Row(
    children: [
      for (var i = 0; i < items.length; i++) ...[
        if (i > 0) pw.SizedBox(width: 8),
        pw.Expanded(
          child: pw.Container(
            padding: const pw.EdgeInsets.symmetric(vertical: 10, horizontal: 8),
            decoration: pw.BoxDecoration(
              color: _primaryLight,
              borderRadius: pw.BorderRadius.circular(10),
            ),
            child: pw.Column(
              children: [
                pw.Text(
                  items[i].$1,
                  style: pw.TextStyle(
                    fontSize: 19,
                    fontWeight: pw.FontWeight.bold,
                    color: _primary,
                  ),
                ),
                pw.SizedBox(height: 2),
                pw.Text(
                  items[i].$2,
                  textAlign: pw.TextAlign.center,
                  style: const pw.TextStyle(fontSize: 7.6, color: _grey),
                ),
              ],
            ),
          ),
        ),
      ],
    ],
  );
}

pw.Widget _table({
  required List<String> headers,
  required List<double> widths,
  required List<List<String>> rows,
}) {
  pw.Widget cell(String text, {required bool header, required bool alt}) {
    return pw.Padding(
      padding: const pw.EdgeInsets.symmetric(horizontal: 6, vertical: 5),
      child: pw.Text(
        text,
        style: pw.TextStyle(
          fontSize: header ? 8.4 : 8.1,
          fontWeight: header ? pw.FontWeight.bold : pw.FontWeight.normal,
          color: header ? PdfColors.white : _text,
          lineSpacing: 1.6,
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
        decoration: const pw.BoxDecoration(color: _primary),
        children: [
          for (final h in headers) cell(h, header: true, alt: false),
        ],
      ),
      for (var r = 0; r < rows.length; r++)
        pw.TableRow(
          decoration: pw.BoxDecoration(
            color: r.isOdd ? _surface : PdfColors.white,
          ),
          children: [
            for (final value in rows[r]) cell(value, header: false, alt: r.isOdd),
          ],
        ),
    ],
  );
}
