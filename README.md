# Caisse & Stock Express

Application mobile **Flutter** de gestion commerciale **offline-first** conçue pour les petits commerçants : caisse (POS), stock, produits, dépenses et budgets, clients et crédits, tontines, rapports PDF/CSV et synchronisation sécurisée avec **Supabase**.

- Interface 100 % française, montants en **FCFA** (`25 000 FCFA`), Material Design 3 (vert foncé, accent orange, cartes arrondies, police Poppins), **thèmes clair et sombre** (bascule dans Paramètres, préférence conservée) et mise en page adaptative (barre basse sur téléphone, rail latéral sur tablette).
- Fonctionne **sans Internet** : toutes les écritures se font d'abord dans SQLite (Drift), puis sont synchronisées via une file d'attente fiable dès que le réseau revient.
- Deux modes au choix :
  - **Mode local autonome** (par défaut, aucune configuration) : comptes et données stockés uniquement sur l'appareil ;
  - **Mode Supabase** : authentification Supabase Auth + synchronisation PostgreSQL protégée par RLS (Row Level Security).
- **Saisie intelligente locale (optionnelle)** : **Gemma 4 E2B** tourne directement sur le téléphone (Android 11+ arm64, hors ligne) et transforme une phrase en français en formulaire prérempli (dépense, recette, entrée de stock, vente). Le modèle (~2,6 Go) est téléchargé à la demande ; aucune donnée ne quitte l'appareil.

---

## Sommaire

1. [Fonctionnalités](#fonctionnalités)
2. [Démarrage rapide](#démarrage-rapide)
3. [Configuration Supabase (mode synchronisé)](#configuration-supabase-mode-synchronisé)
4. [Architecture du projet](#architecture-du-projet)
5. [Règles métier garanties](#règles-métier-garanties)
6. [Synchronisation offline-first](#synchronisation-offline-first)
7. [Saisie intelligente (Gemma 4 E2B)](#saisie-intelligente-gemma-4-e2b)
8. [Tests et qualité](#tests-et-qualité)
9. [Compilation Android (APK)](#compilation-android-apk)
10. [Ce qui nécessite une configuration externe](#ce-qui-nécessite-une-configuration-externe)
11. [Limites connues](#limites-connues)

---

## Fonctionnalités

### Authentification, profil et boutiques
- Inscription, connexion, mot de passe oublié, modification du profil (nom, téléphone).
- En mode Supabase : Supabase Auth (JWT, confirmation d'e-mail éventuelle, réinitialisation par e-mail). Le profil serveur étant dérivé de Supabase Auth (source de vérité), la modification du profil y demande une connexion Internet et redescend ensuite sur les autres appareils via la synchronisation.
- En mode local : modification du profil immédiate et hors ligne.
- En mode local : comptes locaux avec mot de passe salé et haché (**PBKDF2-HMAC-SHA256**, 12 000 itérations, sel aléatoire), session conservée dans le stockage sécurisé de l'appareil.
- Onboarding : création de la première boutique avec catégories par défaut (produits et dépenses).
- Gestion de plusieurs boutiques (création, sélection de la boutique active, modification des paramètres, autorisation du stock négatif).
- Bandeau d'avertissement si une configuration Supabase est invalide (l'application bascule alors en mode local sans planter).

### Tableau de bord
- Indicateurs réels calculés sur la période choisie (jour, semaine, mois, personnalisé) : chiffre d'affaires, dépenses, bénéfice net, solde de caisse, nombre de ventes, produits, ruptures et stocks faibles, crédits en cours.
- Graphique d'évolution (fl_chart) et top des produits les plus vendus.
- Dernières ventes et raccourcis vers les actions courantes.

### Produits et catégories
- Création / modification / archivage / suppression logique des produits : nom, référence ou code-barres, description, photo (choisie depuis la galerie), catégorie, prix d'achat, prix de vente, seuil d'alerte, stock initial.
- La fiche produit ne modifie **jamais** le stock : seul l'inventaire, les ventes et les annulations le font.
- Catégories de produits personnalisables (anti-doublon), recherche et filtres, badges « Stock faible » / « Rupture ».

### Inventaire et stock
- Entrées, sorties, ajustements d'inventaire avec motif et historique complet des mouvements.
- Refus des sorties supérieures au stock disponible (sauf paramètre « stock négatif » de la boutique).
- Valeur du stock (prix d'achat × quantité), alertes de réapprovisionnement.

### Caisse (POS) et ventes
- Grille produits tactile avec recherche et filtre par catégorie.
- Panier : quantités, remise par ligne, remise globale, note, choix du client.
- Paiements **espèces**, **Mobile Money** (avec référence), **mixtes** et **crédit** ; calcul automatique de la monnaie à rendre et du reste à crédit.
- Reçu séquentiel par jour (`V-AAAAMMJJ-0001`), reçu PDF professionnel partageable.
- Historique des ventes, détail complet, annulation sécurisée :
  - une vente comptant annulée restaure le stock et sort de la caisse ;
  - une vente à crédit non remboursée annulée restaure le stock et passe la dette en « Annulée » ;
  - une vente à crédit déjà remboursée (même partiellement) ne peut pas être annulée (il faudrait rembourser le client).
- **Sessions de caisse** : ouverture avec fond de caisse, clôture avec montant compté, écart de caisse et note.

### Dépenses, recettes et budgets
- Dépenses par catégorie (espèces, Mobile Money, banque), suppression logique.
- Recettes diverses hors ventes (apport, loyer perçu, etc.) pour ne jamais compter deux fois le chiffre d'affaires.
- Budgets mensuels par catégorie avec suivi de consommation : montant dépensé, reste, dépassement (mise à jour par catégorie, sans doublon).

### Clients et crédits
- Fiches clients avec historique, téléphone, adresse, note.
- Créances par vente à crédit : montant initial, restant dû, remboursements partiels ou complets (espèces / Mobile Money), statut (en cours, soldée, annulée).
- Suivi des retards et synthèse des crédits.

### Tontines
- Création de tontines (quotidienne, hebdomadaire ou mensuelle) avec montant de cotisation, date de début et date de fin optionnelle.
- Membres, appels de cotisation, cotisations, distributions (contrôle strict : pas de distribution supérieure à la caisse disponible).
- Suivi des échéances, membres en retard, rapport détaillé par tontine.

### Rapports et exports
- Synthèse financière sur une période : **le chiffre d'affaires, les encaissements et le bénéfice sont trois notions distinctes**.
- Trésorerie espèces : ventes espèces, remboursements de crédits, recettes diverses, dépenses, monnaie rendue, variation nette.
- Rapports **PDF** soignés (synthèse, mouvements de caisse, ventes, dépenses, recettes, crédits, état du stock, tontines) et exports **CSV** compatibles Excel (séparateur `;`, BOM UTF-8).
- Partage natif des fichiers générés (feuille de partage Android).

### Synchronisation
- Indicateur permanent en ligne / hors ligne / mode local / erreurs.
- Écran de synchronisation : compteurs (en attente, en échec, conflits), bouton « Synchroniser maintenant », « Réessayer » pour les erreurs définitives, historique des conflits et journal des événements.
- Synchronisation automatique : au démarrage, après chaque écriture (débounce 800 ms), au retour de la connexion et toutes les 60 secondes.

### Saisie intelligente (Gemma 4 E2B, hors ligne)
- Bouton **« Saisie rapide »** sur le tableau de bord, dans la caisse, le menu et les paramètres.
- Une phrase en français (« J'ai payé 5 000 FCFA de carburant », « Awa a pris 3 savons à crédit, elle a donné 1 000 », « Reçu 20 cartons de lait à 12 500 FCFA l'unité ») est analysée **localement par Gemma 4 E2B**.
- L'application ouvre le **formulaire existant prérempli** (dépense, recette diverse, entrée de stock ou panier de la caisse avec client et acompte) ; l'utilisateur vérifie et valide. Aucune écriture automatique.
- Modèle téléchargé à la demande au premier usage (~2,6 Go, Wi-Fi conseillé, suppression possible dans « Gérer le modèle local »). Fonctionne ensuite **sans Internet**, sans clé API et sans coût.

### Apparence et ergonomie
- **Thème clair / thème sombre** : bascule dans *Paramètres > Apparence > Thème sombre* (préférence persistée ; thème système par défaut).
- Mise en page adaptative (barre de navigation basse < 900 px, rail latéral au-delà), états de chargement/vide/erreur, dialogues de confirmation avant suppression, montants FCFA lisibles.

### Documents du projet
- [`docs/DOSSIER_ARCHITECTURE.md`](docs/DOSSIER_ARCHITECTURE.md) : besoin, user stories, architecture, comparatif des choix techniques, modèle de données, endpoints API, permissions, sécurité, déclaration IA générative.
- [`docs/RAPPORT_TESTS.md`](docs/RAPPORT_TESTS.md) : stratégie, 68 tests automatisés + intégration, scénarios manuels, appareils testés, limites — également disponible en **PDF** : [`docs/RAPPORT_TESTS.pdf`](docs/RAPPORT_TESTS.pdf) (page de garde 2iE, auteurs YAMBOGO Brice et BAKO Hakira ; généré par `dart run tool/generate_report_pdf.dart`).
- [`docs/NOTICE_DEPLOIEMENT.md`](docs/NOTICE_DEPLOIEMENT.md) : prérequis, configuration Supabase, build APK/App Bundle, keystore, déploiement, IA locale, dépannage.

---

## Démarrage rapide

### Prérequis
- Flutter **3.50.x** (canal stable) et Dart **3.14.x**.
- Android SDK (API 36 recommandée) et un JDK 17+ pour Android.
- Aucun compte Supabase n'est nécessaire pour essayer l'application : elle démarre en **mode local autonome**.
- Pour la **saisie intelligente** : un téléphone Android **11+ arm64** (8 Go de RAM conseillés) et ~3 Go d'espace libre. L'émulateur x86_64 n'est pas compatible avec le moteur LiteRT-LM (la fonction y est simplement indiquée comme indisponible).

### Lancer l'application
```bash
flutter pub get

# Mode local autonome (aucune clé requise)
flutter run

# Mode Supabase (renseignez d'abord .env, voir section suivante)
cp .env.example .env
flutter run --dart-define-from-file=.env
```

> Les clés Supabase ne sont **jamais** écrites dans le code : elles sont injectées à la compilation via `--dart-define` ou `--dart-define-from-file`. `.env` et `env.json` sont ignorés par Git.

### Mode local autonome
Sans `SUPABASE_URL` / `SUPABASE_ANON_KEY`, l'application utilise :
- `LocalAuthRepository` (comptes locaux PBKDF2) et une session stockée via `flutter_secure_storage` ;
- SQLite uniquement, aucune requête réseau ;
- la synchronisation affiche « Mode local » et explique qu'elle n'est pas configurée.

Le mode local est prévu pour un usage **mono-appareil**. Les données ne sont pas sauvegardées ailleurs : la désinstallation de l'application les efface.

---

## Configuration Supabase (mode synchronisé)

### 1. Créer le projet
1. Créez un projet sur [supabase.com](https://supabase.com).
2. Récupérez dans **Project Settings > API** :
   - l'**Project URL** → `SUPABASE_URL` ;
   - la clé **anon / public (publishable)** → `SUPABASE_ANON_KEY`.
3. Ne mettez **jamais** la clé `service_role` dans l'application mobile.

### 2. Appliquer les migrations SQL
Les migrations se trouvent dans `supabase/migrations/` et doivent être exécutées **dans l'ordre** :

| Fichier | Contenu |
|---|---|
| `0001_schema.sql` | 21 tables métier (UUID, `timestamptz`, soft delete, clés étrangères, index de synchronisation) + trigger de création/mise à jour automatique du profil depuis `auth.users`. |
| `0002_rls_and_rpc.sql` | Fonctions d'appartenance, activation de la RLS et politiques par utilisateur/boutique, privilèges, fonction RPC `sync_push_record` (upsert idempotent + résolution de conflits). |

**Option A — via l'éditeur SQL Supabase** : ouvrez **SQL Editor**, collez le contenu de `0001_schema.sql`, exécutez-le, puis faites de même avec `0002_rls_and_rpc.sql`.

**Option B — via la CLI Supabase** :
```bash
supabase link --project-ref <votre-project-ref>
supabase db push
```

### 3. Configurer l'authentification
- Dans **Authentication > Providers > Email** : activez le fournisseur e-mail.
- Si **Confirm email** est activé, l'utilisateur reçoit un e-mail de confirmation à l'inscription (l'application affiche un message dédié et demande de confirmer avant de se connecter). Pour un essai rapide, vous pouvez désactiver la confirmation d'e-mail.
- Le mot de passe oublié envoie un e-mail de réinitialisation géré par Supabase.

### 4. Renseigner `.env` et lancer
```dotenv
SUPABASE_URL=https://votre-projet.supabase.co
SUPABASE_ANON_KEY=votre_cle_publique_anon
```

```bash
flutter run --dart-define-from-file=.env
# ou sans fichier :
flutter run \
  --dart-define=SUPABASE_URL=https://votre-projet.supabase.co \
  --dart-define=SUPABASE_ANON_KEY=votre_cle_publique_anon
```

Au premier lancement réussi, l'application affiche « Mode Supabase », se connecte via Supabase Auth et synchronise les écritures. En cas de clé invalide, elle affiche un avertissement et bascule en mode local.

### Modèle de sécurité (RLS)
- **Profils** : chaque utilisateur ne lit et ne modifie que son propre profil (`id = auth.uid()`). Le profil est créé automatiquement par un trigger sur `auth.users`.
- **Boutiques** : visibles par leur propriétaire (`owner_id = auth.uid()`) ou par leurs membres (`shop_members`).
- **Toutes les tables métier** (`categories`, `products`, `stock_movements`, `sales`, `sale_items`, `payments`, `debts`, `debt_payments`, `customers`, `expense_categories`, `expenses`, `income_transactions`, `budgets`, `tontines`, `tontine_members`, `contributions`, `tontine_distributions`, `cash_sessions`) : isolation stricte par `shop_id` via `public.is_shop_member(shop_id)`.
- **Rôle `anon`** : aucun privilège sur les tables métier ni sur la RPC ; tout accès nécessite un JWT `authenticated`.
- **`sync_push_record`** : `SECURITY INVOKER` (la RLS s'applique avec le JWT de l'utilisateur), table choisie dans une liste blanche stricte, colonnes converties via `jsonb_populate_record`, aucun SQL dynamique construit à partir des données reçues.

---

## Architecture du projet

Architecture **feature-first** inspirée de la Clean Architecture, avec le pattern Repository et Riverpod pour l'injection de dépendances et l'état.

```text
lib/
├── main.dart                    # Bootstrap : AppServices.create() + ProviderScope
├── app.dart                     # MaterialApp.router, thème, localisations françaises
├── app_shell.dart               # Coque de navigation (barre basse / rail tablette)
├── core/
│   ├── app_services.dart        # Composition root (assemblage de tous les services)
│   ├── config/app_config.dart   # Lecture de SUPABASE_URL / SUPABASE_ANON_KEY
│   ├── constants/               # Types d'entités, moyens de paiement, statuts…
│   ├── database/                # Tables Drift, base SQLite, correspondances, enqueueur outbox
│   ├── errors/                  # Échecs métier typés et messages français
│   ├── network/                 # Connectivité, contrat SyncBackend, backend Supabase
│   ├── providers.dart           # Providers Riverpod (session, boutique active, streams…)
│   ├── router.dart              # GoRouter (redirections auth/onboarding, routes)
│   ├── services/                # Génération d'UUID, stockage sécurisé de clés/valeurs
│   ├── theme/                   # Couleurs et thème Material 3 (Poppins)
│   ├── utils/                   # Formats FCFA/dates, périodes, validateurs
│   └── widgets/                 # Composants réutilisables (états vide/erreur/chargement, dialogues…)
└── features/
    ├── assistant/               # Saisie intelligente Gemma 4 E2B (moteur local, extraction JSON, rapprochement)
    ├── auth/                    # Connexion, inscription, profil, boutiques (domaine/données/présentation)
    ├── products/                # Produits et catégories
    ├── inventory/               # Mouvements de stock, entrées/sorties/ajustements
    ├── sales/                   # POS, ventes, paiements, reçus
    ├── cash_register/           # Sessions de caisse et flux de trésorerie
    ├── expenses/                # Dépenses, recettes diverses, budgets
    ├── customers/               # Clients, dettes et remboursements
    ├── tontines/                # Tontines, membres, cotisations, distributions
    ├── reports/                 # Construction des rapports + ExportService (PDF/CSV)
    ├── dashboard/               # Statistiques du tableau de bord
    ├── synchronization/         # SyncService, LocalApplier, entités, écran de synchronisation
    └── more/                    # Menu, paramètres, profil
supabase/migrations/             # Schéma PostgreSQL + RLS + RPC de synchronisation
docs/                            # Dossier d'architecture, rapport de tests, notice de déploiement
test/                            # Tests unitaires, flux métier, moteur de sync, widgets, exports, IA locale
integration_test/                # Test d'intégration de bout en bout sur appareil
assets/fonts/                    # Poppins (Regular, SemiBold, Bold)
android/                         # Projet Android (applicationId com.caisestockexpress.app)
.env.example                     # Modèle de configuration Supabase (sans secret)
```

Chaque fonctionnalité est organisée en trois couches :
- `domain/` : entités et interfaces de dépôts (indépendantes de Flutter et de la base) ;
- `data/` : implémentations Drift/SQLite (+ Supabase pour l'auth et la sync) ;
- `presentation/` : pages et widgets Riverpod.

**Choix techniques** : Flutter, Material 3 (`material_ui`), Riverpod, GoRouter, Drift/SQLite, Supabase Flutter, connectivity_plus, fl_chart, `pdf`, `csv`, image_picker, share_plus, path_provider, flutter_secure_storage, uuid, crypto, intl, **`flutter_edge_ai` + `flutter_edge_ai_litertlm`** (moteur LiteRT-LM local pour Gemma 4 E2B, ex-`flutter_gemma`).

---

## Règles métier garanties

Ces règles sont vérifiées par les tests (`test/business_flow_test.dart`, `test/domain_calculators_test.dart`) :

| Notion | Définition |
|---|---|
| **Chiffre d'affaires** | Somme des totaux des ventes terminées uniquement (les ventes annulées sont exclues). |
| **Coût des marchandises vendues (COGS)** | Prix d'achat de chaque produit × quantité vendue (figé au moment de la vente). |
| **Marge brute** | Chiffre d'affaires − COGS. |
| **Bénéfice net** | Marge brute + recettes diverses − dépenses. |
| **Encaissements** | Montants encaissés sur les ventes + remboursements de crédits + recettes diverses. Ce n'est **ni** le chiffre d'affaires, **ni** le bénéfice. |
| **Trésorerie espèces** | Ventes encaissées en espèces − monnaie rendue + remboursements crédits en espèces + recettes espèces − dépenses espèces. |
| **Crédit accordé** | Total de la vente − montants payés immédiatement. |

Autres règles :
- Toute vente vérifie la disponibilité du stock ; en cas d'échec, aucune écriture n'est effectuée (transaction atomique).
- Une remise de ligne réduit le sous-total et le total ; la remise globale s'applique ensuite.
- Le stock ne change que par inventaire, vente ou annulation ; modifier un produit ne touche pas au stock.
- Une vente à crédit exige un client.
- Une dette ne peut pas être remboursée au-delà du restant dû ; elle passe « soldée » à zéro.
- L'annulation d'une vente à crédit est refusée dès qu'un remboursement existe (même si la dette est soldée).
- Les suppressions (produits, clients, dépenses, etc.) sont **logiques** (`deleted_at`) afin d'être propagées aux autres appareils ; les éléments supprimés sortent des calculs et des listes.
- Un budget est unique par catégorie de dépense (mise à jour sans doublon).
- Les échéances de tontine démarrent à la date de début de la tontine ou à la date d'adhésion du membre (la plus tardive des deux) ; une distribution ne peut pas dépasser la caisse disponible de la tontine.
- Numéro de reçu séquentiel par boutique et par jour : `V-AAAAMMJJ-0001`.

---

## Synchronisation offline-first

### Principe
1. **Écriture locale d'abord** : chaque opération métier écrit dans SQLite et, dans la **même transaction**, ajoute une opération dans la table `sync_queue` (outbox) avec un UUID généré côté client.
2. **Envoi (push)** : dès que le réseau est disponible, `SyncService` envoie les opérations en attente à la fonction RPC Supabase `sync_push_record(p_table, p_shop_id, p_record)`.
3. **Idempotence** : l'upsert serveur est basé sur l'UUID client ; rejouer une opération après une coupure réseau ne crée pas de doublon.
4. **Récupération (pull)** : ensuite, le client tire les nouveautés par entité, **parents avant enfants**, avec un curseur `updated_at` mémorisé (`last_pull:<entité>:<boutique>`).
5. **Application locale** : les enregistrements distants sont normalisés (dates UTC, booléens, nombres) et appliqués via une liste blanche de tables/colonnes.

### Gestion des erreurs et reprise
- **Erreur passagère** (réseau, serveur indisponible…) : l'opération reste `pending` avec un backoff exponentiel `5 s, 10 s, 20 s …` plafonné à 900 s ; le lot courant s'arrête et la récupération reprend au prochain cycle. L'opération et son payload ne sont **jamais supprimés**.
- **Erreur définitive** (RLS, validation, doublon) : l'opération passe `failed`, est conservée dans la file et peut être relancée manuellement (« Réessayer » depuis l'écran de synchronisation ou après correction des droits).
- **Reprise après arrêt brutal** : toute opération restée en `syncing` est remise `pending` au démarrage et avant chaque cycle.
- **Hors ligne** : aucun envoi ; au retour du réseau, une synchronisation est déclenchée automatiquement.
- Les opérations `synced` de plus de 7 jours sont purgées de la file locale.

### Conflits (dernière écriture gagnante)
- **À l'envoi** : si la ligne serveur a un `updated_at` strictement plus récent que le payload local, le serveur renvoie `{status: "conflict", record: <version serveur>}`. Le client applique la version serveur localement, marque l'opération `conflict` (`server_wins`) et conserve les deux payloads dans `sync_conflicts` (historique).
- **À la récupération** : si une opération locale est en attente pour la même entité :
  - version locale au moins aussi récente → conservée (le pull n'écrase pas) ;
  - version serveur plus récente → conflit `server_wins`, opérations locales en attente passées en `conflict`, versions archivées.
- **Sans opération en attente** : si la version locale est plus récente que la version distante, la version locale est conservée et le conflit est tracé (`local_kept`).
- Chaque conflit et chaque erreur alimentent le **journal de synchronisation** (`sync_logs`) consultable dans l'application.

### Tables synchronisées
`profiles`, `shops`, `shop_members`, `categories`, `products`, `stock_movements`, `sales`, `sale_items`, `payments`, `customers`, `debts`, `debt_payments`, `expense_categories`, `expenses`, `income_transactions`, `budgets`, `tontines`, `tontine_members`, `contributions`, `tontine_distributions`, `cash_sessions`.

Les données purement locales (file de synchronisation, conflits, journaux, curseurs, séquences de reçus, comptes locaux) ne sont pas synchronisées.

---

## Saisie intelligente (Gemma 4 E2B)

### Fonctionnement
1. L'utilisateur ouvre **Saisie rapide** et écrit une phrase en français (ou touche un exemple).
2. Le modèle local **Gemma 4 E2B** renvoie uniquement un objet JSON strict décrivant l'opération (intention + champs).
3. L'application valide ce JSON, rapproche les noms des produits/clients/catégories du catalogue local (correspondance floue insensible aux accents et au pluriel), calcule les totaux et les lignes.
4. Le **formulaire existant s'ouvre prérempli** avec un bandeau « Prérempli par la saisie intelligente — vérifiez avant d'enregistrer » : l'utilisateur corrige si besoin puis valide. Pour une vente, la caisse s'ouvre avec le panier, le client et l'acompte préremplis ; rien n'est encaissé sans validation.

### Intentions reconnues (v1)
| Phrase | Formulaire prérempli |
|---|---|
| « J'ai payé 5 000 FCFA de carburant » | **Dépense** (libellé, montant, catégorie rapprochée, moyen de paiement) |
| « J'ai reçu 10 000 FCFA d'apport par mobile money » | **Recette diverse** (source, catégorie, montant, moyen) |
| « Reçu 20 cartons de lait à 12 500 FCFA l'unité » | **Entrée de stock** (produit rapproché, quantité, coût unitaire en note) |
| « Awa a pris 3 savons à crédit, elle a donné 1 000 » | **Panier de la caisse** (lignes, client, acompte en espèces) |

Si un produit ou un client n'est pas reconnu, l'application prévient et propose d'ouvrir la caisse avec les éléments reconnus (ou de renoncer) ; elle ne crée jamais de produit ni de client automatiquement.

### Modèle et moteur
- **Gemma 4 E2B** (`litert-community/gemma-4-E2B-it-litert-lm`, fichier `gemma-4-E2B-it.litertlm`, 2 588 147 712 octets ≈ 2,59 Go, licence `apache-2.0`), installé depuis le **catalogue épinglé** du plugin (aucun jeton requis).
- Moteur **LiteRT-LM** via `flutter_edge_ai` 2.9.6 + `flutter_edge_ai_litertlm` 1.25.2 (ex-`flutter_gemma`). La bibliothèque native Android (`litertlm-android_arm64`) est téléchargée et vérifiée par SHA-256 au moment de la compilation (`flutter build`).
- Sortie **JSON structuré** (`ResponseFormat.jsonSchema`) avec repli par prompt si le moteur refusait le schéma ; schéma dans le dialecte supporté (types simples, toutes clés requises, `additionalProperties: false`).
- Décodage glouton (`topK: 1`), contexte 4096 tokens, réponse limitée à 480 tokens ; le modèle est fermé après chaque analyse pour libérer la mémoire.
- **Aucune donnée n'est envoyée** : ni la phrase, ni les noms de clients, ni les montants ne quittent le téléphone.

### Téléchargement et gestion du modèle
- Le modèle n'est **pas dans l'APK** : il est proposé **au premier appui sur « Saisie rapide »** (taille, Wi-Fi conseillé, ~3 Go libres), avec progression, annulation et reprise, ou différé (« Plus tard »).
- Une fois installé, il reste sur l'appareil et fonctionne **hors ligne** (mode local comme mode Supabase).
- *Gérer le modèle local* (icône réglages en haut de l'écran de saisie) permet de **supprimer** le modèle après confirmation ; il faudra le retélécharger pour réutiliser la fonction. Une désinstallation de l'app ou un « effacer les données » l'efface aussi.
- Appareils compatibles : **Android 11+ (minSdk 30), arm64-v8a**, 8 Go de RAM conseillés. L'émulateur x86_64 et les appareils non arm64 affichent un écran explicatif ; le reste de l'application reste inchangé.
- Tests : le pipeline complet (téléchargement simulé, analyse, préremplissage, enregistrement, suppression) est couvert par `test/quick_entry_test.dart` et `test/quick_entry_widget_test.dart` avec un backend simulé ; le modèle réel n'a pas pu être exécuté dans cet environnement (pas de téléphone arm64 physique), mais l'APK avec le moteur natif compile.

---

## Tests et qualité

```bash
flutter analyze          # 0 problème attendu
flutter test             # tests unitaires, métier, sync, widgets et exports
flutter test integration_test/app_test.dart   # sur appareil/émulateur Android connecté
```

Couverture actuelle :
- `test/core_unit_test.dart` : formats FCFA/dates, périodes, validateurs, constantes métier.
- `test/domain_calculators_test.dart` : calculs financiers, échéances de tontines (quotidien, hebdomadaire, mensuel, borne de fin).
- `test/business_flow_test.dart` : flux métier complets sur SQLite en mémoire (produits/inventaire, ventes/remboursements/annulations, sessions de caisse, CA/encaissements/bénéfice, budgets, dépenses, tontines, auth locale).
- `test/sync_engine_test.dart` : outbox, envoi idempotent, hors-ligne, backoff exponentiel, erreurs définitives + relance, conflits à l'envoi et au pull, curseurs incrémentaux, reprise `syncing`, mode local, payload JSON.
- `test/export_service_test.dart` : génération réelle des PDF (reçu, rapport) et du CSV (BOM UTF-8, `;`, accents, montants).
- `test/quick_entry_test.dart` : schéma JSON (validé dans le dialecte flutter_edge_ai), prompt, parsing des réponses du modèle (dépense, recette, stock, vente, cas d'erreur), rapprochement flou (accents, pluriels, fautes, ambiguïté) et résolution catalogue.
- `test/quick_entry_widget_test.dart` : saisie intelligente avec backend simulé — appareil non compatible, téléchargement avec progression puis suppression, préremplissage et enregistrement d'une dépense, d'une recette, d'une entrée de stock, vente à crédit préremplie jusqu'à la validation en caisse, phrase incomprise, client inconnu.
- `test/app_widget_test.dart` : parcours UI inscription → onboarding → tableau de bord → navigation, création de produit via formulaire, vente comptant depuis le POS, déconnexion.
- `integration_test/app_test.dart` : parcours complet sur appareil (mêmes étapes + vérifications en base). Sur l'émulateur x86_64, la saisie intelligente affiche son écran « indisponible » (comportement attendu).

---

## Compilation Android (APK)

```bash
# APK de débogage (mode local)
flutter build apk --debug

# APK de débogage avec Supabase
flutter build apk --debug --dart-define-from-file=.env
```

L'APK est généré dans `build/app/outputs/flutter-apk/app-debug.apk` et peut être installé sur un appareil Android (`adb install ...`).

Configuration Android :
- `applicationId` / `namespace` : `com.caisestockexpress.app` ;
- nom affiché : **Caisse & Stock Express** ;
- permissions : `INTERNET`, `ACCESS_NETWORK_STATE` ;
- `minSdk` **30** (Android 11+, requis par le moteur LiteRT-LM de Gemma 4 E2B), `targetSdk` / `compileSdk` 36 (valeurs du plugin Flutter) ;
- polices Poppins embarquées dans `assets/fonts/` (aucun téléchargement de police au runtime).

Pour une diffusion sur le Play Store, créez une **release signée** avec votre propre keystore :
```bash
flutter build apk --release --dart-define-from-file=.env
# ou app bundle :
flutter build appbundle --release --dart-define-from-file=.env
```
La configuration `release` actuelle utilise la signature de débogage à titre provisoire : remplacez-la par votre configuration de signature avant publication.

---

## Ce qui nécessite une configuration externe

L'application est **entièrement fonctionnelle sans backend** en mode local. Pour activer la synchronisation multi-appareils et l'authentification en ligne, il faut fournir :

| Élément | Où le renseigner | Remarque |
|---|---|---|
| `SUPABASE_URL` | `.env` / `--dart-define` | URL de **votre** projet Supabase. Aucune valeur réelle n'est fournie dans ce dépôt. |
| `SUPABASE_ANON_KEY` | `.env` / `--dart-define` | Clé publique `anon` / `publishable` uniquement. Jamais `service_role`. |
| Schéma + RLS + RPC | `supabase/migrations/0001_schema.sql` puis `0002_rls_and_rpc.sql` | À exécuter dans votre projet (SQL Editor ou `supabase db push`). |
| Fournisseur Email | Dashboard Supabase > Authentication | Activer Email ; configurer « Confirm email » et le SMTP si nécessaire pour les e-mails de confirmation / réinitialisation. |
| Signature release Android | `android/app/build.gradle.kts` + keystore | Uniquement pour publier sur le Play Store (l'APK debug fonctionne tel quel). |
| Modèle Gemma 4 E2B (optionnel) | Téléchargé à la demande par l'utilisateur depuis le catalogue Hugging Face épinglé du plugin | ~2,59 Go, sans clé. Pour la production, un miroir sur votre stockage/CDN est recommandé pour la fiabilité ; l'application utilise pour l'instant l'URL du catalogue. |

Aucune clé, aucun secret et aucun identifiant de projet Supabase réel ne sont présents dans le code ou dans ce dépôt (`.env.example` ne contient que des valeurs d'exemple).

---

## Limites connues

- **Photos de produits** : l'image choisie est copiée dans le stockage local de l'appareil et son chemin est enregistré (`image_path`). Le fichier image lui-même n'est **pas** téléversé vers Supabase Storage : la photo n'est donc pas visible sur un autre appareil (le produit et ses autres champs le sont).
- **Numérotation des reçus** : la séquence `V-AAAAMMJJ-0001` est locale à chaque appareil. Deux appareils vendant le même jour hors ligne peuvent générer le même numéro de reçu ; il n'y a pas de contrainte d'unicité serveur sur `receipt_number` (pour ne pas bloquer la synchronisation). Le nom du client et l'UUID de la vente restent, eux, uniques.
- **Mode local** : les comptes et les données restent sur l'appareil ; la réinitialisation de mot de passe locale s'adresse à un usage personnel mono-appareil et ne constitue pas une protection multi-utilisateur (toute personne ayant accès physique à l'appareil peut accéder aux fichiers de l'application).
- **Collaboration multi-utilisateurs** : le schéma et les politiques RLS gèrent déjà les membres de boutique (`shop_members`), mais l'interface actuelle permet surtout de gérer ses propres boutiques (propriétaire) ; l'invitation d'autres utilisateurs n'est pas encore exposée dans l'UI.
- **Synchronisation** : elle est déclenchée au démarrage, après écriture, au retour du réseau et toutes les 60 s (pas de Realtime Supabase). Le pull est limité à 200 lignes par page et 40 pages par entité et par cycle.
- **Date de dernière écriture** : la résolution des conflits (LWW) utilise l'horodatage UTC fourni par l'appareil ; un appareil dont l'horloge est fortement décalée peut voir ses modifications perdre un conflit.
- **Tontines** : les cotisations/distributions sont saisies manuellement par l'utilisateur (pas de prélèvement automatique).
- **Saisie intelligente (Gemma 4 E2B)** :
  - le modèle (~2,59 Go) n'est pas embarqué dans l'APK : un téléchargement unique est nécessaire, Wi-Fi conseillé ; l'URL provient du catalogue Hugging Face épinglé du plugin (pas encore de miroir/CDN configurable) ;
  - fonction réservée à **Android 11+ arm64** ; l'émulateur x86_64 ne peut pas exécuter LiteRT-LM et affiche un écran « indisponible » ;
  - **une phrase = une opération** ; le modèle peut se tromper ou mal interpréter une phrase ambiguë — le formulaire s'ouvre toujours en brouillon à confirmer, aucune écriture automatique, aucune création automatique de produit/client ;
  - l'exactitude en conditions réelles sur un téléphone arm64 (temps de réponse, qualité d'extraction en français) reste à valider sur un appareil physique : dans cet environnement, seuls le pipeline avec backend simulé et la compilation native ont été vérifiés ;
  - v1 limitée au texte (pas de dictée vocale ni de lecture de reçus par photo) ; le coût unitaire d'une entrée de stock est reporté dans la note du mouvement, sans modifier automatiquement le prix d'achat du produit.
