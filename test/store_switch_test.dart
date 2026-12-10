import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:kodai/features/auth/domain/entities/app_user.dart';
import 'package:kodai/features/store/data/store_repository.dart';
import 'package:kodai/features/store/presentation/store_gate.dart';
import 'package:kodai/features/store/presentation/store_scope.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

const _first =
    StoreMembership('one', 'First store', 'Asia/Jakarta', StoreRole.owner);
const _second =
    StoreMembership('two', 'Second store', 'Asia/Makassar', StoreRole.cashier);
const _user = AppUser(
    id: 'user',
    email: 'user@example.test',
    displayName: 'Test User',
    role: AppRole.staff);

class _StoreRepository extends StoreRepository {
  _StoreRepository(super.client);

  @override
  Future<List<StoreMembership>> memberships() async => [_first, _second];
}

class _StoreScreen extends StatefulWidget {
  @override
  State<_StoreScreen> createState() => _StoreScreenState();
}

class _StoreScreenState extends State<_StoreScreen> {
  int _cartItems = 0;

  @override
  Widget build(BuildContext context) {
    final store = ActiveStore.of(context);
    return Scaffold(
      body: Column(children: [
        Text('Active: ${store.membership.name}'),
        Text('Role: ${store.user.role.name}'),
        Text('Cart: $_cartItems'),
        TextButton(
            onPressed: () => setState(() => _cartItems++),
            child: const Text('Add item')),
        TextButton(
            onPressed: store.changeStore, child: const Text('Change store')),
      ]),
    );
  }
}

void main() {
  testWidgets(
      'Store switching remounts the POS and applies the selected membership role',
      (tester) async {
    final client = (await tester.runAsync(() async => SupabaseClient(
          'https://example.test',
          'unused-test-key',
          authOptions: const AuthClientOptions(autoRefreshToken: false),
        )))!;
    addTearDown(client.dispose);
    final router = GoRouter(routes: [
      GoRoute(path: '/', builder: (_, __) => _StoreScreen()),
    ]);
    addTearDown(router.dispose);

    await tester.pumpWidget(MultiRepositoryProvider(
      providers: [
        RepositoryProvider.value(value: client),
        RepositoryProvider<StoreRepository>.value(
            value: _StoreRepository(client)),
      ],
      child: MaterialApp.router(
        routerConfig: router,
        builder: (_, child) => StoreGate(
          user: _user,
          resetNavigation: () => router.go('/'),
          child: child!,
        ),
      ),
    ));
    await tester.pumpAndSettle();
    expect(find.text('Pilih toko'), findsOneWidget);
    await tester.tap(find.text(_first.name));
    await tester.pumpAndSettle();
    expect(find.text('Active: First store'), findsOneWidget);
    expect(find.text('Role: admin'), findsOneWidget);
    await tester.tap(find.text('Add item'));
    await tester.pump();
    expect(find.text('Cart: 1'), findsOneWidget);

    await tester.tap(find.text('Change store'));
    await tester.pumpAndSettle();
    await tester.tap(find.text(_second.name));
    await tester.pumpAndSettle();
    expect(find.text('Active: Second store'), findsOneWidget);
    expect(find.text('Role: staff'), findsOneWidget);
    expect(find.text('Cart: 0'), findsOneWidget);
    expect(find.text('Active: First store'), findsNothing);
    await tester.pumpWidget(const SizedBox.shrink());
  });
}
