import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_bloc/flutter_bloc.dart';

import '../data/store_repository.dart';
import 'store_scope.dart';

class StoreTeamPage extends StatefulWidget {
  const StoreTeamPage({super.key});

  @override
  State<StoreTeamPage> createState() => _StoreTeamPageState();
}

class _StoreTeamPageState extends State<StoreTeamPage> {
  final _email = TextEditingController();
  final _form = GlobalKey<FormState>();
  StoreRole _role = StoreRole.cashier;
  List<StoreTeamMember> _members = [];
  String? _code;
  String? _invitedEmail;
  String? _error;
  bool _busy = true;

  StoreRepository get _repository => context.read<StoreRepository>();
  ActiveStore get _store => ActiveStore.of(context);

  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void dispose() {
    _email.dispose();
    super.dispose();
  }

  String _roleName(StoreRole role) => switch (role) {
        StoreRole.owner => 'Pemilik',
        StoreRole.manager => 'Manajer',
        StoreRole.cashier => 'Kasir',
      };

  Future<void> _run(Future<void> Function() action) async {
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      await action();
    } catch (_) {
      if (mounted) {
        setState(() =>
            _error = 'Permintaan gagal. Periksa akses toko dan coba lagi.');
      }
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _load() => _run(() async {
        final members = await _repository.team(_store.membership.id);
        if (mounted) setState(() => _members = members);
      });

  Future<void> _invite() async {
    if (!_form.currentState!.validate()) return;
    final email = _email.text.trim();
    await _run(() async {
      final code = await _repository.invite(_store.membership.id, email, _role);
      if (mounted) {
        setState(() {
          _code = code;
          _invitedEmail = email;
        });
      }
    });
  }

  Future<void> _remove(StoreTeamMember member) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Cabut akses toko?'),
        content: Text('Akses toko untuk ${member.name} akan dicabut.'),
        actions: [
          TextButton(
              onPressed: () => Navigator.pop(context, false),
              child: const Text('Batal')),
          FilledButton(
              onPressed: () => Navigator.pop(context, true),
              child: const Text('Cabut akses')),
        ],
      ),
    );
    if (confirmed != true || !mounted) return;
    await _run(() async {
      final storeId = _store.membership.id;
      final repo = _repository;
      await repo.removeMember(storeId, member.id);
      final members = await repo.team(storeId);
      if (mounted) setState(() => _members = members);
    });
  }

  Future<void> _copyCode(String code) async {
    await Clipboard.setData(ClipboardData(text: code));
    if (mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Kode undangan disalin.')));
    }
  }

  @override
  Widget build(BuildContext context) {
    final store = _store;
    final isOwner = store.membership.role == StoreRole.owner;
    final code = _code;
    return Scaffold(
      appBar: AppBar(title: const Text('Tim Toko')),
      body: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 560),
          child: ListView(
            padding: const EdgeInsets.all(20),
            children: [
              if (_busy) const LinearProgressIndicator(),
              if (_error case final error?) ...[
                Text(error,
                    style:
                        TextStyle(color: Theme.of(context).colorScheme.error)),
                TextButton(
                    onPressed: _busy ? null : _load,
                    child: const Text('Muat ulang')),
              ],
              Text('Undang anggota',
                  style: Theme.of(context).textTheme.titleLarge),
              const SizedBox(height: 12),
              Form(
                key: _form,
                child: TextFormField(
                  controller: _email,
                  keyboardType: TextInputType.emailAddress,
                  decoration: const InputDecoration(labelText: 'Email anggota'),
                  validator: (value) => RegExp(r'^[^\s@]+@[^\s@]+\.[^\s@]+$')
                          .hasMatch(value!.trim())
                      ? null
                      : 'Masukkan email yang valid.',
                ),
              ),
              const SizedBox(height: 12),
              DropdownButtonFormField<StoreRole>(
                initialValue: _role,
                decoration: const InputDecoration(labelText: 'Peran'),
                items: [
                  if (isOwner)
                    const DropdownMenuItem(
                        value: StoreRole.manager, child: Text('Manajer')),
                  const DropdownMenuItem(
                      value: StoreRole.cashier, child: Text('Kasir')),
                ],
                onChanged:
                    _busy ? null : (value) => setState(() => _role = value!),
              ),
              const SizedBox(height: 12),
              FilledButton(
                  onPressed: _busy ? null : _invite,
                  child: const Text('Buat kode undangan')),
              if (code != null)
                Card(
                  child: Padding(
                    padding: const EdgeInsets.all(14),
                    child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                              'Bagikan kode ini dengan $_invitedEmail. Kode berlaku 7 hari.'),
                          const SizedBox(height: 8),
                          SelectableText(code),
                          TextButton.icon(
                            onPressed: () => _copyCode(code),
                            icon: const Icon(Icons.copy_outlined),
                            label: const Text('Salin kode'),
                          ),
                        ]),
                  ),
                ),
              const SizedBox(height: 24),
              Text('Anggota', style: Theme.of(context).textTheme.titleLarge),
              for (final member in _members)
                ListTile(
                  contentPadding: EdgeInsets.zero,
                  leading: const Icon(Icons.person_outline),
                  title: Text(member.name),
                  subtitle: Text(_roleName(member.role)),
                  trailing: member.id != store.user.id &&
                          (member.role == StoreRole.cashier ||
                              isOwner && member.role == StoreRole.manager)
                      ? IconButton(
                          tooltip: 'Cabut akses',
                          onPressed: _busy ? null : () => _remove(member),
                          icon: const Icon(Icons.person_remove_outlined),
                        )
                      : null,
                ),
            ],
          ),
        ),
      ),
    );
  }
}
