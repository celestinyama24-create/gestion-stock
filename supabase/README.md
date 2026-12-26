# Supabase CedjVendo

Le projet Supabase dédié à CedjVendo est indépendant de tout ancien projet.

## Migrations actives

Les migrations de `supabase/migrations` sont la chaîne de référence pour reconstruire la base :

1. `20261226121040_cedjvendo_multi_boutique.sql`
2. `20261226121139_private_rpc_implementations.sql`
3. `20261226121457_complete_app_features_and_owner_security.sql`
4. `20261226121522_fix_message_read_receipt_scope.sql`

Les anciennes migrations conservées dans `supabase/archive/legacy_migrations` sont uniquement documentaires. Ne pas les rejouer.

## Sécurité

- Toutes les tables exposées dans `public` ont RLS activé.
- Les fonctions RPC publiques sont des wrappers SECURITY INVOKER.
- Les opérations privilégiées sont exécutées par des fonctions dans le schéma non exposé `private`, avec vérification de `auth.uid()` et des rôles.
- Ne jamais intégrer une clé `service_role` ou une clé secrète dans l'application mobile.
- La clé `anon`/publishable utilisée dans l'application est publique ; les autorisations réelles sont imposées par RLS.

## Modèle d'accès

- Propriétaire : crée les boutiques, consulte et administre les membres.
- Administrateur : peut inviter des éditeurs et lecteurs.
- Éditeur : lit et modifie les données de sa boutique.
- Lecteur : consultation uniquement.
- Un compte non membre ne voit aucune donnée de la boutique.

Le stock, les ventes et les dépenses sont synchronisés dans un instantané JSON versionné par boutique.
