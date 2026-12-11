import 'package:bloc/bloc.dart';
import 'package:equatable/equatable.dart';
import '../../domain/entities/cart_item.dart';
import 'package:kodai/features/product/domain/entities/product.dart';
import 'package:kodai/features/product/domain/usecases/product_usecases.dart';
import '../../../../core/utils/printer_helper.dart';

part 'billing_event.dart';
part 'billing_state.dart';

class BillingBloc extends Bloc<BillingEvent, BillingState> {
  final GetProductByBarcodeUseCase getProductByBarcodeUseCase;

  final String? Function() savedPrinterMac;

  BillingBloc(
      {required this.getProductByBarcodeUseCase, required this.savedPrinterMac})
      : super(const BillingState()) {
    on<ScanBarcodeEvent>(_onScanBarcode);
    on<AddProductToCartEvent>(_onAddProductToCart);
    on<RemoveProductFromCartEvent>(_onRemoveProductFromCart);
    on<UpdateQuantityEvent>(_onUpdateQuantity);
    on<ClearCartEvent>(_onClearCart);
    on<PrintReceiptEvent>(_onPrintReceipt);
  }

  Future<void> _onScanBarcode(
      ScanBarcodeEvent event, Emitter<BillingState> emit) async {
    final result = await getProductByBarcodeUseCase(event.barcode);
    result.fold(
      (failure) => emit(
          state.copyWith(error: 'Produk tidak ditemukan: ${event.barcode}')),
      (product) => _addProductToCart(product, emit, scanned: true),
    );
  }

  void _onAddProductToCart(
      AddProductToCartEvent event, Emitter<BillingState> emit) {
    _addProductToCart(event.product, emit);
  }

  void _addProductToCart(Product product, Emitter<BillingState> emit,
      {bool scanned = false}) {
    final items = [...state.cartItems];
    final index = items.indexWhere((item) => item.product.id == product.id);
    final existing = index == -1 ? null : items[index];
    final quantity = (existing?.quantity ?? 0) + 1;

    if (quantity > product.stock) {
      emit(state.copyWith(
        error: existing == null
            ? '${product.name} sedang habis.'
            : 'Stok ${product.name} hanya tersisa ${product.stock}.',
      ));
      return;
    }

    if (existing == null) {
      items.add(CartItem(product: product));
    } else {
      items[index] = existing.copyWith(quantity: quantity);
    }
    emit(state.copyWith(
      cartItems: items,
      successfulScans: state.successfulScans + (scanned ? 1 : 0),
      clearError: true,
    ));
  }

  void _onRemoveProductFromCart(
      RemoveProductFromCartEvent event, Emitter<BillingState> emit) {
    final updatedList = state.cartItems
        .where((item) => item.product.id != event.productId)
        .toList();
    emit(state.copyWith(cartItems: updatedList));
  }

  void _onUpdateQuantity(
      UpdateQuantityEvent event, Emitter<BillingState> emit) {
    if (event.quantity <= 0) {
      add(RemoveProductFromCartEvent(event.productId));
      return;
    }

    final index = state.cartItems
        .indexWhere((item) => item.product.id == event.productId);
    if (index >= 0) {
      final items = List<CartItem>.from(state.cartItems);
      if (event.quantity > items[index].product.stock) {
        emit(state.copyWith(
            error:
                'Stok ${items[index].product.name} hanya tersisa ${items[index].product.stock}.'));
        return;
      }
      items[index] = items[index].copyWith(quantity: event.quantity);
      emit(state.copyWith(cartItems: items));
    }
  }

  void _onClearCart(ClearCartEvent event, Emitter<BillingState> emit) {
    emit(const BillingState());
  }

  Future<void> _onPrintReceipt(
      PrintReceiptEvent event, Emitter<BillingState> emit) async {
    final printerHelper = PrinterHelper();
    emit(state.copyWith(
        isPrinting: true, printSuccess: false, clearError: true));

    try {
      final mac = savedPrinterMac();
      String? printerError;
      if (mac == null) {
        printerError = 'Printer belum dipilih untuk toko ini.';
      } else if (!printerHelper.isConnectedTo(mac) &&
          !await printerHelper.checkPermission()) {
        printerError = 'Izin Bluetooth diperlukan untuk mencetak struk.';
      } else if (!await printerHelper.connect(mac)) {
        printerError = 'Gagal menghubungkan printer toko.';
      }
      if (printerError != null) {
        emit(state.copyWith(isPrinting: false, error: printerError));
        emit(state.copyWith(clearError: true));
        return;
      }

      final items = event.items
          .map((item) => {
                'name': item.name,
                'qty': item.quantity,
                'price': item.price,
                'total': item.total,
              })
          .toList();

      await printerHelper.printReceipt(
          shopName: event.shopName,
          address1: event.address1,
          address2: event.address2,
          phone: event.phone,
          items: items,
          total: event.total,
          footer: event.footer);

      emit(state.copyWith(isPrinting: false, printSuccess: true));
    } catch (e) {
      emit(state.copyWith(
          isPrinting: false, error: 'Cetak gagal: $e', clearError: false));
      // Reset error instantly avoids sticky error
      emit(state.copyWith(clearError: true));
    }
  }
}
