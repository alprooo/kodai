import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:go_router/go_router.dart';
import 'package:uuid/uuid.dart';

import '../../../store/presentation/store_scope.dart';
import '../../../../core/theme/app_theme.dart';
import '../../../../core/utils/currency_formatter.dart';
import '../../../transactions/domain/entities/sale_transaction.dart';
import '../bloc/billing_bloc.dart';
import '../../../transactions/presentation/bloc/transaction_bloc.dart';
import '../../../shop/presentation/bloc/shop_bloc.dart';
import '../../../product/presentation/bloc/product_bloc.dart';

class CheckoutPage extends StatefulWidget {
  final bool inSheet;

  const CheckoutPage({super.key, this.inSheet = false});

  @override
  State<CheckoutPage> createState() => _CheckoutPageState();
}

class _CheckoutPageState extends State<CheckoutPage> {
  bool _checkoutRequested = false;
  final String _clientTransactionId = const Uuid().v4();
  SaleTransaction? _receiptAwaitingPrint;
  @override
  Widget build(BuildContext context) {
    final canClose = !_checkoutRequested && _receiptAwaitingPrint == null;
    return PopScope(
      canPop: canClose,
      child: Scaffold(
        backgroundColor: widget.inSheet ? AppTheme.surfaceColor : null,
        appBar: AppBar(
          title: const Text('Checkout Belanja',
              style: TextStyle(fontSize: 18, fontWeight: FontWeight.w800)),
          automaticallyImplyLeading: !widget.inSheet,
          centerTitle: !widget.inSheet,
          actions: [
            if (widget.inSheet)
              IconButton(
                tooltip: 'Tutup checkout',
                onPressed: canClose ? () => Navigator.of(context).pop() : null,
                icon: const Icon(Icons.close_rounded),
              ),
          ],
        ),
        body: MultiBlocListener(
          listeners: [
            BlocListener<TransactionBloc, TransactionState>(
              listener: (context, transactionState) {
                if (!_checkoutRequested) return;
                if (transactionState.status == TransactionStatus.completed) {
                  setState(() => _checkoutRequested = false);
                  context.read<ProductBloc>().add(LoadProducts());
                  context
                      .read<TransactionBloc>()
                      .add(LoadTransactions(ActiveStore.of(context).today()));

                  final transaction = transactionState.lastCompleted;
                  if (transaction == null || kIsWeb) {
                    _finishCheckout(context, transaction);
                    return;
                  }

                  _receiptAwaitingPrint = transaction;
                  _printCompletedTransaction(context, transaction);
                } else if (transactionState.status == TransactionStatus.error) {
                  setState(() => _checkoutRequested = false);
                  ScaffoldMessenger.of(context).showSnackBar(SnackBar(
                      content:
                          Text(transactionState.message ?? 'Pembayaran gagal'),
                      backgroundColor: Colors.red));
                }
              },
            ),
            BlocListener<BillingBloc, BillingState>(
              listenWhen: (previous, current) =>
                  previous.printSuccess != current.printSuccess ||
                  previous.error != current.error,
              listener: (context, billingState) {
                final receipt = _receiptAwaitingPrint;
                if (receipt != null &&
                    (billingState.printSuccess || billingState.error != null)) {
                  _receiptAwaitingPrint = null;
                  _finishCheckout(context, receipt);
                  return;
                }

                if (billingState.printSuccess) {
                  ScaffoldMessenger.of(context).showSnackBar(const SnackBar(
                      content: Text('Struk berhasil dicetak'),
                      backgroundColor: Colors.green));
                } else if (billingState.error != null) {
                  ScaffoldMessenger.of(context).showSnackBar(SnackBar(
                      content: Text(billingState.error!),
                      backgroundColor: Colors.red));
                }
              },
            ),
          ],
          child: BlocBuilder<BillingBloc, BillingState>(
            builder: (context, billingState) {
              return Column(children: [
                Expanded(
                  child: ListView.separated(
                    padding: const EdgeInsets.fromLTRB(16, 12, 16, 20),
                    itemCount: billingState.cartItems.length,
                    separatorBuilder: (_, __) => const SizedBox(height: 8),
                    itemBuilder: (context, index) {
                      final item = billingState.cartItems[index];
                      return Card(
                        color: AppTheme.backgroundColor,
                        child: ListTile(
                          title: Text(item.product.name,
                              style:
                                  const TextStyle(fontWeight: FontWeight.w700)),
                          subtitle: Text(
                              '${item.quantity} × ${formatRupiah(item.product.price)}'),
                          trailing: Text(formatRupiah(item.total),
                              style: const TextStyle(
                                  color: AppTheme.primaryColor,
                                  fontWeight: FontWeight.w800)),
                        ),
                      );
                    },
                  ),
                ),
                DecoratedBox(
                  decoration: const BoxDecoration(
                    color: AppTheme.surfaceColor,
                    border:
                        Border(top: BorderSide(color: AppTheme.borderColor)),
                  ),
                  child: SafeArea(
                    top: false,
                    minimum: const EdgeInsets.fromLTRB(16, 14, 16, 14),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        Row(children: [
                          const Expanded(
                              child: Text('Total Belanja',
                                  style:
                                      TextStyle(fontWeight: FontWeight.w700))),
                          Flexible(
                            child: Text(formatRupiah(billingState.totalAmount),
                                textAlign: TextAlign.end,
                                style: const TextStyle(
                                    fontSize: 22,
                                    fontWeight: FontWeight.w800,
                                    color: AppTheme.primaryColor)),
                          ),
                        ]),
                        const SizedBox(height: 12),
                        BlocBuilder<TransactionBloc, TransactionState>(
                          builder: (context, transactionState) {
                            final busy = _checkoutRequested ||
                                _receiptAwaitingPrint != null ||
                                transactionState.status ==
                                    TransactionStatus.completing;
                            return FilledButton.icon(
                              onPressed: busy || billingState.cartItems.isEmpty
                                  ? null
                                  : () => _completeCheckout(billingState),
                              style: FilledButton.styleFrom(
                                  minimumSize: const Size.fromHeight(48)),
                              label:
                                  Text(busy ? 'Memproses pembayaran' : 'Bayar'),
                              icon: Icon(busy
                                  ? Icons.hourglass_top
                                  : Icons.check_circle_outline),
                            );
                          },
                        ),
                      ],
                    ),
                  ),
                ),
              ]);
            },
          ),
        ),
      ),
    );
  }

  void _completeCheckout(BillingState billingState) {
    if (_checkoutRequested || _receiptAwaitingPrint != null) return;
    setState(() => _checkoutRequested = true);
    context.read<TransactionBloc>().add(CompleteCheckout(
          clientTransactionId: _clientTransactionId,
          items: billingState.cartItems,
        ));
  }

  void _printCompletedTransaction(
      BuildContext context, SaleTransaction transaction) {
    final shopState = context.read<ShopBloc>().state;
    final shop = shopState is ShopLoaded ? shopState.shop : null;
    context.read<BillingBloc>().add(PrintReceiptEvent(
          shopName: transaction.shopName ??
              shop?.name ??
              ActiveStore.of(context).membership.name,
          address1: shop?.addressLine1 ?? '',
          address2: shop?.addressLine2 ?? '',
          phone: shop?.phoneNumber ?? '',
          footer: shop?.footerText ?? '',
          items: transaction.items
              .map((item) => ReceiptItem(
                    name: item.productName,
                    quantity: item.quantity,
                    price: item.unitPrice,
                  ))
              .toList(),
          total: transaction.total,
        ));
  }

  void _finishCheckout(BuildContext context, SaleTransaction? transaction) {
    context.read<BillingBloc>().add(ClearCartEvent());
    ScaffoldMessenger.of(context).showSnackBar(const SnackBar(
        content: Text('Pembayaran selesai'), backgroundColor: Colors.green));
    if (transaction != null) {
      context.go('/receipt', extra: transaction);
    } else {
      context.go('/');
    }
  }
}
