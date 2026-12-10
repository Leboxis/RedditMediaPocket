# Contribuer

Merci de lire ces quelques règles avant d'ouvrir une branche. Le dépôt contient
deux projets distincts, qui se testent séparément.

## Structure

| Chemin | Rôle | Tests |
|---|---|---|
| `App/` | application SwiftUI (iPhone, iOS 26+) | compilation et essai manuel sur simulateur |
| `Sources/MediaCore/` | logique pure sans interface : flux, parseurs, politiques, modèles serveur, clients HTTP, Keychain | `Tests/MediaCoreTests`, `swift test` |
| `backend/` | Worker Cloudflare + D1 | `backend/test`, `npm test` |
| `docs/` | notes de conception et pistes | — |

## Construire et vérifier

```bash
# Logique partagée et générateur de source LiveContainer
swift test
python3 -m unittest discover -s scripts -p 'test_*.py'

# Worker (Node 22)
cd backend && npm ci && npm run typecheck && npm test

# Application iOS : compilation seule (macOS avec Xcode 26 et xcodegen).
# Le comportement de l'app est testé dans MediaCore (logique pure) ; les tests
# de l'app sur simulateur ont été supprimés, trop lents pour leur apport.
python3 scripts/make_icon.py && xcodegen generate
xcodebuild build -project RedditMediaPocket.xcodeproj -scheme RedditMediaPocket \
  -destination 'generic/platform=iOS' -derivedDataPath build CODE_SIGNING_ALLOWED=NO
```

La CI exécute ces vérifications et conditionne la publication de l'IPA au succès
des tests, y compris sur `main`. Un test qui ne passe pas bloque la release.

## Conventions de code

- Commentaires, libellés et messages en **français** dans le code et l'interface ;
  les identifiants publics de l'API restent en anglais quand ils sont imposés.
- Toute chaîne visible passe par `L("français", "english")` : jamais de texte en dur.
- Aucune valeur visuelle littérale dans une vue : couleurs, espacements et rayons
  passent par `DS` (`App/DesignSystem.swift`).
- Un secret ne va jamais dans `UserDefaults` : `KeychainStore` ou `@SecretStorage`.
- Les journaux ne contiennent ni cookie, ni jeton, ni lien privé
  (`LogDiagnostics.sanitize` s'en charge ; ne le contourne pas).
- `.editorconfig` et `.swift-format` décrivent le style attendu ; ils ne sont pas
  encore appliqués automatiquement. Ne reformate pas un fichier que tu ne
  modifies pas.

## Commits et branches

- Messages en anglais, au format conventionnel : `feat(...)`, `fix(...)`,
  `docs:`, `ci:`, `refactor:`.
- Une branche par sujet, une intention par commit.
- Une PR décrit **ce qui change**, **comment c'est vérifié** et **ce qui reste**.

## Mise à jour du backend

- Le schéma évolue par **migration** : ajouter `backend/migrations/000N_....sql`,
  ne jamais modifier une migration déjà appliquée.
- `schema.sql` ne sert qu'à créer une base neuve.
- Toute route protégée passe par `verifierCle` ; toute donnée sensible stockée
  en base est chiffrée ou n'est pas stockée.

## Publier une version

1. Remplacer le contenu de `RELEASE_NOTES.md` par les notes de la version à venir.
2. Ajouter la même entrée en tête de `CHANGELOG.md`.
3. Pousser sur `main` : la CI construit l'IPA, l'attache à une release
   `v0.2.<numéro de build>` et utilise `RELEASE_NOTES.md` comme description.

## Signaler un problème

Utilise le modèle « Rapport de bug ». Pour une source qui casse (Reddit, X,
TikTok, Instagram, RedGifs ou X-Fetish), joins le message exact du journal
(onglet **Activité**) : c'est lui qui distingue une panne de source d'un bug de
l'app.
