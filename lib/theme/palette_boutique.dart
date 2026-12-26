import 'package:flutter/material.dart';
import 'package:shared_preferences/shared_preferences.dart';
class PaletteBoutique {
 final String nom; final Color principale; final Color secondaire; final Color fond; final Color barre;
 const PaletteBoutique(this.nom,this.principale,this.secondaire,this.fond,this.barre);
}
const List<PaletteBoutique> palettesBoutique=[
 PaletteBoutique('Bleu nuit & turquoise',Color(0xFF17324D),Color(0xFF17A6A1),Color(0xFFF3F7FA),Color(0xFF10283D)),
 PaletteBoutique('Bleu glacier',Color(0xFF245B78),Color(0xFF56B4C5),Color(0xFFF2F8FA),Color(0xFF173D53)),
 PaletteBoutique('Vert émeraude',Color(0xFF205B45),Color(0xFF58A77D),Color(0xFFF1F8F3),Color(0xFF194634)),
 PaletteBoutique('Violet élégant',Color(0xFF563B78),Color(0xFFA184C8),Color(0xFFF7F3FA),Color(0xFF392653)),
 PaletteBoutique('Noir & or',Color(0xFF292929),Color(0xFFC6A15B),Color(0xFFF6F4EF),Color(0xFF202020)),
];
final ValueNotifier<int> paletteBoutiqueIndex=ValueNotifier<int>(0);
PaletteBoutique get paletteBoutique=>palettesBoutique[paletteBoutiqueIndex.value.clamp(0,palettesBoutique.length-1).toInt()];
Future<void> chargerPaletteBoutique() async {final p=await SharedPreferences.getInstance();paletteBoutiqueIndex.value=(p.getInt('apparence_palette')??0).clamp(0,palettesBoutique.length-1).toInt();}
Future<void> choisirPaletteBoutique(int i) async {if(i<0||i>=palettesBoutique.length)return;paletteBoutiqueIndex.value=i;final p=await SharedPreferences.getInstance();await p.setInt('apparence_palette',i);}

Color get couleurTextePalette => paletteBoutique.barre;
Color get couleurTexteSecondairePalette => Color.lerp(paletteBoutique.barre, paletteBoutique.fond, 0.42)!;
Color get couleurAccentPalette => paletteBoutique.secondaire;
Color get couleurAccentFoncePalette => paletteBoutique.principale;
Color get couleurFondPalette => paletteBoutique.fond;
Color get couleurBordurePalette => paletteBoutique.secondaire.withValues(alpha: 0.22);
Color get couleurAccentDoucePalette => paletteBoutique.secondaire.withValues(alpha: 0.14);
