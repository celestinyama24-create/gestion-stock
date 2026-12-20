import 'dart:convert';
import 'dart:typed_data';

import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:image_picker/image_picker.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() => runApp(const BabouchesApp());

// ===================== COULEURS =====================
const Color kBrun = Color(0xFF5D3A1A);
const Color kOcre = Color(0xFFC8843A);
const Color kTerre = Color(0xFFB5562B);
const Color kFond = Color(0xFFFBF5EC);
const Color kVert = Color(0xFF2E7D4F);
const Color kRouge = Color(0xFFC62828);

class BabouchesApp extends StatelessWidget {
  const BabouchesApp({super.key});

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'Jérémie Mapapa',
      debugShowCheckedModeBanner: false,
      theme: ThemeData(
        useMaterial3: true,
        colorScheme: ColorScheme.fromSeed(seedColor: kBrun, primary: kBrun, secondary: kOcre),
        scaffoldBackgroundColor: kFond,
        appBarTheme: const AppBarTheme(
          backgroundColor: kBrun,
          foregroundColor: Colors.white,
          centerTitle: true,
          elevation: 0,
        ),
        elevatedButtonTheme: ElevatedButtonThemeData(
          style: ElevatedButton.styleFrom(
            backgroundColor: kTerre,
            foregroundColor: Colors.white,
            shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
          ),
        ),
        inputDecorationTheme: InputDecorationTheme(
          filled: true,
          fillColor: Colors.white,
          border: OutlineInputBorder(borderRadius: BorderRadius.circular(14)),
        ),
      ),
      home: const AccueilScreen(),
    );
  }
}

// ===================== DONNÉES (stockées dans le téléphone) =====================
class Stockage {
  static const _cle = 'donnees_boutique';
  Map<String, dynamic> data = {};

  Future<void> charger() async {
    final prefs = await SharedPreferences.getInstance();
    final brut = prefs.getString(_cle);
    if (brut != null) {
      data = jsonDecode(brut) as Map<String, dynamic>;
    }
    data.putIfAbsent('produits', () => <dynamic>[]);
    data.putIfAbsent('ventes', () => <dynamic>[]);
    data.putIfAbsent('taux', () => 0.0);
    data.putIfAbsent('pin', () => '1234');
  }

  Future<void> sauver() async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(_cle, jsonEncode(data));
  }

  List<Map<String, dynamic>> get produits =>
      (data['produits'] as List).cast<Map<String, dynamic>>();

  List<Map<String, dynamic>> get ventes =>
      (data['ventes'] as List).cast<Map<String, dynamic>>();

  double get taux => (data['taux'] as num).toDouble();

  set taux(double valeur) => data['taux'] = valeur;

  String get pin => data['pin'] as String;
}

final Stockage stockage = Stockage();

const List<String> typesArticle = ['Babouche', 'Sac', 'Autre'];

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
  final details = [p['taille'], p['couleur']].where((e) => e != null && e.toString().isNotEmpty).join(' · ');
  final suite = details.isEmpty ? '' : ' · $details';
  return '$prefixe${p['nom']}$suite · ${montant((p['prixUsd'] as num).toDouble(), 'USD')} / ${montant((p['prixFc'] as num).toDouble(), 'FC')}';
}

double totalMonnaie(List<Map<String, dynamic>> ventes, String monnaie) {
  return ventes
      .where((v) => v['monnaie'] == monnaie)
      .fold(0.0, (somme, v) => somme + (v['montant'] as num).toDouble());
}

List<Map<String, dynamic>> ventesDuJour() {
  final maintenant = DateTime.now();
  return stockage.ventes.where((v) {
    final d = DateTime.parse(v['date']);
    return d.year == maintenant.year && d.month == maintenant.month && d.day == maintenant.day;
  }).toList();
}

Widget carte({required Widget child, Color? couleur, EdgeInsetsGeometry? marge}) {
  return Container(
    margin: marge ?? const EdgeInsets.symmetric(vertical: 6),
    padding: const EdgeInsets.all(16),
    decoration: BoxDecoration(
      color: couleur ?? Colors.white,
      borderRadius: BorderRadius.circular(18),
      border: Border.all(color: const Color(0xFFEBDCC8)),
    ),
    child: child,
  );
}

Widget pastille(String texte, Color couleur) {
  return Container(
    padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
    decoration: BoxDecoration(
      color: couleur.withOpacity(0.12),
      borderRadius: BorderRadius.circular(20),
    ),
    child: Text(texte, style: TextStyle(color: couleur, fontWeight: FontWeight.w600, fontSize: 13)),
  );
}

void message(BuildContext context, String texte) {
  ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(texte)));
}

// ===================== LOGO : BABOUCHE =====================
class BabouchePainter extends CustomPainter {
  final Color couleur;
  const BabouchePainter({required this.couleur});

  @override
  void paint(Canvas canvas, Size size) {
    final e = size.width / 100;
    final chemin = Path()
      ..moveTo(22 * e, 38 * e)
      ..cubicTo(22 * e, 28 * e, 34 * e, 24 * e, 50 * e, 24 * e)
      ..cubicTo(66 * e, 24 * e, 78 * e, 28 * e, 80 * e, 38 * e)
      ..lineTo(82 * e, 66 * e)
      ..cubicTo(82 * e, 75 * e, 76 * e, 80 * e, 66 * e, 80 * e)
      ..lineTo(36 * e, 80 * e)
      ..cubicTo(27 * e, 80 * e, 22 * e, 74 * e, 22 * e, 66 * e)
      ..close();
    canvas.drawPath(chemin, Paint()..color = couleur);
    final bride = Path()
      ..moveTo(33 * e, 48 * e)
      ..cubicTo(46 * e, 42 * e, 60 * e, 42 * e, 74 * e, 48 * e);
    canvas.drawPath(
      bride,
      Paint()
        ..color = Colors.white
        ..style = PaintingStyle.stroke
        ..strokeWidth = 3 * e
        ..strokeCap = StrokeCap.round,
    );
  }

  @override
  bool shouldRepaint(covariant BabouchePainter oldDelegate) => oldDelegate.couleur != couleur;
}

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
    backgroundColor: kOcre.withOpacity(0.18),
    child: Icon(iconeType(p['type'] as String), color: kTerre, size: taille),
  );
}

// ===================== ACCUEIL =====================
class AccueilScreen extends StatefulWidget {
  const AccueilScreen({super.key});

  @override
  State<AccueilScreen> createState() => _AccueilScreenState();
}

class _AccueilScreenState extends State<AccueilScreen> {
  bool pret = false;

  @override
  void initState() {
    super.initState();
    stockage.charger().then((_) {
      if (mounted) setState(() => pret = true);
    });
  }

  void ouvrir(Widget page) {
    Navigator.push(context, MaterialPageRoute(builder: (_) => page))
        .then((_) => setState(() {}));
  }

  @override
  Widget build(BuildContext context) {
    final aujourdhui = ventesDuJour();
    final usd = totalMonnaie(aujourdhui, 'USD');
    final fc = totalMonnaie(aujourdhui, 'FC');

    return Scaffold(
      body: !pret
          ? const Center(child: CircularProgressIndicator())
          : ListView(
              padding: EdgeInsets.zero,
              children: [
                // En-tête
                Container(
                  padding: const EdgeInsets.fromLTRB(20, 60, 20, 28),
                  decoration: const BoxDecoration(
                    gradient: LinearGradient(colors: [kBrun, kTerre], begin: Alignment.topLeft, end: Alignment.bottomRight),
                    borderRadius: BorderRadius.only(bottomLeft: Radius.circular(28), bottomRight: Radius.circular(28)),
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        children: [
                          Container(
                            width: 64,
                            height: 64,
                            padding: const EdgeInsets.all(8),
                            decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(18)),
                            child: CustomPaint(painter: BabouchePainter(couleur: kTerre)),
                          ),
                          const SizedBox(width: 14),
                          const Text('Bienvenue', style: TextStyle(color: Colors.white70, fontSize: 15)),
                        ],
                      ),
                      const SizedBox(height: 4),
                      const Text('Jérémie Mapapa',
                          style: TextStyle(color: Colors.white, fontSize: 26, fontWeight: FontWeight.bold)),
                      const SizedBox(height: 4),
                      const Text('Babouches et sacs', style: TextStyle(color: Colors.white70)),
                      const SizedBox(height: 20),
                      Container(
                        width: double.infinity,
                        padding: const EdgeInsets.all(16),
                        decoration: BoxDecoration(
                          color: Colors.white.withOpacity(0.15),
                          borderRadius: BorderRadius.circular(18),
                        ),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            const Text("Ventes d'aujourd'hui", style: TextStyle(color: Colors.white70)),
                            const SizedBox(height: 6),
                            Text(montant(usd, 'USD'),
                                style: const TextStyle(color: Colors.white, fontSize: 28, fontWeight: FontWeight.bold)),
                            Text(montant(fc, 'FC'),
                                style: const TextStyle(color: Colors.white, fontSize: 18)),
                            const SizedBox(height: 4),
                            Text('${aujourdhui.length} vente(s)', style: const TextStyle(color: Colors.white70)),
                          ],
                        ),
                      ),
                    ],
                  ),
                ),
                // Tuiles
                Padding(
                  padding: const EdgeInsets.all(16),
                  child: GridView.count(
                    shrinkWrap: true,
                    physics: const NeverScrollableScrollPhysics(),
                    crossAxisCount: 2,
                    mainAxisSpacing: 14,
                    crossAxisSpacing: 14,
                    childAspectRatio: 1.15,
                    children: [
                      _tuile('Nouvelle vente', Icons.point_of_sale, kTerre, () => ouvrir(const VenteScreen())),
                      _tuile('Articles', Icons.checkroom, kOcre, () => ouvrir(const ArticlesScreen())),
                      _tuile('Stock', Icons.inventory_2, kVert, () => ouvrir(const StockScreen())),
                      _tuile('Rapport', Icons.bar_chart, kBrun, () => ouvrir(const RapportScreen())),
                    ],
                  ),
                ),
              ],
            ),
    );
  }

  Widget _tuile(String titre, IconData icone, Color couleur, VoidCallback action) {
    return InkWell(
      borderRadius: BorderRadius.circular(20),
      onTap: action,
      child: Container(
        padding: const EdgeInsets.all(16),
        decoration: BoxDecoration(
          color: couleur,
          borderRadius: BorderRadius.circular(20),
          boxShadow: [BoxShadow(color: couleur.withOpacity(0.3), blurRadius: 10, offset: const Offset(0, 4))],
        ),
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Icon(icone, color: Colors.white, size: 40),
            const SizedBox(height: 10),
            Text(titre, style: const TextStyle(color: Colors.white, fontSize: 17, fontWeight: FontWeight.bold)),
          ],
        ),
      ),
    );
  }
}

// ===================== ARTICLES =====================
class ArticlesScreen extends StatefulWidget {
  const ArticlesScreen({super.key});

  @override
  State<ArticlesScreen> createState() => _ArticlesScreenState();
}

class _ArticlesScreenState extends State<ArticlesScreen> {
  void ajouter() {
    Navigator.push(context, MaterialPageRoute(builder: (_) => const NouvelArticleScreen()))
        .then((_) => setState(() {}));
  }

  @override
  Widget build(BuildContext context) {
    final liste = stockage.produits;
    return Scaffold(
      appBar: AppBar(title: const Text('Articles')),
      floatingActionButton: FloatingActionButton.extended(
        backgroundColor: kTerre,
        foregroundColor: Colors.white,
        onPressed: ajouter,
        icon: const Icon(Icons.add),
        label: const Text('Ajouter'),
      ),
      body: liste.isEmpty
          ? const Center(child: Text('Aucun article. Appuie sur Ajouter.'))
          : ListView.builder(
              padding: const EdgeInsets.all(16),
              itemCount: liste.length,
              itemBuilder: (context, i) {
                final p = liste[i];
                return carte(
                  child: Row(
                    children: [
                      vignette(p, 26),
                      const SizedBox(width: 14),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text('${p['nom']}  ·  ${p['reference'] ?? ''}', style: const TextStyle(fontSize: 16, fontWeight: FontWeight.bold)),
                            Text('${p['type']} · Taille ${p['taille']} · ${p['couleur']}',
                                style: const TextStyle(color: Colors.black54)),
                            const SizedBox(height: 8),
                            Wrap(spacing: 8, children: [
                              pastille(_prix(p['prixUsd'], 'USD'), kVert),
                              pastille(_prix(p['prixFc'], 'FC'), kBrun),
                            ]),
                          ],
                        ),
                      ),
                      IconButton(
                        icon: const Icon(Icons.delete_outline, color: kRouge),
                        onPressed: () async {
                          liste.removeAt(i);
                          await stockage.sauver();
                          setState(() {});
                        },
                      ),
                    ],
                  ),
                );
              },
            ),
    );
  }
}

class NouvelArticleScreen extends StatefulWidget {
  const NouvelArticleScreen({super.key});

  @override
  State<NouvelArticleScreen> createState() => _NouvelArticleScreenState();
}

class _NouvelArticleScreenState extends State<NouvelArticleScreen> {
  final reference = TextEditingController();
  final nom = TextEditingController();
  final taille = TextEditingController();
  final couleur = TextEditingController();
  final prixUsd = TextEditingController();
  final prixFc = TextEditingController();
  final stock = TextEditingController(text: '0');
  final seuil = TextEditingController(text: '3');
  String type = typesArticle.first;
  String? photo;

  Future<void> prendrePhoto() async {
    final image = await ImagePicker().pickImage(source: ImageSource.camera, maxWidth: 600, imageQuality: 70);
    if (image == null) return;
    final octets = await image.readAsBytes();
    setState(() => photo = base64Encode(octets));
  }

  Future<void> enregistrer() async {
    if (nom.text.trim().isEmpty) {
      message(context, "Donne un nom à l'article.");
      return;
    }
    final prixUsdValeur = double.tryParse(prixUsd.text.replaceAll(',', '.'));
    final prixFcValeur = double.tryParse(prixFc.text.replaceAll(',', '.'));
    final stockValeur = int.tryParse(stock.text);
    final seuilValeur = int.tryParse(seuil.text);
    if (prixUsdValeur == null || prixFcValeur == null || prixUsdValeur < 0 || prixFcValeur < 0) {
      message(context, 'Saisis des prix valides et positifs ou égaux à zéro.');
      return;
    }
    if (stockValeur == null || stockValeur < 0 || seuilValeur == null || seuilValeur < 0) {
      message(context, 'Le stock et le seuil doivent être des nombres entiers positifs ou nuls.');
      return;
    }
    final id = DateTime.now().millisecondsSinceEpoch.toString();
    var ref = reference.text.trim().toUpperCase();
    if (ref.isEmpty) {
      ref = 'ART-${id.substring(id.length - 5)}';
    }
    if (stockage.produits.any((p) => (p['reference'] ?? '') == ref)) {
      message(context, 'La référence $ref existe déjà. Choisis-en une autre.');
      return;
    }
    stockage.produits.add({
      'id': id,
      'reference': ref,
      'nom': nom.text.trim(),
      'type': type,
      'taille': taille.text.trim(),
      'couleur': couleur.text.trim(),
      'prixUsd': prixUsdValeur,
      'prixFc': prixFcValeur,
      'stock': stockValeur,
      'seuil': seuilValeur,
      'photo': photo,
    });
    await stockage.sauver();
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
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Nouvel article')),
      body: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          carte(
            child: Column(
              children: [
                photo == null
                    ? Container(
                        height: 140,
                        width: double.infinity,
                        decoration: BoxDecoration(
                          color: kOcre.withOpacity(0.12),
                          borderRadius: BorderRadius.circular(14),
                        ),
                        child: const Icon(Icons.camera_alt, size: 48, color: kTerre),
                      )
                    : ClipRRect(
                        borderRadius: BorderRadius.circular(14),
                        child: Image.memory(base64Decode(photo!), height: 140, width: double.infinity, fit: BoxFit.cover),
                      ),
                const SizedBox(height: 10),
                OutlinedButton.icon(
                  onPressed: prendrePhoto,
                  icon: const Icon(Icons.camera_alt),
                  label: Text(photo == null ? 'Prendre une photo' : 'Reprendre la photo'),
                ),
              ],
            ),
          ),
          carte(
            child: Column(
              children: [
                _champ(reference, 'Référence (vide = automatique, ex. BAB-01)'),
                DropdownButtonFormField<String>(
                  value: type,
                  decoration: const InputDecoration(labelText: 'Type'),
                  items: typesArticle.map((t) => DropdownMenuItem(value: t, child: Text(t))).toList(),
                  onChanged: (v) => setState(() => type = v ?? type),
                ),
                const SizedBox(height: 12),
                _champ(nom, 'Nom (ex. Babouche cuir noir)'),
                _champ(taille, 'Taille'),
                _champ(couleur, 'Couleur'),
              ],
            ),
          ),
          carte(
            child: Column(
              children: [
                _champ(prixUsd, 'Prix en \$', clavier: TextInputType.number),
                _champ(prixFc, 'Prix en FC', clavier: TextInputType.number),
              ],
            ),
          ),
          carte(
            child: Column(
              children: [
                _champ(stock, 'Quantité en stock', clavier: TextInputType.number),
                _champ(seuil, 'Alerte si stock inférieur ou égal à', clavier: TextInputType.number),
              ],
            ),
          ),
          const SizedBox(height: 10),
          SizedBox(
            height: 56,
            child: ElevatedButton(
              onPressed: enregistrer,
              child: const Text('Enregistrer', style: TextStyle(fontSize: 18)),
            ),
          ),
        ],
      ),
    );
  }
}

// ===================== NOUVELLE VENTE =====================
class VenteScreen extends StatefulWidget {
  const VenteScreen({super.key});

  @override
  State<VenteScreen> createState() => _VenteScreenState();
}

class _VenteScreenState extends State<VenteScreen> {
  String? produitId;
  String monnaie = 'USD';
  int quantite = 1;
  final vendeur = TextEditingController();

  Map<String, dynamic>? get produit {
    for (final p in stockage.produits) {
      if (p['id'] == produitId) return p;
    }
    return null;
  }

  Future<void> enregistrer() async {
    final p = produit;
    if (p == null) {
      message(context, 'Choisis un article.');
      return;
    }
    if (quantite <= 0) {
      message(context, 'La quantité doit être supérieure à 0.');
      return;
    }
    if ((p['stock'] as num).toInt() < quantite) {
      message(context, 'Stock insuffisant : il reste ${p['stock']}.');
      return;
    }
    final prix = monnaie == 'USD' ? (p['prixUsd'] as num).toDouble() : (p['prixFc'] as num).toDouble();
    p['stock'] = (p['stock'] as num).toInt() - quantite;
    stockage.ventes.add({
      'date': DateTime.now().toIso8601String(),
      'produit': '${p['nom']} (${p['type']})',
      'quantite': quantite,
      'monnaie': monnaie,
      'montant': prix * quantite,
      'vendeur': vendeur.text.trim().isEmpty ? 'Vendeur' : vendeur.text.trim(),
    });
    await stockage.sauver();
    setState(() => quantite = 1);
    if (mounted) message(context, 'Vente enregistrée ✅');
  }

  @override
  Widget build(BuildContext context) {
    final p = produit;
    final prix = p == null
        ? 0.0
        : (monnaie == 'USD' ? (p['prixUsd'] as num).toDouble() : (p['prixFc'] as num).toDouble());
    final total = prix * quantite;

    return Scaffold(
      appBar: AppBar(title: const Text('Nouvelle vente')),
      body: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          carte(
            child: DropdownButtonFormField<String>(
              value: produitId,
              isExpanded: true,
              decoration: const InputDecoration(labelText: 'Article'),
              items: stockage.produits
                  .map((p) => DropdownMenuItem(
                        value: p['id'] as String,
                        child: Text('${libelleArticle(p)} · stock ${p['stock']}', overflow: TextOverflow.ellipsis),
                      ))
                  .toList(),
              onChanged: (v) => setState(() => produitId = v),
            ),
          ),
          carte(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Text('Monnaie', style: TextStyle(fontWeight: FontWeight.bold)),
                const SizedBox(height: 10),
                SegmentedButton<String>(
                  segments: const [
                    ButtonSegment(value: 'USD', label: Text('Dollars (\$)')),
                    ButtonSegment(value: 'FC', label: Text('Francs (FC)')),
                  ],
                  selected: {monnaie},
                  onSelectionChanged: (s) => setState(() => monnaie = s.first),
                ),
              ],
            ),
          ),
          carte(
            child: Column(
              children: [
                const Text('Quantité', style: TextStyle(fontWeight: FontWeight.bold)),
                const SizedBox(height: 8),
                Row(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    IconButton.filledTonal(
                      iconSize: 28,
                      onPressed: () => setState(() => quantite = quantite > 1 ? quantite - 1 : 1),
                      icon: const Icon(Icons.remove),
                    ),
                    SizedBox(
                      width: 80,
                      child: Text('$quantite',
                          textAlign: TextAlign.center,
                          style: const TextStyle(fontSize: 32, fontWeight: FontWeight.bold)),
                    ),
                    IconButton.filledTonal(
                      iconSize: 28,
                      onPressed: () => setState(() => quantite++),
                      icon: const Icon(Icons.add),
                    ),
                  ],
                ),
              ],
            ),
          ),
          carte(
            child: TextField(
              controller: vendeur,
              decoration: const InputDecoration(labelText: 'Nom du vendeur'),
            ),
          ),
          const SizedBox(height: 8),
          Container(
            padding: const EdgeInsets.all(20),
            decoration: BoxDecoration(color: kBrun, borderRadius: BorderRadius.circular(18)),
            child: Column(
              children: [
                const Text('Total à payer', style: TextStyle(color: Colors.white70)),
                const SizedBox(height: 6),
                Text(montant(total, monnaie),
                    style: const TextStyle(color: Colors.white, fontSize: 32, fontWeight: FontWeight.bold)),
              ],
            ),
          ),
          const SizedBox(height: 16),
          SizedBox(
            height: 60,
            child: ElevatedButton.icon(
              onPressed: enregistrer,
              icon: const Icon(Icons.check_circle_outline),
              label: const Text('Enregistrer la vente', style: TextStyle(fontSize: 18)),
            ),
          ),
        ],
      ),
    );
  }
}

// ===================== STOCK =====================
class StockScreen extends StatefulWidget {
  const StockScreen({super.key});

  @override
  State<StockScreen> createState() => _StockScreenState();
}

class _StockScreenState extends State<StockScreen> {
  Future<void> modifierStock(Map<String, dynamic> p) async {
    final c = TextEditingController(text: '${p['stock']}');
    final nouveau = await showDialog<int>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text('Stock de ${p['nom']}'),
        content: TextField(controller: c, keyboardType: TextInputType.number),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('Annuler')),
          ElevatedButton(
            onPressed: () => Navigator.pop(ctx, int.tryParse(c.text)),
            child: const Text('Valider'),
          ),
        ],
      ),
    );
    if (nouveau != null) {
      if (nouveau < 0) {
        message(context, 'Le stock ne peut pas être négatif.');
        return;
      }
      p['stock'] = nouveau;
      await stockage.sauver();
      setState(() {});
    }
  }

  @override
  Widget build(BuildContext context) {
    final liste = stockage.produits;
    final alertes = liste.where((p) => (p['stock'] as num).toInt() <= (p['seuil'] as num).toInt()).length;
    return Scaffold(
      appBar: AppBar(title: const Text('Stock')),
      body: liste.isEmpty
          ? const Center(child: Text('Aucun article enregistré.'))
          : ListView(
              padding: const EdgeInsets.all(16),
              children: [
                if (alertes > 0)
                  carte(
                    couleur: kRouge.withOpacity(0.08),
                    child: Row(
                      children: [
                        const Icon(Icons.warning_amber_rounded, color: kRouge, size: 30),
                        const SizedBox(width: 12),
                        Expanded(
                          child: Text('$alertes article(s) à réapprovisionner',
                              style: const TextStyle(color: kRouge, fontWeight: FontWeight.bold, fontSize: 16)),
                        ),
                      ],
                    ),
                  ),
                for (final p in liste)
                  Builder(builder: (context) {
                    final stock = (p['stock'] as num).toInt();
                    final seuil = (p['seuil'] as num).toInt();
                    final alerte = stock <= seuil;
                    final couleur = alerte ? kRouge : kVert;
                    return carte(
                      couleur: alerte ? kRouge.withOpacity(0.06) : null,
                      child: Row(
                        children: [
                          CircleAvatar(
                            radius: 24,
                            backgroundColor: couleur.withOpacity(0.15),
                            child: Icon(iconeType(p['type']), color: couleur),
                          ),
                          const SizedBox(width: 14),
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text('${p['nom']} ${p['taille']} ${p['couleur']}', style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 16)),
                                Text('Réf. ${p['reference'] ?? '-'}', style: const TextStyle(color: Colors.black54)),
                                const SizedBox(height: 4),
                                pastille(alerte ? 'Stock faible' : 'Stock suffisant', couleur),
                              ],
                            ),
                          ),
                          InkWell(
                            borderRadius: BorderRadius.circular(14),
                            onTap: () => modifierStock(p),
                            child: Container(
                              padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
                              decoration: BoxDecoration(
                                color: couleur,
                                borderRadius: BorderRadius.circular(14),
                              ),
                              child: Text('$stock',
                                  style: const TextStyle(color: Colors.white, fontSize: 22, fontWeight: FontWeight.bold)),
                            ),
                          ),
                        ],
                      ),
                    );
                  }),
              ],
            ),
    );
  }
}

// ===================== RAPPORT (propriétaire, code PIN) =====================
class RapportScreen extends StatefulWidget {
  const RapportScreen({super.key});

  @override
  State<RapportScreen> createState() => _RapportScreenState();
}

class _RapportScreenState extends State<RapportScreen> {
  bool deverrouille = false;
  final tauxCtrl = TextEditingController();

  @override
  void initState() {
    super.initState();
    tauxCtrl.text = stockage.taux > 0 ? stockage.taux.toStringAsFixed(0) : '';
    WidgetsBinding.instance.addPostFrameCallback((_) => demanderPin());
  }

  Future<void> demanderPin() async {
    final c = TextEditingController();
    final bon = await showDialog<bool>(
      context: context,
      barrierDismissible: false,
      builder: (ctx) => AlertDialog(
        title: const Text('Code du propriétaire'),
        content: TextField(
          controller: c,
          obscureText: true,
          keyboardType: TextInputType.number,
          decoration: const InputDecoration(labelText: 'Code PIN'),
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('Annuler')),
          ElevatedButton(
            onPressed: () => Navigator.pop(ctx, c.text == stockage.pin),
            child: const Text('Ouvrir'),
          ),
        ],
      ),
    );
    if (!mounted) return;
    if (bon == true) {
      setState(() => deverrouille = true);
    } else {
      Navigator.pop(context);
    }
  }

  Future<void> changerPin() async {
    final actuel = TextEditingController();
    final nouveau = TextEditingController();
    final confirme = TextEditingController();
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Changer le code'),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            TextField(controller: actuel, obscureText: true, keyboardType: TextInputType.number,
                decoration: const InputDecoration(labelText: 'Code actuel')),
            const SizedBox(height: 8),
            TextField(controller: nouveau, obscureText: true, keyboardType: TextInputType.number,
                decoration: const InputDecoration(labelText: 'Nouveau code')),
            const SizedBox(height: 8),
            TextField(controller: confirme, obscureText: true, keyboardType: TextInputType.number,
                decoration: const InputDecoration(labelText: 'Confirmer le nouveau code')),
          ],
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('Annuler')),
          ElevatedButton(onPressed: () => Navigator.pop(ctx, true), child: const Text('Valider')),
        ],
      ),
    );
    if (ok != true || !mounted) return;
    String? erreur;
    if (actuel.text != stockage.pin) {
      erreur = 'Le code actuel est incorrect.';
    } else if (nouveau.text.length < 4) {
      erreur = 'Le nouveau code doit faire au moins 4 chiffres.';
    } else if (nouveau.text != confirme.text) {
      erreur = 'Les deux nouveaux codes ne sont pas identiques.';
    }
    if (erreur != null) {
      message(context, erreur);
      return;
    }
    stockage.data['pin'] = nouveau.text;
    await stockage.sauver();
    if (mounted) message(context, 'Code changé.');
  }

  Future<void> exporterDonnees() async {
    try {
      final sauvegarde = <String, dynamic>{
        'format': 'gestion_stock_backup',
        'version': 1,
        'exportedAt': DateTime.now().toIso8601String(),
        'data': stockage.data,
      };
      final octets = Uint8List.fromList(utf8.encode(jsonEncode(sauvegarde)));
      final nom = 'gestion-stock-${DateTime.now().toIso8601String().replaceAll(':', '-')}.json';
      final chemin = await FilePicker.platform.saveFile(
        dialogTitle: 'Enregistrer la sauvegarde',
        fileName: nom,
        bytes: octets,
      );
      if (chemin != null && mounted) {
        message(context, 'Sauvegarde créée. Conserve ce fichier en lieu sûr.');
      }
    } catch (e) {
      if (mounted) message(context, 'Échec de la sauvegarde : $e');
    }
  }

  Future<void> importerDonnees() async {
    try {
      final resultat = await FilePicker.platform.pickFiles(
        type: FileType.custom,
        allowedExtensions: ['json'],
        withData: true,
      );
      if (resultat == null || resultat.files.isEmpty) return;
      final octets = resultat.files.single.bytes;
      if (octets == null) {
        message(context, 'Impossible de lire ce fichier.');
        return;
      }
      final contenu = jsonDecode(utf8.decode(octets));
      if (contenu is! Map || contenu['format'] != 'gestion_stock_backup' || contenu['version'] != 1 || contenu['data'] is! Map) {
        message(context, 'Ce fichier n’est pas une sauvegarde reconnue de Gestion Stock.');
        return;
      }
      final donnees = Map<String, dynamic>.from(contenu['data'] as Map);
      final produits = donnees['produits'];
      final ventes = donnees['ventes'];
      if (produits is! List || ventes is! List ||
          produits.any((p) => p is! Map || p['nom'] == null || p['stock'] is! num) ||
          ventes.any((v) => v is! Map || v['date'] == null || v['montant'] is! num)) {
        message(context, 'La sauvegarde est incomplète ou contient des données invalides.');
        return;
      }
      final confirmer = await showDialog<bool>(
        context: context,
        builder: (ctx) => AlertDialog(
          title: const Text('Restaurer la sauvegarde ?'),
          content: Text('Cette opération remplacera les données actuelles par ${produits.length} article(s) et ${ventes.length} vente(s). Fais d’abord une sauvegarde actuelle si tu veux la conserver.'),
          actions: [
            TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('Annuler')),
            ElevatedButton(onPressed: () => Navigator.pop(ctx, true), child: const Text('Remplacer les données')),
          ],
        ),
      );
      if (confirmer != true || !mounted) return;
      donnees.putIfAbsent('taux', () => 0.0);
      donnees.putIfAbsent('pin', () => '1234');
      stockage.data = donnees;
      await stockage.sauver();
      if (mounted) {
        setState(() {});
        message(context, 'Sauvegarde restaurée avec succès.');
      }
    } catch (e) {
      if (mounted) message(context, 'Impossible de restaurer ce fichier : $e');
    }
  }

  Future<void> enregistrerTaux() async {
    final valeur = double.tryParse(tauxCtrl.text.replaceAll(',', '.'));
    if (valeur == null || valeur <= 0) {
      message(context, 'Saisis un taux de change supérieur à zéro.');
      return;
    }
    stockage.taux = valeur;
    await stockage.sauver();
    if (mounted) {
      message(context, 'Taux enregistré.');
      setState(() {});
    }
  }

  @override
  Widget build(BuildContext context) {
    if (!deverrouille) {
      return Scaffold(appBar: AppBar(title: const Text('Rapport')), body: const SizedBox());
    }
    final maintenant = DateTime.now();
    final aujourdhui = ventesDuJour();
    final semaine = stockage.ventes.where((v) {
      final jours = maintenant.difference(DateTime.parse(v['date'])).inDays;
      return jours >= 0 && jours < 7;
    }).toList();
    final historique = [...stockage.ventes]..sort((a, b) => b['date'].compareTo(a['date']));

    return Scaffold(
      appBar: AppBar(
        title: const Text('Rapport'),
        actions: [
          IconButton(icon: const Icon(Icons.backup_outlined), tooltip: 'Sauvegarder les données', onPressed: exporterDonnees),
          IconButton(icon: const Icon(Icons.restore), tooltip: 'Restaurer une sauvegarde', onPressed: importerDonnees),
          IconButton(icon: const Icon(Icons.lock_reset), tooltip: 'Changer le code', onPressed: changerPin),
        ],
      ),
      body: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          Text('Propriétaire : Jérémie Mapapa',
              style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 16, color: kBrun)),
          const SizedBox(height: 12),
          _resume('Aujourd\'hui', aujourdhui, kTerre),
          _resume('7 derniers jours', semaine, kBrun),
          carte(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Text('Taux du jour', style: TextStyle(fontWeight: FontWeight.bold)),
                const SizedBox(height: 4),
                const Text('Combien de FC pour 1 \$ ?', style: TextStyle(color: Colors.black54)),
                const SizedBox(height: 10),
                TextField(
                  controller: tauxCtrl,
                  keyboardType: TextInputType.number,
                  decoration: const InputDecoration(labelText: 'Taux (FC pour 1 \$)'),
                ),
                const SizedBox(height: 10),
                ElevatedButton(onPressed: enregistrerTaux, child: const Text('Enregistrer le taux')),
              ],
            ),
          ),
          const SizedBox(height: 8),
          const Text('Dernières ventes', style: TextStyle(fontSize: 18, fontWeight: FontWeight.bold)),
          const SizedBox(height: 4),
          if (historique.isEmpty)
            carte(child: const Text('Aucune vente pour le moment.')),
          for (final v in historique.take(100))
            carte(
              child: Row(
                children: [
                  CircleAvatar(
                    backgroundColor: kOcre.withOpacity(0.18),
                    child: const Icon(Icons.receipt_long, color: kTerre),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text('${v['quantite']} x ${v['produit']}',
                            style: const TextStyle(fontWeight: FontWeight.bold)),
                        Text('${_dateCourte(DateTime.parse(v['date']))} · ${v['vendeur']}',
                            style: const TextStyle(color: Colors.black54, fontSize: 13)),
                      ],
                    ),
                  ),
                  Text(_prix(v['montant'], v['monnaie']),
                      style: const TextStyle(fontWeight: FontWeight.bold, color: kVert)),
                ],
              ),
            ),
        ],
      ),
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
      padding: const EdgeInsets.all(18),
      decoration: BoxDecoration(color: couleur, borderRadius: BorderRadius.circular(18)),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(titre, style: const TextStyle(color: Colors.white70, fontSize: 15)),
          const SizedBox(height: 6),
          Text(montant(usd, 'USD'),
              style: const TextStyle(color: Colors.white, fontSize: 26, fontWeight: FontWeight.bold)),
          Text(montant(fc, 'FC'), style: const TextStyle(color: Colors.white, fontSize: 18)),
          const SizedBox(height: 6),
          Text('${ventes.length} vente(s)', style: const TextStyle(color: Colors.white70)),
          if (equivUsd != null)
            Text('Total estimé : ${montant(equivUsd, 'USD')}',
                style: const TextStyle(color: Colors.white70)),
        ],
      ),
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
