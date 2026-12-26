import 'dart:async';

import 'package:flutter/material.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../services/cloud_sync_service.dart';
import '../theme/palette_boutique.dart';

class DiscussionScreen extends StatefulWidget {
  final String boutiqueId;
  final String nomBoutique;
  final bool lectureSeule;

  const DiscussionScreen({
    super.key,
    required this.boutiqueId,
    required this.nomBoutique,
    this.lectureSeule = false,
  });

  @override
  State<DiscussionScreen> createState() => _DiscussionScreenState();
}

class _DiscussionScreenState extends State<DiscussionScreen> with WidgetsBindingObserver {

  final TextEditingController _messageCtrl = TextEditingController();
  final ScrollController _scrollCtrl = ScrollController();
  List<Map<String, dynamic>> _messages = [];
  RealtimeChannel? _channel;
  bool _chargement = true;
  bool _envoi = false;
  String? _erreur;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _chargerMessages();
    _channel = CloudSyncService.instance.ecouterMessages(
      boutiqueId: widget.boutiqueId,
      onMessage: () => _chargerMessages(),
    );
  }

  Future<void> _chargerMessages() async {
    try {
      final avant = await CloudSyncService.instance.lireMessages(widget.boutiqueId);
      await CloudSyncService.instance.marquerMessagesLus(widget.boutiqueId, avant.map((m) => m['id'].toString()).toList());
      final resultat = await CloudSyncService.instance.lireMessages(widget.boutiqueId);
      if (!mounted) return;
      setState(() {
        _messages = resultat;
        _chargement = false;
        _erreur = null;
      });
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (_scrollCtrl.hasClients) {
          _scrollCtrl.animateTo(
            _scrollCtrl.position.maxScrollExtent,
            duration: const Duration(milliseconds: 220),
            curve: Curves.easeOut,
          );
        }
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _chargement = false;
        _erreur = 'Impossible de charger les messages. Vérifie ta connexion.';
      });
    }
  }

  Future<void> _envoyer() async {
    if (widget.lectureSeule) return;
    final texte = _messageCtrl.text.trim();
    if (texte.isEmpty || _envoi) return;
    setState(() => _envoi = true);
    try {
      await CloudSyncService.instance.envoyerMessage(
        boutiqueId: widget.boutiqueId,
        contenu: texte,
      );
      _messageCtrl.clear();
      await _chargerMessages();
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Envoi impossible : ${e.toString()}')),
        );
      }
    } finally {
      if (mounted) setState(() => _envoi = false);
    }
  }

  String _heure(dynamic valeur) {
    final date = DateTime.tryParse(valeur?.toString() ?? '')?.toLocal();
    if (date == null) return '';
    final jour = date.day.toString().padLeft(2, '0');
    final mois = date.month.toString().padLeft(2, '0');
    final heure = date.hour.toString().padLeft(2, '0');
    final minute = date.minute.toString().padLeft(2, '0');
    return '$jour/$mois · $heure:$minute';
  }

  String _statutLecture(Map<String,dynamic> message,String monId) {
    final lus=(message['read_by'] as List? ?? []).where((r)=>r is Map && r['user_id']?.toString()!=monId).toList();
    if(lus.isEmpty)return 'Envoyé';
    final dates=lus.map((r)=>DateTime.tryParse(r['read_at']?.toString()??'')).whereType<DateTime>().toList()..sort();
    final h=dates.isEmpty?'':' · ${_heure(dates.last)}';
    return lus.length==1?'Lu$h':'Lu par ${lus.length} membres$h';
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) {
      _chargerMessages();
    }
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _messageCtrl.dispose();
    _scrollCtrl.dispose();
    final channel = _channel;
    if (channel != null) {
      unawaited(Supabase.instance.client.removeChannel(channel));
    }
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final palette = paletteBoutique;
    final monId = CloudSyncService.instance.currentUser?.id;
    return Scaffold(
      backgroundColor: palette.fond,
      appBar: AppBar(
        backgroundColor: palette.barre,
        foregroundColor: Colors.white,
        title: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Text('Discussion', style: TextStyle(fontWeight: FontWeight.w800, fontSize: 17)),
            Text(widget.nomBoutique, style: const TextStyle(fontSize: 11, color: Colors.white70)),
          ],
        ),
      ),
      body: Column(
        children: [
          Container(
            width: double.infinity,
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
            color: palette.secondaire.withValues(alpha: 0.12),
            child: Text(
              'Échange avec les membres de cette boutique. Les messages sont partagés entre les appareils connectés.',
              style: TextStyle(color: palette.barre, fontSize: 11),
            ),
          ),
          Expanded(
            child: _chargement
                ? Center(child: CircularProgressIndicator(color: palette.secondaire))
                : _erreur != null
                    ? Center(
                        child: Column(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Text(_erreur!, textAlign: TextAlign.center),
                            const SizedBox(height: 8),
                            OutlinedButton.icon(
                              onPressed: _chargerMessages,
                              icon: const Icon(Icons.refresh),
                              label: const Text('Réessayer'),
                            ),
                          ],
                        ),
                      )
                    : _messages.isEmpty
                        ? Center(
                            child: Padding(
                              padding: EdgeInsets.all(28),
                              child: Column(
                                mainAxisSize: MainAxisSize.min,
                                children: [
                                  Icon(Icons.forum_outlined, size: 48, color: palette.secondaire),
                                  SizedBox(height: 12),
                                  Text('Aucun message pour le moment',
                                      style: TextStyle(color: palette.barre, fontWeight: FontWeight.w800)),
                                  SizedBox(height: 5),
                                  Text('Lance la discussion avec ton équipe.',
                                      style: TextStyle(color: Theme.of(context).colorScheme.onSurfaceVariant)),
                                ],
                              ),
                            ),
                          )
                        : ListView.builder(
                            controller: _scrollCtrl,
                            padding: const EdgeInsets.fromLTRB(14, 16, 14, 20),
                            itemCount: _messages.length,
                            itemBuilder: (context, index) {
                              final item = _messages[index];
                              final mien = item['user_id'] == monId;
                              return Align(
                                alignment: mien ? Alignment.centerRight : Alignment.centerLeft,
                                child: Container(
                                  constraints: BoxConstraints(
                                    maxWidth: MediaQuery.of(context).size.width * 0.82,
                                  ),
                                  margin: const EdgeInsets.only(bottom: 10),
                                  padding: const EdgeInsets.fromLTRB(13, 10, 13, 8),
                                  decoration: BoxDecoration(
                                    color: mien ? palette.secondaire.withValues(alpha: 0.18) : Theme.of(context).colorScheme.surface,
                                    borderRadius: BorderRadius.only(
                                      topLeft: const Radius.circular(16),
                                      topRight: const Radius.circular(16),
                                      bottomLeft: Radius.circular(mien ? 16 : 4),
                                      bottomRight: Radius.circular(mien ? 4 : 16),
                                    ),
                                    border: Border.all(color: Theme.of(context).colorScheme.outlineVariant),
                                  ),
                                  child: Column(
                                    crossAxisAlignment: CrossAxisAlignment.start,
                                    children: [
                                      if (!mien)
                                        Padding(
                                          padding: const EdgeInsets.only(bottom: 4),
                                          child: Text(
                                            (item['sender_email'] ?? 'Membre').toString(),
                                            style: TextStyle(
                                              color: palette.secondaire,
                                              fontSize: 10,
                                              fontWeight: FontWeight.w800,
                                            ),
                                          ),
                                        ),
                                      Text(item['content']?.toString() ?? '',
                                          style: TextStyle(color: palette.barre, fontSize: 14)),
                                      const SizedBox(height: 5),
                                      Align(
                                        alignment: Alignment.bottomRight,
                                        child: Text(_heure(item['created_at']),
                                            style: TextStyle(color: Theme.of(context).colorScheme.onSurfaceVariant, fontSize: 9)),
                                      ),
                                      if (mien)
                                        Align(
                                          alignment: Alignment.bottomRight,
                                          child: Text(
                                            _statutLecture(item, monId ?? ''),
                                            style: TextStyle(
                                              color: Theme.of(context).colorScheme.onSurfaceVariant,
                                              fontSize: 9,
                                            ),
                                          ),
                                        ),
                                    ],
                                  ),
                                ),
                              );
                            },
                          ),
          ),
          if (widget.lectureSeule)
            Container(
              width: double.infinity,
              padding: const EdgeInsets.all(13),
              color: const Color(0xFFF0E4D7),
              child: Text(
                'Mode invité : vous pouvez lire les messages, mais pas en envoyer.',
                textAlign: TextAlign.center,
                style: TextStyle(color: palette.barre, fontSize: 11, fontWeight: FontWeight.w700),
              ),
            )
          else
            SafeArea(
            top: false,
            child: Container(
              padding: const EdgeInsets.fromLTRB(12, 9, 12, 10),
              decoration: const BoxDecoration(
                color: Colors.white,
                border: Border(top: BorderSide(color: Color(0xFFE9DED3))),
              ),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.end,
                children: [
                  Expanded(
                    child: TextField(
                      controller: _messageCtrl,
                      minLines: 1,
                      maxLines: 5,
                      maxLength: 2000,
                      textCapitalization: TextCapitalization.sentences,
                      decoration: const InputDecoration(
                        hintText: 'Écrire un message…',
                        counterText: '',
                        contentPadding: EdgeInsets.symmetric(horizontal: 14, vertical: 12),
                      ),
                      onSubmitted: (_) => _envoyer(),
                    ),
                  ),
                  const SizedBox(width: 8),
                  SizedBox(
                    height: 48,
                    width: 48,
                    child: IconButton.filled(
                      onPressed: _envoi ? null : _envoyer,
                      style: IconButton.styleFrom(backgroundColor: palette.barre, foregroundColor: Colors.white),
                      icon: _envoi
                          ? const SizedBox(width: 18, height: 18, child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white))
                          : const Icon(Icons.send_rounded),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }
}
