# Signature permanente des APK Android

Le workflow de publication refuse volontairement de produire un APK release sans clé persistante. Une clé temporaire générée sur un runner GitHub différent peut empêcher Android d'installer une mise à jour par-dessus l'application déjà installée.

## Créer une clé une seule fois

Sur un ordinateur avec Java installé, exécuter :

```bash
keytool -genkeypair -v -keystore jeremie-mapapa-release.jks -storetype JKS -keyalg RSA -keysize 4096 -validity 10000 -alias jeremie-mapapa
```

Conserver le fichier `jeremie-mapapa-release.jks`, le mot de passe du magasin, le mot de passe de la clé et l'alias dans un endroit sûr. **Ne jamais committer le fichier .jks ni les mots de passe dans le dépôt.** La perte de cette clé empêcherait de signer les futures mises à jour avec la même identité.

## Ajouter les secrets GitHub

Dans le dépôt GitHub, ouvrir **Settings → Secrets and variables → Actions → New repository secret**, puis créer les quatre secrets suivants :

- `ANDROID_KEYSTORE_BASE64` : contenu Base64 du fichier JKS, sans retour à la ligne.
- `ANDROID_KEYSTORE_PASSWORD` : mot de passe du magasin.
- `ANDROID_KEY_ALIAS` : `jeremie-mapapa` (ou l'alias choisi lors de la création).
- `ANDROID_KEY_PASSWORD` : mot de passe de la clé.

Sous Linux, produire la valeur Base64 avec :

```bash
base64 -w 0 jeremie-mapapa-release.jks
```

Sous PowerShell :

```powershell
[Convert]::ToBase64String([IO.File]::ReadAllBytes("jeremie-mapapa-release.jks"))
```

Copier la sortie dans le secret `ANDROID_KEYSTORE_BASE64`. Ne pas publier cette valeur dans une conversation ou dans le dépôt.

## Règle de mise à jour

Garder exactement la même clé de signature et le même identifiant d'application pour toutes les versions futures. Le numéro de version a été porté à `1.0.1+2` pour préparer la prochaine mise à jour. Si l'APK déjà installé a été signé avec une autre clé temporaire, Android peut exiger une désinstallation unique ; sauvegarder les données de l'application avant toute opération de ce type.
