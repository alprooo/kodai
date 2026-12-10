import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:go_router/go_router.dart';
import 'package:mobile_scanner/mobile_scanner.dart';
import 'package:vibration/vibration.dart';

import '../../../../core/theme/app_theme.dart';
import '../../../../core/utils/currency_formatter.dart';
import '../../../../core/utils/thousands_separator_input_formatter.dart';
import '../../../store/presentation/store_scope.dart';
import '../../../shop/presentation/bloc/shop_bloc.dart';
import '../../../product/domain/entities/product.dart';
import '../../../product/presentation/bloc/product_bloc.dart';
import '../../domain/entities/cart_item.dart';
import '../bloc/billing_bloc.dart';
import 'checkout_page.dart';

class HomePage extends StatefulWidget {
  final bool isActive;
  const HomePage({super.key, this.isActive = true});

  @override
  State<HomePage> createState() => _HomePageState();
}

class _HomePageState extends State<HomePage> {
  final _scannerController = MobileScannerController(
    detectionSpeed: DetectionSpeed.normal,
    returnImage: false,
  );
  final Map<String, DateTime> _lastScanTimes = {};

  @override
  void dispose() {
    _scannerController.dispose();
    super.dispose();
  }

  @override
  void didUpdateWidget(covariant HomePage oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.isActive == widget.isActive) return;
    if (widget.isActive) {
      _scannerController.start();
    } else {
      _scannerController.stop();
    }
  }

  Future<void> _submitBarcode(String barcode) async {
    final value = barcode.trim();
    if (value.isEmpty) return;
    final last = _lastScanTimes[value];
    if (last != null && DateTime.now().difference(last).inSeconds < 2) return;
    _lastScanTimes[value] = DateTime.now();
    final hasVibrator = await Vibration.hasVibrator();
    if (hasVibrator == true) Vibration.vibrate();
    if (mounted) context.read<BillingBloc>().add(ScanBarcodeEvent(value));
  }

  Future<void> _showManualProductSearch() async {
    final products = context.read<ProductBloc>().state.products;
    if (products.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(const SnackBar(
        content: Text('Belum ada produk yang dapat dicari.'),
        backgroundColor: Colors.red,
      ));
      return;
    }

    final product = await showModalBottomSheet<Product>(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (_) => _ManualProductSearchSheet(products: products),
    );
    if (!mounted || product == null) return;
    context.read<BillingBloc>().add(AddProductToCartEvent(product));
  }

  Future<void> _openSettings() async {
    // Settings can open Product Management, which in turn opens its own
    // barcode scanner. Release this page's camera first so Android never has
    // two scanner views competing for it.
    await _scannerController.stop();
    if (!mounted) return;
    await context.push('/settings');
    if (mounted && widget.isActive) {
      await _scannerController.start();
    }
  }

  Future<void> _openCheckout() async {
    await _scannerController.stop();
    if (!mounted) return;
    await showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      enableDrag: false,
      isDismissible: false,
      backgroundColor: AppTheme.surfaceColor,
      builder: (context) => const FractionallySizedBox(
        heightFactor: .88,
        child: CheckoutPage(inSheet: true),
      ),
    );
    if (mounted && widget.isActive) {
      await _scannerController.start();
    }
  }

  @override
  Widget build(BuildContext context) => Scaffold(
        backgroundColor: const Color(0xFF101C16),
        resizeToAvoidBottomInset: false,
        body: BlocListener<BillingBloc, BillingState>(
          listenWhen: (previous, current) =>
              widget.isActive &&
              previous.error != current.error &&
              current.error != null,
          listener: (context, state) =>
              ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(content: Text(state.error!), backgroundColor: Colors.red),
          ),
          child: SafeArea(
            bottom: false,
            child: Column(children: [
              Expanded(flex: 5, child: _scannerSection()),
              Expanded(flex: 5, child: _cartPanel()),
            ]),
          ),
        ),
      );

  Widget _scannerSection() => Padding(
        padding: const EdgeInsets.fromLTRB(16, 6, 16, 12),
        child: Column(children: [
          _storeHeader(),
          const SizedBox(height: 8),
          Expanded(
            child: ClipRRect(
              borderRadius: BorderRadius.circular(20),
              child: Stack(fit: StackFit.expand, children: [
                MobileScanner(
                  controller: _scannerController,
                  onDetect: (capture) {
                    final barcode = capture.barcodes
                        .where((item) => item.rawValue != null)
                        .firstOrNull;
                    if (barcode != null) _submitBarcode(barcode.rawValue!);
                  },
                ),
                const IgnorePointer(
                  child: DecoratedBox(
                    decoration: BoxDecoration(
                      gradient: LinearGradient(
                        begin: Alignment.topCenter,
                        end: Alignment.bottomCenter,
                        colors: [
                          Colors.black26,
                          Colors.transparent,
                          Colors.black38
                        ],
                      ),
                    ),
                  ),
                ),
                LayoutBuilder(
                  builder: (context, constraints) => Center(
                    child: SizedBox(
                      width: math.min(220, constraints.maxWidth * .61),
                      height: math.min(132, constraints.maxHeight * .69),
                      child: const IgnorePointer(child: _ScanFrame()),
                    ),
                  ),
                ),
                Positioned(
                  top: 6,
                  right: 6,
                  child: Column(children: [
                    ValueListenableBuilder<MobileScannerState>(
                      valueListenable: _scannerController,
                      builder: (context, state, _) {
                        if (state.torchState == TorchState.unavailable) {
                          return const SizedBox.shrink();
                        }
                        final torchOn = state.torchState == TorchState.on;
                        return _overlayButton(
                          torchOn ? Icons.flashlight_off : Icons.flashlight_on,
                          torchOn ? 'Matikan lampu' : 'Nyalakan lampu',
                          _scannerController.toggleTorch,
                        );
                      },
                    ),
                    _overlayButton(Icons.search_rounded, 'Cari barang',
                        _showManualProductSearch),
                  ]),
                ),
              ]),
            ),
          ),
          const SizedBox(height: 8),
          const DecoratedBox(
            decoration: BoxDecoration(
              color: Colors.white10,
              borderRadius: BorderRadius.all(Radius.circular(12)),
            ),
            child: Padding(
              padding: EdgeInsets.symmetric(horizontal: 12, vertical: 6),
              child: Text('Arahkan barcode ke dalam kotak',
                  textAlign: TextAlign.center,
                  style: TextStyle(color: Colors.white, fontSize: 11)),
            ),
          ),
        ]),
      );

  Widget _storeHeader() =>
      BlocBuilder<ShopBloc, ShopState>(builder: (context, state) {
        final name = state is ShopLoaded && state.shop.name.trim().isNotEmpty
            ? state.shop.name.trim()
            : ActiveStore.of(context).membership.name;
        final initial = name.characters.first.toUpperCase();
        return Row(children: [
          CircleAvatar(
              radius: 19,
              backgroundColor: AppTheme.primaryColor,
              foregroundColor: Colors.white,
              child: Text(initial)),
          const SizedBox(width: 12),
          Expanded(
            child: Text(name,
                textAlign: TextAlign.center,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: const TextStyle(
                    color: Colors.white,
                    fontSize: 17,
                    fontWeight: FontWeight.bold)),
          ),
          const SizedBox(width: 12),
          IconButton(
            tooltip: 'Profil dan pengaturan',
            onPressed: _openSettings,
            icon: const Icon(Icons.account_circle_outlined,
                color: Colors.white, size: 30),
          ),
        ]);
      });

  Widget _overlayButton(
          IconData icon, String tooltip, VoidCallback onPressed) =>
      IconButton.filled(
        tooltip: tooltip,
        style: IconButton.styleFrom(
          backgroundColor: const Color(0xCC14231A),
          foregroundColor: Colors.white,
          side: const BorderSide(color: Colors.white24),
        ),
        onPressed: onPressed,
        icon: Icon(icon, size: 20),
      );

  Widget _cartPanel() => Container(
        decoration: const BoxDecoration(
          color: AppTheme.surfaceColor,
          borderRadius: BorderRadius.vertical(top: Radius.circular(28)),
        ),
        padding: const EdgeInsets.fromLTRB(16, 14, 16, 10),
        child:
            BlocBuilder<BillingBloc, BillingState>(builder: (context, state) {
          final units =
              state.cartItems.fold(0, (sum, item) => sum + item.quantity);
          return Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Row(children: [
                  Expanded(
                    child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          const Text('Total Belanja',
                              style: TextStyle(
                                  fontSize: 16, fontWeight: FontWeight.w800)),
                          const SizedBox(height: 4),
                          _CartCount(units),
                        ]),
                  ),
                  Flexible(
                    child: Text(formatRupiah(state.totalAmount),
                        textAlign: TextAlign.end,
                        style: const TextStyle(
                            fontSize: 22,
                            color: AppTheme.primaryColor,
                            fontWeight: FontWeight.w800)),
                  ),
                ]),
                const Divider(height: 16, color: AppTheme.borderColor),
                Expanded(
                  child: state.cartItems.isEmpty
                      ? const Center(
                          child: SingleChildScrollView(
                            child: Column(
                                mainAxisSize: MainAxisSize.min,
                                children: [
                                  CircleAvatar(
                                    backgroundColor: AppTheme.mintColor,
                                    foregroundColor: AppTheme.primaryColor,
                                    child: Icon(Icons.qr_code_scanner_rounded),
                                  ),
                                  SizedBox(height: 8),
                                  Text('Pindai barang untuk memulai penjualan.',
                                      textAlign: TextAlign.center,
                                      style: TextStyle(
                                          fontSize: 12,
                                          color: AppTheme.mutedColor)),
                                ]),
                          ),
                        )
                      : ListView.separated(
                          itemCount: state.cartItems.length,
                          separatorBuilder: (_, __) =>
                              const SizedBox(height: 6),
                          itemBuilder: (_, index) =>
                              _cartItem(state.cartItems[index]),
                        ),
                ),
                const SizedBox(height: 8),
                FilledButton.icon(
                  onPressed: state.cartItems.isEmpty ? null : _openCheckout,
                  style: FilledButton.styleFrom(
                    minimumSize: const Size.fromHeight(48),
                    shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(16)),
                  ),
                  icon: const Icon(Icons.receipt_long_outlined, size: 19),
                  label: const Text('Cek Total Belanja'),
                ),
              ]);
        }),
      );

  Widget _cartItem(CartItem item) => Card(
        color: AppTheme.backgroundColor,
        child: ListTile(
          title: Text(item.product.name,
              style: const TextStyle(fontWeight: FontWeight.w700)),
          subtitle: Text(
              '${formatRupiah(item.total)} • Stok ${item.product.stock}',
              style:
                  const TextStyle(color: AppTheme.primaryColor, fontSize: 12)),
          dense: true,
          trailing: Row(mainAxisSize: MainAxisSize.min, children: [
            IconButton(
                icon: const Icon(Icons.remove),
                onPressed: () => context.read<BillingBloc>().add(
                    UpdateQuantityEvent(item.product.id, item.quantity - 1))),
            InkWell(
              borderRadius: BorderRadius.circular(8),
              onTap: () => _editCartQuantity(item),
              child: Container(
                constraints: const BoxConstraints(minWidth: 38),
                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 8),
                alignment: Alignment.center,
                decoration: BoxDecoration(
                  color: AppTheme.primaryColor.withValues(alpha: .1),
                  borderRadius: BorderRadius.circular(8),
                ),
                child: Text('${item.quantity}',
                    style: const TextStyle(fontWeight: FontWeight.bold)),
              ),
            ),
            IconButton(
                icon: const Icon(Icons.add),
                onPressed: () => context.read<BillingBloc>().add(
                    UpdateQuantityEvent(item.product.id, item.quantity + 1))),
          ]),
        ),
      );

  Future<void> _editCartQuantity(CartItem item) async {
    final billingBloc = context.read<BillingBloc>();
    final quantity = await showDialog<int>(
      context: context,
      builder: (_) => _CartQuantityDialog(
        productName: item.product.name,
        currentQuantity: item.quantity,
        availableStock: item.product.stock,
      ),
    );
    if (!mounted || quantity == null || quantity == item.quantity) return;
    await Future<void>.delayed(kThemeAnimationDuration);
    if (!mounted) return;
    billingBloc.add(UpdateQuantityEvent(item.product.id, quantity));
  }
}

class _CartCount extends StatelessWidget {
  final int units;

  const _CartCount(this.units);

  @override
  Widget build(BuildContext context) => Container(
        padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 3),
        decoration: BoxDecoration(
          color: AppTheme.mintColor,
          borderRadius: BorderRadius.circular(20),
        ),
        child: Text('$units barang',
            style: const TextStyle(
                color: AppTheme.primaryColor,
                fontSize: 11,
                fontWeight: FontWeight.w700)),
      );
}

class _ScanFrame extends StatefulWidget {
  const _ScanFrame();

  @override
  State<_ScanFrame> createState() => _ScanFrameState();
}

class _ScanFrameState extends State<_ScanFrame>
    with SingleTickerProviderStateMixin {
  late final AnimationController _line = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 1450),
  );

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (MediaQuery.disableAnimationsOf(context)) {
      _line.stop();
      _line.value = .5;
    } else if (!_line.isAnimating) {
      _line.repeat(reverse: true);
    }
  }

  @override
  void dispose() {
    _line.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => CustomPaint(
        painter: _ScanFramePainter(_line),
      );
}

class _ScanFramePainter extends CustomPainter {
  final Animation<double> line;

  _ScanFramePainter(this.line) : super(repaint: line);

  @override
  void paint(Canvas canvas, Size size) {
    final corner = math.min(20.0, size.shortestSide / 3);
    final paint = Paint()
      ..color = const Color(0xFF86EFAC)
      ..strokeWidth = 3
      ..strokeCap = StrokeCap.round
      ..style = PaintingStyle.stroke;
    for (final x in [-1, 1]) {
      for (final y in [-1, 1]) {
        final origin =
            Offset(x == 1 ? 2 : size.width - 2, y == 1 ? 2 : size.height - 2);
        final path = Path()
          ..moveTo(origin.dx, origin.dy + y * corner)
          ..lineTo(origin.dx, origin.dy + y * 7)
          ..quadraticBezierTo(
              origin.dx, origin.dy, origin.dx + x * 7, origin.dy)
          ..lineTo(origin.dx + x * corner, origin.dy);
        canvas.drawPath(path, paint);
      }
    }
    final inset = math.min(10.0, size.width / 4);
    final position = size.height * (.17 + .66 * line.value);
    final from = Offset(inset, position);
    final to = Offset(size.width - inset, position);
    canvas.drawLine(
        from,
        to,
        paint
          ..color = const Color(0xAA22C55E)
          ..strokeWidth = 6
          ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 5));
    canvas.drawLine(
        from,
        to,
        paint
          ..color = const Color(0xFF86EFAC)
          ..strokeWidth = 2
          ..maskFilter = null);
  }

  @override
  bool shouldRepaint(covariant _ScanFramePainter oldDelegate) =>
      oldDelegate.line != line;
}

class _CartQuantityDialog extends StatefulWidget {
  final String productName;
  final int currentQuantity;
  final int availableStock;

  const _CartQuantityDialog({
    required this.productName,
    required this.currentQuantity,
    required this.availableStock,
  });

  @override
  State<_CartQuantityDialog> createState() => _CartQuantityDialogState();
}

class _CartQuantityDialogState extends State<_CartQuantityDialog> {
  final _formKey = GlobalKey<FormState>();
  late final TextEditingController _quantityController;

  @override
  void initState() {
    super.initState();
    _quantityController =
        TextEditingController(text: widget.currentQuantity.toString());
  }

  @override
  void dispose() {
    _quantityController.dispose();
    super.dispose();
  }

  void _save() {
    if (!_formKey.currentState!.validate()) return;
    Navigator.of(context)
        .pop(parseThousandsSeparatedInt(_quantityController.text)!);
  }

  @override
  Widget build(BuildContext context) => AlertDialog(
        scrollable: true,
        title: const Text('Atur jumlah'),
        content: Form(
          key: _formKey,
          child: TextFormField(
            controller: _quantityController,
            autofocus: true,
            keyboardType: TextInputType.number,
            inputFormatters: const [
              IndonesianThousandsSeparatorInputFormatter(),
            ],
            textInputAction: TextInputAction.done,
            onFieldSubmitted: (_) => _save(),
            decoration: InputDecoration(
              labelText: widget.productName,
              helperText: 'Stok tersedia: ${widget.availableStock}',
            ),
            validator: (value) {
              final quantity = parseThousandsSeparatedInt(value);
              if (quantity == null || quantity <= 0) {
                return 'Masukkan bilangan bulat lebih dari nol.';
              }
              if (quantity > widget.availableStock) {
                return 'Stok yang tersedia hanya ${widget.availableStock}.';
              }
              return null;
            },
          ),
        ),
        actions: [
          TextButton(
              onPressed: () => Navigator.of(context).pop(),
              child: const Text('Batal')),
          FilledButton(onPressed: _save, child: const Text('Perbarui')),
        ],
      );
}

class _ManualProductSearchSheet extends StatefulWidget {
  final List<Product> products;
  const _ManualProductSearchSheet({required this.products});

  @override
  State<_ManualProductSearchSheet> createState() =>
      _ManualProductSearchSheetState();
}

class _ManualProductSearchSheetState extends State<_ManualProductSearchSheet> {
  final _searchController = TextEditingController();
  String _query = '';

  @override
  void dispose() {
    _searchController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final matches = widget.products
        .where((product) =>
            product.name.toLowerCase().contains(_query) ||
            product.barcode.toLowerCase().contains(_query))
        .toList();
    return SafeArea(
      top: false,
      child: Container(
        height: MediaQuery.sizeOf(context).height * .7,
        padding: EdgeInsets.fromLTRB(
          20,
          10,
          20,
          MediaQuery.viewInsetsOf(context).bottom + 16,
        ),
        decoration: const BoxDecoration(
          color: AppTheme.backgroundColor,
          borderRadius: BorderRadius.vertical(top: Radius.circular(28)),
        ),
        child: Column(children: [
          Container(
            width: 42,
            height: 4,
            decoration: BoxDecoration(
              color: Colors.grey.shade300,
              borderRadius: BorderRadius.circular(20),
            ),
          ),
          const SizedBox(height: 18),
          Row(children: [
            Container(
              width: 42,
              height: 42,
              decoration: BoxDecoration(
                color: AppTheme.primaryColor.withValues(alpha: .12),
                borderRadius: BorderRadius.circular(13),
              ),
              child: const Icon(Icons.search_rounded,
                  color: AppTheme.primaryColor),
            ),
            const SizedBox(width: 12),
            const Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text('Cari barang',
                      style:
                          TextStyle(fontSize: 20, fontWeight: FontWeight.w800)),
                  SizedBox(height: 2),
                  Text('Cari nama produk untuk menambahkannya ke keranjang.',
                      style: TextStyle(fontSize: 12, color: Colors.grey)),
                ],
              ),
            ),
            IconButton(
              tooltip: 'Tutup',
              onPressed: () => Navigator.of(context).pop(),
              icon: const Icon(Icons.close_rounded),
            ),
          ]),
          const SizedBox(height: 18),
          TextField(
            controller: _searchController,
            autofocus: true,
            textCapitalization: TextCapitalization.words,
            onChanged: (value) => setState(() => _query = value.toLowerCase()),
            decoration: InputDecoration(
              filled: true,
              fillColor: Colors.white,
              prefixIcon: const Icon(Icons.search_rounded),
              hintText: 'Ketik nama produk atau barcode',
              suffixIcon: _query.isEmpty
                  ? null
                  : IconButton(
                      tooltip: 'Hapus pencarian',
                      onPressed: () {
                        _searchController.clear();
                        setState(() => _query = '');
                      },
                      icon: const Icon(Icons.close),
                    ),
            ),
          ),
          const SizedBox(height: 18),
          Row(children: [
            Text(_query.isEmpty ? 'SEMUA PRODUK' : 'PRODUK YANG COCOK',
                style: const TextStyle(
                    fontSize: 11,
                    letterSpacing: 1.1,
                    fontWeight: FontWeight.w800,
                    color: Colors.grey)),
            const Spacer(),
            Text('${matches.length} ditemukan',
                style: const TextStyle(fontSize: 12, color: Colors.grey)),
          ]),
          const SizedBox(height: 8),
          Expanded(
            child: matches.isEmpty
                ? const _EmptyProductSearch()
                : ListView.separated(
                    padding: const EdgeInsets.only(bottom: 8),
                    itemCount: matches.length,
                    separatorBuilder: (_, __) => const SizedBox(height: 8),
                    itemBuilder: (context, index) =>
                        _ProductSearchResult(product: matches[index]),
                  ),
          ),
        ]),
      ),
    );
  }
}

class _EmptyProductSearch extends StatelessWidget {
  const _EmptyProductSearch();

  @override
  Widget build(BuildContext context) => const Center(
        child: Column(mainAxisSize: MainAxisSize.min, children: [
          Icon(Icons.inventory_2_outlined, size: 42, color: Colors.grey),
          SizedBox(height: 10),
          Text('Produk tidak ditemukan',
              style: TextStyle(fontWeight: FontWeight.w700)),
          SizedBox(height: 4),
          Text('Coba nama produk yang berbeda.',
              style: TextStyle(fontSize: 12, color: Colors.grey)),
        ]),
      );
}

class _ProductSearchResult extends StatelessWidget {
  final Product product;
  const _ProductSearchResult({required this.product});

  @override
  Widget build(BuildContext context) {
    final inStock = product.stock > 0;
    return Material(
      color: Colors.white,
      borderRadius: BorderRadius.circular(16),
      child: InkWell(
        borderRadius: BorderRadius.circular(16),
        onTap: inStock ? () => Navigator.of(context).pop(product) : null,
        child: Opacity(
          opacity: inStock ? 1 : .55,
          child: Padding(
            padding: const EdgeInsets.all(12),
            child: Row(children: [
              Container(
                width: 46,
                height: 46,
                decoration: BoxDecoration(
                  color: AppTheme.primaryColor.withValues(alpha: .1),
                  borderRadius: BorderRadius.circular(13),
                ),
                child: const Icon(Icons.inventory_2_outlined,
                    color: AppTheme.primaryColor),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(product.name,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(
                            fontWeight: FontWeight.w700, fontSize: 15)),
                    const SizedBox(height: 5),
                    Text(formatRupiah(product.price),
                        style: const TextStyle(
                            fontWeight: FontWeight.w700,
                            color: AppTheme.primaryColor)),
                  ],
                ),
              ),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 5),
                decoration: BoxDecoration(
                  color: inStock
                      ? const Color(0xFFE8F7EE)
                      : const Color(0xFFFFECEC),
                  borderRadius: BorderRadius.circular(20),
                ),
                child: Text(
                    inStock ? '${product.stock} in stock' : 'Out of stock',
                    style: TextStyle(
                        fontSize: 11,
                        fontWeight: FontWeight.w700,
                        color: inStock ? const Color(0xFF198754) : Colors.red)),
              ),
            ]),
          ),
        ),
      ),
    );
  }
}
