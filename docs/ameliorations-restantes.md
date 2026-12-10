# Points restants

Ce qui a été identifié lors de la revue de code et qui n'est **pas** traité
aujourd'hui, avec la raison et la façon de l'attaquer. Classement par valeur.

## 1. Tests de l'orchestration (`App/Downloader.swift`, ~4 900 lignes)

Le fichier porte les parcours, la reprise après interruption et la pagination ;
il n'a aucun test dédié. Les tests ajoutés couvrent ses fonctions pures (tri,
filtre, index de recherche), pas le parcours.

**Pourquoi pas maintenant** : `Downloader` est `@MainActor`, dépend du réseau,
du disque et de WebKit ; le tester demande d'injecter un transport et un
système de fichiers, donc de commencer par extraire ces dépendances.
**Comment** : sortir les parcours par source dans des services
`struct`/`actor` testables (un par source), puis rejouer des pages figées.

## 2. Découpage des vues géantes

`KDriveFreshnessView` (1 797 lignes), `KDriveIntegration` (1 590),
`KDriveCollectionUpload` (1 457), `FollowingView` (1 215),
`TikTokWebPagination` (1 004). Interface, réseau et logique métier s'y mélangent.

**Pourquoi pas maintenant** : un découpage de cette taille, sans compilation
locale possible ni accès à un appareil, casse l'interface sans que rien ne le
signale.
**Comment** : une vue par écran et par étape, extraction des services d'abord,
puis des sous-vues, en vérifiant l'écran à chaque étape.

## 3. Mode Swift 6 et concurrence stricte

Le paquet déclare toujours `swiftLanguageModes: [.v5]` et `SWIFT_VERSION: '5.0'`,
avec dix `@unchecked Sendable` et un mélange de `DispatchQueue` et de
`Task.detached`.

**Pourquoi pas maintenant** : passer en mode 6 lève des erreurs sur l'ensemble
du code ; sans compilateur local, la CI servirait de compilateur et le risque de
régressions est trop élevé pour un changement massif.
**Comment** : activer d'abord `-strict-concurrency=complete` en avertissements,
traiter module par module (`MediaCore` est déjà propre), puis basculer.

## 4. Chaînes localisées

1 198 appels `L("français", "english")` en ligne, aucune ressource `.strings` ni
String Catalog. Ajouter une troisième langue oblige à toucher chaque appel.

**Pourquoi pas maintenant** : la conversion mécanique casse les interpolations
(`"Erreur HTTP \(statut)"`) ; sans compilation ni exécution, une chaîne perdue ne
se voit pas.
**Comment** : introduire un String Catalog sur un écran pilote (Réglages), puis
convertir par écran en gardant `L()` comme repli.

## 5. Téléchargement en arrière-plan

L'app s'arrête désormais proprement quand elle passe en arrière-plan, mais elle
ne continue pas à télécharger : une archive de plusieurs gigaoctets exige encore
l'écran allumé.

**Pourquoi pas maintenant** : `BGTaskScheduler` demande une session
`URLSession` d'arrière-plan, des identifiants déclarés dans `Info.plist` et des
essais sur appareil ; la reprise existe déjà en base, mais la bascule de transport
est une refonte du chemin de téléchargement.
**Comment** : commencer par les téléchargements séquentiels (Reddit, RedGifs),
mesurer la consommation d'énergie, puis étendre.

## 6. Grand écran et rotation

`TARGETED_DEVICE_FAMILY: '1'` et orientation portrait uniquement. Une galerie de
photos et de vidéos y perd beaucoup.

**Pourquoi pas maintenant** : sans appareil ni simulateur, impossible de vérifier
les grilles, les feuilles et le lecteur en paysage ou sur iPad.
**Comment** : autoriser le paysage d'abord, vérifier la galerie, les aperçus et
les formulaires, puis ouvrir l'iPad.

## 7. Échecs avalés

Environ 263 `try?` et une centaine de `catch` sans traitement. Certains sont
volontaires (lecture d'un sidecar absent), d'autres cachent une panne.

**Pourquoi pas maintenant** : les trier demande de connaître l'intention de
chaque site ; un remplacement en masse produirait du bruit dans les journaux.
**Comment** : commencer par les écritures (fichier, cookie, upload) où un échec
silencieux laisse un état incohérent.

## 8. Licences

Le dépôt n'a pas de licence : par défaut, tous droits réservés. Décision
volontairement laissée au propriétaire du dépôt, à trancher (MIT, Apache-2.0 ou
aucune).

## 9. Modèle serveur

Une seule clé, un seul utilisateur : ni multi-appareil, ni révocation par
appareil, ni séparation des données. Assumé pour un usage personnel ; à revoir
seulement si l'app est distribuée à plusieurs personnes.

## 10. Sources non contractuelles

`queryId` GraphQL de X, `doc_id` Instagram, route `get_file` de X-Fetish, HTML de
`old.reddit.com` : chaque changement côté plateforme casse une source. Le test de
santé et le journal des échecs amortissent, mais il manque un test de contrat par
source (page de référence figée) pour détecter la casse avant l'utilisateur.
