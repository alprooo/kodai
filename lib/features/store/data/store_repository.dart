import 'package:supabase_flutter/supabase_flutter.dart';

enum StoreRole { owner, manager, cashier }

class StoreMembership {
  final String id;
  final String name;
  final String timeZone;
  final StoreRole role;

  const StoreMembership(this.id, this.name, this.timeZone, this.role);

  bool get canManage => role != StoreRole.cashier;
}

class StoreTeamMember {
  final String id;
  final String name;
  final StoreRole role;

  const StoreTeamMember(this.id, this.name, this.role);
}

class StoreRepository {
  final SupabaseClient _client;

  const StoreRepository(this._client);

  Future<List<StoreMembership>> memberships() async {
    final rows = await _client
        .from('store_memberships')
        .select('role, stores!inner(id, name, time_zone)');
    final memberships = rows.map((row) {
      final store = row['stores'] as Map<String, dynamic>;
      return StoreMembership(
        store['id'] as String,
        store['name'] as String,
        store['time_zone'] as String,
        StoreRole.values.byName(row['role'] as String),
      );
    }).toList();
    memberships.sort((a, b) => a.name.compareTo(b.name));
    return memberships;
  }

  Future<String> createStore(String id, String name, String timeZone) async =>
      await _client.rpc('create_store', params: {
        'p_id': id,
        'p_name': name,
        'p_time_zone': timeZone,
      }) as String;

  Future<String> acceptInvitation(String code) async =>
      await _client.rpc('accept_store_invitation', params: {
        'p_code': code.trim(),
      }) as String;

  Future<String> invite(String storeId, String email, StoreRole role) async =>
      await _client.rpc('invite_store_member', params: {
        'p_store_id': storeId,
        'p_email': email.trim(),
        'p_role': role.name,
      }) as String;

  Future<List<StoreTeamMember>> team(String storeId) async {
    final rows = await _client.rpc<List<dynamic>>('store_team', params: {
      'p_store_id': storeId,
    });
    return rows
        .map((row) => StoreTeamMember(
              row['user_id'] as String,
              row['display_name'] as String,
              StoreRole.values.byName(row['role'] as String),
            ))
        .toList();
  }

  Future<void> removeMember(String storeId, String userId) async {
    await _client.rpc('remove_store_member', params: {
      'p_store_id': storeId,
      'p_user_id': userId,
    });
  }
}
