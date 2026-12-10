import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:uuid/uuid.dart';

import '../../../core/widgets/gate_navigator.dart';
import '../../auth/domain/entities/app_user.dart';
import '../../auth/presentation/bloc/auth_bloc.dart';
import '../data/store_repository.dart';
import 'store_scope.dart';

class StoreGate extends StatefulWidget {
  final AppUser user;
  final Widget child;
  final VoidCallback resetNavigation;

  const StoreGate({
    super.key,
    required this.user,
    required this.child,
    required this.resetNavigation,
  });

  @override
  State<StoreGate> createState() => _StoreGateState();
}

class _StoreGateState extends State<StoreGate> {
  StoreRepository get _repository => context.read<StoreRepository>();
  final _name = TextEditingController();
  final _inviteCode = TextEditingController();
  String _timeZone = 'Asia/Jakarta';
  String _requestId = const Uuid().v4();
  StoreMembership? _active;
  List<StoreMembership> _stores = [];
  bool _busy = true;
  String? _error;

  @override
  void initState() {
    super.initState();
    _loadStores(autoSelect: true);
  }

  @override
  void dispose() {
    _name.dispose();
    _inviteCode.dispose();
    super.dispose();
  }

  Future<void> _loadStores({bool autoSelect = false}) => _run(() async {
        final stores = await _repository.memberships();
        if (!mounted) return;
        setState(() {
          _stores = stores;
          if (autoSelect && stores.length == 1) _active = stores.single;
        });
      });

  Future<void> _run(Future<void> Function() work) async {
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      await work();
    } catch (_) {
      if (mounted) {
        setState(() => _error = 'Tidak dapat memproses permintaan. Coba lagi.');
      }
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _openStore(Future<String> Function() action) => _run(() async {
        final id = await action();
        final stores = await _repository.memberships();
        if (!mounted) return;
        final store = stores.firstWhere((store) => store.id == id);
        setState(() {
          _stores = stores;
          _active = store;
          _requestId = const Uuid().v4();
          _name.clear();
          _inviteCode.clear();
        });
      });

  void _changeStore() {
    widget.resetNavigation();
    setState(() => _active = null);
    _loadStores();
  }

  @override
  Widget build(BuildContext context) {
    final store = _active;
    if (store != null) {
      final user = AppUser(
        id: widget.user.id,
        email: widget.user.email,
        displayName: widget.user.displayName,
        role: store.canManage ? AppRole.admin : AppRole.staff,
      );
      return StoreScope(
        key: ValueKey(store.id),
        store: ActiveStore(store, user, _changeStore),
        child: widget.child,
      );
    }

    return GateNavigator(
        child: Scaffold(
      appBar: AppBar(
        title: const Text('Toko Kodai'),
        actions: [
          IconButton(
            tooltip: 'Keluar',
            onPressed: () =>
                context.read<AuthBloc>().add(const AuthSignOutRequested()),
            icon: const Icon(Icons.logout),
          ),
        ],
      ),
      body: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 520),
          child: ListView(
            padding: const EdgeInsets.all(20),
            children: [
              if (_busy) const LinearProgressIndicator(),
              if (_error case final error?) ...[
                Text(error,
                    style:
                        TextStyle(color: Theme.of(context).colorScheme.error)),
                TextButton(
                    onPressed: _busy ? null : _loadStores,
                    child: const Text('Muat ulang toko')),
              ],
              if (_stores.isNotEmpty) ...[
                Text('Pilih toko',
                    style: Theme.of(context).textTheme.titleLarge),
                for (final store in _stores)
                  ListTile(
                    leading: const Icon(Icons.storefront_outlined),
                    title: Text(store.name),
                    trailing: const Icon(Icons.chevron_right),
                    onTap: _busy ? null : () => setState(() => _active = store),
                  ),
                const Divider(),
              ],
              Text('Buat toko baru',
                  style: Theme.of(context).textTheme.titleLarge),
              const SizedBox(height: 12),
              TextField(
                controller: _name,
                maxLength: 100,
                textCapitalization: TextCapitalization.words,
                decoration: const InputDecoration(labelText: 'Nama toko'),
              ),
              DropdownButtonFormField<String>(
                initialValue: _timeZone,
                decoration: const InputDecoration(labelText: 'Zona waktu'),
                items: const [
                  DropdownMenuItem(
                      value: 'Asia/Jakarta', child: Text('WIB · Jakarta')),
                  DropdownMenuItem(
                      value: 'Asia/Makassar', child: Text('WITA · Makassar')),
                  DropdownMenuItem(
                      value: 'Asia/Jayapura', child: Text('WIT · Jayapura')),
                  DropdownMenuItem(
                      value: 'Asia/Kuala_Lumpur',
                      child: Text('MYT · Kuala Lumpur')),
                ],
                onChanged: _busy
                    ? null
                    : (value) => setState(() => _timeZone = value!),
              ),
              const SizedBox(height: 12),
              FilledButton(
                onPressed: _busy
                    ? null
                    : () {
                        final name = _name.text.trim();
                        if (name.isEmpty) {
                          setState(() => _error = 'Masukkan nama toko.');
                          return;
                        }
                        _openStore(() => _repository.createStore(
                            _requestId, name, _timeZone));
                      },
                child: const Text('Buat toko'),
              ),
              const SizedBox(height: 20),
              TextField(
                controller: _inviteCode,
                autocorrect: false,
                decoration:
                    const InputDecoration(labelText: 'Kode undangan toko'),
              ),
              const SizedBox(height: 8),
              OutlinedButton(
                onPressed: _busy
                    ? null
                    : () {
                        final code = _inviteCode.text.trim();
                        if (code.isEmpty) {
                          setState(
                              () => _error = 'Masukkan kode undangan toko.');
                          return;
                        }
                        _openStore(() => _repository.acceptInvitation(code));
                      },
                child: const Text('Terima undangan'),
              ),
            ],
          ),
        ),
      ),
    ));
  }
}
