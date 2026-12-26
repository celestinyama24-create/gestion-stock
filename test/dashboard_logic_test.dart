import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:cedjvendo/main.dart';

void main() {
  group('saisie des nombres', () {
    test('distingue les milliers et les décimales françaises ou anglaises', () {
      expect(nombreSaisi('25,000'), 25000);
      expect(nombreSaisi('1,25'), 1.25);
      expect(nombreSaisi('1,250.50'), 1250.50);
      expect(nombreSaisi('1.250,50'), 1250.50);
      expect(nombreSaisi('1.234.567'), 1234567);
      expect(nombreSaisi('1,23,4'), isNull);
      expect(nombreSaisi('1 500 FC'), 1500);
      expect(nombreSaisi('USD 25,000'), 25000);
      expect(nombreSaisi('abc12'), isNull);
      expect(nombreSaisi('texte'), isNull);
    });

    test('valide les quantités entières et refuse les décimales ou valeurs négatives', () {
      expect(entierSaisi('1,000'), 1000);
      expect(entierSaisi('1 500'), 1500);
      expect(entierSaisi('1,5'), isNull);
      expect(entierSaisi('-2'), isNull);
    });
  });

  group('verrouillage de l’import cloud', () {
    test('refuse deux importations simultanées et libère le verrou', () {
      expect(CloudAutoSync.commencerImportationManuelle(), isTrue);
      expect(CloudAutoSync.commencerImportationManuelle(), isFalse);
      CloudAutoSync.terminerImportationManuelle();
      expect(CloudAutoSync.commencerImportationManuelle(), isTrue);
      CloudAutoSync.terminerImportationManuelle();
    });
  });

  group('sauvegardeValide', () {
    test('accepte une sauvegarde avec articles et ventes valides', () {
      expect(sauvegardeValide({
        'produits': [{'id': '1', 'nom': 'Sac', 'type': 'Sac', 'stock': 2, 'seuil': 1, 'prixUsd': 20, 'prixFc': 50000}],
        'ventes': [{'date': '2026-12-24T10:00:00', 'montant': 20, 'monnaie': 'USD', 'quantite': 1}],
      }), isTrue);
    });

    test('refuse un fichier incomplet ou des enregistrements invalides', () {
      expect(sauvegardeValide({'produits': [], 'ventes': 'non'}), isFalse);
      expect(sauvegardeValide({'produits': [{'nom': 'Sac'}], 'ventes': []}), isFalse);
    });

    test('refuse les stocks négatifs, prix nuls et doublons', () {
      final produit = {'id': '1', 'nom': 'Sac', 'type': 'Sac', 'stock': 2, 'seuil': 1, 'prixUsd': 20, 'prixFc': 50000};
      expect(sauvegardeValide({
        'produits': [{...produit, 'stock': -1}],
        'ventes': [],
      }), isFalse);
      expect(sauvegardeValide({
        'produits': [{...produit, 'prixUsd': 0}],
        'ventes': [],
      }), isFalse);
      expect(sauvegardeValide({
        'produits': [produit, {...produit}],
        'ventes': [],
      }), isFalse);
    });

    test('refuse les ventes à quantité ou montant invalides', () {
      const produit = {'id': '1', 'nom': 'Sac', 'type': 'Sac', 'stock': 2, 'seuil': 1, 'prixUsd': 20, 'prixFc': 50000};
      const vente = {'date': '2026-12-24T10:00:00', 'montant': 20, 'monnaie': 'USD', 'quantite': 1};
      expect(sauvegardeValide({
        'produits': [produit],
        'ventes': [{...vente, 'quantite': -1}],
      }), isFalse);
      expect(sauvegardeValide({
        'produits': [produit],
        'ventes': [{...vente, 'montant': 0}],
      }), isFalse);
    });

    test('valide les dépenses et refuse les montants incorrects', () {
      final depense = {'id': 'dep-1', 'date': '2026-12-24T10:00:00', 'libelle': 'Transport', 'categorie': 'Transport', 'montant': 5, 'monnaie': 'USD'};
      expect(sauvegardeValide({'produits': [], 'ventes': [], 'depenses': [depense]}), isTrue);
      expect(sauvegardeValide({'produits': [], 'ventes': [], 'depenses': [{...depense, 'montant': -2}]}), isFalse);
    });

    test('calcule la marge brute et signale les ventes historiques sans coût', () {
      final ventes = [
        {'monnaie': 'USD', 'annulee': false, 'prixUnitaire': 20, 'coutUnitaire': 12, 'quantite': 2, 'montant': 40},
        {'monnaie': 'FC', 'annulee': false, 'prixUnitaire': 50000, 'coutUnitaire': 35000, 'quantite': 1, 'montant': 50000},
      ];
      expect(beneficeBrutMonnaie(ventes, 'USD'), 16);
      expect(beneficeBrutMonnaie(ventes, 'FC'), 15000);
      expect(beneficeBrutMonnaie([{'monnaie': 'USD', 'annulee': false, 'montant': 10, 'quantite': 1}], 'USD'), isNull);
    });

    test('accepte le nom du client et refuse une donnée client invalide', () {
      const produit = {'id': 'article-client', 'nom': 'Sac', 'type': 'Sac', 'stock': 1, 'seuil': 1, 'prixUsd': 15, 'prixFc': 40000};
      const vente = {'id': 'vente-client', 'produitId': 'article-client', 'date': '2026-12-24T10:00:00', 'montant': 15, 'prixUnitaire': 15, 'monnaie': 'USD', 'quantite': 1, 'client': 'Aline'};
      expect(sauvegardeValide({'produits': [produit], 'ventes': [vente]}), isTrue);
      expect(sauvegardeValide({'produits': [produit], 'ventes': [{...vente, 'client': 123}]}), isFalse);
    });

    test('accepte une transaction multi-articles cohérente', () {
      const produits = [
        {'id': 'p1', 'nom': 'Sac', 'type': 'Sac', 'stock': 3, 'seuil': 1, 'prixUsd': 20, 'prixFc': 50000},
        {'id': 'p2', 'nom': 'Babouche', 'type': 'Babouche', 'stock': 5, 'seuil': 1, 'prixUsd': 10, 'prixFc': 25000},
      ];
      const vente = {
        'id': 'vente-panier',
        'date': '2026-12-24T10:00:00',
        'lignes': [
          {'produitId': 'p1', 'produit': 'Sac (Sac)', 'reference': 'SAC-1', 'prixUnitaire': 20, 'coutUnitaire': 12, 'quantite': 2, 'montant': 40},
          {'produitId': 'p2', 'produit': 'Babouche (Babouche)', 'reference': 'BAB-1', 'prixUnitaire': 10, 'coutUnitaire': 6, 'quantite': 1, 'montant': 10},
        ],
        'quantite': 3,
        'montant': 50,
        'monnaie': 'USD',
        'vendeur': 'Paul',
        'client': 'Aline',
        'annulee': false,
      };
      expect(sauvegardeValide({'produits': produits, 'ventes': [vente]}), isTrue);
      expect(beneficeBrutMonnaie([vente], 'USD'), 20);
    });

    test('refuse un panier dont le total ne correspond pas aux lignes', () {
      const produit = {'id': 'p1', 'nom': 'Sac', 'type': 'Sac', 'stock': 3, 'seuil': 1, 'prixUsd': 20, 'prixFc': 50000};
      const vente = {
        'date': '2026-12-24T10:00:00',
        'lignes': [
          {'produitId': 'p1', 'produit': 'Sac (Sac)', 'reference': 'SAC-1', 'prixUnitaire': 20, 'quantite': 2, 'montant': 40},
        ],
        'quantite': 2,
        'montant': 45,
        'monnaie': 'USD',
      };
      expect(sauvegardeValide({'produits': [produit], 'ventes': [vente]}), isFalse);
    });

    test('empêche la suppression d’un article référencé dans un panier historique', () {
      final ventes = [
        {
          'id': 'vente-panier',
          'lignes': [
            {'produitId': 'p1', 'produit': 'Sac', 'quantite': 1, 'prixUnitaire': 20, 'montant': 20},
            {'produitId': 'p2', 'produit': 'Babouche', 'quantite': 2, 'prixUnitaire': 10, 'montant': 20},
          ],
        },
      ];
      expect(articleADejaEteVendu('p1', 'Sac (Sac)', ventes), isTrue);
      expect(articleADejaEteVendu('p2', 'Babouche (Babouche)', ventes), isTrue);
      expect(articleADejaEteVendu('p3', 'Ceinture (Autre)', ventes), isFalse);
    });

    test('refuse une ligne panier avec un produit inexistant ou un coût invalide', () {
      const produit = {'id': 'p1', 'nom': 'Sac', 'type': 'Sac', 'stock': 3, 'seuil': 1, 'prixUsd': 20, 'prixFc': 50000};
      const vente = {
        'date': '2026-12-24T10:00:00',
        'lignes': [
          {'produitId': 'inconnu', 'produit': 'Sac', 'prixUnitaire': 20, 'coutUnitaire': -1, 'quantite': 1, 'montant': 20},
        ],
        'quantite': 1,
        'montant': 20,
        'monnaie': 'USD',
      };
      expect(sauvegardeValide({'produits': [produit], 'ventes': [vente]}), isFalse);
    });

    test('calcule la marge multi-lignes et reste compatible avec une vente ancienne', () {
      final panier = {
        'monnaie': 'USD',
        'annulee': false,
        'montant': 50,
        'quantite': 3,
        'lignes': [
          {'produitId': 'p1', 'produit': 'Sac', 'prixUnitaire': 20, 'coutUnitaire': 12, 'quantite': 2, 'montant': 40},
          {'produitId': 'p2', 'produit': 'Babouche', 'prixUnitaire': 10, 'coutUnitaire': 6, 'quantite': 1, 'montant': 10},
        ],
      };
      final ancienne = {
        'monnaie': 'USD', 'annulee': false, 'prixUnitaire': 5,
        'coutUnitaire': 3, 'quantite': 2, 'montant': 10,
      };
      expect(beneficeBrutMonnaie([panier, ancienne], 'USD'), 24);
    });

    test('accepte les reçus enrichis et refuse les références orphelines', () {
      const produit = {'id': 'article-1', 'nom': 'Sac', 'type': 'Sac', 'stock': 2, 'seuil': 1, 'prixUsd': 20, 'prixFc': 50000};
      const vente = {
        'id': 'vente-1',
        'produitId': 'article-1',
        'date': '2026-12-24T10:00:00',
        'montant': 40,
        'prixUnitaire': 20,
        'monnaie': 'USD',
        'quantite': 2,
        'reference': 'SAC-001',
      };
      expect(sauvegardeValide({
        'produits': [produit],
        'ventes': [vente],
      }), isTrue);
      expect(sauvegardeValide({
        'produits': [produit],
        'ventes': [{...vente, 'produitId': 'inconnu'}],
      }), isFalse);
      expect(sauvegardeValide({
        'produits': [produit],
        'ventes': [vente, {...vente}],
      }), isFalse);
    });
  });

  group('indicateurs commerciaux', () {
    test('additionne les transactions et exclut les ventes annulées', () {
      final ventes = [
        {
          'monnaie': 'USD',
          'montant': 50,
          'annulee': false,
          'lignes': [
            {'produitId': 'p1', 'quantite': 2, 'montant': 40},
            {'produitId': 'p2', 'quantite': 1, 'montant': 10},
          ],
        },
        {'monnaie': 'USD', 'montant': 15, 'annulee': true, 'quantite': 1},
        {'monnaie': 'FC', 'montant': 30000, 'annulee': false, 'quantite': 1},
      ];
      expect(totalMonnaie(ventes, 'USD'), 50);
      expect(totalMonnaie(ventes, 'FC'), 30000);
    });
  });

  group('validation des sauvegardes', () {
    test('refuse les photos non encodées en base64', () {
      const produit = {
        'id': 'p1', 'nom': 'Sac', 'type': 'Sac', 'stock': 1, 'seuil': 1,
        'prixUsd': 20, 'prixFc': 50000, 'photo': 'pas-une-photo!',
      };
      expect(sauvegardeValide({'produits': [produit], 'ventes': []}), isFalse);
    });

    test('refuse les identifiants de dépenses dupliqués', () {
      final depense = {
        'id': 'dep-1', 'libelle': 'Transport', 'date': '2026-12-24T10:00:00',
        'monnaie': 'USD', 'montant': 5, 'categorie': 'Transport',
      };
      expect(sauvegardeValide({
        'produits': [],
        'ventes': [],
        'depenses': [depense, {...depense}],
      }), isFalse);
    });
  });

  group('sauvegarde automatique locale', () {
    TestWidgetsFlutterBinding.ensureInitialized();

    test('conserve la version précédente valide sans secrets PIN', () async {
      SharedPreferences.setMockInitialValues({
        'donnees_boutique': jsonEncode({
          'produits': [],
          'ventes': [],
          'depenses': [],
          'taux': 1500,
          'pinHash': 'ancien-hash',
          'pinSalt': 'ancien-sel',
          'pinInitial': false,
          '_cloudBoutiqueId': 'boutique-ancienne',
          '_cloudVersion': 42,
          '_cloudRole': 'owner',
        }),
      });
      final stockage = Stockage()
        ..data = {
          'produits': [],
          'ventes': [],
          'depenses': [],
          'taux': 1600,
          'pinHash': 'nouveau-hash',
          'pinSalt': 'nouveau-sel',
        };

      await stockage.sauver();

      final prefs = await SharedPreferences.getInstance();
      final brut = prefs.getString('donnees_boutique_copie_precedente');
      expect(brut, isNotNull);
      final copie = jsonDecode(brut!) as Map<String, dynamic>;
      expect(copie['taux'], 1500);
      expect(copie.containsKey('pin'), isFalse);
      expect(copie.containsKey('pinHash'), isFalse);
      expect(copie.containsKey('pinSalt'), isFalse);
      expect(copie.containsKey('pinInitial'), isFalse);
      expect(copie.containsKey('_cloudBoutiqueId'), isFalse);
      expect(copie.containsKey('_cloudVersion'), isFalse);
      expect(copie.containsKey('_cloudRole'), isFalse);
      expect(sauvegardeValide(copie), isTrue);
    });

    test('persiste le marqueur de synchronisation avant de terminer la sauvegarde locale', () async {
      SharedPreferences.setMockInitialValues({});
      final donneesAvant = Map<String, dynamic>.from(stockage.data);
      final supabaseAvant = supabaseInitialisee;
      try {
        supabaseInitialisee = false;
        stockage.data = {
          'produits': [],
          'ventes': [],
          'depenses': [],
          'taux': 1500,
          '_cloudBoutiqueId': 'boutique-test',
          '_cloudVersion': 1,
          '_cloudRole': 'owner',
        };

        await stockage.sauver();

        final prefs = await SharedPreferences.getInstance();
        expect(prefs.getBool('cloud_sync_pending'), isTrue);
        await CloudAutoSync.reinitialiserPourChangementBoutique();
        expect(prefs.getBool('cloud_sync_pending'), isFalse);
      } finally {
        await CloudAutoSync.reinitialiserPourChangementBoutique();
        stockage.data = donneesAvant;
        supabaseInitialisee = supabaseAvant;
      }
    });

    test('récupère la dernière copie valide si le JSON principal est corrompu', () async {
      final copie = {
        'produits': [],
        'ventes': [],
        'depenses': [],
        'taux': 1500,
      };
      SharedPreferences.setMockInitialValues({
        'donnees_boutique': '{json-invalide',
        'donnees_boutique_copie_precedente': jsonEncode(copie),
      });

      final stockage = Stockage();
      await stockage.charger();

      expect(stockage.taux, 1500);
      expect(stockage.verifierPin('1234'), isTrue);
      expect(stockage.avertissementChargement, isNotNull);
      final prefs = await SharedPreferences.getInstance();
      final cleDonneesActive = 'cedjvendo_boutique_${stockage.boutiqueLocaleActiveId}_donnees';
      final donneesEnregistrees = prefs.getString(cleDonneesActive);
      expect(donneesEnregistrees, isNotNull);
      expect(donneesEnregistrees, isNot(contains('{json-invalide')));
      expect(sauvegardeValide(jsonDecode(donneesEnregistrees!)), isTrue);
    });

    test('une ancienne donnée corrompue ne bloque pas le nouvel enregistrement', () async {
      SharedPreferences.setMockInitialValues({
        'donnees_boutique': '{json-invalide',
      });
      final stockage = Stockage()
        ..data = {
          'produits': [],
          'ventes': [],
          'depenses': [],
          'taux': 1600,
        };

      await expectLater(stockage.sauver(), completes);

      final prefs = await SharedPreferences.getInstance();
      expect(prefs.getString('donnees_boutique'), contains('"taux":1600'));
      expect(prefs.getString('donnees_boutique_copie_precedente'), isNull);
    });

    test('refuse de restaurer une copie locale corrompue', () async {
      SharedPreferences.setMockInitialValues({
        'donnees_boutique_copie_precedente': '{json-invalide',
      });
      final stockage = Stockage();
      expect(await stockage.lireCopieAutomatique(), isNull);
    });
  });

  group('estDansLesSeptDerniersJours', () {
    final maintenant = DateTime(2026, 12, 24, 14, 30);

    test('inclut aujourd’hui et les six jours précédents', () {
      expect(estDansLesSeptDerniersJours(DateTime(2026, 12, 24, 9), maintenant), isTrue);
      expect(estDansLesSeptDerniersJours(DateTime(2026, 12, 18, 12), maintenant), isTrue);
    });

    test('exclut les dates antérieures à la fenêtre', () {
      expect(estDansLesSeptDerniersJours(DateTime(2026, 12, 17, 23, 59), maintenant), isFalse);
    });

    test('exclut les dates futures', () {
      expect(estDansLesSeptDerniersJours(DateTime(2026, 12, 25, 8), maintenant), isFalse);
    });
  });
}
