import 'package:flutter/material.dart';
import '../services/cloud_sync_service.dart';
import 'discussion_screen.dart';
import '../theme/palette_boutique.dart';

class CentreNotificationsScreen extends StatefulWidget {
  const CentreNotificationsScreen({super.key});
  @override
  State<CentreNotificationsScreen> createState() => _CentreNotificationsScreenState();
}

class _CentreNotificationsScreenState extends State<CentreNotificationsScreen> with WidgetsBindingObserver {
  List<Map<String, dynamic>> _notifications = [];
  bool _chargement = true;
  bool _actionEnCours = false;
  String? _erreur;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _charger();
  }

  Future<void> _charger() async {
    try {
      final resultat = await CloudSyncService.instance.lireNotifications(limite: 100);
      if (!mounted) return;
      setState(() { _notifications = resultat; _chargement = false; _erreur = null; });
    } catch (_) {
      if (!mounted) return;
      setState(() { _chargement = false; _erreur = 'Impossible de charger les notifications. Vérifie ta connexion.'; });
    }
  }

  Future<void> _marquerLue(Map<String, dynamic> notification) async {
    if (notification['is_read'] == true) return;
    try {
      await CloudSyncService.instance.marquerNotificationLue(notification['id'].toString());
      if (mounted) setState(() => notification['is_read'] = true);
    } catch (_) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Impossible de mettre à jour cette notification.')));
    }
  }

  Future<void> _repondreAuMessage(Map<String, dynamic> notification) async {
    final boutiqueId = notification['boutique_id']?.toString();
    if (boutiqueId == null || boutiqueId.isEmpty) return;
    try {
      final boutiques = await CloudSyncService.instance.mesBoutiques();
      Map<String, dynamic>? membre;
      for (final item in boutiques) {
        if (item['boutique_id']?.toString() == boutiqueId) {
          membre = item;
          break;
        }
      }
      if (membre == null) {
        if (mounted) ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Cette boutique n’est plus accessible avec ce compte.')),
        );
        return;
      }
      if (notification['is_read'] != true) {
        await CloudSyncService.instance.marquerNotificationLue(notification['id'].toString());
        notification['is_read'] = true;
      }
      final relation = membre['boutiques'];
      final nom = relation is Map ? (relation['name'] ?? 'Boutique').toString() : 'Boutique';
      if (!mounted) return;
      await Navigator.push(context, MaterialPageRoute(builder: (_) => DiscussionScreen(
        boutiqueId: boutiqueId,
        nomBoutique: nom,
        lectureSeule: membre?['role']?.toString() == 'viewer',
      )));
      if (mounted) _charger();
    } catch (_) {
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Impossible d’ouvrir la discussion. Vérifie ta connexion.')),
      );
    }
  }

  Future<void> _toutMarquerLu() async {
    if (_actionEnCours) return;
    setState(() => _actionEnCours = true);
    try {
      await CloudSyncService.instance.marquerToutesNotificationsLues();
      if (!mounted) return;
      setState(() { for (final n in _notifications) { n['is_read'] = true; } });
    } catch (_) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Impossible de mettre à jour les notifications.')));
    } finally {
      if (mounted) setState(() => _actionEnCours = false);
    }
  }

  String _date(dynamic valeur) {
    final date = DateTime.tryParse(valeur?.toString() ?? '')?.toLocal();
    if (date == null) return '';
    final jour = date.day.toString().padLeft(2, '0');
    final mois = date.month.toString().padLeft(2, '0');
    final heure = date.hour.toString().padLeft(2, '0');
    final minute = date.minute.toString().padLeft(2, '0');
    final annee = date.year.toString();
    return '$jour/$mois/$annee · $heure:$minute';
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) {
      _charger();
    }
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final palette = paletteBoutique;
    final nonLues = _notifications.where((n) => n['is_read'] != true).length;
    return Scaffold(
      backgroundColor: palette.fond,
      appBar: AppBar(
        backgroundColor: palette.barre,
        foregroundColor: Colors.white,
        title: const Text('Notifications'),
        actions: [
          if (nonLues > 0)
            TextButton(
              onPressed: _actionEnCours ? null : _toutMarquerLu,
              child: const Text('Tout lire', style: TextStyle(color: Colors.white)),
            ),
        ],
      ),
      body: _chargement
          ? Center(child: CircularProgressIndicator(color: palette.secondaire))
          : _erreur != null
              ? Center(child: Column(mainAxisSize: MainAxisSize.min, children: [
                  Text(_erreur!, textAlign: TextAlign.center),
                  const SizedBox(height: 10),
                  OutlinedButton.icon(onPressed: _charger, icon: const Icon(Icons.refresh), label: const Text('Réessayer')),
                ]))
              : _notifications.isEmpty
                  ? Center(child: Padding(
                      padding: EdgeInsets.all(28),
                      child: Column(mainAxisSize: MainAxisSize.min, children: [
                        Icon(Icons.notifications_none_rounded, size: 54, color: palette.secondaire),
                        SizedBox(height: 12),
                        Text('Aucune notification', style: TextStyle(color: palette.barre, fontWeight: FontWeight.w800, fontSize: 17)),
                        SizedBox(height: 5),
                        Text('Les nouvelles ventes et les nouveaux messages de ta boutique apparaîtront ici.', textAlign: TextAlign.center, style: TextStyle(color: Theme.of(context).colorScheme.onSurfaceVariant)),
                      ]),
                    ))
                  : RefreshIndicator(
                      color: palette.barre,
                      onRefresh: _charger,
                      child: ListView.separated(
                        padding: const EdgeInsets.all(16),
                        itemCount: _notifications.length,
                        separatorBuilder: (_, __) => const SizedBox(height: 9),
                        itemBuilder: (context, index) {
                          final item = _notifications[index];
                          final lue = item['is_read'] == true;
                          return Material(
                            color: lue ? Theme.of(context).colorScheme.surface : palette.secondaire.withValues(alpha: 0.13),
                            borderRadius: BorderRadius.circular(15),
                            child: InkWell(
                              borderRadius: BorderRadius.circular(15),
                              onTap: () => _marquerLue(item),
                              child: Padding(
                                padding: const EdgeInsets.all(14),
                                child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
                                  Container(
                                    width: 38, height: 38,
                                    decoration: BoxDecoration(color: palette.secondaire.withValues(alpha: 0.15), borderRadius: BorderRadius.circular(12)),
                                    child: Icon((item['title']?.toString().toLowerCase().contains('vente') ?? false) ? Icons.point_of_sale_rounded : Icons.forum_outlined, color: palette.barre),
                                  ),
                                  const SizedBox(width: 11),
                                  Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                                    Text(item['title']?.toString() ?? 'Activité de la boutique', style: TextStyle(color: palette.barre, fontWeight: FontWeight.w800)),
                                    const SizedBox(height: 4),
                                    Text(item['body']?.toString() ?? '', style: const TextStyle(color: Color(0xFF6F6259), fontSize: 13)),
                                    const SizedBox(height: 7),
                                    Text(_date(item['created_at']), style: TextStyle(color: Theme.of(context).colorScheme.onSurfaceVariant, fontSize: 10)),
                                    if (item['message_id'] != null && item['boutique_id'] != null)
                                      Align(
                                        alignment: Alignment.centerLeft,
                                        child: Padding(
                                          padding: const EdgeInsets.only(top: 8),
                                          child: TextButton.icon(
                                            onPressed: () => _repondreAuMessage(item),
                                            icon: const Icon(Icons.reply_rounded, size: 17),
                                            label: const Text('Répondre au message'),
                                            style: TextButton.styleFrom(
                                              foregroundColor: palette.barre,
                                              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 7),
                                            ),
                                          ),
                                        ),
                                      ),
                                  ])),
                                  if (!lue) Padding(
                                    padding: EdgeInsets.only(left: 7, top: 5),
                                    child: Icon(Icons.circle, size: 9, color: palette.secondaire),
                                  ),
                                ]),
                              ),
                            ),
                          );
                        },
                      ),
                    ),
    );
  }
}
