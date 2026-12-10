import 'package:kodai/core/widgets/primary_button.dart';
import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:go_router/go_router.dart';
import 'package:uuid/uuid.dart';

import '../../../../core/utils/currency_formatter.dart';
import '../../../transactions/domain/entities/sale_transaction.dart';
import '../bloc/billing_bloc.dart';
import '../../../transactions/presentation/bloc/transaction_bloc.dart';
import '../../../shop/presentation/bloc/shop_bloc.dart';
import '../../../product/presentation/bloc/product_bloc.dart';

class CheckoutPage extends StatefulWidget {
  const CheckoutPage({super.key});

  @override
  State<CheckoutPage> createState() => _CheckoutPageState();
}

class _CheckoutPageState extends State<CheckoutPage> {
  bool _checkoutRequested = false;
  final String _clientTransactionId = const Uuid().v4();
  SaleTransaction? _receiptAwaitingPrint;
  @override
  Widget build(BuildContext context) {
    const borderColor = Color(0xFFE5E5EA);

    return Scaffold(
      appBar: AppBar(
        title: const Text('Pembayaran',
            style: TextStyle(fontSize: 18, fontWeight: FontWeight.w600)),
        centerTitle: true,
        backgroundColor: Colors.transparent,
        elevation: 0,
        leading: IconButton(
          icon: Icon(Icons.chevron_left,
              size: 28, color: Theme.of(context).primaryColor),
          onPressed: () => context.pop(),
        ),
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
                    .add(LoadTransactions(DateTime.now()));

                final transaction = transactionState.lastCompleted;
                if (transaction == null) {
                  _finishCheckout(context, null);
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
            return Column(
              children: [
                Expanded(
                  child: SingleChildScrollView(
                    padding: const EdgeInsets.symmetric(
                        horizontal: 16, vertical: 16),
                    child: Column(
                      children: [
                        // Table
                        Container(
                          decoration: BoxDecoration(
                            color: Colors.white,
                            borderRadius: BorderRadius.circular(12),
                            border: Border.all(color: borderColor),
                            boxShadow: [
                              BoxShadow(
                                color: Colors.black.withValues(alpha: 0.05),
                                blurRadius: 12,
                                offset: const Offset(0, 4),
                              )
                            ],
                          ),
                          child: ClipRRect(
                            borderRadius: BorderRadius.circular(12),
                            child: Table(
                              border: const TableBorder(
                                horizontalInside:
                                    BorderSide(color: borderColor),
                                bottom: BorderSide(color: borderColor),
                              ),
                              children: [
                                // Header row
                                TableRow(
                                  decoration: const BoxDecoration(
                                    color: Color(0xFFF8FAFC),
                                    border: Border(
                                        bottom: BorderSide(color: borderColor)),
                                  ),
                                  children: [
                                    _buildHeaderCell(
                                        'Nama Produk', TextAlign.left),
                                    _buildHeaderCell('Harga', TextAlign.right),
                                    _buildHeaderCell('Total', TextAlign.right),
                                  ],
                                ),
                                // Items rows
                                ...billingState.cartItems.map((item) {
                                  return TableRow(
                                    children: [
                                      _buildDataCell(
                                        '${item.quantity} x ${item.product.name}',
                                        TextAlign.left,
                                      ),
                                      _buildDataCell(
                                          formatRupiah(item.product.price),
                                          TextAlign.right,
                                          isSubtitle: true),
                                      _buildDataCell(formatRupiah(item.total),
                                          TextAlign.right,
                                          isBold: true),
                                    ],
                                  );
                                }),
                              ],
                            ),
                          ),
                        ),
                        const SizedBox(height: 24),

                        const SizedBox(
                            height: 120), // padding for bottom fixed bar
                      ],
                    ),
                  ),
                ),

                // Bottom Bar
                Container(
                  decoration: BoxDecoration(
                    color: Colors.white.withValues(alpha: 0.9),
                    borderRadius: const BorderRadius.horizontal(
                        left: Radius.circular(24), right: Radius.circular(24)),
                    boxShadow: [
                      BoxShadow(
                        color: Colors.black.withValues(alpha: 0.05),
                        blurRadius: 10,
                        offset: const Offset(0, -4),
                      ),
                    ],
                  ),
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Padding(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 20,
                        ),
                        child: Column(
                          children: [
                            const SizedBox(height: 16),
                            Row(
                              mainAxisAlignment: MainAxisAlignment.spaceBetween,
                              children: [
                                Text(
                                  'TOTAL BELANJA',
                                  style: TextStyle(
                                    fontSize: 12,
                                    fontWeight: FontWeight.bold,
                                    color: Colors.grey[400],
                                    letterSpacing: 1.2,
                                  ),
                                ),
                                Text(
                                  formatRupiah(billingState.totalAmount),
                                  style: const TextStyle(
                                    fontSize: 24,
                                    fontWeight: FontWeight.bold,
                                    letterSpacing: -0.5,
                                    color: Color(0xFF0F172A),
                                  ),
                                ),
                              ],
                            ),
                          ],
                        ),
                      ),
                      BlocBuilder<TransactionBloc, TransactionState>(
                        builder: (context, transactionState) => PrimaryButton(
                          onPressed: transactionState.status ==
                                      TransactionStatus.completing ||
                                  _checkoutRequested
                              ? null
                              : () {
                                  if (_checkoutRequested) return;
                                  setState(() => _checkoutRequested = true);
                                  final shopState =
                                      context.read<ShopBloc>().state;
                                  context
                                      .read<TransactionBloc>()
                                      .add(CompleteCheckout(
                                        clientTransactionId:
                                            _clientTransactionId,
                                        items: billingState.cartItems,
                                        shopName: shopState is ShopLoaded
                                            ? shopState.shop.name
                                            : null,
                                      ));
                                },
                          label: 'Bayar',
                          icon: transactionState.status ==
                                  TransactionStatus.completing
                              ? Icons.hourglass_top
                              : Icons.check_circle_outline,
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            );
          },
        ),
      ),
    );
  }

  void _printCompletedTransaction(
      BuildContext context, SaleTransaction transaction) {
    final shopState = context.read<ShopBloc>().state;
    final shop = shopState is ShopLoaded ? shopState.shop : null;
    context.read<BillingBloc>().add(PrintReceiptEvent(
          shopName: shop?.name ?? transaction.shopName ?? 'ANUGRAH FOTO',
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

  Widget _buildHeaderCell(String text, TextAlign align) {
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 12),
      child: Text(
        text.toUpperCase(),
        textAlign: align,
        style: const TextStyle(
          fontSize: 10,
          fontWeight: FontWeight.bold,
          letterSpacing: 1,
          color: Colors.grey,
        ),
      ),
    );
  }

  Widget _buildDataCell(String text, TextAlign align,
      {bool isBold = false, bool isSubtitle = false}) {
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 16),
      child: Text(
        text,
        textAlign: align,
        style: TextStyle(
          fontSize: isSubtitle ? 12 : 14,
          fontWeight: isBold ? FontWeight.bold : FontWeight.w500,
          color: isSubtitle ? Colors.grey[500] : Colors.black87,
        ),
      ),
    );
  }
}
