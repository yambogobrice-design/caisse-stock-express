# Dossier d'architecture et de choix technologiques — Caisse & Stock Express

## 1. Besoin et périmètre fonctionnel

Les petits commerçants (boutiques, supérettes, vendeurs de quartier) gèrent leur activité avec un cahier : ventes à crédit oubliées, stock inconnu, caisse et bénéfice confondus, dépenses non suivies, tontines peu lisibles. L'application **Caisse & Stock Express** répond à ce besoin sur Android, en français, avec des montants en FCFA, et **fonctionne sans Internet** (les réseaux sont intermittents et coûteux).

### User stories principales
- En tant que commerçant, je veux **encaisser une vente** (espèces, Mobile Money, mixte, crédit), imprimer/partager un reçu et suivre mon stock, même hors ligne.
- Je veux **gérer mes produits, catégories et mouvements de stock** sans risque d'inventaire faux.
- Je veux **suivre mes dépenses, recettes et budgets** et connaître mon **bénéfice réel**, distinct du chiffre d'affaires et des encaissements.
- Je veux **suivre mes clients et leurs crédits**, enregistrer des remboursements partiels.
- Je veux **gérer mes tontines** (membres, cotisations, distributions).
- Je veux **exporter mes rapports** (PDF/CSV) et **synchroniser** mes données entre plusieurs appareils via Supabase quand Internet est disponible.
- Je veux **saisir une opération en une phrase** (« Awa a pris 3 savons à crédit, elle a donné 1 000 ») et obtenir un formulaire prérempli, sans envoyer mes données sur Internet.

### Cas d'utilisation
S'inscrire / se connecter → créer sa boutique → gérer produits/stock → vendre (POS) → encaisser → gérer dépenses/recettes/budgets → clients/crédits → tontines → rapports → synchroniser → saisie intelligente locale.

## 2. Architecture applicative

Organisation **feature-first** inspirée de la Clean Architecture, avec le patron **Repository** et **Riverpod** pour l'injection de dépendances et l'état.

```
présentation (pages/widgets Riverpod)
   ↓ providers / contrôleurs
domaine (entités, interfaces de dépôts, calculs métier purs)
   ↓ implémentations
données (Drift/SQLite, Supabase, SyncService, ExportService, backend IA local)
```

- `lib/core/` : configuration, base Drift (27 tables), thème clair/sombre, router GoRouter, providers, services transversaux (UUID, stockage sécurisé, connectivité), widgets réutilisables.
- `lib/features/<domaine>/` : `auth`, `assistant` (IA locale), `products`, `inventory`, `sales`, `cash_register`, `expenses`, `customers`, `tontines`, `reports`, `dashboard`, `synchronization`, `more` — chacun en `domain/`, `data/`, `presentation/`.
- `AppServices` (composition root) assemble les implémentations ; `ProviderScope` les expose aux widgets.
- **Écriture locale d'abord** : chaque opération métier écrit dans SQLite et enfile une opération dans l'outbox `sync_queue` dans la même transaction ; `SyncService` pousse vers Supabase puis tire les nouveautés (curseurs `updated_at`).

### Schéma de composants (synchronisation)
`UI → Repository (Drift) → sync_queue → SyncService → SyncBackend (SupabaseSyncBackend ou Fake en test) → RPC sync_push_record / PostgREST → LocalApplier → Drift` ; conflits LWW journalisés dans `sync_conflicts` et `sync_logs`.

## 3. Comparatif et choix techniques

| Sujet | Alternatives | Choix retenu et justification |
|---|---|---|
| Gestion d'état | Provider, Bloc, GetX, Riverpod | **Riverpod** : typé, testable, indépendant du `BuildContext`, surcharge facile dans les tests (`overrideWithValue`), `StreamProvider`/`FutureProvider`/`Notifier` adaptés aux flux Drift. |
| Navigation | Navigator 2.0 brut, go_router | **go_router** : routes déclaratives, redirections centralisées (splash → auth → onboarding → coque), `ShellRoute` pour la barre de navigation/rail adaptatif. |
| API / HTTP | `http`, `dio`, client REST maison | **`supabase_flutter`** (Auth + PostgREST + RPC) : API REST auto-hébergeable, sécurité RLS par utilisateur/boutique, moins de code serveur à maintenir ; **le client n'embarque que la clé `anon`/publishable**, jamais `service_role`. Sérialisation JSON explicite via `toJson()`/mappers (pas de code généré `freezed` pour limiter les dépendances). |
| Persistance locale | sqflite, hive, shared_preferences | **Drift (SQLite)** : requêtes typées, transactions, streams réactifs, migrations versionnées, adapté aux données relationnelles (ventes, stock, dettes). `flutter_secure_storage` pour la session/clés. |
| Service terminal | camera, geolocator, sensors, notifications | **`image_picker`** (photo produit depuis la galerie), **SQLite/Drift** (stockage local), **`flutter_secure_storage`** (Keystore/Keychain), **`connectivity_plus`** (état réseau), **`share_plus`** + `path_provider` (partage des rapports). |
| IA locale | API cloud (OpenAI…), Gemini Nano | **Gemma 4 E2B + LiteRT-LM** (`flutter_edge_ai` + `flutter_edge_ai_litertlm`) : aucune clé API, aucune donnée envoyée, fonctionne hors ligne ; sortie JSON structurée contrôlée par schéma. |
| Thème | Thème unique | **Material 3 clair + sombre** (`ColorScheme.fromSeed`), préférence persistée (`theme_mode`), bascule dans Paramètres ; mise en page adaptative (barre basse < 900 px, rail ≥ 900 px). |
| Tests | — | `flutter_test` (unitaires, widgets), `integration_test` sur émulateur/appareil, backend de synchronisation et backend IA simulés. |

## 4. Modèle de données

- **27 tables Drift** locales : profils, boutiques, membres, catégories produits, produits, mouvements de stock, ventes, lignes de vente, paiements, clients, dettes, remboursements, catégories de dépenses, dépenses, recettes diverses, budgets, tontines, membres de tontine, cotisations, distributions, sessions de caisse + tables locales (`sync_queue`, `sync_conflicts`, `sync_logs`, `sync_metadata`, comptes locaux, séquences de reçus, réglages).
- **21 tables PostgreSQL** synchronisées (mêmes noms en `snake_case`), clés UUID générées côté client, `timestamptz` UTC, montants `bigint` FCFA, suppression logique `deleted_at`, clés étrangères et index `updated_at`.
- Règles métier calculées dans `domain/` (testées) : CA = ventes terminées, COGS = prix d'achat × quantité vendue, bénéfice net = marge brute + recettes − dépenses, encaissements ≠ CA, stock modifié uniquement par inventaire/vente/annulation.

## 5. API REST et endpoints

Backend : **Supabase** (PostgreSQL + PostgREST + Auth + RPC). Les migrations sont dans `supabase/migrations/0001_schema.sql` et `0002_rls_and_rpc.sql`.

| Méthode / endpoint | Usage | Sécurité |
|---|---|---|
| `POST /auth/v1/signup` | Inscription (email, mot de passe, `data: {full_name, phone}`) | Clé publishable ; trigger `handle_new_user` crée le profil |
| `POST /auth/v1/token?grant_type=password` | Connexion, JWT | Clé publishable |
| `POST /auth/v1/recover` | Réinitialisation du mot de passe par e-mail | Clé publishable |
| `PUT /auth/v1/user` | Modification du profil (déclenche `handle_user_updated`) | JWT utilisateur |
| `GET /rest/v1/<table>?select=*&shop_id=eq.<id>&updated_at=gt.<curseur>&order=updated_at.asc&limit=200` | Pull incrémental des entités d'une boutique (`profiles`, `shops`, `shop_members` filtrés par utilisateur) | RLS `authenticated` + `is_shop_member(shop_id)` |
| `POST /rest/v1/rpc/sync_push_record` | Push idempotent d'un enregistrement : `{ p_table, p_shop_id, p_record }` | `SECURITY INVOKER`, whitelist de 21 tables, contrôle d'appartenance explicite (42501), LWW sur `updated_at` |

Réponse de `sync_push_record` : `{"status":"applied","record":{...}}` ou `{"status":"conflict","record":{...}}` (version serveur plus récente conservée, historique client dans `sync_conflicts`). Erreurs : `42501` accès refusé, `23514` donnée invalide ; le client applique un backoff exponentiel (5 s → 900 s) sur les erreurs réseau et marque `failed` les erreurs définitives. Détail de la politique RLS : chaque utilisateur ne lit/modifie que son profil, ses boutiques et les données des boutiques dont il est membre ; rôle `anon` sans privilège.

## 6. Permissions Android

- `INTERNET`, `ACCESS_NETWORK_STATE` (Supabase, connectivité, téléchargement du modèle IA optionnel).
- `image_picker` : sélection galerie (aucune permission stockage requise sur Android récent ; erreur/permission refusée gérée par message).
- `minSdk 30` (Android 11+) requis par le moteur IA local LiteRT-LM ; `targetSdk/compileSdk 36`.
- Aucune permission dangereuse (localisation, contacts, micro) n'est demandée.

## 7. Sécurité, performances, erreurs

- **Secrets** : `.env` / `--dart-define` jamais commités (`.gitignore`) ; seule la clé publique Supabase est utilisée ; session en `flutter_secure_storage` (Keystore Android) en mode Supabase ; mots de passe locaux salés et hachés PBKDF2-HMAC-SHA256 (12 000 itérations) en mode autonome.
- **Sécurité serveur** : RLS activée sur les 21 tables, `revoke` sur `anon`, RPC en `SECURITY INVOKER`, aucun SQL dynamique construit à partir des données client (tables validées par liste blanche, colonnes `%I`).
- **Performance** : index sur `shop_id`/`updated_at`, streams ciblés, pull par pages de 200, modèle IA fermé après chaque analyse, APK sans modèle embarqué (téléchargé à la demande).
- **Erreurs** : hiérarchie `AppFailure` avec messages français ; états `loading`/`error`/`empty` systématiques ; SnackBars et dialogues de confirmation pour les actions destructives ; file de synchronisation jamais supprimée avant confirmation serveur.

## 8. Usage d'outils d'IA générative (déclaration)

Conformément aux consignes, l'équipe déclare l'usage d'outils d'assistance au développement (génération de code et de documentation) ; chaque membre doit être capable d'expliquer le code produit. L'application intègre par ailleurs une fonction d'IA **locale** (Gemma 4 E2B, optionnelle), clairement distincte : elle ne fait qu'extraire un brouillon de formulaire, toujours validé par l'utilisateur.
