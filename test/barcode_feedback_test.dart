import 'package:flutter_test/flutter_test.dart';
import 'package:fpdart/fpdart.dart';
import 'package:kodai/core/error/failure.dart';
import 'package:kodai/features/billing/presentation/bloc/billing_bloc.dart';
import 'package:kodai/features/product/domain/entities/product.dart';
import 'package:kodai/features/product/domain/repositories/product_repository.dart';
import 'package:kodai/features/product/domain/usecases/product_usecases.dart';

const _product = Product(
  id: 'coffee',
  barcode: '1234',
  name: 'Coffee',
  price: 5000,
  stock: 2,
);

class _Products implements ProductRepository {
  @override
  Future<Either<Failure, Product>> getProductByBarcode(String barcode) async =>
      barcode == _product.barcode
          ? const Right(_product)
          : const Left(RemoteFailure('Missing product'));

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

void main() {
  test('Only successful barcode adds signal scanner feedback', () async {
    final bloc = BillingBloc(
      getProductByBarcodeUseCase: GetProductByBarcodeUseCase(_Products()),
      savedPrinterMac: () => null,
    );
    addTearDown(bloc.close);

    Future<BillingState> dispatch(BillingEvent event) {
      final next = bloc.stream.first;
      bloc.add(event);
      return next;
    }

    expect(
        (await dispatch(const ScanBarcodeEvent('missing'))).successfulScans, 0);
    expect(
        (await dispatch(const AddProductToCartEvent(_product))).successfulScans,
        0);
    final scan = await dispatch(const ScanBarcodeEvent('1234'));
    expect(scan.successfulScans, 1);
    expect(scan.cartItems.single.quantity, 2);
    final rejected = await dispatch(const ScanBarcodeEvent('1234'));
    expect(rejected.error, isNotNull);
    expect(rejected.successfulScans, 1);
    expect(rejected.cartItems.single.quantity, 2);
  });
}
