# Contribuer

C'est un **projet personnel** maintenu sur mon temps libre : les réponses aux issues et pull requests peuvent être lentes.

- Pour un bug ou une idée, ouvre une issue avec le contexte et le comportement attendu.
- Garde les pull requests ciblées et vérifie avant de les proposer :

  ```bash
  npm run lint
  npm run build
  cd supabase/functions && deno check --config deno.json */index.ts
  ```

- Toute évolution du schéma passe par une **nouvelle** migration horodatée dans `supabase/migrations/` (ne jamais modifier une migration déjà appliquée), avec ses policies RLS.
- N'ajoute jamais de secret ni de fichier `.env`.

En contribuant, tu acceptes que ta contribution soit publiée sous la licence MIT du dépôt.
