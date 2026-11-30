# Incident — devis non enregistrés (novembre 2026)

**Constat.** Un compte a créé des devis les 20 et 23/11/2026 qui n'ont jamais été
enregistrés en base, alors que le journal d'audit retraçait leur création.

**Cause.** Onglet resté ouvert plusieurs jours. La relecture périodique des
dossiers (toutes les 5 minutes) a échoué une fois, probablement à la sortie de
veille du poste, réseau absent. Cet échec a fait passer la session en
« lecture seule » : les enregistrements de devis étaient bloqués dans le
navigateur, avec un simple message éphémère ; le journal d'audit, lui,
continuait d'être écrit.

**Correction (v58.19).**
- Seul un échec de lecture **à l'ouverture** met la session en lecture seule ;
  un échec de relecture en cours de session est sans conséquence.
- En lecture seule, un bandeau rouge permanent invite à recharger la page.

**Bonne pratique.** Recharger l'application chaque matin plutôt que de garder
le même onglet ouvert plusieurs jours.
