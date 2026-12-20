# Gestion de stock — Jérémie Mapapa

Application Flutter hors ligne pour la gestion d'une boutique de babouches, sacs et autres articles.

## Fonctionnalités
- Enregistrement des articles, références, tailles, couleurs et photos.
- Gestion des quantités en stock et seuils d'alerte.
- Enregistrement des ventes en USD ou en francs congolais (FC).
- Déduction automatique du stock après une vente.
- Rapports des ventes du jour et des 7 derniers jours.
- Historique des ventes et accès propriétaire protégé par code PIN.
- Données enregistrées localement sur le téléphone avec `shared_preferences`.
- Sauvegarde des données dans un fichier JSON et restauration après confirmation.
- Validation des prix, quantités et seuils pour éviter les valeurs négatives.
- Contrôle du rapport hebdomadaire pour exclure les dates futures.

## Lancer le projet
Installer Flutter, puis exécuter :

```bash
flutter pub get
flutter run
```

## Générer l'APK
Le workflow GitHub Actions `.github/workflows/apk.yml` prépare Android, compile l'APK en mode release et publie le fichier comme artefact à chaque push sur `main`. Il peut aussi être lancé manuellement depuis l'onglet **Actions**.

## Important
L'application fonctionne hors ligne et les données restent sur le téléphone. La sauvegarde est manuelle : depuis l'écran Rapport, utilise l'icône de sauvegarde pour enregistrer un fichier JSON dans un emplacement sûr (par exemple Google Drive ou une clé USB). Pour récupérer les données, utilise l'icône de restauration et sélectionne ce fichier. La restauration remplace les données présentes dans l'application. Il n'y a pas encore de synchronisation cloud ni de sauvegarde automatique externe. Une désinstallation ou une réinitialisation du téléphone peut donc entraîner la perte des données si aucune sauvegarde n'a été conservée.

Le code PIN initial défini dans le code est `1234`. Il faut le modifier depuis l'écran Rapport avant une utilisation réelle.
