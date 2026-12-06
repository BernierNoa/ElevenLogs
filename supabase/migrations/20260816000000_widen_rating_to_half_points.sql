-- Corrige un décalage schéma/frontend introduit quand les demi-points de
-- note ont été ajoutés côté UI (LedRatingBar, "Fix: allow .5 ratings...") :
-- `logs.rating` et `custom_logs.rating` sont restés `smallint`, qui ne peut
-- représenter aucune valeur décimale. Toute tentative d'enregistrer une note
-- comme 7.5 échoue ou est silencieusement altérée côté serveur alors que
-- l'UI l'affiche déjà comme loggée (mise à jour optimiste) — le log
-- n'apparaît alors nulle part ailleurs (Journal après resynchro, profil
-- public, stats), puisque ces vues lisent la table réelle, jamais la queue
-- optimiste locale.
--
-- `real` plutôt que `numeric` : PostgREST sérialise `numeric` en STRING JSON
-- (pour ne pas perdre de précision arbitraire), pas en nombre — cassant
-- silencieusement tout le code qui fait `sum += log.rating` en concaténant
-- des chaînes au lieu d'additionner (useSeasonStats, useAdminStats, etc.).
-- `real` est sérialisé en vrai nombre JSON, et sans perte ici : toutes les
-- valeurs possibles (1, 1.5, 2, ..., 10) sont des multiples de 0.5, exactement
-- représentables en binaire (0.5 = 1/2), donc aucun risque d'arrondi flottant.
-- Conversion smallint -> real implicite et sans perte, pas de USING requis.

alter table logs alter column rating type real;
alter table custom_logs alter column rating type real;
