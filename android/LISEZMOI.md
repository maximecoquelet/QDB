# Application Android (APK) de QDB

L'APK est un **emballage Android du site** `https://serre-devis.netlify.app`
(Trusted Web Activity, outil Bubblewrap de Google). Il affiche le site en
plein écran : **chaque mise en ligne du site est immédiatement dans l'APK**,
sans réinstallation. On ne refabrique l'APK que pour changer son nom, son
icône, ses couleurs ou l'adresse du site (`twa-manifest.json`).

## Fabrication

Action GitHub **« APK Android »** (`.github/workflows/apk.yml`) :
- automatiquement quand `android/` ou l'action change sur la branche principale ;
- à la demande : onglet **Actions** → « APK Android » → **Run workflow**.

L'APK signé est publié dans les **Releases** du dépôt (`apk-v1.0.<n>`) et
reste disponible 30 jours dans l'exécution (« Artifacts »).

## Clé de signature

Deux secrets du dépôt (Settings → Secrets and variables → Actions) :

| Secret | Contenu |
|---|---|
| `ANDROID_KEYSTORE_B64` | fichier `serre-qdb.keystore` encodé en base64 (alias `serre-qdb`) |
| `ANDROID_KEYSTORE_PASSWORD` | mot de passe de la clé |

**Garder une copie de la clé et du mot de passe hors de GitHub** (coffre
du cabinet). Sans elle, on ne peut plus publier de mise à jour de l'APK
déjà installé sur les téléphones.

Sans ces secrets, l'action fabrique un **APK de test** signé avec une clé
provisoire (dans « Artifacts » seulement, pas de Release) : il s'installe,
mais s'affiche avec une barre d'adresse et ne pourra pas être mis à jour.

## Plein écran (sans barre d'adresse)

Le site publie `/.well-known/assetlinks.json`, qui déclare l'empreinte
SHA-256 de la clé officielle :
`EA:9E:1A:1E:A4:0E:07:F6:60:FF:81:2A:65:63:CD:9E:9A:D9:5B:D3:65:06:2E:74:CF:C0:F4:A1:8D:D9:54:26`.
Si la clé change, mettre à jour ce fichier.

## Historique

- 01/01/2027 : secrets de la clé officielle enregistrés dans le dépôt ; première fabrication officielle.
