import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:timezone/timezone.dart' as tz;

import '../../auth/domain/entities/app_user.dart';
import '../../billing/presentation/bloc/billing_bloc.dart';
import '../../product/data/repositories/product_repository_impl.dart';
import '../../product/domain/usecases/product_usecases.dart';
import '../../product/presentation/bloc/product_bloc.dart';
import '../../settings/data/repositories/printer_repository_impl.dart';
import '../../settings/presentation/bloc/printer_bloc.dart';
import '../../shop/data/repositories/shop_repository_impl.dart';
import '../../shop/domain/usecases/shop_usecases.dart';
import '../../shop/presentation/bloc/shop_bloc.dart';
import '../../transactions/data/repositories/supabase_transaction_repository.dart';
import '../../transactions/presentation/bloc/transaction_bloc.dart';
import '../data/store_repository.dart';

class ActiveStore {
  final StoreMembership membership;
  final AppUser user;
  final VoidCallback changeStore;

  const ActiveStore(this.membership, this.user, this.changeStore);

  static ActiveStore of(BuildContext context) => context.read<ActiveStore>();

  DateTime today() {
    final now = tz.TZDateTime.now(tz.getLocation(membership.timeZone));
    return DateTime(now.year, now.month, now.day);
  }
}

class StoreScope extends StatelessWidget {
  final ActiveStore store;
  final Widget child;

  const StoreScope({super.key, required this.store, required this.child});

  @override
  Widget build(BuildContext context) {
    final client = context.read<SupabaseClient>();
    final id = store.membership.id;
    final shop = ShopRepositoryImpl(client, id);
    final products = ProductRepositoryImpl(client, id);
    final printer = PrinterRepositoryImpl(storeId: id);
    return RepositoryProvider.value(
      value: store,
      child: MultiBlocProvider(
        providers: [
          BlocProvider<ShopBloc>(
            create: (_) => ShopBloc(
              getShopUseCase: GetShopUseCase(shop),
              updateShopUseCase: UpdateShopUseCase(shop),
            )..add(LoadShopEvent()),
          ),
          BlocProvider<ProductBloc>(
            create: (_) => ProductBloc(
              getProductsUseCase: GetProductsUseCase(products),
              addProductUseCase: AddProductUseCase(products),
              updateProductUseCase: UpdateProductUseCase(products),
              restockProductUseCase: RestockProductUseCase(products),
              deleteProductUseCase: DeleteProductUseCase(products),
              importProductsUseCase: ImportProductsUseCase(products),
            ),
          ),
          BlocProvider<BillingBloc>(
            create: (_) => BillingBloc(
              getProductByBarcodeUseCase: GetProductByBarcodeUseCase(products),
              savedPrinterMac: printer.getSavedPrinterMac,
            ),
          ),
          BlocProvider<TransactionBloc>(
            create: (_) => TransactionBloc(
              SupabaseTransactionRepository(
                  client, id, store.membership.timeZone),
              today: store.today(),
            ),
          ),
          BlocProvider<PrinterBloc>(
            create: (_) => PrinterBloc(repository: printer),
          ),
        ],
        child: child,
      ),
    );
  }
}
