# Notice de déploiement — Caisse & Stock Express

## 1. Prérequis

- **Flutter stable 3.50.x** et **Dart 3.14.x** (`flutter --version`).
- **Android Studio** (ou SDK Android en ligne de commande) : SDK Platform 36, Build-Tools, **NDK 28.x** et **CMake 3.22.1** (utilisés par le moteur natif LiteRT-LM), JDK 17+.
- Un émulateur Android **API 30+** ou un téléphone Android **11+ arm64** (8 Go de RAM conseillés pour l'IA locale).
- Optionnel : un projet **Supabase** (gratuit) pour l'authentification en ligne et la synchronisation multi-appareils. Sans configuration, l'application fonctionne en **mode local autonome**.

## 2. Installation et lancement

```bash
flutter pub get

# Mode local autonome (aucune clé requise)
flutter run

# Mode Supabase : créer .env à partir de .env.example puis
flutter run --dart-define-from-file=.env
```

## 3. Configuration des variables d'environnement et de l'API

1. Copier `.env.example` vers `.env` (ignoré par Git) et renseigner :
   ```dotenv
   SUPABASE_URL=https://<votre-project-ref>.supabase.co
   SUPABASE_ANON_KEY=<clé anon / publishable>
   ```
   Ne jamais utiliser la clé `service_role` dans l'application.
2. Dans le tableau de bord Supabase → **SQL Editor**, exécuter dans l'ordre :
   1. `supabase/migrations/0001_schema.sql` (21 tables, index, triggers de profil) ;
   2. `supabase/migrations/0002_rls_and_rpc.sql` (RLS, grants, RPC `sync_push_record`).
   Alternative CLI : `supabase link --project-ref <ref>` puis `supabase db push`.
3. **Authentication → Providers → Email** : activer le fournisseur e-mail ; configurer « Confirm email » et le SMTP selon besoin.
4. Relancer avec `--dart-define-from-file=.env` : l'application affiche « Mode Supabase » et synchronise les écritures.

## 4. Génération des livrables Android

```bash
# APK de débogage (test / démonstration)
flutter build apk --debug
# → build/app/outputs/flutter-apk/app-debug.apk

# APK / App Bundle de production (avec Supabase)
flutter build apk --release --dart-define-from-file=.env
flutter build appbundle --release --dart-define-from-file=.env
```

> Le build télécharge et vérifie la bibliothèque native `litertlm-android_arm64` (moteur IA local, mise en cache dans `~/.cache/litertlm_dart`). Le modèle Gemma 4 E2B (~2,59 Go) n'est **pas** embarqué dans l'APK.

### Signature de l'application (keystore)

La configuration `release` utilise provisoirement la signature de debug. Pour publier :

```bash
keytool -genkey -v -keystore ~/caisse-stock-release.jks -keyalg RSA -keysize 2048 \
  -validity 10000 -alias caisse_stock
```

Créer `android/key.properties` (à ne pas committer) :

```properties
storePassword=<mot_de_passe>
keyPassword=<mot_de_passe>
keyAlias=caisse_stock
storeFile=/chemin/absolu/vers/caisse-stock-release.jks
```

Puis dans `android/app/build.gradle.kts`, créer un `signingConfigs.release` à partir de ces propriétés et l'affecter au `buildTypes.release` (remplacer `signingConfig = signingConfigs.getByName("debug")`).

### Déploiement du backend

Le backend est le projet Supabase configuré à l'étape 3 (aucun serveur supplémentaire). Les migrations SQL constituent le déploiement ; `notify pgrst, 'reload schema'` est exécuté par la migration 0002.

### Installation sur terminal

```bash
adb install -r build/app/outputs/flutter-apk/app-debug.apk
# ou transférer l'APK sur le téléphone et l'ouvrir (autoriser les sources inconnues)
```

## 5. Fonction IA locale (Gemma 4 E2B)

- Compatible uniquement avec **Android 11+ (minSdk 30), arm64-v8a** ; l'émulateur x86_64 affiche un écran « indisponible » (l'application reste utilisable).
- Au premier appui sur **Saisie rapide**, l'utilisateur télécharge le modèle (~2,6 Go, Wi-Fi conseillé, ~3 Go libres) depuis le catalogue Hugging Face épinglé du plugin (`litert-community/gemma-4-E2B-it-litert-lm`, licence `apache-2.0`, sans jeton). Progression, annulation, reprise ; suppression possible dans « Gérer le modèle local ».
- Aucune clé API ni compte n'est nécessaire ; tout fonctionne hors ligne ensuite. Pour la production, un miroir du fichier sur votre stockage/CDN est recommandé (l'URL du catalogue est actuellement utilisée).

## 6. Résolution des problèmes courants

| Problème | Cause / solution |
|---|---|
| L'app démarre en « Mode local » malgré `.env` | Variables absentes ou clés invalides : vérifier `.env`, relancer avec `--dart-define-from-file=.env` ; un bandeau d'avertissement s'affiche en cas d'échec Supabase |
| Erreurs `401` / `42501` à la synchronisation | Migrations non exécutées ou dans le mauvais ordre ; JWT expiré (se reconnecter) ; politique RLS non appliquée |
| Build Android : licence non acceptée | `flutter doctor --android-licenses` puis accepter ; vérifier `android/local.properties` (`sdk.dir`, `flutter.sdk`) |
| Avertissement KGP `share_plus` | Avertissement non bloquant du plugin ; mise à jour dès qu'une version compatible est disponible |
| Erreur de build liée aux Native Assets / NDK | Installer NDK 28.x et CMake 3.22.1 via le SDK Manager ; relancer `flutter clean && flutter pub get` |
| « Saisie intelligente indisponible » | Appareil non arm64 (émulateur x86_64) ou Android < 11 : utiliser un téléphone Android 11+ arm64 |
| Téléchargement du modèle échoué | Vérifier le Wi-Fi et l'espace libre (≥ 3 Go), relancer depuis l'écran de saisie |
| Réinitialisation de mot de passe locale | En mode local, elle s'adresse à un usage personnel mono-appareil (les données restent sur le téléphone) |
| Données à réinitialiser en développement | Effacer les données de l'app ou désinstaller (`adb uninstall com.caisestockexpress.app`) |
