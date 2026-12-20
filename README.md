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

## Lancer le projet
Installer Flutter, puis exécuter :

```bash
flutter pub get
flutter run
```

## Générer l'APK
Le workflow GitHub Actions `.github/workflows/apk.yml` prépare Android, compile l'APK en mode release et publie le fichier comme artefact à chaque push sur `main`. Il peut aussi être lancé manuellement depuis l'onglet **Actions**.

## Important
L'application fonctionne hors ligne et les données restent sur le téléphone. Il n'y a pas encore de synchronisation cloud ni de sauvegarde automatique externe. Une désinstallation ou une réinitialisation du téléphone peut donc entraîner la perte des données.

Le code PIN initial défini dans le code est `1234`. Il faut le modifier depuis l'écran Rapport avant une utilisation réelle.
