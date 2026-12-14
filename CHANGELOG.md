# Journal des versions

Chaque version livrée figure ici, la plus récente en premier. Les notes de la
version à venir vivent dans `RELEASE_NOTES.md`, que la CI utilise comme
description de release.

## Suivis : vérification, aperçu, recherche et sélection

- **Ajout par lot et vérification du compte.** Une feuille remplace l'alerte
  d'un seul pseudo : plusieurs comptes par ligne ou séparés par des virgules,
  avec un bilan « ajoutés / déjà suivis / refusés ». Quand la session est
  ouverte, chaque compte X est résolu par `UserByScreenName`
  (`XTwitterAccount.parse`) et chaque compte TikTok par sa page profil : un
  compte introuvable, suspendu ou protégé est refusé avec son message, et le
  pseudo est retenu tel que la plateforme l'écrit. Sans session, seul le format
  est contrôlé et l'interface le dit.
- **Comptes Reddit ajoutés à la main.** Un compte absent de la liste d'amis
  peut être suivi : il est mémorisé à part (`following.reddit.manuels`), fusionné
  à chaque lecture de la liste distante (`SuiviStore.enregistrerListeDistante`)
  et synchronisé avec le serveur (`suivisManuelsReddit`). Le bouton `+` existait
  seulement pour X et TikTok.
- **Aperçu des comptes X et TikTok.** Toucher un compte ouvre ses médias récents
  (`FollowingPostsPreview`) au lieu de ne proposer que le téléchargement :
  première page du fil `/media` pour X, publications du profil ou première page
  `item_list` pour TikTok. Rien n'entre dans la collection avant le bouton de
  téléchargement.
- **Recherche, filtre, tri et compteur.** Recherche sur le pseudo (casse et
  accents ignorés), filtres « sans la coche », « jamais lancés » et « absents de
  kDrive », ordre « Téléchargés récemment », et une ligne de comptage sous le
  sélecteur de plateforme. Toute cette logique est dans `MediaCore`
  (`FollowingQuery`, `FollowingSortOrder`) et couverte par des tests.
- **Sélection multiple.** Un mode sélection marque, retire la coche ou supprime
  plusieurs comptes d'un geste. Le téléchargement reste ligne par ligne : le
  parcours ne traite qu'une source à la fois.
- **Vignettes des vidéos dans l'aperçu.** Une vidéo X ou TikTok affichait
  « Aperçu indisponible » alors que la plateforme publie un poster avec elle :
  `XMedia.thumbnail` reprend `media_url_https` (`name=small`) et
  `TikTokMedia.thumbnail` reprend `video.cover`. À défaut de poster, la carte ne
  montre plus que la pastille de lecture, sans message d'échec.

## Sécurité des secrets, sessions isolées et tests du serveur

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

## Historique des versions précédentes

Notes cumulées telles qu'elles étaient servies par les releases jusqu'à la
version précédente.

Tri de l'écran Suivis, cadence kDrive élargie, réglages Cloudflare compacts et centre de logs repensé.

- **Tri des suivis.** Deux ordres d'affichage mémorisés : « Présents sur kDrive d'abord » (défaut) place en tête les comptes dont le dossier existe déjà sur kDrive, chaque groupe étant trié par ordre alphabétique insensible à la casse ; « Ordre alphabétique (A–Z) » trie tous les comptes de A à Z. Le choix s'applique aux amis comme aux listes par plateforme.
- **Cadence kDrive : plafond réglable de 60 à 600 req/min** (60 par défaut, pas de 10), avec les bornes affichées sous le curseur. Le dépassement se mesure désormais par rapport au plafond choisi et non plus seulement à la limite officielle Infomaniak (60/min) : le message de pause cite le plafond effectif, et le compteur « API kDrive » affiche `x/y req/min` contre ce plafond, mis en couleur dès 75 %.
- **Réglages Cloudflare compacts.** Une seule ligne « Cloudflare » rassemble l'état de la clé API (« Clé API » renseignée ou « Ajouter clé API ») et les deux synchronisations (suivis, cookies de session) avec leur date courte et leurs actions, au lieu de sections séparées.
- **Centre de logs repensé.** Quatre niveaux colorés avec icônes et compteurs par niveau (Infos, Réseau, kDrive, Erreurs), recherche plein texte, filtre par niveau, ordre « plus récent d'abord » (mémorisé), mode compact (mémorisé), suivi automatique et écritures tamponnées en mémoire et sur disque. Le filtrage et les compteurs sont couverts par des tests unitaires.

Vérification de fraîcheur des collections kDrive par rapport aux sites sources.

- **Comparaison kDrive / site source.** Pour chaque collection (Reddit `u/`, `r/`, `♥`, RedGifs `rg/` et `#tag`, X-Fetish `x/`, X `tw/`, TikTok `tt/` et `ts/`, Instagram `ig/`), l'app interroge le dossier correspondant sur kDrive et la première page du site source (sans rien télécharger) pour déterminer si le Drive est à jour (`À jour`, `+N nouveaux sur la source`, `N à envoyer vers kDrive`, `Hors kDrive`).
- **Indicateurs et tableau de bord « État kDrive ».** Pastille d'état directe sur chaque collection de la Bibliothèque et sur chaque compte de l'écran Suivis, bandeau de statut sous les pastilles de la Bibliothèque, et feuille complète « État kDrive » (accessible depuis la Bibliothèque et l'onglet Activité) avec compteurs, filtres, vérification globale ou unitaire et lancement du téléchargement en un geste.

Sessions retrouvées après réinstallation, via Cloudflare.

- **Cookies de session synchronisés.** Reddit, X, TikTok et Instagram : les cookies sont envoyés au Worker Cloudflare après chaque connexion, puis réinjectés dans les magasins WebKit au lancement. Sur une installation neuve, enregistrer la clé API suffit à retrouver les quatre connexions en plus des comptes suivis.
- **Routes dédiées.** `GET`, `PUT` et `DELETE /api/cookies`, protégées par la même clé que les suivis, dans une table D1 `cookies` (à créer avec `npm run db:init`). Seuls les cookies dont le domaine appartient au site sont archivés ; aucun cookie de CDN média n'est envoyé, et les cookies expirés sont ignorés.
- **Réglages.** Une section « Sessions (Cloudflare) » affiche l'état et permet de synchroniser, restaurer ou effacer les sessions distantes. Une déconnexion depuis l'app met aussi à jour la sauvegarde du site. Aucun média n'est synchronisé.

Correction des subreddits (`r/`) : Reddit a coupé le **format `.json`** des listings de subreddit (`/r/<sub>/<tri>.json` → HTTP 403 « blocked by network security »), y compris depuis Safari connecté, alors que la page HTML du subreddit charge normalement et que `/user/<pseudo>/submitted.json` répond 200. Les tentatives précédentes (repli `old.reddit.com`, en-têtes navigateur, `fetch` depuis une WKWebView) ont toutes reçu la même page de blocage et ont été retirées. Le listing est désormais lu sur `old.reddit.com/r/<sub>/<tri>/` en HTML : chaque publication est extraite de `data-fullname="t3_…"`, avec son lien de média, son permalien et sa date, puis reconstruite sous la même forme que le listing JSON — tri, pagination, déduplication, filtres et résolution des galeries restent inchangés. Le basculement ne concerne que `/r/…` après le refus du JSON ; les profils et les sauvegardes gardent leur chemin. Si le HTML est lui aussi refusé, le message dit que Reddit refuse le listing au lieu d'afficher à tort « connecte-toi à Reddit ».

Correction des vidéos Instagram.

- **Vidéos Instagram à nouveau téléchargées.** Fin octobre 2026, Instagram a renommé sa requête GraphQL de publications (`PolarisProfilePostsQuery` → `PolarisProfilePostsTabContentQuery`), changé son `doc_id` et rendu obligatoires plusieurs variables Relay. L'ancienne requête répondait `missing_required_variable_value` : le parcours retombait sur le repli SEO, qui ne contient que des images, d'où des vidéos manquantes. Le `doc_id` et la liste des variables Relay sont désormais lus dans les paquets JavaScript servis avec la page du profil, comme le fait le navigateur, au lieu d'être figés : une nouvelle modification côté Instagram ne casse plus la source. La requête du site est envoyée avec `fb_dtsg`, le champ racine et les marqueurs Relay.
- **Réponse GraphQL plus tolérante.** Le garde anti-hijack `for (;;);` qui précède parfois le JSON est retiré avant décodage, et un corps inattendu n'est plus pris pour une fin de fil.

Source Instagram, journal des échecs et test de santé des sources.

- **Instagram : API anonyme fermée.** Instagram répond désormais 404 à `api/v1/users/web_profile_info`. La source passe par le point GraphQL du site (`api/graphql`, jetons pris sur la page du profil, curseur de page en curseur) et, si le quota anonyme est atteint, par le rendu SEO de la page (douze dernières publications, images seules, sans pagination).
- **Comptes Instagram (`ig/`).** Nouvelle source anonyme : saisir le pseudo (`ig/nasa` ou coller `instagram.com/nasa`) parcourt les publications publiques du profil via l'API web d'Instagram, sans session. Les carrousels sont pris en entier, les clés `igm-`/`igv-` des noms de fichiers évitent tout retéléchargement, et le mur de connexion éventuel arrête proprement le parcours avec un message explicite. Une publication isolée est refusée avec la consigne de coller l'adresse du profil.
- **Journal des échecs.** Un média inaccessible n'est plus muet : il reste inscrit dans le journal (bouton triangle dans la barre), avec sa collection et la cause. « Réessayer » redemande son adresse directe en un geste ; une réussite répare, un échec rafraîchit. Le journal survit aux relances de l'app et est borné à 500 entrées.
- **Test de santé des sources.** Réglages → Diagnostic : chaque source configurée reçoit une sonde légère (flux Reddit, jeton RedGifs, sessions Reddit/X/TikTok, API Instagram, site X-Fetish) et l'écran dit ce qui marche et ce qui est cassé, avec le message exact du serveur.

Coller un lien, filtrer ce qu'on télécharge, et retrouver ce qu'on a.

- **Liens acceptés partout.** Une adresse collée dans le champ prend la priorité sur le nom : post Reddit (`/r/<sub>/comments/<id>/` ou `redd.it/<id>`), subreddit, GIF RedGifs (`/watch/<id>`), tag RedGifs (`#tag` ou `/niches/<tag>`), album ou vidéo X-Fetish. Plusieurs adresses de posts Reddit peuvent être collées ensemble ; elles partagent la collection stable `reddit/posts` et sont mémorisées pour la relance. Une adresse de post X isolée est refusée avec un message explicite plutôt qu'avec une erreur de pseudo.
- **Posts Reddit isolés.** Seuls les posts collés sont lus, via le JSON du post : son titre, sa date et ses médias (galerie, crosspost, `v.redd.it`). Aucun flux n'est parcouru.
- **Tags RedGifs.** Même pagination qu'un compte, sous `redgifs.tag.<tag>`. Un GIF unique passe par le même chemin que le catalogue, sans parcours.
- **Filtres de téléchargement**, par collection : types (images / vidéos / GIF), date de publication minimale, taille minimale, mots-clés exigés ou exclus dans le titre. Un média écarté reste « vu » et n'est pas réévalué au lancement suivant, pour ne pas relire tout le flux à chaque exécution.
- **Plafond d'espace disque** (Réglages → Stockage, de 5 à 100 Go ou aucune limite). Vérifié avant chaque page : le parcours s'arrête proprement, les fichiers terminés restent en place.
- **Recherche et tri dans la galerie** : nom de fichier, auteur ou lien du post ; tri par date, taille ou nom ; filtre rapide images / vidéos. Ces réglages ne changent que l'affichage.
- **Compteur de nouveautés** sur chaque pastille : `+N` médias ajoutés au dernier parcours. `lastRun` existait déjà mais n'était affiché nulle part.
- **Résolution des galeries bornée** au nombre de transferts simultanés. Une page de 100 posts galerie lançait auparavant 100 requêtes simultanées vers reddit.com, très au-delà du réglage affiché et du budget serveur.

Choix X-Fetish : 8, 16, 24 ou 32 morceaux par vidéo.

- Réglages → X-Fetish → Morceaux par vidéo propose quatre boutons, avec 24 morceaux et 6 téléchargements simultanés par défaut pour X-Fetish. Les autres sources gardent 3 téléchargements simultanés par défaut. Le choix reste mémorisé et s'applique au prochain parcours ; les anciennes valeurs de morceaux non proposées reviennent à 24. Les préférences valides déjà enregistrées restent inchangées.
- Le moteur accepte jusqu'à 32 plages HTTP par vidéo. Le repli automatique en connexion unique, l'annulation, les contrôles d'intégrité et le renouvellement du jeton restent inchangés.
- Les images X-Fetish et les pistes DASH Reddit ne sont pas concernées. Davantage de morceaux peut augmenter les refus 403/429.

Téléchargement des vidéos X-Fetish par morceaux HTTP parallèles.

- Réglages → X-Fetish → Morceaux par vidéo : tous les entiers de 1 à 12, 4 par défaut. Le choix est conservé et s'applique au prochain parcours ; 1 garde une connexion unique.
- Les vidéos sont listées avant les transferts (100 pages maximum), puis leur fichier signé est résolu à la libération de chaque emplacement, sans attendre un lot lent.
- Les parcours de plus de 100 pages reprennent à la page suivante après le lot terminé. Un arrêt ou une erreur garde le lot à reprendre ; les fichiers complets ne sont pas retéléchargés. Après la fin, le parcours suivant recherche les nouveautés depuis la page 1.
- Les jetons publiés à côté de l'URL vidéo sont encodés sans altérer la requête existante : un signe `+` reste un `+` pour le serveur, au lieu d'être lu comme un espace.
- Les MP4 de plus de 4 Mio et d'au plus 2 Gio utilisent les plages HTTP si le stockage les accepte. Écriture sur disque, contrôle des plages et des tailles, progression agrégée et repli automatique en connexion unique si nécessaire.
- Un HTTP 403 relit une seule fois la page pour obtenir un jeton frais, puis retente en connexion unique. Si ce second essai échoue, la vidéo est ignorée et le parcours continue ; seul un HTTP 429 arrête les transferts restants. Les fichiers terminés restent conservés. Un hôte de stockage inattendu bascule aussi en connexion unique au lieu d'être rejeté.
- Les images X-Fetish, les pistes DASH Reddit et les noms de fichiers ne changent pas. Plus de morceaux peut augmenter les refus du serveur.

Moins de requêtes sur les comptes X déjà archivés, et un avertissement clair quand l'archive est incomplète.

- Relancer un compte X déjà téléchargé ne relit plus tout le fil : le parcours s'arrête dès qu'il a rattrapé l'historique, au lieu de redemander les 100 pages à chaque lancement. Un média en échec reste retenté, et un fil jamais terminé continue de s'arrêter à la limite de pages pour reprendre au même endroit.
- Un bandeau d'information apparaît quand le parcours n'a pas atteint la fin du contenu, pour toutes les sources (profils, subreddits, sauvegardés, RedGifs, X et X-Fetish). Ce n'est pas une erreur : rien n'est perdu, un nouveau lancement continue exactement où le parcours s'était arrêté. Le bandeau disparaît au lancement suivant.
- X-Fetish ne signale plus sa limite de pages comme une panne. Atteindre cette limite signifie simplement « il reste des pages », ce qui est désormais indiqué sans alerte rouge.

Connexion X plus stable, galerie et reprise cohérentes.

- L'indicateur de session X ne retombe plus tout seul en « accès à vérifier » : X renouvelle son jeton CSRF en cours de session, et ce renouvellement était lu comme une nouvelle connexion.
- L'interface ne se redessine plus à chaque écriture de cookie par X. Les indicateurs de session ne sont rafraîchis que lorsqu'ils changent réellement, au lieu de redessiner l'écran entier à chaque requête.
- Un média `.m4v` téléchargé apparaît maintenant dans la galerie et dans les compteurs, alors que le tagging et la déduplication le reconnaissaient déjà.
- Un parcours X demandé avec une limite de pages nulle signale une erreur au lieu d'interrompre l'application.
- La clé d'un média X (qui décide si le fichier est déjà sur disque) est écrite au même endroit que celle qui la relit : les deux ne peuvent plus diverger et faire retélécharger le média à chaque lancement.

Reprise après une limitation de requêtes.

- Reddit publie parfois plusieurs fenêtres dans un seul en-tête de limitation. Lues comme un nombre unique, elles étaient ignorées : aucune pause n'était enregistrée et chaque relance repartait sur un refus immédiat.
- L'application n'inventorie plus tout le dossier après chaque fichier téléchargé, ce qui rendait la progression très lente sur une collection importante.

Fiabilité du moteur de téléchargement.

- La règle de relance sur erreur temporaire (réseau instable) a une source unique et testée, au lieu d'une copie dans le moteur de téléchargement qui pouvait diverger.
- Une limite de transferts simultanés invalide lève une erreur au lieu d'arrêter l'application.

Fiabilité des téléchargements et de la reprise.

- L’ajout des métadonnées conserve le fichier original si le remplacement échoue.
- Une erreur temporaire lors de la résolution d’une galerie Reddit interrompt la page sans la marquer comme traitée ; une relance peut la reprendre. L’historique Reddit est revérifié une fois pour récupérer les galeries auparavant ignorées, sans retélécharger les fichiers déjà présents.
- Le compteur des sauvegardés compte les médias réellement présents, y compris ceux des exécutions précédentes.
- Les profils X dépassant 100 pages reprennent après la dernière page terminée. Après la fin du parcours, le lancement suivant recherche les nouveautés depuis le début.

Correction de la connexion à X (Twitter).

- Détection de la connexion dès que X pose le cookie d'authentification, sans attendre le cookie CSRF.
- Les appels à l'API X continuent d'exiger les deux cookies, pour éviter d'envoyer une requête incomplète.
- Session X conservée dans un profil WebKit persistant séparé de Reddit, y compris après une fermeture complète de l'application ; la déconnexion efface les données de ce profil.
- Connexion directe au formulaire X dès l’ouverture ; suppression du mode accueil et de son bouton de bascule.
- Suppression du feed web X et retour de la fenêtre des sauvegardés à son fonctionnement Reddit précédent.
- Le téléchargement des médias des profils X (`tw`) reste disponible avec la session X.

Choix des médias X-Fetish : images, vidéos ou les deux.

- Un sélecteur segmenté apparaît sous le champ de saisie en mode `x/`. Il est mémorisé et vaut « Images » par défaut, sans changer le comportement des installations existantes.
- « Vidéos » parcourt les pages `/models/<nom>/videos/` puis chaque page `/video/<id>/`, dont le lecteur publie la route signée `get_file`. Les clés `xf-<album>-<image>` et `xfv-<vidéo>` partagent le même dossier `x.nom` : un média déjà présent n'est jamais retéléchargé, quel que soit le sélecteur.
- Les pages `/video/` et les médias `get_file` passent par l'IPv4 forcé, comme `get_image` : le stockage `storage*.x-fetish.tube` est IPv4-only et le jeton `v-acctoken` est lié à l'adresse IP.
- Correction associée : les identifiants d'album et de vidéo sont construits à partir du titre du média et dépassaient souvent la limite de 80 caractères ; ces médias étaient silencieusement ignorés. La limite ne s'applique qu'au nom du profil saisi.

Résilience RedGIFs et message de fin plus précis.

- La fiche RedGIFs est demandée avec les mêmes en-têtes que le lecteur web (Référent/Origine, `views=yes`), comme les implémentations de référence.
- Si le fichier HD RedGIFs est inaccessible (404/410 du CDN), la variante SD exposée est essayée avant de compter le média « inaccessible ».
- Le message final cite le nombre exact de médias ignorés et rappelle qu'ils sont le plus souvent supprimés par leur hébergeur ; un HTTP 410 du service RedGIFs signifie un contenu retiré de leur côté.

Erreurs plus lisibles et reprise fiable après une limitation.

- Les erreurs s’affichent dans une fenêtre native, sans message dupliqué au-dessus de la galerie. Les aperçus, la connexion Reddit et kDrive utilisent aussi des alertes.
- Une erreur de téléchargement indique sa cause et le nombre total de médias conservés dans la collection, y compris les téléchargements précédents.
- Un HTTP 429 reçu pendant un transfert interrompt le lot sans marquer la page comme terminée. Les fichiers déjà enregistrés sont conservés et ignorés à la reprise.
- La recherche des nouveautés ne remplace plus le curseur de l’historique. Une page déjà connue ne termine plus prématurément une reprise.
- Relancer efface les limites et le cache RSS locaux, puis retente réellement le serveur. Les réponses d’une ancienne session ne peuvent plus rétablir une limite. Reddit peut toujours refuser la nouvelle requête.
- L’ancien historique de chaque collection est reconstruit une fois pour retrouver les posts auparavant marqués comme traités à tort, sans effacer les médias présents.

Sélection automatique du compte pour les sauvegardés.

- Le cœur utilise la session Reddit connectée sans demander de pseudo.
- Le compte est identifié depuis le flux privé à chaque lancement du téléchargement.
- Une ancienne saisie de profil ou de subreddit ne remplace plus la sélection du cœur.

Correction des redirections HTTP 301 des sauvegardés.

- Suit les redirections HTTPS du flux sauvegardé entre `old.reddit.com`, `www.reddit.com` et `reddit.com`, y compris les variantes de chemin du même compte.
- Conserve le jeton privé et le curseur de pagination lorsque la redirection omet les paramètres.
- Refuse toujours les destinations externes, les autres comptes et les pages hors flux ; distingue une redirection bloquée d’un refus d’authentification.

Correction de l’authentification des sauvegardés.

- Récupération du lien RSS privé du compte connecté au lieu d’un simple `saved.rss` avec cookies.
- Vérification du pseudo, conservation du jeton sur chaque page et pagination après les commentaires sauvegardés.
- Bouton « Flux privés » dans la connexion Reddit pour activer cette option si nécessaire.
- Messages explicites pour les refus HTTP et les flux privés indisponibles ; aucun jeton conservé sur disque ou affiché dans les erreurs.

Téléchargement des éléments sauvegardés du compte.

- Troisième position du sélecteur (`♥`) : sauvegardés du compte connecté.
- Exige une session Reddit active, sinon le lancement est bloqué avec un message.
- Session expirée en cours de parcours : erreur explicite conseillant la reconnexion.
- Dossiers `saved.…`, chips ♥, même plafond de 100 pages.

Les médias inaccessibles n'arrêtent plus le parcours.

- Un post supprimé (HTTP 404 et similaires) est ignoré et compté « inaccessible » ; le téléchargement continue avec les autres médias.
- Seules les erreurs du flux RSS et l'annulation interrompent la session.
- Indispensable sur les subreddits volumineux, où un contenu supprimé est quasi garanti.

Téléchargement depuis les subreddits.

- Saisie `u/pseudo` ou `r/sub` ; les archives existantes restent des profils.
- Tri Nouveaux / Chauds / Top du mois pour les subreddits (Top : `t=month`).
- Même plafond de 100 pages RSS que les profils : ~2500 posts théoriques, souvent quelques centaines en pratique, sans exhaustivité garantie.
- Dossiers `r.…` pour les subreddits, sans collision avec les profils.

Galerie plus compacte et correction des zones tactiles.

- Suppression de la ligne de transferts, de son spinner et de son espace réservé.
- Médias, poids total et progression regroupés sur une seule ligne compacte.
- Zones tactiles bornées au rectangle de chaque carte ; les miniatures et badges ne capturent plus les touchers des cartes voisines.
- Les erreurs de téléchargement restent accessibles dans une alerte ponctuelle.
