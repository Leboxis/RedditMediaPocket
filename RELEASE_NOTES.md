Suivis : ajout par lot vérifié, aperçu X et TikTok, recherche et sélection.

- **Ajouter plusieurs comptes d'un coup.** La feuille d'ajout accepte un pseudo
  par ligne ou plusieurs séparés par des virgules, et rend un bilan : ajoutés,
  déjà suivis, refusés. Les refusés restent dans le champ avec le message exact
  de la plateforme.
- **Comptes vérifiés à l'ajout.** Avec la session ouverte, X résout chaque
  compte par `UserByScreenName` et TikTok par sa page profil : un compte
  introuvable, suspendu ou protégé est refusé au lieu d'être enregistré, et le
  pseudo garde la casse de la plateforme. Sans session, seul le format est
  contrôlé, et l'interface l'annonce.
- **Comptes Reddit ajoutés à la main.** Un compte absent de la liste d'amis
  reste suivi après rechargement et après réinstallation : il est mémorisé à
  part et synchronisé avec le serveur.
- **Aperçu des comptes X et TikTok.** Toucher un compte montre ses médias
  récents avant tout téléchargement, comme pour Reddit.
- **Vidéos illustrées dans l'aperçu.** Les vidéos affichent désormais la
  vignette publiée par la plateforme au lieu d'un « Aperçu indisponible » ; la
  lecture au toucher ne change pas.
- **Recherche, filtres et tri.** Recherche sans distinction de casse ni
  d'accent, filtres « sans la coche », « jamais lancés », « absents de kDrive »,
  ordre « Téléchargés récemment » et compteur de comptes affichés.
- **Sélection multiple.** Marquer, retirer la coche ou supprimer plusieurs
  comptes d'un geste.

Les filtres et le tri sont couverts par `swift test` ; la vérification en ligne
et l'aperçu X/TikTok demandent un essai sur iPhone, sessions ouvertes.
