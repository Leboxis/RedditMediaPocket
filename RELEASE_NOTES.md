Sécurité des secrets, sessions isolées et tests du serveur.

- **Le token kDrive quitte les réglages.** Il est désormais gardé dans le
  Keychain, comme la clé API : plus de jeton d'accès dans un plist lisible par
  une sauvegarde ou un outil de diagnostic. La valeur existante est reprise une
  fois puis effacée des réglages ordinaires.
- **Adresse du serveur réglable.** Le Worker n'est plus figé dans le code :
  Réglages → Serveur permet de saisir son propre déploiement (HTTPS exigé) et
  affiche l'adresse réellement utilisée. Une installation n'envoie plus ses
  comptes suivis et ses cookies vers le serveur de quelqu'un d'autre.
- **Reddit a son propre magasin WebKit.** Ses cookies ne partagent plus le
  magasin par défaut de l'app ; ils y sont repris une fois au premier lancement
  pour que la session survive à la mise à jour.
- **Sessions chiffrées au repos.** Le Worker chiffre les cookies en AES-GCM avec
  une clé dérivée de `API_KEY` : une copie de la base D1 ne suffit plus à
  retrouver les connexions. Les lignes existantes restent lisibles et sont
  rechiffrées au prochain envoi.
- **API du Worker durcie.** Comparaison de clé à temps constant, dix essais
  par minute et par adresse, et plus aucune origine CORS autorisée par défaut
  (le `*` laissait une page web appeler l'API avec la clé de l'utilisateur).
- **Migrations de base et tests du Worker.** `migrations/0001_initial.sql` et
  `npm run db:migrate` remplacent l'application manuelle du schéma. Dix-neuf
  tests couvrent l'authentification, la validation, le chiffrement et les
  routes, et la CI les exécute.
- **Transferts arrêtés proprement en arrière-plan.** Quand l'app passe en
  arrière-plan, iOS laisse maintenant le temps d'annuler le parcours et de
  nettoyer les fichiers partiels au lieu de couper au milieu d'une écriture.
- **Tests de l'app élargis.** Tri et filtre de galerie, index de recherche,
  normalisation de l'adresse serveur. La CI exécute aussi les tests iOS sur
  `main` et bloque la publication en cas d'échec.
- **Manifeste de confidentialité** (`PrivacyInfo.xcprivacy`) et documentation de
  contribution : `CONTRIBUTING.md`, modèles de PR et de rapport de bug.
