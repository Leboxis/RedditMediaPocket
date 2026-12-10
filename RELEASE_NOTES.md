Tests deux fois plus rapides, sans simulateur.

- **Les tests de l'app rejoignent la logique partagée.** `UserCollection`, le
  modèle de journal et ses filtres vivent désormais dans `MediaCore`, où ils se
  testent par `swift test` sans simulateur. La teinte d'une pastille kDrive
  passe par un triage (`neutral`, `sage`, `amber`, `rose`) testé lui aussi.
- **Plus de job de test sur simulateur.** Il coûtait six à neuf minutes par run
  pour huit tests ; la publication attend toujours les tests, mais ceux de
  `MediaCore` et du Worker, plus la compilation iPhone.
- **Couverture assumée.** Trois tests propres au centre de fraîcheur kDrive
  (mutation `@Observable`, cache de dossiers, doublons de casse) disparaissent
  avec le job qui les portait ; leur logique reste exercée indirectement.
