-- LineupPlayer.minutes est déclaré `number` (pas `integer`) dans l'OpenAPI
-- PronoGoat et peut arriver fractionnaire (ex. 84.7) — probablement une valeur
-- issue du modèle prédictif plutôt qu'un chrono d'arbitre. `smallint` rejetait
-- ces valeurs (constaté en prod : "invalid input syntax for type smallint"),
-- ce qui interrompait syncLineup() après l'upsert du joueur mais avant celui
-- du lineup, laissant des joueurs orphelins sans ligne lineups.

alter table lineups
  alter column minutes type numeric using minutes::numeric;
