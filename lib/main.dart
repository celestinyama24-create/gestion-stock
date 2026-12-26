import 'dart:async';
import 'dart:convert';
import 'dart:math';
import 'dart:typed_data';

import 'package:crypto/crypto.dart';

import 'package:file_picker/file_picker.dart';
import 'package:excel/excel.dart' as xls;
import 'package:flutter/material.dart';
import 'package:pdf/pdf.dart' as pdf;
import 'package:pdf/widgets.dart' as pw;
import 'package:printing/printing.dart';
import 'package:image_picker/image_picker.dart';
import 'package:local_auth/local_auth.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:url_launcher/url_launcher.dart';
import 'services/notification_service.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'services/cloud_sync_service.dart';
import 'services/supabase_configuration.dart';
import 'screens/discussion_screen.dart';
import 'screens/centre_notifications_screen.dart';
import 'theme/palette_boutique.dart';


bool supabaseInitialisee = false;

bool sessionCloudDisponible() {
  if (!supabaseInitialisee) return false;
  try {
    return CloudSyncService.instance.isSignedIn;
  } catch (_) {
    return false;
  }
}

void Function()? activerEcouteCloudGlobal;
final ValueNotifier<int> cloudDataRevision = ValueNotifier<int>(0);

mixin CloudDataRefresh<T extends StatefulWidget> on State<T> {
  void _rafraichirApresSync() {
    if (mounted) setState(() {});
  }

  @override
  void initState() {
    super.initState();
    cloudDataRevision.addListener(_rafraichirApresSync);
  }

  @override
  void dispose() {
    cloudDataRevision.removeListener(_rafraichirApresSync);
    super.dispose();
  }
}

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  // Supabase reste facultatif tant que le projet CedjVendo n'est pas configuré.
  // Les paramètres sont injectés à la compilation, jamais codés en dur.
  try {
    supabaseInitialisee = await SupabaseConfiguration.initialiser();
  } catch (_) {
    supabaseInitialisee = false;
  }
  try {
    await NotificationService.initialize();
  } catch (_) {
    // Une erreur du service de notification ne doit pas empêcher l'ouverture.
  }
  await chargerPaletteBoutique();
  runApp(const CedjVendoApp());
}

// ===================== COULEURS =====================
Color get kBrun => couleurAccentFoncePalette;
Color get kOcre => couleurAccentPalette;
Color get kTerre => couleurAccentFoncePalette;
Color get kFond => couleurFondPalette;
const Color kVert = Color(0xFF2E7D4F);
const Color kRouge = Color(0xFFC62828);

class CedjVendoApp extends StatelessWidget {
  const CedjVendoApp({super.key});

  @override
  Widget build(BuildContext context) {
    return ValueListenableBuilder<int>(
      valueListenable: paletteBoutiqueIndex,
      builder: (context, index, child) {
        final palette = palettesBoutique[index.clamp(0, palettesBoutique.length - 1).toInt()];
        return MaterialApp(
          title: 'CedjVendo',
          debugShowCheckedModeBanner: false,
          theme: ThemeData(
            useMaterial3: true,
            fontFamily: 'sans-serif-condensed',
            colorScheme: ColorScheme.fromSeed(seedColor: palette.principale, primary: palette.principale, secondary: palette.secondaire),
            scaffoldBackgroundColor: palette.fond,
            appBarTheme: AppBarTheme(
              backgroundColor: palette.barre,
              foregroundColor: Colors.white,
              centerTitle: false,
              elevation: 0,
              titleTextStyle: TextStyle(color: Colors.white, fontSize: 18, fontWeight: FontWeight.w800, letterSpacing: -0.2),
            ),
            navigationBarTheme: NavigationBarThemeData(
              indicatorColor: palette.secondaire.withValues(alpha: 0.20),
              iconTheme: WidgetStateProperty.resolveWith((states) => IconThemeData(
                color: states.contains(WidgetState.selected) ? palette.principale : couleurTexteSecondairePalette,
              )),
              labelTextStyle: WidgetStateProperty.resolveWith((states) => TextStyle(
                color: states.contains(WidgetState.selected) ? palette.principale : couleurTexteSecondairePalette,
                fontSize: 10,
                fontWeight: FontWeight.w700,
              )),
            ),
            elevatedButtonTheme: ElevatedButtonThemeData(
              style: ElevatedButton.styleFrom(
                backgroundColor: palette.principale,
                foregroundColor: Colors.white,
                elevation: 0,
                padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 15),
                shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(15)),
              ),
            ),
            textButtonTheme: TextButtonThemeData(
              style: TextButton.styleFrom(foregroundColor: palette.principale),
            ),
            outlinedButtonTheme: OutlinedButtonThemeData(
              style: OutlinedButton.styleFrom(
                foregroundColor: palette.principale,
                side: BorderSide(color: palette.principale.withValues(alpha: 0.55)),
              ),
            ),
            floatingActionButtonTheme: FloatingActionButtonThemeData(
              backgroundColor: palette.principale,
              foregroundColor: Colors.white,
            ),
            progressIndicatorTheme: ProgressIndicatorThemeData(
              color: palette.principale,
              linearTrackColor: palette.secondaire.withValues(alpha: 0.18),
            ),
            checkboxTheme: CheckboxThemeData(
              fillColor: WidgetStateProperty.resolveWith((states) =>
                states.contains(WidgetState.selected) ? palette.principale : null),
            ),
            switchTheme: SwitchThemeData(
              thumbColor: WidgetStateProperty.resolveWith((states) =>
                states.contains(WidgetState.selected) ? palette.principale : null),
              trackColor: WidgetStateProperty.resolveWith((states) =>
                states.contains(WidgetState.selected) ? palette.secondaire.withValues(alpha: 0.45) : null),
            ),
            dividerTheme: DividerThemeData(
              color: palette.secondaire.withValues(alpha: 0.22),
              thickness: 1,
            ),
            inputDecorationTheme: InputDecorationTheme(
              filled: true,
              fillColor: Colors.white,
              border: OutlineInputBorder(borderRadius: BorderRadius.circular(14)),
            ),
          ),
          home: supabaseInitialisee ? const AuthGate() : const AccueilScreen(),
        );
      },
    );
  }
}

// ===================== DONNÉES (stockées dans le téléphone) =====================
class Stockage {
  static const _cleHistorique = 'donnees_boutique';
  static const _cleCopieHistorique = 'donnees_boutique_copie_precedente';
  static const _cleRegistre = 'cedjvendo_boutiques_locales_v1';
  static const _cleActive = 'cedjvendo_boutique_locale_active_v1';
  Map<String, dynamic> data = {};
  String? avertissementChargement;
  List<Map<String, dynamic>> boutiquesLocales = [];
  String? boutiqueLocaleActiveId;

  String get _cle => boutiqueLocaleActiveId == null
      ? _cleHistorique
      : 'cedjvendo_boutique_${boutiqueLocaleActiveId}_donnees';
  String get _cleCopieAutomatique => boutiqueLocaleActiveId == null
      ? _cleCopieHistorique
      : 'cedjvendo_boutique_${boutiqueLocaleActiveId}_copie';

  String get nomBoutiqueLocaleActive {
    final boutique = boutiquesLocales.where((b) => b['id']?.toString() == boutiqueLocaleActiveId);
    return boutique.isEmpty ? 'Ma boutique' : boutique.first['nom'].toString();
  }

  void _etiqueterDonneesBoutique(Map<String, dynamic> cible, String id) {
    final nom = boutiquesLocales.firstWhere(
      (b) => b['id']?.toString() == id,
      orElse: () => <String, dynamic>{'nom': 'Ma boutique'},
    )['nom'].toString();
    cible['_boutiqueLocaleId'] = id;
    cible['_boutiqueLocaleNom'] = nom;
    final produits = cible['produits'];
    if (produits is List) {
      for (final p in produits.whereType<Map>()) {
        p['boutiqueId'] = id;
        p['boutiqueNom'] = nom;
      }
    }
    final depenses = cible['depenses'];
    if (depenses is List) {
      for (final d in depenses.whereType<Map>()) {
        d['boutiqueId'] = id;
        d['boutiqueNom'] = nom;
      }
    }
    final ventes = cible['ventes'];
    if (ventes is List) {
      for (final v in ventes.whereType<Map>()) {
        v['boutiqueId'] = id;
        v['boutiqueNom'] = nom;
        final lignes = v['lignes'];
        if (lignes is List) {
          for (final l in lignes.whereType<Map>()) {
            l['boutiqueId'] = id;
            l['boutiqueNom'] = nom;
          }
        }
      }
    }
  }

  Future<void> _sauverRegistre(SharedPreferences prefs) async {
    final ok = await prefs.setString(_cleRegistre, jsonEncode(boutiquesLocales));
    if (!ok) throw StateError('Impossible d’enregistrer les boutiques locales.');
  }

  Future<void> creerBoutiqueLocale(String nom) async {
    final libelle = nom.trim();
    if (libelle.isEmpty) throw ArgumentError('Saisis le nom de la boutique.');
    if (boutiquesLocales.any((b) => (b['nom'] ?? '').toString().trim().toLowerCase() == libelle.toLowerCase())) {
      throw ArgumentError('Une boutique porte déjà ce nom.');
    }
    await sauver(synchroniserCloud: false);
    final securite = <String, dynamic>{
      if (data['pinHash'] != null) 'pinHash': data['pinHash'],
      if (data['pinSalt'] != null) 'pinSalt': data['pinSalt'],
      if (data['pinInitial'] != null) 'pinInitial': data['pinInitial'],
    };
    final id = 'boutique_${DateTime.now().microsecondsSinceEpoch}_${Random.secure().nextInt(100000)}';
    final nouvellesDonnees = <String, dynamic>{
      'produits': <dynamic>[], 'ventes': <dynamic>[], 'depenses': <dynamic>[], 'taux': 0.0,
      ...securite,
    };
    _etiqueterDonneesBoutique(nouvellesDonnees, id);
    final prefs = await SharedPreferences.getInstance();
    final cleDonnees = 'cedjvendo_boutique_${id}_donnees';
    if (!await prefs.setString(cleDonnees, jsonEncode(nouvellesDonnees))) {
      throw StateError('Impossible de créer les données de cette boutique.');
    }
    boutiquesLocales.add({'id': id, 'nom': libelle, 'creeLe': DateTime.now().toIso8601String()});
    try {
      await _sauverRegistre(prefs);
    } catch (_) {
      boutiquesLocales.removeWhere((b) => b['id'] == id);
      await prefs.remove(cleDonnees);
      rethrow;
    }
    await activerBoutiqueLocale(id);
  }

  Future<void> activerBoutiqueLocale(String id) async {
    if (id == boutiqueLocaleActiveId) return;
    if (!boutiquesLocales.any((b) => b['id']?.toString() == id)) {
      throw ArgumentError('Boutique locale introuvable.');
    }
    await sauver(synchroniserCloud: false);
    final prefs = await SharedPreferences.getInstance();
    final anciennesDonnees = data;
    final ancienId = boutiqueLocaleActiveId;
    try {
      final brut = prefs.getString('cedjvendo_boutique_${id}_donnees');
      Map<String, dynamic> nouvellesDonnees = {};
      if (brut != null) {
        final valeur = jsonDecode(brut);
        if (valeur is! Map || valeur['produits'] is! List || valeur['ventes'] is! List || (valeur['depenses'] != null && valeur['depenses'] is! List)) {
          throw const FormatException('Les données de cette boutique sont invalides.');
        }
        nouvellesDonnees = Map<String, dynamic>.from(valeur);
      }
      nouvellesDonnees.putIfAbsent('produits', () => <dynamic>[]);
      nouvellesDonnees.putIfAbsent('ventes', () => <dynamic>[]);
      nouvellesDonnees.putIfAbsent('depenses', () => <dynamic>[]);
      nouvellesDonnees.putIfAbsent('taux', () => 0.0);
      for (final cle in ['pinHash', 'pinSalt', 'pinInitial']) {
        if (anciennesDonnees.containsKey(cle)) nouvellesDonnees[cle] = anciennesDonnees[cle];
      }
      nouvellesDonnees.remove('_cloudBoutiqueId');
      nouvellesDonnees.remove('_cloudVersion');
      nouvellesDonnees.remove('_cloudRole');
      _etiqueterDonneesBoutique(nouvellesDonnees, id);
      boutiqueLocaleActiveId = id;
      data = nouvellesDonnees;
      await sauver(synchroniserCloud: false);
      if (!await prefs.setString(_cleActive, id)) {
        throw StateError('Impossible de mémoriser la boutique active.');
      }
      await CloudAutoSync.reinitialiserPourChangementBoutique();
      cloudDataRevision.value++;
    } catch (_) {
      boutiqueLocaleActiveId = ancienId;
      data = anciennesDonnees;
      rethrow;
    }
  }

  Future<void> transfererStock({required String produitId, required String destinationId, required int quantite}) async {
    if (quantite <= 0) throw ArgumentError('La quantité doit être supérieure à zéro.');
    final sourceId = boutiqueLocaleActiveId;
    if (sourceId == null || sourceId == destinationId) {
      throw ArgumentError('Choisis une autre boutique comme destination.');
    }
    final destination = boutiquesLocales.where((b) => b['id']?.toString() == destinationId);
    if (destination.isEmpty) throw ArgumentError('La boutique de destination est introuvable.');
    final produitSource = produits.where((p) => p['id']?.toString() == produitId);
    if (produitSource.isEmpty) throw ArgumentError('Cet article n’existe plus dans la boutique de départ.');
    await sauver(synchroniserCloud: false);
    final prefs = await SharedPreferences.getInstance();
    final cleSource = 'cedjvendo_boutique_${sourceId}_donnees';
    final cleDestination = 'cedjvendo_boutique_${destinationId}_donnees';
    final brutSource = prefs.getString(cleSource);
    final brutDestination = prefs.getString(cleDestination);
    if (brutSource == null || brutDestination == null) {
      throw StateError('Les données d’une des boutiques sont introuvables.');
    }
    final sourceData = Map<String, dynamic>.from(jsonDecode(brutSource) as Map);
    final destinationData = Map<String, dynamic>.from(jsonDecode(brutDestination) as Map);
    final sourceProducts = (sourceData['produits'] as List).map((e) => Map<String, dynamic>.from(e as Map)).toList();
    final destinationProducts = (destinationData['produits'] as List).map((e) => Map<String, dynamic>.from(e as Map)).toList();
    final sourceProduct = sourceProducts.firstWhere((p) => p['id']?.toString() == produitId);
    final stockSource = (sourceProduct['stock'] as num).toInt();
    if (quantite > stockSource) throw ArgumentError('Stock insuffisant : seulement $stockSource unité(s) disponible(s).');
    String normaliser(dynamic v) => (v ?? '').toString().trim().toLowerCase().replaceAll(RegExp(r'\s+'), ' ');
    final nom = normaliser(sourceProduct['nom']);
    final marque = normaliser(sourceProduct['marque']);
    final modele = normaliser(sourceProduct['modele'] ?? sourceProduct['taille']);
    final existant = destinationProducts.where((p) =>
      normaliser(p['nom']) == nom &&
      normaliser(p['marque']) == marque &&
      normaliser(p['modele'] ?? p['taille']) == modele &&
      normaliser(p['type']) == normaliser(sourceProduct['type'])
    );
    final destinationBoutiqueNom = destination.first['nom'].toString();
    final produitDestinationId = existant.isNotEmpty
      ? existant.first['id'].toString()
      : '${destinationId}_${DateTime.now().microsecondsSinceEpoch}_${Random.secure().nextInt(100000)}';
    if (existant.isNotEmpty) {
      final p = existant.first;
      p['stock'] = (p['stock'] as num).toInt() + quantite;
    } else {
      final copie = Map<String, dynamic>.from(sourceProduct)
        ..['id'] = produitDestinationId
        ..['stock'] = quantite
        ..['boutiqueId'] = destinationId
        ..['boutiqueNom'] = destinationBoutiqueNom;
      destinationProducts.add(copie);
    }
    sourceProduct['stock'] = stockSource - quantite;
    final transfertId = 'transfert_${DateTime.now().microsecondsSinceEpoch}_${Random.secure().nextInt(100000)}';
    final date = DateTime.now().toIso8601String();
    final entree = <String, dynamic>{
      'id': transfertId, 'date': date, 'quantite': quantite,
      'produit': sourceProduct['nom'], 'marque': sourceProduct['marque'] ?? '',
      'modele': sourceProduct['modele'] ?? sourceProduct['taille'] ?? '',
      'boutiqueSourceId': sourceId, 'boutiqueSourceNom': nomBoutiqueLocaleActive,
      'boutiqueDestinationId': destinationId, 'boutiqueDestinationNom': destinationBoutiqueNom,
      'produitSourceId': produitId, 'produitDestinationId': produitDestinationId,
      'sens': 'sortie',
    };
    final sortie = Map<String, dynamic>.from(entree)..['sens'] = 'entrée';
    final historiquesSource = List<dynamic>.from(sourceData['transferts'] is List ? sourceData['transferts'] as List : <dynamic>[])..add(entree);
    final historiquesDestination = List<dynamic>.from(destinationData['transferts'] is List ? destinationData['transferts'] as List : <dynamic>[])..add(sortie);
    sourceData['produits'] = sourceProducts;
    sourceData['transferts'] = historiquesSource;
    destinationData['produits'] = destinationProducts;
    destinationData['transferts'] = historiquesDestination;
    sourceData['_boutiqueLocaleId'] = sourceId;
    sourceData['_boutiqueLocaleNom'] = nomBoutiqueLocaleActive;
    destinationData['_boutiqueLocaleId'] = destinationId;
    destinationData['_boutiqueLocaleNom'] = destinationBoutiqueNom;
    final brutDestinationAvant = brutDestination;
    if (!await prefs.setString(cleDestination, jsonEncode(destinationData))) {
      throw StateError('Le stock de destination n’a pas pu être enregistré.');
    }
    try {
      if (!await prefs.setString(cleSource, jsonEncode(sourceData))) {
        throw StateError('Le stock de départ n’a pas pu être enregistré.');
      }
    } catch (_) {
      await prefs.setString(cleDestination, brutDestinationAvant);
      rethrow;
    }
    data = sourceData;
    cloudDataRevision.value++;
  }

  String _empreinte(String pin, String sel) =>
      sha256.convert(utf8.encode('$sel:$pin')).toString();

  Future<void> charger() async {
    final prefs = await SharedPreferences.getInstance();
    // Migration unique : les anciennes données deviennent la première boutique.
    final registreBrut = prefs.getString(_cleRegistre);
    if (registreBrut != null) {
      try {
        final valeur = jsonDecode(registreBrut);
        if (valeur is List) {
          boutiquesLocales = valeur.whereType<Map>()
              .map((e) => Map<String, dynamic>.from(e))
              .where((e) => (e['id'] ?? '').toString().isNotEmpty).toList();
        }
      } catch (_) {
        avertissementChargement = 'La liste des boutiques locales est illisible ; les anciennes données sont conservées.';
      }
    }
    if (boutiquesLocales.isEmpty) {
      final id = 'boutique_${DateTime.now().microsecondsSinceEpoch}';
      final ancien = prefs.getString(_cleHistorique);
      if (ancien != null && !await prefs.setString('cedjvendo_boutique_${id}_donnees', ancien)) {
        throw StateError('Impossible de migrer les données existantes.');
      }
      final ancienneCopie = prefs.getString(_cleCopieHistorique);
      if (ancienneCopie != null) {
        await prefs.setString('cedjvendo_boutique_${id}_copie', ancienneCopie);
      }
      boutiquesLocales = [{'id': id, 'nom': 'Ma boutique', 'creeLe': DateTime.now().toIso8601String()}];
      await _sauverRegistre(prefs);
      await prefs.setString(_cleActive, id);
    }
    var idActif = prefs.getString(_cleActive);
    if (!boutiquesLocales.any((b) => b['id']?.toString() == idActif)) {
      idActif = boutiquesLocales.first['id'].toString();
      await prefs.setString(_cleActive, idActif);
    }
    boutiqueLocaleActiveId = idActif;
    final brut = prefs.getString(_cle);
    if (brut != null) {
      try {
        final decodee = jsonDecode(brut);
        if (decodee is! Map) {
          throw const FormatException('Les données locales ne sont pas un objet JSON.');
        }
        data = Map<String, dynamic>.from(decodee);
      } catch (_) {
        // Ne jamais bloquer l'ouverture sur un JSON local endommagé.
        // Tenter d'abord la dernière copie automatique valide.
        final brutCopie = prefs.getString(_cleCopieAutomatique);
        Map<String, dynamic>? copie;
        if (brutCopie != null) {
          try {
            final decodee = jsonDecode(brutCopie);
            if (sauvegardeValide(decodee)) {
              copie = Map<String, dynamic>.from(decodee as Map);
            }
          } catch (_) {
            // Une copie invalide ne doit pas empêcher le démarrage.
          }
        }
        if (copie != null) {
          data = copie
            ..remove('_cloudBoutiqueId')
            ..remove('_cloudVersion')
            ..remove('_cloudRole');
          await CloudAutoSync.reinitialiserPourChangementBoutique();
          avertissementChargement =
              'Les données locales étaient endommagées. La dernière copie automatique valide a été récupérée.';
        } else {
          await prefs.setString('donnees_boutique_corrompues', brut);
          data = {};
          await CloudAutoSync.reinitialiserPourChangementBoutique();
          avertissementChargement =
              'Les données locales étaient illisibles et aucune copie valide n’a été trouvée. Le fichier endommagé a été conservé pour récupération.';
        }
      }
    }
    data.putIfAbsent('produits', () => <dynamic>[]);
    data.putIfAbsent('ventes', () => <dynamic>[]);
    data.putIfAbsent('depenses', () => <dynamic>[]);
    data.putIfAbsent('taux', () => 0.0);
    _etiqueterDonneesBoutique(data, boutiqueLocaleActiveId!);

    // Migration transparente des anciens PIN enregistrés en clair.
    if (data['pinHash'] == null || data['pinSalt'] == null) {
      final ancienPin = (data['pin'] ?? '1234').toString();
      await definirPin(ancienPin, initial: ancienPin == '1234');
    } else {
      data.putIfAbsent('pinInitial', () => false);
      await sauver(synchroniserCloud: false);
    }
    if (avertissementChargement != null) {
      CloudAutoSync.statut.value = avertissementChargement;
    }
  }

  Future<void> sauver({bool synchroniserCloud = true}) async {
    final prefs = await SharedPreferences.getInstance();

    // Conserver la dernière version valide avant chaque modification.
    final precedente = prefs.getString(_cle);
    if (precedente != null) {
      try {
        final decodee = jsonDecode(precedente);
        if (decodee is Map && sauvegardeValide(decodee)) {
          final copie = Map<String, dynamic>.from(decodee)
            ..remove('pin')
            ..remove('pinHash')
            ..remove('pinSalt')
            ..remove('pinInitial')
            ..remove('_cloudBoutiqueId')
            ..remove('_cloudVersion')
            ..remove('_cloudRole');
          await prefs.setString(_cleCopieAutomatique, jsonEncode(copie));
        }
      } catch (_) {
        // Une ancienne copie corrompue ne doit jamais bloquer l'enregistrement.
      }
    }

    final ok = await prefs.setString(_cle, jsonEncode(data));
    if (!ok) {
      throw StateError('Impossible d’écrire les données de la boutique dans le stockage local.');
    }
    if (synchroniserCloud) await CloudAutoSync.programmer();
  }

  Future<Map<String, dynamic>?> lireCopieAutomatique() async {
    final prefs = await SharedPreferences.getInstance();
    final brut = prefs.getString(_cleCopieAutomatique);
    if (brut == null) return null;
    try {
      final valeur = jsonDecode(brut);
      if (!sauvegardeValide(valeur)) return null;
      return Map<String, dynamic>.from(valeur as Map);
    } catch (_) {
      return null;
    }
  }

  Future<void> definirPin(String pin, {bool initial = false}) async {
    final anciennesDonnees = Map<String, dynamic>.from(data);
    final aleatoire = Random.secure();
    final sel = List.generate(
      16,
      (_) => aleatoire.nextInt(256).toRadixString(16).padLeft(2, '0'),
    ).join();
    data['pinSalt'] = sel;
    data['pinHash'] = _empreinte(pin, sel);
    data['pinInitial'] = initial;
    data.remove('pin');
    try {
      await sauver(synchroniserCloud: false);
    } catch (_) {
      data = anciennesDonnees;
      rethrow;
    }
  }

  bool verifierPin(String candidat) {
    final sel = data['pinSalt']?.toString();
    final hash = data['pinHash']?.toString();
    if (sel == null || hash == null) return false;
    return _empreinte(candidat, sel) == hash;
  }

  bool get pinInitial => data['pinInitial'] == true;

  List<Map<String, dynamic>> get produits =>
      (data['produits'] as List).cast<Map<String, dynamic>>();

  List<Map<String, dynamic>> get ventes =>
      (data['ventes'] as List).cast<Map<String, dynamic>>();

  double get taux => (data['taux'] as num).toDouble();

  set taux(double valeur) => data['taux'] = valeur;
}

final Stockage stockage = Stockage();

/// Synchronisation automatique différée, protégée par la version du serveur.
class CloudAutoSync {
  static Timer? _debounce;
  static Future<void> _file = Future<void>.value();
  static bool _modificationEnAttente = false;
  static bool _enCours = false;
  static bool _conflit = false;
  static bool _receptionEnCours = false;
  static bool _receptionARejouer = false;
  static int _revisionLocale = 0;
  static const String _cleModificationEnAttente = 'cloud_sync_pending';
  static final ValueNotifier<String?> statut = ValueNotifier<String?>(null);

  static Future<void> programmer() async {
    if (stockage.data['_cloudBoutiqueId'] == null ||
        stockage.data['_cloudRole']?.toString() == 'viewer') return;
    _modificationEnAttente = true;
    _revisionLocale++;
    // Persister le marqueur avant de rendre l'enregistrement local terminé :
    // si Android ferme l'application juste après une vente hors ligne,
    // la synchronisation reprendra au prochain démarrage.
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setBool(_cleModificationEnAttente, true);
    } catch (_) {
      // La donnée locale reste enregistrée même si le marqueur échoue.
    }
    if (!sessionCloudDisponible()) {
      statut.value = 'Modification enregistrée localement ; connecte-toi pour la synchroniser.';
      return;
    }
    if (_conflit) {
      statut.value = 'Modifications locales en attente : conflit à résoudre dans Synchronisation cloud.';
      return;
    }
    _debounce?.cancel();
    _debounce = Timer(const Duration(milliseconds: 700), () {
      _file = _file.then((_) => _envoyer()).catchError((_) {});
    });
  }

  static void reprendre() {
    if (_modificationEnAttente && !_conflit) {
      _debounce?.cancel();
      _debounce = Timer(const Duration(milliseconds: 300), () {
        _file = _file.then((_) => _envoyer()).catchError((_) {});
      });
    }
  }

  static Future<void> _envoyer() async {
    if (!_modificationEnAttente || _enCours || _receptionEnCours || _conflit) return;
    final id = stockage.data['_cloudBoutiqueId']?.toString();
    final version = stockage.data['_cloudVersion'];
    final role = stockage.data['_cloudRole']?.toString();
    if (id == null || (role != 'owner' && role != 'admin' && role != 'editor')) return;
    if (version is! num) {
      statut.value = 'Associe d’abord les données à cette boutique avec une première importation.';
      return;
    }
    if (!sessionCloudDisponible()) {
      statut.value = 'Modifications conservées sur ce téléphone ; connecte-toi pour les synchroniser.';
      return;
    }
    final revision = _revisionLocale;
    final donnees = Map<String, dynamic>.from(stockage.data);
    if (!sauvegardeValide(donnees)) {
      statut.value = 'Données locales conservées ; synchronisation suspendue car leur format doit être vérifié.';
      return;
    }
    _enCours = true;
    var replanifier = false;
    statut.value = 'Synchronisation automatique en cours…';
    try {
      final resultat = await CloudSyncService.instance.enregistrerInstantane(
        boutiqueId: id,
        donnees: donnees,
        versionAttendue: version.toInt(),
      );
      // Un changement de boutique pendant la requête ne doit jamais
      // rattacher la version de l'ancienne boutique aux données courantes.
      if (stockage.data['_cloudBoutiqueId']?.toString() != id) {
        replanifier = _modificationEnAttente;
        statut.value = 'Boutique changée pendant la synchronisation. Importe ses données avant toute modification cloud.';
        return;
      }
      if (!resultat.saved) {
        _conflit = true;
        statut.value = 'Conflit détecté : aucune donnée n’a été écrasée. Ouvre Synchronisation cloud et importe après vérification.';
        return;
      }
      stockage.data['_cloudVersion'] = resultat.version;
      await stockage.sauver(synchroniserCloud: false);
      if (_revisionLocale == revision) {
        _modificationEnAttente = false;
        try {
          final prefs = await SharedPreferences.getInstance();
          await prefs.setBool(_cleModificationEnAttente, false);
        } catch (_) {
          // La version cloud est déjà enregistrée ; le prochain démarrage revérifiera.
        }
      } else {
        replanifier = true;
      }
      statut.value = 'Synchronisé automatiquement · version ${resultat.version}.';
    } catch (_) {
      statut.value = 'Hors ligne ou service indisponible : les données restent enregistrées sur ce téléphone. Nouvelle tentative dans quelques secondes.';
      Timer(const Duration(seconds: 15), reprendre);
    } finally {
      _enCours = false;
      if (replanifier && _modificationEnAttente && !_conflit) {
        reprendre();
      } else {
        _rejouerReceptionSiNecessaire();
      }
    }
  }

  static void _rejouerReceptionSiNecessaire() {
    if (_receptionARejouer &&
        !_modificationEnAttente &&
        !_conflit &&
        !_enCours &&
        !_receptionEnCours) {
      _receptionARejouer = false;
      unawaited(recevoirInstantane());
    }
  }

  static Future<void> restaurerEtat() async {
    final prefs = await SharedPreferences.getInstance();
    _modificationEnAttente = prefs.getBool(_cleModificationEnAttente) ?? false;
    if (_modificationEnAttente) _revisionLocale++;
  }

  static Future<void> recevoirInstantane() async {
    if (_modificationEnAttente || _conflit || !sessionCloudDisponible()) return;
    if (_enCours || _receptionEnCours) {
      _receptionARejouer = true;
      return;
    }
    final id = stockage.data['_cloudBoutiqueId']?.toString();
    final versionLocaleInitiale = stockage.data['_cloudVersion'];
    if (id == null || versionLocaleInitiale is! num) return;
    _receptionEnCours = true;
    try {
      final distant = await CloudSyncService.instance.lireInstantane(id);
      if (stockage.data['_cloudBoutiqueId']?.toString() != id) return;
      if (_modificationEnAttente || _enCours || _conflit) return;
      final versionLocale = stockage.data['_cloudVersion'];
      if (versionLocale is num && distant.version <= versionLocale.toInt()) return;
      final donnees = distant.remoteData;
      if (donnees == null || !sauvegardeValide(donnees)) {
        statut.value = 'Une mise à jour distante existe, mais elle n’a pas passé la validation.';
        return;
      }
      for (final cle in ['pinHash', 'pinSalt', 'pinInitial']) {
        if (stockage.data.containsKey(cle)) donnees[cle] = stockage.data[cle];
      }
      stockage._etiqueterDonneesBoutique(donnees, stockage.boutiqueLocaleActiveId!);
      donnees['_cloudBoutiqueId'] = id;
      donnees['_cloudVersion'] = distant.version;
      donnees['_cloudRole'] = stockage.data['_cloudRole'];
      stockage.data = donnees;
      await stockage.sauver(synchroniserCloud: false);
      cloudDataRevision.value++;
      statut.value = 'Données mises à jour automatiquement · version ${distant.version}.';
    } catch (_) {
      statut.value = 'Mise à jour distante momentanément indisponible.';
    } finally {
      _receptionEnCours = false;
      _rejouerReceptionSiNecessaire();
    }
  }

  static Future<void> reinitialiserPourChangementBoutique() async {
    _debounce?.cancel();
    _modificationEnAttente = false;
    _conflit = false;
    _receptionARejouer = false;
    _revisionLocale++;
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setBool(_cleModificationEnAttente, false);
    } catch (_) {
      // L'association reste réinitialisée en mémoire.
    }
    statut.value = 'Boutique sélectionnée. Importe ses données cloud avant de les modifier.';
  }

  static bool commencerImportationManuelle() {
    if (_enCours || _receptionEnCours) return false;
    _debounce?.cancel();
    _receptionEnCours = true;
    return true;
  }

  static void terminerImportationManuelle() {
    _receptionEnCours = false;
    _receptionARejouer = false;
    if (_modificationEnAttente && !_conflit) {
      reprendre();
    } else if (!_conflit) {
      // Reprendre la lecture après le verrou pour ne pas manquer un événement
      // Realtime arrivé pendant l'importation manuelle.
      unawaited(recevoirInstantane());
    }
  }

  static Future<void> confirmerImportation() async {
    _debounce?.cancel();
    _revisionLocale++;
    _modificationEnAttente = false;
    _conflit = false;
    _receptionARejouer = false;
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setBool(_cleModificationEnAttente, false);
    } catch (_) {
      // L'importation reste valide même si le marqueur local ne peut être effacé.
    }
    statut.value = 'Données cloud importées et synchronisées.';
  }
}

/// Rôle de la boutique sélectionnée, récupéré depuis les adhésions Supabase.
bool get estInviteLectureSeule => stockage.data['_cloudRole']?.toString() == 'viewer';

bool verifierDroitEcriture(BuildContext context) {
  if (!estInviteLectureSeule) return true;
  message(context, 'Accès en lecture seule : cette action est réservée aux membres autorisés.');
  return false;
}

Future<void> actualiserRoleBoutiqueLocal() async {
  if (!supabaseInitialisee || !CloudSyncService.instance.isSignedIn) return;
  try {
    final membres = await CloudSyncService.instance.mesBoutiques();
    final boutiqueLiee = stockage.data['_cloudBoutiqueId']?.toString();
    Map<String, dynamic>? selection;
    for (final membre in membres) {
      if (membre['boutique_id']?.toString() == boutiqueLiee) {
        selection = membre;
        break;
      }
    }
    selection ??= membres.isNotEmpty ? membres.first : null;
    final nouvelleBoutiqueId = selection?['boutique_id']?.toString();
    if (nouvelleBoutiqueId != boutiqueLiee) {
      await CloudAutoSync.reinitialiserPourChangementBoutique();
      stockage.data.remove('_cloudVersion');
    }
    if (selection == null) {
      stockage.data.remove('_cloudRole');
      stockage.data.remove('_cloudBoutiqueId');
      stockage.data.remove('_cloudVersion');
    } else {
      stockage.data['_cloudBoutiqueId'] = selection['boutique_id'];
      stockage.data['_cloudRole'] = selection['role'];
    }
    await stockage.sauver(synchroniserCloud: false);
    CloudAutoSync.reprendre();
  } catch (_) {
    // Conserver le dernier rôle connu si le réseau est indisponible.
  }
}

const List<String> typesArticle = ['Babouche', 'Sac', 'Autre'];

// ===================== SAISIE NUMÉRIQUE =====================
double? nombreSaisi(String valeur) {
  var nettoye = valeur.toUpperCase()
      .replaceAll(RegExp(r'(USD|CDF|FC|DOLLARS?|FRANCS?|US)'), '')
      .replaceAll(RegExp(r'[\s\u00A0$€£₣]'), '');
  if (nettoye.isEmpty ||
      !RegExp(r'^-?[0-9][0-9,.-]*$').hasMatch(nettoye)) {
    return null;
  }

  var signe = '';
  if (nettoye.startsWith('-')) {
    signe = '-';
    nettoye = nettoye.substring(1);
  }
  final virgules = nettoye.split(',').length - 1;
  final points = nettoye.split('.').length - 1;
  String partieEntiere;
  String partieDecimale = '';

  if (virgules > 0 && points > 0) {
    final separateurDecimal =
        nettoye.lastIndexOf(',') > nettoye.lastIndexOf('.') ? ',' : '.';
    final separateurMilliers = separateurDecimal == ',' ? '.' : ',';
    if (nettoye.split(separateurDecimal).length != 2) return null;
    final indexDecimal = nettoye.lastIndexOf(separateurDecimal);
    final entierBrut = nettoye.substring(0, indexDecimal);
    partieDecimale = nettoye.substring(indexDecimal + 1);
    if (partieDecimale.isEmpty ||
        !RegExp(r'^\d+$').hasMatch(partieDecimale)) {
      return null;
    }
    final groupes = entierBrut.split(separateurMilliers);
    if (groupes.first.isEmpty ||
        !RegExp(r'^\d{1,3}$').hasMatch(groupes.first) ||
        groupes.skip(1).any((g) => !RegExp(r'^\d{3}$').hasMatch(g))) {
      return null;
    }
    partieEntiere = groupes.join();
  } else {
    final separateur = virgules > 0 ? ',' : '.';
    final nombreSeparateurs = virgules + points;
    if (nombreSeparateurs > 1) {
      final groupes = nettoye.split(separateur);
      if (groupes.first.isEmpty ||
          !RegExp(r'^\d{1,3}$').hasMatch(groupes.first) ||
          groupes.skip(1).any((g) => !RegExp(r'^\d{3}$').hasMatch(g))) {
        return null;
      }
      partieEntiere = groupes.join();
    } else if (nombreSeparateurs == 1) {
      final morceaux = nettoye.split(separateur);
      final avant = morceaux.first;
      final apres = morceaux.last;
      if (avant.isEmpty || !RegExp(r'^\d+$').hasMatch(avant)) return null;
      if (apres.isEmpty) {
        partieEntiere = avant;
      } else if (!RegExp(r'^\d+$').hasMatch(apres)) {
        return null;
      } else if (apres.length == 3) {
        partieEntiere = avant + apres;
      } else {
        partieEntiere = avant;
        partieDecimale = apres;
      }
    } else {
      partieEntiere = nettoye;
    }
  }

  return double.tryParse(
    '$signe$partieEntiere${partieDecimale.isEmpty ? '' : '.$partieDecimale'}',
  );
}

int? entierSaisi(String valeur) {
  final nombre = nombreSaisi(valeur);
  if (nombre == null || !nombre.isFinite || nombre < 0 || nombre % 1 != 0) {
    return null;
  }
  return nombre.toInt();
}

// ===================== OUTILS D'AFFICHAGE =====================
String montant(double valeur, String monnaie) {
  return monnaie == 'USD'
      ? '${valeur.toStringAsFixed(2)} \$'
      : '${valeur.toStringAsFixed(0)} FC';
}

String _prix(dynamic valeur, String monnaie) => montant((valeur as num).toDouble(), monnaie);

IconData iconeType(String type) {
  switch (type) {
    case 'Sac':
      return Icons.shopping_bag;
    case 'Babouche':
      return Icons.hiking;
    default:
      return Icons.category;
  }
}

String libelleArticle(Map<String, dynamic> p) {
  final ref = (p['reference'] ?? '').toString();
  final prefixe = ref.isEmpty ? '' : '[$ref] ';
  final marque = (p['marque'] ?? '').toString().trim();
  final nomComplet = marque.isEmpty ? p['nom'] : '${p['nom']} · $marque';
  final modele = (p['modele'] ?? p['taille'] ?? '').toString().trim();
  final details = modele;
  final suite = details.isEmpty ? '' : ' · $details';
  return '$prefixe$nomComplet$suite · ${montant((p['prixUsd'] as num).toDouble(), 'USD')} / ${montant((p['prixFc'] as num).toDouble(), 'FC')}';
}

String detailsVariante(Map<String, dynamic> p) {
  final details = <String>[];
  final modele = (p['modele'] ?? p['taille'] ?? '').toString().trim();
  if (modele.isNotEmpty) details.add('Modèle $modele');
  return details.isEmpty ? 'Variante non précisée' : details.join(' · ');
}

double totalMonnaie(List<Map<String, dynamic>> ventes, String monnaie) {
  return ventes
      .where((v) => v['monnaie'] == monnaie && v['annulee'] != true)
      .fold(0.0, (somme, v) => somme + (v['montant'] as num).toDouble());
}


double totalDepensesMonnaie(List<Map<String, dynamic>> depenses, String monnaie) => depenses
    .where((d) => d['monnaie'] == monnaie)
    .fold<double>(0, (s, d) => s + (d['montant'] as num).toDouble());

List<Map<String, dynamic>> lignesVente(Map<String, dynamic> vente) {
  final lignes = vente['lignes'];
  if (lignes is List) {
    return lignes.whereType<Map>().map((e) => Map<String, dynamic>.from(e)).toList();
  }
  // Compatibilité avec les transactions historiques mono-article.
  final qte = (vente['quantite'] as num).toInt();
  final total = (vente['montant'] as num).toDouble();
  final prix = (vente['prixUnitaire'] as num?)?.toDouble() ?? total / qte;
  return [{
    'boutiqueId': vente['boutiqueId'],
    'boutiqueNom': vente['boutiqueNom'],
    'produitId': vente['produitId'],
    'produit': vente['produit'] ?? 'Article',
    'reference': vente['reference'] ?? '',
    'prixUnitaire': prix,
    if (vente['coutUnitaire'] != null) 'coutUnitaire': vente['coutUnitaire'],
    'quantite': qte,
    'montant': total,
  }];
}

bool articleADejaEteVendu(
  String produitId,
  String libelleHistorique,
  List<Map<String, dynamic>> ventes,
) {
  return ventes.any((vente) {
    if (vente['produitId']?.toString() == produitId ||
        vente['produit'] == libelleHistorique) return true;
    final lignes = vente['lignes'];
    return lignes is List && lignes.any((ligne) =>
        ligne is Map && ligne['produitId']?.toString() == produitId);
  });
}

double? beneficeBrutMonnaie(List<Map<String, dynamic>> ventes, String monnaie) {
  final concernees = ventes.where((v) => v['monnaie'] == monnaie && v['annulee'] != true);
  var total = 0.0;
  for (final vente in concernees) {
    for (final ligne in lignesVente(vente)) {
      if (ligne['coutUnitaire'] is! num || ligne['prixUnitaire'] is! num ||
          ligne['quantite'] is! num) return null;
      total += ((ligne['prixUnitaire'] as num).toDouble() -
          (ligne['coutUnitaire'] as num).toDouble()) *
          (ligne['quantite'] as num).toInt();
    }
  }
  return total;
}

List<Map<String, dynamic>> ventesDuJour() {
  final maintenant = DateTime.now();
  return stockage.ventes.where((v) {
    final d = DateTime.parse(v['date']);
    return v['annulee'] != true && d.year == maintenant.year && d.month == maintenant.month && d.day == maintenant.day;
  }).toList();
}

bool _nombreValide(dynamic valeur, {bool strictementPositif = false, bool entier = false}) {
  if (valeur is! num || !valeur.isFinite) return false;
  if (strictementPositif ? valeur <= 0 : valeur < 0) return false;
  if (entier && valeur % 1 != 0) return false;
  return true;
}

bool sauvegardeValide(dynamic valeur) {
  if (valeur is! Map) return false;
  final produits = valeur['produits'];
  final ventes = valeur['ventes'];
  final depenses = valeur['depenses'] ?? <dynamic>[];
  if (produits is! List || ventes is! List || depenses is! List) return false;

  final ids = <String>{};
  for (final produit in produits) {
    if (produit is! Map) return false;
    final id = produit['id'];
    final nom = produit['nom'];
    final type = produit['type'];
    if (id is! String || id.trim().isEmpty || !ids.add(id)) return false;
    if (nom is! String || nom.trim().isEmpty || !typesArticle.contains(type)) return false;
    if (!_nombreValide(produit['stock'], entier: true) ||
        !_nombreValide(produit['seuil'], entier: true) ||
        !_nombreValide(produit['prixUsd'], strictementPositif: true) ||
        !_nombreValide(produit['prixFc'], strictementPositif: true)) {
      return false;
    }
    final photo = produit['photo'];
    if (photo != null && photo is! String) return false;
    if (photo is String && photo.isNotEmpty) {
      try {
        if (base64Decode(photo).isEmpty) return false;
      } catch (_) {
        return false;
      }
    }
    for (final cle in ['coutUsd', 'coutFc']) {
      if (produit[cle] != null && !_nombreValide(produit[cle])) return false;
    }
  }

  final idsVentes = <String>{};
  for (final vente in ventes) {
    if (vente is! Map) return false;
    final date = vente['date'];
    if (date is! String || DateTime.tryParse(date) == null) return false;
    if (!_nombreValide(vente['montant'], strictementPositif: true)) return false;
    if (vente['monnaie'] != 'USD' && vente['monnaie'] != 'FC') return false;
    if (vente['vendeur'] != null && vente['vendeur'] is! String) return false;
    if (vente['client'] != null && vente['client'] is! String) return false;
    if (vente['telephoneClient'] != null && vente['telephoneClient'] is! String) return false;
    if (vente['annulee'] != null && vente['annulee'] is! bool) return false;
    final idVente = vente['id'];
    if (idVente != null &&
        (idVente is! String || idVente.trim().isEmpty || !idsVentes.add(idVente))) {
      return false;
    }
    final lignes = vente['lignes'];
    if (lignes != null) {
      if (lignes is! List || lignes.isEmpty) return false;
      var somme = 0.0;
      var quantiteTotale = 0;
      final produitsLignes = <String>{};
      for (final ligne in lignes) {
        if (ligne is! Map) return false;
        final pid = ligne['produitId'];
        if (pid is! String || !ids.contains(pid)) return false;
        if (!produitsLignes.add(pid)) return false;
        if (ligne['produit'] is! String || (ligne['produit'] as String).trim().isEmpty) return false;
        if (ligne['reference'] != null && ligne['reference'] is! String) return false;
        if (!_nombreValide(ligne['quantite'], strictementPositif: true, entier: true) ||
            !_nombreValide(ligne['prixUnitaire'], strictementPositif: true) ||
            !_nombreValide(ligne['montant'], strictementPositif: true)) return false;
        if (ligne['coutUnitaire'] != null && !_nombreValide(ligne['coutUnitaire'])) return false;
        final attendu = (ligne['prixUnitaire'] as num).toDouble() *
            (ligne['quantite'] as num).toInt();
        if ((attendu - (ligne['montant'] as num).toDouble()).abs() > 0.001) return false;
        somme += attendu;
        quantiteTotale += (ligne['quantite'] as num).toInt();
      }
      if ((somme - (vente['montant'] as num).toDouble()).abs() > 0.001) return false;
      if (vente['quantite'] != quantiteTotale) return false;
      if (vente['produitId'] != null || vente['prixUnitaire'] != null ||
          vente['coutUnitaire'] != null || vente['reference'] != null) return false;
    } else {
      if (!_nombreValide(vente['quantite'], strictementPositif: true, entier: true)) return false;
      final produitId = vente['produitId'];
      if (produitId != null && (produitId is! String || !ids.contains(produitId))) return false;
      if (vente['produit'] != null && vente['produit'] is! String) return false;
      final reference = vente['reference'];
      if (reference != null && reference is! String) return false;
      final prixUnitaire = vente['prixUnitaire'];
      if (prixUnitaire != null && !_nombreValide(prixUnitaire, strictementPositif: true)) return false;
      final coutUnitaire = vente['coutUnitaire'];
      if (coutUnitaire != null && !_nombreValide(coutUnitaire)) return false;
    }
  }

  final idsDepenses = <String>{};
  for (final depense in depenses) {
    if (depense is! Map || depense['id'] is! String ||
        (depense['id'] as String).trim().isEmpty ||
        !idsDepenses.add(depense['id'] as String)) return false;
    if (depense['libelle'] is! String || (depense['libelle'] as String).trim().isEmpty) return false;
    if (depense['date'] is! String || DateTime.tryParse(depense['date']) == null) return false;
    if (depense['monnaie'] != 'USD' && depense['monnaie'] != 'FC') return false;
    if (!_nombreValide(depense['montant'], strictementPositif: true)) return false;
    if (depense['categorie'] is! String) return false;
  }
  final taux = valeur['taux'];
  if (taux != null && !_nombreValide(taux)) return false;
  return true;
}

bool estDansLesSeptDerniersJours(DateTime date, DateTime maintenant) {
  final fin = DateTime(maintenant.year, maintenant.month, maintenant.day, 23, 59, 59);
  final debut = DateTime(maintenant.year, maintenant.month, maintenant.day).subtract(const Duration(days: 6));
  return !date.isBefore(debut) && !date.isAfter(fin);
}

Widget carte({required Widget child, Color? couleur, EdgeInsetsGeometry? marge}) {
  return Container(
    margin: marge ?? const EdgeInsets.symmetric(vertical: 7),
    padding: const EdgeInsets.all(17),
    decoration: BoxDecoration(
      color: couleur ?? Colors.white,
      borderRadius: BorderRadius.circular(20),
      border: Border.all(color: couleurBordurePalette),
      boxShadow: const [
        BoxShadow(color: Color(0x084A382F), blurRadius: 16, offset: Offset(0, 5)),
      ],
    ),
    child: child,
  );
}

Widget pastille(String texte, Color couleur) {
  return Container(
    padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
    decoration: BoxDecoration(
      color: couleur.withValues(alpha: 0.12),
      borderRadius: BorderRadius.circular(20),
    ),
    child: Text(texte, style: TextStyle(color: couleur, fontWeight: FontWeight.w600, fontSize: 13)),
  );
}

void message(BuildContext context, String texte) {
  ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(texte)));
}

Widget navigationBoutique(BuildContext context, int selection) {
  const pages = <Widget>[
    AccueilScreen(), ArticlesScreen(), VenteScreen(), StockScreen(), DepensesScreen(), RapportScreen(),
  ];
  return NavigationBar(
    selectedIndex: selection,
    height: 68,
    labelBehavior: NavigationDestinationLabelBehavior.alwaysShow,
    onDestinationSelected: (index) {
      if (index == selection) return;
      Navigator.pushReplacement(context, PageRouteBuilder(
        pageBuilder: (_, animation, secondaryAnimation) => pages[index],
        transitionDuration: const Duration(milliseconds: 320),
        reverseTransitionDuration: const Duration(milliseconds: 260),
        transitionsBuilder: (_, animation, secondaryAnimation, child) {
          final curved = CurvedAnimation(parent: animation, curve: Curves.easeOutCubic);
          return FadeTransition(
            opacity: curved,
            child: SlideTransition(
              position: Tween<Offset>(begin: const Offset(0.035, 0), end: Offset.zero).animate(curved),
              child: child,
            ),
          );
        },
      ));
    },
    destinations: const [
      NavigationDestination(icon: Icon(Icons.dashboard_outlined), selectedIcon: Icon(Icons.dashboard_rounded), label: 'Accueil'),
      NavigationDestination(icon: Icon(Icons.inventory_2_outlined), selectedIcon: Icon(Icons.inventory_2_rounded), label: 'Articles'),
      NavigationDestination(icon: Icon(Icons.point_of_sale_outlined), selectedIcon: Icon(Icons.point_of_sale_rounded), label: 'Ventes'),
      NavigationDestination(icon: Icon(Icons.warehouse_outlined), selectedIcon: Icon(Icons.warehouse_rounded), label: 'Stock'),
      NavigationDestination(icon: Icon(Icons.payments_outlined), selectedIcon: Icon(Icons.payments_rounded), label: 'Dépenses'),
      NavigationDestination(icon: Icon(Icons.bar_chart_outlined), selectedIcon: Icon(Icons.bar_chart_rounded), label: 'Rapports'),
    ],
  );
}

// ===================== VISUELS DES ARTICLES =====================
Widget vignette(Map<String, dynamic> p, double taille) {
  final photo = p['photo'] as String?;
  if (photo != null && photo.isNotEmpty) {
    return ClipRRect(
      borderRadius: BorderRadius.circular(14),
      child: Image.memory(base64Decode(photo), width: taille * 2, height: taille * 2, fit: BoxFit.cover),
    );
  }
  return CircleAvatar(
    radius: taille,
    backgroundColor: kOcre.withValues(alpha: 0.18),
    child: Icon(iconeType(p['type'] as String), color: kTerre, size: taille),
  );
}

// ===================== AUTHENTIFICATION =====================
// Le verrou cloud est actif uniquement lorsque Supabase CedjVendo est configuré.
class AuthGate extends StatefulWidget {
  const AuthGate({super.key});
  @override
  State<AuthGate> createState() => _AuthGateState();
}

class _AuthGateState extends State<AuthGate> {
  StreamSubscription<AuthState>? _abonnement;
  bool _connecte = false;

  @override
  void initState() {
    super.initState();
    _connecte = Supabase.instance.client.auth.currentSession != null;
    _abonnement = Supabase.instance.client.auth.onAuthStateChange.listen((etat) {
      if (mounted) setState(() => _connecte = etat.session != null);
    });
  }

  @override
  void dispose() {
    _abonnement?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) =>
      _connecte ? const AccueilScreen() : const ConnexionCedjVendoScreen();
}

class ConnexionCedjVendoScreen extends StatefulWidget {
  const ConnexionCedjVendoScreen({super.key});
  @override
  State<ConnexionCedjVendoScreen> createState() => _ConnexionCedjVendoScreenState();
}

class _ConnexionCedjVendoScreenState extends State<ConnexionCedjVendoScreen> {
  final _formKey = GlobalKey<FormState>();
  final _email = TextEditingController();
  final _motDePasse = TextEditingController();
  bool _chargement = false;
  bool _creerCompte = false;
  bool _masquerMotDePasse = true;
  String _message = 'Connecte-toi pour accéder à tes boutiques CedjVendo.';

  Future<void> _authentifier() async {
    if (_chargement || !_formKey.currentState!.validate()) return;
    setState(() {
      _chargement = true;
      _message = _creerCompte ? 'Création du compte en cours…' : 'Connexion en cours…';
    });
    try {
      if (_creerCompte) {
        await CloudSyncService.instance.inscrire(_email.text, _motDePasse.text);
        if (!mounted) return;
        setState(() {
          _message = sessionCloudDisponible()
              ? 'Compte créé. Connexion réussie.'
              : 'Compte créé. Consulte ta boîte e-mail pour confirmer ton adresse, puis connecte-toi.';
        });
      } else {
        await CloudSyncService.instance.connecter(_email.text, _motDePasse.text);
        if (mounted) setState(() => _message = 'Connexion réussie. Ouverture de CedjVendo…');
      }
    } on AuthException catch (e) {
      if (mounted) setState(() => _message = e.message);
    } catch (e) {
      if (mounted) setState(() => _message = 'Connexion impossible : ' + e.toString());
    } finally {
      if (mounted) setState(() => _chargement = false);
    }
  }

  @override
  void dispose() {
    _email.dispose();
    _motDePasse.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: SafeArea(
        child: Center(
          child: SingleChildScrollView(
            padding: const EdgeInsets.all(24),
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 430),
              child: Card(
                elevation: 0,
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(24),
                  side: BorderSide(color: couleurBordurePalette),
                ),
                child: Padding(
                  padding: const EdgeInsets.all(22),
                  child: Form(
                    key: _formKey,
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        Center(
                          child: Container(
                            width: 68,
                            height: 68,
                            decoration: BoxDecoration(
                              color: couleurAccentDoucePalette,
                              borderRadius: BorderRadius.circular(21),
                            ),
                            child: Icon(Icons.storefront_rounded,
                                size: 36, color: couleurAccentFoncePalette),
                          ),
                        ),
                        const SizedBox(height: 15),
                        Text('CedjVendo',
                            textAlign: TextAlign.center,
                            style: TextStyle(
                              color: couleurTextePalette,
                              fontSize: 25,
                              fontWeight: FontWeight.w900,
                            )),
                        const SizedBox(height: 5),
                        Text(_creerCompte ? 'Créer ton compte' : 'Bienvenue',
                            textAlign: TextAlign.center,
                            style: TextStyle(
                              color: couleurTexteSecondairePalette,
                              fontSize: 14,
                              fontWeight: FontWeight.w700,
                            )),
                        const SizedBox(height: 22),
                        TextFormField(
                          controller: _email,
                          enabled: !_chargement,
                          keyboardType: TextInputType.emailAddress,
                          textInputAction: TextInputAction.next,
                          autofillHints: const [AutofillHints.username, AutofillHints.email],
                          decoration: const InputDecoration(
                            labelText: 'Adresse e-mail',
                            prefixIcon: Icon(Icons.email_outlined),
                          ),
                          validator: (value) {
                            final email = (value ?? '').trim();
                            final at = email.indexOf('@');
                            final point = email.lastIndexOf('.');
                            if (at < 1 || point <= at + 1 || point == email.length - 1 || email.contains(' ')) {
                              return 'Saisis une adresse e-mail valide.';
                            }
                            return null;
                          },
                        ),
                        const SizedBox(height: 12),
                        TextFormField(
                          controller: _motDePasse,
                          enabled: !_chargement,
                          obscureText: _masquerMotDePasse,
                          textInputAction: TextInputAction.done,
                          autofillHints: _creerCompte
                              ? const [AutofillHints.newPassword]
                              : const [AutofillHints.password],
                          onFieldSubmitted: (_) => _authentifier(),
                          decoration: InputDecoration(
                            labelText: 'Mot de passe',
                            prefixIcon: const Icon(Icons.lock_outline),
                            suffixIcon: IconButton(
                              tooltip: _masquerMotDePasse ? 'Afficher le mot de passe' : 'Masquer le mot de passe',
                              onPressed: () => setState(() => _masquerMotDePasse = !_masquerMotDePasse),
                              icon: Icon(_masquerMotDePasse ? Icons.visibility_outlined : Icons.visibility_off_outlined),
                            ),
                          ),
                          validator: (value) {
                            if ((value ?? '').length < 6) {
                              return 'Le mot de passe doit contenir au moins 6 caractères.';
                            }
                            return null;
                          },
                        ),
                        const SizedBox(height: 16),
                        FilledButton(
                          onPressed: _chargement ? null : _authentifier,
                          child: Padding(
                            padding: const EdgeInsets.symmetric(vertical: 12),
                            child: _chargement
                                ? const SizedBox(width: 20, height: 20,
                                    child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white))
                                : Text(_creerCompte ? 'Créer mon compte' : 'Se connecter'),
                          ),
                        ),
                        const SizedBox(height: 8),
                        TextButton(
                          onPressed: _chargement ? null : () {
                            setState(() {
                              _creerCompte = !_creerCompte;
                              _message = _creerCompte
                                  ? 'Crée ton compte avec une adresse e-mail valide.'
                                  : 'Connecte-toi pour accéder à tes boutiques CedjVendo.';
                            });
                          },
                          child: Text(_creerCompte
                              ? 'J’ai déjà un compte — Me connecter'
                              : 'Nouveau sur CedjVendo ? Créer un compte'),
                        ),
                        const SizedBox(height: 8),
                        Text(_message,
                            textAlign: TextAlign.center,
                            style: TextStyle(
                              color: couleurTexteSecondairePalette,
                              fontSize: 12,
                              height: 1.4,
                            )),
                      ],
                    ),
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class AccueilScreen extends StatefulWidget {
  const AccueilScreen({super.key});

  @override
  State<AccueilScreen> createState() => _AccueilScreenState();
}

class _AccueilScreenState extends State<AccueilScreen> with CloudDataRefresh<AccueilScreen>, WidgetsBindingObserver {
  bool pret = false;
  int _notificationsNonLues = 0;
  RealtimeChannel? _canalNotifications;
  RealtimeChannel? _canalInstantane;
  StreamSubscription<AuthState>? _ecouteAuth;
  String? _utilisateurEcoute;
  Timer? _surveillanceCloud;
  Timer? _actualisationHorloge;

  static Color get _encre => couleurTextePalette;
  static Color get _ardoise => couleurTexteSecondairePalette;
  static Color get _accent => couleurAccentPalette;
  static Color get _ligne => couleurBordurePalette;

  @override
  void initState() {
    super.initState();
    _actualisationHorloge = Timer.periodic(const Duration(minutes: 1), (_) {
      if (mounted) setState(() {});
    });
    WidgetsBinding.instance.addObserver(this);
    activerEcouteCloudGlobal = _activerEcouteInstantane;
    if (supabaseInitialisee) {
      _ecouteAuth = Supabase.instance.client.auth.onAuthStateChange.listen((etat) {
        if (etat.session != null) {
          _activerEcouteNotifications();
          if (pret) {
            unawaited(actualiserRoleBoutiqueLocal().then((_) {
              _activerEcouteInstantane();
              CloudAutoSync.reprendre();
              unawaited(CloudAutoSync.recevoirInstantane());
            }));
          }
        } else {
          _arreterEcouteNotifications();
          final canalInstantane = _canalInstantane;
          _canalInstantane = null;
          if (canalInstantane != null) unawaited(Supabase.instance.client.removeChannel(canalInstantane));
        }
      });
      if (sessionCloudDisponible()) {
        _activerEcouteNotifications();
      }
    }
    stockage.charger().then((_) async {
      try {
        await actualiserRoleBoutiqueLocal();
        await CloudAutoSync.restaurerEtat();
        _activerEcouteInstantane();
        _demarrerSurveillanceCloud();
        CloudAutoSync.reprendre();
        unawaited(CloudAutoSync.recevoirInstantane());
        try {
          await NotificationService.restaurerProgrammationSiActive();
        } catch (_) {
          // L'application reste utilisable même si Android bloque les rappels.
        }
      } catch (_) {
        CloudAutoSync.statut.value =
            'Certaines fonctions cloud sont indisponibles. Les données locales restent accessibles.';
      } finally {
        if (mounted) setState(() => pret = true);
      }
    }).catchError((_) {
      stockage.data.putIfAbsent('produits', () => <dynamic>[]);
      stockage.data.putIfAbsent('ventes', () => <dynamic>[]);
      stockage.data.putIfAbsent('depenses', () => <dynamic>[]);
      stockage.data.putIfAbsent('taux', () => 0.0);
      if (mounted) {
        CloudAutoSync.statut.value =
            'Impossible de charger normalement les données locales. Vérifie la sauvegarde automatique.';
        setState(() => pret = true);
      }
    });
  }

  // Le canal Realtime peut être interrompu par un réseau mobile instable.
  // Cette vérification périodique maintient la synchronisation même si le
  // socket temps réel ne se rétablit pas immédiatement.
  void _demarrerSurveillanceCloud() {
    _surveillanceCloud?.cancel();
    _surveillanceCloud = Timer.periodic(const Duration(seconds: 30), (_) {
      if (!mounted || !sessionCloudDisponible()) return;
      CloudAutoSync.reprendre();
      unawaited(CloudAutoSync.recevoirInstantane());
    });
  }

  void _arreterSurveillanceCloud() {
    _surveillanceCloud?.cancel();
    _surveillanceCloud = null;
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) {
      _activerEcouteInstantane();
      unawaited(_activerEcouteNotifications());
      _demarrerSurveillanceCloud();
      CloudAutoSync.reprendre();
      unawaited(CloudAutoSync.recevoirInstantane());
      unawaited(_actualiserCompteurNotifications());
    } else if (state == AppLifecycleState.paused ||
        state == AppLifecycleState.detached) {
      _arreterSurveillanceCloud();
    }
  }

  Future<void> _actualiserCompteurNotifications() async {
    if (!sessionCloudDisponible()) return;
    try {
      final nombre = await CloudSyncService.instance.compterNotificationsNonLues();
      if (mounted) setState(() => _notificationsNonLues = nombre);
    } catch (_) {
      // Le compteur sera actualisé à la prochaine connexion réussie.
    }
  }

  void _activerEcouteInstantane() {
    if (!sessionCloudDisponible()) return;
    final ancien = _canalInstantane;
    _canalInstantane = null;
    if (ancien != null) unawaited(Supabase.instance.client.removeChannel(ancien));
    final id = stockage.data['_cloudBoutiqueId']?.toString();
    if (id == null || !sessionCloudDisponible()) return;
    try {
      _canalInstantane = CloudSyncService.instance.ecouterInstantane(
        boutiqueId: id,
        onChange: () => unawaited(CloudAutoSync.recevoirInstantane()),
      );
    } catch (_) {
      _canalInstantane = null;
      CloudAutoSync.statut.value = 'Canal temps réel momentanément indisponible. La mise à jour sera vérifiée au retour dans l’application.';
    }
  }

  Future<void> _activerEcouteNotifications() async {
    if (!sessionCloudDisponible()) return;
    final utilisateur = CloudSyncService.instance.currentUser?.id;
    if (utilisateur == null || _utilisateurEcoute == utilisateur) return;
    final ancien = _canalNotifications;
    _canalNotifications = null;
    if (ancien != null) {
      unawaited(Supabase.instance.client.removeChannel(ancien));
    }
    try {
      await NotificationService.demanderAutorisationNotifications();
    } catch (_) {
      // Le centre cloud reste accessible même si les alertes Android sont refusées.
    }
    try {
      _canalNotifications = CloudSyncService.instance.ecouterNotifications(
        onNotification: (notification) {
          final id = (notification['id'] ?? '').toString();
          unawaited(NotificationService.afficherNotificationMessage(
            id: id.hashCode & 0x7fffffff,
            titre: (notification['title'] ?? 'Nouveau message').toString(),
            message: (notification['body'] ?? '').toString(),
          ));
          unawaited(_actualiserCompteurNotifications());
        },
      );
      _utilisateurEcoute = utilisateur;
      final nombre = await CloudSyncService.instance.compterNotificationsNonLues();
      if (mounted && _utilisateurEcoute == utilisateur) {
        setState(() => _notificationsNonLues = nombre);
      }
    } catch (_) {
      _utilisateurEcoute = null;
      // Les fonctions locales restent disponibles si le cloud est indisponible.
    }
  }

  void _arreterEcouteNotifications() {
    final canal = _canalNotifications;
    _canalNotifications = null;
    _utilisateurEcoute = null;
    if (canal != null) {
      unawaited(Supabase.instance.client.removeChannel(canal));
    }
    if (mounted) setState(() => _notificationsNonLues = 0);
  }

  Future<void> _ouvrirCentreNotifications() async {
    await Navigator.push(
      context,
      MaterialPageRoute(builder: (_) => const CentreNotificationsScreen()),
    );
    if (sessionCloudDisponible()) {
      try {
        final nombre = await CloudSyncService.instance.compterNotificationsNonLues();
        if (mounted) setState(() => _notificationsNonLues = nombre);
      } catch (_) {}
    }
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _actualisationHorloge?.cancel();
    _arreterSurveillanceCloud();
    activerEcouteCloudGlobal = null;
    _ecouteAuth?.cancel();
    final canalInstantane = _canalInstantane;
    if (canalInstantane != null) unawaited(Supabase.instance.client.removeChannel(canalInstantane));
    final canal = _canalNotifications;
    if (canal != null) {
      unawaited(Supabase.instance.client.removeChannel(canal));
    }
    super.dispose();
  }

  void ouvrir(Widget page) {
    Navigator.push(context, MaterialPageRoute(builder: (_) => page)).then((_) {
      if (mounted) setState(() {});
    });
  }

  String _salutation() {
    final heure = DateTime.now().hour;
    final formule = heure >= 5 && heure < 12
        ? 'Bonjour'
        : heure >= 12 && heure < 18
            ? 'Bon après-midi'
            : heure >= 18 && heure < 23
                ? 'Bonsoir'
                : 'Bonne nuit';
    return '$formule 👋';
  }

  String _dateDuJour() {
    const jours = ['lundi', 'mardi', 'mercredi', 'jeudi', 'vendredi', 'samedi', 'dimanche'];
    const mois = ['janvier', 'février', 'mars', 'avril', 'mai', 'juin', 'juillet', 'août', 'septembre', 'octobre', 'novembre', 'décembre'];
    final d = DateTime.now();
    return jours[d.weekday - 1] + ' ' + d.day.toString() + ' ' + mois[d.month - 1] + ' ' + d.year.toString();
  }

  String _jourCourt(DateTime d) {
    const jours = ['L', 'M', 'M', 'J', 'V', 'S', 'D'];
    return jours[d.weekday - 1];
  }

  @override
  Widget build(BuildContext context) {
    if (!pret) {
      return Scaffold(
        backgroundColor: couleurFondPalette,
        body: Center(child: CircularProgressIndicator(color: couleurTextePalette)),
      );
    }
    final aujourdhui = ventesDuJour();
    final usd = totalMonnaie(aujourdhui, 'USD');
    final fc = totalMonnaie(aujourdhui, 'FC');

    return Scaffold(
      backgroundColor: couleurFondPalette,
      body: SafeArea(
        child: RefreshIndicator(
          color: _encre,
          onRefresh: () async {
            await stockage.charger();
            if (mounted) setState(() {});
          },
          child: ListView(
            physics: const AlwaysScrollableScrollPhysics(),
            padding: const EdgeInsets.fromLTRB(20, 14, 20, 30),
            children: [
              TweenAnimationBuilder<double>(
                tween: Tween<double>(begin: 0, end: 1),
                duration: const Duration(milliseconds: 550),
                curve: Curves.easeOutCubic,
                builder: (context, value, child) => Opacity(
                  opacity: value,
                  child: Transform.translate(offset: Offset(0, 14 * (1 - value)), child: child),
                ),
                child: _entete(),
              ),
              SizedBox(height: 27),
              Text(_salutation(),
                style: TextStyle(fontSize: 25, height: 1.15, fontWeight: FontWeight.w800, color: _encre, letterSpacing: -0.6)),
              SizedBox(height: 6),
              Text(_dateDuJour(), style: TextStyle(color: _ardoise, fontSize: 13, fontWeight: FontWeight.w500)),
              const SizedBox(height: 14),
              const GestionBoutiquesLocalesPanel(),
              ValueListenableBuilder<String?>(
                valueListenable: CloudAutoSync.statut,
                builder: (context, statut, _) => statut == null
                    ? const SizedBox.shrink()
                    : Padding(
                        padding: const EdgeInsets.only(top: 10),
                        child: Container(
                          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 9),
                          decoration: BoxDecoration(
                            color: statut.startsWith('Conflit') ? const Color(0xFFFFF0E8) : Colors.white,
                            borderRadius: BorderRadius.circular(12),
                            border: Border.all(color: couleurBordurePalette),
                          ),
                          child: Row(children: [
                            Icon(statut.startsWith('Conflit') ? Icons.warning_amber_rounded : Icons.cloud_sync_rounded,
                              size: 17, color: statut.startsWith('Conflit') ? kRouge : _ardoise),
                            SizedBox(width: 8),
                            Expanded(child: Text(statut, style: TextStyle(fontSize: 11, color: _encre))),
                          ]),
                        ),
                      ),
              ),
              SizedBox(height: 22),
              _carteVentes(usd, fc, aujourdhui.length),
              SizedBox(height: 27),
              _tableauDeBord(),
            ],
          ),
        ),
      ),
      bottomNavigationBar: navigationBoutique(context, 0),
    );
  }

  Widget _entete() {
    return Row(
      children: [
        Container(
          width: 48, height: 48, padding: const EdgeInsets.all(8),
          decoration: BoxDecoration(color: _encre, borderRadius: BorderRadius.circular(15),
            boxShadow: [BoxShadow(color: _encre.withValues(alpha: 0.16), blurRadius: 14, offset: const Offset(0, 6))]),
          child: Icon(Icons.storefront_rounded, color: _accent, size: 30),
        ),
        SizedBox(width: 12),
        Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Text('CEDJVENDO', style: TextStyle(fontSize: 16, fontWeight: FontWeight.w900, letterSpacing: 1.8, color: _encre)),
          SizedBox(height: 3),
          Text('GESTION COMMERCIALE', style: TextStyle(fontSize: 9, fontWeight: FontWeight.w700, letterSpacing: 1.4, color: _ardoise)),
        ])),
        SizedBox(width: 7),
        Material(
          color: Colors.white,
          borderRadius: BorderRadius.circular(14),
          child: InkWell(
            borderRadius: BorderRadius.circular(14),
            onTap: () => ouvrir(const ApparenceScreen()),
            child: Container(
              width: 42,
              height: 42,
              decoration: BoxDecoration(
                borderRadius: BorderRadius.circular(14),
                border: Border.all(color: _ligne),
              ),
              child: Icon(Icons.palette_outlined, color: _encre, size: 20),
            ),
          ),
        ),
        Material(
          color: Colors.white,
          borderRadius: BorderRadius.circular(14),
          child: InkWell(
            borderRadius: BorderRadius.circular(14),
            onTap: _ouvrirCentreNotifications,
            child: Container(
              width: 42,
              height: 42,
              decoration: BoxDecoration(
                borderRadius: BorderRadius.circular(14),
                border: Border.all(color: _ligne),
              ),
              child: Stack(
                alignment: Alignment.center,
                children: [
                  Icon(Icons.notifications_none_rounded, color: _encre, size: 20),
                  if (_notificationsNonLues > 0)
                    Positioned(
                      right: 4,
                      top: 4,
                      child: Container(
                        constraints: const BoxConstraints(minWidth: 15, minHeight: 15),
                        padding: const EdgeInsets.symmetric(horizontal: 3),
                        decoration: BoxDecoration(color: Color(0xFFC62828), shape: BoxShape.circle),
                        child: Center(
                          child: Text(
                            _notificationsNonLues > 99 ? '99+' : _notificationsNonLues.toString(),
                            style: TextStyle(color: Colors.white, fontSize: 8, fontWeight: FontWeight.w800),
                          ),
                        ),
                      ),
                    ),
                ],
              ),
            ),
          ),
        ),
        Material(color: Colors.white, borderRadius: BorderRadius.circular(14),
          child: InkWell(borderRadius: BorderRadius.circular(14),
            onTap: () => ouvrir(const NotificationSettingsScreen()),
            child: TweenAnimationBuilder<double>(
              tween: Tween<double>(begin: 0.88, end: 1),
              duration: const Duration(milliseconds: 900),
              curve: Curves.elasticOut,
              builder: (context, scale, child) => Transform.scale(scale: scale, child: child),
              child: Container(width: 42, height: 42,
                decoration: BoxDecoration(borderRadius: BorderRadius.circular(14), border: Border.all(color: _ligne)),
                child: Icon(Icons.notifications_active_outlined, color: _encre, size: 20))))),
      ],
    );
  }

  Widget _carteVentes(double usd, double fc, int nombre) {
    return Container(
      padding: const EdgeInsets.all(21),
      decoration: BoxDecoration(
        gradient: LinearGradient(colors: [couleurAccentPalette, couleurAccentFoncePalette], begin: Alignment.topLeft, end: Alignment.bottomRight),
        borderRadius: BorderRadius.circular(25),
        boxShadow: [BoxShadow(color: couleurAccentPalette.withValues(alpha: 0.22), blurRadius: 22, offset: const Offset(0, 11))],
      ),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Row(children: [
          Expanded(child: Text('CHIFFRE D’AFFAIRES DU JOUR',
            style: TextStyle(color: Colors.white70, fontSize: 10, fontWeight: FontWeight.w800, letterSpacing: 1.15))),
          Container(padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
            decoration: BoxDecoration(color: Colors.white.withValues(alpha: 0.10), borderRadius: BorderRadius.circular(20)),
            child: Row(children: [
              Icon(Icons.circle, color: Color(0xFF71D5A4), size: 7), SizedBox(width: 6),
              Text('Aujourd’hui', style: TextStyle(color: Colors.white, fontSize: 10, fontWeight: FontWeight.w600)),
            ])),
        ]),
        SizedBox(height: 18),
        Text(montant(usd, 'USD'), style: TextStyle(color: Colors.white, fontSize: 34, height: 1.05, fontWeight: FontWeight.w900, letterSpacing: -0.8)),
        SizedBox(height: 7),
        Text(montant(fc, 'FC'), style: TextStyle(color: Color(0xFFC7D4DA), fontSize: 17, fontWeight: FontWeight.w600)),
        SizedBox(height: 20),
        Container(height: 1, color: Colors.white.withValues(alpha: 0.13)),
        SizedBox(height: 15),
        Row(children: [
          Icon(Icons.receipt_long_rounded, color: couleurAccentPalette, size: 18),
          SizedBox(width: 8),
          Expanded(child: Text(nombre.toString() + ' vente(s) enregistrée(s)',
            style: TextStyle(color: Colors.white70, fontSize: 12, fontWeight: FontWeight.w600))),
          Material(color: _accent, borderRadius: BorderRadius.circular(12),
            child: InkWell(borderRadius: BorderRadius.circular(12), onTap: () => ouvrir(const VenteScreen()),
              child: Padding(padding: EdgeInsets.symmetric(horizontal: 13, vertical: 10),
                child: Row(children: [
                  Text('Vendre', style: TextStyle(color: couleurTextePalette, fontSize: 12, fontWeight: FontWeight.w800)),
                  SizedBox(width: 6), Icon(Icons.arrow_forward_rounded, color: couleurTextePalette, size: 15),
                ])))),
        ]),
      ]),
    );
  }

  Widget _titreSection(String titre, {String? sousTitre, Widget? action}) {
    return Row(crossAxisAlignment: CrossAxisAlignment.end, children: [
      Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Text(titre, style: TextStyle(color: _encre, fontSize: 18, fontWeight: FontWeight.w900, letterSpacing: -0.3)),
        if (sousTitre != null) ...[
          SizedBox(height: 4),
          Text(sousTitre, style: TextStyle(color: _ardoise, fontSize: 11, fontWeight: FontWeight.w500)),
        ],
      ])),
      if (action != null) action,
    ]);
  }

  Widget _tableauDeBord() {
    final produits = stockage.produits;
    final alertes = produits.where((p) => (p['stock'] as num).toInt() <= (p['seuil'] as num).toInt()).toList();
    final unites = produits.fold<int>(0, (s, p) => s + (p['stock'] as num).toInt());
    final maintenant = DateTime.now();
    final semaine = stockage.ventes.where((v) => v['annulee'] != true && estDansLesSeptDerniersJours(DateTime.parse(v['date']), maintenant)).toList();
    final jours = List.generate(7, (index) {
      final jour = DateTime(maintenant.year, maintenant.month, maintenant.day).subtract(Duration(days: 6 - index));
      final nombre = semaine.where((v) {
        final date = DateTime.parse(v['date']);
        return date.year == jour.year && date.month == jour.month && date.day == jour.day;
      }).length;
      return {'date': jour, 'nombre': nombre};
    });
    final maximum = jours.fold<int>(0, (max, jour) => (jour['nombre'] as int) > max ? jour['nombre'] as int : max);
    final ventesUsd = totalMonnaie(semaine, 'USD');
    final ventesFc = totalMonnaie(semaine, 'FC');

    return Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
      _titreSection('Vue d’ensemble', sousTitre: 'Les indicateurs de votre boutique'),
      SizedBox(height: 14),
      Row(children: [
        Expanded(child: _indicateur('Articles', produits.length.toString(), Icons.inventory_2_rounded, couleurAccentPalette)),
        SizedBox(width: 11),
        Expanded(child: _indicateur('Unités en stock', unites.toString(), Icons.warehouse_rounded, const Color(0xFF3D806B))),
      ]),
      SizedBox(height: 11),
      Row(children: [
        Expanded(child: _indicateur('Stock à surveiller', alertes.length.toString(), Icons.warning_amber_rounded,
          alertes.isNotEmpty ? const Color(0xFFB84D42) : const Color(0xFF3D806B))),
        SizedBox(width: 11),
        Expanded(child: _indicateur('Ventes · 7 jours', semaine.length.toString(), Icons.trending_up_rounded, couleurAccentPalette)),
      ]),
      SizedBox(height: 23),
      _titreSection('Activité commerciale', sousTitre: 'Nombre de ventes sur les 7 derniers jours'),
      SizedBox(height: 13),
      Container(
        padding: const EdgeInsets.fromLTRB(17, 18, 17, 15),
        decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(22), border: Border.all(color: _ligne)),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Row(children: [
            Expanded(child: Text('Résumé de la semaine', style: TextStyle(color: _encre, fontSize: 13, fontWeight: FontWeight.w800))),
            Container(padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 5),
              decoration: BoxDecoration(color: const Color(0xFFF1F5F6), borderRadius: BorderRadius.circular(9)),
              child: Text('7 JOURS', style: TextStyle(color: _ardoise, fontSize: 9, fontWeight: FontWeight.w800, letterSpacing: 0.8))),
          ]),
          SizedBox(height: 17),
          Row(children: [
            Expanded(child: Text(montant(ventesUsd, 'USD'), style: TextStyle(color: _encre, fontSize: 21, fontWeight: FontWeight.w900, letterSpacing: -0.4))),
            Text(montant(ventesFc, 'FC'), style: TextStyle(color: couleurAccentPalette, fontSize: 12, fontWeight: FontWeight.w800)),
          ]),
          SizedBox(height: 17),
          SizedBox(height: 112, child: Row(crossAxisAlignment: CrossAxisAlignment.end, children: [
            for (final jour in jours)
              Expanded(child: Padding(padding: const EdgeInsets.symmetric(horizontal: 4),
                child: Column(mainAxisAlignment: MainAxisAlignment.end, children: [
                  Text(jour['nombre'].toString(), style: TextStyle(color: _ardoise, fontSize: 10, fontWeight: FontWeight.w700)),
                  SizedBox(height: 7),
                  Expanded(child: Align(alignment: Alignment.bottomCenter,
                    child: Container(width: 17,
                      height: maximum == 0 ? 5 : (62 * ((jour['nombre'] as int) / maximum)).clamp(5.0, 62.0).toDouble(),
                      decoration: BoxDecoration(color: (jour['nombre'] as int) > 0 ? couleurAccentPalette : const Color(0xFFE9EEF0),
                        borderRadius: BorderRadius.circular(7))))),
                  SizedBox(height: 8),
                  Text(_jourCourt(jour['date'] as DateTime), style: TextStyle(color: _ardoise, fontSize: 10, fontWeight: FontWeight.w700)),
                ]))),
          ])),
          SizedBox(height: 12),
          Container(height: 1, color: _ligne),
          SizedBox(height: 11),
          Row(children: [
            Icon(Icons.insights_rounded, color: Color(0xFF3D806B), size: 16),
            SizedBox(width: 7),
            Expanded(child: Text(semaine.length.toString() + ' vente(s) non annulée(s) sur la période',
              style: TextStyle(color: _ardoise, fontSize: 10, fontWeight: FontWeight.w600))),
          ]),
        ]),
      ),
      SizedBox(height: 23),
      _graphiqueChiffreAffaires(semaine, jours),
      SizedBox(height: 22),
      _titreSection('État du stock',
        sousTitre: alertes.isEmpty ? 'Tous vos articles sont au-dessus du seuil' : alertes.length.toString() + ' article(s) nécessitent votre attention',
        action: TextButton(onPressed: () => ouvrir(const StockScreen()),
          child: Text('Tout voir', style: TextStyle(color: couleurAccentPalette, fontSize: 11, fontWeight: FontWeight.w800)))),
      SizedBox(height: 12),
      if (alertes.isEmpty)
        Container(padding: const EdgeInsets.all(17),
          decoration: BoxDecoration(color: const Color(0xFFEAF4EF), borderRadius: BorderRadius.circular(18), border: Border.all(color: const Color(0xFFD5E9DD))),
          child: Row(children: [
            Icon(Icons.check_circle_rounded, color: Color(0xFF3D806B), size: 23),
            SizedBox(width: 11),
            Expanded(child: Text('Aucune alerte de stock. Votre inventaire est à jour.',
              style: TextStyle(color: Color(0xFF326B56), fontSize: 12, fontWeight: FontWeight.w600))),
          ]))
      else
        Container(decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(19), border: Border.all(color: _ligne)),
          child: Column(children: [
            for (final p in alertes.take(3))
              Padding(padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
                child: Row(children: [
                  Container(width: 40, height: 40,
                    decoration: BoxDecoration(color: const Color(0xFFFBEEEC), borderRadius: BorderRadius.circular(12)),
                    child: Icon(iconeType(p['type'] as String), color: const Color(0xFFB84D42), size: 19)),
                  SizedBox(width: 11),
                  Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                    Text(p['nom'].toString(), maxLines: 1, overflow: TextOverflow.ellipsis,
                      style: TextStyle(color: _encre, fontSize: 12, fontWeight: FontWeight.w800)),
                    SizedBox(height: 3),
                    Text('Seuil : ' + p['seuil'].toString(), style: TextStyle(color: _ardoise, fontSize: 10)),
                  ])),
                  Container(padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 7),
                    decoration: BoxDecoration(color: const Color(0xFFFBEEEC), borderRadius: BorderRadius.circular(10)),
                    child: Text(p['stock'].toString() + ' restant(s)',
                      style: TextStyle(color: Color(0xFFB84D42), fontSize: 10, fontWeight: FontWeight.w800))),
                ])),
            if (alertes.length > 3)
              Padding(padding: const EdgeInsets.fromLTRB(14, 0, 14, 12),
                child: Text('+ ' + (alertes.length - 3).toString() + ' autre(s) article(s) à vérifier',
                  style: TextStyle(color: _ardoise, fontSize: 10, fontWeight: FontWeight.w600))),
          ])),
    ]);
  }


  Widget _graphiqueChiffreAffaires(List<Map<String, dynamic>> ventes, List<Map<String, dynamic>> jours) {
    final donnees = List.generate(7, (i) {
      final jour = jours[i]['date'] as DateTime;
      final ventesJour = ventes.where((v) {
        final d = DateTime.parse(v['date']);
        return d.year == jour.year && d.month == jour.month && d.day == jour.day;
      }).toList();
      return {'date': jour, 'usd': totalMonnaie(ventesJour, 'USD'), 'fc': totalMonnaie(ventesJour, 'FC')};
    });
    Widget ligne(String titre, String cle, String monnaie, Color couleur) {
      final maximum = donnees.fold<double>(0, (m, d) => (d[cle] as double) > m ? d[cle] as double : m);
      return Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Text(titre, style: TextStyle(color: _encre, fontSize: 12, fontWeight: FontWeight.w800)),
        SizedBox(height: 9),
        SizedBox(height: 88, child: Row(crossAxisAlignment: CrossAxisAlignment.end, children: [
          for (final d in donnees)
            Expanded(child: Padding(padding: const EdgeInsets.symmetric(horizontal: 3), child: Column(
              mainAxisAlignment: MainAxisAlignment.end,
              children: [
                Text(maximum == 0 ? '—' : (d[cle] as double).toStringAsFixed(0),
                  maxLines: 1, style: TextStyle(color: _ardoise, fontSize: 8, fontWeight: FontWeight.w600)),
                SizedBox(height: 4),
                Expanded(child: Align(alignment: Alignment.bottomCenter, child: TweenAnimationBuilder<double>(
                  tween: Tween<double>(begin: 0, end: maximum == 0 ? 4 : (54 * ((d[cle] as double) / maximum)).clamp(4.0, 54.0).toDouble()),
                  duration: const Duration(milliseconds: 850),
                  curve: Curves.easeOutCubic,
                  builder: (context, hauteur, child) => Container(
                    width: 15,
                    height: hauteur,
                    decoration: BoxDecoration(color: couleur, borderRadius: BorderRadius.circular(6)),
                  ),
                ))),
                SizedBox(height: 5),
                Text(_jourCourt(d['date'] as DateTime), style: TextStyle(color: _ardoise, fontSize: 9, fontWeight: FontWeight.w700)),
              ],
            ))),
        ])),
      ]);
    }
    return Container(
      padding: const EdgeInsets.all(17),
      decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(21), border: Border.all(color: _ligne)),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Text('Chiffre d’affaires · 7 jours', style: TextStyle(color: _encre, fontSize: 15, fontWeight: FontWeight.w900)),
        SizedBox(height: 4),
        Text('Évolution quotidienne, par devise (sans conversion artificielle).', style: TextStyle(color: _ardoise, fontSize: 10)),
        SizedBox(height: 15),
        ligne('Dollars (USD)', 'usd', 'USD', couleurAccentPalette),
        SizedBox(height: 15),
        ligne('Francs congolais (FC)', 'fc', 'FC', couleurAccentPalette),
      ]),
    );
  }

  Widget _indicateur(String titre, String valeur, IconData icone, Color couleur) {
    return Container(
      padding: const EdgeInsets.all(15),
      decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(18), border: Border.all(color: _ligne)),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Container(width: 34, height: 34,
          decoration: BoxDecoration(color: couleur.withValues(alpha: 0.10), borderRadius: BorderRadius.circular(11)),
          child: Icon(icone, color: couleur, size: 18)),
        SizedBox(height: 12),
        Text(valeur, style: TextStyle(color: _encre, fontSize: 24, fontWeight: FontWeight.w900, letterSpacing: -0.6)),
        SizedBox(height: 3),
        Text(titre, maxLines: 1, overflow: TextOverflow.ellipsis,
          style: TextStyle(color: _ardoise, fontSize: 10, fontWeight: FontWeight.w600)),
      ]),
    );
  }
}

//// ===================== ARTICLES =====================

class ApparenceScreen extends StatelessWidget {
  const ApparenceScreen({super.key});

  @override
  Widget build(BuildContext context) {
    return ValueListenableBuilder<int>(
      valueListenable: paletteBoutiqueIndex,
      builder: (context, selected, child) {
        return Scaffold(
          appBar: AppBar(title: Text('Personnaliser l’apparence')),
          body: ListView(
            padding: const EdgeInsets.all(18),
            children: [
              Text('Choisissez les couleurs de votre boutique',
                style: TextStyle(fontSize: 19, fontWeight: FontWeight.w900)),
              SizedBox(height: 7),
              Text('Votre choix est enregistré automatiquement sur cet appareil.',
                style: TextStyle(fontSize: 12, color: couleurTexteSecondairePalette)),
              SizedBox(height: 18),
              for (var i = 0; i < palettesBoutique.length; i++)
                _cartePalette(context, palettesBoutique[i], i, selected),
              SizedBox(height: 12),
              Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Icon(Icons.info_outline_rounded, size: 17, color: couleurTexteSecondairePalette),
                SizedBox(width: 8),
                Expanded(child: Text('La palette choisie s’applique à l’ensemble de l’interface : écrans, menus, boutons, formulaires, navigation et discussions.',
                  style: TextStyle(fontSize: 11, color: couleurTexteSecondairePalette))),
              ]),
            ],
          ),
        );
      },
    );
  }

  Widget _cartePalette(BuildContext context, PaletteBoutique palette, int index, int selected) {
    final active = selected == index;
    return Card(
      margin: const EdgeInsets.only(bottom: 12),
      elevation: active ? 2 : 0,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(18),
        side: BorderSide(color: active ? palette.principale : couleurBordurePalette, width: active ? 2 : 1),
      ),
      child: InkWell(
        borderRadius: BorderRadius.circular(18),
        onTap: () => choisirPaletteBoutique(index),
        child: Padding(
          padding: const EdgeInsets.all(14),
          child: Row(children: [
            Container(
              width: 82,
              height: 54,
              decoration: BoxDecoration(
                color: palette.fond,
                borderRadius: BorderRadius.circular(12),
                border: Border.all(color: couleurBordurePalette),
              ),
              child: Row(children: [
                Expanded(child: Container(decoration: BoxDecoration(color: palette.principale, borderRadius: const BorderRadius.horizontal(left: Radius.circular(11))))),
                Expanded(child: Container(color: palette.secondaire)),
                Expanded(child: Container(decoration: BoxDecoration(color: palette.barre, borderRadius: const BorderRadius.horizontal(right: Radius.circular(11))))),
              ]),
            ),
            SizedBox(width: 14),
            Expanded(child: Text(palette.nom, style: TextStyle(fontSize: 14, fontWeight: FontWeight.w800))),
            if (active) Icon(Icons.check_circle_rounded, color: palette.principale)
            else Icon(Icons.circle_outlined, color: Color(0xFFB8ADA4)),
          ]),
        ),
      ),
    );
  }
}

class NotificationSettingsScreen extends StatefulWidget {
  const NotificationSettingsScreen({super.key});
  @override
  State<NotificationSettingsScreen> createState() => _NotificationSettingsScreenState();
}

class _NotificationSettingsScreenState extends State<NotificationSettingsScreen> {
  bool actives = false;
  bool charge = true;
  @override
  void initState() {
    super.initState();
    NotificationService.sontActivees().then((v) {
      if (mounted) setState(() { actives = v; charge = false; });
    });
  }
  Future<void> basculer(bool valeur) async {
    try {
      if (valeur) {
        final ok = await NotificationService.activerRappelQuotidien();
        if (!ok) { if (mounted) message(context, 'Autorisation refusée. Autorisez les notifications dans Android.'); return; }
      } else {
        await NotificationService.desactiver();
      }
      if (mounted) setState(() => actives = valeur);
      if (mounted) message(context, valeur ? 'Rappel quotidien programmé à 19 h.' : 'Rappel quotidien désactivé.');
    } catch (_) { if (mounted) message(context, 'Configuration impossible. Vérifiez les autorisations Android.'); }
  }
  Future<void> tester() async {
    try { await NotificationService.testerNotification(); if (mounted) message(context, 'Notification immédiate envoyée.'); }
    catch (_) { if (mounted) message(context, 'Test impossible : vérifiez les autorisations Android.'); }
  }
  Future<void> programmerTest() async {
    try { final n = await NotificationService.testerRappelProgramme(); if (mounted) message(context, 'Test programmé dans une minute. $n notification(s) en attente.'); }
    catch (_) { if (mounted) message(context, 'Programmation impossible. Vérifiez les autorisations Android.'); }
  }
  @override
  Widget build(BuildContext context) => Scaffold(
    backgroundColor: couleurFondPalette,
    appBar: AppBar(title: Text('Notifications')),
    body: charge ? Center(child: CircularProgressIndicator()) : ListView(
      padding: const EdgeInsets.all(18),
      children: [
        carte(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Icon(Icons.notifications_active_rounded, size: 34, color: couleurAccentPalette),
          SizedBox(height: 12),
          Text('Restez informé de votre boutique', style: TextStyle(fontSize: 18, fontWeight: FontWeight.w900, color: couleurTextePalette)),
          SizedBox(height: 6),
          Text('Activez le rappel quotidien pour penser à vérifier les ventes et les niveaux de stock.', style: TextStyle(color: couleurTexteSecondairePalette, fontSize: 12)),
          const Divider(height: 25),
          SwitchListTile(contentPadding: EdgeInsets.zero, value: actives, onChanged: basculer,
            title: Text('Rappel quotidien à 19 h', style: TextStyle(fontWeight: FontWeight.w800)),
            subtitle: Text('Programmation locale sur cet appareil.')),
        ])),
        SizedBox(height: 12),
        carte(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Text('Vérifier le fonctionnement', style: TextStyle(fontSize: 15, fontWeight: FontWeight.w900, color: couleurTextePalette)),
          SizedBox(height: 10),
          SizedBox(width: double.infinity, child: OutlinedButton.icon(onPressed: tester, icon: Icon(Icons.notifications_rounded), label: Text('Envoyer une notification test'))),
          SizedBox(height: 7),
          SizedBox(width: double.infinity, child: TextButton.icon(onPressed: programmerTest, icon: Icon(Icons.schedule_rounded), label: Text('Tester un rappel dans une minute'))),
        ])),
        Padding(padding: EdgeInsets.only(top: 10), child: Text('Important : Android doit autoriser les notifications pour CedjVendo. Les tests réels doivent être confirmés sur le téléphone.', style: TextStyle(color: couleurTexteSecondairePalette, fontSize: 11))),
      ],
    ),
    bottomNavigationBar: navigationBoutique(context, 0),
  );
}

class ArticlesScreen extends StatefulWidget {
  const ArticlesScreen({super.key});

  @override
  State<ArticlesScreen> createState() => _ArticlesScreenState();
}

class _ArticlesScreenState extends State<ArticlesScreen> with CloudDataRefresh<ArticlesScreen> {
  final rechercheCtrl = TextEditingController();
  String recherche = '';

  void ajouter() {
    if (!verifierDroitEcriture(context)) return;
    Navigator.push(context, MaterialPageRoute(builder: (_) => const NouvelArticleScreen()))
        .then((_) { if (mounted) setState(() {}); });
  }

  Future<void> modifier(Map<String, dynamic> produit) async {
    if (!verifierDroitEcriture(context)) return;
    await Navigator.push(context, MaterialPageRoute(builder: (_) => NouvelArticleScreen(produit: produit)));
    if (mounted) setState(() {});
  }

  String _texteSpanExcel(xls.TextSpan span) {
    final texte = StringBuffer(span.text ?? '');
    for (final enfant in span.children ?? const <xls.TextSpan>[]) {
      texte.write(_texteSpanExcel(enfant));
    }
    return texte.toString();
  }

  String _texteCelluleExcel(dynamic cellule) {
    final valeur = cellule?.value;
    if (valeur == null) return '';
    if (valeur is xls.TextCellValue) return _texteSpanExcel(valeur.value).trim();
    if (valeur is xls.IntCellValue) return valeur.value.toString();
    if (valeur is xls.DoubleCellValue) return valeur.value.toString();
    if (valeur is xls.BoolCellValue) return valeur.value ? 'true' : 'false';
    if (valeur is xls.FormulaCellValue) return valeur.formula.toString();
    if (valeur is xls.DateCellValue) return valeur.asDateTimeLocal().toIso8601String();
    if (valeur is xls.DateTimeCellValue) return valeur.asDateTimeLocal().toIso8601String();
    if (valeur is xls.TimeCellValue) return valeur.asDuration().toString();
    return '';
  }

  String _enteteExcel(String valeur) {
    return valeur.toLowerCase().trim()
        .replaceAll('é', 'e').replaceAll('è', 'e').replaceAll('ê', 'e')
        .replaceAll('à', 'a').replaceAll('â', 'a')
        .replaceAll('ô', 'o').replaceAll('ù', 'u').replaceAll('û', 'u')
        .replaceAll('ç', 'c').replaceAll(RegExp(r'[^a-z0-9]'), '');
  }

  double? _nombreExcel(String valeur) => nombreSaisi(valeur);

  int? _entierExcel(String valeur) {
    final nombre = _nombreExcel(valeur);
    if (nombre == null || !nombre.isFinite || nombre < 0 || nombre % 1 != 0) return null;
    return nombre.toInt();
  }

  Future<void> importerExcel() async {
    if (!verifierDroitEcriture(context)) return;
    try {
      final selection = await FilePicker.platform.pickFiles(
        dialogTitle: 'Choisir le fichier Excel des articles',
        type: FileType.custom,
        allowedExtensions: ['xlsx'],
        withData: true,
      );
      if (selection == null || selection.files.isEmpty) return;
      final octets = selection.files.single.bytes;
      if (octets == null) {
        if (mounted) message(context, 'Impossible de lire ce fichier Excel.');
        return;
      }
      final classeur = xls.Excel.decodeBytes(octets);
      if (classeur.tables.isEmpty) {
        if (mounted) message(context, 'Le fichier ne contient aucune feuille Excel.');
        return;
      }
      final alias = <String, List<String>>{
        'nom': ['nom', 'nomdumodele', 'nomdelarticle', 'article', 'modele', 'produit', 'designation', 'designationarticle'],
        'marque': ['marque', 'brand'],
        'reference': ['reference', 'referencearticle', 'ref', 'code'],
        'type': ['type', 'typedarticle', 'categorie', 'categoriearticle', 'category'],
        'modele': ['modele', 'model', 'version', 'taille', 'pointure', 'pointurenumero', 'numero', 'size'],
        'prixUsd': ['prixusd', 'usd', 'prixdollar', 'prixventeusd', 'prixdeventeusd', 'prixdeventeenusd', 'prixenusd'],
        'prixFc': ['prixfc', 'fc', 'cdf', 'prixcdf', 'prixventefc', 'prixdeventefc', 'prixdeventeenfc', 'prixenfc'],
        'coutUsd': ['coutusd', 'achatusd', 'coutdachatusd', 'coutdachatenusd', 'prixdachatusd', 'prixdachatenusd'],
        'coutFc': ['coutfc', 'achatfc', 'coutdachatfc', 'coutdachatenfc', 'prixdachatfc', 'prixdachatenfc'],
        'stock': ['stock', 'stockdisponible', 'quantite', 'quantiteenstock', 'quantitedisponible', 'qte'],
        'seuil': ['seuil', 'alerte', 'seuilalerte'],
      };

      // Les feuilles de couverture peuvent contenir un titre et plusieurs
      // lignes formatées : rechercher les vrais en-têtes dans les 10 premières
      // lignes de chaque feuille, au lieu de choisir la première non vide.
      var feuilleChoisie;
      int? indexEntetes;
      for (final feuille in classeur.tables.values) {
        final limite = min(feuille.rows.length, 10);
        for (var i = 0; i < limite; i++) {
          final candidats = feuille.rows[i]
              .map(_texteCelluleExcel)
              .map(_enteteExcel)
              .toList();
          bool contient(String cle) =>
              candidats.any((entete) => alias[cle]!.contains(entete));
          if (contient('nom') &&
              contient('stock') &&
              (contient('prixUsd') || contient('prixFc'))) {
            feuilleChoisie = feuille;
            indexEntetes = i;
            break;
          }
        }
        if (feuilleChoisie != null) break;
      }
      if (feuilleChoisie == null || indexEntetes == null) {
        if (mounted) {
          message(context, 'Aucune feuille ne contient les en-têtes requis : Nom, Stock et au moins un prix.');
        }
        return;
      }
      final lignes = feuilleChoisie.rows;
      final entetes = lignes[indexEntetes].map(_texteCelluleExcel).map(_enteteExcel).toList();
      final colonnes = <String, int>{};
      for (final entree in alias.entries) {
        final index = entetes.indexWhere((h) => entree.value.contains(h));
        if (index >= 0) colonnes[entree.key] = index;
      }
      if (!colonnes.containsKey('nom') ||
          (!colonnes.containsKey('prixUsd') && !colonnes.containsKey('prixFc')) ||
          !colonnes.containsKey('stock')) {
        if (mounted) message(context, 'En-têtes requis : Nom, Stock et au moins un prix (Prix USD ou Prix FC).');
        return;
      }

      String cellule(List<dynamic> ligne, String cle) {
        final index = colonnes[cle];
        if (index == null || index >= ligne.length) return '';
        return _texteCelluleExcel(ligne[index]);
      }

      final referencesExistantes = stockage.produits
          .map((p) => (p['reference'] ?? '').toString().toUpperCase())
          .where((r) => r.isNotEmpty).toSet();
      final groupes = <String, String>{};
      final variantesExistantes = stockage.produits.map((p) {
        final cle = [
          (p['nom'] ?? '').toString().trim().toLowerCase(),
          (p['marque'] ?? '').toString().trim().toLowerCase(),
          (p['type'] ?? '').toString().trim().toLowerCase(),
          (p['modele'] ?? p['taille'] ?? '').toString().trim().toLowerCase(),
        ];
        return cle.join('|');
      }).toSet();
      final nouveaux = <Map<String, dynamic>>[];
      var ignores = 0;
      final baseId = DateTime.now().microsecondsSinceEpoch;
      final prefixeBoutique = '${stockage.boutiqueLocaleActiveId}_';

      for (var i = indexEntetes + 1; i < lignes.length; i++) {
        final ligne = lignes[i];
        if (ligne.every((cell) => _texteCelluleExcel(cell).isEmpty)) continue;
        final nomArticle = cellule(ligne, 'nom').trim();
        final marqueArticle = cellule(ligne, 'marque').trim();
        final modeleArticle = cellule(ligne, 'modele').trim();
        final stockArticle = _entierExcel(cellule(ligne, 'stock'));
        var usd = _nombreExcel(cellule(ligne, 'prixUsd'));
        var fc = _nombreExcel(cellule(ligne, 'prixFc'));
        if (usd == null && fc != null && stockage.taux > 0) usd = fc / stockage.taux;
        if (fc == null && usd != null && stockage.taux > 0) fc = (usd * stockage.taux).roundToDouble();
        if (nomArticle.isEmpty || stockArticle == null || usd == null || fc == null ||
            !usd.isFinite || !fc.isFinite || usd <= 0 || fc <= 0) {
          ignores++;
          continue;
        }

        final typeBrut = cellule(ligne, 'type').trim().toLowerCase();
        final typeNormalise = typeBrut
            .replaceAll('é', 'e')
            .replaceAll('è', 'e')
            .replaceAll('ê', 'e')
            .replaceAll(' ', '')
            .replaceAll('-', '');
        final typeArticle = switch (typeNormalise) {
          'sac' || 'sacs' || 'bag' || 'bags' => 'Sac',
          'autre' || 'autres' || 'accessoire' || 'accessoires' => 'Autre',
          'babouche' || 'babouches' || 'sandale' || 'sandales' => 'Babouche',
          _ => 'Babouche',
        };
        var referenceArticle = cellule(ligne, 'reference').trim().toUpperCase();
        if (referenceArticle.isEmpty) referenceArticle = 'IMP-${baseId + i}';
        if (referencesExistantes.contains(referenceArticle)) {
          final suffixe = modeleArticle.toUpperCase().replaceAll(RegExp(r'[^A-Z0-9]+'), '-');
          if (suffixe.isEmpty) {
            ignores++;
            continue;
          }
          referenceArticle = '$referenceArticle-$suffixe';
        }
        if (!referencesExistantes.add(referenceArticle)) {
          ignores++;
          continue;
        }

        final cleGroupe = '${nomArticle.toLowerCase()}|${marqueArticle.toLowerCase()}|${typeArticle.toLowerCase()}';
        final cleVariante = '$cleGroupe|${modeleArticle.toLowerCase()}';
        if (!variantesExistantes.add(cleVariante)) {
          ignores++;
          continue;
        }
        final groupeId = groupes.putIfAbsent(cleGroupe, () => 'XLS-${baseId + groupes.length}');
        final coutUsd = _nombreExcel(cellule(ligne, 'coutUsd'));
        final coutFc = _nombreExcel(cellule(ligne, 'coutFc'));
        final seuilArticle = _entierExcel(cellule(ligne, 'seuil')) ?? 3;
        nouveaux.add({
          'id': '${prefixeBoutique}${baseId + i}',
          'boutiqueId': stockage.boutiqueLocaleActiveId,
          'boutiqueNom': stockage.nomBoutiqueLocaleActive,
          'groupeId': groupeId,
          'reference': referenceArticle,
          'nom': nomArticle,
          'marque': marqueArticle,
          'type': typeArticle,
          'modele': modeleArticle,
          'prixUsd': usd,
          'prixFc': fc,
          if (coutUsd != null && coutUsd >= 0) 'coutUsd': coutUsd,
          if (coutFc != null && coutFc >= 0) 'coutFc': coutFc,
          'stock': stockArticle,
          'seuil': seuilArticle,
          'photo': null,
        });
      }

      if (nouveaux.isEmpty) {
        if (mounted) message(context, 'Aucun article importable. Vérifie les colonnes et les prix du fichier.');
        return;
      }
      stockage.produits.addAll(nouveaux);
      try {
        await stockage.sauver();
      } catch (_) {
        stockage.produits.removeWhere((p) =>
            nouveaux.any((n) => n['id'] == p['id']));
        if (mounted) message(context, 'Import interrompu : les données précédentes ont été conservées.');
        return;
      }
      if (mounted) {
        setState(() {});
        message(context, '${nouveaux.length} variante(s) importée(s) · $ignores ligne(s) ignorée(s).');
      }
    } catch (_) {
      if (mounted) message(context, 'Lecture Excel impossible. Vérifie que le fichier .xlsx est valide.');
    }
  }

  Future<void> supprimer(Map<String, dynamic> produit) async {
    if (!verifierDroitEcriture(context)) return;
    final id = produit['id']?.toString();
    final libelleHistorique = '${produit['nom']} (${produit['type']})';
    if (id == null || articleADejaEteVendu(id, libelleHistorique, stockage.ventes)) {
      message(context, 'Suppression impossible : cet article possède un historique de ventes.');
      return;
    }
    final confirmer = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text('Supprimer cet article ?'),
        content: Text('L’article « ${produit['nom']} » sera retiré du catalogue.'),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx, false), child: Text('Garder')),
          ElevatedButton(onPressed: () => Navigator.pop(ctx, true), child: Text('Supprimer')),
        ],
      ),
    );
    if (confirmer != true || !mounted) return;
    final index = stockage.produits.indexWhere((p) => p['id']?.toString() == id);
    if (index < 0) return;
    final retire = stockage.produits.removeAt(index);
    try {
      await stockage.sauver();
    } catch (_) {
      stockage.produits.insert(index, retire);
      if (mounted) message(context, 'Suppression impossible : les données n’ont pas pu être sauvegardées.');
      return;
    }
    if (mounted) setState(() {});
  }

  @override
  void dispose() {
    rechercheCtrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final tous = stockage.produits;
    final groupes = <String, List<Map<String, dynamic>>>{};
    for (final p in tous) {
      final groupeId = (p['groupeId'] ?? p['id']).toString();
      groupes.putIfAbsent(groupeId, () => <Map<String, dynamic>>[]).add(p);
    }
    final termeRecherche = recherche.trim().toLowerCase();
    final liste = groupes.values.where((variantes) {
      if (termeRecherche.isEmpty) return true;
      return variantes.any((p) =>
          ['nom', 'marque', 'reference', 'type', 'taille', 'couleur']
              .any((cle) => (p[cle] ?? '').toString().toLowerCase().contains(termeRecherche)));
    }).toList();
    final valeurStock = tous.fold<double>(0, (s, p) =>
        s + ((p['stock'] as num).toDouble() *
            (p['prixUsd'] as num).toDouble()));
    final alertes = tous.where((p) =>
        (p['stock'] as num).toInt() <= (p['seuil'] as num).toInt()).length;

    return Scaffold(
      backgroundColor: couleurFondPalette,
      appBar: AppBar(
        title: Text('Catalogue · ${stockage.nomBoutiqueLocaleActive}'),
        actions: [
          IconButton(
            tooltip: 'Importer depuis Excel',
            onPressed: estInviteLectureSeule ? null : importerExcel,
            icon: Icon(Icons.file_upload_outlined),
          ),
        ],
      ),
      floatingActionButton: FloatingActionButton.extended(
        backgroundColor: couleurAccentPalette,
        foregroundColor: couleurTextePalette,
        elevation: 4,
        onPressed: estInviteLectureSeule ? null : ajouter,
        icon: Icon(Icons.add_rounded),
        label: Text('Nouvel article', style: TextStyle(fontWeight: FontWeight.w800)),
      ),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(18, 18, 18, 100),
        children: [
          Container(
            padding: const EdgeInsets.all(19),
            decoration: BoxDecoration(
              gradient: LinearGradient(
                colors: [couleurAccentPalette, couleurAccentFoncePalette],
                begin: Alignment.topLeft, end: Alignment.bottomRight,
              ),
              borderRadius: BorderRadius.circular(22),
            ),
            child: Row(children: [
              Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text('VOTRE CATALOGUE', style: TextStyle(color: Colors.white70, fontSize: 10, fontWeight: FontWeight.w800, letterSpacing: 1.2)),
                SizedBox(height: 7),
                Text('${groupes.length} modèle(s)', style: TextStyle(color: Colors.white, fontSize: 25, fontWeight: FontWeight.w900)),
                SizedBox(height: 4),
                Text('$alertes en alerte de stock', style: TextStyle(color: Colors.white70, fontSize: 12)),
              ])),
              Container(width: 54, height: 54,
                decoration: BoxDecoration(color: Colors.white.withValues(alpha: 0.10), borderRadius: BorderRadius.circular(17)),
                child: Icon(Icons.inventory_2_rounded, color: couleurAccentPalette, size: 27)),
            ]),
          ),
          SizedBox(height: 16),
          TextField(
            controller: rechercheCtrl,
            onChanged: (v) => setState(() => recherche = v),
            decoration: InputDecoration(
              hintText: 'Rechercher par nom, marque, référence, taille…',
              prefixIcon: Icon(Icons.search_rounded),
              suffixIcon: recherche.isEmpty ? null : IconButton(
                onPressed: () { rechercheCtrl.clear(); setState(() => recherche = ''); },
                icon: Icon(Icons.close_rounded),
              ),
              filled: true, fillColor: Colors.white,
              border: OutlineInputBorder(borderRadius: BorderRadius.circular(16), borderSide: BorderSide(color: couleurBordurePalette)),
              enabledBorder: OutlineInputBorder(borderRadius: BorderRadius.circular(16), borderSide: BorderSide(color: couleurBordurePalette)),
            ),
          ),
          SizedBox(height: 16),
          Row(children: [
            Expanded(child: _indicateur('Modèles', groupes.length.toString(), Icons.widgets_outlined)),
            SizedBox(width: 10),
            Expanded(child: _indicateur('Alertes', alertes.toString(), Icons.warning_amber_rounded, couleur: alertes > 0 ? const Color(0xFFC65353) : const Color(0xFF3D806B))),
            SizedBox(width: 10),
            Expanded(child: _indicateur('Valeur USD', montant(valeurStock, 'USD'), Icons.payments_outlined)),
          ]),
          SizedBox(height: 20),
          Row(children: [
            Expanded(child: Text('Tous les articles', style: TextStyle(color: couleurTextePalette, fontSize: 18, fontWeight: FontWeight.w900))),
            Text('${liste.length} résultat(s)', style: TextStyle(color: couleurTexteSecondairePalette, fontSize: 11, fontWeight: FontWeight.w600)),
          ]),
          SizedBox(height: 9),
          if (tous.isEmpty)
            carte(child: Padding(
              padding: EdgeInsets.symmetric(vertical: 24),
              child: Column(children: [
                Icon(Icons.inventory_2_outlined, size: 42, color: Color(0xFF9AA8B0)),
                SizedBox(height: 10),
                Text('Votre catalogue est encore vide', style: TextStyle(fontWeight: FontWeight.w800, color: couleurTextePalette)),
                SizedBox(height: 5),
                Text('Ajoutez votre premier article pour commencer.', textAlign: TextAlign.center, style: TextStyle(color: couleurTexteSecondairePalette, fontSize: 12)),
              ]),
            ))
          else if (liste.isEmpty)
            carte(child: Text('Aucun article ne correspond à cette recherche.', style: TextStyle(color: couleurTexteSecondairePalette)))
          else
            for (final variantes in liste)
              Builder(builder: (context) {
                final p = variantes.first;
                final stockTotal = variantes.fold<int>(0, (total, v) => total + (v['stock'] as num).toInt());
                return carte(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Row(crossAxisAlignment: CrossAxisAlignment.center, children: [
                    ClipRRect(borderRadius: BorderRadius.circular(15), child: SizedBox(
                      width: 66, height: 66, child: vignette(p, 28))),
                    SizedBox(width: 13),
                    Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                      Text((p['nom'] ?? '').toString(), maxLines: 1, overflow: TextOverflow.ellipsis,
                        style: TextStyle(color: couleurTextePalette, fontSize: 14, fontWeight: FontWeight.w900)),
                      SizedBox(height: 3),
                      Text('${(p['marque'] ?? '').toString().isEmpty ? '' : '${p['marque']} · '}${p['type']}', maxLines: 1, overflow: TextOverflow.ellipsis,
                        style: TextStyle(color: couleurTexteSecondairePalette, fontSize: 11)),
                      SizedBox(height: 7),
                      Wrap(spacing: 6, runSpacing: 5, children: [
                        pastille(_prix(p['prixUsd'], 'USD'), const Color(0xFF3D806B)),
                        pastille('Stock total : $stockTotal', variantes.any((v) => (v['stock'] as num).toInt() <= (v['seuil'] as num).toInt()) ? kRouge : const Color(0xFF3D806B)),
                      ]),
                    ])),
                  ]),
                  const Divider(height: 20),
                  for (final variante in variantes)
                    Padding(
                      padding: const EdgeInsets.symmetric(vertical: 3),
                      child: Row(children: [
                        Expanded(child: Text('${detailsVariante(variante)} · Stock ${variante['stock']} · Réf. ${variante['reference']}', style: TextStyle(color: Color(0xFF6F6259), fontSize: 11, fontWeight: FontWeight.w600))),
                        IconButton(tooltip: 'Modifier cet article', visualDensity: VisualDensity.compact,
                          onPressed: estInviteLectureSeule ? null : () => modifier(variante),
                          icon: Icon(Icons.edit_outlined, color: couleurAccentPalette, size: 18)),
                        IconButton(tooltip: 'Supprimer cet article', visualDensity: VisualDensity.compact,
                          onPressed: estInviteLectureSeule ? null : () => supprimer(variante),
                          icon: Icon(Icons.delete_outline, color: kRouge, size: 18)),
                      ]),
                    ),
                ]));
              }),
        ],
      ),
      bottomNavigationBar: navigationBoutique(context, 1),
    );
  }

  Widget _indicateur(String titre, String valeur, IconData icone, {Color? couleur}) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 13),
      decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(16),
        border: Border.all(color: couleurBordurePalette)),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Icon(icone, size: 17, color: couleur ?? couleurAccentPalette),
        SizedBox(height: 9),
        Text(valeur, maxLines: 1, overflow: TextOverflow.ellipsis,
          style: TextStyle(color: couleurTextePalette, fontSize: 14, fontWeight: FontWeight.w900)),
        SizedBox(height: 3),
        Text(titre, style: TextStyle(color: couleurTexteSecondairePalette, fontSize: 10, fontWeight: FontWeight.w600)),
      ]),
    );
  }
}

class NouvelArticleScreen extends StatefulWidget {
  final Map<String, dynamic>? produit;
  const NouvelArticleScreen({super.key, this.produit});

  @override
  State<NouvelArticleScreen> createState() => _NouvelArticleScreenState();
}

class _NouvelArticleScreenState extends State<NouvelArticleScreen> {
  final reference = TextEditingController();
  final nom = TextEditingController();
  final marque = TextEditingController();
  final modele = TextEditingController();
  final prixUsd = TextEditingController();
  final prixFc = TextEditingController();
  final coutUsd = TextEditingController();
  final coutFc = TextEditingController();
  final stock = TextEditingController(text: '0');
  final seuil = TextEditingController(text: '3');
  String type = 'Autre';
  String devisePrix = 'USD';
  String deviseCout = 'USD';
  String? photo;
  bool enCours = false;

  @override
  void initState() {
    super.initState();
    final p = widget.produit;
    if (p != null) {
      reference.text = (p['reference'] ?? '').toString();
      nom.text = (p['nom'] ?? '').toString();
      marque.text = (p['marque'] ?? '').toString();
      modele.text = (p['modele'] ?? p['taille'] ?? '').toString();
      prixUsd.text = (p['prixUsd'] ?? '').toString();
      prixFc.text = (p['prixFc'] ?? '').toString();
      coutUsd.text = (p['coutUsd'] ?? '').toString();
      coutFc.text = (p['coutFc'] ?? '').toString();
      stock.text = (p['stock'] ?? 0).toString();
      seuil.text = (p['seuil'] ?? 3).toString();
      type = typesArticle.contains(p['type']) ? p['type'] as String : typesArticle.first;
      photo = p['photo'] as String?;
    }
  }

  void convertirPrixSaisi(String valeur) {
    final destination = devisePrix == 'USD' ? prixFc : prixUsd;
    if (valeur.trim().isEmpty) {
      destination.clear();
      return;
    }
    final montantSaisi = nombreSaisi(valeur);
    final taux = stockage.taux;
    if (montantSaisi == null || !montantSaisi.isFinite || montantSaisi < 0 || taux <= 0) {
      destination.clear();
      return;
    }
    if (devisePrix == 'USD') {
      prixFc.text = (montantSaisi * taux).round().toString();
    } else {
      prixUsd.text = (montantSaisi / taux).toStringAsFixed(2);
    }
  }

  void convertirCoutSaisi(String valeur) {
    final destination = deviseCout == 'USD' ? coutFc : coutUsd;
    if (valeur.trim().isEmpty) {
      destination.clear();
      return;
    }
    final montantSaisi = nombreSaisi(valeur);
    final taux = stockage.taux;
    if (montantSaisi == null || !montantSaisi.isFinite || montantSaisi < 0 || taux <= 0) {
      destination.clear();
      return;
    }
    if (deviseCout == 'USD') {
      coutFc.text = (montantSaisi * taux).round().toString();
    } else {
      coutUsd.text = (montantSaisi / taux).toStringAsFixed(2);
    }
  }

  Future<void> prendrePhoto() async {
    try {
      final image = await ImagePicker().pickImage(source: ImageSource.camera, maxWidth: 600, imageQuality: 70);
      if (image == null || !mounted) return;
      final octets = await image.readAsBytes();
      if (!mounted) return;
      setState(() => photo = base64Encode(octets));
    } catch (_) {
      if (mounted) message(context, 'Impossible d’ouvrir l’appareil photo. Vérifie son autorisation puis réessaie.');
    }
  }

  Future<void> enregistrer() async {
    if (!verifierDroitEcriture(context)) return;
    if (enCours) return;
    if (nom.text.trim().isEmpty) {
      message(context, "Donne un nom à l'article.");
      return;
    }
    final usd = nombreSaisi(prixUsd.text);
    final fc = nombreSaisi(prixFc.text);
    final achatUsd = coutUsd.text.trim().isEmpty ? null : nombreSaisi(coutUsd.text);
    final achatFc = coutFc.text.trim().isEmpty ? null : nombreSaisi(coutFc.text);
    final quantiteStock = entierSaisi(stock.text);
    final seuilAlerte = entierSaisi(seuil.text);
    if (usd == null || !usd.isFinite || usd <= 0 || fc == null || !fc.isFinite || fc <= 0) {
      message(context, 'Saisis deux prix valides, strictement supérieurs à zéro.');
      return;
    }
    if ((coutUsd.text.trim().isNotEmpty && (achatUsd == null || !achatUsd.isFinite || achatUsd < 0)) ||
        (coutFc.text.trim().isNotEmpty && (achatFc == null || !achatFc.isFinite || achatFc < 0))) {
      message(context, 'Chaque coût d’achat saisi doit être un nombre positif ou nul.');
      return;
    }
    if (quantiteStock == null || quantiteStock < 0 || seuilAlerte == null || seuilAlerte < 0) {
      message(context, 'Le stock et le seuil doivent être des nombres entiers positifs ou nuls.');
      return;
    }
    final id = widget.produit?['id']?.toString() ??
        '${stockage.boutiqueLocaleActiveId}_${DateTime.now().microsecondsSinceEpoch}';
    var ref = reference.text.trim().toUpperCase();
    if (ref.isEmpty) {
      ref = 'ART-${id.substring(id.length - 5)}';
    }
    if (stockage.produits.any((p) => (p['reference'] ?? '') == ref && p['id']?.toString() != id)) {
      message(context, 'La référence $ref existe déjà. Choisis-en une autre.');
      return;
    }
    final groupeId = widget.produit?['groupeId']?.toString() ?? id;
    final article = <String, dynamic>{
      'id': id,
      'boutiqueId': stockage.boutiqueLocaleActiveId,
      'boutiqueNom': stockage.nomBoutiqueLocaleActive,
      'groupeId': groupeId,
      'reference': ref,
      'nom': nom.text.trim(),
      'marque': marque.text.trim(),
      'modele': modele.text.trim(),
      'type': type,
      'prixUsd': usd,
      'prixFc': fc,
      if (achatUsd != null) 'coutUsd': achatUsd,
      if (achatFc != null) 'coutFc': achatFc,
      'stock': quantiteStock,
      'seuil': seuilAlerte,
      'photo': photo,
    };
    if (enCours) return;
    final membresDuGroupe = widget.produit == null
        ? <Map<String, dynamic>>[]
        : stockage.produits.where((p) =>
            (p['groupeId'] ?? p['id']).toString() == groupeId).toList();
    final anciensMembres = membresDuGroupe
        .map((p) => MapEntry(p, Map<String, dynamic>.from(p))).toList();
    final idsAjoutes = <String>[];
    if (widget.produit != null) {
      widget.produit!
        ..clear()
        ..addAll(article);
      final champsCommuns = <String, dynamic>{
        'nom': nom.text.trim(),
        'marque': marque.text.trim(),
        'type': type,
        'modele': modele.text.trim(),
        'prixUsd': usd,
        'prixFc': fc,
        'seuil': seuilAlerte,
        'photo': photo,
      };
      for (final champ in ['coutUsd', 'coutFc']) {
        for (final membre in membresDuGroupe) {
          membre.remove(champ);
        }
      }
      if (achatUsd != null) champsCommuns['coutUsd'] = achatUsd;
      if (achatFc != null) champsCommuns['coutFc'] = achatFc;
      for (final membre in membresDuGroupe) {
        if (identical(membre, widget.produit)) continue;
        membre.addAll(champsCommuns);
      }
    } else {
      stockage.produits.add(article);
    }
    setState(() => enCours = true);
    try {
      await stockage.sauver();
    } catch (_) {
      stockage.produits.removeWhere((p) => idsAjoutes.contains(p['id']?.toString()));
      if (widget.produit == null) {
        stockage.produits.removeWhere((p) => p['id']?.toString() == id);
      } else {
        for (final ancien in anciensMembres) {
          ancien.key
            ..clear()
            ..addAll(ancien.value);
        }
      }
      if (mounted) {
        setState(() => enCours = false);
        message(context, 'Impossible d’enregistrer cet article. Réessaie.');
      }
      return;
    }
    if (mounted) Navigator.pop(context);
  }

  Widget _champ(TextEditingController c, String libelle, {TextInputType? clavier}) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 12),
      child: TextField(
        controller: c,
        keyboardType: clavier,
        decoration: InputDecoration(labelText: libelle),
      ),
    );
  }

  @override
  void dispose() {
    reference.dispose();
    nom.dispose();
    marque.dispose();
    modele.dispose();
    prixUsd.dispose();
    prixFc.dispose();
    coutUsd.dispose();
    coutFc.dispose();
    stock.dispose();
    seuil.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final edition = widget.produit != null;
    return Scaffold(
      backgroundColor: couleurFondPalette,
      appBar: AppBar(title: Text(edition ? 'Modifier l’article' : 'Créer un article')),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(18, 18, 18, 30),
        children: [
          Container(
            padding: const EdgeInsets.all(19),
            decoration: BoxDecoration(
              gradient: LinearGradient(colors: [couleurAccentPalette, couleurAccentFoncePalette],
                begin: Alignment.topLeft, end: Alignment.bottomRight),
              borderRadius: BorderRadius.circular(22),
            ),
            child: Row(children: [
              Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text(edition ? 'MISE À JOUR DU CATALOGUE' : 'NOUVEAU DANS LA BOUTIQUE',
                  style: TextStyle(color: Colors.white70, fontSize: 9, fontWeight: FontWeight.w800, letterSpacing: 1.1)),
                SizedBox(height: 8),
                Text(edition ? 'Modifier la fiche' : 'Ajouter un article',
                  style: TextStyle(color: Colors.white, fontSize: 21, fontWeight: FontWeight.w900)),
                SizedBox(height: 4),
                Text('Renseignez les détails, les prix et les quantités.',
                  style: TextStyle(color: Colors.white70, fontSize: 11)),
              ])),
              Icon(Icons.edit_note_rounded, color: couleurAccentPalette, size: 38),
            ]),
          ),
          SizedBox(height: 16),
          _sectionForm('02', 'Informations générales'),
          carte(child: Column(children: [
            _champ(nom, 'Nom de l’article *'),
            _champ(marque, 'Marque (facultative)'),
            _champ(modele, 'Modèle (facultatif)'),
            Padding(padding: EdgeInsets.only(bottom: 4), child: Align(alignment: Alignment.centerLeft, child: Text('Exemples : téléphone, batterie, casque, produit pharmaceutique. Le modèle sert à préciser la version ou la référence de l’article.', style: TextStyle(color: couleurTexteSecondairePalette, fontSize: 11)))),
          ])),
          _sectionForm('03', 'Prix de vente et coût d’achat'),
          carte(child: Column(children: [
            if (stockage.taux > 0) ...[
              SegmentedButton<String>(
                segments: const [ButtonSegment(value: 'USD', label: Text('Saisir en USD')), ButtonSegment(value: 'FC', label: Text('Saisir en FC'))],
                selected: {devisePrix},
                onSelectionChanged: (v) => setState(() => devisePrix = v.first),
              ),
              SizedBox(height: 10),
              TextField(
                controller: devisePrix == 'USD' ? prixUsd : prixFc,
                keyboardType: const TextInputType.numberWithOptions(decimal: true),
                decoration: InputDecoration(
                  labelText: devisePrix == 'USD' ? 'Prix de vente (USD)' : 'Prix de vente (FC)',
                  helperText: 'Conversion automatique au taux de ${stockage.taux.toStringAsFixed(0)} FC pour 1 USD.',
                ),
                onChanged: convertirPrixSaisi,
              ),
            ] else ...[
              _champ(prixUsd, 'Prix en dollars US (USD)', clavier: const TextInputType.numberWithOptions(decimal: true)),
              _champ(prixFc, 'Prix en francs congolais (FC)', clavier: const TextInputType.numberWithOptions(decimal: true)),
              Padding(
                padding: EdgeInsets.only(bottom: 10),
                child: Align(alignment: Alignment.centerLeft, child: Text('Pour activer la conversion automatique, enregistre d’abord le taux USD/FC dans les paramètres de la boutique.', style: TextStyle(color: couleurAccentFoncePalette, fontSize: 10))),
              ),
            ],
            const Divider(height: 22),
            if (stockage.taux > 0) ...[
              SegmentedButton<String>(
                segments: const [
                  ButtonSegment(value: 'USD', label: Text('Coût en USD')),
                  ButtonSegment(value: 'FC', label: Text('Coût en FC')),
                ],
                selected: {deviseCout},
                onSelectionChanged: (v) => setState(() => deviseCout = v.first),
              ),
              SizedBox(height: 10),
              TextField(
                controller: deviseCout == 'USD' ? coutUsd : coutFc,
                keyboardType: const TextInputType.numberWithOptions(decimal: true),
                decoration: InputDecoration(
                  labelText: deviseCout == 'USD' ? 'Coût d’achat (USD)' : 'Coût d’achat (FC)',
                  helperText: 'Conversion automatique au taux de ${stockage.taux.toStringAsFixed(0)} FC pour 1 USD.',
                ),
                onChanged: convertirCoutSaisi,
              ),
            ] else ...[
              _champ(coutUsd, 'Coût d’achat en dollars (USD)', clavier: const TextInputType.numberWithOptions(decimal: true)),
              _champ(coutFc, 'Coût d’achat en francs (FC)', clavier: const TextInputType.numberWithOptions(decimal: true)),
              Padding(
                padding: EdgeInsets.only(bottom: 8),
                child: Align(alignment: Alignment.centerLeft, child: Text('Enregistre le taux USD/FC dans les paramètres pour activer la conversion automatique.',
                  style: TextStyle(color: couleurAccentFoncePalette, fontSize: 10))),
              ),
            ],
            Row(children: [
              Icon(Icons.info_outline_rounded, color: couleurTexteSecondairePalette, size: 15),
              SizedBox(width: 6),
              Expanded(child: Text('Les coûts d’achat sont facultatifs, mais nécessaires pour calculer une marge fiable. Laisse vide si le coût est inconnu.',
                style: TextStyle(color: couleurTexteSecondairePalette, fontSize: 10))),
            ]),
          ])),
          _sectionForm('04', 'Gestion des quantités'),
          carte(child: Column(children: [
            _champ(stock, 'Quantité disponible', clavier: TextInputType.number),
            SizedBox(height: 12),
            _champ(seuil, 'Seuil d’alerte de stock', clavier: TextInputType.number),
            SizedBox(height: 5),
            Align(alignment: Alignment.centerLeft, child: Text('Une alerte sera affichée lorsque le stock atteint ou passe sous cette quantité.', style: TextStyle(color: couleurTexteSecondairePalette, fontSize: 10))),
          ])),
          SizedBox(height: 8),
          SizedBox(height: 56, child: ElevatedButton.icon(
            onPressed: enCours ? null : enregistrer,
            icon: enCours
                ? SizedBox(width: 18, height: 18, child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white))
                : Icon(edition ? Icons.save_outlined : Icons.add_circle_outline_rounded),
            label: Text(enCours ? 'Enregistrement…' : (edition ? 'Enregistrer les modifications' : 'Ajouter au catalogue'),
              style: TextStyle(fontSize: 14, fontWeight: FontWeight.w800)),
          )),
        ],
      ),
    );
  }

  Widget _sectionForm(String numero, String titre) {
    return Padding(
      padding: const EdgeInsets.only(left: 2, top: 13, bottom: 2),
      child: Row(children: [
        Container(width: 25, height: 25, alignment: Alignment.center,
          decoration: BoxDecoration(color: couleurAccentPalette.withValues(alpha: 0.18), borderRadius: BorderRadius.circular(8)),
          child: Text(numero, style: TextStyle(color: couleurAccentFoncePalette, fontSize: 11, fontWeight: FontWeight.w900))),
        SizedBox(width: 9),
        Text(titre, style: TextStyle(color: couleurTextePalette, fontSize: 15, fontWeight: FontWeight.w900)),
      ]),
    );
  }
}

// ===================== NOUVELLE VENTE =====================
class VenteScreen extends StatefulWidget {
  const VenteScreen({super.key});

  @override
  State<VenteScreen> createState() => _VenteScreenState();
}

class _VenteScreenState extends State<VenteScreen> with CloudDataRefresh<VenteScreen> {
  String monnaie = 'USD';
  bool enCours = false;
  final vendeur = TextEditingController();
  final client = TextEditingController();
  final telephoneClient = TextEditingController();
  final Map<String, int> panier = {};

  Map<String, dynamic>? _produit(String id) {
    for (final p in stockage.produits) {
      if (p['id']?.toString() == id &&
          (p['boutiqueId'] == null ||
              p['boutiqueId'].toString() == stockage.boutiqueLocaleActiveId)) {
        return p;
      }
    }
    return null;
  }

  double _prix(Map<String, dynamic> p) {
    final valeur = monnaie == 'USD' ? p['prixUsd'] : p['prixFc'];
    return (valeur as num).toDouble();
  }

  double get totalPanier {
    var total = 0.0;
    for (final e in panier.entries) {
      final p = _produit(e.key);
      if (p != null) total += _prix(p) * e.value;
    }
    return total;
  }

  int get quantiteTotale => panier.values.fold(0, (a, b) => a + b);

  void _ajouter(String? id) {
    if (!verifierDroitEcriture(context)) return;
    if (id == null) return;
    final p = _produit(id);
    if (p == null) return;
    final stock = (p['stock'] as num).toInt();
    final deja = panier[id] ?? 0;
    if (stock <= deja) {
      message(context, 'Stock insuffisant pour ajouter cet article.');
      return;
    }
    setState(() => panier[id] = deja + 1);
  }

  void _modifierQuantite(String id, int delta) {
    if (!verifierDroitEcriture(context)) return;
    final p = _produit(id);
    if (p == null) return;
    final nouvelle = (panier[id] ?? 0) + delta;
    if (nouvelle <= 0) {
      setState(() => panier.remove(id));
      return;
    }
    if (nouvelle > (p['stock'] as num).toInt()) {
      message(context, 'La quantité dépasse le stock disponible.');
      return;
    }
    setState(() => panier[id] = nouvelle);
  }

  Future<void> enregistrer() async {
    if (!verifierDroitEcriture(context)) return;
    if (enCours) return;
    if (panier.isEmpty) {
      message(context, 'Ajoute au moins un article au panier.');
      return;
    }

    // Revalider intégralement les lignes juste avant toute mutation.
    final lignes = <Map<String, dynamic>>[];
    final stocksAvant = <String, int>{};
    for (final entree in panier.entries) {
      final p = _produit(entree.key);
      if (p == null) {
        message(context, 'Un article du panier n’existe plus. Actualise le panier.');
        return;
      }
      final stock = (p['stock'] as num).toInt();
      if (entree.value <= 0 || stock < entree.value) {
        message(context, 'Stock insuffisant pour ${p['nom']} : disponible $stock.');
        return;
      }
      final prix = _prix(p);
      final cout = (monnaie == 'USD' ? p['coutUsd'] : p['coutFc']) as num?;
      if (!prix.isFinite || prix <= 0 ||
          (cout != null && (!cout.isFinite || cout < 0))) {
        message(context, 'Prix ou coût invalide pour ${p['nom']}. Corrige sa fiche.');
        return;
      }
      stocksAvant[entree.key] = stock;
      final qte = entree.value;
      final marque = (p['marque'] ?? '').toString().trim();
      final libelle = '${p['nom']}${marque.isEmpty ? '' : ' · $marque'} (${p['type']}) · ${detailsVariante(p)}';
      lignes.add({
        'boutiqueId': stockage.boutiqueLocaleActiveId,
        'boutiqueNom': stockage.nomBoutiqueLocaleActive,
        'produitId': entree.key,
        'produit': libelle,
        'reference': (p['reference'] ?? '').toString(),
        'prixUnitaire': prix,
        if (cout != null) 'coutUnitaire': cout.toDouble(),
        'quantite': qte,
        'montant': prix * qte,
      });
    }

    final dateVente = DateTime.now();
    final idVente = '${stockage.boutiqueLocaleActiveId}_${dateVente.microsecondsSinceEpoch}';
    final total = lignes.fold<double>(0, (s, l) => s + (l['montant'] as num).toDouble());
    final vente = <String, dynamic>{
      'id': idVente,
      'boutiqueId': stockage.boutiqueLocaleActiveId,
      'boutiqueNom': stockage.nomBoutiqueLocaleActive,
      'annulee': false,
      'date': dateVente.toIso8601String(),
      'lignes': lignes,
      'quantite': quantiteTotale,
      'monnaie': monnaie,
      'montant': total,
      'vendeur': vendeur.text.trim().isEmpty ? 'Vendeur' : vendeur.text.trim(),
      'client': client.text.trim(),
      'telephoneClient': telephoneClient.text.trim(),
    };

    setState(() => enCours = true);
    for (final e in panier.entries) {
      final p = _produit(e.key)!;
      p['stock'] = stocksAvant[e.key]! - e.value;
    }
    stockage.ventes.add(vente);
    try {
      await stockage.sauver();
    } catch (_) {
      for (final e in stocksAvant.entries) {
        final p = _produit(e.key);
        if (p != null) p['stock'] = e.value;
      }
      stockage.ventes.remove(vente);
      if (mounted) {
        setState(() => enCours = false);
        message(context, 'Vente non enregistrée : aucun stock n’a été débité. Réessaie.');
      }
      return;
    }

    // La notification est créée par le déclencheur PostgreSQL après
    // l'enregistrement effectif du snapshot cloud. Ainsi, une vente en conflit
    // local n'est jamais annoncée comme déjà synchronisée.

    if (!mounted) return;
    setState(() {
      panier.clear();
      vendeur.clear();
      client.clear();
      telephoneClient.clear();
      enCours = false;
    });
    await _afficherRecu(vente, dateVente);
  }

  Future<void> _afficherRecu(Map<String, dynamic> vente, DateTime dateVente) async {
    final id = vente['id'].toString();
    final numero = id.length > 8 ? id.substring(id.length - 8) : id;
    final devise = vente['monnaie'].toString();
    final dateTexte = '${dateVente.day.toString().padLeft(2, '0')}/${dateVente.month.toString().padLeft(2, '0')}/${dateVente.year} à ${dateVente.hour.toString().padLeft(2, '0')}:${dateVente.minute.toString().padLeft(2, '0')}';
    await showDialog<void>(
      context: context,
      barrierDismissible: false,
      builder: (ctx) => AlertDialog(
        backgroundColor: const Color(0xFFFDFDFC),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(22)),
        title: Row(children: [Icon(Icons.check_circle_rounded, color: Color(0xFF3D806B)), SizedBox(width: 9), Text('Vente confirmée')]),
        content: SizedBox(
          width: double.maxFinite,
          child: SingleChildScrollView(child: Column(mainAxisSize: MainAxisSize.min, children: [
            Text('CEDJVENDO', style: TextStyle(color: couleurTextePalette, fontWeight: FontWeight.w900, letterSpacing: 1)),
            Text((vente['boutiqueNom'] ?? stockage.nomBoutiqueLocaleActive).toString().toUpperCase(),
              style: TextStyle(color: couleurTexteSecondairePalette, fontSize: 10, fontWeight: FontWeight.w800)),
            Text('PREUVE DE VENTE', style: TextStyle(color: couleurTexteSecondairePalette, fontSize: 9)),
            const Divider(height: 20),
            _ligneRecu('Transaction', '#$numero'),
            _ligneRecu('Date', dateTexte),
            for (final l in lignesVente(vente)) ...[
              const Divider(height: 14),
              Align(alignment: Alignment.centerLeft, child: Text(l['produit'].toString(), style: TextStyle(fontWeight: FontWeight.w800, color: couleurTextePalette))),
              if ((l['reference'] ?? '').toString().isNotEmpty)
                _ligneRecu('Réf. ${l['reference']}', '${l['quantite']} × ${montant((l['prixUnitaire'] as num).toDouble(), devise)}'),
              if ((l['reference'] ?? '').toString().isEmpty)
                _ligneRecu('${l['quantite']} × ${montant((l['prixUnitaire'] as num).toDouble(), devise)}', montant((l['montant'] as num).toDouble(), devise)),
              if ((l['reference'] ?? '').toString().isNotEmpty)
                _ligneRecu('Sous-total', montant((l['montant'] as num).toDouble(), devise)),
            ],
            const Divider(height: 20),
            if ((vente['client'] ?? '').toString().isNotEmpty) _ligneRecu('Client', vente['client'].toString()),
            if ((vente['telephoneClient'] ?? '').toString().isNotEmpty) _ligneRecu('Téléphone', vente['telephoneClient'].toString()),
            _ligneRecu('Vendeur', vente['vendeur'].toString()),
            _ligneRecu('TOTAL PAYÉ', montant((vente['montant'] as num).toDouble(), devise)),
            SizedBox(height: 8),
            Text('Merci pour votre confiance !', style: TextStyle(color: Color(0xFF3D806B), fontWeight: FontWeight.w700)),
          ])),
        ),
        actions: [
          Column(mainAxisSize: MainAxisSize.min, children: [
            SizedBox(width: double.infinity, child: ElevatedButton.icon(
              onPressed: () => _envoyerFactureWhatsApp(context, vente, dateVente),
              icon: Icon(Icons.chat_rounded),
              label: Text('Envoyer sur WhatsApp'),
            )),
            SizedBox(height: 8),
            SizedBox(width: double.infinity, child: OutlinedButton.icon(
              onPressed: () => _partagerFactureVente(context, vente, dateVente),
              icon: Icon(Icons.picture_as_pdf_rounded),
              label: Text('Partager le PDF'),
            )),
            SizedBox(height: 8),
            SizedBox(width: double.infinity, child: ElevatedButton(onPressed: () => Navigator.pop(ctx), child: Text('Terminer'))),
          ]),
        ],
      ),
    );
  }

  Widget _ligneRecu(String libelle, String valeur) => Padding(
    padding: const EdgeInsets.symmetric(vertical: 4),
    child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
      Expanded(child: Text(libelle, style: TextStyle(color: couleurTexteSecondairePalette, fontSize: 10))),
      SizedBox(width: 8),
      Flexible(child: Text(valeur, textAlign: TextAlign.end, style: TextStyle(color: couleurTextePalette, fontSize: 10, fontWeight: FontWeight.w700))),
    ]),
  );

  @override
  void dispose() {
    vendeur.dispose();
    client.dispose();
    telephoneClient.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final total = totalPanier;
    return Scaffold(
      backgroundColor: couleurFondPalette,
      appBar: AppBar(title: Text('Vente · ${stockage.nomBoutiqueLocaleActive}')),
      body: ListView(padding: const EdgeInsets.fromLTRB(18, 18, 18, 30), children: [
        Container(
          padding: const EdgeInsets.all(20),
          decoration: BoxDecoration(gradient: LinearGradient(colors: [couleurAccentPalette, couleurAccentFoncePalette]), borderRadius: BorderRadius.circular(22)),
          child: Row(children: [
            Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text('BOUTIQUE : ${stockage.nomBoutiqueLocaleActive.toUpperCase()}', style: TextStyle(color: Colors.white70, fontSize: 10, fontWeight: FontWeight.w800, letterSpacing: 1.0)),
              SizedBox(height: 7),
              Text('Panier de vente', style: TextStyle(color: Colors.white, fontSize: 22, fontWeight: FontWeight.w900)),
              SizedBox(height: 4),
              Text('Regroupe plusieurs articles dans une seule transaction.', style: TextStyle(color: Colors.white70, fontSize: 11)),
            ])),
            Icon(Icons.shopping_basket_rounded, color: couleurAccentPalette, size: 42),
          ]),
        ),
        SizedBox(height: 16),
        if (stockage.produits.isEmpty)
          carte(child: Text('Aucun article au catalogue. Ajoute d’abord des articles.', textAlign: TextAlign.center))
        else ...[
          _titreEtNumero('01', 'Ajouter au panier'),
          carte(child: Column(children: [
            DropdownButtonFormField<String>(
              initialValue: null,
              isExpanded: true,
              decoration: InputDecoration(labelText: 'Choisir un article', prefixIcon: Icon(Icons.inventory_2_outlined)),
              items: stockage.produits.map((p) {
                final id = p['id'].toString();
                final deja = panier[id] ?? 0;
                final disponible = (p['stock'] as num).toInt() - deja;
                return DropdownMenuItem<String>(
                  value: id,
                  enabled: disponible > 0,
                  child: Row(children: [
                    vignette(p, 34),
                    SizedBox(width: 9),
                    Expanded(child: Text('${p['nom']}${(p['marque'] ?? '').toString().isEmpty ? '' : ' · ${p['marque']}'} · ${detailsVariante(p)} · Réf. ${p['reference'] ?? '—'} · Stock $disponible', maxLines: 2, overflow: TextOverflow.ellipsis)),
                  ]),
                );
              }).toList(),
              onChanged: enCours || estInviteLectureSeule ? null : _ajouter,
            ),
            SizedBox(height: 9),
            Row(children: [
              Expanded(child: Text('Devise de la transaction', style: TextStyle(fontWeight: FontWeight.w700, color: couleurTextePalette))),
              SegmentedButton<String>(
                segments: const [ButtonSegment(value: 'USD', label: Text('USD')), ButtonSegment(value: 'FC', label: Text('FC'))],
                selected: {monnaie},
                onSelectionChanged: panier.isEmpty && !enCours ? (v) => setState(() => monnaie = v.first) : null,
              ),
            ]),
            if (panier.isNotEmpty)
              Padding(padding: EdgeInsets.only(top: 7), child: Align(alignment: Alignment.centerLeft, child: Text('La devise est verrouillée tant que le panier contient des articles.', style: TextStyle(color: couleurAccentFoncePalette, fontSize: 10)))),
          ])),
          _titreEtNumero('02', 'Articles sélectionnés · ${panier.length}'),
          if (panier.isEmpty)
            carte(child: Padding(padding: EdgeInsets.all(12), child: Text('Ton panier est vide. Choisis un article ci-dessus.', textAlign: TextAlign.center, style: TextStyle(color: couleurTexteSecondairePalette))))
          else
            for (final e in panier.entries)
              Builder(builder: (context) {
                final p = _produit(e.key)!;
                final prix = _prix(p);
                return carte(child: Row(children: [
                  vignette(p, 23),
                  SizedBox(width: 10),
                  Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                    Text('${p['nom']}${(p['marque'] ?? '').toString().isEmpty ? '' : ' · ${p['marque']}'}', maxLines: 1, overflow: TextOverflow.ellipsis, style: TextStyle(color: couleurTextePalette, fontWeight: FontWeight.w800)),
                    Text('${detailsVariante(p)} · Réf. ${p['reference'] ?? '—'}', style: TextStyle(color: couleurTexteSecondairePalette, fontSize: 10)),
                    Text('${montant(prix, monnaie)} / unité', style: TextStyle(color: couleurTexteSecondairePalette, fontSize: 10)),
                    Text('Sous-total : ${montant(prix * e.value, monnaie)}', style: TextStyle(color: couleurAccentPalette, fontWeight: FontWeight.w900, fontSize: 11)),
                  ])),
                  IconButton(onPressed: enCours || estInviteLectureSeule ? null : () => _modifierQuantite(e.key, -1), icon: Icon(Icons.remove_circle_outline)),
                  Text('${e.value}', style: TextStyle(fontWeight: FontWeight.w900)),
                  IconButton(onPressed: enCours || estInviteLectureSeule || e.value >= (p['stock'] as num).toInt() ? null : () => _modifierQuantite(e.key, 1), icon: Icon(Icons.add_circle_outline)),
                  IconButton(tooltip: 'Retirer', onPressed: enCours || estInviteLectureSeule ? null : () => setState(() => panier.remove(e.key)), icon: Icon(Icons.delete_outline, color: kRouge)),
                ]));
              }),
          _titreEtNumero('03', 'Informations de vente'),
          carte(child: Column(children: [
            TextField(controller: client, textCapitalization: TextCapitalization.words, decoration: InputDecoration(labelText: 'Nom du client (facultatif)', prefixIcon: Icon(Icons.person_add_alt_1_rounded))),
            SizedBox(height: 10),
            TextField(controller: telephoneClient, keyboardType: TextInputType.phone, maxLength: 20, decoration: InputDecoration(labelText: 'Téléphone du client (facultatif)', hintText: '+243…', prefixIcon: Icon(Icons.phone_outlined), counterText: '')),
            SizedBox(height: 10),
            TextField(controller: vendeur, textCapitalization: TextCapitalization.words, decoration: InputDecoration(labelText: 'Nom du vendeur (facultatif)', prefixIcon: Icon(Icons.badge_outlined))),
          ])),
          Container(
            padding: const EdgeInsets.all(20),
            decoration: BoxDecoration(gradient: LinearGradient(colors: [couleurAccentPalette, couleurAccentFoncePalette]), borderRadius: BorderRadius.circular(22)),
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text('RÉCAPITULATIF', style: TextStyle(color: Colors.white70, fontSize: 10, fontWeight: FontWeight.w800, letterSpacing: 1.2)),
              SizedBox(height: 8),
              Row(children: [Expanded(child: Text('Lignes d’articles', style: TextStyle(color: Colors.white70))), Text('${panier.length}', style: TextStyle(color: Colors.white, fontWeight: FontWeight.w800))]),
              Row(children: [Expanded(child: Text('Quantité totale', style: TextStyle(color: Colors.white70))), Text('$quantiteTotale', style: TextStyle(color: Colors.white, fontWeight: FontWeight.w800))]),
              const Divider(color: Colors.white24, height: 20),
              Row(children: [Expanded(child: Text('TOTAL À ENCAISSER', style: TextStyle(color: couleurAccentPalette, fontSize: 10, fontWeight: FontWeight.w900))), Text(montant(total, monnaie), style: TextStyle(color: Colors.white, fontSize: 25, fontWeight: FontWeight.w900))]),
            ]),
          ),
          SizedBox(height: 14),
          SizedBox(height: 56, child: ElevatedButton.icon(
            onPressed: panier.isNotEmpty && !enCours && !estInviteLectureSeule ? enregistrer : null,
            icon: enCours ? SizedBox(width: 18, height: 18, child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white)) : Icon(Icons.check_circle_outline_rounded),
            label: Text(enCours ? 'Enregistrement…' : 'Confirmer la transaction', style: TextStyle(fontSize: 14, fontWeight: FontWeight.w800)),
          )),
        ],
      ]),
      bottomNavigationBar: navigationBoutique(context, 2),
    );
  }

  Widget _titreEtNumero(String numero, String titre) => Padding(
    padding: const EdgeInsets.only(left: 2, bottom: 2, top: 10),
    child: Row(children: [
      Container(width: 25, height: 25, alignment: Alignment.center, decoration: BoxDecoration(color: couleurAccentPalette.withValues(alpha: 0.18), borderRadius: BorderRadius.circular(8)), child: Text(numero, style: TextStyle(color: couleurAccentFoncePalette, fontSize: 11, fontWeight: FontWeight.w900))),
      SizedBox(width: 9),
      Text(titre, style: TextStyle(color: couleurTextePalette, fontSize: 15, fontWeight: FontWeight.w900)),
    ]),
  );
}


Future<void> _partagerFactureVente(
  BuildContext context,
  Map<String, dynamic> vente,
  DateTime date,
) async {
  try {
    final id = (vente['id'] ?? '').toString();
    final numero = id.length > 8 ? id.substring(id.length - 8) : id;
    final devise = (vente['monnaie'] ?? 'USD').toString();
    final lignes = lignesVente(vente);
    final dateTexte = '${date.day.toString().padLeft(2, '0')}/${date.month.toString().padLeft(2, '0')}/${date.year} à ${date.hour.toString().padLeft(2, '0')}:${date.minute.toString().padLeft(2, '0')}';
    final document = pw.Document();
    document.addPage(pw.MultiPage(
      build: (ctx) => [
        pw.Center(child: pw.Text('CEDJVENDO', style: pw.TextStyle(fontSize: 20, fontWeight: pw.FontWeight.bold))),
        pw.SizedBox(height: 4),
        pw.Center(child: pw.Text((vente['boutiqueNom'] ?? 'Boutique').toString().toUpperCase(), style: pw.TextStyle(fontSize: 12, fontWeight: pw.FontWeight.bold))),
        pw.Center(child: pw.Text('FACTURE / PREUVE DE VENTE', style: const pw.TextStyle(fontSize: 10))),
        pw.Divider(),
        pw.Text('Transaction : #$numero'),
        pw.Text('Date : $dateTexte'),
        if ((vente['client'] ?? '').toString().trim().isNotEmpty)
          pw.Text('Client : ${vente['client']}'),
        if ((vente['telephoneClient'] ?? '').toString().trim().isNotEmpty)
          pw.Text('Téléphone : ${vente['telephoneClient']}'),
        pw.Text('Vendeur : ${vente['vendeur'] ?? 'Vendeur'}'),
        if (vente['annulee'] == true)
          pw.Text('STATUT : VENTE ANNULÉE', style: pw.TextStyle(fontWeight: pw.FontWeight.bold)),
        pw.SizedBox(height: 16),
        pw.TableHelper.fromTextArray(
          headers: ['Article', 'Qté', 'Prix unit.', 'Total'],
          data: lignes.map((l) => [
            (l['produit'] ?? '').toString(),
            (l['quantite'] ?? '').toString(),
            montant((l['prixUnitaire'] as num).toDouble(), devise),
            montant((l['montant'] as num).toDouble(), devise),
          ]).toList(),
          headerStyle: pw.TextStyle(fontWeight: pw.FontWeight.bold),
          cellStyle: const pw.TextStyle(fontSize: 9),
          cellAlignment: pw.Alignment.centerLeft,
          headerDecoration: pw.BoxDecoration(color: pdf.PdfColor.fromInt(0xFFEFE7DF)),
        ),
        pw.SizedBox(height: 16),
        pw.Align(
          alignment: pw.Alignment.centerRight,
          child: pw.Text(
            'TOTAL : ${montant((vente['montant'] as num).toDouble(), devise)}',
            style: pw.TextStyle(fontSize: 15, fontWeight: pw.FontWeight.bold),
          ),
        ),
        pw.SizedBox(height: 24),
        pw.Center(child: pw.Text('Merci pour votre confiance !')),
      ],
    ));
    await Printing.sharePdf(
      bytes: await document.save(),
      filename: 'facture_$numero.pdf',
    );
  } catch (e) {
    if (context.mounted) {
      message(context, 'Impossible de préparer la facture PDF. Réessaie.');
    }
  }
}

Future<void> _envoyerFactureWhatsApp(
  BuildContext context,
  Map<String, dynamic> vente,
  DateTime date,
) async {
  final telephoneBrut = (vente['telephoneClient'] ?? '').toString().trim();
  var telephone = telephoneBrut.replaceAll(RegExp(r'[^0-9]'), '');
  if (telephone.startsWith('0')) {
    telephone = '243${telephone.substring(1)}';
  } else if (telephone.length == 9) {
    telephone = '243$telephone';
  }
  if (telephone.length < 10) {
    message(context, 'Ajoute un numéro de téléphone valide avec son indicatif pays pour envoyer la facture.');
    return;
  }
  final id = (vente['id'] ?? '').toString();
  final numero = id.length > 8 ? id.substring(id.length - 8) : id;
  final devise = (vente['monnaie'] ?? 'USD').toString();
  final lignes = lignesVente(vente);
  final details = lignes.map((l) =>
      '• ${l['produit']} : ${l['quantite']} × ${montant((l['prixUnitaire'] as num).toDouble(), devise)} = ${montant((l['montant'] as num).toDouble(), devise)}'
  ).join('\n');
  final dateTexte = '${date.day.toString().padLeft(2, '0')}/${date.month.toString().padLeft(2, '0')}/${date.year}';
  final texte = [
    'Bonjour ${(vente['client'] ?? '').toString().trim()},',
    'Boutique : ${vente['boutiqueNom'] ?? 'Boutique'}',
    'Facture N° #$numero · $dateTexte',
    details,
    'TOTAL : ${montant((vente['montant'] as num).toDouble(), devise)}',
    'Merci pour votre confiance !',
  ].where((v) => v.trim().isNotEmpty).join('\n');
  final uri = Uri.https('wa.me', '/$telephone', {'text': texte});
  try {
    final ouvert = await launchUrl(uri, mode: LaunchMode.externalApplication);
    if (!ouvert && context.mounted) {
      message(context, 'Impossible d’ouvrir WhatsApp. Vérifie que l’application est installée.');
    }
  } catch (_) {
    if (context.mounted) message(context, 'Impossible d’ouvrir WhatsApp sur cet appareil.');
  }
}

Future<void> afficherRecuVente(BuildContext context, Map<String, dynamic> vente) async {
  final date = DateTime.tryParse((vente['date'] ?? '').toString());
  if (date == null) return;
  final id = (vente['id'] ?? '').toString();
  final numero = id.length > 8 ? id.substring(id.length - 8) : id;
  final devise = (vente['monnaie'] ?? 'USD').toString();
  final total = (vente['montant'] as num).toDouble();
  final lignes = lignesVente(vente);
  final qte = (vente['quantite'] as num).toInt();
  final dateTexte = '${date.day.toString().padLeft(2, '0')}/${date.month.toString().padLeft(2, '0')}/${date.year} à ${date.hour.toString().padLeft(2, '0')}:${date.minute.toString().padLeft(2, '0')}';
  await showDialog<void>(
    context: context,
    builder: (ctx) => AlertDialog(
      backgroundColor: const Color(0xFFFDFDFC),
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(22)),
      title: Row(children: [Icon(Icons.receipt_long_rounded, color: couleurAccentPalette), SizedBox(width: 10), Text('Reçu de vente')]),
      content: Container(
        width: double.maxFinite,
        padding: const EdgeInsets.all(15),
        decoration: BoxDecoration(color: couleurFondPalette, borderRadius: BorderRadius.circular(15)),
        child: SingleChildScrollView(
          child: Column(mainAxisSize: MainAxisSize.min, children: [
          Text('CEDJVENDO', style: TextStyle(color: couleurTextePalette, fontSize: 12, fontWeight: FontWeight.w900, letterSpacing: 1.1)),
          Text((vente['boutiqueNom'] ?? 'Boutique').toString().toUpperCase(), style: TextStyle(color: couleurTexteSecondairePalette, fontSize: 10, fontWeight: FontWeight.w800)),
          Text('PREUVE DE VENTE', style: TextStyle(color: couleurTexteSecondairePalette, fontSize: 8, fontWeight: FontWeight.w700)),
          Padding(padding: EdgeInsets.symmetric(vertical: 10), child: Divider()),
          _ligneRecuArchive('N° transaction', '#$numero'),
          _ligneRecuArchive('Date', dateTexte),
          for (final ligne in lignes) ...[
            _ligneRecuArchive(ligne['produit'].toString(), '${ligne['quantite']} × ${montant((ligne['prixUnitaire'] as num).toDouble(), devise)}'),
            _ligneRecuArchive('Sous-total', montant((ligne['montant'] as num).toDouble(), devise)),
          ],
          _ligneRecuArchive('Quantité totale', qte.toString()),
          if ((vente['client'] ?? '').toString().isNotEmpty) _ligneRecuArchive('Client', vente['client'].toString()),
          if ((vente['telephoneClient'] ?? '').toString().isNotEmpty) _ligneRecuArchive('Téléphone', vente['telephoneClient'].toString()),
          _ligneRecuArchive('Vendeur', (vente['vendeur'] ?? 'Vendeur').toString()),
          Padding(padding: EdgeInsets.symmetric(vertical: 9), child: Divider()),
          Row(children: [Expanded(child: Text('TOTAL', style: TextStyle(fontWeight: FontWeight.w900))), Text(montant(total, devise), style: TextStyle(color: couleurAccentPalette, fontSize: 19, fontWeight: FontWeight.w900))]),
          if (vente['annulee'] == true) Padding(padding: EdgeInsets.only(top: 8), child: Text('VENTE ANNULÉE', style: TextStyle(color: kRouge, fontWeight: FontWeight.w900))),
          SizedBox(height: 8),
          Text('Merci pour votre confiance !', style: TextStyle(color: Color(0xFF3D806B), fontSize: 11, fontWeight: FontWeight.w700)),
          ]),
        ),
      ),
      actions: [
        Column(mainAxisSize: MainAxisSize.min, children: [
          SizedBox(width: double.infinity, child: ElevatedButton.icon(
            onPressed: () => _envoyerFactureWhatsApp(context, vente, date),
            icon: Icon(Icons.chat_rounded),
            label: Text('Envoyer sur WhatsApp'),
          )),
          SizedBox(height: 8),
          SizedBox(width: double.infinity, child: OutlinedButton.icon(
            onPressed: () => _partagerFactureVente(context, vente, date),
            icon: Icon(Icons.picture_as_pdf_rounded),
            label: Text('Partager le PDF'),
          )),
          SizedBox(height: 8),
          SizedBox(width: double.infinity, child: ElevatedButton(onPressed: () => Navigator.pop(ctx), child: Text('Fermer'))),
        ]),
      ],
    ),
  );
}

Widget _ligneRecuArchive(String libelle, String valeur) => Padding(
  padding: const EdgeInsets.symmetric(vertical: 4),
  child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
    Expanded(child: Text(libelle, style: TextStyle(color: couleurTexteSecondairePalette, fontSize: 10))),
    SizedBox(width: 8),
    Flexible(child: Text(valeur, textAlign: TextAlign.end, style: TextStyle(color: couleurTextePalette, fontSize: 10, fontWeight: FontWeight.w700))),
  ]),
);

// ===================== STOCK =====================
class StockScreen extends StatefulWidget {
  const StockScreen({super.key});

  @override
  State<StockScreen> createState() => _StockScreenState();
}

class _StockScreenState extends State<StockScreen> with CloudDataRefresh<StockScreen> {
  bool alertesSeulement = false;

  Future<void> transferer(Map<String, dynamic> p) async {
    if (!verifierDroitEcriture(context)) return;
    if (stockage.boutiquesLocales.length < 2) {
      message(context, 'Crée d’abord une deuxième boutique pour transférer du stock.');
      return;
    }
    String? destinationId;
    final qCtrl = TextEditingController(text: '1');
    final resultat = await showDialog<Map<String, dynamic>>(
      context: context,
      builder: (ctx) => StatefulBuilder(builder: (ctx, actualiser) => AlertDialog(
        title: Text('Transférer · ${p['nom']}'),
        content: Column(mainAxisSize: MainAxisSize.min, children: [
          Text('Disponible : ${p['stock']} unité(s) dans ${stockage.nomBoutiqueLocaleActive}.'),
          const SizedBox(height: 12),
          DropdownButtonFormField<String>(
            value: destinationId,
            isExpanded: true,
            decoration: const InputDecoration(labelText: 'Boutique de destination'),
            items: stockage.boutiquesLocales.where((b) => b['id']?.toString() != stockage.boutiqueLocaleActiveId)
              .map((b) => DropdownMenuItem<String>(value: b['id'].toString(), child: Text(b['nom'].toString(), overflow: TextOverflow.ellipsis))).toList(),
            onChanged: (v) => actualiser(() => destinationId = v),
          ),
          const SizedBox(height: 12),
          TextField(controller: qCtrl, keyboardType: TextInputType.number,
            decoration: const InputDecoration(labelText: 'Quantité à transférer')),
        ]),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('Annuler')),
          ElevatedButton(onPressed: () {
            if (destinationId == null) return;
            Navigator.pop(ctx, {'destinationId': destinationId, 'quantite': entierSaisi(qCtrl.text)});
          }, child: const Text('Transférer')),
        ],
      )),
    );
    qCtrl.dispose();
    if (resultat == null) return;
    try {
      await stockage.transfererStock(
        produitId: p['id'].toString(),
        destinationId: resultat['destinationId'].toString(),
        quantite: resultat['quantite'] as int,
      );
      if (mounted) setState(() {});
      if (mounted) message(context, 'Transfert enregistré. Les stocks des deux boutiques ont été actualisés.');
    } catch (e) {
      if (mounted) message(context, e.toString().replaceFirst('ArgumentError: ', ''));
    }
  }

  Future<void> modifierStock(Map<String, dynamic> p) async {
    if (!verifierDroitEcriture(context)) return;
    final c = TextEditingController(text: '${p['stock']}');
    final nouveau = await showDialog<int>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text('Stock · ${p['nom']} · ${detailsVariante(p)}'),
        content: TextField(controller: c, autofocus: true, keyboardType: TextInputType.number,
          decoration: InputDecoration(labelText: 'Nouvelle quantité', prefixIcon: Icon(Icons.inventory_2_outlined))),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx), child: Text('Annuler')),
          ElevatedButton(onPressed: () => Navigator.pop(ctx, entierSaisi(c.text)), child: Text('Enregistrer')),
        ],
      ),
    );
    c.dispose();
    if (nouveau == null) return;
    if (nouveau < 0) {
      if (mounted) message(context, 'Le stock ne peut pas être négatif.');
      return;
    }
    final ancien = (p['stock'] as num).toInt();
    p['stock'] = nouveau;
    try {
      await stockage.sauver();
    } catch (_) {
      p['stock'] = ancien;
      if (mounted) message(context, 'Modification impossible : le stock n’a pas pu être sauvegardé.');
      return;
    }
    if (mounted) setState(() {});
  }

  @override
  Widget build(BuildContext context) {
    final tous = stockage.produits;
    final alertes = tous.where((p) => (p['stock'] as num).toInt() <= (p['seuil'] as num).toInt()).toList();
    final liste = alertesSeulement ? alertes : tous;
    final totalUnites = tous.fold<int>(0, (s, p) => s + (p['stock'] as num).toInt());
    return Scaffold(
      backgroundColor: couleurFondPalette,
      appBar: AppBar(title: Text('Stock · ${stockage.nomBoutiqueLocaleActive}')),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(18, 18, 18, 28),
        children: [
          Container(
            padding: const EdgeInsets.all(20),
            decoration: BoxDecoration(
              gradient: LinearGradient(colors: [couleurAccentPalette, couleurAccentFoncePalette],
                begin: Alignment.topLeft, end: Alignment.bottomRight),
              borderRadius: BorderRadius.circular(22),
            ),
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text('ÉTAT DE L’INVENTAIRE', style: TextStyle(color: Colors.white70, fontSize: 10, fontWeight: FontWeight.w800, letterSpacing: 1.2)),
              SizedBox(height: 14),
              Row(children: [
                Expanded(child: _statStock('Unités disponibles', totalUnites.toString(), Icons.inventory_2_rounded)),
                Container(width: 1, height: 48, color: Colors.white24),
                SizedBox(width: 16),
                Expanded(child: _statStock('Alertes à traiter', alertes.length.toString(), Icons.warning_amber_rounded,
                  accent: alertes.isEmpty ? const Color(0xFF71D5A4) : const Color(0xFFFFC078))),
              ]),
            ]),
          ),
          SizedBox(height: 17),
          Row(children: [
            Expanded(child: Text('Articles en stock', style: TextStyle(color: couleurTextePalette, fontSize: 18, fontWeight: FontWeight.w900))),
            FilterChip(
              selected: alertesSeulement,
              onSelected: (v) => setState(() => alertesSeulement = v),
              label: Text('Alertes seulement'),
              avatar: Icon(Icons.filter_alt_outlined, size: 16),
              selectedColor: couleurAccentDoucePalette,
              side: BorderSide.none,
            ),
          ]),
          SizedBox(height: 8),
          if (tous.isEmpty)
            carte(child: Padding(padding: EdgeInsets.all(18),
              child: Text('Aucun article enregistré. Ajoutez des articles au catalogue pour suivre le stock.', textAlign: TextAlign.center,
                style: TextStyle(color: couleurTexteSecondairePalette))))
          else if (liste.isEmpty)
            carte(child: Padding(padding: EdgeInsets.all(14),
              child: Row(children: [Icon(Icons.check_circle_outline, color: Color(0xFF3D806B)), SizedBox(width: 10),
                Expanded(child: Text('Aucune alerte : tous les articles ont un stock supérieur au seuil.', style: TextStyle(color: Color(0xFF3D806B), fontWeight: FontWeight.w600)))])))
          else
            for (final p in liste)
              _ligneStock(p),
          _historiqueTransferts(),
        ],
      ),
      bottomNavigationBar: navigationBoutique(context, 3),
    );
  }

  Widget _statStock(String titre, String valeur, IconData icone, {Color? accent}) {
    return Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
      Icon(icone, color: accent ?? couleurAccentPalette, size: 20),
      SizedBox(height: 7),
      Text(valeur, style: TextStyle(color: Colors.white, fontSize: 25, fontWeight: FontWeight.w900)),
      Text(titre, style: TextStyle(color: Colors.white70, fontSize: 10, fontWeight: FontWeight.w600)),
    ]);
  }

  Widget _historiqueTransferts() {
    final transferts = (stockage.data['transferts'] is List
      ? (stockage.data['transferts'] as List).whereType<Map>().map((e) => Map<String, dynamic>.from(e)).toList()
      : <Map<String, dynamic>>[]).reversed.take(20).toList();
    return Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
      const SizedBox(height: 18),
      Text('Mouvements entre boutiques', style: TextStyle(color: couleurTextePalette, fontSize: 17, fontWeight: FontWeight.w900)),
      const SizedBox(height: 8),
      if (transferts.isEmpty)
        carte(child: const Text('Aucun transfert enregistré pour cette boutique.', textAlign: TextAlign.center))
      else
        for (final t in transferts)
          carte(child: Row(children: [
            Icon(t['sens'] == 'entrée' ? Icons.call_received_rounded : Icons.call_made_rounded,
              color: t['sens'] == 'entrée' ? const Color(0xFF3D806B) : couleurAccentFoncePalette),
            const SizedBox(width: 10),
            Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text('${t['produit'] ?? 'Article'} · ${t['quantite'] ?? 0} unité(s)',
                style: TextStyle(color: couleurTextePalette, fontWeight: FontWeight.w800, fontSize: 12)),
              Text(t['sens'] == 'entrée'
                ? 'Reçu de ${t['boutiqueSourceNom'] ?? 'une boutique'}'
                : 'Envoyé à ${t['boutiqueDestinationNom'] ?? 'une boutique'}',
                style: TextStyle(color: couleurTexteSecondairePalette, fontSize: 10)),
              if ((t['marque'] ?? '').toString().isNotEmpty || (t['modele'] ?? '').toString().isNotEmpty)
                Text('${t['marque'] ?? ''} ${t['modele'] ?? ''}'.trim(),
                  style: TextStyle(color: couleurTexteSecondairePalette, fontSize: 10)),
            ])),
            const SizedBox(width: 6),
            Text(() {
              final d = DateTime.tryParse((t['date'] ?? '').toString());
              return d == null ? '—' : '${d.day.toString().padLeft(2, '0')}/${d.month.toString().padLeft(2, '0')}/${d.year}';
            }(), style: TextStyle(color: couleurTexteSecondairePalette, fontSize: 10)),
          ])),
    ]);
  }

  Widget _ligneStock(Map<String, dynamic> p) {
    final stock = (p['stock'] as num).toInt();
    final seuil = (p['seuil'] as num).toInt();
    final alerte = stock <= seuil;
    final couleur = alerte ? const Color(0xFFC65353) : const Color(0xFF3D806B);
    final ratio = seuil <= 0 ? (stock > 0 ? 1.0 : 0.0) : (stock / (seuil * 2)).clamp(0.0, 1.0).toDouble();
    return carte(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
      Row(children: [
        Container(width: 44, height: 44, decoration: BoxDecoration(color: couleur.withValues(alpha: 0.10), borderRadius: BorderRadius.circular(14)),
          child: Icon(iconeType(p['type']), color: couleur, size: 22)),
        SizedBox(width: 12),
        Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Text((p['nom'] ?? '').toString(), maxLines: 1, overflow: TextOverflow.ellipsis,
            style: TextStyle(color: couleurTextePalette, fontWeight: FontWeight.w900, fontSize: 14)),
          Text('${detailsVariante(p)} · Réf. ${p['reference'] ?? '—'} · Seuil : $seuil', style: TextStyle(color: couleurTexteSecondairePalette, fontSize: 11)),
        ])),
        Text('$stock', style: TextStyle(color: couleur, fontSize: 24, fontWeight: FontWeight.w900)),
        SizedBox(width: 7),
        IconButton(onPressed: estInviteLectureSeule ? null : () => modifierStock(p), tooltip: 'Ajuster la quantité',
          icon: Icon(Icons.edit_outlined, color: couleurTexteSecondairePalette)),
        IconButton(onPressed: estInviteLectureSeule ? null : () => transferer(p), tooltip: 'Transférer vers une autre boutique',
          icon: Icon(Icons.swap_horiz_rounded, color: couleurAccentPalette)),
      ]),
      SizedBox(height: 12),
      ClipRRect(borderRadius: BorderRadius.circular(8), child: LinearProgressIndicator(
        value: ratio, minHeight: 7, backgroundColor: couleurBordurePalette, color: couleur)),
      SizedBox(height: 7),
      Row(children: [
        Icon(alerte ? Icons.warning_amber_rounded : Icons.check_circle_outline, size: 14, color: couleur),
        SizedBox(width: 5),
        Text(alerte ? 'Réapprovisionnement conseillé' : 'Niveau de stock correct',
          style: TextStyle(color: couleur, fontSize: 10, fontWeight: FontWeight.w700)),
        const Spacer(),
        Text((p['modele'] ?? p['taille'] ?? '').toString(), style: TextStyle(color: Color(0xFF8A969D), fontSize: 10)),
      ]),
    ]));
  }
}

// ===================== RAPPORT (propriétaire, code PIN) =====================

class GestionBoutiquesLocalesPanel extends StatefulWidget {
  const GestionBoutiquesLocalesPanel({super.key});

  @override
  State<GestionBoutiquesLocalesPanel> createState() => _GestionBoutiquesLocalesPanelState();
}

class _GestionBoutiquesLocalesPanelState extends State<GestionBoutiquesLocalesPanel> {
  bool _chargement = false;

  Future<void> _ajouterBoutique() async {
    final controleur = TextEditingController();
    final nom = await showDialog<String>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Ajouter une boutique'),
        content: TextField(
          controller: controleur,
          autofocus: true,
          textCapitalization: TextCapitalization.words,
          decoration: const InputDecoration(labelText: 'Nom de la boutique', hintText: 'Ex. Cedj Téléphones'),
          onSubmitted: (v) => Navigator.pop(ctx, v.trim()),
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('Annuler')),
          ElevatedButton(onPressed: () => Navigator.pop(ctx, controleur.text.trim()), child: const Text('Créer')),
        ],
      ),
    );
    controleur.dispose();
    if (nom == null || nom.trim().isEmpty || !mounted) return;
    setState(() => _chargement = true);
    try {
      await stockage.creerBoutiqueLocale(nom);
      if (mounted) {
        setState(() {});
        message(context, 'Boutique créée. Son stock et son historique sont indépendants.');
      }
    } catch (e) {
      if (mounted) message(context, e.toString().replaceFirst('ArgumentError: ', ''));
    } finally {
      if (mounted) setState(() => _chargement = false);
    }
  }

  Future<void> _changerBoutique(String? id) async {
    if (id == null || id == stockage.boutiqueLocaleActiveId || _chargement) return;
    setState(() => _chargement = true);
    try {
      await stockage.activerBoutiqueLocale(id);
      if (mounted) setState(() {});
    } catch (e) {
      if (mounted) message(context, 'Changement impossible : $e');
    } finally {
      if (mounted) setState(() => _chargement = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final boutiques = stockage.boutiquesLocales;
    final active = stockage.boutiqueLocaleActiveId;
    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(17),
        border: Border.all(color: couleurBordurePalette),
      ),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Row(children: [
          Container(
            width: 38, height: 38,
            decoration: BoxDecoration(color: couleurAccentDoucePalette, borderRadius: BorderRadius.circular(12)),
            child: Icon(Icons.store_mall_directory_outlined, color: couleurAccentFoncePalette),
          ),
          const SizedBox(width: 10),
          Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text('Mes boutiques', style: TextStyle(color: couleurTextePalette, fontSize: 14, fontWeight: FontWeight.w900)),
            Text('${boutiques.length} espace(s) indépendant(s)', style: TextStyle(color: couleurTexteSecondairePalette, fontSize: 10)),
          ])),
          IconButton(
            tooltip: 'Ajouter une boutique',
            onPressed: _chargement ? null : _ajouterBoutique,
            icon: Icon(Icons.add_circle_rounded, color: couleurAccentPalette, size: 27),
          ),
        ]),
        const SizedBox(height: 8),
        DropdownButtonFormField<String>(
          value: boutiques.any((b) => b['id']?.toString() == active) ? active : null,
          isExpanded: true,
          decoration: const InputDecoration(labelText: 'Boutique active', prefixIcon: Icon(Icons.store_outlined)),
          items: boutiques.map((b) => DropdownMenuItem<String>(
            value: b['id'].toString(),
            child: Text((b['nom'] ?? 'Boutique').toString(), overflow: TextOverflow.ellipsis),
          )).toList(),
          onChanged: _chargement ? null : _changerBoutique,
        ),
        const SizedBox(height: 7),
        Text(
          'Chaque boutique possède ses propres articles, ventes, dépenses et taux de change. Les données ne sont pas copiées lors de la création.',
          style: TextStyle(color: couleurTexteSecondairePalette, fontSize: 10, height: 1.35),
        ),
        if (_chargement) const Padding(
          padding: EdgeInsets.only(top: 9),
          child: LinearProgressIndicator(minHeight: 2),
        ),
      ]),
    );
  }
}

class SynchronisationCloudPanel extends StatefulWidget {
  const SynchronisationCloudPanel({super.key});

  @override
  State<SynchronisationCloudPanel> createState() => _SynchronisationCloudPanelState();
}

class _SynchronisationCloudPanelState extends State<SynchronisationCloudPanel> {
  final emailCtrl = TextEditingController();
  final motDePasseCtrl = TextEditingController();
  final boutiqueCtrl = TextEditingController(text: 'CedjVendo');
  final invitationEmailCtrl = TextEditingController();
  String roleInvitation = 'editor';
  List<Map<String, dynamic>> boutiques = [];
  String? boutiqueId;
  bool chargement = false;
  String statut = 'Connecte-toi pour associer cette boutique à tes appareils.';

  bool get estProprietaireBoutique {
    for (final boutique in boutiques) {
      if (boutique['boutique_id']?.toString() == boutiqueId) {
        return boutique['role']?.toString() == 'owner';
      }
    }
    return false;
  }

  bool get peutInviterMembres {
    for (final boutique in boutiques) {
      if (boutique['boutique_id']?.toString() == boutiqueId) {
        final role = boutique['role']?.toString();
        return role == 'owner' || role == 'admin';
      }
    }
    return false;
  }

  @override
  void initState() {
    super.initState();
    if (supabaseInitialisee && CloudSyncService.instance.isSignedIn) {
      _chargerBoutiques();
    }
  }

  Future<void> _executer(Future<void> Function() action) async {
    if (chargement) return;
    setState(() => chargement = true);
    try {
      await action();
    } catch (e) {
      if (mounted) setState(() => statut = 'Opération impossible : ${e.toString()}');
    } finally {
      if (mounted) setState(() => chargement = false);
    }
  }

  Future<void> _inscrire() => _executer(() async {
    await CloudSyncService.instance.inscrire(emailCtrl.text, motDePasseCtrl.text);
    if (!mounted) return;
    if (sessionCloudDisponible()) {
      await _chargerBoutiques();
      setState(() => statut = 'Compte créé et connecté.');
    } else {
      setState(() => statut = 'Vérifie ta boîte mail pour confirmer ton adresse, puis connecte-toi.');
    }
  });

  Future<void> _connecter() => _executer(() async {
    await CloudSyncService.instance.connecter(emailCtrl.text, motDePasseCtrl.text);
    await _chargerBoutiques();
    if (mounted) setState(() => statut = 'Connexion réussie.');
  });

  Future<void> _deconnecter() => _executer(() async {
    await CloudSyncService.instance.deconnecter();
    if (mounted) setState(() {
      boutiques = [];
      boutiqueId = null;
      statut = 'Déconnecté. Les données locales restent sur ce téléphone.';
    });
  });

  Future<void> _chargerBoutiques() async {
    final resultat = await CloudSyncService.instance.mesBoutiques();
    if (!mounted) return;
    final boutiqueLocale = stockage.data['_cloudBoutiqueId']?.toString();
    setState(() {
      boutiques = resultat;
      final selectionConservee = resultat.any(
        (b) => b['boutique_id']?.toString() == boutiqueId,
      );
      final selectionLocaleExiste = resultat.any(
        (b) => b['boutique_id']?.toString() == boutiqueLocale,
      );
      if (resultat.isEmpty) {
        boutiqueId = null;
      } else if (!selectionConservee) {
        boutiqueId = selectionLocaleExiste
            ? boutiqueLocale
            : resultat.first['boutique_id']?.toString();
      }
    });
    final selection = boutiques.firstWhere(
      (b) => b['boutique_id']?.toString() == boutiqueId,
      orElse: () => <String, dynamic>{},
    );
    final nouvelleBoutiqueId = selection['boutique_id']?.toString();
    final ancienneBoutiqueId = stockage.data['_cloudBoutiqueId']?.toString();
    if (nouvelleBoutiqueId != ancienneBoutiqueId) {
      await CloudAutoSync.reinitialiserPourChangementBoutique();
      stockage.data.remove('_cloudVersion');
    }
    if (selection.isNotEmpty) {
      // Ne jamais associer les données locales à une autre boutique avant
      // une importation explicite : cela évite d'écraser son stock par erreur.
      stockage.data['_cloudRole'] = selection['role'];
      if (stockage.data['_cloudBoutiqueId']?.toString() != nouvelleBoutiqueId) {
        stockage.data.remove('_cloudBoutiqueId');
        stockage.data.remove('_cloudVersion');
      }
    } else {
      stockage.data.remove('_cloudRole');
      stockage.data.remove('_cloudBoutiqueId');
      stockage.data.remove('_cloudVersion');
    }
    await stockage.sauver(synchroniserCloud: false);
    activerEcouteCloudGlobal?.call();
  }

  Future<void> _creerBoutique() => _executer(() async {
    final premiereBoutique = boutiques.isEmpty;
    final id = await CloudSyncService.instance.creerBoutique(boutiqueCtrl.text);
    final distant = await CloudSyncService.instance.lireInstantane(id);

    // Seule la toute première boutique peut récupérer les données historiques
    // du téléphone. Les suivantes restent vides et totalement indépendantes.
    if (premiereBoutique) {
      final ecriture = await CloudSyncService.instance.enregistrerInstantane(
        boutiqueId: id,
        donnees: Map<String, dynamic>.from(stockage.data),
        versionAttendue: distant.version,
      );
      if (!ecriture.saved) {
        throw StateError('Conflit inattendu lors de la création de la boutique.');
      }
      stockage.data['_cloudBoutiqueId'] = id;
      stockage.data['_cloudVersion'] = ecriture.version;
      await stockage.sauver(synchroniserCloud: false);
    }

    await _chargerBoutiques();
    if (mounted) setState(() {
      boutiqueId = id;
      statut = premiereBoutique
          ? 'Boutique créée. Les données historiques de ce téléphone ont été copiées dans le cloud.'
          : 'Nouvelle boutique créée avec un stock vide. Ses données sont indépendantes des autres boutiques ; importe-la avant de l’utiliser sur cet appareil.';
    });
  });

  Future<void> _inviterMembre() => _executer(() async {
    final id = boutiqueId;
    final email = invitationEmailCtrl.text.trim();
    if (id == null) throw StateError('Sélectionne d’abord la boutique à partager.');
    if (!RegExp(r'^[^@\s]+@[^@\s]+\.[^@\s]+$').hasMatch(email)) {
      throw ArgumentError('Saisis une adresse e-mail valide.');
    }
    await CloudSyncService.instance.inviterMembre(boutiqueId: id, email: email, role: roleInvitation);
    invitationEmailCtrl.clear();
    if (mounted) setState(() => statut = 'Membre ajouté avec succès : $email. Aucun e-mail n’a été envoyé. Le membre peut maintenant se connecter sur son téléphone.');
    await _chargerBoutiques();
  });

  Future<void> _administrerMembres() async {
    final id = boutiqueId;
    if (id == null || !estProprietaireBoutique) return;
    var membres = await CloudSyncService.instance.listerMembresBoutique(id);
    if (!mounted) return;
    await showDialog<void>(
      context: context,
      builder: (dialogContext) => StatefulBuilder(
        builder: (contextDialog, rafraichir) => AlertDialog(
          title: const Text('Administration des membres'),
          content: SizedBox(
            width: double.maxFinite,
            child: membres.isEmpty
                ? const Text('Aucun membre trouvé.')
                : ListView.separated(
                    shrinkWrap: true,
                    itemCount: membres.length,
                    separatorBuilder: (_, __) => const Divider(height: 12),
                    itemBuilder: (contextItem, index) {
                      final membre = membres[index];
                      final role = membre['role']?.toString() ?? 'viewer';
                      final protege = role == 'owner' || role == 'admin';
                      final email = membre['email']?.toString().isNotEmpty == true
                          ? membre['email'].toString()
                          : 'Compte ' + membre['user_id'].toString();
                      return Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(email, style: const TextStyle(fontWeight: FontWeight.w700)),
                          if (protege)
                            Padding(
                              padding: const EdgeInsets.only(top: 5),
                              child: Text(role == 'owner' ? 'Propriétaire' : 'Administrateur',
                                  style: TextStyle(color: couleurTexteSecondairePalette, fontSize: 12)),
                            )
                          else
                            Row(
                              children: [
                                Expanded(
                                  child: DropdownButton<String>(
                                    isExpanded: true,
                                    value: role == 'editor' ? 'editor' : 'viewer',
                                    items: const [
                                      DropdownMenuItem(value: 'editor', child: Text('Éditeur')),
                                      DropdownMenuItem(value: 'viewer', child: Text('Lecteur')),
                                    ],
                                    onChanged: chargement ? null : (nouveauRole) async {
                                      if (nouveauRole == null || nouveauRole == role) return;
                                      try {
                                        await CloudSyncService.instance.modifierRoleMembre(
                                          boutiqueId: id,
                                          utilisateurId: membre['user_id'].toString(),
                                          role: nouveauRole,
                                        );
                                        final actualises = await CloudSyncService.instance.listerMembresBoutique(id);
                                        rafraichir(() => membres = actualises);
                                        if (mounted) setState(() => statut = 'Autorisation de ' + email + ' modifiée.');
                                      } catch (e) {
                                        if (mounted) setState(() => statut = 'Modification impossible : ' + e.toString());
                                      }
                                    },
                                  ),
                                ),
                                IconButton(
                                  tooltip: 'Retirer ce membre',
                                  icon: const Icon(Icons.person_remove_alt_1, color: Colors.red),
                                  onPressed: chargement ? null : () async {
                                    final confirmer = await showDialog<bool>(
                                      context: contextDialog,
                                      builder: (ctx) => AlertDialog(
                                        title: const Text('Retirer ce membre ?'),
                                        content: Text(email + ' ne pourra plus accéder à cette boutique. Son compte restera intact.'),
                                        actions: [
                                          TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('Annuler')),
                                          TextButton(onPressed: () => Navigator.pop(ctx, true), child: const Text('Retirer')),
                                        ],
                                      ),
                                    );
                                    if (confirmer != true) return;
                                    try {
                                      await CloudSyncService.instance.retirerMembre(
                                        boutiqueId: id,
                                        utilisateurId: membre['user_id'].toString(),
                                      );
                                      final actualises = await CloudSyncService.instance.listerMembresBoutique(id);
                                      rafraichir(() => membres = actualises);
                                      if (mounted) setState(() => statut = email + ' a été retiré de la boutique.');
                                    } catch (e) {
                                      if (mounted) setState(() => statut = 'Suppression impossible : ' + e.toString());
                                    }
                                  },
                                ),
                              ],
                            ),
                        ],
                      );
                    },
                  ),
          ),
          actions: [
            TextButton(onPressed: () => Navigator.pop(dialogContext), child: const Text('Fermer')),
          ],
        ),
      ),
    );
  }

  Future<void> _envoyer() => _executer(() async {
    if (!verifierDroitEcriture(context)) return;
    final id = boutiqueId;
    final version = stockage.data['_cloudVersion'];
    if (id == null || version is! num) {
      throw StateError('Sélectionne une boutique et récupère d’abord sa version cloud.');
    }
    if (stockage.data['_cloudBoutiqueId'] != id) {
      throw StateError('Cette boutique n’est pas encore associée aux données locales. Utilise d’abord Importer.');
    }
    final resultat = await CloudSyncService.instance.enregistrerInstantane(
      boutiqueId: id,
      donnees: Map<String, dynamic>.from(stockage.data),
      versionAttendue: version.toInt(),
    );
    if (!resultat.saved) {
      setState(() => statut = 'Conflit détecté : une autre personne a modifié la boutique. Aucune donnée n’a été écrasée. Importe la version distante après vérification.');
      return;
    }
    stockage.data['_cloudVersion'] = resultat.version;
    await stockage.sauver(synchroniserCloud: false);
    if (mounted) setState(() => statut = 'Synchronisation envoyée. Version cloud ${resultat.version}.');
  });

  Future<void> _importer() => _executer(() async {
    // Importer est une lecture du cloud : un invité doit pouvoir charger
    // les données sur un nouvel appareil sans pouvoir les modifier ensuite.
    final id = boutiqueId;
    if (id == null) throw StateError('Choisis une boutique.');
    final confirmer = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text('Importer les données cloud ?'),
        content: Text('Cette opération remplace toutes les données locales par la version cloud. Les ventes ou modifications locales non synchronisées peuvent être perdues. Exporte une sauvegarde locale avant de continuer si tu veux les conserver. Une copie automatique sera également tentée.'),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx, false), child: Text('Annuler')),
          ElevatedButton(onPressed: () => Navigator.pop(ctx, true), child: Text('Importer')),
        ],
      ),
    );
    if (confirmer != true || !mounted) return;
    if (!CloudAutoSync.commencerImportationManuelle()) {
      throw StateError('Une synchronisation est déjà en cours. Attends quelques secondes puis réessaie.');
    }
    try {
      final distant = await CloudSyncService.instance.lireInstantane(id);
      if (stockage.data['_cloudBoutiqueId']?.toString() != id || boutiqueId != id) {
        throw StateError('La boutique sélectionnée a changé. Aucune donnée locale n’a été remplacée.');
      }
      if (distant.remoteData == null || !sauvegardeValide(distant.remoteData)) {
        throw StateError('Les données distantes ne passent pas la validation. Les données locales sont intactes.');
      }
      final avant = jsonDecode(jsonEncode(stockage.data)) as Map<String, dynamic>;
      final donneesImportees = Map<String, dynamic>.from(distant.remoteData!);
      // Le PIN appartient à chaque téléphone : l'import cloud ne doit jamais
      // remplacer ni réinitialiser un verrouillage local déjà configuré.
      final pinLocalConfigure = stockage.data['pinHash'] is String &&
          stockage.data['pinSalt'] is String;
      if (pinLocalConfigure) {
        for (final cle in ['pinHash', 'pinSalt', 'pinInitial']) {
          if (stockage.data.containsKey(cle)) {
            donneesImportees[cle] = stockage.data[cle];
          }
        }
      }
      final membreSelectionne = boutiques.firstWhere(
        (b) => b['boutique_id']?.toString() == id,
        orElse: () => <String, dynamic>{},
      );
      stockage._etiqueterDonneesBoutique(donneesImportees, stockage.boutiqueLocaleActiveId!);
      stockage.data = donneesImportees
        ..['_cloudBoutiqueId'] = id
        ..['_cloudVersion'] = distant.version
        ..['_cloudRole'] = membreSelectionne['role'] ?? stockage.data['_cloudRole'] ?? 'viewer';
      try {
        if (pinLocalConfigure) {
          await stockage.sauver(synchroniserCloud: false);
        } else {
          // Sur un nouvel appareil, créer un PIN initial connu et obliger
          // l'utilisateur à le remplacer avant d'ouvrir les rapports.
          await stockage.definirPin('1234', initial: true);
        }
      } catch (_) {
        stockage.data = avant;
        rethrow;
      }
      await CloudAutoSync.confirmerImportation();
      if (mounted) {
        setState(() => statut = pinLocalConfigure
            ? 'Importation terminée. Version cloud ${distant.version}. Ton code PIN local est conservé.'
            : 'Importation terminée. Version cloud ${distant.version}. Code initial : 1234. Change-le avant d’ouvrir les rapports.');
      }
    } finally {
      CloudAutoSync.terminerImportationManuelle();
    }
  });

  @override
  void dispose() {
    emailCtrl.dispose();
    motDePasseCtrl.dispose();
    boutiqueCtrl.dispose();
    invitationEmailCtrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    if (!supabaseInitialisee) {
      return carte(child: Text('Service cloud momentanément indisponible. La gestion locale continue de fonctionner.'));
    }
    final connecte = sessionCloudDisponible();
    return carte(child: Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(children: [
          Icon(Icons.cloud_sync_rounded, color: couleurAccentFoncePalette, size: 25),
          SizedBox(width: 10),
          Expanded(child: Text('Synchronisation entre appareils', style: TextStyle(color: couleurTextePalette, fontWeight: FontWeight.w900, fontSize: 14))),
          if (connecte) pastille('Connecté', kVert),
        ]),
        SizedBox(height: 7),
        Text(statut, style: TextStyle(color: couleurTexteSecondairePalette, fontSize: 11)),
        SizedBox(height: 12),
        if (!connecte) ...[
          TextField(controller: emailCtrl, keyboardType: TextInputType.emailAddress, decoration: InputDecoration(labelText: 'Adresse e-mail')),
          SizedBox(height: 8),
          TextField(controller: motDePasseCtrl, obscureText: true, decoration: InputDecoration(labelText: 'Mot de passe')),
          SizedBox(height: 10),
          Row(children: [
            Expanded(child: OutlinedButton(onPressed: chargement ? null : _inscrire, child: Text('Créer un compte'))),
            SizedBox(width: 8),
            Expanded(child: ElevatedButton(onPressed: chargement ? null : _connecter, child: Text('Se connecter'))),
          ]),
        ] else ...[
          if (boutiques.isNotEmpty) ...[
            DropdownButtonFormField<String>(
              initialValue: boutiqueId,
              decoration: InputDecoration(labelText: 'Boutique partagée'),
              items: boutiques.map((b) {
                final relation = b['boutiques'];
                final nom = relation is Map ? (relation['name'] ?? 'Boutique').toString() : 'Boutique';
                return DropdownMenuItem(value: b['boutique_id'].toString(), child: Text('$nom · ${b['role']}'));
              }).toList(),
              onChanged: chargement ? null : (v) async {
                if (v == null || v == boutiqueId) return;
                final selection = boutiques.firstWhere(
                  (b) => b['boutique_id']?.toString() == v,
                );
                await CloudAutoSync.reinitialiserPourChangementBoutique();
                stockage.data
                  ..remove('_cloudVersion')
                  ..['_cloudBoutiqueId'] = v
                  ..['_cloudRole'] = selection['role'];
                setState(() {
                  boutiqueId = v;
                  statut = 'Boutique sélectionnée. Importe ses données avant de les modifier.';
                });
                await stockage.sauver(synchroniserCloud: false);
                activerEcouteCloudGlobal?.call();
              },
            ),
            Align(
              alignment: Alignment.centerRight,
              child: TextButton.icon(
                onPressed: chargement ? null : () => _executer(_chargerBoutiques),
                icon: Icon(Icons.refresh_rounded, size: 17),
                label: Text('Actualiser les boutiques'),
              ),
            ),
            if (estProprietaireBoutique) ...[
              SizedBox(height: 12),
              TextField(
                controller: boutiqueCtrl,
                enabled: !chargement,
                decoration: InputDecoration(
                  labelText: 'Nom de la nouvelle boutique',
                  prefixIcon: Icon(Icons.store_mall_directory_outlined),
                ),
              ),
              SizedBox(height: 8),
              SizedBox(
                width: double.infinity,
                child: OutlinedButton.icon(
                  onPressed: chargement ? null : _creerBoutique,
                  icon: Icon(Icons.add_business_rounded),
                  label: Text('Créer une autre boutique'),
                ),
              ),
            ],
          ],
          if (boutiques.isEmpty) ...[
            Container(
              width: double.infinity,
              padding: const EdgeInsets.all(13),
              decoration: BoxDecoration(
                color: couleurAccentDoucePalette,
                borderRadius: BorderRadius.circular(14),
              ),
              child: Text(
                'Aucune boutique associée à ce compte. Crée d’abord la boutique principale. Les données déjà présentes sur ce téléphone seront copiées dans le cloud.',
                style: TextStyle(color: Color(0xFF79512C), fontSize: 11),
              ),
            ),
            SizedBox(height: 9),
            TextField(
              controller: boutiqueCtrl,
              enabled: !chargement,
              decoration: InputDecoration(labelText: 'Nom de la boutique'),
            ),
            SizedBox(height: 8),
            SizedBox(
              width: double.infinity,
              child: ElevatedButton.icon(
                onPressed: chargement ? null : _creerBoutique,
                icon: Icon(Icons.add_business_rounded),
                label: Text('Créer la boutique principale'),
              ),
            ),
          ],
          SizedBox(height: 14),
          Text(
            'Ajouter un membre',
            style: TextStyle(color: couleurTextePalette, fontWeight: FontWeight.w800, fontSize: 13),
          ),
          SizedBox(height: 5),
          Text(
            boutiques.isEmpty
                ? 'Cette partie sera activée dès que la boutique principale sera créée.'
                : peutInviterMembres
                    ? 'Ajoute directement le compte déjà créé sur Supabase. Aucun e-mail ne sera envoyé.'
                    : 'Seul le propriétaire ou un administrateur peut ajouter des membres.',
            style: TextStyle(color: couleurTexteSecondairePalette, fontSize: 10),
          ),
          SizedBox(height: 7),
          TextField(
            controller: invitationEmailCtrl,
            enabled: peutInviterMembres && !chargement,
            keyboardType: TextInputType.emailAddress,
            decoration: InputDecoration(
              labelText: 'Adresse e-mail du deuxième compte',
              prefixIcon: Icon(Icons.person_add_alt_1),
            ),
          ),
          SizedBox(height: 8),
          DropdownButtonFormField<String>(
            initialValue: roleInvitation,
            decoration: InputDecoration(labelText: 'Autorisation du membre'),
            items: const [
              DropdownMenuItem(value: 'editor', child: Text('Éditeur — peut modifier les données')),
              DropdownMenuItem(value: 'viewer', child: Text('Lecteur — consultation seulement')),
            ],
            onChanged: !peutInviterMembres || chargement
                ? null
                : (v) { if (v != null) setState(() => roleInvitation = v); },
          ),
          SizedBox(height: 8),
          SizedBox(
            width: double.infinity,
            child: ElevatedButton.icon(
              onPressed: !peutInviterMembres || chargement
                  ? null
                  : _inviterMembre,
              icon: Icon(Icons.person_add_alt_1),
              label: Text('Ajouter ce membre'),
            ),
          ),
          if (estProprietaireBoutique) ...[
            SizedBox(height: 12),
            SizedBox(
              width: double.infinity,
              child: OutlinedButton.icon(
                onPressed: chargement ? null : _administrerMembres,
                icon: Icon(Icons.admin_panel_settings_rounded),
                label: Text('Administrer les membres'),
              ),
            ),
          ],
          if (boutiques.isNotEmpty) ...[
            SizedBox(height: 9),
            Row(children: [
              Expanded(child: OutlinedButton.icon(onPressed: chargement ? null : _importer, icon: Icon(Icons.download_rounded), label: Text('Importer'))),
              SizedBox(width: 8),
              Expanded(child: ElevatedButton.icon(onPressed: chargement || estInviteLectureSeule ? null : _envoyer, icon: Icon(Icons.cloud_upload_outlined), label: Text('Envoyer'))),
            ]),
            SizedBox(height: 8),
            SizedBox(
              width: double.infinity,
              child: OutlinedButton.icon(
                onPressed: boutiqueId == null ? null : () {
                  final selection = boutiques.firstWhere(
                    (b) => b['boutique_id'].toString() == boutiqueId,
                    orElse: () => <String, dynamic>{},
                  );
                  final relation = selection['boutiques'];
                  final nom = relation is Map
                      ? (relation['name'] ?? 'Boutique').toString()
                      : 'Boutique';
                  Navigator.push(context, MaterialPageRoute(
                    builder: (_) => DiscussionScreen(
                      boutiqueId: boutiqueId!,
                      nomBoutique: nom,
                      lectureSeule: estInviteLectureSeule,
                    ),
                  ));
                },
                icon: Icon(Icons.forum_outlined),
                label: Text('Ouvrir la discussion'),
              ),
            ),
          ],
          Align(alignment: Alignment.centerRight, child: TextButton(onPressed: chargement ? null : _deconnecter, child: Text('Se déconnecter'))),
        ],
        if (chargement) Padding(padding: EdgeInsets.only(top: 8), child: LinearProgressIndicator()),
        SizedBox(height: 5),
        Text('Les articles, ventes et stocks se synchronisent automatiquement dès que la connexion est disponible. En cas de conflit, aucune donnée n’est écrasée : vérifie la version à importer avant de reprendre.', style: TextStyle(color: couleurTexteSecondairePalette, fontSize: 10)),
      ],
    ));
  }
}

class DepensesScreen extends StatefulWidget {
  const DepensesScreen({super.key});

  @override
  State<DepensesScreen> createState() => _DepensesScreenState();
}

class _DepensesScreenState extends State<DepensesScreen> with CloudDataRefresh<DepensesScreen> {
  final rechercheCtrl = TextEditingController();
  String periode = 'Tout';
  String categorie = 'Toutes';

  static const categories = ['Transport', 'Loyer', 'Électricité', 'Communication', 'Personnel', 'Entretien', 'Autre'];

  @override
  void dispose() {
    rechercheCtrl.dispose();
    super.dispose();
  }

  List<Map<String, dynamic>> get toutesDepenses {
    final source = stockage.data['depenses'];
    if (source is! List) return [];
    return source.whereType<Map>().map((e) => Map<String, dynamic>.from(e)).toList();
  }

  DateTime? _date(Map<String, dynamic> d) {
    try { return DateTime.parse(d['date'].toString()); } catch (_) { return null; }
  }

  List<Map<String, dynamic>> get depensesFiltrees {
    final maintenant = DateTime.now();
    final debutJour = DateTime(maintenant.year, maintenant.month, maintenant.day);
    final terme = rechercheCtrl.text.trim().toLowerCase();
    final resultat = toutesDepenses.where((d) {
      final date = _date(d);
      if (date == null) return false;
      if (periode == 'Aujourd’hui' && date.isBefore(debutJour)) return false;
      if (periode == '7 jours' && date.isBefore(maintenant.subtract(const Duration(days: 7)))) return false;
      if (periode == '30 jours' && date.isBefore(maintenant.subtract(const Duration(days: 30)))) return false;
      if (categorie != 'Toutes' && d['categorie']?.toString() != categorie) return false;
      if (terme.isNotEmpty) {
        final texte = '${d['libelle'] ?? ''} ${d['categorie'] ?? ''} ${d['note'] ?? ''}'.toLowerCase();
        if (!texte.contains(terme)) return false;
      }
      return true;
    }).toList();
    resultat.sort((a, b) => (_date(b) ?? DateTime(2000)).compareTo(_date(a) ?? DateTime(2000)));
    return resultat;
  }

  Future<void> _enregistrerDepense({Map<String, dynamic>? existante}) async {
    if (!verifierDroitEcriture(context)) return;
    final libelleCtrl = TextEditingController(text: existante?['libelle']?.toString() ?? '');
    final montantCtrl = TextEditingController(text: existante?['montant']?.toString() ?? '');
    final noteCtrl = TextEditingController(text: existante?['note']?.toString() ?? '');
    String cat = existante?['categorie']?.toString() ?? 'Transport';
    if (!categories.contains(cat)) cat = 'Autre';
    String monnaie = existante?['monnaie']?.toString() == 'FC' ? 'FC' : 'USD';
    final resultat = await showDialog<Map<String, dynamic>>(
      context: context,
      builder: (ctx) => StatefulBuilder(builder: (ctx, rafraichir) => AlertDialog(
        title: Text(existante == null ? 'Nouvelle dépense' : 'Modifier la dépense'),
        content: SingleChildScrollView(child: Column(mainAxisSize: MainAxisSize.min, children: [
          TextField(controller: libelleCtrl, textCapitalization: TextCapitalization.sentences,
            decoration: InputDecoration(labelText: 'Motif de la dépense')),
          SizedBox(height: 10),
          DropdownButtonFormField<String>(initialValue: cat, decoration: InputDecoration(labelText: 'Catégorie'),
            items: categories.map((v) => DropdownMenuItem(value: v, child: Text(v))).toList(),
            onChanged: (v) => rafraichir(() => cat = v ?? cat)),
          SizedBox(height: 10),
          TextField(controller: montantCtrl, keyboardType: const TextInputType.numberWithOptions(decimal: true),
            decoration: InputDecoration(labelText: 'Montant')),
          SizedBox(height: 10),
          SegmentedButton<String>(segments: const [
            ButtonSegment(value: 'USD', label: Text('USD')),
            ButtonSegment(value: 'FC', label: Text('FC')),
          ], selected: {monnaie}, onSelectionChanged: (v) => rafraichir(() => monnaie = v.first)),
          SizedBox(height: 10),
          TextField(controller: noteCtrl, maxLines: 2, decoration: InputDecoration(labelText: 'Note (facultative)')),
        ])),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx), child: Text('Annuler')),
          ElevatedButton(onPressed: () {
            final valeur = nombreSaisi(montantCtrl.text);
            if (libelleCtrl.text.trim().isEmpty || valeur == null || !valeur.isFinite || valeur <= 0) return;
            Navigator.pop(ctx, {
              'libelle': libelleCtrl.text.trim(), 'categorie': cat, 'montant': valeur,
              'monnaie': monnaie, 'note': noteCtrl.text.trim(),
            });
          }, child: Text('Enregistrer')),
        ],
      )),
    );
    libelleCtrl.dispose();
    montantCtrl.dispose();
    noteCtrl.dispose();
    if (resultat == null || !mounted) return;

    final liste = stockage.data.putIfAbsent('depenses', () => <dynamic>[]) as List;
    final cible = existante == null
        ? <String, dynamic>{'id': DateTime.now().microsecondsSinceEpoch.toString(), 'date': DateTime.now().toIso8601String(), ...resultat}
        : liste.cast<Map>().firstWhere((d) => d['id']?.toString() == existante['id']?.toString(), orElse: () => {});
    if (existante == null) {
      liste.add(cible);
    } else {
      if (cible.isEmpty) return;
      cible.addAll(resultat);
    }
    try {
      await stockage.sauver();
    } catch (_) {
      if (existante == null) {
        liste.remove(cible);
      } else {
        // Restaurer la dépense telle qu’elle était avant la modification.
        final index = liste.indexWhere((d) => d is Map && d['id']?.toString() == existante['id']?.toString());
        if (index >= 0) liste[index] = existante;
      }
      if (mounted) message(context, 'Enregistrement impossible. Les données précédentes ont été conservées.');
      return;
    }
    if (mounted) setState(() {});
  }

  Future<void> _supprimer(Map<String, dynamic> depense) async {
    if (!verifierDroitEcriture(context)) return;
    final confirmer = await showDialog<bool>(context: context, builder: (ctx) => AlertDialog(
      title: Text('Supprimer cette dépense ?'),
      content: Text('« ${depense['libelle']} » sera retirée de l’historique et des calculs de bénéfice.'),
      actions: [
        TextButton(onPressed: () => Navigator.pop(ctx, false), child: Text('Annuler')),
        ElevatedButton(onPressed: () => Navigator.pop(ctx, true), child: Text('Supprimer')),
      ],
    ));
    if (confirmer != true || !mounted) return;
    final liste = stockage.data['depenses'] as List;
    final index = liste.indexWhere((d) => d is Map && d['id']?.toString() == depense['id']?.toString());
    if (index < 0) return;
    final retiree = liste.removeAt(index);
    try {
      await stockage.sauver();
    } catch (_) {
      liste.insert(index, retiree);
      if (mounted) message(context, 'Suppression impossible : la dépense a été conservée.');
      return;
    }
    if (mounted) setState(() {});
  }

  String _dateCourteDepense(Map<String, dynamic> d) {
    final date = _date(d);
    if (date == null) return 'Date inconnue';
    return '${date.day.toString().padLeft(2, '0')}/${date.month.toString().padLeft(2, '0')}/${date.year}';
  }

  @override
  Widget build(BuildContext context) {
    final toutes = toutesDepenses;
    final visibles = depensesFiltrees;
    final usd = totalDepensesMonnaie(visibles, 'USD');
    final fc = totalDepensesMonnaie(visibles, 'FC');
    return Scaffold(
      backgroundColor: couleurFondPalette,
      appBar: AppBar(title: Text('Gestion des dépenses')),
      floatingActionButton: estInviteLectureSeule ? null : FloatingActionButton.extended(
        onPressed: () => _enregistrerDepense(),
        icon: Icon(Icons.add),
        label: Text('Ajouter'),
      ),
      body: ListView(padding: const EdgeInsets.fromLTRB(18, 16, 18, 100), children: [
        Container(
          padding: const EdgeInsets.all(18),
          decoration: BoxDecoration(
            gradient: LinearGradient(colors: [couleurAccentPalette, couleurAccentFoncePalette]),
            borderRadius: BorderRadius.circular(20),
          ),
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text('TOTAL DES DÉPENSES FILTRÉES', style: TextStyle(color: Colors.white70, fontSize: 10, fontWeight: FontWeight.w800, letterSpacing: 1)),
            SizedBox(height: 12),
            Row(children: [
              Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text('Dollars', style: TextStyle(color: Colors.white70, fontSize: 11)),
                Text(montant(usd, 'USD'), style: TextStyle(color: Colors.white, fontSize: 21, fontWeight: FontWeight.w900)),
              ])),
              Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.end, children: [
                Text('Francs congolais', style: TextStyle(color: Colors.white70, fontSize: 11)),
                Text(montant(fc, 'FC'), style: TextStyle(color: Colors.white, fontSize: 21, fontWeight: FontWeight.w900)),
              ])),
            ]),
            SizedBox(height: 8),
            Text('${visibles.length} dépense(s) affichée(s) sur ${toutes.length} enregistrée(s).',
              style: TextStyle(color: Colors.white70, fontSize: 10)),
          ]),
        ),
        SizedBox(height: 16),
        TextField(controller: rechercheCtrl, onChanged: (_) => setState(() {}),
          decoration: InputDecoration(
            hintText: 'Rechercher un motif ou une note…',
            prefixIcon: Icon(Icons.search),
            suffixIcon: rechercheCtrl.text.isEmpty ? null : IconButton(
              onPressed: () { rechercheCtrl.clear(); setState(() {}); },
              icon: Icon(Icons.close)),
          )),
        SizedBox(height: 10),
        Row(children: [
          Expanded(child: DropdownButtonFormField<String>(
            initialValue: periode,
            decoration: InputDecoration(labelText: 'Période', isDense: true),
            items: const ['Tout', 'Aujourd’hui', '7 jours', '30 jours'].map((v) => DropdownMenuItem(value: v, child: Text(v))).toList(),
            onChanged: (v) => setState(() => periode = v ?? 'Tout'),
          )),
          SizedBox(width: 10),
          Expanded(child: DropdownButtonFormField<String>(
            initialValue: categorie,
            decoration: InputDecoration(labelText: 'Catégorie', isDense: true),
            items: ['Toutes', ...categories].map((v) => DropdownMenuItem(value: v, child: Text(v, overflow: TextOverflow.ellipsis))).toList(),
            onChanged: (v) => setState(() => categorie = v ?? 'Toutes'),
          )),
        ]),
        SizedBox(height: 14),
        Row(children: [
          Expanded(child: Text('Historique complet', style: TextStyle(color: couleurTextePalette, fontSize: 18, fontWeight: FontWeight.w900))),
          TextButton(onPressed: () => setState(() { periode = 'Tout'; categorie = 'Toutes'; rechercheCtrl.clear(); }),
            child: Text('Réinitialiser')),
        ]),
        if (visibles.isEmpty)
          carte(child: Padding(padding: EdgeInsets.all(18), child: Column(children: [
            Icon(Icons.receipt_long_outlined, size: 34, color: Color(0xFFB08B73)),
            SizedBox(height: 8),
            Text('Aucune dépense ne correspond à ces filtres.', textAlign: TextAlign.center,
              style: TextStyle(color: couleurTexteSecondairePalette)),
          ])))
        else
          ...visibles.map((d) => Padding(
            padding: const EdgeInsets.only(bottom: 9),
            child: carte(child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Container(width: 40, height: 40, decoration: BoxDecoration(color: couleurAccentDoucePalette, borderRadius: BorderRadius.circular(12)),
                child: Icon(Icons.receipt_long_outlined, color: couleurAccentPalette)),
              SizedBox(width: 11),
              Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text(d['libelle']?.toString() ?? 'Dépense sans motif',
                  style: TextStyle(color: couleurTextePalette, fontWeight: FontWeight.w800, fontSize: 13)),
                SizedBox(height: 3),
                Text('${d['categorie'] ?? 'Autre'} · ${_dateCourteDepense(d)}',
                  style: TextStyle(color: couleurTexteSecondairePalette, fontSize: 10)),
                if ((d['note'] ?? '').toString().trim().isNotEmpty)
                  Padding(padding: const EdgeInsets.only(top: 5), child: Text(d['note'].toString(),
                    style: TextStyle(color: couleurTexteSecondairePalette, fontSize: 11))),
                SizedBox(height: 5),
                Text(montant((d['montant'] as num?)?.toDouble() ?? 0, d['monnaie']?.toString() ?? 'USD'),
                  style: TextStyle(color: couleurAccentPalette, fontWeight: FontWeight.w900, fontSize: 16)),
              ])),
              if (!estInviteLectureSeule) PopupMenuButton<String>(
                tooltip: 'Actions',
                onSelected: (v) {
                  if (v == 'modifier') _enregistrerDepense(existante: d);
                  if (v == 'supprimer') _supprimer(d);
                },
                itemBuilder: (_) => const [
                  PopupMenuItem(value: 'modifier', child: Text('Modifier')),
                  PopupMenuItem(value: 'supprimer', child: Text('Supprimer')),
                ],
              ),
            ]))),
          ),
      ]),
      bottomNavigationBar: navigationBoutique(context, 4),
    );
  }
}

class RapportScreen extends StatefulWidget {
  const RapportScreen({super.key});

  @override
  State<RapportScreen> createState() => _RapportScreenState();
}

class _RapportScreenState extends State<RapportScreen> with CloudDataRefresh<RapportScreen> {
  bool deverrouille = false;
  bool notificationsActives = false;
  bool pinIncorrect = false;
  bool authentificationEnCours = false;
  final LocalAuthentication authentificationLocale = LocalAuthentication();
  final pinCtrl = TextEditingController();
  final tauxCtrl = TextEditingController();

  @override
  void initState() {
    super.initState();
    tauxCtrl.text = stockage.taux > 0 ? stockage.taux.toStringAsFixed(0) : '';
    NotificationService.sontActivees().then((v) {
      if (mounted) setState(() => notificationsActives = v);
    });
  }

  Future<void> ouvrirParEmpreinte() async {
    if (authentificationEnCours) return;
    setState(() => authentificationEnCours = true);
    try {
      final disponible = await authentificationLocale.isDeviceSupported() &&
          await authentificationLocale.canCheckBiometrics;
      if (!disponible) {
        if (mounted) message(context, 'Aucune authentification biométrique disponible sur cet appareil. Utilisez votre code PIN.');
        return;
      }
      if (stockage.pinInitial) {
        if (mounted) message(context, 'Le code initial doit d’abord être remplacé avec votre PIN.');
        return;
      }
      final valide = await authentificationLocale.authenticate(
        localizedReason: 'Confirmez votre identité pour accéder aux rapports de la boutique.',
        options: const AuthenticationOptions(biometricOnly: true, stickyAuth: true),
      );
      if (!mounted) return;
      if (valide) {
        setState(() {
          pinIncorrect = false;
          deverrouille = true;
        });
      }
    } catch (_) {
      if (mounted) message(context, 'Authentification biométrique indisponible. Vous pouvez utiliser votre code PIN.');
    } finally {
      if (mounted) setState(() => authentificationEnCours = false);
    }
  }

  Future<void> ouvrirRapports() async {
    FocusScope.of(context).unfocus();
    if (!stockage.verifierPin(pinCtrl.text)) {
      setState(() => pinIncorrect = true);
      return;
    }
    if (stockage.pinInitial) {
      message(context, 'Le code initial doit être remplacé avant d’accéder aux rapports.');
      await changerPin();
      if (!mounted) return;
      if (stockage.pinInitial) return;
    }
    setState(() {
      pinIncorrect = false;
      deverrouille = true;
    });
  }

  Future<void> modifierNotifications(bool activer) async {
    try {
      if (activer) {
        final ok = await NotificationService.activerRappelQuotidien();
        if (!ok) {
          if (mounted) message(context, 'Autorisation refusée. Activez les notifications dans les paramètres Android.');
          return;
        }
      } else {
        await NotificationService.desactiver();
      }
      if (mounted) setState(() => notificationsActives = activer);
      if (mounted) message(context, activer
          ? 'Rappel quotidien programmé à 19 h.'
          : 'Rappel quotidien désactivé.');
    } catch (_) {
      if (mounted) message(context, 'Impossible de configurer les notifications sur cet appareil.');
    }
  }

  Future<void> testerNotification() async {
    try {
      await NotificationService.testerNotification();
      if (mounted) message(context, 'Notification de test envoyée.');
    } catch (_) {
      if (mounted) message(context, 'Test impossible. Vérifiez l’autorisation des notifications Android.');
    }
  }

  Future<void> testerRappelProgramme() async {
    try {
      final nombre = await NotificationService.testerRappelProgramme();
      if (mounted) message(context, 'Rappel programmé dans une minute. $nombre notification(s) en attente.');
    } catch (_) {
      if (mounted) message(context, 'Programmation impossible. Vérifiez l’autorisation des notifications Android.');
    }
  }

  Future<void> restaurerCopieAutomatique() async {
    if (!verifierDroitEcriture(context)) return;
    Map<String, dynamic>? avant;
    try {
      final copie = await stockage.lireCopieAutomatique();
      if (copie == null) {
        if (mounted) message(context, 'Aucune copie locale valide n’est encore disponible.');
        return;
      }
      final confirmer = await showDialog<bool>(
        context: context,
        builder: (ctx) => AlertDialog(
          title: Text('Restaurer la copie locale ?'),
          content: Text('Cette opération remplacera les données actuelles par la dernière copie automatique valide.'),
          actions: [
            TextButton(onPressed: () => Navigator.pop(ctx, false), child: Text('Annuler')),
            ElevatedButton(onPressed: () => Navigator.pop(ctx, true), child: Text('Restaurer')),
          ],
        ),
      );
      if (confirmer != true || !mounted) return;
      avant = Map<String, dynamic>.from(stockage.data);
      stockage.data = copie
        ..remove('pin')
        ..remove('pinHash')
        ..remove('pinSalt')
        ..remove('pinInitial')
        ..remove('_cloudBoutiqueId')
        ..remove('_cloudVersion')
        ..remove('_cloudRole');
      stockage.data.putIfAbsent('taux', () => 0.0);
      await stockage.definirPin('1234', initial: true);
      await CloudAutoSync.reinitialiserPourChangementBoutique();
      activerEcouteCloudGlobal?.call();
      if (!mounted) return;
      message(context, 'Copie locale restaurée. Le code initial est 1234 : définissez immédiatement un nouveau code.');
      await changerPin();
      if (!mounted) return;
      if (stockage.pinInitial) {
        Navigator.pop(context);
        return;
      }
      setState(() {});
    } catch (_) {
      if (avant != null) stockage.data = avant;
      if (mounted) message(context, 'Restauration locale impossible. Les données précédentes ont été conservées.');
    }
  }

  Future<void> changerPin() async {
    final actuel = TextEditingController();
    final nouveau = TextEditingController();
    final confirme = TextEditingController();
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text('Changer le code'),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            TextField(controller: actuel, obscureText: true, keyboardType: TextInputType.number,
                decoration: InputDecoration(labelText: 'Code actuel')),
            SizedBox(height: 8),
            TextField(controller: nouveau, obscureText: true, keyboardType: TextInputType.number,
                decoration: InputDecoration(labelText: 'Nouveau code')),
            SizedBox(height: 8),
            TextField(controller: confirme, obscureText: true, keyboardType: TextInputType.number,
                decoration: InputDecoration(labelText: 'Confirmer le nouveau code')),
          ],
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx, false), child: Text('Annuler')),
          ElevatedButton(onPressed: () => Navigator.pop(ctx, true), child: Text('Valider')),
        ],
      ),
    );
    if (ok != true || !mounted) {
      actuel.dispose();
      nouveau.dispose();
      confirme.dispose();
      return;
    }
    String? erreur;
    if (!stockage.verifierPin(actuel.text)) {
      erreur = 'Le code actuel est incorrect.';
    } else if (!RegExp(r'^\d{6,}$').hasMatch(nouveau.text)) {
      erreur = 'Le nouveau code doit contenir au moins 6 chiffres.';
    } else if (nouveau.text != confirme.text) {
      erreur = 'Les deux nouveaux codes ne sont pas identiques.';
    }
    if (erreur != null) {
      actuel.dispose();
      nouveau.dispose();
      confirme.dispose();
      message(context, erreur);
      return;
    }
    try {
      await stockage.definirPin(nouveau.text);
      if (mounted) message(context, 'Code changé.');
    } catch (_) {
      if (mounted) message(context, 'Le code n’a pas pu être sauvegardé. L’ancien code reste actif.');
    } finally {
      actuel.dispose();
      nouveau.dispose();
      confirme.dispose();
    }
  }

  Future<void> exporterSauvegarde() async {
    try {
      final maintenant = DateTime.now();
      final nomBoutiqueFichier = stockage.nomBoutiqueLocaleActive
          .toLowerCase().replaceAll(RegExp(r'[^a-z0-9]+'), '_');
      final nom = 'cedjvendo_${nomBoutiqueFichier}_${maintenant.year}${maintenant.month.toString().padLeft(2, '0')}${maintenant.day.toString().padLeft(2, '0')}.json';
      final donneesExportees = Map<String, dynamic>.from(stockage.data)
        ..remove('pin')
        ..remove('pinHash')
        ..remove('pinSalt')
        ..remove('pinInitial')
        ..remove('_cloudBoutiqueId')
        ..remove('_cloudVersion')
        ..remove('_cloudRole');
      final chemin = await FilePicker.platform.saveFile(
        dialogTitle: 'Enregistrer la sauvegarde de la boutique',
        fileName: nom,
        type: FileType.custom,
        allowedExtensions: ['json'],
        bytes: Uint8List.fromList(utf8.encode(jsonEncode(donneesExportees))),
      );
      if (chemin != null && mounted) message(context, 'Sauvegarde exportée avec succès.');
    } catch (_) {
      if (mounted) message(context, 'Échec de l’exportation. Réessaie ou vérifie l’espace disponible.');
    }
  }

  Future<void> restaurerSauvegarde() async {
    if (!verifierDroitEcriture(context)) return;
    Map<String, dynamic>? donneesAvant;
    try {
      final resultat = await FilePicker.platform.pickFiles(
        dialogTitle: 'Choisir une sauvegarde CedjVendo',
        type: FileType.custom,
        allowedExtensions: ['json'],
        withData: true,
      );
      if (resultat == null || resultat.files.isEmpty) return;
      final octets = resultat.files.single.bytes;
      if (octets == null) {
        if (mounted) message(context, 'Impossible de lire ce fichier.');
        return;
      }
      final contenu = jsonDecode(utf8.decode(octets));
      if (contenu is Map && contenu['_boutiqueLocaleId'] != null &&
          contenu['_boutiqueLocaleId'].toString() != stockage.boutiqueLocaleActiveId &&
          (contenu['_boutiqueLocaleNom'] ?? '').toString().trim().toLowerCase() !=
              stockage.nomBoutiqueLocaleActive.trim().toLowerCase()) {
        if (mounted) message(context, 'Cette sauvegarde appartient à une autre boutique. Sélectionne la boutique correspondante avant de la restaurer.');
        return;
      }
      if (!sauvegardeValide(contenu)) {
        if (mounted) message(context, 'Ce fichier n’est pas une sauvegarde valide de CedjVendo.');
        return;
      }
      final confirmer = await showDialog<bool>(
        context: context,
        builder: (ctx) => AlertDialog(
          title: Text('Remplacer les données actuelles ?'),
          content: Text('La restauration remplacera les articles, les ventes et les paramètres présents sur ce téléphone. Fais une sauvegarde actuelle avant de continuer.'),
          actions: [
            TextButton(onPressed: () => Navigator.pop(ctx, false), child: Text('Annuler')),
            ElevatedButton(onPressed: () => Navigator.pop(ctx, true), child: Text('Restaurer')),
          ],
        ),
      );
      if (confirmer != true || !mounted) return;
      donneesAvant = Map<String, dynamic>.from(stockage.data);
      stockage.data = Map<String, dynamic>.from(contenu as Map)
        ..remove('pin')
        ..remove('pinHash')
        ..remove('pinSalt')
        ..remove('pinInitial')
        ..remove('_cloudBoutiqueId')
        ..remove('_cloudVersion')
        ..remove('_cloudRole');
      stockage.data.putIfAbsent('taux', () => 0.0);
      stockage._etiqueterDonneesBoutique(stockage.data, stockage.boutiqueLocaleActiveId!);
      // Une sauvegarde portable ne transporte ni le PIN ni le rattachement cloud.
      await stockage.definirPin('1234', initial: true);
      await CloudAutoSync.reinitialiserPourChangementBoutique();
      activerEcouteCloudGlobal?.call();
      if (!mounted) return;
      message(context, 'Sauvegarde restaurée. Le code initial est 1234 : définissez immédiatement un nouveau code.');
      await changerPin();
      if (!mounted) return;
      if (stockage.pinInitial) {
        Navigator.pop(context);
        return;
      }
      setState(() {});
    } catch (_) {
      if (donneesAvant != null) stockage.data = donneesAvant;
      if (mounted) message(context, 'Restauration impossible : fichier illisible ou endommagé. Les données précédentes ont été conservées.');
    }
  }

  Future<void> supprimerDepense(Map<String, dynamic> depense) async {
    if (!verifierDroitEcriture(context)) return;
    final index = (stockage.data['depenses'] as List).indexOf(depense);
    if (index < 0) return;
    (stockage.data['depenses'] as List).removeAt(index);
    try {
      await stockage.sauver();
    } catch (_) {
      (stockage.data['depenses'] as List).insert(index, depense);
      if (mounted) message(context, 'Suppression impossible : la dépense a été conservée.');
      return;
    }
    if (mounted) setState(() {});
  }

  Future<void> ajouterDepense() async {
    if (!verifierDroitEcriture(context)) return;
    final libelleCtrl = TextEditingController();
    final montantCtrl = TextEditingController();
    final noteCtrl = TextEditingController();
    String categorie = 'Transport';
    String monnaie = 'USD';
    final resultat = await showDialog<Map<String, dynamic>>(
      context: context,
      builder: (ctx) => StatefulBuilder(builder: (ctx, rafraichir) => AlertDialog(
        title: Text('Nouvelle dépense'),
        content: SingleChildScrollView(child: Column(mainAxisSize: MainAxisSize.min, children: [
          TextField(controller: libelleCtrl, textCapitalization: TextCapitalization.sentences, decoration: InputDecoration(labelText: 'Motif de la dépense')),
          SizedBox(height: 10),
          DropdownButtonFormField<String>(initialValue: categorie, decoration: InputDecoration(labelText: 'Catégorie'),
            items: const ['Transport', 'Loyer', 'Électricité', 'Communication', 'Personnel', 'Entretien', 'Autre'].map((v) => DropdownMenuItem(value: v, child: Text(v))).toList(),
            onChanged: (v) => rafraichir(() => categorie = v ?? categorie)),
          SizedBox(height: 10),
          TextField(controller: montantCtrl, keyboardType: const TextInputType.numberWithOptions(decimal: true), decoration: InputDecoration(labelText: 'Montant')),
          SizedBox(height: 10),
          SegmentedButton<String>(segments: const [ButtonSegment(value: 'USD', label: Text('USD')), ButtonSegment(value: 'FC', label: Text('FC'))],
            selected: {monnaie}, onSelectionChanged: (v) => rafraichir(() => monnaie = v.first)),
          SizedBox(height: 10),
          TextField(controller: noteCtrl, maxLines: 2, decoration: InputDecoration(labelText: 'Note (facultative)')),
        ])),
        actions: [TextButton(onPressed: () => Navigator.pop(ctx), child: Text('Annuler')),
          ElevatedButton(onPressed: () {
            final valeur = nombreSaisi(montantCtrl.text);
            if (libelleCtrl.text.trim().isEmpty || valeur == null || !valeur.isFinite || valeur <= 0) return;
            Navigator.pop(ctx, {'libelle': libelleCtrl.text.trim(), 'categorie': categorie, 'montant': valeur, 'monnaie': monnaie, 'note': noteCtrl.text.trim()});
          }, child: Text('Enregistrer'))],
      )),
    );
    libelleCtrl.dispose(); montantCtrl.dispose(); noteCtrl.dispose();
    if (resultat == null || !mounted) return;
    final depense = <String, dynamic>{
      'id': '${stockage.boutiqueLocaleActiveId}_${DateTime.now().microsecondsSinceEpoch}',
      'boutiqueId': stockage.boutiqueLocaleActiveId,
      'boutiqueNom': stockage.nomBoutiqueLocaleActive,
      'date': DateTime.now().toIso8601String(),
      ...resultat,
    };
    stockage.data.putIfAbsent('depenses', () => <dynamic>[]);
    stockage.data['depenses'].add(depense);
    try {
      await stockage.sauver();
    } catch (_) {
      stockage.data['depenses'].remove(depense);
      if (mounted) message(context, 'Dépense non enregistrée. Vérifie le stockage puis réessaie.');
      return;
    }
    if (mounted) setState(() {});
  }

  Future<void> annulerVente(Map<String, dynamic> vente) async {
    if (!verifierDroitEcriture(context)) return;
    if (vente['annulee'] == true) return;
    final lignes = lignesVente(vente);
    final stocksAvant = <String, int>{};
    final quantitesARestituer = <String, int>{};
    final produitsLies = <String, Map<String, dynamic>>{};
    for (final ligne in lignes) {
      final id = ligne['produitId']?.toString();
      Map<String, dynamic>? produitLie;
      for (final p in stockage.produits) {
        if (p['id']?.toString() == id && id != null) { produitLie = p; break; }
      }
      if (id == null || produitLie == null) {
        message(context, 'Annulation impossible : un article de cette transaction est introuvable.');
        return;
      }
      if (ligne['quantite'] is! num || (ligne['quantite'] as num) <= 0 ||
          (ligne['quantite'] as num) % 1 != 0) {
        message(context, 'Annulation impossible : quantité historique invalide.');
        return;
      }
      produitsLies[id] = produitLie;
      stocksAvant.putIfAbsent(id, () => (produitLie!['stock'] as num).toInt());
      quantitesARestituer.update(
        id,
        (ancienne) => ancienne + (ligne['quantite'] as num).toInt(),
        ifAbsent: () => (ligne['quantite'] as num).toInt(),
      );
    }
    final confirmer = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text('Annuler cette vente ?'),
        content: Text('Le montant sera retiré des rapports et la quantité sera remise en stock.'),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx, false), child: Text('Conserver')),
          ElevatedButton(onPressed: () => Navigator.pop(ctx, true), child: Text('Confirmer l’annulation')),
        ],
      ),
    );
    if (confirmer != true || !mounted) return;
    for (final entree in quantitesARestituer.entries) {
      produitsLies[entree.key]!['stock'] = stocksAvant[entree.key]! + entree.value;
    }
    vente['annulee'] = true;
    try {
      await stockage.sauver();
    } catch (_) {
      for (final e in stocksAvant.entries) {
        produitsLies[e.key]!['stock'] = e.value;
      }
      vente['annulee'] = false;
      if (mounted) message(context, 'Annulation impossible : les données n’ont pas pu être sauvegardées.');
      return;
    }
    if (mounted) setState(() {});
    if (mounted) message(context, 'Transaction annulée et toutes les quantités remises en stock.');
  }

  Future<void> supprimerVente(Map<String, dynamic> vente) async {
    if (!verifierDroitEcriture(context)) return;
    final index = stockage.ventes.indexOf(vente);
    if (index < 0) return;

    final stocksAvant = <String, int>{};
    final produitsLies = <String, Map<String, dynamic>>{};
    final quantitesARestituer = <String, int>{};

    // Une vente active doit restituer les quantités avant sa suppression.
    // Une vente déjà annulée a déjà restitué son stock : ne rien ajouter.
    if (vente['annulee'] != true) {
      for (final ligne in lignesVente(vente)) {
        final id = ligne['produitId']?.toString();
        if (id == null || id.isEmpty || ligne['quantite'] is! num ||
            (ligne['quantite'] as num) <= 0 ||
            (ligne['quantite'] as num) % 1 != 0) {
          message(context, 'Suppression impossible : les détails de cette vente ne permettent pas de corriger le stock en sécurité.');
          return;
        }
        Map<String, dynamic>? produit;
        for (final p in stockage.produits) {
          if (p['id']?.toString() == id) {
            produit = p;
            break;
          }
        }
        if (produit == null || produit['stock'] is! num) {
          message(context, 'Suppression impossible : un article lié à cette vente est introuvable.');
          return;
        }
        produitsLies[id] = produit;
        stocksAvant.putIfAbsent(id, () => (produit!['stock'] as num).toInt());
        quantitesARestituer.update(
          id,
          (ancienne) => ancienne + (ligne['quantite'] as num).toInt(),
          ifAbsent: () => (ligne['quantite'] as num).toInt(),
        );
      }
    }

    final confirmer = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text('Supprimer définitivement cette vente ?'),
        content: Text(vente['annulee'] == true
            ? 'Cette vente sera retirée définitivement de l’historique et des rapports. Le stock ne changera pas, car il a déjà été restitué lors de l’annulation.'
            : 'Cette vente sera retirée définitivement de l’historique et des rapports. Les quantités vendues seront automatiquement remises en stock.'),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx, false), child: Text('Garder la vente')),
          ElevatedButton(
            style: ElevatedButton.styleFrom(backgroundColor: kRouge),
            onPressed: () => Navigator.pop(ctx, true),
            child: Text('Supprimer définitivement'),
          ),
        ],
      ),
    );
    if (confirmer != true || !mounted) return;

    for (final entree in quantitesARestituer.entries) {
      produitsLies[entree.key]!['stock'] =
          stocksAvant[entree.key]! + entree.value;
    }
    stockage.ventes.removeAt(index);
    try {
      await stockage.sauver();
    } catch (_) {
      stockage.ventes.insert(index, vente);
      for (final entree in stocksAvant.entries) {
        produitsLies[entree.key]!['stock'] = entree.value;
      }
      if (mounted) {
        message(context, 'Suppression impossible : la vente a été conservée et le stock n’a pas changé.');
      }
      return;
    }
    if (mounted) {
      setState(() {});
      message(context, 'Vente supprimée de l’historique.');
    }
  }

  Future<void> enregistrerTaux() async {
    if (!verifierDroitEcriture(context)) return;
    final nouveauTaux = nombreSaisi(tauxCtrl.text);
    if (nouveauTaux == null || !nouveauTaux.isFinite || nouveauTaux <= 0) {
      message(context, 'Le taux doit être un nombre strictement supérieur à zéro.');
      return;
    }
    final ancienTaux = stockage.taux;
    stockage.taux = nouveauTaux;
    try {
      await stockage.sauver();
    } catch (_) {
      stockage.taux = ancienTaux;
      if (mounted) message(context, 'Le taux n’a pas pu être sauvegardé. L’ancienne valeur est conservée.');
      return;
    }
    if (mounted) {
      message(context, 'Taux enregistré.');
      setState(() {});
    }
  }

  void retourAccueil() {
    Navigator.pushReplacement(
      context,
      PageRouteBuilder(
        pageBuilder: (_, animation, secondaryAnimation) => const AccueilScreen(),
        transitionDuration: const Duration(milliseconds: 280),
        reverseTransitionDuration: const Duration(milliseconds: 220),
        transitionsBuilder: (_, animation, secondaryAnimation, child) {
          final courbe = CurvedAnimation(parent: animation, curve: Curves.easeOutCubic);
          return FadeTransition(opacity: courbe, child: child);
        },
      ),
    );
  }

  @override
  void dispose() {
    pinCtrl.dispose();
    tauxCtrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    if (!deverrouille) {
      return Scaffold(
        backgroundColor: couleurFondPalette,
        appBar: AppBar(
          automaticallyImplyLeading: false,
          leading: IconButton(
            tooltip: 'Retour à l’accueil',
            icon: Icon(Icons.arrow_back_rounded),
            onPressed: retourAccueil,
          ),
          title: Text('Rapports'),
        ),
        body: Center(
          child: SingleChildScrollView(
            padding: const EdgeInsets.all(24),
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 420),
              child: Card(
                elevation: 2,
                color: Colors.white,
                shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(24)),
                child: Padding(
                  padding: const EdgeInsets.all(24),
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Container(
                        width: 68,
                        height: 68,
                        decoration: BoxDecoration(
                          color: couleurFondPalette,
                          borderRadius: BorderRadius.circular(22),
                        ),
                        child: Icon(Icons.lock_outline_rounded, size: 34, color: couleurAccentPalette),
                      ),
                      SizedBox(height: 18),
                      Text('Espace propriétaire',
                        style: TextStyle(fontSize: 21, fontWeight: FontWeight.w800, color: couleurAccentFoncePalette)),
                      SizedBox(height: 8),
                      Text('Entrez votre code PIN pour consulter les rapports et les paramètres.',
                        textAlign: TextAlign.center,
                        style: TextStyle(fontSize: 14, color: Color(0xFF667782))),
                      SizedBox(height: 22),
                      SizedBox(
                        width: double.infinity,
                        child: OutlinedButton.icon(
                          onPressed: authentificationEnCours ? null : ouvrirParEmpreinte,
                          icon: authentificationEnCours
                              ? SizedBox(width: 18, height: 18, child: CircularProgressIndicator(strokeWidth: 2))
                              : Icon(Icons.fingerprint_rounded),
                          label: Text('Accéder avec l’empreinte digitale'),
                          style: OutlinedButton.styleFrom(
                            foregroundColor: couleurAccentFoncePalette,
                            padding: const EdgeInsets.symmetric(vertical: 14),
                            shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
                          ),
                        ),
                      ),
                      SizedBox(height: 14),
                      Text('Ou utiliser votre code PIN', style: TextStyle(color: couleurTexteSecondairePalette, fontSize: 12)),
                      SizedBox(height: 10),
                      TextField(
                        controller: pinCtrl,
                        obscureText: true,
                        keyboardType: TextInputType.number,
                        textInputAction: TextInputAction.done,
                        onSubmitted: (_) => ouvrirRapports(),
                        decoration: InputDecoration(
                          labelText: 'Code PIN',
                          prefixIcon: Icon(Icons.password_rounded),
                          errorText: pinIncorrect ? 'Code incorrect. Réessayez.' : null,
                          border: OutlineInputBorder(borderRadius: BorderRadius.circular(14)),
                        ),
                      ),
                      SizedBox(height: 18),
                      SizedBox(
                        width: double.infinity,
                        child: ElevatedButton.icon(
                          onPressed: ouvrirRapports,
                          icon: Icon(Icons.lock_open_rounded),
                          label: Text('Accéder aux rapports'),
                          style: ElevatedButton.styleFrom(
                            backgroundColor: couleurAccentPalette,
                            foregroundColor: Colors.white,
                            padding: const EdgeInsets.symmetric(vertical: 15),
                            shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ),
        ),
        bottomNavigationBar: navigationBoutique(context, 5),
      );
    }
    final maintenant = DateTime.now();
    final aujourdhui = ventesDuJour();
    final semaine = stockage.ventes
        .where((v) => v['annulee'] != true && estDansLesSeptDerniersJours(DateTime.parse(v['date']), maintenant))
        .toList();
    final historique = [...stockage.ventes]..sort((a, b) => b['date'].compareTo(a['date']));
    final depenses = (stockage.data['depenses'] as List? ?? []).cast<Map<String, dynamic>>();
    final depensesPeriode = depenses.where((d) => estDansLesSeptDerniersJours(DateTime.parse(d['date']), maintenant)).toList();

    return Scaffold(
      backgroundColor: couleurFondPalette,
      appBar: AppBar(
        automaticallyImplyLeading: false,
        leading: IconButton(
          tooltip: 'Retour à l’accueil',
          icon: Icon(Icons.arrow_back_rounded),
          onPressed: retourAccueil,
        ),
        title: Text('Rapports · ${stockage.nomBoutiqueLocaleActive}'),
        actions: [
          IconButton(icon: Icon(Icons.lock_reset_rounded), tooltip: 'Changer le code', onPressed: changerPin),
        ],
      ),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(18, 18, 18, 30),
        children: [
          Container(
            padding: const EdgeInsets.all(19),
            decoration: BoxDecoration(
              gradient: LinearGradient(colors: [couleurAccentPalette, couleurAccentFoncePalette],
                begin: Alignment.topLeft, end: Alignment.bottomRight),
              borderRadius: BorderRadius.circular(22),
            ),
            child: Row(children: [
              Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text('ESPACE PROPRIÉTAIRE', style: TextStyle(color: Colors.white70, fontSize: 10, fontWeight: FontWeight.w800, letterSpacing: 1.2)),
                SizedBox(height: 7),
                Text('Vue d’ensemble', style: TextStyle(color: Colors.white, fontSize: 22, fontWeight: FontWeight.w900)),
                SizedBox(height: 4),
                Text('CedjVendo · Données de la boutique', style: TextStyle(color: Colors.white70, fontSize: 11)),
              ])),
              Icon(Icons.query_stats_rounded, color: couleurAccentPalette, size: 38),
            ]),
          ),
          if (estInviteLectureSeule)
            carte(child: Row(children: [
              Icon(Icons.visibility_outlined, color: couleurAccentFoncePalette),
              SizedBox(width: 9),
              Expanded(child: Text('MODE INVITÉ · CONSULTATION SEULEMENT. Les données de la boutique ne peuvent pas être modifiées depuis ce compte.', style: TextStyle(color: Color(0xFF79512C), fontSize: 11, fontWeight: FontWeight.w700))),
            ])),
          SizedBox(height: 17),
          Text('PERFORMANCE COMMERCIALE', style: TextStyle(color: couleurTexteSecondairePalette, fontSize: 10, fontWeight: FontWeight.w900, letterSpacing: 1.1)),
          SizedBox(height: 5),
          _resume('Aujourd’hui', aujourdhui, couleurAccentPalette),
          _resume('7 derniers jours', semaine, const Color(0xFF3D665F)),
          _margeBrute('Marge brute · 7 derniers jours', semaine, depensesPeriode),
          _sectionDepenses(depensesPeriode),
          Padding(
            padding: const EdgeInsets.only(top: 14, bottom: 5),
            child: Row(children: [
              Expanded(child: Text('Taux de change', style: TextStyle(color: couleurTextePalette, fontSize: 17, fontWeight: FontWeight.w900))),
              pastille('USD / FC', couleurAccentFoncePalette),
            ]),
          ),
          carte(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text('Combien de francs congolais pour 1 dollar ?', style: TextStyle(color: couleurTexteSecondairePalette, fontSize: 11)),
            SizedBox(height: 11),
            TextField(
              controller: tauxCtrl,
              readOnly: estInviteLectureSeule,
              keyboardType: const TextInputType.numberWithOptions(decimal: true),
              decoration: InputDecoration(labelText: 'Taux (FC pour 1 USD)', prefixIcon: Icon(Icons.currency_exchange_rounded)),
            ),
            SizedBox(height: 12),
            SizedBox(width: double.infinity, child: ElevatedButton.icon(
              onPressed: estInviteLectureSeule ? null : enregistrerTaux,
              icon: Icon(Icons.save_outlined),
              label: Text('Enregistrer le taux'),
            )),
          ])),
          Padding(
            padding: const EdgeInsets.only(top: 14, bottom: 5),
            child: Text('Synchronisation', style: TextStyle(color: couleurTextePalette, fontSize: 17, fontWeight: FontWeight.w900)),
          ),
          const SynchronisationCloudPanel(),
          Padding(
            padding: const EdgeInsets.only(top: 14, bottom: 5),
            child: Text('Protection des données', style: TextStyle(color: couleurTextePalette, fontSize: 17, fontWeight: FontWeight.w900)),
          ),
          carte(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Row(children: [
              Container(width: 40, height: 40, decoration: BoxDecoration(color: couleurAccentPalette.withValues(alpha: 0.16), borderRadius: BorderRadius.circular(13)),
                child: Icon(Icons.shield_outlined, color: couleurAccentFoncePalette)),
              SizedBox(width: 11),
              Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text('Sauvegarde et restauration', style: TextStyle(color: couleurTextePalette, fontWeight: FontWeight.w900, fontSize: 13)),
                SizedBox(height: 3),
                Text('Conservez ou transférez vos données en toute sécurité.', style: TextStyle(color: couleurTexteSecondairePalette, fontSize: 10)),
              ])),
            ]),
            SizedBox(height: 14),
            Row(children: [
              Expanded(child: OutlinedButton.icon(onPressed: exporterSauvegarde, icon: Icon(Icons.download_rounded), label: Text('Exporter'))),
              SizedBox(width: 9),
              Expanded(child: ElevatedButton.icon(onPressed: estInviteLectureSeule ? null : restaurerSauvegarde, icon: Icon(Icons.restore_rounded), label: Text('Restaurer'))),
            ]),
            SizedBox(height: 7),
            OutlinedButton.icon(
              onPressed: estInviteLectureSeule ? null : restaurerCopieAutomatique,
              icon: Icon(Icons.history_rounded),
              label: Text('Restaurer la copie automatique'),
            ),
            SizedBox(height: 7),
            Text('Une copie locale de la dernière version valide est conservée automatiquement. Le code PIN n’est jamais inclus dans les fichiers exportés.', style: TextStyle(color: couleurTexteSecondairePalette, fontSize: 10)),
          ])),
          Padding(
            padding: const EdgeInsets.only(top: 14, bottom: 5),
            child: Text('Notifications', style: TextStyle(color: couleurTextePalette, fontSize: 17, fontWeight: FontWeight.w900)),
          ),
          carte(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Row(children: [
              Icon(Icons.notifications_active_outlined, color: couleurAccentFoncePalette, size: 25),
              SizedBox(width: 10),
              Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text('Rappel quotidien', style: TextStyle(color: couleurTextePalette, fontWeight: FontWeight.w900, fontSize: 13)),
                SizedBox(height: 3),
                Text('Un rappel à 19 h pour vérifier les ventes et le stock.', style: TextStyle(color: couleurTexteSecondairePalette, fontSize: 10)),
              ])),
              Switch(value: notificationsActives, onChanged: modifierNotifications),
            ]),
            SizedBox(height: 8),
            SizedBox(width: double.infinity, child: OutlinedButton.icon(
              onPressed: testerNotification,
              icon: Icon(Icons.notifications_rounded),
              label: Text('Tester une notification immédiate'),
            )),
            SizedBox(height: 7),
            SizedBox(width: double.infinity, child: TextButton.icon(
              onPressed: testerRappelProgramme,
              icon: Icon(Icons.schedule_rounded),
              label: Text('Tester un rappel programmé (1 min)'),
            )),
          ])),
          Padding(
            padding: const EdgeInsets.only(top: 18, bottom: 6),
            child: Row(children: [
              Expanded(child: Text('Historique des ventes', style: TextStyle(color: couleurTextePalette, fontSize: 17, fontWeight: FontWeight.w900))),
              Text('${historique.length} opération(s)', style: TextStyle(color: couleurTexteSecondairePalette, fontSize: 10, fontWeight: FontWeight.w600)),
            ]),
          ),
          if (historique.isEmpty)
            carte(child: Padding(padding: EdgeInsets.all(12),
              child: Text('Aucune vente enregistrée pour le moment.', textAlign: TextAlign.center,
                style: TextStyle(color: couleurTexteSecondairePalette))))
          else
            for (final v in historique.take(100))
              carte(child: Row(children: [
                Container(width: 40, height: 40,
                  decoration: BoxDecoration(color: (v['annulee'] == true ? kRouge : const Color(0xFF3D806B)).withValues(alpha: 0.10), borderRadius: BorderRadius.circular(13)),
                  child: Icon(v['annulee'] == true ? Icons.receipt_long_outlined : Icons.check_circle_outline_rounded,
                    color: v['annulee'] == true ? kRouge : const Color(0xFF3D806B), size: 20)),
                SizedBox(width: 11),
                Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Text(v['lignes'] is List
                      ? '${(v['lignes'] as List).length} article(s) · ${v['quantite']} unité(s)'
                      : '${v['quantite']} × ${v['produit']}',
                    maxLines: 1, overflow: TextOverflow.ellipsis,
                    style: TextStyle(color: couleurTextePalette, fontWeight: FontWeight.w800, fontSize: 12)),
                  Text((v['boutiqueNom'] ?? stockage.nomBoutiqueLocaleActive).toString(),
                    maxLines: 1, overflow: TextOverflow.ellipsis,
                    style: TextStyle(color: couleurAccentFoncePalette, fontWeight: FontWeight.w800, fontSize: 10)),
                  SizedBox(height: 3),
                  Text('${_dateCourte(DateTime.parse(v['date']))} · ${v['vendeur']}${(v['client'] ?? '').toString().isEmpty ? '' : ' · ${v['client']}'}',
                    maxLines: 1, overflow: TextOverflow.ellipsis, style: TextStyle(color: couleurTexteSecondairePalette, fontSize: 10)),
                  if (v['annulee'] == true) Padding(padding: const EdgeInsets.only(top: 4), child: pastille('Vente annulée', kRouge)),
                ])),
                SizedBox(width: 8),
                Column(crossAxisAlignment: CrossAxisAlignment.end, children: [
                  IconButton(tooltip: 'Afficher le reçu', visualDensity: VisualDensity.compact,
                    onPressed: () => afficherRecuVente(context, v),
                    icon: Icon(Icons.receipt_long_rounded, color: couleurAccentPalette, size: 19)),
                  Text(_prix(v['montant'], v['monnaie']),
                    style: TextStyle(color: v['annulee'] == true ? kRouge : const Color(0xFF3D806B), fontWeight: FontWeight.w900, fontSize: 12)),
                  if (v['annulee'] != true && (v['produitId'] != null || v['lignes'] is List))
                    IconButton(
                      tooltip: 'Annuler la vente',
                      visualDensity: VisualDensity.compact,
                      onPressed: estInviteLectureSeule ? null : () => annulerVente(v),
                      icon: Icon(Icons.undo_rounded, color: kRouge, size: 19),
                    ),
                  IconButton(
                    tooltip: 'Supprimer définitivement la vente',
                    visualDensity: VisualDensity.compact,
                    onPressed: estInviteLectureSeule ? null : () => supprimerVente(v),
                    icon: Icon(Icons.delete_outline_rounded, color: kRouge, size: 19),
                  ),
                ]),
              ])),
        ],
      ),
      bottomNavigationBar: navigationBoutique(context, 4),
    );
  }

  Widget _sectionDepenses(List<Map<String, dynamic>> depenses) {
    final usd = totalDepensesMonnaie(depenses, 'USD');
    final fc = totalDepensesMonnaie(depenses, 'FC');
    return Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
      Padding(padding: const EdgeInsets.only(top: 15, bottom: 7), child: Row(children: [
        Expanded(child: Text('Dépenses · 7 derniers jours', style: TextStyle(color: couleurTextePalette, fontSize: 17, fontWeight: FontWeight.w900))),
        IconButton(onPressed: estInviteLectureSeule ? null : ajouterDepense, tooltip: 'Ajouter une dépense', icon: Icon(Icons.add_circle_rounded, color: couleurAccentPalette)),
      ])),
      carte(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Row(children: [Expanded(child: Text(montant(usd, 'USD'), style: TextStyle(color: couleurAccentPalette, fontSize: 18, fontWeight: FontWeight.w900))), Expanded(child: Text(montant(fc, 'FC'), textAlign: TextAlign.end, style: TextStyle(color: couleurAccentPalette, fontSize: 18, fontWeight: FontWeight.w900)))]),
        SizedBox(height: 4),
        Text('Total des charges enregistrées, par devise.', style: TextStyle(color: couleurTexteSecondairePalette, fontSize: 10)),
        Align(alignment: Alignment.centerRight, child: TextButton(
          onPressed: () => Navigator.pushReplacement(context, MaterialPageRoute(builder: (_) => const DepensesScreen())),
          child: Text('Voir l’historique complet'),
        )),
        if (depenses.isEmpty) Padding(padding: EdgeInsets.only(top: 10), child: Text('Aucune dépense sur cette période.', style: TextStyle(color: couleurTexteSecondairePalette, fontSize: 11)))
        else ...depenses.take(8).map((d) => Padding(padding: const EdgeInsets.only(top: 9), child: Row(children: [
          Expanded(child: Text('${d['libelle']} · ${d['categorie']}', maxLines: 1, overflow: TextOverflow.ellipsis, style: TextStyle(color: couleurTextePalette, fontSize: 11, fontWeight: FontWeight.w600))),
          Text(montant((d['montant'] as num).toDouble(), d['monnaie']), style: TextStyle(color: couleurAccentFoncePalette, fontSize: 11, fontWeight: FontWeight.w800)),
          IconButton(tooltip: 'Supprimer cette dépense', visualDensity: VisualDensity.compact, onPressed: estInviteLectureSeule ? null : () => supprimerDepense(d), icon: Icon(Icons.delete_outline_rounded, color: kRouge, size: 18)),
        ]))),
      ])),
    ]);
  }

  Widget _margeBrute(String titre, List<Map<String, dynamic>> ventes, List<Map<String, dynamic>> depenses) {
    final usd = beneficeBrutMonnaie(ventes, 'USD');
    final fc = beneficeBrutMonnaie(ventes, 'FC');
    final netUsd = usd == null ? null : usd - totalDepensesMonnaie(depenses, 'USD');
    final netFc = fc == null ? null : fc - totalDepensesMonnaie(depenses, 'FC');
    final incomplet = usd == null || fc == null;
    return Container(
      margin: const EdgeInsets.symmetric(vertical: 7),
      padding: const EdgeInsets.all(17),
      decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(19), border: Border.all(color: couleurBordurePalette)),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Row(children: [Icon(Icons.trending_up_rounded, color: Color(0xFF3D806B)), SizedBox(width: 8), Expanded(child: Text(titre, style: TextStyle(color: couleurTextePalette, fontWeight: FontWeight.w900, fontSize: 14)))]),
        SizedBox(height: 6),
        if (incomplet) Text('Marge non disponible : complète le coût d’achat des articles vendus avant cette période.', style: TextStyle(color: couleurAccentFoncePalette, fontSize: 11))
        else ...[
          Row(children: [Expanded(child: Text(montant(usd, 'USD'), style: TextStyle(color: Color(0xFF3D806B), fontSize: 19, fontWeight: FontWeight.w900))), Expanded(child: Text(montant(fc, 'FC'), textAlign: TextAlign.end, style: TextStyle(color: Color(0xFF3D806B), fontSize: 18, fontWeight: FontWeight.w900)))]),
          SizedBox(height: 10),
          Text('BÉNÉFICE NET ESTIMÉ APRÈS DÉPENSES', style: TextStyle(color: couleurTexteSecondairePalette, fontSize: 9, fontWeight: FontWeight.w900, letterSpacing: 0.6)),
          SizedBox(height: 4),
          Row(children: [Expanded(child: Text(montant(netUsd!, 'USD'), style: TextStyle(color: netUsd >= 0 ? const Color(0xFF3D806B) : kRouge, fontSize: 17, fontWeight: FontWeight.w900))), Expanded(child: Text(montant(netFc!, 'FC'), textAlign: TextAlign.end, style: TextStyle(color: netFc >= 0 ? const Color(0xFF3D806B) : kRouge, fontSize: 17, fontWeight: FontWeight.w900)))]),
        ],
        SizedBox(height: 5),
        Text('Marge brute = ventes moins coût d’achat. Bénéfice net estimé = marge brute moins dépenses saisies.', style: TextStyle(color: couleurTexteSecondairePalette, fontSize: 10)),
      ]),
    );
  }

  Widget _resume(String titre, List<Map<String, dynamic>> ventes, Color couleur) {
    final usd = totalMonnaie(ventes, 'USD');
    final fc = totalMonnaie(ventes, 'FC');
    final taux = stockage.taux;
    final equivUsd = taux > 0 ? usd + fc / taux : null;
    return Container(
      width: double.infinity,
      margin: const EdgeInsets.symmetric(vertical: 6),
      padding: const EdgeInsets.all(19),
      decoration: BoxDecoration(
        gradient: LinearGradient(colors: [couleur, couleurAccentFoncePalette],
          begin: Alignment.topLeft, end: Alignment.bottomRight),
        borderRadius: BorderRadius.circular(21),
        boxShadow: const [BoxShadow(color: Color(0x124A382F), blurRadius: 14, offset: Offset(0, 6))],
      ),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Row(children: [
          Icon(Icons.insights_rounded, color: couleurAccentPalette, size: 18),
          SizedBox(width: 8),
          Expanded(child: Text(titre.toUpperCase(),
            style: TextStyle(color: Colors.white70, fontSize: 10, fontWeight: FontWeight.w900, letterSpacing: 1.1))),
          Container(padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 5),
            decoration: BoxDecoration(color: Colors.white.withValues(alpha: 0.10), borderRadius: BorderRadius.circular(20)),
            child: Text('${ventes.length} vente(s)', style: TextStyle(color: Colors.white, fontSize: 10, fontWeight: FontWeight.w700))),
        ]),
        SizedBox(height: 17),
        Row(children: [
          Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text('EN DOLLARS (USD)', style: TextStyle(color: Colors.white70, fontSize: 9, fontWeight: FontWeight.w800, letterSpacing: 0.7)),
            SizedBox(height: 5),
            Text(montant(usd, 'USD'), style: TextStyle(color: Colors.white, fontSize: 22, fontWeight: FontWeight.w900)),
          ])),
          Container(width: 1, height: 42, color: Colors.white24),
          SizedBox(width: 15),
          Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text('EN FRANCS (FC)', style: TextStyle(color: Colors.white70, fontSize: 9, fontWeight: FontWeight.w800, letterSpacing: 0.7)),
            SizedBox(height: 5),
            Text(montant(fc, 'FC'), style: TextStyle(color: Colors.white, fontSize: 20, fontWeight: FontWeight.w900)),
          ])),
        ]),
        if (equivUsd != null) ...[
          Padding(padding: EdgeInsets.symmetric(vertical: 13), child: Divider(color: Colors.white24, height: 1)),
          Row(children: [
            Expanded(child: Text('Équivalent estimé au taux enregistré', style: TextStyle(color: Colors.white70, fontSize: 10))),
            Text(montant(equivUsd, 'USD'), style: TextStyle(color: couleurAccentPalette, fontSize: 13, fontWeight: FontWeight.w900)),
          ]),
        ],
      ]),
    );
  }

  String _dateCourte(DateTime d) {
    final h = d.hour.toString().padLeft(2, '0');
    final m = d.minute.toString().padLeft(2, '0');
    final j = d.day.toString().padLeft(2, '0');
    final mo = d.month.toString().padLeft(2, '0');
    return '$j/$mo $h:$m';
  }
}
).hasMatch(value)) {
                              return 'Saisis une adresse e-mail valide.';
                            }
                            return null;
                          },
                        ),
                        const SizedBox(height: 12),
                        TextFormField(
                          controller: _motDePasse,
                          enabled: !_chargement,
                          obscureText: _masquerMotDePasse,
                          textInputAction: TextInputAction.done,
                          autofillHints: _creerCompte
                              ? const [AutofillHints.newPassword]
                              : const [AutofillHints.password],
                          onFieldSubmitted: (_) => _authentifier(),
                          decoration: InputDecoration(
                            labelText: 'Mot de passe',
                            prefixIcon: const Icon(Icons.lock_outline),
                            suffixIcon: IconButton(
                              tooltip: _masquerMotDePasse ? 'Afficher le mot de passe' : 'Masquer le mot de passe',
                              onPressed: () => setState(() => _masquerMotDePasse = !_masquerMotDePasse),
                              icon: Icon(_masquerMotDePasse ? Icons.visibility_outlined : Icons.visibility_off_outlined),
                            ),
                          ),
                          validator: (v) {
                            if ((v ?? '').length < 6) return 'Le mot de passe doit contenir au moins 6 caractères.';
                            return null;
                          },
                        ),
                        const SizedBox(height: 16),
                        FilledButton(
                          onPressed: _chargement ? null : _authentifier,
                          child: Padding(
                            padding: const EdgeInsets.symmetric(vertical: 12),
                            child: _chargement
                                ? const SizedBox(width: 20, height: 20,
                                    child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white))
                                : Text(_creerCompte ? 'Créer mon compte' : 'Se connecter'),
                          ),
                        ),
                        const SizedBox(height: 8),
                        TextButton(
                          onPressed: _chargement
                              ? null
                              : () => setState(() {
                                    _creerCompte = !_creerCompte;
                                    _message = _creerCompte
                                        ? 'Crée ton compte avec une adresse e-mail valide.'
                                        : 'Connecte-toi pour accéder à tes boutiques CedjVendo.';
                                  }),
                          child: Text(_creerCompte
                              ? 'J’ai déjà un compte — Me connecter'
                              : 'Nouveau sur CedjVendo ? Créer un compte'),
                        ),
                        const SizedBox(height: 8),
                        Text(
                          _message,
                          textAlign: TextAlign.center,
                          style: TextStyle(
                            color: couleurTexteSecondairePalette,
                            fontSize: 12,
                            height: 1.4,
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

// ===================== ACCUEIL =====================
class AccueilScreen extends StatefulWidget {
  const AccueilScreen({super.key});

  @override
  State<AccueilScreen> createState() => _AccueilScreenState();
}

class _AccueilScreenState extends State<AccueilScreen> with CloudDataRefresh<AccueilScreen>, WidgetsBindingObserver {
  bool pret = false;
  int _notificationsNonLues = 0;
  RealtimeChannel? _canalNotifications;
  RealtimeChannel? _canalInstantane;
  StreamSubscription<AuthState>? _ecouteAuth;
  String? _utilisateurEcoute;
  Timer? _surveillanceCloud;
  Timer? _actualisationHorloge;

  static Color get _encre => couleurTextePalette;
  static Color get _ardoise => couleurTexteSecondairePalette;
  static Color get _accent => couleurAccentPalette;
  static Color get _ligne => couleurBordurePalette;

  @override
  void initState() {
    super.initState();
    _actualisationHorloge = Timer.periodic(const Duration(minutes: 1), (_) {
      if (mounted) setState(() {});
    });
    WidgetsBinding.instance.addObserver(this);
    activerEcouteCloudGlobal = _activerEcouteInstantane;
    if (supabaseInitialisee) {
      _ecouteAuth = Supabase.instance.client.auth.onAuthStateChange.listen((etat) {
        if (etat.session != null) {
          _activerEcouteNotifications();
          if (pret) {
            unawaited(actualiserRoleBoutiqueLocal().then((_) {
              _activerEcouteInstantane();
              CloudAutoSync.reprendre();
              unawaited(CloudAutoSync.recevoirInstantane());
            }));
          }
        } else {
          _arreterEcouteNotifications();
          final canalInstantane = _canalInstantane;
          _canalInstantane = null;
          if (canalInstantane != null) unawaited(Supabase.instance.client.removeChannel(canalInstantane));
        }
      });
      if (sessionCloudDisponible()) {
        _activerEcouteNotifications();
      }
    }
    stockage.charger().then((_) async {
      try {
        await actualiserRoleBoutiqueLocal();
        await CloudAutoSync.restaurerEtat();
        _activerEcouteInstantane();
        _demarrerSurveillanceCloud();
        CloudAutoSync.reprendre();
        unawaited(CloudAutoSync.recevoirInstantane());
        try {
          await NotificationService.restaurerProgrammationSiActive();
        } catch (_) {
          // L'application reste utilisable même si Android bloque les rappels.
        }
      } catch (_) {
        CloudAutoSync.statut.value =
            'Certaines fonctions cloud sont indisponibles. Les données locales restent accessibles.';
      } finally {
        if (mounted) setState(() => pret = true);
      }
    }).catchError((_) {
      stockage.data.putIfAbsent('produits', () => <dynamic>[]);
      stockage.data.putIfAbsent('ventes', () => <dynamic>[]);
      stockage.data.putIfAbsent('depenses', () => <dynamic>[]);
      stockage.data.putIfAbsent('taux', () => 0.0);
      if (mounted) {
        CloudAutoSync.statut.value =
            'Impossible de charger normalement les données locales. Vérifie la sauvegarde automatique.';
        setState(() => pret = true);
      }
    });
  }

  // Le canal Realtime peut être interrompu par un réseau mobile instable.
  // Cette vérification périodique maintient la synchronisation même si le
  // socket temps réel ne se rétablit pas immédiatement.
  void _demarrerSurveillanceCloud() {
    _surveillanceCloud?.cancel();
    _surveillanceCloud = Timer.periodic(const Duration(seconds: 30), (_) {
      if (!mounted || !sessionCloudDisponible()) return;
      CloudAutoSync.reprendre();
      unawaited(CloudAutoSync.recevoirInstantane());
    });
  }

  void _arreterSurveillanceCloud() {
    _surveillanceCloud?.cancel();
    _surveillanceCloud = null;
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) {
      _activerEcouteInstantane();
      unawaited(_activerEcouteNotifications());
      _demarrerSurveillanceCloud();
      CloudAutoSync.reprendre();
      unawaited(CloudAutoSync.recevoirInstantane());
      unawaited(_actualiserCompteurNotifications());
    } else if (state == AppLifecycleState.paused ||
        state == AppLifecycleState.detached) {
      _arreterSurveillanceCloud();
    }
  }

  Future<void> _actualiserCompteurNotifications() async {
    if (!sessionCloudDisponible()) return;
    try {
      final nombre = await CloudSyncService.instance.compterNotificationsNonLues();
      if (mounted) setState(() => _notificationsNonLues = nombre);
    } catch (_) {
      // Le compteur sera actualisé à la prochaine connexion réussie.
    }
  }

  void _activerEcouteInstantane() {
    if (!sessionCloudDisponible()) return;
    final ancien = _canalInstantane;
    _canalInstantane = null;
    if (ancien != null) unawaited(Supabase.instance.client.removeChannel(ancien));
    final id = stockage.data['_cloudBoutiqueId']?.toString();
    if (id == null || !sessionCloudDisponible()) return;
    try {
      _canalInstantane = CloudSyncService.instance.ecouterInstantane(
        boutiqueId: id,
        onChange: () => unawaited(CloudAutoSync.recevoirInstantane()),
      );
    } catch (_) {
      _canalInstantane = null;
      CloudAutoSync.statut.value = 'Canal temps réel momentanément indisponible. La mise à jour sera vérifiée au retour dans l’application.';
    }
  }

  Future<void> _activerEcouteNotifications() async {
    if (!sessionCloudDisponible()) return;
    final utilisateur = CloudSyncService.instance.currentUser?.id;
    if (utilisateur == null || _utilisateurEcoute == utilisateur) return;
    final ancien = _canalNotifications;
    _canalNotifications = null;
    if (ancien != null) {
      unawaited(Supabase.instance.client.removeChannel(ancien));
    }
    try {
      await NotificationService.demanderAutorisationNotifications();
    } catch (_) {
      // Le centre cloud reste accessible même si les alertes Android sont refusées.
    }
    try {
      _canalNotifications = CloudSyncService.instance.ecouterNotifications(
        onNotification: (notification) {
          final id = (notification['id'] ?? '').toString();
          unawaited(NotificationService.afficherNotificationMessage(
            id: id.hashCode & 0x7fffffff,
            titre: (notification['title'] ?? 'Nouveau message').toString(),
            message: (notification['body'] ?? '').toString(),
          ));
          unawaited(_actualiserCompteurNotifications());
        },
      );
      _utilisateurEcoute = utilisateur;
      final nombre = await CloudSyncService.instance.compterNotificationsNonLues();
      if (mounted && _utilisateurEcoute == utilisateur) {
        setState(() => _notificationsNonLues = nombre);
      }
    } catch (_) {
      _utilisateurEcoute = null;
      // Les fonctions locales restent disponibles si le cloud est indisponible.
    }
  }

  void _arreterEcouteNotifications() {
    final canal = _canalNotifications;
    _canalNotifications = null;
    _utilisateurEcoute = null;
    if (canal != null) {
      unawaited(Supabase.instance.client.removeChannel(canal));
    }
    if (mounted) setState(() => _notificationsNonLues = 0);
  }

  Future<void> _ouvrirCentreNotifications() async {
    await Navigator.push(
      context,
      MaterialPageRoute(builder: (_) => const CentreNotificationsScreen()),
    );
    if (sessionCloudDisponible()) {
      try {
        final nombre = await CloudSyncService.instance.compterNotificationsNonLues();
        if (mounted) setState(() => _notificationsNonLues = nombre);
      } catch (_) {}
    }
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _actualisationHorloge?.cancel();
    _arreterSurveillanceCloud();
    activerEcouteCloudGlobal = null;
    _ecouteAuth?.cancel();
    final canalInstantane = _canalInstantane;
    if (canalInstantane != null) unawaited(Supabase.instance.client.removeChannel(canalInstantane));
    final canal = _canalNotifications;
    if (canal != null) {
      unawaited(Supabase.instance.client.removeChannel(canal));
    }
    super.dispose();
  }

  void ouvrir(Widget page) {
    Navigator.push(context, MaterialPageRoute(builder: (_) => page)).then((_) {
      if (mounted) setState(() {});
    });
  }

  String _salutation() {
    final heure = DateTime.now().hour;
    final formule = heure >= 5 && heure < 12
        ? 'Bonjour'
        : heure >= 12 && heure < 18
            ? 'Bon après-midi'
            : heure >= 18 && heure < 23
                ? 'Bonsoir'
                : 'Bonne nuit';
    return '$formule 👋';
  }

  String _dateDuJour() {
    const jours = ['lundi', 'mardi', 'mercredi', 'jeudi', 'vendredi', 'samedi', 'dimanche'];
    const mois = ['janvier', 'février', 'mars', 'avril', 'mai', 'juin', 'juillet', 'août', 'septembre', 'octobre', 'novembre', 'décembre'];
    final d = DateTime.now();
    return jours[d.weekday - 1] + ' ' + d.day.toString() + ' ' + mois[d.month - 1] + ' ' + d.year.toString();
  }

  String _jourCourt(DateTime d) {
    const jours = ['L', 'M', 'M', 'J', 'V', 'S', 'D'];
    return jours[d.weekday - 1];
  }

  @override
  Widget build(BuildContext context) {
    if (!pret) {
      return Scaffold(
        backgroundColor: couleurFondPalette,
        body: Center(child: CircularProgressIndicator(color: couleurTextePalette)),
      );
    }
    final aujourdhui = ventesDuJour();
    final usd = totalMonnaie(aujourdhui, 'USD');
    final fc = totalMonnaie(aujourdhui, 'FC');

    return Scaffold(
      backgroundColor: couleurFondPalette,
      body: SafeArea(
        child: RefreshIndicator(
          color: _encre,
          onRefresh: () async {
            await stockage.charger();
            if (mounted) setState(() {});
          },
          child: ListView(
            physics: const AlwaysScrollableScrollPhysics(),
            padding: const EdgeInsets.fromLTRB(20, 14, 20, 30),
            children: [
              TweenAnimationBuilder<double>(
                tween: Tween<double>(begin: 0, end: 1),
                duration: const Duration(milliseconds: 550),
                curve: Curves.easeOutCubic,
                builder: (context, value, child) => Opacity(
                  opacity: value,
                  child: Transform.translate(offset: Offset(0, 14 * (1 - value)), child: child),
                ),
                child: _entete(),
              ),
              SizedBox(height: 27),
              Text(_salutation(),
                style: TextStyle(fontSize: 25, height: 1.15, fontWeight: FontWeight.w800, color: _encre, letterSpacing: -0.6)),
              SizedBox(height: 6),
              Text(_dateDuJour(), style: TextStyle(color: _ardoise, fontSize: 13, fontWeight: FontWeight.w500)),
              const SizedBox(height: 14),
              const GestionBoutiquesLocalesPanel(),
              ValueListenableBuilder<String?>(
                valueListenable: CloudAutoSync.statut,
                builder: (context, statut, _) => statut == null
                    ? const SizedBox.shrink()
                    : Padding(
                        padding: const EdgeInsets.only(top: 10),
                        child: Container(
                          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 9),
                          decoration: BoxDecoration(
                            color: statut.startsWith('Conflit') ? const Color(0xFFFFF0E8) : Colors.white,
                            borderRadius: BorderRadius.circular(12),
                            border: Border.all(color: couleurBordurePalette),
                          ),
                          child: Row(children: [
                            Icon(statut.startsWith('Conflit') ? Icons.warning_amber_rounded : Icons.cloud_sync_rounded,
                              size: 17, color: statut.startsWith('Conflit') ? kRouge : _ardoise),
                            SizedBox(width: 8),
                            Expanded(child: Text(statut, style: TextStyle(fontSize: 11, color: _encre))),
                          ]),
                        ),
                      ),
              ),
              SizedBox(height: 22),
              _carteVentes(usd, fc, aujourdhui.length),
              SizedBox(height: 27),
              _tableauDeBord(),
            ],
          ),
        ),
      ),
      bottomNavigationBar: navigationBoutique(context, 0),
    );
  }

  Widget _entete() {
    return Row(
      children: [
        Container(
          width: 48, height: 48, padding: const EdgeInsets.all(8),
          decoration: BoxDecoration(color: _encre, borderRadius: BorderRadius.circular(15),
            boxShadow: [BoxShadow(color: _encre.withValues(alpha: 0.16), blurRadius: 14, offset: const Offset(0, 6))]),
          child: Icon(Icons.storefront_rounded, color: _accent, size: 30),
        ),
        SizedBox(width: 12),
        Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Text('CEDJVENDO', style: TextStyle(fontSize: 16, fontWeight: FontWeight.w900, letterSpacing: 1.8, color: _encre)),
          SizedBox(height: 3),
          Text('GESTION COMMERCIALE', style: TextStyle(fontSize: 9, fontWeight: FontWeight.w700, letterSpacing: 1.4, color: _ardoise)),
        ])),
        SizedBox(width: 7),
        Material(
          color: Colors.white,
          borderRadius: BorderRadius.circular(14),
          child: InkWell(
            borderRadius: BorderRadius.circular(14),
            onTap: () => ouvrir(const ApparenceScreen()),
            child: Container(
              width: 42,
              height: 42,
              decoration: BoxDecoration(
                borderRadius: BorderRadius.circular(14),
                border: Border.all(color: _ligne),
              ),
              child: Icon(Icons.palette_outlined, color: _encre, size: 20),
            ),
          ),
        ),
        Material(
          color: Colors.white,
          borderRadius: BorderRadius.circular(14),
          child: InkWell(
            borderRadius: BorderRadius.circular(14),
            onTap: _ouvrirCentreNotifications,
            child: Container(
              width: 42,
              height: 42,
              decoration: BoxDecoration(
                borderRadius: BorderRadius.circular(14),
                border: Border.all(color: _ligne),
              ),
              child: Stack(
                alignment: Alignment.center,
                children: [
                  Icon(Icons.notifications_none_rounded, color: _encre, size: 20),
                  if (_notificationsNonLues > 0)
                    Positioned(
                      right: 4,
                      top: 4,
                      child: Container(
                        constraints: const BoxConstraints(minWidth: 15, minHeight: 15),
                        padding: const EdgeInsets.symmetric(horizontal: 3),
                        decoration: BoxDecoration(color: Color(0xFFC62828), shape: BoxShape.circle),
                        child: Center(
                          child: Text(
                            _notificationsNonLues > 99 ? '99+' : _notificationsNonLues.toString(),
                            style: TextStyle(color: Colors.white, fontSize: 8, fontWeight: FontWeight.w800),
                          ),
                        ),
                      ),
                    ),
                ],
              ),
            ),
          ),
        ),
        Material(color: Colors.white, borderRadius: BorderRadius.circular(14),
          child: InkWell(borderRadius: BorderRadius.circular(14),
            onTap: () => ouvrir(const NotificationSettingsScreen()),
            child: TweenAnimationBuilder<double>(
              tween: Tween<double>(begin: 0.88, end: 1),
              duration: const Duration(milliseconds: 900),
              curve: Curves.elasticOut,
              builder: (context, scale, child) => Transform.scale(scale: scale, child: child),
              child: Container(width: 42, height: 42,
                decoration: BoxDecoration(borderRadius: BorderRadius.circular(14), border: Border.all(color: _ligne)),
                child: Icon(Icons.notifications_active_outlined, color: _encre, size: 20))))),
      ],
    );
  }

  Widget _carteVentes(double usd, double fc, int nombre) {
    return Container(
      padding: const EdgeInsets.all(21),
      decoration: BoxDecoration(
        gradient: LinearGradient(colors: [couleurAccentPalette, couleurAccentFoncePalette], begin: Alignment.topLeft, end: Alignment.bottomRight),
        borderRadius: BorderRadius.circular(25),
        boxShadow: [BoxShadow(color: couleurAccentPalette.withValues(alpha: 0.22), blurRadius: 22, offset: const Offset(0, 11))],
      ),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Row(children: [
          Expanded(child: Text('CHIFFRE D’AFFAIRES DU JOUR',
            style: TextStyle(color: Colors.white70, fontSize: 10, fontWeight: FontWeight.w800, letterSpacing: 1.15))),
          Container(padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
            decoration: BoxDecoration(color: Colors.white.withValues(alpha: 0.10), borderRadius: BorderRadius.circular(20)),
            child: Row(children: [
              Icon(Icons.circle, color: Color(0xFF71D5A4), size: 7), SizedBox(width: 6),
              Text('Aujourd’hui', style: TextStyle(color: Colors.white, fontSize: 10, fontWeight: FontWeight.w600)),
            ])),
        ]),
        SizedBox(height: 18),
        Text(montant(usd, 'USD'), style: TextStyle(color: Colors.white, fontSize: 34, height: 1.05, fontWeight: FontWeight.w900, letterSpacing: -0.8)),
        SizedBox(height: 7),
        Text(montant(fc, 'FC'), style: TextStyle(color: Color(0xFFC7D4DA), fontSize: 17, fontWeight: FontWeight.w600)),
        SizedBox(height: 20),
        Container(height: 1, color: Colors.white.withValues(alpha: 0.13)),
        SizedBox(height: 15),
        Row(children: [
          Icon(Icons.receipt_long_rounded, color: couleurAccentPalette, size: 18),
          SizedBox(width: 8),
          Expanded(child: Text(nombre.toString() + ' vente(s) enregistrée(s)',
            style: TextStyle(color: Colors.white70, fontSize: 12, fontWeight: FontWeight.w600))),
          Material(color: _accent, borderRadius: BorderRadius.circular(12),
            child: InkWell(borderRadius: BorderRadius.circular(12), onTap: () => ouvrir(const VenteScreen()),
              child: Padding(padding: EdgeInsets.symmetric(horizontal: 13, vertical: 10),
                child: Row(children: [
                  Text('Vendre', style: TextStyle(color: couleurTextePalette, fontSize: 12, fontWeight: FontWeight.w800)),
                  SizedBox(width: 6), Icon(Icons.arrow_forward_rounded, color: couleurTextePalette, size: 15),
                ])))),
        ]),
      ]),
    );
  }

  Widget _titreSection(String titre, {String? sousTitre, Widget? action}) {
    return Row(crossAxisAlignment: CrossAxisAlignment.end, children: [
      Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Text(titre, style: TextStyle(color: _encre, fontSize: 18, fontWeight: FontWeight.w900, letterSpacing: -0.3)),
        if (sousTitre != null) ...[
          SizedBox(height: 4),
          Text(sousTitre, style: TextStyle(color: _ardoise, fontSize: 11, fontWeight: FontWeight.w500)),
        ],
      ])),
      if (action != null) action,
    ]);
  }

  Widget _tableauDeBord() {
    final produits = stockage.produits;
    final alertes = produits.where((p) => (p['stock'] as num).toInt() <= (p['seuil'] as num).toInt()).toList();
    final unites = produits.fold<int>(0, (s, p) => s + (p['stock'] as num).toInt());
    final maintenant = DateTime.now();
    final semaine = stockage.ventes.where((v) => v['annulee'] != true && estDansLesSeptDerniersJours(DateTime.parse(v['date']), maintenant)).toList();
    final jours = List.generate(7, (index) {
      final jour = DateTime(maintenant.year, maintenant.month, maintenant.day).subtract(Duration(days: 6 - index));
      final nombre = semaine.where((v) {
        final date = DateTime.parse(v['date']);
        return date.year == jour.year && date.month == jour.month && date.day == jour.day;
      }).length;
      return {'date': jour, 'nombre': nombre};
    });
    final maximum = jours.fold<int>(0, (max, jour) => (jour['nombre'] as int) > max ? jour['nombre'] as int : max);
    final ventesUsd = totalMonnaie(semaine, 'USD');
    final ventesFc = totalMonnaie(semaine, 'FC');

    return Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
      _titreSection('Vue d’ensemble', sousTitre: 'Les indicateurs de votre boutique'),
      SizedBox(height: 14),
      Row(children: [
        Expanded(child: _indicateur('Articles', produits.length.toString(), Icons.inventory_2_rounded, couleurAccentPalette)),
        SizedBox(width: 11),
        Expanded(child: _indicateur('Unités en stock', unites.toString(), Icons.warehouse_rounded, const Color(0xFF3D806B))),
      ]),
      SizedBox(height: 11),
      Row(children: [
        Expanded(child: _indicateur('Stock à surveiller', alertes.length.toString(), Icons.warning_amber_rounded,
          alertes.isNotEmpty ? const Color(0xFFB84D42) : const Color(0xFF3D806B))),
        SizedBox(width: 11),
        Expanded(child: _indicateur('Ventes · 7 jours', semaine.length.toString(), Icons.trending_up_rounded, couleurAccentPalette)),
      ]),
      SizedBox(height: 23),
      _titreSection('Activité commerciale', sousTitre: 'Nombre de ventes sur les 7 derniers jours'),
      SizedBox(height: 13),
      Container(
        padding: const EdgeInsets.fromLTRB(17, 18, 17, 15),
        decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(22), border: Border.all(color: _ligne)),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Row(children: [
            Expanded(child: Text('Résumé de la semaine', style: TextStyle(color: _encre, fontSize: 13, fontWeight: FontWeight.w800))),
            Container(padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 5),
              decoration: BoxDecoration(color: const Color(0xFFF1F5F6), borderRadius: BorderRadius.circular(9)),
              child: Text('7 JOURS', style: TextStyle(color: _ardoise, fontSize: 9, fontWeight: FontWeight.w800, letterSpacing: 0.8))),
          ]),
          SizedBox(height: 17),
          Row(children: [
            Expanded(child: Text(montant(ventesUsd, 'USD'), style: TextStyle(color: _encre, fontSize: 21, fontWeight: FontWeight.w900, letterSpacing: -0.4))),
            Text(montant(ventesFc, 'FC'), style: TextStyle(color: couleurAccentPalette, fontSize: 12, fontWeight: FontWeight.w800)),
          ]),
          SizedBox(height: 17),
          SizedBox(height: 112, child: Row(crossAxisAlignment: CrossAxisAlignment.end, children: [
            for (final jour in jours)
              Expanded(child: Padding(padding: const EdgeInsets.symmetric(horizontal: 4),
                child: Column(mainAxisAlignment: MainAxisAlignment.end, children: [
                  Text(jour['nombre'].toString(), style: TextStyle(color: _ardoise, fontSize: 10, fontWeight: FontWeight.w700)),
                  SizedBox(height: 7),
                  Expanded(child: Align(alignment: Alignment.bottomCenter,
                    child: Container(width: 17,
                      height: maximum == 0 ? 5 : (62 * ((jour['nombre'] as int) / maximum)).clamp(5.0, 62.0).toDouble(),
                      decoration: BoxDecoration(color: (jour['nombre'] as int) > 0 ? couleurAccentPalette : const Color(0xFFE9EEF0),
                        borderRadius: BorderRadius.circular(7))))),
                  SizedBox(height: 8),
                  Text(_jourCourt(jour['date'] as DateTime), style: TextStyle(color: _ardoise, fontSize: 10, fontWeight: FontWeight.w700)),
                ]))),
          ])),
          SizedBox(height: 12),
          Container(height: 1, color: _ligne),
          SizedBox(height: 11),
          Row(children: [
            Icon(Icons.insights_rounded, color: Color(0xFF3D806B), size: 16),
            SizedBox(width: 7),
            Expanded(child: Text(semaine.length.toString() + ' vente(s) non annulée(s) sur la période',
              style: TextStyle(color: _ardoise, fontSize: 10, fontWeight: FontWeight.w600))),
          ]),
        ]),
      ),
      SizedBox(height: 23),
      _graphiqueChiffreAffaires(semaine, jours),
      SizedBox(height: 22),
      _titreSection('État du stock',
        sousTitre: alertes.isEmpty ? 'Tous vos articles sont au-dessus du seuil' : alertes.length.toString() + ' article(s) nécessitent votre attention',
        action: TextButton(onPressed: () => ouvrir(const StockScreen()),
          child: Text('Tout voir', style: TextStyle(color: couleurAccentPalette, fontSize: 11, fontWeight: FontWeight.w800)))),
      SizedBox(height: 12),
      if (alertes.isEmpty)
        Container(padding: const EdgeInsets.all(17),
          decoration: BoxDecoration(color: const Color(0xFFEAF4EF), borderRadius: BorderRadius.circular(18), border: Border.all(color: const Color(0xFFD5E9DD))),
          child: Row(children: [
            Icon(Icons.check_circle_rounded, color: Color(0xFF3D806B), size: 23),
            SizedBox(width: 11),
            Expanded(child: Text('Aucune alerte de stock. Votre inventaire est à jour.',
              style: TextStyle(color: Color(0xFF326B56), fontSize: 12, fontWeight: FontWeight.w600))),
          ]))
      else
        Container(decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(19), border: Border.all(color: _ligne)),
          child: Column(children: [
            for (final p in alertes.take(3))
              Padding(padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
                child: Row(children: [
                  Container(width: 40, height: 40,
                    decoration: BoxDecoration(color: const Color(0xFFFBEEEC), borderRadius: BorderRadius.circular(12)),
                    child: Icon(iconeType(p['type'] as String), color: const Color(0xFFB84D42), size: 19)),
                  SizedBox(width: 11),
                  Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                    Text(p['nom'].toString(), maxLines: 1, overflow: TextOverflow.ellipsis,
                      style: TextStyle(color: _encre, fontSize: 12, fontWeight: FontWeight.w800)),
                    SizedBox(height: 3),
                    Text('Seuil : ' + p['seuil'].toString(), style: TextStyle(color: _ardoise, fontSize: 10)),
                  ])),
                  Container(padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 7),
                    decoration: BoxDecoration(color: const Color(0xFFFBEEEC), borderRadius: BorderRadius.circular(10)),
                    child: Text(p['stock'].toString() + ' restant(s)',
                      style: TextStyle(color: Color(0xFFB84D42), fontSize: 10, fontWeight: FontWeight.w800))),
                ])),
            if (alertes.length > 3)
              Padding(padding: const EdgeInsets.fromLTRB(14, 0, 14, 12),
                child: Text('+ ' + (alertes.length - 3).toString() + ' autre(s) article(s) à vérifier',
                  style: TextStyle(color: _ardoise, fontSize: 10, fontWeight: FontWeight.w600))),
          ])),
    ]);
  }


  Widget _graphiqueChiffreAffaires(List<Map<String, dynamic>> ventes, List<Map<String, dynamic>> jours) {
    final donnees = List.generate(7, (i) {
      final jour = jours[i]['date'] as DateTime;
      final ventesJour = ventes.where((v) {
        final d = DateTime.parse(v['date']);
        return d.year == jour.year && d.month == jour.month && d.day == jour.day;
      }).toList();
      return {'date': jour, 'usd': totalMonnaie(ventesJour, 'USD'), 'fc': totalMonnaie(ventesJour, 'FC')};
    });
    Widget ligne(String titre, String cle, String monnaie, Color couleur) {
      final maximum = donnees.fold<double>(0, (m, d) => (d[cle] as double) > m ? d[cle] as double : m);
      return Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Text(titre, style: TextStyle(color: _encre, fontSize: 12, fontWeight: FontWeight.w800)),
        SizedBox(height: 9),
        SizedBox(height: 88, child: Row(crossAxisAlignment: CrossAxisAlignment.end, children: [
          for (final d in donnees)
            Expanded(child: Padding(padding: const EdgeInsets.symmetric(horizontal: 3), child: Column(
              mainAxisAlignment: MainAxisAlignment.end,
              children: [
                Text(maximum == 0 ? '—' : (d[cle] as double).toStringAsFixed(0),
                  maxLines: 1, style: TextStyle(color: _ardoise, fontSize: 8, fontWeight: FontWeight.w600)),
                SizedBox(height: 4),
                Expanded(child: Align(alignment: Alignment.bottomCenter, child: TweenAnimationBuilder<double>(
                  tween: Tween<double>(begin: 0, end: maximum == 0 ? 4 : (54 * ((d[cle] as double) / maximum)).clamp(4.0, 54.0).toDouble()),
                  duration: const Duration(milliseconds: 850),
                  curve: Curves.easeOutCubic,
                  builder: (context, hauteur, child) => Container(
                    width: 15,
                    height: hauteur,
                    decoration: BoxDecoration(color: couleur, borderRadius: BorderRadius.circular(6)),
                  ),
                ))),
                SizedBox(height: 5),
                Text(_jourCourt(d['date'] as DateTime), style: TextStyle(color: _ardoise, fontSize: 9, fontWeight: FontWeight.w700)),
              ],
            ))),
        ])),
      ]);
    }
    return Container(
      padding: const EdgeInsets.all(17),
      decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(21), border: Border.all(color: _ligne)),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Text('Chiffre d’affaires · 7 jours', style: TextStyle(color: _encre, fontSize: 15, fontWeight: FontWeight.w900)),
        SizedBox(height: 4),
        Text('Évolution quotidienne, par devise (sans conversion artificielle).', style: TextStyle(color: _ardoise, fontSize: 10)),
        SizedBox(height: 15),
        ligne('Dollars (USD)', 'usd', 'USD', couleurAccentPalette),
        SizedBox(height: 15),
        ligne('Francs congolais (FC)', 'fc', 'FC', couleurAccentPalette),
      ]),
    );
  }

  Widget _indicateur(String titre, String valeur, IconData icone, Color couleur) {
    return Container(
      padding: const EdgeInsets.all(15),
      decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(18), border: Border.all(color: _ligne)),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Container(width: 34, height: 34,
          decoration: BoxDecoration(color: couleur.withValues(alpha: 0.10), borderRadius: BorderRadius.circular(11)),
          child: Icon(icone, color: couleur, size: 18)),
        SizedBox(height: 12),
        Text(valeur, style: TextStyle(color: _encre, fontSize: 24, fontWeight: FontWeight.w900, letterSpacing: -0.6)),
        SizedBox(height: 3),
        Text(titre, maxLines: 1, overflow: TextOverflow.ellipsis,
          style: TextStyle(color: _ardoise, fontSize: 10, fontWeight: FontWeight.w600)),
      ]),
    );
  }
}

//// ===================== ARTICLES =====================

class ApparenceScreen extends StatelessWidget {
  const ApparenceScreen({super.key});

  @override
  Widget build(BuildContext context) {
    return ValueListenableBuilder<int>(
      valueListenable: paletteBoutiqueIndex,
      builder: (context, selected, child) {
        return Scaffold(
          appBar: AppBar(title: Text('Personnaliser l’apparence')),
          body: ListView(
            padding: const EdgeInsets.all(18),
            children: [
              Text('Choisissez les couleurs de votre boutique',
                style: TextStyle(fontSize: 19, fontWeight: FontWeight.w900)),
              SizedBox(height: 7),
              Text('Votre choix est enregistré automatiquement sur cet appareil.',
                style: TextStyle(fontSize: 12, color: couleurTexteSecondairePalette)),
              SizedBox(height: 18),
              for (var i = 0; i < palettesBoutique.length; i++)
                _cartePalette(context, palettesBoutique[i], i, selected),
              SizedBox(height: 12),
              Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Icon(Icons.info_outline_rounded, size: 17, color: couleurTexteSecondairePalette),
                SizedBox(width: 8),
                Expanded(child: Text('La palette choisie s’applique à l’ensemble de l’interface : écrans, menus, boutons, formulaires, navigation et discussions.',
                  style: TextStyle(fontSize: 11, color: couleurTexteSecondairePalette))),
              ]),
            ],
          ),
        );
      },
    );
  }

  Widget _cartePalette(BuildContext context, PaletteBoutique palette, int index, int selected) {
    final active = selected == index;
    return Card(
      margin: const EdgeInsets.only(bottom: 12),
      elevation: active ? 2 : 0,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(18),
        side: BorderSide(color: active ? palette.principale : couleurBordurePalette, width: active ? 2 : 1),
      ),
      child: InkWell(
        borderRadius: BorderRadius.circular(18),
        onTap: () => choisirPaletteBoutique(index),
        child: Padding(
          padding: const EdgeInsets.all(14),
          child: Row(children: [
            Container(
              width: 82,
              height: 54,
              decoration: BoxDecoration(
                color: palette.fond,
                borderRadius: BorderRadius.circular(12),
                border: Border.all(color: couleurBordurePalette),
              ),
              child: Row(children: [
                Expanded(child: Container(decoration: BoxDecoration(color: palette.principale, borderRadius: const BorderRadius.horizontal(left: Radius.circular(11))))),
                Expanded(child: Container(color: palette.secondaire)),
                Expanded(child: Container(decoration: BoxDecoration(color: palette.barre, borderRadius: const BorderRadius.horizontal(right: Radius.circular(11))))),
              ]),
            ),
            SizedBox(width: 14),
            Expanded(child: Text(palette.nom, style: TextStyle(fontSize: 14, fontWeight: FontWeight.w800))),
            if (active) Icon(Icons.check_circle_rounded, color: palette.principale)
            else Icon(Icons.circle_outlined, color: Color(0xFFB8ADA4)),
          ]),
        ),
      ),
    );
  }
}

class NotificationSettingsScreen extends StatefulWidget {
  const NotificationSettingsScreen({super.key});
  @override
  State<NotificationSettingsScreen> createState() => _NotificationSettingsScreenState();
}

class _NotificationSettingsScreenState extends State<NotificationSettingsScreen> {
  bool actives = false;
  bool charge = true;
  @override
  void initState() {
    super.initState();
    NotificationService.sontActivees().then((v) {
      if (mounted) setState(() { actives = v; charge = false; });
    });
  }
  Future<void> basculer(bool valeur) async {
    try {
      if (valeur) {
        final ok = await NotificationService.activerRappelQuotidien();
        if (!ok) { if (mounted) message(context, 'Autorisation refusée. Autorisez les notifications dans Android.'); return; }
      } else {
        await NotificationService.desactiver();
      }
      if (mounted) setState(() => actives = valeur);
      if (mounted) message(context, valeur ? 'Rappel quotidien programmé à 19 h.' : 'Rappel quotidien désactivé.');
    } catch (_) { if (mounted) message(context, 'Configuration impossible. Vérifiez les autorisations Android.'); }
  }
  Future<void> tester() async {
    try { await NotificationService.testerNotification(); if (mounted) message(context, 'Notification immédiate envoyée.'); }
    catch (_) { if (mounted) message(context, 'Test impossible : vérifiez les autorisations Android.'); }
  }
  Future<void> programmerTest() async {
    try { final n = await NotificationService.testerRappelProgramme(); if (mounted) message(context, 'Test programmé dans une minute. $n notification(s) en attente.'); }
    catch (_) { if (mounted) message(context, 'Programmation impossible. Vérifiez les autorisations Android.'); }
  }
  @override
  Widget build(BuildContext context) => Scaffold(
    backgroundColor: couleurFondPalette,
    appBar: AppBar(title: Text('Notifications')),
    body: charge ? Center(child: CircularProgressIndicator()) : ListView(
      padding: const EdgeInsets.all(18),
      children: [
        carte(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Icon(Icons.notifications_active_rounded, size: 34, color: couleurAccentPalette),
          SizedBox(height: 12),
          Text('Restez informé de votre boutique', style: TextStyle(fontSize: 18, fontWeight: FontWeight.w900, color: couleurTextePalette)),
          SizedBox(height: 6),
          Text('Activez le rappel quotidien pour penser à vérifier les ventes et les niveaux de stock.', style: TextStyle(color: couleurTexteSecondairePalette, fontSize: 12)),
          const Divider(height: 25),
          SwitchListTile(contentPadding: EdgeInsets.zero, value: actives, onChanged: basculer,
            title: Text('Rappel quotidien à 19 h', style: TextStyle(fontWeight: FontWeight.w800)),
            subtitle: Text('Programmation locale sur cet appareil.')),
        ])),
        SizedBox(height: 12),
        carte(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Text('Vérifier le fonctionnement', style: TextStyle(fontSize: 15, fontWeight: FontWeight.w900, color: couleurTextePalette)),
          SizedBox(height: 10),
          SizedBox(width: double.infinity, child: OutlinedButton.icon(onPressed: tester, icon: Icon(Icons.notifications_rounded), label: Text('Envoyer une notification test'))),
          SizedBox(height: 7),
          SizedBox(width: double.infinity, child: TextButton.icon(onPressed: programmerTest, icon: Icon(Icons.schedule_rounded), label: Text('Tester un rappel dans une minute'))),
        ])),
        Padding(padding: EdgeInsets.only(top: 10), child: Text('Important : Android doit autoriser les notifications pour CedjVendo. Les tests réels doivent être confirmés sur le téléphone.', style: TextStyle(color: couleurTexteSecondairePalette, fontSize: 11))),
      ],
    ),
    bottomNavigationBar: navigationBoutique(context, 0),
  );
}

class ArticlesScreen extends StatefulWidget {
  const ArticlesScreen({super.key});

  @override
  State<ArticlesScreen> createState() => _ArticlesScreenState();
}

class _ArticlesScreenState extends State<ArticlesScreen> with CloudDataRefresh<ArticlesScreen> {
  final rechercheCtrl = TextEditingController();
  String recherche = '';

  void ajouter() {
    if (!verifierDroitEcriture(context)) return;
    Navigator.push(context, MaterialPageRoute(builder: (_) => const NouvelArticleScreen()))
        .then((_) { if (mounted) setState(() {}); });
  }

  Future<void> modifier(Map<String, dynamic> produit) async {
    if (!verifierDroitEcriture(context)) return;
    await Navigator.push(context, MaterialPageRoute(builder: (_) => NouvelArticleScreen(produit: produit)));
    if (mounted) setState(() {});
  }

  String _texteSpanExcel(xls.TextSpan span) {
    final texte = StringBuffer(span.text ?? '');
    for (final enfant in span.children ?? const <xls.TextSpan>[]) {
      texte.write(_texteSpanExcel(enfant));
    }
    return texte.toString();
  }

  String _texteCelluleExcel(dynamic cellule) {
    final valeur = cellule?.value;
    if (valeur == null) return '';
    if (valeur is xls.TextCellValue) return _texteSpanExcel(valeur.value).trim();
    if (valeur is xls.IntCellValue) return valeur.value.toString();
    if (valeur is xls.DoubleCellValue) return valeur.value.toString();
    if (valeur is xls.BoolCellValue) return valeur.value ? 'true' : 'false';
    if (valeur is xls.FormulaCellValue) return valeur.formula.toString();
    if (valeur is xls.DateCellValue) return valeur.asDateTimeLocal().toIso8601String();
    if (valeur is xls.DateTimeCellValue) return valeur.asDateTimeLocal().toIso8601String();
    if (valeur is xls.TimeCellValue) return valeur.asDuration().toString();
    return '';
  }

  String _enteteExcel(String valeur) {
    return valeur.toLowerCase().trim()
        .replaceAll('é', 'e').replaceAll('è', 'e').replaceAll('ê', 'e')
        .replaceAll('à', 'a').replaceAll('â', 'a')
        .replaceAll('ô', 'o').replaceAll('ù', 'u').replaceAll('û', 'u')
        .replaceAll('ç', 'c').replaceAll(RegExp(r'[^a-z0-9]'), '');
  }

  double? _nombreExcel(String valeur) => nombreSaisi(valeur);

  int? _entierExcel(String valeur) {
    final nombre = _nombreExcel(valeur);
    if (nombre == null || !nombre.isFinite || nombre < 0 || nombre % 1 != 0) return null;
    return nombre.toInt();
  }

  Future<void> importerExcel() async {
    if (!verifierDroitEcriture(context)) return;
    try {
      final selection = await FilePicker.platform.pickFiles(
        dialogTitle: 'Choisir le fichier Excel des articles',
        type: FileType.custom,
        allowedExtensions: ['xlsx'],
        withData: true,
      );
      if (selection == null || selection.files.isEmpty) return;
      final octets = selection.files.single.bytes;
      if (octets == null) {
        if (mounted) message(context, 'Impossible de lire ce fichier Excel.');
        return;
      }
      final classeur = xls.Excel.decodeBytes(octets);
      if (classeur.tables.isEmpty) {
        if (mounted) message(context, 'Le fichier ne contient aucune feuille Excel.');
        return;
      }
      final alias = <String, List<String>>{
        'nom': ['nom', 'nomdumodele', 'nomdelarticle', 'article', 'modele', 'produit', 'designation', 'designationarticle'],
        'marque': ['marque', 'brand'],
        'reference': ['reference', 'referencearticle', 'ref', 'code'],
        'type': ['type', 'typedarticle', 'categorie', 'categoriearticle', 'category'],
        'modele': ['modele', 'model', 'version', 'taille', 'pointure', 'pointurenumero', 'numero', 'size'],
        'prixUsd': ['prixusd', 'usd', 'prixdollar', 'prixventeusd', 'prixdeventeusd', 'prixdeventeenusd', 'prixenusd'],
        'prixFc': ['prixfc', 'fc', 'cdf', 'prixcdf', 'prixventefc', 'prixdeventefc', 'prixdeventeenfc', 'prixenfc'],
        'coutUsd': ['coutusd', 'achatusd', 'coutdachatusd', 'coutdachatenusd', 'prixdachatusd', 'prixdachatenusd'],
        'coutFc': ['coutfc', 'achatfc', 'coutdachatfc', 'coutdachatenfc', 'prixdachatfc', 'prixdachatenfc'],
        'stock': ['stock', 'stockdisponible', 'quantite', 'quantiteenstock', 'quantitedisponible', 'qte'],
        'seuil': ['seuil', 'alerte', 'seuilalerte'],
      };

      // Les feuilles de couverture peuvent contenir un titre et plusieurs
      // lignes formatées : rechercher les vrais en-têtes dans les 10 premières
      // lignes de chaque feuille, au lieu de choisir la première non vide.
      var feuilleChoisie;
      int? indexEntetes;
      for (final feuille in classeur.tables.values) {
        final limite = min(feuille.rows.length, 10);
        for (var i = 0; i < limite; i++) {
          final candidats = feuille.rows[i]
              .map(_texteCelluleExcel)
              .map(_enteteExcel)
              .toList();
          bool contient(String cle) =>
              candidats.any((entete) => alias[cle]!.contains(entete));
          if (contient('nom') &&
              contient('stock') &&
              (contient('prixUsd') || contient('prixFc'))) {
            feuilleChoisie = feuille;
            indexEntetes = i;
            break;
          }
        }
        if (feuilleChoisie != null) break;
      }
      if (feuilleChoisie == null || indexEntetes == null) {
        if (mounted) {
          message(context, 'Aucune feuille ne contient les en-têtes requis : Nom, Stock et au moins un prix.');
        }
        return;
      }
      final lignes = feuilleChoisie.rows;
      final entetes = lignes[indexEntetes].map(_texteCelluleExcel).map(_enteteExcel).toList();
      final colonnes = <String, int>{};
      for (final entree in alias.entries) {
        final index = entetes.indexWhere((h) => entree.value.contains(h));
        if (index >= 0) colonnes[entree.key] = index;
      }
      if (!colonnes.containsKey('nom') ||
          (!colonnes.containsKey('prixUsd') && !colonnes.containsKey('prixFc')) ||
          !colonnes.containsKey('stock')) {
        if (mounted) message(context, 'En-têtes requis : Nom, Stock et au moins un prix (Prix USD ou Prix FC).');
        return;
      }

      String cellule(List<dynamic> ligne, String cle) {
        final index = colonnes[cle];
        if (index == null || index >= ligne.length) return '';
        return _texteCelluleExcel(ligne[index]);
      }

      final referencesExistantes = stockage.produits
          .map((p) => (p['reference'] ?? '').toString().toUpperCase())
          .where((r) => r.isNotEmpty).toSet();
      final groupes = <String, String>{};
      final variantesExistantes = stockage.produits.map((p) {
        final cle = [
          (p['nom'] ?? '').toString().trim().toLowerCase(),
          (p['marque'] ?? '').toString().trim().toLowerCase(),
          (p['type'] ?? '').toString().trim().toLowerCase(),
          (p['modele'] ?? p['taille'] ?? '').toString().trim().toLowerCase(),
        ];
        return cle.join('|');
      }).toSet();
      final nouveaux = <Map<String, dynamic>>[];
      var ignores = 0;
      final baseId = DateTime.now().microsecondsSinceEpoch;
      final prefixeBoutique = '${stockage.boutiqueLocaleActiveId}_';

      for (var i = indexEntetes + 1; i < lignes.length; i++) {
        final ligne = lignes[i];
        if (ligne.every((cell) => _texteCelluleExcel(cell).isEmpty)) continue;
        final nomArticle = cellule(ligne, 'nom').trim();
        final marqueArticle = cellule(ligne, 'marque').trim();
        final modeleArticle = cellule(ligne, 'modele').trim();
        final stockArticle = _entierExcel(cellule(ligne, 'stock'));
        var usd = _nombreExcel(cellule(ligne, 'prixUsd'));
        var fc = _nombreExcel(cellule(ligne, 'prixFc'));
        if (usd == null && fc != null && stockage.taux > 0) usd = fc / stockage.taux;
        if (fc == null && usd != null && stockage.taux > 0) fc = (usd * stockage.taux).roundToDouble();
        if (nomArticle.isEmpty || stockArticle == null || usd == null || fc == null ||
            !usd.isFinite || !fc.isFinite || usd <= 0 || fc <= 0) {
          ignores++;
          continue;
        }

        final typeBrut = cellule(ligne, 'type').trim().toLowerCase();
        final typeNormalise = typeBrut
            .replaceAll('é', 'e')
            .replaceAll('è', 'e')
            .replaceAll('ê', 'e')
            .replaceAll(' ', '')
            .replaceAll('-', '');
        final typeArticle = switch (typeNormalise) {
          'sac' || 'sacs' || 'bag' || 'bags' => 'Sac',
          'autre' || 'autres' || 'accessoire' || 'accessoires' => 'Autre',
          'babouche' || 'babouches' || 'sandale' || 'sandales' => 'Babouche',
          _ => 'Babouche',
        };
        var referenceArticle = cellule(ligne, 'reference').trim().toUpperCase();
        if (referenceArticle.isEmpty) referenceArticle = 'IMP-${baseId + i}';
        if (referencesExistantes.contains(referenceArticle)) {
          final suffixe = modeleArticle.toUpperCase().replaceAll(RegExp(r'[^A-Z0-9]+'), '-');
          if (suffixe.isEmpty) {
            ignores++;
            continue;
          }
          referenceArticle = '$referenceArticle-$suffixe';
        }
        if (!referencesExistantes.add(referenceArticle)) {
          ignores++;
          continue;
        }

        final cleGroupe = '${nomArticle.toLowerCase()}|${marqueArticle.toLowerCase()}|${typeArticle.toLowerCase()}';
        final cleVariante = '$cleGroupe|${modeleArticle.toLowerCase()}';
        if (!variantesExistantes.add(cleVariante)) {
          ignores++;
          continue;
        }
        final groupeId = groupes.putIfAbsent(cleGroupe, () => 'XLS-${baseId + groupes.length}');
        final coutUsd = _nombreExcel(cellule(ligne, 'coutUsd'));
        final coutFc = _nombreExcel(cellule(ligne, 'coutFc'));
        final seuilArticle = _entierExcel(cellule(ligne, 'seuil')) ?? 3;
        nouveaux.add({
          'id': '${prefixeBoutique}${baseId + i}',
          'boutiqueId': stockage.boutiqueLocaleActiveId,
          'boutiqueNom': stockage.nomBoutiqueLocaleActive,
          'groupeId': groupeId,
          'reference': referenceArticle,
          'nom': nomArticle,
          'marque': marqueArticle,
          'type': typeArticle,
          'modele': modeleArticle,
          'prixUsd': usd,
          'prixFc': fc,
          if (coutUsd != null && coutUsd >= 0) 'coutUsd': coutUsd,
          if (coutFc != null && coutFc >= 0) 'coutFc': coutFc,
          'stock': stockArticle,
          'seuil': seuilArticle,
          'photo': null,
        });
      }

      if (nouveaux.isEmpty) {
        if (mounted) message(context, 'Aucun article importable. Vérifie les colonnes et les prix du fichier.');
        return;
      }
      stockage.produits.addAll(nouveaux);
      try {
        await stockage.sauver();
      } catch (_) {
        stockage.produits.removeWhere((p) =>
            nouveaux.any((n) => n['id'] == p['id']));
        if (mounted) message(context, 'Import interrompu : les données précédentes ont été conservées.');
        return;
      }
      if (mounted) {
        setState(() {});
        message(context, '${nouveaux.length} variante(s) importée(s) · $ignores ligne(s) ignorée(s).');
      }
    } catch (_) {
      if (mounted) message(context, 'Lecture Excel impossible. Vérifie que le fichier .xlsx est valide.');
    }
  }

  Future<void> supprimer(Map<String, dynamic> produit) async {
    if (!verifierDroitEcriture(context)) return;
    final id = produit['id']?.toString();
    final libelleHistorique = '${produit['nom']} (${produit['type']})';
    if (id == null || articleADejaEteVendu(id, libelleHistorique, stockage.ventes)) {
      message(context, 'Suppression impossible : cet article possède un historique de ventes.');
      return;
    }
    final confirmer = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text('Supprimer cet article ?'),
        content: Text('L’article « ${produit['nom']} » sera retiré du catalogue.'),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx, false), child: Text('Garder')),
          ElevatedButton(onPressed: () => Navigator.pop(ctx, true), child: Text('Supprimer')),
        ],
      ),
    );
    if (confirmer != true || !mounted) return;
    final index = stockage.produits.indexWhere((p) => p['id']?.toString() == id);
    if (index < 0) return;
    final retire = stockage.produits.removeAt(index);
    try {
      await stockage.sauver();
    } catch (_) {
      stockage.produits.insert(index, retire);
      if (mounted) message(context, 'Suppression impossible : les données n’ont pas pu être sauvegardées.');
      return;
    }
    if (mounted) setState(() {});
  }

  @override
  void dispose() {
    rechercheCtrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final tous = stockage.produits;
    final groupes = <String, List<Map<String, dynamic>>>{};
    for (final p in tous) {
      final groupeId = (p['groupeId'] ?? p['id']).toString();
      groupes.putIfAbsent(groupeId, () => <Map<String, dynamic>>[]).add(p);
    }
    final termeRecherche = recherche.trim().toLowerCase();
    final liste = groupes.values.where((variantes) {
      if (termeRecherche.isEmpty) return true;
      return variantes.any((p) =>
          ['nom', 'marque', 'reference', 'type', 'taille', 'couleur']
              .any((cle) => (p[cle] ?? '').toString().toLowerCase().contains(termeRecherche)));
    }).toList();
    final valeurStock = tous.fold<double>(0, (s, p) =>
        s + ((p['stock'] as num).toDouble() *
            (p['prixUsd'] as num).toDouble()));
    final alertes = tous.where((p) =>
        (p['stock'] as num).toInt() <= (p['seuil'] as num).toInt()).length;

    return Scaffold(
      backgroundColor: couleurFondPalette,
      appBar: AppBar(
        title: Text('Catalogue · ${stockage.nomBoutiqueLocaleActive}'),
        actions: [
          IconButton(
            tooltip: 'Importer depuis Excel',
            onPressed: estInviteLectureSeule ? null : importerExcel,
            icon: Icon(Icons.file_upload_outlined),
          ),
        ],
      ),
      floatingActionButton: FloatingActionButton.extended(
        backgroundColor: couleurAccentPalette,
        foregroundColor: couleurTextePalette,
        elevation: 4,
        onPressed: estInviteLectureSeule ? null : ajouter,
        icon: Icon(Icons.add_rounded),
        label: Text('Nouvel article', style: TextStyle(fontWeight: FontWeight.w800)),
      ),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(18, 18, 18, 100),
        children: [
          Container(
            padding: const EdgeInsets.all(19),
            decoration: BoxDecoration(
              gradient: LinearGradient(
                colors: [couleurAccentPalette, couleurAccentFoncePalette],
                begin: Alignment.topLeft, end: Alignment.bottomRight,
              ),
              borderRadius: BorderRadius.circular(22),
            ),
            child: Row(children: [
              Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text('VOTRE CATALOGUE', style: TextStyle(color: Colors.white70, fontSize: 10, fontWeight: FontWeight.w800, letterSpacing: 1.2)),
                SizedBox(height: 7),
                Text('${groupes.length} modèle(s)', style: TextStyle(color: Colors.white, fontSize: 25, fontWeight: FontWeight.w900)),
                SizedBox(height: 4),
                Text('$alertes en alerte de stock', style: TextStyle(color: Colors.white70, fontSize: 12)),
              ])),
              Container(width: 54, height: 54,
                decoration: BoxDecoration(color: Colors.white.withValues(alpha: 0.10), borderRadius: BorderRadius.circular(17)),
                child: Icon(Icons.inventory_2_rounded, color: couleurAccentPalette, size: 27)),
            ]),
          ),
          SizedBox(height: 16),
          TextField(
            controller: rechercheCtrl,
            onChanged: (v) => setState(() => recherche = v),
            decoration: InputDecoration(
              hintText: 'Rechercher par nom, marque, référence, taille…',
              prefixIcon: Icon(Icons.search_rounded),
              suffixIcon: recherche.isEmpty ? null : IconButton(
                onPressed: () { rechercheCtrl.clear(); setState(() => recherche = ''); },
                icon: Icon(Icons.close_rounded),
              ),
              filled: true, fillColor: Colors.white,
              border: OutlineInputBorder(borderRadius: BorderRadius.circular(16), borderSide: BorderSide(color: couleurBordurePalette)),
              enabledBorder: OutlineInputBorder(borderRadius: BorderRadius.circular(16), borderSide: BorderSide(color: couleurBordurePalette)),
            ),
          ),
          SizedBox(height: 16),
          Row(children: [
            Expanded(child: _indicateur('Modèles', groupes.length.toString(), Icons.widgets_outlined)),
            SizedBox(width: 10),
            Expanded(child: _indicateur('Alertes', alertes.toString(), Icons.warning_amber_rounded, couleur: alertes > 0 ? const Color(0xFFC65353) : const Color(0xFF3D806B))),
            SizedBox(width: 10),
            Expanded(child: _indicateur('Valeur USD', montant(valeurStock, 'USD'), Icons.payments_outlined)),
          ]),
          SizedBox(height: 20),
          Row(children: [
            Expanded(child: Text('Tous les articles', style: TextStyle(color: couleurTextePalette, fontSize: 18, fontWeight: FontWeight.w900))),
            Text('${liste.length} résultat(s)', style: TextStyle(color: couleurTexteSecondairePalette, fontSize: 11, fontWeight: FontWeight.w600)),
          ]),
          SizedBox(height: 9),
          if (tous.isEmpty)
            carte(child: Padding(
              padding: EdgeInsets.symmetric(vertical: 24),
              child: Column(children: [
                Icon(Icons.inventory_2_outlined, size: 42, color: Color(0xFF9AA8B0)),
                SizedBox(height: 10),
                Text('Votre catalogue est encore vide', style: TextStyle(fontWeight: FontWeight.w800, color: couleurTextePalette)),
                SizedBox(height: 5),
                Text('Ajoutez votre premier article pour commencer.', textAlign: TextAlign.center, style: TextStyle(color: couleurTexteSecondairePalette, fontSize: 12)),
              ]),
            ))
          else if (liste.isEmpty)
            carte(child: Text('Aucun article ne correspond à cette recherche.', style: TextStyle(color: couleurTexteSecondairePalette)))
          else
            for (final variantes in liste)
              Builder(builder: (context) {
                final p = variantes.first;
                final stockTotal = variantes.fold<int>(0, (total, v) => total + (v['stock'] as num).toInt());
                return carte(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Row(crossAxisAlignment: CrossAxisAlignment.center, children: [
                    ClipRRect(borderRadius: BorderRadius.circular(15), child: SizedBox(
                      width: 66, height: 66, child: vignette(p, 28))),
                    SizedBox(width: 13),
                    Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                      Text((p['nom'] ?? '').toString(), maxLines: 1, overflow: TextOverflow.ellipsis,
                        style: TextStyle(color: couleurTextePalette, fontSize: 14, fontWeight: FontWeight.w900)),
                      SizedBox(height: 3),
                      Text('${(p['marque'] ?? '').toString().isEmpty ? '' : '${p['marque']} · '}${p['type']}', maxLines: 1, overflow: TextOverflow.ellipsis,
                        style: TextStyle(color: couleurTexteSecondairePalette, fontSize: 11)),
                      SizedBox(height: 7),
                      Wrap(spacing: 6, runSpacing: 5, children: [
                        pastille(_prix(p['prixUsd'], 'USD'), const Color(0xFF3D806B)),
                        pastille('Stock total : $stockTotal', variantes.any((v) => (v['stock'] as num).toInt() <= (v['seuil'] as num).toInt()) ? kRouge : const Color(0xFF3D806B)),
                      ]),
                    ])),
                  ]),
                  const Divider(height: 20),
                  for (final variante in variantes)
                    Padding(
                      padding: const EdgeInsets.symmetric(vertical: 3),
                      child: Row(children: [
                        Expanded(child: Text('${detailsVariante(variante)} · Stock ${variante['stock']} · Réf. ${variante['reference']}', style: TextStyle(color: Color(0xFF6F6259), fontSize: 11, fontWeight: FontWeight.w600))),
                        IconButton(tooltip: 'Modifier cet article', visualDensity: VisualDensity.compact,
                          onPressed: estInviteLectureSeule ? null : () => modifier(variante),
                          icon: Icon(Icons.edit_outlined, color: couleurAccentPalette, size: 18)),
                        IconButton(tooltip: 'Supprimer cet article', visualDensity: VisualDensity.compact,
                          onPressed: estInviteLectureSeule ? null : () => supprimer(variante),
                          icon: Icon(Icons.delete_outline, color: kRouge, size: 18)),
                      ]),
                    ),
                ]));
              }),
        ],
      ),
      bottomNavigationBar: navigationBoutique(context, 1),
    );
  }

  Widget _indicateur(String titre, String valeur, IconData icone, {Color? couleur}) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 13),
      decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(16),
        border: Border.all(color: couleurBordurePalette)),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Icon(icone, size: 17, color: couleur ?? couleurAccentPalette),
        SizedBox(height: 9),
        Text(valeur, maxLines: 1, overflow: TextOverflow.ellipsis,
          style: TextStyle(color: couleurTextePalette, fontSize: 14, fontWeight: FontWeight.w900)),
        SizedBox(height: 3),
        Text(titre, style: TextStyle(color: couleurTexteSecondairePalette, fontSize: 10, fontWeight: FontWeight.w600)),
      ]),
    );
  }
}

class NouvelArticleScreen extends StatefulWidget {
  final Map<String, dynamic>? produit;
  const NouvelArticleScreen({super.key, this.produit});

  @override
  State<NouvelArticleScreen> createState() => _NouvelArticleScreenState();
}

class _NouvelArticleScreenState extends State<NouvelArticleScreen> {
  final reference = TextEditingController();
  final nom = TextEditingController();
  final marque = TextEditingController();
  final modele = TextEditingController();
  final prixUsd = TextEditingController();
  final prixFc = TextEditingController();
  final coutUsd = TextEditingController();
  final coutFc = TextEditingController();
  final stock = TextEditingController(text: '0');
  final seuil = TextEditingController(text: '3');
  String type = 'Autre';
  String devisePrix = 'USD';
  String deviseCout = 'USD';
  String? photo;
  bool enCours = false;

  @override
  void initState() {
    super.initState();
    final p = widget.produit;
    if (p != null) {
      reference.text = (p['reference'] ?? '').toString();
      nom.text = (p['nom'] ?? '').toString();
      marque.text = (p['marque'] ?? '').toString();
      modele.text = (p['modele'] ?? p['taille'] ?? '').toString();
      prixUsd.text = (p['prixUsd'] ?? '').toString();
      prixFc.text = (p['prixFc'] ?? '').toString();
      coutUsd.text = (p['coutUsd'] ?? '').toString();
      coutFc.text = (p['coutFc'] ?? '').toString();
      stock.text = (p['stock'] ?? 0).toString();
      seuil.text = (p['seuil'] ?? 3).toString();
      type = typesArticle.contains(p['type']) ? p['type'] as String : typesArticle.first;
      photo = p['photo'] as String?;
    }
  }

  void convertirPrixSaisi(String valeur) {
    final destination = devisePrix == 'USD' ? prixFc : prixUsd;
    if (valeur.trim().isEmpty) {
      destination.clear();
      return;
    }
    final montantSaisi = nombreSaisi(valeur);
    final taux = stockage.taux;
    if (montantSaisi == null || !montantSaisi.isFinite || montantSaisi < 0 || taux <= 0) {
      destination.clear();
      return;
    }
    if (devisePrix == 'USD') {
      prixFc.text = (montantSaisi * taux).round().toString();
    } else {
      prixUsd.text = (montantSaisi / taux).toStringAsFixed(2);
    }
  }

  void convertirCoutSaisi(String valeur) {
    final destination = deviseCout == 'USD' ? coutFc : coutUsd;
    if (valeur.trim().isEmpty) {
      destination.clear();
      return;
    }
    final montantSaisi = nombreSaisi(valeur);
    final taux = stockage.taux;
    if (montantSaisi == null || !montantSaisi.isFinite || montantSaisi < 0 || taux <= 0) {
      destination.clear();
      return;
    }
    if (deviseCout == 'USD') {
      coutFc.text = (montantSaisi * taux).round().toString();
    } else {
      coutUsd.text = (montantSaisi / taux).toStringAsFixed(2);
    }
  }

  Future<void> prendrePhoto() async {
    try {
      final image = await ImagePicker().pickImage(source: ImageSource.camera, maxWidth: 600, imageQuality: 70);
      if (image == null || !mounted) return;
      final octets = await image.readAsBytes();
      if (!mounted) return;
      setState(() => photo = base64Encode(octets));
    } catch (_) {
      if (mounted) message(context, 'Impossible d’ouvrir l’appareil photo. Vérifie son autorisation puis réessaie.');
    }
  }

  Future<void> enregistrer() async {
    if (!verifierDroitEcriture(context)) return;
    if (enCours) return;
    if (nom.text.trim().isEmpty) {
      message(context, "Donne un nom à l'article.");
      return;
    }
    final usd = nombreSaisi(prixUsd.text);
    final fc = nombreSaisi(prixFc.text);
    final achatUsd = coutUsd.text.trim().isEmpty ? null : nombreSaisi(coutUsd.text);
    final achatFc = coutFc.text.trim().isEmpty ? null : nombreSaisi(coutFc.text);
    final quantiteStock = entierSaisi(stock.text);
    final seuilAlerte = entierSaisi(seuil.text);
    if (usd == null || !usd.isFinite || usd <= 0 || fc == null || !fc.isFinite || fc <= 0) {
      message(context, 'Saisis deux prix valides, strictement supérieurs à zéro.');
      return;
    }
    if ((coutUsd.text.trim().isNotEmpty && (achatUsd == null || !achatUsd.isFinite || achatUsd < 0)) ||
        (coutFc.text.trim().isNotEmpty && (achatFc == null || !achatFc.isFinite || achatFc < 0))) {
      message(context, 'Chaque coût d’achat saisi doit être un nombre positif ou nul.');
      return;
    }
    if (quantiteStock == null || quantiteStock < 0 || seuilAlerte == null || seuilAlerte < 0) {
      message(context, 'Le stock et le seuil doivent être des nombres entiers positifs ou nuls.');
      return;
    }
    final id = widget.produit?['id']?.toString() ??
        '${stockage.boutiqueLocaleActiveId}_${DateTime.now().microsecondsSinceEpoch}';
    var ref = reference.text.trim().toUpperCase();
    if (ref.isEmpty) {
      ref = 'ART-${id.substring(id.length - 5)}';
    }
    if (stockage.produits.any((p) => (p['reference'] ?? '') == ref && p['id']?.toString() != id)) {
      message(context, 'La référence $ref existe déjà. Choisis-en une autre.');
      return;
    }
    final groupeId = widget.produit?['groupeId']?.toString() ?? id;
    final article = <String, dynamic>{
      'id': id,
      'boutiqueId': stockage.boutiqueLocaleActiveId,
      'boutiqueNom': stockage.nomBoutiqueLocaleActive,
      'groupeId': groupeId,
      'reference': ref,
      'nom': nom.text.trim(),
      'marque': marque.text.trim(),
      'modele': modele.text.trim(),
      'type': type,
      'prixUsd': usd,
      'prixFc': fc,
      if (achatUsd != null) 'coutUsd': achatUsd,
      if (achatFc != null) 'coutFc': achatFc,
      'stock': quantiteStock,
      'seuil': seuilAlerte,
      'photo': photo,
    };
    if (enCours) return;
    final membresDuGroupe = widget.produit == null
        ? <Map<String, dynamic>>[]
        : stockage.produits.where((p) =>
            (p['groupeId'] ?? p['id']).toString() == groupeId).toList();
    final anciensMembres = membresDuGroupe
        .map((p) => MapEntry(p, Map<String, dynamic>.from(p))).toList();
    final idsAjoutes = <String>[];
    if (widget.produit != null) {
      widget.produit!
        ..clear()
        ..addAll(article);
      final champsCommuns = <String, dynamic>{
        'nom': nom.text.trim(),
        'marque': marque.text.trim(),
        'type': type,
        'modele': modele.text.trim(),
        'prixUsd': usd,
        'prixFc': fc,
        'seuil': seuilAlerte,
        'photo': photo,
      };
      for (final champ in ['coutUsd', 'coutFc']) {
        for (final membre in membresDuGroupe) {
          membre.remove(champ);
        }
      }
      if (achatUsd != null) champsCommuns['coutUsd'] = achatUsd;
      if (achatFc != null) champsCommuns['coutFc'] = achatFc;
      for (final membre in membresDuGroupe) {
        if (identical(membre, widget.produit)) continue;
        membre.addAll(champsCommuns);
      }
    } else {
      stockage.produits.add(article);
    }
    setState(() => enCours = true);
    try {
      await stockage.sauver();
    } catch (_) {
      stockage.produits.removeWhere((p) => idsAjoutes.contains(p['id']?.toString()));
      if (widget.produit == null) {
        stockage.produits.removeWhere((p) => p['id']?.toString() == id);
      } else {
        for (final ancien in anciensMembres) {
          ancien.key
            ..clear()
            ..addAll(ancien.value);
        }
      }
      if (mounted) {
        setState(() => enCours = false);
        message(context, 'Impossible d’enregistrer cet article. Réessaie.');
      }
      return;
    }
    if (mounted) Navigator.pop(context);
  }

  Widget _champ(TextEditingController c, String libelle, {TextInputType? clavier}) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 12),
      child: TextField(
        controller: c,
        keyboardType: clavier,
        decoration: InputDecoration(labelText: libelle),
      ),
    );
  }

  @override
  void dispose() {
    reference.dispose();
    nom.dispose();
    marque.dispose();
    modele.dispose();
    prixUsd.dispose();
    prixFc.dispose();
    coutUsd.dispose();
    coutFc.dispose();
    stock.dispose();
    seuil.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final edition = widget.produit != null;
    return Scaffold(
      backgroundColor: couleurFondPalette,
      appBar: AppBar(title: Text(edition ? 'Modifier l’article' : 'Créer un article')),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(18, 18, 18, 30),
        children: [
          Container(
            padding: const EdgeInsets.all(19),
            decoration: BoxDecoration(
              gradient: LinearGradient(colors: [couleurAccentPalette, couleurAccentFoncePalette],
                begin: Alignment.topLeft, end: Alignment.bottomRight),
              borderRadius: BorderRadius.circular(22),
            ),
            child: Row(children: [
              Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text(edition ? 'MISE À JOUR DU CATALOGUE' : 'NOUVEAU DANS LA BOUTIQUE',
                  style: TextStyle(color: Colors.white70, fontSize: 9, fontWeight: FontWeight.w800, letterSpacing: 1.1)),
                SizedBox(height: 8),
                Text(edition ? 'Modifier la fiche' : 'Ajouter un article',
                  style: TextStyle(color: Colors.white, fontSize: 21, fontWeight: FontWeight.w900)),
                SizedBox(height: 4),
                Text('Renseignez les détails, les prix et les quantités.',
                  style: TextStyle(color: Colors.white70, fontSize: 11)),
              ])),
              Icon(Icons.edit_note_rounded, color: couleurAccentPalette, size: 38),
            ]),
          ),
          SizedBox(height: 16),
          _sectionForm('02', 'Informations générales'),
          carte(child: Column(children: [
            _champ(nom, 'Nom de l’article *'),
            _champ(marque, 'Marque (facultative)'),
            _champ(modele, 'Modèle (facultatif)'),
            Padding(padding: EdgeInsets.only(bottom: 4), child: Align(alignment: Alignment.centerLeft, child: Text('Exemples : téléphone, batterie, casque, produit pharmaceutique. Le modèle sert à préciser la version ou la référence de l’article.', style: TextStyle(color: couleurTexteSecondairePalette, fontSize: 11)))),
          ])),
          _sectionForm('03', 'Prix de vente et coût d’achat'),
          carte(child: Column(children: [
            if (stockage.taux > 0) ...[
              SegmentedButton<String>(
                segments: const [ButtonSegment(value: 'USD', label: Text('Saisir en USD')), ButtonSegment(value: 'FC', label: Text('Saisir en FC'))],
                selected: {devisePrix},
                onSelectionChanged: (v) => setState(() => devisePrix = v.first),
              ),
              SizedBox(height: 10),
              TextField(
                controller: devisePrix == 'USD' ? prixUsd : prixFc,
                keyboardType: const TextInputType.numberWithOptions(decimal: true),
                decoration: InputDecoration(
                  labelText: devisePrix == 'USD' ? 'Prix de vente (USD)' : 'Prix de vente (FC)',
                  helperText: 'Conversion automatique au taux de ${stockage.taux.toStringAsFixed(0)} FC pour 1 USD.',
                ),
                onChanged: convertirPrixSaisi,
              ),
            ] else ...[
              _champ(prixUsd, 'Prix en dollars US (USD)', clavier: const TextInputType.numberWithOptions(decimal: true)),
              _champ(prixFc, 'Prix en francs congolais (FC)', clavier: const TextInputType.numberWithOptions(decimal: true)),
              Padding(
                padding: EdgeInsets.only(bottom: 10),
                child: Align(alignment: Alignment.centerLeft, child: Text('Pour activer la conversion automatique, enregistre d’abord le taux USD/FC dans les paramètres de la boutique.', style: TextStyle(color: couleurAccentFoncePalette, fontSize: 10))),
              ),
            ],
            const Divider(height: 22),
            if (stockage.taux > 0) ...[
              SegmentedButton<String>(
                segments: const [
                  ButtonSegment(value: 'USD', label: Text('Coût en USD')),
                  ButtonSegment(value: 'FC', label: Text('Coût en FC')),
                ],
                selected: {deviseCout},
                onSelectionChanged: (v) => setState(() => deviseCout = v.first),
              ),
              SizedBox(height: 10),
              TextField(
                controller: deviseCout == 'USD' ? coutUsd : coutFc,
                keyboardType: const TextInputType.numberWithOptions(decimal: true),
                decoration: InputDecoration(
                  labelText: deviseCout == 'USD' ? 'Coût d’achat (USD)' : 'Coût d’achat (FC)',
                  helperText: 'Conversion automatique au taux de ${stockage.taux.toStringAsFixed(0)} FC pour 1 USD.',
                ),
                onChanged: convertirCoutSaisi,
              ),
            ] else ...[
              _champ(coutUsd, 'Coût d’achat en dollars (USD)', clavier: const TextInputType.numberWithOptions(decimal: true)),
              _champ(coutFc, 'Coût d’achat en francs (FC)', clavier: const TextInputType.numberWithOptions(decimal: true)),
              Padding(
                padding: EdgeInsets.only(bottom: 8),
                child: Align(alignment: Alignment.centerLeft, child: Text('Enregistre le taux USD/FC dans les paramètres pour activer la conversion automatique.',
                  style: TextStyle(color: couleurAccentFoncePalette, fontSize: 10))),
              ),
            ],
            Row(children: [
              Icon(Icons.info_outline_rounded, color: couleurTexteSecondairePalette, size: 15),
              SizedBox(width: 6),
              Expanded(child: Text('Les coûts d’achat sont facultatifs, mais nécessaires pour calculer une marge fiable. Laisse vide si le coût est inconnu.',
                style: TextStyle(color: couleurTexteSecondairePalette, fontSize: 10))),
            ]),
          ])),
          _sectionForm('04', 'Gestion des quantités'),
          carte(child: Column(children: [
            _champ(stock, 'Quantité disponible', clavier: TextInputType.number),
            SizedBox(height: 12),
            _champ(seuil, 'Seuil d’alerte de stock', clavier: TextInputType.number),
            SizedBox(height: 5),
            Align(alignment: Alignment.centerLeft, child: Text('Une alerte sera affichée lorsque le stock atteint ou passe sous cette quantité.', style: TextStyle(color: couleurTexteSecondairePalette, fontSize: 10))),
          ])),
          SizedBox(height: 8),
          SizedBox(height: 56, child: ElevatedButton.icon(
            onPressed: enCours ? null : enregistrer,
            icon: enCours
                ? SizedBox(width: 18, height: 18, child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white))
                : Icon(edition ? Icons.save_outlined : Icons.add_circle_outline_rounded),
            label: Text(enCours ? 'Enregistrement…' : (edition ? 'Enregistrer les modifications' : 'Ajouter au catalogue'),
              style: TextStyle(fontSize: 14, fontWeight: FontWeight.w800)),
          )),
        ],
      ),
    );
  }

  Widget _sectionForm(String numero, String titre) {
    return Padding(
      padding: const EdgeInsets.only(left: 2, top: 13, bottom: 2),
      child: Row(children: [
        Container(width: 25, height: 25, alignment: Alignment.center,
          decoration: BoxDecoration(color: couleurAccentPalette.withValues(alpha: 0.18), borderRadius: BorderRadius.circular(8)),
          child: Text(numero, style: TextStyle(color: couleurAccentFoncePalette, fontSize: 11, fontWeight: FontWeight.w900))),
        SizedBox(width: 9),
        Text(titre, style: TextStyle(color: couleurTextePalette, fontSize: 15, fontWeight: FontWeight.w900)),
      ]),
    );
  }
}

// ===================== NOUVELLE VENTE =====================
class VenteScreen extends StatefulWidget {
  const VenteScreen({super.key});

  @override
  State<VenteScreen> createState() => _VenteScreenState();
}

class _VenteScreenState extends State<VenteScreen> with CloudDataRefresh<VenteScreen> {
  String monnaie = 'USD';
  bool enCours = false;
  final vendeur = TextEditingController();
  final client = TextEditingController();
  final telephoneClient = TextEditingController();
  final Map<String, int> panier = {};

  Map<String, dynamic>? _produit(String id) {
    for (final p in stockage.produits) {
      if (p['id']?.toString() == id &&
          (p['boutiqueId'] == null ||
              p['boutiqueId'].toString() == stockage.boutiqueLocaleActiveId)) {
        return p;
      }
    }
    return null;
  }

  double _prix(Map<String, dynamic> p) {
    final valeur = monnaie == 'USD' ? p['prixUsd'] : p['prixFc'];
    return (valeur as num).toDouble();
  }

  double get totalPanier {
    var total = 0.0;
    for (final e in panier.entries) {
      final p = _produit(e.key);
      if (p != null) total += _prix(p) * e.value;
    }
    return total;
  }

  int get quantiteTotale => panier.values.fold(0, (a, b) => a + b);

  void _ajouter(String? id) {
    if (!verifierDroitEcriture(context)) return;
    if (id == null) return;
    final p = _produit(id);
    if (p == null) return;
    final stock = (p['stock'] as num).toInt();
    final deja = panier[id] ?? 0;
    if (stock <= deja) {
      message(context, 'Stock insuffisant pour ajouter cet article.');
      return;
    }
    setState(() => panier[id] = deja + 1);
  }

  void _modifierQuantite(String id, int delta) {
    if (!verifierDroitEcriture(context)) return;
    final p = _produit(id);
    if (p == null) return;
    final nouvelle = (panier[id] ?? 0) + delta;
    if (nouvelle <= 0) {
      setState(() => panier.remove(id));
      return;
    }
    if (nouvelle > (p['stock'] as num).toInt()) {
      message(context, 'La quantité dépasse le stock disponible.');
      return;
    }
    setState(() => panier[id] = nouvelle);
  }

  Future<void> enregistrer() async {
    if (!verifierDroitEcriture(context)) return;
    if (enCours) return;
    if (panier.isEmpty) {
      message(context, 'Ajoute au moins un article au panier.');
      return;
    }

    // Revalider intégralement les lignes juste avant toute mutation.
    final lignes = <Map<String, dynamic>>[];
    final stocksAvant = <String, int>{};
    for (final entree in panier.entries) {
      final p = _produit(entree.key);
      if (p == null) {
        message(context, 'Un article du panier n’existe plus. Actualise le panier.');
        return;
      }
      final stock = (p['stock'] as num).toInt();
      if (entree.value <= 0 || stock < entree.value) {
        message(context, 'Stock insuffisant pour ${p['nom']} : disponible $stock.');
        return;
      }
      final prix = _prix(p);
      final cout = (monnaie == 'USD' ? p['coutUsd'] : p['coutFc']) as num?;
      if (!prix.isFinite || prix <= 0 ||
          (cout != null && (!cout.isFinite || cout < 0))) {
        message(context, 'Prix ou coût invalide pour ${p['nom']}. Corrige sa fiche.');
        return;
      }
      stocksAvant[entree.key] = stock;
      final qte = entree.value;
      final marque = (p['marque'] ?? '').toString().trim();
      final libelle = '${p['nom']}${marque.isEmpty ? '' : ' · $marque'} (${p['type']}) · ${detailsVariante(p)}';
      lignes.add({
        'boutiqueId': stockage.boutiqueLocaleActiveId,
        'boutiqueNom': stockage.nomBoutiqueLocaleActive,
        'produitId': entree.key,
        'produit': libelle,
        'reference': (p['reference'] ?? '').toString(),
        'prixUnitaire': prix,
        if (cout != null) 'coutUnitaire': cout.toDouble(),
        'quantite': qte,
        'montant': prix * qte,
      });
    }

    final dateVente = DateTime.now();
    final idVente = '${stockage.boutiqueLocaleActiveId}_${dateVente.microsecondsSinceEpoch}';
    final total = lignes.fold<double>(0, (s, l) => s + (l['montant'] as num).toDouble());
    final vente = <String, dynamic>{
      'id': idVente,
      'boutiqueId': stockage.boutiqueLocaleActiveId,
      'boutiqueNom': stockage.nomBoutiqueLocaleActive,
      'annulee': false,
      'date': dateVente.toIso8601String(),
      'lignes': lignes,
      'quantite': quantiteTotale,
      'monnaie': monnaie,
      'montant': total,
      'vendeur': vendeur.text.trim().isEmpty ? 'Vendeur' : vendeur.text.trim(),
      'client': client.text.trim(),
      'telephoneClient': telephoneClient.text.trim(),
    };

    setState(() => enCours = true);
    for (final e in panier.entries) {
      final p = _produit(e.key)!;
      p['stock'] = stocksAvant[e.key]! - e.value;
    }
    stockage.ventes.add(vente);
    try {
      await stockage.sauver();
    } catch (_) {
      for (final e in stocksAvant.entries) {
        final p = _produit(e.key);
        if (p != null) p['stock'] = e.value;
      }
      stockage.ventes.remove(vente);
      if (mounted) {
        setState(() => enCours = false);
        message(context, 'Vente non enregistrée : aucun stock n’a été débité. Réessaie.');
      }
      return;
    }

    // La notification est créée par le déclencheur PostgreSQL après
    // l'enregistrement effectif du snapshot cloud. Ainsi, une vente en conflit
    // local n'est jamais annoncée comme déjà synchronisée.

    if (!mounted) return;
    setState(() {
      panier.clear();
      vendeur.clear();
      client.clear();
      telephoneClient.clear();
      enCours = false;
    });
    await _afficherRecu(vente, dateVente);
  }

  Future<void> _afficherRecu(Map<String, dynamic> vente, DateTime dateVente) async {
    final id = vente['id'].toString();
    final numero = id.length > 8 ? id.substring(id.length - 8) : id;
    final devise = vente['monnaie'].toString();
    final dateTexte = '${dateVente.day.toString().padLeft(2, '0')}/${dateVente.month.toString().padLeft(2, '0')}/${dateVente.year} à ${dateVente.hour.toString().padLeft(2, '0')}:${dateVente.minute.toString().padLeft(2, '0')}';
    await showDialog<void>(
      context: context,
      barrierDismissible: false,
      builder: (ctx) => AlertDialog(
        backgroundColor: const Color(0xFFFDFDFC),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(22)),
        title: Row(children: [Icon(Icons.check_circle_rounded, color: Color(0xFF3D806B)), SizedBox(width: 9), Text('Vente confirmée')]),
        content: SizedBox(
          width: double.maxFinite,
          child: SingleChildScrollView(child: Column(mainAxisSize: MainAxisSize.min, children: [
            Text('CEDJVENDO', style: TextStyle(color: couleurTextePalette, fontWeight: FontWeight.w900, letterSpacing: 1)),
            Text((vente['boutiqueNom'] ?? stockage.nomBoutiqueLocaleActive).toString().toUpperCase(),
              style: TextStyle(color: couleurTexteSecondairePalette, fontSize: 10, fontWeight: FontWeight.w800)),
            Text('PREUVE DE VENTE', style: TextStyle(color: couleurTexteSecondairePalette, fontSize: 9)),
            const Divider(height: 20),
            _ligneRecu('Transaction', '#$numero'),
            _ligneRecu('Date', dateTexte),
            for (final l in lignesVente(vente)) ...[
              const Divider(height: 14),
              Align(alignment: Alignment.centerLeft, child: Text(l['produit'].toString(), style: TextStyle(fontWeight: FontWeight.w800, color: couleurTextePalette))),
              if ((l['reference'] ?? '').toString().isNotEmpty)
                _ligneRecu('Réf. ${l['reference']}', '${l['quantite']} × ${montant((l['prixUnitaire'] as num).toDouble(), devise)}'),
              if ((l['reference'] ?? '').toString().isEmpty)
                _ligneRecu('${l['quantite']} × ${montant((l['prixUnitaire'] as num).toDouble(), devise)}', montant((l['montant'] as num).toDouble(), devise)),
              if ((l['reference'] ?? '').toString().isNotEmpty)
                _ligneRecu('Sous-total', montant((l['montant'] as num).toDouble(), devise)),
            ],
            const Divider(height: 20),
            if ((vente['client'] ?? '').toString().isNotEmpty) _ligneRecu('Client', vente['client'].toString()),
            if ((vente['telephoneClient'] ?? '').toString().isNotEmpty) _ligneRecu('Téléphone', vente['telephoneClient'].toString()),
            _ligneRecu('Vendeur', vente['vendeur'].toString()),
            _ligneRecu('TOTAL PAYÉ', montant((vente['montant'] as num).toDouble(), devise)),
            SizedBox(height: 8),
            Text('Merci pour votre confiance !', style: TextStyle(color: Color(0xFF3D806B), fontWeight: FontWeight.w700)),
          ])),
        ),
        actions: [
          Column(mainAxisSize: MainAxisSize.min, children: [
            SizedBox(width: double.infinity, child: ElevatedButton.icon(
              onPressed: () => _envoyerFactureWhatsApp(context, vente, dateVente),
              icon: Icon(Icons.chat_rounded),
              label: Text('Envoyer sur WhatsApp'),
            )),
            SizedBox(height: 8),
            SizedBox(width: double.infinity, child: OutlinedButton.icon(
              onPressed: () => _partagerFactureVente(context, vente, dateVente),
              icon: Icon(Icons.picture_as_pdf_rounded),
              label: Text('Partager le PDF'),
            )),
            SizedBox(height: 8),
            SizedBox(width: double.infinity, child: ElevatedButton(onPressed: () => Navigator.pop(ctx), child: Text('Terminer'))),
          ]),
        ],
      ),
    );
  }

  Widget _ligneRecu(String libelle, String valeur) => Padding(
    padding: const EdgeInsets.symmetric(vertical: 4),
    child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
      Expanded(child: Text(libelle, style: TextStyle(color: couleurTexteSecondairePalette, fontSize: 10))),
      SizedBox(width: 8),
      Flexible(child: Text(valeur, textAlign: TextAlign.end, style: TextStyle(color: couleurTextePalette, fontSize: 10, fontWeight: FontWeight.w700))),
    ]),
  );

  @override
  void dispose() {
    vendeur.dispose();
    client.dispose();
    telephoneClient.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final total = totalPanier;
    return Scaffold(
      backgroundColor: couleurFondPalette,
      appBar: AppBar(title: Text('Vente · ${stockage.nomBoutiqueLocaleActive}')),
      body: ListView(padding: const EdgeInsets.fromLTRB(18, 18, 18, 30), children: [
        Container(
          padding: const EdgeInsets.all(20),
          decoration: BoxDecoration(gradient: LinearGradient(colors: [couleurAccentPalette, couleurAccentFoncePalette]), borderRadius: BorderRadius.circular(22)),
          child: Row(children: [
            Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text('BOUTIQUE : ${stockage.nomBoutiqueLocaleActive.toUpperCase()}', style: TextStyle(color: Colors.white70, fontSize: 10, fontWeight: FontWeight.w800, letterSpacing: 1.0)),
              SizedBox(height: 7),
              Text('Panier de vente', style: TextStyle(color: Colors.white, fontSize: 22, fontWeight: FontWeight.w900)),
              SizedBox(height: 4),
              Text('Regroupe plusieurs articles dans une seule transaction.', style: TextStyle(color: Colors.white70, fontSize: 11)),
            ])),
            Icon(Icons.shopping_basket_rounded, color: couleurAccentPalette, size: 42),
          ]),
        ),
        SizedBox(height: 16),
        if (stockage.produits.isEmpty)
          carte(child: Text('Aucun article au catalogue. Ajoute d’abord des articles.', textAlign: TextAlign.center))
        else ...[
          _titreEtNumero('01', 'Ajouter au panier'),
          carte(child: Column(children: [
            DropdownButtonFormField<String>(
              initialValue: null,
              isExpanded: true,
              decoration: InputDecoration(labelText: 'Choisir un article', prefixIcon: Icon(Icons.inventory_2_outlined)),
              items: stockage.produits.map((p) {
                final id = p['id'].toString();
                final deja = panier[id] ?? 0;
                final disponible = (p['stock'] as num).toInt() - deja;
                return DropdownMenuItem<String>(
                  value: id,
                  enabled: disponible > 0,
                  child: Row(children: [
                    vignette(p, 34),
                    SizedBox(width: 9),
                    Expanded(child: Text('${p['nom']}${(p['marque'] ?? '').toString().isEmpty ? '' : ' · ${p['marque']}'} · ${detailsVariante(p)} · Réf. ${p['reference'] ?? '—'} · Stock $disponible', maxLines: 2, overflow: TextOverflow.ellipsis)),
                  ]),
                );
              }).toList(),
              onChanged: enCours || estInviteLectureSeule ? null : _ajouter,
            ),
            SizedBox(height: 9),
            Row(children: [
              Expanded(child: Text('Devise de la transaction', style: TextStyle(fontWeight: FontWeight.w700, color: couleurTextePalette))),
              SegmentedButton<String>(
                segments: const [ButtonSegment(value: 'USD', label: Text('USD')), ButtonSegment(value: 'FC', label: Text('FC'))],
                selected: {monnaie},
                onSelectionChanged: panier.isEmpty && !enCours ? (v) => setState(() => monnaie = v.first) : null,
              ),
            ]),
            if (panier.isNotEmpty)
              Padding(padding: EdgeInsets.only(top: 7), child: Align(alignment: Alignment.centerLeft, child: Text('La devise est verrouillée tant que le panier contient des articles.', style: TextStyle(color: couleurAccentFoncePalette, fontSize: 10)))),
          ])),
          _titreEtNumero('02', 'Articles sélectionnés · ${panier.length}'),
          if (panier.isEmpty)
            carte(child: Padding(padding: EdgeInsets.all(12), child: Text('Ton panier est vide. Choisis un article ci-dessus.', textAlign: TextAlign.center, style: TextStyle(color: couleurTexteSecondairePalette))))
          else
            for (final e in panier.entries)
              Builder(builder: (context) {
                final p = _produit(e.key)!;
                final prix = _prix(p);
                return carte(child: Row(children: [
                  vignette(p, 23),
                  SizedBox(width: 10),
                  Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                    Text('${p['nom']}${(p['marque'] ?? '').toString().isEmpty ? '' : ' · ${p['marque']}'}', maxLines: 1, overflow: TextOverflow.ellipsis, style: TextStyle(color: couleurTextePalette, fontWeight: FontWeight.w800)),
                    Text('${detailsVariante(p)} · Réf. ${p['reference'] ?? '—'}', style: TextStyle(color: couleurTexteSecondairePalette, fontSize: 10)),
                    Text('${montant(prix, monnaie)} / unité', style: TextStyle(color: couleurTexteSecondairePalette, fontSize: 10)),
                    Text('Sous-total : ${montant(prix * e.value, monnaie)}', style: TextStyle(color: couleurAccentPalette, fontWeight: FontWeight.w900, fontSize: 11)),
                  ])),
                  IconButton(onPressed: enCours || estInviteLectureSeule ? null : () => _modifierQuantite(e.key, -1), icon: Icon(Icons.remove_circle_outline)),
                  Text('${e.value}', style: TextStyle(fontWeight: FontWeight.w900)),
                  IconButton(onPressed: enCours || estInviteLectureSeule || e.value >= (p['stock'] as num).toInt() ? null : () => _modifierQuantite(e.key, 1), icon: Icon(Icons.add_circle_outline)),
                  IconButton(tooltip: 'Retirer', onPressed: enCours || estInviteLectureSeule ? null : () => setState(() => panier.remove(e.key)), icon: Icon(Icons.delete_outline, color: kRouge)),
                ]));
              }),
          _titreEtNumero('03', 'Informations de vente'),
          carte(child: Column(children: [
            TextField(controller: client, textCapitalization: TextCapitalization.words, decoration: InputDecoration(labelText: 'Nom du client (facultatif)', prefixIcon: Icon(Icons.person_add_alt_1_rounded))),
            SizedBox(height: 10),
            TextField(controller: telephoneClient, keyboardType: TextInputType.phone, maxLength: 20, decoration: InputDecoration(labelText: 'Téléphone du client (facultatif)', hintText: '+243…', prefixIcon: Icon(Icons.phone_outlined), counterText: '')),
            SizedBox(height: 10),
            TextField(controller: vendeur, textCapitalization: TextCapitalization.words, decoration: InputDecoration(labelText: 'Nom du vendeur (facultatif)', prefixIcon: Icon(Icons.badge_outlined))),
          ])),
          Container(
            padding: const EdgeInsets.all(20),
            decoration: BoxDecoration(gradient: LinearGradient(colors: [couleurAccentPalette, couleurAccentFoncePalette]), borderRadius: BorderRadius.circular(22)),
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text('RÉCAPITULATIF', style: TextStyle(color: Colors.white70, fontSize: 10, fontWeight: FontWeight.w800, letterSpacing: 1.2)),
              SizedBox(height: 8),
              Row(children: [Expanded(child: Text('Lignes d’articles', style: TextStyle(color: Colors.white70))), Text('${panier.length}', style: TextStyle(color: Colors.white, fontWeight: FontWeight.w800))]),
              Row(children: [Expanded(child: Text('Quantité totale', style: TextStyle(color: Colors.white70))), Text('$quantiteTotale', style: TextStyle(color: Colors.white, fontWeight: FontWeight.w800))]),
              const Divider(color: Colors.white24, height: 20),
              Row(children: [Expanded(child: Text('TOTAL À ENCAISSER', style: TextStyle(color: couleurAccentPalette, fontSize: 10, fontWeight: FontWeight.w900))), Text(montant(total, monnaie), style: TextStyle(color: Colors.white, fontSize: 25, fontWeight: FontWeight.w900))]),
            ]),
          ),
          SizedBox(height: 14),
          SizedBox(height: 56, child: ElevatedButton.icon(
            onPressed: panier.isNotEmpty && !enCours && !estInviteLectureSeule ? enregistrer : null,
            icon: enCours ? SizedBox(width: 18, height: 18, child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white)) : Icon(Icons.check_circle_outline_rounded),
            label: Text(enCours ? 'Enregistrement…' : 'Confirmer la transaction', style: TextStyle(fontSize: 14, fontWeight: FontWeight.w800)),
          )),
        ],
      ]),
      bottomNavigationBar: navigationBoutique(context, 2),
    );
  }

  Widget _titreEtNumero(String numero, String titre) => Padding(
    padding: const EdgeInsets.only(left: 2, bottom: 2, top: 10),
    child: Row(children: [
      Container(width: 25, height: 25, alignment: Alignment.center, decoration: BoxDecoration(color: couleurAccentPalette.withValues(alpha: 0.18), borderRadius: BorderRadius.circular(8)), child: Text(numero, style: TextStyle(color: couleurAccentFoncePalette, fontSize: 11, fontWeight: FontWeight.w900))),
      SizedBox(width: 9),
      Text(titre, style: TextStyle(color: couleurTextePalette, fontSize: 15, fontWeight: FontWeight.w900)),
    ]),
  );
}


Future<void> _partagerFactureVente(
  BuildContext context,
  Map<String, dynamic> vente,
  DateTime date,
) async {
  try {
    final id = (vente['id'] ?? '').toString();
    final numero = id.length > 8 ? id.substring(id.length - 8) : id;
    final devise = (vente['monnaie'] ?? 'USD').toString();
    final lignes = lignesVente(vente);
    final dateTexte = '${date.day.toString().padLeft(2, '0')}/${date.month.toString().padLeft(2, '0')}/${date.year} à ${date.hour.toString().padLeft(2, '0')}:${date.minute.toString().padLeft(2, '0')}';
    final document = pw.Document();
    document.addPage(pw.MultiPage(
      build: (ctx) => [
        pw.Center(child: pw.Text('CEDJVENDO', style: pw.TextStyle(fontSize: 20, fontWeight: pw.FontWeight.bold))),
        pw.SizedBox(height: 4),
        pw.Center(child: pw.Text((vente['boutiqueNom'] ?? 'Boutique').toString().toUpperCase(), style: pw.TextStyle(fontSize: 12, fontWeight: pw.FontWeight.bold))),
        pw.Center(child: pw.Text('FACTURE / PREUVE DE VENTE', style: const pw.TextStyle(fontSize: 10))),
        pw.Divider(),
        pw.Text('Transaction : #$numero'),
        pw.Text('Date : $dateTexte'),
        if ((vente['client'] ?? '').toString().trim().isNotEmpty)
          pw.Text('Client : ${vente['client']}'),
        if ((vente['telephoneClient'] ?? '').toString().trim().isNotEmpty)
          pw.Text('Téléphone : ${vente['telephoneClient']}'),
        pw.Text('Vendeur : ${vente['vendeur'] ?? 'Vendeur'}'),
        if (vente['annulee'] == true)
          pw.Text('STATUT : VENTE ANNULÉE', style: pw.TextStyle(fontWeight: pw.FontWeight.bold)),
        pw.SizedBox(height: 16),
        pw.TableHelper.fromTextArray(
          headers: ['Article', 'Qté', 'Prix unit.', 'Total'],
          data: lignes.map((l) => [
            (l['produit'] ?? '').toString(),
            (l['quantite'] ?? '').toString(),
            montant((l['prixUnitaire'] as num).toDouble(), devise),
            montant((l['montant'] as num).toDouble(), devise),
          ]).toList(),
          headerStyle: pw.TextStyle(fontWeight: pw.FontWeight.bold),
          cellStyle: const pw.TextStyle(fontSize: 9),
          cellAlignment: pw.Alignment.centerLeft,
          headerDecoration: pw.BoxDecoration(color: pdf.PdfColor.fromInt(0xFFEFE7DF)),
        ),
        pw.SizedBox(height: 16),
        pw.Align(
          alignment: pw.Alignment.centerRight,
          child: pw.Text(
            'TOTAL : ${montant((vente['montant'] as num).toDouble(), devise)}',
            style: pw.TextStyle(fontSize: 15, fontWeight: pw.FontWeight.bold),
          ),
        ),
        pw.SizedBox(height: 24),
        pw.Center(child: pw.Text('Merci pour votre confiance !')),
      ],
    ));
    await Printing.sharePdf(
      bytes: await document.save(),
      filename: 'facture_$numero.pdf',
    );
  } catch (e) {
    if (context.mounted) {
      message(context, 'Impossible de préparer la facture PDF. Réessaie.');
    }
  }
}

Future<void> _envoyerFactureWhatsApp(
  BuildContext context,
  Map<String, dynamic> vente,
  DateTime date,
) async {
  final telephoneBrut = (vente['telephoneClient'] ?? '').toString().trim();
  var telephone = telephoneBrut.replaceAll(RegExp(r'[^0-9]'), '');
  if (telephone.startsWith('0')) {
    telephone = '243${telephone.substring(1)}';
  } else if (telephone.length == 9) {
    telephone = '243$telephone';
  }
  if (telephone.length < 10) {
    message(context, 'Ajoute un numéro de téléphone valide avec son indicatif pays pour envoyer la facture.');
    return;
  }
  final id = (vente['id'] ?? '').toString();
  final numero = id.length > 8 ? id.substring(id.length - 8) : id;
  final devise = (vente['monnaie'] ?? 'USD').toString();
  final lignes = lignesVente(vente);
  final details = lignes.map((l) =>
      '• ${l['produit']} : ${l['quantite']} × ${montant((l['prixUnitaire'] as num).toDouble(), devise)} = ${montant((l['montant'] as num).toDouble(), devise)}'
  ).join('\n');
  final dateTexte = '${date.day.toString().padLeft(2, '0')}/${date.month.toString().padLeft(2, '0')}/${date.year}';
  final texte = [
    'Bonjour ${(vente['client'] ?? '').toString().trim()},',
    'Boutique : ${vente['boutiqueNom'] ?? 'Boutique'}',
    'Facture N° #$numero · $dateTexte',
    details,
    'TOTAL : ${montant((vente['montant'] as num).toDouble(), devise)}',
    'Merci pour votre confiance !',
  ].where((v) => v.trim().isNotEmpty).join('\n');
  final uri = Uri.https('wa.me', '/$telephone', {'text': texte});
  try {
    final ouvert = await launchUrl(uri, mode: LaunchMode.externalApplication);
    if (!ouvert && context.mounted) {
      message(context, 'Impossible d’ouvrir WhatsApp. Vérifie que l’application est installée.');
    }
  } catch (_) {
    if (context.mounted) message(context, 'Impossible d’ouvrir WhatsApp sur cet appareil.');
  }
}

Future<void> afficherRecuVente(BuildContext context, Map<String, dynamic> vente) async {
  final date = DateTime.tryParse((vente['date'] ?? '').toString());
  if (date == null) return;
  final id = (vente['id'] ?? '').toString();
  final numero = id.length > 8 ? id.substring(id.length - 8) : id;
  final devise = (vente['monnaie'] ?? 'USD').toString();
  final total = (vente['montant'] as num).toDouble();
  final lignes = lignesVente(vente);
  final qte = (vente['quantite'] as num).toInt();
  final dateTexte = '${date.day.toString().padLeft(2, '0')}/${date.month.toString().padLeft(2, '0')}/${date.year} à ${date.hour.toString().padLeft(2, '0')}:${date.minute.toString().padLeft(2, '0')}';
  await showDialog<void>(
    context: context,
    builder: (ctx) => AlertDialog(
      backgroundColor: const Color(0xFFFDFDFC),
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(22)),
      title: Row(children: [Icon(Icons.receipt_long_rounded, color: couleurAccentPalette), SizedBox(width: 10), Text('Reçu de vente')]),
      content: Container(
        width: double.maxFinite,
        padding: const EdgeInsets.all(15),
        decoration: BoxDecoration(color: couleurFondPalette, borderRadius: BorderRadius.circular(15)),
        child: SingleChildScrollView(
          child: Column(mainAxisSize: MainAxisSize.min, children: [
          Text('CEDJVENDO', style: TextStyle(color: couleurTextePalette, fontSize: 12, fontWeight: FontWeight.w900, letterSpacing: 1.1)),
          Text((vente['boutiqueNom'] ?? 'Boutique').toString().toUpperCase(), style: TextStyle(color: couleurTexteSecondairePalette, fontSize: 10, fontWeight: FontWeight.w800)),
          Text('PREUVE DE VENTE', style: TextStyle(color: couleurTexteSecondairePalette, fontSize: 8, fontWeight: FontWeight.w700)),
          Padding(padding: EdgeInsets.symmetric(vertical: 10), child: Divider()),
          _ligneRecuArchive('N° transaction', '#$numero'),
          _ligneRecuArchive('Date', dateTexte),
          for (final ligne in lignes) ...[
            _ligneRecuArchive(ligne['produit'].toString(), '${ligne['quantite']} × ${montant((ligne['prixUnitaire'] as num).toDouble(), devise)}'),
            _ligneRecuArchive('Sous-total', montant((ligne['montant'] as num).toDouble(), devise)),
          ],
          _ligneRecuArchive('Quantité totale', qte.toString()),
          if ((vente['client'] ?? '').toString().isNotEmpty) _ligneRecuArchive('Client', vente['client'].toString()),
          if ((vente['telephoneClient'] ?? '').toString().isNotEmpty) _ligneRecuArchive('Téléphone', vente['telephoneClient'].toString()),
          _ligneRecuArchive('Vendeur', (vente['vendeur'] ?? 'Vendeur').toString()),
          Padding(padding: EdgeInsets.symmetric(vertical: 9), child: Divider()),
          Row(children: [Expanded(child: Text('TOTAL', style: TextStyle(fontWeight: FontWeight.w900))), Text(montant(total, devise), style: TextStyle(color: couleurAccentPalette, fontSize: 19, fontWeight: FontWeight.w900))]),
          if (vente['annulee'] == true) Padding(padding: EdgeInsets.only(top: 8), child: Text('VENTE ANNULÉE', style: TextStyle(color: kRouge, fontWeight: FontWeight.w900))),
          SizedBox(height: 8),
          Text('Merci pour votre confiance !', style: TextStyle(color: Color(0xFF3D806B), fontSize: 11, fontWeight: FontWeight.w700)),
          ]),
        ),
      ),
      actions: [
        Column(mainAxisSize: MainAxisSize.min, children: [
          SizedBox(width: double.infinity, child: ElevatedButton.icon(
            onPressed: () => _envoyerFactureWhatsApp(context, vente, date),
            icon: Icon(Icons.chat_rounded),
            label: Text('Envoyer sur WhatsApp'),
          )),
          SizedBox(height: 8),
          SizedBox(width: double.infinity, child: OutlinedButton.icon(
            onPressed: () => _partagerFactureVente(context, vente, date),
            icon: Icon(Icons.picture_as_pdf_rounded),
            label: Text('Partager le PDF'),
          )),
          SizedBox(height: 8),
          SizedBox(width: double.infinity, child: ElevatedButton(onPressed: () => Navigator.pop(ctx), child: Text('Fermer'))),
        ]),
      ],
    ),
  );
}

Widget _ligneRecuArchive(String libelle, String valeur) => Padding(
  padding: const EdgeInsets.symmetric(vertical: 4),
  child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
    Expanded(child: Text(libelle, style: TextStyle(color: couleurTexteSecondairePalette, fontSize: 10))),
    SizedBox(width: 8),
    Flexible(child: Text(valeur, textAlign: TextAlign.end, style: TextStyle(color: couleurTextePalette, fontSize: 10, fontWeight: FontWeight.w700))),
  ]),
);

// ===================== STOCK =====================
class StockScreen extends StatefulWidget {
  const StockScreen({super.key});

  @override
  State<StockScreen> createState() => _StockScreenState();
}

class _StockScreenState extends State<StockScreen> with CloudDataRefresh<StockScreen> {
  bool alertesSeulement = false;

  Future<void> transferer(Map<String, dynamic> p) async {
    if (!verifierDroitEcriture(context)) return;
    if (stockage.boutiquesLocales.length < 2) {
      message(context, 'Crée d’abord une deuxième boutique pour transférer du stock.');
      return;
    }
    String? destinationId;
    final qCtrl = TextEditingController(text: '1');
    final resultat = await showDialog<Map<String, dynamic>>(
      context: context,
      builder: (ctx) => StatefulBuilder(builder: (ctx, actualiser) => AlertDialog(
        title: Text('Transférer · ${p['nom']}'),
        content: Column(mainAxisSize: MainAxisSize.min, children: [
          Text('Disponible : ${p['stock']} unité(s) dans ${stockage.nomBoutiqueLocaleActive}.'),
          const SizedBox(height: 12),
          DropdownButtonFormField<String>(
            value: destinationId,
            isExpanded: true,
            decoration: const InputDecoration(labelText: 'Boutique de destination'),
            items: stockage.boutiquesLocales.where((b) => b['id']?.toString() != stockage.boutiqueLocaleActiveId)
              .map((b) => DropdownMenuItem<String>(value: b['id'].toString(), child: Text(b['nom'].toString(), overflow: TextOverflow.ellipsis))).toList(),
            onChanged: (v) => actualiser(() => destinationId = v),
          ),
          const SizedBox(height: 12),
          TextField(controller: qCtrl, keyboardType: TextInputType.number,
            decoration: const InputDecoration(labelText: 'Quantité à transférer')),
        ]),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('Annuler')),
          ElevatedButton(onPressed: () {
            if (destinationId == null) return;
            Navigator.pop(ctx, {'destinationId': destinationId, 'quantite': entierSaisi(qCtrl.text)});
          }, child: const Text('Transférer')),
        ],
      )),
    );
    qCtrl.dispose();
    if (resultat == null) return;
    try {
      await stockage.transfererStock(
        produitId: p['id'].toString(),
        destinationId: resultat['destinationId'].toString(),
        quantite: resultat['quantite'] as int,
      );
      if (mounted) setState(() {});
      if (mounted) message(context, 'Transfert enregistré. Les stocks des deux boutiques ont été actualisés.');
    } catch (e) {
      if (mounted) message(context, e.toString().replaceFirst('ArgumentError: ', ''));
    }
  }

  Future<void> modifierStock(Map<String, dynamic> p) async {
    if (!verifierDroitEcriture(context)) return;
    final c = TextEditingController(text: '${p['stock']}');
    final nouveau = await showDialog<int>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text('Stock · ${p['nom']} · ${detailsVariante(p)}'),
        content: TextField(controller: c, autofocus: true, keyboardType: TextInputType.number,
          decoration: InputDecoration(labelText: 'Nouvelle quantité', prefixIcon: Icon(Icons.inventory_2_outlined))),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx), child: Text('Annuler')),
          ElevatedButton(onPressed: () => Navigator.pop(ctx, entierSaisi(c.text)), child: Text('Enregistrer')),
        ],
      ),
    );
    c.dispose();
    if (nouveau == null) return;
    if (nouveau < 0) {
      if (mounted) message(context, 'Le stock ne peut pas être négatif.');
      return;
    }
    final ancien = (p['stock'] as num).toInt();
    p['stock'] = nouveau;
    try {
      await stockage.sauver();
    } catch (_) {
      p['stock'] = ancien;
      if (mounted) message(context, 'Modification impossible : le stock n’a pas pu être sauvegardé.');
      return;
    }
    if (mounted) setState(() {});
  }

  @override
  Widget build(BuildContext context) {
    final tous = stockage.produits;
    final alertes = tous.where((p) => (p['stock'] as num).toInt() <= (p['seuil'] as num).toInt()).toList();
    final liste = alertesSeulement ? alertes : tous;
    final totalUnites = tous.fold<int>(0, (s, p) => s + (p['stock'] as num).toInt());
    return Scaffold(
      backgroundColor: couleurFondPalette,
      appBar: AppBar(title: Text('Stock · ${stockage.nomBoutiqueLocaleActive}')),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(18, 18, 18, 28),
        children: [
          Container(
            padding: const EdgeInsets.all(20),
            decoration: BoxDecoration(
              gradient: LinearGradient(colors: [couleurAccentPalette, couleurAccentFoncePalette],
                begin: Alignment.topLeft, end: Alignment.bottomRight),
              borderRadius: BorderRadius.circular(22),
            ),
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text('ÉTAT DE L’INVENTAIRE', style: TextStyle(color: Colors.white70, fontSize: 10, fontWeight: FontWeight.w800, letterSpacing: 1.2)),
              SizedBox(height: 14),
              Row(children: [
                Expanded(child: _statStock('Unités disponibles', totalUnites.toString(), Icons.inventory_2_rounded)),
                Container(width: 1, height: 48, color: Colors.white24),
                SizedBox(width: 16),
                Expanded(child: _statStock('Alertes à traiter', alertes.length.toString(), Icons.warning_amber_rounded,
                  accent: alertes.isEmpty ? const Color(0xFF71D5A4) : const Color(0xFFFFC078))),
              ]),
            ]),
          ),
          SizedBox(height: 17),
          Row(children: [
            Expanded(child: Text('Articles en stock', style: TextStyle(color: couleurTextePalette, fontSize: 18, fontWeight: FontWeight.w900))),
            FilterChip(
              selected: alertesSeulement,
              onSelected: (v) => setState(() => alertesSeulement = v),
              label: Text('Alertes seulement'),
              avatar: Icon(Icons.filter_alt_outlined, size: 16),
              selectedColor: couleurAccentDoucePalette,
              side: BorderSide.none,
            ),
          ]),
          SizedBox(height: 8),
          if (tous.isEmpty)
            carte(child: Padding(padding: EdgeInsets.all(18),
              child: Text('Aucun article enregistré. Ajoutez des articles au catalogue pour suivre le stock.', textAlign: TextAlign.center,
                style: TextStyle(color: couleurTexteSecondairePalette))))
          else if (liste.isEmpty)
            carte(child: Padding(padding: EdgeInsets.all(14),
              child: Row(children: [Icon(Icons.check_circle_outline, color: Color(0xFF3D806B)), SizedBox(width: 10),
                Expanded(child: Text('Aucune alerte : tous les articles ont un stock supérieur au seuil.', style: TextStyle(color: Color(0xFF3D806B), fontWeight: FontWeight.w600)))])))
          else
            for (final p in liste)
              _ligneStock(p),
          _historiqueTransferts(),
        ],
      ),
      bottomNavigationBar: navigationBoutique(context, 3),
    );
  }

  Widget _statStock(String titre, String valeur, IconData icone, {Color? accent}) {
    return Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
      Icon(icone, color: accent ?? couleurAccentPalette, size: 20),
      SizedBox(height: 7),
      Text(valeur, style: TextStyle(color: Colors.white, fontSize: 25, fontWeight: FontWeight.w900)),
      Text(titre, style: TextStyle(color: Colors.white70, fontSize: 10, fontWeight: FontWeight.w600)),
    ]);
  }

  Widget _historiqueTransferts() {
    final transferts = (stockage.data['transferts'] is List
      ? (stockage.data['transferts'] as List).whereType<Map>().map((e) => Map<String, dynamic>.from(e)).toList()
      : <Map<String, dynamic>>[]).reversed.take(20).toList();
    return Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
      const SizedBox(height: 18),
      Text('Mouvements entre boutiques', style: TextStyle(color: couleurTextePalette, fontSize: 17, fontWeight: FontWeight.w900)),
      const SizedBox(height: 8),
      if (transferts.isEmpty)
        carte(child: const Text('Aucun transfert enregistré pour cette boutique.', textAlign: TextAlign.center))
      else
        for (final t in transferts)
          carte(child: Row(children: [
            Icon(t['sens'] == 'entrée' ? Icons.call_received_rounded : Icons.call_made_rounded,
              color: t['sens'] == 'entrée' ? const Color(0xFF3D806B) : couleurAccentFoncePalette),
            const SizedBox(width: 10),
            Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text('${t['produit'] ?? 'Article'} · ${t['quantite'] ?? 0} unité(s)',
                style: TextStyle(color: couleurTextePalette, fontWeight: FontWeight.w800, fontSize: 12)),
              Text(t['sens'] == 'entrée'
                ? 'Reçu de ${t['boutiqueSourceNom'] ?? 'une boutique'}'
                : 'Envoyé à ${t['boutiqueDestinationNom'] ?? 'une boutique'}',
                style: TextStyle(color: couleurTexteSecondairePalette, fontSize: 10)),
              if ((t['marque'] ?? '').toString().isNotEmpty || (t['modele'] ?? '').toString().isNotEmpty)
                Text('${t['marque'] ?? ''} ${t['modele'] ?? ''}'.trim(),
                  style: TextStyle(color: couleurTexteSecondairePalette, fontSize: 10)),
            ])),
            const SizedBox(width: 6),
            Text(() {
              final d = DateTime.tryParse((t['date'] ?? '').toString());
              return d == null ? '—' : '${d.day.toString().padLeft(2, '0')}/${d.month.toString().padLeft(2, '0')}/${d.year}';
            }(), style: TextStyle(color: couleurTexteSecondairePalette, fontSize: 10)),
          ])),
    ]);
  }

  Widget _ligneStock(Map<String, dynamic> p) {
    final stock = (p['stock'] as num).toInt();
    final seuil = (p['seuil'] as num).toInt();
    final alerte = stock <= seuil;
    final couleur = alerte ? const Color(0xFFC65353) : const Color(0xFF3D806B);
    final ratio = seuil <= 0 ? (stock > 0 ? 1.0 : 0.0) : (stock / (seuil * 2)).clamp(0.0, 1.0).toDouble();
    return carte(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
      Row(children: [
        Container(width: 44, height: 44, decoration: BoxDecoration(color: couleur.withValues(alpha: 0.10), borderRadius: BorderRadius.circular(14)),
          child: Icon(iconeType(p['type']), color: couleur, size: 22)),
        SizedBox(width: 12),
        Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Text((p['nom'] ?? '').toString(), maxLines: 1, overflow: TextOverflow.ellipsis,
            style: TextStyle(color: couleurTextePalette, fontWeight: FontWeight.w900, fontSize: 14)),
          Text('${detailsVariante(p)} · Réf. ${p['reference'] ?? '—'} · Seuil : $seuil', style: TextStyle(color: couleurTexteSecondairePalette, fontSize: 11)),
        ])),
        Text('$stock', style: TextStyle(color: couleur, fontSize: 24, fontWeight: FontWeight.w900)),
        SizedBox(width: 7),
        IconButton(onPressed: estInviteLectureSeule ? null : () => modifierStock(p), tooltip: 'Ajuster la quantité',
          icon: Icon(Icons.edit_outlined, color: couleurTexteSecondairePalette)),
        IconButton(onPressed: estInviteLectureSeule ? null : () => transferer(p), tooltip: 'Transférer vers une autre boutique',
          icon: Icon(Icons.swap_horiz_rounded, color: couleurAccentPalette)),
      ]),
      SizedBox(height: 12),
      ClipRRect(borderRadius: BorderRadius.circular(8), child: LinearProgressIndicator(
        value: ratio, minHeight: 7, backgroundColor: couleurBordurePalette, color: couleur)),
      SizedBox(height: 7),
      Row(children: [
        Icon(alerte ? Icons.warning_amber_rounded : Icons.check_circle_outline, size: 14, color: couleur),
        SizedBox(width: 5),
        Text(alerte ? 'Réapprovisionnement conseillé' : 'Niveau de stock correct',
          style: TextStyle(color: couleur, fontSize: 10, fontWeight: FontWeight.w700)),
        const Spacer(),
        Text((p['modele'] ?? p['taille'] ?? '').toString(), style: TextStyle(color: Color(0xFF8A969D), fontSize: 10)),
      ]),
    ]));
  }
}

// ===================== RAPPORT (propriétaire, code PIN) =====================

class GestionBoutiquesLocalesPanel extends StatefulWidget {
  const GestionBoutiquesLocalesPanel({super.key});

  @override
  State<GestionBoutiquesLocalesPanel> createState() => _GestionBoutiquesLocalesPanelState();
}

class _GestionBoutiquesLocalesPanelState extends State<GestionBoutiquesLocalesPanel> {
  bool _chargement = false;

  Future<void> _ajouterBoutique() async {
    final controleur = TextEditingController();
    final nom = await showDialog<String>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Ajouter une boutique'),
        content: TextField(
          controller: controleur,
          autofocus: true,
          textCapitalization: TextCapitalization.words,
          decoration: const InputDecoration(labelText: 'Nom de la boutique', hintText: 'Ex. Cedj Téléphones'),
          onSubmitted: (v) => Navigator.pop(ctx, v.trim()),
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('Annuler')),
          ElevatedButton(onPressed: () => Navigator.pop(ctx, controleur.text.trim()), child: const Text('Créer')),
        ],
      ),
    );
    controleur.dispose();
    if (nom == null || nom.trim().isEmpty || !mounted) return;
    setState(() => _chargement = true);
    try {
      await stockage.creerBoutiqueLocale(nom);
      if (mounted) {
        setState(() {});
        message(context, 'Boutique créée. Son stock et son historique sont indépendants.');
      }
    } catch (e) {
      if (mounted) message(context, e.toString().replaceFirst('ArgumentError: ', ''));
    } finally {
      if (mounted) setState(() => _chargement = false);
    }
  }

  Future<void> _changerBoutique(String? id) async {
    if (id == null || id == stockage.boutiqueLocaleActiveId || _chargement) return;
    setState(() => _chargement = true);
    try {
      await stockage.activerBoutiqueLocale(id);
      if (mounted) setState(() {});
    } catch (e) {
      if (mounted) message(context, 'Changement impossible : $e');
    } finally {
      if (mounted) setState(() => _chargement = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final boutiques = stockage.boutiquesLocales;
    final active = stockage.boutiqueLocaleActiveId;
    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(17),
        border: Border.all(color: couleurBordurePalette),
      ),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Row(children: [
          Container(
            width: 38, height: 38,
            decoration: BoxDecoration(color: couleurAccentDoucePalette, borderRadius: BorderRadius.circular(12)),
            child: Icon(Icons.store_mall_directory_outlined, color: couleurAccentFoncePalette),
          ),
          const SizedBox(width: 10),
          Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text('Mes boutiques', style: TextStyle(color: couleurTextePalette, fontSize: 14, fontWeight: FontWeight.w900)),
            Text('${boutiques.length} espace(s) indépendant(s)', style: TextStyle(color: couleurTexteSecondairePalette, fontSize: 10)),
          ])),
          IconButton(
            tooltip: 'Ajouter une boutique',
            onPressed: _chargement ? null : _ajouterBoutique,
            icon: Icon(Icons.add_circle_rounded, color: couleurAccentPalette, size: 27),
          ),
        ]),
        const SizedBox(height: 8),
        DropdownButtonFormField<String>(
          value: boutiques.any((b) => b['id']?.toString() == active) ? active : null,
          isExpanded: true,
          decoration: const InputDecoration(labelText: 'Boutique active', prefixIcon: Icon(Icons.store_outlined)),
          items: boutiques.map((b) => DropdownMenuItem<String>(
            value: b['id'].toString(),
            child: Text((b['nom'] ?? 'Boutique').toString(), overflow: TextOverflow.ellipsis),
          )).toList(),
          onChanged: _chargement ? null : _changerBoutique,
        ),
        const SizedBox(height: 7),
        Text(
          'Chaque boutique possède ses propres articles, ventes, dépenses et taux de change. Les données ne sont pas copiées lors de la création.',
          style: TextStyle(color: couleurTexteSecondairePalette, fontSize: 10, height: 1.35),
        ),
        if (_chargement) const Padding(
          padding: EdgeInsets.only(top: 9),
          child: LinearProgressIndicator(minHeight: 2),
        ),
      ]),
    );
  }
}

class SynchronisationCloudPanel extends StatefulWidget {
  const SynchronisationCloudPanel({super.key});

  @override
  State<SynchronisationCloudPanel> createState() => _SynchronisationCloudPanelState();
}

class _SynchronisationCloudPanelState extends State<SynchronisationCloudPanel> {
  final emailCtrl = TextEditingController();
  final motDePasseCtrl = TextEditingController();
  final boutiqueCtrl = TextEditingController(text: 'CedjVendo');
  final invitationEmailCtrl = TextEditingController();
  String roleInvitation = 'editor';
  List<Map<String, dynamic>> boutiques = [];
  String? boutiqueId;
  bool chargement = false;
  String statut = 'Connecte-toi pour associer cette boutique à tes appareils.';

  bool get estProprietaireBoutique {
    for (final boutique in boutiques) {
      if (boutique['boutique_id']?.toString() == boutiqueId) {
        return boutique['role']?.toString() == 'owner';
      }
    }
    return false;
  }

  bool get peutInviterMembres {
    for (final boutique in boutiques) {
      if (boutique['boutique_id']?.toString() == boutiqueId) {
        final role = boutique['role']?.toString();
        return role == 'owner' || role == 'admin';
      }
    }
    return false;
  }

  @override
  void initState() {
    super.initState();
    if (supabaseInitialisee && CloudSyncService.instance.isSignedIn) {
      _chargerBoutiques();
    }
  }

  Future<void> _executer(Future<void> Function() action) async {
    if (chargement) return;
    setState(() => chargement = true);
    try {
      await action();
    } catch (e) {
      if (mounted) setState(() => statut = 'Opération impossible : ${e.toString()}');
    } finally {
      if (mounted) setState(() => chargement = false);
    }
  }

  Future<void> _inscrire() => _executer(() async {
    await CloudSyncService.instance.inscrire(emailCtrl.text, motDePasseCtrl.text);
    if (!mounted) return;
    if (sessionCloudDisponible()) {
      await _chargerBoutiques();
      setState(() => statut = 'Compte créé et connecté.');
    } else {
      setState(() => statut = 'Vérifie ta boîte mail pour confirmer ton adresse, puis connecte-toi.');
    }
  });

  Future<void> _connecter() => _executer(() async {
    await CloudSyncService.instance.connecter(emailCtrl.text, motDePasseCtrl.text);
    await _chargerBoutiques();
    if (mounted) setState(() => statut = 'Connexion réussie.');
  });

  Future<void> _deconnecter() => _executer(() async {
    await CloudSyncService.instance.deconnecter();
    if (mounted) setState(() {
      boutiques = [];
      boutiqueId = null;
      statut = 'Déconnecté. Les données locales restent sur ce téléphone.';
    });
  });

  Future<void> _chargerBoutiques() async {
    final resultat = await CloudSyncService.instance.mesBoutiques();
    if (!mounted) return;
    final boutiqueLocale = stockage.data['_cloudBoutiqueId']?.toString();
    setState(() {
      boutiques = resultat;
      final selectionConservee = resultat.any(
        (b) => b['boutique_id']?.toString() == boutiqueId,
      );
      final selectionLocaleExiste = resultat.any(
        (b) => b['boutique_id']?.toString() == boutiqueLocale,
      );
      if (resultat.isEmpty) {
        boutiqueId = null;
      } else if (!selectionConservee) {
        boutiqueId = selectionLocaleExiste
            ? boutiqueLocale
            : resultat.first['boutique_id']?.toString();
      }
    });
    final selection = boutiques.firstWhere(
      (b) => b['boutique_id']?.toString() == boutiqueId,
      orElse: () => <String, dynamic>{},
    );
    final nouvelleBoutiqueId = selection['boutique_id']?.toString();
    final ancienneBoutiqueId = stockage.data['_cloudBoutiqueId']?.toString();
    if (nouvelleBoutiqueId != ancienneBoutiqueId) {
      await CloudAutoSync.reinitialiserPourChangementBoutique();
      stockage.data.remove('_cloudVersion');
    }
    if (selection.isNotEmpty) {
      // Ne jamais associer les données locales à une autre boutique avant
      // une importation explicite : cela évite d'écraser son stock par erreur.
      stockage.data['_cloudRole'] = selection['role'];
      if (stockage.data['_cloudBoutiqueId']?.toString() != nouvelleBoutiqueId) {
        stockage.data.remove('_cloudBoutiqueId');
        stockage.data.remove('_cloudVersion');
      }
    } else {
      stockage.data.remove('_cloudRole');
      stockage.data.remove('_cloudBoutiqueId');
      stockage.data.remove('_cloudVersion');
    }
    await stockage.sauver(synchroniserCloud: false);
    activerEcouteCloudGlobal?.call();
  }

  Future<void> _creerBoutique() => _executer(() async {
    final premiereBoutique = boutiques.isEmpty;
    final id = await CloudSyncService.instance.creerBoutique(boutiqueCtrl.text);
    final distant = await CloudSyncService.instance.lireInstantane(id);

    // Seule la toute première boutique peut récupérer les données historiques
    // du téléphone. Les suivantes restent vides et totalement indépendantes.
    if (premiereBoutique) {
      final ecriture = await CloudSyncService.instance.enregistrerInstantane(
        boutiqueId: id,
        donnees: Map<String, dynamic>.from(stockage.data),
        versionAttendue: distant.version,
      );
      if (!ecriture.saved) {
        throw StateError('Conflit inattendu lors de la création de la boutique.');
      }
      stockage.data['_cloudBoutiqueId'] = id;
      stockage.data['_cloudVersion'] = ecriture.version;
      await stockage.sauver(synchroniserCloud: false);
    }

    await _chargerBoutiques();
    if (mounted) setState(() {
      boutiqueId = id;
      statut = premiereBoutique
          ? 'Boutique créée. Les données historiques de ce téléphone ont été copiées dans le cloud.'
          : 'Nouvelle boutique créée avec un stock vide. Ses données sont indépendantes des autres boutiques ; importe-la avant de l’utiliser sur cet appareil.';
    });
  });

  Future<void> _inviterMembre() => _executer(() async {
    final id = boutiqueId;
    final email = invitationEmailCtrl.text.trim();
    if (id == null) throw StateError('Sélectionne d’abord la boutique à partager.');
    if (!RegExp(r'^[^@\s]+@[^@\s]+\.[^@\s]+$').hasMatch(email)) {
      throw ArgumentError('Saisis une adresse e-mail valide.');
    }
    await CloudSyncService.instance.inviterMembre(boutiqueId: id, email: email, role: roleInvitation);
    invitationEmailCtrl.clear();
    if (mounted) setState(() => statut = 'Membre ajouté avec succès : $email. Aucun e-mail n’a été envoyé. Le membre peut maintenant se connecter sur son téléphone.');
    await _chargerBoutiques();
  });

  Future<void> _administrerMembres() async {
    final id = boutiqueId;
    if (id == null || !estProprietaireBoutique) return;
    var membres = await CloudSyncService.instance.listerMembresBoutique(id);
    if (!mounted) return;
    await showDialog<void>(
      context: context,
      builder: (dialogContext) => StatefulBuilder(
        builder: (contextDialog, rafraichir) => AlertDialog(
          title: const Text('Administration des membres'),
          content: SizedBox(
            width: double.maxFinite,
            child: membres.isEmpty
                ? const Text('Aucun membre trouvé.')
                : ListView.separated(
                    shrinkWrap: true,
                    itemCount: membres.length,
                    separatorBuilder: (_, __) => const Divider(height: 12),
                    itemBuilder: (contextItem, index) {
                      final membre = membres[index];
                      final role = membre['role']?.toString() ?? 'viewer';
                      final protege = role == 'owner' || role == 'admin';
                      final email = membre['email']?.toString().isNotEmpty == true
                          ? membre['email'].toString()
                          : 'Compte ' + membre['user_id'].toString();
                      return Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(email, style: const TextStyle(fontWeight: FontWeight.w700)),
                          if (protege)
                            Padding(
                              padding: const EdgeInsets.only(top: 5),
                              child: Text(role == 'owner' ? 'Propriétaire' : 'Administrateur',
                                  style: TextStyle(color: couleurTexteSecondairePalette, fontSize: 12)),
                            )
                          else
                            Row(
                              children: [
                                Expanded(
                                  child: DropdownButton<String>(
                                    isExpanded: true,
                                    value: role == 'editor' ? 'editor' : 'viewer',
                                    items: const [
                                      DropdownMenuItem(value: 'editor', child: Text('Éditeur')),
                                      DropdownMenuItem(value: 'viewer', child: Text('Lecteur')),
                                    ],
                                    onChanged: chargement ? null : (nouveauRole) async {
                                      if (nouveauRole == null || nouveauRole == role) return;
                                      try {
                                        await CloudSyncService.instance.modifierRoleMembre(
                                          boutiqueId: id,
                                          utilisateurId: membre['user_id'].toString(),
                                          role: nouveauRole,
                                        );
                                        final actualises = await CloudSyncService.instance.listerMembresBoutique(id);
                                        rafraichir(() => membres = actualises);
                                        if (mounted) setState(() => statut = 'Autorisation de ' + email + ' modifiée.');
                                      } catch (e) {
                                        if (mounted) setState(() => statut = 'Modification impossible : ' + e.toString());
                                      }
                                    },
                                  ),
                                ),
                                IconButton(
                                  tooltip: 'Retirer ce membre',
                                  icon: const Icon(Icons.person_remove_alt_1, color: Colors.red),
                                  onPressed: chargement ? null : () async {
                                    final confirmer = await showDialog<bool>(
                                      context: contextDialog,
                                      builder: (ctx) => AlertDialog(
                                        title: const Text('Retirer ce membre ?'),
                                        content: Text(email + ' ne pourra plus accéder à cette boutique. Son compte restera intact.'),
                                        actions: [
                                          TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('Annuler')),
                                          TextButton(onPressed: () => Navigator.pop(ctx, true), child: const Text('Retirer')),
                                        ],
                                      ),
                                    );
                                    if (confirmer != true) return;
                                    try {
                                      await CloudSyncService.instance.retirerMembre(
                                        boutiqueId: id,
                                        utilisateurId: membre['user_id'].toString(),
                                      );
                                      final actualises = await CloudSyncService.instance.listerMembresBoutique(id);
                                      rafraichir(() => membres = actualises);
                                      if (mounted) setState(() => statut = email + ' a été retiré de la boutique.');
                                    } catch (e) {
                                      if (mounted) setState(() => statut = 'Suppression impossible : ' + e.toString());
                                    }
                                  },
                                ),
                              ],
                            ),
                        ],
                      );
                    },
                  ),
          ),
          actions: [
            TextButton(onPressed: () => Navigator.pop(dialogContext), child: const Text('Fermer')),
          ],
        ),
      ),
    );
  }

  Future<void> _envoyer() => _executer(() async {
    if (!verifierDroitEcriture(context)) return;
    final id = boutiqueId;
    final version = stockage.data['_cloudVersion'];
    if (id == null || version is! num) {
      throw StateError('Sélectionne une boutique et récupère d’abord sa version cloud.');
    }
    if (stockage.data['_cloudBoutiqueId'] != id) {
      throw StateError('Cette boutique n’est pas encore associée aux données locales. Utilise d’abord Importer.');
    }
    final resultat = await CloudSyncService.instance.enregistrerInstantane(
      boutiqueId: id,
      donnees: Map<String, dynamic>.from(stockage.data),
      versionAttendue: version.toInt(),
    );
    if (!resultat.saved) {
      setState(() => statut = 'Conflit détecté : une autre personne a modifié la boutique. Aucune donnée n’a été écrasée. Importe la version distante après vérification.');
      return;
    }
    stockage.data['_cloudVersion'] = resultat.version;
    await stockage.sauver(synchroniserCloud: false);
    if (mounted) setState(() => statut = 'Synchronisation envoyée. Version cloud ${resultat.version}.');
  });

  Future<void> _importer() => _executer(() async {
    // Importer est une lecture du cloud : un invité doit pouvoir charger
    // les données sur un nouvel appareil sans pouvoir les modifier ensuite.
    final id = boutiqueId;
    if (id == null) throw StateError('Choisis une boutique.');
    final confirmer = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text('Importer les données cloud ?'),
        content: Text('Cette opération remplace toutes les données locales par la version cloud. Les ventes ou modifications locales non synchronisées peuvent être perdues. Exporte une sauvegarde locale avant de continuer si tu veux les conserver. Une copie automatique sera également tentée.'),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx, false), child: Text('Annuler')),
          ElevatedButton(onPressed: () => Navigator.pop(ctx, true), child: Text('Importer')),
        ],
      ),
    );
    if (confirmer != true || !mounted) return;
    if (!CloudAutoSync.commencerImportationManuelle()) {
      throw StateError('Une synchronisation est déjà en cours. Attends quelques secondes puis réessaie.');
    }
    try {
      final distant = await CloudSyncService.instance.lireInstantane(id);
      if (stockage.data['_cloudBoutiqueId']?.toString() != id || boutiqueId != id) {
        throw StateError('La boutique sélectionnée a changé. Aucune donnée locale n’a été remplacée.');
      }
      if (distant.remoteData == null || !sauvegardeValide(distant.remoteData)) {
        throw StateError('Les données distantes ne passent pas la validation. Les données locales sont intactes.');
      }
      final avant = jsonDecode(jsonEncode(stockage.data)) as Map<String, dynamic>;
      final donneesImportees = Map<String, dynamic>.from(distant.remoteData!);
      // Le PIN appartient à chaque téléphone : l'import cloud ne doit jamais
      // remplacer ni réinitialiser un verrouillage local déjà configuré.
      final pinLocalConfigure = stockage.data['pinHash'] is String &&
          stockage.data['pinSalt'] is String;
      if (pinLocalConfigure) {
        for (final cle in ['pinHash', 'pinSalt', 'pinInitial']) {
          if (stockage.data.containsKey(cle)) {
            donneesImportees[cle] = stockage.data[cle];
          }
        }
      }
      final membreSelectionne = boutiques.firstWhere(
        (b) => b['boutique_id']?.toString() == id,
        orElse: () => <String, dynamic>{},
      );
      stockage._etiqueterDonneesBoutique(donneesImportees, stockage.boutiqueLocaleActiveId!);
      stockage.data = donneesImportees
        ..['_cloudBoutiqueId'] = id
        ..['_cloudVersion'] = distant.version
        ..['_cloudRole'] = membreSelectionne['role'] ?? stockage.data['_cloudRole'] ?? 'viewer';
      try {
        if (pinLocalConfigure) {
          await stockage.sauver(synchroniserCloud: false);
        } else {
          // Sur un nouvel appareil, créer un PIN initial connu et obliger
          // l'utilisateur à le remplacer avant d'ouvrir les rapports.
          await stockage.definirPin('1234', initial: true);
        }
      } catch (_) {
        stockage.data = avant;
        rethrow;
      }
      await CloudAutoSync.confirmerImportation();
      if (mounted) {
        setState(() => statut = pinLocalConfigure
            ? 'Importation terminée. Version cloud ${distant.version}. Ton code PIN local est conservé.'
            : 'Importation terminée. Version cloud ${distant.version}. Code initial : 1234. Change-le avant d’ouvrir les rapports.');
      }
    } finally {
      CloudAutoSync.terminerImportationManuelle();
    }
  });

  @override
  void dispose() {
    emailCtrl.dispose();
    motDePasseCtrl.dispose();
    boutiqueCtrl.dispose();
    invitationEmailCtrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    if (!supabaseInitialisee) {
      return carte(child: Text('Service cloud momentanément indisponible. La gestion locale continue de fonctionner.'));
    }
    final connecte = sessionCloudDisponible();
    return carte(child: Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(children: [
          Icon(Icons.cloud_sync_rounded, color: couleurAccentFoncePalette, size: 25),
          SizedBox(width: 10),
          Expanded(child: Text('Synchronisation entre appareils', style: TextStyle(color: couleurTextePalette, fontWeight: FontWeight.w900, fontSize: 14))),
          if (connecte) pastille('Connecté', kVert),
        ]),
        SizedBox(height: 7),
        Text(statut, style: TextStyle(color: couleurTexteSecondairePalette, fontSize: 11)),
        SizedBox(height: 12),
        if (!connecte) ...[
          TextField(controller: emailCtrl, keyboardType: TextInputType.emailAddress, decoration: InputDecoration(labelText: 'Adresse e-mail')),
          SizedBox(height: 8),
          TextField(controller: motDePasseCtrl, obscureText: true, decoration: InputDecoration(labelText: 'Mot de passe')),
          SizedBox(height: 10),
          Row(children: [
            Expanded(child: OutlinedButton(onPressed: chargement ? null : _inscrire, child: Text('Créer un compte'))),
            SizedBox(width: 8),
            Expanded(child: ElevatedButton(onPressed: chargement ? null : _connecter, child: Text('Se connecter'))),
          ]),
        ] else ...[
          if (boutiques.isNotEmpty) ...[
            DropdownButtonFormField<String>(
              initialValue: boutiqueId,
              decoration: InputDecoration(labelText: 'Boutique partagée'),
              items: boutiques.map((b) {
                final relation = b['boutiques'];
                final nom = relation is Map ? (relation['name'] ?? 'Boutique').toString() : 'Boutique';
                return DropdownMenuItem(value: b['boutique_id'].toString(), child: Text('$nom · ${b['role']}'));
              }).toList(),
              onChanged: chargement ? null : (v) async {
                if (v == null || v == boutiqueId) return;
                final selection = boutiques.firstWhere(
                  (b) => b['boutique_id']?.toString() == v,
                );
                await CloudAutoSync.reinitialiserPourChangementBoutique();
                stockage.data
                  ..remove('_cloudVersion')
                  ..['_cloudBoutiqueId'] = v
                  ..['_cloudRole'] = selection['role'];
                setState(() {
                  boutiqueId = v;
                  statut = 'Boutique sélectionnée. Importe ses données avant de les modifier.';
                });
                await stockage.sauver(synchroniserCloud: false);
                activerEcouteCloudGlobal?.call();
              },
            ),
            Align(
              alignment: Alignment.centerRight,
              child: TextButton.icon(
                onPressed: chargement ? null : () => _executer(_chargerBoutiques),
                icon: Icon(Icons.refresh_rounded, size: 17),
                label: Text('Actualiser les boutiques'),
              ),
            ),
            if (estProprietaireBoutique) ...[
              SizedBox(height: 12),
              TextField(
                controller: boutiqueCtrl,
                enabled: !chargement,
                decoration: InputDecoration(
                  labelText: 'Nom de la nouvelle boutique',
                  prefixIcon: Icon(Icons.store_mall_directory_outlined),
                ),
              ),
              SizedBox(height: 8),
              SizedBox(
                width: double.infinity,
                child: OutlinedButton.icon(
                  onPressed: chargement ? null : _creerBoutique,
                  icon: Icon(Icons.add_business_rounded),
                  label: Text('Créer une autre boutique'),
                ),
              ),
            ],
          ],
          if (boutiques.isEmpty) ...[
            Container(
              width: double.infinity,
              padding: const EdgeInsets.all(13),
              decoration: BoxDecoration(
                color: couleurAccentDoucePalette,
                borderRadius: BorderRadius.circular(14),
              ),
              child: Text(
                'Aucune boutique associée à ce compte. Crée d’abord la boutique principale. Les données déjà présentes sur ce téléphone seront copiées dans le cloud.',
                style: TextStyle(color: Color(0xFF79512C), fontSize: 11),
              ),
            ),
            SizedBox(height: 9),
            TextField(
              controller: boutiqueCtrl,
              enabled: !chargement,
              decoration: InputDecoration(labelText: 'Nom de la boutique'),
            ),
            SizedBox(height: 8),
            SizedBox(
              width: double.infinity,
              child: ElevatedButton.icon(
                onPressed: chargement ? null : _creerBoutique,
                icon: Icon(Icons.add_business_rounded),
                label: Text('Créer la boutique principale'),
              ),
            ),
          ],
          SizedBox(height: 14),
          Text(
            'Ajouter un membre',
            style: TextStyle(color: couleurTextePalette, fontWeight: FontWeight.w800, fontSize: 13),
          ),
          SizedBox(height: 5),
          Text(
            boutiques.isEmpty
                ? 'Cette partie sera activée dès que la boutique principale sera créée.'
                : peutInviterMembres
                    ? 'Ajoute directement le compte déjà créé sur Supabase. Aucun e-mail ne sera envoyé.'
                    : 'Seul le propriétaire ou un administrateur peut ajouter des membres.',
            style: TextStyle(color: couleurTexteSecondairePalette, fontSize: 10),
          ),
          SizedBox(height: 7),
          TextField(
            controller: invitationEmailCtrl,
            enabled: peutInviterMembres && !chargement,
            keyboardType: TextInputType.emailAddress,
            decoration: InputDecoration(
              labelText: 'Adresse e-mail du deuxième compte',
              prefixIcon: Icon(Icons.person_add_alt_1),
            ),
          ),
          SizedBox(height: 8),
          DropdownButtonFormField<String>(
            initialValue: roleInvitation,
            decoration: InputDecoration(labelText: 'Autorisation du membre'),
            items: const [
              DropdownMenuItem(value: 'editor', child: Text('Éditeur — peut modifier les données')),
              DropdownMenuItem(value: 'viewer', child: Text('Lecteur — consultation seulement')),
            ],
            onChanged: !peutInviterMembres || chargement
                ? null
                : (v) { if (v != null) setState(() => roleInvitation = v); },
          ),
          SizedBox(height: 8),
          SizedBox(
            width: double.infinity,
            child: ElevatedButton.icon(
              onPressed: !peutInviterMembres || chargement
                  ? null
                  : _inviterMembre,
              icon: Icon(Icons.person_add_alt_1),
              label: Text('Ajouter ce membre'),
            ),
          ),
          if (estProprietaireBoutique) ...[
            SizedBox(height: 12),
            SizedBox(
              width: double.infinity,
              child: OutlinedButton.icon(
                onPressed: chargement ? null : _administrerMembres,
                icon: Icon(Icons.admin_panel_settings_rounded),
                label: Text('Administrer les membres'),
              ),
            ),
          ],
          if (boutiques.isNotEmpty) ...[
            SizedBox(height: 9),
            Row(children: [
              Expanded(child: OutlinedButton.icon(onPressed: chargement ? null : _importer, icon: Icon(Icons.download_rounded), label: Text('Importer'))),
              SizedBox(width: 8),
              Expanded(child: ElevatedButton.icon(onPressed: chargement || estInviteLectureSeule ? null : _envoyer, icon: Icon(Icons.cloud_upload_outlined), label: Text('Envoyer'))),
            ]),
            SizedBox(height: 8),
            SizedBox(
              width: double.infinity,
              child: OutlinedButton.icon(
                onPressed: boutiqueId == null ? null : () {
                  final selection = boutiques.firstWhere(
                    (b) => b['boutique_id'].toString() == boutiqueId,
                    orElse: () => <String, dynamic>{},
                  );
                  final relation = selection['boutiques'];
                  final nom = relation is Map
                      ? (relation['name'] ?? 'Boutique').toString()
                      : 'Boutique';
                  Navigator.push(context, MaterialPageRoute(
                    builder: (_) => DiscussionScreen(
                      boutiqueId: boutiqueId!,
                      nomBoutique: nom,
                      lectureSeule: estInviteLectureSeule,
                    ),
                  ));
                },
                icon: Icon(Icons.forum_outlined),
                label: Text('Ouvrir la discussion'),
              ),
            ),
          ],
          Align(alignment: Alignment.centerRight, child: TextButton(onPressed: chargement ? null : _deconnecter, child: Text('Se déconnecter'))),
        ],
        if (chargement) Padding(padding: EdgeInsets.only(top: 8), child: LinearProgressIndicator()),
        SizedBox(height: 5),
        Text('Les articles, ventes et stocks se synchronisent automatiquement dès que la connexion est disponible. En cas de conflit, aucune donnée n’est écrasée : vérifie la version à importer avant de reprendre.', style: TextStyle(color: couleurTexteSecondairePalette, fontSize: 10)),
      ],
    ));
  }
}

class DepensesScreen extends StatefulWidget {
  const DepensesScreen({super.key});

  @override
  State<DepensesScreen> createState() => _DepensesScreenState();
}

class _DepensesScreenState extends State<DepensesScreen> with CloudDataRefresh<DepensesScreen> {
  final rechercheCtrl = TextEditingController();
  String periode = 'Tout';
  String categorie = 'Toutes';

  static const categories = ['Transport', 'Loyer', 'Électricité', 'Communication', 'Personnel', 'Entretien', 'Autre'];

  @override
  void dispose() {
    rechercheCtrl.dispose();
    super.dispose();
  }

  List<Map<String, dynamic>> get toutesDepenses {
    final source = stockage.data['depenses'];
    if (source is! List) return [];
    return source.whereType<Map>().map((e) => Map<String, dynamic>.from(e)).toList();
  }

  DateTime? _date(Map<String, dynamic> d) {
    try { return DateTime.parse(d['date'].toString()); } catch (_) { return null; }
  }

  List<Map<String, dynamic>> get depensesFiltrees {
    final maintenant = DateTime.now();
    final debutJour = DateTime(maintenant.year, maintenant.month, maintenant.day);
    final terme = rechercheCtrl.text.trim().toLowerCase();
    final resultat = toutesDepenses.where((d) {
      final date = _date(d);
      if (date == null) return false;
      if (periode == 'Aujourd’hui' && date.isBefore(debutJour)) return false;
      if (periode == '7 jours' && date.isBefore(maintenant.subtract(const Duration(days: 7)))) return false;
      if (periode == '30 jours' && date.isBefore(maintenant.subtract(const Duration(days: 30)))) return false;
      if (categorie != 'Toutes' && d['categorie']?.toString() != categorie) return false;
      if (terme.isNotEmpty) {
        final texte = '${d['libelle'] ?? ''} ${d['categorie'] ?? ''} ${d['note'] ?? ''}'.toLowerCase();
        if (!texte.contains(terme)) return false;
      }
      return true;
    }).toList();
    resultat.sort((a, b) => (_date(b) ?? DateTime(2000)).compareTo(_date(a) ?? DateTime(2000)));
    return resultat;
  }

  Future<void> _enregistrerDepense({Map<String, dynamic>? existante}) async {
    if (!verifierDroitEcriture(context)) return;
    final libelleCtrl = TextEditingController(text: existante?['libelle']?.toString() ?? '');
    final montantCtrl = TextEditingController(text: existante?['montant']?.toString() ?? '');
    final noteCtrl = TextEditingController(text: existante?['note']?.toString() ?? '');
    String cat = existante?['categorie']?.toString() ?? 'Transport';
    if (!categories.contains(cat)) cat = 'Autre';
    String monnaie = existante?['monnaie']?.toString() == 'FC' ? 'FC' : 'USD';
    final resultat = await showDialog<Map<String, dynamic>>(
      context: context,
      builder: (ctx) => StatefulBuilder(builder: (ctx, rafraichir) => AlertDialog(
        title: Text(existante == null ? 'Nouvelle dépense' : 'Modifier la dépense'),
        content: SingleChildScrollView(child: Column(mainAxisSize: MainAxisSize.min, children: [
          TextField(controller: libelleCtrl, textCapitalization: TextCapitalization.sentences,
            decoration: InputDecoration(labelText: 'Motif de la dépense')),
          SizedBox(height: 10),
          DropdownButtonFormField<String>(initialValue: cat, decoration: InputDecoration(labelText: 'Catégorie'),
            items: categories.map((v) => DropdownMenuItem(value: v, child: Text(v))).toList(),
            onChanged: (v) => rafraichir(() => cat = v ?? cat)),
          SizedBox(height: 10),
          TextField(controller: montantCtrl, keyboardType: const TextInputType.numberWithOptions(decimal: true),
            decoration: InputDecoration(labelText: 'Montant')),
          SizedBox(height: 10),
          SegmentedButton<String>(segments: const [
            ButtonSegment(value: 'USD', label: Text('USD')),
            ButtonSegment(value: 'FC', label: Text('FC')),
          ], selected: {monnaie}, onSelectionChanged: (v) => rafraichir(() => monnaie = v.first)),
          SizedBox(height: 10),
          TextField(controller: noteCtrl, maxLines: 2, decoration: InputDecoration(labelText: 'Note (facultative)')),
        ])),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx), child: Text('Annuler')),
          ElevatedButton(onPressed: () {
            final valeur = nombreSaisi(montantCtrl.text);
            if (libelleCtrl.text.trim().isEmpty || valeur == null || !valeur.isFinite || valeur <= 0) return;
            Navigator.pop(ctx, {
              'libelle': libelleCtrl.text.trim(), 'categorie': cat, 'montant': valeur,
              'monnaie': monnaie, 'note': noteCtrl.text.trim(),
            });
          }, child: Text('Enregistrer')),
        ],
      )),
    );
    libelleCtrl.dispose();
    montantCtrl.dispose();
    noteCtrl.dispose();
    if (resultat == null || !mounted) return;

    final liste = stockage.data.putIfAbsent('depenses', () => <dynamic>[]) as List;
    final cible = existante == null
        ? <String, dynamic>{'id': DateTime.now().microsecondsSinceEpoch.toString(), 'date': DateTime.now().toIso8601String(), ...resultat}
        : liste.cast<Map>().firstWhere((d) => d['id']?.toString() == existante['id']?.toString(), orElse: () => {});
    if (existante == null) {
      liste.add(cible);
    } else {
      if (cible.isEmpty) return;
      cible.addAll(resultat);
    }
    try {
      await stockage.sauver();
    } catch (_) {
      if (existante == null) {
        liste.remove(cible);
      } else {
        // Restaurer la dépense telle qu’elle était avant la modification.
        final index = liste.indexWhere((d) => d is Map && d['id']?.toString() == existante['id']?.toString());
        if (index >= 0) liste[index] = existante;
      }
      if (mounted) message(context, 'Enregistrement impossible. Les données précédentes ont été conservées.');
      return;
    }
    if (mounted) setState(() {});
  }

  Future<void> _supprimer(Map<String, dynamic> depense) async {
    if (!verifierDroitEcriture(context)) return;
    final confirmer = await showDialog<bool>(context: context, builder: (ctx) => AlertDialog(
      title: Text('Supprimer cette dépense ?'),
      content: Text('« ${depense['libelle']} » sera retirée de l’historique et des calculs de bénéfice.'),
      actions: [
        TextButton(onPressed: () => Navigator.pop(ctx, false), child: Text('Annuler')),
        ElevatedButton(onPressed: () => Navigator.pop(ctx, true), child: Text('Supprimer')),
      ],
    ));
    if (confirmer != true || !mounted) return;
    final liste = stockage.data['depenses'] as List;
    final index = liste.indexWhere((d) => d is Map && d['id']?.toString() == depense['id']?.toString());
    if (index < 0) return;
    final retiree = liste.removeAt(index);
    try {
      await stockage.sauver();
    } catch (_) {
      liste.insert(index, retiree);
      if (mounted) message(context, 'Suppression impossible : la dépense a été conservée.');
      return;
    }
    if (mounted) setState(() {});
  }

  String _dateCourteDepense(Map<String, dynamic> d) {
    final date = _date(d);
    if (date == null) return 'Date inconnue';
    return '${date.day.toString().padLeft(2, '0')}/${date.month.toString().padLeft(2, '0')}/${date.year}';
  }

  @override
  Widget build(BuildContext context) {
    final toutes = toutesDepenses;
    final visibles = depensesFiltrees;
    final usd = totalDepensesMonnaie(visibles, 'USD');
    final fc = totalDepensesMonnaie(visibles, 'FC');
    return Scaffold(
      backgroundColor: couleurFondPalette,
      appBar: AppBar(title: Text('Gestion des dépenses')),
      floatingActionButton: estInviteLectureSeule ? null : FloatingActionButton.extended(
        onPressed: () => _enregistrerDepense(),
        icon: Icon(Icons.add),
        label: Text('Ajouter'),
      ),
      body: ListView(padding: const EdgeInsets.fromLTRB(18, 16, 18, 100), children: [
        Container(
          padding: const EdgeInsets.all(18),
          decoration: BoxDecoration(
            gradient: LinearGradient(colors: [couleurAccentPalette, couleurAccentFoncePalette]),
            borderRadius: BorderRadius.circular(20),
          ),
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text('TOTAL DES DÉPENSES FILTRÉES', style: TextStyle(color: Colors.white70, fontSize: 10, fontWeight: FontWeight.w800, letterSpacing: 1)),
            SizedBox(height: 12),
            Row(children: [
              Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text('Dollars', style: TextStyle(color: Colors.white70, fontSize: 11)),
                Text(montant(usd, 'USD'), style: TextStyle(color: Colors.white, fontSize: 21, fontWeight: FontWeight.w900)),
              ])),
              Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.end, children: [
                Text('Francs congolais', style: TextStyle(color: Colors.white70, fontSize: 11)),
                Text(montant(fc, 'FC'), style: TextStyle(color: Colors.white, fontSize: 21, fontWeight: FontWeight.w900)),
              ])),
            ]),
            SizedBox(height: 8),
            Text('${visibles.length} dépense(s) affichée(s) sur ${toutes.length} enregistrée(s).',
              style: TextStyle(color: Colors.white70, fontSize: 10)),
          ]),
        ),
        SizedBox(height: 16),
        TextField(controller: rechercheCtrl, onChanged: (_) => setState(() {}),
          decoration: InputDecoration(
            hintText: 'Rechercher un motif ou une note…',
            prefixIcon: Icon(Icons.search),
            suffixIcon: rechercheCtrl.text.isEmpty ? null : IconButton(
              onPressed: () { rechercheCtrl.clear(); setState(() {}); },
              icon: Icon(Icons.close)),
          )),
        SizedBox(height: 10),
        Row(children: [
          Expanded(child: DropdownButtonFormField<String>(
            initialValue: periode,
            decoration: InputDecoration(labelText: 'Période', isDense: true),
            items: const ['Tout', 'Aujourd’hui', '7 jours', '30 jours'].map((v) => DropdownMenuItem(value: v, child: Text(v))).toList(),
            onChanged: (v) => setState(() => periode = v ?? 'Tout'),
          )),
          SizedBox(width: 10),
          Expanded(child: DropdownButtonFormField<String>(
            initialValue: categorie,
            decoration: InputDecoration(labelText: 'Catégorie', isDense: true),
            items: ['Toutes', ...categories].map((v) => DropdownMenuItem(value: v, child: Text(v, overflow: TextOverflow.ellipsis))).toList(),
            onChanged: (v) => setState(() => categorie = v ?? 'Toutes'),
          )),
        ]),
        SizedBox(height: 14),
        Row(children: [
          Expanded(child: Text('Historique complet', style: TextStyle(color: couleurTextePalette, fontSize: 18, fontWeight: FontWeight.w900))),
          TextButton(onPressed: () => setState(() { periode = 'Tout'; categorie = 'Toutes'; rechercheCtrl.clear(); }),
            child: Text('Réinitialiser')),
        ]),
        if (visibles.isEmpty)
          carte(child: Padding(padding: EdgeInsets.all(18), child: Column(children: [
            Icon(Icons.receipt_long_outlined, size: 34, color: Color(0xFFB08B73)),
            SizedBox(height: 8),
            Text('Aucune dépense ne correspond à ces filtres.', textAlign: TextAlign.center,
              style: TextStyle(color: couleurTexteSecondairePalette)),
          ])))
        else
          ...visibles.map((d) => Padding(
            padding: const EdgeInsets.only(bottom: 9),
            child: carte(child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Container(width: 40, height: 40, decoration: BoxDecoration(color: couleurAccentDoucePalette, borderRadius: BorderRadius.circular(12)),
                child: Icon(Icons.receipt_long_outlined, color: couleurAccentPalette)),
              SizedBox(width: 11),
              Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text(d['libelle']?.toString() ?? 'Dépense sans motif',
                  style: TextStyle(color: couleurTextePalette, fontWeight: FontWeight.w800, fontSize: 13)),
                SizedBox(height: 3),
                Text('${d['categorie'] ?? 'Autre'} · ${_dateCourteDepense(d)}',
                  style: TextStyle(color: couleurTexteSecondairePalette, fontSize: 10)),
                if ((d['note'] ?? '').toString().trim().isNotEmpty)
                  Padding(padding: const EdgeInsets.only(top: 5), child: Text(d['note'].toString(),
                    style: TextStyle(color: couleurTexteSecondairePalette, fontSize: 11))),
                SizedBox(height: 5),
                Text(montant((d['montant'] as num?)?.toDouble() ?? 0, d['monnaie']?.toString() ?? 'USD'),
                  style: TextStyle(color: couleurAccentPalette, fontWeight: FontWeight.w900, fontSize: 16)),
              ])),
              if (!estInviteLectureSeule) PopupMenuButton<String>(
                tooltip: 'Actions',
                onSelected: (v) {
                  if (v == 'modifier') _enregistrerDepense(existante: d);
                  if (v == 'supprimer') _supprimer(d);
                },
                itemBuilder: (_) => const [
                  PopupMenuItem(value: 'modifier', child: Text('Modifier')),
                  PopupMenuItem(value: 'supprimer', child: Text('Supprimer')),
                ],
              ),
            ]))),
          ),
      ]),
      bottomNavigationBar: navigationBoutique(context, 4),
    );
  }
}

class RapportScreen extends StatefulWidget {
  const RapportScreen({super.key});

  @override
  State<RapportScreen> createState() => _RapportScreenState();
}

class _RapportScreenState extends State<RapportScreen> with CloudDataRefresh<RapportScreen> {
  bool deverrouille = false;
  bool notificationsActives = false;
  bool pinIncorrect = false;
  bool authentificationEnCours = false;
  final LocalAuthentication authentificationLocale = LocalAuthentication();
  final pinCtrl = TextEditingController();
  final tauxCtrl = TextEditingController();

  @override
  void initState() {
    super.initState();
    tauxCtrl.text = stockage.taux > 0 ? stockage.taux.toStringAsFixed(0) : '';
    NotificationService.sontActivees().then((v) {
      if (mounted) setState(() => notificationsActives = v);
    });
  }

  Future<void> ouvrirParEmpreinte() async {
    if (authentificationEnCours) return;
    setState(() => authentificationEnCours = true);
    try {
      final disponible = await authentificationLocale.isDeviceSupported() &&
          await authentificationLocale.canCheckBiometrics;
      if (!disponible) {
        if (mounted) message(context, 'Aucune authentification biométrique disponible sur cet appareil. Utilisez votre code PIN.');
        return;
      }
      if (stockage.pinInitial) {
        if (mounted) message(context, 'Le code initial doit d’abord être remplacé avec votre PIN.');
        return;
      }
      final valide = await authentificationLocale.authenticate(
        localizedReason: 'Confirmez votre identité pour accéder aux rapports de la boutique.',
        options: const AuthenticationOptions(biometricOnly: true, stickyAuth: true),
      );
      if (!mounted) return;
      if (valide) {
        setState(() {
          pinIncorrect = false;
          deverrouille = true;
        });
      }
    } catch (_) {
      if (mounted) message(context, 'Authentification biométrique indisponible. Vous pouvez utiliser votre code PIN.');
    } finally {
      if (mounted) setState(() => authentificationEnCours = false);
    }
  }

  Future<void> ouvrirRapports() async {
    FocusScope.of(context).unfocus();
    if (!stockage.verifierPin(pinCtrl.text)) {
      setState(() => pinIncorrect = true);
      return;
    }
    if (stockage.pinInitial) {
      message(context, 'Le code initial doit être remplacé avant d’accéder aux rapports.');
      await changerPin();
      if (!mounted) return;
      if (stockage.pinInitial) return;
    }
    setState(() {
      pinIncorrect = false;
      deverrouille = true;
    });
  }

  Future<void> modifierNotifications(bool activer) async {
    try {
      if (activer) {
        final ok = await NotificationService.activerRappelQuotidien();
        if (!ok) {
          if (mounted) message(context, 'Autorisation refusée. Activez les notifications dans les paramètres Android.');
          return;
        }
      } else {
        await NotificationService.desactiver();
      }
      if (mounted) setState(() => notificationsActives = activer);
      if (mounted) message(context, activer
          ? 'Rappel quotidien programmé à 19 h.'
          : 'Rappel quotidien désactivé.');
    } catch (_) {
      if (mounted) message(context, 'Impossible de configurer les notifications sur cet appareil.');
    }
  }

  Future<void> testerNotification() async {
    try {
      await NotificationService.testerNotification();
      if (mounted) message(context, 'Notification de test envoyée.');
    } catch (_) {
      if (mounted) message(context, 'Test impossible. Vérifiez l’autorisation des notifications Android.');
    }
  }

  Future<void> testerRappelProgramme() async {
    try {
      final nombre = await NotificationService.testerRappelProgramme();
      if (mounted) message(context, 'Rappel programmé dans une minute. $nombre notification(s) en attente.');
    } catch (_) {
      if (mounted) message(context, 'Programmation impossible. Vérifiez l’autorisation des notifications Android.');
    }
  }

  Future<void> restaurerCopieAutomatique() async {
    if (!verifierDroitEcriture(context)) return;
    Map<String, dynamic>? avant;
    try {
      final copie = await stockage.lireCopieAutomatique();
      if (copie == null) {
        if (mounted) message(context, 'Aucune copie locale valide n’est encore disponible.');
        return;
      }
      final confirmer = await showDialog<bool>(
        context: context,
        builder: (ctx) => AlertDialog(
          title: Text('Restaurer la copie locale ?'),
          content: Text('Cette opération remplacera les données actuelles par la dernière copie automatique valide.'),
          actions: [
            TextButton(onPressed: () => Navigator.pop(ctx, false), child: Text('Annuler')),
            ElevatedButton(onPressed: () => Navigator.pop(ctx, true), child: Text('Restaurer')),
          ],
        ),
      );
      if (confirmer != true || !mounted) return;
      avant = Map<String, dynamic>.from(stockage.data);
      stockage.data = copie
        ..remove('pin')
        ..remove('pinHash')
        ..remove('pinSalt')
        ..remove('pinInitial')
        ..remove('_cloudBoutiqueId')
        ..remove('_cloudVersion')
        ..remove('_cloudRole');
      stockage.data.putIfAbsent('taux', () => 0.0);
      await stockage.definirPin('1234', initial: true);
      await CloudAutoSync.reinitialiserPourChangementBoutique();
      activerEcouteCloudGlobal?.call();
      if (!mounted) return;
      message(context, 'Copie locale restaurée. Le code initial est 1234 : définissez immédiatement un nouveau code.');
      await changerPin();
      if (!mounted) return;
      if (stockage.pinInitial) {
        Navigator.pop(context);
        return;
      }
      setState(() {});
    } catch (_) {
      if (avant != null) stockage.data = avant;
      if (mounted) message(context, 'Restauration locale impossible. Les données précédentes ont été conservées.');
    }
  }

  Future<void> changerPin() async {
    final actuel = TextEditingController();
    final nouveau = TextEditingController();
    final confirme = TextEditingController();
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text('Changer le code'),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            TextField(controller: actuel, obscureText: true, keyboardType: TextInputType.number,
                decoration: InputDecoration(labelText: 'Code actuel')),
            SizedBox(height: 8),
            TextField(controller: nouveau, obscureText: true, keyboardType: TextInputType.number,
                decoration: InputDecoration(labelText: 'Nouveau code')),
            SizedBox(height: 8),
            TextField(controller: confirme, obscureText: true, keyboardType: TextInputType.number,
                decoration: InputDecoration(labelText: 'Confirmer le nouveau code')),
          ],
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx, false), child: Text('Annuler')),
          ElevatedButton(onPressed: () => Navigator.pop(ctx, true), child: Text('Valider')),
        ],
      ),
    );
    if (ok != true || !mounted) {
      actuel.dispose();
      nouveau.dispose();
      confirme.dispose();
      return;
    }
    String? erreur;
    if (!stockage.verifierPin(actuel.text)) {
      erreur = 'Le code actuel est incorrect.';
    } else if (!RegExp(r'^\d{6,}$').hasMatch(nouveau.text)) {
      erreur = 'Le nouveau code doit contenir au moins 6 chiffres.';
    } else if (nouveau.text != confirme.text) {
      erreur = 'Les deux nouveaux codes ne sont pas identiques.';
    }
    if (erreur != null) {
      actuel.dispose();
      nouveau.dispose();
      confirme.dispose();
      message(context, erreur);
      return;
    }
    try {
      await stockage.definirPin(nouveau.text);
      if (mounted) message(context, 'Code changé.');
    } catch (_) {
      if (mounted) message(context, 'Le code n’a pas pu être sauvegardé. L’ancien code reste actif.');
    } finally {
      actuel.dispose();
      nouveau.dispose();
      confirme.dispose();
    }
  }

  Future<void> exporterSauvegarde() async {
    try {
      final maintenant = DateTime.now();
      final nomBoutiqueFichier = stockage.nomBoutiqueLocaleActive
          .toLowerCase().replaceAll(RegExp(r'[^a-z0-9]+'), '_');
      final nom = 'cedjvendo_${nomBoutiqueFichier}_${maintenant.year}${maintenant.month.toString().padLeft(2, '0')}${maintenant.day.toString().padLeft(2, '0')}.json';
      final donneesExportees = Map<String, dynamic>.from(stockage.data)
        ..remove('pin')
        ..remove('pinHash')
        ..remove('pinSalt')
        ..remove('pinInitial')
        ..remove('_cloudBoutiqueId')
        ..remove('_cloudVersion')
        ..remove('_cloudRole');
      final chemin = await FilePicker.platform.saveFile(
        dialogTitle: 'Enregistrer la sauvegarde de la boutique',
        fileName: nom,
        type: FileType.custom,
        allowedExtensions: ['json'],
        bytes: Uint8List.fromList(utf8.encode(jsonEncode(donneesExportees))),
      );
      if (chemin != null && mounted) message(context, 'Sauvegarde exportée avec succès.');
    } catch (_) {
      if (mounted) message(context, 'Échec de l’exportation. Réessaie ou vérifie l’espace disponible.');
    }
  }

  Future<void> restaurerSauvegarde() async {
    if (!verifierDroitEcriture(context)) return;
    Map<String, dynamic>? donneesAvant;
    try {
      final resultat = await FilePicker.platform.pickFiles(
        dialogTitle: 'Choisir une sauvegarde CedjVendo',
        type: FileType.custom,
        allowedExtensions: ['json'],
        withData: true,
      );
      if (resultat == null || resultat.files.isEmpty) return;
      final octets = resultat.files.single.bytes;
      if (octets == null) {
        if (mounted) message(context, 'Impossible de lire ce fichier.');
        return;
      }
      final contenu = jsonDecode(utf8.decode(octets));
      if (contenu is Map && contenu['_boutiqueLocaleId'] != null &&
          contenu['_boutiqueLocaleId'].toString() != stockage.boutiqueLocaleActiveId &&
          (contenu['_boutiqueLocaleNom'] ?? '').toString().trim().toLowerCase() !=
              stockage.nomBoutiqueLocaleActive.trim().toLowerCase()) {
        if (mounted) message(context, 'Cette sauvegarde appartient à une autre boutique. Sélectionne la boutique correspondante avant de la restaurer.');
        return;
      }
      if (!sauvegardeValide(contenu)) {
        if (mounted) message(context, 'Ce fichier n’est pas une sauvegarde valide de CedjVendo.');
        return;
      }
      final confirmer = await showDialog<bool>(
        context: context,
        builder: (ctx) => AlertDialog(
          title: Text('Remplacer les données actuelles ?'),
          content: Text('La restauration remplacera les articles, les ventes et les paramètres présents sur ce téléphone. Fais une sauvegarde actuelle avant de continuer.'),
          actions: [
            TextButton(onPressed: () => Navigator.pop(ctx, false), child: Text('Annuler')),
            ElevatedButton(onPressed: () => Navigator.pop(ctx, true), child: Text('Restaurer')),
          ],
        ),
      );
      if (confirmer != true || !mounted) return;
      donneesAvant = Map<String, dynamic>.from(stockage.data);
      stockage.data = Map<String, dynamic>.from(contenu as Map)
        ..remove('pin')
        ..remove('pinHash')
        ..remove('pinSalt')
        ..remove('pinInitial')
        ..remove('_cloudBoutiqueId')
        ..remove('_cloudVersion')
        ..remove('_cloudRole');
      stockage.data.putIfAbsent('taux', () => 0.0);
      stockage._etiqueterDonneesBoutique(stockage.data, stockage.boutiqueLocaleActiveId!);
      // Une sauvegarde portable ne transporte ni le PIN ni le rattachement cloud.
      await stockage.definirPin('1234', initial: true);
      await CloudAutoSync.reinitialiserPourChangementBoutique();
      activerEcouteCloudGlobal?.call();
      if (!mounted) return;
      message(context, 'Sauvegarde restaurée. Le code initial est 1234 : définissez immédiatement un nouveau code.');
      await changerPin();
      if (!mounted) return;
      if (stockage.pinInitial) {
        Navigator.pop(context);
        return;
      }
      setState(() {});
    } catch (_) {
      if (donneesAvant != null) stockage.data = donneesAvant;
      if (mounted) message(context, 'Restauration impossible : fichier illisible ou endommagé. Les données précédentes ont été conservées.');
    }
  }

  Future<void> supprimerDepense(Map<String, dynamic> depense) async {
    if (!verifierDroitEcriture(context)) return;
    final index = (stockage.data['depenses'] as List).indexOf(depense);
    if (index < 0) return;
    (stockage.data['depenses'] as List).removeAt(index);
    try {
      await stockage.sauver();
    } catch (_) {
      (stockage.data['depenses'] as List).insert(index, depense);
      if (mounted) message(context, 'Suppression impossible : la dépense a été conservée.');
      return;
    }
    if (mounted) setState(() {});
  }

  Future<void> ajouterDepense() async {
    if (!verifierDroitEcriture(context)) return;
    final libelleCtrl = TextEditingController();
    final montantCtrl = TextEditingController();
    final noteCtrl = TextEditingController();
    String categorie = 'Transport';
    String monnaie = 'USD';
    final resultat = await showDialog<Map<String, dynamic>>(
      context: context,
      builder: (ctx) => StatefulBuilder(builder: (ctx, rafraichir) => AlertDialog(
        title: Text('Nouvelle dépense'),
        content: SingleChildScrollView(child: Column(mainAxisSize: MainAxisSize.min, children: [
          TextField(controller: libelleCtrl, textCapitalization: TextCapitalization.sentences, decoration: InputDecoration(labelText: 'Motif de la dépense')),
          SizedBox(height: 10),
          DropdownButtonFormField<String>(initialValue: categorie, decoration: InputDecoration(labelText: 'Catégorie'),
            items: const ['Transport', 'Loyer', 'Électricité', 'Communication', 'Personnel', 'Entretien', 'Autre'].map((v) => DropdownMenuItem(value: v, child: Text(v))).toList(),
            onChanged: (v) => rafraichir(() => categorie = v ?? categorie)),
          SizedBox(height: 10),
          TextField(controller: montantCtrl, keyboardType: const TextInputType.numberWithOptions(decimal: true), decoration: InputDecoration(labelText: 'Montant')),
          SizedBox(height: 10),
          SegmentedButton<String>(segments: const [ButtonSegment(value: 'USD', label: Text('USD')), ButtonSegment(value: 'FC', label: Text('FC'))],
            selected: {monnaie}, onSelectionChanged: (v) => rafraichir(() => monnaie = v.first)),
          SizedBox(height: 10),
          TextField(controller: noteCtrl, maxLines: 2, decoration: InputDecoration(labelText: 'Note (facultative)')),
        ])),
        actions: [TextButton(onPressed: () => Navigator.pop(ctx), child: Text('Annuler')),
          ElevatedButton(onPressed: () {
            final valeur = nombreSaisi(montantCtrl.text);
            if (libelleCtrl.text.trim().isEmpty || valeur == null || !valeur.isFinite || valeur <= 0) return;
            Navigator.pop(ctx, {'libelle': libelleCtrl.text.trim(), 'categorie': categorie, 'montant': valeur, 'monnaie': monnaie, 'note': noteCtrl.text.trim()});
          }, child: Text('Enregistrer'))],
      )),
    );
    libelleCtrl.dispose(); montantCtrl.dispose(); noteCtrl.dispose();
    if (resultat == null || !mounted) return;
    final depense = <String, dynamic>{
      'id': '${stockage.boutiqueLocaleActiveId}_${DateTime.now().microsecondsSinceEpoch}',
      'boutiqueId': stockage.boutiqueLocaleActiveId,
      'boutiqueNom': stockage.nomBoutiqueLocaleActive,
      'date': DateTime.now().toIso8601String(),
      ...resultat,
    };
    stockage.data.putIfAbsent('depenses', () => <dynamic>[]);
    stockage.data['depenses'].add(depense);
    try {
      await stockage.sauver();
    } catch (_) {
      stockage.data['depenses'].remove(depense);
      if (mounted) message(context, 'Dépense non enregistrée. Vérifie le stockage puis réessaie.');
      return;
    }
    if (mounted) setState(() {});
  }

  Future<void> annulerVente(Map<String, dynamic> vente) async {
    if (!verifierDroitEcriture(context)) return;
    if (vente['annulee'] == true) return;
    final lignes = lignesVente(vente);
    final stocksAvant = <String, int>{};
    final quantitesARestituer = <String, int>{};
    final produitsLies = <String, Map<String, dynamic>>{};
    for (final ligne in lignes) {
      final id = ligne['produitId']?.toString();
      Map<String, dynamic>? produitLie;
      for (final p in stockage.produits) {
        if (p['id']?.toString() == id && id != null) { produitLie = p; break; }
      }
      if (id == null || produitLie == null) {
        message(context, 'Annulation impossible : un article de cette transaction est introuvable.');
        return;
      }
      if (ligne['quantite'] is! num || (ligne['quantite'] as num) <= 0 ||
          (ligne['quantite'] as num) % 1 != 0) {
        message(context, 'Annulation impossible : quantité historique invalide.');
        return;
      }
      produitsLies[id] = produitLie;
      stocksAvant.putIfAbsent(id, () => (produitLie!['stock'] as num).toInt());
      quantitesARestituer.update(
        id,
        (ancienne) => ancienne + (ligne['quantite'] as num).toInt(),
        ifAbsent: () => (ligne['quantite'] as num).toInt(),
      );
    }
    final confirmer = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text('Annuler cette vente ?'),
        content: Text('Le montant sera retiré des rapports et la quantité sera remise en stock.'),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx, false), child: Text('Conserver')),
          ElevatedButton(onPressed: () => Navigator.pop(ctx, true), child: Text('Confirmer l’annulation')),
        ],
      ),
    );
    if (confirmer != true || !mounted) return;
    for (final entree in quantitesARestituer.entries) {
      produitsLies[entree.key]!['stock'] = stocksAvant[entree.key]! + entree.value;
    }
    vente['annulee'] = true;
    try {
      await stockage.sauver();
    } catch (_) {
      for (final e in stocksAvant.entries) {
        produitsLies[e.key]!['stock'] = e.value;
      }
      vente['annulee'] = false;
      if (mounted) message(context, 'Annulation impossible : les données n’ont pas pu être sauvegardées.');
      return;
    }
    if (mounted) setState(() {});
    if (mounted) message(context, 'Transaction annulée et toutes les quantités remises en stock.');
  }

  Future<void> supprimerVente(Map<String, dynamic> vente) async {
    if (!verifierDroitEcriture(context)) return;
    final index = stockage.ventes.indexOf(vente);
    if (index < 0) return;

    final stocksAvant = <String, int>{};
    final produitsLies = <String, Map<String, dynamic>>{};
    final quantitesARestituer = <String, int>{};

    // Une vente active doit restituer les quantités avant sa suppression.
    // Une vente déjà annulée a déjà restitué son stock : ne rien ajouter.
    if (vente['annulee'] != true) {
      for (final ligne in lignesVente(vente)) {
        final id = ligne['produitId']?.toString();
        if (id == null || id.isEmpty || ligne['quantite'] is! num ||
            (ligne['quantite'] as num) <= 0 ||
            (ligne['quantite'] as num) % 1 != 0) {
          message(context, 'Suppression impossible : les détails de cette vente ne permettent pas de corriger le stock en sécurité.');
          return;
        }
        Map<String, dynamic>? produit;
        for (final p in stockage.produits) {
          if (p['id']?.toString() == id) {
            produit = p;
            break;
          }
        }
        if (produit == null || produit['stock'] is! num) {
          message(context, 'Suppression impossible : un article lié à cette vente est introuvable.');
          return;
        }
        produitsLies[id] = produit;
        stocksAvant.putIfAbsent(id, () => (produit!['stock'] as num).toInt());
        quantitesARestituer.update(
          id,
          (ancienne) => ancienne + (ligne['quantite'] as num).toInt(),
          ifAbsent: () => (ligne['quantite'] as num).toInt(),
        );
      }
    }

    final confirmer = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text('Supprimer définitivement cette vente ?'),
        content: Text(vente['annulee'] == true
            ? 'Cette vente sera retirée définitivement de l’historique et des rapports. Le stock ne changera pas, car il a déjà été restitué lors de l’annulation.'
            : 'Cette vente sera retirée définitivement de l’historique et des rapports. Les quantités vendues seront automatiquement remises en stock.'),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx, false), child: Text('Garder la vente')),
          ElevatedButton(
            style: ElevatedButton.styleFrom(backgroundColor: kRouge),
            onPressed: () => Navigator.pop(ctx, true),
            child: Text('Supprimer définitivement'),
          ),
        ],
      ),
    );
    if (confirmer != true || !mounted) return;

    for (final entree in quantitesARestituer.entries) {
      produitsLies[entree.key]!['stock'] =
          stocksAvant[entree.key]! + entree.value;
    }
    stockage.ventes.removeAt(index);
    try {
      await stockage.sauver();
    } catch (_) {
      stockage.ventes.insert(index, vente);
      for (final entree in stocksAvant.entries) {
        produitsLies[entree.key]!['stock'] = entree.value;
      }
      if (mounted) {
        message(context, 'Suppression impossible : la vente a été conservée et le stock n’a pas changé.');
      }
      return;
    }
    if (mounted) {
      setState(() {});
      message(context, 'Vente supprimée de l’historique.');
    }
  }

  Future<void> enregistrerTaux() async {
    if (!verifierDroitEcriture(context)) return;
    final nouveauTaux = nombreSaisi(tauxCtrl.text);
    if (nouveauTaux == null || !nouveauTaux.isFinite || nouveauTaux <= 0) {
      message(context, 'Le taux doit être un nombre strictement supérieur à zéro.');
      return;
    }
    final ancienTaux = stockage.taux;
    stockage.taux = nouveauTaux;
    try {
      await stockage.sauver();
    } catch (_) {
      stockage.taux = ancienTaux;
      if (mounted) message(context, 'Le taux n’a pas pu être sauvegardé. L’ancienne valeur est conservée.');
      return;
    }
    if (mounted) {
      message(context, 'Taux enregistré.');
      setState(() {});
    }
  }

  void retourAccueil() {
    Navigator.pushReplacement(
      context,
      PageRouteBuilder(
        pageBuilder: (_, animation, secondaryAnimation) => const AccueilScreen(),
        transitionDuration: const Duration(milliseconds: 280),
        reverseTransitionDuration: const Duration(milliseconds: 220),
        transitionsBuilder: (_, animation, secondaryAnimation, child) {
          final courbe = CurvedAnimation(parent: animation, curve: Curves.easeOutCubic);
          return FadeTransition(opacity: courbe, child: child);
        },
      ),
    );
  }

  @override
  void dispose() {
    pinCtrl.dispose();
    tauxCtrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    if (!deverrouille) {
      return Scaffold(
        backgroundColor: couleurFondPalette,
        appBar: AppBar(
          automaticallyImplyLeading: false,
          leading: IconButton(
            tooltip: 'Retour à l’accueil',
            icon: Icon(Icons.arrow_back_rounded),
            onPressed: retourAccueil,
          ),
          title: Text('Rapports'),
        ),
        body: Center(
          child: SingleChildScrollView(
            padding: const EdgeInsets.all(24),
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 420),
              child: Card(
                elevation: 2,
                color: Colors.white,
                shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(24)),
                child: Padding(
                  padding: const EdgeInsets.all(24),
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Container(
                        width: 68,
                        height: 68,
                        decoration: BoxDecoration(
                          color: couleurFondPalette,
                          borderRadius: BorderRadius.circular(22),
                        ),
                        child: Icon(Icons.lock_outline_rounded, size: 34, color: couleurAccentPalette),
                      ),
                      SizedBox(height: 18),
                      Text('Espace propriétaire',
                        style: TextStyle(fontSize: 21, fontWeight: FontWeight.w800, color: couleurAccentFoncePalette)),
                      SizedBox(height: 8),
                      Text('Entrez votre code PIN pour consulter les rapports et les paramètres.',
                        textAlign: TextAlign.center,
                        style: TextStyle(fontSize: 14, color: Color(0xFF667782))),
                      SizedBox(height: 22),
                      SizedBox(
                        width: double.infinity,
                        child: OutlinedButton.icon(
                          onPressed: authentificationEnCours ? null : ouvrirParEmpreinte,
                          icon: authentificationEnCours
                              ? SizedBox(width: 18, height: 18, child: CircularProgressIndicator(strokeWidth: 2))
                              : Icon(Icons.fingerprint_rounded),
                          label: Text('Accéder avec l’empreinte digitale'),
                          style: OutlinedButton.styleFrom(
                            foregroundColor: couleurAccentFoncePalette,
                            padding: const EdgeInsets.symmetric(vertical: 14),
                            shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
                          ),
                        ),
                      ),
                      SizedBox(height: 14),
                      Text('Ou utiliser votre code PIN', style: TextStyle(color: couleurTexteSecondairePalette, fontSize: 12)),
                      SizedBox(height: 10),
                      TextField(
                        controller: pinCtrl,
                        obscureText: true,
                        keyboardType: TextInputType.number,
                        textInputAction: TextInputAction.done,
                        onSubmitted: (_) => ouvrirRapports(),
                        decoration: InputDecoration(
                          labelText: 'Code PIN',
                          prefixIcon: Icon(Icons.password_rounded),
                          errorText: pinIncorrect ? 'Code incorrect. Réessayez.' : null,
                          border: OutlineInputBorder(borderRadius: BorderRadius.circular(14)),
                        ),
                      ),
                      SizedBox(height: 18),
                      SizedBox(
                        width: double.infinity,
                        child: ElevatedButton.icon(
                          onPressed: ouvrirRapports,
                          icon: Icon(Icons.lock_open_rounded),
                          label: Text('Accéder aux rapports'),
                          style: ElevatedButton.styleFrom(
                            backgroundColor: couleurAccentPalette,
                            foregroundColor: Colors.white,
                            padding: const EdgeInsets.symmetric(vertical: 15),
                            shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ),
        ),
        bottomNavigationBar: navigationBoutique(context, 5),
      );
    }
    final maintenant = DateTime.now();
    final aujourdhui = ventesDuJour();
    final semaine = stockage.ventes
        .where((v) => v['annulee'] != true && estDansLesSeptDerniersJours(DateTime.parse(v['date']), maintenant))
        .toList();
    final historique = [...stockage.ventes]..sort((a, b) => b['date'].compareTo(a['date']));
    final depenses = (stockage.data['depenses'] as List? ?? []).cast<Map<String, dynamic>>();
    final depensesPeriode = depenses.where((d) => estDansLesSeptDerniersJours(DateTime.parse(d['date']), maintenant)).toList();

    return Scaffold(
      backgroundColor: couleurFondPalette,
      appBar: AppBar(
        automaticallyImplyLeading: false,
        leading: IconButton(
          tooltip: 'Retour à l’accueil',
          icon: Icon(Icons.arrow_back_rounded),
          onPressed: retourAccueil,
        ),
        title: Text('Rapports · ${stockage.nomBoutiqueLocaleActive}'),
        actions: [
          IconButton(icon: Icon(Icons.lock_reset_rounded), tooltip: 'Changer le code', onPressed: changerPin),
        ],
      ),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(18, 18, 18, 30),
        children: [
          Container(
            padding: const EdgeInsets.all(19),
            decoration: BoxDecoration(
              gradient: LinearGradient(colors: [couleurAccentPalette, couleurAccentFoncePalette],
                begin: Alignment.topLeft, end: Alignment.bottomRight),
              borderRadius: BorderRadius.circular(22),
            ),
            child: Row(children: [
              Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text('ESPACE PROPRIÉTAIRE', style: TextStyle(color: Colors.white70, fontSize: 10, fontWeight: FontWeight.w800, letterSpacing: 1.2)),
                SizedBox(height: 7),
                Text('Vue d’ensemble', style: TextStyle(color: Colors.white, fontSize: 22, fontWeight: FontWeight.w900)),
                SizedBox(height: 4),
                Text('CedjVendo · Données de la boutique', style: TextStyle(color: Colors.white70, fontSize: 11)),
              ])),
              Icon(Icons.query_stats_rounded, color: couleurAccentPalette, size: 38),
            ]),
          ),
          if (estInviteLectureSeule)
            carte(child: Row(children: [
              Icon(Icons.visibility_outlined, color: couleurAccentFoncePalette),
              SizedBox(width: 9),
              Expanded(child: Text('MODE INVITÉ · CONSULTATION SEULEMENT. Les données de la boutique ne peuvent pas être modifiées depuis ce compte.', style: TextStyle(color: Color(0xFF79512C), fontSize: 11, fontWeight: FontWeight.w700))),
            ])),
          SizedBox(height: 17),
          Text('PERFORMANCE COMMERCIALE', style: TextStyle(color: couleurTexteSecondairePalette, fontSize: 10, fontWeight: FontWeight.w900, letterSpacing: 1.1)),
          SizedBox(height: 5),
          _resume('Aujourd’hui', aujourdhui, couleurAccentPalette),
          _resume('7 derniers jours', semaine, const Color(0xFF3D665F)),
          _margeBrute('Marge brute · 7 derniers jours', semaine, depensesPeriode),
          _sectionDepenses(depensesPeriode),
          Padding(
            padding: const EdgeInsets.only(top: 14, bottom: 5),
            child: Row(children: [
              Expanded(child: Text('Taux de change', style: TextStyle(color: couleurTextePalette, fontSize: 17, fontWeight: FontWeight.w900))),
              pastille('USD / FC', couleurAccentFoncePalette),
            ]),
          ),
          carte(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text('Combien de francs congolais pour 1 dollar ?', style: TextStyle(color: couleurTexteSecondairePalette, fontSize: 11)),
            SizedBox(height: 11),
            TextField(
              controller: tauxCtrl,
              readOnly: estInviteLectureSeule,
              keyboardType: const TextInputType.numberWithOptions(decimal: true),
              decoration: InputDecoration(labelText: 'Taux (FC pour 1 USD)', prefixIcon: Icon(Icons.currency_exchange_rounded)),
            ),
            SizedBox(height: 12),
            SizedBox(width: double.infinity, child: ElevatedButton.icon(
              onPressed: estInviteLectureSeule ? null : enregistrerTaux,
              icon: Icon(Icons.save_outlined),
              label: Text('Enregistrer le taux'),
            )),
          ])),
          Padding(
            padding: const EdgeInsets.only(top: 14, bottom: 5),
            child: Text('Synchronisation', style: TextStyle(color: couleurTextePalette, fontSize: 17, fontWeight: FontWeight.w900)),
          ),
          const SynchronisationCloudPanel(),
          Padding(
            padding: const EdgeInsets.only(top: 14, bottom: 5),
            child: Text('Protection des données', style: TextStyle(color: couleurTextePalette, fontSize: 17, fontWeight: FontWeight.w900)),
          ),
          carte(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Row(children: [
              Container(width: 40, height: 40, decoration: BoxDecoration(color: couleurAccentPalette.withValues(alpha: 0.16), borderRadius: BorderRadius.circular(13)),
                child: Icon(Icons.shield_outlined, color: couleurAccentFoncePalette)),
              SizedBox(width: 11),
              Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text('Sauvegarde et restauration', style: TextStyle(color: couleurTextePalette, fontWeight: FontWeight.w900, fontSize: 13)),
                SizedBox(height: 3),
                Text('Conservez ou transférez vos données en toute sécurité.', style: TextStyle(color: couleurTexteSecondairePalette, fontSize: 10)),
              ])),
            ]),
            SizedBox(height: 14),
            Row(children: [
              Expanded(child: OutlinedButton.icon(onPressed: exporterSauvegarde, icon: Icon(Icons.download_rounded), label: Text('Exporter'))),
              SizedBox(width: 9),
              Expanded(child: ElevatedButton.icon(onPressed: estInviteLectureSeule ? null : restaurerSauvegarde, icon: Icon(Icons.restore_rounded), label: Text('Restaurer'))),
            ]),
            SizedBox(height: 7),
            OutlinedButton.icon(
              onPressed: estInviteLectureSeule ? null : restaurerCopieAutomatique,
              icon: Icon(Icons.history_rounded),
              label: Text('Restaurer la copie automatique'),
            ),
            SizedBox(height: 7),
            Text('Une copie locale de la dernière version valide est conservée automatiquement. Le code PIN n’est jamais inclus dans les fichiers exportés.', style: TextStyle(color: couleurTexteSecondairePalette, fontSize: 10)),
          ])),
          Padding(
            padding: const EdgeInsets.only(top: 14, bottom: 5),
            child: Text('Notifications', style: TextStyle(color: couleurTextePalette, fontSize: 17, fontWeight: FontWeight.w900)),
          ),
          carte(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Row(children: [
              Icon(Icons.notifications_active_outlined, color: couleurAccentFoncePalette, size: 25),
              SizedBox(width: 10),
              Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text('Rappel quotidien', style: TextStyle(color: couleurTextePalette, fontWeight: FontWeight.w900, fontSize: 13)),
                SizedBox(height: 3),
                Text('Un rappel à 19 h pour vérifier les ventes et le stock.', style: TextStyle(color: couleurTexteSecondairePalette, fontSize: 10)),
              ])),
              Switch(value: notificationsActives, onChanged: modifierNotifications),
            ]),
            SizedBox(height: 8),
            SizedBox(width: double.infinity, child: OutlinedButton.icon(
              onPressed: testerNotification,
              icon: Icon(Icons.notifications_rounded),
              label: Text('Tester une notification immédiate'),
            )),
            SizedBox(height: 7),
            SizedBox(width: double.infinity, child: TextButton.icon(
              onPressed: testerRappelProgramme,
              icon: Icon(Icons.schedule_rounded),
              label: Text('Tester un rappel programmé (1 min)'),
            )),
          ])),
          Padding(
            padding: const EdgeInsets.only(top: 18, bottom: 6),
            child: Row(children: [
              Expanded(child: Text('Historique des ventes', style: TextStyle(color: couleurTextePalette, fontSize: 17, fontWeight: FontWeight.w900))),
              Text('${historique.length} opération(s)', style: TextStyle(color: couleurTexteSecondairePalette, fontSize: 10, fontWeight: FontWeight.w600)),
            ]),
          ),
          if (historique.isEmpty)
            carte(child: Padding(padding: EdgeInsets.all(12),
              child: Text('Aucune vente enregistrée pour le moment.', textAlign: TextAlign.center,
                style: TextStyle(color: couleurTexteSecondairePalette))))
          else
            for (final v in historique.take(100))
              carte(child: Row(children: [
                Container(width: 40, height: 40,
                  decoration: BoxDecoration(color: (v['annulee'] == true ? kRouge : const Color(0xFF3D806B)).withValues(alpha: 0.10), borderRadius: BorderRadius.circular(13)),
                  child: Icon(v['annulee'] == true ? Icons.receipt_long_outlined : Icons.check_circle_outline_rounded,
                    color: v['annulee'] == true ? kRouge : const Color(0xFF3D806B), size: 20)),
                SizedBox(width: 11),
                Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Text(v['lignes'] is List
                      ? '${(v['lignes'] as List).length} article(s) · ${v['quantite']} unité(s)'
                      : '${v['quantite']} × ${v['produit']}',
                    maxLines: 1, overflow: TextOverflow.ellipsis,
                    style: TextStyle(color: couleurTextePalette, fontWeight: FontWeight.w800, fontSize: 12)),
                  Text((v['boutiqueNom'] ?? stockage.nomBoutiqueLocaleActive).toString(),
                    maxLines: 1, overflow: TextOverflow.ellipsis,
                    style: TextStyle(color: couleurAccentFoncePalette, fontWeight: FontWeight.w800, fontSize: 10)),
                  SizedBox(height: 3),
                  Text('${_dateCourte(DateTime.parse(v['date']))} · ${v['vendeur']}${(v['client'] ?? '').toString().isEmpty ? '' : ' · ${v['client']}'}',
                    maxLines: 1, overflow: TextOverflow.ellipsis, style: TextStyle(color: couleurTexteSecondairePalette, fontSize: 10)),
                  if (v['annulee'] == true) Padding(padding: const EdgeInsets.only(top: 4), child: pastille('Vente annulée', kRouge)),
                ])),
                SizedBox(width: 8),
                Column(crossAxisAlignment: CrossAxisAlignment.end, children: [
                  IconButton(tooltip: 'Afficher le reçu', visualDensity: VisualDensity.compact,
                    onPressed: () => afficherRecuVente(context, v),
                    icon: Icon(Icons.receipt_long_rounded, color: couleurAccentPalette, size: 19)),
                  Text(_prix(v['montant'], v['monnaie']),
                    style: TextStyle(color: v['annulee'] == true ? kRouge : const Color(0xFF3D806B), fontWeight: FontWeight.w900, fontSize: 12)),
                  if (v['annulee'] != true && (v['produitId'] != null || v['lignes'] is List))
                    IconButton(
                      tooltip: 'Annuler la vente',
                      visualDensity: VisualDensity.compact,
                      onPressed: estInviteLectureSeule ? null : () => annulerVente(v),
                      icon: Icon(Icons.undo_rounded, color: kRouge, size: 19),
                    ),
                  IconButton(
                    tooltip: 'Supprimer définitivement la vente',
                    visualDensity: VisualDensity.compact,
                    onPressed: estInviteLectureSeule ? null : () => supprimerVente(v),
                    icon: Icon(Icons.delete_outline_rounded, color: kRouge, size: 19),
                  ),
                ]),
              ])),
        ],
      ),
      bottomNavigationBar: navigationBoutique(context, 4),
    );
  }

  Widget _sectionDepenses(List<Map<String, dynamic>> depenses) {
    final usd = totalDepensesMonnaie(depenses, 'USD');
    final fc = totalDepensesMonnaie(depenses, 'FC');
    return Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
      Padding(padding: const EdgeInsets.only(top: 15, bottom: 7), child: Row(children: [
        Expanded(child: Text('Dépenses · 7 derniers jours', style: TextStyle(color: couleurTextePalette, fontSize: 17, fontWeight: FontWeight.w900))),
        IconButton(onPressed: estInviteLectureSeule ? null : ajouterDepense, tooltip: 'Ajouter une dépense', icon: Icon(Icons.add_circle_rounded, color: couleurAccentPalette)),
      ])),
      carte(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Row(children: [Expanded(child: Text(montant(usd, 'USD'), style: TextStyle(color: couleurAccentPalette, fontSize: 18, fontWeight: FontWeight.w900))), Expanded(child: Text(montant(fc, 'FC'), textAlign: TextAlign.end, style: TextStyle(color: couleurAccentPalette, fontSize: 18, fontWeight: FontWeight.w900)))]),
        SizedBox(height: 4),
        Text('Total des charges enregistrées, par devise.', style: TextStyle(color: couleurTexteSecondairePalette, fontSize: 10)),
        Align(alignment: Alignment.centerRight, child: TextButton(
          onPressed: () => Navigator.pushReplacement(context, MaterialPageRoute(builder: (_) => const DepensesScreen())),
          child: Text('Voir l’historique complet'),
        )),
        if (depenses.isEmpty) Padding(padding: EdgeInsets.only(top: 10), child: Text('Aucune dépense sur cette période.', style: TextStyle(color: couleurTexteSecondairePalette, fontSize: 11)))
        else ...depenses.take(8).map((d) => Padding(padding: const EdgeInsets.only(top: 9), child: Row(children: [
          Expanded(child: Text('${d['libelle']} · ${d['categorie']}', maxLines: 1, overflow: TextOverflow.ellipsis, style: TextStyle(color: couleurTextePalette, fontSize: 11, fontWeight: FontWeight.w600))),
          Text(montant((d['montant'] as num).toDouble(), d['monnaie']), style: TextStyle(color: couleurAccentFoncePalette, fontSize: 11, fontWeight: FontWeight.w800)),
          IconButton(tooltip: 'Supprimer cette dépense', visualDensity: VisualDensity.compact, onPressed: estInviteLectureSeule ? null : () => supprimerDepense(d), icon: Icon(Icons.delete_outline_rounded, color: kRouge, size: 18)),
        ]))),
      ])),
    ]);
  }

  Widget _margeBrute(String titre, List<Map<String, dynamic>> ventes, List<Map<String, dynamic>> depenses) {
    final usd = beneficeBrutMonnaie(ventes, 'USD');
    final fc = beneficeBrutMonnaie(ventes, 'FC');
    final netUsd = usd == null ? null : usd - totalDepensesMonnaie(depenses, 'USD');
    final netFc = fc == null ? null : fc - totalDepensesMonnaie(depenses, 'FC');
    final incomplet = usd == null || fc == null;
    return Container(
      margin: const EdgeInsets.symmetric(vertical: 7),
      padding: const EdgeInsets.all(17),
      decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(19), border: Border.all(color: couleurBordurePalette)),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Row(children: [Icon(Icons.trending_up_rounded, color: Color(0xFF3D806B)), SizedBox(width: 8), Expanded(child: Text(titre, style: TextStyle(color: couleurTextePalette, fontWeight: FontWeight.w900, fontSize: 14)))]),
        SizedBox(height: 6),
        if (incomplet) Text('Marge non disponible : complète le coût d’achat des articles vendus avant cette période.', style: TextStyle(color: couleurAccentFoncePalette, fontSize: 11))
        else ...[
          Row(children: [Expanded(child: Text(montant(usd, 'USD'), style: TextStyle(color: Color(0xFF3D806B), fontSize: 19, fontWeight: FontWeight.w900))), Expanded(child: Text(montant(fc, 'FC'), textAlign: TextAlign.end, style: TextStyle(color: Color(0xFF3D806B), fontSize: 18, fontWeight: FontWeight.w900)))]),
          SizedBox(height: 10),
          Text('BÉNÉFICE NET ESTIMÉ APRÈS DÉPENSES', style: TextStyle(color: couleurTexteSecondairePalette, fontSize: 9, fontWeight: FontWeight.w900, letterSpacing: 0.6)),
          SizedBox(height: 4),
          Row(children: [Expanded(child: Text(montant(netUsd!, 'USD'), style: TextStyle(color: netUsd >= 0 ? const Color(0xFF3D806B) : kRouge, fontSize: 17, fontWeight: FontWeight.w900))), Expanded(child: Text(montant(netFc!, 'FC'), textAlign: TextAlign.end, style: TextStyle(color: netFc >= 0 ? const Color(0xFF3D806B) : kRouge, fontSize: 17, fontWeight: FontWeight.w900)))]),
        ],
        SizedBox(height: 5),
        Text('Marge brute = ventes moins coût d’achat. Bénéfice net estimé = marge brute moins dépenses saisies.', style: TextStyle(color: couleurTexteSecondairePalette, fontSize: 10)),
      ]),
    );
  }

  Widget _resume(String titre, List<Map<String, dynamic>> ventes, Color couleur) {
    final usd = totalMonnaie(ventes, 'USD');
    final fc = totalMonnaie(ventes, 'FC');
    final taux = stockage.taux;
    final equivUsd = taux > 0 ? usd + fc / taux : null;
    return Container(
      width: double.infinity,
      margin: const EdgeInsets.symmetric(vertical: 6),
      padding: const EdgeInsets.all(19),
      decoration: BoxDecoration(
        gradient: LinearGradient(colors: [couleur, couleurAccentFoncePalette],
          begin: Alignment.topLeft, end: Alignment.bottomRight),
        borderRadius: BorderRadius.circular(21),
        boxShadow: const [BoxShadow(color: Color(0x124A382F), blurRadius: 14, offset: Offset(0, 6))],
      ),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Row(children: [
          Icon(Icons.insights_rounded, color: couleurAccentPalette, size: 18),
          SizedBox(width: 8),
          Expanded(child: Text(titre.toUpperCase(),
            style: TextStyle(color: Colors.white70, fontSize: 10, fontWeight: FontWeight.w900, letterSpacing: 1.1))),
          Container(padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 5),
            decoration: BoxDecoration(color: Colors.white.withValues(alpha: 0.10), borderRadius: BorderRadius.circular(20)),
            child: Text('${ventes.length} vente(s)', style: TextStyle(color: Colors.white, fontSize: 10, fontWeight: FontWeight.w700))),
        ]),
        SizedBox(height: 17),
        Row(children: [
          Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text('EN DOLLARS (USD)', style: TextStyle(color: Colors.white70, fontSize: 9, fontWeight: FontWeight.w800, letterSpacing: 0.7)),
            SizedBox(height: 5),
            Text(montant(usd, 'USD'), style: TextStyle(color: Colors.white, fontSize: 22, fontWeight: FontWeight.w900)),
          ])),
          Container(width: 1, height: 42, color: Colors.white24),
          SizedBox(width: 15),
          Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text('EN FRANCS (FC)', style: TextStyle(color: Colors.white70, fontSize: 9, fontWeight: FontWeight.w800, letterSpacing: 0.7)),
            SizedBox(height: 5),
            Text(montant(fc, 'FC'), style: TextStyle(color: Colors.white, fontSize: 20, fontWeight: FontWeight.w900)),
          ])),
        ]),
        if (equivUsd != null) ...[
          Padding(padding: EdgeInsets.symmetric(vertical: 13), child: Divider(color: Colors.white24, height: 1)),
          Row(children: [
            Expanded(child: Text('Équivalent estimé au taux enregistré', style: TextStyle(color: Colors.white70, fontSize: 10))),
            Text(montant(equivUsd, 'USD'), style: TextStyle(color: couleurAccentPalette, fontSize: 13, fontWeight: FontWeight.w900)),
          ]),
        ],
      ]),
    );
  }

  String _dateCourte(DateTime d) {
    final h = d.hour.toString().padLeft(2, '0');
    final m = d.minute.toString().padLeft(2, '0');
    final j = d.day.toString().padLeft(2, '0');
    final mo = d.month.toString().padLeft(2, '0');
    return '$j/$mo $h:$m';
  }
}
