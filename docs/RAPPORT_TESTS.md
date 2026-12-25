# Rapport de tests — Caisse & Stock Express

> **Version PDF** : `docs/RAPPORT_TESTS.pdf` — page de garde 2iE, auteurs : YAMBOGO Brice et BAKO Hakira. Régénération : `dart run tool/generate_report_pdf.dart`.

## 1. Stratégie et périmètre

Stratégie en pyramide : logique pure et dépôts (unitaires) → interface (widgets) → parcours complet sur appareil (intégration) → vérifications manuelles. La base SQLite est en mémoire pour les tests (`AppDatabase.forTesting(NativeDatabase.memory())`), la synchronisation et l'IA locale sont simulées par des backends de test (`FakeSyncBackend`, `FakeAssistantBackend`) afin de tester les scénarios rares (conflits, backoff, erreurs réseau, appareil non compatible).

Outils : `flutter analyze` (analyse statique, 0 problème attendu), `flutter test`, `integration_test`.

## 2. Tests automatisés (dernière exécution : 68 tests, tous verts)

| Fichier | Nb | Ce qui est vérifié |
|---|---|---|
| `test/core_unit_test.dart` | 6 | Formats FCFA (`25 000 FCFA`), dates, périodes (jour/semaine/mois), validateurs, constantes |
| `test/domain_calculators_test.dart` | 5 | CA ≠ encaissements ≠ bénéfice, COGS/marge, échéances de tontines (quotidien, hebdo, mensuel, fin) |
| `test/business_flow_test.dart` | 12 | Flux complets sur SQLite : produits/inventaire (stock initial, mouvement, refus stock insuffisant), ventes/comptant/mixte/crédit/remboursements/annulation, sessions de caisse, dépenses/budgets/recettes, tontines, auth locale, suppression logique |
| `test/sync_engine_test.dart` | 10 | Outbox, push idempotent, hors-ligne, backoff 5/10/20 s, erreur définitive + `retryFailed`, conflit serveur gagnant + historique, pull incrémental, reprise `syncing`, mode local, cohérence payload |
| `test/export_service_test.dart` | 1 | Génération réelle PDF (reçu, rapport) et CSV (BOM UTF-8, séparateur `;`, accents, montants) |
| `test/quick_entry_test.dart` | 22 | Schéma JSON valide dans le dialecte flutter_edge_ai, prompt, parsing réponses modèle (dépense, recette, stock, vente, erreurs), rapprochement flou (accents, pluriels, fautes, ambiguïté), résolution catalogue |
| `test/quick_entry_widget_test.dart` | 8 | Saisie intelligente avec backend simulé : appareil non compatible, téléchargement + progression + suppression, dépense/recette/stock préremplis et enregistrés, vente à crédit préremplie jusqu'à validation en caisse, phrase incomprise, client inconnu |
| `test/app_widget_test.dart` | 4 | Inscription → onboarding → tableau de bord → navigation, création produit via formulaire, vente comptant POS (panier, encaissement, stock), déconnexion |
| `integration_test/app_test.dart` | 1 | Parcours réel sur émulateur Android : inscription → boutique → création produit → vente comptant → vérifications en base |

**Résultats** : `flutter analyze` → *No issues found* ; `flutter test` → *68 tests passed* ; `flutter test integration_test/app_test.dart` → *1 test passed* ; `flutter build apk --debug` → OK.

**Cas limites couverts** : hors-ligne (file conservée, reprise auto), erreurs serveur/RPC (backoff, statut `failed`, relance), conflits LWW (push et pull), données vides (`EmptyState`), stock insuffisant, annulation impossible si crédit remboursé, appareil sans IA locale, réponse IA inexploitable ou incomplète, téléchargement annulé/échoué.

## 3. Tests manuels documentés

| # | Scénario | Résultat attendu | Obtenu |
|---|---|---|---|
| M1 | Installer l'APK debug sur l'émulateur, lancer l'app | Écran de connexion, mode local, aucune erreur | ✅ conforme (émulateur API 37) |
| M2 | Créer un compte, une boutique, un produit avec stock initial 10 | Produit visible avec « Stock : 10 », mouvement d'entrée créé | ✅ conforme |
| M3 | Vendre 2 unités en espèces dans la caisse | Reçu `V-AAAAMMJJ-0001`, stock 8, vente dans l'historique | ✅ conforme (test d'intégration) |
| M4 | Vente à crédit avec client, puis remboursement partiel | Dette créée, restant dû diminué, statut soldé à zéro | ✅ conforme (tests métier) |
| M5 | Couper le réseau (mode avion) puis vendre | Vente enregistrée localement, aucune perte, chip « Hors ligne » | ✅ conforme (couvert par les tests automatisés hors-ligne du moteur de sync) |
| M6 | Supprimer une dépense / un produit | Confirmation demandée, élément masqué, opération de suppression logique | ✅ conforme |
| M7 | Exporter un rapport PDF et CSV | Fichiers générés et partageables, accents et montants corrects | ✅ conforme (test export) |
| M8 | Ouvrir « Saisie rapide » sur l'émulateur x86_64 | Écran « Saisie intelligente indisponible » (prérequis Android 11+ arm64), reste de l'app fonctionnel | ✅ conforme |
| M9 | Basculer le thème sombre dans Paramètres | Toute l'interface passe en thème sombre, préférence conservée au redémarrage | ⏳ implémenté (analyse et tests verts) ; vérification visuelle à confirmer sur appareil |
| M10 | Ouvrir « Saisie rapide » sur téléphone Android arm64, télécharger le modèle (~2,6 Go), analyser les 4 phrases d'exemple | Téléchargement avec progression, formulaires préremplis corrects, validation | ⏳ à réaliser sur téléphone physique (pas de téléphone arm64 disponible dans l'environnement de développement) |

## 4. Tests sur plusieurs appareils / versions d'OS

| Appareil / environnement | Version Android | Résultat |
|---|---|---|
| Émulateur Android Studio `sdk_gphone64_x86_64` (`emulator-5554`) | API 37 (Android 16) | ✅ parcours d'intégration complet + vérifications manuelles ; IA locale indisponible (x86_64, comportement attendu) |
| Téléphone Android arm64 physique (≥ 8 Go RAM, Android 11+) | à renseigner | ⏳ à compléter par l'équipe (installation APK, parcours complet et saisie intelligente réelle) |

## 5. Limites connues des tests

- Le modèle Gemma 4 E2B réel n'a pas pu être exécuté dans l'environnement de développement (pas de téléphone arm64 physique) : le pipeline est validé avec un backend simulé et l'APK avec le moteur natif compile. La qualité d'extraction en conditions réelles reste à évaluer sur appareil.
- Le mode Supabase a été validé statiquement (parsing SQL, parité colonnes Dart/SQL/RPC) et par les tests du moteur de synchronisation avec backend simulé ; un essai sur un projet Supabase réel (migrations + RLS) reste à faire avec les clés de l'équipe.
- La numérotation des reçus est locale à chaque appareil ; les photos produits ne sont pas téléversées vers Supabase Storage.
