import 'package:flutter/foundation.dart';
import 'package:go_router/go_router.dart';
import '../../features/product/presentation/pages/product_list_page.dart';
import '../../features/product/presentation/pages/add_product_page.dart';
import '../../features/product/presentation/pages/edit_product_page.dart';
import '../../features/shop/presentation/pages/shop_details_page.dart';
import '../../features/settings/presentation/pages/settings_page.dart';
import '../../features/billing/presentation/pages/scanner_page.dart';
import '../../features/billing/presentation/pages/checkout_page.dart';
import '../../features/product/domain/entities/product.dart';
import '../../features/admin/presentation/pages/web_admin_dashboard_page.dart';
import '../../features/shell/presentation/pages/pos_shell.dart';
import '../../features/store/presentation/store_scope.dart';
import '../../features/store/presentation/store_team_page.dart';
import '../../features/transactions/domain/entities/sale_transaction.dart';
import '../../features/transactions/presentation/pages/digital_receipt_page.dart';

final router = GoRouter(
  initialLocation: '/',
  routes: [
    GoRoute(
      path: '/',
      builder: (context, state) {
        final store = ActiveStore.of(context);
        return kIsWeb && store.membership.canManage
            ? WebAdminDashboardPage(user: store.user)
            : PosShell(user: store.user);
      },
      routes: [
        GoRoute(
          path: 'scanner',
          builder: (context, state) => const ScannerPage(),
        ),
        GoRoute(
          path: 'checkout',
          builder: (context, state) => const CheckoutPage(),
        ),
      ],
    ),
    GoRoute(
      path: '/pos',
      builder: (context, state) => PosShell(user: ActiveStore.of(context).user),
    ),
    GoRoute(
      path: '/settings',
      builder: (context, state) => const SettingsPage(),
    ),
    GoRoute(
      path: '/products',
      builder: (context, state) => const ProductListPage(),
      routes: [
        GoRoute(
          path: 'add',
          builder: (context, state) => const AddProductPage(),
        ),
        GoRoute(
          path: 'edit/:id',
          builder: (context, state) {
            final product = state.extra as Product?;
            if (product == null ||
                !ActiveStore.of(context).membership.canManage) {
              // If we land here without extra (e.g. deep link), go back to products for now.
              return const ProductListPage();
            }
            return EditProductPage(product: product);
          },
        ),
      ],
    ),
    GoRoute(
      path: '/shop',
      builder: (context, state) => ActiveStore.of(context).membership.canManage
          ? const ShopDetailsPage()
          : const SettingsPage(),
    ),
    GoRoute(
      path: '/team',
      builder: (context, state) => ActiveStore.of(context).membership.canManage
          ? const StoreTeamPage()
          : const SettingsPage(),
    ),
    GoRoute(
      path: '/receipt',
      builder: (context, state) {
        final transaction = state.extra as SaleTransaction?;
        final store = ActiveStore.of(context);
        return transaction == null || transaction.storeId != store.membership.id
            ? PosShell(user: store.user)
            : DigitalReceiptPage(transaction: transaction);
      },
    ),
  ],
);
