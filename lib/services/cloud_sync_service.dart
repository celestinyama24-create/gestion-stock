import 'package:supabase_flutter/supabase_flutter.dart';

/// Résultat d'une écriture optimiste : un conflit renvoie la version distante
/// afin que l'interface puisse demander une résolution explicite.
class CloudSnapshotResult {
  final bool saved;
  final int version;
  final Map<String, dynamic>? remoteData;

  const CloudSnapshotResult({
    required this.saved,
    required this.version,
    this.remoteData,
  });
}

class CloudSyncService {
  CloudSyncService._();

  static final CloudSyncService instance = CloudSyncService._();

  SupabaseClient get _client => Supabase.instance.client;
  User? get currentUser {
    try {
      return _client.auth.currentUser;
    } catch (_) {
      // Supabase peut ne pas être initialisé si le démarrage est hors ligne.
      return null;
    }
  }
  bool get isSignedIn => currentUser != null;

  Future<void> inscrire(String email, String motDePasse) async {
    // Sans lien de redirection propre à CedjVendo configuré, Supabase
    // utilise l'URL de confirmation définie dans les paramètres du projet.
    await _client.auth.signUp(
      email: email.trim(),
      password: motDePasse,
    );
  }

  Future<void> connecter(String email, String motDePasse) async {
    await _client.auth.signInWithPassword(
      email: email.trim(),
      password: motDePasse,
    );
  }

  Future<void> deconnecter() => _client.auth.signOut();

  Future<String> creerBoutique(String nom) async {
    final id = await _client.rpc(
      'create_boutique',
      params: {'p_name': nom.trim()},
    );
    return id.toString();
  }

  Future<List<Map<String, dynamic>>> mesBoutiques() async {
    final rows = await _client
        .from('boutique_members')
        .select('boutique_id, role, boutiques(name)')
        .order('created_at');
    return rows.map((row) => Map<String, dynamic>.from(row)).toList();
  }

  Future<void> inviterMembre({
    required String boutiqueId,
    required String email,
    String role = 'editor',
  }) async {
    if (role != 'editor' && role != 'viewer') {
      throw ArgumentError('Le rôle doit être editor ou viewer.');
    }
    await _client.rpc(
      'inviter_membre_boutique',
      params: {
        'p_boutique_id': boutiqueId,
        'p_email': email.trim(),
        'p_role': role,
      },
    );
  }

  Future<List<Map<String, dynamic>>> listerMembresBoutique(String boutiqueId) async {
    final rows = await _client.rpc(
      'lister_membres_boutique',
      params: {'p_boutique_id': boutiqueId},
    );
    return (rows as List)
        .map((row) => Map<String, dynamic>.from(row as Map))
        .toList();
  }

  Future<void> modifierRoleMembre({
    required String boutiqueId,
    required String utilisateurId,
    required String role,
  }) async {
    if (role != 'editor' && role != 'viewer') {
      throw ArgumentError('Le rôle doit être editor ou viewer.');
    }
    await _client.rpc(
      'modifier_role_membre_boutique',
      params: {
        'p_boutique_id': boutiqueId,
        'p_user_id': utilisateurId,
        'p_role': role,
      },
    );
  }

  Future<void> envoyerMessage({
    required String boutiqueId,
    required String contenu,
  }) async {
    final user = currentUser;
    if (user == null) {
      throw StateError('Connecte-toi pour envoyer un message.');
    }
    final texte = contenu.trim();
    if (texte.isEmpty) return;
    await _client.from('boutique_messages').insert({
      'boutique_id': boutiqueId,
      'user_id': user.id,
      'sender_email': user.email ?? '',
      'content': texte,
    });
  }

  Future<List<Map<String, dynamic>>> lireMessages(String boutiqueId) async {
    final rows = await _client.from('boutique_messages').select('id, user_id, sender_email, content, created_at').eq('boutique_id', boutiqueId).order('created_at', ascending: false).limit(200);
    final messages = rows.reversed.map((r) => Map<String, dynamic>.from(r)).toList();
    if (messages.isEmpty) return messages;
    final ids = messages.map((m) => m['id'].toString()).toList();
    final reads = await _client.from('boutique_message_reads').select('message_id, user_id, read_at').eq('boutique_id', boutiqueId).inFilter('message_id', ids);
    final grouped = <String,List<Map<String,dynamic>>>{};
    for(final r in reads){final v=Map<String,dynamic>.from(r);grouped.putIfAbsent(v['message_id'].toString(),()=>[]).add(v);}
    for(final m in messages){m['read_by']=grouped[m['id'].toString()]??<Map<String,dynamic>>[];}
    return messages;
  }

  Future<void> marquerMessagesLus(String boutiqueId, List<String> messageIds) async {
    final user = currentUser;
    if (user == null || messageIds.isEmpty) return;
    final rows = await _client
        .from('boutique_messages')
        .select('id')
        .eq('boutique_id', boutiqueId)
        .neq('user_id', user.id)
        .inFilter('id', messageIds);
    if (rows.isEmpty) return;
    await _client.from('boutique_message_reads').upsert(
      rows.map((row) => {
        'boutique_id': boutiqueId,
        'message_id': row['id'].toString(),
        'user_id': user.id,
      }).toList(),
      onConflict: 'message_id,user_id',
      ignoreDuplicates: true,
    );
  }

  RealtimeChannel ecouterMessages({
    required String boutiqueId,
    required void Function() onMessage,
  }) {
    return _client
        .channel('boutique-messages-$boutiqueId')
        .onPostgresChanges(
          event: PostgresChangeEvent.insert,
          schema: 'public',
          table: 'boutique_messages',
          filter: PostgresChangeFilter(
            type: PostgresChangeFilterType.eq,
            column: 'boutique_id',
            value: boutiqueId,
          ),
          callback: (_) => onMessage(),
        )
        .onPostgresChanges(event: PostgresChangeEvent.insert, schema: 'public', table: 'boutique_message_reads', filter: PostgresChangeFilter(type: PostgresChangeFilterType.eq, column: 'boutique_id', value: boutiqueId), callback: (_) => onMessage())
        .subscribe();
  }

  RealtimeChannel ecouterInstantane({
    required String boutiqueId,
    required void Function() onChange,
  }) {
    return _client
        .channel('boutique-snapshot-$boutiqueId')
        .onPostgresChanges(
          event: PostgresChangeEvent.update,
          schema: 'public',
          table: 'boutique_snapshots',
          filter: PostgresChangeFilter(
            type: PostgresChangeFilterType.eq,
            column: 'boutique_id',
            value: boutiqueId,
          ),
          callback: (_) => onChange(),
        )
        .subscribe();
  }

  Future<List<Map<String, dynamic>>> lireNotifications({int limite = 100}) async {
    final rows = await _client
        .from('boutique_notifications')
        .select('id, boutique_id, message_id, title, body, is_read, created_at')
        .order('created_at', ascending: false)
        .limit(limite);
    return rows.map((row) => Map<String, dynamic>.from(row)).toList();
  }

  Future<int> compterNotificationsNonLues() async {
    final rows = await _client
        .from('boutique_notifications')
        .select('id')
        .eq('is_read', false);
    return rows.length;
  }

  Future<void> marquerNotificationLue(String notificationId) async {
    await _client
        .from('boutique_notifications')
        .update({'is_read': true})
        .eq('id', notificationId);
  }

  Future<void> marquerToutesNotificationsLues() async {
    await _client
        .from('boutique_notifications')
        .update({'is_read': true})
        .eq('is_read', false);
  }

  RealtimeChannel ecouterNotifications({
    required void Function(Map<String, dynamic> notification) onNotification,
  }) {
    final userId = currentUser?.id;
    if (userId == null) {
      throw StateError('Connecte-toi pour recevoir les notifications.');
    }
    return _client
        .channel('boutique-notifications-$userId')
        .onPostgresChanges(
          event: PostgresChangeEvent.insert,
          schema: 'public',
          table: 'boutique_notifications',
          filter: PostgresChangeFilter(
            type: PostgresChangeFilterType.eq,
            column: 'recipient_id',
            value: userId,
          ),
          callback: (payload) =>
              onNotification(Map<String, dynamic>.from(payload.newRecord)),
        )
        .subscribe();
  }

  Future<void> retirerMembre({
    required String boutiqueId,
    required String utilisateurId,
  }) async {
    await _client.rpc(
      'retirer_membre_boutique',
      params: {
        'p_boutique_id': boutiqueId,
        'p_user_id': utilisateurId,
      },
    );
  }

  Map<String, dynamic> _nettoyerDonneesCloud(Map donnees) {
    return Map<String, dynamic>.from(donnees)
      ..remove('pin')
      ..remove('pinHash')
      ..remove('pinSalt')
      ..remove('pinInitial')
      ..remove('_cloudBoutiqueId')
      ..remove('_cloudVersion')
      ..remove('_cloudRole');
  }

  Future<CloudSnapshotResult> lireInstantane(String boutiqueId) async {
    final row = await _client
        .from('boutique_snapshots')
        .select('data, version')
        .eq('boutique_id', boutiqueId)
        .single();

    final donnees = _nettoyerDonneesCloud(row['data'] as Map);
    return CloudSnapshotResult(
      saved: false,
      version: (row['version'] as num).toInt(),
      remoteData: donnees,
    );
  }

  /// Enregistre uniquement si la version locale correspond à la version
  /// serveur. Les données d'authentification/PIN et les métadonnées locales
  /// de synchronisation ne sont jamais envoyées au cloud.
  Future<CloudSnapshotResult> enregistrerInstantane({
    required String boutiqueId,
    required Map<String, dynamic> donnees,
    required int versionAttendue,
  }) async {
    final securisees = _nettoyerDonneesCloud(donnees);

    final result = await _client.rpc(
      'write_boutique_snapshot',
      params: {
        'p_boutique_id': boutiqueId,
        'p_data': securisees,
        'p_expected_version': versionAttendue,
      },
    );

    final response = Map<String, dynamic>.from(result as Map);
    final version = (response['version'] as num).toInt();
    if (response['status'] == 'conflict') {
      return CloudSnapshotResult(
        saved: false,
        version: version,
        remoteData: response['data'] is Map
            ? _nettoyerDonneesCloud(response['data'] as Map)
            : null,
      );
    }
    return CloudSnapshotResult(saved: true, version: version);
  }
}
