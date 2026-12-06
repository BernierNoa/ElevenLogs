# Eleven Logs

[![CI](https://github.com/BernierNoa/ElevenLogs/actions/workflows/ci.yml/badge.svg)](https://github.com/BernierNoa/ElevenLogs/actions/workflows/ci.yml)
[![License: MIT](https://img.shields.io/badge/License-MIT-blue.svg)](LICENSE)
![React 19](https://img.shields.io/badge/React-19-61DAFB)
![TypeScript](https://img.shields.io/badge/TypeScript-6-3178C6)
![Supabase](https://img.shields.io/badge/Supabase-Postgres%20%2B%20RLS-3ECF8E)

**Le foot, loggé match par match.** Eleven Logs est un journal de spectateur de football, dans l'esprit de Letterboxd : tu notes chaque match que tu regardes sur 10, tu élis l'homme du match, tu écris un mot, puis tu suis tes statistiques de saison et l'activité de tes amis.

🌐 **En ligne : [elevenlogs.app](https://elevenlogs.app/)**. Application web installable (PWA), pensée d'abord pour le mobile.

| Accueil | Matchs du moment | Mobile |
|---|---|---|
| ![Page d'accueil d'Eleven Logs](docs/images/accueil-desktop.png) | ![Liste des matchs](docs/images/matchs-desktop.png) | ![Accueil sur mobile](docs/images/accueil-mobile.png) |

## Fonctionnalités

- **Logger un match en 3 taps** : note sur 10 (demi-points), homme du match choisi dans la composition, commentaire, date de visionnage modifiable. Les matchs absents du référentiel (matchs amateurs, rencontres anciennes) se notent avec un **log libre**.
- **Référentiel de matchs** : des milliers de rencontres (top 5 européen, Amériques, Asie…) synchronisées automatiquement (référentiel chaque semaine, matchs à venir chaque jour, résultats récents chaque heure) par une Edge Function planifiée, avec logos, scores et compositions.
- **Journal et statistiques** : historique trié et filtrable, statistiques de saison (distribution des notes, tendance, équipes et compétitions les plus vues, répartition par continent, joueurs les plus souvent élus) en graphiques Recharts.
- **Couche sociale** : abonnements, fil d'activité, likes, commentaires, recherche globale, profils publics, blocage et signalement.
- **Badges** : une trentaine de badges à paliers répartis en 10 parcours (volume, séries, continents, compétitions, hommes du match…), avec animation de déblocage.
- **Partage en story** : génération côté client d'images au format story (log, journal, statistiques, multiplex) via `html-to-image`, avec proxy d'images pour éviter les erreurs CORS sur les logos.
- **Hors-ligne** : un log saisi sans réseau est mis en file d'attente dans IndexedDB puis renvoyé au retour de la connexion, avec gestion des échecs répétés.
- **Notifications** : cloche dans l'application et notifications push Web Push (VAPID), y compris sur iPhone une fois la PWA installée.
- **Extension navigateur** (Manifest V3) pour noter le match en cours sans quitter son onglet : voir [extension/README.md](extension/README.md).
- **Panel d'administration** : statistiques globales, modération des comptes, des matchs et des signalements, suivi des rapports de bug, génération d'une story communautaire.

## Architecture

```text
            ┌──────────────── Navigateur (React 19 + Vite, PWA) ────────────────┐
            │  TanStack Query · React Router · IndexedDB (file hors-ligne)      │
            └──────┬──────────────────────────────┬─────────────────────────────┘
                   │ session Clerk                │ supabase-js (JWT Clerk)
                   ▼                              ▼
              ┌─────────┐     webhook      ┌───────────────── Supabase ─────────────────┐
              │  Clerk  │ ───────────────▶ │ Postgres + RLS (29 migrations versionnées)  │
              │  (auth) │  user.deleted    │ Edge Functions (Deno) :                     │
              └─────────┘                  │  sync-referentiel · send-notification-push  │
                                           │  save-push-subscription · image-proxy       │
                                           │  clerk-user-deleted                         │
                                           │ pg_cron + pg_net ──▶ sync-referentiel       │
                                           └──────────────────────┬──────────────────────┘
                                                                  │ HTTPS
                                                                  ▼
                                                       API football PronoGoat
```

- **Authentification Clerk, autorisation Postgres.** Supabase accepte les jetons Clerk comme fournisseur tiers : l'identifiant `sub` du JWT est lu par les policies RLS (`auth.jwt()->>'sub'`). Toutes les règles d'accès (propriété d'un log, visibilité d'un profil, blocages, droits admin) sont appliquées **dans la base**, le client ne fait que masquer l'interface.
- **Garde-fous côté base** : limites de fréquence par triggers (logs, logs libres, follows, likes, commentaires, signalements, rapports de bug), fonctions `security definer` restreintes à l'appelant, longueur des champs bornée, cascades choisies explicitement pour ne jamais effacer du contenu utilisateur par accident.
- **Synchronisation planifiée** : `pg_cron` appelle `sync-referentiel` (référentiel chaque semaine, matchs à venir chaque jour, résultats récents chaque heure). Les secrets du job sont lus dans Supabase Vault, jamais écrits dans une migration. La fonction refuse tout appelant qui n'a pas le rôle `service_role` (la clé anon publique produit aussi un JWT valide).
- **Suppression de compte** : le webhook Clerk `user.deleted`, vérifié par signature Svix, efface les données de la personne.

## Stack

| Rôle | Technologie |
|---|---|
| Interface | React 19, TypeScript, Vite, Tailwind CSS 4 |
| Données côté client | TanStack Query, React Router 7, IndexedDB (`idb`) |
| Authentification | Clerk |
| Backend | Supabase : Postgres, Row Level Security, Edge Functions (Deno), pg_cron, pg_net, Vault |
| Graphiques et images | Recharts, html-to-image |
| Notifications | Web Push (VAPID), service worker |
| Qualité | ESLint, `tsc -b`, `deno check`, GitHub Actions |

## Organisation du dépôt

```text
src/
  pages/        écrans (Accueil, Matchs, Journal, Stats, Badges, Activité, Découverte, Profil, Admin…)
  components/   composants d'interface, cartes de partage, graphiques, admin
  hooks/        requêtes et mutations TanStack Query (une par usage)
  lib/          client Supabase, file hors-ligne, Web Push, badges, utilitaires
supabase/
  migrations/   schéma SQL, policies RLS, triggers et jobs planifiés
  functions/    Edge Functions Deno
extension/      extension navigateur (sans build)
docs/           direction artistique, cadrage MVP, schéma de la stack, captures
public/         manifeste PWA, service worker, icônes
```

## Lancer le projet en local

Prérequis : Node.js 22.13+ (ou 24+), npm, un compte [Clerk](https://clerk.com) et un projet [Supabase](https://supabase.com) (hébergé, ou local avec le CLI Supabase et Docker).

### 1. Frontend

```bash
git clone https://github.com/BernierNoa/ElevenLogs.git
cd ElevenLogs
npm ci
cp .env.example .env   # puis renseigner les variables ci-dessous
npm run dev            # http://localhost:5173
```

| Variable | Description |
|---|---|
| `VITE_SUPABASE_URL` | URL du projet Supabase |
| `VITE_SUPABASE_ANON_KEY` | clé publique (anon) du projet Supabase |
| `VITE_CLERK_PUBLISHABLE_KEY` | clé publique de l'application Clerk |
| `VITE_VAPID_PUBLIC_KEY` | clé publique VAPID (notifications push) |
| `VITE_ADMIN_USER_ID` | identifiant Clerk (`sub`) du compte admin, pour afficher la page `/admin` |

Toutes ces valeurs sont publiques par nature (elles finissent dans le bundle JS). Ne place **jamais** une clé serveur dans une variable `VITE_*`.

### 2. Base de données et Edge Functions

1. Dans Clerk, active l'intégration Supabase ; dans Supabase, ajoute Clerk comme fournisseur d'authentification tiers.
2. Remplace le marqueur `user_ADMIN_A_REMPLACER` dans `supabase/migrations/` par le `sub` Clerk de ton compte admin (même valeur que `VITE_ADMIN_USER_ID`).
3. Applique les migrations :

   ```bash
   npx supabase link --project-ref <ton-projet>
   npx supabase db push
   # ou, en local avec Docker : npx supabase start && npx supabase db reset
   ```

4. Crée les deux secrets lus par les jobs planifiés (une fois, dans l'éditeur SQL, jamais dans une migration) :

   ```sql
   select vault.create_secret('https://<project-ref>.supabase.co', 'project_url');
   select vault.create_secret('<SERVICE_ROLE_KEY>', 'service_role_key');
   ```

5. Déploie les fonctions et leurs secrets :

   ```bash
   npx supabase secrets set PRONOGOAT_API_BASE=... CLERK_WEBHOOK_SIGNING_SECRET=... \
     VAPID_PUBLIC_KEY=... VAPID_PRIVATE_KEY=... VAPID_SUBJECT=mailto:...
   npx supabase functions deploy
   ```

   `SUPABASE_URL` et `SUPABASE_SERVICE_ROLE_KEY` sont fournis automatiquement par Supabase. Les paires VAPID se génèrent avec `npx web-push generate-vapid-keys`.

6. Dans Clerk, crée un webhook `user.deleted` pointant vers `https://<project-ref>.supabase.co/functions/v1/clerk-user-deleted`.

> Les 29 migrations ont été vérifiées sur une base Supabase vierge (`supabase db reset`) et les Edge Functions avec `deno check`.

## Commandes

| Commande | Rôle |
|---|---|
| `npm run dev` | serveur de développement Vite |
| `npm run build` | vérification des types (`tsc -b`) puis build de production |
| `npm run lint` | ESLint (frontend ; les fonctions Deno sont vérifiées par `deno check`) |
| `npm run preview` | sert le build de production en local |

## Documentation de conception

- [Direction artistique](docs/eleven-logs-da.html) : palette, typographie, composants.
- [Cadrage du MVP](docs/eleven-logs-mvp.pdf) et [schéma de la stack](docs/eleven-logs-stack-schema.pdf).

## Limites connues

- Un seul compte administrateur, défini en dur dans les policies RLS (d'où le marqueur à remplacer).
- Le référentiel de matchs dépend de l'API PronoGoat : sans `PRONOGOAT_API_BASE`, l'application fonctionne mais la liste des matchs reste vide (les logs libres restent possibles).
- Pas de tests automatisés : la CI vérifie le lint, les types, le build et le typage des Edge Functions.

## Licence

[MIT](LICENSE) © Noa Bernier. Voir aussi [SECURITY.md](SECURITY.md) et [CONTRIBUTING.md](CONTRIBUTING.md).

---

## English (short)

**Eleven Logs** is a "Letterboxd for football" web app: rate every match you watch out of 10, pick the player of the match, track season statistics and follow your friends' activity. Live at [elevenlogs.app](https://elevenlogs.app/).

- **Frontend**: React 19, TypeScript, Vite, Tailwind CSS 4, TanStack Query, installable PWA with an IndexedDB offline queue and Web Push notifications.
- **Backend**: Supabase (Postgres with Row Level Security, Deno Edge Functions, pg_cron, Vault) with Clerk as third-party auth: every access rule is enforced in the database through the Clerk JWT `sub` claim.
- **Data**: match reference data synced on a schedule from an external football API; share-to-story images rendered client-side.
- **Extras**: browser extension (Manifest V3), admin panel with moderation, rate-limiting triggers.

MIT licensed.
